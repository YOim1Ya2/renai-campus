import 'dart:math' show max, min;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show ValueListenable;
// This project uses the SDK Material library and has no material_ui dependency.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'reduced_glass.dart';
import 'warm_glass_sheet.dart';

/// Screen-space anchor geometry and visual surface tokens captured from the
/// source card/tile at tap time for a Container Transform modal transition.
class WarmMorphSource {
  const WarmMorphSource({
    required this.sourceRect,
    this.sourceIconRect,
    this.sourceTitleRect,
    this.sourceTitleFontSize,
    this.sourceRadius = 22.0,
    this.sourceSurfaceColor,
    this.sourceBorderSide,
    this.sourceShadow,
    this.onMorphingChanged,
  });

  final Rect sourceRect;
  final Rect? sourceIconRect;
  final Rect? sourceTitleRect;
  final double? sourceTitleFontSize;
  final double sourceRadius;
  final Color? sourceSurfaceColor;
  final BorderSide? sourceBorderSide;
  final BoxShadow? sourceShadow;
  final ValueChanged<bool>? onMorphingChanged;

  bool get hasValidRect =>
      sourceRect.isFinite &&
      sourceRect.width > 1.0 &&
      sourceRect.height > 1.0;

  bool get hasSharedHeaderAnchors =>
      sourceIconRect != null &&
      sourceIconRect!.isFinite &&
      sourceIconRect!.width > 1.0 &&
      sourceIconRect!.height > 1.0 &&
      sourceTitleRect != null &&
      sourceTitleRect!.isFinite &&
      sourceTitleRect!.width > 1.0 &&
      sourceTitleRect!.height > 1.0;

  WarmMorphSource copyWith({
    ValueChanged<bool>? onMorphingChanged,
  }) => WarmMorphSource(
    sourceRect: sourceRect,
    sourceIconRect: sourceIconRect,
    sourceTitleRect: sourceTitleRect,
    sourceTitleFontSize: sourceTitleFontSize,
    sourceRadius: sourceRadius,
    sourceSurfaceColor: sourceSurfaceColor,
    sourceBorderSide: sourceBorderSide,
    sourceShadow: sourceShadow,
    onMorphingChanged: onMorphingChanged ?? this.onMorphingChanged,
  );

  /// Safely captures a widget's screen-space [Rect] from its [GlobalKey].
  static Rect? rectForKey(GlobalKey key) {
    final renderObject = key.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    final rect = renderObject.localToGlobal(Offset.zero) & renderObject.size;
    if (!rect.isFinite || rect.width <= 1.0 || rect.height <= 1.0) return null;
    return rect;
  }
}

/// Shared icon + title visual specification flown continuously from the source
/// tile into the dialog header using pure GPU transforms (zero font-size reflow).
class WarmMorphSharedHeader {
  const WarmMorphSharedHeader({
    required this.iconBuilder,
    required this.title,
    required this.titleStyle,
    this.sourceIconSize = 38.0,
    this.targetIconSize = 30.0,
    this.defaultSourceTitleFontSize = 15.0,
  });

  /// Builds the source-sized badge (e.g. `38x38`), GPU-scaled smoothly down to
  /// [targetIconSize] during the morph.
  final WidgetBuilder iconBuilder;
  final String title;
  final TextStyle titleStyle;
  final double sourceIconSize;
  final double targetIconSize;
  final double defaultSourceTitleFontSize;
}

/// Per-frame visibility/transform state delivered to modal content slots without
/// rebuilding the full form tree on every 120Hz tick.
class WarmMorphFrame {
  const WarmMorphFrame({
    required this.hideRealHeader,
    required this.bodyOpacity,
    required this.bodyScale,
    required this.ignoreBodyPointers,
  });

  static const settled = WarmMorphFrame(
    hideRealHeader: false,
    bodyOpacity: 1.0,
    bodyScale: 1.0,
    ignoreBodyPointers: false,
  );

