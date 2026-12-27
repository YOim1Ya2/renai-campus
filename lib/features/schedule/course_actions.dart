part of 'timetable_screen.dart';

enum _CourseAction { edit, delete, restore }

String _weekSummary(Course c) {
  final weeks = c.weeks;
  if (weeks.isEmpty) return '每周';
  if (weeks.length > 1 && weeks.last - weeks.first + 1 == weeks.length) {
    return '第 ${weeks.first}–${weeks.last} 周';
  }
  return '第 ${weeks.join('、')} 周';
}

String _describe(Course c) => [
  c.name,
  _weekSummary(c),
  ScheduleData.weekdayNames[c.day - 1],
  c.periodLabel,
  if (c.room.isNotEmpty) c.room,
  if (c.teacher.isNotEmpty) c.teacher,
  if (c.note.isNotEmpty) c.note,
].join(' · ');

extension _CourseActions on _TimetableScreenState {
  String _date(int week, Course c) {
    final date = state.calendar?.dates(week)[c.day - 1];
    return '第 $week 周 ${date == null ? ScheduleData.weekdayNames[c.day - 1] : SemesterCalendar.dateKey(date)}';
  }

  Future<Course?> _editor(
    Course initial,
    String title, {
    bool single = false,
  }) => _sheet<Course>(
    context,
    (_) => _CourseEditor(
      initial: initial,
      label: title,
      max: _maxWeek,
      slots: state.slots.expand((s) => s.sections).toSet().toList(),
      single: single,
    ),
    lockFrameOnKeyboard: true,
    scrollable: false,
  );

  Future<void> _manageCourses(bool add, int week) async {
    final book = state.courseBook;
    if (book == null) {
      showMessage(context, '请先同步课表');
      return;
    }
    if (!add) {
      await _localChanges(book);
      return;
    }
    await _addCourse(week);
  }

  Future<void> _addCourse(int week, {int? day, int? section}) async {
    final book = state.courseBook;
    if (book == null) {
      showMessage(context, '请先同步课表');
      return;
    }
    final validSlots = state.slots.expand((s) => s.sections).toSet();
    final initialSection = section != null && validSlots.contains(section)
        ? section
        : state.slots.first.sections.first;
    final initialDay = (day != null && day >= 1 && day <= 7)
        ? day
        : state.now().weekday;
    final value = await _editor(
      Course(
        name: '',
        day: initialDay,
        sections: [initialSection],
        weeks: [week],
      ),
      '添加课程',
    );
    if (!mounted || value == null) return;
    final edit = CourseEdit.manual(value);
    await _commit(
      book,
      book.change(edit.id, edit),
      '添加课程',
      _describe(value),
      check: edit.id,
      directSave: true,
    );
  }

