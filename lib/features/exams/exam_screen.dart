import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/semester.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/portal_widgets.dart';

class ExamScreen extends StatelessWidget {
  const ExamScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final meta = state.examMeta;
    final selected = state.selectedSemester ?? state.defaultSemester;
    final choices = state.semesterChoices.toSet().toList();
    if (!choices.contains(selected)) choices.insert(0, selected);
    return Scaffold(
      appBar: AppBar(title: const Text('考试安排')),
      body: Column(
        children: [
          if (!state.hasSession) const NoticeBanner(text: '未登录教务：以下为本地缓存，联网后请刷新并登录。'),
          if (meta?.notice != null) NoticeBanner(text: meta!.notice!),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            child: DropdownButtonFormField<Semester>(
              initialValue: selected,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '查询学期', isDense: true),
              items: [for (final term in choices) DropdownMenuItem(value: term, child: Text(term.label))],
              onChanged: state.busy
                  ? null
                  : (term) async {
                      if (term == null) return;
                      await runPortalAction(context, state, () => state.refreshExams(term: term), success: '考试安排已刷新');
                    },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(child: Text(meta == null ? '尚未同步' : '${meta.termLabel} · ${state.exams.length} 条 · ${cachedHint(meta.fetchedAt)}', style: Theme.of(context).textTheme.bodySmall)),
                TextButton.icon(onPressed: state.busy ? null : () => runPortalAction(context, state, state.refreshExams, success: '考试安排已刷新'), icon: const Icon(Icons.refresh_rounded, size: 18), label: const Text('刷新考试')),
              ],
            ),
          ),
          Expanded(
            child: meta == null
                ? LoginHint(state: state, message: '登录教务后刷新即可查看考试安排')
                : state.exams.isEmpty
                ? const EmptyHint(icon: Icons.event_available_outlined, title: '暂无考试安排', detail: '该学期可能尚未发布考试安排')
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: state.exams.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final e = state.exams[i];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(backgroundColor: Theme.of(context).colorScheme.primaryContainer, child: const Icon(Icons.event_note_outlined)),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(e.name.isEmpty ? e.courseName : e.name, style: Theme.of(context).textTheme.titleMedium),
                                    if (e.courseName.isNotEmpty && e.name.isNotEmpty) Text(e.courseName),
                                    const SizedBox(height: 6),
                                    Text('时间：${e.time.isEmpty ? '待通知' : e.time}', style: const TextStyle(fontWeight: FontWeight.w600)),
                                    Text('地点：${e.room.isEmpty ? '待通知' : e.room}'),
                                    if (e.seat.isNotEmpty) Text('座位/考场：${e.seat}'),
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
    );
  }
}
