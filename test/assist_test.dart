import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/platform/assist_bridge.dart';
import 'package:renai_campus/features/exams/exam_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _State extends AppState {
  _State(super.prefs);
  @override
  bool hasSession = true;
  void logout() {
    hasSession = false;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const bridge = AssistBridge();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  final status = <String, dynamic>{};
  final water = find.byKey(const ValueKey('today-water-code'));
  var launch = '';
  var task = '';
  var save = true;
  var empty = false;
  Completer<bool>? gate;
  List<MethodCall> requests(String method) =>
      calls.where((c) => c.method == method).toList();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls.clear();
    launch = 'accessibility_required';
    task = 'running';
    save = true;
    gate = null;
    empty = false;
    status.addAll({
      'accessibilityEnabled': false,
      'serviceConnected': false,
      'adSkipEnabled': false,
      'skipCount': 5,
      'whitelistPackages': ['hidden.app', 'fixed.app'],
    });
    messenger.setMockMethodCallHandler(bridge.channel, (call) async {
      calls.add(call);
      final args = call.arguments;
      switch (call.method) {
        case 'launchWaterCode':
          if (gate != null) await gate!.future;
          return {
            'status': args['bypassAssist'] ? 'launched_direct' : launch,
            if (launch == 'launched_assisted') 'taskId': 'T',
          };
        case 'getWaterCodeTaskStatus':
          return {
            'taskId': 'T',
            'status': task,
            'step': 'LAUNCHED',
            'outcome': 'page_reached',
          };
        case 'cancelWaterCode':
          return args['taskId'] == 'T';
        case 'openAppDetailsSettings':
        case 'openAccessibilitySettings':
          return false;
        case 'getStatus':
          return status;
        case 'getInstalledApps':
          return [
            if (!empty)
              for (final name in ['one', 'two', 'fixed'])
                {
                  'packageName': '$name.app',
                  'appName': '应用$name',
                  'isWhitelisted': name == 'fixed',
                },
          ];
        case 'setAdSkipEnabled':
          if (save) status['adSkipEnabled'] = args['enabled'];
          return save;
        case 'setWhitelistPackages':
          if (gate != null) await gate!.future;
          if (save) {
            status['whitelistPackages'] = {
              ...args['packages'] as List,
              'fixed.app',
            }.toList();
          }
          return save;
        default:
          throw MissingPluginException();
      }
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(bridge.channel, null));

  Future<void> render(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(410, 1150);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final state = _State(await SharedPreferences.getInstance());
    await t.pumpWidget(RenaiApp(state: state));
    await t.pumpAndSettle();
    state.logout();
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> resume(WidgetTester t) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.pumpAndSettle();
  }

  Future<void> settings(WidgetTester t) async {
    await render(t);
    await tap(t, find.text('设置'));
    await tap(t, find.text('开屏跳过'));
  }

  test('native models and cancellation use the supplied task ID', () async {
    final info = await bridge.getStatus();
    expect(() => info.whitelistPackages.add('x'), throwsUnsupportedError);
    expect((await bridge.getInstalledApps()).last.isWhitelisted, isTrue);
    expect((await bridge.getWaterCodeTaskStatus('T')).step, 'LAUNCHED');
    expect(await bridge.cancelWaterCode('T'), isTrue);
    expect(await bridge.cancelWaterCode('other'), isFalse);
    expect(await bridge.setAdSkipEnabled(false), isTrue);
    expect(calls.last.arguments, {'enabled': false});
  });
  test('null and platform failures are recoverable', () async {
    messenger.setMockMethodCallHandler(bridge.channel, (_) async => null);
    await expectLater(bridge.getStatus(), throwsA(isA<AssistException>()));
    messenger.setMockMethodCallHandler(
      bridge.channel,
      (_) async => throw PlatformException(code: 'failed'),
    );
    await expectLater(
      bridge.getInstalledApps(),
      throwsA(isA<AssistException>()),
    );
  });
  testWidgets('unsupported channel never asks for authorization', (t) async {
    messenger.setMockMethodCallHandler(
      bridge.channel,
      (_) async => throw MissingPluginException(),
    );
    await render(t);
    await tap(t, water);
    expect(find.text('当前版本暂不支持'), findsOneWidget);
    expect(find.text('启用用水码辅助'), findsNothing);
  });
  for (final entry in {
    'app_not_installed': '未检测到易校园',
    'target_unverified': '暂时无法确认易校园应用',
    'launch_failed': '暂时无法打开易校园',
    'service_disconnected': '无障碍服务尚未连接，请稍后重试',
    'unexpected': '暂时无法打开易校园',
  }.entries) {
    testWidgets(entry.key, (t) async {
      launch = entry.key;
      await render(t);
      await tap(t, water);
      expect(find.text(entry.value), findsOneWidget);
      expect(find.byType(ExamScreen), findsNothing);
      expect(requests('launchWaterCode').single.arguments, {
        'autoTapAcquire': false,
        'bypassAssist': false,
      });
    });
  }
  for (final entry in {
    '去开启无障碍': 'openAccessibilitySettings',
    '打开应用信息': 'openAppDetailsSettings',
    '先直接打开易校园': 'launchWaterCode',
  }.entries) {
    testWidgets(entry.key, (t) async {
      await render(t);
      gate = Completer<bool>();
      await t.tap(water);
      await t.tap(water);
      gate!.complete(true);
      await t.pumpAndSettle();
      expect(requests('launchWaterCode'), hasLength(1));
      expect(find.text('启用用水码辅助'), findsOneWidget);
      await tap(t, find.text(entry.key));
      expect(calls.last.method, entry.value);
      final direct = entry.value == 'launchWaterCode';
      if (direct) {
        expect(calls.last.arguments, {
          'autoTapAcquire': false,
          'bypassAssist': true,
        });
      } else {
        expect(find.text('请手动进入系统设置'), findsOneWidget);
      }
      await resume(t);
      expect(requests('launchWaterCode'), hasLength(direct ? 2 : 1));
      expect(requests('getWaterCodeTaskStatus'), isEmpty);
    });
  }
  for (final end in [
    'cancelled',
    'unknown_task',
    'acquire_unconfirmed',
    'timeout',
    'manual_required',
    'service_disconnected',
    'login_required',
    'target_not_found',
    'success',
  ]) {
    testWidgets('assisted task stops at $end', (t) async {
      launch = 'launched_assisted';
      await render(t);
      await tap(t, water);
      expect(requests('getWaterCodeTaskStatus'), isEmpty);
      await resume(t);
      expect(requests('cancelWaterCode'), isEmpty);
      expect(requests('getWaterCodeTaskStatus').single.arguments, {
        'taskId': 'T',
      });
      task = end;
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      final expected = {
        'timeout': '用水码辅助超时',
        'manual_required': '请在易校园手动操作',
        'service_disconnected': '无障碍服务尚未连接',
        'login_required': '请先登录易校园',
        'target_not_found': '未找到用水码入口',
        'acquire_unconfirmed': '取码结果未确认',
        'success': '已到达用水码页面',
      }[end];
      if (expected != null) {
        expect(find.textContaining(expected), findsOneWidget);
      }
      await resume(t);
      expect(requests('getWaterCodeTaskStatus'), hasLength(2));
    });
  }
  testWidgets('authorization, resume, rollback and parent refresh', (t) async {
    await settings(t);
    expect(find.text('未授权'), findsOneWidget);
    status['accessibilityEnabled'] = true;
    await resume(t);
    expect(find.text('未连接'), findsOneWidget);
    status['serviceConnected'] = true;
    await resume(t);
    expect(find.text('已关闭'), findsOneWidget);
    expect(find.text('已自动跳过 5 次'), findsOneWidget);
    save = false;
    await tap(t, find.text('全局开屏跳过'));
    expect(find.text('设置未保存'), findsOneWidget);
    save = true;
    await tap(t, find.text('全局开屏跳过'));
    expect(find.text('已开启'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('已开启'), findsOneWidget);
  });
  testWidgets('search preserves hidden entries and serializes edits', (
    t,
  ) async {
    empty = true;
    await settings(t);
    empty = false;
    await tap(t, find.textContaining('重试'));
    final field = find.byType(EditableText);
    Future<void> search(String value) async {
      await t.enterText(field, value);
      await t.pumpAndSettle();
    }

    await search('ONE.APP');
    expect(find.text('应用two'), findsNothing);
    gate = Completer<bool>();
    await tap(t, find.text('应用one'));
    await search('应用two');
    await tap(t, find.byKey(const ValueKey('two.app')));
    expect(requests('setWhitelistPackages'), hasLength(1));
    gate!.complete(true);
    await t.pumpAndSettle();
    expect(requests('setWhitelistPackages'), hasLength(2));
    expect(
      status['whitelistPackages'],
      unorderedEquals(['hidden.app', 'fixed.app', 'one.app', 'two.app']),
    );
    await search('');
    await tap(t, find.text('应用fixed'));
    await tap(t, find.text('应用fixed'));
    expect(
      requests('setWhitelistPackages').last.arguments['packages'],
      isNot(contains('fixed.app')),
    );
    save = false;
    await tap(t, find.text('应用one'));
    expect(find.text('名单未保存'), findsOneWidget);
    save = true;
    await tap(t, find.text('应用one'));
    expect(status['whitelistPackages'], isNot(contains('one.app')));
  });
}
