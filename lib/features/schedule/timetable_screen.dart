import 'dart:async';
import 'dart:io' show File;
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../core/app_state.dart';
import '../../core/course_edits.dart';
import '../../core/models/course.dart';
import '../../core/models/schedule_data.dart';
import '../../core/platform/timetable_tools_bridge.dart';
import '../../core/schedule_image_exporter.dart';
import '../../core/schedule_transfer.dart';
import '../../core/semester.dart';
import '../../core/timetable_background.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/ambient_surface_scope.dart';
import '../../core/ui/dot_matrix_loader.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/reduced_glass.dart';
import '../../core/ui/semester_wheel_sheet.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_glass_sheet.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_ios_switch.dart';
import '../../core/ui/warm_overlay_toast.dart';
import '../../core/ui/warm_paper_dialog.dart';
import '../../core/ui/warm_pull_to_refresh.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../core/ui/warm_segmented_control.dart';
import '../../theme/palette.dart';
import 'week_grid_layout.dart';

part 'week_grid.dart';
part 'course_editor.dart';
part 'course_actions.dart';
part 'timetable_background_sheet.dart';
part 'timetable_transfer_sheet.dart';

class _TtColors {
  const _TtColors({
    required this.paper,
    required this.card,
    required this.line,
    required this.oat,
    required this.ink,
    required this.muted,
    required this.green,
    required this.todayCol,
    required this.dark,
  });

  final Color paper;
  final Color card;
  final Color line;
  final Color oat;
  final Color ink;
  final Color muted;
  final Color green;
  final Color todayCol;
  final bool dark;

