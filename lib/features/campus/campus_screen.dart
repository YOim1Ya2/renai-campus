import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../theme/palette.dart';
import '../exams/exam_screen.dart';
import '../grades/grades_screen.dart';
import 'yixiaoyuan_shortcuts.dart';

class CampusScreen extends StatelessWidget {
  const CampusScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);

    final titleStyle = theme.textTheme.headlineSmall?.copyWith(
      fontSize: 32,
      fontWeight: FontWeight.w700,
      height: 1.15,
      letterSpacing: -0.8,
      color: warm ? WarmPaper.ink : colors.onSurface,
    );
    final sectionStyle = theme.textTheme.labelMedium?.copyWith(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.3,
      color: warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant,
    );

    const cardRadius = BorderRadius.all(Radius.circular(22));
    const cardShape = RoundedSuperellipseBorder(borderRadius: cardRadius);
    final cardColor = warm ? WarmPaper.card : colors.surfaceContainerLowest;
    final cardBorder = dark
        ? Colors.white.withValues(alpha: 0.10)
        : (warm
              ? WarmPaper.border.withValues(alpha: 0.85)
              : colors.outlineVariant.withValues(alpha: 0.85));
    final dividerColor = dark
        ? Colors.white.withValues(alpha: 0.08)
        : (warm
              ? WarmPaper.border.withValues(alpha: 0.72)
              : colors.outlineVariant.withValues(alpha: 0.65));

    final groupedCard = DecoratedBox(
      decoration: ShapeDecoration(
        color: cardColor,
        shape: cardShape,
        shadows: dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x08181816),
                  blurRadius: 12,
                  offset: Offset(0, 3),
                ),
              ],
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          shape: RoundedSuperellipseBorder(
            borderRadius: cardRadius,
            side: BorderSide(color: cardBorder, width: 0.8),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: cardShape,
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _GroupedPortalRow(
                key: const ValueKey('open-grades'),
                icon: Icons.assessment_outlined,
                title: '成绩查询',
                subtitle:
                    state.gradeMeta?.termLabel ?? state.defaultSemester.label,
                badgeBg: warm
                    ? const Color(0xFFF2ECE1)
                    : (dark
                          ? const Color(0xFF30281F)
                          : colors.primaryContainer),
                badgeFg: warm
                    ? const Color(0xFF7A5C38)
                    : (dark
                          ? const Color(0xFFDFBA88)
                          : colors.onPrimaryContainer),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => GradesScreen(state: state),
                  ),
                ),
              ),
              Container(
                height: 0.5,
                margin: const EdgeInsets.only(left: 68, right: 16),
                color: dividerColor,
              ),
              _GroupedPortalRow(
                key: const ValueKey('open-exams'),
                icon: Icons.event_note_outlined,
                title: '考试安排',
                subtitle:
                    state.examMeta?.termLabel ?? state.defaultSemester.label,
                badgeBg: warm
                    ? WarmPaper.examBackground
                    : (dark
                          ? const Color(0xFF3A2418)
                          : colors.primaryContainer),
                badgeFg: warm
                    ? WarmPaper.exam
                    : (dark
                          ? const Color(0xFFFDBA74)
                          : colors.onPrimaryContainer),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ExamScreen(state: state),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return SafeArea(
      bottom: false,
      child: ListView(
        physics: const TautBouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.paddingOf(context).bottom + 4,
        ),
        children: [
          Text('校园', style: titleStyle),
          const SizedBox(height: 22),
          Text('教务查询', style: sectionStyle),
          const SizedBox(height: 10),
          groupedCard,
          const SizedBox(height: 22),
          Text('校园生活', style: sectionStyle),
          const SizedBox(height: 10),
          const YixiaoyuanShortcuts(),
        ],
      ),
    );
  }
}

class _GroupedPortalRow extends StatefulWidget {
  const _GroupedPortalRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badgeBg,
    required this.badgeFg,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color badgeBg;
  final Color badgeFg;
  final VoidCallback onTap;

  @override
  State<_GroupedPortalRow> createState() => _GroupedPortalRowState();
}

class _GroupedPortalRowState extends State<_GroupedPortalRow> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  void _handleTap() {
    PaperHaptics.tap();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final highlightColor = dark
        ? const Color(0x0FFFFFFF)
        : const Color(0x0A181816);

    final rowContent = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 70),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 38,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: widget.badgeBg,
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(11),
                    side: dark
                        ? BorderSide.none
                        : BorderSide(
                            color: widget.badgeFg.withValues(alpha: 0.14),
                            width: 0.6,
                          ),
                  ),
                ),
                child: Center(
                  child: Icon(widget.icon, size: 19, color: widget.badgeFg),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                      color: warm ? WarmPaper.ink : colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                      color: warm
                          ? WarmPaper.inkMuted
                          : colors.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(
              Icons.chevron_right_rounded,
              size: 17,
              color: dark
                  ? colors.onSurfaceVariant.withValues(alpha: 0.35)
                  : (warm
                        ? WarmPaper.inkMuted.withValues(alpha: 0.38)
                        : colors.onSurfaceVariant.withValues(alpha: 0.38)),
            ),
          ],
        ),
      ),
    );

    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: _handleTap,
        child: ColoredBox(
          color: _pressed ? highlightColor : Colors.transparent,
          child: reduced
              ? rowContent
              : AnimatedScale(
                  scale: _pressed ? 0.988 : 1.0,
                  duration: Duration(milliseconds: _pressed ? 85 : 220),
                  curve: _pressed
                      ? PaperPressable.curve
                      : PaperPressable.releaseCurve,
                  child: rowContent,
                ),
        ),
      ),
    );
  }
}
