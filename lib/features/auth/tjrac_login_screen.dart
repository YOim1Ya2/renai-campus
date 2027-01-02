import 'dart:math' as math;

import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart' show EagerGestureRecognizer;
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
  const TjracLoginScreen({super.key, required this.state});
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

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(_paper)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (url) {
          if (url.contains('/xtgl/index_initMenu.html')) _capture();
          stylePortalLogin(_web, url);
        },
        onWebResourceError: (_) {},
      ));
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
        Navigator.of(context).pop(true);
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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => PortalLoginView(
    capturing: _capturing,
    onSync: _capture,
    portal: _webReady
        ? WebViewWidget(
            controller: _web,
            // Drags inside the portal must scroll the school page, even if the
            // surrounding Flutter content also scrolls on a small screen.
            gestureRecognizers: const {
              Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new),
            },
          )
        : const Center(
            child: CircularProgressIndicator(color: _ink, strokeWidth: 2),
          ),
  );
}

/// Native chrome around the school's WebView. Keep the portal in the same slot
/// when the keyboard opens so that the platform view retains its focus.
class PortalLoginView extends StatelessWidget {
  const PortalLoginView({
    super.key,
    required this.portal,
    required this.capturing,
    required this.onSync,
  });

  final Widget portal;
  final bool capturing;
  final VoidCallback onSync;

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
              final compact = typing || bounds.maxHeight < 480;
              final height = bounds.maxHeight;
              final artHeight = math.min(
                math.min(bounds.maxWidth * .91, height * .43),
                math.max(108.0, height - 450),
              );
              final inset = math.max(24.0, (bounds.maxWidth - 520) / 2);
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: height),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _LoginHeading(
                          compact: compact,
                          artHeight: artHeight,
                          inset: inset,
                        ),
                        Expanded(
                          // A bounded intrinsic height avoids measuring the native view.
                          child: SizedBox(
                            height: compact ? 120 : 224,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: compact ? 0 : inset,
                              ),
                              child: Semantics(
                                label: '教务登录（官方页面）',
                                container: true,
                                child: portal,
                              ),
                            ),
                          ),
                        ),
                        TextButton.icon(
                          key: const ValueKey('manual_login_sync'),
                          onPressed: capturing ? null : onSync,
                          style: TextButton.styleFrom(
                            foregroundColor: _ink,
                            disabledForegroundColor: _muted,
                          ),
                          icon: const Icon(Icons.sync_rounded, size: 17),
                          label: Text(capturing ? '正在同步登录状态…' : '已登录？点此手动同步'),
                        ),
                        if (!compact)
                          Padding(
                            padding: EdgeInsets.fromLTRB(inset, 2, inset, 12),
                            child: const Column(
                              children: [
                                Text(
                                  '学校官方页面负责验证学号和密码；本应用不收集、不保存账号和密码，仅保留登录后的会话 Cookie。',
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.5,
                                    color: _muted,
                                  ),
                                ),
                                SizedBox(height: 16),
                                Text(
                                  '天津仁爱学院',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _muted,
                                    letterSpacing: 1.2,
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
    required this.artHeight,
    required this.inset,
  });

  final bool compact;
  final double artHeight;
  final double inset;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.topLeft,
    children: [
      if (compact)
        const SizedBox(
          height: 48,
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 52),
              child: Text(
                '教务登录（官方页面）',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: _ink, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        )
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
      if (Navigator.canPop(context))
        const Positioned(top: 0, left: 6, child: BackButton(color: _ink)),
    ],
  );
}
