// Use the same SDK controls as the application.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/platform/external_app_launcher.dart';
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
  String? saved;
  String? copied;
  bool cancelled = false;
  bool startOk = true;
  final entry = find.byKey(const ValueKey('today-water-code'));

  test('only absolute HTTP(S) links with a host can be saved', () {
    for (final valid in [
      '  $_url ',
      'http://example.invalid:80/a',
      'HTTPS://example.invalid/#/',
    ]) {
      expect(isWaterUrl(valid), isTrue);
    }
    for (final invalid in [
      null,
      '',
      '  ',
      'javascript:void(0)',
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
        'ended',
        'need_manual',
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
        if (status == 'ended') expect(state.prefix, isNotEmpty);
        if (status == 'need_manual') {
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
    cancelled = false;
    startOk = true;
    copied = saved = null;
    messenger.setMockMethodCallHandler(_methods, (call) async {
      calls.add(call);
      switch (call.method) {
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

  testWidgets(
    'first tap validates, pastes, saves, and routes from the unchanged home tile',
    (t) async {
      await home(t);
      await t.pumpAndSettle();
      expect(find.byType(WaterCodeEntrySheet), findsOneWidget);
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
      await send(t, _active(cooldown: 39));
      Text slot(int i) => t.widget<Text>(find.byKey(ValueKey('water-slot-$i')));
      for (final elapsed in [0, 260, 160, 160, 160].asMap().entries) {
        await t.pump(Duration(milliseconds: elapsed.value));
        for (var i = 0; i < 4; i++) {
          expect(slot(i).data, matches(RegExp(r'^\d$')));
          expect(
            slot(i).style!.color,
            i < elapsed.key ? const Color(0xff1b1a18) : const Color(0xff2a7bf6),
          );
        }
      }
      await t.pumpAndSettle();
      expect(find.text('有效 360 分钟 · 多设备可用'), findsOneWidget);
      expect(find.text('50'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(Image), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w.runtimeType.toString().toLowerCase().contains('qrcode'),
        ),
        findsNothing,
      );
      await t.tap(find.text('重新获取 39s'));
      await t.pump();
      expect(calls.last.method, 'startSession');
      await t.tap(find.byKey(const ValueKey('water-slot-1')));
      await t.pump();
      expect(copied == _digits(0), isTrue);
      expect(find.text('已复制'), findsOneWidget);
      await send(t, _active(uses: 5));
      expect(slot(3).style!.color, const Color(0xff1b1a18));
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
      expect(slot(0).style!.color, const Color(0xff2a7bf6));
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
      await send(t, {..._active(), 'status': 'ended'});
      await t.pumpAndSettle();
      expect(find.text('----'), findsOneWidget);
      expect(find.text('已结束'), findsOneWidget);
      expect(find.text('轻触复制'), findsNothing);
      final button = t.widget<FilledButton>(find.byType(FilledButton));
      expect(
        button.style!.backgroundColor!.resolve({}),
        const Color(0xff2a7bf6),
      );
      await t.tap(find.text('获取水码'));
      await t.pump();
      expect(calls.last.arguments, {'action': 'acquire'});
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      await t.tap(find.text('查看原网页'));
      expect(calls.last.method, 'openRawWebView');
      expect(find.text('更换链接'), findsOneWidget);
    },
  );

  testWidgets(
    'capsule dismisses outside and dispatches refresh, pin, raw and launcher',
    (t) async {
      await page(t);
      await send(t, _active());
      await t.pumpAndSettle();
      await menu(t);
      expect(find.text('更换链接'), findsOneWidget);
      await t.tapAt(const Offset(10, 100));
      await t.pump();
      expect(find.text('更换链接'), findsNothing);
      for (final item in {
        '设为直达页': 'pinCurrentUrl',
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
}
