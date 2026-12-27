import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'reduced_glass.dart';

/// Shared visual and motion tokens for warm-mist liquid glass bottom sheets.
abstract final class WarmGlassTokens {
  static const double topRadius = 28.0;
  static const BorderRadius borderRadius = BorderRadius.vertical(
    top: Radius.circular(topRadius),
  );
  static const double sheetBlurSigma = 22.0;
  static const double backdropBlurSigma = 3.5;
  static const double handleWidth = 36.0;
  static const double handleHeight = 4.0;
  static const double minBottomPadding = 16.0;

  static const Duration enterDuration = Duration(milliseconds: 240);
  static const Duration exitDuration = Duration(milliseconds: 165);
  static const Curve enterCurve = Cubic(0.16, 1.0, 0.3, 1.0);
  static const Curve exitCurve = Curves.easeInCubic;

  static const LinearGradient lightGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xD6FCFBF8), Color(0xC4F6F3EC)],
  );
  static const LinearGradient darkGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xDC232321), Color(0xCC1A1A18)],
  );
  // Plan A single-layer keyboard sheet surfaces: high-opacity warm paper /
  // deep charcoal matching the glass palette without a second blur pass.
  static const Color keyboardLightSurface = Color(0xF2FAF8F2);
  static const Color keyboardDarkSurface = Color(0xF21F1F1D);
  static const LinearGradient lightRim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xCCFFFFFF), Color(0xFFE5E2D9)],
  );
  static const Color darkRimColor = Color(0x1FFFFFFF);
  static const Color lightHandle = Color(0x33181816);
  static const Color darkHandle = Color(0x3DF5F5F5);
  static const Color lightScrim = Color(0xFF181816);
  static const Color darkScrim = Color(0xFF000000);
}

/// Full-screen scrim + shallow depth-of-field backdrop driven by [progress].
///
/// Skips the [BackdropFilter] when [progress] is `<= 0.01` or when reduced
/// motion (`MediaQuery.disableAnimationsOf`) is enabled.
class WarmGlassBackdrop extends StatelessWidget {
  const WarmGlassBackdrop({
    super.key,
    required this.progress,
    this.onTap,
    this.skipBlur = false,
  });

  /// Sheet reveal progress in `[0, 1]`.
  final double progress;
  final VoidCallback? onTap;

  /// Skips the full-screen real-time [BackdropFilter] blur (Plan 2A for
  /// keyboard-bearing modals) and renders a calibrated translucent scrim.
  final bool skipBlur;

  @override
  Widget build(BuildContext context) {
    final t = progress.clamp(0.0, 1.0);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final reducedGlass = ReducedGlassScope.of(context);
    final scrimColor = skipBlur
        ? (dark
              ? const Color(0xFF000000).withValues(alpha: (0x8A / 255.0) * t)
              : const Color(0xFF1C1917).withValues(alpha: (0x52 / 255.0) * t))
        : (dark
              ? WarmGlassTokens.darkScrim.withValues(
                  alpha: (reducedGlass ? 0.52 : 0.45) * t,
                )
              : WarmGlassTokens.lightScrim.withValues(
                  alpha: (reducedGlass ? 0.28 : 0.24) * t,
                ));
    final sigma = WarmGlassTokens.backdropBlurSigma * t;
    final disableBlur = skipBlur || t <= 0.01 || disableAnimations || reducedGlass;

    Widget surface = ColoredBox(color: scrimColor);
    if (!disableBlur) {
      surface = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: surface,
      );
    }

    return RepaintBoundary(
      child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: surface,
      ),
    );
  }
}

/// Single centered capsule drag indicator for [WarmGlassSheet].
class WarmGlassDragHandle extends StatelessWidget {
  const WarmGlassDragHandle({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: WarmGlassTokens.handleWidth,
      height: WarmGlassTokens.handleHeight,
      decoration: BoxDecoration(
        color: dark ? WarmGlassTokens.darkHandle : WarmGlassTokens.lightHandle,
        borderRadius: BorderRadius.circular(999),
      ),
    );
  }
}

/// Bottom-attached warm-mist liquid glass sheet with a single drag handle.
///
/// Flush against left, right, and bottom edges of the viewport. When integrating
/// with Flutter's `showModalBottomSheet`, pass `showDragHandle: false` so no
/// duplicate handle is rendered.
class WarmGlassSheet extends StatelessWidget {
  const WarmGlassSheet({
    super.key,
    required this.child,
    this.surfaceKey,
    this.headerKey,
    this.headerHeight = 48.0,
    this.headerTrailing,
    this.headerWrapper,
    this.bottomStretch = 0.0,
    this.semanticLabel,
    this.applySafeBottom = true,
    this.bottomPadding,
    this.lockFrameOnKeyboard = false,
  });

  final Widget child;
  final Key? surfaceKey;
  final Key? headerKey;
  final double headerHeight;
  final Widget? headerTrailing;
  final Widget Function(Widget header)? headerWrapper;

  /// Extra bottom glass height used to absorb upward rubber-band drag without
  /// exposing a gap along the bottom edge of the screen.
  final double bottomStretch;
  final String? semanticLabel;
  final bool applySafeBottom;
  final double? bottomPadding;

