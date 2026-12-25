import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/course_edits.dart';
import '../../core/models/course.dart';
import '../../core/models/schedule_data.dart';
import '../../core/semester.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/dot_matrix_loader.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../theme/palette.dart';
import 'week_grid_layout.dart';

part 'week_grid.dart';
part 'course_editor.dart';
part 'course_actions.dart';

const _paper = Color(0xFFF6F5F0);
const _card = Color(0xFFFCFBF8);
const _line = Color(0xFFE5E2D9);
const _oat = Color(0xFFEAE8E1);
const _ink = Color(0xFF181816);
const _muted = Color(0xFF6E6C66);
const _green = Color(0xFF15803D);

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key, required this.state});
  final AppState state;

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  int? _week;
  Semester? _weekTerm;
  DateTime? _browsedMonday;
  AppState get state => widget.state;
  Semester get _term =>
      state.selectedSemester ??
      Semester.fromKey(state.schedule?.semester) ??
      state.defaultSemester;
  int get _maxWeek => state.schedule?.maxWeek ?? 20;
  int get _weekShown =>
      (_weekTerm == _term &&
                  _browsedMonday == SemesterCalendar.mondayOf(state.now())
              ? _week ?? state.currentWeek
              : state.currentWeek)
          .clamp(1, _maxWeek);

  void _selectWeek(int week) {
    if (week < 1 || week > _maxWeek) return;
    if (week != _weekShown) PaperHaptics.tick();
    setState(() {
      _weekTerm = _term;
      _browsedMonday = SemesterCalendar.mondayOf(state.now());
      _week = week == state.currentWeek ? null : week;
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
    if (_term != state.defaultSemester || state.schedule == null) {
      _refresh(resetWeek: true);
    } else {
      _selectWeek(state.currentWeek.clamp(1, _maxWeek));
    }
  }

  Future<void> _chooseWeek() async {
    final term = _term;
    final terms = {...state.semesterChoices, term}.toList()
      ..sort((a, b) => b.sortKey.compareTo(a.sortKey));
    final meta = state.scheduleMeta;
    final cached = meta?.fetchedAt ?? state.schedule?.fetchedAt;
    var calibrate = false;
    final choice = await _sheet<({Semester term, int? week})>(
      context,
      (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '学期与周次',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: BoxDecoration(
              color: _paper,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _line),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<Semester>(
                key: const ValueKey('schedule-term'),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                dropdownColor: _card,
                menuMaxHeight: 416,
                borderRadius: BorderRadius.circular(14),
                isExpanded: true,
                value: term,
                style: const TextStyle(fontSize: 14, color: _ink),
                items: [
                  for (final item in terms)
                    DropdownMenuItem(
                      value: item,
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: state.busy
                    ? null
                    : (next) {
                        if (next != null && next != term) {
                          Navigator.pop(sheet, (term: next, week: null));
                        }
                      },
              ),
            ),
          ),
          TextButton.icon(
            onPressed: state.busy
                ? null
                : () {
                    calibrate = true;
                    Navigator.pop(sheet);
                  },
            icon: const Icon(Icons.calendar_month_outlined),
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
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ],
          if (meta?.notice != null)
            Text(
              meta!.notice!,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
        ],
      ),
    );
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
              style: const TextStyle(color: _muted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            DropdownButton<int>(
              value: selected,
              isExpanded: true,
              dropdownColor: _card,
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
          child: Text(label, style: const TextStyle(color: _muted)),
        ),
        Expanded(child: Text(value.isEmpty ? '未注明' : value)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final schedule = state.schedule;
    final book = state.courseBook;
    final term = _term;
    final week = _weekShown;
    final maxWeek = _maxWeek;
    final away = term != state.defaultSemester || week != state.currentWeek;
    final bottom = math.max(100.0, MediaQuery.paddingOf(context).bottom + 8);
    return Material(
      color: _paper,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
              child: IconButtonTheme(
                data: IconButtonThemeData(
                  style: IconButton.styleFrom(
                    visualDensity: MediaQuery.sizeOf(context).width < 380
                        ? VisualDensity.compact
                        : VisualDensity.standard,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        key: const ValueKey('schedule-week-picker'),
                        onTap: _chooseWeek,
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                height:
                                    MediaQuery.textScalerOf(context).scale(22) *
                                    1.25,
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '第 $week 周',
                                          maxLines: 1,
                                          style: const TextStyle(
                                            fontSize: 22,
                                            height: 1.25,
                                            fontWeight: FontWeight.w800,
                                            color: _ink,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.arrow_drop_down_rounded,
                                      color: _ink,
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${term.label}${schedule != null && !state.hasSession ? ' · 离线' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (schedule != null)
                      PopupMenuButton<bool>(
                        key: const ValueKey('course-menu'),
                        tooltip: '添加课程或管理本地修改',
                        color: _card,
                        icon: Badge(
                          isLabelVisible:
                              book != null &&
                              book.edits.values.any(book.pending),
                          child: const Icon(Icons.add_circle_outline_rounded),
                        ),
                        onSelected: (add) => _manageCourses(add, week),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: true, child: Text('添加课程')),
                          PopupMenuItem(value: false, child: Text('本地修改')),
                        ],
                      ),
                    if (schedule != null) ...[
                      IconButton(
                        key: const ValueKey('schedule-previous-week'),
                        tooltip: '上一周',
                        onPressed: week > 1
                            ? () => _selectWeek(_weekShown - 1)
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      IconButton(
                        key: const ValueKey('schedule-next-week'),
                        tooltip: '下一周',
                        onPressed: week < maxWeek
                            ? () => _selectWeek(_weekShown + 1)
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                    IconButton(
                      key: const ValueKey('schedule-current-term'),
                      tooltip: '回到本周',
                      color: _ink,
                      onPressed: state.busy ? null : _returnToCurrent,
                      icon: Badge(
                        isLabelVisible: away,
                        backgroundColor: _green,
                        child: const Icon(Icons.my_location_rounded, size: 21),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('refresh-课表'),
                      tooltip: '刷新课表',
                      color: _ink,
                      onPressed: state.busy
                          ? null
                          : () {
                              PaperHaptics.tap();
                              _refresh(
                                term: term == state.defaultSemester
                                    ? null
                                    : term,
                              );
                            },
                      icon: state.busy
                          ? const DotMatrixLoader(size: 16, color: _ink)
                          : const Icon(Icons.refresh_rounded, size: 23),
                    ),
                  ],
                ),
              ),
            ),
            if (schedule == null)
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(bottom: bottom),
                  children: [
                    LoginHint(state: state, message: '登录教务后刷新即可获取本学期课表'),
                  ],
                ),
              )
            else
              Expanded(
                child: _WeekPager(
                  key: ValueKey((term, maxWeek, state.calendar?.start)),
                  week: week,
                  count: maxWeek,
                  onSelect: _selectWeek,
                  buildWeek: (pageWeek) {
                    final dates = state.calendar?.dates(pageWeek);
                    final now = state.now();
                    final isCurrentWeek = pageWeek == state.currentWeek;
                    final todayIndex = _todayColumnIndex(
                      dates,
                      now,
                      isCurrentWeek,
                    );
                    return Column(
                      key: ValueKey('schedule-page-$pageWeek'),
                      children: [
                        _WeekHeader(
                          dates: dates,
                          now: now,
                          isCurrentWeek: isCurrentWeek,
                        ),
                        Expanded(
                          child: _WeekGrid(
                            courses: schedule.coursesFor(week: pageWeek),
                            slots: state.slots,
                            bottom: bottom,
                            todayIndex: todayIndex,
                            now: now,
                            onCourse: (course) => _showCourse(course, pageWeek),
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
    );
  }
}

Future<T?> _sheet<T>(BuildContext context, WidgetBuilder content) =>
    showModalBottomSheet<T>(
      context: context,
      backgroundColor: _card,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: _line),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: DefaultTextStyle(
            style: const TextStyle(color: _ink, fontSize: 15, height: 1.4),
            child: content(context),
          ),
        ),
      ),
    );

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
    final color = selected ? _card : _ink;
    return SizedBox(
      width: width,
      height: 52,
      child: Material(
        color: selected ? _ink : _oat,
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
                        color: selected ? _card : _green,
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
