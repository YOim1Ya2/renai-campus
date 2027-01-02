import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_segmented_control.dart';
import '../../theme/palette.dart';

/// 后续放入高清手绘/实景校园地图后，仅需填写此常量即可无缝替换下方矢量示意底图。
/// 例如：`const String? _campusMapAssetPath = 'assets/images/campus_map.jpg';`
const String? _campusMapAssetPath = null;

class _CampusPlace {
  const _CampusPlace({
    required this.id,
    required this.label,
    required this.summary,
    required this.direction,
  });

  final String id;
  final String label;
  final String summary;
  final String direction;
}

const _campusPlaces = <_CampusPlace>[
  _CampusPlace(
    id: 'teaching',
    label: '教学楼',
    summary: '1教–6教 呈东西两翼分布，环绕中心湖畔北侧与东侧主干道。',
    direction: '校园中北部 · 距主入口步行约 4–7 分钟',
  ),
  _CampusPlace(
    id: 'library',
    label: '图书馆',
    summary: '位于中心湖畔西侧核心位置，提供自习阅览区与电子检索服务。',
    direction: '中心湖西岸 · 毗邻 1教 与 2教',
  ),
  _CampusPlace(
    id: 'dorm',
    label: '宿舍区',
    summary: '生活区集中于校园西南部与南侧林荫道沿线，靠近食堂与快递站。',
    direction: '校园西南部 · 近生活服务主街',
  ),
  _CampusPlace(
    id: 'canteen',
    label: '食堂',
    summary: '紧邻宿舍区与湖畔南端，午晚高峰建议错峰就餐。',
    direction: '校园南部 · 宿舍区东侧',
  ),
  _CampusPlace(
    id: 'express',
    label: '快递站',
    summary: '位于生活区南侧近出入口处，支持多品牌包裹自助取件。',
    direction: '校园东南生活区 · 靠近南门通道',
  ),
];

class CampusMapScreen extends StatefulWidget {
  const CampusMapScreen({super.key});

  @override
  State<CampusMapScreen> createState() => _CampusMapScreenState();
}

