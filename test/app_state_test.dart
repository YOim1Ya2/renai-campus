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
}
