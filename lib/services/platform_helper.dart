import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

class PlatformHelper {
  static const _channel = MethodChannel('ru.dimsotis.chto_pozhrat/platform');

  static Future<Directory> resolveAppDataDir() async {
    if (Platform.isAndroid) {
      try {
        final path = await _channel.invokeMethod<String>('getFilesDir');
        if (path != null && path.isNotEmpty) {
          return Directory(path);
        }
      } catch (_) {}
      return Directory.systemTemp;
    }
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return Directory('$appData\\chto_pozhrat');
      }
      final profile = Platform.environment['USERPROFILE'];
      if (profile != null && profile.isNotEmpty) {
        return Directory('$profile\\.chto_pozhrat');
      }
    }
    return Directory.systemTemp;
  }

  static Future<String?> pickAndCopyDishPhoto() async {
    try {
      final picked = await _channel.invokeMethod<String>('pickImage');
      if (picked == null || picked.trim().isEmpty) return null;
      final src = File(picked);
      if (!await src.exists()) return null;

      if (Platform.isAndroid) {
        // MainActivity already copied the image into filesDir/photos
        return src.path;
      }

      final appDir = await resolveAppDataDir();
      final photosDir = Directory(p.join(appDir.path, 'photos'));
      await photosDir.create(recursive: true);
      final ext = p.extension(src.path).isEmpty ? '.jpg' : p.extension(src.path);
      final dest = File(
        p.join(photosDir.path, 'dish_${DateTime.now().millisecondsSinceEpoch}$ext'),
      );
      await src.copy(dest.path);
      return dest.path;
    } catch (_) {
      return null;
    }
  }

  static Future<void> openExternalUrl(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return;
    }
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod('openUrl', {'url': uri.toString()});
      } catch (_) {}
      return;
    }
    if (Platform.isWindows) {
      try {
        await Process.start('cmd', ['/c', 'start', '', uri.toString()]);
      } catch (_) {}
    }
  }

  static Future<void> windowStartDrag() async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod('windowStartDrag');
    } catch (_) {}
  }

  static Future<void> windowMinimize() async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod('windowMinimize');
    } catch (_) {}
  }

  static Future<void> windowToggleMaximize() async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod('windowToggleMaximize');
    } catch (_) {}
  }

  static Future<void> windowClose() async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod('windowClose');
    } catch (_) {}
  }
}
