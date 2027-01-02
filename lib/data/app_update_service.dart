import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_update_downloader.dart';

export 'app_update_downloader.dart';

/// Current installed app version metadata.
class AppVersionInfo {
  const AppVersionInfo({required this.versionName, required this.buildNumber});

  static const AppVersionInfo fallback = AppVersionInfo(
    versionName: '1.0.0',
    buildNumber: 1,
  );

  final String versionName;
  final int buildNumber;

  @override
  bool operator ==(Object other) =>
      other is AppVersionInfo &&
      other.versionName == versionName &&
      other.buildNumber == buildNumber;

  @override
  int get hashCode => Object.hash(versionName, buildNumber);
}

/// Parsed metadata from remote `version.json`.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.minSupportedBuildNumber,
    required this.releaseNotes,
    required this.downloadUrl,
    this.apkDownloadUrls = const [],
    this.apkSha256,
    this.apkSizeBytes,
    this.updatedAt,
  });

  final String latestVersion;
  final int latestBuildNumber;
  final int minSupportedBuildNumber;
  final List<String> releaseNotes;
  final String downloadUrl;

  /// Optional prioritized HTTPS direct APK download mirrors for Android in-app
  /// updates. Empty when absent or when no valid HTTPS URLs are present.
  final List<String> apkDownloadUrls;

  /// Optional 64-char lowercase SHA-256 checksum for the APK.
  final String? apkSha256;

  /// Optional APK file size in bytes (fallback when HTTP `Content-Length` is
  /// absent).
  final int? apkSizeBytes;
  final String? updatedAt;

  Uri get downloadUri => Uri.parse(downloadUrl);

  bool get hasInAppDownloadUrls => apkDownloadUrls.isNotEmpty;

  /// Parses and validates a `version.json` payload. Returns `null` when
  /// required fields are missing, malformed, or `downloadUrl` is not `https://`.
  static AppUpdateInfo? tryParseJson(String rawBody) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } catch (_) {
      return null;
    }
    if (decoded is! Map) return null;

    final rawVersion = decoded['latestVersion'];
    final version = rawVersion is String ? rawVersion.trim() : '';
    if (version.isEmpty) return null;

    final buildNumber = _parsePositiveInt(decoded['latestBuildNumber']);
    if (buildNumber == null) return null;

    final minSupported =
        _parsePositiveInt(decoded['minSupportedBuildNumber']) ?? 1;

    final rawDownloadUrl = decoded['downloadUrl'];
    final downloadUrl = rawDownloadUrl is String ? rawDownloadUrl.trim() : '';
    if (!_isSafeHttpsUrl(downloadUrl)) return null;

    final notes = _parseReleaseNotes(decoded['releaseNotes']);
    final apkDownloadUrls = _parseApkDownloadUrls(decoded['apkDownloadUrls']);
    final apkSha256 = _parseOptionalSha256(decoded['apkSha256']);
    final apkSizeBytes = _parsePositiveInt(decoded['apkSizeBytes']);

    final rawUpdatedAt = decoded['updatedAt'];
    final updatedAt = rawUpdatedAt is String && rawUpdatedAt.trim().isNotEmpty
        ? rawUpdatedAt.trim()
        : null;

    return AppUpdateInfo(
      latestVersion: version,
      latestBuildNumber: buildNumber,
      minSupportedBuildNumber: minSupported,
      releaseNotes: List<String>.unmodifiable(notes),
      downloadUrl: downloadUrl,
      apkDownloadUrls: apkDownloadUrls,
      apkSha256: apkSha256,
      apkSizeBytes: apkSizeBytes,
      updatedAt: updatedAt,
    );
  }

  static int? _parsePositiveInt(Object? raw) {
    if (raw is int && raw > 0) return raw;
    return null;
  }

  static bool _isSafeHttpsUrl(String raw) {
    if (raw.isEmpty) return false;
    final uri = Uri.tryParse(raw);
    if (uri == null) return false;
    return uri.scheme.toLowerCase() == 'https' && uri.host.isNotEmpty;
  }

  static List<String> _parseApkDownloadUrls(Object? raw) {
    if (raw is! List) return const [];
    final seen = <String>{};
    final result = <String>[];
    for (final item in raw) {
      if (item is! String) continue;
      final trimmed = item.trim();
      if (!_isSafeHttpsUrl(trimmed)) continue;
      if (seen.add(trimmed)) {
        result.add(trimmed);
      }
    }
    return List<String>.unmodifiable(result);
  }

  static String? _parseOptionalSha256(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim().toLowerCase();
    return trimmed.isEmpty ? null : trimmed;
  }

  static List<String> _parseReleaseNotes(Object? raw) {
    if (raw is List) {
      return [
        for (final item in raw)
          if (item is String && item.trim().isNotEmpty) item.trim(),
      ];
    }
    if (raw is String) {
      return [
        for (final line in raw.split(RegExp(r'\r?\n')))
          if (line.trim().isNotEmpty) line.trim(),
      ];
    }
    return const [];
  }
}

