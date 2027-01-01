import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/platform/app_icon_bridge.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_paper_dialog.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../theme/palette.dart';

class AppIconSettingsScreen extends StatefulWidget {
  const AppIconSettingsScreen({
    super.key,
    required this.state,
    this.bridge = const MethodChannelAppIconBridge(),
  });

  final AppState state;
  final AppIconBridge bridge;

  @override
  State<AppIconSettingsScreen> createState() => _AppIconSettingsScreenState();
}

class _AppIconSettingsScreenState extends State<AppIconSettingsScreen>
    with WidgetsBindingObserver {
  AppIconPreset _currentPreset = AppIconPreset.defaultIcon;
  bool _switching = false;

  String? _pickedImagePath;
  bool _pickingImage = false;
  bool _creatingShortcut = false;
  CustomShortcutPinOutcome? _shortcutFeedback;

  final TextEditingController _labelController = TextEditingController();

  bool get _supportsNative => widget.bridge.supportsNativeIconSwitch;

  String get _effectiveShortcutLabel {
    final text = _labelController.text.trim();
    return text.isEmpty ? '仁爱校园' : text;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadCurrentIcon());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _labelController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_loadCurrentIcon());
    }
  }

  Future<void> _loadCurrentIcon() async {
    final preset = await widget.bridge.getCurrentIcon();
    if (mounted && preset != _currentPreset) {
      setState(() => _currentPreset = preset);
    }
  }

  Future<void> _selectPreset(AppIconPreset preset) async {
    if (_switching) return;
    if (preset == _currentPreset) {
      PaperHaptics.tick();
      return;
    }
    if (!_supportsNative) {
      PaperHaptics.tick();
      showMessage(context, '当前系统暂不支持直接替换主图标，请参考下方系统「快捷指令」指引');
      return;
    }

    PaperHaptics.tick();
    final confirmed = await showWarmPaperConfirmDialog(
      context: context,
      title: '切换为「${preset.label}」？',
      message: '更换主图标后桌面需等待 2~5 秒刷新，应用可能自动退回桌面。',
      cancelLabel: '取消',
      confirmLabel: '确认切换',
      semanticLabel: '切换为「${preset.label}」？',
      cardKey: const ValueKey('app-icon-switch-confirm-card'),
      cancelKey: const ValueKey('app-icon-switch-confirm-cancel'),
      confirmKey: const ValueKey('app-icon-switch-confirm-submit'),
    );
    if (!confirmed || !mounted) return;

    setState(() => _switching = true);
    try {
      final ok = await widget.bridge.setAppIcon(preset);
      if (!mounted) return;
      if (ok) {
        setState(() => _currentPreset = preset);
        showMessage(context, '已切换为「${preset.label}」，桌面将在 2~5 秒内刷新');
      } else {
        showMessage(context, '未能切换桌面图标，请稍后重试');
      }
    } finally {
      if (mounted) {
        setState(() => _switching = false);
      }
    }
  }

  Future<void> _pickImage() async {
    if (_pickingImage || !_supportsNative) return;
    PaperHaptics.tap();
    setState(() => _pickingImage = true);
    try {
      final path = await widget.bridge.pickImageForShortcut();
      if (!mounted) return;
      if (path != null && path.isNotEmpty) {
        setState(() {
          _pickedImagePath = path;
          _shortcutFeedback = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _pickingImage = false);
      }
    }
  }

  Future<void> _createShortcut() async {
    final path = _pickedImagePath;
    if (_creatingShortcut || !_supportsNative) return;
    if (path == null || path.isEmpty) {
      showMessage(context, '请先从相册选择一张图片');
      return;
    }
    PaperHaptics.tap();
    setState(() => _creatingShortcut = true);
    try {
      final outcome = await widget.bridge.createCustomShortcut(
        imagePath: path,
        label: _labelController.text.trim(),
      );
      if (!mounted) return;
      setState(() => _shortcutFeedback = outcome);
      if (!outcome.ok) {
        showMessage(context, outcome.displayMessage);
      }
    } finally {
      if (mounted) {
        setState(() => _creatingShortcut = false);
      }
    }
  }

  Future<void> _openAppPermissions() async {
    final opened = await widget.state.openAppDetailsSettings();
    if (!opened && mounted) {
      showMessage(context, '未能打开应用详情页，请在系统设置中找到「仁爱校园」');
    }
  }

  Widget _sectionHeading(BuildContext context, String text) {
    final colors = Theme.of(context).colorScheme;
    final warm = isWarmToday(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.2,
          color: warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final primaryBtnBg = dark
        ? colors.primary
        : (warm ? WarmPaper.ink : colors.primary);
    final primaryBtnFg = dark
        ? colors.onPrimary
        : (warm ? WarmPaper.card : colors.onPrimary);

    final secondaryBtnBg = dark
        ? Colors.white.withValues(alpha: 0.08)
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    final secondaryBtnBorder = dark
        ? Colors.white.withValues(alpha: 0.10)
        : (warm ? WarmPaper.hairline : colors.outlineVariant);

    final feedbackBg = dark
        ? Colors.white.withValues(alpha: 0.06)
        : (warm ? WarmPaper.groove : colors.surfaceContainerHigh);
    final feedbackBorder = dark
        ? Colors.white.withValues(alpha: 0.09)
        : (warm ? WarmPaper.hairline : colors.outlineVariant);

    final guideTitleStyle = theme.textTheme.titleMedium?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: ink,
    );
    final guideSubtitleStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w400,
      height: 1.45,
      color: muted,
    );

    final presets = AppIconPreset.values;

    return Scaffold(
      appBar: AppBar(title: const Text('桌面图标')),
      body: WarmScrollEdgeFade(
        child: SingleChildScrollView(
          physics: const TautBouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: EdgeInsets.fromLTRB(20, 12, 20, viewPadding.bottom + 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _sectionHeading(context, '内置图标（替换主图标）'),
                  WarmGroupedCard(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '选择桌面主图标',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w600,
                                    color: ink,
                                  ),
                                ),
                              ),
                              Text(
                                '当前：${_currentPreset.label}',
                                key: const ValueKey('app-icon-current-label'),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: _PresetIconTile(
                                  preset: presets[0],
                                  selected: _currentPreset == presets[0],
                                  disabled: _switching,
                                  onTap: () => _selectPreset(presets[0]),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _PresetIconTile(
                                  preset: presets[1],
                                  selected: _currentPreset == presets[1],
                                  disabled: _switching,
                                  onTap: () => _selectPreset(presets[1]),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _PresetIconTile(
                                  preset: presets[2],
                                  selected: _currentPreset == presets[2],
                                  disabled: _switching,
                                  onTap: () => _selectPreset(presets[2]),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _PresetIconTile(
                                  preset: presets[3],
                                  selected: _currentPreset == presets[3],
                                  disabled: _switching,
                                  onTap: () => _selectPreset(presets[3]),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Icon(
                                  CupertinoIcons.info_circle,
                                  size: 13.5,
                                  color: muted,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _supportsNative
                                      ? '更换主图标后桌面需等待 2~5 秒刷新，应用可能自动退回桌面。'
                                      : 'iOS 暂不支持直接切换内置主图标，可通过下方系统「快捷指令」自由定制桌面图标。',
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.45,
                                    color: secondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  _sectionHeading(context, '自定义相册图标（桌面快捷方式）'),
                  if (_supportsNative)
                    WarmGroupedCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _ShortcutPreviewTile(
                                  imagePath: _pickedImagePath,
                                  label: _effectiveShortcutLabel,
                                  dark: dark,
                                  warm: warm,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '相册自选桌面图标',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w600,
                                              color: ink,
                                            ),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        '从相册选图并居中裁方后添加到桌面。受 Android 系统机制限制，快捷方式右下角会保留原应用小角标。',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          height: 1.45,
                                          color: secondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const WarmCardDivider(indent: 16, endIndent: 16),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '桌面名称',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: ink,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  key: const ValueKey(
                                    'custom-icon-label-field',
                                  ),
                                  controller: _labelController,
                                  maxLength: 24,
                                  textInputAction: TextInputAction.done,
                                  onChanged: (_) => setState(() {}),
                                  style: TextStyle(fontSize: 14.5, color: ink),
                                  decoration: InputDecoration(
                                    hintText: '留空默认「仁爱校园」',
                                    hintStyle: TextStyle(
                                      fontSize: 14,
                                      color: muted,
                                    ),
                                    counterText: '',
                                    isDense: true,
                                    filled: true,
                                    fillColor: secondaryBtnBg,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide: BorderSide(
                                        color: secondaryBtnBorder,
                                        width: 0.7,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide: BorderSide(
                                        color: secondaryBtnBorder,
                                        width: 0.7,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide: BorderSide(
                                        color: colors.primary,
                                        width: 1.2,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final stackVertically =
                                        textScale > 1.3 ||
                                        constraints.maxWidth < 280;
                                    final pickButton = _IconActionButton(
                                      key: const ValueKey(
                                        'custom-icon-pick-button',
                                      ),
                                      label: _pickingImage
                                          ? '正在打开…'
                                          : (_pickedImagePath != null
                                                ? '重新选图'
                                                : '从相册选图'),
                                      icon: CupertinoIcons.photo,
                                      background: secondaryBtnBg,
                                      foreground: ink,
                                      borderColor: secondaryBtnBorder,
                                      onTap: _pickingImage ? null : _pickImage,
                                    );
                                    final canPin =
                                        _pickedImagePath != null &&
                                        !_creatingShortcut;
                                    final pinButton = _IconActionButton(
                                      key: const ValueKey(
                                        'custom-icon-pin-button',
                                      ),
                                      label: _creatingShortcut
                                          ? '正在添加…'
                                          : '添加到桌面',
                                      icon: CupertinoIcons.plus_app,
                                      background: canPin
                                          ? primaryBtnBg
                                          : primaryBtnBg.withValues(
                                              alpha: 0.38,
                                            ),
                                      foreground: primaryBtnFg,
                                      borderColor: Colors.transparent,
                                      onTap: canPin ? _createShortcut : null,
                                    );
                                    if (stackVertically) {
                                      return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          pickButton,
                                          const SizedBox(height: 10),
                                          pinButton,
                                        ],
                                      );
                                    }
                                    return Row(
                                      children: [
                                        Expanded(flex: 5, child: pickButton),
                                        const SizedBox(width: 10),
                                        Expanded(flex: 5, child: pinButton),
                                      ],
                                    );
                                  },
                                ),
                                if (_shortcutFeedback != null) ...[
                                  const SizedBox(height: 12),
                                  DecoratedBox(
                                    key: const ValueKey(
                                      'custom-icon-pin-feedback',
                                    ),
                                    decoration: ShapeDecoration(
                                      color: _shortcutFeedback!.ok
                                          ? feedbackBg
                                          : (dark
                                                ? const Color(0xFF331F1E)
                                                : const Color(0xFFFDF2F1)),
                                      shape: RoundedSuperellipseBorder(
                                        borderRadius: BorderRadius.circular(14),
                                        side: BorderSide(
                                          color: _shortcutFeedback!.ok
                                              ? feedbackBorder
                                              : (dark
                                                    ? const Color(0x55FFB4AB)
                                                    : const Color(0x33A52E2A)),
                                          width: 0.6,
                                        ),
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      child: Text(
                                        _shortcutFeedback!.displayMessage,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          height: 1.45,
                                          color: _shortcutFeedback!.ok
                                              ? secondary
                                              : (dark
                                                    ? const Color(0xFFFFB4AB)
                                                    : const Color(0xFFA52E2A)),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const WarmCardDivider(indent: 52, endIndent: 16),
                          WarmGroupRow(
                            key: const ValueKey('app-icon-open-permissions'),
                            minHeight: 72,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            leading: WarmIconBadge(
                              icon: CupertinoIcons.lock_shield,
                              background: Colors.transparent,
                              foreground: dark
                                  ? const Color(0xFF44C490)
                                  : (warm
                                        ? const Color(0xFF1D8A5E)
                                        : colors.primary),
                            ),
                            title: Text(
                              '开启「桌面快捷方式」权限',
                              style: guideTitleStyle,
                            ),
                            subtitle: Text(
                              '小米、vivo、OPPO、华为等系统默认拦截快捷方式弹窗；点此前往应用权限开启后再试。',
                              style: guideSubtitleStyle,
                            ),
                            trailing: const WarmChevron(),
                            onTap: _openAppPermissions,
                          ),
                        ],
                      ),
                    )
                  else
                    WarmGroupedCard(
                      key: const ValueKey('ios-shortcuts-icon-tip'),
                      child: WarmGroupRow(
                        minHeight: 76,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        leading: WarmIconBadge(
                          icon: CupertinoIcons.sparkles,
                          background: Colors.transparent,
                          foreground: dark
                              ? const Color(0xFF8FB8FF)
                              : (warm
                                    ? const Color(0xFF355C87)
                                    : colors.primary),
                        ),
                        title: Text(
                          '使用系统「快捷指令」自定义图标',
                          style: guideTitleStyle,
                        ),
                        subtitle: Text(
                          '打开系统自带的「快捷指令」App → 新建「打开 App」并选择「仁爱校园」→ 点击分享选择「添加到主屏幕」，即可自由选择相册图片并命名。',
                          style: guideSubtitleStyle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PresetIconTile extends StatelessWidget {
  const _PresetIconTile({
    required this.preset,
    required this.selected,
    required this.disabled,
    required this.onTap,
  });

  final AppIconPreset preset;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;

    final wellColor = dark
        ? Colors.white.withValues(alpha: selected ? 0.09 : 0.04)
        : (warm
              ? (selected ? WarmPaper.card : WarmPaper.groove)
              : (selected
                    ? colors.primaryContainer.withValues(alpha: 0.35)
                    : colors.surfaceContainerHighest.withValues(alpha: 0.5)));
    final borderColor = selected
        ? (dark ? colors.primary : (warm ? WarmPaper.ink : colors.primary))
        : (dark
              ? Colors.white.withValues(alpha: 0.08)
              : (warm ? WarmPaper.hairline : colors.outlineVariant));
    final iconBorder = dark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.08);

    return PaperPressable(
      key: ValueKey('app-icon-preset-${preset.key}'),
      weight: PressWeight.light,
      haptic: false,
      borderRadius: BorderRadius.circular(18),
      onTap: disabled ? null : onTap,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: wellColor,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: borderColor,
              width: selected ? 1.5 : 0.7,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
          child: Stack(
            children: [
              Positioned(
                top: 0,
                right: 0,
                child: AnimatedOpacity(
                  opacity: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: Icon(
                    CupertinoIcons.checkmark_circle_fill,
                    size: 18,
                    color: dark
                        ? colors.primary
                        : (warm ? WarmPaper.ink : colors.primary),
                  ),
                ),
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: ShapeDecoration(
                        shape: RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(15),
                          side: BorderSide(color: iconBorder, width: 0.7),
                        ),
                        shadows: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: dark ? 0.28 : 0.08,
                            ),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: ClipPath(
                        clipper: ShapeBorderClipper(
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        child: Image.asset(
                          preset.assetPath,
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => ColoredBox(
                            color: colors.surfaceContainerHighest,
                            child: Icon(
                              CupertinoIcons.app_fill,
                              size: 28,
                              color: muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      preset.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShortcutPreviewTile extends StatelessWidget {
  const _ShortcutPreviewTile({
    required this.imagePath,
    required this.label,
    required this.dark,
    required this.warm,
  });

  final String? imagePath;
  final String label;
  final bool dark;
  final bool warm;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final placeholderBg = dark
        ? Colors.white.withValues(alpha: 0.08)
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    final borderColor = dark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.09);

    return SizedBox(
      width: 72,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: ShapeDecoration(
              color: placeholderBg,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: borderColor, width: 0.8),
              ),
            ),
            child: ClipPath(
              clipper: ShapeBorderClipper(
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: imagePath != null
                  ? Image.file(
                      File(imagePath!),
                      key: const ValueKey('custom-icon-preview-image'),
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(
                        CupertinoIcons.photo,
                        size: 26,
                        color: muted,
                      ),
                    )
                  : Icon(CupertinoIcons.photo, size: 26, color: muted),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            key: const ValueKey('custom-icon-preview-label'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _IconActionButton extends StatelessWidget {
  const _IconActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.borderColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final Color borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return PaperPressable(
      weight: PressWeight.light,
      haptic: false,
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: background,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(14),
            side: borderColor == Colors.transparent
                ? BorderSide.none
                : BorderSide(color: borderColor, width: 0.7),
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 42),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: foreground),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: foreground,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
