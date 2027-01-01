import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, visibleForTesting;
import 'package:flutter/services.dart';

import 'water_code_cache.dart';

const String waterLongTermGetCodeV2Prefix =
    'https://open.xiaofubao.com/routeauth/auth/route/ua/authorize/getCodeV2'
    '?ymAppId=2402536380937764865'
    '&callbackUrl=https%3A%2F%2Fykt.tjrac.edu.cn%2Fuias%2Fauthentication%2Findex%2Feschool%2Fcallback%3FappEnvIp%3Dhttp%253A%252F%252Fykt.tjrac.edu.cn%252Fuwc_webapp%252F%2523%252Fhome%26appId%3D615c5336e3784f70826cf65f8e1d5fde'
    '&authType=2'
    '&authAppid=16314038'
    '&unionid=';

final RegExp _waterSchemePrefix = RegExp(r'^https?://', caseSensitive: false);
final RegExp _waterUnionIdPattern = RegExp(r'^[0-9]{6,32}$');

enum WaterEntryUrlKind {
  convertedFromAuthorize,
  directGetCodeV2,
  uwcShortLink,
  otherValid,
  invalidAuthorizeUnionId,
  invalidUrl,
}

class WaterEntryUrlResolution {
  const WaterEntryUrlResolution({
    required this.kind,
    this.resolvedUrl,
    this.errorMessage,
  });

  final WaterEntryUrlKind kind;
  final String? resolvedUrl;
  final String? errorMessage;

  bool get isValid => resolvedUrl != null;
  bool get isConvertedFromAuthorize =>
      kind == WaterEntryUrlKind.convertedFromAuthorize;
}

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

String? normalizeWaterUrl(String? raw) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty || RegExp(r'[\s\\\x00-\x1f\x7f]').hasMatch(text)) {
    return null;
  }
  final schemeMatch = _waterSchemePrefix.firstMatch(text);
  if (schemeMatch == null) return null;
  final normalized =
      schemeMatch.group(0)!.toLowerCase() + text.substring(schemeMatch.end);
  final uri = Uri.tryParse(normalized);
  if (uri == null ||
      !(uri.isScheme('https') || uri.isScheme('http')) ||
      !uri.hasAuthority ||
      !isAllowedWaterHost(uri.host)) {
    return null;
  }
  return normalized;
}

String? _extractWaterQueryParam(String rawQuery, String name) {
  if (rawQuery.isEmpty) return null;
  String? caseInsensitive;
  for (final pair in rawQuery.split('&')) {
    if (pair.isEmpty) continue;
    final eq = pair.indexOf('=');
    if (eq <= 0) continue;
    final rawKey = pair.substring(0, eq);
    final rawValue = pair.substring(eq + 1);
    String key;
    String value;
    try {
      key = Uri.decodeComponent(rawKey).trim();
      value = Uri.decodeComponent(rawValue);
    } on ArgumentError {
      key = rawKey.trim();
      value = rawValue;
    }
    if (key == name) return value;
    if (caseInsensitive == null && key.toLowerCase() == name.toLowerCase()) {
      caseInsensitive = value;
    }
  }
  return caseInsensitive;
}

bool _isAuthorizeWaterUri(Uri uri) {
  if (uri.host.toLowerCase() != 'ykt.tjrac.edu.cn') return false;
  final path = uri.path.toLowerCase();
  return path == '/uias/eschool/authorize/url' ||
      path == '/uias/eschool/authorize/url/';
}

WaterEntryUrlResolution resolveWaterEntryUrl(String? raw) {
  final normalized = normalizeWaterUrl(raw);
  if (normalized == null) {
    return const WaterEntryUrlResolution(
      kind: WaterEntryUrlKind.invalidUrl,
      errorMessage: '请输入有效的官方 HTTP 或 HTTPS 水控链接',
    );
  }
  final uri = Uri.parse(normalized);
  if (_isAuthorizeWaterUri(uri)) {
    final unionId = _extractWaterQueryParam(uri.query, 'unionid');
    if (unionId == null || unionId.isEmpty) {
      return const WaterEntryUrlResolution(
        kind: WaterEntryUrlKind.invalidAuthorizeUnionId,
        errorMessage: '该易校园授权链接缺少 unionid 参数，请断网后重新复制完整链接',
      );
    }
    if (!_waterUnionIdPattern.hasMatch(unionId)) {
      return const WaterEntryUrlResolution(
        kind: WaterEntryUrlKind.invalidAuthorizeUnionId,
        errorMessage: '该易校园授权链接中的 unionid 无效（需为 6-32 位纯数字），请重新复制完整链接',
      );
    }
    return WaterEntryUrlResolution(
      kind: WaterEntryUrlKind.convertedFromAuthorize,
      resolvedUrl: '$waterLongTermGetCodeV2Prefix$unionId',
    );
  }

  final host = uri.host.toLowerCase();
  final path = uri.path.toLowerCase();
  if (host == 'open.xiaofubao.com' && path.contains('/getcodev2')) {
    return WaterEntryUrlResolution(
      kind: WaterEntryUrlKind.directGetCodeV2,
      resolvedUrl: normalized,
    );
  }
  if (host == 'ykt.tjrac.edu.cn' &&
      (path == '/uwc_webapp' || path.startsWith('/uwc_webapp/'))) {
    return WaterEntryUrlResolution(
      kind: WaterEntryUrlKind.uwcShortLink,
      resolvedUrl: normalized,
    );
  }
  return WaterEntryUrlResolution(
    kind: WaterEntryUrlKind.otherValid,
    resolvedUrl: normalized,
  );
}

bool isWaterUrl(String? raw) => resolveWaterEntryUrl(raw).isValid;

/// Non-reversible in-memory fingerprint for deduplicating clipboard authorize
/// link prompts without retaining raw unionid text.
String waterAuthorizeClipboardFingerprint(String raw) {
  final normalized = normalizeWaterUrl(raw) ?? raw.trim();
  var h1 = 0x811c9dc5;
  var h2 = 0x9e3779b9;
  for (final unit in normalized.codeUnits) {
    h1 = ((h1 ^ unit) * 0x01000193) & 0xffffffff;
    h2 = ((h2 ^ (unit + 0x5f)) * 0x85ebca6b) & 0xffffffff;
  }
  return '${normalized.length}:${h1.toRadixString(16)}:${h2.toRadixString(16)}';
}

abstract final class WaterAuthorizeClipboardTracker {
  static String? _lastHandledFingerprint;

  static bool shouldPromptFor(String raw) {
    final fp = waterAuthorizeClipboardFingerprint(raw);
    return fp != _lastHandledFingerprint;
  }

  static void markHandled(String raw) {
    _lastHandledFingerprint = waterAuthorizeClipboardFingerprint(raw);
  }

  @visibleForTesting
  static void resetForTest() {
    _lastHandledFingerprint = null;
  }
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
    final resolution = resolveWaterEntryUrl(url);
    if (!resolution.isValid) return false;
    final ok = await _call('saveUrl', {'url': resolution.resolvedUrl!});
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
