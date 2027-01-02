import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 本机加密保存的教务登录凭据快照。
///
/// [toString] 严格脱敏，绝不输出学号或密码内容。
class JwxtSavedCredentials {
  const JwxtSavedCredentials({
    this.rememberPassword = true,
    this.studentId,
    this.password,
  });

  final bool rememberPassword;
  final String? studentId;
  final String? password;

  bool get hasCredentials =>
      studentId != null &&
      studentId!.trim().isNotEmpty &&
      password != null &&
      password!.isNotEmpty;

  @override
  String toString() =>
      'JwxtSavedCredentials(rememberPassword: $rememberPassword, hasCredentials: $hasCredentials)';
}

/// 对接 Android 原生 `renai_campus/jwxt_credentials` MethodChannel 的轻量凭据存储。
///
/// 仅在 Android 真机通过 Android Keystore AES-GCM 加密落盘；
/// 在非 Android 或未注册原生插件的单测环境中安全降级，绝不崩溃、绝不输出凭据日志。
class JwxtCredentialStore {
  const JwxtCredentialStore({
    this.channel = const MethodChannel(channelName),
  });

  static const channelName = 'renai_campus/jwxt_credentials';

  final MethodChannel channel;

  Future<JwxtSavedCredentials> loadCredentials() async {
    if (kIsWeb) return const JwxtSavedCredentials();
    try {
      final raw = await channel.invokeMethod<Object?>('loadCredentials');
      if (raw is! Map) return const JwxtSavedCredentials();
      final remember = raw['rememberPassword'] is bool
          ? raw['rememberPassword'] as bool
          : true;
      if (!remember) {
        return const JwxtSavedCredentials(rememberPassword: false);
      }
      final rawStudentId = raw['studentId'];
      final rawPassword = raw['password'];
      final studentId = rawStudentId is String && rawStudentId.trim().isNotEmpty
          ? rawStudentId.trim()
          : null;
      final password = rawPassword is String && rawPassword.isNotEmpty
          ? rawPassword
          : null;
      if (studentId == null || password == null) {
        return const JwxtSavedCredentials(rememberPassword: true);
      }
      return JwxtSavedCredentials(
        rememberPassword: true,
        studentId: studentId,
        password: password,
      );
    } on MissingPluginException {
      return const JwxtSavedCredentials();
    } on PlatformException {
      return const JwxtSavedCredentials();
    } catch (_) {
      return const JwxtSavedCredentials();
    }
  }

  Future<bool> saveCredentials({
    required String studentId,
    required String password,
    required bool rememberPassword,
  }) async {
    if (kIsWeb) return false;
    try {
      final result = await channel.invokeMethod<Object?>('saveCredentials', {
        'studentId': studentId.trim(),
        'password': password,
        'rememberPassword': rememberPassword,
      });
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> clearCredentials({bool clearRememberFlag = false}) async {
    if (kIsWeb) return false;
    try {
      final result = await channel.invokeMethod<Object?>('clearCredentials', {
        'clearRememberFlag': clearRememberFlag,
      });
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
