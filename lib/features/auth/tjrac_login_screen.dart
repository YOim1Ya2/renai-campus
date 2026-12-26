import 'dart:async';
import 'dart:math' as math;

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
  bool _isDark = false;
  Color? _appliedBg;
  Timer? _timeout;

  Color _paperFor(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (theme.brightness == Brightness.dark) {
      return colors.surface.computeLuminance() < 0.08
          ? colors.surface
          : const Color(0xFF141413);
    }
    return colors.surface.computeLuminance() > 0.85
        ? colors.surface
        : const Color(0xFFF6F5F0);
  }

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = _paperFor(context);
    final themeChanged = _appliedBg != null && _isDark != dark;
    _isDark = dark;
    if (_appliedBg != bg) {
      _appliedBg = bg;
      unawaited(_web.setBackgroundColor(bg));
    }
    if (themeChanged && _webReady && !_original && _compatible) {
      unawaited(_reapplyStyle());
    }
  }

  Future<void> _reapplyStyle() async {
    try {
      await _web.runJavaScript(LoginPageStyle.restore);
      await _setMode(false);
    } catch (_) {
      _fallback();
    }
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
            original
                ? LoginPageStyle.restore
                : LoginPageStyle.script(dark: _isDark),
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

const _duration = Duration(milliseconds: 220);

class _LoginColors {
  const _LoginColors({
    required this.dark,
    required this.paper,
    required this.ink,
    required this.muted,
  });

  final bool dark;
  final Color paper;
  final Color ink;
  final Color muted;

  factory _LoginColors.of(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    if (dark) {
      final paper = colors.surface.computeLuminance() < 0.08
          ? colors.surface
          : const Color(0xFF141413);
      return _LoginColors(
        dark: true,
        paper: paper,
        ink: colors.onSurface.computeLuminance() > 0.5
            ? colors.onSurface
            : const Color(0xFFF5F4EF),
        muted: colors.onSurfaceVariant.computeLuminance() > 0.2
            ? colors.onSurfaceVariant
            : const Color(0xFF9E9B94),
      );
    }
    return _LoginColors(
      dark: false,
      paper: colors.surface.computeLuminance() > 0.85
          ? colors.surface
          : const Color(0xFFF6F5F0),
      ink: const Color(0xFF181816),
      muted: const Color(0xFF6E6C66),
    );
  }
}

class LoginView extends StatefulWidget {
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
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _collapseCtrl = AnimationController(
    vsync: this,
    duration: _duration,
  );
  late final CurvedAnimation _collapseCurve = CurvedAnimation(
    parent: _collapseCtrl,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeOutCubic,
  );
  late final Animation<double> _headerOpacity = ReverseAnimation(
    _collapseCurve,
  );
  bool _initialized = false;
  bool _collapsed = false;

  @override
  void dispose() {
    _collapseCurve.dispose();
    _collapseCtrl.dispose();
    super.dispose();
  }

  void _syncCollapse(bool target, {required bool reduced}) {
    if (!_initialized) {
      _initialized = true;
      _collapsed = target;
      _collapseCtrl.value = target ? 1.0 : 0.0;
      return;
    }
    if (_collapsed == target) return;
    _collapsed = target;
    if (reduced) {
      _collapseCtrl.value = target ? 1.0 : 0.0;
    } else if (target) {
      _collapseCtrl.forward();
    } else {
      _collapseCtrl.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lc = _LoginColors.of(context);
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final typing = viewInsetsBottom > 0;
    final showBottomBar = !typing || screenHeight > 500;
    final showNotice =
        widget.original && !widget.canSwitch && !widget.loading && !typing;
    final switchButton = TextButton(
      onPressed: widget.loading ? null : widget.onSwitch,
      style: TextButton.styleFrom(foregroundColor: lc.muted),
      child: Text(widget.original ? '返回精简登录' : '切换网页登录'),
    );

    final bottomBar = Wrap(
      alignment: WrapAlignment.center,
      children: [
        if (!widget.original && widget.canSwitch) switchButton,
        TextButton(
          key: const ValueKey('manual_login_sync'),
          onPressed: widget.onSync,
          style: TextButton.styleFrom(foregroundColor: lc.muted),
          child: const Text('已登录？点此手动同步', style: TextStyle(fontSize: 12)),
        ),
      ],
    );

    final portalLayer = Stack(
      fit: StackFit.expand,
      children: [
        widget.portal,
        if (widget.loading)
          ColoredBox(
            color: lc.paper,
            child: Center(
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: lc.ink,
                ),
              ),
            ),
          ),
      ],
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: lc.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: lc.paper,
        // Keep the root viewport height stable during IME animations so the
        // native Android WebView and AsciiDitherHeader never reallocate or
        // repaint on every keyboard frame.
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 48,
                child: Row(
                  children: [
                    if (widget.showBack)
                      BackButton(color: lc.ink)
                    else
                      const SizedBox(width: 24),
                    Expanded(
                      child: Text(
                        '天津仁爱学院 · 教务登录',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: lc.muted, fontSize: 13),
                      ),
                    ),
                    if (widget.original && widget.canSwitch) switchButton,
                  ],
                ),
              ),
              if (showNotice)
                Text(
                  '已切换到原网页，请按页面提示操作',
                  style: TextStyle(color: lc.muted, fontSize: 12),
                )
              else
                const SizedBox.shrink(),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    const bottomBarHeight = 48.0;
                    final fullWithoutKeyboard = math.max(
                      0.0,
                      bounds.maxHeight - bottomBarHeight,
                    );
                    final expandedHeaderHeight =
                        (fullWithoutKeyboard - 325.0).clamp(0.0, 370.0);
                    final hasHeader =
                        fullWithoutKeyboard >= 250.0 &&
                        expandedHeaderHeight >= 120.0;
                    final headerHeight = hasHeader ? expandedHeaderHeight : 0.0;
                    final collapse =
                        typing ||
                        widget.original ||
                        screenHeight < 520 ||
                        !hasHeader;
                    _syncCollapse(collapse, reduced: reduced);

                    final availableAboveKeyboard = math.max(
                      0.0,
                      bounds.maxHeight -
                          viewInsetsBottom -
                          (showBottomBar ? bottomBarHeight : 0.0),
                    );
                    final basePortalHeight = math.max(
                      0.0,
                      fullWithoutKeyboard - headerHeight,
                    );
                    final double portalHeight;
                    if (widget.original) {
                      portalHeight = availableAboveKeyboard;
                    } else if (typing) {
                      portalHeight = math.min(
                        basePortalHeight,
                        availableAboveKeyboard,
                      );
                    } else {
                      portalHeight = basePortalHeight;
                    }

                    final headerChild = hasHeader
                        ? RepaintBoundary(
                            child: _LoginHeaderContent(
                              height: headerHeight,
                              ink: lc.ink,
                              muted: lc.muted,
                              animateArtwork: !collapse,
                            ),
                          )
                        : null;

                    return ClipRect(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CustomSingleChildLayout(
                              delegate: _SlideYLayoutDelegate(
                                animation: _collapseCurve,
                                childHeight: portalHeight,
                                startY: headerHeight,
                                endY: 0.0,
                              ),
                              child: portalLayer,
                            ),
                          ),
                          if (headerChild != null)
                            Positioned.fill(
                              child: CustomSingleChildLayout(
                                delegate: _SlideYLayoutDelegate(
                                  animation: _collapseCurve,
                                  childHeight: headerHeight,
                                  startY: 0.0,
                                  endY: -headerHeight,
                                ),
                                child: IgnorePointer(
                                  ignoring: collapse,
                                  child: FadeTransition(
                                    opacity: _headerOpacity,
                                    child: headerChild,
                                  ),
                                ),
                              ),
                            ),
                          if (showBottomBar)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: viewInsetsBottom,
                              child: bottomBar,
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SlideYLayoutDelegate extends SingleChildLayoutDelegate {
  _SlideYLayoutDelegate({
    required this.animation,
    required this.childHeight,
    required this.startY,
    required this.endY,
  }) : super(relayout: animation);

  final Animation<double> animation;
  final double childHeight;
  final double startY;
  final double endY;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tightFor(
        width: constraints.maxWidth,
        height: childHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final t = animation.value;
    return Offset(0, startY + (endY - startY) * t);
  }

  @override
  bool shouldRelayout(_SlideYLayoutDelegate oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.childHeight != childHeight ||
      oldDelegate.startY != startY ||
      oldDelegate.endY != endY;
}

class _LoginHeaderContent extends StatelessWidget {
  const _LoginHeaderContent({
    required this.height,
    required this.ink,
    required this.muted,
    required this.animateArtwork,
  });

  final double height;
  final Color ink;
  final Color muted;
  final bool animateArtwork;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: TickerMode(
      enabled: animateArtwork,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Expanded(child: AsciiDitherHeader()),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '仁爱校园',
                    style: TextStyle(
                      color: ink,
                      fontFamily: 'serif',
                      fontSize: 34,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '使用教务系统账号登录',
                    style: TextStyle(fontSize: 15, color: muted),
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
