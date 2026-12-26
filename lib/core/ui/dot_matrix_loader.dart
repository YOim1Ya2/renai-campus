import 'dart:math' as math;

import 'package:flutter/material.dart';

class DotMatrixLoader extends StatefulWidget {
  const DotMatrixLoader({
    super.key,
    this.size = 18,
    this.color,
  });

  final double size;
  final Color? color;

  @override
  State<DotMatrixLoader> createState() => _DotMatrixLoaderState();
}

class _DotMatrixLoaderState extends State<DotMatrixLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 960),
  );
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced == _reduced && (_reduced || _controller.isAnimating)) return;
    _reduced = reduced;
    if (_reduced) {
      _controller.stop();
      _controller.value = 0;
    } else {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final resolved = widget.color ?? Theme.of(context).colorScheme.onSurface;
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(
          painter: _DotMatrixPainter(
            progress: _controller,
            color: resolved,
            reduced: _reduced,
          ),
        ),
      ),
    );
  }
}

class _DotMatrixPainter extends CustomPainter {
  _DotMatrixPainter({
    required this.progress,
    required this.color,
    required this.reduced,
  }) : super(repaint: progress);

  static const _staticOpacities = <double>[1.0, 0.76, 0.54, 0.36, 0.22];

  final Animation<double> progress;
  final Color color;
  final bool reduced;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = math.min(size.width, size.height) / 3.0;
    final baseDot = cell * 0.68;
    final paint = Paint()..style = PaintingStyle.fill;
    final t = progress.value;

    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 3; col++) {
        final diag = row + col;
        final double opacity;
        final double scale;
        if (reduced) {
          opacity = _staticOpacities[diag];
          scale = 0.86;
        } else {
          final phase = diag / 4.0;
          final wave = 0.5 + 0.5 * math.sin((t - phase) * 2.0 * math.pi);
          opacity = 0.20 + 0.80 * wave;
          scale = 0.72 + 0.28 * wave;
        }
        final dot = baseDot * scale;
        final cx = (col + 0.5) * cell;
        final cy = (row + 0.5) * cell;
        final rect = Rect.fromCenter(
          center: Offset(cx, cy),
          width: dot,
          height: dot,
        );
        paint.color = color.withValues(alpha: color.a * opacity);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(dot * 0.28)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_DotMatrixPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.reduced != reduced ||
      oldDelegate.progress != progress;
}
