import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/platform/express_module_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const bridge = MethodChannelExpressModuleBridge();
  const channel = MethodChannel('renai_campus/express_module');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  Object? result;

  setUp(() {
    result = true;
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (result is PlatformException) throw result!;
      return result;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  for (final (tab, platform) in [
    (0, 'pdd'),
    (1, 'pdd'),
    (0, 'taobao'),
    (1, 'taobao'),
    (1, null),
    (2, null),
    (1, 'sf'),
  ]) {
    test('opens native tab $tab with platform $platform', () async {
      expect(await bridge.openExpress(tab: tab, platform: platform), isTrue);
      expect(calls.single.method, 'openExpress');
      expect(calls.single.arguments, {'tab': tab, 'platform': platform});
      expect(calls.single.arguments['tab'], isA<int>());
    });
  }

  test('invalid arguments never reach the native channel', () async {
    for (final (tab, platform) in [
      (-1, 'pdd'),
      (3, null),
      (0, 'PDD'),
      (1, ''),
      (2, 'other'),
    ]) {
      expect(await bridge.openExpress(tab: tab, platform: platform), isFalse);
    }
    expect(calls, isEmpty);
  });

  test('only explicit bool true is success', () async {
    for (final value in [
      false,
      null,
      'true',
      1,
      <String, bool>{'ok': true},
      PlatformException(code: 'unavailable'),
    ]) {
      result = value;
      expect(await bridge.openExpress(tab: 1), isFalse);
    }
    expect(calls, hasLength(6));
  });

  test('forwards optional isDark flag when supplied', () async {
    expect(await bridge.openExpress(tab: 1, platform: 'pdd', isDark: true), isTrue);
    expect(calls.last.arguments, {'tab': 1, 'platform': 'pdd', 'isDark': true});
    expect(await bridge.openExpress(tab: 1, isDark: false), isTrue);
    expect(calls.last.arguments, {'tab': 1, 'platform': null, 'isDark': false});
  });

  test('missing handler is a recoverable failure', () async {
    messenger.setMockMethodCallHandler(channel, null);
    expect(await bridge.openExpress(tab: 1), isFalse);
  });
}
