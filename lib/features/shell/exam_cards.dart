part of 'home_shell.dart';

const _ink = Color(0xFF302D28);
const _warm = Color(0xFF71675D);
const _paperShadow = [
  BoxShadow(color: Color(0x30000000), blurRadius: 30, offset: Offset(0, 12)),
  BoxShadow(color: Color(0x1F775636), blurRadius: 8, offset: Offset(0, 3)),
];

String _two(int value) => value.toString().padLeft(2, '0');

class _DotPanel extends StatelessWidget {
  const _DotPanel({
    required this.days,
    required this.intro,
    required this.fade,
  });
  final int days;
  final Animation<double> intro;
  final double fade;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Opacity(
        opacity: 1 - fade,
        child: Container(
          width: 212,
          height: 212,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFDFBF6), Color(0xF5F3EFE6)],
            ),
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: Colors.white),
            boxShadow: _paperShadow,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 12),
              RepaintBoundary(
                child: CustomPaint(
                  size: const Size(160, 96),
                  painter: _Digits(days, intro, fade),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                '天',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: 19,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: _warm,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Digits extends CustomPainter {
  _Digits(this.days, this.intro, this.fade) : super(repaint: intro);
  final int days;
  final Animation<double> intro;
  final double fade;
  // Seven rows per numeral, with the five low bits representing the columns.
  static const glyphs = [
    [14, 17, 17, 17, 17, 17, 14],
    [4, 12, 4, 4, 4, 4, 14],
    [14, 17, 1, 2, 4, 8, 31],
    [30, 1, 1, 14, 1, 1, 30],
    [2, 6, 10, 18, 31, 2, 2],
    [31, 16, 16, 30, 1, 1, 30],
    [14, 16, 16, 30, 17, 17, 14],
    [31, 1, 2, 4, 8, 8, 8],
    [14, 17, 17, 14, 17, 17, 14],
    [14, 17, 17, 15, 1, 1, 14],
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final time = intro.value * 1550;
    final sweep = (time - 650) / 900 * 20 - 3;
    for (int x = 0; x < 10; x++) {
      final glyph = glyphs[x < 5 ? days ~/ 10 : days % 10];
      final lit = Curves.easeOutCubic.transform(
        ((time - x * 60) / 110).clamp(0.0, 1.0),
      );
      for (int y = 0; y < 7; y++) {
        if ((glyph[y] & (16 >> (x % 5))) == 0) continue;
        final glow = (1 - (x + y * .55 - sweep).abs() / 1.8).clamp(0.0, 1.0);
        paint.color = Color.lerp(
          const Color(0xFFDED9CF),
          Color.lerp(_ink, const Color(0xFFC69E65), glow),
          lit,
        )!;
        final pos = Offset(8.5 + x * 13 + (x >= 5 ? 26 : 0), 9 + y * 13);
        final drift = Offset(
          math.sin(x * 5 + y * 7) * 16,
          -(6 + (x + y) % 4 * 6).toDouble(),
        );
        canvas.drawCircle(
          pos + drift * fade,
          (2.4 + lit * 2.55) * (1 - fade),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Digits old) =>
      old.days != days || old.fade != fade || old.intro != intro;
}

class _ExamPaper extends StatelessWidget {
  const _ExamPaper({
    required this.reminder,
    required this.index,
    required this.front,
    required this.focused,
  });
  final ExamReminder reminder;
  final int index;
  final bool front;
  final bool focused;

  Widget _line(IconData icon, String text, {int lines = 1}) => Row(
    children: [
      Icon(icon, size: 16, color: _warm),
      const SizedBox(width: 7),
      Expanded(
        child: Text(
          text,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _ink,
            fontSize: 13,
            height: 1.28,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final exam = reminder.items[index];
    final e = exam.record;
    final date = exam.start;
    final days = examDays(date, reminder.now);
    final countdown = days == 0 ? '今天' : '还有 $days 天';
    final number = '${_two(index + 1)} / ${_two(reminder.items.length)}';
    final time =
        '${_two(date.month)}月${_two(date.day)}日  ${_two(date.hour)}:${_two(date.minute)}';
    final room = [
      if (e.room.trim().isNotEmpty) e.room.trim(),
      if (e.seat.trim().isNotEmpty) '考场说明：${e.seat.trim()}',
    ].join(' · ');
    final location = room.isEmpty ? '地点待公布' : room;
    return Semantics(
      button: true,
      selected: front,
      label: '$number，$countdown，${exam.title}，$time，$location',
      hint: front ? (focused ? '展开其他考试' : '聚拢并放大') : '切换到这场考试',
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFFFCFAF5),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: const Color(0xFFE7E1D7)),
            boxShadow: _paperShadow,
          ),
          child: LayoutBuilder(
            builder: (context, bounds) {
              final compact = bounds.maxHeight < 195;
              return MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.25,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 12 : 18,
                    vertical: compact ? 9 : 16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEDE9E1),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  countdown,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _warm,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            number,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _warm,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            exam.title,
                            maxLines: compact ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: compact ? 18 : 22,
                              height: 1.16,
                              color: _ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      Divider(
                        height: compact ? 10 : 18,
                        thickness: .8,
                        color: const Color(0xFFE5E0D8),
                      ),
                      _line(Icons.schedule_rounded, time),
                      const SizedBox(height: 5),
                      _line(
                        Icons.place_outlined,
                        location,
                        lines: compact ? 1 : 2,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
