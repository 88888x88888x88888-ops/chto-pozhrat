import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:chto_pozhrat/data/seed_products.dart';
import 'package:chto_pozhrat/services/docx_cookbook_importer.dart';

Uint8List _buildMinimalZip(Map<String, Uint8List> files, {bool deflate = false}) {
  final central = BytesBuilder();
  final out = BytesBuilder();
  var count = 0;

  void writeU16(BytesBuilder b, int v) {
    b.add([v & 0xFF, (v >> 8) & 0xFF]);
  }

  void writeU32(BytesBuilder b, int v) {
    b.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);
  }

  final encoder = ZLibCodec(raw: true).encoder;

  for (final entry in files.entries) {
    final nameBytes = utf8.encode(entry.key);
    final rawData = entry.value;
    final method = deflate ? 8 : 0;
    final payload = deflate ? Uint8List.fromList(encoder.convert(rawData)) : rawData;

    final localOffset = out.length;
    writeU32(out, 0x04034B50);
    writeU16(out, 20);
    writeU16(out, 0);
    writeU16(out, method);
    writeU16(out, 0);
    writeU16(out, 0);
    writeU32(out, 0);
    writeU32(out, payload.length);
    writeU32(out, rawData.length);
    writeU16(out, nameBytes.length);
    writeU16(out, 0);
    out.add(nameBytes);
    out.add(payload);

    writeU32(central, 0x02014B50);
    writeU16(central, 20);
    writeU16(central, 20);
    writeU16(central, 0);
    writeU16(central, method);
    writeU16(central, 0);
    writeU16(central, 0);
    writeU32(central, 0);
    writeU32(central, payload.length);
    writeU32(central, rawData.length);
    writeU16(central, nameBytes.length);
    writeU16(central, 0);
    writeU16(central, 0);
    writeU16(central, 0);
    writeU16(central, 0);
    writeU32(central, 0);
    writeU32(central, localOffset);
    central.add(nameBytes);
    count++;
  }

  final cdOffset = out.length;
  final cdBytes = central.toBytes();
  out.add(cdBytes);

  writeU32(out, 0x06054B50);
  writeU16(out, 0);
  writeU16(out, 0);
  writeU16(out, count);
  writeU16(out, count);
  writeU32(out, cdBytes.length);
  writeU32(out, cdOffset);
  writeU16(out, 0);

  return out.toBytes();
}

void main() {
  test('DocxCookbookImporter parses deflated .docx with headings and embedded photo', () {
    // 1x1 valid PNG signature bytes
    final pngBytes = Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    ]);
    const relsXml = '''<?xml version="1.0" encoding="UTF-8"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/dish1.png"/>
</Relationships>''';
    const docXml = '''<?xml version="1.0" encoding="UTF-8"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <w:body>
    <w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Домашний борщ</w:t></w:r></w:p>
    <w:p><w:r><w:drawing><a:blip r:embed="rId1"/></w:drawing></w:r></w:p>
    <w:p><w:r><w:t>Ингредиенты:</w:t></w:r></w:p>
    <w:p><w:r><w:t>Говядина — 500 г</w:t></w:r></w:p>
    <w:p><w:r><w:t>Картофель — 300 г</w:t></w:r></w:p>
    <w:p><w:r><w:t>Приготовление:</w:t></w:r></w:p>
    <w:p><w:r><w:t>1. Сварить бульон 60 мин.</w:t></w:r></w:p>
    <w:p><w:r><w:t>2. Добавить овощи.</w:t></w:r></w:p>
    <w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Сырники к завтраку</w:t></w:r></w:p>
    <w:p><w:r><w:t>Ингредиенты:</w:t></w:r></w:p>
    <w:p><w:r><w:t>Творог — 400 г</w:t></w:r></w:p>
    <w:p><w:r><w:t>Яйцо — 1 шт</w:t></w:r></w:p>
    <w:p><w:r><w:t>1. Смешать и обжарить с двух сторон.</w:t></w:r></w:p>
  </w:body>
</w:document>''';

    final docx = _buildMinimalZip(
      {
        'word/document.xml': Uint8List.fromList(utf8.encode(docXml)),
        'word/_rels/document.xml.rels': Uint8List.fromList(utf8.encode(relsXml)),
        'word/media/dish1.png': pngBytes,
      },
      deflate: true,
    );

    final pack = DocxCookbookImporter.parseDocxBytes(
      docx,
      kSeedProducts,
      bookTitle: 'Тетрадь мамы',
    );
    expect(pack.bookTitle, 'Тетрадь мамы');
    expect(pack.recipes.length, 2);
    expect(pack.recipes[0].title, 'Домашний борщ');
    expect(pack.recipes[0].imagePath, startsWith('data:image/png;base64,'));
    expect(pack.recipes[0].ingredients.length, greaterThanOrEqualTo(2));
    expect(pack.recipes[1].title, 'Сырники к завтраку');
    expect(pack.recipes[1].ingredients, isNotEmpty);
  });

  test('DocxCookbookImporter parses plain TXT multi-recipe cookbook', () {
    const rawTxt = '''
Овсяноблин с сыром
Ингредиенты:
Овсянка 50 г
Яйцо 2 шт
Сыр твёрдый 30 г
Приготовление:
1. Взбить и обжарить на сковороде.
---
Гречка с индейкой
Ингредиенты:
Гречка 200 г
Филе индейки 400 г
1. Потушить и смешать с крупой.
''';
    final pack = DocxCookbookImporter.parseTextBundle(rawTxt, kSeedProducts);
    expect(pack.recipes.length, 2);
    expect(pack.recipes[0].title, 'Овсяноблин с сыром');
    expect(pack.recipes[1].title, 'Гречка с индейкой');
  });
}
