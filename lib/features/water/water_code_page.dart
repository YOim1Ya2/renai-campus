import 'dart:async';
import 'dart:math' as math show exp, max;
import 'dart:math' show Random;
import 'dart:ui' show ImageFilter;

// This project uses the SDK Material library and has no material_ui dependency.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/platform/assist_bridge.dart';
import '../../core/platform/external_app_launcher.dart';
import '../../core/ui/dot_matrix_loader.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/reduced_glass.dart';
import '../../core/ui/warm_glass_sheet.dart';
import '../../core/ui/warm_morph_card_dialog.dart';
import '../../theme/palette.dart';
import 'water_code.dart';
import 'water_code_cache.dart';

part 'water_code_entry_sheet.dart';
part 'water_code_card.dart';
part 'water_code_unified_card.dart';

class _WaterColors {
  const _WaterColors({
    required this.dark,
    required this.paper,
    required this.card,
    required this.ink,
    required this.sub,
    required this.soft,
    required this.line,
    required this.groove,
    required this.recess,
    required this.recessBorder,
    required this.accent,
    required this.primaryBg,
    required this.primaryFg,
    required this.primaryBorder,
    required this.disabledBg,
    required this.disabledFg,
    required this.warning,
    required this.footer,
    required this.toastBg,
    required this.toastFg,
    required this.toastBorder,
    required this.glassBg,
    required this.glassBorder,
    required this.glassShadow,
  });

  final bool dark;
  final Color paper;
  final Color card;
  final Color ink;
  final Color sub;
  final Color soft;
  final Color line;
  final Color groove;
  final Color recess;
  final Color recessBorder;
  final Color accent;
  final Color primaryBg;
  final Color primaryFg;
  final Color primaryBorder;
  final Color disabledBg;
  final Color disabledFg;
  final Color warning;
  final Color footer;
  final Color toastBg;
  final Color toastFg;
  final Color toastBorder;
  final Color glassBg;
  final Color glassBorder;
  final Color glassShadow;

  factory _WaterColors.of(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    if (dark) {
      const accent = Color(0xFF5B9BFF);
      final paper = colors.surface.computeLuminance() < 0.08
          ? colors.surface
          : const Color(0xFF141413);
      final card = colors.surfaceContainerLowest.computeLuminance() < 0.1
          ? colors.surfaceContainerLowest
          : const Color(0xFF1F1F1D);
      final ink = colors.onSurface.computeLuminance() > 0.5
          ? colors.onSurface
          : const Color(0xFFF5F4EF);
      final sub = colors.onSurfaceVariant.computeLuminance() > 0.2
          ? colors.onSurfaceVariant
          : const Color(0xFF9E9B94);
      return _WaterColors(
        dark: true,
        paper: paper,
        card: card,
        ink: ink,
        sub: sub,
        soft: sub.withValues(alpha: 0.72),
        line: const Color(0x1AFFFFFF),
        groove: Colors.white.withValues(alpha: 0.08),
        recess: const Color(0xFF171715),
        recessBorder: const Color(0x14FFFFFF),
        accent: accent,
        primaryBg: const Color(0xFF23334B),
        primaryFg: const Color(0xFF8AB8FF),
        primaryBorder: const Color(0x595B9BFF),
        disabledBg: accent.withValues(alpha: 0.10),
        disabledFg: accent.withValues(alpha: 0.48),
        warning: const Color(0xFFFF8F7A),
        footer: sub.withValues(alpha: 0.70),
        toastBg: const Color(0xFF2C2C29).withValues(alpha: 0.92),
        toastFg: const Color(0xFFF5F4EF),
        toastBorder: Colors.white.withValues(alpha: 0.22),
        glassBg: const Color(0xFF242422).withValues(alpha: 0.82),
        glassBorder: Colors.white.withValues(alpha: 0.14),
        glassShadow: const Color(0x40000000),
      );
    }

    // Light mode: warm paper fallback for standalone MaterialApp(home: WaterCodePage()).
    final isBareDefault =
        colors.surface == const Color(0xFFFEF7FF) ||
        colors.surface == Colors.white;
    final paper = isBareDefault ? WarmPaper.paper : colors.surface;
    final card = isBareDefault ? WarmPaper.card : colors.surfaceContainerLowest;
    final ink = isBareDefault ? WarmPaper.ink : colors.onSurface;
    final sub = isBareDefault
        ? WarmPaper.inkSecondary
        : colors.onSurfaceVariant;
    final soft = isBareDefault
        ? WarmPaper.inkMuted
        : colors.onSurfaceVariant.withValues(alpha: 0.74);
    final line = isBareDefault ? WarmPaper.border : colors.outlineVariant;
    const accent = Color(0xFF356AC3);
    return _WaterColors(
      dark: false,
      paper: paper,
      card: card,
      ink: ink,
      sub: sub,
      soft: soft,
      line: line,
      groove: WarmPaper.groove,
      recess: WarmPaper.paper,
      recessBorder: const Color(0x0D181816),
      accent: accent,
      primaryBg: accent,
      primaryFg: WarmPaper.card,
      primaryBorder: Colors.transparent,
      disabledBg: accent.withValues(alpha: 0.12),
      disabledFg: accent.withValues(alpha: 0.65),
      warning: const Color(0xFFD95338),
      footer: soft,
      toastBg: const Color(0xFF1B1A18).withValues(alpha: 0.88),
      toastFg: const Color(0xFFF7F5F0),
      toastBorder: Colors.white.withValues(alpha: 0.18),
      glassBg: card.withValues(alpha: 0.78),
      glassBorder: Colors.white.withValues(alpha: 0.88),
      glassShadow: const Color(0x14181816),
    );
  }
}