  final bool hideRealHeader;
  final double bodyOpacity;
  final double bodyScale;
  final bool ignoreBodyPointers;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WarmMorphFrame &&
          hideRealHeader == other.hideRealHeader &&
          (bodyOpacity - other.bodyOpacity).abs() < 0.0005 &&
          (bodyScale - other.bodyScale).abs() < 0.0005 &&
          ignoreBodyPointers == other.ignoreBodyPointers;

  @override
  int get hashCode =>
      Object.hash(hideRealHeader, bodyOpacity, bodyScale, ignoreBodyPointers);
}

/// Exposes morph coordination handles to the modal content tree.
class WarmMorphScope extends InheritedWidget {
  const WarmMorphScope({
    super.key,
    required this.frameListenable,
    required this.decorateSurface,
    this.headerIconKey,
    this.headerTitleKey,
    required super.child,
  });

  final ValueListenable<WarmMorphFrame> frameListenable;
  final bool decorateSurface;
  final GlobalKey? headerIconKey;
  final GlobalKey? headerTitleKey;

  static WarmMorphScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WarmMorphScope>();

  @override
  bool updateShouldNotify(WarmMorphScope oldWidget) =>
      frameListenable != oldWidget.frameListenable ||
      decorateSurface != oldWidget.decorateSurface ||
      headerIconKey != oldWidget.headerIconKey ||
      headerTitleKey != oldWidget.headerTitleKey;
}

/// Wraps the dialog's real header so it stays laid out in place (`Opacity(0)`)
/// while the shared GPU hero flies, then hands off seamlessly at `t == 1.0`.
class WarmMorphHeaderSlot extends StatelessWidget {
  const WarmMorphHeaderSlot({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = WarmMorphScope.maybeOf(context);
    if (scope == null) return child;
    return ValueListenableBuilder<WarmMorphFrame>(
      valueListenable: scope.frameListenable,
      child: child,
      builder: (_, frame, header) => Opacity(
        opacity: frame.hideRealHeader ? 0.0 : 1.0,
        child: header,
      ),
    );
  }
}

/// Wraps the dialog's body (below the shared header) so forward reveal and fast
/// asymmetric close fade run purely on GPU opacity/scale without rebuilding the
/// form subtree.
class WarmMorphBodySlot extends StatelessWidget {
  const WarmMorphBodySlot({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = WarmMorphScope.maybeOf(context);
    if (scope == null) return child;
    return ValueListenableBuilder<WarmMorphFrame>(
      valueListenable: scope.frameListenable,
      child: child,
      builder: (_, frame, body) => IgnorePointer(
        ignoring: frame.ignoreBodyPointers,
        child: Opacity(
          opacity: frame.bodyOpacity,
          child: Transform.scale(
            scale: frame.bodyScale,
            alignment: Alignment.topCenter,
            child: body,
          ),
        ),
      ),
    );
  }
}

/// Opens a floating warm-surface modal card using a source-anchored Container
/// Transform (with optional shared GPU icon+title hero), falling back cleanly
/// to a centered subtle scale/fade when [source] is absent or reduced motion is
/// enabled.
Future<T?> showWarmMorphCardDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required String barrierLabel,
  required String semanticLabel,
  WarmMorphSource? source,
  WarmMorphSharedHeader? sharedHeader,
  double maxWidth = 400.0,
  double horizontalMargin = 20.0,
  double estimatedHeight = 344.0,
  Key? containerKey,
  Widget Function(Widget child)? mediaQueryWrapper,
  bool useRootNavigator = true,
}) {
  final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  return Navigator.of(context, rootNavigator: useRootNavigator).push<T>(
    _WarmMorphCardRoute<T>(
      builder: builder,
      barrierLabelText: barrierLabel,
      semanticLabel: semanticLabel,
      disableMotion: reduced,
      source: source,
      sharedHeader: sharedHeader,
      maxWidth: maxWidth,
      horizontalMargin: horizontalMargin,
      estimatedHeight: estimatedHeight,
      containerKey: containerKey,
      mediaQueryWrapper: mediaQueryWrapper,
    ),
  );
}

class _WarmMorphCardRoute<T> extends PopupRoute<T> {
  _WarmMorphCardRoute({
    required this.builder,
    required this.barrierLabelText,
    required this.semanticLabel,
    required this.disableMotion,
    this.source,
    this.sharedHeader,
    required this.maxWidth,
    required this.horizontalMargin,
    required this.estimatedHeight,
    this.containerKey,
    this.mediaQueryWrapper,
  });

