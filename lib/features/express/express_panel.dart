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
  static const gripHeight = 48.0;
  static const curve = PaperPressable.curve;
  static const cardRadius = BorderRadius.all(Radius.circular(20));
  static const pillRadius = BorderRadius.all(Radius.circular(14));
  static const lightCard = Color(0x99FCFBF8);
  static const lightPressed = Color(0xDEFCFBF8);
  static const darkCard = Color(0x1EFFFFFF);
  static const darkPressed = Color(0x33FFFFFF);
  static const pressDuration = Duration(milliseconds: 100);
}

class _ExpressOverlay extends StatefulWidget {
  const _ExpressOverlay({
    required this.animation,
    required this.sheetKey,
    required this.pending,
    required this.onSelect,
  });
  final Animation<double> animation;
  final GlobalKey sheetKey;
  final ValueListenable<_Destination?> pending;
  final void Function(BuildContext, _Destination) onSelect;

  @override
  State<_ExpressOverlay> createState() => _ExpressOverlayState();
}

class _ExpressOverlayState extends State<_ExpressOverlay> {
  late CurvedAnimation _progress = _createProgress();

  CurvedAnimation _createProgress() => CurvedAnimation(
    parent: widget.animation,
    curve: WarmGlassTokens.enterCurve,
    reverseCurve: WarmGlassTokens.exitCurve,
  );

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
        body: Builder(
          builder: (panelContext) {
            final panel = _PanelSurface(
              key: widget.sheetKey,
              onClose: _close,
              pending: widget.pending,
              onSelect: (item) => widget.onSelect(panelContext, item),
            );
            return Stack(
              children: [
                Positioned.fill(
                  child: reduced
                      ? WarmGlassBackdrop(progress: 1.0, onTap: _close)
                      : AnimatedBuilder(
                          animation: _progress,
                          builder: (_, _) => WarmGlassBackdrop(
                            progress: _progress.value,
                            onTap: _close,
                          ),
                        ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  top: safe.top,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: reduced
                        ? panel
                        : AnimatedBuilder(
                            animation: _progress,
                            child: panel,
                            builder: (_, child) => FractionalTranslation(
                              translation: Offset(
                                0,
                                1.0 - _progress.value.clamp(0.0, 1.0),
                              ),
                              child: child,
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

class _PanelSurface extends StatefulWidget {
  const _PanelSurface({
    super.key,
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
    if (!mounted) return;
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
    final safe = MediaQuery.paddingOf(context);
    final content = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16 + safe.left, 0, 16 + safe.right, 4),
      child: ValueListenableBuilder<_Destination?>(
        valueListenable: widget.pending,
        builder: (context, waiting, _) =>
            _Actions(waiting: waiting, onSelect: widget.onSelect),
      ),
    );

    return AnimatedBuilder(
      animation: _rebound,
      child: content,
      builder: (context, child) {
        final offset = _rebound.value;
        final pullDown = offset > 0 ? offset : 0.0;
        final pullUpStretch = offset < 0 ? -offset : 0.0;
        final sheet = WarmGlassSheet(
          surfaceKey: const ValueKey('express-panel'),
          headerKey: const ValueKey('express-drag'),
          headerHeight: _Glass.gripHeight,
          semanticLabel: '取件工具',
          bottomStretch: pullUpStretch,
          headerWrapper: (header) => _VerticalGesture(
            onTrigger: widget.onClose,
            onOffset: _setOffset,
            onRelease: _release,
            child: header,
          ),
          headerTrailing: Positioned(
            right: 6 + safe.right,
            child: IconButton(
              autofocus: true,
              tooltip: '关闭取件工具',
              color: dark ? const Color(0xFFCCCCCC) : WarmPaper.inkMuted,
              onPressed: widget.onClose,
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
          ),
          child: child!,
        );
        return Transform.translate(
          offset: Offset(0, pullDown),
          child: sheet,
        );
      },
    );
  }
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
    if (!card) {
      return Semantics(
        button: true,
        enabled: onTap != null,
        child: PaperPressable(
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
        ),
      );
    }
    final button = Material(
      color: bgColor,
      animationDuration: Duration.zero,
      shape: RoundedRectangleBorder(
        borderRadius: _Glass.cardRadius,
        side: side,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('express-${item.name}'),
        onTap: onTap,
        onHighlightChanged: (value) => setState(() => _pressed = value),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: Padding(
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
        ),
      ),
    );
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
