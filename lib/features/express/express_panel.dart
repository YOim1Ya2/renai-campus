part of 'express_dock.dart';

enum _Destination {
  pddCode('拼多多身份码', 0, 'pdd'),
  pddPickup('拼多多待取', 1, 'pdd'),
  taobaoCode('淘宝身份码', 0, 'taobao'),
  taobaoPickup('淘宝待取', 1, 'taobao'),
  all('全部快递', 1, null),
  settings('账号设置', 2, null);

  const _Destination(this.title, this.tab, this.platform);
  final String title;
  final int tab;
  final String? platform;
}

abstract final class _Glass {
  static const edge = 16.0;
  static const dockGap = 12.0;
  static const gripHeight = 48.0;
  static const duration = Duration(milliseconds: 240);
  static const curve = Curves.easeOutCubic;
  static const barrier = Color(0x29000000);
  static const ink = Color(0xFF181816);
  static const muted = Color(0xFF6E6C66);
  static const radius = BorderRadius.all(Radius.circular(28));
  static const cardRadius = BorderRadius.all(Radius.circular(20));
  static const gradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xA3FCFBF8), Color(0x8FF6F5F0)],
  );
  static const rim = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Colors.white, WarmPaper.border],
  );
  static final blur = ImageFilter.blur(sigmaX: 22, sigmaY: 22);
  static const card = Color(0x61FCFBF8);
  static const pressed = Color(0xBBFCFBF8);
  static const pressDuration = Duration(milliseconds: 100);
}

class _ExpressOverlay extends StatefulWidget {
  const _ExpressOverlay({
    required this.initialTop,
    required this.dockTop,
    required this.animation,
    required this.pending,
    required this.onSelect,
  });
  final double initialTop;
  final double? Function() dockTop;
  final Animation<double> animation;
  final ValueListenable<_Destination?> pending;
  final void Function(BuildContext, _Destination) onSelect;

  @override
  State<_ExpressOverlay> createState() => _ExpressOverlayState();
}

