part of 'timetable_screen.dart';

class _CourseEditor extends StatefulWidget {
  const _CourseEditor({
    required this.initial,
    required this.label,
    required this.max,
    required this.slots,
    required this.single,
  });
  final Course initial;
  final String label;
  final int max;
  final List<int> slots;
  final bool single;

  @override
  State<_CourseEditor> createState() => _CourseEditorState();
}

class _CourseEditorState extends State<_CourseEditor> {
  Course get initial => widget.initial;
  late String name = initial.name,
      room = initial.room,
      teacher = initial.teacher;
  late int day = initial.day,
      start = initial.startSection,
      end = initial.endSection;
  late int first = initial.weeks.firstOrNull ?? 1,
      last = initial.weeks.lastOrNull ?? widget.max;
  late int? color = initial.colorValue;
  late String explicit =
      initial.weeks.isNotEmpty && initial.weeks.length != last - first + 1
      ? initial.weeks.join(',')
      : '';
  WeekFilter filter = WeekFilter.all;
  String? error;

  void _submit() {
    try {
      if (start > end) throw const FormatException('起始节次不能晚于结束节次');
      final weeks = selectWeeks(
        first,
        widget.single ? first : last,
        widget.max,
        filter,
        widget.single ? '' : explicit,
      );
      final sections =
          start == initial.startSection && end == initial.endSection
          ? initial.sections
          : [for (int n = start; n <= end; n++) n];
      final course = Course(
        name: name.trim(),
        teacher: teacher.trim(),
        room: room.trim(),
        day: day,
        sections: sections,
        weeks:
            !widget.single &&
                initial.weeks.isEmpty &&
                weeks.length == widget.max
            ? const []
            : weeks,
        flag: initial.flag,
        note: initial.note,
        colorValue: color,
      );
      validateCourse(course, widget.slots, widget.max);
      Navigator.pop(context, course.copyWith(timeLabel: course.periodLabel));
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  Widget _field(String label, String initial, ValueChanged<String> change) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextFormField(
          key: ValueKey('field-$label'),
          initialValue: initial,
          onChanged: change,
          decoration: InputDecoration(
            labelText: label,
            filled: true,
            fillColor: _TtColors.of(context).paper,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      );

  Widget _pick(
    String label,
    int value,
    Iterable<int> choices,
    ValueChanged<int> change, {
    String Function(int)? format,
  }) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: _TtColors.of(context).muted),
        ),
        DropdownButton<int>(
          key: ValueKey('select-$label'),
          value: value,
          isExpanded: true,
          menuMaxHeight: 300,
          dropdownColor: _TtColors.of(context).card,
          items: [
            for (final v in choices)
              DropdownMenuItem(
                value: v,
                child: Text(
                  format?.call(v) ?? '$v',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) setState(() => change(v));
          },
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final weeks = List.generate(widget.max, (i) => i + 1);
    const gap = SizedBox(width: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.label,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
        ),
        _field('课程名', name, (v) => name = v),
        Row(
          children: [
            Expanded(child: _field('地点', room, (v) => room = v)),
            gap,
            Expanded(child: _field('教师', teacher, (v) => teacher = v)),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            _pick(
              '星期',
              day,
              [1, 2, 3, 4, 5, 6, 7],
              (v) => day = v,
              format: (v) => ScheduleData.weekdayNames[v - 1],
            ),
            gap,
            _pick('起始节', start, widget.slots, (v) => start = v),
            gap,
            _pick('结束节', end, widget.slots, (v) => end = v),
          ],
        ),
        Row(
          children: [
            _pick(
              widget.single ? '上课周' : '起始周',
              first,
              weeks,
              (v) => first = v,
            ),
            if (!widget.single) ...[
              gap,
              _pick('结束周', last, weeks, (v) => last = v),
              gap,
              _pick(
                '单双周',
                filter.index,
                [0, 1, 2],
                (v) => filter = WeekFilter.values[v],
                format: (v) => ['全部', '单周', '双周'][v],
              ),
            ],
          ],
        ),
        if (!widget.single)
          _field('指定周次（可选，如 1,3,6）', explicit, (v) => explicit = v),
        const SizedBox(height: 14),
        Text(
          '课程颜色',
          style: TextStyle(color: _TtColors.of(context).muted, fontSize: 12),
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: const Text('自动'),
              selected: color == null,
              onSelected: (_) => setState(() => color = null),
            ),
            for (final c in coursePalette)
              IconButton(
                tooltip: '颜色 ${coursePalette.indexOf(c) + 1}',
                onPressed: () => setState(() => color = c.stripe),
                icon: Icon(
                  c.stripe == color ? Icons.check_circle : Icons.circle,
                  color: Color(c.stripe),
                ),
              ),
          ],
        ),
        if (error != null)
          Text(error!, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 12),
        FilledButton(onPressed: _submit, child: const Text('下一步')),
      ],
    );
  }
}