  Future<void> _commit(
    CourseBook book,
    CourseBook next,
    String title,
    String summary, {
    String? check,
    int? original,
    int removed = 0,
    bool undo = false,
    bool directSave = false,
  }) async {
    final conflicts = check == null
        ? <String>{}
        : next.conflicts(check, original);
    final needsConfirm = !directSave || conflicts.isNotEmpty || removed > 0;
    if (needsConfirm) {
      final message = [
        Semester.fromKey(book.term)?.label ?? book.term,
        summary,
        if (removed > 0) '将移除 $removed 次超出新范围的单次调整。',
        if (conflicts.isNotEmpty) '与「${conflicts.join('、')}」时间冲突。仍要保留重叠课程吗？',
      ].join('\n\n');
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          backgroundColor: _TtColors.of(dialog).card,
          scrollable: true,
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(conflicts.isEmpty ? '确认' : '仍然保存'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    final saved = await state.saveCourses(book, next);
    if (!mounted) return;
    if (!saved) {
      showMessage(context, '课程未保存，请核对当前学期后重试');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    SnackBarAction? action;
    if (undo) {
      action = SnackBarAction(
        label: '撤销',
        onPressed: () async {
          final current = state.courseBook;
          final deleted = book.edits.values.singleWhere(
            (e) => !next.edits.containsKey(e.id),
          );
          if (current == null ||
              current.term != book.term ||
              current.edits.containsKey(deleted.id) ||
              !await state.saveCourses(
                current,
                current.change(deleted.id, deleted),
              )) {
            if (mounted) showMessage(context, '撤销未保存，请检查当前学期');
          }
        },
      );
    } else if (directSave && check != null) {
      final previous = book.edits[check];
      action = SnackBarAction(
        label: '撤销',
        onPressed: () async {
          final current = state.courseBook;
          if (current == null ||
              current.term != book.term ||
              !await state.saveCourses(
                current,
                current.change(check, previous),
              )) {
            if (mounted) showMessage(context, '撤销未保存，请检查当前学期');
          }
        },
      );
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(undo ? '已删除手动课程' : '本地课表已更新'),
        action: action,
      ),
    );
  }

  Future<void> _actOnCourse(
    CourseBook book,
    CourseEdit edit,
    Course shown,
    int pageWeek,
    _CourseAction action,
  ) async {
    final original = shown.movedFromWeek ?? pageWeek;
    final restore = action == _CourseAction.restore;
    final hasOnce = edit.exceptions.containsKey(original);
    final repeated = edit.base.weeks.length != 1 || hasOnce;
    var single = false;
    if (restore ? hasOnce : repeated) {
      final choice = await _sheet<bool>(
        context,
        (sheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              edit.base.name,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            Text(
              '${Semester.fromKey(book.term)?.label ?? book.term} · ${_date(pageWeek, shown)}',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(sheet, true),
              child: const Text('仅本次'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(sheet, false),
              child: const Text('全部适用周'),
            ),
            Text(
              _describe(edit.base),
              style: TextStyle(color: _TtColors.of(sheet).muted),
            ),
          ],
        ),
      );
      if (!mounted || choice == null) return;
      single = choice;
    }
    final scope = single
        ? '仅本次 · ${_date(pageWeek, shown)}'
        : '全部适用周 · ${_weekSummary(edit.base)}';
    if (restore) {
      await _restore(book, edit, single ? original : null);
      return;
    }
    if (action == _CourseAction.delete) {
      final remove = edit.manual && !single;
      final next = remove
          ? null
          : single
          ? edit.once(original, null)
          : edit.hide();
      await _commit(
        book,
        book.change(edit.id, next),
        remove ? '删除手动课程' : '隐藏课程',
        '${shown.name}\n$scope${!single && edit.exceptions.isNotEmpty ? '\n同时处理 ${edit.exceptions.length} 次单次调整' : ''}',
        undo: remove,
      );
      return;
    }
    final initial = single ? shown.copyWith(weeks: [pageWeek]) : edit.base;
    final result = await _editor(
      initial,
      single ? '编辑 · 仅本次' : '编辑 · 全部适用周',
      single: single,
    );
    if (!mounted || result == null) return;
    final next = single ? edit.once(original, result) : edit.replace(result);
    await _commit(
      book,
      book.change(edit.id, next),
      '保存课程修改',
      '$scope\n${_describe(result)}${single ? '\n调整至 ${_date(result.weeks.single, result)}' : ''}',
      check: edit.id,
      original: single ? original : null,
      removed: edit.exceptions.length - next.exceptions.length,
      directSave: true,
    );
  }

  Future<void> _restore(CourseBook book, CourseEdit edit, int? week) async {
    final next = week != null
        ? edit.restoreOnce(week)
        : edit.manual
        ? CourseEdit(edit.id, edit.source)
        : null;
    await _commit(
      book,
      book.change(edit.id, next),
      week == null ? '恢复整条排课' : '恢复本次课程',
      week == null
          ? '${_describe(edit.source)}\n将撤销这条排课的全部 ${edit.changes} 项修改。'
          : '${edit.base.name} · ${_date(week, edit.base)}',
    );
  }

  Future<void> _relink(CourseBook book, CourseEdit edit) async {
    final target = await _sheet<Course>(
      context,
      (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '重新关联',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          Text('原排课 · ${_describe(edit.source)}'),
          if (book.targets.isEmpty) const Text('暂无可唯一识别且尚未关联的排课'),
          for (final c in book.targets)
            ListTile(
              title: Text(_describe(c)),
              onTap: () => Navigator.pop(sheet, c),
            ),
        ],
      ),
    );
    if (!mounted || target == null) return;
    final next = edit.relink(book.term, target);
    await _commit(
      book,
      book.change(edit.id, next),
      '确认重新关联',
      '原排课 · ${_describe(edit.source)}\n新排课 · ${_describe(target)}',
      removed: edit.exceptions.length - next.exceptions.length,
      check: next.id,
    );
  }

  Future<void> _localChanges(CourseBook book) async {
    final manual = book.edits.values.where((e) => e.manual).length;
    final changes = book.edits.values.fold<int>(0, (n, e) => n + e.changes);
    final run = await _sheet<Future<void> Function()>(context, (sheet) {
      Widget button(String label, Future<void> Function() callback) =>
          TextButton(
            onPressed: () => Navigator.pop(sheet, callback),
            child: Text(label),
          );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '本地修改',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
          ),
          Text(Semester.fromKey(book.term)?.label ?? book.term),
          if (book.edits.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('暂无本地修改'),
            ),
          for (final e in book.edits.values)
            Card(
              color: _TtColors.of(sheet).paper,
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        if (book.pending(e)) '待确认',
                        if (e.hidden) '已隐藏',
                        if (e.manual) '手动课程',
                        if (e.series != null) '整条修改',
                        e.base.name,
                      ].join(' · '),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(_describe(e.base)),
                    if (book.pending(e) || e.series != null)
                      Text('原排课 · ${_describe(e.source)}'),
                    for (final entry in e.exceptions.entries)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '第 ${entry.key} 周 · ${entry.value == null ? '已隐藏' : _describe(entry.value!)}',
                            ),
                          ),
                          if (!book.pending(e))
                            button('恢复本次', () => _restore(book, e, entry.key)),
                        ],
                      ),
                    Wrap(
                      children: [
                        if (book.pending(e)) ...[
                          button('重新关联', () => _relink(book, e)),
                          button(
                            '丢弃',
                            () => _commit(
                              book,
                              book.change(e.id, null),
                              '丢弃待确认修改',
                              _describe(e.source),
                            ),
                          ),
                        ] else ...[
                          if (e.changes > 0)
                            button('恢复整条', () => _restore(book, e, null)),
                          if (e.manual)
                            button(
                              '删除手动课程',
                              () => _commit(
                                book,
                                book.change(e.id, null),
                                '删除手动课程',
                                _describe(e.base),
                                undo: true,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (book.edits.isNotEmpty)
            button(
              '恢复本学期课程',
              () => _commit(
                book,
                CourseBook(book.term, book.raw),
                '恢复本学期课程',
                '将移除 $manual 门手动课程，撤销 $changes 项修改（含待确认记录）。保留周次校准和自定义作息。',
              ),
            ),
        ],
      );
    });
    if (mounted && run != null) await run();
  }
}