class _ExpressOverlayState extends State<_ExpressOverlay> {
  late double _top = widget.initialTop;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(_measure);
  }

  // Observe completed layouts without scheduling idle frames. The dock can
  // move independently of MediaQuery, for instance during a split-screen resize.
  void _measure(Duration _) {
    if (!mounted) return;
    final route = ModalRoute.of(context)!;
    if (!route.isActive || widget.animation.status == AnimationStatus.reverse) {
      return;
    }
    final top = widget.dockTop();
    // In a collapsed split window even the fixed close control may not fit.
    if (top == null || !_fitsGrip(top)) {
      route.navigator!.removeRoute(route);
      return;
    }
    if (top != _top) setState(() => _top = top);
    WidgetsBinding.instance.addPostFrameCallback(_measure);
  }

  bool _fitsGrip(double top) =>
      top - _Glass.dockGap - MediaQuery.paddingOf(context).top - _Glass.edge >=
      _Glass.gripHeight;

  void _close() {
    if (ModalRoute.isCurrentOf(context) == true) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final progress = widget.animation.drive(CurveTween(curve: _Glass.curve));
    return ScaffoldMessenger(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: false,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final panel = _PanelSurface(
              onClose: _close,
              pending: widget.pending,
              onSelect: (item) => widget.onSelect(context, item),
            );
            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    excludeFromSemantics: true,
                    behavior: HitTestBehavior.opaque,
                    onTap: _close,
                  ),
                ),
                if (_fitsGrip(_top))
                  Positioned(
                    left: safe.left + _Glass.edge,
                    right: safe.right + _Glass.edge,
                    top: safe.top + _Glass.edge,
                    bottom: constraints.maxHeight - _top + _Glass.dockGap,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: reduced
                          ? panel
                          : FadeTransition(
                              opacity: progress,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.06),
                                  end: Offset.zero,
                                ).animate(progress),
                                child: ScaleTransition(
                                  scale: Tween<double>(
                                    begin: 0.95,
                                    end: 1,
                                  ).animate(progress),
                                  child: panel,
                                ),
                              ),
                            ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PanelSurface extends StatelessWidget {
  const _PanelSurface({
    required this.onClose,
    required this.pending,
    required this.onSelect,
  });
  final VoidCallback onClose;
  final ValueListenable<_Destination?> pending;
  final ValueChanged<_Destination> onSelect;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    scopesRoute: true,
    explicitChildNodes: true,
    namesRoute: true,
    label: '取件工具',
    child: DecoratedBox(
      key: const ValueKey('express-panel'),
      decoration: const BoxDecoration(
        borderRadius: _Glass.radius,
        boxShadow: [
          BoxShadow(
            color: Color(0x24181816),
            blurRadius: 26,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: _Glass.radius,
        child: BackdropFilter(
          filter: _Glass.blur,
          child: CustomPaint(
            foregroundPainter: const _Rim(),
            child: DecoratedBox(
              decoration: const BoxDecoration(gradient: _Glass.gradient),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _VerticalGesture(
                    opening: false,
                    onTrigger: onClose,
                    child: SizedBox(
                      key: const ValueKey('express-drag'),
                      width: double.infinity,
                      height: _Glass.gripHeight,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          const _Grip(width: 36),
                          Positioned(
                            right: 6,
                            child: IconButton(
                              autofocus: true,
                              tooltip: '关闭取件工具',
                              color: _Glass.muted,
                              onPressed: onClose,
                              icon: const Icon(Icons.close_rounded, size: 20),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: ValueListenableBuilder<_Destination?>(
                        valueListenable: pending,
                        builder: (context, waiting, _) =>
                            _Actions(waiting: waiting, onSelect: onSelect),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Rim extends CustomPainter {
  const _Rim();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRRect(
      _Glass.radius.toRRect(bounds).deflate(0.5),
      Paint()
        ..shader = _Glass.rim.createShader(bounds)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_Rim oldDelegate) => false;
}

class _Actions extends StatelessWidget {
  const _Actions({required this.waiting, required this.onSelect});
  final _Destination? waiting;
  final ValueChanged<_Destination> onSelect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final scaled = MediaQuery.textScalerOf(context).scale(16);
      final single =
          bounds.maxWidth < 256 || bounds.maxWidth < 2 * (28 + 5 * scaled) + 12;

      Widget pair(_Destination left, _Destination right) {
        Widget button(_Destination item) => _Shortcut(
          item: item,
          loading: waiting == item,
          onTap: waiting == null ? () => onSelect(item) : null,
        );
        if (single) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [button(left), const SizedBox(height: 12), button(right)],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: button(left)),
              const SizedBox(width: 12),
              Expanded(child: button(right)),
            ],
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          pair(_Destination.pddCode, _Destination.pddPickup),
          const SizedBox(height: 12),
          pair(_Destination.taobaoCode, _Destination.taobaoPickup),
          const SizedBox(height: 10),
          pair(_Destination.all, _Destination.settings),
        ],
      );
    },
  );
}

class _Shortcut extends StatefulWidget {
  const _Shortcut({
    required this.item,
    required this.loading,
    required this.onTap,
  });
  final _Destination item;
  final bool loading;
  final VoidCallback? onTap;

  @override
  State<_Shortcut> createState() => _ShortcutState();
}

class _ShortcutState extends State<_Shortcut> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final card = item.platform != null;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final pressed = _pressed && widget.onTap != null;
    final pdd = item.platform == 'pdd';
    final label = Text(
      item.title,
      textAlign: card ? TextAlign.start : TextAlign.center,
      style: TextStyle(
        color: _Glass.ink,
        fontSize: card ? 16 : 15,
        height: 1.25,
        fontWeight: card ? FontWeight.w700 : FontWeight.w600,
      ),
    );
    final spinner = Semantics(
      label: '正在打开${item.title}',
      liveRegion: true,
      child: const SizedBox.square(
        dimension: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: _Glass.ink),
      ),
    );
    final button = Material(
      color: pressed
          ? _Glass.pressed
          : card
          ? _Glass.card
          : Colors.transparent,
      animationDuration: Duration.zero,
      shape: RoundedRectangleBorder(
        borderRadius: _Glass.cardRadius,
        side: card
            ? const BorderSide(color: Color(0xCFFFFFFF))
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('express-${item.name}'),
        onTap: widget.onTap,
        onHighlightChanged: (value) => setState(() => _pressed = value),
        splashFactory: NoSplash.splashFactory,
        child: card
            ? Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: pdd
                            ? const Color(0xFFF5E3E0)
                            : const Color(0xFFF8EBD5),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: widget.loading
                          ? spinner
                          : Icon(
                              item.tab == 0
                                  ? Icons.qr_code_2_rounded
                                  : Icons.inventory_2_outlined,
                              color: pdd
                                  ? const Color(0xFF983E39)
                                  : const Color(0xFF8F531D),
                              size: 20,
                            ),
                    ),
                    const SizedBox(height: 12),
                    label,
                    const SizedBox(height: 4),
                    Text(
                      item.tab == 0 ? '取件时出示' : '查看待取件',
                      style: const TextStyle(
                        color: _Glass.muted,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              )
            : ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(child: widget.loading ? spinner : label),
              ),
      ),
    );
    return reduced || !card
        ? button
        : AnimatedScale(
            scale: pressed ? 0.97 : 1,
            duration: _Glass.pressDuration,
            curve: _Glass.curve,
            child: button,
          );
  }
}
