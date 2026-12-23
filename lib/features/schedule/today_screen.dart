import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/ui/portal_widgets.dart';
import '../campus/yixiaoyuan_shortcuts.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final schedule = state.schedule;
    final now = state.now();
    final week = state.currentWeek;
    final courses = schedule == null ? const [] : (schedule.coursesFor(week: week, day: now.weekday)..sort((a, b) => a.startSection.compareTo(b.startSection)));
    const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    final date = '${now.month}月${now.day}日 ${weekdays[now.weekday - 1]}';
    final bottom = MediaQuery.paddingOf(context).bottom + 4;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          PortalPageHeader(
            title: '今日',
            subtitle: '$date · 第 $week 周',
            state: state,
            refresh: () => state.refreshSchedule(),
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
                    child: YixiaoyuanShortcuts(),
                  ),
                ),
                if (!state.hasSession)
                  const SliverToBoxAdapter(
                    child: NoticeBanner(text: '尚未登录教务。当前显示本地缓存；登录后可刷新真实课表。'),
                  ),
                if (schedule?.notes.isNotEmpty ?? false)
                  SliverToBoxAdapter(child: PracticeNoticeBanner(notes: schedule!.notes)),
                if (schedule == null || courses.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: bottom),
                      child: schedule == null
                          ? LoginHint(state: state, message: '还没有课表缓存，登录教务并刷新即可查看今日课程')
                          : const EmptyHint(icon: Icons.free_breakfast_outlined, title: '今天没有课程', detail: '可以在课表页查看其他星期或切换学期'),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(20, 8, 20, bottom),
                    sliver: SliverList.separated(
                      itemCount: courses.length + 1,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text('${schedule.semester} · 共 ${courses.length} 门课', style: Theme.of(context).textTheme.titleMedium),
                          );
                        }
                        final c = courses[index - 1];
                        final colors = Theme.of(context).colorScheme;
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 4,
                                  height: 62,
                                  decoration: BoxDecoration(color: colors.primary, borderRadius: BorderRadius.circular(4)),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(c.name, style: Theme.of(context).textTheme.titleMedium),
                                      const SizedBox(height: 6),
                                      Text('第 ${c.sections.join('、')} 节  ${state.timeRangeFor(c)}'),
                                      const SizedBox(height: 4),
                                      Text([c.room, c.teacher].where((e) => e.isNotEmpty).join(' · ')),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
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
  }
}
