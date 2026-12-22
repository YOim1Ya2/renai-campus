import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/app_state.dart';
import '../../core/ui/ascii_dither_header.dart';
import 'portal_login_style.dart';

const _paper = Color(0xFFF6F5F0);
const _ink = Color(0xFF181816);
const _muted = Color(0xFF6E6C66);

/// Official portal login only. Credentials are entered exclusively in the
/// school page; this app extracts the resulting CookieManager snapshot.
class TjracLoginScreen extends StatefulWidget {
  const TjracLoginScreen({
    super.key,
    required this.state,
    this.onSignedIn,
    this.showBack = false,
  });
  final VoidCallback? onSignedIn;
  final bool showBack;
  final AppState state;

  @override
  State<TjracLoginScreen> createState() => _TjracLoginScreenState();
}

class _TjracLoginScreenState extends State<TjracLoginScreen> {
  static const _channel = MethodChannel('newclass/native');
  static const _portal = 'http://jwgl.tjrac.edu.cn';
  late final WebViewController _web;
  bool _capturing = false;
  bool _webReady = false;
  bool _visible = false;
  int _navigation = 0;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..setVerticalScrollBarEnabled(false)
      ..setHorizontalScrollBarEnabled(false)
      ..setOverScrollMode(WebViewOverScrollMode.never)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            _navigation++;
            if (mounted && _visible) setState(() => _visible = false);
          },
          onPageFinished: (url) async {
            if (!mounted) return;
            final navigation = _navigation;
            if (url.contains('/xtgl/index_initMenu.html')) _capture();
            await stylePortalLogin(_web, url);
            if (mounted && navigation == _navigation) {
              setState(() => _visible = true);
            }
          },
          onWebResourceError: (error) {
            if (mounted && error.isForMainFrame == true) {
              setState(() => _visible = true);
            }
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
    setState(() => _webReady = true);
    await _web.loadRequest(Uri.parse(_portal));
  }

  Future<void> _capture() async {
    if (_capturing) return;
    _capturing = true;
    try {
      final raw = await _channel.invokeMethod<String>('getCookies', {'url': _portal});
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

  @override
  Widget build(BuildContext context) => PortalLoginView(
    capturing: _capturing,
    onSync: _capture,
    showBack: widget.showBack,
    ready: _webReady && _visible,
    portal: _webReady
        ? WebViewWidget(controller: _web)
        : const SizedBox.shrink(),
  );
}

/// Keep the platform view in the same slot when the keyboard changes height.
class PortalLoginView extends StatelessWidget {
  const PortalLoginView({
    super.key,
    required this.portal,
    required this.capturing,
    required this.onSync,
    this.showBack = false,
    this.ready = true,
  });

  final Widget portal;
  final bool capturing;
  final VoidCallback onSync;
  final bool showBack;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _paper,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, bounds) {
              // Reserve the form first, including its optional captcha row.
              final h = bounds.maxHeight;
              final compact = typing || h < 480;
              final inset = math.max(24.0, (bounds.maxWidth - 520) / 2);
              final artHeight = math.min(
                math.min(bounds.maxWidth * .91, h * .43),
                math.max(0.0, h - 446),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _LoginHeading(
                    compact: compact,
                    showBack: showBack,
                    artHeight: artHeight,
                    inset: inset,
                  ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: inset),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedOpacity(
                            opacity: ready ? 1 : 0,
                            duration: ready
                                ? const Duration(milliseconds: 220)
                                : Duration.zero,
                            child: IgnorePointer(
                              ignoring: !ready,
                              child: Semantics(
                                label: '教务登录（官方页面）',
                                container: true,
                                child: portal,
                              ),
                            ),
                          ),
                          if (!ready)
                            const Center(
                              child: SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  color: _muted,
                                  strokeWidth: 1.5,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Center(
                    child: TextButton(
                      key: const ValueKey('manual_login_sync'),
                      onPressed: capturing ? null : onSync,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF9E9B93),
                        disabledForegroundColor: const Color(0xFF9E9B93),
                        textStyle: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                            ),
                        minimumSize: const Size(48, 44),
                      ),
                      child: Text(capturing ? '正在同步登录状态…' : '已登录？点此手动同步'),
                    ),
                  ),
                  if (!compact)
                    const Padding(
                      padding: EdgeInsets.only(top: 10, bottom: 14),
                      child: Text(
                        '天津仁爱学院',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: _muted,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _LoginHeading extends StatelessWidget {
  const _LoginHeading({
    required this.compact,
    required this.showBack,
    required this.artHeight,
    required this.inset,
  });

  final bool compact;
  final bool showBack;
  final double artHeight;
  final double inset;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.topLeft,
    children: [
      if (compact)
        SizedBox(height: showBack ? 48 : 0)
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: artHeight, child: const AsciiDitherHeader()),
            Padding(
              padding: EdgeInsets.fromLTRB(inset, 14, inset, 18),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '仁爱校园',
                    style: TextStyle(
                      color: _ink,
                      fontFamily: 'serif',
                      fontSize: 34,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 5),
                  Text(
                    '使用教务系统账号登录',
                    style: TextStyle(color: _muted, fontSize: 15, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      if (showBack)
        const Positioned(top: 0, left: 6, child: BackButton(color: _ink)),
    ],
  );
}
