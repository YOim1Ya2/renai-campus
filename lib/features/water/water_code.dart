import 'package:flutter/services.dart';

bool isWaterUrl(String? raw) {
  final text = raw?.trim() ?? '';
  if (RegExp(r'[\s\\\x00-\x1f\x7f]').hasMatch(text)) return false;
  final uri = Uri.tryParse(text);
  return uri != null &&
      (uri.isScheme('https') || uri.isScheme('http')) &&
      uri.hasAuthority &&
      uri.host.isNotEmpty;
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

  static Stream<WaterCodeState> get states =>
      _events.receiveBroadcastStream().map(WaterCodeState.fromEvent);

  // A missing channel identifies an older host that only has the assist flow.
  static Future<String?> getSavedUrl() =>
      _channel.invokeMethod<String>('getSavedUrl');

  static Future<String> getDiagnostics() async {
    try {
      return await _channel.invokeMethod<String>('getDiagnostics') ?? '';
    } on PlatformException {
      return '';
    } on MissingPluginException {
      return '';
    }
  }

  static Future<bool> _call(String method, [Map<String, String>? args]) async {
    try {
      return await _channel.invokeMethod<bool>(method, args) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> saveUrl(String url) async =>
      isWaterUrl(url) && await _call('saveUrl', {'url': url.trim()});
  static Future<bool> clearUrl() => _call('clearUrl');
  static Future<bool> startSession() => _call('startSession');
  static Future<bool> stopSession() => _call('stopSession');
  static Future<bool> refresh() => _call('refresh');
  static Future<bool> openRawWebView() => _call('openRawWebView');
  static Future<bool> triggerAction(String action) =>
      _call('triggerAction', {'action': action});
}
