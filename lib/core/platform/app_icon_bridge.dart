import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Built-in launcher icon presets backed by Android `<activity-alias>` entries.
enum AppIconPreset {
  defaultIcon(
    key: 'default',
    label: '默认图标',
    assetPath: 'assets/icons/app_icons/preset_1.png',
  ),
  classic(
    key: 'classic',
    label: '经典图标',
    assetPath: 'assets/icons/app_icons/classic.png',
  ),
  preset2(
    key: 'preset_2',
    label: '预设二',
    assetPath: 'assets/icons/app_icons/preset_2.png',
  ),
  preset3(
    key: 'preset_3',
    label: '预设三',
    assetPath: 'assets/icons/app_icons/preset_3.png',
  );

  const AppIconPreset({
    required this.key,
    required this.label,
    required this.assetPath,
  });

  final String key;
  final String label;
  final String assetPath;

  /// Resolves a native icon key to a preset, falling back to [defaultIcon]
  /// for unknown, empty, or null values.
  static AppIconPreset fromKey(String? raw) {
    final normalized = raw?.trim();
    if (normalized == null || normalized.isEmpty) {
      return AppIconPreset.defaultIcon;
    }
    for (final preset in AppIconPreset.values) {
      if (preset.key == normalized) {
        return preset;
      }
    }
    return AppIconPreset.defaultIcon;
  }
}

/// Structured reason code returned by native `createCustomShortcut`.
enum CustomShortcutPinReason {
  requested,
  unsupported,
  rejected,
  decodeFailed,
  exception,
  failed;

  static CustomShortcutPinReason fromCode(String? raw) {
    return switch (raw?.trim()) {
      'requested' => CustomShortcutPinReason.requested,
      'unsupported' => CustomShortcutPinReason.unsupported,
      'rejected' => CustomShortcutPinReason.rejected,
      'decode_failed' || 'invalid_image' => CustomShortcutPinReason.decodeFailed,
      'exception' => CustomShortcutPinReason.exception,
      _ => CustomShortcutPinReason.failed,
    };
  }
}

/// Structured outcome of requesting the launcher to pin a custom photo shortcut.
@immutable
class CustomShortcutPinOutcome {
  const CustomShortcutPinOutcome({
    required this.ok,
    required this.reason,
    this.message,
  });

  const CustomShortcutPinOutcome.requested()
    : ok = true,
      reason = CustomShortcutPinReason.requested,
      message = null;

  final bool ok;
  final CustomShortcutPinReason reason;
  final String? message;

  static CustomShortcutPinOutcome fromNative(Object? raw) {
    if (raw is Map) {
      final ok = raw['ok'] == true;
      final reasonRaw = raw['reason']?.toString();
      final msgRaw = raw['message']?.toString().trim();
      final reason = CustomShortcutPinReason.fromCode(
        reasonRaw ?? (ok ? 'requested' : 'failed'),
      );
      return CustomShortcutPinOutcome(
        ok: ok,
        reason: reason,
        message: (msgRaw == null || msgRaw.isEmpty) ? null : msgRaw,
      );
    }
    if (raw is String) {
      final reason = CustomShortcutPinReason.fromCode(raw);
      return CustomShortcutPinOutcome(
        ok: reason == CustomShortcutPinReason.requested,
        reason: reason,
      );
    }
    return const CustomShortcutPinOutcome(
      ok: false,
      reason: CustomShortcutPinReason.failed,
    );
  }

  String get displayMessage {
    if (ok) {
      return '已向系统发起添加，请前往桌面最后一页查看；若未出现，请确认系统未开启「锁定桌面布局」且「桌面快捷方式」权限为「允许」。';
    }
    final detail = message?.trim();
    if (detail != null && detail.isNotEmpty) {
      return detail;
    }
    return switch (reason) {
      CustomShortcutPinReason.requested =>
        '已向系统发起添加，请前往桌面最后一页查看；若未出现，请确认系统未开启「锁定桌面布局」且「桌面快捷方式」权限为「允许」。',
      CustomShortcutPinReason.unsupported =>
        '当前系统桌面不支持直接创建快捷方式，请检查系统桌面设置或前往权限页确认。',
      CustomShortcutPinReason.rejected =>
        '系统桌面拒绝了快捷方式添加请求，请确认未开启「锁定桌面布局」且「桌面快捷方式」权限为「允许」。',
      CustomShortcutPinReason.decodeFailed =>
        '所选图片缓存已失效或无法解码，请重新从相册选择一张图片。',
      CustomShortcutPinReason.exception =>
        '创建桌面快捷方式时发生异常，请检查「桌面快捷方式」权限后重试。',
      CustomShortcutPinReason.failed =>
        '未能调起快捷方式创建请求，请确认「桌面快捷方式」权限为「允许」后重试。',
    };
  }