  static const _openDuration = Duration(milliseconds: 340);
  static const _closeDuration = Duration(milliseconds: 270);
  static const _fallbackOpenDuration = Duration(milliseconds: 200);
  static const _fallbackCloseDuration = Duration(milliseconds: 180);
  static const _openCurve = Cubic(0.22, 1.0, 0.36, 1.0);
  static const _closeCurve = Cubic(0.32, 0.0, 0.24, 1.0);

  final WidgetBuilder builder;
  final String barrierLabelText;
  final String semanticLabel;
  final bool disableMotion;
  final WarmMorphSource? source;
  final WarmMorphSharedHeader? sharedHeader;
  final double maxWidth;
  final double horizontalMargin;
  final double estimatedHeight;
  final Key? containerKey;
  final Widget Function(Widget child)? mediaQueryWrapper;

  bool _morphHidden = false;
  bool _morphReleased = false;
  AnimationStatus? _lastStatus;
  double _lastCurvedT = 0.0;
  double _lastBodyOpacity = 0.0;
  double _reverseStartRawT = 1.0;
  double _reverseStartCurvedT = 1.0;
  double _reverseStartBodyOpacity = 1.0;

  bool get _useMorph =>
      !disableMotion && source != null && source!.hasValidRect;

  @override
  bool get opaque => false;

  @override
  bool get barrierDismissible => true;

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  String? get barrierLabel => barrierLabelText;

  @override
  Duration get transitionDuration => disableMotion
      ? Duration.zero
      : (_useMorph ? _openDuration : _fallbackOpenDuration);

  @override
  Duration get reverseTransitionDuration => disableMotion
      ? Duration.zero
      : (_useMorph ? _closeDuration : _fallbackCloseDuration);

