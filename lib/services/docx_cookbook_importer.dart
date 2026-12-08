import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/models.dart';
import 'cookbook_share_service.dart';
import 'recipe_parser.dart';

class _DocBlock {
  final String text;
  final bool isHeading;
  final bool pageBreakBefore;
  final bool explicitSeparator;
  final String? imageDataUri;

  const _DocBlock({
    required this.text,
    this.isHeading = false,
    this.pageBreakBefore = false,
    this.explicitSeparator = false,
    this.imageDataUri,
  });
}

/// Offline batch importer for family cookbooks stored as Word `.docx`, `.txt`,
/// or `.md` files. Splits multi-recipe documents into individual [Recipe] items,
/// extracts embedded photos from `.docx` archives, and builds a [CookbookPack]
/// ready for preview and deduplicated import.
class DocxCookbookImporter {
  static const int _maxEmbeddedImageBytes = 2500 * 1024;

  static final RegExp _ingredientsHeaderRe = RegExp(
    r'^(?:ингредиенты|состав|продукты|надо|понадобится|ingredients)\s*:?\s*$',
    caseSensitive: false,
  );
  static final RegExp _separatorLineRe = RegExp(r'^(?:-{3,}|={3,}|\*{3,}|_{3,})$');
  static final RegExp _headingMdRe = RegExp(r'^#{1,3}\s+(.+)$');
  static final RegExp _headingStyleRe = RegExp(
    r'heading|title|заголовок|название',
    caseSensitive: false,
  );

  /// Extracts uncompressed or deflate-compressed entries from a ZIP archive
  /// (`.docx`) using only `dart:io` [ZLibDecoder].
  static Map<String, Uint8List> extractZipEntries(Uint8List bytes) {
    if (bytes.length < 22) {
      throw const FormatException('Archive is too small to be a valid .docx');
    }

    int readU16(int off) => bytes[off] | (bytes[off + 1] << 8);
    int readU32(int off) =>
        bytes[off] |
        (bytes[off + 1] << 8) |
        (bytes[off + 2] << 16) |
        (bytes[off + 3] << 24);

    // Find End of Central Directory signature 0x06054b50 from tail
    final minOffset = (bytes.length - 65557).clamp(0, bytes.length - 22);
    var eocdOffset = -1;
    for (var i = bytes.length - 22; i >= minOffset; i--) {
      if (bytes[i] == 0x50 &&
          bytes[i + 1] == 0x4B &&
          bytes[i + 2] == 0x05 &&
          bytes[i + 3] == 0x06) {
        eocdOffset = i;
        break;
      }
    }
    if (eocdOffset < 0) {
      throw const FormatException('Invalid .docx archive (missing ZIP EOCD)');
    }

    final totalEntries = readU16(eocdOffset + 10);
    final cdOffset = readU32(eocdOffset + 16);
    if (cdOffset < 0 || cdOffset >= bytes.length) {
      throw const FormatException('Invalid .docx central directory offset');
    }

    final entries = <String, Uint8List>{};
    var pos = cdOffset;
    final decoder = ZLibDecoder(raw: true);

    for (var idx = 0; idx < totalEntries && pos + 46 <= bytes.length; idx++) {
      final sig = readU32(pos);
      if (sig != 0x02014B50) break;

      final method = readU16(pos + 10);
      final compSize = readU32(pos + 20);
      final nameLen = readU16(pos + 28);
      final extraLen = readU16(pos + 30);
      final commentLen = readU16(pos + 32);
      final localHeaderOffset = readU32(pos + 42);

      if (pos + 46 + nameLen > bytes.length) break;
      final name = utf8
          .decode(bytes.sublist(pos + 46, pos + 46 + nameLen), allowMalformed: true)
          .replaceAll('\\', '/');
      pos += 46 + nameLen + extraLen + commentLen;

      if (name.endsWith('/')) continue;
      if (localHeaderOffset < 0 || localHeaderOffset + 30 > bytes.length) {
        continue;
      }
      if (readU32(localHeaderOffset) != 0x04034B50) continue;

      final lNameLen = readU16(localHeaderOffset + 26);
      final lExtraLen = readU16(localHeaderOffset + 28);
      final dataStart = localHeaderOffset + 30 + lNameLen + lExtraLen;
      final dataEnd = dataStart + compSize;
      if (dataStart < 0 || dataEnd > bytes.length) continue;

      final payload = Uint8List.sublistView(bytes, dataStart, dataEnd);
      if (method == 0) {
        entries[name] = Uint8List.fromList(payload);
      } else if (method == 8) {
        try {
          entries[name] = Uint8List.fromList(decoder.convert(payload));
        } catch (_) {}
      }
    }

    return entries;
  }

