import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:renai_campus/core/semester.dart';
import 'package:renai_campus/data/cookie_session.dart';
import 'package:renai_campus/data/tjrac_api.dart';
import 'package:renai_campus/data/tjrac_mapper.dart';

void main() {
  group('semester encoding', () {
    test('covers January and academic year boundaries', () {
      expect(Semester.fromDate(DateTime(2027, 1, 10)).key, '2026-2027-1');
      expect(Semester.fromDate(DateTime(2026, 9, 1)).key, '2026-2027-1');
      expect(Semester.fromDate(DateTime(2027, 2, 1)).key, '2026-2027-2');
      expect(Semester.fromDate(DateTime(2027, 8, 31)).key, '2026-2027-2');
      expect(const Semester(2026, 3).previous.key, '2025-2026-2');
      expect(const Semester(2026, 12).previous.key, '2026-2027-1');
      expect(Semester.fromKey('2026-2027-2')!.xqm, 12);
    });
  });

  group('official field mapping', () {
    test('maps kcmc/xm/cdmc/xqj/jcs/zcd including odd weeks', () {
      final raw = {
        'kbList': [
          {
            'kcmc': '示例课程',
            'xm': '示例教师',
            'cdmc': '示例教室',
            'xqj': '3',
            'jcs': '9-10节',
            'jc': '9-10节',
            'zcd': '1-8周(单)',
            'kch': 'DEMO01',
            'kcbj': '',
          },
          {'kcmc': '空周课程', 'xqj': 2, 'jcs': '', 'jc': '11-12节', 'zcd': '2-6周(双)'},
        ],
        'sjkList': [
          {'sjkcgs': '示例实践课', 'xf': '1'},
        ],
      };
      final data = TjracMapper.toSchedule(raw, term: const Semester(2026, 3), fetchedAt: DateTime(2026, 12, 21));
      expect(data.courses, hasLength(2));
      final c = data.courses.firstWhere((item) => item.name == '示例课程');
      final other = data.courses.firstWhere((item) => item.name == '空周课程');
      expect(c.name, '示例课程');
      expect(c.teacher, '示例教师');
      expect(c.room, '示例教室');
      expect(c.day, 3);
      expect(c.sections, [9, 10]);
      expect(c.weeks, [1, 3, 5, 7]);
      expect(other.sections, [11, 12]);
      expect(other.weeks, [2, 4, 6]);
      expect(data.notes.single, contains('示例实践课'));
      expect(data.semester, '2026-2027-1');
    });

    test('parseWeeks handles mixed odd/even segments independently', () {
      expect(TjracMapper.parseWeeks('1-5周(单),6-10周'), [1, 3, 5, 6, 7, 8, 9, 10]);
      expect(TjracMapper.parseWeeks('1-8周(单),9-16周(双)'), [1, 3, 5, 7, 10, 12, 14, 16]);
      expect(
        TjracMapper.parseWeeks('1-16周'),
        [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16],
      );
      expect(TjracMapper.parseWeeks('1-8周(双)'), [2, 4, 6, 8]);
      expect(TjracMapper.parseWeeks('3周'), [3]);
    });
  });

  group('cookie format', () {
    test('retains only JSESSIONID and route; rejects partial or wrong format', () {
      final session = CookieSession();
      expect(session.loadCookieHeader('foo=bar'), isFalse);
      expect(session.loadCookieHeader('JSESSIONID=only-one'), isFalse);
      expect(session.loadCookieHeader('JSESSIONID=a; route=r; other=x'), isTrue);
    });
  });

  group('session expiry detection', () {
    Future<TjracApi> apiWith(MockClientHandler handler) async {
      final api = TjracApi(session: CookieSession(client: MockClient(handler)));
      api.loadCookies('JSESSIONID=unit-test; route=unit-route');
      return api;
    }

    for (final status in [302, 901]) {
      test('HTTP $status is session expiry', () async {
        final api = await apiWith((_) async => http.Response('', status));
        await expectLater(api.fetchSchedule(const Semester(2026, 3)), throwsA(isA<ScheduleSessionExpiredException>()));
      });
    }

    test('HTML login page or explicit expiry message is session expiry; non-JSON or missing keys are parse errors', () async {
      const utf8Json = {'content-type': 'application/json; charset=utf-8'};
      const utf8Text = {'content-type': 'text/plain; charset=utf-8'};
      final htmlApi = await apiWith((_) async => http.Response('<html><body>登录</body></html>', 200, headers: {'content-type': 'text/html; charset=UTF-8'}));
      await expectLater(htmlApi.fetchExams(const Semester(2026, 3)), throwsA(isA<ScheduleSessionExpiredException>()));
      final explicitExpiryApi = await apiWith((_) async => http.Response('{"msg":"会话失效，请重新登录"}', 200, headers: utf8Json));
      await expectLater(explicitExpiryApi.fetchSchedule(const Semester(2026, 3)), throwsA(isA<ScheduleSessionExpiredException>()));
      final badApi = await apiWith((_) async => http.Response('系统维护中，请稍后访问', 200, headers: utf8Text));
      await expectLater(
        badApi.fetchGrades(const Semester(2026, 3)),
        throwsA(isA<ScheduleParseException>()),
      );
      final schemaApi = await apiWith((_) async => http.Response('{"unexpected":true}', 200, headers: utf8Json));
      await expectLater(
        schemaApi.fetchSchedule(const Semester(2026, 3)),
        throwsA(isA<ScheduleParseException>()),
      );
    });
  });

  test('exams use the same 100-row pagination and stop at totalCount', () async {
    final pages = <String>[];
    final api = TjracApi(
      session: CookieSession(
        client: MockClient((request) async {
          final body = Uri.splitQueryString(request.body);
          expect(request.url.path, '/kwgl/kscx_cxXsksxxIndex.html');
          expect(body['queryModel.showCount'], '100');
          expect(body['xnm'], '');
          expect(body['xqm'], '');
          pages.add(body['queryModel.currentPage']!);
          final page = int.parse(body['queryModel.currentPage']!);
          final count = page == 1 ? 100 : 17;
          return http.Response(
            jsonEncode({'items': [for (var i = 0; i < count; i++) {'kcmc': '考试$page-$i', 'ksmc': '结课考试'}], 'totalCount': 117}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    )..loadCookies('JSESSIONID=unit-test; route=unit-route');
    final rows = await api.fetchExams(null);
    expect(rows, hasLength(117));
    expect(pages, ['1', '2']);
  });

  test('grades use 100-row pages and stop when totalCount reached', () async {
    final pages = <String>[];
    final api = TjracApi(
      session: CookieSession(
        client: MockClient((request) async {
          final body = Uri.splitQueryString(request.body);
          expect(body['queryModel.showCount'], '100');
          pages.add(body['queryModel.currentPage']!);
          expect(request.headers['Cookie'], contains('JSESSIONID='));
          expect(request.headers['Cookie'], contains('route='));
          expect(request.followRedirects, isFalse);
          final page = int.parse(body['queryModel.currentPage']!);
          final count = page == 1 ? 100 : 23;
          return http.Response(
            jsonEncode({'items': [for (var i = 0; i < count; i++) {'kcmc': '课程$page-$i', 'xf': '1'}], 'totalCount': 123}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    )..loadCookies('JSESSIONID=unit-test; route=unit-route');
    final rows = await api.fetchGrades(const Semester(2026, 3));
    expect(rows, hasLength(123));
    expect(pages, ['1', '2']);
  });
}
