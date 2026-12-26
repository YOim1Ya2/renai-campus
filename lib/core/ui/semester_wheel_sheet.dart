import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import '../semester.dart';
import 'paper_haptics.dart';
import 'paper_pressable.dart';
import 'portal_widgets.dart';
import 'warm_glass_sheet.dart';

/// Result returned by [showSemesterWheelSheet].
class SemesterSelection {
  const SemesterSelection.semester(Semester this.semester) : allTerms = false;
  const SemesterSelection.allTerms() : semester = null, allTerms = true;

  final Semester? semester;
  final bool allTerms;

  @override
  bool operator ==(Object other) =>
      other is SemesterSelection &&
      other.allTerms == allTerms &&
      other.semester == semester;

  @override
  int get hashCode => Object.hash(allTerms, semester);

  @override
  String toString() =>
      allTerms ? 'SemesterSelection.allTerms()' : 'SemesterSelection($semester)';
}

/// Shadowless secondary warm-paper trigger bar for choosing a semester.
class SemesterSelectorBar extends StatelessWidget {
  const SemesterSelectorBar({
    super.key,
    required this.label,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final reduced = MediaQuery.disableAnimationsOf(context);

    final background = dark
        ? colors.surfaceContainerLowest
        : (warm
              ? const Color(0xFFFAF8F3)
              : Color.lerp(colors.surface, colors.onSurface, 0.03)!);
    final borderColor = dark
        ? const Color(0x1AFFFFFF)
        : (warm
              ? WarmPaper.hairline
              : colors.outlineVariant.withValues(alpha: 0.72));
    final iconColor = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final trailingColor = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final textColor = warm ? WarmPaper.ink : colors.onSurface;

    return AnimatedOpacity(
      opacity: busy ? 0.52 : 1.0,
      duration: reduced ? Duration.zero : const Duration(milliseconds: 160),
      child: Semantics(
        button: true,
        enabled: !busy,
        label: '选择学期，$label',
        child: PaperPressable(
          weight: PressWeight.light,
          borderRadius: BorderRadius.circular(16),
          haptic: false,
          onTap: busy
              ? null
              : () {
                  PaperHaptics.tick();
                  onTap();
                },
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: background,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: borderColor, width: 0.85),
              ),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 17,
                      color: iconColor,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                          color: textColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.unfold_more_rounded,
                      size: 19,
                      color: trailingColor,
                    ),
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

/// Presents a bottom-attached warm liquid glass 3D dual-wheel semester picker.
Future<SemesterSelection?> showSemesterWheelSheet({
  required BuildContext context,
  required List<Semester> choices,
  required Semester initialSemester,
  bool initialAllTerms = false,
  bool allowAllTerms = false,
}) {
  ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
  return showWarmGlassSheet<SemesterSelection>(
    context: context,
    barrierLabel: '关闭学期选择',
    semanticLabel: '选择学期',
    builder: (sheetContext) => _SemesterWheelSheetContent(
      choices: choices,
      initialSemester: initialSemester,
      initialAllTerms: initialAllTerms,
      allowAllTerms: allowAllTerms,
    ),
  );
}

class _SemesterWheelSheetContent extends StatefulWidget {
  const _SemesterWheelSheetContent({
    required this.choices,
    required this.initialSemester,
    required this.initialAllTerms,
    required this.allowAllTerms,
  });

  final List<Semester> choices;
  final Semester initialSemester;
  final bool initialAllTerms;
  final bool allowAllTerms;

  @override
  State<_SemesterWheelSheetContent> createState() =>
      _SemesterWheelSheetContentState();
}

class _SemesterWheelSheetContentState
    extends State<_SemesterWheelSheetContent> {
  static const double _wheelHeight = 220.0;
  static const double _itemExtent = 44.0;
  static const List<String> _termLabels = ['第1学期', '第2学期'];

  late final List<int> _years;
  late int _selectedYearIndex;
  late int _selectedTermIndex;
  late final FixedExtentScrollController _yearController;
  late final FixedExtentScrollController _termController;

  @override
  void initState() {
    super.initState();
    final uniqueYears = <int>{
      for (final term in widget.choices) term.xnm,
      widget.initialSemester.xnm,
    }.toList()..sort((a, b) => b.compareTo(a));
    _years = uniqueYears;
    _selectedYearIndex = _years.indexOf(widget.initialSemester.xnm);
    if (_selectedYearIndex < 0) _selectedYearIndex = 0;
    _selectedTermIndex = widget.initialSemester.isFirst ? 0 : 1;

    _yearController = FixedExtentScrollController(
      initialItem: _selectedYearIndex,
    );
    _termController = FixedExtentScrollController(
      initialItem: _selectedTermIndex,
    );
  }

  @override
  void dispose() {
    _yearController.dispose();
    _termController.dispose();
    super.dispose();
  }

  int _normalizeYearIndex(int raw) {
    final len = _years.length;
    if (len == 0) return 0;
    return ((raw % len) + len) % len;
  }

  void _onYearChanged(int index) {
    final normalized = _normalizeYearIndex(index);
    if (normalized == _selectedYearIndex) return;
    PaperHaptics.tick();
    setState(() => _selectedYearIndex = normalized);
  }

  void _onTermChanged(int index) {
    final clamped = index.clamp(0, _termLabels.length - 1);
    if (clamped == _selectedTermIndex) return;
    PaperHaptics.tick();
    setState(() => _selectedTermIndex = clamped);
  }

  void _scrollToYear(int targetIndex, {required bool reduced}) {
    final len = _years.length;
    if (len <= 1 || !_yearController.hasClients) return;
    final currentRaw = _yearController.selectedItem;
    final currentNorm = _normalizeYearIndex(currentRaw);
    if (currentNorm == targetIndex) return;
    final half = len ~/ 2;
    final delta = ((targetIndex - currentNorm + half) % len) - half;
    final destination = currentRaw + delta;
    if (reduced) {
      _yearController.jumpToItem(destination);
    } else {
      _yearController.animateToItem(
        destination,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _scrollToTerm(int targetIndex, {required bool reduced}) {
    if (!_termController.hasClients || targetIndex == _selectedTermIndex) {
      return;
    }
    if (reduced) {
      _termController.jumpToItem(targetIndex);
    } else {
      _termController.animateToItem(
        targetIndex,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _confirmSemester() {
    PaperHaptics.confirm();
    final xnm = _years[_selectedYearIndex];
    final xqm = _selectedTermIndex == 0 ? 3 : 12;
    Navigator.of(context).pop(SemesterSelection.semester(Semester(xnm, xqm)));
  }

  void _selectAllTerms() {
    PaperHaptics.confirm();
    Navigator.of(context).pop(const SemesterSelection.allTerms());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final isDarkNeutral =
        dark && HSLColor.fromColor(colors.primary).saturation < 0.15;

    final titleColor = warm ? WarmPaper.ink : colors.onSurface;
    final cancelColor = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final confirmColor = warm
        ? WarmPaper.ink
        : (isDarkNeutral ? colors.onSurface : colors.primary);
    final unselectedColor = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;

    final slotBg = dark
        ? Colors.white.withValues(alpha: 0.08)
        : (warm
              ? const Color(0xCCFCFBF8)
              : colors.surfaceContainerLowest.withValues(alpha: 0.86));
    final slotBorder = dark
        ? Colors.white.withValues(alpha: 0.13)
        : (warm
              ? WarmPaper.hairline
              : colors.outlineVariant.withValues(alpha: 0.7));

    final topFadeColor = dark
        ? const Color(0xEB222220)
        : const Color(0xEBFBF9F4);
    final bottomFadeColor = dark
        ? const Color(0xEB1B1B19)
        : const Color(0xEBF6F3EC);

    final selectedStyle = TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w700,
      height: 1.2,
      letterSpacing: -0.2,
      color: titleColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final unselectedStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w500,
      height: 1.2,
      color: unselectedColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                _SheetActionText(
                  key: const ValueKey('semester-wheel-cancel'),
                  label: '取消',
                  color: cancelColor,
                  fontWeight: FontWeight.w500,
                  onTap: () {
                    PaperHaptics.tick();
                    Navigator.of(context).pop();
                  },
                ),
                Expanded(
                  child: Text(
                    '选择学期',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                ),
                _SheetActionText(
                  key: const ValueKey('semester-wheel-done'),
                  label: '完成',
                  color: confirmColor,
                  fontWeight: FontWeight.w700,
                  onTap: _confirmSemester,
                ),
              ],
            ),
          ),
        ),
        SizedBox(
          height: _wheelHeight,
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      height: _itemExtent,
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: ShapeDecoration(
                        color: slotBg,
                        shape: RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: slotBorder, width: 0.85),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      flex: 62,
                      child: Semantics(
                        label: '学年滚轮',
                        child: ListWheelScrollView.useDelegate(
                          key: const ValueKey('semester-year-wheel'),
                          controller: _yearController,
                          itemExtent: _itemExtent,
                          diameterRatio: 1.35,
                          perspective: 0.003,
                          squeeze: 1.05,
                          overAndUnderCenterOpacity: 0.56,
                          physics: const FixedExtentScrollPhysics(),
                          onSelectedItemChanged: _onYearChanged,
                          childDelegate: ListWheelChildLoopingListDelegate(
                            children: [
                              for (var i = 0; i < _years.length; i++)
                                _WheelItemCell(
                                  label: '${_years[i]}-${_years[i] + 1} 学年',
                                  selected: i == _selectedYearIndex,
                                  selectedStyle: selectedStyle,
                                  unselectedStyle: unselectedStyle,
                                  reduced: reduced,
                                  onTap: () =>
                                      _scrollToYear(i, reduced: reduced),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 38,
                      child: Semantics(
                        label: '学期滚轮',
                        child: ListWheelScrollView(
                          key: const ValueKey('semester-term-wheel'),
                          controller: _termController,
                          itemExtent: _itemExtent,
                          diameterRatio: 1.35,
                          perspective: 0.003,
                          squeeze: 1.05,
                          overAndUnderCenterOpacity: 0.56,
                          physics: const FixedExtentScrollPhysics(),
                          onSelectedItemChanged: _onTermChanged,
                          children: [
                            for (var i = 0; i < _termLabels.length; i++)
                              _WheelItemCell(
                                label: _termLabels[i],
                                selected: i == _selectedTermIndex,
                                selectedStyle: selectedStyle,
                                unselectedStyle: unselectedStyle,
                                reduced: reduced,
                                onTap: () => _scrollToTerm(i, reduced: reduced),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 62,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          topFadeColor,
                          topFadeColor.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                height: 62,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          bottomFadeColor,
                          bottomFadeColor.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (widget.allowAllTerms) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _AllTermsPillButton(
              selected: widget.initialAllTerms,
              onTap: _selectAllTerms,
            ),
          ),
          const SizedBox(height: 4),
        ],
      ],
    );
  }
}

class _SheetActionText extends StatelessWidget {
  const _SheetActionText({
    super.key,
    required this.label,
    required this.color,
    required this.fontWeight,
    required this.onTap,
  });

  final String label;
  final Color color;
  final FontWeight fontWeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PaperPressable(
      weight: PressWeight.light,
      borderRadius: BorderRadius.circular(10),
      haptic: false,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 56, minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: fontWeight,
                color: color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WheelItemCell extends StatelessWidget {
  const _WheelItemCell({
    required this.label,
    required this.selected,
    required this.selectedStyle,
    required this.unselectedStyle,
    required this.reduced,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final TextStyle selectedStyle;
  final TextStyle unselectedStyle;
  final bool reduced;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: onTap,
      child: Center(
        child: AnimatedDefaultTextStyle(
          duration: reduced
              ? Duration.zero
              : const Duration(milliseconds: 140),
          style: selected ? selectedStyle : unselectedStyle,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

class _AllTermsPillButton extends StatelessWidget {
  const _AllTermsPillButton({
    required this.selected,
    required this.onTap,
  });

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final isDarkNeutral =
        dark && HSLColor.fromColor(colors.primary).saturation < 0.15;

    final Color bg;
    final Color fg;
    final Color border;
    if (selected) {
      if (dark) {
        if (isDarkNeutral) {
          bg = Colors.white.withValues(alpha: 0.14);
          fg = colors.onSurface;
          border = Colors.white.withValues(alpha: 0.24);
        } else {
          bg = colors.primary.withValues(alpha: 0.18);
          fg = colors.primary;
          border = colors.primary.withValues(alpha: 0.36);
        }
      } else {
        bg = warm ? WarmPaper.groove : colors.primary.withValues(alpha: 0.11);
        fg = warm ? WarmPaper.ink : colors.primary;
        border = warm
            ? WarmPaper.ink.withValues(alpha: 0.22)
            : colors.primary.withValues(alpha: 0.28);
      }
    } else {
      bg = dark
          ? Colors.white.withValues(alpha: 0.06)
          : (warm
                ? const Color(0x99FCFBF8)
                : colors.surfaceContainerLowest.withValues(alpha: 0.72));
      fg = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
      border = dark
          ? const Color(0x1AFFFFFF)
          : (warm
                ? WarmPaper.hairline
                : colors.outlineVariant.withValues(alpha: 0.7));
    }

    return Semantics(
      button: true,
      selected: selected,
      label: '查看全部学期',
      child: PaperPressable(
        key: const ValueKey('semester-wheel-all-terms'),
        weight: PressWeight.light,
        borderRadius: BorderRadius.circular(999),
        haptic: false,
        onTap: onTap,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: bg,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(999),
              side: BorderSide(color: border, width: 0.85),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  Icon(Icons.check_rounded, size: 16, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(
                  '查看全部学期',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: fg,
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
