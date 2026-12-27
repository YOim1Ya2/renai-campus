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

abstract final class _CardTokens {
  static const curve = PaperPressable.curve;
  // Concentric with the 28pt outer WarmMorphCardDialog shell.
  static const cardRadius = BorderRadius.all(Radius.circular(18));
  static const pillRadius = BorderRadius.all(Radius.circular(14));
  static const lightCard = Color(0xFFFCFBF8);
  static const lightPressed = Color(0xFFF1EDE5);
  static const darkCard = Color(0xFF2B2B28);
  static const darkPressed = Color(0xFF363632);
  static const lightPillPressed = Color(0xFFE7E3DA);
  static const pressDuration = Duration(milliseconds: 100);
}

Widget _expressBadge(BuildContext context) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final dark = theme.brightness == Brightness.dark;
  final isBareDefault =
      !dark &&
      (colors.surface == const Color(0xFFFEF7FF) ||
          colors.surface == Colors.white);
  final warm = !dark && (isWarmToday(context) || isBareDefault);
  final bg = warm
      ? const Color(0xFFE9EEF3)
      : (dark ? const Color(0xFF1E2733) : colors.primaryContainer);
  final fg = warm
      ? const Color(0xFF435B73)
      : (dark ? const Color(0xFF95B8DE) : colors.onPrimaryContainer);
  return SizedBox.square(
    dimension: 38,
    child: DecoratedBox(
      decoration: ShapeDecoration(
        color: bg,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      child: Center(
        child: Icon(
          Icons.inventory_2_outlined,
          size: 19,
          color: fg,
        ),
      ),
    ),
  );
}

TextStyle _expressHeaderTitleStyle(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return TextStyle(
    color: dark ? const Color(0xFFF5F5F5) : WarmPaper.ink,
    fontWeight: FontWeight.w700,
    fontSize: 21,
    height: 1.2,
  );
}

class _ExpressFloatingCard extends StatelessWidget {
  const _ExpressFloatingCard({
    required this.pending,
    required this.onSelect,
  });

  final ValueListenable<_Destination?> pending;
  final ValueChanged<_Destination> onSelect;

  Widget _buildHeader(BuildContext context, WarmMorphScope? morphScope) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
      child: SizedBox(
        height: 30,
        child: WarmMorphHeaderSlot(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox.square(
                key: morphScope?.headerIconKey,
                dimension: 30,
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: _expressBadge(context),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  '快递取件',
                  key: morphScope?.headerTitleKey,
                  style: _expressHeaderTitleStyle(context),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final morphScope = WarmMorphScope.maybeOf(context);
    final shouldDecorateSurface = morphScope?.decorateSurface ?? true;

    final body = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: ValueListenableBuilder<_Destination?>(
        valueListenable: pending,
        builder: (_, waiting, _) =>
            _Actions(waiting: waiting, onSelect: onSelect),
      ),
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildHeader(context, morphScope),
        Flexible(child: WarmMorphBodySlot(child: body)),
      ],
    );

    if (!shouldDecorateSurface) {
      return Material(type: MaterialType.transparency, child: content);
    }

    return _expressFloatingSurface(context, content);
  }
}

Widget _expressFloatingSurface(BuildContext context, Widget content) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final reducedGlass = ReducedGlassScope.of(context);
  final fillColor = reducedGlass
      ? (dark ? const Color(0xF51F1F1D) : const Color(0xF7FCFBF8))
      : (dark
            ? WarmGlassTokens.keyboardDarkSurface
            : WarmGlassTokens.keyboardLightSurface);
  final borderRadius = BorderRadius.circular(WarmGlassTokens.topRadius);
  final baseShape = RoundedSuperellipseBorder(borderRadius: borderRadius);
  final shape = RoundedSuperellipseBorder(
    borderRadius: borderRadius,
    side: BorderSide(
      color: dark ? const Color(0x1FFFFFFF) : const Color(0xCCFFFFFF),
      width: 0.8,
    ),
  );
  return RepaintBoundary(
    child: Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        key: const ValueKey('express-panel'),
        decoration: ShapeDecoration(
          color: fillColor,
          shape: shape,
          shadows: [
            BoxShadow(
              color: dark ? const Color(0x4D000000) : const Color(0x1A181816),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: baseShape),
          child: content,
        ),
      ),
    ),
  );
}

class _ExpressErrorOverlay extends StatelessWidget {
  const _ExpressErrorOverlay({
    required this.error,
    required this.cardRect,
  });

  final ValueListenable<String?> error;
  final Rect cardRect;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reducedGlass = ReducedGlassScope.of(context);
    final screenSize = MediaQuery.sizeOf(context);
    final viewPadding = MediaQuery.viewPaddingOf(context);

    return ValueListenableBuilder<String?>(
      valueListenable: error,
      builder: (_, text, _) {
        if (text == null) return const SizedBox.shrink();
        final minTop = viewPadding.top + 12.0;
        final maxTop = math.max(
          minTop,
          screenSize.height - viewPadding.bottom - 52.0,
        );
        final preferredBelow = cardRect.bottom + 14.0;
        final top = preferredBelow <= maxTop
            ? preferredBelow
            : (cardRect.top - 52.0).clamp(minTop, maxTop).toDouble();
        final pillBg = reducedGlass
            ? (dark ? const Color(0xF52C2C2A) : const Color(0xF01C1C1A))
            : (dark ? const Color(0xEB2C2C2A) : const Color(0xEB22201E));
        final pillBorder = dark
            ? const Color(0x26FFFFFF)
            : const Color(0x1EFFFFFF);
        return Stack(
          children: [
            Positioned(
              left: 20,
              right: 20,
              top: top,
              child: Center(
                child: Semantics(
                  liveRegion: true,
                  child: Material(
                    type: MaterialType.transparency,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: pillBg,
                        shape: RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(color: pillBorder, width: 0.8),
                        ),
                        shadows: [
                          BoxShadow(
                            color: dark
                                ? const Color(0x52000000)
                                : const Color(0x1F181816),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        child: Text(
                          text,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Color(0xFFFAF8F3),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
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
              ? (pressed ? _CardTokens.darkPressed : _CardTokens.darkCard)
              : (pressed ? _CardTokens.lightPressed : _CardTokens.lightCard))
        : (dark
              ? (pressed ? const Color(0x30FFFFFF) : const Color(0x1EFFFFFF))
              : (pressed
                    ? _CardTokens.lightPillPressed
                    : WarmPaper.groove.withValues(alpha: 0.85)));
    final side = card
        ? BorderSide(
            color: dark ? const Color(0x1EFFFFFF) : const Color(0x14181816),
            width: 0.7,
          )
        : BorderSide(
            color: dark ? const Color(0x1CFFFFFF) : WarmPaper.hairline,
            width: 0.65,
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
          borderRadius: _CardTokens.pillRadius,
          haptic: false,
          onTap: onTap,
          child: Material(
            color: bgColor,
            animationDuration: Duration.zero,
            shape: RoundedSuperellipseBorder(
              borderRadius: _CardTokens.pillRadius,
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
      shape: RoundedSuperellipseBorder(
        borderRadius: _CardTokens.cardRadius,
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
                  SizedBox.square(
                    dimension: 36,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: badgeBg,
                        shape: RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(11),
                          side: BorderSide(
                            color: badgeFg.withValues(alpha: 0.14),
                            width: 0.6,
                          ),
                        ),
                      ),
                      child: Center(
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
            duration: _CardTokens.pressDuration,
            curve: _CardTokens.curve,
            child: button,
          );
  }
}
