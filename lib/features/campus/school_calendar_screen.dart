import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_segmented_control.dart';
import '../../theme/palette.dart';

class SchoolCalendarScreen extends StatefulWidget {
  const SchoolCalendarScreen({super.key, this.initialSemester = 1});

  final int initialSemester;

  @override
  State<SchoolCalendarScreen> createState() => _SchoolCalendarScreenState();
}

class _SchoolCalendarScreenState extends State<SchoolCalendarScreen>
    with SingleTickerProviderStateMixin {
  static const double _minScale = 1.0;
  static const double _maxScale = 4.5;
  static const double _doubleTapScale = 2.4;
  static const double _zoomThreshold = 1.02;

  late int _semester;
  late final TransformationController _transformController;
  late final AnimationController _zoomController;
  Animation<Matrix4>? _zoomAnimation;
  Offset? _doubleTapDownPosition;
  bool _isZoomed = false;

  @override
  void initState() {
    super.initState();
    _semester = widget.initialSemester == 2 ? 2 : 1;
    _transformController = TransformationController()
      ..addListener(_handleTransformChanged);
    _zoomController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(_handleZoomTick);
  }

  @override
  void dispose() {
    _zoomController
      ..removeListener(_handleZoomTick)
      ..dispose();
    _transformController
      ..removeListener(_handleTransformChanged)
      ..dispose();
    super.dispose();
  }

  double get _currentScale => _transformController.value.getMaxScaleOnAxis();

  void _handleTransformChanged() {
    final zoomed = _currentScale > _zoomThreshold;
    if (zoomed != _isZoomed && mounted) {
      setState(() => _isZoomed = zoomed);
    }
  }

  void _handleZoomTick() {
    final anim = _zoomAnimation;
    if (anim != null) {
      _transformController.value = anim.value;
    }
  }

  void _animateToMatrix(Matrix4 target, {bool animate = true}) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _zoomController.stop();
    if (!animate || reduced) {
      _zoomAnimation = null;
      _transformController.value = target;
      return;
    }
    _zoomAnimation = Matrix4Tween(
      begin: Matrix4.copy(_transformController.value),
      end: target,
    ).animate(
      CurvedAnimation(parent: _zoomController, curve: Curves.easeOutCubic),
    );
    _zoomController.forward(from: 0);
  }

  void _resetZoom({bool animate = true}) {
    _animateToMatrix(Matrix4.identity(), animate: animate);
  }

  void _handleDoubleTap(Size viewportSize) {
    PaperHaptics.tick();
    if (_currentScale > _zoomThreshold) {
      _resetZoom();
      return;
    }
    final tap =
        _doubleTapDownPosition ??
        Offset(viewportSize.width / 2, viewportSize.height / 2);
    const scale = _doubleTapScale;
    final maxTx = viewportSize.width * (scale - 1);
    final maxTy = viewportSize.height * (scale - 1);
    final tx = (-tap.dx * (scale - 1)).clamp(-maxTx, 0.0).toDouble();
    final ty = (-tap.dy * (scale - 1)).clamp(-maxTy, 0.0).toDouble();
    final target = Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(0, 3, tx)
      ..setEntry(1, 3, ty);
    _animateToMatrix(target);
  }

  void _selectSemester(int next) {
    if (next == _semester) return;
    PaperHaptics.tick();
    _resetZoom(animate: false);
    setState(() => _semester = next);
  }

  String get _assetPath => _semester == 2
      ? 'assets/images/school_calendar_2.jpg'
      : 'assets/images/school_calendar_1.jpg';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    Widget image = Image.asset(
      _assetPath,
      key: ValueKey('calendar-image-$_semester'),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );
    if (dark) {
      image = ColorFiltered(
        colorFilter: ColorFilter.mode(
          Colors.black.withValues(alpha: 0.14),
          BlendMode.darken,
        ),
        child: image,
      );
    }

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: const Text('学校校历'),
        actions: [
          AnimatedOpacity(
            opacity: _isZoomed ? 1.0 : 0.0,
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            child: IgnorePointer(
              ignoring: !_isZoomed,
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Semantics(
                  button: true,
                  label: '复位缩放',
                  child: PaperPressable(
                    key: const ValueKey('calendar-reset-zoom'),
                    weight: PressWeight.light,
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => _resetZoom(),
                    child: SizedBox(
                      width: 36,
                      height: 36,
                      child: Center(
                        child: Icon(
                          CupertinoIcons.arrow_counterclockwise,
                          size: 19,
                          color: ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: WarmSegmentedControl<int>(
                key: const ValueKey('calendar-semester-switch'),
                value: _semester,
                onChanged: _selectSemester,
                options: const [
                  WarmSegmentOption(
                    value: 1,
                    label: '第一学期',
                    key: ValueKey('calendar-semester-1'),
                  ),
                  WarmSegmentOption(
                    value: 2,
                    label: '第二学期',
                    key: ValueKey('calendar-semester-2'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: WarmGroupedCard(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final viewport = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onDoubleTapDown: (details) {
                          _doubleTapDownPosition = details.localPosition;
                        },
                        onDoubleTap: () => _handleDoubleTap(viewport),
                        child: InteractiveViewer(
                          key: const ValueKey('calendar-interactive-viewer'),
                          transformationController: _transformController,
                          minScale: _minScale,
                          maxScale: _maxScale,
                          boundaryMargin: const EdgeInsets.all(24),
                          child: SizedBox(
                            width: viewport.width,
                            height: viewport.height,
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: image,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, bottomInset + 16),
              child: Text(
                '双指缩放或双击放大查看',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
