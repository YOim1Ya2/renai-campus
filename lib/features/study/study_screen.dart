import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_state.dart';
import '../../core/ui/portal_widgets.dart';

class TodoItem {
  const TodoItem({required this.id, required this.title, required this.done, this.due});
  final String id;
  final String title;
  final bool done;
  final String? due;

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'done': done, if (due != null) 'due': due};
  factory TodoItem.fromJson(Map<String, dynamic> j) => TodoItem(id: '${j['id']}', title: '${j['title']}', done: j['done'] == true, due: j['due'] as String?);
  TodoItem copyWith({bool? done, String? title}) => TodoItem(id: id, title: title ?? this.title, done: done ?? this.done, due: due);
}

class TodoStore extends ChangeNotifier {
  TodoStore(this.prefs) {
    _load();
  }
  static const _key = 'renai.todos.v1';
  final SharedPreferences prefs;
  List<TodoItem> items = const [];

  void _load() {
    try {
      final raw = prefs.getString(_key);
      if (raw != null) items = (jsonDecode(raw) as List).whereType<Map>().map((e) => TodoItem.fromJson(Map<String, dynamic>.from(e))).toList();
    } catch (_) {
      items = const [];
    }
  }

  Future<void> _save() async {
    await prefs.setString(_key, jsonEncode(items.map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  Future<void> add(String title) async {
    final value = title.trim();
    if (value.isEmpty) return;
    final now = DateTime.now();
    items = [...items, TodoItem(id: '${now.microsecondsSinceEpoch}', title: value, done: false, due: '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}')];
    await _save();
  }

  Future<void> toggle(TodoItem item) async {
    items = [for (final t in items) if (t.id == item.id) t.copyWith(done: !t.done) else t];
    await _save();
  }

  Future<void> remove(TodoItem item) async {
    items = [for (final t in items) if (t.id != item.id) t];
    await _save();
  }
}

class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key, required this.state});
  final AppState state;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  TodoStore? _todos;

  void _onTodos() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      final store = TodoStore(prefs)..addListener(_onTodos);
      if (mounted) setState(() => _todos = store);
    });
  }

  @override
  void dispose() {
    _todos?.removeListener(_onTodos);
    super.dispose();
  }

  Future<void> _add() async {
    final controller = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('添加待办'),
        content: TextField(controller: controller, autofocus: true, maxLength: 80, decoration: const InputDecoration(hintText: '例如：复习高数第三章'), onSubmitted: (v) => Navigator.pop(dialog, v)),
        actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('取消')), FilledButton(onPressed: () => Navigator.pop(dialog, controller.text), child: const Text('保存'))],
      ),
    );
    controller.dispose();
    if (title != null) await _todos?.add(title);
  }

  @override
  Widget build(BuildContext context) {
    final todos = _todos;
    final pending = todos?.items.where((e) => !e.done).length ?? 0;
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('学习与待办', style: Theme.of(context).textTheme.headlineSmall),
                Text(todos == null ? '正在读取…' : '共 ${todos.items.length} 项 · 待完成 $pending 项', style: Theme.of(context).textTheme.bodySmall),
              ])),
              IconButton.filledTonal(key: const ValueKey('add-todo'), tooltip: '添加待办', onPressed: todos == null ? null : _add, icon: const Icon(Icons.add_task_rounded)),
            ]),
          ),
          const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 8), child: NoticeBanner(text: '待办仅保存在本机，不依赖教务会话；断网也可查看和勾选。')),
          Expanded(
            child: todos == null
                ? const Center(child: CircularProgressIndicator())
                : todos.items.isEmpty
                ? const Center(child: Text('还没有待办，点右上角添加'))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: todos.items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      final t = todos.items[i];
                      return Card(
                        child: ListTile(
                          leading: Checkbox(value: t.done, onChanged: (_) => todos.toggle(t)),
                          title: Text(t.title, style: TextStyle(decoration: t.done ? TextDecoration.lineThrough : null)),
                          subtitle: t.due == null ? null : Text('创建于 ${t.due}'),
                          trailing: IconButton(tooltip: '删除', onPressed: () => todos.remove(t), icon: const Icon(Icons.delete_outline_rounded)),
                          onTap: () => todos.toggle(t),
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
