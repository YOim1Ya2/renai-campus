import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:renai_campus/core/semester.dart';
import 'package:renai_campus/core/slots.dart';
import 'package:renai_campus/data/cookie_session.dart';
import 'package:renai_campus/data/empty_classroom_api.dart';
import 'package:renai_campus/data/empty_classroom_models.dart';
import 'package:renai_campus/data/tjrac_api.dart';

void main() {
  group('bitmasks and period resolution', () {
    test('matches verified Zhengfang masks including evening 9-12', () {
      expect(zcdMaskForWeek(18), 131072);
      expect(jcdMaskForSections([1, 2]), 3);
      expect(jcdMaskForSections([3, 4]), 12);
      expect(jcdMaskForSections([5, 6]), 48);
      expect(jcdMaskForSections([7, 8]), 192);
      expect(jcdMaskForSections([9, 10]), 768);
      expect(jcdMaskForSections([9, 10, 11, 12]), 3840);
      expect(ClassroomBuilding.teachingBuildings.map((b) => b.label), [
        '1教',
        '2教',
        '3教',
        '4教',
        '5教',
        '6教',
      ]);
      expect(ClassroomBuilding.isAllowedCode('0007'), isFalse);
    });

    test('resolves now period from timetable slots', () {
      final morning = resolveClassroomPeriod(
        ClassroomPeriod.now,
        slots: defaultTimetableSlots,
        at: DateTime(2026, 12, 29, 8, 20),
      );
      expect(morning.periodLabel, '1-2节');
      expect(morning.jcdMask, 3);

      final afternoon = resolveClassroomPeriod(
        ClassroomPeriod.now,
        slots: defaultTimetableSlots,
        at: DateTime(2026, 12, 29, 14, 15),
      );
      expect(afternoon.periodLabel, '5-6节');
      expect(afternoon.jcdMask, 48);

      final evening = resolveClassroomPeriod(
        ClassroomPeriod.now,
        slots: defaultTimetableSlots,
        at: DateTime(2026, 12, 29, 19, 10),
      );
      expect(evening.periodLabel, '9-12节');
      expect(evening.jcdMask, 3840);
    });
  });

  group('EmptyClassroomApi', () {
    test('sends verified payload, paginates, and filters out 7教/labs', () async {
      final pages = <String>[];
      final session = CookieSession(
        client: MockClient((request) async {
          expect(
            request.url.toString(),
            'http://jwgl.tjrac.edu.cn/cdjy/cdjy_cxKxcdlb.html?doType=query&gnmkdm=N2155',
          );
          expect(request.followRedirects, isFalse);
          expect(request.headers['Cookie'], contains('JSESSIONID='));
          final form = Uri.splitQueryString(request.body);
          expect(form['xqh_id'], '1');
          expect(form['xnm'], '2026');
          expect(form['xqm'], '3');
          expect(form['lh'], '');
          expect(form['zcd'], '131072');
          expect(form['xqj'], '2');
          expect(form['jcd'], '3840');
          expect(form['jyfs'], '0');
          pages.add(form['queryModel.currentPage']!);
          final page = int.parse(form['queryModel.currentPage']!);
          final items = page == 1
              ? [
                  {
                    'cd_id': '01101',
                    'cdbh': '#01101',
                    'cdmc': '1教学楼101',
                    'jxlmc': '第一教学楼',
                    'lh': '0001',
                    'lch': '1',
                    'zws': '111',
                    'cdlbmc': '公共多媒体教室',
                  },
                  {
                    'cd_id': '07101',
                    'cdbh': '#07101',
                    'cdmc': '7教学楼101',
                    'jxlmc': '第七教学楼',
                    'lh': '0007',
                    'lch': '1',
                    'zws': '80',
                  },
                  {
                    'cd_id': '10101',
                    'cdbh': '#10101',
                    'cdmc': '1实验楼101',
                    'lh': '1001',
                    'lch': '1',
                    'zws': '60',
                  },
                ]
              : [
                  {
                    'cd_id': '06408',
                    'cdbh': '#06408',
                    'cdmc': '6教学楼408',
                    'jxlmc': '第六教学楼',
                    'lh': '0006',
                    'lch': '4',
                    'zws': '96',
                  },
                ];
          return http.Response(
            jsonEncode({'items': items, 'totalCount': 4}),
            200,
            headers: {'content-type': 'application/json; charset=UTF-8'},
          );
        }),
      )..loadCookieHeader('JSESSIONID=test; route=r');

      final api = EmptyClassroomApi(
        session: session,
        clock: () => DateTime(2026, 12, 29, 15, 0),
      );
      final rooms = await api.fetchFreeRooms(
        const EmptyClassroomQuery(
          term: Semester(2026, 3),
          week: 18,
          weekday: 2,
          sections: [9, 10, 11, 12],
        ),
      );

      expect(pages, ['1', '2']);
      expect(rooms, hasLength(2));
      expect(rooms[0].buildingLabel, '1教');
      expect(rooms[0].floor, 1);
      expect(rooms[0].roomNumber, '101');
      expect(rooms[0].seats, 111);
      expect(rooms[1].buildingLabel, '6教');
      expect(rooms[1].floor, 4);
      expect(rooms[1].roomNumber, '408');

      final grouped = EmptyClassroomResult(
        items: rooms,
        week: 18,
        weekday: 2,
        effectivePeriodLabel: '9-12节',
        fetchedAt: DateTime(2026, 12, 29, 15, 0),
      ).groupByBuildingAndFloor();
      expect(grouped.keys.toList(), ['1教', '6教']);
    });

    test('maps 302 redirect to ScheduleSessionExpiredException', () async {
      final session = CookieSession(
        client: MockClient(
          (_) async => http.Response(
            '',
            302,
            headers: {'location': '/xtgl/login_slogin.html'},
          ),
        ),
      )..loadCookieHeader('JSESSIONID=test; route=r');
      final api = EmptyClassroomApi(session: session);
      await expectLater(
        api.fetchFreeRooms(
          const EmptyClassroomQuery(
            term: Semester(2026, 3),
            week: 18,
            weekday: 2,
            sections: [1, 2],
          ),
        ),
        throwsA(isA<ScheduleSessionExpiredException>()),
      );
    });
  });
}
