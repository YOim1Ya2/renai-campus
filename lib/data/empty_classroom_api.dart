import 'dart:async';
import 'dart:convert';
import 'dart:io' show HandshakeException, SocketException;

import 'package:http/http.dart' as http;

import 'cookie_session.dart';
import 'empty_classroom_models.dart';
import 'tjrac_api.dart';

/// Read-only client for the verified Zhengfang empty-classroom endpoint.
///
/// Reuses [CookieSession.postForm] and surfaces session expiry via
/// [ScheduleSessionExpiredException] so AppState handles it uniformly.
class EmptyClassroomApi {
  EmptyClassroomApi({
    required this.session,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const endpointPath =
      '/cdjy/cdjy_cxKxcdlb.html?doType=query&gnmkdm=N2155';
  static const pageSize = 100;
  static const maxPages = 20;

  final CookieSession session;
  final DateTime Function() _clock;

  Future<List<EmptyClassroomItem>> fetchFreeRooms(
    EmptyClassroomQuery query,
  ) async {
    if (!session.hasSession) throw const ScheduleSessionExpiredException();
    if (query.zcd == 0 || query.jcd == 0 || query.weekday < 1 || query.weekday > 7) {
      throw const ScheduleException('查询周次或节次参数无效');
    }

    final collected = <EmptyClassroomItem>[];
    var seenRows = 0;

    for (var page = 1; page <= maxPages; page++) {
      final json = await _postQuery(query, page: page);
      final rawItems = json['items'];
      if (rawItems is! List) {
        throw const ScheduleParseException('教务返回数据格式异常，请稍后重试');
      }

      final pageMaps = rawItems
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
      seenRows += pageMaps.length;

      for (final row in pageMaps) {
        final item = EmptyClassroomItem.fromPortal(row);
        if (item != null) collected.add(item);
      }

      final total =
          _intOf(json['totalCount']) ?? _intOf(json['totalResult']) ?? seenRows;
      if (seenRows >= total || pageMaps.isEmpty) break;
    }

    return List.unmodifiable(collected);
  }

  Future<Map<String, dynamic>> _postQuery(
    EmptyClassroomQuery query, {
    required int page,
  }) async {
    final form = <String, String>{
      'xqh_id': query.campusId,
      'xnm': '${query.term.xnm}',
      'xqm': '${query.term.xqm}',
      'cdlb_id': '',
      'cdejlb_id': '',
      'qszws': '',
      'jszws': '',
      'cdmc': '',
      'lh': query.buildingCode,
      'jyfs': '0',
      'cdjylx': '',
      'sfbhkc': '',
      'sfkpk': '',
      'sfkjy': '',
      'zcd': '${query.zcd}',
      'xqj': '${query.weekday}',
      'jcd': '${query.jcd}',
      '_search': 'false',
      'nd': '${_clock().millisecondsSinceEpoch}',
      'queryModel.showCount': '$pageSize',
      'queryModel.currentPage': '$page',
      'queryModel.sortName': 'cdbh ',
      'queryModel.sortOrder': 'asc',
      'time': '0',
    };
    try {
      final response = await session.postForm(endpointPath, form);
      return _decode(response);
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
      throw const ScheduleNetworkException();
    }
  }

  Map<String, dynamic> _decode(http.Response response) {
    final status = response.statusCode;
    final location = response.headers['location'] ?? '';
    final contentType = response.headers['content-type'] ?? '';
    final body = utf8.decode(response.bodyBytes, allowMalformed: true).trim();

    if (status == 901 ||
        status == 302 ||
        status == 301 ||
        status == 303 ||
        status == 307 ||
        status == 308 ||
        status == 401) {
      throw const ScheduleSessionExpiredException();
    }
    if (location.contains('login_slogin') ||
        contentType.toLowerCase().contains('text/html') ||
        body.startsWith('<') ||
        body.contains('login_slogin') ||
        body.contains('会话失效') ||
        body.contains('登录超时') ||
        body.contains('请重新登录')) {
      throw const ScheduleSessionExpiredException();
    }
    if (status == 403) {
      throw const ScheduleException('教务访问受限（HTTP 403），请稍后再试');
    }
    if (status < 200 || status >= 300) {
      throw ScheduleException('教务服务暂时不可用（HTTP $status）');
    }
    if (body.isEmpty) {
      throw const ScheduleParseException('教务返回内容为空，请稍后重试');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw const ScheduleParseException('教务返回数据格式异常，请稍后重试');
    }
    if (decoded is! Map) {
      throw const ScheduleParseException('教务返回数据结构异常，请稍后重试');
    }
    final map = Map<String, dynamic>.from(decoded);
    if (!map.containsKey('items')) {
      throw const ScheduleParseException('教务返回数据缺少必要字段，请稍后重试');
    }
    return map;
  }

  void close() => session.clear();

  static int? _intOf(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}