Future<bool> _launchCampus() async =>
    await const MethodChannelExternalAppLauncher().launchPackage(
      yixiaoyuanPackageName,
    ) ==
    LaunchResult.launched;

/// Returns false only when the host predates the WebView module.
Future<bool> openWaterCode(
  BuildContext context, {
  WarmMorphSource? origin,
}) async {
  String? saved;
  try {
    saved = await WaterCodeBridge.getSavedUrl();
  } on MissingPluginException {
    return false;
  } on PlatformException {
    saved = null;
  }
  if (!context.mounted) return true;
  await _openUnifiedWaterCard(
    context,
    initialHasUrl: isWaterUrl(saved),
    origin: origin,
  );
  return true;
}

class _WaterActionButton extends StatefulWidget {
  const _WaterActionButton({
    super.key,
    required this.label,
    required this.onTap,
    this.secondary = false,
    this.showLoader = false,
    this.dimOpacity = 1.0,
    this.breathing,
    this.haptic = true,
  });

  final String label;
  final VoidCallback? onTap;
  final bool secondary;
  final bool showLoader;
  final double dimOpacity;
  final Animation<double>? breathing;
  final bool haptic;

  @override
  State<_WaterActionButton> createState() => _WaterActionButtonState();
}

class _WaterActionButtonState extends State<_WaterActionButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  void _handlePressed() {
    if (widget.haptic) PaperHaptics.tap();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final wc = _WaterColors.of(context);
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final enabled = widget.onTap != null;
    final bg = widget.secondary ? wc.card : wc.primaryBg;
    final fg = widget.secondary ? wc.ink : wc.primaryFg;
    final side = widget.secondary
        ? BorderSide(color: wc.line, width: wc.dark ? 0.8 : 0.9)
        : (wc.primaryBorder == Colors.transparent
              ? BorderSide.none
              : BorderSide(color: wc.primaryBorder, width: 0.85));

    Widget labelWidget = Text(widget.label);
    if (widget.breathing != null && !reduced) {
      labelWidget = AnimatedBuilder(
        animation: widget.breathing!,
        child: labelWidget,
        builder: (_, child) => Opacity(
          opacity: 0.45 + 0.55 * widget.breathing!.value,
          child: child,
        ),
      );
    }

    final Widget inner = SizedBox(
      height: 22,
      child: Center(
        child: AnimatedSwitcher(
          duration: reduced ? Duration.zero : const Duration(milliseconds: 180),
          child: widget.showLoader
              ? DotMatrixLoader(
                  key: const ValueKey('water-btn-loader'),
                  size: 18,
                  color: fg,
                )
              : FittedBox(
                  key: ValueKey('water-btn-label-${widget.label}'),
                  fit: BoxFit.scaleDown,
                  child: labelWidget,
                ),
        ),
      ),
    );

