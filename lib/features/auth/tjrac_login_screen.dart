import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/app_state.dart';
import '../../core/ui/ascii_dither_header.dart';
import '../../core/ui/dot_matrix_loader.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../data/jwxt_credential_store.dart';
import '../../theme/palette.dart';
import 'jwxt_login_autofill.dart';
import 'login_page_style.dart';

/// Official portal login only. Credentials are entered exclusively in the
/// school page; this app extracts the resulting CookieManager snapshot.
class TjracLoginScreen extends StatefulWidget {
  const TjracLoginScreen({
    super.key,
    required this.state,
    this.credentialStore,
    this.onSignedIn,
    this.showBack = false,
    this.showWelcome = false,
  });
  final AppState state;
  final JwxtCredentialStore? credentialStore;
  final VoidCallback? onSignedIn;
  final bool showBack;
  final bool showWelcome;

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
  bool _userChoseOriginal = false;
  bool _busy = true;
  bool _compatible = false;
  bool _isDark = false;
  int? _lastDiagCode;
  Color? _appliedBg;
  double _appliedKbPadding = 0.0;
  Timer? _timeout;
  Timer? _retryTimer;

  String _currentUrl = '';
  bool _portalReady = false;
  late bool _welcoming = widget.showWelcome;
  bool _rememberPassword = true;
  bool _credentialsLoaded = false;
  String? _savedStudentId;
  String? _savedPassword;
  String? _pendingStudentId;
  String? _pendingPassword;
  bool _userEditedCredentials = false;
  bool _autofilledForLoad = false;
  bool _pendingFocusCaptchaOnEnter = false;
  String? _lastHandledErrorSignature;

