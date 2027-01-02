import 'dart:convert';

/// Rendering texture style for the opt-in ink-wash koi ambient background.
enum AmbientBackgroundStyle {
  inkDots('水墨点阵'),
  ascii('ASCII 字符');

  const AmbientBackgroundStyle(this.label);

  final String label;

  static AmbientBackgroundStyle? lookup(String? key) {
    if (key == null) return null;
    for (final value in values) {
      if (value.name == key) return value;
    }
    return null;
  }
}

/// Persisted configuration for the HomeShell ink-wash koi background.
///
/// Defaults to enabled (`enabled == true`, `style == inkDots`) out of the box
/// while remaining toggleable in Settings.
class AmbientBackgroundConfig {
  const AmbientBackgroundConfig({
    this.enabled = true,
    this.style = AmbientBackgroundStyle.inkDots,
  });

  static const defaults = AmbientBackgroundConfig();
  static const off = AmbientBackgroundConfig(enabled: false);

  final bool enabled;
  final AmbientBackgroundStyle style;

  String get summaryLabel => enabled ? style.label : '未开启';

  AmbientBackgroundConfig copyWith({
    bool? enabled,
    AmbientBackgroundStyle? style,
  }) => AmbientBackgroundConfig(
    enabled: enabled ?? this.enabled,
    style: style ?? this.style,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'style': style.name,
  };

  String encode() => jsonEncode(toJson());

  factory AmbientBackgroundConfig.fromJson(Map<String, dynamic> json) {
    final rawEnabled = json['enabled'];
    final rawStyle = json['style'];
    return AmbientBackgroundConfig(
      enabled: rawEnabled is bool ? rawEnabled : defaults.enabled,
      style:
          AmbientBackgroundStyle.lookup(rawStyle is String ? rawStyle : null) ??
          AmbientBackgroundStyle.inkDots,
    );
  }

  static AmbientBackgroundConfig decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return defaults;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return AmbientBackgroundConfig.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {
      // Ignore corrupted preference payloads and fall back safely to default.
    }
    return defaults;
  }

  @override
  bool operator ==(Object other) =>
      other is AmbientBackgroundConfig &&
      other.enabled == enabled &&
      other.style == style;

  @override
  int get hashCode => Object.hash(enabled, style);
}
