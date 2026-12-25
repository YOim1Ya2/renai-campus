import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/platform/external_app_launcher.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('renai_campus/external_app_launcher');
  const launcher = MethodChannelExternalAppLauncher();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  void reply(Object? response) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (response is PlatformException) throw response;
      return response;
    });
  }

  void expectRequest(String method) {
    expect(calls.single.method, method);
    expect(calls.single.arguments, {'packageName': 'cn.com.yunma.school.app'});
  }

  tearDown(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, null);
  });

  for (final entry in {
    'launched': LaunchResult.launched,
    'not_installed': LaunchResult.notInstalled,
    'error': LaunchResult.failed,
    'unexpected': LaunchResult.failed,
    null: LaunchResult.failed,
  }.entries) {
    test('launchPackage maps ${entry.key}', () async {
      reply(entry.key);
      expect(await launcher.launchPackage(yixiaoyuanPackageName), entry.value);
      expectRequest('launchPackage');
    });
  }

  for (final response in [true, false, null]) {
    test('openAppMarket handles $response', () async {
      reply(response);
      expect(
        await launcher.openAppMarket(yixiaoyuanPackageName),
        response == true,
      );
      expectRequest('openAppMarket');
    });
  }

  test('a platform exception is not mistaken for an uninstalled app', () async {
    reply(PlatformException(code: 'unavailable'));
    expect(
      await launcher.launchPackage(yixiaoyuanPackageName),
      LaunchResult.failed,
    );
    expect(await launcher.openAppMarket(yixiaoyuanPackageName), isFalse);
  });

  test('both actions fail gracefully without an Android handler', () async {
    expect(
      await launcher.launchPackage(yixiaoyuanPackageName),
      LaunchResult.failed,
    );
    expect(await launcher.openAppMarket(yixiaoyuanPackageName), isFalse);
  });
}
