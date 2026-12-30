import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/ui/actions.dart';
import 'package:renai_campus/core/ui/prism_liquid_dock.dart';
import 'package:renai_campus/core/widgets/widget_data.dart';
import 'package:renai_campus/data/cookie_session.dart';
import 'package:renai_campus/data/jwxt_credential_store.dart';
import 'package:renai_campus/data/tjrac_api.dart';
import 'package:renai_campus/features/auth/jwxt_login_autofill.dart';
import 'package:renai_campus/features/auth/tjrac_login_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

class _FakeCredentialStore extends JwxtCredentialStore {
  _FakeCredentialStore({
    this.rememberPassword = true,
    this.studentId,
    this.password,
  });

  bool rememberPassword;
  String? studentId;
  String? password;
  int saveCalls = 0;
  int clearCalls = 0;
  bool? lastClearRememberFlag;

  @override
  Future<JwxtSavedCredentials> loadCredentials() async {
    if (!rememberPassword) {
      return const JwxtSavedCredentials(rememberPassword: false);
    }
    return JwxtSavedCredentials(
      rememberPassword: true,
      studentId: studentId,
      password: password,
    );
  }

  @override
  Future<bool> saveCredentials({
    required String studentId,
    required String password,
    required bool rememberPassword,
  }) async {
    saveCalls++;
    this.rememberPassword = rememberPassword;
    if (!rememberPassword || studentId.trim().isEmpty || password.isEmpty) {
      this.studentId = null;
      this.password = null;
    } else {
      this.studentId = studentId.trim();
      this.password = password;
    }
    return true;
  }

  @override
  Future<bool> clearCredentials({bool clearRememberFlag = false}) async {
    clearCalls++;
    lastClearRememberFlag = clearRememberFlag;
    studentId = null;
    password = null;
    if (clearRememberFlag) {
      rememberPassword = true;
    }
    return true;
  }
}

class _TestWebPlatform extends WebViewPlatform {
  late _TestNavigationDelegate delegate;
  late _TestWebController controller;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => controller = _TestWebController(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => delegate = _TestNavigationDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _TestWebWidget(params);
}

class _TestWebController extends PlatformWebViewController {
  _TestWebController(super.params) : super.implementation();

  final executedScripts = <String>[];
  final channels = <String, void Function(JavaScriptMessage)>{};
  String nextPageErrorText = '';
  int layoutCode = 2;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}

  @override
  Future<void> addJavaScriptChannel(
    JavaScriptChannelParams javaScriptChannelParams,
  ) async {
    channels[javaScriptChannelParams.name] =
        javaScriptChannelParams.onMessageReceived;
  }

  @override
  Future<void> loadRequest(LoadRequestParams params) async {}

  @override
  Future<void> runJavaScript(String javaScript) async {
    executedScripts.add(javaScript);
  }

  @override
  Future<Object> runJavaScriptReturningResult(String script) async {
    executedScripts.add(script);
    if (script.contains('__raJwxtCredMonitorInstalled')) {
      return jsonEncode(nextPageErrorText);
    }
    return layoutCode;
  }

  void emitFormEvent(Map<String, Object?> payload) {
    final handler = channels[JwxtLoginAutofill.jsChannelName];
    if (handler != null) {
      handler(JavaScriptMessage(message: jsonEncode(payload)));
    }
  }
}

class _TestNavigationDelegate extends PlatformNavigationDelegate {
  _TestNavigationDelegate(super.params) : super.implementation();

  late PageEventCallback start;
  late PageEventCallback finish;

  @override
  Future<void> setOnPageStarted(PageEventCallback callback) async {
    start = callback;
  }

  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async {
    finish = callback;
  }

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback callback) async {}
}

class _TestWebWidget extends PlatformWebViewWidget {
  _TestWebWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const nativeChannel = MethodChannel('newclass/native');
  const loginUrl = 'http://jwgl.tjrac.edu.cn/xtgl/login_slogin.html';