  /// Locks the sheet frame flush to the bottom edge during IME transitions
  /// (zero keyboard translation / resize) and uses the Plan A single-layer
  /// surface (keeps outer backdrop blur, drops the sheet's second sigma: 22
  /// real-time blur).
  final bool lockFrameOnKeyboard;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reducedGlass = ReducedGlassScope.of(context);
    final bottomInset =
        bottomPadding ??
        (applySafeBottom
            ? math.max(
                WarmGlassTokens.minBottomPadding,
                MediaQuery.viewPaddingOf(context).bottom,
              )
            : 0.0);
    final stretch = bottomStretch > 0 ? bottomStretch : 0.0;

    final rawHeader = SizedBox(
      key: headerKey,
      width: double.infinity,
      height: headerHeight,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const WarmGlassDragHandle(),
          ?headerTrailing,
        ],
      ),
    );
    final header = headerWrapper != null
        ? headerWrapper!(rawHeader)
        : rawHeader;

    final skipSheetBlur = reducedGlass || lockFrameOnKeyboard;
    final body = CustomPaint(
      foregroundPainter: _WarmGlassRimPainter(
        dark: dark,
        topHairline: lockFrameOnKeyboard,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: reducedGlass
              ? (dark ? const Color(0xF51F1F1D) : const Color(0xF7FCFBF8))
              : lockFrameOnKeyboard
              ? (dark
                    ? WarmGlassTokens.keyboardDarkSurface
                    : WarmGlassTokens.keyboardLightSurface)
              : null,
          gradient: skipSheetBlur
              ? null
              : (dark
                    ? WarmGlassTokens.darkGradient
                    : WarmGlassTokens.lightGradient),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            header,
            Flexible(child: child),
            SizedBox(height: bottomInset + stretch),
          ],
        ),
      ),
    );

    final sheet = DecoratedBox(
      key: surfaceKey,
      decoration: BoxDecoration(
        borderRadius: WarmGlassTokens.borderRadius,
        boxShadow: [
          BoxShadow(
            color: dark ? const Color(0x4D000000) : const Color(0x18181816),
            blurRadius: 28,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: WarmGlassTokens.borderRadius,
        child: skipSheetBlur
            ? body
            : BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: WarmGlassTokens.sheetBlurSigma,
                  sigmaY: WarmGlassTokens.sheetBlurSigma,
                ),
                child: body,
              ),
      ),
    );

    if (semanticLabel == null) return sheet;
    return Semantics(
      container: true,
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: semanticLabel,
      child: sheet,
    );
  }
}

class _WarmGlassRimPainter extends CustomPainter {
  const _WarmGlassRimPainter({required this.dark, this.topHairline = false});
  final bool dark;
  final bool topHairline;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final stroke = topHairline ? 0.8 : 1.0;
    final half = stroke / 2;
    final r = math.min(
      WarmGlassTokens.topRadius - half,
      math.min(size.width / 2, size.height),
    );
    final path = Path()
      ..moveTo(half, size.height)
      ..lineTo(half, r + half)
      ..arcToPoint(
        Offset(r + half, half),
        radius: Radius.circular(r),
      )
      ..lineTo(size.width - r - half, half)
      ..arcToPoint(
        Offset(size.width - half, r + half),
        radius: Radius.circular(r),
      )
      ..lineTo(size.width - half, size.height);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    if (dark) {
      paint.color = WarmGlassTokens.darkRimColor;
    } else {
      paint.shader = WarmGlassTokens.lightRim.createShader(
        Offset.zero & size,
      );
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_WarmGlassRimPainter oldDelegate) =>
      oldDelegate.dark != dark || oldDelegate.topHairline != topHairline;
}

/// Presents a bottom-attached [WarmGlassSheet] using the Plan A backdrop.
///
/// For callers that prefer Flutter's `showModalBottomSheet`, pass
/// `showDragHandle: false` to prevent rendering a second drag handle.
Future<T?> showWarmGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String? barrierLabel,
  String? semanticLabel,
  bool isDismissible = true,
  bool requestFocus = true,
  bool lockFrameOnKeyboard = false,
}) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context).push<T>(
    _WarmGlassSheetRoute<T>(
      barrierLabel: barrierLabel,
      isDismissible: isDismissible,
      requestFocus: requestFocus,
      transitionDuration: reduced
          ? Duration.zero
          : WarmGlassTokens.enterDuration,
      reverseDuration: reduced ? Duration.zero : WarmGlassTokens.exitDuration,
      pageBuilder: (routeContext, animation, _) => _WarmGlassSheetScaffold(
        animation: animation,
        isDismissible: isDismissible,
        semanticLabel: semanticLabel,
        lockFrameOnKeyboard: lockFrameOnKeyboard,
        builder: builder,
      ),
    ),
  );
}

