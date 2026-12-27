// Use the same SDK controls as the application.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/platform/external_app_launcher.dart';
import 'package:renai_campus/core/ui/warm_glass_sheet.dart';
import 'package:renai_campus/core/ui/warm_morph_card_dialog.dart';
import 'package:renai_campus/features/water/water_code.dart';
import 'package:renai_campus/features/water/water_code_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _url = 'https://example.invalid/';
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

  @override
  bool get hasSession => true;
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

  test('only absolute HTTP(S) links with a host can be saved', () {
    for (final valid in [
      '  $_url ',
      'http://example.invalid:80/a',
      'http://example.invalid/start?from=app#/menu',
      'https://open.xiaofubao.com/routeauth/auth/route/ua/authorize/getCodeV2?appId=demo&state=1',
      'https://open.xiaofubao.com/open/third/authorize/getCodeV2?appId=demo&state=1',
      'HTTP://example.invalid/',
      'HTTPS://example.invalid/#/',
    ]) {
      expect(isWaterUrl(valid), isTrue);
    }
    for (final invalid in [
      null,
      '',
      '  ',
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
      expect(isWaterUrl(invalid), isFalse);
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
    await t.tap(find.byIcon(Icons.more_horiz));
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
      const entry = 'http://example.invalid/start?from=app#/menu';
      expect(await WaterCodeBridge.saveUrl(' $entry '), isTrue);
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
    'first tap validates, pastes, saves, and routes from the unchanged home tile',
    (t) async {
      await home(t);
      await t.pumpAndSettle();
      expect(find.byType(WaterCodeEntrySheet), findsOneWidget);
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
      await t.tap(find.text('保存并打开'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(saved, _url);
      expect(find.byType(WaterCodePage), findsOneWidget);
      expect(calls.last.method, 'startSession');
      await send(t, {'status': 'ended'});
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.close));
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
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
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
        const Color(0xfff6f5f0),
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
      expect(find.text('--'), findsOneWidget);
      expect(find.text('----'), findsOneWidget);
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

  testWidgets('dark theme adapts page, digits, primary button, and entry sheet', (
    t,
  ) async {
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
  });

  testWidgets('water code entry card stays fixed with zero displacement across IME changes', (
    t,
  ) async {
    await home(t);
    await t.pumpAndSettle();
    final sheetFinder = find.byType(WaterCodeEntrySheet);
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
      find.descendant(
        of: sheetFinder,
        matching: find.byType(BackdropFilter),
      ),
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
  });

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
      // opacity 0, and WaterCodeEntrySheet stays at full target width (zero reflow).
      await t.pump(const Duration(milliseconds: 120));
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 0.0);
      final midRect = t.getRect(morphFinder);
      expect(midRect.width, greaterThan(sourceRect.width));
      expect(midRect.width, lessThan(350.0));
      expect(t.getSize(find.byType(WaterCodeEntrySheet)).width, closeTo(350.0, 0.5));
      expect(find.byKey(const ValueKey('warm-morph-shared-icon')), findsOneWidget);
      expect(find.byKey(const ValueKey('warm-morph-shared-title')), findsOneWidget);
      final realHeaderOpacity = find
          .descendant(
            of: find.byType(WarmMorphHeaderSlot),
            matching: find.byType(Opacity),
          )
          .first;
      expect(t.widget<Opacity>(realHeaderOpacity).opacity, 0.0);

      // Settled open state: golden upper-center position with 20dp side margins,
      // shared hero hands off cleanly to real [30x30 icon] + "用水码" header.
      await t.pumpAndSettle();
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 0.0);
      expect(find.byKey(const ValueKey('warm-morph-shared-icon')), findsNothing);
      expect(find.byKey(const ValueKey('warm-morph-shared-title')), findsNothing);
      expect(t.widget<Opacity>(realHeaderOpacity).opacity, 1.0);
      expect(
        find.descendant(
          of: find.byType(WarmMorphHeaderSlot),
          matching: find.byIcon(Icons.water_drop_outlined),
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
      expect(find.byKey(const ValueKey('warm-morph-shared-icon')), findsOneWidget);
      expect(find.byKey(const ValueKey('warm-morph-shared-title')), findsOneWidget);
      final bodyOpacityFinder = find
          .descendant(
            of: find.byType(WarmMorphBodySlot),
            matching: find.byType(Opacity),
          )
          .first;
      expect(t.widget<Opacity>(bodyOpacityFinder).opacity, 0.0);

      // After reverse animation finishes, source tile cleanly takes over.
      await t.pumpAndSettle();
      expect(find.byType(WaterCodeEntrySheet), findsNothing);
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
      expect(find.byType(WaterCodeEntrySheet), findsNothing);
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 1.0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'campus screen water row morphs cleanly and restores opacity after dismiss',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      t.view.viewPadding = const FakeViewPadding(top: 44, bottom: 34);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetViewPadding);

      final state = _HomeState(await SharedPreferences.getInstance());
      await t.pumpWidget(RenaiApp(state: state));
      await t.pumpAndSettle();

      await t.tap(find.text('校园'));
      await t.pumpAndSettle();

      final campusRow = find.byKey(const ValueKey('campus-water-code'));
      await t.ensureVisible(campusRow);
      final rowOpacityFinder = find
          .ancestor(of: campusRow, matching: find.byType(Opacity))
          .first;
      expect(t.widget<Opacity>(rowOpacityFinder).opacity, 1.0);

      await t.tap(campusRow);
      await t.pump();
      await t.pump();
      expect(t.widget<Opacity>(rowOpacityFinder).opacity, 0.0);
      expect(find.byKey(const ValueKey('water-morph-container')), findsOneWidget);

      await t.pumpAndSettle();
      expect(find.byType(WaterCodeEntrySheet), findsOneWidget);
      expect(t.widget<Opacity>(rowOpacityFinder).opacity, 0.0);

      await t.tapAt(const Offset(195, 760));
      await t.pumpAndSettle();
      expect(find.byType(WaterCodeEntrySheet), findsNothing);
      expect(t.widget<Opacity>(rowOpacityFinder).opacity, 1.0);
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

      expect(find.byType(WaterCodeEntrySheet), findsOneWidget);
      expect(find.byKey(const ValueKey('water-morph-container')), findsNothing);
      expect(t.widget<Opacity>(sourceOpacityFinder).opacity, 1.0);
      expect(t.takeException(), isNull);
    },
  );
}
