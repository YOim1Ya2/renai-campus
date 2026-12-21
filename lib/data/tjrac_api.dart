import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException, HandshakeException;

import 'package:http/http.dart' as http;

import '../core/semester.dart';
import 'cookie_session.dart';

class ScheduleException implements Exception {
  const ScheduleException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ScheduleNetworkException extends ScheduleException {
  const ScheduleNetworkException([super.message = '网络连接失败，请稍后重试']);
}

class ScheduleSessionExpiredException extends ScheduleException {
  const ScheduleSessionExpiredException([super.message = '教务登录状态已失效，请重新登录']);
}

class TjracApi {
  TjracApi({CookieSession? session}) : session = session ?? CookieSession();

  static const schedulePath = '/kbcx/xskbcx_cxXsgrkb.html';
  static const gradesPath = '/cjcx/cjcx_cxXsgrcj.html?doType=query';
  static const examsPath = '/kwgl/kscx_cxXsksxxIndex.html?doType=query';
  static const pageSize = 100;

  final CookieSession session;

  bool loadCookies(String raw) => session.loadCookieHeader(raw);

  Map<String, dynamic> _decode(http.Response response, Set<String> requiredKeys) {
    final status = response.statusCode;
    final location = response.headers['location'] ?? '';
    final body = utf8.decode(response.bodyBytes, allowMalformed: true).trim();
    final contentType = response.headers['content-type'] ?? '';
    if (status == 901 || status == 302 || status == 301 || status == 303 || status == 307 || status == 308 || status == 401 || status == 403) {
      throw const ScheduleSessionExpiredException();
    }
    if (location.contains('login_slogin') ||
        contentType.toLowerCase().contains('text/html') ||
        body.startsWith('<') ||
        body.contains('login_slogin')) {
      throw const ScheduleSessionExpiredException();
    }
    if (status < 200 || status >= 300) {
      throw ScheduleException('教务服务暂时不可用（HTTP $status）');
    }
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) throw const FormatException();
      final map = Map<String, dynamic>.from(decoded);
      for (final key in requiredKeys) {
        if (!map.containsKey(key)) throw const FormatException();
      }
      return map;
    } catch (_) {
      // The portal occasionally answers expired AJAX calls with non-JSON noise.
      throw const ScheduleSessionExpiredException();
    }
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, String> form,
    Set<String> requiredKeys,
  ) async {
    if (!session.hasSession) throw const ScheduleSessionExpiredException();
    try {
      final response = await session.postForm(path, form);
      return _decode(response, requiredKeys);
    } on ScheduleException {
      rethrow;
    } on TimeoutException {
      throw const ScheduleNetworkException('连接超时，请检查网络后重试');
    } on SocketException {
      throw const ScheduleNetworkException();
    } on HandshakeException {
      throw const ScheduleNetworkException();
    } on http.ClientException {
      throw const ScheduleNetworkException();
    } catch (_) {
      // Unrecognized transport errors (e.g. HTTP package wrapping a socket
      // error in a platform-specific type) remain network failures.
      throw const ScheduleNetworkException();
    }
  }

  /// POST /kbcx/xskbcx_cxXsgrkb.html. Returns the original response object.
  Future<Map<String, dynamic>> fetchSchedule(Semester term) => _post(
    schedulePath,
    {
      'xnm': '${term.xnm}',
      'xqm': '${term.xqm}',
      'kzlx': 'ck',
      'xsdm': '',
      'kclbdm': '',
      'kclxdm': '',
    },
    const {'kbList'},
  );

  /// POST /cjcx/cjcx_cxXsgrcj.html?doType=query.
  ///
  /// Fetches consecutive 100-row pages until totalCount is reached, so the old
  /// default of 15 rows can never truncate a transcript.
  Future<List<Map<String, dynamic>>> fetchGrades(Semester? term) async {
    final items = <Map<String, dynamic>>[];
    for (var page = 1; page <= 100; page++) {
      final json = await _post(
        gradesPath,
        {
          'xnm': term == null ? '' : '${term.xnm}',
          'xqm': term == null ? '' : '${term.xqm}',
          'queryModel.showCount': '$pageSize',
          'queryModel.currentPage': '$page',
        },
        const {'items'},
      );
      final rawItems = json['items'];
      if (rawItems is! List) throw const ScheduleSessionExpiredException();
      final pageItems = rawItems.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      items.addAll(pageItems);
      final total = _intOf(json['totalCount']) ?? _intOf(json['totalResult']) ?? items.length;
      if (items.length >= total || pageItems.isEmpty) break;
      if (page == 100) throw const ScheduleException('成绩记录过多，请稍后重试');
    }
    return items;
  }

  /// POST /kwgl/kscx_cxXsksxxIndex.html?doType=query with the same pagination.
  Future<List<Map<String, dynamic>>> fetchExams(Semester? term) async {
    final items = <Map<String, dynamic>>[];
    for (var page = 1; page <= 100; page++) {
      final json = await _post(
        examsPath,
        {
          'xnm': term == null ? '' : '${term.xnm}',
          'xqm': term == null ? '' : '${term.xqm}',
          'ksmcdmb_id': '',
          'kch': '',
          'kc': '',
          'ksrq': '',
          'kkbm_id': '',
          'queryModel.showCount': '$pageSize',
          'queryModel.currentPage': '$page',
        },
        const {'items'},
      );
      final rawItems = json['items'];
      if (rawItems is! List) throw const ScheduleSessionExpiredException();
      final pageItems = rawItems.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      items.addAll(pageItems);
      final total = _intOf(json['totalCount']) ?? _intOf(json['totalResult']) ?? items.length;
      if (items.length >= total || pageItems.isEmpty) break;
      if (page == 100) throw const ScheduleException('考试记录过多，请稍后重试');
    }
    return items;
  }

  void close() => session.clear();

  static int? _intOf(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}