class _WarmGlassSheetRoute<T> extends RawDialogRoute<T> {
  _WarmGlassSheetRoute({
    required super.pageBuilder,
    required this.reverseDuration,
    required this.isDismissible,
    super.barrierLabel,
    super.transitionDuration,
    super.requestFocus,
  }) : super(
         barrierColor: Colors.transparent,
         barrierDismissible: isDismissible,
         transitionBuilder: (_, _, _, child) => child,
       );

  final Duration reverseDuration;
  final bool isDismissible;

  @override
  Duration get reverseTransitionDuration => reverseDuration;
}

class _WarmGlassSheetScaffold extends StatefulWidget {
  const _WarmGlassSheetScaffold({
    required this.animation,
    required this.isDismissible,
    required this.builder,
    this.semanticLabel,
    this.lockFrameOnKeyboard = false,
  });

  final Animation<double> animation;
  final bool isDismissible;
  final WidgetBuilder builder;
  final String? semanticLabel;
  final bool lockFrameOnKeyboard;

  @override
  State<_WarmGlassSheetScaffold> createState() =>
      _WarmGlassSheetScaffoldState();
}

class _WarmGlassSheetScaffoldState extends State<_WarmGlassSheetScaffold> {
  late CurvedAnimation _progress = _createProgress();

  CurvedAnimation _createProgress() => CurvedAnimation(
    parent: widget.animation,
    curve: WarmGlassTokens.enterCurve,
    reverseCurve: WarmGlassTokens.exitCurve,
  );

  @override
  void didUpdateWidget(_WarmGlassSheetScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _progress.dispose();
      _progress = _createProgress();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _close() {
    if (widget.isDismissible && ModalRoute.isCurrentOf(context) == true) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeTop = MediaQuery.viewPaddingOf(context).top;
    final safeBottom = math.max(
      WarmGlassTokens.minBottomPadding,
      MediaQuery.viewPaddingOf(context).bottom,
    );
    final reduced = MediaQuery.disableAnimationsOf(context);
    final content = RepaintBoundary(child: Builder(builder: widget.builder));
    final slot = widget.lockFrameOnKeyboard
        ? _RemoveBottomInsets(
            child: _WarmGlassLockedSlot(
              reduced: reduced,
              progress: _progress,
              semanticLabel: widget.semanticLabel,
              bottomPadding: safeBottom,
              child: content,
            ),
          )
        : _WarmGlassSheetInsetSlot(
            reduced: reduced,
            progress: _progress,
            semanticLabel: widget.semanticLabel,
            child: content,
          );
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: reduced
                ? WarmGlassBackdrop(
                    progress: 1.0,
                    skipBlur: widget.lockFrameOnKeyboard,
                    onTap: widget.isDismissible ? _close : null,
                  )
                : AnimatedBuilder(
                    animation: _progress,
                    builder: (_, _) => WarmGlassBackdrop(
                      progress: _progress.value,
                      skipBlur: widget.lockFrameOnKeyboard,
                      onTap: widget.isDismissible ? _close : null,
                    ),
                  ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: safeTop,
            bottom: 0,
            child: slot,
          ),
        ],
      ),
    );
  }
}

class _RemoveBottomInsets extends StatelessWidget {
  const _RemoveBottomInsets({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    return MediaQuery(
      data: data.copyWith(
        viewInsets: data.viewInsets.copyWith(bottom: 0),
        padding: data.padding.copyWith(bottom: data.viewPadding.bottom),
      ),
      child: child,
    );
  }
}

class _WarmGlassLockedSlot extends StatelessWidget {
  const _WarmGlassLockedSlot({
    required this.reduced,
    required this.progress,
    required this.semanticLabel,
    required this.bottomPadding,
    required this.child,
  });

  final bool reduced;
  final Animation<double> progress;
  final String? semanticLabel;
  final double bottomPadding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sheet = RepaintBoundary(
      child: WarmGlassSheet(
        semanticLabel: semanticLabel,
        lockFrameOnKeyboard: true,
        bottomPadding: bottomPadding,
        child: child,
      ),
    );
    return Align(
      alignment: Alignment.bottomCenter,
      child: reduced
          ? sheet
          : AnimatedBuilder(
              animation: progress,
              child: sheet,
              builder: (_, built) => FractionalTranslation(
                translation: Offset(
                  0,
                  1.0 - progress.value.clamp(0.0, 1.0),
                ),
                child: built,
              ),
            ),
    );
  }
}

class _WarmGlassSheetInsetSlot extends StatelessWidget {
  const _WarmGlassSheetInsetSlot({
    required this.reduced,
    required this.progress,
    required this.semanticLabel,
    required this.child,
  });

  final bool reduced;
  final Animation<double> progress;
  final String? semanticLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final sheet = WarmGlassSheet(
      semanticLabel: semanticLabel,
      bottomPadding: viewInsetsBottom > 0
          ? WarmGlassTokens.minBottomPadding
          : null,
      child: child,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: viewInsetsBottom),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: reduced
            ? sheet
            : AnimatedBuilder(
                animation: progress,
                child: sheet,
                builder: (_, built) => FractionalTranslation(
                  translation: Offset(
                    0,
                    1.0 - progress.value.clamp(0.0, 1.0),
                  ),
                  child: built,
                ),
              ),
      ),
    );
  }
}
