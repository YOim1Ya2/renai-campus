import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/app_state.dart';
import '../../core/ui/ascii_dither_header.dart';
import 'login_page_style.dart';

/// Official portal login only. Credentials are entered exclusively in the
/// school page; this app extracts the resulting CookieManager snapshot.
class TjracLoginScreen extends StatefulWidget {
  const TjracLoginScreen({
    super.key,
    required this.state,
    this.onSignedIn,
    this.showBack = false,
  });
  final AppState state;
  final VoidCallback? onSignedIn;
  final bool showBack;

  @override
  State<TjracLoginScreen> createState() => _TjracLoginScreenState();
}

class _TjracLoginScreenState extends State<TjracLoginScreen> {
  static const _channel = MethodChannel('newclass/native');
  static const _portal = 'http://jwgl.tjrac.edu.cn';
  late final WebViewController _web;
  bool _capturing = false;
  bool _webReady = false;
  int _generation = 0;
  bool _original = false;
  bool _busy = true;
  bool _compatible = false;
  Timer? _timeout;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(_paper)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) => _start(),
          onPageFinished: (url) {
            if (url.contains('/xtgl/index_initMenu.html')) _capture();
            _finish(url);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) _fallback();
          },
        ),
      );
    _prepareWebView();
  }

  Future<void> _prepareWebView() async {
    try {
      await _channel.invokeMethod('clearCookies');
    } catch (_) {
      // Continue to load the official page even if cleanup is unavailable.
    }
    if (!mounted) return;
    _webReady = true;
    _start();
    try {
      await _web.loadRequest(Uri.parse(_portal));
    } catch (_) {
      _fallback();
      _notice('教务页面加载失败，请检查网络后重试');
    }
  }

  Future<void> _capture() async {
    if (_capturing) return;
    _capturing = true;
    try {
      final raw = await _channel.invokeMethod<String>('getCookies', {
        'url': _portal,
      });
      final ok = await widget.state.saveSessionCookies(raw ?? '');
      if (!mounted) return;
      if (ok) {
        final onSignedIn = widget.onSignedIn;
        if (onSignedIn != null) {
          onSignedIn();
        } else {
          Navigator.of(context).pop(true);
        }
      } else {
        _notice('尚未检测到完整登录会话，请完成官方登录（或等待页面跳转）后重试');
      }
    } catch (_) {
      if (mounted) _notice('读取登录会话失败，请确认已进入教务系统首页后重试');
    } finally {
      _capturing = false;
    }
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _start() {
    if (!mounted) return;
    _generation++;
    setState(() => _busy = true);
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 12), _fallback);
  }

  void _fallback() {
    if (!mounted) return;
    _generation++;
    _timeout?.cancel();
    setState(() {
      _original = true;
      _compatible = false;
      _busy = false;
    });
  }

  Future<void> _finish(String url) async {
    if (!mounted) return;
    if (!LoginPageStyle.supports(url)) {
      _fallback();
      return;
    }
    await _setMode(_original);
  }

  Future<void> _setMode(bool original) async {
    final generation = ++_generation;
    _timeout?.cancel();
    setState(() => _busy = true);
    try {
      final result = await _web
          .runJavaScriptReturningResult(
            original ? LoginPageStyle.restore : LoginPageStyle.apply,
          )
          .timeout(const Duration(seconds: 3));
      if (!mounted || generation != _generation) return;
      if (original && result != true && result != 'true') {
        _fallback();
        return;
      }
      final layout = LoginLayout.parse(result);
      setState(() {
        _compatible = original || layout != LoginLayout.original;
        _original = original || !_compatible;
        _busy = false;
      });
    } catch (_) {
      if (generation == _generation) _fallback();
    }
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LoginView(
    showBack: widget.showBack,
    original: _original,
    loading: _busy || !_webReady,
    canSwitch: _compatible,
    onSwitch: () => _setMode(!_original),
    onSync: _capturing ? null : _capture,
    portal: _webReady
        ? WebViewWidget(controller: _web)
        : const SizedBox.expand(),
  );
}

const _paper = Color(0xFFF6F5F0);
const _ink = Color(0xFF181816);
const _muted = Color(0xFF6E6C66);
const _duration = Duration(milliseconds: 220);

class LoginView extends StatelessWidget {
  const LoginView({
    super.key,
    this.showBack = false,
    required this.original,
    required this.loading,
    required this.canSwitch,
    required this.onSwitch,
    required this.onSync,
    required this.portal,
  });

  final bool showBack;
  final bool original;
  final bool loading;
  final bool canSwitch;
  final VoidCallback onSwitch;
  final VoidCallback? onSync;
  final Widget portal;

  @override
  Widget build(BuildContext context) {
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final collapse =
        typing || original || MediaQuery.sizeOf(context).height < 520;
    final switchButton = TextButton(
      onPressed: loading ? null : onSwitch,
      style: TextButton.styleFrom(foregroundColor: _muted),
      child: Text(original ? '返回精简登录' : '切换网页登录'),
    );

    return Scaffold(
      backgroundColor: _paper,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 48,
              child: Row(
                children: [
                  if (showBack)
                    const BackButton(color: _ink)
                  else
                    const SizedBox(width: 24),
                  const Expanded(
                    child: Text(
                      '天津仁爱学院 · 教务登录',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: _muted, fontSize: 13),
                    ),
                  ),
                  if (original && canSwitch) switchButton,
                ],
              ),
            ),
            if (original && !canSwitch && !loading && !typing)
              const Text(
                '已切换到原网页，请按页面提示操作',
                style: TextStyle(color: _muted, fontSize: 12),
              )
            else
              const SizedBox.shrink(),
            Expanded(
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final height = (bounds.maxHeight - 325).clamp(0.0, 370.0);
                  return Column(
                    children: [
                      // Bound even the first animation frame on a short viewport.
                      if (bounds.maxHeight >= 250)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: bounds.maxHeight - 130,
                          ),
                          child: _LoginHeader(
                            hidden: collapse || height < 120,
                            height: height,
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            portal,
                            if (loading)
                              const ColoredBox(
                                color: _paper,
                                child: Center(
                                  child: SizedBox.square(
                                    dimension: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: _ink,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (!typing || MediaQuery.sizeOf(context).height > 500)
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  if (!original && canSwitch) switchButton,
                  TextButton(
                    key: const ValueKey('manual_login_sync'),
                    onPressed: onSync,
                    style: TextButton.styleFrom(foregroundColor: _muted),
                    child: const Text(
                      '已登录？点此手动同步',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _LoginHeader extends StatelessWidget {
  const _LoginHeader({required this.hidden, required this.height});
  final bool hidden;
  final double height;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: _duration,
    curve: Curves.easeOutCubic,
    alignment: Alignment.topCenter,
    child: AnimatedOpacity(
      opacity: hidden ? 0 : 1,
      duration: _duration,
      curve: Curves.easeOutCubic,
      child: Align(
        heightFactor: hidden ? 0 : 1,
        alignment: Alignment.topCenter,
        child: SizedBox(
          height: height.clamp(120.0, 370.0),
          width: double.infinity,
          child: TickerMode(
            enabled: !hidden,
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: AsciiDitherHeader()),
                Padding(
                  padding: EdgeInsets.fromLTRB(24, 4, 24, 12),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '仁爱校园',
                          style: TextStyle(
                            color: _ink,
                            fontFamily: 'serif',
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          '使用教务系统账号登录',
                          style: TextStyle(fontSize: 15, color: _muted),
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
    ),
  );
}
