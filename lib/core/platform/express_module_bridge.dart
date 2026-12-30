import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

abstract interface class ExpressModuleBridge {
  Future<bool> openExpress({
    required int tab,
    String? platform,
    bool? isDark,
  });
}

class MethodChannelExpressModuleBridge implements ExpressModuleBridge {
  const MethodChannelExpressModuleBridge();

  static const _channel = MethodChannel('renai_campus/express_module');
  static const _platforms = {'pdd', 'taobao', 'sf'};

  @override
  Future<bool> openExpress({
    required int tab,
    String? platform,
    bool? isDark,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    if (tab < 0 ||
        tab > 2 ||
        (platform != null && !_platforms.contains(platform))) {
      return false;
    }
    try {
      final result = await _channel.invokeMethod<Object?>('openExpress', {
        'tab': tab,
        'platform': platform,
        'isDark': ?isDark,
      });
      return result is bool && result;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
