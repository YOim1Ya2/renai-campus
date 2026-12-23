import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/models/course.dart';
import '../../core/models/schedule_data.dart';
import '../../core/semester.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/portal_widgets.dart';
import 'week_grid_layout.dart';

part 'week_grid.dart';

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
  AppState get state => widget.state;
  Semester get _term =>
      state.selectedSemester ??
      Semester.fromKey(state.schedule?.semester) ??
      state.defaultSemester;
  int get _maxWeek => state.schedule?.maxWeek ?? 20;
  int get _weekShown =>
      (_weekTerm == _term ? _week ?? state.currentWeek : state.currentWeek)
          .clamp(1, _maxWeek);

  void _selectWeek(int week) {
    if (week < 1 || week > _maxWeek) return;
    setState(() {
      _weekTerm = _term;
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
      _selectWeek(state.currentWeek);
    }
  }

  Future<void> _chooseWeek() async {
    final term = _term;
    final terms = {...state.semesterChoices, term}.toList()
      ..sort((a, b) => b.sortKey.compareTo(a.sortKey));
    final meta = state.scheduleMeta;
    final cached = meta?.fetchedAt ?? state.schedule?.fetchedAt;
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
          const SizedBox(height: 18),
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
                      current:
                          term == state.defaultSemester &&
                          i == state.currentWeek,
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
    if (!mounted || choice == null) return;
    if (choice.term != term) {
      await _refresh(term: choice.term, resetWeek: true);
    } else if (choice.week != null && _term == term) {
      _selectWeek(choice.week!);
    }
  }

  void _showCourse(Course course) {
    final time = state.timeRangeFor(course);
    final weeks = course.rawWeeks.isNotEmpty
        ? course.rawWeeks
        : course.weeks.isEmpty
        ? '未注明'
        : '第 ${course.weeks.join('、')} 周';
    _sheet<void>(
      context,
      (_) => Column(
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
        ],
      ),
    );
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
                        : () => _refresh(
                            term: term == state.defaultSemester ? null : term,
                          ),
                    icon: state.busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              color: _ink,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.refresh_rounded, size: 23),
                  ),
                ],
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
                  key: ValueKey((term, maxWeek)),
                  week: week,
                  count: maxWeek,
                  onSelect: _selectWeek,
                  buildWeek: (pageWeek) => Column(
                    key: ValueKey('schedule-page-$pageWeek'),
                    children: [
                      _WeekHeader(
                        semester: schedule.semester,
                        week: pageWeek,
                        now: state.now(),
                        isCurrentWeek:
                            term == state.defaultSemester &&
                            pageWeek == state.currentWeek,
                      ),
                      Expanded(
                        child: _WeekGrid(
                          courses: schedule.coursesFor(week: pageWeek),
                          slots: state.slots,
                          bottom: bottom,
                          onCourse: _showCourse,
                        ),
                      ),
                    ],
                  ),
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
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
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