  JwxtCredentialStore get _credentialStore =>
      widget.credentialStore ?? widget.state.credentialStore;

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
        : WarmPaper.paper;
  }

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            _currentUrl = url;
            _start();
          },
          onPageFinished: (url) {
            _currentUrl = url;
            if (url.contains('/xtgl/index_initMenu.html')) _capture();
            _finish(url);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) _fallback();
          },
        ),
      );
    unawaited(_registerFormChannel());
    unawaited(_loadSavedCredentials());
    _prepareWebView();
  }

  Future<void> _registerFormChannel() async {
    try {
      await _web.addJavaScriptChannel(
        JwxtLoginAutofill.jsChannelName,
        onMessageReceived: _onFormChannelMessage,
      );
    } catch (_) {
      // Widget test WebView platform stubs may not implement JS channels.
    }
  }

  Future<void> _loadSavedCredentials() async {
    final loaded = await _credentialStore.loadCredentials();
    if (!mounted) return;
    setState(() {
      _rememberPassword = loaded.rememberPassword;
      _savedStudentId = loaded.studentId;
      _savedPassword = loaded.password;
      _credentialsLoaded = true;
    });
    if (_portalReady && !_busy && LoginPageStyle.supports(_currentUrl)) {
      unawaited(_syncFormWithCredentials());
    }
  }

  void _onFormChannelMessage(JavaScriptMessage message) {
    if (!mounted) return;
    final Object? decoded;
    try {
      decoded = jsonDecode(message.message);
    } catch (_) {
      return;
    }
    if (decoded is! Map) return;
    final type = decoded['type'];
    if (type == 'input') {
      final rawStudentId = decoded['studentId'] is String
          ? (decoded['studentId'] as String).trim()
          : '';
      final rawPassword = decoded['password'] is String
          ? decoded['password'] as String
          : '';
      _userEditedCredentials = true;
      if (_savedStudentId != null &&
          rawStudentId.isNotEmpty &&
          rawStudentId != _savedStudentId) {
        // User manually switched to a different student ID: never reuse the old password.
        _savedPassword = null;
      }
      _pendingStudentId = rawStudentId.isEmpty ? null : rawStudentId;
      _pendingPassword = rawPassword.isEmpty ? null : rawPassword;
    } else if (type == 'submit') {
      final rawStudentId = decoded['studentId'] is String
          ? (decoded['studentId'] as String).trim()
          : '';
      final rawPassword = decoded['password'] is String
          ? decoded['password'] as String
          : '';
      if (rawStudentId.isNotEmpty) _pendingStudentId = rawStudentId;
      if (rawPassword.isNotEmpty) _pendingPassword = rawPassword;
    } else if (type == 'error') {
      final text = decoded['message'] is String
          ? (decoded['message'] as String).trim()
          : '';
      unawaited(_handleDetectedLoginError(text, fromPageLoad: false));
    }
  }

  void _onRememberPasswordChanged(bool value) {
    if (_rememberPassword == value) return;
    setState(() => _rememberPassword = value);
    if (!value) {
      _savedPassword = null;
      unawaited(
        _credentialStore.saveCredentials(
          studentId: '',
          password: '',
          rememberPassword: false,
        ),
      );
    } else if (_savedPassword == null) {
      unawaited(
        _credentialStore.saveCredentials(
          studentId: '',
          password: '',
          rememberPassword: true,
        ),
      );
    }
  }

  Future<void> _syncFormWithCredentials() async {
    if (!mounted ||
        !_webReady ||
        !_portalReady ||
        !LoginPageStyle.supports(_currentUrl)) {
      return;
    }
    String errorText = '';
    try {
      final raw = await _web.runJavaScriptReturningResult(
        JwxtLoginAutofill.monitorAndReadErrorScript,
      );
      errorText = JwxtLoginAutofill.decodeJsStringResult(raw);
    } catch (_) {
      // Fall through if the WebView cannot return a result in this environment.
    }
    if (!mounted || !LoginPageStyle.supports(_currentUrl)) return;

    if (errorText.isNotEmpty) {
      final handled = await _handleDetectedLoginError(
        errorText,
        fromPageLoad: true,
      );
      if (handled) return;
    }

    if (!_credentialsLoaded ||
        !_rememberPassword ||
        _userEditedCredentials ||
        _autofilledForLoad) {
      return;
    }
    final studentId = _savedStudentId;
    final password = _savedPassword;
    if (studentId == null ||
        studentId.isEmpty ||
        password == null ||
        password.isEmpty) {
      return;
    }

    _autofilledForLoad = true;
    _pendingStudentId = studentId;
    _pendingPassword = password;
    if (_welcoming) {
      _pendingFocusCaptchaOnEnter = true;
    }
    try {
      await _web.runJavaScript(
        JwxtLoginAutofill.autofillScript(
          studentId: studentId,
          password: password,
          focusCaptcha: !_welcoming,
          ensureCaptchaLoaded: true,
        ),
      );
    } catch (_) {}
  }

  Future<bool> _handleDetectedLoginError(
    String errorText, {
    required bool fromPageLoad,
  }) async {
    final kind = JwxtLoginAutofill.classifyError(errorText);
    if (kind != JwxtLoginErrorKind.captcha &&
        kind != JwxtLoginErrorKind.credentials) {
      return false;
    }
    final signature = '$_generation:${kind.name}:$errorText';
    if (_lastHandledErrorSignature == signature) return true;
    _lastHandledErrorSignature = signature;

    if (kind == JwxtLoginErrorKind.captcha) {
      final studentId = _pendingStudentId ?? _savedStudentId ?? '';
      final password = _pendingPassword ?? _savedPassword ?? '';
      _autofilledForLoad = true;
      try {
        await _web.runJavaScript(
          JwxtLoginAutofill.captchaErrorScript(
            studentId: studentId,
            password: password,
            focusCaptcha: !_welcoming,
            refreshCaptcha: !fromPageLoad,
          ),
        );
      } catch (_) {}
      return true;
    }

    // Account or password error: purge stale locally encrypted password immediately.
    final studentId = _pendingStudentId ?? _savedStudentId ?? '';
    _savedPassword = null;
    _pendingPassword = null;
    _autofilledForLoad = true;
    unawaited(_credentialStore.clearCredentials());
    if (!mounted || !LoginPageStyle.supports(_currentUrl)) return true;
    try {
      await _web.runJavaScript(
        JwxtLoginAutofill.credentialErrorScript(
          studentId: studentId,
          focusPassword: !_welcoming,
        ),
      );
    } catch (_) {}
    return true;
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
      await _channel.invokeMethod('clearCookies', {'url': _portal});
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
      if (ok) {
        if (_rememberPassword) {
          final studentId = (_pendingStudentId ?? _savedStudentId)?.trim() ?? '';
          final password = _pendingPassword ?? _savedPassword ?? '';
          if (studentId.isNotEmpty && password.isNotEmpty) {
            unawaited(
              _credentialStore.saveCredentials(
                studentId: studentId,
                password: password,
                rememberPassword: true,
              ),
            );
          }
        } else {
          unawaited(_credentialStore.clearCredentials());
        }
        _pendingPassword = null;
        _savedPassword = null;
      }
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
    _lastDiagCode = null;
    _appliedKbPadding = 0.0;
    _portalReady = false;
    _autofilledForLoad = false;
    _lastHandledErrorSignature = null;
    _retryTimer?.cancel();
    setState(() => _busy = true);
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 12), _fallback);
  }

  void _fallback() {
    if (!mounted) return;
    _generation++;
    _timeout?.cancel();
    _retryTimer?.cancel();
    setState(() {
      _original = true;
      _compatible = false;
      _busy = false;
    });
    if (LoginPageStyle.supports(_currentUrl)) {
      _portalReady = true;
      unawaited(_syncFormWithCredentials());
    }
  }

  Future<void> _finish(String url) async {
    if (!mounted) return;
    if (!LoginPageStyle.supports(url)) {
      _fallback();
      return;
    }
    await _setMode(_userChoseOriginal);
  }

  static const _retryDelaysMs = [160, 320, 520, 800];

  Future<void> _setMode(bool original, {int attempt = 0}) async {
    final generation = ++_generation;
    _timeout?.cancel();
    _retryTimer?.cancel();
    if (!_busy) {
      setState(() => _busy = true);
    }
    try {
      final result = await _web
          .runJavaScriptReturningResult(
            original
                ? LoginPageStyle.restore
                : LoginPageStyle.script(dark: _isDark),
          )
          .timeout(const Duration(seconds: 3));
      if (!mounted || generation != _generation) return;
      if (original) {
        if (result != true && result != 'true') {
          _fallback();
          return;
        }
        setState(() {
          _compatible = true;
          _original = true;
          _busy = false;
        });
        _portalReady = true;
        unawaited(_syncFormWithCredentials());
        return;
      }
      final code = LoginLayout.parseCode(result);
      _lastDiagCode = code;
      final layout = LoginLayout.parse(result);
      if (layout != LoginLayout.original) {
        setState(() {
          _compatible = true;
          _original = false;
          _busy = false;
        });
        _portalReady = true;
        unawaited(_syncFormWithCredentials());
        return;
      }
      if (attempt < _retryDelaysMs.length &&
          LoginLayout.isRetryableCode(code)) {
        _retryTimer = Timer(
          Duration(milliseconds: _retryDelaysMs[attempt]),
          () {
            if (mounted && generation == _generation) {
              unawaited(_setMode(false, attempt: attempt + 1));
            }
          },
        );
        return;
      }
      setState(() {
        _compatible = false;
        _original = true;
        _busy = false;
      });
      _portalReady = true;
      unawaited(_syncFormWithCredentials());
    } catch (_) {
      if (generation == _generation) _fallback();
    }
  }

  void _onEnterLogin() {
    _welcoming = false;
    // If preheating ran while the native WebView had not attached or body was
    // still hidden, give compact injection one fresh attempt now that the
    // login form is becoming visible.
    if (_webReady &&
        _original &&
        !_compatible &&
        !_busy &&
        LoginLayout.isRetryableCode(_lastDiagCode)) {
      unawaited(_setMode(false));
      return;
    }
    if (_pendingFocusCaptchaOnEnter) {
      _pendingFocusCaptchaOnEnter = false;
      if (_webReady && LoginPageStyle.supports(_currentUrl)) {
        unawaited(
          _web
              .runJavaScript(JwxtLoginAutofill.focusCaptchaScript)
              .catchError((_) {}),
        );
      }
    } else if (_portalReady && !_busy && LoginPageStyle.supports(_currentUrl)) {
      unawaited(_syncFormWithCredentials());
    }
  }

  void _onKeyboardSettled(double insetBottom) {
    if (!_webReady || !mounted) return;
    final double targetPad;
    if (insetBottom <= 0) {
      targetPad = 0.0;
    } else if (_original) {
      targetPad = insetBottom + 56.0;
    } else {
      targetPad = math.max(0.0, insetBottom - 96.0);
    }
    if ((targetPad - _appliedKbPadding).abs() < 1.0) return;
    _appliedKbPadding = targetPad;
    unawaited(
      _web
          .runJavaScript(LoginPageStyle.keyboardPaddingScript(targetPad))
          .catchError((_) {}),
    );
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _retryTimer?.cancel();
    _savedStudentId = null;
    _savedPassword = null;
    _pendingStudentId = null;
    _pendingPassword = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LoginView(
    showBack: widget.showBack,
    showWelcome: widget.showWelcome,
    original: _original,
    loading: _busy || !_webReady,
    canSwitch: _compatible,
    rememberPassword: _rememberPassword,
    onRememberPasswordChanged: _onRememberPasswordChanged,
    onSwitch: () {
      _userChoseOriginal = !_original;
      unawaited(_setMode(_userChoseOriginal));
    },
    onSync: _capturing ? null : _capture,
    onKeyboardSettled: _onKeyboardSettled,
    onEnterLogin: _onEnterLogin,
    portal: _webReady
        ? WebViewWidget(controller: _web)
        : const SizedBox.expand(),
  );
}