  static String _decodeXmlEntities(String input) {
    var out = input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#160;', ' ')
        .replaceAll('&nbsp;', ' ');
    out = out.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      return code != null ? String.fromCharCode(code) : m.group(0)!;
    });
    out = out.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1)!);
      return code != null ? String.fromCharCode(code) : m.group(0)!;
    });
    return out;
  }

  static Map<String, String> _parseRelationships(String relsXml) {
    final map = <String, String>{};
    final relRe = RegExp(r'<Relationship\b([^>]+?)/?>', caseSensitive: false);
    final idRe = RegExp(r'\bId="([^"]+)"');
    final targetRe = RegExp(r'\bTarget="([^"]+)"');

    for (final m in relRe.allMatches(relsXml)) {
      final attrs = m.group(1) ?? '';
      final id = idRe.firstMatch(attrs)?.group(1);
      final target = targetRe.firstMatch(attrs)?.group(1);
      if (id != null && target != null) {
        var norm = target.replaceAll('\\', '/');
        if (norm.startsWith('/')) {
          norm = norm.substring(1);
        } else if (!norm.startsWith('word/')) {
          norm = 'word/$norm';
        }
        map[id] = norm;
      }
    }
    return map;
  }

  static String? _imageDataUriForBytes(Uint8List data, String entryName) {
    if (data.isEmpty || data.length > _maxEmbeddedImageBytes) return null;
    final lower = entryName.toLowerCase();
    String? mime;
    if (data.length >= 3 &&
        data[0] == 0xFF &&
        data[1] == 0xD8 &&
        data[2] == 0xFF) {
      mime = 'image/jpeg';
    } else if (data.length >= 4 &&
        data[0] == 0x89 &&
        data[1] == 0x50 &&
        data[2] == 0x4E &&
        data[3] == 0x47) {
      mime = 'image/png';
    } else if (data.length >= 12 &&
        data[0] == 0x52 &&
        data[1] == 0x49 &&
        data[2] == 0x46 &&
        data[3] == 0x46 &&
        data[8] == 0x57 &&
        data[9] == 0x45 &&
        data[10] == 0x42 &&
        data[11] == 0x50) {
      mime = 'image/webp';
    } else if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      mime = 'image/jpeg';
    } else if (lower.endsWith('.png')) {
      mime = 'image/png';
    } else if (lower.endsWith('.webp')) {
      mime = 'image/webp';
    }
    if (mime == null) return null;
    return 'data:$mime;base64,${base64Encode(data)}';
  }

  static CookbookPack parseDocxBytes(
    Uint8List bytes,
    List<ProductItem> products, {
    String bookTitle = 'Книга из Word',
  }) {
    final entries = extractZipEntries(bytes);
    final docBytes = entries['word/document.xml'];
    if (docBytes == null) {
      throw const FormatException('Not a valid .docx document (missing word/document.xml)');
    }

    final docXml = utf8.decode(docBytes, allowMalformed: true);
    final relsBytes = entries['word/_rels/document.xml.rels'];
    final rels = relsBytes != null
        ? _parseRelationships(utf8.decode(relsBytes, allowMalformed: true))
        : const <String, String>{};

    final pRe = RegExp(r'<w:p\b[^>]*>([\s\S]*?)</w:p>');
    final pStyleRe = RegExp(r'<w:pStyle\b[^>]*w:val="([^"]+)"');
    final pageBrRe = RegExp(r'<w:br\b[^>]*w:type="page"');
    final embedRe = RegExp(r'\br:(?:embed|link)="([^"]+)"');
    final tokenRe = RegExp(
      r'<w:t(?:\s+[^>]*)?>([\s\S]*?)</w:t>|<w:tab\s*/?>|<w:br(?:\s+[^>]*)?/?>',
    );

    final blocks = <_DocBlock>[];
    for (final pm in pRe.allMatches(docXml)) {
      final body = pm.group(1) ?? '';
      final style = pStyleRe.firstMatch(body)?.group(1) ?? '';
      final isHeading = _headingStyleRe.hasMatch(style);
      final hasPageBreak = pageBrRe.hasMatch(body);

      String? imageDataUri;
      for (final em in embedRe.allMatches(body)) {
        final rid = em.group(1);
        final mediaPath = rid != null ? rels[rid] : null;
        final mediaBytes = mediaPath != null ? entries[mediaPath] : null;
        if (mediaPath != null && mediaBytes != null) {
          imageDataUri = _imageDataUriForBytes(mediaBytes, mediaPath);
          if (imageDataUri != null) break;
        }
      }

      final buf = StringBuffer();
      for (final tm in tokenRe.allMatches(body)) {
        final full = tm.group(0) ?? '';
        if (full.startsWith('<w:tab')) {
          buf.write(' ');
        } else if (full.startsWith('<w:br')) {
          if (!full.contains('page')) {
            buf.write('\n');
          }
        } else {
          buf.write(_decodeXmlEntities(tm.group(1) ?? ''));
        }
      }

      final rawText = buf.toString().trim();
      final lines = rawText
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      if (lines.isEmpty) {
        if (imageDataUri != null || hasPageBreak) {
          blocks.add(
            _DocBlock(
              text: '',
              pageBreakBefore: hasPageBreak,
              imageDataUri: imageDataUri,
            ),
          );
        }
        continue;
      }

      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        blocks.add(
          _DocBlock(
            text: line,
            isHeading: i == 0 && isHeading,
            pageBreakBefore: i == 0 && hasPageBreak,
            explicitSeparator: _separatorLineRe.hasMatch(line),
            imageDataUri: i == 0 ? imageDataUri : null,
          ),
        );
      }
    }

    return _buildPackFromBlocks(blocks, products, bookTitle: bookTitle);
  }

  static CookbookPack parseTextBundle(
    String rawText,
    List<ProductItem> products, {
    String bookTitle = 'Импорт из текста',
  }) {
    final normalized = rawText.replaceAll('\r\n', '\n');
    final blocks = <_DocBlock>[];
    for (final rawLine in normalized.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (_separatorLineRe.hasMatch(line)) {
        blocks.add(const _DocBlock(text: '', explicitSeparator: true));
        continue;
      }
      final hm = _headingMdRe.firstMatch(line);
      if (hm != null) {
        blocks.add(_DocBlock(text: hm.group(1)!.trim(), isHeading: true));
        continue;
      }
      blocks.add(_DocBlock(text: line));
    }
    return _buildPackFromBlocks(blocks, products, bookTitle: bookTitle);
  }

  static CookbookPack _buildPackFromBlocks(
    List<_DocBlock> blocks,
    List<ProductItem> products, {
    required String bookTitle,
  }) {
    final chunks = <List<_DocBlock>>[];
    var current = <_DocBlock>[];
    var currentHasIngredients = false;
    var currentHasBodyAfterIng = false;

    void flushCurrent() {
      if (current.any((b) => b.text.isNotEmpty)) {
        chunks.add(current);
      }
      current = <_DocBlock>[];
      currentHasIngredients = false;
      currentHasBodyAfterIng = false;
    }

    for (final b in blocks) {
      if (b.explicitSeparator) {
        flushCurrent();
        continue;
      }

      if (b.pageBreakBefore && current.any((x) => x.text.isNotEmpty)) {
        flushCurrent();
      }

      if (b.isHeading && current.where((x) => x.text.isNotEmpty).length >= 2) {
        flushCurrent();
      } else if (!b.isHeading &&
          _ingredientsHeaderRe.hasMatch(b.text) &&
          currentHasIngredients &&
          currentHasBodyAfterIng &&
          current.length >= 2) {
        // Likely start of a new plain-text recipe where the previous non-empty line was its title
        final titleIdx = current.lastIndexWhere((x) => x.text.isNotEmpty);
        if (titleIdx > 0) {
          final carriedTitle = current.sublist(titleIdx);
          current = current.sublist(0, titleIdx);
          flushCurrent();
          current = carriedTitle;
        }
      }

      if (b.text.isNotEmpty || b.imageDataUri != null) {
        current.add(b);
        if (_ingredientsHeaderRe.hasMatch(b.text)) {
          currentHasIngredients = true;
        } else if (currentHasIngredients && b.text.isNotEmpty) {
          currentHasBodyAfterIng = true;
        }
      }
    }
    flushCurrent();

    final recipes = <Recipe>[];
    final usedTitles = <String>{};

    for (var i = 0; i < chunks.length; i++) {
      final chunk = chunks[i];
      final textLines = <String>[
        for (final b in chunk)
          if (b.text.isNotEmpty) b.text,
      ];
      if (textLines.length < 3) continue;

      final parsed = RecipeParser.parseText(textLines.join('\n'), products);
      final looksValid = parsed.ingredients.isNotEmpty || parsed.steps.length >= 2;
      if (!looksValid) continue;

      String? chunkImage;
      for (final b in chunk) {
        if (b.imageDataUri != null && b.imageDataUri!.isNotEmpty) {
          chunkImage = b.imageDataUri;
          break;
        }
      }

      var title = parsed.title.trim();
      if (title.isEmpty) title = textLines.first;
      if (!usedTitles.add(title.toLowerCase())) {
        continue;
      }

      recipes.add(
        parsed.toRecipe().copyWith(
              title: title,
              imagePath: chunkImage ?? '',
              tags: {
                ...parsed.tags,
                'Импорт',
              }.toList(),
            ),
      );
    }

    return CookbookPack(
      bookTitle: bookTitle.trim().isEmpty ? 'Импорт книги' : bookTitle.trim(),
      authorName: '',
      exportedAt: DateTime.now().millisecondsSinceEpoch,
      recipes: recipes,
    );
  }
}
