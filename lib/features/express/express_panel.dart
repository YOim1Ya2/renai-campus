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
  static const enterDuration = Duration(milliseconds: 240);
  static const exitDuration = Duration(milliseconds: 165);
  static const enterCurve = Cubic(0.16, 1.0, 0.3, 1.0);
  static const exitCurve = Curves.easeInCubic;
  static const curve = PaperPressable.curve;
  static const barrier = Color(0x29000000);
  static const radius = BorderRadius.all(Radius.circular(28));
  static const cardRadius = BorderRadius.all(Radius.circular(20));
  static const pillRadius = BorderRadius.all(Radius.circular(14));
  static const lightGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xCCFCFBF8), Color(0xB8F6F3EC)],
  );
  static const darkGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xD6232321), Color(0xC41A1A18)],
  );
  static const lightRim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xEEFFFFFF), Color(0xCCDDD9CE)],
  );
  static const darkRim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x38FFFFFF), Color(0x18FFFFFF)],
  );
  static final blur = ImageFilter.blur(sigmaX: 22, sigmaY: 22);
  static const lightCard = Color(0x99FCFBF8);
  static const lightPressed = Color(0xDEFCFBF8);
  static const darkCard = Color(0x1EFFFFFF);
  static const darkPressed = Color(0x33FFFFFF);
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
  late CurvedAnimation _progress = _createProgress();

  CurvedAnimation _createProgress() => CurvedAnimation(
    parent: widget.animation,
    curve: _Glass.enterCurve,
    reverseCurve: _Glass.exitCurve,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(_measure);
  }

  @override
  void didUpdateWidget(_ExpressOverlay oldWidget) {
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
                          : AnimatedBuilder(
                              animation: _progress,
                              child: panel,
                              builder: (context, child) {
                                final t = _progress.value;
                                return Opacity(
                                  opacity: t.clamp(0.0, 1.0),
                                  child: Transform.translate(
                                    offset: Offset(0, 18.0 * (1.0 - t)),
                                    child: Transform.scale(
                                      scale: 0.96 + 0.04 * t,
                                      child: child,
                                    ),
                                  ),
                                );
                              },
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

class _PanelSurface extends StatefulWidget {
  const _PanelSurface({
    required this.onClose,
    required this.pending,
    required this.onSelect,
  });
  final VoidCallback onClose;
  final ValueListenable<_Destination?> pending;
  final ValueChanged<_Destination> onSelect;

  @override
  State<_PanelSurface> createState() => _PanelSurfaceState();
}

class _PanelSurfaceState extends State<_PanelSurface>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rebound = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );

  @override
  void dispose() {
    _rebound.dispose();
    super.dispose();
  }

  void _setOffset(double offset) {
    _rebound.stop();
    _rebound.value = offset;
  }

  void _release() {
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context) || _rebound.value == 0) {
      _rebound.value = 0;
      return;
    }
    _rebound.animateTo(
      0,
      duration: const Duration(milliseconds: 220),
      curve: _Glass.curve,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = Semantics(
      container: true,
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: '取件工具',
      child: DecoratedBox(
        key: const ValueKey('express-panel'),
        decoration: BoxDecoration(
          borderRadius: _Glass.radius,
          boxShadow: [
            BoxShadow(
              color: dark ? const Color(0x4D000000) : const Color(0x1F181816),
              blurRadius: 26,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: _Glass.radius,
          child: BackdropFilter(
            filter: _Glass.blur,
            child: CustomPaint(
              foregroundPainter: _Rim(dark: dark),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: dark ? _Glass.darkGradient : _Glass.lightGradient,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _VerticalGesture(
                      onTrigger: widget.onClose,
                      onOffset: _setOffset,
                      onRelease: _release,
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
                                color: dark
                                    ? const Color(0xFFCCCCCC)
                                    : WarmPaper.inkMuted,
                                onPressed: widget.onClose,
                                icon: const Icon(Icons.close_rounded, size: 20),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: ValueListenableBuilder<_Destination?>(
                          valueListenable: widget.pending,
                          builder: (context, waiting, _) => _Actions(
                            waiting: waiting,
                            onSelect: widget.onSelect,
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
      ),
    );
    return AnimatedBuilder(
      animation: _rebound,
      child: surface,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, _rebound.value),
        child: child,
      ),
    );
  }
}

class _Rim extends CustomPainter {
  const _Rim({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRRect(
      _Glass.radius.toRRect(bounds).deflate(0.5),
      Paint()
        ..shader = (dark ? _Glass.darkRim : _Glass.lightRim)
            .createShader(bounds)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_Rim oldDelegate) => oldDelegate.dark != dark;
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

      Widget pair(_Destination left, _Destination right, {double gap = 12}) {
        Widget button(_Destination item) => _Shortcut(
          item: item,
          loading: waiting == item,
          onTap: waiting == null ? () => onSelect(item) : null,
        );
        if (single) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              button(left),
              SizedBox(height: gap),
              button(right),
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: button(left)),
              SizedBox(width: gap),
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
          const SizedBox(height: 12),
          pair(_Destination.all, _Destination.settings, gap: 10),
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final item = widget.item;
    final card = item.platform != null;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final pressed = _pressed && widget.onTap != null;
    final pdd = item.platform == 'pdd';
    final ink = dark ? const Color(0xFFF5F5F5) : WarmPaper.ink;
    final muted = dark ? const Color(0xFFCCCCCC) : WarmPaper.inkMuted;
    final badgeBg = pdd
        ? (dark ? const Color(0xFF3D2422) : const Color(0xFFF5E3E0))
        : (dark ? const Color(0xFF3B2D19) : const Color(0xFFF8EBD5));
    final badgeFg = pdd
        ? (dark ? const Color(0xFFF4A9A3) : const Color(0xFF983E39))
        : (dark ? const Color(0xFFF5C78E) : const Color(0xFF8F531D));

    final label = Text(
      item.title,
      textAlign: card ? TextAlign.start : TextAlign.center,
      style: TextStyle(
        color: ink,
        fontSize: card ? 15.5 : 14,
        height: 1.25,
        fontWeight: card ? FontWeight.w700 : FontWeight.w600,
      ),
    );
    final spinner = Semantics(
      label: '正在打开${item.title}',
      liveRegion: true,
      child: DotMatrixLoader(size: 16, color: ink),
    );

    final bgColor = card
        ? (dark
              ? (pressed ? _Glass.darkPressed : _Glass.darkCard)
              : (pressed ? _Glass.lightPressed : _Glass.lightCard))
        : (dark
              ? (pressed ? const Color(0x38FFFFFF) : const Color(0x24FFFFFF))
              : (pressed
                    ? WarmPaper.groove
                    : WarmPaper.groove.withValues(alpha: 0.78)));
    final side = card
        ? BorderSide(
            color: dark ? const Color(0x24FFFFFF) : const Color(0xB8FFFFFF),
            width: 0.85,
          )
        : BorderSide(
            color: dark ? const Color(0x1FFFFFFF) : WarmPaper.hairline,
            width: 0.6,
          );

    final VoidCallback? onTap = widget.onTap == null
        ? null
        : () {
            PaperHaptics.tap();
            widget.onTap!();
          };
    final button = Material(
      color: bgColor,
      animationDuration: Duration.zero,
      shape: RoundedRectangleBorder(
        borderRadius: card ? _Glass.cardRadius : _Glass.pillRadius,
        side: side,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('express-${item.name}'),
        onTap: onTap,
        onHighlightChanged: (value) => setState(() => _pressed = value),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: card
            ? Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: badgeFg.withValues(alpha: 0.14),
                              width: 0.6,
                            ),
                          ),
                          child: widget.loading
                              ? spinner
                              : Icon(
                                  item.tab == 0
                                      ? Icons.qr_code_2_rounded
                                      : Icons.inventory_2_outlined,
                                  color: badgeFg,
                                  size: 20,
                                ),
                        ),
                        const Spacer(),
                        Icon(
                          Icons.north_east_rounded,
                          size: 14,
                          color: muted.withValues(alpha: 0.65),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    label,
                  ],
                ),
              )
            : ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Center(child: widget.loading ? spinner : label),
                ),
              ),
      ),
    );
    if (!card) {
      return PaperPressable(
        key: ValueKey('express-${item.name}'),
        weight: PressWeight.light,
        borderRadius: _Glass.pillRadius,
        haptic: false,
        onTap: onTap,
        child: Material(
          color: bgColor,
          animationDuration: Duration.zero,
          shape: RoundedRectangleBorder(
            borderRadius: _Glass.pillRadius,
            side: side,
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Center(child: widget.loading ? spinner : label),
            ),
          ),
        ),
      );
    }
    return reduced
        ? button
        : AnimatedScale(
            scale: pressed ? 0.97 : 1,
            duration: _Glass.pressDuration,
            curve: _Glass.curve,
            child: button,
          );
  }
}
