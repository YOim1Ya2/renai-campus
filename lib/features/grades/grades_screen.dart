import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/semester.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/portal_widgets.dart';

class GradesScreen extends StatelessWidget {
  const GradesScreen({super.key, required this.state});
  final AppState state;

  Future<void> _select(BuildContext context, String value) => runPortalAction(
    context,
    state,
    () => value == 'all' ? state.refreshGrades(allTerms: true) : state.refreshGrades(requested: _byKey(value)),
    success: '成绩已刷新',
  );

  @override
  Widget build(BuildContext context) {
    final meta = state.gradeMeta;
    final selected = meta?.allTerms == true ? 'all' : (meta?.termKey ?? state.defaultSemester.key);
    final choices = state.semesterChoices.toList();
    if (!choices.any((s) => s.key == selected)) choices.insert(0, state.defaultSemester);
    return Scaffold(
      appBar: AppBar(title: const Text('成绩查询')),
      body: Column(
        children: [
          if (!state.hasSession) const NoticeBanner(text: '未登录教务：以下为本地缓存，联网后请刷新并登录。'),
          if (meta?.notice != null) NoticeBanner(text: meta!.notice!),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            child: DropdownButtonFormField<String>(
              initialValue: selected,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '查询学期', isDense: true),
              items: [
                const DropdownMenuItem(value: 'all', child: Text('全部学期')),
                for (final term in choices) DropdownMenuItem(value: term.key, child: Text(term.label)),
              ],
              onChanged: state.busy ? null : (value) { if (value != null) _select(context, value); },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(child: Text(meta == null ? '尚未同步' : '${meta.termLabel} · ${state.grades.length} 条 · ${cachedHint(meta.fetchedAt)}', style: Theme.of(context).textTheme.bodySmall)),
                TextButton.icon(onPressed: state.busy ? null : () => runPortalAction(context, state, state.refreshGrades, success: '成绩已刷新'), icon: const Icon(Icons.refresh_rounded, size: 18), label: const Text('刷新成绩')),
              ],
            ),
          ),
          Expanded(
            child: meta == null
                ? LoginHint(state: state, message: '登录教务后刷新即可查看成绩')
                : state.grades.isEmpty
                ? const EmptyHint(icon: Icons.assignment_outlined, title: '暂无成绩记录', detail: '该学期可能尚未公布成绩，或还未参加考试')
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: state.grades.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final g = state.grades[i];
                      final colors = Theme.of(context).colorScheme;
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(g.courseName, style: Theme.of(context).textTheme.titleMedium),
                                    const SizedBox(height: 6),
                                    Text('${g.credit.isEmpty ? '—' : '${g.credit} 学分'} · 绩点 ${g.gpa.isEmpty ? '—' : g.gpa}'),
                                    Text([g.nature, g.examType, g.teacher].where((e) => e.isNotEmpty).join(' · '), style: Theme.of(context).textTheme.bodySmall),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(g.score.isEmpty ? '—' : g.score, style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: colors.primary, fontWeight: FontWeight.w800)),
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

Semester _byKey(String key) {
  final value = Semester.fromKey(key);
  if (value == null) throw StateError('bad semester');
  return value;
}
