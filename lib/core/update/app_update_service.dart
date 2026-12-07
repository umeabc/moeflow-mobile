import 'dart:io';

import 'package:dio/dio.dart';

import '../network/http_proxy_config.dart';

/// Build metadata synchronized with `pubspec.yaml`.
class AppBuildInfo {
  static const String currentVersion = '1.0.7';
  static const String githubRepo = 'umeabc/moeflow-mobile';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/$githubRepo/releases/latest';
  static const String releasesPageUrl =
      'https://github.com/$githubRepo/releases';
}

class ReleaseAssetInfo {
  const ReleaseAssetInfo({
    required this.name,
    required this.downloadUrl,
    required this.size,
  });

  final String name;
  final String downloadUrl;
  final int size;

  factory ReleaseAssetInfo.fromJson(Map<String, dynamic> json) {
    return ReleaseAssetInfo(
      name: json['name']?.toString() ?? '',
      downloadUrl: json['browser_download_url']?.toString() ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
    );
  }
}

class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.hasUpdate,
    required this.releaseUrl,
    this.releaseName = '',
    this.releaseNotes = '',
    this.publishedAt = '',
    this.assets = const [],
    this.preferredDownloadUrl = '',
    this.preferredAssetName = '',
  });

  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final bool hasUpdate;
  final String releaseUrl;
  final String releaseName;
  final String releaseNotes;
  final String publishedAt;
  final List<ReleaseAssetInfo> assets;
  final String preferredDownloadUrl;
  final String preferredAssetName;

  /// Normalizes `v1.0.3+20` / `1.0.3` into numeric `[major, minor, patch]`.
  static List<int> parseSemver(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first.split('-').first;
    final parts = cleaned.split('.');
    return [
      for (var i = 0; i < 3; i++)
        i < parts.length ? (int.tryParse(parts[i]) ?? 0) : 0,
    ];
  }

  static bool isNewerVersion(String latest, String current) {
    final a = parseSemver(latest);
    final b = parseSemver(current);
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  static ({String name, String url}) pickPreferredAsset(
    List<ReleaseAssetInfo> assets,
    String fallbackReleaseUrl,
  ) {
    ReleaseAssetInfo? match;
    if (Platform.isWindows) {
      match = assets.where((a) => a.name == 'moeflow-windows-x64-setup.exe').firstOrNull ??
          assets.where((a) => a.name.endsWith('.exe')).firstOrNull ??
          assets.where((a) => a.name.endsWith('.zip')).firstOrNull;
    } else if (Platform.isLinux) {
      match = assets.where((a) => a.name == 'moeflow-linux-x64.tar.gz').firstOrNull ??
          assets.where((a) => a.name.endsWith('.tar.gz')).firstOrNull;
    } else if (Platform.isAndroid) {
      match = assets.where((a) => a.name == 'app-release.apk').firstOrNull ??
          assets.where((a) => a.name.endsWith('.apk')).firstOrNull;
    }
    if (match != null && match.downloadUrl.isNotEmpty) {
      return (name: match.name, url: match.downloadUrl);
    }
    return (name: '', url: fallbackReleaseUrl);
  }
}

class AppUpdateService {
  AppUpdateService({
    Dio? dio,
    HttpProxyConfig httpProxy = HttpProxyConfig.empty,
  })  : _usesCustomDio = dio != null,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 12),
                headers: const {
                  'Accept': 'application/vnd.github+json',
                },
              ),
            ) {
    if (!_usesCustomDio && httpProxy.isEnabled) {
      HttpProxyConfig.configureDio(_dio, httpProxy);
    }
  }

  final Dio _dio;
  final bool _usesCustomDio;

  void updateHttpProxy(HttpProxyConfig config) {
    if (_usesCustomDio) return;
    HttpProxyConfig.configureDio(_dio, config);
  }

  Future<AppUpdateCheckResult> checkForUpdate({
    String currentVersion = AppBuildInfo.currentVersion,
  }) async {
    final resp = await _dio.get<dynamic>(AppBuildInfo.latestReleaseApiUrl);
    final data = Map<String, dynamic>.from(resp.data as Map);
    final tagName = data['tag_name']?.toString() ?? '';
    final latestVersion = tagName.replaceFirst(RegExp(r'^[vV]'), '');
    final releaseUrl = data['html_url']?.toString() ?? AppBuildInfo.releasesPageUrl;
    final rawAssets = data['assets'];
    final assets = rawAssets is List
        ? rawAssets
            .whereType<Map>()
            .map((e) => ReleaseAssetInfo.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <ReleaseAssetInfo>[];

    final preferred = AppUpdateCheckResult.pickPreferredAsset(assets, releaseUrl);
    return AppUpdateCheckResult(
      currentVersion: currentVersion,
      latestVersion: latestVersion.isNotEmpty ? latestVersion : currentVersion,
      tagName: tagName.isNotEmpty ? tagName : 'v$currentVersion',
      hasUpdate: latestVersion.isNotEmpty &&
          AppUpdateCheckResult.isNewerVersion(latestVersion, currentVersion),
      releaseUrl: releaseUrl,
      releaseName: data['name']?.toString() ?? tagName,
      releaseNotes: data['body']?.toString() ?? '',
      publishedAt: data['published_at']?.toString() ?? '',
      assets: assets,
      preferredDownloadUrl: preferred.url,
      preferredAssetName: preferred.name,
    );
  }
}
