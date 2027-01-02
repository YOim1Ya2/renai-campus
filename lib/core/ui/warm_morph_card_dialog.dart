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
    this.sourceIconDimensions,
    this.targetIconDimensions,
    this.defaultSourceTitleFontSize = 15.0,
    this.titleMaxLines = 1,
  });

  /// Builds the source-sized badge (e.g. `38x38`), GPU-scaled smoothly down to
  /// [targetIconSize] during the morph.
  final WidgetBuilder iconBuilder;
  final String title;
  final TextStyle titleStyle;
  final double sourceIconSize;
  final double targetIconSize;

  /// Optional non-square source/target icon dimensions (for example, a thin
  /// vertical accent bar morphing to a dialog header bar). When null, falls
  /// back to uniform square scaling using [sourceIconSize]/[targetIconSize].
  final Size? sourceIconDimensions;
  final Size? targetIconDimensions;

  final double defaultSourceTitleFontSize;

  /// Maximum lines for the shared title hero. Defaults to `1`, keeping the
  /// single-line non-wrapping behavior for existing callers.
  final int titleMaxLines;
}

/// Vertical resting alignment for a [showWarmMorphCardDialog] card.
enum WarmMorphPlacement {
  /// High golden position safe from soft-keyboard overlap; top stays locked
  /// while remaining in this mode so IME changes cause zero displacement.
  keyboardSafe,

  /// Visually centered on screen (respecting safe areas and side margins).
  centered,
}

/// Per-frame visibility/transform state delivered to modal content slots without
/// rebuilding the full form tree on every 120Hz tick.
class WarmMorphFrame {
  const WarmMorphFrame({
    required this.hideRealHeader,
    required this.bodyOpacity,
    required this.bodyScale,
    required this.ignoreBodyPointers,
    required this.isSettled,
  });

  static const settled = WarmMorphFrame(
    hideRealHeader: false,
    bodyOpacity: 1.0,
    bodyScale: 1.0,
    ignoreBodyPointers: false,
    isSettled: true,
  );

  final bool hideRealHeader;
  final double bodyOpacity;
  final double bodyScale;
  final bool ignoreBodyPointers;
  final bool isSettled;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WarmMorphFrame &&
          hideRealHeader == other.hideRealHeader &&
          (bodyOpacity - other.bodyOpacity).abs() < 0.0005 &&
          (bodyScale - other.bodyScale).abs() < 0.0005 &&
          ignoreBodyPointers == other.ignoreBodyPointers &&
          isSettled == other.isSettled;

  @override
  int get hashCode => Object.hash(
    hideRealHeader,
    bodyOpacity,
    bodyScale,
    ignoreBodyPointers,
    isSettled,
  );
}

/// Exposes morph coordination handles to the modal content tree.
class WarmMorphScope extends InheritedWidget {
  const WarmMorphScope({
    super.key,
    required this.frameListenable,
    required this.decorateSurface,
    required this.managesHeight,
    this.headerIconKey,
    this.headerTitleKey,
    required super.child,
  });

  final ValueListenable<WarmMorphFrame> frameListenable;
  final bool decorateSurface;
  final bool managesHeight;
  final GlobalKey? headerIconKey;
  final GlobalKey? headerTitleKey;

  static WarmMorphScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WarmMorphScope>();

