import 'package:flutter/material.dart';

import '../../core/platform/assist_bridge.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/warm_morph_card_dialog.dart';
import '../water/water_code_page.dart';

class WaterCodeTrigger {
  const WaterCodeTrigger({
    required this.sourceKey,
    required this.iconKey,
    required this.titleKey,
    required this.isMorphing,
    required this.launch,
  });

  /// Attach to the outer visual bounds of the card/tile that triggers the
  /// water-code dialog so its screen rect can be captured on tap.
  final GlobalKey sourceKey;

  /// Attach to the `38x38` water-drop badge inside the source tile so the
  /// shared GPU icon hero launches from the exact badge rect.
  final GlobalKey iconKey;

  /// Attach to the `'用水码'` title text inside the source tile so the shared
  /// GPU title hero launches from the exact text rect.
  final GlobalKey titleKey;

  /// True while the Container Transform modal route is open or animating out.
  final bool isMorphing;

  /// Launches the water-code flow with source card surface tokens and source
  /// title font size for the shared header Container Transform.
  final void Function({
    double sourceTitleFontSize,
    double sourceRadius,
    Color? sourceSurfaceColor,
    BorderSide? sourceBorderSide,
    BoxShadow? sourceShadow,
  }) launch;
}

class WaterCodeAction extends StatefulWidget {
  const WaterCodeAction({
    super.key,
    this.bridge = const AssistBridge(),
    required this.builder,
  });

  final AssistBridge bridge;
  final Widget Function(WaterCodeTrigger) builder;

  @override
  State<WaterCodeAction> createState() => _WaterCodeActionState();
}

class _WaterCodeActionState extends State<WaterCodeAction> {
  final GlobalKey _sourceKey = GlobalKey();
  final GlobalKey _iconKey = GlobalKey();
  final GlobalKey _titleKey = GlobalKey();
  int _activeMorphs = 0;
  bool _busy = false;

  void _handleMorphingChanged(bool active) {
    if (!mounted) return;
    setState(() {
      _activeMorphs = active
          ? _activeMorphs + 1
          : (_activeMorphs - 1).clamp(0, 999);
    });
  }

  Future<void> _launch({
    double sourceTitleFontSize = 15.0,
    double sourceRadius = 22.0,
    Color? sourceSurfaceColor,
    BorderSide? sourceBorderSide,
    BoxShadow? sourceShadow,
  }) async {
    if (_busy) return;
    _busy = true;
    final sourceRect = WarmMorphSource.rectForKey(_sourceKey);
    final sourceIconRect = WarmMorphSource.rectForKey(_iconKey);
    final sourceTitleRect = WarmMorphSource.rectForKey(_titleKey);
    final origin = sourceRect == null
        ? null
        : WarmMorphSource(
            sourceRect: sourceRect,
            sourceIconRect: sourceIconRect,
            sourceTitleRect: sourceTitleRect,
            sourceTitleFontSize: sourceTitleFontSize,
            sourceRadius: sourceRadius,
            sourceSurfaceColor: sourceSurfaceColor,
            sourceBorderSide: sourceBorderSide,
            sourceShadow: sourceShadow,
            onMorphingChanged: _handleMorphingChanged,
          );
    try {
      final opened = await openWaterCode(context, origin: origin);
      if (!opened && mounted) {
        showMessage(context, '当前版本暂不支持');
      }
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    WaterCodeTrigger(
      sourceKey: _sourceKey,
      iconKey: _iconKey,
      titleKey: _titleKey,
      isMorphing: _activeMorphs > 0,
      launch: _launch,
    ),
  );
}
