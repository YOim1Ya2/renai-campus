// Use the same SDK controls as the application.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/platform/external_app_launcher.dart';
import 'package:renai_campus/core/ui/dot_matrix_loader.dart';
import 'package:renai_campus/core/ui/warm_glass_sheet.dart';
import 'package:renai_campus/core/ui/warm_morph_card_dialog.dart';
import 'package:renai_campus/features/water/water_code.dart';
import 'package:renai_campus/features/water/water_code_cache.dart';
import 'package:renai_campus/features/water/water_code_page.dart';
import 'package:renai_campus/features/water/water_link_tutorial_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _url = 'https://ykt.tjrac.edu.cn/uwc_webapp/index.html?token=demo#/menu';
const _methods = MethodChannel('renai_campus/water_code_webview');
const _events = EventChannel('renai_campus/water_code_webview_events');
const _external = MethodChannel('renai_campus/external_app_launcher');

String _digits(int seed) => List.generate(6, (i) => (i + seed) % 10).join();

Map<String, Object> _active({int seed = 0, int uses = 50, int cooldown = 0}) =>
    {
      'status': 'active',
      'prefix': _digits(seed).substring(0, 2),
      'suffix': _digits(seed).substring(2),
      'remainingUses': uses,
      'cooldownSeconds': cooldown,
      'validityText': '有效 360 分钟 · 多设备可用',
    };

class _HomeState extends AppState {
  _HomeState(super.prefs);

  bool _signedIn = true;

  @override
  bool get hasSession => _signedIn;

