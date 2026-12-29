import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/widgets/widget_data.dart';
import 'package:renai_campus/data/cookie_session.dart';
import 'package:renai_campus/data/tjrac_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TrackingApi extends TjracApi {
  _TrackingApi({required super.session, required this.onClose});

  final void Function() onClose;

  @override
  void close() {
    onClose();
    super.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fallback and offline cache survive an expired session', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'tjrac_cookie_header_v1': 'JSESSIONID=test-only; route=unit-route'});
    final prefs = await SharedPreferences.getInstance();
    final day = DateTime(2026, 12, 21, 21, 30); // after 21:00: no sync blackout
    const jsonHeaders = {'content-type': 'application/json; charset=utf-8'};
    final client = MockClient((request) async {
      if (request.url.path.contains('xskbcx_cxXsgrkb')) {
        final body = Uri.splitQueryString(request.body);
        if (body['xnm'] == '2026' && body['xqm'] == '3') {
          return http.Response(jsonEncode({'kbList': [], 'sjkList': []}), 200, headers: jsonHeaders);
        }
        if (body['xnm'] == '2025' && body['xqm'] == '12') {
          return http.Response(jsonEncode({
            'kbList': [
              {'kcmc': '边界回退课程', 'xm': '教师', 'cdmc': 'A101', 'xqj': '1', 'jcs': '11-12节', 'zcd': '1-16周', 'kch': 'T1', 'kcbj': ''},
            ],
            'sjkList': [],
          }), 200, headers: jsonHeaders);
        }
      }
      return http.Response('{"items":[],"totalCount":0}', 200, headers: jsonHeaders);
    });
    TjracApi api() => TjracApi(session: CookieSession(client: client));
    final state = AppState(prefs, secure: const FlutterSecureStorage(), apiFactory: api, clock: () => day, widgets: const WidgetPublisher(enabled: false));
    await state.load();
    expect(state.isConfigured, isTrue);
    expect(state.hasSession, isTrue);
    await state.refreshSchedule();
    expect(state.scheduleMeta!.termKey, '2025-2026-2');
    expect(state.scheduleMeta!.notice, contains('自动显示上一学期'));
    expect(state.schedule!.courses.single.sections, [11, 12]);
    expect(state.schedule!.courses.single.weeks, List.generate(16, (i) => i + 1));
    expect(state.schedule!.slots, hasLength(12));
    expect(prefs.getString(AppState.scheduleCacheKey), isNotNull);

    // Reopen with all new requests returning expired HTML. Cache must survive.
    final expiredClient = MockClient((_) async => http.Response('<html>login_slogin</html>', 302, headers: {'location': '/xtgl/login_slogin.html'}));
    final reopened = AppState(prefs, secure: const FlutterSecureStorage(), apiFactory: () => TjracApi(session: CookieSession(client: expiredClient)), clock: () => day, widgets: const WidgetPublisher(enabled: false));
    await reopened.load();
    expect(reopened.schedule, isNotNull);
    await expectLater(reopened.refreshGrades(), throwsA(isA<ScheduleSessionExpiredException>()));
    expect(reopened.sessionExpired, isTrue);
    expect(reopened.schedule, isNotNull);
    expect(reopened.gradeMeta, isNull);
  });

  test('concurrent refreshes keep busy true until all finish and close every TjracApi', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'tjrac_cookie_header_v1': 'JSESSIONID=test-only; route=unit-route'});
    final prefs = await SharedPreferences.getInstance();
    final day = DateTime(2026, 12, 21, 12, 0);
    final scheduleGate = Completer<void>();
    final gradesGate = Completer<void>();
    var created = 0;
    var closed = 0;

    const utf8Json = {'content-type': 'application/json; charset=utf-8'};
    TjracApi apiFactory() {
      created++;
      final client = MockClient((request) async {
        if (request.url.path.contains('xskbcx_cxXsgrkb')) {
          await scheduleGate.future;
          return http.Response(
            jsonEncode({
              'kbList': [
                {'kcmc': '并发测试课', 'xm': '教师', 'cdmc': 'B201', 'xqj': '1', 'jcs': '1-2节', 'zcd': '1-16周', 'kch': 'C1', 'kcbj': ''},
              ],
              'sjkList': [],
            }),
            200,
            headers: utf8Json,
          );
        }
        await gradesGate.future;
        return http.Response(
          jsonEncode({
            'items': [
              {'kcmc': '并发成绩', 'xf': '2', 'cj': '90'},
            ],
            'totalCount': 1,
          }),
          200,
          headers: utf8Json,
        );
      });
      return _TrackingApi(session: CookieSession(client: client), onClose: () => closed++);
    }

    final state = AppState(
      prefs,
      secure: const FlutterSecureStorage(),
      apiFactory: apiFactory,
      clock: () => day,
      widgets: const WidgetPublisher(enabled: false),
    );
    await state.load();

    final f1 = state.refreshSchedule();
    final f2 = state.refreshGrades();
    expect(state.busy, isTrue);

    gradesGate.complete();
    await f2;
    expect(state.busy, isTrue, reason: 'refreshSchedule is still in flight');
    expect(closed, 1);

    scheduleGate.complete();
    await f1;
    expect(state.busy, isFalse);
    expect(created, 2);
    expect(closed, 2);
  });

  test('non-expiry parse error does not mark sessionExpired and still closes api', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'tjrac_cookie_header_v1': 'JSESSIONID=test-only; route=unit-route'});
    final prefs = await SharedPreferences.getInstance();
    var closed = 0;

    final state = AppState(
      prefs,
      secure: const FlutterSecureStorage(),
      apiFactory: () => _TrackingApi(
        session: CookieSession(
          client: MockClient(
            (_) async => http.Response(
              '系统维护中',
              200,
              headers: const {'content-type': 'text/plain; charset=utf-8'},
            ),
          ),
        ),
        onClose: () => closed++,
      ),
      clock: () => DateTime(2026, 12, 21, 12, 0),
      widgets: const WidgetPublisher(enabled: false),
    );
    await state.load();

    await expectLater(state.refreshGrades(), throwsA(isA<ScheduleParseException>()));
    expect(state.sessionExpired, isFalse);
    expect(state.busy, isFalse);
    expect(closed, 1);
  });
}
