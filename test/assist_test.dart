import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/platform/assist_bridge.dart';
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
  var failRead = false;
  var save = true;
  var empty = false;
  Completer<bool>? gate;
  List<MethodCall> requests(String method) =>
      calls.where((c) => c.method == method).toList();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls.clear();
    failRead = false;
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
    messenger.setMockMethodCallHandler(
      const MethodChannel('renai_campus/water_code_webview'),
      (_) async => throw MissingPluginException(),
    );
    messenger.setMockMethodCallHandler(bridge.channel, (call) async {
      calls.add(call);
      final args = call.arguments;
      switch (call.method) {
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

  test('native models expose immutable whitelist and toggle preference', () async {
    final info = await bridge.getStatus();
    expect(info.isReady, isFalse);
    expect(() => info.whitelistPackages.add('x'), throwsUnsupportedError);
    expect((await bridge.getInstalledApps()).last.isWhitelisted, isTrue);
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

  testWidgets(
    'water tile never invokes accessibility bridge when WebView host is unavailable',
    (t) async {
      await render(t);
      calls.clear();
      await tap(t, water);
      expect(find.text('当前版本暂不支持'), findsOneWidget);
      expect(find.text('启用用水码辅助'), findsNothing);
      expect(calls, isEmpty);
    },
  );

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
