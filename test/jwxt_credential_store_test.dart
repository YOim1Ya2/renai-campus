import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/data/jwxt_credential_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(JwxtCredentialStore.channelName);
  const store = JwxtCredentialStore();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('loadCredentials decodes valid payload and defaults rememberPassword to true', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'loadCredentials');
          return <String, Object?>{
            'rememberPassword': true,
            'studentId': '  20240001  ',
            'password': 'demo-pass-value',
          };
        });

    final loaded = await store.loadCredentials();
    expect(loaded.rememberPassword, isTrue);
    expect(loaded.studentId, '20240001');
    expect(loaded.password, 'demo-pass-value');
    expect(loaded.hasCredentials, isTrue);
    // toString must never expose studentId or password.
    expect(loaded.toString(), isNot(contains('20240001')));
    expect(loaded.toString(), isNot(contains('demo-pass-value')));
  });

  test('loadCredentials drops stale credentials when rememberPassword is false', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return <String, Object?>{
            'rememberPassword': false,
            'studentId': '20240001',
            'password': 'demo-pass-value',
          };
        });

    final loaded = await store.loadCredentials();
    expect(loaded.rememberPassword, isFalse);
    expect(loaded.studentId, isNull);
    expect(loaded.password, isNull);
    expect(loaded.hasCredentials, isFalse);
  });

  test('saveCredentials and clearCredentials pass expected channel arguments', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return true;
        });

    final saved = await store.saveCredentials(
      studentId: ' 20240002 ',
      password: 'demo-new-secret',
      rememberPassword: true,
    );
    expect(saved, isTrue);

    final clearedDefault = await store.clearCredentials();
    expect(clearedDefault, isTrue);

    final clearedAll = await store.clearCredentials(clearRememberFlag: true);
    expect(clearedAll, isTrue);

    expect(calls, hasLength(3));
    expect(calls[0].method, 'saveCredentials');
    expect(calls[0].arguments, {
      'studentId': '20240002',
      'password': 'demo-new-secret',
      'rememberPassword': true,
    });
    expect(calls[1].method, 'clearCredentials');
    expect(calls[1].arguments, {'clearRememberFlag': false});
    expect(calls[2].method, 'clearCredentials');
    expect(calls[2].arguments, {'clearRememberFlag': true});
  });

  test('missing plugin and platform errors degrade safely without throwing', () async {
    // No mock handler registered -> MissingPluginException.
    final defaultLoaded = await store.loadCredentials();
    expect(defaultLoaded.rememberPassword, isTrue);
    expect(defaultLoaded.hasCredentials, isFalse);
    expect(
      await store.saveCredentials(
        studentId: '20240003',
        password: 'demo-secret-value',
        rememberPassword: true,
      ),
      isFalse,
    );
    expect(await store.clearCredentials(), isFalse);

    // PlatformException also degrades cleanly.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async {
          throw PlatformException(code: 'internal_error');
        });

    final recovered = await store.loadCredentials();
    expect(recovered.rememberPassword, isTrue);
    expect(recovered.hasCredentials, isFalse);
    expect(
      await store.saveCredentials(
        studentId: '20240003',
        password: 'demo-secret-value',
        rememberPassword: false,
      ),
      isFalse,
    );
    expect(await store.clearCredentials(), isFalse);
  });
}