const _collapseDuration = Duration(milliseconds: 220);
const _welcomeDuration = Duration(milliseconds: 400);

class _LoginColors {
  const _LoginColors({
    required this.dark,
    required this.paper,
    required this.ink,
    required this.muted,
    required this.ctaBg,
    required this.ctaFg,
    required this.ctaBorder,
  });

  final bool dark;
  final Color paper;
  final Color ink;
  final Color muted;
  final Color ctaBg;
  final Color ctaFg;
  final Color? ctaBorder;

  factory _LoginColors.of(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final isNeutral = dark
        ? colors.primary.computeLuminance() > 0.70
        : colors.primary.computeLuminance() < 0.06;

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
        // Avoid a glaring white brick on neutral dark themes (warmPaper/mono).
        ctaBg: isNeutral ? const Color(0xFF33322F) : colors.primary,
        ctaFg: isNeutral ? const Color(0xFFF5F4EF) : colors.onPrimary,
        ctaBorder: isNeutral ? const Color(0x33FFFFFF) : null,
      );
    }
    return _LoginColors(
      dark: false,
      paper: colors.surface.computeLuminance() > 0.85
          ? colors.surface
          : WarmPaper.paper,
      ink: WarmPaper.ink,
      muted: WarmPaper.inkMuted,
      ctaBg: isNeutral ? const Color(0xFF181816) : colors.primary,
      ctaFg: isNeutral ? WarmPaper.card : Colors.white,
      ctaBorder: null,
    );
  }
}

