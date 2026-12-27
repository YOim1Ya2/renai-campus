import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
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
  String? outcome;
  String? id;
  var directStatus = 'launched_direct';
  var failRead = false;
  Completer<void>? queryGate;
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
    outcome = 'page_reached';
    id = 'T';
    directStatus = 'launched_direct';
    failRead = false;
    queryGate = null;
    save = true;
    gate = null;
    empty = false;
    status.addAll({
      'accessibilityEnabled': false,
      'serviceConnected': false,
      'adSkipEnabled': true,
      'skipCount': 5,
      'whitelistPackages': ['hidden.app', 'fixed.app'],
      'isIgnoringBatteryOptimizations': false,
    });
    // Exercise the original assist flow on a host without the WebView module.
    messenger.setMockMethodCallHandler(
      const MethodChannel('renai_campus/water_code_webview'),
      (_) async => throw MissingPluginException(),
    );
    messenger.setMockMethodCallHandler(bridge.channel, (call) async {
      calls.add(call);
      final args = call.arguments;
      switch (call.method) {
        case 'launchWaterCode':
          if (gate != null) await gate!.future;
          return {
            'status': args['bypassAssist'] ? directStatus : launch,
            if (launch == 'launched_assisted' && id != null) 'taskId': id,
          };
        case 'getWaterCodeTaskStatus':
          final snapshot = task;
          if (queryGate != null) await queryGate!.future;
          return {
            'taskId': args['taskId'],
            'status': snapshot,
            'step': 'LAUNCHED',
            if (snapshot == 'success' && outcome != null) 'outcome': outcome,
          };
        case 'cancelWaterCode':
          return args['taskId'] == 'T';
        case 'openAppDetailsSettings':
        case 'openAccessibilitySettings':
          return false;
        case 'requestIgnoreBatteryOptimizations':
          return true;
        case 'getStatus':
          if (failRead) throw PlatformException(code: 'read');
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
    expect(info.isReady, isFalse);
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
    'launch_failed': '暂时无法打开易校园，请稍后重试',
    'service_disconnected': '无障碍服务未连接',
    'unexpected': '暂时无法打开易校园，请稍后重试',
  }.entries) {
    testWidgets(entry.key, (t) async {
      launch = entry.key;
      await render(t);
      await tap(t, water);
      expect(find.text(entry.value), findsOneWidget);
      expect(find.byType(ExamScreen), findsNothing);
      expect(requests('launchWaterCode').single.arguments, {
        'autoTapAcquire': true,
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
    'future_status',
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
        'future_status': '暂时无法确认辅助结果',
        'timeout': '用水码辅助超时',
        'manual_required': '请在易校园手动操作',
        'service_disconnected': '无障碍服务已断开',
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
    status['adSkipEnabled'] = false;
    await settings(t);
    expect(find.text('未授权'), findsOneWidget);
    status['accessibilityEnabled'] = true;
    await resume(t);
    expect(find.text('已授权，服务未连接'), findsOneWidget);
    status['serviceConnected'] = true;
    await resume(t);
    expect(find.text('正常运行'), findsOneWidget);
    bool? switchValue() => t
        .widgetList<Semantics>(find.byType(Semantics))
        .map((node) => node.properties.toggled)
        .whereType<bool>()
        .single;
    expect(switchValue(), isFalse);
    expect(requests('setAdSkipEnabled'), isEmpty);
    expect(find.text('已自动跳过 5 次'), findsOneWidget);
    save = false;
    await tap(t, find.text('全局开屏跳过'));
    expect(find.text('设置未保存'), findsOneWidget);
    save = true;
    await tap(t, find.text('全局开屏跳过'));
    expect(switchValue(), isTrue);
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

  test('non-Android and malformed responses fail safely', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await expectLater(
        bridge.getStatus(),
        throwsA(AssistException.unsupported),
      );
      expect(calls, isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    messenger.setMockMethodCallHandler(
      bridge.channel,
      (_) async => [
        {'packageName': 42},
      ],
    );
    await expectLater(
      bridge.getInstalledApps(),
      throwsA(isA<AssistException>()),
    );
    status['skipCount'] = '5';
    messenger.setMockMethodCallHandler(bridge.channel, (_) async => status);
    await expectLater(bridge.getStatus(), throwsA(isA<AssistException>()));
  });

  for (final reason in ['accessibility_required', 'service_disconnected']) {
    testWidgets(
      '$reason closes without launching and direct failure does not loop',
      (t) async {
        launch = directStatus = reason;
        await render(t);
        await tap(t, water);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(requests('launchWaterCode'), hasLength(1));
        await tap(t, water);
        await tap(t, find.text('先直接打开易校园'));
        expect(find.text('先直接打开易校园'), findsNothing);
        expect(find.text('暂时无法打开易校园，请稍后重试'), findsOneWidget);
        expect(requests('launchWaterCode'), hasLength(3));
        expect(calls.last.arguments, {
          'autoTapAcquire': false,
          'bypassAssist': true,
        });
      },
    );
  }

  testWidgets('disconnected settings refresh only', (t) async {
    launch = 'service_disconnected';
    await render(t);
    await tap(t, water);
    await tap(t, find.text('查看无障碍设置'));
    expect(find.text('请手动进入系统设置'), findsOneWidget);
    expect(requests('openAccessibilitySettings'), hasLength(1));
    final reads = requests('getStatus').length;
    await resume(t);
    expect(requests('getStatus').length, greaterThan(reads));
    expect(requests('launchWaterCode'), hasLength(1));
  });

  testWidgets(
    'large text sheet scrolls and permits opt out before authorization',
    (t) async {
      await render(t);
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      t.view.physicalSize = const Size(320, 560);
      await t.pumpAndSettle();
      await tap(t, water);
      await tap(t, find.text('全局开屏跳过'));
      expect(requests('setAdSkipEnabled').single.arguments, {'enabled': false});
      expect(status['adSkipEnabled'], isFalse);
      await tap(t, find.text('去开启无障碍'));
      status['accessibilityEnabled'] = true;
      await resume(t);
      expect(requests('setAdSkipEnabled'), hasLength(1));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('unreadable preferences still allow direct launch', (t) async {
    failRead = true;
    await render(t);
    await tap(t, water);
    expect(find.textContaining('我的 → 设置 → 开屏跳过'), findsOneWidget);
    await tap(t, find.text('先直接打开易校园'));
    await resume(t);
    expect(requests('launchWaterCode'), hasLength(2));
    expect(requests('getWaterCodeTaskStatus'), isEmpty);
  });

  testWidgets('direct receipt and missing task IDs never poll', (t) async {
    await render(t);
    launch = 'launched_direct';
    await tap(t, water);
    await resume(t);
    launch = 'launched_assisted';
    for (final invalid in [null, '   ']) {
      id = invalid;
      await tap(t, water);
      await resume(t);
      expect(find.text('暂时无法确认辅助结果'), findsOneWidget);
    }
    expect(requests('launchWaterCode'), hasLength(3));
    expect(requests('getWaterCodeTaskStatus'), isEmpty);
  });

  for (final result in <String?, String>{
    'acquired': '已尝试取码，请在易校园查看',
    'already_available': '请在易校园查看已有用水码',
    null: '暂时无法确认辅助结果',
    'other': '暂时无法确认辅助结果',
  }.entries) {
    testWidgets('late receipt after resume with outcome ${result.key}', (
      t,
    ) async {
      launch = 'launched_assisted';
      task = 'success';
      outcome = result.key;
      gate = Completer<bool>();
      await render(t);
      await tap(t, water);
      await resume(t);
      gate!.complete(true);
      await t.pumpAndSettle();
      expect(find.text(result.value), findsOneWidget);
      expect(find.text('已获取用水码'), findsNothing);
      await resume(t);
      expect(requests('getWaterCodeTaskStatus'), hasLength(1));
      expect(requests('launchWaterCode'), hasLength(1));
    });
  }

  testWidgets('new launch invalidates old query and serializes resume', (
    t,
  ) async {
    launch = 'launched_assisted';
    queryGate = Completer<void>();
    task = 'timeout';
    await render(t);
    await tap(t, water);
    await resume(t);
    id = 'new';
    task = 'login_required';
    await tap(t, water);
    await resume(t);
    expect(requests('getWaterCodeTaskStatus'), hasLength(1));
    queryGate!.complete();
    await t.pumpAndSettle();
    expect(requests('getWaterCodeTaskStatus').last.arguments, {
      'taskId': 'new',
    });
    expect(find.text('请先登录易校园'), findsOneWidget);
    expect(find.text('用水码辅助超时'), findsNothing);
  });

  testWidgets(
    'background pauses polling and foreground stops after ten reads',
    (t) async {
      launch = 'launched_assisted';
      await render(t);
      await tap(t, water);
      await resume(t);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pump(const Duration(seconds: 5));
      expect(requests('getWaterCodeTaskStatus'), hasLength(1));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      for (var i = 0; i < 9; i++) {
        await t.pump(const Duration(seconds: 2));
      }
      await t.pumpAndSettle();
      expect(find.text('请在易校园查看用水码'), findsOneWidget);
      await resume(t);
      expect(requests('getWaterCodeTaskStatus'), hasLength(11));
      expect(requests('cancelWaterCode'), isEmpty);
    },
  );

  testWidgets(
    'readback failure preserves successful changes and pending edits block exit',
    (t) async {
      await settings(t);
      failRead = true;
      await tap(t, find.text('应用one'));
      expect(find.text('名单已保存，请刷新查看'), findsOneWidget);
      failRead = false;
      gate = Completer<bool>();
      await tap(t, find.text('应用two'));
      await tap(t, find.text('应用two'));
      await tap(t, find.text('应用two'));
      await tap(t, find.text('应用fixed'));
      await resume(t);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('不跳过的应用'), findsOneWidget);
      gate!.complete(true);
      await t.pumpAndSettle();
      expect(
        status['whitelistPackages'],
        unorderedEquals(['hidden.app', 'fixed.app', 'one.app', 'two.app']),
      );
      expect(
        requests('setWhitelistPackages').last.arguments['packages'],
        isNot(contains('fixed.app')),
      );
      await t.enterText(find.byType(EditableText), 'no match');
      await t.pumpAndSettle();
      expect(find.text('未找到应用'), findsOneWidget);
    },
  );

  testWidgets('settings tile retries and tracks connection and preference', (
    t,
  ) async {
    failRead = true;
    await render(t);
    await tap(t, find.text('设置'));
    failRead = false;
    await tap(t, find.text('重试'));
    expect(find.text('未授权'), findsOneWidget);
    status['accessibilityEnabled'] = true;
    await resume(t);
    expect(find.text('未连接'), findsOneWidget);
    status['serviceConnected'] = true;
    status['adSkipEnabled'] = false;
    await resume(t);
    expect(find.text('已关闭'), findsOneWidget);
    expect((await bridge.getStatus()).isReady, isTrue);
    expect(requests('setAdSkipEnabled'), isEmpty);
  });

  testWidgets('battery optimization entry opens settings and refreshes on resume', (
    t,
  ) async {
    await settings(t);
    expect(find.text('后台保活（忽略电池优化）'), findsOneWidget);
    expect(find.text('去设置'), findsOneWidget);
    await tap(t, find.text('后台保活（忽略电池优化）'));
    expect(requests('requestIgnoreBatteryOptimizations'), hasLength(1));
    final reads = requests('getStatus').length;
    status['isIgnoringBatteryOptimizations'] = true;
    await resume(t);
    expect(requests('getStatus').length, greaterThan(reads));
    expect(find.text('已开启'), findsOneWidget);
    expect(find.text('去设置'), findsNothing);
  });

  testWidgets(
    'app whitelist uses SliverList for lazy rendering while preserving battery entry and search',
    (t) async {
      messenger.setMockMethodCallHandler(bridge.channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'getStatus':
            return status;
          case 'getInstalledApps':
            return [
              for (var i = 0; i < 80; i++)
                {
                  'packageName': 'com.example.app$i',
                  'appName': '测试应用 $i',
                  'isWhitelisted': false,
                },
            ];
          default:
            return true;
        }
      });

      await settings(t);
      expect(find.byType(CustomScrollView), findsOneWidget);
      expect(find.byType(SliverList), findsOneWidget);
      expect(find.text('后台保活（忽略电池优化）'), findsOneWidget);
      expect(find.text('测试应用 0'), findsOneWidget);
      // Far offscreen item must not be eagerly instantiated.
      expect(find.text('测试应用 79'), findsNothing);

      await t.enterText(find.byType(EditableText), 'app79');
      await t.pumpAndSettle();
      expect(find.text('测试应用 79'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
