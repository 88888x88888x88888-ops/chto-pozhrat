import 'dart:io';

import 'package:flutter/services.dart';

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
}