class LoginView extends StatefulWidget {
  const LoginView({
    super.key,
    this.showBack = false,
    this.showWelcome = false,
    required this.original,
    required this.loading,
    required this.canSwitch,
    required this.onSwitch,
    required this.onSync,
    required this.portal,
    this.rememberPassword = true,
    this.onRememberPasswordChanged,
    this.onKeyboardSettled,
    this.onEnterLogin,
  });

  final bool showBack;
  final bool showWelcome;
  final bool original;
  final bool loading;
  final bool canSwitch;
  final VoidCallback onSwitch;
  final VoidCallback? onSync;
  final Widget portal;
  final bool rememberPassword;
  final ValueChanged<bool>? onRememberPasswordChanged;
  final ValueChanged<double>? onKeyboardSettled;
  final VoidCallback? onEnterLogin;

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> with TickerProviderStateMixin {
  final _mountainKey = GlobalKey();
  late bool _welcoming = widget.showWelcome;
  late final AnimationController _welcomeCtrl = AnimationController(
    vsync: this,
    duration: _welcomeDuration,
    value: widget.showWelcome ? 0.0 : 1.0,
  );
  late final CurvedAnimation _welcomeCurve = CurvedAnimation(
    parent: _welcomeCtrl,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  late final AnimationController _collapseCtrl = AnimationController(
    vsync: this,
    duration: _collapseDuration,
  );
  late final CurvedAnimation _collapseCurve = CurvedAnimation(
    parent: _collapseCtrl,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeOutCubic,
  );
  late final Listenable _motion = Listenable.merge([
    _welcomeCurve,
    _collapseCurve,
  ]);
  Timer? _kbSettleTimer;
  double _lastInsetBottom = 0.0;
  bool _initialized = false;
  bool _collapsed = false;

  @override
  void dispose() {
    _kbSettleTimer?.cancel();
    _welcomeCurve.dispose();
    _welcomeCtrl.dispose();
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

  void _enterLogin({required bool reduced}) {
    if (!_welcoming) return;
    setState(() => _welcoming = false);
    widget.onEnterLogin?.call();
    if (reduced) {
      _welcomeCtrl.value = 1.0;
    } else {
      _welcomeCtrl.forward();
    }
  }

  void _dismissKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.hide'));
  }

  void _scheduleKeyboardSettle(double insetBottom) {
    if ((insetBottom - _lastInsetBottom).abs() < 1.0) return;
    _lastInsetBottom = insetBottom;
    _kbSettleTimer?.cancel();
    if (widget.onKeyboardSettled == null) return;
    _kbSettleTimer = Timer(const Duration(milliseconds: 140), () {
      if (mounted) widget.onKeyboardSettled?.call(_lastInsetBottom);
    });
  }

  @override
  Widget build(BuildContext context) {
    final lc = _LoginColors.of(context);
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final viewPaddingBottom = MediaQuery.viewPaddingOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final typing = viewInsetsBottom > 0;
    _scheduleKeyboardSettle(viewInsetsBottom);

    final showBottomBar = !_welcoming && (!typing || screenHeight > 500);
    final showNotice =
        !_welcoming &&
        widget.original &&
        !widget.canSwitch &&
        !widget.loading &&
        !typing;
    final switchButton = TextButton(
      onPressed: widget.loading ? null : widget.onSwitch,
      style: TextButton.styleFrom(foregroundColor: lc.muted),
      child: Text(widget.original ? '返回精简登录' : '切换网页登录'),
    );

    final showRememberRow =
        widget.onRememberPasswordChanged != null &&
        (!typing || screenHeight > 600);
    final rememberRow = showRememberRow
        ? Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Semantics(
              toggled: widget.rememberPassword,
              button: true,
              label: '记住密码（仅本机加密保存）',
              child: PaperPressable(
                key: const ValueKey('login-remember-password'),
                weight: PressWeight.light,
                haptic: false,
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  PaperHaptics.tick();
                  widget.onRememberPasswordChanged!(!widget.rememberPassword);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: reduced
                            ? Duration.zero
                            : const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        width: 16,
                        height: 16,
                        decoration: ShapeDecoration(
                          color: widget.rememberPassword
                              ? lc.ctaBg
                              : Colors.transparent,
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(5),
                            side: BorderSide(
                              color: widget.rememberPassword
                                  ? (lc.ctaBorder ?? lc.ctaBg)
                                  : lc.muted.withValues(alpha: 0.48),
                              width: 1.2,
                            ),
                          ),
                        ),
                        child: widget.rememberPassword
                            ? Icon(
                                Icons.check_rounded,
                                size: 12,
                                color: lc.ctaFg,
                              )
                            : null,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        '记住密码（仅本机加密保存）',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: lc.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        : null;

    final bottomBar = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?rememberRow,
        Wrap(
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
            child: Center(child: DotMatrixLoader(size: 26, color: lc.ink)),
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
          child: LayoutBuilder(
            builder: (context, bounds) {
              const topBarHeight = 48.0;
              const bottomBarHeight = 48.0;
              final bodyHeight = math.max(0.0, bounds.maxHeight - topBarHeight);
              final fullWithoutKeyboard = math.max(
                0.0,
                bodyHeight - bottomBarHeight,
              );
              final expandedHeaderHeight = (fullWithoutKeyboard - 325.0).clamp(
                0.0,
                370.0,
              );
              final hasHeader =
                  fullWithoutKeyboard >= 250.0 && expandedHeaderHeight >= 120.0;
              final loginHeaderHeight = hasHeader ? expandedHeaderHeight : 0.0;
              final collapse =
                  !_welcoming &&
                  (typing ||
                      widget.original ||
                      screenHeight < 520 ||
                      !hasHeader);
              _syncCollapse(collapse, reduced: reduced);

              // Lock the WebView's physical height independently of
              // viewInsetsBottom so 90/120Hz IME animations never trigger
              // frame-by-frame native PlatformView surface reallocations.
              final basePortalHeight = math.max(
                0.0,
                fullWithoutKeyboard - loginHeaderHeight,
              );
              final double portalHeight = widget.original
                  ? fullWithoutKeyboard
                  : basePortalHeight;

              // Single shared mountain artwork instance across welcome -> login
              // -> collapsed top strip so ink-dot phase never resets.
              final mountainArt = RepaintBoundary(
                child: TickerMode(
                  enabled: _welcoming || !collapse,
                  child: AsciiDitherHeader(key: _mountainKey),
                ),
              );

              final welcomeBottomSpace = math.max(24.0, viewPaddingBottom);
              final welcomeFooterReserve = 128.0 + welcomeBottomSpace;
              final welcomeTitleReserve = 96.0;
              final maxWelcomeMountain = math.max(
                110.0,
                bounds.maxHeight - welcomeFooterReserve - welcomeTitleReserve,
              );
              final welcomeMountainHeight = (bounds.maxHeight * 0.47).clamp(
                110.0,
                math.min(410.0, maxWelcomeMountain),
              );
              final loginMountainHeight = math.max(
                0.0,
                loginHeaderHeight - 88.0,
              );

              return ClipRect(
                child: Stack(
                  children: [
                    // 1. Pre-warmed WebView portal layer (constant height, GPU slide).
                    // Never wrap the PlatformView in Opacity(0.0): RenderOpacity
                    // skips painting PlatformViewLayer at alpha 0, leaving the
                    // Android WebView unattached / 0x0 during preheat. Instead
                    // paint at full size & opacity underneath the opaque welcome
                    // cover below, guarded by ExcludeFocus + IgnorePointer.
                    Positioned.fill(
                      child: ExcludeFocus(
                        excluding: _welcoming,
                        child: IgnorePointer(
                          ignoring: _welcoming,
                          child: AnimatedBuilder(
                            animation: _welcomeCurve,
                            child: CustomSingleChildLayout(
                              delegate: _SlideYLayoutDelegate(
                                animation: _collapseCurve,
                                childHeight: portalHeight,
                                startY: topBarHeight + loginHeaderHeight,
                                endY: topBarHeight,
                              ),
                              child: portalLayer,
                            ),
                            builder: (context, child) {
                              final t = _welcomeCurve.value;
                              if (t >= 0.999) return child!;
                              return Transform.translate(
                                offset: Offset(0, (1.0 - t) * 28.0),
                                child: child,
                              );
                            },
                          ),
                        ),
                      ),
                    ),

                    // 1b. Opaque welcome backdrop covering the pre-warmed WebView
                    // until the user taps the welcome CTA, then fading smoothly.
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: _welcomeCurve,
                        builder: (context, _) {
                          final coverOpacity = (1.0 - _welcomeCurve.value)
                              .clamp(0.0, 1.0);
                          if (coverOpacity <= 0.001 && !_welcoming) {
                            return const SizedBox.shrink();
                          }
                          return IgnorePointer(
                            ignoring: !_welcoming,
                            child: ColoredBox(
                              color: lc.paper.withValues(alpha: coverOpacity),
                            ),
                          );
                        },
                      ),
                    ),

                    // 2. Shared continuous mountain + title layer (one-shot transition).
                    if (hasHeader || _welcoming)
                      Positioned.fill(
                        child: AnimatedBuilder(
                          animation: _motion,
                          child: mountainArt,
                          builder: (context, art) {
                            final wt = _welcomeCurve.value;
                            final ct = _collapseCurve.value;
                            final artTop = lerpDouble(0.0, topBarHeight, wt)!;
                            final artHeight = lerpDouble(
                              welcomeMountainHeight,
                              loginMountainHeight,
                              wt,
                            )!;
                            // When typing in compact mode, narrow into a
                            // subtle mountain silhouette behind the 48px bar.
                            final keepNarrowStrip =
                                !widget.original && typing && wt >= 0.99;
                            final collapsedY = keepNarrowStrip
                                ? -(artTop + artHeight - topBarHeight)
                                : -(artTop + loginHeaderHeight);
                            final translateY = lerpDouble(0.0, collapsedY, ct)!;
                            final artOpacity = keepNarrowStrip
                                ? lerpDouble(1.0, 0.24, ct)!
                                : (1.0 - ct).clamp(0.0, 1.0);
                            final titleOpacity = (1.0 - ct * 1.4).clamp(
                              0.0,
                              1.0,
                            );
                            final titleSize = lerpDouble(38.0, 34.0, wt)!;
                            final welcomeSubOpacity = (1.0 - wt * 2.2).clamp(
                              0.0,
                              1.0,
                            );
                            final loginSubOpacity = ((wt - 0.35) / 0.65).clamp(
                              0.0,
                              1.0,
                            );

                            return IgnorePointer(
                              ignoring: true,
                              child: Transform.translate(
                                offset: Offset(0, translateY),
                                child: OverflowBox(
                                  alignment: Alignment.topCenter,
                                  minWidth: bounds.maxWidth,
                                  maxWidth: bounds.maxWidth,
                                  minHeight: 0,
                                  maxHeight: double.infinity,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      SizedBox(height: artTop),
                                      SizedBox(
                                        height: artHeight,
                                        width: double.infinity,
                                        child: Opacity(
                                          opacity: artOpacity,
                                          child: art,
                                        ),
                                      ),
                                      if (titleOpacity > 0.01)
                                        Opacity(
                                          opacity: titleOpacity,
                                          child: Padding(
                                            padding: EdgeInsets.fromLTRB(
                                              24,
                                              lerpDouble(10.0, 4.0, wt)!,
                                              24,
                                              12,
                                            ),
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '仁爱校园',
                                                    style: TextStyle(
                                                      color: lc.ink,
                                                      fontFamily: 'serif',
                                                      fontSize: titleSize,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      height: 1.25,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Stack(
                                                    children: [
                                                      if (welcomeSubOpacity >
                                                          0.01)
                                                        Opacity(
                                                          opacity:
                                                              welcomeSubOpacity,
                                                          child: Text(
                                                            '课表 · 成绩 · 校园生活，一处轻览',
                                                            style: TextStyle(
                                                              fontSize: 15,
                                                              color: lc.muted,
                                                            ),
                                                          ),
                                                        ),
                                                      if (loginSubOpacity >
                                                          0.01)
                                                        Opacity(
                                                          opacity:
                                                              loginSubOpacity,
                                                          child: Text(
                                                            '使用教务系统账号登录',
                                                            style: TextStyle(
                                                              fontSize: 15,
                                                              color: lc.muted,
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ],
                                              ),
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

                    // 3. Top bar (fades in after welcome; tap while typing dismisses IME).
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: topBarHeight,
                      child: GestureDetector(
                        key: const ValueKey('login-dismiss-keyboard'),
                        behavior: HitTestBehavior.translucent,
                        onTap: typing ? _dismissKeyboard : null,
                        child: FadeTransition(
                          opacity: _welcomeCurve,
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
                                  style: TextStyle(
                                    color: lc.muted,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              if (widget.original && widget.canSwitch)
                                switchButton,
                            ],
                          ),
                        ),
                      ),
                    ),

                    // 4. Floating original-page notice (zero layout shift on IME toggle).
                    if (showNotice)
                      Positioned(
                        top: topBarHeight,
                        left: 16,
                        right: 16,
                        child: IgnorePointer(
                          child: Center(
                            child: Container(
                              margin: const EdgeInsets.only(top: 2),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: ShapeDecoration(
                                color: lc.paper.withValues(alpha: 0.92),
                                shape: RoundedSuperellipseBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: Text(
                                '已切换到原网页，请按页面提示操作',
                                style: TextStyle(color: lc.muted, fontSize: 12),
                              ),
                            ),
                          ),
                        ),
                      ),

                    // 5. Welcome CTA footer (fades/slides cleanly out into login).
                    Positioned(
                      left: 24,
                      right: 24,
                      bottom: welcomeBottomSpace,
                      child: AnimatedBuilder(
                        animation: _welcomeCurve,
                        builder: (context, child) {
                          final wt = _welcomeCurve.value;
                          final opacity = (1.0 - wt * 1.8).clamp(0.0, 1.0);
                          if (opacity <= 0.001 && !_welcoming) {
                            return const SizedBox.shrink();
                          }
                          return IgnorePointer(
                            ignoring: !_welcoming,
                            child: Opacity(
                              opacity: opacity,
                              child: Transform.translate(
                                offset: Offset(0, wt * 20.0),
                                child: child,
                              ),
                            ),
                          );
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            PaperPressable(
                              key: const ValueKey('welcome-login-button'),
                              weight: PressWeight.medium,
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => _enterLogin(reduced: reduced),
                              child: SizedBox(
                                height: 52,
                                child: DecoratedBox(
                                  decoration: ShapeDecoration(
                                    color: lc.ctaBg,
                                    shape: RoundedSuperellipseBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      side: lc.ctaBorder != null
                                          ? BorderSide(
                                              color: lc.ctaBorder!,
                                              width: 1,
                                            )
                                          : BorderSide.none,
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '使用教务账号登录',
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w600,
                                        color: lc.ctaFg,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '直连官方教务页面，不存储明文密码',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: lc.muted.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 6. Login bottom bar (pure Flutter overlay; never resizes WebView).
                    if (showBottomBar)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: viewInsetsBottom,
                        child: FadeTransition(
                          opacity: _welcomeCurve,
                          child: bottomBar,
                        ),
                      ),
                  ],
                ),
              );
            },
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
      BoxConstraints.tightFor(width: constraints.maxWidth, height: childHeight);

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
