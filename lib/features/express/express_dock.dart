import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart'
    show DeviceGestureSettings, DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/platform/express_module_bridge.dart';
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
  State<ExpressDock> createState() => _ExpressDockState();
}

class _ExpressDockState extends State<ExpressDock> {
  final _dock = GlobalKey();
  final _handle = FocusNode(debugLabel: 'express handle');
  final _pending = ValueNotifier<_Destination?>(null);
  RawDialogRoute<void>? _panel;

  double? _dockTop(NavigatorState navigator) {
    final dock = _dock.currentContext?.findRenderObject();
    final overlay = navigator.overlay?.context.findRenderObject();
    if (dock is! RenderBox ||
        !dock.attached ||
        !dock.hasSize ||
        dock.size.isEmpty ||
        overlay is! RenderBox ||
        !overlay.attached) {
      return null;
    }
    final top = dock.localToGlobal(Offset.zero, ancestor: overlay).dy;
    return top.isFinite ? top : null;
  }

  Future<void> _open() async {
    if (_panel != null || ModalRoute.isCurrentOf(context) == false) return;
    final navigator = Navigator.of(context);
    final top = _dockTop(navigator);
    if (top == null) return;
    final reduced = MediaQuery.disableAnimationsOf(context);
    late final RawDialogRoute<void> route;
    route = RawDialogRoute<void>(
      requestFocus: true,
      barrierLabel: '关闭取件工具',
      barrierColor: _Glass.barrier,
      transitionDuration: reduced ? Duration.zero : _Glass.duration,
      transitionBuilder: (_, _, _, child) => child,
      pageBuilder: (_, animation, _) => _ExpressOverlay(
        initialTop: top,
        dockTop: () => mounted ? _dockTop(navigator) : null,
        animation: animation,
        pending: _pending,
        onSelect: (context, item) => _launch(context, route, item),
      ),
    );
    setState(() => _panel = route);
    navigator.push(route);
    unawaited(HapticFeedback.lightImpact());
    // Keep the trigger locked until the reverse transition leaves the overlay.
    await route.completed;
    if (!mounted || _panel != route) return;
    setState(() => _panel = null);
    if (ModalRoute.isCurrentOf(context) == true) _handle.requestFocus();
  }

  Future<void> _launch(
    BuildContext panelContext,
    RawDialogRoute<void> route,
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
      ScaffoldMessenger.of(panelContext)
        ..removeCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('快递模块暂不可用')));
    }
  }

  @override
  void dispose() {
    _pending.dispose();
    _handle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: widget.dock,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 56,
          height: 48,
          child: _panel != null
              ? null
              : Semantics(
                  label: '打开取件工具',
                  hint: '轻点或上滑查看取件码',
                  button: true,
                  child: _VerticalGesture(
                    opening: true,
                    onTrigger: _open,
                    child: InkWell(
                      key: const ValueKey('express-handle'),
                      focusNode: _handle,
                      borderRadius: BorderRadius.circular(24),
                      onTap: _open,
                      child: Center(
                        child: Container(
                          width: 44,
                          height: 18,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xCCFCFBF8),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: WarmPaper.border),
                          ),
                          child: const _Grip(width: 26),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        SizedBox(key: _dock, child: widget.dock),
      ],
    );
  }
}

class _VerticalGesture extends StatefulWidget {
  const _VerticalGesture({
    required this.opening,
    required this.onTrigger,
    required this.child,
  });
  final bool opening;
  final VoidCallback onTrigger;
  final Widget child;

  @override
  State<_VerticalGesture> createState() => _VerticalGestureState();
}

class _VerticalGestureState extends State<_VerticalGesture> {
  double _distance = 0;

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
      onVerticalDragStart: (_) => _distance = 0,
      onVerticalDragUpdate: (event) => _distance += event.delta.dy,
      onVerticalDragEnd: (event) {
        final velocity = event.primaryVelocity ?? 0;
        if (widget.opening
            ? _distance <= -24 || velocity <= -500
            : _distance >= 48 || velocity >= 600) {
          widget.onTrigger();
        }
      },
      child: widget.child,
    ),
  );
}

class _Grip extends StatelessWidget {
  const _Grip({required this.width});
  final double width;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: 4,
    decoration: BoxDecoration(
      color: const Color(0x996E6C66),
      borderRadius: BorderRadius.circular(4),
    ),
  );
}