  @override
  bool updateShouldNotify(WarmMorphScope oldWidget) =>
      frameListenable != oldWidget.frameListenable ||
      decorateSurface != oldWidget.decorateSurface ||
      managesHeight != oldWidget.managesHeight ||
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

/// Creates the [PopupRoute] backing [showWarmMorphCardDialog] for callers that
/// need direct route lifecycle control (such as immediate animation-free
/// removal when handing off to a native Activity).
PopupRoute<T> createWarmMorphCardRoute<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required String barrierLabel,
  required String semanticLabel,
  WarmMorphSource? source,
  WarmMorphSharedHeader? sharedHeader,
  WarmMorphPlacement initialPlacement = WarmMorphPlacement.keyboardSafe,
  ValueListenable<WarmMorphPlacement>? placementListenable,
  WidgetBuilder? backgroundBuilder,
  Widget Function(BuildContext context, Rect cardRect)? overlayBuilder,
  double maxWidth = 400.0,
  double horizontalMargin = 20.0,
  double estimatedHeight = 344.0,
  Key? containerKey,
  Widget Function(Widget child)? mediaQueryWrapper,
}) {
  final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  return _WarmMorphCardRoute<T>(
    builder: builder,
    barrierLabelText: barrierLabel,
    semanticLabel: semanticLabel,
    disableMotion: reduced,
    source: source,
    sharedHeader: sharedHeader,
    initialPlacement: initialPlacement,
    placementListenable: placementListenable,
    backgroundBuilder: backgroundBuilder,
    overlayBuilder: overlayBuilder,
    maxWidth: maxWidth,
    horizontalMargin: horizontalMargin,
    estimatedHeight: estimatedHeight,
    containerKey: containerKey,
    mediaQueryWrapper: mediaQueryWrapper,
  );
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
  WarmMorphPlacement initialPlacement = WarmMorphPlacement.keyboardSafe,
  ValueListenable<WarmMorphPlacement>? placementListenable,
  WidgetBuilder? backgroundBuilder,
  Widget Function(BuildContext context, Rect cardRect)? overlayBuilder,
  double maxWidth = 400.0,
  double horizontalMargin = 20.0,
  double estimatedHeight = 344.0,
  Key? containerKey,
  Widget Function(Widget child)? mediaQueryWrapper,
  bool useRootNavigator = true,
}) {
  return Navigator.of(context, rootNavigator: useRootNavigator).push<T>(
    createWarmMorphCardRoute<T>(
      context: context,
      builder: builder,
      barrierLabel: barrierLabel,
      semanticLabel: semanticLabel,
      source: source,
      sharedHeader: sharedHeader,
      initialPlacement: initialPlacement,
      placementListenable: placementListenable,
      backgroundBuilder: backgroundBuilder,
      overlayBuilder: overlayBuilder,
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
    required this.initialPlacement,
    this.placementListenable,
    this.backgroundBuilder,
    this.overlayBuilder,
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
  final WarmMorphPlacement initialPlacement;
  final ValueListenable<WarmMorphPlacement>? placementListenable;
  final WidgetBuilder? backgroundBuilder;
  final Widget Function(BuildContext context, Rect cardRect)? overlayBuilder;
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
    final status = animation.status;
    final settled = status == AnimationStatus.completed || disableMotion;
    if (!morphActive) {
      return WarmMorphFrame(
        hideRealHeader: false,
        bodyOpacity: 1.0,
        bodyScale: 1.0,
        ignoreBodyPointers: status == AnimationStatus.reverse,
        isSettled: settled,
      );
    }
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
      isSettled: false,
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
      initialPlacement: initialPlacement,
      placementListenable: placementListenable,
      backgroundBuilder: backgroundBuilder,
      overlayBuilder: overlayBuilder,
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
    required this.initialPlacement,
    required this.placementListenable,
    required this.backgroundBuilder,
    required this.overlayBuilder,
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
  final WarmMorphPlacement initialPlacement;
  final ValueListenable<WarmMorphPlacement>? placementListenable;
  final WidgetBuilder? backgroundBuilder;
  final Widget Function(BuildContext context, Rect cardRect)? overlayBuilder;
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

class _WarmMorphCardStageState extends State<_WarmMorphCardStage>
    with SingleTickerProviderStateMixin {
  static const _glideDuration = Duration(milliseconds: 300);
  static const _glideCurve = Cubic(0.22, 1.0, 0.36, 1.0);

  final GlobalKey _contentRootKey = GlobalKey();
  final GlobalKey _headerIconKey = GlobalKey();
  final GlobalKey _headerTitleKey = GlobalKey();

  late final ValueNotifier<WarmMorphFrame> _frameNotifier;
  late final AnimationController _glideController;

  late WarmMorphPlacement _placement;
  double? _lockedKeyboardBaseHeight;
  double? _measuredHeight;
  double? _fallbackLockedKeyboardTop;
  Rect? _settledRect;
  Rect? _glideFrom;
  Rect? _glideTo;
  Rect? _reverseTargetRect;
  double _fallbackFromProgress = 0.0;
  double _fallbackToProgress = 0.0;
  Rect? _targetIconLocalRect;
  Rect? _targetTitleLocalRect;
  Size? _lastScreenSize;
  double? _lastTopSafe;
  double? _lastBottomSafe;
  double _lastTextScale = 1.0;
  bool _anchorMeasureScheduled = false;

  bool get _hasSharedHero =>
      widget.source != null &&
      widget.sharedHeader != null &&
      widget.source!.hasSharedHeaderAnchors;

  @override
  void initState() {
    super.initState();
    _placement = widget.placementListenable?.value ?? widget.initialPlacement;
    final initialProgress = _placement == WarmMorphPlacement.centered
        ? 1.0
        : 0.0;
    _fallbackFromProgress = initialProgress;
    _fallbackToProgress = initialProgress;
    _glideController = AnimationController(
      vsync: this,
      duration: _glideDuration,
      value: 1.0,
    );
    _frameNotifier = ValueNotifier<WarmMorphFrame>(_computeFrame());
    widget.animation.addListener(_onAnimationChanged);
    widget.animation.addStatusListener(_onAnimationStatusChanged);
    widget.placementListenable?.addListener(_onPlacementChanged);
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
    if (oldWidget.placementListenable != widget.placementListenable) {
      oldWidget.placementListenable?.removeListener(_onPlacementChanged);
      widget.placementListenable?.addListener(_onPlacementChanged);
      final next = widget.placementListenable?.value ?? widget.initialPlacement;
      if (next != _placement) {
        _placement = next;
        _scheduleMeasurement(_measuredHeight);
      }
    }
  }

  @override
  void dispose() {
    widget.animation.removeListener(_onAnimationChanged);
    widget.animation.removeStatusListener(_onAnimationStatusChanged);
    widget.placementListenable?.removeListener(_onPlacementChanged);
    _glideController.dispose();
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

  void _onAnimationStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.reverse) {
      _reverseTargetRect = _currentGlideRect() ?? _settledRect;
      _glideController.stop();
    } else if (status == AnimationStatus.completed) {
      _reverseTargetRect = null;
      if (_lastScreenSize != null) {
        _settledRect = _computeTargetRect(
          screenSize: _lastScreenSize!,
          topSafe: _lastTopSafe ?? 0.0,
          bottomSafe: _lastBottomSafe ?? 0.0,
          textScale: _lastTextScale,
          placement: _placement,
          measuredHeight: _measuredHeight,
        );
      }
    }
    _onAnimationChanged();
  }

  void _onPlacementChanged() {
    final next = widget.placementListenable?.value ?? widget.initialPlacement;
    if (next == _placement || !mounted) return;
    final currentFallbackProgress = _currentFallbackProgress();
    _placement = next;
    final targetFallbackProgress = next == WarmMorphPlacement.centered
        ? 1.0
        : 0.0;
    if (widget.source == null) {
      if (widget.disableMotion) {
        _fallbackFromProgress = targetFallbackProgress;
        _fallbackToProgress = targetFallbackProgress;
        _glideController.value = 1.0;
      } else {
        _fallbackFromProgress = currentFallbackProgress;
        _fallbackToProgress = targetFallbackProgress;
        _glideController.forward(from: 0.0);
      }
      setState(() {});
      return;
    }
    _scheduleMeasurement(_measuredHeight);
  }

  double _currentFallbackProgress() {
    final t = _glideCurve.transform(_glideController.value.clamp(0.0, 1.0));
    return lerpDouble(_fallbackFromProgress, _fallbackToProgress, t)!;
  }

  Rect? _currentGlideRect() {
    if (_glideFrom != null && _glideTo != null) {
      final t = _glideCurve.transform(_glideController.value.clamp(0.0, 1.0));
      return Rect.lerp(_glideFrom, _glideTo, t);
    }
    return _settledRect;
  }

  void _onContentSizeChanged(Size size) {
    final h = size.height;
    if (h <= 0 || !h.isFinite) return;
    final needsKeyboardBase =
        _placement == WarmMorphPlacement.keyboardSafe &&
        _lockedKeyboardBaseHeight == null;
    final heightChanged =
        _measuredHeight == null || (h - _measuredHeight!).abs() > 0.5;
    final needsHeaderAnchors =
        _hasSharedHero &&
        (_targetIconLocalRect == null || _targetTitleLocalRect == null);
    if (!needsKeyboardBase && !heightChanged && !needsHeaderAnchors) return;
    _scheduleMeasurement(h);
  }

  void _scheduleMeasurement(double? measuredHeight) {
    if (measuredHeight != null && measuredHeight > 0 && measuredHeight.isFinite) {
      _measuredHeight = measuredHeight;
    }
    if (_anchorMeasureScheduled) return;
    _anchorMeasureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _anchorMeasureScheduled = false;
      if (!mounted) return;
      Rect? nextIconLocal = _targetIconLocalRect;
      Rect? nextTitleLocal = _targetTitleLocalRect;
      final rootBox = _contentRootKey.currentContext?.findRenderObject();
      if (rootBox is RenderBox && rootBox.hasSize) {
        final measured = rootBox.size.height;
        if (measured > 0 && measured.isFinite) {
          _measuredHeight = measured;
        }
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

      if (_placement == WarmMorphPlacement.keyboardSafe &&
          _measuredHeight != null) {
        _lockedKeyboardBaseHeight ??= _measuredHeight;
      }

      final screenSize = _lastScreenSize;
      if (widget.source != null && screenSize != null) {
        final nextTarget = _computeTargetRect(
          screenSize: screenSize,
          topSafe: _lastTopSafe ?? 0.0,
          bottomSafe: _lastBottomSafe ?? 0.0,
          textScale: _lastTextScale,
          placement: _placement,
          measuredHeight: _measuredHeight,
        );
        if (widget.animation.status == AnimationStatus.completed) {
          final from = _currentGlideRect() ?? _settledRect;
          if (from == null || widget.disableMotion) {
            _settledRect = nextTarget;
            _glideFrom = null;
            _glideTo = null;
            _glideController.value = 1.0;
          } else if ((nextTarget.top - from.top).abs() > 0.5 ||
              (nextTarget.height - from.height).abs() > 0.5) {
            _glideFrom = from;
            _glideTo = nextTarget;
            _settledRect = nextTarget;
            _glideController.forward(from: 0.0);
          } else {
            _settledRect = nextTarget;
          }
        } else if (widget.animation.status != AnimationStatus.reverse) {
          _settledRect = nextTarget;
        }
      }

      setState(() {
        _targetIconLocalRect = nextIconLocal;
        _targetTitleLocalRect = nextTitleLocal;
      });
    });
  }

  Rect _computeTargetRect({
    required Size screenSize,
    required double topSafe,
    required double bottomSafe,
    required double textScale,
    required WarmMorphPlacement placement,
    required double? measuredHeight,
  }) {
    final maxAllowedWidth = max(
      0.0,
      screenSize.width - widget.horizontalMargin * 2.0,
    );
    final targetWidth = min(widget.maxWidth, maxAllowedWidth);
    final targetLeft = (screenSize.width - targetWidth) / 2.0;
    final estimatedBase =
        widget.estimatedHeight * (1.0 + max(0.0, textScale - 1.0) * 0.45);

    if (placement == WarmMorphPlacement.centered) {
      final maxCardHeight =
          (screenSize.height - topSafe - bottomSafe - 48.0).clamp(
            180.0,
            screenSize.height,
          );
      final targetHeight = (measuredHeight ?? estimatedBase).clamp(
        120.0,
        maxCardHeight,
      );
      final minTop = topSafe + 24.0;
      final maxTop = max(
        minTop,
        screenSize.height - bottomSafe - targetHeight - 24.0,
      );
      final targetTop = ((screenSize.height - targetHeight) * 0.5).clamp(
        minTop,
        maxTop,
      );
      return Rect.fromLTWH(targetLeft, targetTop, targetWidth, targetHeight);
    }

    final minTop = topSafe + 76.0;
    final maxTop = topSafe + 150.0;
    final baseHeight =
        _lockedKeyboardBaseHeight ?? measuredHeight ?? estimatedBase;
    final targetTop = ((screenSize.height - baseHeight) * 0.34).clamp(
      minTop,
      maxTop,
    );
    final maxCardHeight =
        (screenSize.height - targetTop - bottomSafe - 16.0).clamp(
          180.0,
          screenSize.height,
        );
    final targetHeight = (measuredHeight ?? baseHeight).clamp(
      120.0,
      maxCardHeight,
    );
    return Rect.fromLTWH(targetLeft, targetTop, targetWidth, targetHeight);
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    if (_lastScreenSize != screenSize ||
        _lastTopSafe != viewPadding.top ||
        _lastBottomSafe != viewPadding.bottom) {
      _lastScreenSize = screenSize;
      _lastTopSafe = viewPadding.top;
      _lastBottomSafe = viewPadding.bottom;
      _lockedKeyboardBaseHeight = null;
      _fallbackLockedKeyboardTop = null;
      _settledRect = null;
      _glideFrom = null;
      _glideTo = null;
      _targetIconLocalRect = null;
      _targetTitleLocalRect = null;
    }
    _lastTextScale = textScale;

    final maxAllowedWidth = max(
      0.0,
      screenSize.width - widget.horizontalMargin * 2.0,
    );
    final targetWidth = min(widget.maxWidth, maxAllowedWidth);
    final source = widget.source;

    final backgroundLayer = widget.backgroundBuilder != null
        ? Positioned.fill(
            child: RepaintBoundary(child: widget.backgroundBuilder!(context)),
          )
        : null;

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
      final fallbackCardRect = _computeTargetRect(
        screenSize: screenSize,
        topSafe: viewPadding.top,
        bottomSafe: viewPadding.bottom,
        textScale: textScale,
        placement: _placement,
        measuredHeight: _measuredHeight,
      );
      return Stack(
        children: [
          ?backgroundLayer,
          Positioned.fill(
            child: WarmGlassBackdrop(
              progress: t,
              skipBlur: true,
              onTap: widget.onBackdropTap,
            ),
          ),
          AnimatedBuilder(
            animation: _glideController,
            child: Opacity(
              opacity: opacity,
              child: Transform.scale(
                scale: scale,
                child: _MeasureSize(
                  onChange: (sz) {
                    if (sz.height > 0 && sz.height.isFinite) {
                      _measuredHeight = sz.height;
                    }
                  },
                  child: WarmMorphScope(
                    frameListenable: _frameNotifier,
                    decorateSurface: true,
                    managesHeight: false,
                    child: widget.child,
                  ),
                ),
              ),
            ),
            builder: (_, child) => CustomSingleChildLayout(
              delegate: _GoldenCardLayoutDelegate(
                targetWidth: targetWidth,
                topSafe: viewPadding.top,
                bottomSafe: viewPadding.bottom,
                centeredProgress: _currentFallbackProgress(),
                lockedKeyboardTop: _fallbackLockedKeyboardTop,
                onFirstKeyboardTop: (top) =>
                    _fallbackLockedKeyboardTop ??= top,
              ),
              child: child,
            ),
          ),
          if (widget.overlayBuilder != null)
            Positioned.fill(
              child: widget.overlayBuilder!(context, fallbackCardRect),
            ),
        ],
      );
    }

    final rawTargetRect = _computeTargetRect(
      screenSize: screenSize,
      topSafe: viewPadding.top,
      bottomSafe: viewPadding.bottom,
      textScale: textScale,
      placement: _placement,
      measuredHeight: _measuredHeight,
    );
    final maxCardHeight = _placement == WarmMorphPlacement.centered
        ? (screenSize.height - viewPadding.top - viewPadding.bottom - 48.0)
              .clamp(180.0, screenSize.height)
        : (screenSize.height - rawTargetRect.top - viewPadding.bottom - 16.0)
              .clamp(180.0, screenSize.height);

    final curvedT = widget.curvedProgressResolver(widget.animation);
    final sourceRect = source.sourceRect;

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

    final measuredContent = OverflowBox(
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
              managesHeight: true,
              headerIconKey: _headerIconKey,
              headerTitleKey: _headerTitleKey,
              child: widget.child,
            ),
          ),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _glideController,
      child: measuredContent,
      builder: (context, content) {
        final Rect activeTargetRect;
        if (widget.animation.status == AnimationStatus.reverse) {
          activeTargetRect = _reverseTargetRect ?? _settledRect ?? rawTargetRect;
        } else if (widget.animation.status == AnimationStatus.completed) {
          activeTargetRect = _currentGlideRect() ?? rawTargetRect;
        } else {
          activeTargetRect = rawTargetRect;
        }
        final currentRect = Rect.lerp(sourceRect, activeTargetRect, curvedT)!;

        return Stack(
          children: [
            ?backgroundLayer,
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
                        content!,
                        if (showSharedHero)
                          ..._buildSharedHeroLayers(
                            context: context,
                            source: source,
                            sharedHeader: widget.sharedHeader!,
                            currentRect: currentRect,
                            targetRect: activeTargetRect,
                            curvedT: curvedT,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (widget.overlayBuilder != null)
              Positioned.fill(
                child: widget.overlayBuilder!(context, currentRect),
              ),
          ],
        );
      },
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

    final useCustomIconDimensions =
        sharedHeader.sourceIconDimensions != null ||
        sharedHeader.targetIconDimensions != null;
    final multiLineTitle = sharedHeader.titleMaxLines > 1;

    final fallbackTargetIconSize =
        sharedHeader.targetIconDimensions ??
        Size.square(sharedHeader.targetIconSize);
    final targetIconLocal =
        _targetIconLocalRect ??
        Rect.fromLTWH(
          useCustomIconDimensions ? 22.0 : 24.0,
          22.0,
          fallbackTargetIconSize.width,
          fallbackTargetIconSize.height,
        );
    final targetTitleLocal =
        _targetTitleLocalRect ??
        Rect.fromLTWH(
          (useCustomIconDimensions ? 22.0 : 24.0) +
              fallbackTargetIconSize.width +
              10.0,
          22.0,
          multiLineTitle
              ? max(
                  96.0,
                  targetRect.width - 44.0 - fallbackTargetIconSize.width - 10.0,
                )
              : 96.0,
          fallbackTargetIconSize.height,
        );

    final targetIconRect = targetIconLocal.shift(targetRect.topLeft);
    final targetTitleRect = targetTitleLocal.shift(targetRect.topLeft);

    final iconCenter =
        Offset.lerp(sourceIconRect.center, targetIconRect.center, curvedT)! -
        currentRect.topLeft;

    final Widget iconLayer;
    if (useCustomIconDimensions) {
      final srcSize =
          sharedHeader.sourceIconDimensions ??
          Size.square(sharedHeader.sourceIconSize);
      final targetScaleX = targetIconRect.width / srcSize.width;
      final targetScaleY = targetIconRect.height / srcSize.height;
      final scaleX = lerpDouble(1.0, targetScaleX, curvedT)!;
      final scaleY = lerpDouble(1.0, targetScaleY, curvedT)!;
      iconLayer = Positioned(
        left: iconCenter.dx - srcSize.width / 2.0,
        top: iconCenter.dy - srcSize.height / 2.0,
        width: srcSize.width,
        height: srcSize.height,
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: Transform.scale(
              key: const ValueKey('warm-morph-shared-icon'),
              scaleX: scaleX,
              scaleY: scaleY,
              alignment: Alignment.center,
              child: sharedHeader.iconBuilder(context),
            ),
          ),
        ),
      );
    } else {
      // 1) Icon: render at sourceIconSize (38x38) and GPU-scale down to
      // targetIconSize / sourceIconSize (30 / 38 ≈ 0.7895), centered along
      // Offset.lerp(sourceIconCenter, targetIconCenter, curvedT).
      final sourceIconDim = sharedHeader.sourceIconSize;
      final targetIconScale = targetIconRect.width / sourceIconDim;
      final iconScale = lerpDouble(1.0, targetIconScale, curvedT)!;
      iconLayer = Positioned(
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
      );
    }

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
    final titleBoxWidth = multiLineTitle
        ? max(targetTitleRect.width, 48.0)
        : max(targetTitleRect.width + 12.0, 96.0);

    return [
      iconLayer,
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
                    maxLines: sharedHeader.titleMaxLines,
                    softWrap: multiLineTitle,
                    overflow: multiLineTitle ? TextOverflow.ellipsis : null,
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
    required this.centeredProgress,
    required this.lockedKeyboardTop,
    required this.onFirstKeyboardTop,
  });

  final double targetWidth;
  final double topSafe;
  final double bottomSafe;
  final double centeredProgress;
  final double? lockedKeyboardTop;
  final ValueChanged<double> onFirstKeyboardTop;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxCardHeight = centeredProgress >= 0.5
        ? (constraints.maxHeight - topSafe - bottomSafe - 48.0).clamp(
            180.0,
            constraints.maxHeight,
          )
        : (constraints.maxHeight -
                  (lockedKeyboardTop ?? (topSafe + 76.0)) -
                  bottomSafe -
                  16.0)
              .clamp(180.0, constraints.maxHeight);
    return BoxConstraints(
      minWidth: targetWidth,
      maxWidth: targetWidth,
      minHeight: 0,
      maxHeight: maxCardHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final keyboardTop =
        lockedKeyboardTop ??
        ((size.height - childSize.height) * 0.34).clamp(
          topSafe + 76.0,
          topSafe + 150.0,
        );
    if (centeredProgress < 0.05) {
      onFirstKeyboardTop(keyboardTop);
    }
    final minCenteredTop = topSafe + 24.0;
    final maxCenteredTop = max(
      minCenteredTop,
      size.height - bottomSafe - childSize.height - 24.0,
    );
    final centeredTop = ((size.height - childSize.height) * 0.5).clamp(
      minCenteredTop,
      maxCenteredTop,
    );
    final top = lerpDouble(keyboardTop, centeredTop, centeredProgress)!;
    final left = (size.width - childSize.width) / 2.0;
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_GoldenCardLayoutDelegate oldDelegate) =>
      targetWidth != oldDelegate.targetWidth ||
      topSafe != oldDelegate.topSafe ||
      bottomSafe != oldDelegate.bottomSafe ||
      (centeredProgress - oldDelegate.centeredProgress).abs() > 0.0005 ||
      lockedKeyboardTop != oldDelegate.lockedKeyboardTop;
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
