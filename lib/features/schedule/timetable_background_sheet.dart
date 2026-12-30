part of 'timetable_screen.dart';

class _TimetableBackgroundLayer extends StatelessWidget {
  const _TimetableBackgroundLayer({
    required this.config,
    required this.veilColor,
    this.imageBuilder,
  });

  final TimetableBackgroundConfig config;
  final Color veilColor;
  final Widget Function(BuildContext context, String path)? imageBuilder;

  @override
  Widget build(BuildContext context) {
    final path = config.imagePath;
    if (path == null || path.trim().isEmpty) return const SizedBox.shrink();
    final reducedGlass = ReducedGlassScope.of(context);
    Widget image =
        imageBuilder?.call(context, path) ??
        Image.file(
          File(path),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        );
    if (config.blurSigma > 0.05 && !reducedGlass) {
      image = ClipRect(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(
            sigmaX: config.blurSigma,
            sigmaY: config.blurSigma,
            tileMode: TileMode.mirror,
          ),
          child: image,
        ),
      );
    }
    final veilAlpha = (1.0 - config.imageOpacity).clamp(0.0, 1.0);
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          image,
          if (veilAlpha > 0.001)
            ColoredBox(color: veilColor.withValues(alpha: veilAlpha)),
        ],
      ),
    );
  }
}

class _TimetableBackgroundSheet extends StatefulWidget {
  const _TimetableBackgroundSheet({
    required this.state,
    required this.toolsBridge,
    required this.onPreviewChanged,
    this.imageBuilder,
  });

  final AppState state;
  final TimetableToolsBridge toolsBridge;
  final ValueChanged<TimetableBackgroundConfig?> onPreviewChanged;
  final Widget Function(BuildContext context, String path)? imageBuilder;

  @override
  State<_TimetableBackgroundSheet> createState() =>
      _TimetableBackgroundSheetState();
}

class _TimetableBackgroundSheetState extends State<_TimetableBackgroundSheet> {
  late TimetableBackgroundConfig _draft = widget.state.timetableBackground;
  bool _picking = false;

  void _updatePreview(TimetableBackgroundConfig next) {
    setState(() => _draft = next);
    widget.onPreviewChanged(next);
  }

  Future<void> _persist(TimetableBackgroundConfig next) async {
    final ok = await widget.state.setTimetableBackground(next);
    if (!mounted) return;
    if (!ok) {
      showWarmOverlayToast(context, '背景设置保存失败，请重试', success: false);
    }
  }

