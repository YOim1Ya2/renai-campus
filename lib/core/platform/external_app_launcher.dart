import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

const yixiaoyuanPackageName = 'cn.com.yunma.school.app';

enum LaunchResult { launched, notInstalled, failed }

abstract interface class ExternalAppLauncher {
  Future<LaunchResult> launchPackage(String packageName);
  Future<bool> openAppMarket(String packageName);
}

class MethodChannelExternalAppLauncher implements ExternalAppLauncher {
  const MethodChannelExternalAppLauncher();

  static const _channel = MethodChannel('renai_campus/external_app_launcher');

  @override
  Future<LaunchResult> launchPackage(String packageName) async {
    final result = await _invoke('launchPackage', packageName);
    return switch (result) {
      'launched' => LaunchResult.launched,
      'not_installed' => LaunchResult.notInstalled,
      _ => LaunchResult.failed,
    };
  }

  @override
  Future<bool> openAppMarket(String packageName) async =>
      await _invoke('openAppMarket', packageName) == true;

  Future<Object?> _invoke(String method, String packageName) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      return await _channel.invokeMethod<Object>(method, {
        'packageName': packageName,
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
