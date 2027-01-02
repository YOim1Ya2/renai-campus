import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum ClassReminderAlertMode {
  soundVibrate('sound_vibrate', '响铃与震动'),
  vibrateOnly('vibrate_only', '仅震动'),
  silent('silent', '静音横幅');

  const ClassReminderAlertMode(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static ClassReminderAlertMode fromWire(Object? raw) {
    for (final mode in values) {
      if (mode.wireValue == raw) return mode;
    }
    return ClassReminderAlertMode.soundVibrate;
  }
}

enum TestNotificationResult { sent, notificationsDisabled, unsupported, failed }

class NextClassReminder {
  const NextClassReminder({
    required this.courseName,
    required this.triggerAtMillis,
    required this.triggerText,
    required this.classTime,
    required this.room,
    this.concurrentCount = 1,
  });

  final String courseName;
  final int triggerAtMillis;
  final String triggerText;
  final String classTime;
  final String room;
  final int concurrentCount;

  String get previewHeadline {
    final buffer = StringBuffer('$triggerText 提醒 · $courseName');
    if (room.isNotEmpty) {
      buffer.write(' · $room');
    }
    if (concurrentCount > 1) {
      buffer.write(' 等 $concurrentCount 门');
    }
    return buffer.toString();
  }

  factory NextClassReminder.fromMap(Map<Object?, Object?> map) {
    return NextClassReminder(
      courseName: '${map['courseName'] ?? ''}'.trim(),
      triggerAtMillis: (map['triggerAtMillis'] as num?)?.toInt() ?? 0,
      triggerText: '${map['triggerText'] ?? ''}'.trim(),
      classTime: '${map['classTime'] ?? ''}'.trim(),
      room: '${map['room'] ?? ''}'.trim(),
      concurrentCount: ((map['concurrentCount'] as num?)?.toInt() ?? 1)
          .clamp(1, 99),
    );
  }
}

class ClassReminderStatus {
  const ClassReminderStatus({
    required this.enabled,
    required this.leadMinutes,
    required this.alertMode,
    required this.notificationsEnabled,
    required this.isIgnoringBatteryOptimizations,
    this.nextReminder,
    this.supported = true,
  });

  const ClassReminderStatus.unsupported()
    : enabled = false,
      leadMinutes = ClassReminderService.defaultLeadMinutes,
      alertMode = ClassReminderAlertMode.soundVibrate,
      notificationsEnabled = false,
      isIgnoringBatteryOptimizations = false,
      nextReminder = null,
      supported = false;

  const ClassReminderStatus.fallback()
    : enabled = false,
      leadMinutes = ClassReminderService.defaultLeadMinutes,
      alertMode = ClassReminderAlertMode.soundVibrate,
      notificationsEnabled = false,
      isIgnoringBatteryOptimizations = false,
      nextReminder = null,
      supported = true;

  final bool enabled;
  final int leadMinutes;
  final ClassReminderAlertMode alertMode;
  final bool notificationsEnabled;
  final bool isIgnoringBatteryOptimizations;
  final NextClassReminder? nextReminder;
  final bool supported;

  factory ClassReminderStatus.fromMap(Map<Object?, Object?> map) {
    final rawLead =
        (map['leadMinutes'] as num?)?.toInt() ??
        ClassReminderService.defaultLeadMinutes;
    final leadMinutes = ClassReminderService.leadMinuteOptions.contains(rawLead)
        ? rawLead
        : ClassReminderService.defaultLeadMinutes;
    final rawNext = map['nextReminder'];
    final nextReminder = rawNext is Map<Object?, Object?>
        ? NextClassReminder.fromMap(rawNext)
        : null;
    return ClassReminderStatus(
      enabled: map['enabled'] == true,
      leadMinutes: leadMinutes,
      alertMode: ClassReminderAlertMode.fromWire(map['alertMode']),
      notificationsEnabled: map['notificationsEnabled'] == true,
      isIgnoringBatteryOptimizations:
          map['isIgnoringBatteryOptimizations'] == true,
      nextReminder: nextReminder,
      supported: true,
    );
  }
}

/// Lightweight MethodChannel bridge to the Android native class reminder module
/// (`renai_campus/class_reminder`). Degrades safely on non-Android platforms.
class ClassReminderService {
  const ClassReminderService({this.enabled = true});

  static const channel = MethodChannel('renai_campus/class_reminder');
  static const defaultLeadMinutes = 15;
  static const leadMinuteOptions = <int>[5, 10, 15, 20, 30];

  final bool enabled;

  bool get _isSupported =>
      enabled && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<ClassReminderStatus> getStatus() async {
    if (!_isSupported) return const ClassReminderStatus.unsupported();
    try {
      final raw = await channel.invokeMethod<Map<Object?, Object?>>(
        'getStatus',
      );
      if (raw == null) return const ClassReminderStatus.fallback();
      return ClassReminderStatus.fromMap(raw);
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'ClassReminderService.getStatus skipped (${error.runtimeType})',
        );
      }
      return const ClassReminderStatus.fallback();
    }
  }

  Future<ClassReminderStatus?> updateSettings({
    bool? enabled,
    int? leadMinutes,
    ClassReminderAlertMode? alertMode,
  }) async {
    if (!_isSupported) return null;
    try {
      final args = <String, Object?>{
        'enabled': ?enabled,
        'leadMinutes': ?leadMinutes,
        'alertMode': ?alertMode?.wireValue,
      };
      final raw = await channel.invokeMethod<Map<Object?, Object?>>(
        'updateSettings',
        args,
      );
      if (raw == null) return null;
      return ClassReminderStatus.fromMap(raw);
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'ClassReminderService.updateSettings failed (${error.runtimeType})',
        );
      }
      return null;
    }
  }

  Future<bool> reschedule() async {
    if (!_isSupported) return false;
    try {
      return await channel.invokeMethod<bool>('reschedule') ?? false;
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'ClassReminderService.reschedule skipped (${error.runtimeType})',
        );
      }
      return false;
    }
  }

  Future<TestNotificationResult> sendTestNotification() async {
    if (!_isSupported) return TestNotificationResult.unsupported;
    try {
      final ok =
          await channel.invokeMethod<bool>('sendTestNotification') ?? false;
      return ok ? TestNotificationResult.sent : TestNotificationResult.failed;
    } on PlatformException catch (error) {
      if (error.code == 'notifications_disabled') {
        return TestNotificationResult.notificationsDisabled;
      }
      return TestNotificationResult.failed;
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'ClassReminderService.sendTestNotification failed (${error.runtimeType})',
        );
      }
      return TestNotificationResult.failed;
    }
  }

  Future<bool> requestNotificationPermission() async {
    if (!_isSupported) return false;
    try {
      return await channel.invokeMethod<bool>(
            'requestNotificationPermission',
          ) ??
          false;
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'ClassReminderService.requestNotificationPermission failed (${error.runtimeType})',
        );
      }
      return false;
    }
  }

  Future<bool> openNotificationSettings() async {
    if (!_isSupported) return false;
    try {
      return await channel.invokeMethod<bool>('openNotificationSettings') ??
          false;
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'ClassReminderService.openNotificationSettings failed (${error.runtimeType})',
        );
      }
      return false;
    }
  }

  Future<bool> requestIgnoreBatteryOptimizations() async {
    if (!_isSupported) return false;
    try {
      return await channel.invokeMethod<bool>(
            'requestIgnoreBatteryOptimizations',
          ) ??
          false;
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'ClassReminderService.requestIgnoreBatteryOptimizations failed (${error.runtimeType})',
        );
      }
      return false;
    }
  }
}
