import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

import '../../core/platform/assist_bridge.dart';
import 'water_code_cache.dart';

String? waterLinkCaptureMessage(WaterLinkCaptureResult result) {
  switch (result.status) {
    case 'saved_uwc_cache':
      return '已缓存水控一级入口，可直接获取用水码';
    case 'saved_primary_entry':
      return '已更新水控主入口链接';
    case 'token_expired':
      return '剪贴板中的水控链接已过期，未覆盖现有链接';
    case 'secondary_page_rejected':
      return '检测到二级用水码页，请在水控一级页复制链接';
    case 'missing_token':
      return '链接缺少凭证参数，未写入';
    case 'invalid_primary_entry':
      return '入口链接不完整，未覆盖现有链接';
    case 'clipboard_empty':
    case 'not_water_link':
    case 'invalid_url':
      return '未在剪贴板检测到有效水控链接';
    case 'save_failed':
      return '保存失败，请重试';
    case 'capture_failed':
      return switch (result.reason) {
        'timeout_at_launch' => '取链超时（启动易校园）',
        'timeout_at_splash' => '取链超时（等待开屏）',
        'timeout_at_water_entry' => '取链超时（未找到统一水控）',
        'timeout_at_water_home' => '取链超时（等待水控页）',
        'timeout_at_more_menu' => '取链超时（未找到更多菜单）',
        'timeout_at_copy_link' => '取链超时（未找到复制链接）',
        'user_left_app' => '已离开易校园，取链已取消',
        'keyguard' => '屏幕已锁定，取链已取消',
        'service_disconnected' => '无障碍服务已断开',
        'sensitive_page' => '检测到登录或验证页，请先手动完成',
        'launch_failed' => '暂时无法打开易校园',
        _ => '一键取链未完成，请重试',
      };
    case 'no_pending_task':
      return null;
    default:
      return '未获取到有效水控链接';
  }
}

String waterLinkStartErrorMessage(String status) => switch (status) {
  'app_not_installed' => '未检测到易校园',
  'target_unverified' => '暂时无法确认易校园应用',
  'service_disconnected' => '无障碍服务未连接，请在设置中重新开启',
  'accessibility_required' => '请先开启无障碍服务',
  _ => '暂时无法启动一键取链',
};

bool isAllowedWaterHost(String host) {
  final clean = host.trim().toLowerCase().replaceAll(RegExp(r'\.+$'), '');
  if (clean.isEmpty) return false;
  return clean == 'ykt.tjrac.edu.cn' ||
      clean.endsWith('.tjrac.edu.cn') ||
      clean == 'open.xiaofubao.com' ||
      clean.endsWith('.xiaofubao.com') ||
      clean.endsWith('.yunma.com.cn') ||
      clean.endsWith('.17wanxiao.com');
}

bool isWaterUrl(String? raw) {
  final text = raw?.trim() ?? '';
  if (RegExp(r'[\s\\\x00-\x1f\x7f]').hasMatch(text)) return false;
  final uri = Uri.tryParse(text);
  return uri != null &&
      (uri.isScheme('https') || uri.isScheme('http')) &&
      uri.hasAuthority &&
      isAllowedWaterHost(uri.host);
}

enum WaterStatus { loading, ready, active, ended, missingAuth, needManual, error }

class WaterCodeState {
  const WaterCodeState(
    this.status, {
    this.prefix = '',
    this.suffix = '',
    this.remainingUses,
    this.validityText,
    this.cooldownSeconds = 0,
    this.message,
  });

  final WaterStatus status;
  final String prefix;
  final String suffix;
  final int? remainingUses;
  final String? validityText;
  final int cooldownSeconds;
  final String? message;

  String? get code => status == WaterStatus.active ? prefix + suffix : null;

  factory WaterCodeState.fromEvent(Object? event) {
    const error = WaterCodeState(WaterStatus.error);
    if (event is! Map) return error;
    String? text(String key) =>
        event[key] is String ? event[key] as String : null;
    int? count(String key) {
      final value = event[key];
      if (value is int && value >= 0) return value;
      if (value is String && RegExp(r'^\d+$').hasMatch(value)) {
        return int.tryParse(value);
      }
      return null;
    }

    final prefix = text('prefix') ?? '';
    switch (event['status']) {
      case 'loading':
        return const WaterCodeState(WaterStatus.loading);
      case 'ready':
      case 'idle':
        return WaterCodeState(
          WaterStatus.ready,
          cooldownSeconds: count('cooldownSeconds') ?? 0,
        );
      case 'active':
        final code = (text('code') ?? prefix + (text('suffix') ?? ''))
            .replaceAll(RegExp(r'\s'), '');
        if (!RegExp(r'^\d{6}$').hasMatch(code)) return error;
        return WaterCodeState(
          WaterStatus.active,
          prefix: code.substring(0, 2),
          suffix: code.substring(2),
          remainingUses: count('remainingUses'),
          cooldownSeconds: count('cooldownSeconds') ?? 0,
          validityText: text('validityText'),
        );
      case 'ended':
        return WaterCodeState(
          WaterStatus.ended,
          prefix: RegExp(r'^\d{2}$').hasMatch(prefix) ? prefix : '',
          cooldownSeconds: count('cooldownSeconds') ?? 0,
        );
      case 'missing_auth':
        return WaterCodeState(WaterStatus.missingAuth, message: text('message'));
      case 'blocked':
        return WaterCodeState(
          WaterStatus.needManual,
          message: text('message') ?? '访问被防火墙拦截，请关闭 VPN 并切换国内网络后点击重试',
        );
      case 'need_manual':
        return WaterCodeState(WaterStatus.needManual, message: text('message'));
      default:
        return error;
    }
  }
}

abstract final class WaterCodeBridge {
  static const _channel = MethodChannel('renai_campus/water_code_webview');
  static const _events = EventChannel('renai_campus/water_code_webview_events');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Stream<WaterCodeState> get states => _isAndroid
      ? _events.receiveBroadcastStream().map(WaterCodeState.fromEvent)
      : const Stream<WaterCodeState>.empty();

  // A missing channel identifies an older host that only has the assist flow.
  static Future<String?> getSavedUrl() {
    if (!_isAndroid) {
      return Future<String?>.error(
        MissingPluginException('renai_campus/water_code_webview'),
      );
    }
    return _channel.invokeMethod<String>('getSavedUrl');
  }

  static Future<String> getDiagnostics() async {
    if (!_isAndroid) return '';
    try {
      return await _channel.invokeMethod<String>('getDiagnostics') ?? '';
    } on PlatformException {
      return '';
    } on MissingPluginException {
      return '';
    }
  }

  static Future<bool> _call(String method, [Map<String, Object?>? args]) async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(method, args) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> saveUrl(String url) async {
    if (!isWaterUrl(url)) return false;
    final ok = await _call('saveUrl', {'url': url.trim()});
    if (ok) WaterCodeSessionCache.instance.clearAndBumpGeneration();
    return ok;
  }

  static Future<bool> clearUrl() async {
    final ok = await _call('clearUrl');
    if (ok) WaterCodeSessionCache.instance.clearAndBumpGeneration();
    return ok;
  }
  static Future<bool> startSession() => _call('startSession');
  static Future<bool> stopSession() => _call('stopSession');
  static Future<bool> refresh() => _call('refresh');
  static Future<bool> openRawWebView({bool? isDark}) => _call(
    'openRawWebView',
    isDark == null ? null : {'isDark': isDark},
  );
  static Future<bool> triggerAction(String action) =>
      _call('triggerAction', {'action': action});
}
