import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show TargetPlatform, VoidCallback, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'app_update_service.dart';

/// Platform abstraction for the Android-only `renai_campus/app_updater` bridge.
abstract interface class AppUpdaterPlatform {
  bool get isSupported;

  Future<String?> getUpdateCacheDir();

  Future<String?> computeFileSha256(String filePath);

  Future<bool> canRequestPackageInstalls();

  Future<bool> openUnknownSourcesSettings();

  Future<bool> installApk(String filePath);
}

/// Default MethodChannel implementation of [AppUpdaterPlatform].
///
/// Non-Android platforms always return safe fallback values without ever
/// invoking the Android-only MethodChannel.
class MethodChannelAppUpdaterPlatform implements AppUpdaterPlatform {
  const MethodChannelAppUpdaterPlatform();

  static const MethodChannel _channel = MethodChannel(
    'renai_campus/app_updater',
  );

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<String?> getUpdateCacheDir() async {
    if (!isSupported) return null;
    try {
      final path = await _channel.invokeMethod<String>('getUpdateCacheDir');
      final trimmed = path?.trim();
      return (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> computeFileSha256(String filePath) async {
    if (!isSupported || filePath.trim().isEmpty) return null;
    try {
      final hash = await _channel.invokeMethod<String>('computeFileSha256', {
        'filePath': filePath,
      });
      final trimmed = hash?.trim();
      return (trimmed != null && trimmed.isNotEmpty)
          ? trimmed.toLowerCase()
          : null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('canRequestPackageInstalls') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openUnknownSourcesSettings() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('openUnknownSourcesSettings') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> installApk(String filePath) async {
    if (!isSupported || filePath.trim().isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>('installApk', {
            'filePath': filePath,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}

enum AppUpdateDownloadPhase { downloading, verifying }

class AppUpdateDownloadProgress {
  const AppUpdateDownloadProgress({
    required this.phase,
    required this.receivedBytes,
    required this.totalBytes,
    required this.sourceIndex,
    required this.sourceCount,
  });

  final AppUpdateDownloadPhase phase;
  final int receivedBytes;
  final int? totalBytes;

  /// 0-based index into [AppUpdateInfo.apkDownloadUrls].
  final int sourceIndex;
  final int sourceCount;

  double? get fraction {
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    return (receivedBytes / total).clamp(0.0, 1.0);
  }
}

class AppUpdateCancelToken {
  bool _cancelled = false;
  final List<VoidCallback> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final snapshot = List<VoidCallback>.of(_listeners);
    _listeners.clear();
    for (final listener in snapshot) {
      try {
        listener();
      } catch (_) {
        // Keep cancellation cleanup resilient.
      }
    }
  }

  void addListener(VoidCallback listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }
}

enum AppUpdateDownloadOutcome { ready, cancelled, unsupported, failed }

class AppUpdateDownloadResult {
  const AppUpdateDownloadResult({
    required this.outcome,
    this.filePath,
    this.sourceUri,
    this.errorMessage,
  });

  final AppUpdateDownloadOutcome outcome;
  final String? filePath;
  final Uri? sourceUri;
  final String? errorMessage;

  bool get isReady =>
      outcome == AppUpdateDownloadOutcome.ready &&
      filePath != null &&
      filePath!.isNotEmpty;
}

class _CancelledException implements Exception {
  const _CancelledException();
}

/// Streams APK downloads across prioritized HTTPS mirrors, verifies SHA-256
/// through Android native code, and manages residual file cleanup.
class AppUpdateDownloader {
  AppUpdateDownloader({
    AppUpdaterPlatform? platform,
    http.Client? client,
    http.Client Function()? clientFactory,
    Duration requestTimeout = const Duration(seconds: 20),
    Duration chunkTimeout = const Duration(seconds: 30),
  }) : _platform = platform ?? const MethodChannelAppUpdaterPlatform(),
       _sharedClient = client,
       _clientFactory = clientFactory ?? http.Client.new,
       _requestTimeout = requestTimeout,
       _chunkTimeout = chunkTimeout;

  static const int _flushThresholdBytes = 512 * 1024;

  final AppUpdaterPlatform _platform;
  final http.Client? _sharedClient;
  final http.Client Function() _clientFactory;
  final Duration _requestTimeout;
  final Duration _chunkTimeout;

  bool get isSupported => _platform.isSupported;

  Future<bool> canRequestPackageInstalls() =>
      _platform.canRequestPackageInstalls();

  Future<bool> openUnknownSourcesSettings() =>
      _platform.openUnknownSourcesSettings();

  Future<bool> installApk(String filePath) => _platform.installApk(filePath);

  /// Silently removes stale `.apk` and `.part` files inside `cache/updates`.
  Future<void> cleanupResidualFiles() async {
    if (!_platform.isSupported) return;
    try {
      final dirPath = await _platform.getUpdateCacheDir();
      if (dirPath == null || dirPath.isEmpty) return;
      final dir = Directory(dirPath);
      if (!await dir.exists()) return;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final lower = entity.path.toLowerCase();
        if (lower.endsWith('.apk') || lower.endsWith('.part')) {
          await _safeDelete(entity);
        }
      }
    } catch (_) {
      // Cleanup is best-effort and must never surface errors.
    }
  }

  /// Downloads the APK for [info] trying [AppUpdateInfo.apkDownloadUrls] in
  /// order. On SHA-256 mismatch, deletes the `.part` file and moves to the
  /// next mirror.
  Future<AppUpdateDownloadResult> download(
    AppUpdateInfo info, {
    void Function(AppUpdateDownloadProgress progress)? onProgress,
    AppUpdateCancelToken? cancelToken,
  }) async {
    if (!_platform.isSupported) {
      return const AppUpdateDownloadResult(
        outcome: AppUpdateDownloadOutcome.unsupported,
        errorMessage: '当前平台不支持应用内下载安装',
      );
    }
    final urls = info.apkDownloadUrls;
    if (urls.isEmpty) {
      return const AppUpdateDownloadResult(
        outcome: AppUpdateDownloadOutcome.failed,
        errorMessage: '暂无可用的应用内下载地址',
      );
    }
    if (cancelToken?.isCancelled == true) {
      return const AppUpdateDownloadResult(
        outcome: AppUpdateDownloadOutcome.cancelled,
      );
    }

    final cacheDir = await _platform.getUpdateCacheDir();
    if (cacheDir == null || cacheDir.isEmpty) {
      return const AppUpdateDownloadResult(
        outcome: AppUpdateDownloadOutcome.failed,
        errorMessage: '无法访问本地更新缓存目录',
      );
    }

    await cleanupResidualFiles();
    if (cancelToken?.isCancelled == true) {
      return const AppUpdateDownloadResult(
        outcome: AppUpdateDownloadOutcome.cancelled,
      );
    }

    try {
      await Directory(cacheDir).create(recursive: true);
    } catch (_) {
      return const AppUpdateDownloadResult(
        outcome: AppUpdateDownloadOutcome.failed,
        errorMessage: '无法创建本地更新缓存目录',
      );
    }

    final sep = Platform.pathSeparator;
    final baseName = 'update_v${info.latestBuildNumber}';
    final partFile = File('$cacheDir$sep$baseName.apk.part');
    final finalFile = File('$cacheDir$sep$baseName.apk');
    String? lastError;

    for (var i = 0; i < urls.length; i++) {
      if (cancelToken?.isCancelled == true) {
        await _safeDelete(partFile);
        return const AppUpdateDownloadResult(
          outcome: AppUpdateDownloadOutcome.cancelled,
        );
      }

      final uri = Uri.tryParse(urls[i]);
      if (uri == null ||
          uri.scheme.toLowerCase() != 'https' ||
          uri.host.isEmpty) {
        lastError = '下载地址无效';
        continue;
      }

      await _safeDelete(partFile);

      try {
        final received = await _downloadSingleSource(
          uri: uri,
          partFile: partFile,
          fallbackSizeBytes: info.apkSizeBytes,
          sourceIndex: i,
          sourceCount: urls.length,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );

        if (cancelToken?.isCancelled == true) {
          await _safeDelete(partFile);
          return const AppUpdateDownloadResult(
            outcome: AppUpdateDownloadOutcome.cancelled,
          );
        }

        final expectedSha256 = info.apkSha256?.trim().toLowerCase();
        if (expectedSha256 != null && expectedSha256.isNotEmpty) {
          onProgress?.call(
            AppUpdateDownloadProgress(
              phase: AppUpdateDownloadPhase.verifying,
              receivedBytes: received,
              totalBytes: received,
              sourceIndex: i,
              sourceCount: urls.length,
            ),
          );
          final actualSha256 = await _platform.computeFileSha256(partFile.path);
          if (cancelToken?.isCancelled == true) {
            await _safeDelete(partFile);
            return const AppUpdateDownloadResult(
              outcome: AppUpdateDownloadOutcome.cancelled,
            );
          }
          if (actualSha256 == null ||
              actualSha256.trim().toLowerCase() != expectedSha256) {
            await _safeDelete(partFile);
            lastError = '安装包 SHA-256 完整性校验失败';
            continue;
          }
        }

        await _safeDelete(finalFile);
        await partFile.rename(finalFile.path);
        return AppUpdateDownloadResult(
          outcome: AppUpdateDownloadOutcome.ready,
          filePath: finalFile.path,
          sourceUri: uri,
        );
      } on _CancelledException {
        await _safeDelete(partFile);
        return const AppUpdateDownloadResult(
          outcome: AppUpdateDownloadOutcome.cancelled,
        );
      } on TimeoutException {
        await _safeDelete(partFile);
        lastError = '下载超时，请检查网络或改用浏览器下载';
      } on _SourceDownloadException catch (e) {
        await _safeDelete(partFile);
        lastError = e.message;
      } catch (_) {
        await _safeDelete(partFile);
        lastError = '下载失败，请稍后重试或改用浏览器下载';
      }
    }

    await _safeDelete(partFile);
    return AppUpdateDownloadResult(
      outcome: AppUpdateDownloadOutcome.failed,
      errorMessage: lastError ?? '所有下载源均不可用，请改用浏览器下载',
    );
  }

  Future<int> _downloadSingleSource({
    required Uri uri,
    required File partFile,
    required int? fallbackSizeBytes,
    required int sourceIndex,
    required int sourceCount,
    required void Function(AppUpdateDownloadProgress progress)? onProgress,
    required AppUpdateCancelToken? cancelToken,
  }) async {
    final ownsClient = _sharedClient == null;
    final client = _sharedClient ?? _clientFactory();
    IOSink? sink;
    StreamSubscription<List<int>>? subscription;
    VoidCallback? cancelListener;

    try {
      if (cancelToken?.isCancelled == true) {
        throw const _CancelledException();
      }

      if (ownsClient && cancelToken != null) {
        cancelListener = () {
          try {
            client.close();
          } catch (_) {}
        };
        cancelToken.addListener(cancelListener);
      }

      final request = http.Request('GET', uri)
        ..followRedirects = true
        ..maxRedirects = 5
        ..headers['Cache-Control'] = 'no-cache';

      final response = await client.send(request).timeout(_requestTimeout);
      if (cancelToken?.isCancelled == true) {
        throw const _CancelledException();
      }
      if (response.statusCode != 200) {
        throw _SourceDownloadException('下载源返回异常状态（HTTP ${response.statusCode}）');
      }

      final headerLength = response.contentLength;
      final totalBytes = (headerLength != null && headerLength > 0)
          ? headerLength
          : (fallbackSizeBytes != null && fallbackSizeBytes > 0
                ? fallbackSizeBytes
                : null);

      onProgress?.call(
        AppUpdateDownloadProgress(
          phase: AppUpdateDownloadPhase.downloading,
          receivedBytes: 0,
          totalBytes: totalBytes,
          sourceIndex: sourceIndex,
          sourceCount: sourceCount,
        ),
      );

      sink = partFile.openWrite(mode: FileMode.writeOnly);
      var receivedBytes = 0;
      var pendingFlushBytes = 0;
      final completer = Completer<void>();

      void finishWithError(Object error) {
        if (!completer.isCompleted) {
          completer.completeError(error);
        }
      }

      VoidCallback? streamCancelListener;
      if (cancelToken != null) {
        streamCancelListener = () {
          unawaited(subscription?.cancel());
          finishWithError(const _CancelledException());
        };
        cancelToken.addListener(streamCancelListener);
      }

      try {
        subscription = response.stream
            .timeout(_chunkTimeout)
            .listen(
              (chunk) {
                if (cancelToken?.isCancelled == true) {
                  unawaited(subscription?.cancel());
                  finishWithError(const _CancelledException());
                  return;
                }
                if (chunk.isEmpty) return;
                sink!.add(chunk);
                receivedBytes += chunk.length;
                pendingFlushBytes += chunk.length;
                onProgress?.call(
                  AppUpdateDownloadProgress(
                    phase: AppUpdateDownloadPhase.downloading,
                    receivedBytes: receivedBytes,
                    totalBytes: totalBytes,
                    sourceIndex: sourceIndex,
                    sourceCount: sourceCount,
                  ),
                );
                if (pendingFlushBytes >= _flushThresholdBytes) {
                  pendingFlushBytes = 0;
                  subscription?.pause(sink.flush());
                }
              },
              onError: (Object error, StackTrace _) {
                if (cancelToken?.isCancelled == true) {
                  finishWithError(const _CancelledException());
                } else {
                  finishWithError(error);
                }
              },
              onDone: () {
                if (!completer.isCompleted) {
                  if (cancelToken?.isCancelled == true) {
                    completer.completeError(const _CancelledException());
                  } else {
                    completer.complete();
                  }
                }
              },
              cancelOnError: true,
            );

        await completer.future;
      } finally {
        if (streamCancelListener != null) {
          cancelToken?.removeListener(streamCancelListener);
        }
        await subscription?.cancel();
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (cancelToken?.isCancelled == true) {
        throw const _CancelledException();
      }
      if (receivedBytes <= 0) {
        throw const _SourceDownloadException('下载到的安装包为空');
      }
      final encoding = response.headers['content-encoding']
          ?.trim()
          .toLowerCase();
      final isUncompressed =
          encoding == null || encoding.isEmpty || encoding == 'identity';
      if (isUncompressed &&
          headerLength != null &&
          headerLength > 0 &&
          receivedBytes != headerLength) {
        throw const _SourceDownloadException('安装包下载不完整');
      }
      return receivedBytes;
    } finally {
      if (cancelListener != null) {
        cancelToken?.removeListener(cancelListener);
      }
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
      if (ownsClient) {
        try {
          client.close();
        } catch (_) {}
      }
    }
  }

  static Future<void> _safeDelete(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore cleanup errors.
    }
  }
}

class _SourceDownloadException implements Exception {
  const _SourceDownloadException(this.message);
  final String message;
}