class _CampusMapScreenState extends State<CampusMapScreen>
    with SingleTickerProviderStateMixin {
  static const double _minScale = 1.0;
  static const double _maxScale = 4.0;
  static const double _doubleTapScale = 2.4;
  static const double _zoomThreshold = 1.02;

  late final TransformationController _transformController;
  late final AnimationController _zoomController;
  Animation<Matrix4>? _zoomAnimation;
  Offset? _doubleTapDownPosition;
  bool _isZoomed = false;
  _CampusPlace? _selectedPlace;

  @override
  void initState() {
    super.initState();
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
    )
        .chain(CurveTween(curve: Curves.easeOutCubic))
        .animate(_zoomController);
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

  void _togglePlace(_CampusPlace place) {
    PaperHaptics.tick();
    setState(() {
      if (_selectedPlace?.id == place.id) {
        _selectedPlace = null;
      } else {
        _selectedPlace = place;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final isDarkNeutral =
        dark && HSLColor.fromColor(colors.primary).saturation < 0.15;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final selectedBg = dark
        ? (isDarkNeutral ? const Color(0xFFF5F4EF) : colors.primary)
        : (warm ? WarmPaper.ink : colors.primary);
    final selectedFg = dark
        ? (isDarkNeutral ? const Color(0xFF181816) : colors.onPrimary)
        : (warm ? WarmPaper.card : colors.onPrimary);
    final unselectedBg = dark
        ? WarmSegmentedControl.darkGrooveColor
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    final unselectedFg = dark
        ? const Color(0xFFB8B5AE)
        : (warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant);

    Widget buildMapSurface(Size viewport) {
      final assetPath = _campusMapAssetPath;
      if (assetPath != null) {
        Widget img = Image.asset(
          assetPath,
          key: const ValueKey('campus-map-asset-image'),
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        );
        if (dark) {
          img = ColorFiltered(
            colorFilter: ColorFilter.mode(
              Colors.black.withValues(alpha: 0.14),
              BlendMode.darken,
            ),
            child: img,
          );
        }
        return SizedBox(
          width: viewport.width,
          height: viewport.height,
          child: Padding(padding: const EdgeInsets.all(10), child: img),
        );
      }
      return SizedBox(
        width: viewport.width,
        height: viewport.height,
        child: CustomPaint(
          key: const ValueKey('campus-map-schematic'),
          painter: _CampusSchematicMapPainter(
            dark: dark,
            warm: warm,
            colors: colors,
            highlightedId: _selectedPlace?.id,
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: const Text('校园地图'),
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
                    key: const ValueKey('campus-map-reset-zoom'),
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
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                child: Stack(
                  children: [
                    Positioned.fill(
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
                                key: const ValueKey('campus-map-viewer'),
                                transformationController: _transformController,
                                minScale: _minScale,
                                maxScale: _maxScale,
                                boundaryMargin: const EdgeInsets.all(24),
                                child: buildMapSurface(viewport),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: AnimatedSwitcher(
                        duration: reduced
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: _selectedPlace == null
                            ? const SizedBox.shrink()
                            : WarmGroupedCard(
                                key: ValueKey(
                                  'campus-map-place-${_selectedPlace!.id}',
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    13,
                                    12,
                                    13,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              _selectedPlace!.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w600,
                                                    color: ink,
                                                  ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              _selectedPlace!.direction,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                    color: muted,
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                            ),
                                            const SizedBox(height: 5),
                                            Text(
                                              _selectedPlace!.summary,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    fontSize: 12.5,
                                                    height: 1.4,
                                                    color: ink.withValues(
                                                      alpha: 0.86,
                                                    ),
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Semantics(
                                        button: true,
                                        label: '关闭地点卡片',
                                        child: PaperPressable(
                                          key: const ValueKey(
                                            'campus-map-place-close',
                                          ),
                                          weight: PressWeight.light,
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          onTap: () => setState(
                                            () => _selectedPlace = null,
                                          ),
                                          child: SizedBox(
                                            width: 28,
                                            height: 28,
                                            child: Center(
                                              child: Icon(
                                                CupertinoIcons.xmark,
                                                size: 15,
                                                color: muted,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const TautBouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _campusPlaces.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final place = _campusPlaces[index];
                  final active = _selectedPlace?.id == place.id;
                  return Semantics(
                    button: true,
                    selected: active,
                    label: place.label,
                    child: PaperPressable(
                      key: ValueKey('campus-map-chip-${place.id}'),
                      weight: PressWeight.light,
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => _togglePlace(place),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: active ? selectedBg : unselectedBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          place.label,
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: active
                                ? FontWeight.w600
                                : FontWeight.w500,
                            height: 1.1,
                            color: active ? selectedFg : unselectedFg,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 10, 20, bottomInset + 16),
              child: Text(
                '示意图供方位参考 · 双指缩放或双击放大',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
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

class _CampusSchematicMapPainter extends CustomPainter {
  const _CampusSchematicMapPainter({
    required this.dark,
    required this.warm,
    required this.colors,
    required this.highlightedId,
  });

  final bool dark;
  final bool warm;
  final ColorScheme colors;
  final String? highlightedId;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final groundColor = dark
        ? const Color(0xFF1B1B19)
        : (warm ? const Color(0xFFF6F3EC) : colors.surfaceContainerLowest);
    final roadColor = dark
        ? const Color(0xFF282825)
        : (warm ? const Color(0xFFE7E2D8) : colors.surfaceContainerHigh);
    final greenColor = dark
        ? const Color(0xFF222A24)
        : const Color(0xFFE7EFE8);
    final lakeColor = dark
        ? const Color(0xFF1F2B33)
        : const Color(0xFFDFEAEE);
    final lakeBorder = dark
        ? const Color(0xFF334754)
        : const Color(0xFFC2D7DF);
    final buildingFill = dark
        ? const Color(0xFF2A2A27)
        : const Color(0xFFFFFFFF);
    final buildingStroke = dark
        ? const Color(0xFF3E3E3A)
        : const Color(0xFFD5D0C6);
    final highlightFill = dark
        ? const Color(0xFF3C3326)
        : const Color(0xFFF2E6D5);
    final highlightStroke = dark
        ? const Color(0xFFDFBA88)
        : const Color(0xFF8C6239);
    final labelColor = dark
        ? const Color(0xFFEAE8E1)
        : const Color(0xFF2E2C28);
    final mutedLabelColor = dark
        ? const Color(0xFF9A978F)
        : const Color(0xFF706C64);

    // Paper canvas
    canvas.drawRect(Offset.zero & size, Paint()..color = groundColor);

    // Subtle green lawn blocks
    final lawnPaint = Paint()..color = greenColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.07, w * 0.84, h * 0.86),
        const Radius.circular(18),
      ),
      Paint()
        ..color = buildingStroke.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.34, h * 0.33, w * 0.36, h * 0.28),
        const Radius.circular(24),
      ),
      lawnPaint,
    );

    // Main horizontal & vertical roads
    final roadPaint = Paint()
      ..color = roadColor
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(w * 0.12, h * 0.30), Offset(w * 0.88, h * 0.30), roadPaint);
    canvas.drawLine(Offset(w * 0.12, h * 0.65), Offset(w * 0.88, h * 0.65), roadPaint);
    canvas.drawLine(Offset(w * 0.32, h * 0.11), Offset(w * 0.32, h * 0.89), roadPaint);
    canvas.drawLine(Offset(w * 0.72, h * 0.11), Offset(w * 0.72, h * 0.89), roadPaint);

    // Central Lake (湖畔)
    final lakeRect = Rect.fromLTWH(w * 0.41, h * 0.38, w * 0.24, h * 0.18);
    final lakeRRect = RRect.fromRectAndRadius(lakeRect, const Radius.circular(28));
    canvas.drawRRect(lakeRRect, Paint()..color = lakeColor);
    canvas.drawRRect(
      lakeRRect,
      Paint()
        ..color = lakeBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    _drawLabel(
      canvas,
      '湖畔',
      lakeRect.center,
      dark ? const Color(0xFF9AC2D3) : const Color(0xFF4F7584),
      fontSize: 11.5,
      weight: FontWeight.w500,
    );

    void drawBuilding(
      Rect rect,
      String title, {
      required String categoryId,
    }) {
      final active = highlightedId == categoryId;
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(10));
      canvas.drawRRect(
        rrect,
        Paint()..color = active ? highlightFill : buildingFill,
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = active ? highlightStroke : buildingStroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = active ? 1.6 : 1.0,
      );
      _drawLabel(
        canvas,
        title,
        rect.center,
        active ? highlightStroke : labelColor,
        fontSize: 11.5,
        weight: active ? FontWeight.w700 : FontWeight.w600,
      );
    }

    // 1教 - 6教
    drawBuilding(
      Rect.fromLTWH(w * 0.13, h * 0.14, w * 0.15, h * 0.11),
      '1教',
      categoryId: 'teaching',
    );
    drawBuilding(
      Rect.fromLTWH(w * 0.36, h * 0.14, w * 0.15, h * 0.11),
      '2教',
      categoryId: 'teaching',
    );
    drawBuilding(
      Rect.fromLTWH(w * 0.54, h * 0.14, w * 0.15, h * 0.11),
      '3教',
      categoryId: 'teaching',
    );
    drawBuilding(
      Rect.fromLTWH(w * 0.76, h * 0.14, w * 0.13, h * 0.11),
      '4教',
      categoryId: 'teaching',
    );
    drawBuilding(
      Rect.fromLTWH(w * 0.76, h * 0.34, w * 0.13, h * 0.12),
      '5教',
      categoryId: 'teaching',
    );
    drawBuilding(
      Rect.fromLTWH(w * 0.76, h * 0.50, w * 0.13, h * 0.12),
      '6教',
      categoryId: 'teaching',
    );

    // 图书馆
    drawBuilding(
      Rect.fromLTWH(w * 0.13, h * 0.39, w * 0.15, h * 0.18),
      '图书馆',
      categoryId: 'library',
    );

    // 宿舍区
    drawBuilding(
      Rect.fromLTWH(w * 0.125, h * 0.70, w * 0.16, h * 0.15),
      '宿舍区',
      categoryId: 'dorm',
    );

    // 食堂
    drawBuilding(
      Rect.fromLTWH(w * 0.38, h * 0.70, w * 0.28, h * 0.15),
      '食堂',
      categoryId: 'canteen',
    );

    // 快递站
    drawBuilding(
      Rect.fromLTWH(w * 0.755, h * 0.70, w * 0.135, h * 0.15),
      '快递站',
      categoryId: 'express',
    );

    // North indicator
    _drawLabel(
      canvas,
      'N ↑',
      Offset(w * 0.87, h * 0.095),
      mutedLabelColor,
      fontSize: 10.5,
      weight: FontWeight.w600,
    );
  }

  void _drawLabel(
    Canvas canvas,
    String text,
    Offset center,
    Color color, {
    required double fontSize,
    required FontWeight weight,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: weight,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
    painter.dispose();
  }

  @override
  bool shouldRepaint(covariant _CampusSchematicMapPainter oldDelegate) =>
      oldDelegate.dark != dark ||
      oldDelegate.warm != warm ||
      oldDelegate.highlightedId != highlightedId ||
      oldDelegate.colors != colors;
}