  @override
  bool operator ==(Object other) {
    return other is CustomShortcutPinOutcome &&
        other.ok == ok &&
        other.reason == reason &&
        other.message == message;
  }

  @override
  int get hashCode => Object.hash(ok, reason, message);
}

/// Platform bridge for switching built-in launcher icons and creating custom
/// photo desktop shortcuts over the dedicated `renai_campus/app_icon` channel.
abstract interface class AppIconBridge {
  bool get supportsNativeIconSwitch;

  /// Returns the currently enabled built-in icon preset, falling back to
  /// [AppIconPreset.defaultIcon] on unsupported platforms or errors.
  Future<AppIconPreset> getCurrentIcon();

  /// Switches the launcher icon to [preset]. Returns `true` when the native
  /// alias update succeeded.
  Future<bool> setAppIcon(AppIconPreset preset);

  /// Opens the zero-permission system photo picker, center-crops to square in
  /// app cache, and returns its local file path (or `null` if cancelled).
  Future<String?> pickImageForShortcut();

  /// Creates a pinned desktop shortcut pointing to `.MainActivity` using the
  /// cached square image at [imagePath] and optional [label].
  Future<CustomShortcutPinOutcome> createCustomShortcut({
    required String imagePath,
    String? label,
  });
}

class MethodChannelAppIconBridge implements AppIconBridge {
  const MethodChannelAppIconBridge({
    this.channel = const MethodChannel(channelName),
  });

  static const String channelName = 'renai_campus/app_icon';

  final MethodChannel channel;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  bool get supportsNativeIconSwitch => _isAndroid;

  @override
  Future<AppIconPreset> getCurrentIcon() async {
    if (!_isAndroid) return AppIconPreset.defaultIcon;
    try {
      final raw = await channel.invokeMethod<String>('getCurrentIcon');
      return AppIconPreset.fromKey(raw);
    } on MissingPluginException {
      return AppIconPreset.defaultIcon;
    } on PlatformException {
      return AppIconPreset.defaultIcon;
    }
  }

  @override
  Future<bool> setAppIcon(AppIconPreset preset) async {
    if (!_isAndroid) return false;
    try {
      return await channel.invokeMethod<bool>('setAppIcon', {
            'iconKey': preset.key,
          }) ==
          true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<String?> pickImageForShortcut() async {
    if (!_isAndroid) return null;
    try {
      final path = await channel.invokeMethod<String>('pickImageForShortcut');
      if (path == null || path.trim().isEmpty) return null;
      return path.trim();
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<CustomShortcutPinOutcome> createCustomShortcut({
    required String imagePath,
    String? label,
  }) async {
    if (!_isAndroid) {
      return const CustomShortcutPinOutcome(
        ok: false,
        reason: CustomShortcutPinReason.unsupported,
        message: '当前系统不支持直接创建桌面快捷方式',
      );
    }
    final trimmedPath = imagePath.trim();
    if (trimmedPath.isEmpty) {
      return const CustomShortcutPinOutcome(
        ok: false,
        reason: CustomShortcutPinReason.decodeFailed,
        message: '未选择图片，请先从相册选择一张图片',
      );
    }
    try {
      final raw = await channel.invokeMethod<Object?>('createCustomShortcut', {
        'imagePath': trimmedPath,
        'label': label?.trim() ?? '',
      });
      return CustomShortcutPinOutcome.fromNative(raw);
    } on MissingPluginException {
      return const CustomShortcutPinOutcome(
        ok: false,
        reason: CustomShortcutPinReason.unsupported,
        message: '当前运行环境不支持创建桌面快捷方式',
      );
    } on PlatformException catch (e) {
      return CustomShortcutPinOutcome(
        ok: false,
        reason: CustomShortcutPinReason.exception,
        message: e.message?.trim().isNotEmpty == true
            ? e.message!.trim()
            : '创建桌面快捷方式异常（${e.code}）',
      );
    }
  }
}