  Future<void> _pickImage() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final path = await widget.toolsBridge.pickBackgroundImage();
      if (!mounted) return;
      if (path == null) {
        if (!widget.toolsBridge.supportsNativeFileActions) {
          showWarmOverlayToast(context, '当前平台暂不支持从相册选取背景图片', success: false);
        }
        return;
      }
      final next = _draft.copyWith(imagePath: path);
      _updatePreview(next);
      await _persist(next);
      if (mounted) {
        PaperHaptics.confirm();
        showWarmOverlayToast(context, '已设置课表背景');
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _clearBackground() async {
    final previousPath = _draft.imagePath;
    _updatePreview(TimetableBackgroundConfig.none);
    final ok = await widget.state.clearTimetableBackground();
    if (previousPath != null && previousPath.isNotEmpty) {
      unawaited(widget.toolsBridge.deleteBackgroundImage(previousPath));
    }
    if (!mounted) return;
    if (ok) {
      PaperHaptics.tick();
      showWarmOverlayToast(context, '已恢复默认纯色背景');
    } else {
      showWarmOverlayToast(context, '移除背景失败，请重试', success: false);
    }
  }

  Future<void> _resetSliders() async {
    final next = _draft.copyWith(
      imageOpacity: TimetableBackgroundConfig.defaultImageOpacity,
      blurSigma: TimetableBackgroundConfig.defaultBlurSigma,
      cardOpacity: TimetableBackgroundConfig.defaultCardOpacity,
    );
    _updatePreview(next);
    await _persist(next);
    PaperHaptics.tick();
  }

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    final colors = Theme.of(context).colorScheme;
    final hasImage = _draft.hasImage;
    final danger = tc.dark ? const Color(0xFFFFB4AB) : const Color(0xFFA52E2A);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '课表背景',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: tc.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '选择一张喜爱的相册图片作为课表背景，可实时调节清晰度与卡片透明度',
            style: TextStyle(fontSize: 12.5, color: tc.muted, height: 1.4),
          ),
          const SizedBox(height: 14),
          _BackgroundPreviewCard(
            config: _draft,
            tc: tc,
            imageBuilder: widget.imageBuilder,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('bg-pick-image'),
                  onPressed: _picking ? null : _pickImage,
                  icon: Icon(
                    hasImage
                        ? CupertinoIcons.photo_on_rectangle
                        : CupertinoIcons.photo,
                    size: 18,
                  ),
                  label: Text(
                    _picking
                        ? '正在打开相册…'
                        : (hasImage ? '更换背景图片' : '从相册选择图片'),
                  ),
                ),
              ),
              if (hasImage) ...[
                const SizedBox(width: 10),
                OutlinedButton(
                  key: const ValueKey('bg-clear-image'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: danger,
                    side: BorderSide(color: danger.withValues(alpha: 0.35)),
                  ),
                  onPressed: _picking ? null : _clearBackground,
                  child: const Text('移除背景'),
                ),
              ],
            ],
          ),
          if (hasImage) ...[
            const SizedBox(height: 16),
            WarmGroupedCard(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SliderSettingRow(
                      sliderKey: const ValueKey('bg-opacity-slider'),
                      label: '图片可见度',
                      valueText: '${(_draft.imageOpacity * 100).round()}%',
                      value: _draft.imageOpacity,
                      min: TimetableBackgroundConfig.minImageOpacity,
                      max: TimetableBackgroundConfig.maxImageOpacity,
                      accent: colors.primary,
                      tc: tc,
                      onChanged: (v) =>
                          _updatePreview(_draft.copyWith(imageOpacity: v)),
                      onChangeEnd: (v) =>
                          _persist(_draft.copyWith(imageOpacity: v)),
                    ),
                    const WarmCardDivider(indent: 0, endIndent: 0),
                    const SizedBox(height: 10),
                    _SliderSettingRow(
                      sliderKey: const ValueKey('bg-blur-slider'),
                      label: '背景模糊度',
                      valueText: _draft.blurSigma < 0.5
                          ? '无模糊'
                          : _draft.blurSigma.toStringAsFixed(0),
                      value: _draft.blurSigma,
                      min: TimetableBackgroundConfig.minBlurSigma,
                      max: TimetableBackgroundConfig.maxBlurSigma,
                      accent: colors.primary,
                      tc: tc,
                      onChanged: (v) =>
                          _updatePreview(_draft.copyWith(blurSigma: v)),
                      onChangeEnd: (v) =>
                          _persist(_draft.copyWith(blurSigma: v)),
                    ),
                    const WarmCardDivider(indent: 0, endIndent: 0),
                    const SizedBox(height: 10),
                    _SliderSettingRow(
                      sliderKey: const ValueKey('bg-card-opacity-slider'),
                      label: '课程卡片不透明度',
                      valueText: '${(_draft.cardOpacity * 100).round()}%',
                      value: _draft.cardOpacity,
                      min: TimetableBackgroundConfig.minCardOpacity,
                      max: TimetableBackgroundConfig.maxCardOpacity,
                      accent: colors.primary,
                      tc: tc,
                      onChanged: (v) =>
                          _updatePreview(_draft.copyWith(cardOpacity: v)),
                      onChangeEnd: (v) =>
                          _persist(_draft.copyWith(cardOpacity: v)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const ValueKey('bg-reset-params'),
                onPressed: _resetSliders,
                child: const Text('恢复默认参数'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BackgroundPreviewCard extends StatelessWidget {
  const _BackgroundPreviewCard({
    required this.config,
    required this.tc,
    this.imageBuilder,
  });

  final TimetableBackgroundConfig config;
  final _TtColors tc;
  final Widget Function(BuildContext context, String path)? imageBuilder;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(
        color: tc.dark
            ? Colors.white.withValues(alpha: 0.12)
            : WarmPaper.border.withValues(alpha: 0.8),
        width: 0.8,
      ),
    );
    final accent = Color(
      tc.dark ? coursePalette.first.darkStripe : coursePalette.first.stripe,
    );
    final sampleCardFill = config.hasImage
        ? Color.alphaBlend(
            accent.withValues(alpha: tc.dark ? 0.24 : 0.14),
            tc.card.withValues(alpha: config.cardOpacity),
          )
        : accent.withValues(alpha: tc.dark ? 0.16 : 0.10);

    return ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: Container(
        height: 128,
        decoration: ShapeDecoration(color: tc.paper, shape: shape),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (config.hasImage)
              _TimetableBackgroundLayer(
                config: config,
                veilColor: tc.paper,
                imageBuilder: imageBuilder,
              ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: config.hasImage
                  ? Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 112,
                              height: 76,
                              decoration: ShapeDecoration(
                                color: sampleCardFill,
                                shape: RoundedSuperellipseBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: BorderSide(
                                    color: accent.withValues(alpha: 0.35),
                                    width: 0.8,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: const BorderRadius.horizontal(
                                      left: Radius.circular(10),
                                    ),
                                    child: ColoredBox(
                                      color: accent,
                                      child: const SizedBox(
                                        width: 3,
                                        height: double.infinity,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.all(6),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            '高等数学',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: tc.ink,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '@东楼201',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              color: tc.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: ShapeDecoration(
                            color: tc.card.withValues(alpha: 0.78),
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            '实时预览',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: tc.ink,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            CupertinoIcons.photo_on_rectangle,
                            size: 28,
                            color: tc.muted.withValues(alpha: 0.7),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '当前使用主题纯色背景',
                            style: TextStyle(fontSize: 13, color: tc.muted),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SliderSettingRow extends StatelessWidget {
  const _SliderSettingRow({
    required this.sliderKey,
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.accent,
    required this.tc,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final Key sliderKey;
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final Color accent;
  final _TtColors tc;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: tc.ink,
                ),
              ),
            ),
            Text(
              valueText,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: tc.muted,
                fontFeatures: _figures,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: accent,
            thumbColor: accent,
            inactiveTrackColor: tc.line.withValues(alpha: 0.5),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            trackHeight: 3.5,
          ),
          child: Slider(
            key: sliderKey,
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
      ],
    );
  }
}
