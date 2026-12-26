part of 'water_code_page.dart';

class _WaterCard extends StatelessWidget {
  const _WaterCard({required this.state, required this.copy});

  final WaterCodeState state;
  final VoidCallback copy;

  @override
  Widget build(BuildContext context) {
    final active = state.status == WaterStatus.active;
    final ready = state.status == WaterStatus.ready;
    final ended = state.status == WaterStatus.ended;
    final status = switch (state.status) {
      WaterStatus.active => state.validityText ?? '用水码生效中',
      WaterStatus.ready => '用水码已就绪',
      WaterStatus.ended => '本次用水码已结束',
      WaterStatus.loading => '正在同步用水码…',
      WaterStatus.missingAuth => state.message ?? '链接缺少融合凭证，请重新粘贴最初的一级入口链接',
      WaterStatus.needManual => state.message ?? '请在原网页查看用水码',
      WaterStatus.error => state.message ?? '同步失败，请查看原网页',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 23, 22, 20),
      decoration: BoxDecoration(
        color: _card,
        border: Border.all(color: _line),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(color: _blue, shape: BoxShape.circle),
                child: SizedBox.square(dimension: 7),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  status,
                  style: const TextStyle(fontSize: 13, color: _sub),
                ),
              ),
              if (active)
                GestureDetector(
                  onTap: copy,
                  child: const Text(
                    '轻触复制',
                    style: TextStyle(fontSize: 12, color: _soft),
                  ),
                ),
            ],
          ),
          if (active || ready || ended || state.status == WaterStatus.loading) ...[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: active ? copy : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 38),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    children: [
                      Text(
                        state.prefix.isEmpty ? '--' : state.prefix,
                        style: TextStyle(
                          fontSize: 46,
                          fontWeight: FontWeight.w900,
                          color: active ? _blue : _soft,
                          height: 1.2,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (active)
                        _Digits(
                          key: ValueKey(state.suffix),
                          value: state.suffix,
                        )
                      else
                        const SizedBox(
                          width: 144,
                          child: Text(
                            '----',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 46,
                              color: _soft,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 7,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1, thickness: 1, color: Color(0xffece7df)),
            const SizedBox(height: 16),
            if (active && state.remainingUses != null)
              _Uses(count: state.remainingUses!)
            else
              SizedBox(
                height: 26,
                child: Center(
                  child: Text(
                    ready ? '点击下方按钮获取用水码' : (ended ? '已结束' : ''),
                    style: const TextStyle(color: _sub, fontSize: 14),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Uses extends StatelessWidget {
  const _Uses({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(count),
    tween: Tween(begin: .9, end: 1),
    duration: const Duration(milliseconds: 260),
    curve: Curves.easeOutBack,
    builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
    child: Text(
      '$count',
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: count <= 5 ? _warning : _ink,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}

class _Digits extends StatefulWidget {
  const _Digits({required super.key, required this.value});
  final String value;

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
  )..forward();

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
      width: 36,
      child: Transform.scale(
        scale: rolling ? 1 : 1 + .06 * bounce,
        child: Text(
          rolling ? _frames[elapsed ~/ 38][i] : widget.value[i],
          key: ValueKey('water-slot-$i'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 46,
            height: 1.2,
            color: _blue,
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
      return Row(children: List.generate(4, (i) => _slot(i, elapsed)));
    },
  );
}