  group('JwxtLoginAutofill classification & script guards', () {
    test('classifies captcha, credential, blank, and other login error texts', () {
      expect(JwxtLoginAutofill.classifyError(''), JwxtLoginErrorKind.none);
      expect(
        JwxtLoginAutofill.classifyError('验证码输入错误！'),
        JwxtLoginErrorKind.captcha,
      );
      expect(
        JwxtLoginAutofill.classifyError('请输入验证码'),
        JwxtLoginErrorKind.captcha,
      );
      expect(
        JwxtLoginAutofill.classifyError('用户名或密码不正确，请重新输入！'),
        JwxtLoginErrorKind.credentials,
      );
      expect(
        JwxtLoginAutofill.classifyError('密码错误'),
        JwxtLoginErrorKind.credentials,
      );
      expect(
        JwxtLoginAutofill.classifyError('用户不存在'),
        JwxtLoginErrorKind.credentials,
      );
      expect(
        JwxtLoginAutofill.classifyError('请输入用户名和密码'),
        JwxtLoginErrorKind.other,
      );
      expect(
        JwxtLoginAutofill.classifyError('系统维护中，请稍后再试'),
        JwxtLoginErrorKind.other,
      );
    });

    test('autofill script enforces official origin, password mask, and safe escaping', () {
      final script = JwxtLoginAutofill.autofillScript(
        studentId: '20240001',
        password: 'p"\'\\\n\u2028test',
        focusCaptcha: true,
      );
      expect(script, contains('jwgl.tjrac.edu.cn'));
      expect(script, contains('enforcePasswordMask(secret)'));
      expect(script, contains("field.type = 'password'"));
      expect(script, contains('focusBypassingGuard(code)'));
      expect(script, contains('refreshCaptchaImage(false)'));
      expect(script, contains(r'\u2028'));
      expect(script, isNot(contains('Array.from(')));
      expect(script, isNot(contains('console.log')));
    });
  });

