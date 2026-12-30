import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/semester.dart';
import 'package:renai_campus/core/ui/paper_haptics.dart';
import 'package:renai_campus/core/widgets/widget_data.dart';
import 'package:renai_campus/data/cookie_session.dart';
import 'package:renai_campus/data/empty_classroom_api.dart';
import 'package:renai_campus/data/empty_classroom_models.dart';
import 'package:renai_campus/data/tjrac_api.dart';
import 'package:renai_campus/data/tjrac_models.dart';
import 'package:renai_campus/features/shell/home_shell.dart';
import 'package:renai_campus/theme/palette.dart';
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

  test('HTTP 403 and 200 missing-items JSON are not misclassified as session expiry', () async {
    const jsonHeaders = {'content-type': 'application/json; charset=utf-8'};
    final api403 = TjracApi(
      session: CookieSession(
        client: MockClient((_) async => http.Response('forbidden', 403)),
      ),
    );
    api403.loadCookies('JSESSIONID=a; route=b');
    await expectLater(
      api403.fetchGrades(const Semester(2025, 12)),
      throwsA(
        isA<ScheduleException>().having(
          (e) => e,
          'not expired',
          isNot(isA<ScheduleSessionExpiredException>()),
        ),
      ),
    );
    api403.close();

    final empty403Session = CookieSession(
      client: MockClient((_) async => http.Response('forbidden', 403)),
    )..loadCookieHeader('JSESSIONID=a; route=b');
    final emptyApi403 = EmptyClassroomApi(session: empty403Session);
    const query = EmptyClassroomQuery(
      term: Semester(2025, 12),
      week: 1,
      weekday: 1,
      sections: [1, 2],
    );
    await expectLater(
      emptyApi403.fetchFreeRooms(query),
      throwsA(
        isA<ScheduleException>().having(
          (e) => e,
          'not expired',
          isNot(isA<ScheduleSessionExpiredException>()),
        ),
      ),
    );
    emptyApi403.close();

    final emptyBadJsonSession = CookieSession(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'message': '系统维护'}),
          200,
          headers: jsonHeaders,
        ),
      ),
    )..loadCookieHeader('JSESSIONID=a; route=b');
    final emptyApiBadJson = EmptyClassroomApi(session: emptyBadJsonSession);
    await expectLater(
      emptyApiBadJson.fetchFreeRooms(query),
      throwsA(isA<ScheduleParseException>()),
    );
    emptyApiBadJson.close();
  });

  test('refreshAll runs tasks independently and preserveSelectedTerms keeps user term', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      AppState.cookieKey: 'JSESSIONID=test-only; route=unit-route',
    });
    final prefs = await SharedPreferences.getInstance();
    const jsonHeaders = {'content-type': 'application/json; charset=utf-8'};
    final requestedTerms = <String, String>{};

    final state = AppState(
      prefs,
      secure: const FlutterSecureStorage(),
      apiFactory: () => TjracApi(
        session: CookieSession(
          client: MockClient((request) async {
            final body = Uri.splitQueryString(request.body);
            if (request.url.path.contains('xskbcx_cxXsgrkb')) {
              requestedTerms['schedule'] = '${body['xnm']}-${body['xqm']}';
              return http.Response(
                jsonEncode({
                  'kbList': [
                    {
                      'kcmc': '高等数学',
                      'xm': '李老师',
                      'cdmc': 'A101',
                      'xqj': '1',
                      'jcs': '1-2节',
                      'zcd': '1-16周',
                      'kch': 'M1',
                      'kcbj': '',
                    },
                  ],
                  'sjkList': [],
                }),
                200,
                headers: jsonHeaders,
              );
            }
            if (request.url.path.contains('cjcx_cxXsgrcj')) {
              requestedTerms['grades'] = '${body['xnm']}-${body['xqm']}';
              return http.Response('server error', 502);
            }
            requestedTerms['exams'] = '${body['xnm']}-${body['xqm']}';
            return http.Response(
              jsonEncode({
                'items': [
                  {
                    'ksmc': '期末',
                    'kcmc': '高等数学',
                    'kssj': '2026-12-25 09:00-11:00',
                    'cdmc': '东楼201',
                    'zwh': '18',
                  },
                ],
                'totalCount': 1,
              }),
              200,
              headers: jsonHeaders,
            );
          }),
        ),
      ),
      clock: () => DateTime(2026, 12, 21, 12, 0),
      widgets: const WidgetPublisher(enabled: false),
    );
    await state.load();
    state.examMeta = CacheMeta(
      termKey: const Semester(2024, 12).key,
      termLabel: const Semester(2024, 12).label,
      allTerms: false,
      notice: null,
      fetchedAt: DateTime(2026, 12, 20),
    );

    await expectLater(
      state.refreshAll(preserveSelectedTerms: true),
      throwsA(isA<ScheduleException>()),
    );
    // Grades failed, yet schedule and exams still succeeded independently.
    expect(state.schedule?.courses, hasLength(1));
    expect(state.exams, hasLength(1));
    expect(state.exams.single.seatNo, '18');
    expect(requestedTerms['exams'], '2024-12');
    expect(state.busy, isFalse);
  });

  test('clearSession(clearCache: true) resets appearance, slots, and reminder preferences', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      AppState.cookieKey: 'JSESSIONID=test-only; route=unit-route',
    });
    final prefs = await SharedPreferences.getInstance();
    final state = AppState(
      prefs,
      secure: const FlutterSecureStorage(),
      widgets: const WidgetPublisher(enabled: false),
    );
    await state.load();
    await state.setPalette(AppPalette.sky);
    await state.setThemeMode(AppThemeMode.dark);
    await state.setReduceGlass(true);
    await state.setHapticStrength(HapticStrength.off);
    await state.configureReminder(false, 1);
    await state.updateSlot(1, '08:15', '09:00');

    await state.clearSession(clearCache: true);

    expect(state.palette, AppPalette.standard);
    expect(state.themeMode, AppThemeMode.system);
    expect(state.reduceGlass, isFalse);
    expect(state.hapticStrength, HapticStrength.medium);
    expect(state.remindersEnabled, isTrue);
    expect(state.reminderDays, 7);
    expect(state.slots.first.timeRange, '08:00-08:45');
  });

  testWidgets('cold start with offline cache enters HomeShell even without active session', (t) async {
    SharedPreferences.setMockInitialValues({
      gradeCacheKey: encodeGradeCache(
        const [],
        CacheMeta(
          termKey: const Semester(2025, 12).key,
          termLabel: const Semester(2025, 12).label,
          allTerms: false,
          notice: null,
          fetchedAt: DateTime(2026, 12, 20),
        ),
      ),
    });
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = AppState(
      prefs,
      secure: const FlutterSecureStorage(),
      widgets: const WidgetPublisher(enabled: false),
    );
    await state.load();
    expect(state.hasSession, isFalse);
    expect(state.hasOfflineData, isTrue);

    await t.pumpWidget(RenaiApp(state: state));
    await t.pump();
    expect(find.byType(HomeShell), findsOneWidget);
  });
}
