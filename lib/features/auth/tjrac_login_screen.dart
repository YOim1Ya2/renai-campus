import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/app_state.dart';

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
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (url) {
          if (url.contains('/xtgl/index_initMenu.html')) _capture();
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
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('教务登录（官方页面）')),
      body: Column(
        children: [
          Material(
            color: colors.primaryContainer,
            child: Column(
              children: [
                InkWell(
                  key: const ValueKey('manual_login_sync'),
                  onTap: _capturing ? null : _capture,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.sync_rounded, color: colors.onPrimaryContainer, size: 20),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _capturing ? '正在同步登录状态…' : '已登录？点此手动同步',
                            style: TextStyle(color: colors.onPrimaryContainer, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Text(
                    '学校官方页面负责验证学号和密码；本应用不收集、不保存账号和密码，仅保留登录后的会话 Cookie。',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onPrimaryContainer),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _webReady
                ? WebViewWidget(controller: _web)
                : const Center(child: CircularProgressIndicator()),
          ),
        ],
      ),
    );
  }
}
