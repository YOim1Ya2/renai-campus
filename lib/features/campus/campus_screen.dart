import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/platform/assist_bridge.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../theme/palette.dart';
import '../exams/exam_screen.dart';
import '../express/express_dock.dart';
import '../grades/grades_screen.dart';
import '../schedule/water_code_action.dart';
import 'yixiaoyuan_shortcuts.dart';

class CampusScreen extends StatelessWidget {
  const CampusScreen({
    super.key,
    required this.state,
    this.onOpenExpress,
    this.assistBridge = const AssistBridge(),
  });

  final AppState state;
  final ExpressOpenCallback? onOpenExpress;
  final AssistBridge assistBridge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final mediaPadding = MediaQuery.paddingOf(context);

    final rowTitleStyle = theme.textTheme.titleMedium?.copyWith(
      fontSize: 15.5,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: warm ? WarmPaper.ink : colors.onSurface,
    );
    final rowSubtitleStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w400,
      color: warm ? WarmPaper.inkMuted : colors.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final groupedCard = WarmGroupedCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          WarmGroupRow(
            key: const ValueKey('open-grades'),
            minHeight: 70,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            leading: WarmIconBadge(
              icon: Icons.assessment_outlined,
              background: warm
                  ? const Color(0xFFF2ECE1)
                  : (dark ? const Color(0xFF30281F) : colors.primaryContainer),
              foreground: warm
                  ? const Color(0xFF7A5C38)
                  : (dark
                        ? const Color(0xFFDFBA88)
                        : colors.onPrimaryContainer),
            ),
            title: Text('成绩查询', style: rowTitleStyle),
            subtitle: Text(
              state.gradeMeta?.termLabel ?? state.defaultSemester.label,
              style: rowSubtitleStyle,
            ),
            trailing: const WarmChevron(),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => GradesScreen(state: state),
              ),
            ),
          ),
          const WarmCardDivider(indent: 68, endIndent: 16),
          WarmGroupRow(
            key: const ValueKey('open-exams'),
            minHeight: 70,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            leading: WarmIconBadge(
              icon: Icons.event_note_outlined,
              background: warm
                  ? WarmPaper.examBackground
                  : (dark ? const Color(0xFF3A2418) : colors.primaryContainer),
              foreground: warm
                  ? WarmPaper.exam
                  : (dark
                        ? const Color(0xFFFDBA74)
                        : colors.onPrimaryContainer),
            ),
            title: Text('考试安排', style: rowTitleStyle),
            subtitle: Text(
              state.examMeta?.termLabel ?? state.defaultSemester.label,
              style: rowSubtitleStyle,
            ),
            trailing: const WarmChevron(),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ExamScreen(state: state),
              ),
            ),
          ),
        ],
      ),
    );

    return WarmScrollEdgeFade(
      topKey: const ValueKey('campus-top-fade'),
      bottomKey: const ValueKey('campus-bottom-fade'),
      child: ListView(
        physics: const TautBouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          mediaPadding.top + 16,
          20,
          mediaPadding.bottom + 4,
        ),
        children: [
          Text('校园', style: warmPageTitleStyle(context)),
          const SizedBox(height: 22),
          Text('教务查询', style: warmSectionTitleStyle(context)),
          const SizedBox(height: 10),
          groupedCard,
          const SizedBox(height: 22),
          Text('校园生活', style: warmSectionTitleStyle(context)),
          const SizedBox(height: 10),
          const YixiaoyuanShortcuts(),
          const SizedBox(height: 12),
          WaterCodeAction(
            bridge: assistBridge,
            builder: (water) {
              return WarmGroupedCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Opacity(
                      opacity: water.isMorphing ? 0.0 : 1.0,
                      child: KeyedSubtree(
                        key: water.sourceKey,
                        child: WarmGroupRow(
                          key: const ValueKey('campus-water-code'),
                          minHeight: 70,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          leading: WarmIconBadge(
                            key: water.iconKey,
                            icon: Icons.water_drop_outlined,
                            background: warm
                                ? const Color(0xFFF4E9E1)
                                : (dark
                                      ? const Color(0xFF33231D)
                                      : colors.primaryContainer),
                            foreground: warm
                                ? const Color(0xFF9E5535)
                                : (dark
                                      ? const Color(0xFFE9A587)
                                      : colors.onPrimaryContainer),
                          ),
                          title: Text(
                            '用水码',
                            key: water.titleKey,
                            style: rowTitleStyle,
                          ),
                          trailing: const WarmChevron(),
                          onTap: () => water.launch(
                            sourceTitleFontSize: 15.5,
                            sourceRadius: 22.0,
                            sourceSurfaceColor: warm
                                ? const Color(0xFFFCFBF8)
                                : colors.surfaceContainerLowest,
                            sourceBorderSide: warm
                                ? const BorderSide(
                                    color: WarmPaper.hairline,
                                    width: 0.9,
                                  )
                                : (dark
                                      ? const BorderSide(
                                          color: Color(0x1AFFFFFF),
                                          width: 0.8,
                                        )
                                      : BorderSide(
                                          color: colors.outlineVariant
                                              .withValues(alpha: 0.7),
                                          width: 0.85,
                                        )),
                            sourceShadow: warm
                                ? const BoxShadow(
                                    color: Color(0x0B181816),
                                    blurRadius: 14,
                                    offset: Offset(0, 4),
                                  )
                                : (dark
                                      ? const BoxShadow(
                                          color: Colors.transparent,
                                          blurRadius: 0,
                                          offset: Offset.zero,
                                        )
                                      : BoxShadow(
                                          color: colors.shadow.withValues(
                                            alpha: 0.08,
                                          ),
                                          blurRadius: 12,
                                          offset: const Offset(0, 3),
                                        )),
                          ),
                        ),
                      ),
                    ),
                    const WarmCardDivider(indent: 68, endIndent: 16),
                    ExpressAction(
                      onOpen: onOpenExpress,
                      builder: (express) => Opacity(
                        opacity: express.isMorphing ? 0.0 : 1.0,
                        child: KeyedSubtree(
                          key: express.sourceKey,
                          child: WarmGroupRow(
                            key: const ValueKey('campus-express'),
                            minHeight: 70,
                            haptic: false,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 13,
                            ),
                            leading: WarmIconBadge(
                              key: express.iconKey,
                              icon: Icons.inventory_2_outlined,
                              background: warm
                                  ? const Color(0xFFE9EEF3)
                                  : (dark
                                        ? const Color(0xFF1E2733)
                                        : colors.primaryContainer),
                              foreground: warm
                                  ? const Color(0xFF435B73)
                                  : (dark
                                        ? const Color(0xFF95B8DE)
                                        : colors.onPrimaryContainer),
                            ),
                            title: Text(
                              '快递取件',
                              key: express.titleKey,
                              style: rowTitleStyle,
                            ),
                            trailing: const WarmChevron(),
                            onTap: () => express.launch(
                              sourceTitleFontSize: 15.5,
                              sourceRadius: 22.0,
                              sourceSurfaceColor: warm
                                  ? const Color(0xFFFCFBF8)
                                  : colors.surfaceContainerLowest,
                              sourceBorderSide: warm
                                  ? const BorderSide(
                                      color: WarmPaper.hairline,
                                      width: 0.9,
                                    )
                                  : (dark
                                        ? const BorderSide(
                                            color: Color(0x1AFFFFFF),
                                            width: 0.8,
                                          )
                                        : BorderSide(
                                            color: colors.outlineVariant
                                                .withValues(alpha: 0.7),
                                            width: 0.85,
                                          )),
                              sourceShadow: warm
                                  ? const BoxShadow(
                                      color: Color(0x0B181816),
                                      blurRadius: 14,
                                      offset: Offset(0, 4),
                                    )
                                  : (dark
                                        ? const BoxShadow(
                                            color: Colors.transparent,
                                            blurRadius: 0,
                                            offset: Offset.zero,
                                          )
                                        : BoxShadow(
                                            color: colors.shadow.withValues(
                                              alpha: 0.08,
                                            ),
                                            blurRadius: 12,
                                            offset: const Offset(0, 3),
                                          )),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
