import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/platform/express_module_bridge.dart';
import '../../core/ui/dot_matrix_loader.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/reduced_glass.dart';
import '../../core/ui/warm_glass_sheet.dart';
import '../../core/ui/warm_morph_card_dialog.dart';
import '../../theme/palette.dart';

export '../../core/ui/warm_morph_card_dialog.dart' show WarmMorphSource;

part 'express_panel.dart';

typedef ExpressOpenCallback = Future<void> Function(WarmMorphSource? source);

/// Isolated source-card anchor and morph visibility handle for an express
/// entry tile/row (e.g. Today's `today-express` or Campus's `campus-express`).
class ExpressTrigger {
  const ExpressTrigger({
    required this.sourceKey,
    required this.iconKey,
    required this.titleKey,
    required this.isMorphing,
    required this.launch,
  });

  final GlobalKey sourceKey;
  final GlobalKey iconKey;
  final GlobalKey titleKey;
  final bool isMorphing;

  final void Function({
    double sourceTitleFontSize,
    double sourceRadius,
    Color? sourceSurfaceColor,
    BorderSide? sourceBorderSide,
    BoxShadow? sourceShadow,
  })
  launch;
}

/// Manages per-entry [WarmMorphSource] capture and hidden-state lifecycle with
/// triple protection (token set + `whenComplete` cleanup + `resumed` fallback)
/// so cross-Activity native transitions can never leave a source tile stuck
/// invisible.
class ExpressAction extends StatefulWidget {
  const ExpressAction({super.key, this.onOpen, required this.builder});

  final ExpressOpenCallback? onOpen;
  final Widget Function(ExpressTrigger trigger) builder;

  @override
  State<ExpressAction> createState() => _ExpressActionState();
}

class _ExpressActionState extends State<ExpressAction>
    with WidgetsBindingObserver {
  final GlobalKey _sourceKey = GlobalKey();
  final GlobalKey _iconKey = GlobalKey();
  final GlobalKey _titleKey = GlobalKey();
  final Set<Object> _activeTokens = <Object>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _activeTokens.clear();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _activeTokens.isNotEmpty &&
        !ExpressDockState.hasActivePanel &&
        mounted) {
      setState(() => _activeTokens.clear());
    }
  }

  void _releaseToken(Object token) {
    if (!mounted) {
      _activeTokens.remove(token);
      return;
    }
    if (_activeTokens.remove(token)) {
      setState(() {});
    }
  }

  void _launch({
    double sourceTitleFontSize = 15.0,
    double sourceRadius = 22.0,
    Color? sourceSurfaceColor,
    BorderSide? sourceBorderSide,
    BoxShadow? sourceShadow,
  }) {
    final token = Object();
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
            onMorphingChanged: (active) {
              if (!mounted) {
                if (!active) _activeTokens.remove(token);
                return;
              }
              if (active) {
                if (_activeTokens.add(token)) setState(() {});
              } else {
                _releaseToken(token);
              }
            },
          );

    final openCallback = widget.onOpen;
    final Future<void>? future = openCallback != null
        ? openCallback(origin)
        : context.findAncestorStateOfType<ExpressDockState>()?.open(
            source: origin,
          );

    if (future != null) {
      unawaited(future.whenComplete(() => _releaseToken(token)));
    } else {
      _releaseToken(token);
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    ExpressTrigger(
      sourceKey: _sourceKey,
      iconKey: _iconKey,
      titleKey: _titleKey,
      isMorphing: _activeTokens.isNotEmpty,
      launch: _launch,
    ),
  );
}

/// The host outlives the popup, including while a native launch is pending.
class ExpressDock extends StatefulWidget {
  const ExpressDock({
    super.key,
    required this.dock,
    this.bridge = const MethodChannelExpressModuleBridge(),
  });

  final Widget dock;
  final ExpressModuleBridge bridge;

  @override
  State<ExpressDock> createState() => ExpressDockState();
}

class ExpressDockState extends State<ExpressDock> {
  static int _activePanelCount = 0;

  /// True while any [ExpressDock] has an active floating card route mounted.
  static bool get hasActivePanel => _activePanelCount > 0;

  final _pending = ValueNotifier<_Destination?>(null);
  final _error = ValueNotifier<String?>(null);
  PopupRoute<void>? _panel;
  VoidCallback? _untrackCurrent;

  Future<void> open({WarmMorphSource? source}) async {
    if (_panel != null || ModalRoute.isCurrentOf(context) == false) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    _error.value = null;

    late final PopupRoute<void> route;
    route = createWarmMorphCardRoute<void>(
      context: context,
      barrierLabel: '关闭取件工具',
      semanticLabel: '取件工具',
      source: source,
      initialPlacement: WarmMorphPlacement.centered,
      sharedHeader: WarmMorphSharedHeader(
        iconBuilder: _expressBadge,
        title: '快递取件',
        titleStyle: _expressHeaderTitleStyle(context),
        sourceIconDimensions: const Size(22, 22),
        targetIconDimensions: const Size(24, 24),
        defaultSourceTitleFontSize: 15.0,
      ),
      estimatedHeight: 348.0,
      containerKey: const ValueKey('express-panel'),
      overlayBuilder: (ctx, cardRect) =>
          _ExpressErrorOverlay(error: _error, cardRect: cardRect),
      builder: (_) => _ExpressFloatingCard(
        pending: _pending,
        onSelect: (item) => _launch(route, item, source),
      ),
    );

    var tracked = true;
    _activePanelCount++;
    void untrack() {
      if (!tracked) return;
      tracked = false;
      _activePanelCount = (_activePanelCount - 1).clamp(0, 999);
    }

    _panel = route;
    _untrackCurrent = untrack;
    navigator.push(route);
    PaperHaptics.tap();
    try {
      // Keep the trigger locked until the route leaves the overlay.
      await route.completed;
    } finally {
      untrack();
      if (_untrackCurrent == untrack) _untrackCurrent = null;
      if (mounted && _panel == route) {
        _panel = null;
        _error.value = null;
      }
    }
  }

  Future<void> _launch(
    PopupRoute<void> route,
    _Destination item,
    WarmMorphSource? source,
  ) async {
    if (!mounted || _pending.value != null || !route.isCurrent) return;
    _pending.value = item;
    _error.value = null;
    var launched = false;
    try {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      launched = await widget.bridge.openExpress(
        tab: item.tab,
        platform: item.platform,
        isDark: isDark,
      );
    } catch (_) {
      // A bridge failure must not trap the other shortcuts behind the lock.
      launched = false;
    } finally {
      if (mounted) _pending.value = null;
    }
    if (!mounted || _panel != route || !route.isCurrent) {
      return;
    }
    if (launched) {
      // Immediately release source visibility and detach the route without
      // running the 270ms reverse transition so MainActivity.onPause never
      // suspends a half-closed card or leaves the source tile at opacity 0.
      _untrackCurrent?.call();
      _untrackCurrent = null;
      source?.onMorphingChanged?.call(false);
      route.navigator?.removeRoute(route);
    } else {
      _error.value = '快递模块暂不可用';
    }
  }

  @override
  void dispose() {
    final route = _panel;
    _panel = null;
    _untrackCurrent?.call();
    _untrackCurrent = null;
    if (route != null && route.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive && (route.navigator?.mounted ?? false)) {
          route.navigator!.removeRoute(route);
        }
      });
    }
    _pending.dispose();
    _error.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: widget.dock);
}