  @override
  TickerFuture didPush() {
    if (_useMorph && !_morphHidden) {
      _morphHidden = true;
      source!.onMorphingChanged?.call(true);
    }
    animation?.addStatusListener(_handleAnimationStatus);
    return super.didPush();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse &&
        _lastStatus != AnimationStatus.reverse) {
      final rawT = (animation?.value ?? 1.0).clamp(0.0, 1.0);
      _reverseStartRawT = rawT > 0.001 ? rawT : 1.0;
      _reverseStartCurvedT = _lastStatus == AnimationStatus.completed
          ? 1.0
          : _lastCurvedT;
      _reverseStartBodyOpacity = _lastStatus == AnimationStatus.completed
          ? 1.0
          : _lastBodyOpacity;
    }
    _lastStatus = status;
    if (status == AnimationStatus.dismissed) {
      _releaseMorphOrigin();
    }
  }

  void _releaseMorphOrigin() {
    if (_morphHidden && !_morphReleased) {
      _morphReleased = true;
      source?.onMorphingChanged?.call(false);
    }
  }

  @override
  void dispose() {
    animation?.removeStatusListener(_handleAnimationStatus);
    _releaseMorphOrigin();
    super.dispose();
  }

  double _resolveCurvedProgress(Animation<double> animation) {
    final rawT = animation.value.clamp(0.0, 1.0);
    if (animation.status == AnimationStatus.reverse) {
      final span = _reverseStartRawT > 0.001 ? _reverseStartRawT : 1.0;
      final closeElapsed = ((span - rawT) / span).clamp(0.0, 1.0);
      final curved =
          (_reverseStartCurvedT * (1.0 - _closeCurve.transform(closeElapsed)))
              .clamp(0.0, 1.0);
      _lastCurvedT = curved;
      return curved;
    }
    final curved = _openCurve.transform(rawT).clamp(0.0, 1.0);
    _lastCurvedT = curved;
    return curved;
  }

  WarmMorphFrame _resolveFrame(
    Animation<double> animation, {
    required bool morphActive,
    required bool hasSharedHero,
  }) {
    if (!morphActive) return WarmMorphFrame.settled;
    final status = animation.status;
    final rawT = animation.value.clamp(0.0, 1.0);
    if (status == AnimationStatus.completed) {
      _lastBodyOpacity = 1.0;
      return WarmMorphFrame.settled;
    }

    final double bodyOpacity;
    final double bodyScale;
    if (status == AnimationStatus.reverse ||
        status == AnimationStatus.dismissed) {
      // Asymmetric fast retraction: clear body completely during the first
      // half of close (t: 1.0 -> 0.55) before the container narrows past the
      // content edges. Handles mid-open interruption smoothly without blinking.
      final startRaw = _reverseStartRawT > 0.001 ? _reverseStartRawT : 1.0;
      final fadeEndRaw = startRaw * 0.55;
      final fadeSpan = max(0.001, startRaw - fadeEndRaw);
      final u = ((rawT - fadeEndRaw) / fadeSpan).clamp(0.0, 1.0);
      // Quadratic ease-in towards 0 makes the body vanish rapidly right as the
      // close curve accelerates, preventing bottom/edge text clipping.
      bodyOpacity = (_reverseStartBodyOpacity * u * u).clamp(0.0, 1.0);
      bodyScale = 0.96 + 0.04 * u;
    } else {
      // Forward reveal: body (excluding shared header) fades in over
      // t: 0.25 -> 0.80 with subtle 0.95 -> 1.0 scale.
      final p = ((rawT - 0.25) / (0.80 - 0.25)).clamp(0.0, 1.0);
      final curved = Curves.easeOut.transform(p);
      bodyOpacity = curved.clamp(0.0, 1.0);
      bodyScale = 0.95 + 0.05 * curved;
    }
    _lastBodyOpacity = bodyOpacity;

    return WarmMorphFrame(
      hideRealHeader: hasSharedHero,
      bodyOpacity: bodyOpacity,
      bodyScale: bodyScale,
      ignoreBodyPointers:
          status == AnimationStatus.reverse || bodyOpacity < 0.5,
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return Semantics(
      container: true,
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: semanticLabel,
      child: builder(context),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final effectiveDisableMotion =
        disableMotion || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final activeSource = !effectiveDisableMotion && _useMorph ? source : null;
    final stage = _WarmMorphCardStage(
      animation: animation,
      disableMotion: effectiveDisableMotion,
      source: activeSource,
      sharedHeader: sharedHeader,
      maxWidth: maxWidth,
      horizontalMargin: horizontalMargin,
      estimatedHeight: estimatedHeight,
      containerKey: containerKey,
      onBackdropTap: () {
        if (isCurrent) {
          Navigator.of(context).pop();
        }
      },
      curvedProgressResolver: _resolveCurvedProgress,
      frameResolver: _resolveFrame,
      child: child,
    );
    return mediaQueryWrapper != null ? mediaQueryWrapper!(stage) : stage;
  }
}

class _WarmMorphCardStage extends StatefulWidget {
  const _WarmMorphCardStage({
    required this.animation,
    required this.disableMotion,
    required this.source,
    required this.sharedHeader,
    required this.maxWidth,
    required this.horizontalMargin,
    required this.estimatedHeight,
    required this.containerKey,
    required this.onBackdropTap,
    required this.curvedProgressResolver,
    required this.frameResolver,
    required this.child,
  });

  final Animation<double> animation;
  final bool disableMotion;
  final WarmMorphSource? source;
  final WarmMorphSharedHeader? sharedHeader;
  final double maxWidth;
  final double horizontalMargin;
  final double estimatedHeight;
  final Key? containerKey;
  final VoidCallback onBackdropTap;
  final double Function(Animation<double>) curvedProgressResolver;
  final WarmMorphFrame Function(
    Animation<double>, {
    required bool morphActive,
    required bool hasSharedHero,
  })
  frameResolver;
  final Widget child;

  @override
  State<_WarmMorphCardStage> createState() => _WarmMorphCardStageState();
}

class _WarmMorphCardStageState extends State<_WarmMorphCardStage> {
  final GlobalKey _contentRootKey = GlobalKey();
  final GlobalKey _headerIconKey = GlobalKey();
  final GlobalKey _headerTitleKey = GlobalKey();

  late final ValueNotifier<WarmMorphFrame> _frameNotifier;

  double? _lockedBaseHeight;
  double? _measuredHeight;
  double? _fallbackLockedTop;
  Rect? _targetIconLocalRect;
  Rect? _targetTitleLocalRect;
  Size? _lastScreenSize;
  double? _lastTopSafe;
  double? _lastBottomSafe;
  bool _anchorMeasureScheduled = false;

  bool get _hasSharedHero =>
      widget.source != null &&
      widget.sharedHeader != null &&
      widget.source!.hasSharedHeaderAnchors;

  @override
  void initState() {
    super.initState();
    _frameNotifier = ValueNotifier<WarmMorphFrame>(_computeFrame());
    widget.animation.addListener(_onAnimationChanged);
    widget.animation.addStatusListener(_onAnimationStatusChanged);
  }

  @override
  void didUpdateWidget(_WarmMorphCardStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeListener(_onAnimationChanged);
      oldWidget.animation.removeStatusListener(_onAnimationStatusChanged);
      widget.animation.addListener(_onAnimationChanged);
      widget.animation.addStatusListener(_onAnimationStatusChanged);
    }
  }

  @override
  void dispose() {
    widget.animation.removeListener(_onAnimationChanged);
    widget.animation.removeStatusListener(_onAnimationStatusChanged);
    _frameNotifier.dispose();
    super.dispose();
  }

  WarmMorphFrame _computeFrame() => widget.frameResolver(
    widget.animation,
    morphActive: widget.source != null && !widget.disableMotion,
    hasSharedHero: _hasSharedHero,
  );

  void _onAnimationChanged() {
    final next = _computeFrame();
    if (_frameNotifier.value != next) {
      _frameNotifier.value = next;
    }
  }

  void _onAnimationStatusChanged(AnimationStatus _) => _onAnimationChanged();

  void _onContentSizeChanged(Size size) {
    final h = size.height;
    if (h <= 0 || !h.isFinite) return;
    final needsBase = _lockedBaseHeight == null;
    final heightChanged =
        _measuredHeight == null || (h - _measuredHeight!).abs() > 0.5;
    final needsHeaderAnchors =
        _hasSharedHero &&
        (_targetIconLocalRect == null || _targetTitleLocalRect == null);
    if (!needsBase && !heightChanged && !needsHeaderAnchors) return;
    _scheduleMeasurement(h);
  }

  void _scheduleMeasurement(double measuredHeight) {
    if (_anchorMeasureScheduled) return;
    _anchorMeasureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _anchorMeasureScheduled = false;
      if (!mounted) return;
      Rect? nextIconLocal = _targetIconLocalRect;
      Rect? nextTitleLocal = _targetTitleLocalRect;
      final rootBox = _contentRootKey.currentContext?.findRenderObject();
      if (rootBox is RenderBox && rootBox.hasSize) {
        final iconBox = _headerIconKey.currentContext?.findRenderObject();
        if (iconBox is RenderBox && iconBox.hasSize) {
          final topLeft = iconBox.localToGlobal(Offset.zero, ancestor: rootBox);
          final rect = topLeft & iconBox.size;
          if (rect.isFinite && rect.width > 1 && rect.height > 1) {
            nextIconLocal = rect;
          }
        }
        final titleBox = _headerTitleKey.currentContext?.findRenderObject();
        if (titleBox is RenderBox && titleBox.hasSize) {
          final topLeft = titleBox.localToGlobal(
            Offset.zero,
            ancestor: rootBox,
          );
          final rect = topLeft & titleBox.size;
          if (rect.isFinite && rect.width > 1 && rect.height > 1) {
            nextTitleLocal = rect;
          }
        }
      }
      setState(() {
        _lockedBaseHeight ??= measuredHeight;
        _measuredHeight = measuredHeight;
        _targetIconLocalRect = nextIconLocal;
        _targetTitleLocalRect = nextTitleLocal;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final viewPadding = MediaQuery.viewPaddingOf(context);
    if (_lastScreenSize != screenSize ||
        _lastTopSafe != viewPadding.top ||
        _lastBottomSafe != viewPadding.bottom) {
      _lastScreenSize = screenSize;
      _lastTopSafe = viewPadding.top;
      _lastBottomSafe = viewPadding.bottom;
      _lockedBaseHeight = null;
      _fallbackLockedTop = null;
      _targetIconLocalRect = null;
      _targetTitleLocalRect = null;
    }

    final maxAllowedWidth = max(
      0.0,
      screenSize.width - widget.horizontalMargin * 2.0,
    );
    final targetWidth = min(widget.maxWidth, maxAllowedWidth);
    final source = widget.source;

    if (source == null) {
      final double t;
      if (widget.disableMotion) {
        t = 1.0;
      } else if (widget.animation.status == AnimationStatus.reverse) {
        t = Curves.easeInCubic.transform(widget.animation.value);
      } else {
        t = Curves.easeOutCubic.transform(widget.animation.value);
      }
      final scale = widget.disableMotion ? 1.0 : 0.94 + 0.06 * t;
      final opacity = widget.disableMotion ? 1.0 : t.clamp(0.0, 1.0);
      return Stack(
        children: [
          Positioned.fill(
            child: WarmGlassBackdrop(
              progress: t,
              skipBlur: true,
              onTap: widget.onBackdropTap,
            ),
          ),
          CustomSingleChildLayout(
            delegate: _GoldenCardLayoutDelegate(
              targetWidth: targetWidth,
              topSafe: viewPadding.top,
              bottomSafe: viewPadding.bottom,
              lockedTop: _fallbackLockedTop,
              onFirstTop: (top) => _fallbackLockedTop ??= top,
            ),
            child: Opacity(
              opacity: opacity,
              child: Transform.scale(
                scale: scale,
                child: WarmMorphScope(
                  frameListenable: _frameNotifier,
                  decorateSurface: true,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ],
      );
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final estimatedBase =
        widget.estimatedHeight * (1.0 + max(0.0, textScale - 1.0) * 0.45);
    final minTop = viewPadding.top + 76.0;
    final maxTop = viewPadding.top + 150.0;
    final baseHeight = _lockedBaseHeight ?? _measuredHeight ?? estimatedBase;
    final targetTop = ((screenSize.height - baseHeight) * 0.34).clamp(
      minTop,
      maxTop,
    );
    final maxCardHeight =
        (screenSize.height - targetTop - viewPadding.bottom - 16.0).clamp(
          180.0,
          screenSize.height,
        );
    final targetHeight = (_measuredHeight ?? baseHeight).clamp(
      120.0,
      maxCardHeight,
    );
    final targetLeft = (screenSize.width - targetWidth) / 2.0;
    final targetRect = Rect.fromLTWH(
      targetLeft,
      targetTop,
      targetWidth,
      targetHeight,
    );

    final curvedT = widget.curvedProgressResolver(widget.animation);
    final sourceRect = source.sourceRect;
    final currentRect = Rect.lerp(sourceRect, targetRect, curvedT)!;

    final currentRadius = lerpDouble(
      source.sourceRadius,
      WarmGlassTokens.topRadius,
      curvedT,
    )!;
    final borderRadius = BorderRadius.circular(currentRadius);

    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final reducedGlass = ReducedGlassScope.of(context);
    final colors = theme.colorScheme;
    final targetFill = reducedGlass
        ? (dark ? const Color(0xF51F1F1D) : const Color(0xF7FCFBF8))
        : (dark
              ? WarmGlassTokens.keyboardDarkSurface
              : WarmGlassTokens.keyboardLightSurface);
    final sourceFill =
        source.sourceSurfaceColor ??
        (dark ? colors.surfaceContainerLowest : const Color(0xFFFAF8F3));
    final currentFill = Color.lerp(sourceFill, targetFill, curvedT)!;

    final targetSide = BorderSide(
      color: dark ? const Color(0x1FFFFFFF) : const Color(0xCCFFFFFF),
      width: 0.8,
    );
    final sourceSide =
        source.sourceBorderSide ??
        BorderSide(
          color: dark ? const Color(0x1AFFFFFF) : const Color(0x12181816),
          width: 0.8,
        );
    final currentSide = BorderSide.lerp(sourceSide, targetSide, curvedT);

    final targetShadow = BoxShadow(
      color: dark ? const Color(0x4D000000) : const Color(0x1A181816),
      blurRadius: 28,
      offset: const Offset(0, 12),
    );
    final sourceShadow =
        source.sourceShadow ??
        BoxShadow(
          color: dark ? Colors.transparent : const Color(0x08181816),
          blurRadius: dark ? 0 : 8,
          offset: dark ? Offset.zero : const Offset(0, 2),
        );
    final currentShadow = BoxShadow.lerp(sourceShadow, targetShadow, curvedT)!;

    final baseShape = RoundedSuperellipseBorder(borderRadius: borderRadius);
    final rimShape = RoundedSuperellipseBorder(
      borderRadius: borderRadius,
      side: currentSide,
    );

    final showSharedHero =
        _hasSharedHero &&
        widget.animation.status != AnimationStatus.completed;

    return Stack(
      children: [
        Positioned.fill(
          child: WarmGlassBackdrop(
            progress: curvedT,
            skipBlur: true,
            onTap: widget.onBackdropTap,
          ),
        ),
        Positioned.fromRect(
          rect: currentRect,
          child: DecoratedBox(
            key: widget.containerKey,
            decoration: ShapeDecoration(
              color: currentFill,
              shape: baseShape,
              shadows: [currentShadow],
            ),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: ShapeDecoration(shape: rimShape),
              child: ClipPath(
                clipper: ShapeBorderClipper(shape: baseShape),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Form content pinned at final targetWidth inside
                    // RepaintBoundary + OverflowBox (zero text reflow).
                    OverflowBox(
                      alignment: Alignment.topCenter,
                      minWidth: targetWidth,
                      maxWidth: targetWidth,
                      minHeight: 0,
                      maxHeight: maxCardHeight,
                      child: RepaintBoundary(
                        child: _MeasureSize(
                          onChange: _onContentSizeChanged,
                          child: KeyedSubtree(
                            key: _contentRootKey,
                            child: WarmMorphScope(
                              frameListenable: _frameNotifier,
                              decorateSurface: false,
                              headerIconKey: _headerIconKey,
                              headerTitleKey: _headerTitleKey,
                              child: widget.child,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Single continuous GPU-scaled shared icon + title hero
                    // flying from source tile into dialog header.
                    if (showSharedHero)
                      ..._buildSharedHeroLayers(
                        context: context,
                        source: source,
                        sharedHeader: widget.sharedHeader!,
                        currentRect: currentRect,
                        targetRect: targetRect,
                        curvedT: curvedT,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildSharedHeroLayers({
    required BuildContext context,
    required WarmMorphSource source,
    required WarmMorphSharedHeader sharedHeader,
    required Rect currentRect,
    required Rect targetRect,
    required double curvedT,
  }) {
    final sourceIconRect = source.sourceIconRect!;
    final sourceTitleRect = source.sourceTitleRect!;

    final targetIconLocal =
        _targetIconLocalRect ??
        Rect.fromLTWH(
          24.0,
          22.0,
          sharedHeader.targetIconSize,
          sharedHeader.targetIconSize,
        );
    final targetTitleLocal =
        _targetTitleLocalRect ??
        Rect.fromLTWH(
          24.0 + sharedHeader.targetIconSize + 10.0,
          22.0,
          96.0,
          sharedHeader.targetIconSize,
        );

    final targetIconRect = targetIconLocal.shift(targetRect.topLeft);
    final targetTitleRect = targetTitleLocal.shift(targetRect.topLeft);

    // 1) Icon: render at sourceIconSize (38x38) and GPU-scale down to
    // targetIconSize / sourceIconSize (30 / 38 ≈ 0.7895), centered along
    // Offset.lerp(sourceIconCenter, targetIconCenter, curvedT).
    final sourceIconDim = sharedHeader.sourceIconSize;
    final targetIconScale = targetIconRect.width / sourceIconDim;
    final iconScale = lerpDouble(1.0, targetIconScale, curvedT)!;
    final iconCenter =
        Offset.lerp(sourceIconRect.center, targetIconRect.center, curvedT)! -
        currentRect.topLeft;

    // 2) Title: render at final large titleStyle and GPU-scale from
    // sourceFontSize / targetFontSize -> 1.0 around Alignment.centerLeft,
    // anchored along Offset.lerp(sourceTitleLeftCenter, targetTitleLeftCenter).
    final targetFontSize = sharedHeader.titleStyle.fontSize ?? 21.0;
    final sourceFontSize =
        source.sourceTitleFontSize ?? sharedHeader.defaultSourceTitleFontSize;
    final startTitleScale = (sourceFontSize / targetFontSize).clamp(0.4, 1.5);
    final titleScale = lerpDouble(startTitleScale, 1.0, curvedT)!;
    final titleLeftCenter =
        Offset.lerp(
          sourceTitleRect.centerLeft,
          targetTitleRect.centerLeft,
          curvedT,
        )! -
        currentRect.topLeft;
    final titleBoxHeight = max(targetTitleRect.height, 28.0);
    final titleBoxWidth = max(targetTitleRect.width + 12.0, 96.0);

    return [
      Positioned(
        left: iconCenter.dx - sourceIconDim / 2.0,
        top: iconCenter.dy - sourceIconDim / 2.0,
        width: sourceIconDim,
        height: sourceIconDim,
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: Transform.scale(
              key: const ValueKey('warm-morph-shared-icon'),
              scale: iconScale,
              alignment: Alignment.center,
              child: sharedHeader.iconBuilder(context),
            ),
          ),
        ),
      ),
      Positioned(
        left: titleLeftCenter.dx,
        top: titleLeftCenter.dy - titleBoxHeight / 2.0,
        width: titleBoxWidth,
        height: titleBoxHeight,
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: Transform.scale(
              key: const ValueKey('warm-morph-shared-title'),
              scale: titleScale,
              alignment: Alignment.centerLeft,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Material(
                  type: MaterialType.transparency,
                  child: Text(
                    sharedHeader.title,
                    style: sharedHeader.titleStyle,
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

class _GoldenCardLayoutDelegate extends SingleChildLayoutDelegate {
  _GoldenCardLayoutDelegate({
    required this.targetWidth,
    required this.topSafe,
    required this.bottomSafe,
    required this.lockedTop,
    required this.onFirstTop,
  });

  final double targetWidth;
  final double topSafe;
  final double bottomSafe;
  final double? lockedTop;
  final ValueChanged<double> onFirstTop;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final effectiveTop = lockedTop ?? (topSafe + 76.0);
    final maxCardHeight =
        (constraints.maxHeight - effectiveTop - bottomSafe - 16.0).clamp(
          180.0,
          constraints.maxHeight,
        );
    return BoxConstraints(
      minWidth: targetWidth,
      maxWidth: targetWidth,
      minHeight: 0,
      maxHeight: maxCardHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final top =
        lockedTop ??
        ((size.height - childSize.height) * 0.34).clamp(
          topSafe + 76.0,
          topSafe + 150.0,
        );
    onFirstTop(top);
    final left = (size.width - childSize.width) / 2.0;
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_GoldenCardLayoutDelegate oldDelegate) =>
      targetWidth != oldDelegate.targetWidth ||
      topSafe != oldDelegate.topSafe ||
      bottomSafe != oldDelegate.bottomSafe ||
      lockedTop != oldDelegate.lockedTop;
}

class _MeasureSize extends SingleChildRenderObjectWidget {
  const _MeasureSize({
    required this.onChange,
    required super.child,
  });

  final ValueChanged<Size> onChange;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasureSize(onChange);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderMeasureSize renderObject,
  ) {
    renderObject.onChange = onChange;
  }
}

class _RenderMeasureSize extends RenderProxyBox {
  _RenderMeasureSize(this.onChange);

  ValueChanged<Size> onChange;
  Size? _lastSize;

  @override
  void performLayout() {
    super.performLayout();
    final newSize = child?.size ?? size;
    if (_lastSize != newSize) {
      _lastSize = newSize;
      onChange(newSize);
    }
  }
}
