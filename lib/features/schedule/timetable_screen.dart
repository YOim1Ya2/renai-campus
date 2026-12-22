import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/models/course.dart';
import '../../core/models/schedule_data.dart';
import '../../core/semester.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/portal_widgets.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key, required this.state});
  final AppState state;

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  int? _week;

  AppState get state => widget.state;

  void _showCourse(Course c) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(c.name, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 14),
            _row('时间', '星期${ScheduleData.weekdayNames[c.day - 1]} · 第 ${c.sections.join('、')} 节 · ${state.timeRangeFor(c)}'),
            _row('周次', c.rawWeeks.isEmpty ? (c.weeks.isEmpty ? '未注明' : '第 ${c.weeks.first}-${c.weeks.last} 周') : c.rawWeeks),
            _row('地点', c.room.isEmpty ? '未注明' : c.room),
            _row('教师', c.teacher.isEmpty ? '未注明' : c.teacher),
            if (c.flag.isNotEmpty) _row('备注', c.flag),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 48, child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
        Expanded(child: Text(value)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final schedule = state.schedule;
    final meta = state.scheduleMeta;
    final week = _week ?? state.currentWeek;
    final maxWeek = schedule?.maxWeek ?? 20;
    final selectedTerm = state.selectedSemester ?? state.defaultSemester;
    final choices = state.semesterChoices.toSet().toList()..sort((a, b) => b.sortKey.compareTo(a.sortKey));
    if (!choices.contains(selectedTerm)) choices.insert(0, selectedTerm);
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: Column(
        children: [
          PortalPageHeader(title: '课表', subtitle: meta == null ? '尚未同步' : '${meta.termLabel} · ${cachedHint(meta.fetchedAt)}', state: state, refresh: () => state.refreshSchedule()),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<Semester>(
                    key: const ValueKey('schedule-term'),
                    initialValue: selectedTerm,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '学期', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
                    items: [
                      for (final term in choices) DropdownMenuItem(value: term, child: Text(term.label, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: state.busy
                        ? null
                        : (term) async {
                            if (term == null) return;
                            final ok = await runPortalAction(context, state, () => state.refreshSchedule(term: term), success: '课表已刷新');
                            if (ok && mounted) setState(() => _week = null);
                          },
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: const ValueKey('schedule-current-term'),
                  onPressed: state.busy
                      ? null
                      : () async {
                          final ok = await runPortalAction(context, state, () => state.refreshSchedule(), success: '课表已刷新');
                          if (ok && mounted) setState(() => _week = null);
                        },
                  icon: const Icon(Icons.my_location_rounded, size: 17),
                  label: const Text('本学期'),
                ),
              ],
            ),
          ),
          if (meta?.notice != null) NoticeBanner(text: meta!.notice!),
          if (!state.hasSession) const NoticeBanner(text: '未登录教务：当前为上次保存的离线课表，联网后请点刷新并重新登录。'),
          if (schedule == null)
            Expanded(child: LoginHint(state: state, message: '登录教务后刷新即可获取本学期课表'))
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Row(
                children: [
                  IconButton.outlined(tooltip: '上一周', onPressed: week > 1 ? () => setState(() => _week = week - 1) : null, icon: const Icon(Icons.chevron_left_rounded)),
                  Expanded(
                    child: Center(
                      child: Text('第 $week / $maxWeek 周${week == state.currentWeek ? ' · 本周' : ''}', style: Theme.of(context).textTheme.titleMedium),
                    ),
                  ),
                  IconButton.outlined(tooltip: '下一周', onPressed: week < maxWeek ? () => setState(() => _week = week + 1) : null, icon: const Icon(Icons.chevron_right_rounded)),
                ],
              ),
            ),
            Expanded(
              child: schedule.courses.isEmpty
                  ? EmptyHint(icon: Icons.event_busy_outlined, title: meta?.notice ?? '该学期暂无课表', detail: '学校尚未开放或该学期没有课程，不是接口错误')
                  : LayoutBuilder(
                      builder: (context, bounds) {
                        final compact = bounds.maxWidth < 600;
                        final days = List.generate(7, (i) {
                          final courses = schedule.coursesFor(week: week, day: i + 1)..sort((a, b) => a.startSection.compareTo(b.startSection));
                          return _DayColumn(day: i + 1, courses: courses, state: state, onTap: _showCourse, compact: compact);
                        });
                        final weekGrid = IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final day in days)
                                if (compact) SizedBox(width: 146, child: day) else Expanded(child: day),
                            ],
                          ),
                        );
                        return SingleChildScrollView(
                          child: compact
                              ? SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                                  child: weekGrid,
                                )
                              : weekGrid,
                        );
                      },
                    ),
            ),
            if (schedule.notes.isNotEmpty)
              Container(
                width: double.infinity,
                color: colors.surfaceContainerLow,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Text(schedule.notes.join('\n'), maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
              ),
          ],
        ],
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({required this.day, required this.courses, required this.state, required this.onTap, required this.compact});
  final int day;
  final List<Course> courses;
  final AppState state;
  final ValueChanged<Course> onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final today = state.now().weekday == day;
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: EdgeInsets.symmetric(horizontal: compact ? 4 : 3, vertical: 4),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: today ? colors.primaryContainer.withValues(alpha: 0.55) : colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(ScheduleData.weekdayNames[day - 1], textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: today ? FontWeight.w800 : FontWeight.w600)),
          ),
          if (courses.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text('—', textAlign: TextAlign.center, style: TextStyle(color: colors.outline)))
          else
            for (final c in courses)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onTap(c),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c.name, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, height: 1.3)),
                          const SizedBox(height: 4),
                          Text('${c.startSection}-${c.endSection}节 · ${state.timeRangeFor(c)}', style: TextStyle(fontSize: 10.5, color: colors.onSurfaceVariant)),
                          if (c.room.isNotEmpty) Text(c.room, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: colors.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
