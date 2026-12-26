import 'dart:async';
import 'dart:math' show Random;
import 'dart:ui' show ImageFilter;

// This project uses the SDK Material library and has no material_ui dependency.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/platform/assist_bridge.dart';
import '../../core/platform/external_app_launcher.dart';
import 'water_code.dart';

part 'water_code_entry_sheet.dart';
part 'water_code_card.dart';

const _paper = Color(0xfff7f5f0);
const _card = Color(0xfffdfbf7);
const _ink = Color(0xff1b1a18);
const _sub = Color(0xff6e6a63);
const _soft = Color(0xff9e988e);
const _blue = Color(0xff2a7bf6);
const _line = Color(0xffeae5dc);
const _warning = Color(0xffd95338);

Future<bool> _launchCampus() async =>
    await const MethodChannelExternalAppLauncher().launchPackage(
      yixiaoyuanPackageName,
    ) ==
    LaunchResult.launched;

/// Returns false only when the host predates the WebView module.
Future<bool> openWaterCode(BuildContext context) async {
  String? saved;
  try {
    saved = await WaterCodeBridge.getSavedUrl();
  } on MissingPluginException {
    return false;
  } on PlatformException {
    saved = null;
  }
  if (!context.mounted) return true;
  if (!isWaterUrl(saved) && await _entry(context) != _EntryResult.saved) {
    return true;
  }
  if (context.mounted) {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const WaterCodePage()),
    );
  }
  return true;
}

Widget _button(
  String label,
  VoidCallback? onTap, {
  bool secondary = false,
}) => FilledButton(
  onPressed: onTap,
  style: FilledButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    minimumSize: const Size(0, 52),
    backgroundColor: secondary ? _card : _blue,
    foregroundColor: secondary ? _ink : Colors.white,
    disabledBackgroundColor: secondary ? _card : _blue.withValues(alpha: .14),
    disabledForegroundColor: secondary ? _soft : _blue.withValues(alpha: .72),
    side: secondary ? const BorderSide(color: _line) : BorderSide.none,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
    textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
  ),
  child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
);

Widget _glass(Widget child, {bool dark = false}) {
  final radius = BorderRadius.circular(20);
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: radius,
      boxShadow: const [
        BoxShadow(
          color: Color(0x0e261d0e),
          blurRadius: 16,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: dark
                ? _ink.withValues(alpha: .85)
                : _card.withValues(alpha: .72),
            borderRadius: radius,
            border: Border.all(
              color: Colors.white.withValues(alpha: .8),
              width: .8,
            ),
          ),
          child: child,
        ),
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
              ? (status.accessibilityEnabled
                    ? '无障碍服务未连接，请重新开启'
                    : '请开启无障碍服务后返回')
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

  void _receive(WaterCodeState state) {
    if (!mounted) return;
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
    _receive(const WaterCodeState(WaterStatus.loading));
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
    if (!await WaterCodeBridge.openRawWebView()) _notify('暂时无法打开原网页');
  }

  Widget _actions() {
    final busy = _actionTimer != null;
    final seconds = _seconds;
    switch (_state.status) {
      case WaterStatus.loading:
        return const SizedBox(height: 52);
      case WaterStatus.active:
        return Row(
          children: [
            Expanded(
              flex: 125,
              child: _button(
                seconds > 0 ? '重新获取 ${seconds}s' : '重新获取',
                busy || seconds > 0 ? null : () => _act('reacquire'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 100,
              child: _button(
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
          seconds > 0 ? '获取用水码 ${seconds}s' : '获取用水码',
          busy || seconds > 0 ? null : () => _act('acquire'),
        );
      case WaterStatus.missingAuth:
        return _button('更换链接', _edit);
      case WaterStatus.needManual:
      case WaterStatus.error:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _button('重试', () => _load(refresh: true)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _button('查看原网页', _raw, secondary: true)),
                const SizedBox(width: 12),
                Expanded(child: _button('更换链接', _edit, secondary: true)),
              ],
            ),
            TextButton(
              onPressed: _copyDiagnostics,
              style: TextButton.styleFrom(
                foregroundColor: _sub,
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: const Text('复制脱敏诊断'),
            ),
          ],
        );
    }
  }

  Widget _capsule() {
    Widget item(IconData icon, String label, VoidCallback onTap) => Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 46,
          height: 36,
          child: Icon(icon, color: _ink, size: 22),
        ),
      ),
    );
    return _glass(
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          item(Icons.more_horiz, '更多', () => setState(() => _menu = !_menu)),
          Container(width: .7, height: 16, color: _ink.withValues(alpha: .14)),
          item(Icons.close, '关闭', () => Navigator.pop(context)),
        ],
      ),
    );
  }

  Widget _options() {
    Widget option(String title, VoidCallback run) => TextButton(
      style: TextButton.styleFrom(
        foregroundColor: _ink,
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

  Widget _layers(Widget foreground) => Stack(
    fit: StackFit.expand,
    children: [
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
      const Positioned.fill(child: ColoredBox(color: _paper)),
      SafeArea(child: foreground),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final loading =
        _state.status == WaterStatus.loading || _actionTimer != null;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _paper,
        body: _layers(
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
                                    _actions(),
                                  ],
                                ),
                                const Padding(
                                  padding: EdgeInsets.fromLTRB(0, 42, 0, 26),
                                  child: Text(
                                    '水机输入 6 位码后按 # 确认',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Color(0xffa39d93),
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
                      child: _options(),
                    ),
                  ),
                ],
                Positioned(top: 16, right: 20, child: _capsule()),
                if (_toast != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 90,
                    child: IgnorePointer(
                      child: Center(
                        child: _glass(
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
                            child: Text(
                              _toast!,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          dark: true,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: loading
                        ? const LinearProgressIndicator(
                            minHeight: 2.5,
                            color: _blue,
                            backgroundColor: Colors.transparent,
                          )
                        : const SizedBox.shrink(),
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
