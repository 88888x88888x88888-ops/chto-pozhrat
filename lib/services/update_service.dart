import 'dart:io';

import 'package:dio/dio.dart';

const String kAppVersion = '1.3.2';
const String kGithubRepo = '88888x88888x88888-ops/chto-pozhrat';
const int kWeeklyUpdateCheckSecs = 7 * 86400;

class AppUpdateInfo {
  final bool available;
  final String currentVersion;
  final String latestVersion;
  final String downloadUrl;
  final String releaseUrl;
  final String? error;

  const AppUpdateInfo({
    required this.available,
    required this.currentVersion,
    required this.latestVersion,
    required this.downloadUrl,
    required this.releaseUrl,
    this.error,
  });
}

class AppUpdateService {
  final Dio _dio;

  AppUpdateService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 12),
                headers: const {
                  'Accept': 'application/vnd.github+json',
                  'User-Agent': 'chto-pozhrat/$kAppVersion',
                },
              ),
            );

  static bool shouldRunWeeklyCheck(int lastCheckSecs, int nowSecs) {
    if (lastCheckSecs <= 0 || nowSecs < lastCheckSecs) return true;
    return (nowSecs - lastCheckSecs) >= kWeeklyUpdateCheckSecs;
  }

  static bool isNewerVersion(String candidate, String current) {
    List<int> parse(String v) => v
        .trim()
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+')
        .first
        .split('-')
        .first
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();

    final a = parse(candidate);
    final b = parse(current);
    final len = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < len; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av != bv) return av > bv;
    }
    return false;
  }

  Future<bool> hasPreferredAutoCheckNetwork() async {
    try {
      final ifaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      if (ifaces.isEmpty) return false;
      if (Platform.isWindows) {
        for (final nic in ifaces) {
          final n = nic.name.toLowerCase();
          final isWifi = n.contains('wi-fi') || n.contains('wifi') || n.contains('wlan');
          final isVpn = n.contains('vpn') ||
              n.contains('wintun') ||
              n.contains('wireguard') ||
              n.contains('tailscale') ||
              n.contains('vethernet');
          if (!isWifi && !isVpn && nic.addresses.isNotEmpty) {
            return true;
          }
        }
        return false;
      }
      // On Android / mobile platforms allow check over active Wi-Fi interface name when detectable
      for (final nic in ifaces) {
        final n = nic.name.toLowerCase();
        if (n.contains('wlan') || n.contains('wifi')) {
          return true;
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<AppUpdateInfo> checkForUpdate() async {
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        'https://api.github.com/repos/$kGithubRepo/releases/latest',
      );
      final data = resp.data ?? const <String, dynamic>{};
      final rawTag = (data['tag_name'] as String?)?.trim() ?? kAppVersion;
      final latest = rawTag.replaceFirst(RegExp(r'^[vV]'), '');
      final htmlUrl = (data['html_url'] as String?) ??
          'https://github.com/$kGithubRepo/releases/latest';

      String dlUrl = htmlUrl;
      final assets = data['assets'];
      if (assets is List) {
        final preferSuffix = Platform.isAndroid ? '.apk' : '.zip';
        for (final item in assets) {
          if (item is Map<String, dynamic>) {
            final name = ((item['name'] as String?) ?? '').toLowerCase();
            final url = item['browser_download_url'] as String?;
            if (name.endsWith(preferSuffix) && url != null && url.isNotEmpty) {
              dlUrl = url;
              break;
            }
          }
        }
      }

      return AppUpdateInfo(
        available: isNewerVersion(latest, kAppVersion),
        currentVersion: kAppVersion,
        latestVersion: latest,
        downloadUrl: dlUrl,
        releaseUrl: htmlUrl,
      );
    } catch (e) {
      return AppUpdateInfo(
        available: false,
        currentVersion: kAppVersion,
        latestVersion: kAppVersion,
        downloadUrl: 'https://github.com/$kGithubRepo/releases',
        releaseUrl: 'https://github.com/$kGithubRepo/releases',
        error: e.toString(),
      );
    }
  }
}
