import 'package:http/http.dart' as http;

class CookieFormatException implements Exception {
  const CookieFormatException();
}

/// Holds the browser-issued Zhengfang session for the academic host only.
///
/// Only the two cookies the portal actually uses are kept. No credential is
/// accepted, persisted, logged, or sent to any host other than jwgl.tjrac.edu.cn.
class CookieSession {
  CookieSession({
    http.Client? client,
    this.userAgent =
        'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/130.0 Mobile Safari/537.36',
    this.timeout = const Duration(seconds: 25),
  }) : _client = client ?? http.Client();

  static const host = 'jwgl.tjrac.edu.cn';
  static const baseUrl = 'http://jwgl.tjrac.edu.cn';

  final http.Client _client;
  final String userAgent;
  final Duration timeout;
  String? _jsessionid;
  String? _route;

  bool get hasSession =>
      (_jsessionid?.isNotEmpty ?? false) && (_route?.isNotEmpty ?? false);

  String get _header => 'JSESSIONID=$_jsessionid; route=$_route';

  /// True when both cookies exist. The format persisted by older builds
  /// (host -> cookie map JSON) is accepted only as a migration convenience.
  bool loadCookieHeader(String? raw) {
    if (raw == null || raw.trim().isEmpty) return false;
    final values = <String, String>{};
    for (final part in raw.split(';')) {
      final i = part.indexOf('=');
      if (i <= 0) continue;
      final name = part.substring(0, i).trim();
      final value = part.substring(i + 1).trim();
      if (value.isEmpty) continue;
      if (name == 'JSESSIONID' || name == 'route') values[name] = value;
    }
    final id = values['JSESSIONID'];
    final route = values['route'];
    if (id == null || route == null) return false;
    _jsessionid = id;
    _route = route;
    return hasSession;
  }

  void clear() {
    _jsessionid = null;
    _route = null;
    _client.close();
  }

  Uri academicUri(String pathAndQuery) {
    final uri = Uri.parse('$baseUrl$pathAndQuery');
    if (uri.scheme != 'http' || uri.host != host) {
      throw StateError('Refusing non-academic URL');
    }
    return uri;
  }

  /// Always disables automatic redirects: a 302 to the login page must surface
  /// as an expiry, never be followed or silently turned into a 200 HTML body.
  Future<http.Response> postForm(
    String pathAndQuery,
    Map<String, String> form, {
    bool xhr = true,
  }) async {
    if (!hasSession) throw const _MissingSession();
    final request = http.Request('POST', academicUri(pathAndQuery))
      ..followRedirects = false
      ..maxRedirects = 0
      ..headers.addAll({
        'User-Agent': userAgent,
        'Cookie': _header,
        'Content-Type': 'application/x-www-form-urlencoded;charset=UTF-8',
        'Accept': 'application/json, text/javascript, */*; q=0.01',
        if (xhr) 'X-Requested-With': 'XMLHttpRequest',
      })
      ..bodyFields = form;
    final streamed = await _client.send(request).timeout(timeout);
    final bytes = await streamed.stream.toBytes().timeout(timeout);
    final headers = <String, String>{};
    streamed.headers.forEach((key, value) => headers[key.toLowerCase()] = value);
    return http.Response.bytes(bytes, streamed.statusCode, headers: headers, request: request);
  }
}

class _MissingSession implements Exception {
  const _MissingSession();
}