  group('TjracLoginScreen autofill, focus, error recovery, and logout clearing', () {
    late _TestWebPlatform web;
    late _FakeCredentialStore store;
    late AppState state;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      store = _FakeCredentialStore(
        rememberPassword: true,
        studentId: '20240099',
        password: 'demo-saved-password',
      );
      state = AppState(
        await SharedPreferences.getInstance(),
        secure: const FlutterSecureStorage(),
        credentialStore: store,
        widgets: const WidgetPublisher(enabled: false),
      );
      web = _TestWebPlatform();
      WebViewPlatform.instance = web;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(nativeChannel, (call) async {
            if (call.method == 'getCookies') {
              return 'JSESSIONID=test-session; route=test-route';
            }
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(nativeChannel, null);
    });

    Future<void> pumpLogin(
      WidgetTester t, {
      bool showWelcome = false,
      VoidCallback? onSignedIn,
    }) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: TjracLoginScreen(
            state: state,
            credentialStore: store,
            showWelcome: showWelcome,
            onSignedIn: onSignedIn,
          ),
        ),
      );
      await t.pump();
    }

    testWidgets(
      'auto-fills saved credentials with password mask and focuses captcha on relogin',
      (t) async {
        await pumpLogin(t, showWelcome: false);
        web.delegate.start(loginUrl);
        web.delegate.finish(loginUrl);
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));

        expect(
          find.byKey(const ValueKey('login-remember-password')),
          findsOneWidget,
        );
        expect(find.text('记住密码（仅本机加密保存）'), findsOneWidget);

        final autofillCalls = web.controller.executedScripts
            .where((s) => s.contains('filled_with_captcha'))
            .toList();
        expect(autofillCalls, hasLength(1));
        expect(autofillCalls.single, contains('"20240099"'));
        expect(autofillCalls.single, contains('"demo-saved-password"'));
        expect(autofillCalls.single, contains('if (true && code)'));
        expect(autofillCalls.single, contains('enforcePasswordMask(secret)'));
      },
    );

    testWidgets(
      'captcha error retains credentials, clears captcha, and refocuses captcha',
      (t) async {
        await pumpLogin(t, showWelcome: false);
        web.delegate.start(loginUrl);
        web.delegate.finish(loginUrl);
        await t.pump();

        web.controller.executedScripts.clear();
        web.controller.nextPageErrorText = '验证码不正确，请重新输入！';
        web.delegate.start(loginUrl);
        web.delegate.finish(loginUrl);
        await t.pump();

        // Saved credentials must NOT be cleared on captcha error.
        expect(store.clearCalls, 0);
        expect(store.password, 'demo-saved-password');

        final recoveryCalls = web.controller.executedScripts
            .where((s) => s.contains('captcha_refocused'))
            .toList();
        expect(recoveryCalls, hasLength(1));
        expect(recoveryCalls.single, contains('"20240099"'));
        expect(recoveryCalls.single, contains('"demo-saved-password"'));
        expect(recoveryCalls.single, contains("setFieldValue(code, '')"));
        expect(recoveryCalls.single, contains('focusBypassingGuard(code)'));
      },
    );

    testWidgets(
      'wrong password clears stored encrypted password, keeps studentId, and focuses password',
      (t) async {
        var signedIn = false;
        await pumpLogin(
          t,
          showWelcome: false,
          onSignedIn: () => signedIn = true,
        );
        web.delegate.start(loginUrl);
        web.delegate.finish(loginUrl);
        await t.pump();

        web.controller.executedScripts.clear();
        web.controller.nextPageErrorText = '用户名或密码不正确，请重新输入！';
        web.delegate.start(loginUrl);
        web.delegate.finish(loginUrl);
        await t.pump();

        expect(store.clearCalls, 1);
        expect(store.lastClearRememberFlag, isFalse);
        expect(store.password, isNull);
        expect(store.rememberPassword, isTrue);

        final recoveryCalls = web.controller.executedScripts
            .where((s) => s.contains('password_refocused'))
            .toList();
        expect(recoveryCalls, hasLength(1));
        expect(recoveryCalls.single, contains('"20240099"'));
        expect(recoveryCalls.single, contains("setFieldValue(secret, '')"));
        expect(recoveryCalls.single, contains('focusBypassingGuard(secret)'));

        // Re-entering new password and succeeding overwrites saved credentials.
        web.controller.emitFormEvent({
          'type': 'submit',
          'studentId': '20240099',
          'password': 'demo-updated-password',
        });
        await t.tap(find.byKey(const ValueKey('manual_login_sync')));
        await t.pump();

        expect(signedIn, isTrue);
        expect(store.studentId, '20240099');
        expect(store.password, 'demo-updated-password');
        expect(store.rememberPassword, isTrue);
      },
    );

    testWidgets(
      'unchecking remember password clears saved credentials on toggle and on login success',
      (t) async {
        var signedIn = false;
        await pumpLogin(
          t,
          showWelcome: false,
          onSignedIn: () => signedIn = true,
        );
        web.delegate.start(loginUrl);
        web.delegate.finish(loginUrl);
        await t.pump();

        await t.tap(find.byKey(const ValueKey('login-remember-password')));
        await t.pump();
        expect(store.rememberPassword, isFalse);
        expect(store.password, isNull);

        web.controller.emitFormEvent({
          'type': 'submit',
          'studentId': '20240099',
          'password': 'demo-session-only-password',
        });
        await t.tap(find.byKey(const ValueKey('manual_login_sync')));
        await t.pump();

        expect(signedIn, isTrue);
        expect(store.clearCalls, greaterThanOrEqualTo(1));
        expect(store.password, isNull);
        expect(store.rememberPassword, isFalse);
      },
    );

    test('AppState logout clears saved credentials while session-expiry relogin preserves them', () async {
      await state.saveSessionCookies('JSESSIONID=a; route=b');
      expect(store.password, 'demo-saved-password');

      // Session-expiry relogin keeps existing session until new login succeeds
      // and keeps stored password for autofill.
      await state.prepareForRelogin(clearCredentials: false);
      expect(state.hasSession, isTrue);
      expect(store.clearCalls, 0);
      expect(store.password, 'demo-saved-password');

      // Explicit account switch clears stored password immediately while still
      // keeping the current session intact if the user cancels relogin.
      await state.saveSessionCookies('JSESSIONID=a; route=b');
      await state.prepareForRelogin(clearCredentials: true);
      expect(state.hasSession, isTrue);
      expect(store.clearCalls, greaterThanOrEqualTo(1));
      expect(store.password, isNull);

      // Direct logout via clearSession also clears stored password.
      await store.saveCredentials(
        studentId: '20240099',
        password: 'demo-saved-password',
        rememberPassword: true,
      );
      await state.saveSessionCookies('JSESSIONID=c; route=d');
      await state.clearSession();
      expect(state.hasSession, isFalse);
      expect(store.password, isNull);
    });

    testWidgets(
      'openPortalLogin preserves credentials by default and clears them when switching accounts',
      (t) async {
        await state.saveSessionCookies('JSESSIONID=a; route=b');
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Column(
                  children: [
                    TextButton(
                      key: const ValueKey('relogin-expired'),
                      onPressed: () => openPortalLogin(context, state),
                      child: const Text('relogin'),
                    ),
                    TextButton(
                      key: const ValueKey('switch-account'),
                      onPressed: () => openPortalLogin(
                        context,
                        state,
                        clearSavedCredentials: true,
                      ),
                      child: const Text('switch'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        await t.tap(find.byKey(const ValueKey('relogin-expired')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
        expect(store.clearCalls, 0);
        expect(store.password, 'demo-saved-password');

        await t.binding.handlePopRoute();
        await t.pumpAndSettle();

        await t.tap(find.byKey(const ValueKey('switch-account')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
        expect(store.clearCalls, greaterThanOrEqualTo(1));
        expect(store.password, isNull);
      },
    );

    testWidgets(
      'end-to-end expired session via HTTP 302 triggers confirm card, preserves credentials, autofills masked password, and focuses captcha',
      (t) async {
        FlutterSecureStorage.setMockInitialValues({
          AppState.cookieKey: 'JSESSIONID=expired-id; route=expired-route',
        });
        final expiredClient = MockClient(
          (_) async => http.Response(
            '<html>login_slogin</html>',
            302,
            headers: const {'location': '/xtgl/login_slogin.html'},
          ),
        );
        final liveState = AppState(
          await SharedPreferences.getInstance(),
          secure: const FlutterSecureStorage(),
          credentialStore: store,
          apiFactory: () =>
              TjracApi(session: CookieSession(client: expiredClient)),
          widgets: const WidgetPublisher(enabled: false),
        );
        await liveState.load();
        expect(liveState.hasSession, isTrue);

        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(390, 844);
        addTearDown(t.view.reset);

        await t.pumpWidget(RenaiApp(state: liveState));
        await t.pumpAndSettle();

        // Navigate to Settings and tap Refresh Data -> real HTTP 302 session expiry.
        final dock = find.byType(PrismLiquidDock);
        await t.tap(find.descendant(of: dock, matching: find.text('设置')));
        await t.pumpAndSettle();
        await t.tap(find.text('刷新数据'));
        await t.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('portal-expired-confirm-card')),
          findsOneWidget,
        );
        expect(find.text('教务登录已过期'), findsOneWidget);

        // Tap "去重新登录" -> clears expired cookie while keeping encrypted credentials.
        await t.tap(find.byKey(const ValueKey('portal-expired-relogin')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 450));

        expect(
          find.byType(TjracLoginScreen, skipOffstage: false),
          findsOneWidget,
        );
        expect(liveState.hasSession, isTrue);
        expect(store.clearCalls, 0);
        expect(store.password, 'demo-saved-password');

        // Portal finishes loading -> autofills studentId + masked password & focuses captcha.
        web.delegate.start(loginUrl);
        web.delegate.finish(loginUrl);
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));

        final autofillCalls = web.controller.executedScripts
            .where((s) => s.contains('filled_with_captcha'))
            .toList();
        expect(autofillCalls, hasLength(1));
        expect(autofillCalls.single, contains('"20240099"'));
        expect(autofillCalls.single, contains('"demo-saved-password"'));
        expect(autofillCalls.single, contains('enforcePasswordMask(secret)'));
        expect(autofillCalls.single, contains('if (true && code)'));
      },
    );

    testWidgets(
      'end-to-end passive expiry banner opens relogin directly, preserves credentials, and autofills + focuses captcha',
      (t) async {
        FlutterSecureStorage.setMockInitialValues({
          AppState.cookieKey: 'JSESSIONID=expired-id; route=expired-route',
        });
        final liveState = AppState(
          await SharedPreferences.getInstance(),
          secure: const FlutterSecureStorage(),
          credentialStore: store,
          widgets: const WidgetPublisher(enabled: false),
        );
        await liveState.load();

        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(390, 844);
        addTearDown(t.view.reset);

        await t.pumpWidget(RenaiApp(state: liveState));
        await t.pumpAndSettle();

        // Simulate passive background detection marking sessionExpired = true.
        liveState.sessionExpired = true;
        await liveState.calendarTick();
        await t.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('portal-expired-banner')),
          findsOneWidget,
        );
        await t.tap(find.byKey(const ValueKey('portal-expired-banner-login')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 450));

        expect(
          find.byType(TjracLoginScreen, skipOffstage: false),
          findsOneWidget,
        );
        expect(t.widget<LoginView>(find.byType(LoginView)).showWelcome, isFalse);
        expect(store.clearCalls, 0);

        web.delegate.start(loginUrl);
        web.delegate.finish(loginUrl);
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));

        final autofillCalls = web.controller.executedScripts
            .where((s) => s.contains('filled_with_captcha'))
            .toList();
        expect(autofillCalls, hasLength(1));
        expect(autofillCalls.single, contains('"20240099"'));
        expect(autofillCalls.single, contains('"demo-saved-password"'));
        expect(autofillCalls.single, contains('enforcePasswordMask(secret)'));
        expect(autofillCalls.single, contains('if (true && code)'));
      },
    );
  });
}