enum AppUpdateStatus {
  /// A newer version is available and should be shown to the user.
  updateAvailable,

  /// Installed build is already equal to or newer than remote metadata.
  upToDate,

  /// A newer version exists, but the user previously ignored this build in
  /// silent startup checks.
  ignored,

  /// Remote metadata could not be fetched or validated (e.g. 404, offline,
  /// timeout, malformed JSON, or non-https download URL).
  unavailable,
}

class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.status,
    required this.currentVersion,
    this.remoteInfo,
    this.sourceUri,
  });

  final AppUpdateStatus status;
  final AppVersionInfo currentVersion;
  final AppUpdateInfo? remoteInfo;
  final Uri? sourceUri;

  bool get hasUpdate =>
      status == AppUpdateStatus.updateAvailable && remoteInfo != null;
}

typedef AppVersionProvider = Future<AppVersionInfo> Function();

/// Lightweight read-only bridge to Android `PackageManager` for current
/// `versionName` and `versionCode`, with safe fallback for tests and non-Android.
class AppVersionReader {
  static const MethodChannel _channel = MethodChannel('renai_campus/app_info');

  static AppVersionInfo? _cached;

  @visibleForTesting
  static void resetCacheForTesting() {
    _cached = null;
  }

  static Future<AppVersionInfo> read() async {
    final existing = _cached;
    if (existing != null) return existing;

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return AppVersionInfo.fallback;
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getAppVersion',
      );
      if (raw == null) return AppVersionInfo.fallback;
      final name = (raw['versionName'] as String?)?.trim() ?? '';
      final rawBuild = raw['buildNumber'];
      final build = rawBuild is int
          ? rawBuild
          : (rawBuild is num ? rawBuild.toInt() : null);
      if (name.isEmpty || build == null || build <= 0) {
        return AppVersionInfo.fallback;
      }
      final info = AppVersionInfo(versionName: name, buildNumber: build);
      _cached = info;
      return info;
    } on MissingPluginException {
      return AppVersionInfo.fallback;
    } on PlatformException {
      return AppVersionInfo.fallback;
    } catch (_) {
      return AppVersionInfo.fallback;
    }
  }
}

/// Checks static `version.json` over prioritized HTTPS endpoints with fallback.
class AppUpdateService {
  AppUpdateService({
    http.Client? client,
    List<Uri>? endpoints,
    Duration timeout = const Duration(seconds: 6),
    AppVersionProvider? versionProvider,
    SharedPreferences? prefs,
    AppUpdateDownloader? downloader,
  }) : _client = client,
       _endpoints = endpoints ?? defaultEndpoints,
       _timeout = timeout,
       _versionProvider = versionProvider ?? AppVersionReader.read,
       _prefs = prefs,
       _downloader = downloader;

  static const String ignoredBuildKey = 'app_update_ignored_build_number';

  static final List<Uri> _builtinEndpoints = List<Uri>.unmodifiable([
    // 预留自有官网 version.json 直链位：未来接入自有域名时置于最前，保留下方双回退。
    // Uri.parse('https://example.com/version.json'),
    Uri.parse(
      'https://cdn.jsdelivr.net/gh/YOim1Ya2/renai-campus@main/version.json',
    ),
    Uri.parse(
      'https://raw.githubusercontent.com/YOim1Ya2/renai-campus/main/version.json',
    ),
  ]);

