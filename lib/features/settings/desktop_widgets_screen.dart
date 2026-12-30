import 'dart:async';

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
        ? (dark ? const Color(0xFF6FD4B0) : WarmPaper.lesson)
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
                                12,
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
                                    child: Text(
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
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: _ScheduleWidgetPreviewWell(
                                preview: preview,
                                dark: dark,
                                warm: warm,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                14,
                              ),
                              child: Text(
                                '支持切换任意日期、点击直达课表、自动跟随深浅模式',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.4,
                                  color: secondary,
                                ),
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
                                            12,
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
                                    ? const Color(0xFF8FB8FF)
                                    : (warm
                                          ? const Color(0xFF355C87)
                                          : colors.primary),
                              ),
                              title: Text(
                                '方法一：长按桌面手动添加（推荐）',
                                style: guideTitleStyle,
                              ),
                              subtitle: Text(
                                '返回桌面长按空白处（或双指捏合）→ 选择「小组件 / 卡片 / 原子组件」→ 找到「仁爱校园」拖到桌面；放好后可长按组件边框缩放为 4×1 或 4×2。',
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
                                    ? const Color(0xFF6FD4B0)
                                    : (warm
                                          ? WarmPaper.lesson
                                          : colors.primary),
                              ),
                              title: Text(
                                '方法二：开启「桌面快捷方式」权限',
                                style: guideTitleStyle,
                              ),
                              subtitle: Text(
                                '小米、vivo、OPPO、华为等系统默认拦截 App 弹窗；点此前往应用权限设置开启后，再点上方「尝试快捷添加」。',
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
                                '点小组件顶栏左右箭头可翻看整学期日期，点日期一键回今天；若跨天未及时更新，可点组件右上角刷新图标。',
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
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: background,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(12),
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

class _PreviewCourseItem {
  const _PreviewCourseItem({
    required this.name,
    required this.timeRange,
    required this.room,
    this.colorValue,
  });

  final String name;
  final String timeRange;
  final String room;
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
      timeRange: '08:00-09:35',
      room: '二教201',
      colorValue: 0xFF2563EB,
    ),
    _PreviewCourseItem(
      name: '大学英语',
      timeRange: '09:50-11:20',
      room: '一教305',
      colorValue: 0xFF15803D,
    ),
  ];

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
          final dayLabel = switch (offset) {
            0 => '今天',
            1 => '明天',
            _ => '${date.month}/${date.day}',
          };
          final weekday = _weekdayLabels[(date.weekday - 1).clamp(0, 6)];
          final weekPart = state.inTerm(week) ? ' · 第$week周' : '';
          return _PreviewScheduleData(
            heading: '$dayLabel · $weekday$weekPart',
            isSample: false,
            courses: [
              for (final Course c in sorted.take(2))
                _PreviewCourseItem(
                  name: c.name.trim(),
                  timeRange: c.timeRange.trim().isNotEmpty
                      ? c.timeRange.trim()
                      : c.timeLabel.trim(),
                  room: c.room.trim(),
                  colorValue: c.colorValue,
                ),
            ],
          );
        }
      }
    }
    final weekday = _weekdayLabels[(now.weekday - 1).clamp(0, 6)];
    return _PreviewScheduleData(
      heading: '今天 · $weekday · 示例预览',
      isSample: true,
      courses: _sampleCourses,
    );
  }
}

class _ScheduleWidgetPreviewWell extends StatelessWidget {
  const _ScheduleWidgetPreviewWell({
    required this.preview,
    required this.dark,
    required this.warm,
  });

  final _PreviewScheduleData preview;
  final bool dark;
  final bool warm;

  Color _courseStripeColor(_PreviewCourseItem item) {
    final matched = item.colorValue == null
        ? null
        : coursePalette.where((c) => c.stripe == item.colorValue).firstOrNull;
    if (matched != null) {
      return Color(dark ? matched.darkStripe : matched.stripe);
    }
    if (item.colorValue != null) {
      return Color(item.colorValue!);
    }
    final resolved = colorsForCourse(item.name);
    return Color(dark ? resolved.darkStripe : resolved.stripe);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final wellBg = dark
        ? Colors.white.withValues(alpha: 0.05)
        : (warm ? WarmPaper.groove : colors.surfaceContainerHigh);
    final wellBorder = dark
        ? Colors.white.withValues(alpha: 0.08)
        : (warm ? WarmPaper.hairline : colors.outlineVariant);

    final widgetBg = dark
        ? const Color(0xFF18191C)
        : (warm ? WarmPaper.card : colors.surfaceContainerLowest);
    final widgetBorder = dark
        ? Colors.white.withValues(alpha: 0.14)
        : (warm
              ? WarmPaper.border.withValues(alpha: 0.85)
              : colors.outlineVariant);
    final widgetInk = dark ? const Color(0xFFF5F4EF) : const Color(0xFF181816);
    final widgetMuted = dark
        ? const Color(0xFFA3A098)
        : const Color(0xFF64615A);
    final miniBtnBg = dark
        ? Colors.white.withValues(alpha: 0.10)
        : const Color(0x12181816);
    final rowBg = dark
        ? Colors.white.withValues(alpha: 0.07)
        : const Color(0x0A181816);

    Widget miniBtn(IconData icon) => SizedBox(
      width: 22,
      height: 20,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: miniBtnBg,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        child: Center(child: Icon(icon, size: 11, color: widgetInk)),
      ),
    );

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: wellBg,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: wellBorder, width: 0.6),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: widgetBg,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: widgetBorder, width: 0.8),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        preview.heading,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: widgetInk,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    miniBtn(CupertinoIcons.chevron_left),
                    const SizedBox(width: 4),
                    miniBtn(CupertinoIcons.chevron_right),
                    const SizedBox(width: 4),
                    miniBtn(CupertinoIcons.arrow_clockwise),
                  ],
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < preview.courses.length; i++) ...[
                  if (i > 0) const SizedBox(height: 6),
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: rowBg,
                      shape: RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 9, 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 3,
                            height: 26,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: _courseStripeColor(preview.courses[i]),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        preview.courses[i].name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: widgetInk,
                                        ),
                                      ),
                                    ),
                                    if (preview.courses[i].timeRange.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 8),
                                        child: Text(
                                          preview.courses[i].timeRange,
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: widgetMuted,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                if (preview.courses[i].room.isNotEmpty) ...[
                                  const SizedBox(height: 1),
                                  Text(
                                    preview.courses[i].room,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: widgetMuted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