    final button = FilledButton(
      onPressed: enabled ? _handlePressed : null,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        minimumSize: const Size(0, 52),
        backgroundColor: bg,
        foregroundColor: fg,
        disabledBackgroundColor: bg,
        disabledForegroundColor: fg,
        side: side,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(17),
        ),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      child: inner,
    );

    final scaled = reduced
        ? button
        : Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: enabled ? (_) => _setPressed(true) : null,
            onPointerUp: enabled ? (_) => _setPressed(false) : null,
            onPointerCancel: enabled ? (_) => _setPressed(false) : null,
            child: AnimatedScale(
              scale: _pressed && enabled ? 0.965 : 1.0,
              duration: _pressed
                  ? const Duration(milliseconds: 75)
                  : const Duration(milliseconds: 210),
              curve: _pressed
                  ? PaperPressable.curve
                  : PaperPressable.releaseCurve,
              child: button,
            ),
          );

    return AnimatedOpacity(
      opacity: widget.dimOpacity,
      duration: reduced ? Duration.zero : const Duration(milliseconds: 180),
      child: scaled,
    );
  }
}

Widget _button(
  BuildContext context,
  String label,
  VoidCallback? onTap, {
  bool secondary = false,
}) => _WaterActionButton(
  label: label,
  onTap: onTap,
  secondary: secondary,
  dimOpacity: onTap == null ? 0.72 : 1.0,
);