  static final List<Uri> defaultEndpoints = resolveDefaultEndpoints(
    overrideUrl: const String.fromEnvironment('UPDATE_MANIFEST_URL'),
  );

  @visibleForTesting
  static List<Uri> resolveDefaultEndpoints({String overrideUrl = ''}) {
    final trimmed = overrideUrl.trim();
    if (trimmed.isEmpty) return _builtinEndpoints;
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty) {
      return _builtinEndpoints;
    }
    return List<Uri>.unmodifiable([
      uri,
      for (final endpoint in _builtinEndpoints)
        if (endpoint != uri) endpoint,
    ]);
  }

  final http.Client? _client;
  final List<Uri> _endpoints;
  final Duration _timeout;
  final AppVersionProvider _versionProvider;
  final SharedPreferences? _prefs;
  AppUpdateDownloader? _downloader;

  AppUpdateDownloader get downloader => _downloader ??= AppUpdateDownloader();

  Future<void> cleanupResidualFiles() => downloader.cleanupResidualFiles();

  Future<AppVersionInfo> getCurrentVersion() async {
    try {
      return await _versionProvider();
    } catch (_) {
      return AppVersionInfo.fallback;
    }
  }

  Future<SharedPreferences?> _resolvePrefs() async {
    if (_prefs != null) return _prefs;
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<int?> getIgnoredBuildNumber() async {
    final prefs = await _resolvePrefs();
    return prefs?.getInt(ignoredBuildKey);
  }

  Future<void> ignoreBuildNumber(int buildNumber) async {
    if (buildNumber <= 0) return;
    final prefs = await _resolvePrefs();
    await prefs?.setInt(ignoredBuildKey, buildNumber);
  }

  Future<void> clearIgnoredBuildNumber() async {
    final prefs = await _resolvePrefs();
    await prefs?.remove(ignoredBuildKey);
  }

  /// Checks remote endpoints in order. When [silent] is `true`, a build number
  /// previously ignored by the user is reported as [AppUpdateStatus.ignored].
  /// Manual checks (`silent: false`) bypass the ignored build filter.
  Future<AppUpdateCheckResult> checkForUpdate({bool silent = false}) async {
    if (silent) {
      unawaited(cleanupResidualFiles());
    }
    final current = await getCurrentVersion();
    final ownsClient = _client == null;
    final client = _client ?? http.Client();
    try {
      for (final uri in _endpoints) {
        final remote = await _fetchFromEndpoint(client, uri);
        if (remote == null) continue;

        if (remote.latestBuildNumber <= current.buildNumber) {
          return AppUpdateCheckResult(
            status: AppUpdateStatus.upToDate,
            currentVersion: current,
            remoteInfo: remote,
            sourceUri: uri,
          );
        }

        if (silent) {
          final ignored = await getIgnoredBuildNumber();
          if (ignored == remote.latestBuildNumber) {
            return AppUpdateCheckResult(
              status: AppUpdateStatus.ignored,
              currentVersion: current,
              remoteInfo: remote,
              sourceUri: uri,
            );
          }
        }

        return AppUpdateCheckResult(
          status: AppUpdateStatus.updateAvailable,
          currentVersion: current,
          remoteInfo: remote,
          sourceUri: uri,
        );
      }
      return AppUpdateCheckResult(
        status: AppUpdateStatus.unavailable,
        currentVersion: current,
      );
    } catch (_) {
      return AppUpdateCheckResult(
        status: AppUpdateStatus.unavailable,
        currentVersion: current,
      );
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
  }

  Future<AppUpdateInfo?> _fetchFromEndpoint(
    http.Client client,
    Uri uri,
  ) async {
    try {
      final response = await client
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'Cache-Control': 'no-cache',
            },
          )
          .timeout(_timeout);
      if (response.statusCode != 200) return null;
      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      return AppUpdateInfo.tryParseJson(body);
    } catch (_) {
      return null;
    }
  }
}
