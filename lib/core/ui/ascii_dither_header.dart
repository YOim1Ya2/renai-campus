import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Decorative only. The parent supplies the available width and height.
class AsciiDitherHeader extends StatefulWidget {
  const AsciiDitherHeader({super.key});

  @override
  State<AsciiDitherHeader> createState() => _AsciiDitherHeaderState();
}

const _period = 14;
const _frames = _period * 15;
const _paper = Color(0xFFF6F5F0);
const _ink = Color(0xFF181816);
const _stone = Color(0xFF6E6C66);

class _AsciiDitherHeaderState extends State<AsciiDitherHeader>
    with SingleTickerProviderStateMixin {
  final _frame = ValueNotifier<int>(0);
  late final _mountains = _MountainPainter(_frame);
  late final AnimationController _clock =
      AnimationController(
        vsync: this,
        duration: const Duration(seconds: _period),
      )..addListener(() {
        // Notify the painter only on a new frame, independently of screen refresh.
        _frame.value = (_clock.value * _frames).floor() % _frames;
      });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    _mountains.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _mountains, size: Size.infinite),
  );
}

class _MountainPainter extends CustomPainter {
  _MountainPainter(this.frame) : super(repaint: frame);

  final ValueNotifier<int> frame;
  static const _ramp = ' ·.:-=+*#';
  static const _bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
  static const _fade = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x00F6F5F0), Color(0x77F6F5F0), _paper],
    stops: [0.64, 0.81, 1],
  );

  // Lay out each mark once. Cache both ink weights across animation frames.
  final _letters = [
    for (final color in [const Color(0xD26E6C66), const Color(0xEC181816)])
      for (final mark in _ramp.split(''))
        (ui.ParagraphBuilder(
                ui.ParagraphStyle(
                  fontFamily: 'monospace',
                  fontSize: 8.6,
                  height: 1,
                  textAlign: TextAlign.center,
                ),
              )
              ..pushStyle(ui.TextStyle(color: color))
              ..addText(mark))
            .build()
          ..layout(const ui.ParagraphConstraints(width: 8)),
  ];

  void dispose() {
    for (final paragraph in _letters) {
      paragraph.dispose();
    }
  }

  final _dotPaint = Paint()..strokeCap = StrokeCap.round;
  Float32List _dots = Float32List(0);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final phase = 2 * math.pi * frame.value / _frames;
    final step = math.max(7.0, size.width / 80);
    final columns = (size.width / step).ceil();
    final rows = (size.height / step).ceil();
    // Nine dots per character cell, with two coordinates per dot.
    final capacity = columns * rows * 18;
    if (_dots.length < capacity) _dots = Float32List(capacity);
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawColor(_paper, BlendMode.src);

    // Calculate each contour once per column. Stop at the next ridge so
    // characters from two overlapping layers never occupy the same cell.
    final ridges = List.generate(columns, (col) {
      final u = (col + .5) * step / size.width * 2 * math.pi;
      return [
        .265 +
            .078 * math.cos(1.96 * u + .32 * math.sin(phase)) +
            .036 * math.sin(u + .25 * math.cos(phase)),
        .329 -
            .054 * math.cos(1.32 * u - .65 + .42 * math.cos(phase + 1)) +
            .023 * math.sin(3.1 * u + phase),
        .452 -
            .103 * math.cos(1.20 * u - .45 + .42 * math.sin(phase + 2)) +
            .026 * math.sin(2.65 * u - phase),
        .718 -
            .116 * math.cos(1.22 * u - .26 + .33 * math.cos(phase)) -
            .035 * math.cos(.7 * u + phase),
        1.0,
      ];
    });

    for (var layer = 0; layer < 4; layer++) {
      var count = 0;
      final grain = step / 3;
      final thickness = size.height * const [.225, .195, .24, .29][layer];
      for (var col = 0; col < columns; col++) {
        final x = col * step;
        final ridge = size.height * ridges[col][layer];
        final start = (ridge / step).round();
        final limit = size.height * ridges[col][layer + 1];
        final end = (math.min(ridge + thickness, limit) / step).round();
        for (var row = start; row < end; row++) {
          final y = row * step;
          final depth = (y + step / 2 - ridge) / thickness;
          final threshold = _threshold(row, col);
          final density = switch (layer) {
            0 => 1 - (depth - .42).abs() * 2.1,
            1 => 1 - (depth - .52).abs() * 1.9,
            2 => 1 - (depth - .61).abs() * 1.46,
            _ => 1 - (depth - .21).abs() * 1.2,
          };
          // Interleave bands of fine ordered dots and coarse ASCII strokes.
          if ((layer == 0 && depth > .29 && depth < .74) ||
              (layer == 1 && depth > .39 && depth < .66) ||
              (layer == 2 && depth > .55 && depth < .91) ||
              (layer == 3 && depth < .34)) {
            for (var dy = 0; dy < 3; dy++) {
              for (var dx = 0; dx < 3; dx++) {
                if (density * .86 < _threshold(row * 3 + dy, col * 3 + dx)) {
                  continue;
                }
                _dots[count++] = x + (dx + .5) * grain;
                _dots[count++] = y + (dy + .5) * grain;
              }
            }
          } else {
            final tone = (density * (layer == 0 ? 6 : 10) + threshold)
                .floor()
                .clamp(0, _ramp.length - 1);
            if (tone == 0) continue;
            final mark = _letters[tone + (layer == 2 ? _ramp.length : 0)];
            canvas.drawParagraph(
              mark,
              Offset(x + step / 2 - 4, y + step / 2 - 4),
            );
          }
        }
      }
      _dotPaint
        ..strokeWidth = grain * const [.5, .64, .87, .76][layer]
        ..color = (layer == 0 ? _stone : _ink).withValues(
          alpha: const [.72, .65, .97, .82][layer],
        );
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.sublistView(_dots, 0, count),
        _dotPaint,
      );
    }
    canvas.drawRect(bounds, Paint()..shader = _fade.createShader(bounds));
    canvas.restore();
  }

  static double _threshold(int y, int x) =>
      (_bayer[(y & 3) * 4 + (x & 3)] + .5) / 16;

  @override
  bool shouldRepaint(_MountainPainter oldDelegate) =>
      oldDelegate.frame != frame;
}
