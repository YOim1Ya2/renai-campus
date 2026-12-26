import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart'
    show DeviceGestureSettings, DragStartBehavior;
import 'package:flutter/material.dart';

import '../../core/platform/express_module_bridge.dart';
import '../../core/ui/dot_matrix_loader.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/warm_glass_sheet.dart';
import '../../theme/palette.dart';

part 'express_panel.dart';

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
  final _pending = ValueNotifier<_Destination?>(null);
  RawDialogRoute<void>? _panel;

  Future<void> open() async {
    if (_panel != null || ModalRoute.isCurrentOf(context) == false) return;
    final navigator = Navigator.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final sheetKey = GlobalKey();
    late final RawDialogRoute<void> route;
    route = _ExpressDialogRoute<void>(
      requestFocus: true,
      barrierLabel: '关闭取件工具',
      barrierColor: Colors.transparent,
      transitionDuration: reduced
          ? Duration.zero
          : WarmGlassTokens.enterDuration,
      reverseDuration: reduced ? Duration.zero : WarmGlassTokens.exitDuration,
      transitionBuilder: (_, _, _, child) => child,
      pageBuilder: (_, animation, _) => _ExpressOverlay(
        animation: animation,
        sheetKey: sheetKey,
        pending: _pending,
        onSelect: (context, item) => _launch(context, route, sheetKey, item),
      ),
    );
    _panel = route;
    navigator.push(route);
    PaperHaptics.tap();
    // Keep the trigger locked until the reverse transition leaves the overlay.
    await route.completed;
    if (!mounted || _panel != route) return;
    _panel = null;
  }

  Future<void> _launch(
    BuildContext panelContext,
    RawDialogRoute<void> route,
    GlobalKey sheetKey,
    _Destination item,
  ) async {
    if (!mounted || _pending.value != null || !route.isCurrent) return;
    _pending.value = item;
    var launched = false;
    try {
      launched = await widget.bridge.openExpress(
        tab: item.tab,
        platform: item.platform,
      );
    } catch (_) {
      // A bridge failure must not trap the other shortcuts behind the lock.
      launched = false;
    } finally {
      if (mounted) _pending.value = null;
    }
    if (!mounted ||
        _panel != route ||
        !route.isCurrent ||
        !panelContext.mounted) {
      return;
    }
    if (launched) {
      route.navigator!.pop();
    } else {
      final screenHeight = MediaQuery.sizeOf(panelContext).height;
      final safeTop = MediaQuery.paddingOf(panelContext).top;
      final sheetBox = sheetKey.currentContext?.findRenderObject();
      var bottomMargin = 16.0;
      if (sheetBox is RenderBox && sheetBox.hasSize) {
        final sheetTop = sheetBox.localToGlobal(Offset.zero).dy;
        final maxBottom = (screenHeight - safeTop - 72.0).clamp(
          16.0,
          screenHeight,
        );
        bottomMargin = (screenHeight - sheetTop + 12.0).clamp(16.0, maxBottom);
      }
      ScaffoldMessenger.of(panelContext)
        ..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('快递模块暂不可用'),
            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.fromLTRB(16, 0, 16, bottomMargin),
          ),
        );
    }
  }

  @override
  void dispose() {
    final route = _panel;
    _panel = null;
    if (route != null && route.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive && (route.navigator?.mounted ?? false)) {
          route.navigator!.removeRoute(route);
        }
      });
    }
    _pending.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: widget.dock);
}

class _ExpressDialogRoute<T> extends RawDialogRoute<T> {
  _ExpressDialogRoute({
    required super.pageBuilder,
    required this.reverseDuration,
    super.barrierColor,
    super.barrierLabel,
    super.transitionDuration,
    super.transitionBuilder,
    super.requestFocus,
  });

  final Duration reverseDuration;

  @override
  Duration get reverseTransitionDuration => reverseDuration;
}

class _VerticalGesture extends StatefulWidget {
  const _VerticalGesture({
    required this.onTrigger,
    required this.onOffset,
    required this.onRelease,
    required this.child,
  });
  final VoidCallback onTrigger;
  final ValueChanged<double> onOffset;
  final VoidCallback onRelease;
  final Widget child;

  @override
  State<_VerticalGesture> createState() => _VerticalGestureState();
}

class _VerticalGestureState extends State<_VerticalGesture> {
  double _distance = 0;
  bool _crossedDismiss = false;

  void _update(double delta) {
    _distance += delta;
    if (_distance >= 48) {
      if (!_crossedDismiss) {
        _crossedDismiss = true;
        PaperHaptics.tick();
      }
      widget.onOffset(_distance);
    } else {
      final offset = _distance < 0
          ? (_distance * 0.16).clamp(-14.0, 0.0)
          : _distance;
      widget.onOffset(offset);
    }
  }

  void _reset() {
    _distance = 0;
    _crossedDismiss = false;
    widget.onRelease();
  }

  @override
  Widget build(BuildContext context) => MediaQuery(
    // Keep a short, deliberate swipe from being accepted as a tap. Only
    // change the gesture slop inside the grips, never in the dock or list.
    data: MediaQuery.of(context)
        .copyWith(gestureSettings: const DeviceGestureSettings(touchSlop: 8)),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      dragStartBehavior: DragStartBehavior.down,
      onVerticalDragStart: (_) {
        _distance = 0;
        _crossedDismiss = false;
      },
      onVerticalDragUpdate: (event) => _update(event.delta.dy),
      onVerticalDragEnd: (event) {
        final velocity = event.primaryVelocity ?? 0;
        if (_distance >= 48 || velocity >= 600) {
          _distance = 0;
          _crossedDismiss = false;
          widget.onTrigger();
        } else {
          _reset();
        }
      },
      onVerticalDragCancel: _reset,
      child: widget.child,
    ),
  );
}
