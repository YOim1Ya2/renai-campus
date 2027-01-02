import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';

import 'paper_haptics.dart';

/// Hosts a full-screen optical shockwave transition for theme and dark-mode
/// switches. Captures the outgoing frame into a GPU [ui.Image], flips the
/// underlying theme instantaneously, and expands a circular Liquid Glass
/// wavefront outward from the tap origin.
class ThemeShockwaveHost extends StatefulWidget {
  const ThemeShockwaveHost({super.key, required this.child});

  final Widget child;

  static ThemeShockwaveHostState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<ThemeShockwaveHostState>();

  @override
  State<ThemeShockwaveHost> createState() => ThemeShockwaveHostState();
}

class ThemeShockwaveHostState extends State<ThemeShockwaveHost>
    with SingleTickerProviderStateMixin {
  static const Duration duration = Duration(milliseconds: 520);
  static const Curve curve = Cubic(0.22, 1.0, 0.36, 1.0);

  final GlobalKey _boundaryKey = GlobalKey();
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: duration,
  )..addStatusListener(_onStatus);

  ui.Image? _snapshot;
  Offset _origin = Offset.zero;
  double _maxRadius = 0.0;
  bool _toDark = false;

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(_disposeSnapshot);
    }
  }

  void _disposeSnapshot() {
    final image = _snapshot;
    _snapshot = null;
    image?.dispose();
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_onStatus);
    _controller.dispose();
    _disposeSnapshot();
    super.dispose();
  }

  /// Triggers a shockwave reveal originating at global [origin].
  ///
  /// Always invokes [onSwitchTheme] synchronously (zero-flash underlying flip)
  /// and fires a single [PaperHaptics.confirm] pulse. Safely degrades to an
  /// instant switch when reduced motion is enabled or frame capture fails.
  void trigger(
    Offset origin,
    VoidCallback onSwitchTheme, {
    bool? toDark,
  }) {
    PaperHaptics.confirm();
    if (!mounted || MediaQuery.disableAnimationsOf(context)) {
      _disposeSnapshot();
      onSwitchTheme();
      return;
    }

    final renderObject = _boundaryKey.currentContext?.findRenderObject();
    final boundary = renderObject is RenderRepaintBoundary
        ? renderObject
        : null;
    if (boundary == null || !boundary.hasSize || boundary.size.isEmpty) {
      _disposeSnapshot();
      onSwitchTheme();
      return;
    }

    // Release any previous in-flight snapshot before capturing a new frame.
    if (_snapshot != null) {
      _controller.stop();
      _disposeSnapshot();
    }

    ui.Image? captured;
    try {
      final dpr = math.min(MediaQuery.devicePixelRatioOf(context), 2.0);
      captured = boundary.toImageSync(pixelRatio: dpr);
    } catch (_) {
      captured = null;
    }

    if (captured == null) {
      onSwitchTheme();
      return;
    }

    final size = boundary.size;
    final localOrigin = boundary.globalToLocal(origin);
    final corners = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ];
    var maxRadius = 0.0;
    for (final corner in corners) {
      final distance = (corner - localOrigin).distance;
      if (distance > maxRadius) maxRadius = distance;
    }

    _snapshot = captured;
    _origin = localOrigin;
    _maxRadius = maxRadius;
    _toDark = toDark ?? false;

    // Flip the underlying theme immediately so the wavefront reveals live pixels.
    onSwitchTheme();
    _controller.forward(from: 0.0);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          key: _boundaryKey,
          child: widget.child,
        ),
        if (snapshot != null)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final raw = _controller.value.clamp(0.0, 1.0);
                    final eased = curve.transform(raw).clamp(0.0, 1.0);
                    return CustomPaint(
                      key: const ValueKey('theme-shockwave-overlay'),
                      painter: _ShockwavePainter(
                        image: snapshot,
                        origin: _origin,
                        radius: _maxRadius * eased,
                        progress: raw,
                        toDark: _toDark,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ShockwavePainter extends CustomPainter {
  const _ShockwavePainter({
    required this.image,
    required this.origin,
    required this.radius,
    required this.progress,
    required this.toDark,
  });

  final ui.Image image;
  final Offset origin;
  final double radius;
  final double progress;
  final bool toDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final screenRect = Offset.zero & size;
    final screenPath = Path()..addRect(screenRect);
    final holePath = Path()
      ..addOval(Rect.fromCircle(center: origin, radius: math.max(0.0, radius)));
    final maskPath = Path.combine(
      PathOperation.difference,
      screenPath,
      holePath,
    );

    canvas.save();
    canvas.clipPath(maskPath);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      screenRect,
      Paint()..filterQuality = FilterQuality.low,
    );
    canvas.restore();

    if (radius <= 0.5) return;

    // Fade in crisply during 0..0.12 and decay gently during 0.72..1.0.
    final fadeIn = (progress / 0.12).clamp(0.0, 1.0);
    final fadeOut = progress > 0.72
        ? (1.0 - (progress - 0.72) / 0.28).clamp(0.0, 1.0)
        : 1.0;
    final ringFade = fadeIn * fadeOut;
    if (ringFade <= 0.005) return;

    // Tail glow band spanning ~24px straddling the expanding wavefront.
    const bandHalfWidth = 12.0;
    final outerR = radius + bandHalfWidth;
    final innerR = math.max(0.0, radius - bandHalfWidth);
    final glowBase = toDark
        ? const Color(0xFFE8EEF7)
        : const Color(0xFFFFFFFF);
    final glowAlpha = (toDark ? 0.22 : 0.20) * ringFade;
    final innerStop = (innerR / outerR).clamp(0.0, 1.0);
    final midStop = (radius / outerR).clamp(innerStop, 1.0);

    canvas.drawCircle(
      origin,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = bandHalfWidth * 2
        ..shader = ui.Gradient.radial(
          origin,
          outerR,
          [
            glowBase.withValues(alpha: 0.0),
            glowBase.withValues(alpha: glowAlpha),
            glowBase.withValues(alpha: 0.0),
          ],
          [innerStop, midStop, 1.0],
        ),
    );

    // Core specular Liquid Glass ridge (~1.8px).
    final ridgeColor = toDark
        ? Color.fromRGBO(240, 244, 250, 0.85 * ringFade)
        : Color.fromRGBO(255, 255, 255, 0.94 * ringFade);
    canvas.drawCircle(
      origin,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = ridgeColor,
    );

    // Delicate inner bounce hairline for crystalline depth.
    if (radius > 3.0) {
      canvas.drawCircle(
        origin,
        radius - 2.0,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7
          ..color = ridgeColor.withValues(alpha: ridgeColor.a * 0.35),
      );
    }
  }

  @override
  bool shouldRepaint(_ShockwavePainter oldDelegate) =>
      image != oldDelegate.image ||
      origin != oldDelegate.origin ||
      radius != oldDelegate.radius ||
      progress != oldDelegate.progress ||
      toDark != oldDelegate.toDark;
}
