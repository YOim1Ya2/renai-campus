part of 'water_code_page.dart';

class _WaterCard extends StatelessWidget {
  const _WaterCard({
    required this.state,
    required this.copy,
    this.recessed = false,
    this.quietLoading = false,
    this.pulseAnimation,
    this.shimmerAnimation,
    this.ending = false,
    this.animateDigits = true,
    this.decodeSeq = 0,
  });

  final WaterCodeState state;
  final VoidCallback copy;
  final bool recessed;
  final bool quietLoading;
  final Animation<double>? pulseAnimation;
  final Animation<double>? shimmerAnimation;
  final bool ending;
  final bool animateDigits;
  final int decodeSeq;

  @override
  Widget build(BuildContext context) {
    final wc = _WaterColors.of(context);
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final active = state.status == WaterStatus.active;
    final ready = state.status == WaterStatus.ready;
    final ended = state.status == WaterStatus.ended;
    final loading = state.status == WaterStatus.loading;
    final isFailure =
        state.status == WaterStatus.missingAuth ||
        state.status == WaterStatus.needManual ||
        state.status == WaterStatus.error;

    final statusText = switch (state.status) {
      WaterStatus.active => state.validityText ?? '用水码生效中',
      WaterStatus.ready => '用水码已就绪',
      WaterStatus.ended => '本次用水码已结束',
      WaterStatus.loading => quietLoading ? '用水码' : '正在同步用水码…',
      WaterStatus.missingAuth =>
        state.message ?? '链接缺少融合凭证，请重新粘贴最初的一级入口链接',
      WaterStatus.needManual => state.message ?? '请在原网页查看用水码',
      WaterStatus.error => state.message ?? '同步失败，请查看原网页',
    };

    final dotColor = isFailure
        ? wc.warning
        : (active || ready ? wc.accent : wc.soft);

    final Widget statusDot = DecoratedBox(
      decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
      child: const SizedBox.square(dimension: 7),
    );

    final Widget dotWidget = pulseAnimation != null && !reduced
        ? AnimatedBuilder(
            animation: pulseAnimation!,
            child: statusDot,
            builder: (_, child) => Opacity(
              opacity: 0.35 + 0.65 * pulseAnimation!.value,
              child: child,
            ),
          )
        : statusDot;

    final radius = BorderRadius.all(Radius.circular(recessed ? 18 : 26));
    final decoration = recessed
        ? ShapeDecoration(
            color: wc.recess,
            shape: RoundedSuperellipseBorder(
              borderRadius: radius,
              side: BorderSide(
                color: wc.recessBorder,
                width: wc.dark ? 0.8 : 0.7,
              ),
            ),
          )
        : ShapeDecoration(
            color: wc.card,
            shape: RoundedSuperellipseBorder(
              borderRadius: radius,
              side: BorderSide(color: wc.line, width: wc.dark ? 0.8 : 0.9),
            ),
            shadows: wc.dark
                ? null
                : const [
                    BoxShadow(
                      color: Color(0x0B181816),
                      blurRadius: 14,
                      offset: Offset(0, 4),
                    ),
                    BoxShadow(
                      color: Color(0x06181816),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
          );

    return DecoratedBox(
      decoration: decoration,
      child: Padding(
        padding: recessed
            ? const EdgeInsets.fromLTRB(18, 16, 18, 16)
            : const EdgeInsets.fromLTRB(22, 23, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                dotWidget,
                const SizedBox(width: 8),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    layoutBuilder: (currentChild, previousChildren) => Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        ...previousChildren,
                        ?currentChild,
                      ],
                    ),
                    child: Text(
                      statusText,
                      key: ValueKey(statusText),
                      style: TextStyle(fontSize: 13, color: wc.sub),
                    ),
                  ),
                ),
                if (active)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: copy,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        '轻触复制',
                        style: TextStyle(fontSize: 12, color: wc.soft),
                      ),
                    ),
                  ),
              ],
            ),
            if (active || ready || ended || loading) ...[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: active ? copy : null,
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: recessed ? 28 : 38),
                  child: SizedBox(
                    height: 54,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: AnimatedSwitcher(
                          duration: reduced
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOut,
                          switchOutCurve: Curves.easeIn,
                          child: active
                              ? AnimatedOpacity(
                                  key: const ValueKey('water-code-active'),
                                  opacity: ending ? 0.55 : 1.0,
                                  duration: reduced
                                      ? Duration.zero
                                      : const Duration(milliseconds: 180),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 76,
                                        child: Text(
                                          state.prefix,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 44,
                                            fontWeight: FontWeight.w900,
                                            color: wc.accent,
                                            height: 1.2,
                                            letterSpacing: 6,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      _Digits(
                                        key: ValueKey(
                                          decodeSeq == 0
                                              ? state.suffix
                                              : '${state.suffix}#$decodeSeq',
                                        ),
                                        value: state.suffix,
                                        color: wc.accent,
                                        animate: animateDigits,
                                      ),
                                    ],
                                  ),
                                )
                              : _WaterPlaceholderSlots(
                                  key: const ValueKey('water-code-placeholder'),
                                  baseColor: wc.soft,
                                  accentColor: wc.accent,
                                  dark: wc.dark,
                                  shimmer: shimmerAnimation,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Divider(height: 1, thickness: 0.7, color: wc.line),
              SizedBox(height: recessed ? 12 : 16),
              if (active && state.remainingUses != null)
                SizedBox(
                  height: 26,
                  child: Center(child: _Uses(count: state.remainingUses!)),
                )
              else
                SizedBox(
                  height: 26,
                  child: Center(
                    child: Text(
                      ready
                          ? '点击下方按钮获取用水码'
                          : (ended ? '已结束' : ''),
                      style: TextStyle(color: wc.sub, fontSize: 13.5),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Six strictly equal-width, evenly spaced, centered soft placeholder bars
/// replacing the legacy uneven `-- ----` dashes. Supports a lightweight
/// anticipatory shimmer wave on acquire with zero ShaderMask overhead.
class _WaterPlaceholderSlots extends StatelessWidget {
  const _WaterPlaceholderSlots({
    super.key,
    required this.baseColor,
    required this.accentColor,
    required this.dark,
    this.shimmer,
  });

  final Color baseColor;
  final Color accentColor;
  final bool dark;
  final Animation<double>? shimmer;

  Widget _buildRow(double? sweepPos, bool staticHint) {
    final restColor = baseColor.withValues(alpha: dark ? 0.38 : 0.42);
    final peakColor = accentColor.withValues(alpha: dark ? 0.62 : 0.54);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(6, (i) {
        double wave = 0.0;
        if (sweepPos != null) {
          final d = (sweepPos - i) / 1.15;
          wave = math.exp(-d * d);
        } else if (staticHint) {
          wave = 0.35;
        }
        final color = Color.lerp(restColor, peakColor, wave)!;
        final scaleY = 1.0 + 0.22 * wave;
        return SizedBox(
          key: ValueKey('water-placeholder-$i'),
          width: 38,
          height: 54,
          child: Center(
            child: Transform.scale(
              scaleY: scaleY,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const SizedBox(width: 22, height: 4.5),
              ),
            ),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final anim = shimmer;
    if (anim == null) return _buildRow(null, false);
    if (reduced) return _buildRow(null, true);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: anim,
        builder: (_, _) {
          final sweepPos = -1.4 + anim.value * 8.8;
          return _buildRow(sweepPos, false);
        },
      ),
    );
  }
}

class _Uses extends StatelessWidget {
  const _Uses({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final wc = _WaterColors.of(context);
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final text = Text(
      '$count',
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: count <= 5 ? wc.warning : wc.ink,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    if (reduced) return text;
    return TweenAnimationBuilder<double>(
      key: ValueKey(count),
      tween: Tween(begin: .9, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: text,
    );
  }
}

class _Digits extends StatefulWidget {
  const _Digits({
    required super.key,
    required this.value,
    required this.color,
    this.animate = true,
  });
  final String value;
  final Color color;
  final bool animate;

  @override
  State<_Digits> createState() => _DigitsState();
}

class _DigitsState extends State<_Digits> with SingleTickerProviderStateMixin {
  final _random = Random();
  late final _frames = List.generate(
    (_stops.last / 38).ceil(),
    (_) => List.generate(4, (_) => _random.nextInt(10).toString()),
  );
  static const _stops = [260, 420, 580, 740];
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (!widget.animate ||
          (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
        _clock.value = 1.0;
      } else {
        _clock.forward();
      }
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  Widget _slot(int i, int elapsed) {
    final since = elapsed - _stops[i];
    final rolling = since < 0;
    final bounce = (1 - (since - 60).abs() / 80).clamp(0, 1);
    return SizedBox(
      width: 38,
      child: Transform.scale(
        scale: rolling ? 1 : 1 + .06 * bounce,
        child: Text(
          rolling ? _frames[elapsed ~/ 38][i] : widget.value[i],
          key: ValueKey('water-slot-$i'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 44,
            height: 1.2,
            color: widget.color,
            fontWeight: FontWeight.w900,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _clock,
    builder: (_, _) {
      final elapsed = (_clock.value * 900).round();
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(4, (i) => _slot(i, elapsed)),
      );
    },
  );
}
