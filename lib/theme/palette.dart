import 'package:flutter/material.dart';

/// The same six roles are used by Android's WidgetPalette and the live preview.
class PaletteColors {
  const PaletteColors(
    this._paper,
    this._header,
    this._ink,
    this._muted,
    this._accent,
    this._error, {
    int? card,
  }) : _card = card;

  final int _paper, _header, _ink, _muted, _accent, _error;
  final int? _card;
  Color get paper => Color(_paper);
  Color get card => Color(_card ?? _paper);
  Color get header => Color(_header);
  Color get ink => Color(_ink);
  Color get muted => Color(_muted);
  Color get accent => Color(_accent);
  Color get error => Color(_error);
}

abstract final class WarmPaper {
  static const paper = Color(0xFFF2F0EA);
  static const card = Color(0xFFFFFEFC);
  static const border = Color(0xFFE0DDD4);
  static const lesson = Color(0xFF137336);
  static const lessonBackground = Color(0xFFE7F3EC);
  static const exam = Color(0xFFB03706);
  static const examBackground = Color(0xFFF9ECE6);
  static const Color groove = Color(0xFFE9E6DE);
  static const Color ink = Color(0xFF181816);
  static const Color inkSecondary = Color(0xFF5E5B55);
  static const Color inkMuted = Color(0xFF64615A);
  static const Color hairline = Color(0x0F181816);
  static const Color topHighlight = Color(0xCCFFFFFF);
}

enum AppPalette {
  // Keep the persisted names stable across application and widget upgrades.
  // Route B: airy neutral papers (>96% lightness, <=2% tint) in light mode and
  // ultra-deep charcoal (#131416 ~ #161417) in dark mode so floating liquid
  // glass stays crystal clear and unstained.
  // dart format off
  warmPaper('暖纸白', '暖白',
    PaletteColors(0xFFF2F0EA, 0xFFE6E3DB, 0xFF181816, 0xFF64615A, 0xFF181816, 0xFFA52E2A, card: 0xFFFFFEFC),
    PaletteColors(0xFF141413, 0xFF2A2A27, 0xFFF5F4EF, 0xFF9E9B94, 0xFFF5F4EF, 0xFFFFB4AB, card: 0xFF1F1F1D)),
  cream('奶油橘猫', '奶油',
    PaletteColors(0xFFF5F0E8, 0xFFECE4D8, 0xFF231E19, 0xFF665E54, 0xFFB85A1F, 0xFFA52E2A, card: 0xFFFFFEFC),
    PaletteColors(0xFF161412, 0xFF2C2824, 0xFFF5F3EE, 0xFFA39C92, 0xFFF0A662, 0xFFFFB4AB, card: 0xFF211F1C)),
  mint('薄荷森林', '薄荷',
    PaletteColors(0xFFEEF4F1, 0xFFE1EBE6, 0xFF17211E, 0xFF52635D, 0xFF147A5E, 0xFFA52E2A, card: 0xFFFFFFFF),
    PaletteColors(0xFF131615, 0xFF282E2B, 0xFFF1F5F3, 0xFF96A39E, 0xFF6FD4B0, 0xFFFFB4AB, card: 0xFF1E2220)),
  sakura('樱花校园', '樱花',
    PaletteColors(0xFFF5EEF1, 0xFFECE0E6, 0xFF23191D, 0xFF66585F, 0xFFB83B6A, 0xFFA52E2A, card: 0xFFFFFFFF),
    PaletteColors(0xFF161315, 0xFF2C262B, 0xFFF6F2F4, 0xFFA4989E, 0xFFF29AB8, 0xFFFFB4AB, card: 0xFF211D20)),
  sky('晴空蓝', '晴空',
    PaletteColors(0xFFEEF2F7, 0xFFE0E8F2, 0xFF161E27, 0xFF53606E, 0xFF2D66CC, 0xFFA52E2A, card: 0xFFFFFFFF),
    PaletteColors(0xFF131416, 0xFF282B30, 0xFFF1F4F8, 0xFF97A2B0, 0xFF8FB8FF, 0xFFFFB4AB, card: 0xFF1E1F22)),
  lavender('香芋紫', '香芋',
    PaletteColors(0xFFF2EFF7, 0xFFE7E2F0, 0xFF1D1924, 0xFF5E5869, 0xFF6F4DB8, 0xFFA52E2A, card: 0xFFFFFFFF),
    PaletteColors(0xFF151417, 0xFF2B2830, 0xFFF4F2F7, 0xFF9F99A8, 0xFFC3A6FF, 0xFFFFB4AB, card: 0xFF201E23)),
  mono('极简黑白', '黑白',
    PaletteColors(0xFFF2F2F7, 0xFFE5E5EA, 0xFF111112, 0xFF58585C, 0xFF18181A, 0xFFA52E2A, card: 0xFFFFFFFF),
    PaletteColors(0xFF141415, 0xFF2A2A2D, 0xFFF5F5F7, 0xFF9E9EA4, 0xFFF5F5F7, 0xFFFFB4AB, card: 0xFF1F1F21));
  // dart format on

  static const standard = AppPalette.warmPaper;

  const AppPalette(this.label, this.shortLabel, this.light, this.dark);
  final String label;
  final String shortLabel;
  final PaletteColors light;
  final PaletteColors dark;

  PaletteColors colors(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  static AppPalette? lookup(String? key) =>
      values.where((palette) => palette.name == key).firstOrNull;
}
