import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/models/course.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../core/widgets/widget_data.dart';
import '../../theme/palette.dart';
import '../schedule/week_grid_layout.dart';

const _weekdayLabels = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

class DesktopWidgetsScreen extends StatefulWidget {
  const DesktopWidgetsScreen({super.key, required this.state});

  final AppState state;

  @override
  State<DesktopWidgetsScreen> createState() => _DesktopWidgetsScreenState();
}

class _DesktopWidgetsScreenState extends State<DesktopWidgetsScreen>
    with WidgetsBindingObserver {
  int _widgetCount = 0;
  bool _pinning = false;
  bool _refreshing = false;
  WidgetPinResult? _pinFeedback;

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadWidgetCount());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.resumed) {
      unawaited(_loadWidgetCount());
    }
  }

  Future<void> _loadWidgetCount() async {
    final count = await state.getScheduleWidgetCount();
    if (mounted && count != _widgetCount) {
      setState(() => _widgetCount = count);
    }
  }

  Future<void> _requestPin() async {
    if (_pinning) return;
    PaperHaptics.tap();
    setState(() => _pinning = true);
    try {
      final result = await state.requestPinSchedule();
      if (!mounted) return;
      setState(() => _pinFeedback = result);
      unawaited(_loadWidgetCount());
    } finally {
      if (mounted) {
        setState(() => _pinning = false);
      }
    }
  }

  Future<void> _refreshWidget() async {
    if (_refreshing) return;
    PaperHaptics.tap();
    setState(() => _refreshing = true);
    try {
      await state.refreshScheduleWidget();
      await _loadWidgetCount();
      if (mounted) {
        showMessage(context, '课表小组件已刷新');
      }
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  Future<void> _openAppPermissions() async {
    final opened = await state.openAppDetailsSettings();
    if (!opened && mounted) {
      showMessage(context, '未能打开应用详情页，请在系统设置中找到「仁爱校园」');
    }
  }

  String _pinFeedbackText(WidgetPinResult result) {
    return switch (result) {
      WidgetPinResult.requested =>
        '已发送添加请求。若未弹出系统确认窗，多为系统桌面限制，请直接看下方手动添加或开启权限。',
      WidgetPinResult.unsupported =>
        '当前系统桌面不支持快捷添加，请按下方「方法一」长按手机桌面空白处手动添加。',
      WidgetPinResult.failed =>
        '未能调起系统添加弹窗，请按下方「方法一」手动添加，或先在「方法二」中开启桌面快捷方式权限。',
    };
  }

  Widget _sectionHeading(BuildContext context, String text) {
    final colors = Theme.of(context).colorScheme;
    final warm = isWarmToday(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.2,
          color: warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final statusColor = _widgetCount > 0
        ? (dark ? const Color(0xFF44C490) : const Color(0xFF1D8A5E))
        : muted;
    final statusLabel = _widgetCount > 0 ? '桌面已添加 $_widgetCount 个' : '未添加';

    final primaryBtnBg = dark
        ? colors.primary
        : (warm ? WarmPaper.ink : colors.primary);
    final primaryBtnFg = dark
        ? colors.onPrimary
        : (warm ? WarmPaper.card : colors.onPrimary);

    final secondaryBtnBg = dark
        ? Colors.white.withValues(alpha: 0.08)
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    final secondaryBtnBorder = dark
        ? Colors.white.withValues(alpha: 0.10)
        : (warm ? WarmPaper.hairline : colors.outlineVariant);

    final feedbackBg = dark
        ? Colors.white.withValues(alpha: 0.06)
        : (warm ? WarmPaper.groove : colors.surfaceContainerHigh);
    final feedbackBorder = dark
        ? Colors.white.withValues(alpha: 0.09)
        : (warm ? WarmPaper.hairline : colors.outlineVariant);

    final guideTitleStyle = theme.textTheme.titleMedium?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: ink,
    );
    final guideSubtitleStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w400,
      height: 1.45,
      color: muted,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('桌面小组件')),
      body: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          final preview = _PreviewScheduleData.resolve(state);
          return WarmScrollEdgeFade(
            child: SingleChildScrollView(
              physics: const TautBouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                viewPadding.bottom + 28,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _sectionHeading(context, '可用组件'),
                      WarmGroupedCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                16,
                                16,
                                14,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '今日课表',
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                                height: 1.25,
                                                color: ink,
                                              ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '支持 4×2 / 4×1 缩放',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w400,
                                            color: muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (_widgetCount > 0) ...[
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              color: statusColor,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        Text(
                                          statusLabel,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: _widgetCount > 0
                                                ? FontWeight.w600
                                                : FontWeight.w500,
                                            color: statusColor,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: _ScheduleWidgetPreviewWell(
                                preview: preview,
                                dark: dark,
                                textScale: textScale,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                14,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    CupertinoIcons.sparkles,
                                    size: 13.5,
                                    color: muted,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '极简毛玻璃 · 支持切日、直达课表与深浅同步',
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 1.4,
                                        color: secondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const WarmCardDivider(indent: 16, endIndent: 16),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                14,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      final stackVertically =
                                          textScale > 1.3 ||
                                          constraints.maxWidth < 280;
                                      final pinButton = _ActionButton(
                                        key: const ValueKey(
                                          'desktop-widget-pin-button',
                                        ),
                                        label: _pinning ? '正在请求…' : '尝试快捷添加',
                                        icon: CupertinoIcons.plus_square,
                                        background: primaryBtnBg,
                                        foreground: primaryBtnFg,
                                        borderColor: Colors.transparent,
                                        onTap: _pinning ? null : _requestPin,
                                      );
                                      final refreshButton = _ActionButton(
                                        key: const ValueKey(
                                          'desktop-widget-refresh-button',
                                        ),
                                        label: _refreshing ? '刷新中…' : '立即刷新',
                                        icon: CupertinoIcons.arrow_clockwise,
                                        background: secondaryBtnBg,
                                        foreground: ink,
                                        borderColor: secondaryBtnBorder,
                                        onTap: _refreshing
                                            ? null
                                            : _refreshWidget,
                                      );
                                      if (stackVertically) {
                                        return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            pinButton,
                                            const SizedBox(height: 10),
                                            refreshButton,
                                          ],
                                        );
                                      }
                                      return Row(
                                        children: [
                                          Expanded(flex: 6, child: pinButton),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            flex: 4,
                                            child: refreshButton,
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                  if (_pinFeedback != null) ...[
                                    const SizedBox(height: 12),
                                    DecoratedBox(
                                      key: const ValueKey(
                                        'desktop-widget-pin-feedback',
                                      ),
                                      decoration: ShapeDecoration(
                                        color: feedbackBg,
                                        shape: RoundedSuperellipseBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          side: BorderSide(
                                            color: feedbackBorder,
                                            width: 0.6,
                                          ),
                                        ),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        child: Text(
                                          _pinFeedbackText(_pinFeedback!),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            height: 1.45,
                                            color: secondary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      _sectionHeading(context, '添加引导'),
                      WarmGroupedCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            WarmGroupRow(
                              minHeight: 72,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              leading: WarmIconBadge(
                                icon: CupertinoIcons.hand_draw,
                                background: Colors.transparent,
                                foreground: dark
                                    ? const Color(0xFF5EA4F2)
                                    : (warm
                                          ? const Color(0xFF2F7AD1)
                                          : colors.primary),
                              ),
                              title: Text(
                                '方法一：长按桌面手动添加（推荐）',
                                style: guideTitleStyle,
                              ),
                              subtitle: Text(
                                '长按桌面空白处 → 选择「小组件 / 原子组件」→ 拖出「仁爱校园」，放好后可自由缩放为 4×1 或 4×2。',
                                style: guideSubtitleStyle,
                              ),
                            ),
                            const WarmCardDivider(indent: 52, endIndent: 16),
                            WarmGroupRow(
                              key: const ValueKey(
                                'desktop-widget-open-permissions',
                              ),
                              minHeight: 72,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              leading: WarmIconBadge(
                                icon: CupertinoIcons.lock_shield,
                                background: Colors.transparent,
                                foreground: dark
                                    ? const Color(0xFF44C490)
                                    : (warm
                                          ? const Color(0xFF1D8A5E)
                                          : colors.primary),
                              ),
                              title: Text(
                                '方法二：开启快捷方式权限',
                                style: guideTitleStyle,
                              ),
                              subtitle: Text(
                                '小米、vivo、OPPO、华为等系统默认拦截快捷添加弹窗；点此前往应用权限开启后再试。',
                                style: guideSubtitleStyle,
                              ),
                              trailing: const WarmChevron(),
                              onTap: _openAppPermissions,
                            ),
                            const WarmCardDivider(indent: 52, endIndent: 16),
                            WarmGroupRow(
                              minHeight: 72,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              leading: WarmIconBadge(
                                icon: CupertinoIcons.info_circle,
                                background: Colors.transparent,
                                foreground: secondary,
                              ),
                              title: Text('使用与更新说明', style: guideTitleStyle),
                              subtitle: Text(
                                '点击顶栏胶囊 ‹ › 翻看任意日期，点击日期一键回今天，跨天未及时更新可点 ↻ 立即同步。',
                                style: guideSubtitleStyle,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.borderColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final Color borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return PaperPressable(
      weight: PressWeight.light,
      haptic: false,
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: background,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(14),
            side: borderColor == Colors.transparent
                ? BorderSide.none
                : BorderSide(color: borderColor, width: 0.7),
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 42),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: foreground),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: foreground,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 6-group restrained subject glass fluid palette aligned 1:1 with Android's
/// `WidgetGlassBackgroundRenderer.SUBJECT_PALETTE`.
class _SubjectGlassPalette {
  const _SubjectGlassPalette({
    required this.barLight,
    required this.barDark,
    required this.fluidLightA,
    required this.fluidLightB,
    required this.fluidLightC,
    required this.fluidDarkA,
    required this.fluidDarkB,
    required this.fluidDarkC,
  });

  final Color barLight;
  final Color barDark;
  final Color fluidLightA;
  final Color fluidLightB;
  final Color fluidLightC;
  final Color fluidDarkA;
  final Color fluidDarkB;
  final Color fluidDarkC;

  Color bar(bool dark) => dark ? barDark : barLight;

  static const int emptyHueIndex = 5;

  static const List<_SubjectGlassPalette> values = [
    // 0: 翡翠松绿
    _SubjectGlassPalette(
      barLight: Color(0xFF1D8A5E),
      barDark: Color(0xFF44C490),
      fluidLightA: Color(0xFF52C9B0),
      fluidLightB: Color(0xFF8CE0CC),
      fluidLightC: Color(0xFF2E8F80),
      fluidDarkA: Color(0xFF2FA88E),
      fluidDarkB: Color(0xFF1B6E68),
      fluidDarkC: Color(0xFF104447),
    ),
    // 1: 晴空琉璃
    _SubjectGlassPalette(
      barLight: Color(0xFF2F7AD1),
      barDark: Color(0xFF5EA4F2),
      fluidLightA: Color(0xFF69B0F5),
      fluidLightB: Color(0xFFA6D1FA),
      fluidLightC: Color(0xFF3B7CC2),
      fluidDarkA: Color(0xFF3578BD),
      fluidDarkB: Color(0xFF204D85),
      fluidDarkC: Color(0xFF143154),
    ),
    // 2: 暖阳琥珀
    _SubjectGlassPalette(
      barLight: Color(0xFFC97A16),
      barDark: Color(0xFFEBAA4B),
      fluidLightA: Color(0xFFF0B565),
      fluidLightB: Color(0xFFF7D6A1),
      fluidLightC: Color(0xFFBD7A28),
      fluidDarkA: Color(0xFFBA7B2C),
      fluidDarkB: Color(0xFF784A1A),
      fluidDarkC: Color(0xFF4A2D10),
    ),
    // 3: 绯陶暖红
    _SubjectGlassPalette(
      barLight: Color(0xFFC24B36),
      barDark: Color(0xFFE87A66),
      fluidLightA: Color(0xFFEB8C7A),
      fluidLightB: Color(0xFFF5BEB3),
      fluidLightC: Color(0xFFB85140),
      fluidDarkA: Color(0xFFB54F40),
      fluidDarkB: Color(0xFF752E28),
      fluidDarkC: Color(0xFF471B1A),
    ),
    // 4: 藕荷雅紫
    _SubjectGlassPalette(
      barLight: Color(0xFF7D5CC6),
      barDark: Color(0xFFA78CE8),
      fluidLightA: Color(0xFFA991E6),
      fluidLightB: Color(0xFFCFC0F5),
      fluidLightC: Color(0xFF6E52B0),
      fluidDarkA: Color(0xFF6D52AD),
      fluidDarkB: Color(0xFF463278),
      fluidDarkC: Color(0xFF291D4A),
    ),
    // 5: 雾青石纸
    _SubjectGlassPalette(
      barLight: Color(0xFF7A8580),
      barDark: Color(0xFF8E9994),
      fluidLightA: Color(0xFF9BB5AC),
      fluidLightB: Color(0xFFC4D6D0),
      fluidLightC: Color(0xFF6C857D),
      fluidDarkA: Color(0xFF4E6963),
      fluidDarkB: Color(0xFF2E423F),
      fluidDarkC: Color(0xFF1D2B2A),
    ),
  ];

  static int hueIndexFor(String name, int? colorValue) {
    if (colorValue != null) {
      final matchedIdx = coursePalette.indexWhere(
        (c) => c.stripe == colorValue || c.darkStripe == colorValue,
      );
      if (matchedIdx >= 0) {
        return matchedIdx % values.length;
      }
    }
    final resolvedIdx = coursePalette.indexOf(colorsForCourse(name));
    if (resolvedIdx >= 0) {
      return resolvedIdx % values.length;
    }
    return 0;
  }
}

class _PreviewCourseItem {
  const _PreviewCourseItem({
    required this.name,
    required this.startTime,
    required this.timeRange,
    required this.room,
    required this.section,
    this.colorValue,
  });

  final String name;
  final String startTime;
  final String timeRange;
  final String room;
  final String section;
  final int? colorValue;
}

class _PreviewScheduleData {
  const _PreviewScheduleData({
    required this.heading,
    required this.isSample,
    required this.courses,
  });

  final String heading;
  final bool isSample;
  final List<_PreviewCourseItem> courses;

  static const _sampleCourses = <_PreviewCourseItem>[
    _PreviewCourseItem(
      name: '高等数学',
      startTime: '08:00',
      timeRange: '08:00-09:35',
      room: '二教201',
      section: '第1-2节',
      colorValue: 0xFF15803D, // maps to palette idx 1 -> 晴空琉璃
    ),
    _PreviewCourseItem(
      name: '大学英语',
      startTime: '09:50',
      timeRange: '09:50-11:20',
      room: '一教305',
      section: '第3-4节',
      colorValue: 0xFF2563EB, // maps to palette idx 0 -> 翡翠松绿
    ),
    _PreviewCourseItem(
      name: '数据结构与算法',
      startTime: '14:00',
      timeRange: '14:00-15:35',
      room: '三教402',
      section: '第5-6节',
      colorValue: 0xFFB45309, // maps to palette idx 2 -> 暖阳琥珀
    ),
  ];

  static String _extractStartTime(Course c) {
    final range = c.timeRange.trim();
    if (range.contains('-')) {
      final start = range.split('-').first.trim();
      if (start.isNotEmpty) return start;
    }
    if (range.isNotEmpty) return range;
    return c.timeLabel.trim();
  }

  static String _extractSection(Course c) {
    final label = c.timeLabel.trim();
    if (label.isNotEmpty) {
      return label.contains('节') ? label : '第$label节';
    }
    if (c.startSection > 0 && c.endSection >= c.startSection) {
      return c.startSection == c.endSection
          ? '第${c.startSection}节'
          : '第${c.startSection}-${c.endSection}节';
    }
    return '';
  }

  static _PreviewScheduleData resolve(AppState state) {
    final now = state.now();
    if (state.schedule != null) {
      for (var offset = 0; offset < 7; offset++) {
        final date = DateTime(now.year, now.month, now.day + offset);
        final lessons = state.lessonsOn(date);
        if (lessons != null && lessons.isNotEmpty) {
          final sorted = [...lessons]
            ..sort((a, b) {
              final byStart = a.startSection.compareTo(b.startSection);
              if (byStart != 0) return byStart;
              return a.endSection.compareTo(b.endSection);
            });
          final week = state.weekFor(date);
          final weekday = _weekdayLabels[(date.weekday - 1).clamp(0, 6)];
          final weekPart = state.inTerm(week) ? ' · 第$week周' : '';
          final heading = switch (offset) {
            0 => '$weekday$weekPart',
            1 => '明天 · $weekday$weekPart',
            _ => '${date.month}/${date.day} · $weekday$weekPart',
          };
          return _PreviewScheduleData(
            heading: heading,
            isSample: false,
            courses: [
              for (final Course c in sorted.take(3))
                _PreviewCourseItem(
                  name: c.name.trim(),
                  startTime: _extractStartTime(c),
                  timeRange: c.timeRange.trim().isNotEmpty
                      ? c.timeRange.trim()
                      : c.timeLabel.trim(),
                  room: c.room.trim(),
                  section: _extractSection(c),
                  colorValue: c.colorValue,
                ),
            ],
          );
        }
      }
    }
    final weekday = _weekdayLabels[(now.weekday - 1).clamp(0, 6)];
    return _PreviewScheduleData(
      heading: '$weekday · 示例预览',
      isSample: true,
      courses: _sampleCourses,
    );
  }
}

class _ScheduleWidgetPreviewWell extends StatelessWidget {
  const _ScheduleWidgetPreviewWell({
    required this.preview,
    required this.dark,
    required this.textScale,
  });

  final _PreviewScheduleData preview;
  final bool dark;
  final double textScale;

  @override
  Widget build(BuildContext context) {
    final primary = dark ? const Color(0xFFF5F4F0) : const Color(0xFF161614);
    final secondary = dark ? const Color(0xFFB5B4AE) : const Color(0xFF4B4943);
    final weak = dark ? const Color(0xFF95948E) : const Color(0xFF636059);
    final dividerColor = dark
        ? const Color(0x1AFFFFFF)
        : const Color(0x14181816);
    final capsuleBg = dark ? const Color(0x24FFFFFF) : const Color(0x8FFFFFFF);
    final capsuleBorder = dark
        ? const Color(0x33FFFFFF)
        : const Color(0xB3FFFFFF);

    final focusCourse = preview.courses.isNotEmpty ? preview.courses[0] : null;
    final focusHueIndex = focusCourse == null
        ? _SubjectGlassPalette.emptyHueIndex
        : _SubjectGlassPalette.hueIndexFor(
            focusCourse.name,
            focusCourse.colorValue,
          );
    final focusPalette = _SubjectGlassPalette.values[focusHueIndex];
    final queueCourses = preview.courses.length > 1
        ? preview.courses.sublist(1, math.min(preview.courses.length, 3))
        : const <_PreviewCourseItem>[];

    final wellBorder = dark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0x14181816);
    final queueTimeWidth = textScale > 1.2 ? 46.0 : 38.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: wellBorder, width: 0.6),
        ),
        child: CustomPaint(
          painter: _SimulatedWallpaperPainter(dark: dark),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: CustomPaint(
              painter: _WidgetGlassSurfacePainter(
                dark: dark,
                palette: focusPalette,
                cornerRadius: 24,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Top bar (26dp)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 26),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              preview.heading,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                height: 1.2,
                                color: weak,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: capsuleBg,
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: capsuleBorder,
                                width: 0.8,
                              ),
                            ),
                            child: SizedBox(
                              height: 26,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 22,
                                      height: 26,
                                      child: Icon(
                                        CupertinoIcons.chevron_left,
                                        size: 11,
                                        color: primary,
                                      ),
                                    ),
                                    Container(
                                      width: 0.5,
                                      height: 11,
                                      color: dividerColor,
                                    ),
                                    SizedBox(
                                      width: 22,
                                      height: 26,
                                      child: Icon(
                                        CupertinoIcons.chevron_right,
                                        size: 11,
                                        color: primary,
                                      ),
                                    ),
                                    Container(
                                      width: 0.5,
                                      height: 11,
                                      color: dividerColor,
                                    ),
                                    SizedBox(
                                      width: 22,
                                      height: 26,
                                      child: Icon(
                                        CupertinoIcons.arrow_clockwise,
                                        size: 10.5,
                                        color: secondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (focusCourse == null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Column(
                          children: [
                            Text(
                              '今日无课',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '好好休息，点击查看完整课表',
                              style: TextStyle(fontSize: 12, color: weak),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      // Focus Course Row
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            width: 3,
                            height: 36,
                            decoration: BoxDecoration(
                              color: focusPalette.bar(dark),
                              borderRadius: BorderRadius.circular(1.5),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  focusCourse.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    height: 1.2,
                                    color: primary,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  focusCourse.timeRange,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w400,
                                    height: 1.2,
                                    color: secondary,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (focusCourse.room.isNotEmpty ||
                              focusCourse.section.isNotEmpty) ...[
                            const SizedBox(width: 10),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 108),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (focusCourse.room.isNotEmpty)
                                    Text(
                                      focusCourse.room,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.end,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        height: 1.2,
                                        color: primary,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  if (focusCourse.section.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      focusCourse.section,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.end,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w400,
                                        height: 1.2,
                                        color: weak,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (queueCourses.isNotEmpty) ...[
                        Container(
                          height: 0.5,
                          margin: const EdgeInsets.symmetric(vertical: 9),
                          color: dividerColor,
                        ),
                        for (var i = 0; i < queueCourses.length; i++) ...[
                          if (i > 0) const SizedBox(height: 6),
                          _QueuePreviewRow(
                            course: queueCourses[i],
                            dark: dark,
                            primary: primary,
                            secondary: secondary,
                            timeWidth: queueTimeWidth,
                          ),
                        ],
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QueuePreviewRow extends StatelessWidget {
  const _QueuePreviewRow({
    required this.course,
    required this.dark,
    required this.primary,
    required this.secondary,
    required this.timeWidth,
  });

  final _PreviewCourseItem course;
  final bool dark;
  final Color primary;
  final Color secondary;
  final double timeWidth;

  @override
  Widget build(BuildContext context) {
    final hueIdx = _SubjectGlassPalette.hueIndexFor(
      course.name,
      course.colorValue,
    );
    final dotColor = _SubjectGlassPalette.values[hueIdx].bar(dark);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: timeWidth,
            child: Text(
              course.startTime,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                height: 1.2,
                color: secondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              course.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w400,
                height: 1.2,
                color: primary,
              ),
            ),
          ),
          if (course.room.isNotEmpty) ...[
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 92),
              child: Text(
                course.room,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  height: 1.2,
                  color: secondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Soft simulated warm-beige / deep-charcoal-teal wallpaper backdrop behind the
/// live widget preview so the asymmetric frosted glass translucency is legible.
class _SimulatedWallpaperPainter extends CustomPainter {
  const _SimulatedWallpaperPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final basePaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(size.width, size.height),
        dark
            ? const [Color(0xFF101517), Color(0xFF182529), Color(0xFF131B1F)]
            : const [Color(0xFFE7E1D6), Color(0xFFDADDD7), Color(0xFFE3DACB)],
        const [0.0, 0.54, 1.0],
      );
    canvas.drawRect(rect, basePaint);

    void drawWash(Offset center, double radius, Color color) {
      final p = Paint()
        ..shader = ui.Gradient.radial(center, radius, [
          color,
          color.withValues(alpha: 0),
        ]);
      canvas.drawCircle(center, radius, p);
    }

    if (dark) {
      drawWash(
        Offset(size.width * 0.84, size.height * 0.24),
        size.width * 0.52,
        const Color(0x52265159),
      );
      drawWash(
        Offset(size.width * 0.20, size.height * 0.82),
        size.width * 0.45,
        const Color(0x3D2C3A3F),
      );
      drawWash(
        Offset(size.width * 0.72, size.height * 0.88),
        size.width * 0.36,
        const Color(0x381D4648),
      );
    } else {
      drawWash(
        Offset(size.width * 0.82, size.height * 0.26),
        size.width * 0.50,
        const Color(0x66B7CEC6),
      );
      drawWash(
        Offset(size.width * 0.16, size.height * 0.80),
        size.width * 0.44,
        const Color(0x66DFC9A8),
      );
      drawWash(
        Offset(size.width * 0.74, size.height * 0.86),
        size.width * 0.38,
        const Color(0x55C8D3DC),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SimulatedWallpaperPainter oldDelegate) =>
      oldDelegate.dark != dark;
}

/// 6-layer frosted glass + right watery fluid painter mirroring
/// Android's `WidgetGlassBackgroundRenderer` 1:1.
class _WidgetGlassSurfacePainter extends CustomPainter {
  const _WidgetGlassSurfacePainter({
    required this.dark,
    required this.palette,
    required this.cornerRadius,
  });

  final bool dark;
  final _SubjectGlassPalette palette;
  final double cornerRadius;

  static final List<Offset> _noiseOffsets = _buildNoisePoints();

  static List<Offset> _buildNoisePoints() {
    final rng = math.Random(0x52454E41);
    return List<Offset>.generate(
      140,
      (_) => Offset(rng.nextDouble(), rng.nextDouble()),
      growable: false,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fullRect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      fullRect,
      Radius.circular(cornerRadius),
    );

    canvas.save();
    canvas.clipRRect(rrect);

    // L1: Asymmetric left-solid right-translucent base + top sky diffuse
    final leftBase = dark ? const Color(0xD6191B1B) : const Color(0xDBF7F5F0);
    final rightBase = dark ? const Color(0xA816191A) : const Color(0xADF4F1EA);
    final basePaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(w, 0),
        [leftBase, leftBase, rightBase],
        const [0.0, 0.52, 1.0],
      );
    canvas.drawRect(fullRect, basePaint);

    final skyStart = dark ? const Color(0x0DFFFFFF) : const Color(0x24FFFFFF);
    final skyPaint = Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h * 0.42), [
        skyStart,
        const Color(0x00FFFFFF),
      ]);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h * 0.42), skyPaint);

    // L2: Right-side vertically stretched fluid blobs + frost refraction spot
    final colorA = dark ? palette.fluidDarkA : palette.fluidLightA;
    final colorB = dark ? palette.fluidDarkB : palette.fluidLightB;
    final colorC = dark ? palette.fluidDarkC : palette.fluidLightC;

    _drawFluidBlob(
      canvas,
      Offset(w * 0.76, h * 0.22),
      w * 0.48,
      colorA,
      dark ? 0.34 : 0.28,
    );
    _drawFluidBlob(
      canvas,
      Offset(w * 0.86, h * 0.80),
      w * 0.42,
      colorB,
      dark ? 0.28 : 0.24,
    );
    _drawFluidBlob(
      canvas,
      Offset(w * 0.64, h * 0.50),
      w * 0.30,
      colorC,
      dark ? 0.24 : 0.16,
    );

    final frostColor = dark ? const Color(0x18FFFFFF) : const Color(0x30FFFFFF);
    final frostRadius = math.max(w * 0.24, 1.0);
    final frostCenter = Offset(w * 0.78, h * 0.50);
    final frostPaint = Paint()
      ..shader = ui.Gradient.radial(frostCenter, frostRadius, [
        frostColor,
        const Color(0x00FFFFFF),
      ]);
    canvas.drawCircle(frostCenter, frostRadius, frostPaint);

    // L3: Left reading shield (0 -> 0.58W, alpha 0.55 -> 0.00)
    final shieldColor = dark
        ? const Color(0xFF191B1B)
        : const Color(0xFFF7F5F0);
    final shieldPaint = Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(w * 0.58, 0), [
        shieldColor.withValues(alpha: 0.55),
        shieldColor.withValues(alpha: 0.0),
      ]);
    canvas.drawRect(Rect.fromLTWH(0, 0, w * 0.58, h), shieldPaint);

    // L4: Subtle frosted micro-grain points
    final grainPaint = Paint()
      ..color = (dark ? Colors.white : const Color(0xFF181816)).withValues(
        alpha: dark ? 0.045 : 0.035,
      )
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;
    canvas.drawPoints(ui.PointMode.points, [
      for (final p in _noiseOffsets) Offset(p.dx * w, p.dy * h),
    ], grainPaint);

    // L5: 45-degree specular border + top 1.2px rim arc + light outer hairline
    final borderRect = RRect.fromRectAndRadius(
      fullRect.deflate(0.5),
      Radius.circular(math.max(cornerRadius - 0.5, 0)),
    );
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(w, h),
        dark
            ? const [Color(0x3DFFFFFF), Color(0x12FFFFFF)]
            : const [Color(0x8CFFFFFF), Color(0x24FFFFFF)],
      );
    canvas.drawRRect(borderRect, borderPaint);

    final topArcPeak = dark ? const Color(0x2EFFFFFF) : const Color(0x73FFFFFF);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w, cornerRadius * 0.70));
    final topArcRect = RRect.fromRectAndRadius(
      fullRect.deflate(0.6),
      Radius.circular(math.max(cornerRadius - 0.6, 0)),
    );
    final topArcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(w, 0),
        [const Color(0x00FFFFFF), topArcPeak, topArcPeak, const Color(0x00FFFFFF)],
        const [0.05, 0.30, 0.70, 0.95],
      );
    canvas.drawRRect(topArcRect, topArcPaint);
    canvas.restore();

    if (!dark) {
      final outerHairlineRect = RRect.fromRectAndRadius(
        fullRect.deflate(0.25),
        Radius.circular(math.max(cornerRadius - 0.25, 0)),
      );
      final outerHairlinePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.5
        ..color = const Color(0x16181816);
      canvas.drawRRect(outerHairlineRect, outerHairlinePaint);
    }

    canvas.restore();
  }

  void _drawFluidBlob(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
    double centerAlpha,
  ) {
    final safeRadius = math.max(radius, 1.0);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(1.0, 1.35);
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        safeRadius,
        [
          color.withValues(alpha: centerAlpha),
          color.withValues(alpha: centerAlpha * 0.48),
          color.withValues(alpha: 0.0),
        ],
        const [0.0, 0.52, 1.0],
      );
    canvas.drawCircle(Offset.zero, safeRadius, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WidgetGlassSurfacePainter oldDelegate) =>
      oldDelegate.dark != dark ||
      oldDelegate.palette != palette ||
      oldDelegate.cornerRadius != cornerRadius;
}
