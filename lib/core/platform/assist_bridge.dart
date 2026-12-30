import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef AssistStatus = ({
  bool accessibilityEnabled,
  bool serviceConnected,
  bool adSkipEnabled,
  int skipCount,
  List<String> whitelistPackages,
  bool isIgnoringBatteryOptimizations,
});

extension AssistReadiness on AssistStatus {
  bool get isReady => accessibilityEnabled && serviceConnected;
}

typedef AssistApp = ({
  String packageName,
  String appName,
  bool isWhitelisted,
  bool isForcedProtected,
});
typedef WaterLaunch = ({String status, String? taskId});
typedef WaterLinkCaptureStart = ({String status, String? phase});
typedef WaterLinkCaptureResult = ({
  String status,
  bool saved,
  String? target,
  String? reason,
  String? phase,
  bool jwtExpParsed,
});
typedef WaterTask = ({
  String taskId,
  String status,
  String step,
  String? outcome,
});

class AssistException implements Exception {
  const AssistException([this.message = '操作失败，请稍后重试']);
  final String message;
  static const unsupported = AssistException('当前版本暂不支持');
}

class AssistBridge {
  const AssistBridge({
    this.channel = const MethodChannel('renai_campus/assist_module'),
  });
  final MethodChannel channel;

  Future<T> _call<T>(String method, [Map<String, Object>? args]) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      throw AssistException.unsupported;
    }
    try {
      final value = await channel.invokeMethod<Object?>(method, args);
      if (value is T) return value;
      throw const AssistException();
    } on MissingPluginException {
      throw AssistException.unsupported;
    } on PlatformException {
      throw const AssistException();
    }
  }

  Future<AssistStatus> getStatus() async {
    final data = await _call<Map>('getStatus');
    final ignoring = data['isIgnoringBatteryOptimizations'];
    if (data
        case {
          'accessibilityEnabled': bool enabled,
          'serviceConnected': bool connected,
          'adSkipEnabled': bool skip,
          'skipCount': int count,
          'whitelistPackages': List packages,
        }
        when packages.every((p) => p is String) &&
            (ignoring == null || ignoring is bool)) {
      return (
        accessibilityEnabled: enabled,
        serviceConnected: connected,
        adSkipEnabled: skip,
        skipCount: count,
        whitelistPackages: List<String>.unmodifiable(packages),
        isIgnoringBatteryOptimizations: ignoring == true,
      );
    }
    throw const AssistException();
  }

  Future<bool> openAccessibilitySettings() =>
      _call('openAccessibilitySettings');
  Future<bool> openAppDetailsSettings() => _call('openAppDetailsSettings');
  Future<bool> requestIgnoreBatteryOptimizations() =>
      _call('requestIgnoreBatteryOptimizations');
  Future<bool> setAdSkipEnabled(bool enabled) =>
      _call('setAdSkipEnabled', {'enabled': enabled});
  Future<bool> setWhitelistPackages(List<String> packages) =>
      _call('setWhitelistPackages', {'packages': packages});

  Future<List<AssistApp>> getInstalledApps() async {
    final rows = await _call<List>('getInstalledApps');
    return List<AssistApp>.unmodifiable([
      for (final row in rows)
        if (row case {
          'packageName': String package,
          'appName': String name,
          'isWhitelisted': bool checked,
        })
          (
            packageName: package,
            appName: name,
            isWhitelisted: checked,
            isForcedProtected: row['isForcedProtected'] == true,
          )
        else
          throw const AssistException(),
    ]);
  }

  Future<WaterLaunch> launchWaterCode({
    required bool autoTapAcquire,
    required bool bypassAssist,
  }) async {
    final data = await _call<Map>('launchWaterCode', {
      'autoTapAcquire': autoTapAcquire,
      'bypassAssist': bypassAssist,
    });
    final id = data['taskId'];
    if (data case {'status': String status}) {
      return (
        status: status,
        taskId: id is String && id.trim().isNotEmpty && id.length <= 128
            ? id
            : null,
      );
    }
    throw const AssistException();
  }

  Future<WaterTask> getWaterCodeTaskStatus(String taskId) async {
    final data = await _call<Map>('getWaterCodeTaskStatus', {'taskId': taskId});
    final outcome = data['outcome'];
    if (data case {
      'taskId': String id,
      'status': String status,
      'step': String step,
    }) {
      return (
        taskId: id,
        status: status,
        step: step,
        outcome: outcome is String ? outcome : null,
      );
    }
    throw const AssistException();
  }

  Future<bool> cancelWaterCode(String taskId) =>
      _call('cancelWaterCode', {'taskId': taskId});

  Future<WaterLinkCaptureStart> startWaterLinkCapture() async {
    final data = await _call<Map>('startWaterLinkCapture');
    final phase = data['phase'];
    if (data case {'status': String status}) {
      return (status: status, phase: phase is String ? phase : null);
    }
    throw const AssistException();
  }

  Future<WaterLinkCaptureResult> consumeCapturedWaterLink({
    bool onlyIfPending = true,
  }) async {
    final data = await _call<Map>('consumeCapturedWaterLink', {
      'onlyIfPending': onlyIfPending,
    });
    if (data case {'status': String status}) {
      return (
        status: status,
        saved: data['saved'] == true,
        target: data['target'] is String ? data['target'] as String : null,
        reason: data['reason'] is String ? data['reason'] as String : null,
        phase: data['phase'] is String ? data['phase'] as String : null,
        jwtExpParsed: data['jwtExpParsed'] == true,
      );
    }
    throw const AssistException();
  }

  Future<bool> cancelWaterLinkCapture() => _call('cancelWaterLinkCapture');
}
