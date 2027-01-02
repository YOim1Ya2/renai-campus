import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/models/schedule_data.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../theme/palette.dart';

class TimetableSlotsPage extends StatelessWidget {
  const TimetableSlotsPage({super.key, required this.state});

  final AppState state;

  Future<void> _editSlot(
    BuildContext context,
    int section,
    ScheduleSlot slot,
  ) async {
    final parts = slot.timeRange.split('-');
    TimeOfDay parse(String v, TimeOfDay fallback) {
      final p = v.trim().split(':');
      final h = int.tryParse(p.first);
      final m = p.length > 1 ? int.tryParse(p[1]) : null;
      return h == null || m == null
          ? fallback
          : TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
    }

    final start = await showTimePicker(
      context: context,
      initialTime: parse(parts.first, const TimeOfDay(hour: 8, minute: 0)),
      helpText: '第 $section 节开始时间',
    );
    if (start == null || !context.mounted) return;
    final end = await showTimePicker(
      context: context,
      initialTime: parse(
        parts.length > 1 ? parts[1] : '09:00',
        const TimeOfDay(hour: 9, minute: 0),
      ),
      helpText: '第 $section 节结束时间',
    );
    if (end == null) return;
    String fmt(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final startStr = fmt(start);
    final endStr = fmt(end);
    if (startStr.compareTo(endStr) >= 0) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('结束时间必须晚于开始时间')));
      }
      return;
    }
    final ordered = [...state.slots]
      ..sort((a, b) => a.sections.first.compareTo(b.sections.first));
    final idx = ordered.indexWhere((s) => s.sections.first == section);
    if (idx > 0) {
      final prev = ordered[idx - 1];
      final prevParts = prev.timeRange.split('-');
      final prevEnd = (prevParts.length > 1 ? prevParts[1] : prevParts.first)
          .trim();
      if (prevEnd.isNotEmpty && startStr.compareTo(prevEnd) < 0) {
        if (context.mounted) {
          showMessage(
            context,
            '第 $section 节开始时间不能早于第 ${prev.sections.first} 节结束时间（$prevEnd）',
          );
        }
        return;
      }
    }
    if (idx >= 0 && idx + 1 < ordered.length) {
      final next = ordered[idx + 1];
      final nextStart = next.timeRange.split('-').first.trim();
      if (nextStart.isNotEmpty && endStr.compareTo(nextStart) > 0) {
        if (context.mounted) {
          showMessage(
            context,
            '第 $section 节结束时间不能晚于第 ${next.sections.first} 节开始时间（$nextStart）',
          );
        }
        return;
      }
    }
    final saved = await state.updateSlot(section, startStr, endStr);
    if (!saved && context.mounted) showMessage(context, '作息未保存，请重试');
  }

  Future<void> _confirmResetSlots(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('恢复默认时间'),
        content: const Text('将恢复第 1–12 节为学校默认作息时间，自定义修改将被清除。确定继续？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('确认恢复'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    PaperHaptics.confirm();
    final saved = await state.resetSlots();
    if (!saved && context.mounted) {
      showMessage(context, '作息未保存，请重试');
    }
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
    final badgeBg = dark
        ? Colors.white.withValues(alpha: 0.09)
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    final resetBg = dark
        ? Colors.white.withValues(alpha: 0.08)
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    final resetBorder = dark
        ? Colors.white.withValues(alpha: 0.10)
        : (warm ? WarmPaper.hairline : colors.outlineVariant);

    return Scaffold(
      appBar: AppBar(title: const Text('作息时间')),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: state,
          builder: (context, _) {
            final morning = <ScheduleSlot>[];
            final afternoon = <ScheduleSlot>[];
            final evening = <ScheduleSlot>[];
            for (final slot in state.slots) {
              final section = slot.sections.first;
              if (section <= 4) {
                morning.add(slot);
              } else if (section <= 8) {
                afternoon.add(slot);
              } else {
                evening.add(slot);
              }
            }

            final groups = <(String, List<ScheduleSlot>)>[
              ('上午（第 1–4 节）', morning),
              ('下午（第 5–8 节）', afternoon),
              ('晚上（第 9–12 节）', evening),
            ];

            return SingleChildScrollView(
              physics: const TautBouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var g = 0; g < groups.length; g++) ...[
                        if (g > 0) const SizedBox(height: 22),
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 10),
                          child: Text(
                            groups[g].$1,
                            style: warmSectionTitleStyle(context),
                          ),
                        ),
                        WarmGroupedCard(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < groups[g].$2.length; i++) ...[
                                if (i > 0)
                                  const WarmCardDivider(
                                    indent: 58,
                                    endIndent: 16,
                                  ),
                                Builder(
                                  builder: (rowContext) {
                                    final slot = groups[g].$2[i];
                                    final section = slot.sections.first;
                                    return WarmGroupRow(
                                      key: ValueKey('slot-$section'),
                                      minHeight: 54,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                      leading: SizedBox.square(
                                        dimension: 28,
                                        child: DecoratedBox(
                                          decoration: ShapeDecoration(
                                            color: badgeBg,
                                            shape: RoundedSuperellipseBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                          ),
                                          child: Center(
                                            child: Text(
                                              '$section',
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                                color: ink,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      title: Text(
                                        '第 $section 节',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                              color: ink,
                                            ),
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            slot.timeRange,
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: secondary,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Icon(
                                            CupertinoIcons.pencil,
                                            size: 16,
                                            color: muted,
                                          ),
                                        ],
                                      ),
                                      onTap: () =>
                                          _editSlot(rowContext, section, slot),
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Center(
                        child: PaperPressable(
                          weight: PressWeight.light,
                          haptic: false,
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _confirmResetSlots(context),
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: resetBg,
                              shape: RoundedSuperellipseBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(
                                  color: resetBorder,
                                  width: 0.75,
                                ),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 11,
                              ),
                              child: Text(
                                '恢复默认时间',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: secondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