  factory _TtColors.of(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return _TtColors(
      paper: colors.surface,
      card: colors.surfaceContainerLowest,
      line: colors.outlineVariant,
      oat: colors.surfaceContainerHighest,
      ink: colors.onSurface,
      muted: colors.onSurfaceVariant,
      green: dark ? const Color(0xFF86EFAC) : WarmPaper.lesson,
      todayCol: dark
          ? Colors.white.withValues(alpha: 0.025)
          : WarmPaper.ink.withValues(alpha: 0.025),
      dark: dark,
    );
  }
}

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({
    super.key,
    required this.state,
    this.toolsBridge = const MethodChannelTimetableToolsBridge(),
    this.backgroundImageBuilder,
  });
  final AppState state;
  final TimetableToolsBridge toolsBridge;
  final Widget Function(BuildContext context, String path)?
  backgroundImageBuilder;

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  int? _week;
  Semester? _weekTerm;
  String? _weekSourceId;
  DateTime? _browsedMonday;
  String? _viewingImportedId;
  final ValueNotifier<TimetableBackgroundConfig?> _backgroundPreview =
      ValueNotifier<TimetableBackgroundConfig?>(null);
  Timer? _clockTimer;
  late final AppLifecycleListener _lifecycle;

  AppState get state => widget.state;

  ImportedSchedule? get _viewingImported {
    final id = _viewingImportedId;
    if (id == null) return null;
    return state.importedSchedules.where((item) => item.id == id).firstOrNull;
  }

  ScheduleData? get _activeSchedule =>
      _viewingImported?.schedule ?? state.schedule;

  SemesterCalendar? get _activeCalendar =>
      _viewingImported?.calendar ?? state.calendar;

  Semester get _term =>
      state.selectedSemester ??
      Semester.fromKey(state.schedule?.semester) ??
      state.defaultSemester;

  Semester get _activeTerm {
    final imported = _viewingImported;
    if (imported != null) {
      return Semester.fromKey(imported.termKey) ?? state.defaultSemester;
    }
    return _term;
  }

  bool get _isFallbackTerm =>
      _viewingImported == null &&
      state.scheduleMeta?.notice?.contains('当前学期暂未开放') == true;

  int get _activeCurrentWeek {
    final imported = _viewingImported;
    if (imported != null) {
      return imported.calendar.weekAt(state.now());
    }
    return state.currentWeek;
  }

  int get _maxWeek => _activeSchedule?.maxWeek ?? 20;

  int get _weekShown {
    final sourceId = _viewingImported?.id;
    return (_weekSourceId == sourceId &&
                _weekTerm == _activeTerm &&
                _browsedMonday == SemesterCalendar.mondayOf(state.now())
            ? _week ?? _activeCurrentWeek
            : _activeCurrentWeek)
        .clamp(1, _maxWeek);
  }

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: _onClockTick,
      onPause: () => _clockTimer?.cancel(),
    );
    _scheduleClockTick();
  }

  void _scheduleClockTick() {
    _clockTimer?.cancel();
    final now = state.now();
    final delay = Duration(
      seconds: 60 - now.second,
      milliseconds: -now.millisecond,
    );
    _clockTimer = Timer(delay, _onClockTick);
  }

  void _onClockTick() {
    if (!mounted) return;
    setState(() {});
    _scheduleClockTick();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _lifecycle.dispose();
    _backgroundPreview.dispose();
    super.dispose();
  }

  void _selectWeek(int week) {
    if (week < 1 || week > _maxWeek) return;
    if (week != _weekShown) PaperHaptics.tick();
    setState(() {
      _weekSourceId = _viewingImported?.id;
      _weekTerm = _activeTerm;
      _browsedMonday = SemesterCalendar.mondayOf(state.now());
      _week = week == _activeCurrentWeek ? null : week;
    });
  }

  void _switchViewedSchedule(String? importedId) {
    if (_viewingImportedId == importedId) return;
    PaperHaptics.tick();
    setState(() {
      _viewingImportedId = importedId;
      _week = null;
      _weekSourceId = importedId;
      _weekTerm = null;
    });
  }

  Future<void> _refresh({Semester? term, bool resetWeek = false}) async {
    if (state.busy) return;
    final ok = await runPortalAction(
      context,
      state,
      () => state.refreshSchedule(term: term),
      success: '课表已刷新',
    );
    if (ok && mounted && resetWeek) setState(() => _week = null);
  }

  void _returnToCurrent() {
    if (_viewingImported != null) {
      _selectWeek(_activeCurrentWeek.clamp(1, _maxWeek));
      return;
    }
    if ((_term != state.defaultSemester && !_isFallbackTerm) ||
        state.schedule == null) {
      _refresh(resetWeek: true);
    } else {
      _selectWeek(state.currentWeek.clamp(1, _maxWeek));
    }
  }

  Future<void> _showBackgroundSheet() async {
    await showWarmGlassSheet<void>(
      context: context,
      semanticLabel: '课表背景',
      builder: (_) => _TimetableBackgroundSheet(
        state: state,
        toolsBridge: widget.toolsBridge,
        onPreviewChanged: (next) {
          if (mounted) _backgroundPreview.value = next;
        },
        imageBuilder: widget.backgroundImageBuilder,
      ),
    );
    if (mounted) {
      _backgroundPreview.value = null;
    }
  }

  Future<void> _showTransferSheet({int initialTab = 0}) async {
    final outcome = await showWarmGlassSheet<_TransferImportOutcome>(
      context: context,
      semanticLabel: '课表导出与导入',
      lockFrameOnKeyboard: true,
      builder: (_) => _TimetableTransferSheet(
        state: state,
        toolsBridge: widget.toolsBridge,
        viewingImported: _viewingImported,
        viewingWeek: _weekShown,
        activeCalendar: _activeCalendar,
        initialTab: initialTab,
      ),
    );
    if (!mounted || outcome == null) return;
    if (outcome.replacedCurrent) {
      setState(() {
        _viewingImportedId = null;
        _week = null;
        _weekSourceId = null;
        _weekTerm = null;
      });
      showMessage(context, '已将「${outcome.label}」设为我的课表');
    } else if (outcome.savedFriend != null) {
      _switchViewedSchedule(outcome.savedFriend!.id);
      showMessage(context, '已导入「${outcome.label}」，可随时切回我的课表');
    }
  }

  Future<void> _showScheduleSwitcher() async {
    await showWarmGlassSheet<void>(
      context: context,
      semanticLabel: '切换课表',
      builder: (sheetContext) => AnimatedBuilder(
        animation: state,
        builder: (_, _) => _ScheduleSwitcherSheet(
          state: state,
          viewingImportedId: _viewingImported?.id,
          onSelect: (id) {
            Navigator.pop(sheetContext);
            _switchViewedSchedule(id);
          },
          onRename: (item) async {
            final next = await _promptRenameImported(item);
            if (!mounted || next == null) return;
            final ok = await state.renameImportedSchedule(item.id, next);
            if (mounted && ok) showMessage(context, '已重命名为「$next」');
          },
          onDelete: (item) async {
            final confirmed = await showWarmPaperConfirmDialog(
              context: context,
              title: '删除他人课表？',
              message: '将移除本地保存的「${item.label}」，不会影响你自己的教务课表。',
              cancelLabel: '取消',
              confirmLabel: '确认删除',
              tone: WarmConfirmTone.destructive,
            );
            if (!confirmed || !mounted) return;
            final wasViewing = _viewingImportedId == item.id;
            final ok = await state.deleteImportedSchedule(item.id);
            if (!mounted || !ok) return;
            if (wasViewing) {
              setState(() {
                _viewingImportedId = null;
                _week = null;
                _weekSourceId = null;
                _weekTerm = null;
              });
            }
            showMessage(context, '已删除「${item.label}」');
            if (state.importedSchedules.isEmpty && sheetContext.mounted) {
              Navigator.pop(sheetContext);
            }
          },
          onImportNew: () {
            Navigator.pop(sheetContext);
            unawaited(_showTransferSheet(initialTab: 1));
          },
        ),
      ),
    );
  }

  Future<String?> _promptRenameImported(ImportedSchedule item) async {
    final controller = TextEditingController(text: item.label);
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (dialog) => AlertDialog(
          backgroundColor: _TtColors.of(dialog).card,
          title: const Text('重命名课表'),
          content: TextField(
            controller: controller,
            maxLength: 24,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '课表名称',
              counterText: '',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) Navigator.pop(dialog, value.trim());
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final text = controller.text.trim();
                if (text.isNotEmpty) Navigator.pop(dialog, text);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      );
      return result;
    } finally {
      controller.dispose();
    }
  }

  Future<void> _showMoreOptions() async {
    final term = _term;
    final viewingImported = _viewingImported;
    final choice = await showWarmGlassSheet<String>(
      context: context,
      semanticLabel: '更多选项',
      builder: (sheetContext) => AnimatedBuilder(
        animation: state,
        builder: (context, _) {
          final tc = _TtColors.of(context);
          final colors = Theme.of(context).colorScheme;
          final warm = isWarmToday(context);
          final book = state.courseBook;
          final editCount = book?.edits.length ?? 0;
          final hasPending =
              book != null && book.edits.values.any(book.pending);
          final editSubtitle = editCount == 0
              ? '暂无本地修改'
              : hasPending
              ? '已修改 $editCount 条 · 有待确认'
              : '已修改 $editCount 条';
          final hasBg = state.timetableBackground.hasImage;
          final bgSubtitle = hasBg
              ? '已自定义背景 · 可见度 ${(state.timetableBackground.imageOpacity * 100).round()}%'
              : '从相册选择图片作为课表背景';
          final friendCount = state.importedSchedules.length;
          final switcherSubtitle = viewingImported != null
              ? '当前查看「${viewingImported.label}」· 共 $friendCount 份他人课表'
              : '当前查看「我的课表」· 共 $friendCount 份他人课表';
          final rowTitleStyle = TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: tc.ink,
          );
          final rowSubtitleStyle = TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w400,
            color: tc.muted,
            fontFeatures: _figures,
          );
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '更多选项',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: tc.ink,
                  ),
                ),
                const SizedBox(height: 14),
                WarmGroupedCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      WarmGroupRow(
                        key: const ValueKey('timetable-background-entry'),
                        minHeight: 64,
                        leading: WarmIconBadge(
                          icon: CupertinoIcons.photo,
                          background: Colors.transparent,
                          foreground: tc.dark
                              ? const Color(0xFF9EC5FF)
                              : (warm
                                    ? const Color(0xFF2D66CC)
                                    : colors.primary),
                        ),
                        title: Text('课表背景', style: rowTitleStyle),
                        subtitle: Text(bgSubtitle, style: rowSubtitleStyle),
                        trailing: const WarmChevron(),
                        onTap: () => Navigator.pop(sheetContext, 'background'),
                      ),
                      const WarmCardDivider(indent: 52, endIndent: 16),
                      WarmGroupRow(
                        key: const ValueKey('timetable-transfer-entry'),
                        minHeight: 64,
                        leading: WarmIconBadge(
                          icon: CupertinoIcons.arrow_up_arrow_down,
                          background: Colors.transparent,
                          foreground: tc.dark
                              ? const Color(0xFFC3A6FF)
                              : (warm
                                    ? const Color(0xFF6F4DB8)
                                    : colors.primary),
                        ),
                        title: Text('导出 / 导入课表', style: rowTitleStyle),
                        subtitle: Text(
                          '一键分享口令、导出文件或导入他人课表',
                          style: rowSubtitleStyle,
                        ),
                        trailing: const WarmChevron(),
                        onTap: () => Navigator.pop(sheetContext, 'transfer'),
                      ),
                      if (friendCount > 0) ...[
                        const WarmCardDivider(indent: 52, endIndent: 16),
                        WarmGroupRow(
                          key: const ValueKey('timetable-switch-entry'),
                          minHeight: 64,
                          leading: WarmIconBadge(
                            icon: CupertinoIcons.person_2,
                            background: Colors.transparent,
                            foreground: tc.dark
                                ? const Color(0xFFF29AB8)
                                : (warm
                                      ? const Color(0xFFB83B6A)
                                      : colors.primary),
                          ),
                          title: Text('切换 / 管理课表', style: rowTitleStyle),
                          subtitle: Text(
                            switcherSubtitle,
                            style: rowSubtitleStyle,
                          ),
                          trailing: const WarmChevron(),
                          onTap: () => Navigator.pop(sheetContext, 'switch'),
                        ),
                      ],
                    ],
                  ),
                ),
                if (viewingImported == null && state.schedule != null) ...[
                  const SizedBox(height: 12),
                  WarmGroupedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        WarmGroupRow(
                          key: const ValueKey('timetable-local-edits'),
                          minHeight: 64,
                          leading: Badge(
                            isLabelVisible: hasPending,
                            child: WarmIconBadge(
                              icon: CupertinoIcons.pencil_ellipsis_rectangle,
                              background: tc.dark
                                  ? const Color(0xFF2B271F)
                                  : (warm
                                        ? const Color(0xFFF3ECE0)
                                        : colors.primaryContainer),
                              foreground: tc.dark
                                  ? const Color(0xFFF6C481)
                                  : (warm
                                        ? const Color(0xFF8A5A1E)
                                        : colors.onPrimaryContainer),
                            ),
                          ),
                          title: Text('本地修改', style: rowTitleStyle),
                          subtitle: Text(editSubtitle, style: rowSubtitleStyle),
                          trailing: const WarmChevron(),
                          onTap: () => Navigator.pop(sheetContext, 'edits'),
                        ),
                        const WarmCardDivider(indent: 52, endIndent: 16),
                        WarmGroupRow(
                          key: const ValueKey('timetable-calibrate-week'),
                          minHeight: 64,
                          leading: WarmIconBadge(
                            icon: CupertinoIcons.calendar,
                            background: tc.dark
                                ? const Color(0xFF1A2E24)
                                : (warm
                                      ? WarmPaper.lessonBackground
                                      : colors.primaryContainer),
                            foreground: tc.dark
                                ? const Color(0xFF6FD4B0)
                                : (warm
                                      ? WarmPaper.lesson
                                      : colors.onPrimaryContainer),
                          ),
                          title: Text('校准当前周次', style: rowTitleStyle),
                          subtitle: Text(
                            '调整校历第一周起始日期',
                            style: rowSubtitleStyle,
                          ),
                          trailing: const WarmChevron(),
                          onTap: state.busy
                              ? null
                              : () => Navigator.pop(sheetContext, 'calibrate'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'background':
        await _showBackgroundSheet();
        return;
      case 'transfer':
        await _showTransferSheet(
          initialTab: _activeSchedule == null ? 1 : 0,
        );
        return;
      case 'switch':
        await _showScheduleSwitcher();
        return;
      case 'calibrate':
        await _calibrate(term);
        return;
      case 'edits':
        final book = state.courseBook;
        if (book == null) {
          showMessage(context, '请先同步课表');
          return;
        }
        await _localChanges(book);
        return;
    }
  }

  Future<void> _chooseWeek() async {
    final viewingImported = _viewingImported;
    if (viewingImported != null) {
      final weekChoice = await _sheet<int>(context, (sheet) {
        final tc = _TtColors.of(sheet);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${viewingImported.label} · 选择周次',
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              viewingImported.termLabel,
              style: TextStyle(color: tc.muted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, bounds) {
                final columns = (bounds.maxWidth / 56).floor().clamp(1, 6);
                final width = (bounds.maxWidth - (columns - 1) * 8) / columns;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 1; i <= _maxWeek; i++)
                      _WeekOption(
                        week: i,
                        width: width,
                        selected: _weekShown == i,
                        current: i == _activeCurrentWeek,
                        onTap: () => Navigator.pop(sheet, i),
                      ),
                  ],
                );
              },
            ),
          ],
        );
      });
      if (mounted && weekChoice != null) {
        _selectWeek(weekChoice);
      }
      return;
    }
    final term = _term;
    final terms = {...state.semesterChoices, term}.toList()
      ..sort((a, b) => b.sortKey.compareTo(a.sortKey));
    final meta = state.scheduleMeta;
    final cached = meta?.fetchedAt ?? state.schedule?.fetchedAt;
    var calibrate = false;
    final choice = await _sheet<({Semester term, int? week})>(context, (sheet) {
      final tc = _TtColors.of(sheet);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '学期与周次',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          SemesterSelectorBar(
            key: const ValueKey('schedule-term'),
            label: term.label,
            busy: state.busy,
            onTap: () async {
              final selection = await showSemesterWheelSheet(
                context: sheet,
                choices: terms,
                initialSemester: term,
              );
              if (!sheet.mounted || selection?.semester == null) return;
              final next = selection!.semester!;
              if (next != term) {
                Navigator.pop(sheet, (term: next, week: null));
              }
            },
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: state.busy
                ? null
                : () {
                    calibrate = true;
                    Navigator.pop(sheet);
                  },
            icon: const Icon(CupertinoIcons.calendar),
            label: const Text('校准当前周次'),
          ),
          LayoutBuilder(
            builder: (context, bounds) {
              final columns = (bounds.maxWidth / 56).floor().clamp(1, 6);
              final width = (bounds.maxWidth - (columns - 1) * 8) / columns;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 1; i <= _maxWeek; i++)
                    _WeekOption(
                      week: i,
                      width: width,
                      selected: _weekShown == i,
                      current: i == state.currentWeek,
                      onTap: () => Navigator.pop(sheet, (term: term, week: i)),
                    ),
                ],
              );
            },
          ),
          if (cached != null) ...[
            const SizedBox(height: 16),
            Text(
              cachedHint(cached),
              style: TextStyle(color: tc.muted, fontSize: 12),
            ),
          ],
          if (meta?.notice != null)
            Text(
              meta!.notice!,
              style: TextStyle(color: tc.muted, fontSize: 12),
            ),
        ],
      );
    });
    if (!mounted) return;
    if (calibrate) {
      await _calibrate(term);
      return;
    }
    if (choice == null) return;
    if (choice.term != term) {
      await _refresh(term: choice.term, resetWeek: true);
    } else if (choice.week != null && _term == term) {
      _selectWeek(choice.week!);
    }
  }

  Future<void> _calibrate(Semester term) async {
    if (state.schedule == null || state.scheduleMeta?.termKey != term.key) {
      showMessage(context, '请先同步课表，再校准当前周次');
      return;
    }
    final monday = SemesterCalendar.mondayOf(state.now());
    final sunday = SemesterCalendar.shift(monday, 6);
    final format = SemesterCalendar.dateKey;
    final max = _maxWeek;
    var selected = state.currentWeek.clamp(1, max);
    final result = await _sheet<int>(
      context,
      (sheet) => StatefulBuilder(
        builder: (context, update) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '校准当前周次',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Text(term.label),
            Text(
              '本周 ${format(monday)} 至 ${format(sunday)}',
              style: TextStyle(
                color: _TtColors.of(context).muted,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),
            DropdownButton<int>(
              value: selected,
              isExpanded: true,
              dropdownColor: _TtColors.of(context).card,
              menuMaxHeight: 320,
              items: [
                for (var i = 1; i <= max; i++)
                  DropdownMenuItem(value: i, child: Text('第 $i 周')),
              ],
              onChanged: (value) => update(() => selected = value ?? selected),
            ),
            Text(
              '第一周周一  ${format(SemesterCalendar.inferStart(monday, selected))}',
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(sheet, selected),
              child: const Text('确认校准'),
            ),
            if (state.calibratedStart != null)
              TextButton(
                onPressed: () => Navigator.pop(sheet, 0),
                child: const Text('恢复默认周次'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || result == null) return;
    if (result == 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('恢复默认周次？'),
          content: Text('${term.label} 将恢复默认校历，保留自定义作息。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('确认恢复'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    final saved =
        monday == SemesterCalendar.mondayOf(state.now()) &&
        await state.setCurrentWeek(term.key, result == 0 ? null : result);
    if (!mounted) return;
    if (saved) {
      setState(() => _week = null);
    } else {
      showMessage(context, '周次未保存，请重新打开校准面板后重试');
    }
  }

  Future<void> _showBlock(_MergedCourseBlock block, int pageWeek) async {
    if (_viewingImported != null) {
      await _showImportedBlock(block);
      return;
    }
    if (!block.isMerged) {
      await _showCourse(block.primary, pageWeek);
      return;
    }
    final book = state.courseBook;
    final segments = block.courses;
    final weekday = ScheduleData.weekdayNames[block.day - 1];
    final mergedPeriod =
        '第${block.startSection}-${block.endSection}节（${segments.map((c) => c.periodLabel).join(' + ')}）';
    final mergedTimes = [for (final c in segments) state.timeRangeFor(c)]
        .where((t) => t.isNotEmpty)
        .join(' · ');
    var selectedIndex = 0;

    final result = await _sheet<({Course course, _CourseAction action})>(
      context,
      (sheet) => StatefulBuilder(
        builder: (context, update) {
          final tc = _TtColors.of(context);
          final selected = segments[selectedIndex];
          final edit = book?.lookup(selected);
          final weeks = selected.rawWeeks.isNotEmpty
              ? selected.rawWeeks
              : selected.weeks.isEmpty
              ? '每周'
              : '第 ${selected.weeks.join('、')} 周';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                selected.name,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              _row(
                '时间',
                [
                  '$weekday · $mergedPeriod',
                  if (mergedTimes.isNotEmpty) mergedTimes,
                ].join('\n'),
              ),
              _row('教室', selected.room),
              _row('教师', selected.teacher),
              _row('周次', weeks),
              if (selected.flag.isNotEmpty) _row('备注', selected.flag),
              const SizedBox(height: 4),
              Text(
                '选择要操作的课段（共 ${segments.length} 段）',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: tc.muted,
                  fontFeatures: _figures,
                ),
              ),
              const SizedBox(height: 8),
              if (segments.length <= 3)
                WarmSegmentedControl<int>(
                  value: selectedIndex,
                  height: 36,
                  tabularFigures: true,
                  options: [
                    for (var i = 0; i < segments.length; i++)
                      WarmSegmentOption(
                        key: ValueKey('merged-segment-$i'),
                        value: i,
                        label: segments[i].periodLabel,
                      ),
                  ],
                  onChanged: (index) {
                    PaperHaptics.tick();
                    update(() => selectedIndex = index);
                  },
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < segments.length; i++)
                      ChoiceChip(
                        key: ValueKey('merged-segment-$i'),
                        label: Text(
                          segments[i].periodLabel,
                          style: const TextStyle(fontFeatures: _figures),
                        ),
                        selected: selectedIndex == i,
                        onSelected: (_) {
                          PaperHaptics.tick();
                          update(() => selectedIndex = i);
                        },
                      ),
                  ],
                ),
              const SizedBox(height: 14),
              if (edit == null)
                const Text('无法唯一识别该段排课，暂不能修改。')
              else
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () => Navigator.pop(sheet, (
                        course: selected,
                        action: _CourseAction.edit,
                      )),
                      child: const Text('编辑'),
                    ),
                    OutlinedButton(
                      onPressed: () => Navigator.pop(sheet, (
                        course: selected,
                        action: _CourseAction.delete,
                      )),
                      child: const Text('删除'),
                    ),
                    if (edit.changes > 0)
                      TextButton(
                        onPressed: () => Navigator.pop(sheet, (
                          course: selected,
                          action: _CourseAction.restore,
                        )),
                        child: const Text('恢复'),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
    if (!mounted || result == null || book == null) return;
    final edit = book.lookup(result.course);
    if (edit == null) return;
    await _actOnCourse(book, edit, result.course, pageWeek, result.action);
  }

  Future<void> _showImportedBlock(_MergedCourseBlock block) async {
    final primary = block.primary;
    final weekday = ScheduleData.weekdayNames[block.day - 1];
    final period = block.isMerged
        ? '第${block.startSection}-${block.endSection}节'
        : primary.periodLabel;
    final time = block.isMerged
        ? [for (final c in block.courses) state.timeRangeFor(c)]
            .where((t) => t.isNotEmpty)
            .join(' · ')
        : state.timeRangeFor(primary);
    final weeks = primary.rawWeeks.isNotEmpty
        ? primary.rawWeeks
        : primary.weeks.isEmpty
        ? '每周'
        : '第 ${primary.weeks.join('、')} 周';
    await _sheet<void>(
      context,
      (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            primary.name,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 18),
          _row(
            '时间',
            [weekday, period, if (time.isNotEmpty) time].join(' · '),
          ),
          _row('教室', primary.room),
          _row('教师', primary.teacher),
          _row('周次', weeks),
          if (primary.flag.isNotEmpty) _row('备注', primary.flag),
          const SizedBox(height: 4),
          Text(
            '他人课表仅支持查看，如需编辑可在导入时选择「设为我的课表」。',
            style: TextStyle(color: _TtColors.of(sheet).muted, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Future<void> _showCourse(Course course, int pageWeek) async {
    final book = state.courseBook;
    final edit = book?.lookup(course);
    final time = state.timeRangeFor(course);
    final weeks = course.rawWeeks.isNotEmpty
        ? course.rawWeeks
        : course.weeks.isEmpty
        ? '每周'
        : '第 ${course.weeks.join('、')} 周';
    final action = await _sheet<_CourseAction>(
      context,
      (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            course.name,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 18),
          _row(
            '时间',
            [
              ScheduleData.weekdayNames[course.day - 1],
              course.periodLabel,
              if (time.isNotEmpty) time,
            ].join(' · '),
          ),
          _row('教室', course.room),
          _row('教师', course.teacher),
          _row('周次', weeks),
          if (course.flag.isNotEmpty) _row('备注', course.flag),
          if (edit == null)
            const Text('无法唯一识别这条排课，暂不能修改。')
          else
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: () => Navigator.pop(sheet, _CourseAction.edit),
                  child: const Text('编辑'),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.pop(sheet, _CourseAction.delete),
                  child: const Text('删除'),
                ),
                if (edit.changes > 0)
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(sheet, _CourseAction.restore),
                    child: const Text('恢复'),
                  ),
              ],
            ),
        ],
      ),
    );
    if (!mounted || action == null || book == null || edit == null) return;
    await _actOnCourse(book, edit, course, pageWeek, action);
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 52,
          child: Text(
            label,
            style: TextStyle(color: _TtColors.of(context).muted),
          ),
        ),
        Expanded(
          child: Text(
            value.isEmpty ? '未注明' : value,
            style: const TextStyle(fontFeatures: _figures),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    final viewingImported = _viewingImported;
    final schedule = _activeSchedule;
    final calendar = _activeCalendar;
    final book = viewingImported == null ? state.courseBook : null;
    final term = _activeTerm;
    final week = _weekShown;
    final maxWeek = _maxWeek;
    final currentClamped = _activeCurrentWeek.clamp(1, maxWeek);
    final away = viewingImported != null
        ? week != currentClamped
        : (term != state.defaultSemester && !_isFallbackTerm) ||
              week != currentClamped;
    final bottom = math.max(
      100.0,
      MediaQuery.viewPaddingOf(context).bottom + 8,
    );
    final iconColor = tc.dark
        ? const Color(0xFFF2F0EA)
        : const Color(0xFF181816);
    final compact = MediaQuery.sizeOf(context).width < 360;
    final buttonWidth = compact ? 30.0 : 34.0;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final textScale = _scheduleTextScale(context);
    final axisWidth = _scheduleAxisWidth(textScale);
    final slotHeight = _scheduleSlotHeight(textScale);
    final titleTextScale = MediaQuery.textScalerOf(context)
        .scale(1.0)
        .clamp(1.0, 1.35);
    final hasPendingEdits = book != null && book.edits.values.any(book.pending);
    final hasImportedFriends = state.importedSchedules.isNotEmpty;

    return ValueListenableBuilder<TimetableBackgroundConfig?>(
      valueListenable: _backgroundPreview,
      builder: (context, previewBg, _) {
        final bg = previewBg ?? state.timetableBackground;
        final hasBg = bg.hasImage;
        final ambientActive = !hasBg && AmbientSurfaceScope.of(context);
        return Material(
          type: ambientActive ? MaterialType.transparency : MaterialType.canvas,
          color: ambientActive ? null : tc.paper,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasBg)
                Positioned.fill(
                  child: RepaintBoundary(
                    key: const ValueKey('timetable-custom-background'),
                    child: _TimetableBackgroundLayer(
                      config: bg,
                      veilColor: tc.paper,
                      imageBuilder: widget.backgroundImageBuilder,
                    ),
                  ),
                ),
              SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 12, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  key: const ValueKey('schedule-week-picker'),
                                  onTap: _chooseWeek,
                                  borderRadius: BorderRadius.circular(12),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    child: SizedBox(
                                      height: 22 * titleTextScale * 1.25,
                                      child: Row(
                                        children: [
                                          Flexible(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                '第 $week 周',
                                                maxLines: 1,
                                                textScaler: TextScaler.linear(
                                                  titleTextScale,
                                                ),
                                                style: TextStyle(
                                                  fontSize: 22,
                                                  height: 1.25,
                                                  fontWeight: FontWeight.w700,
                                                  color: tc.ink,
                                                  fontFeatures: _figures,
                                                ),
                                              ),
                                            ),
                                          ),
                                          Icon(
                                            CupertinoIcons.chevron_down,
                                            color: tc.ink,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (schedule != null) ...[
                                _GlassCapsule(
                                  dark: tc.dark,
                                  children: [
                                    _GlassCapsuleButton(
                                      buttonKey: const ValueKey(
                                        'schedule-previous-week',
                                      ),
                                      tooltip: '上一周',
                                      width: buttonWidth,
                                      enabled: week > 1,
                                      onTap: () => _selectWeek(_weekShown - 1),
                                      child: Icon(
                                        CupertinoIcons.chevron_left,
                                        size: 18,
                                        color: week > 1
                                            ? iconColor
                                            : iconColor.withValues(alpha: 0.28),
                                      ),
                                    ),
                                    _GlassCapsuleDivider(dark: tc.dark),
                                    _GlassCapsuleButton(
                                      buttonKey: const ValueKey(
                                        'schedule-next-week',
                                      ),
                                      tooltip: '下一周',
                                      width: buttonWidth,
                                      enabled: week < maxWeek,
                                      onTap: () => _selectWeek(_weekShown + 1),
                                      child: Icon(
                                        CupertinoIcons.chevron_right,
                                        size: 18,
                                        color: week < maxWeek
                                            ? iconColor
                                            : iconColor.withValues(alpha: 0.28),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 6),
                              ],
                              _GlassCapsule(
                                dark: tc.dark,
                                children: [
                                  if (schedule != null &&
                                      viewingImported == null) ...[
                                    _GlassCapsuleButton(
                                      buttonKey: const ValueKey(
                                        'timetable-add-course',
                                      ),
                                      tooltip: '添加课程',
                                      width: buttonWidth,
                                      enabled: true,
                                      onTap: () => _addCourse(week),
                                      child: Icon(
                                        CupertinoIcons.plus,
                                        size: 18,
                                        color: iconColor,
                                      ),
                                    ),
                                    _GlassCapsuleDivider(dark: tc.dark),
                                  ],
                                  _GlassCapsuleButton(
                                    buttonKey: const ValueKey('timetable-more'),
                                    tooltip: '更多选项',
                                    width: buttonWidth,
                                    enabled: true,
                                    onTap: _showMoreOptions,
                                    child: Badge(
                                      isLabelVisible: hasPendingEdits,
                                      child: Icon(
                                        CupertinoIcons.ellipsis,
                                        size: 18,
                                        color: iconColor,
                                      ),
                                    ),
                                  ),
                                  if (viewingImported == null) ...[
                                    _GlassCapsuleDivider(dark: tc.dark),
                                    _GlassCapsuleButton(
                                      buttonKey: const ValueKey('refresh-课表'),
                                      tooltip: '刷新课表',
                                      width: buttonWidth,
                                      enabled: !state.busy,
                                      onTap: () => _refresh(
                                        term: (term == state.defaultSemester ||
                                                _isFallbackTerm)
                                            ? null
                                            : term,
                                      ),
                                      child: SizedBox.square(
                                        dimension: 18,
                                        child: Center(
                                          child: AnimatedSwitcher(
                                            duration: reduced
                                                ? Duration.zero
                                                : const Duration(
                                                    milliseconds: 200,
                                                  ),
                                            child: state.busy
                                                ? DotMatrixLoader(
                                                    key: const ValueKey(
                                                      'schedule-loader',
                                                    ),
                                                    size: 15,
                                                    color: iconColor,
                                                  )
                                                : Icon(
                                                    CupertinoIcons
                                                        .arrow_clockwise,
                                                    key: const ValueKey(
                                                      'schedule-refresh',
                                                    ),
                                                    size: 18,
                                                    color: iconColor,
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          SizedBox(
                            height: 26,
                            child: Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: viewingImported != null
                                        ? _showScheduleSwitcher
                                        : _chooseWeek,
                                    borderRadius: BorderRadius.circular(8),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          viewingImported != null
                                              ? '正在查看 · ${viewingImported.label} · ${viewingImported.termLabel}'
                                              : '${term.label}${schedule != null && !state.hasSession ? ' · 离线' : ''}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: viewingImported != null
                                                ? tc.ink
                                                : tc.muted,
                                            fontSize: 11,
                                            fontWeight: viewingImported != null
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                            fontFeatures: _figures,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (viewingImported != null)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 6),
                                    child: _GlassCapsule(
                                      dark: tc.dark,
                                      height: 26,
                                      children: [
                                        _GlassCapsuleTextButton(
                                          buttonKey: const ValueKey(
                                            'timetable-back-mine',
                                          ),
                                          tooltip: '切回我的课表',
                                          label: '切回我的',
                                          height: 26,
                                          enabled: true,
                                          textColor: iconColor,
                                          onTap: () =>
                                              _switchViewedSchedule(null),
                                        ),
                                      ],
                                    ),
                                  )
                                else if (hasImportedFriends)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 6),
                                    child: _GlassCapsule(
                                      dark: tc.dark,
                                      height: 26,
                                      children: [
                                        _GlassCapsuleTextButton(
                                          buttonKey: const ValueKey(
                                            'timetable-switch-pill',
                                          ),
                                          tooltip: '切换他人课表',
                                          label: '切换课表',
                                          height: 26,
                                          enabled: true,
                                          textColor: iconColor,
                                          onTap: _showScheduleSwitcher,
                                        ),
                                      ],
                                    ),
                                  ),
                                Builder(
                                  builder: (_) {
                                    final pill = away
                                        ? Padding(
                                            padding: const EdgeInsets.only(
                                              left: 6,
                                            ),
                                            child: _GlassCapsule(
                                              dark: tc.dark,
                                              height: 26,
                                              children: [
                                                _GlassCapsuleTextButton(
                                                  buttonKey: const ValueKey(
                                                    'timetable-back-today',
                                                  ),
                                                  tooltip: '回到本周',
                                                  label: '本周',
                                                  height: 26,
                                                  enabled: !state.busy,
                                                  textColor: state.busy
                                                      ? iconColor.withValues(
                                                          alpha: 0.35,
                                                        )
                                                      : iconColor,
                                                  onTap: _returnToCurrent,
                                                ),
                                              ],
                                            ),
                                          )
                                        : const SizedBox.shrink();
                                    if (reduced) return pill;
                                    return AnimatedSize(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      alignment: Alignment.centerRight,
                                      child: AnimatedOpacity(
                                        opacity: away ? 1.0 : 0.0,
                                        duration: const Duration(
                                          milliseconds: 160,
                                        ),
                                        curve: Curves.easeOutCubic,
                                        child: pill,
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (schedule == null)
                      Expanded(
                        child: WarmPullToRefresh(
                          topOffset: 8,
                          busy: state.busy,
                          onRefresh: () => _refresh(
                            term: (term == state.defaultSemester ||
                                    _isFallbackTerm)
                                ? null
                                : term,
                          ),
                          child: ListView(
                            physics:
                                const TautBouncingScrollPhysics.pullToRefresh(),
                            padding: EdgeInsets.only(bottom: bottom),
                            children: [
                              LoginHint(
                                state: state,
                                message: '登录教务后刷新即可获取本学期课表',
                              ),
                              Center(
                                child: OutlinedButton.icon(
                                  key: const ValueKey('timetable-empty-import'),
                                  onPressed: () =>
                                      _showTransferSheet(initialTab: 1),
                                  icon: const Icon(
                                    CupertinoIcons.square_arrow_down,
                                    size: 17,
                                  ),
                                  label: const Text('一键导入他人课表'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: _WeekPager(
                          key: ValueKey((
                            viewingImported?.id,
                            term,
                            maxWeek,
                            calendar?.start,
                          )),
                          week: week,
                          count: maxWeek,
                          onSelect: _selectWeek,
                          buildWeek: (pageWeek) {
                            final dates = calendar?.dates(pageWeek);
                            final now = state.now();
                            final isCurrentWeek =
                                pageWeek == _activeCurrentWeek;
                            final todayIndex = _todayColumnIndex(
                              dates,
                              now,
                              isCurrentWeek,
                            );
                            final pageCourses = schedule.coursesFor(
                              week: pageWeek,
                            );
                            return Column(
                              key: ValueKey('schedule-page-$pageWeek'),
                              children: [
                                _WeekHeader(
                                  dates: dates,
                                  now: now,
                                  isCurrentWeek: isCurrentWeek,
                                  axisWidth: axisWidth,
                                ),
                                Expanded(
                                  child: _WeekGrid(
                                    courses: pageCourses,
                                    slots: state.slots,
                                    bottom: bottom,
                                    todayIndex: todayIndex,
                                    now: now,
                                    busy: state.busy,
                                    axisWidth: axisWidth,
                                    slotHeight: slotHeight,
                                    textScale: textScale,
                                    hasBackground: hasBg,
                                    ambientActive: ambientActive,
                                    cardOpacity: bg.cardOpacity,
                                    onRefresh: viewingImported != null
                                        ? () async {
                                            if (mounted) {
                                              showMessage(
                                                context,
                                                '正在查看他人课表，切回「我的课表」可刷新教务数据',
                                              );
                                            }
                                          }
                                        : () => _refresh(
                                            term: (term ==
                                                        state.defaultSemester ||
                                                    _isFallbackTerm)
                                                ? null
                                                : term,
                                          ),
                                    onBlock: (block) =>
                                        _showBlock(block, pageWeek),
                                    onAddAt: viewingImported == null
                                        ? (day, section) => _addCourse(
                                            pageWeek,
                                            day: day,
                                            section: section,
                                          )
                                        : null,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

Future<T?> _sheet<T>(
  BuildContext context,
  WidgetBuilder content, {
  bool lockFrameOnKeyboard = false,
  bool scrollable = true,
}) {
  final tc = _TtColors.of(context);
  return showWarmGlassSheet<T>(
    context: context,
    lockFrameOnKeyboard: lockFrameOnKeyboard,
    builder: (sheetContext) {
      final inner = DefaultTextStyle(
        style: TextStyle(color: tc.ink, fontSize: 15, height: 1.4),
        child: content(sheetContext),
      );
      if (!scrollable) return inner;
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: inner,
      );
    },
  );
}

class _GlassCapsule extends StatelessWidget {
  const _GlassCapsule({
    required this.dark,
    required this.children,
    this.height = defaultHeight,
  });

  static const double defaultHeight = 36.0;

  final bool dark;
  final double height;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final reducedGlass = ReducedGlassScope.of(context);
    final fillColor = reducedGlass
        ? (dark ? const Color(0xEB222220) : const Color(0xF2FCFBF8))
        : (dark ? const Color(0xAD282826) : const Color(0xB8FCFBF8));
    final borderColor = reducedGlass
        ? (dark ? const Color(0x1AFFFFFF) : WarmPaper.border)
        : (dark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.white.withValues(alpha: 0.88));
    final shadows = dark
        ? const [
            BoxShadow(
              color: Color(0x38000000),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ]
        : const [
            BoxShadow(
              color: Color(0x12181816),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
            BoxShadow(
              color: Color(0x06181816),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ];

    final inner = DecoratedBox(
      decoration: ShapeDecoration(
        color: fillColor,
        shape: StadiumBorder(side: BorderSide(color: borderColor, width: 0.8)),
      ),
      child: SizedBox(
        height: height,
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );

    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        shadows: shadows,
      ),
      child: ClipPath(
        clipper: const ShapeBorderClipper(shape: StadiumBorder()),
        child: reducedGlass
            ? inner
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: inner,
              ),
      ),
    );
  }
}

class _GlassCapsuleButton extends StatelessWidget {
  const _GlassCapsuleButton({
    required this.buttonKey,
    required this.tooltip,
    required this.width,
    required this.enabled,
    required this.onTap,
    required this.child,
  });

  final Key buttonKey;
  final String tooltip;
  final double width;
  final bool enabled;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        child: PaperPressable(
          key: buttonKey,
          weight: PressWeight.light,
          borderRadius: BorderRadius.circular(999),
          haptic: false,
          onTap: enabled
              ? () {
                  PaperHaptics.tap();
                  onTap();
                }
              : null,
          child: SizedBox(
            width: width,
            height: _GlassCapsule.defaultHeight,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class _GlassCapsuleTextButton extends StatelessWidget {
  const _GlassCapsuleTextButton({
    required this.buttonKey,
    required this.tooltip,
    required this.label,
    required this.height,
    required this.enabled,
    required this.textColor,
    required this.onTap,
  });

  final Key buttonKey;
  final String tooltip;
  final String label;
  final double height;
  final bool enabled;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context)
        .scale(1.0)
        .clamp(1.0, 1.15);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        child: PaperPressable(
          key: buttonKey,
          weight: PressWeight.light,
          borderRadius: BorderRadius.circular(999),
          haptic: false,
          onTap: enabled
              ? () {
                  PaperHaptics.tap();
                  onTap();
                }
              : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: 42, minHeight: height),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  textScaler: TextScaler.linear(textScale),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassCapsuleDivider extends StatelessWidget {
  const _GlassCapsuleDivider({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 0.5,
      height: 18,
      child: ColoredBox(
        color: dark ? const Color(0x1EFFFFFF) : const Color(0x16181816),
      ),
    );
  }
}

class _WeekOption extends StatelessWidget {
  const _WeekOption({
    required this.week,
    required this.width,
    required this.current,
    required this.selected,
    required this.onTap,
  });

  final int week;
  final double width;
  final bool current;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    final color = selected ? tc.card : tc.ink;
    return SizedBox(
      width: width,
      height: 52,
      child: Material(
        color: selected ? tc.ink : tc.oat,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('schedule-week-$week'),
          onTap: onTap,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$week',
                    style: TextStyle(color: color, fontWeight: FontWeight.w600),
                  ),
                  if (current)
                    Text(
                      '本周',
                      style: TextStyle(
                        color: selected ? tc.card : tc.green,
                        fontSize: 10,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
