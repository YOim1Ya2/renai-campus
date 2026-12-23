import 'package:flutter/services.dart';

abstract interface class ExpressModuleBridge {
  Future<bool> openExpress({required int tab, String? platform});
}

class MethodChannelExpressModuleBridge implements ExpressModuleBridge {
  const MethodChannelExpressModuleBridge();

  static const _channel = MethodChannel('renai_campus/express_module');
  static const _platforms = {'pdd', 'taobao', 'sf'};

  @override
  Future<bool> openExpress({required int tab, String? platform}) async {
    if (tab < 0 ||
        tab > 2 ||
        (platform != null && !_platforms.contains(platform))) {
      return false;
    }
    try {
      final result = await _channel.invokeMethod<Object?>('openExpress', {
        'tab': tab,
        'platform': platform,
      });
      return result is bool && result;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