Widget _glass(BuildContext context, Widget child, {bool dark = false}) {
  final wc = _WaterColors.of(context);
  final reducedGlass = ReducedGlassScope.of(context);
  final radius = BorderRadius.circular(20);
  final isToast = dark;
  final bg = reducedGlass
      ? (isToast
            ? const Color(0xF01C1C1A)
            : (wc.dark ? const Color(0xEE222220) : const Color(0xF2FCFBF8)))
      : (isToast ? wc.toastBg : wc.glassBg);
  final border = isToast ? wc.toastBorder : wc.glassBorder;
  final inner = DecoratedBox(
    decoration: ShapeDecoration(
      color: bg,
      shape: RoundedSuperellipseBorder(
        borderRadius: radius,
        side: BorderSide(color: border, width: 0.8),
      ),
    ),
    child: child,
  );
  return DecoratedBox(
    decoration: ShapeDecoration(
      shape: RoundedSuperellipseBorder(borderRadius: radius),
      shadows: [
        BoxShadow(
          color: wc.glassShadow,
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: ClipPath(
      clipper: ShapeBorderClipper(
        shape: RoundedSuperellipseBorder(borderRadius: radius),
      ),
      child: reducedGlass
          ? inner
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: inner,
            ),
    ),
  );
}

class WaterCodePage extends StatefulWidget {
  const WaterCodePage({super.key});

  @override
  State<WaterCodePage> createState() => _WaterCodePageState();
}

class _WaterCodePageState extends State<WaterCodePage>
    with WidgetsBindingObserver {
  final _assist = const AssistBridge();
  WaterCodeState _state = const WaterCodeState(WaterStatus.loading);
  late final StreamSubscription<WaterCodeState> _subscription;
  Timer? _toastTimer;
  Timer? _actionTimer;
  Timer? _cooldownTimer;
  String? _pendingAction;
  int _seconds = 0;
  String? _toast;
  bool _menu = false;
  bool _waitingCapture = false;
  bool _waitingAssistSettings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscription = WaterCodeBridge.states.listen(
      _receive,
      onError: (_) => _receive(const WaterCodeState(WaterStatus.error)),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _toastTimer?.cancel();
    _actionTimer?.cancel();
    _cooldownTimer?.cancel();
    _subscription.cancel();
    WaterCodeBridge.stopSession();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_waitingAssistSettings) {
      _waitingAssistSettings = false;
      _notify('返回后可再次点击“无障碍一键获取”');
      return;
    }
    if (_waitingCapture) {
      _waitingCapture = false;
      _consumeCapturedLink();
    }
  }

  Future<void> _consumeCapturedLink() async {
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;
    try {
      final result = await _assist.consumeCapturedWaterLink(
        onlyIfPending: true,
      );
      if (!mounted) return;
      final msg = waterLinkCaptureMessage(result);
      if (msg != null) _notify(msg);
      if (result.saved) await _load(refresh: true);
    } on AssistException catch (e) {
      if (mounted) _notify(e.message);
    }
  }

  Future<void> _captureWaterLink() async {
    try {
      final status = await _assist.getStatus();
      if (!mounted) return;
      if (!status.accessibilityEnabled || !status.serviceConnected) {
        _waitingAssistSettings = true;
        final opened = await _assist.openAccessibilitySettings();
        if (!mounted) return;
        _notify(
          opened
              ? (status.accessibilityEnabled ? '无障碍服务未连接，请重新开启' : '请开启无障碍服务后返回')
              : '无法打开系统无障碍设置',
        );
        return;
      }
      final started = await _assist.startWaterLinkCapture();
      if (!mounted) return;
      if (started.status == 'started') {
        _waitingCapture = true;
        return;
      }
      if (started.status == 'accessibility_required' ||
          started.status == 'service_disconnected') {
        _waitingAssistSettings = true;
        await _assist.openAccessibilitySettings();
      }
      if (mounted) _notify(waterLinkStartErrorMessage(started.status));
    } on AssistException catch (e) {
      if (mounted) _notify(e.message);
    }
  }

  void _receive(WaterCodeState state, {bool fromUserLoad = false}) {
    if (!mounted) return;
    if (!fromUserLoad &&
        _pendingAction != null &&
        state.status == WaterStatus.loading) {
      return;
    }
    _actionTimer?.cancel();
    _cooldownTimer?.cancel();
    final endedJustNow =
        (_pendingAction == 'end' || _state.status == WaterStatus.active) &&
        (state.status == WaterStatus.ready ||
            state.status == WaterStatus.ended);
    final cooldown = endedJustNow
        ? (state.cooldownSeconds > 3 ? state.cooldownSeconds : 3)
        : state.cooldownSeconds;
    setState(() {
      _actionTimer = null;
      _pendingAction = null;
      _state = state;
      _seconds = cooldown;
    });
    // The native poll stops as soon as the code is available.
    if (_seconds > 0) {
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() => _seconds--);
        if (_seconds <= 0) timer.cancel();
      });
    }
  }

  Future<void> _load({bool refresh = false}) async {
    _receive(const WaterCodeState(WaterStatus.loading), fromUserLoad: true);
    final ok = refresh
        ? await WaterCodeBridge.refresh()
        : await WaterCodeBridge.startSession();
    if (!ok) _receive(const WaterCodeState(WaterStatus.error));
  }

  Future<void> _act(String action) async {
    if (_actionTimer != null) return;
    if (action == 'acquire' && _seconds > 0) return;
    setState(() {
      _pendingAction = action;
      _actionTimer = Timer(const Duration(seconds: 13), () {
        _receive(const WaterCodeState(WaterStatus.needManual));
      });
    });
    if (!await WaterCodeBridge.triggerAction(action) && _actionTimer != null) {
      _receive(const WaterCodeState(WaterStatus.needManual));
    }
  }

  void _notify(String text) {
    if (!mounted) return;
    _toastTimer?.cancel();
    setState(() => _toast = text);
    _toastTimer = Timer(const Duration(milliseconds: 1600), () {
      setState(() => _toast = null);
    });
  }

  Future<void> _copy() async {
    final code = _state.code;
    if (code == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: code));
      _notify('已复制');
    } on PlatformException {
      _notify('复制失败');
    }
  }

  Future<void> _copyDiagnostics() async {
    final text = await WaterCodeBridge.getDiagnostics();
    if (!mounted) return;
    if (text.isEmpty) {
      _notify('暂无脱敏诊断');
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: text));
      _notify('已复制脱敏诊断');
    } on PlatformException {
      _notify('复制失败');
    }
  }

  Future<void> _edit() async {
    final result = await _entry(context, editing: true);
    if (!mounted) return;
    if (result == _EntryResult.cleared) Navigator.pop(context);
    if (result == _EntryResult.saved) await _load();
  }

  Future<void> _raw() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!await WaterCodeBridge.openRawWebView(isDark: isDark)) {
      _notify('暂时无法打开原网页');
    }
  }

  Widget _actions(BuildContext context) {
    final wc = _WaterColors.of(context);
    final busy = _actionTimer != null;
    final seconds = _seconds;
    switch (_state.status) {
      case WaterStatus.loading:
        return _WaterActionButton(
          label: '获取用水码',
          onTap: null,
          haptic: false,
          dimOpacity: 0.78,
        );
      case WaterStatus.active:
        return Row(
          children: [
            Expanded(
              flex: 125,
              child: _button(
                context,
                seconds > 0 ? '重新获取 ${seconds}s' : '重新获取',
                busy || seconds > 0 ? null : () => _act('reacquire'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 100,
              child: _button(
                context,
                '立即结束',
                busy ? null : () => _act('end'),
                secondary: true,
              ),
            ),
          ],
        );
      case WaterStatus.ready:
      case WaterStatus.ended:
        return _button(
          context,
          seconds > 0 ? '获取用水码 ${seconds}s' : '获取用水码',
          busy || seconds > 0 ? null : () => _act('acquire'),
        );
      case WaterStatus.missingAuth:
        return _button(context, '更换链接', _edit);
      case WaterStatus.needManual:
      case WaterStatus.error:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _button(context, '重试', () => _load(refresh: true)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _button(context, '查看原网页', _raw, secondary: true),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _button(context, '更换链接', _edit, secondary: true),
                ),
              ],
            ),
            TextButton(
              onPressed: _copyDiagnostics,
              style: TextButton.styleFrom(
                foregroundColor: wc.sub,
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: const Text('复制脱敏诊断'),
            ),
          ],
        );
    }
  }

  Widget _capsule(BuildContext context) {
    final wc = _WaterColors.of(context);
    Widget item(IconData icon, String label, VoidCallback onTap) => Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 46,
          height: 36,
          child: Icon(icon, color: wc.ink, size: 22),
        ),
      ),
    );
    return _glass(
      context,
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          item(
            CupertinoIcons.ellipsis,
            '更多',
            () => setState(() => _menu = !_menu),
          ),
          Container(
            width: .7,
            height: 16,
            color: wc.ink.withValues(alpha: .14),
          ),
          item(CupertinoIcons.xmark, '关闭', () => Navigator.pop(context)),
        ],
      ),
    );
  }

  Widget _options(BuildContext context) {
    final wc = _WaterColors.of(context);
    Widget option(String title, VoidCallback run) => TextButton(
      style: TextButton.styleFrom(
        foregroundColor: wc.ink,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
      ),
      onPressed: () {
        setState(() => _menu = false);
        run();
      },
      child: Text(title),
    );
    return _glass(
      context,
      SizedBox(
        width: 164,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              option('刷新页面', () => _load(refresh: true)),
              option('查看原网页', _raw),
              option('更换链接', _edit),
              option('无障碍一键获取', _captureWaterLink),
              option('打开易校园', () async {
                if (!await _launchCampus()) _notify('暂时无法打开易校园');
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _layers(BuildContext context, Widget foreground) {
    final wc = _WaterColors.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
          Positioned.fill(
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: Opacity(
                  opacity: .01,
                  child: AndroidView(
                    viewType: 'renai_campus/water_background',
                    onPlatformViewCreated: (_) {
                      if (mounted) _load();
                    },
                  ),
                ),
              ),
            ),
          ),
        Positioned.fill(child: ColoredBox(color: wc.paper)),
        SafeArea(child: foreground),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final wc = _WaterColors.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: wc.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: wc.paper,
        resizeToAvoidBottomInset: false,
        body: _layers(
          context,
          PopScope(
            canPop: !_menu,
            onPopInvokedWithResult: (popped, _) {
              if (!popped && _menu) setState(() => _menu = false);
            },
            child: Stack(
              children: [
                Positioned.fill(
                  top: 70,
                  child: LayoutBuilder(
                    builder: (_, constraints) {
                      return SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: 440,
                              minHeight: constraints.maxHeight,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  height: (constraints.maxHeight * .10).clamp(
                                    16,
                                    84,
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _WaterCard(state: _state, copy: _copy),
                                    const SizedBox(height: 20),
                                    _actions(context),
                                  ],
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    0,
                                    42,
                                    0,
                                    26,
                                  ),
                                  child: Text(
                                    '水机输入 6 位码后按 # 确认',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: wc.footer,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (_menu) ...[
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _menu = false),
                    ),
                  ),
                  Positioned(
                    top: 64,
                    right: 20,
                    bottom: 8,
                    child: Align(
                      alignment: Alignment.topRight,
                      child: _options(context),
                    ),
                  ),
                ],
                Positioned(top: 16, right: 20, child: _capsule(context)),
                if (_toast != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 90,
                    child: IgnorePointer(
                      child: Center(
                        child: _glass(
                          context,
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
                            child: Text(
                              _toast!,
                              style: TextStyle(fontSize: 14, color: wc.toastFg),
                            ),
                          ),
                          dark: true,
                        ),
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