  void simulateLogout() {
    _signedIn = false;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  final views = <MethodCall>[];
  String? saved;
  String? copied;
  bool cancelled = false;
  bool startOk = true;
  final entry = find.byKey(const ValueKey('today-water-code'));

  test('only official water/campus HTTP(S) links can be saved', () {
    for (final valid in [
      '  $_url ',
      'http://ykt.tjrac.edu.cn:80/uwc_webapp/index.html',
      'https://ykt.tjrac.edu.cn/uwc_webapp/index.html?token=abc#/menu',
      'https://open.xiaofubao.com/routeauth/auth/route/ua/authorize/getCodeV2?appId=demo&state=1',
      'https://open.xiaofubao.com/open/third/authorize/getCodeV2?appId=demo&state=1',
      'HTTP://ykt.tjrac.edu.cn/',
      'HTTPS://open.xiaofubao.com/#/',
    ]) {
      expect(isWaterUrl(valid), isTrue, reason: 'Expected valid: $valid');
    }
    for (final invalid in [
      null,
      '',
      '  ',
      'https://example.invalid/',
      'http://127.0.0.1:8080/admin',
      'https://evil.com/uwc_webapp',
      'javascript:void(0)',
      'JaVaScRiPt:alert(1)',
      'data:text/html,hello',
      'content://example.invalid/test',
      'ftp://example.invalid',
      'https://',
      'http:///abc',
      'https://a b',
      'file:///test',
      '//example.invalid',
    ]) {
      expect(isWaterUrl(invalid), isFalse, reason: 'Expected invalid: $invalid');
    }
  });

  test('state preserves leading zeros, numeric counts and cooldown', () {
    final state = WaterCodeState.fromEvent(_active(cooldown: 39));
    expect(state.status, WaterStatus.active);
    expect(state.code == _digits(0), isTrue);
    expect(state.remainingUses, 50);
    expect(state.cooldownSeconds, 39);
    final split = WaterCodeState.fromEvent({
      'status': 'active',
      'code': '${state.prefix} ${state.suffix}',
      'remainingUses': '0',
      'cooldownSeconds': -1,
    });
    expect(
      split.prefix == state.prefix && split.suffix == state.suffix,
      isTrue,
    );
    expect(split.remainingUses, 0);
    expect(split.cooldownSeconds, 0);
    expect(
      WaterCodeState.fromEvent({..._active(), 'remainingUses': '5 次'})
          .remainingUses,
      isNull,
    );
  });

  test(
    'ended, unknown, malformed and manual events never expose a stale code',
    () {
      for (final status in [
        'ready',
        'idle',
        'ended',
        'blocked',
        'need_manual',
        'missing_auth',
        'error',
        'unknown',
        'loading',
      ]) {
        final state = WaterCodeState.fromEvent({
          ..._active(),
          'status': status,
        });
        expect(state.code, isNull);
        expect(state.suffix, isEmpty);
        expect(state.remainingUses, isNull);
        if (status == 'ready' || status == 'idle') {
          expect(state.status, WaterStatus.ready);
          expect(state.prefix, isEmpty);
        }
        if (status == 'ended') expect(state.prefix, isNotEmpty);
        if (status == 'need_manual' || status == 'blocked') {
          expect(state.status, WaterStatus.needManual);
        }
      }
      for (final data in [
        null,
        {'status': 'active'},
        {..._active(), 'suffix': '1a'},
      ]) {
        expect(WaterCodeState.fromEvent(data).status, WaterStatus.error);
      }
    },
  );

  setUp(() {
    WaterCodeSessionCache.instance.resetForTest();
    WaterAuthorizeClipboardTracker.resetForTest();
    SharedPreferences.setMockInitialValues({});
    calls.clear();
    views.clear();
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') {
        views.add(call);
        return views.length;
      }
      if (call.method == 'resize') return call.arguments;
      return null;
    });
    cancelled = false;
    startOk = true;
    copied = saved = null;
    messenger.setMockMethodCallHandler(_methods, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'getDiagnostics':
          return '{"lastDomStatus":"waiting","pageSnippet":"######"}';
        case 'getSavedUrl':
          return saved;
        case 'saveUrl':
          saved = call.arguments['url'];
        case 'clearUrl':
          saved = null;
        case 'startSession':
          return startOk;
      }
      return true;
    });
    messenger.setMockMethodCallHandler(_external, (call) async {
      calls.add(call);
      return 'launched';
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': ' $_url '};
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    messenger.setMockMethodCallHandler(MethodChannel(_events.name), (
      call,
    ) async {
      cancelled = call.method == 'cancel';
      return null;
    });
  });

  Future<void> page(WidgetTester t) async {
    await t.pumpWidget(const MaterialApp(home: WaterCodePage()));
    await t.pump();
    expect(calls.last.method, 'startSession');
  }

  Future<void> home(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 1100);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    final state = _HomeState(await SharedPreferences.getInstance());
    await t.pumpWidget(RenaiApp(state: state));
    await t.pumpAndSettle();
    calls.clear();
    await t.ensureVisible(entry);
    await t.tap(entry);
    await t.pump();
  }

  Future<void> menu(WidgetTester t) async {
    await t.tap(find.byIcon(CupertinoIcons.ellipsis));
    await t.pump();
  }

  Future<void> send(WidgetTester t, Object data) async {
    await messenger.handlePlatformMessage(
      _events.name,
      _events.codec.encodeSuccessEnvelope(data),
      null,
    );
    await t.pump();
    await t.pump();
  }

  test(
    'bridge saves the original HTTP entry and rejects unsafe schemes',
    () async {
      const entry = 'http://ykt.tjrac.edu.cn/uwc_webapp/index.html?from=app#/menu';
      expect(await WaterCodeBridge.saveUrl(' $entry '), isTrue);
      expect(await WaterCodeBridge.saveUrl('https://evil.example/phish'), isFalse);
      expect(await WaterCodeBridge.saveUrl('javascript:void(0)'), isFalse);
      expect(await WaterCodeBridge.saveUrl('file:///test'), isFalse);
      expect(calls.single.method, 'saveUrl');
      expect(saved, entry);
    },
  );

  testWidgets('one full-size noninteractive WebView survives water actions', (
    t,
  ) async {
    t.view.padding = const FakeViewPadding(top: 24, bottom: 28);
    addTearDown(t.view.resetPadding);
    await page(t);
    final view = find.byType(AndroidView);
    expect(views.single.arguments['viewType'], 'renai_campus/water_background');
    expect(t.getSize(view), t.getSize(find.byType(Scaffold)));
    expect(
      find.ancestor(of: view, matching: find.byType(IgnorePointer)),
      findsWidgets,
    );
    final opacity = t.widget<Opacity>(
      find.ancestor(of: view, matching: find.byType(Opacity)).first,
    );
    expect(opacity.opacity, inExclusiveRange(0, 0.05));
    await send(t, _active(cooldown: 1));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('重新获取'));
    await t.pump(const Duration(seconds: 6));
    expect(calls.last.arguments, {'action': 'reacquire'});
    await send(t, _active(seed: 1));
    await t.tap(find.text('立即结束'));
    await send(t, {'status': 'ended'});
    await t.pumpAndSettle();
    expect(views, hasLength(1));
    expect(calls.where((c) => c.method == 'startSession'), hasLength(1));
  });

  testWidgets('only failure states offer explicit diagnostic copying', (
    t,
  ) async {
    await page(t);
    final copy = find.text('复制脱敏诊断');
    expect(copy, findsNothing);
    for (final state in [
      _active(),
      {'status': 'ready'},
      {'status': 'ended'},
      {'status': 'missing_auth'},
    ]) {
      await send(t, state);
      expect(copy, findsNothing);
    }
    for (final status in ['need_manual', 'error']) {
      await send(t, {'status': status});
      await t.pumpAndSettle();
      expect(copy, findsOneWidget);
      expect(
        t.getTopLeft(copy).dy,
        greaterThan(t.getBottomLeft(find.text('更换链接')).dy),
      );
      expect(copied, isNull);
      await t.tap(copy);
      await t.pump();
      expect(calls.last.method, 'getDiagnostics');
      expect(copied, '{"lastDomStatus":"waiting","pageSnippet":"######"}');
      expect(find.text('已复制脱敏诊断'), findsOneWidget);
      copied = null;
      await t.pump(const Duration(seconds: 2));
    }
    expect(calls.where((c) => c.method == 'getDiagnostics'), hasLength(2));
  });

  testWidgets('missing credentials offer direct entry replacement', (t) async {
    await page(t);
    await send(t, _active());
    await t.tap(find.text('立即结束'));
    await send(t, {'status': 'missing_auth'});
    await t.pumpAndSettle();
    expect(find.text('链接缺少融合凭证，请重新粘贴最初的一级入口链接'), findsOneWidget);
    expect(find.text('查看原网页'), findsNothing);
    expect(find.text('轻触复制'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await t.tap(find.text('更换链接'));
    await t.pumpAndSettle();
    expect(find.byType(WaterCodeEntrySheet), findsOneWidget);
  });

  testWidgets(
    'first tap validates, pastes, saves, and transitions in-card from the unchanged home tile',
    (t) async {
      await home(t);
      await t.pumpAndSettle();
      expect(find.byType(WaterCodeUnifiedCard), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(WarmGlassSheet), findsNothing);
      expect(find.byType(WarmGlassDragHandle), findsNothing);
      expect(
        find.descendant(
          of: find.byType(WarmGlassBackdrop),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      expect(find.text('清除已存链接'), findsNothing);
      await t.enterText(find.byType(TextField), 'file:///test');
      await t.tap(find.text('保存并打开'));
      await t.pump();
      expect(find.textContaining('HTTP'), findsOneWidget);
      expect(calls.single.method, 'getSavedUrl');
      await t.tap(find.text('去易校园获取'));
      await t.pump();
      expect(calls.last.arguments, {'packageName': yixiaoyuanPackageName});
      await t.tap(find.text('粘贴'));
      await t.pump();
      final topBeforeSave = t
          .getTopLeft(find.byKey(const ValueKey('water-morph-container')))
          .dy;
      await t.tap(find.text('保存并打开'));
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 450));
      expect(saved, _url);
      // Unified morph card stays open in-place without pushing WaterCodePage.
      expect(find.byType(WaterCodePage), findsNothing);
      expect(find.byType(WaterCodeUnifiedCard), findsOneWidget);
      expect(calls.last.method, 'startSession');
      final topAfterSave = t
          .getTopLeft(find.byKey(const ValueKey('water-morph-container')))
          .dy;
      expect(topAfterSave, greaterThan(topBeforeSave));
      await send(t, {'status': 'ended'});
      await t.pumpAndSettle();
      // Dismiss by tapping outside scrim (no close [x] button on unified card).
      expect(find.byIcon(CupertinoIcons.xmark), findsNothing);
      await t.tapAt(const Offset(195, 24));
      await t.pumpAndSettle();
      expect(entry, findsOneWidget);
      expect(cancelled, isTrue);
      expect(calls.last.method, 'stopSession');
    },
  );

  testWidgets(
    'saved link opens directly, replacement starts a new session, clear returns home',
    (t) async {
      saved = _url;
      await home(t);
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(WaterCodeEntrySheet), findsNothing);
      expect(calls.map((c) => c.method), ['getSavedUrl', 'startSession']);
      for (final clear in [false, true]) {
        await send(t, {'status': 'need_manual'});
        await t.pumpAndSettle();
        await t.tap(find.text('更换链接'));
        await t.pumpAndSettle();
        expect(find.text('清除已存链接'), findsOneWidget);
        if (clear) {
          await t.tap(find.text('清除已存链接'));
          await t.pumpAndSettle();
          expect(saved, isNull);
          expect(entry, findsOneWidget);
        } else {
          await t.enterText(find.byType(TextField), '${_url}new');
          await t.tap(find.text('保存并打开'));
          await t.pump();
          await t.pump(const Duration(seconds: 1));
          expect(saved, '${_url}new');
          expect(calls.where((c) => c.method == 'startSession'), hasLength(2));
        }
      }
    },
  );

  testWidgets(
    'pure digits settle in order, count changes do not restart decoding, copy uses all digits',
    (t) async {
      await page(t);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('用水码'), findsNothing);
      await send(t, _active(cooldown: 39));
      final prefix = find.text(_digits(0).substring(0, 2));
      expect(t.widget<Text>(prefix).style!.color, const Color(0xff356ac3));
      Text slot(int i) => t.widget<Text>(find.byKey(ValueKey('water-slot-$i')));
      for (final elapsed in [0, 260, 160, 160, 160].asMap().entries) {
        await t.pump(Duration(milliseconds: elapsed.value));
        for (var i = 0; i < 4; i++) {
          expect(slot(i).data, matches(RegExp(r'^\d$')));
          expect(slot(i).style!.color, const Color(0xff356ac3));
          if (i < elapsed.key) expect(slot(i).data, _digits(0)[i + 2]);
        }
      }
      await t.pumpAndSettle();
      expect(find.text('有效 360 分钟 · 多设备可用'), findsOneWidget);
      expect(find.text('50'), findsOneWidget);
      expect(find.text('可用'), findsNothing);
      expect(find.text('次'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(Image), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w.runtimeType.toString().toLowerCase().contains('qrcode'),
        ),
        findsNothing,
      );
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('重新获取 38s'));
      await t.pump();
      expect(calls.last.method, 'startSession');
      await t.tap(find.byKey(const ValueKey('water-slot-1')));
      await t.pump();
      expect(copied == _digits(0), isTrue);
      final toastFinder = find.text('已复制');
      expect(toastFinder, findsOneWidget);
      final toastText = t.widget<Text>(toastFinder);
      final toastGlass = find
          .ancestor(of: toastFinder, matching: find.byType(DecoratedBox))
          .first;
      final toastDecoration =
          t.widget<DecoratedBox>(toastGlass).decoration as ShapeDecoration;
      expect(
        toastDecoration.color,
        const Color(0xff1b1a18).withValues(alpha: .88),
      );
      final effectiveBg = Color.alphaBlend(
        toastDecoration.color!,
        const Color(0xfff2f0ea),
      );
      final fgLum = toastText.style!.color!.computeLuminance();
      final bgLum = effectiveBg.computeLuminance();
      final lighter = fgLum > bgLum ? fgLum : bgLum;
      final darker = fgLum > bgLum ? bgLum : fgLum;
      expect((lighter + 0.05) / (darker + 0.05), greaterThanOrEqualTo(4.5));
      final beforeCountChange = t.element(
        find.byKey(const ValueKey('water-slot-3')),
      );
      await send(t, _active(uses: 5));
      expect(slot(3).data, _digits(0)[5]);
      expect(
        t.element(find.byKey(const ValueKey('water-slot-3'))),
        same(beforeCountChange),
      );
      expect(t.widget<Text>(find.text('5').first).style!.color, isNotNull);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Text &&
              w.data == '5' &&
              w.style?.color == const Color(0xffd95338),
        ),
        findsOneWidget,
      );
      await t.tap(find.text('重新获取'));
      await t.pump();
      expect(calls.last.arguments, {'action': 'reacquire'});
      await send(t, _active(seed: 1));
      await t.pump(const Duration(milliseconds: 750));
      expect(slot(0).data, _digits(1)[2]);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 6));
      expect(cancelled, isTrue);
      expect(t.takeException(), isNull);
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'end hides code, acquire is blue and an unconfirmed action offers the raw page',
    (t) async {
      await page(t);
      await send(t, _active());
      await t.tap(find.text('立即结束'));
      await t.pump();
      expect(calls.last.arguments, {'action': 'end'});
      await send(t, {..._active(), 'status': 'ready'});
      await t.pumpAndSettle();
      for (var i = 0; i < 6; i++) {
        expect(find.byKey(ValueKey('water-placeholder-$i')), findsOneWidget);
      }
      expect(find.text('轻触复制'), findsNothing);
      expect(calls.where((c) => c.method == 'openRawWebView'), isEmpty);
      // Right after ending, acquire enters a 3-second cooldown before becoming clickable.
      expect(find.text('获取用水码 3s'), findsOneWidget);
      await t.tap(find.text('获取用水码 3s'));
      await t.pump();
      expect(calls.last.arguments, {'action': 'end'});
      await t.pump(const Duration(seconds: 3));
      expect(find.text('获取用水码'), findsOneWidget);
      final button = t.widget<FilledButton>(find.byType(FilledButton));
      expect(
        button.style!.backgroundColor!.resolve({}),
        const Color(0xff356ac3),
      );
      await t.tap(find.text('获取用水码'));
      await t.pump();
      expect(calls.last.arguments, {'action': 'acquire'});
      await t.pump(const Duration(seconds: 11));
      expect(find.text('查看原网页'), findsNothing);
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      await t.tap(find.text('重试'));
      await t.pump();
      expect(calls.last.method, 'refresh');
      await send(t, {'status': 'blocked'});
      await t.pumpAndSettle();
      expect(find.textContaining('VPN'), findsOneWidget);
      await t.tap(find.text('查看原网页'));
      expect(calls.last.method, 'openRawWebView');
      expect(find.text('更换链接'), findsOneWidget);
    },
  );

  testWidgets(
    'capsule dismisses outside and dispatches refresh, raw and launcher',
    (t) async {
      await page(t);
      await send(t, _active());
      await t.pumpAndSettle();
      await menu(t);
      expect(find.text('更换链接'), findsOneWidget);
      expect(find.text('设为直达页'), findsNothing);
      await t.tapAt(const Offset(10, 100));
      await t.pump();
      expect(find.text('更换链接'), findsNothing);
      for (final item in {
        '查看原网页': 'openRawWebView',
        '打开易校园': 'launchPackage',
        '刷新页面': 'refresh',
      }.entries) {
        await menu(t);
        await t.tap(find.text(item.key));
        await t.pump();
        expect(calls.last.method, item.value);
      }
      await send(t, {'status': 'error'});
      await t.pumpAndSettle();
      expect(find.text('查看原网页'), findsOneWidget);
    },
  );

  testWidgets(
    'native start failure provides both fallback controls on narrow screens',
    (t) async {
      startOk = false;
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 540);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      await page(t);
      await t.pumpAndSettle();
      expect(find.text('查看原网页'), findsOneWidget);
      expect(find.text('更换链接'), findsOneWidget);
      await send(t, _active(cooldown: 39));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'dark theme adapts page, digits, primary button, and entry sheet',
    (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: const WaterCodePage(),
      ),
    );
    await t.pump();
    final scaffold = t.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor!.computeLuminance(), lessThan(0.08));
    await send(t, _active());
    final slot0 = t.widget<Text>(find.byKey(const ValueKey('water-slot-0')));
    expect(slot0.style!.color, const Color(0xFF5B9BFF));
    final primaryBtn = t.widget<FilledButton>(
      find.widgetWithText(FilledButton, '重新获取'),
    );
    expect(
      primaryBtn.style!.backgroundColor!.resolve({}),
      const Color(0xFF23334B),
    );
    await t.tap(find.text('立即结束'));
    await send(t, {..._active(), 'status': 'ready'});
    await t.pumpAndSettle();
    await menu(t);
    await t.tap(find.text('更换链接'));
    await t.pumpAndSettle();
    expect(find.byType(WarmGlassSheet), findsNothing);
    expect(find.byType(WarmGlassDragHandle), findsNothing);
    expect(find.byType(WaterCodeEntrySheet), findsOneWidget);
    expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'water code entry card stays fixed with zero displacement across IME changes',
    (t) async {
    await home(t);
    await t.pumpAndSettle();
    final sheetFinder = find.byType(WaterCodeUnifiedCard);
    final fieldFinder = find.byType(TextField);
    expect(sheetFinder, findsOneWidget);
    // Plan 2A: keyboard-bearing water entry card skips full-screen real-time
    // blur on both outer WarmGlassBackdrop and card surface.
    expect(
      find.descendant(
        of: find.byType(WarmGlassBackdrop),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
    expect(
        find.descendant(of: sheetFinder, matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    // No drag handle on floating card; "用水码" title lives outside SingleChildScrollView.
    expect(find.byType(WarmGlassDragHandle), findsNothing);
    final titleFinder = find.descendant(
      of: sheetFinder,
      matching: find.text('用水码'),
    );
    expect(titleFinder, findsOneWidget);
    expect(
      find.ancestor(
        of: titleFinder,
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
    // Tapping "粘贴" fills text without requesting focus / popping keyboard.
    await t.tap(find.text('粘贴'));
    await t.pump();
    final editableBeforeFocus = t.state<EditableTextState>(
      find.byType(EditableText),
    );
    expect(editableBeforeFocus.widget.controller.text, _url);
    expect(editableBeforeFocus.widget.focusNode.hasFocus, isFalse);

    final sheetElement = t.element(sheetFinder);
    final titleTopInitial = t.getTopLeft(titleFinder).dy;
    final cardTopInitial = t.getTopLeft(sheetFinder).dy;
    await t.tap(fieldFinder);
    await t.pump();
    final editable = t.state<EditableTextState>(find.byType(EditableText));
    expect(editable.widget.focusNode.hasFocus, isTrue);

    // Simulate gradual Android soft keyboard animation: zero displacement!
    for (final bottom in [60.0, 180.0, 300.0, 0.0]) {
      t.view.viewInsets = FakeViewPadding(bottom: bottom);
      await t.pump();
      expect(t.element(sheetFinder), same(sheetElement));
      expect(editable.widget.focusNode.hasFocus, isTrue);
      expect(MediaQuery.viewInsetsOf(t.element(fieldFinder)).bottom, 0.0);
      expect(t.getTopLeft(titleFinder).dy, closeTo(titleTopInitial, 0.1));
      expect(t.getTopLeft(sheetFinder).dy, closeTo(cardTopInitial, 0.1));
    }
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'container transform morphs from today tile to golden position, hides source without ghosting, and restores on close',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      t.view.padding = const FakeViewPadding(top: 44, bottom: 34);
      t.view.viewPadding = const FakeViewPadding(top: 44, bottom: 34);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetPadding);
      addTearDown(t.view.resetViewPadding);

      final state = _HomeState(await SharedPreferences.getInstance());
      await t.pumpWidget(RenaiApp(state: state));
      await t.pumpAndSettle();
      calls.clear();

      await t.ensureVisible(entry);
      final sourceOpacityFinder = find
          .ancestor(of: entry, matching: find.byType(Opacity))
          .first;
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 1.0);
      final sourceDrop = find.descendant(
        of: entry,
        matching: find.byIcon(CupertinoIcons.drop),
      );
      expect(sourceDrop, findsOneWidget);
      expect(t.widget<Icon>(sourceDrop).size, 20);
      expect(t.widget<Icon>(sourceDrop).color, const Color(0xFF9E5535));
      expect(
        find.ancestor(
          of: sourceDrop,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is SizedBox && widget.width == 22 && widget.height == 22,
          ),
        ),
        findsOneWidget,
      );
      final sourceRect = t.getRect(sourceOpacityFinder);

      await t.tap(entry);
      await t.pump();
      await t.pump();

      // Source tile is hidden immediately once the morph route is pushed.
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 0.0);
      final morphFinder = find.byKey(const ValueKey('water-morph-container'));
      expect(morphFinder, findsOneWidget);

      // Mid-flight (~120ms): morph rect is strictly between source and target,
      // shared GPU icon+title hero is active while real header holds layout at
      // opacity 0, and WaterCodeUnifiedCard stays at full target width (zero reflow).
      await t.pump(const Duration(milliseconds: 120));
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 0.0);
      final midRect = t.getRect(morphFinder);
      expect(midRect.width, greaterThan(sourceRect.width));
      expect(midRect.width, lessThan(350.0));
      expect(
        t.getSize(find.byType(WaterCodeUnifiedCard)).width,
        closeTo(350.0, 0.5),
      );
      expect(
        find.byKey(const ValueKey('warm-morph-shared-icon')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('warm-morph-shared-title')),
        findsOneWidget,
      );
      final sharedIcon = find.byKey(const ValueKey('warm-morph-shared-icon'));
      expect(t.getSize(sharedIcon), const Size(22, 22));
      final sharedScale = t.widget<Transform>(sharedIcon).transform.entry(0, 0);
      expect(sharedScale, inInclusiveRange(1.0, 24 / 22));
      final realHeaderOpacity = find
          .descendant(
            of: find.byType(WarmMorphHeaderSlot),
            matching: find.byType(Opacity),
          )
          .first;
      expect(t.widget<Opacity>(realHeaderOpacity).opacity, 0.0);

      // Settled open state: golden upper-center position with 20dp side margins,
      // shared hero hands off cleanly to real [24x24 icon] + "用水码" header.
      await t.pumpAndSettle();
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 0.0);
      expect(
        find.byKey(const ValueKey('warm-morph-shared-icon')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('warm-morph-shared-title')),
        findsNothing,
      );
      expect(t.widget<Opacity>(realHeaderOpacity).opacity, 1.0);
      expect(
        find.descendant(
          of: find.byType(WarmMorphHeaderSlot),
          matching: find.byIcon(CupertinoIcons.drop),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(WarmMorphHeaderSlot),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is SizedBox && widget.width == 24 && widget.height == 24,
          ),
        ),
        findsOneWidget,
      );
      final settledRect = t.getRect(morphFinder);
      expect(settledRect.left, closeTo(20.0, 0.5));
      expect(settledRect.right, closeTo(370.0, 0.5));
      final expectedTop = ((844.0 - settledRect.height) * 0.34).clamp(
        44.0 + 76.0,
        44.0 + 150.0,
      );
      expect(settledRect.top, closeTo(expectedTop, 1.0));

      // Dismiss by tapping scrim below the card:
      // At 125ms into the 270ms close (rawT ≈ 0.54 <= 0.55), body opacity has
      // already hit 0.0 (zero edge text clipping) while shared hero flies back.
      await t.tapAt(const Offset(195, 760));
      await t.pump();
      await t.pump(const Duration(milliseconds: 125));
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 0.0);
      expect(
        find.byKey(const ValueKey('warm-morph-shared-icon')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('warm-morph-shared-title')),
        findsOneWidget,
      );
      final bodyOpacityFinder = find
          .descendant(
            of: find.byType(WarmMorphBodySlot),
            matching: find.byType(Opacity),
          )
          .last;
      expect(t.widget<Opacity>(bodyOpacityFinder).opacity, 0.0);

      // After reverse animation finishes, source tile cleanly takes over.
      await t.pumpAndSettle();
      expect(find.byType(WaterCodeUnifiedCard), findsNothing);
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 1.0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'interrupting container transform mid-open reverses cleanly and restores source tile',
    (t) async {
      await home(t);
      await t.pump();
      final sourceOpacityFinder = find
          .ancestor(of: entry, matching: find.byType(Opacity))
          .first;
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 0.0);

      // Interrupt mid-open at 140ms by tapping outside the expanding card.
      // Remaining reverse time from rawT ≈ 0.41 is ~111ms; at +40ms it is
      // still flying back (source hidden) before settling back to opacity 1.
      await t.pump(const Duration(milliseconds: 140));
      await t.tapAt(const Offset(195, 20));
      await t.pump();
      await t.pump(const Duration(milliseconds: 40));
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 0.0);

      await t.pumpAndSettle();
      expect(find.byType(WaterCodeUnifiedCard), findsNothing);
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 1.0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion falls back without morphing or hiding the source tile',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);

      final state = _HomeState(await SharedPreferences.getInstance());
      await t.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: RenaiApp(state: state),
        ),
      );
      await t.pumpAndSettle();
      await t.ensureVisible(entry);
      final sourceOpacityFinder = find
          .ancestor(of: entry, matching: find.byType(Opacity))
          .first;
      await t.tap(entry);
      await t.pumpAndSettle();

      expect(find.byType(WaterCodeUnifiedCard), findsOneWidget);
      expect(find.byKey(const ValueKey('water-morph-container')), findsNothing);
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 1.0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'saved link morphs directly to visual center, pre-starts sync outside clip, renders 6 equal placeholders, and softens all 3 loading phases',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      t.view.padding = const FakeViewPadding(top: 44, bottom: 34);
      t.view.viewPadding = const FakeViewPadding(top: 44, bottom: 34);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetPadding);
      addTearDown(t.view.resetViewPadding);

      saved = _url;
      final state = _HomeState(await SharedPreferences.getInstance());
      await t.pumpWidget(RenaiApp(state: state));
      await t.pumpAndSettle();
      calls.clear();

      await t.ensureVisible(entry);
      final sourceOpacityFinder = find
          .ancestor(of: entry, matching: find.byType(Opacity))
          .first;

      await t.tap(entry);
      await t.pump();
      await t.pump();

      // Frame 0: AndroidView pre-starts outside the morph ClipPath & container.
      final hostFinder = find.byKey(const ValueKey('water-background-host'));
      final morphFinder = find.byKey(const ValueKey('water-morph-container'));
      expect(hostFinder, findsOneWidget);
      expect(
        find.ancestor(of: hostFinder, matching: morphFinder),
        findsNothing,
      );
      expect(calls.map((c) => c.method), ['getSavedUrl', 'startSession']);

      // Frame 0 full skeleton lock: 6 placeholders + primary "获取用水码" button
      // rendered immediately, zero LinearProgressIndicator, zero CircularProgressIndicator.
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('获取用水码'), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.xmark), findsNothing);
      expect(find.byKey(const ValueKey('water-more-button')), findsOneWidget);

      // Let 340ms morph land at visual center; still within 300ms silent grace.
      await t.pump(const Duration(milliseconds: 400));
      final settledRect = t.getRect(morphFinder);
      expect(settledRect.left, closeTo(20.0, 0.5));
      expect(settledRect.right, closeTo(370.0, 0.5));
      expect(settledRect.center.dy, closeTo(844.0 / 2.0, 4.0));
      expect(find.text('正在同步用水码…'), findsNothing);

      // Verify 6 strictly equal-width, evenly spaced, centered placeholders.
      final slotRects = List.generate(
        6,
        (i) => t.getRect(find.byKey(ValueKey('water-placeholder-$i'))),
      );
      for (var i = 0; i < 6; i++) {
        expect(slotRects[i].width, closeTo(38.0, 0.5));
        if (i > 0) {
          expect(
            slotRects[i].center.dx - slotRects[i - 1].center.dx,
            closeTo(38.0, 0.5),
          );
        }
      }
      final placeholderMid = (slotRects.first.left + slotRects.last.right) / 2;
      expect(placeholderMid, closeTo(settledRect.center.dx, 1.5));

      // After >300ms post-landing (still loading): calm status transitions to
      // "正在同步用水码…" and primary button softly dims to 0.78 without greying.
      await t.pump(const Duration(milliseconds: 350));
      expect(find.text('正在同步用水码…'), findsOneWidget);
      final slowOpacity = t.widget<AnimatedOpacity>(
        find
            .ancestor(
              of: find.widgetWithText(FilledButton, '获取用水码'),
              matching: find.byType(AnimatedOpacity),
            )
            .first,
      );
      expect(slowOpacity.opacity, closeTo(0.78, 0.01));

      // Ready arrives -> seamless recovery to opacity 1.0.
      await send(t, {'status': 'ready'});
      await t.pumpAndSettle();
      expect(find.text('用水码已就绪'), findsOneWidget);

      // Load 2: tap "获取用水码" -> 250ms silent grace (no loader before 250ms),
      // then in-place DotMatrixLoader after >250ms while keeping primary blue!
      final acquireBtnFinder = find.widgetWithText(FilledButton, '获取用水码');
      final acquireSizeBefore = t.getSize(acquireBtnFinder);
      await t.tap(find.text('获取用水码'));
      await t.pump();
      expect(calls.last.arguments, {'action': 'acquire'});
      await t.pump(const Duration(milliseconds: 180));
      expect(find.byType(DotMatrixLoader), findsNothing);
      await t.pump(const Duration(milliseconds: 120));
      expect(find.byType(DotMatrixLoader), findsOneWidget);
      final loaderBtnFinder = find.ancestor(
        of: find.byType(DotMatrixLoader),
        matching: find.byType(FilledButton),
      );
      expect(t.getSize(loaderBtnFinder), equals(acquireSizeBefore));
      expect(
        t
            .widget<FilledButton>(loaderBtnFinder)
            .style!
            .backgroundColor!
            .resolve({}),
        const Color(0xFF356AC3),
      );

      // Code arrives -> loader clears, 6 digits roll in, dual actions appear.
      await send(t, _active(cooldown: 0));
      await t.pumpAndSettle();
      expect(find.byType(DotMatrixLoader), findsNothing);
      expect(find.text('重新获取'), findsOneWidget);
      expect(find.text('立即结束'), findsOneWidget);

      // Load 3: tap "立即结束" -> NO spinner, digits immediately dim to 0.55,
      // and when backend confirms ready, card stays open in standby!
      await t.tap(find.text('立即结束'));
      await t.pump();
      expect(calls.last.arguments, {'action': 'end'});
      expect(find.byType(DotMatrixLoader), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final digitsOpacity = t.widget<AnimatedOpacity>(
        find.byKey(const ValueKey('water-code-active')),
      );
      expect(digitsOpacity.opacity, closeTo(0.55, 0.01));

      await send(t, {'status': 'ready'});
      await t.pumpAndSettle();
      // Stays in unified card (NOT dismissed), back to 6 placeholders + single button.
      expect(find.byType(WaterCodeUnifiedCard), findsOneWidget);
      expect(find.byKey(const ValueKey('water-placeholder-0')), findsOneWidget);
      expect(find.text('获取用水码 3s'), findsOneWidget);

      // Open [...] menu -> "更换链接" glides card UP to keyboardSafe setup mode.
      final centeredTop = t.getRect(morphFinder).top;
      await t.tap(find.byKey(const ValueKey('water-more-button')));
      await t.pump();
      expect(find.byKey(const ValueKey('water-unified-menu')), findsOneWidget);
      await t.tap(find.text('更换链接'));
      await t.pumpAndSettle();
      expect(find.text('保存并打开'), findsOneWidget);
      expect(find.text('清除已存链接'), findsOneWidget);
      expect(t.getRect(morphFinder).top, lessThan(centeredTop));
      expect(views, hasLength(1));

      // Dismiss by tapping scrim -> morphs cleanly back and restores source tile.
      await t.tapAt(const Offset(195, 760));
      await t.pumpAndSettle();
      expect(find.byType(WaterCodeUnifiedCard), findsNothing);
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 1.0);
      expect(cancelled, isTrue);
      expect(calls.last.method, 'stopSession');
      expect(t.takeException(), isNull);
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  test('WaterCodeSessionCache tracks hot window, live cooldown, generation guard, and clear', () {
      var fakeNow = DateTime(2026, 12, 27, 18, 0, 0);
      final cache = WaterCodeSessionCache.instance;
      cache.resetForTest(clock: () => fakeNow);

      final gen0 = cache.generation;
      expect(
        cache.recordSyncResult(
          WaterCodeState.fromEvent(_active(cooldown: 60)),
          generation: gen0,
        ),
        isTrue,
      );
      expect(cache.isHot, isTrue);
      expect(cache.snapshot!.remainingCooldownSeconds(fakeNow), 60);

      fakeNow = fakeNow.add(const Duration(seconds: 10));
      expect(cache.isHot, isTrue);
      expect(cache.snapshot!.remainingCooldownSeconds(fakeNow), 50);

      fakeNow = fakeNow.add(const Duration(seconds: 6));
      expect(cache.isHot, isFalse);
      expect(cache.snapshot!.remainingCooldownSeconds(fakeNow), 44);

      fakeNow = fakeNow.add(const Duration(seconds: 50));
      expect(cache.snapshot!.remainingCooldownSeconds(fakeNow), 0);

      // Generation guard drops stale read-only writes.
      final gen1 = cache.bumpGeneration();
      expect(
        cache.recordSyncResult(
          const WaterCodeState(WaterStatus.ready),
          generation: gen0,
        ),
        isFalse,
      );
      expect(cache.snapshot!.state.status, WaterStatus.active);
      expect(
        cache.recordSyncResult(
          const WaterCodeState(WaterStatus.ready),
          generation: gen1,
        ),
        isTrue,
      );
      expect(cache.snapshot!.state.code, isNull);

      cache.clearAndBumpGeneration();
      expect(cache.snapshot, isNull);
      expect(cache.generation, greaterThan(gen1));
  });

  testWidgets(
    'reopening within 15s hot window shows cached code statically on frame 0 without replay or startSession, and executes lazy end on tap',
    (t) async {
      var fakeNow = DateTime(2026, 12, 27, 18, 0, 0);
      WaterCodeSessionCache.instance.resetForTest(clock: () => fakeNow);

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      t.view.padding = const FakeViewPadding(top: 44, bottom: 34);
      t.view.viewPadding = const FakeViewPadding(top: 44, bottom: 34);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetPadding);
      addTearDown(t.view.resetViewPadding);

      saved = _url;
      final state = _HomeState(await SharedPreferences.getInstance());
      await t.pumpWidget(RenaiApp(state: state));
      await t.pumpAndSettle();
      calls.clear();

      // First open: receive active code with 40s cooldown, then close card.
      await t.ensureVisible(entry);
      await t.tap(entry);
      await t.pump();
      await t.pump();
      await send(t, _active(cooldown: 40));
      await t.pumpAndSettle();
      await t.tapAt(const Offset(195, 760));
      await t.pumpAndSettle();
      expect(WaterCodeSessionCache.instance.snapshot?.state.code, _digits(0));

      // Advance 10s (still within 15s hot window), clear method logs, and reopen.
      fakeNow = fakeNow.add(const Duration(seconds: 10));
      calls.clear();
      views.clear();

      await t.tap(entry);
      await t.pump();
      await t.pump();

      // Frame 0: cached 6-digit code rendered statically (exact final digits
      // immediately without rolling animation), live remaining cooldown 30s,
      // NO AndroidView mounted and NO startSession called!
      expect(calls.map((c) => c.method), ['getSavedUrl']);
      expect(views, isEmpty);
      expect(find.byKey(const ValueKey('water-background-host')), findsNothing);
      for (var i = 0; i < 4; i++) {
        final slot = t.widget<Text>(find.byKey(ValueKey('water-slot-$i')));
        expect(slot.data, _digits(0)[i + 2]);
      }
      expect(find.text('重新获取 30s'), findsOneWidget);
      expect(find.text('立即结束'), findsOneWidget);

      await t.pumpAndSettle();

      // Tap "立即结束" while in hot window -> lazily mounts host, starts
      // session, receives live active state, and automatically triggers 'end'.
      await t.tap(find.text('立即结束'));
      await t.pump();
      await t.pump();
      expect(calls.where((c) => c.method == 'startSession'), hasLength(1));
      await send(t, _active(cooldown: 29));
      await t.pump();
      expect(calls.last.method, 'triggerAction');
      expect(calls.last.arguments, {'action': 'end'});

      await send(t, {'status': 'ready'});
      await t.pumpAndSettle();
      // Cache immediately reflects standby (no stale 6-digit code).
      expect(WaterCodeSessionCache.instance.snapshot?.state.code, isNull);
      expect(
        WaterCodeSessionCache.instance.snapshot?.state.status,
        WaterStatus.ready,
      );

      await t.tapAt(const Offset(195, 760));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'stale snapshot (>15s) displays immediately at frame 0, revalidates silently via SWR, ignores silent errors, and fades back when expired',
    (t) async {
      var fakeNow = DateTime(2026, 12, 27, 18, 0, 0);
      final cache = WaterCodeSessionCache.instance;
      cache.resetForTest(clock: () => fakeNow);

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      t.view.padding = const FakeViewPadding(top: 44, bottom: 34);
      t.view.viewPadding = const FakeViewPadding(top: 44, bottom: 34);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetPadding);
      addTearDown(t.view.resetViewPadding);

      // Pre-seed stale active snapshot from 25s ago.
      cache.recordSyncResult(
        WaterCodeState.fromEvent(_active(cooldown: 10)),
        generation: cache.generation,
      );
      fakeNow = fakeNow.add(const Duration(seconds: 25));
      expect(cache.isHot, isFalse);

      saved = _url;
      final state = _HomeState(await SharedPreferences.getInstance());
      await t.pumpWidget(RenaiApp(state: state));
      await t.pumpAndSettle();
      calls.clear();

      // Open card -> frame 0 shows cached code statically with clickable
      // "重新获取" (cooldown already expired), NO dashes, NO "正在同步用水码…",
      // while SWR quietly fires startSession in background.
      await t.ensureVisible(entry);
      await t.tap(entry);
      await t.pump();
      await t.pump();
      expect(calls.map((c) => c.method), ['getSavedUrl', 'startSession']);
      expect(find.text('正在同步用水码…'), findsNothing);
      expect(find.byKey(const ValueKey('water-placeholder-0')), findsNothing);
      expect(find.text('重新获取'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        expect(
          t.widget<Text>(find.byKey(ValueKey('water-slot-$i'))).data,
          _digits(0)[i + 2],
        );
      }

      // Silent SWR error does NOT wipe the displayed snapshot or show error UI.
      await send(t, {'status': 'error'});
      await t.pumpAndSettle();
      expect(find.text('重新获取'), findsOneWidget);
      expect(find.text('重试'), findsNothing);

      // Dismiss, reopen stale, and receive 'ready' (expired elsewhere) ->
      // smoothly falls back to 6 equal placeholders + clickable "获取用水码".
      await t.tapAt(const Offset(195, 760));
      await t.pumpAndSettle();
      fakeNow = fakeNow.add(const Duration(seconds: 25));
      await t.tap(entry);
      await t.pump();
      await t.pump();
      await send(t, {'status': 'ready'});
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('water-placeholder-0')), findsOneWidget);
      expect(find.text('获取用水码'), findsOneWidget);

      await t.tapAt(const Offset(195, 760));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'cold-start triggers a single silent read-only warmup 800ms after Today first frame and adopts in-flight warmup without duplicate startSession',
    (t) async {
      var fakeNow = DateTime(2026, 12, 27, 18, 0, 0);
      final cache = WaterCodeSessionCache.instance;
      cache.resetForTest(clock: () => fakeNow);

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      t.view.padding = const FakeViewPadding(top: 44, bottom: 34);
      t.view.viewPadding = const FakeViewPadding(top: 44, bottom: 34);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetPadding);
      addTearDown(t.view.resetViewPadding);

      saved = _url;
      final state = _HomeState(await SharedPreferences.getInstance());
      await t.pumpWidget(RenaiApp(state: state));
      // Clear ColdStartReveal (280ms), still well before the 800ms delay.
      await t.pump(const Duration(milliseconds: 400));
      expect(calls.where((c) => c.method == 'startSession'), isEmpty);
      expect(find.byKey(const ValueKey('water-warmup-host')), findsNothing);

      // Advance past 800ms -> single silent warmup mounts host & starts session.
      await t.pump(const Duration(milliseconds: 500));
      await t.pump();
      expect(find.byKey(const ValueKey('water-warmup-host')), findsOneWidget);
      expect(calls.where((c) => c.method == 'startSession'), hasLength(1));
      expect(calls.where((c) => c.method == 'triggerAction'), isEmpty);

      // Complete warmup -> snapshot cached and temporary warmup host unmounts.
      await send(t, _active(cooldown: 30));
      await t.pump();
      expect(cache.snapshot?.state.code, _digits(0));
      expect(find.byKey(const ValueKey('water-warmup-host')), findsNothing);
      expect(calls.last.method, 'stopSession');

      // Opening card within 15s serves the warmed-up snapshot with 0 new syncs.
      calls.clear();
      await t.ensureVisible(entry);
      await t.tap(entry);
      await t.pump();
      await t.pump();
      expect(calls.map((c) => c.method), ['getSavedUrl']);
      expect(find.text('重新获取 30s'), findsOneWidget);
      await t.pumpAndSettle();
      await t.tapAt(const Offset(195, 760));
      await t.pumpAndSettle();

      // Academic portal session changes must not wipe the independent water-code cache.
      final genBeforeLogout = cache.generation;
      state.simulateLogout();
      await t.pump();
      expect(cache.snapshot?.state.code, _digits(0));
      expect(cache.generation, genBeforeLogout);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'tapping water tile while cold-start warmup is in-flight adopts single sync without duplicate startSession',
    (t) async {
      final cache = WaterCodeSessionCache.instance;
      cache.resetForTest();

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      t.view.padding = const FakeViewPadding(top: 44, bottom: 34);
      t.view.viewPadding = const FakeViewPadding(top: 44, bottom: 34);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetPadding);
      addTearDown(t.view.resetViewPadding);

      saved = _url;
      final state = _HomeState(await SharedPreferences.getInstance());
      await t.pumpWidget(RenaiApp(state: state));
      await t.pumpAndSettle();
      // Trigger the 800ms cold-start warmup and leave it in-flight.
      await t.pump(const Duration(milliseconds: 850));
      await t.pump();
      expect(cache.hasInFlightWarmup, isTrue);
      expect(calls.where((c) => c.method == 'startSession'), hasLength(1));
      expect(views, hasLength(1));

      // User taps water tile mid-warmup: adopts existing host & in-flight sync!
      await t.ensureVisible(entry);
      await t.tap(entry);
      await t.pump();
      await t.pump();
      expect(calls.where((c) => c.method == 'startSession'), hasLength(1));
      expect(views, hasLength(1));
      expect(find.byKey(const ValueKey('water-background-host')), findsNothing);

      // In-flight warmup emits ready -> card updates directly and stays alive.
      await send(t, {'status': 'ready'});
      await t.pumpAndSettle();
      expect(find.text('用水码已就绪'), findsOneWidget);
      expect(find.text('获取用水码'), findsOneWidget);

      // Closing card stops the adopted session and unmounts warmup host.
      await t.tapAt(const Offset(195, 760));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('water-warmup-host')), findsNothing);
      expect(calls.last.method, 'stopSession');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'retry after WAF need_manual dispatches refresh (manualRetry=true) instead of startSession',
    (t) async {
      await page(t);
      await send(t, {
        'status': 'need_manual',
        'message': '当前网络触发安全拦截，请关闭 VPN 或代理后点击重试',
      });
      await t.pumpAndSettle();
      calls.clear();

      await t.tap(find.text('重试'));
      await t.pump();
      expect(calls.map((c) => c.method), ['refresh']);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'snapshots older than 15 minutes are not rendered as active on frame 0',
    (t) async {
      var fakeNow = DateTime(2026, 12, 27, 18, 0, 0);
      final cache = WaterCodeSessionCache.instance;
      cache.resetForTest(clock: () => fakeNow);

      cache.recordSyncResult(
        WaterCodeState.fromEvent(_active(cooldown: 0)),
        generation: cache.generation,
      );
      fakeNow = fakeNow.add(const Duration(minutes: 20));
      expect(cache.hasUsableSnapshot, isFalse);

      saved = _url;
      final state = _HomeState(await SharedPreferences.getInstance());
      await t.pumpWidget(RenaiApp(state: state));
      await t.pumpAndSettle();

      await t.ensureVisible(entry);
      await t.tap(entry);
      await t.pump();
      await t.pump();
      // Should show loading skeleton placeholders, not the 20-minute-old code.
      expect(find.byKey(const ValueKey('water-placeholder-0')), findsOneWidget);
      expect(find.text('重新获取'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'transient loading event during in-flight reacquire preserves action state',
    (t) async {
      await page(t);
      await send(t, _active(seed: 0, cooldown: 0));
      await t.pumpAndSettle();

      await t.tap(find.text('重新获取'));
      await t.pump();
      expect(calls.last.method, 'triggerAction');
      expect(calls.last.arguments, {'action': 'reacquire'});

      // Native emits loading during on-demand token exchange.
      await send(t, {'status': 'loading'});
      await t.pump();
      // Still stays on active card instead of dropping back to loading skeleton.
      expect(find.byKey(const ValueKey('water-placeholder-0')), findsNothing);

      // Final regenerated code arrives and updates UI cleanly.
      await send(t, _active(seed: 2, cooldown: 10));
      await t.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        expect(
          t.widget<Text>(find.byKey(ValueKey('water-slot-$i'))).data,
          _digits(2)[i + 2],
        );
      }
      expect(t.takeException(), isNull);
    },
  );

  test(
    'offline authorize URL converts Http/http/https to exact getCodeV2 and rejects bad unionid',
    () async {
      const fakeUnionId = '1234567890123456789';
      const expectedGetCodeV2 =
          'https://open.xiaofubao.com/routeauth/auth/route/ua/authorize/getCodeV2'
          '?ymAppId=2402536380937764865'
          '&callbackUrl=https%3A%2F%2Fykt.tjrac.edu.cn%2Fuias%2Fauthentication%2Findex%2Feschool%2Fcallback%3FappEnvIp%3Dhttp%253A%252F%252Fykt.tjrac.edu.cn%252Fuwc_webapp%252F%2523%252Fhome%26appId%3D615c5336e3784f70826cf65f8e1d5fde'
          '&authType=2'
          '&authAppid=16314038'
          '&unionid=$fakeUnionId';

      for (final raw in [
        '  Http://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=$fakeUnionId  ',
        'http://ykt.tjrac.edu.cn/uias/eschool/authorize/url/?foo=1&unionid=$fakeUnionId',
        'https://YKT.TJRAC.EDU.CN/uias/eschool/authorize/url?unionid=$fakeUnionId',
      ]) {
        final resolved = resolveWaterEntryUrl(raw);
        expect(resolved.kind, WaterEntryUrlKind.convertedFromAuthorize);
        expect(resolved.resolvedUrl, expectedGetCodeV2);
        expect(isWaterUrl(raw), isTrue);

        calls.clear();
        saved = null;
        expect(await WaterCodeBridge.saveUrl(raw), isTrue);
        expect(saved, expectedGetCodeV2);
      }

      // Direct getCodeV2 remains backward-compatible with exact encoding preserved.
      calls.clear();
      saved = null;
      final direct = resolveWaterEntryUrl(expectedGetCodeV2);
      expect(direct.kind, WaterEntryUrlKind.directGetCodeV2);
      expect(direct.resolvedUrl, expectedGetCodeV2);
      expect(await WaterCodeBridge.saveUrl(expectedGetCodeV2), isTrue);
      expect(saved, expectedGetCodeV2);

      // uwc_webapp short link is recognized separately.
      const uwcShort = 'http://ykt.tjrac.edu.cn/uwc_webapp/#/home?token=demo';
      expect(resolveWaterEntryUrl(uwcShort).kind, WaterEntryUrlKind.uwcShortLink);

      // Missing or invalid unionid must be rejected without leaking unionid plaintext.
      for (final bad in [
        'Http://ykt.tjrac.edu.cn/uias/eschool/authorize/url',
        'http://ykt.tjrac.edu.cn/uias/eschool/authorize/url?foo=bar',
        'https://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=',
        'Http://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=12345',
        'http://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=abc123456',
        'https://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=123456789012345678901234567890123',
      ]) {
        calls.clear();
        final resolved = resolveWaterEntryUrl(bad);
        expect(resolved.kind, WaterEntryUrlKind.invalidAuthorizeUnionId);
        expect(resolved.isValid, isFalse);
        expect(resolved.errorMessage, isNotNull);
        expect(resolved.errorMessage!, isNot(contains('abc123456')));
        expect(resolved.errorMessage!, isNot(contains('1234567890')));
        expect(await WaterCodeBridge.saveUrl(bad), isFalse);
        expect(calls, isEmpty);
      }

      // Clipboard fingerprint must never contain plaintext unionid.
      final fp = waterAuthorizeClipboardFingerprint(
        'Http://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=$fakeUnionId',
      );
      expect(fp, isNot(contains(fakeUnionId)));
    },
  );

  testWidgets(
    'slim setup card opens illustrated tutorial screen, removes accessibility water capture, validates bad authorize URL, and handles return-to-paste + foreground resume',
    (t) async {
      const fakeUnionId = '1234567890123456789';
      const rawAuthorize =
          'Http://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=$fakeUnionId';
      const expectedGetCodeV2 = '$waterLongTermGetCodeV2Prefix$fakeUnionId';

      String clipboardText = ' $_url ';
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') return {'text': clipboardText};
        if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
        return null;
      });

      await home(t);
      await t.pumpAndSettle();

      // Slim setup card shows compact tutorial row and zero accessibility water capture entries.
      expect(find.text('15 秒断网获取长效链接'), findsOneWidget);
      expect(find.text('免抓包 · 绑定一次自动续期'), findsOneWidget);
      expect(find.text('图文教程'), findsOneWidget);
      expect(find.textContaining('无障碍一键获取'), findsNothing);

      // Invalid authorize link shows friendly unionid error without saving.
      await t.enterText(
        find.byType(TextField),
        'Http://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=notdigits',
      );
      await t.tap(find.text('保存并打开'));
      await t.pump();
      expect(
        find.text('该易校园授权链接中的 unionid 无效（需为 6-32 位纯数字），请重新复制完整链接'),
        findsOneWidget,
      );
      expect(saved, isNull);

      // Tap tutorial entry -> slides in horizontally via global WarmSlidePageTransitionsBuilder.
      await t.tap(find.byKey(const ValueKey('water-tutorial-entry')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
      expect(find.byType(WaterLinkTutorialScreen), findsOneWidget);
      final midTransitionLeft = t
          .getTopLeft(find.byType(WaterLinkTutorialScreen))
          .dx;
      expect(midTransitionLeft, greaterThan(0));
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.byType(WaterLinkTutorialScreen)).dx,
        closeTo(0, 0.5),
      );
      expect(find.text('长效水码获取教程'), findsOneWidget);
      expect(find.text('停在统一水控入口'), findsOneWidget);
      expect(find.text('开启飞行模式并点击'), findsOneWidget);
      expect(find.text('报错页复制链接'), findsOneWidget);
      await t.scrollUntilVisible(
        find.textContaining('VPN'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('返回仁爱校园粘贴保存'), findsOneWidget);
      expect(find.textContaining('VPN'), findsOneWidget);
      expect(find.textContaining(fakeUnionId), findsNothing);

      // Bottom "去易校园操作" and "我已复制，返回粘贴" must both have balanced widths.
      final openCampusWidth = t
          .getSize(find.byKey(const ValueKey('water-tutorial-open-campus')))
          .width;
      final returnPasteWidth = t
          .getSize(find.byKey(const ValueKey('water-tutorial-return-paste')))
          .width;
      expect(openCampusWidth, greaterThan(120));
      expect(returnPasteWidth, greaterThan(150));

      // Bottom "去易校园操作" launches 易校园 via external_app_launcher.
      await t.tap(find.byKey(const ValueKey('water-tutorial-open-campus')));
      await t.pump();
      expect(calls.last.method, 'launchPackage');
      expect(calls.last.arguments, {'packageName': yixiaoyuanPackageName});

      // Bottom "我已复制，返回粘贴" pops back and triggers authorize link confirmation.
      clipboardText = rawAuthorize;
      await t.tap(find.byKey(const ValueKey('water-tutorial-return-paste')));
      await t.pumpAndSettle();

      expect(
        find.text('检测到易校园断网水控链接，是否转为长效入口并保存？'),
        findsOneWidget,
      );
      expect(find.textContaining(fakeUnionId), findsNothing);

      // Confirm conversion & save -> stores exact getCodeV2, shows toast, and starts session.
      await t.tap(find.text('转为长效并保存'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 450));
      expect(saved, expectedGetCodeV2);
      expect(find.text('已转为长效水控入口并加密保存'), findsOneWidget);
      expect(calls.last.method, 'startSession');

      // Native session lands in ready state; overflow menu has no accessibility capture entry.
      await send(t, {'status': 'ready'});
      await t.pumpAndSettle();
      expect(find.text('用水码已就绪'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('water-more-button')));
      await t.pump();
      expect(find.textContaining('无障碍'), findsNothing);
      await t.tapAt(const Offset(10, 100));
      await t.pump();

      // Resuming again with the same clipboard link must not re-prompt.
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(milliseconds: 220));
      await t.pumpAndSettle();
      expect(
        find.text('检测到易校园断网水控链接，是否转为长效入口并保存？'),
        findsNothing,
      );

      // Resuming with a NEW authorize link in code mode prompts cleanly.
      const fakeUnionId2 = '9876543210987654321';
      clipboardText =
          'https://ykt.tjrac.edu.cn/uias/eschool/authorize/url/?unionid=$fakeUnionId2';
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(milliseconds: 220));
      await t.pumpAndSettle();
      expect(
        find.text('检测到易校园断网水控链接，是否转为长效入口并保存？'),
        findsOneWidget,
      );
      expect(find.textContaining(fakeUnionId2), findsNothing);
      await t.tap(find.text('暂不'));
      await t.pumpAndSettle();

      await t.pump(const Duration(seconds: 3));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('WaterLinkTutorialScreen renders cleanly in dark mode', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: const WaterLinkTutorialScreen(),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('长效水码获取教程'), findsOneWidget);
    expect(find.text('去易校园操作'), findsOneWidget);
    expect(find.text('我已复制，返回粘贴'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
