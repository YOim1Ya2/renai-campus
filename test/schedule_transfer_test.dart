import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/course_edits.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/platform/timetable_tools_bridge.dart';
import 'package:renai_campus/core/schedule_image_exporter.dart';
import 'package:renai_campus/core/schedule_transfer.dart';
import 'package:renai_campus/core/semester.dart';
import 'package:renai_campus/core/slots.dart';
import 'package:renai_campus/core/ui/warm_overlay_toast.dart';
import 'package:renai_campus/data/tjrac_models.dart';
import 'package:renai_campus/features/schedule/timetable_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTransferToolsBridge implements TimetableToolsBridge {
  String? nextPickedFileContent;
  String? lastExportedFilename;
  String? lastExportedContent;
  String? lastExportedMimeType;
  String? lastSharedFilename;
  String? lastSharedContent;
  String? lastSavedImageFilename;
  Uint8List? lastSavedImageBytes;
  String? lastSharedImageFilename;
  Uint8List? lastSharedImageBytes;

  @override
  bool get supportsNativeFileActions => true;

  @override
  Future<String?> pickBackgroundImage() async => null;

  @override
  Future<bool> deleteBackgroundImage(String path) async => true;

  @override
  Future<bool> exportScheduleFile({
    required String filename,
    required String content,
    String mimeType = 'application/json',
  }) async {
    lastExportedFilename = filename;
    lastExportedContent = content;
    lastExportedMimeType = mimeType;
    return true;
  }

  @override
  Future<bool> shareScheduleFile({
    required String filename,
    required String content,
    String? subject,
  }) async {
    lastSharedFilename = filename;
    lastSharedContent = content;
    return true;
  }

  @override
  Future<bool> shareScheduleText({
    required String text,
    String? subject,
  }) async => true;

  @override
  Future<bool> saveScheduleImage({
    required String filename,
    required Uint8List bytes,
  }) async {
    lastSavedImageFilename = filename;
    lastSavedImageBytes = bytes;
    return true;
  }

  @override
  Future<bool> shareScheduleImage({
    required String filename,
    required Uint8List bytes,
    String? subject,
  }) async {
    lastSharedImageFilename = filename;
    lastSharedImageBytes = bytes;
    return true;
  }

  @override
  Future<String?> pickScheduleFile() async => nextPickedFileContent;
}

class _TransferTestState extends AppState {
  _TransferTestState(super.prefs)
    : super(clock: () => DateTime(2026, 9, 16, 9, 30));

  @override
  bool get hasSession => true;

  void showCourses(List<Course> courses, {Semester? term}) {
    final target = term ?? defaultSemester;
    schedule = ScheduleData(
      semester: target.key,
      timeModeId: 'renai',
      weekdays: ScheduleData.weekdayNames,
      slots: slots,
      courses: courses,
      notes: const [],
      fetchedAt: now(),
      weekCount: 20,
    );
    scheduleMeta = CacheMeta(
      termKey: target.key,
      termLabel: target.label,
      allTerms: false,
      notice: null,
      fetchedAt: now(),
    );
    notifyListeners();
  }
}

void main() {
  const sampleCourse = Course(
    name: '数据结构',
    teacher: '李教授',
    room: '信息楼302',
    day: 3,
    sections: [1, 2],
    weeks: [1, 2, 3, 4],
    rawWeeks: '1-4周',
    editId: 'local-internal-should-strip',
    movedFromWeek: 1,
  );
  const friendCourse = Course(
    name: '摄影艺术',
    teacher: '张老师',
    room: '艺术楼105',
    day: 3,
    sections: [3, 4],
    weeks: [2],
    rawWeeks: '第2周',
  );

  group('ScheduleTransferCodec', () {
    test('roundtrips share code and strips internal edit ids', () {
      final schedule = ScheduleData(
        semester: '2026-2027-1',
        timeModeId: 'renai',
        weekdays: ScheduleData.weekdayNames,
        slots: defaultTimetableSlots,
        courses: const [sampleCourse],
        notes: const ['备注1'],
        fetchedAt: DateTime(2026, 9, 16, 9, 30),
        weekCount: 20,
      );
      final payload = ScheduleTransferCodec.buildPayload(
        schedule: schedule,
        termKey: '2026-2027-1',
        termLabel: '2026-2027 学年 · 第1学期',
        semesterStart: DateTime(2026, 9, 7),
        label: '小明的课表',
        includeSlots: true,
        now: DateTime(2026, 9, 16, 9, 30),
      );

      final code = ScheduleTransferCodec.encodeShareCode(payload);
      expect(code, contains('【仁爱校园课表】小明的课表'));
      expect(code, contains(ScheduleTransferCodec.shareCodePrefix));

      // Verify compact binary v2 token is dramatically shorter than legacy v1.
      final v2Token = ScheduleTransferCodec.encodeCompactToken(payload);
      final v1Code = ScheduleTransferCodec.encodeLegacyV1ShareCode(payload);
      expect(v2Token.length, lessThan(v1Code.length));

      // Even when embedded inside chat text, decoder extracts the v2 share code.
      final wrapped = '这是我的课表：$code 谢谢！';
      final decoded = ScheduleTransferCodec.decode(
        wrapped,
        now: DateTime(2026, 9, 16, 10, 0),
      );
      expect(decoded.label, '小明的课表');
      expect(decoded.termKey, '2026-2027-1');
      expect(decoded.semesterStart, DateTime(2026, 9, 7));
      expect(decoded.includeSlots, isTrue);
      expect(decoded.courseCount, 1);
      expect(decoded.schedule.courses.single.name, '数据结构');
      expect(decoded.schedule.courses.single.editId, isEmpty);
      expect(decoded.schedule.courses.single.movedFromWeek, isNull);

      // Legacy RENAI_KB1 share codes remain 100% decodable.
      final legacyDecoded = ScheduleTransferCodec.decode(
        '旧口令 $v1Code',
        now: DateTime(2026, 9, 16, 10, 0),
      );
      expect(legacyDecoded.schedule.courses.single.name, '数据结构');
    });

    test('v2 binary encoding shrinks a realistic 20-course timetable significantly', () {
      final courses = [
        for (var i = 0; i < 20; i++)
          Course(
            name: ['高等数学', '大学英语', '数据结构', '计算机组成原理', '线性代数', '大学物理', '体育'][i % 7],
            teacher: ['王老师', '李教授', '张老师', '陈老师', '赵老师'][i % 5],
            room: ['东楼201', '信息楼302', '南楼105', '实验楼408'][i % 4],
            day: (i % 5) + 1,
            sections: [((i % 4) * 2) + 1, ((i % 4) * 2) + 2],
            weeks: List.generate(16, (w) => w + 1),
            rawWeeks: '1-16周',
            rawPeriod: '第${((i % 4) * 2) + 1}-${((i % 4) * 2) + 2}节',
          ),
      ];
      final schedule = ScheduleData(
        semester: '2026-2027-1',
        timeModeId: 'renai',
        weekdays: ScheduleData.weekdayNames,
        slots: defaultTimetableSlots,
        courses: courses,
        notes: const [],
        fetchedAt: DateTime(2026, 9, 16),
        weekCount: 20,
      );
      final payload = ScheduleTransferCodec.buildPayload(
        schedule: schedule,
        termKey: '2026-2027-1',
        termLabel: '2026-2027 学年 · 第1学期',
        label: '张三的课表',
        now: DateTime(2026, 9, 16),
      );
      final v2Token = ScheduleTransferCodec.encodeCompactToken(payload);
      final v1Code = ScheduleTransferCodec.encodeLegacyV1ShareCode(payload);
      expect(v2Token.length, lessThan(v1Code.length * 0.5));
      final roundtrip = ScheduleTransferCodec.decode(
        ScheduleTransferCodec.encodeShareCode(payload),
      );
      expect(roundtrip.courseCount, 20);
      expect(roundtrip.schedule.courses.first.weeks.length, 16);
      expect(roundtrip.schedule.courses.first.room, '东楼201');
    });

    test('roundtrips JSON file format and supports bare ScheduleData JSON', () {
      final schedule = ScheduleData(
        semester: '2026-2027-1',
        timeModeId: 'renai',
        weekdays: ScheduleData.weekdayNames,
        slots: defaultTimetableSlots,
        courses: const [friendCourse],
        notes: const [],
        fetchedAt: DateTime(2026, 9, 16),
        weekCount: 18,
      );
      final payload = ScheduleTransferCodec.buildPayload(
        schedule: schedule,
        termKey: '2026-2027-1',
        termLabel: '2026-2027 学年 · 第1学期',
        label: '室友/课表:A',
        now: DateTime(2026, 9, 16),
      );

      final jsonText = ScheduleTransferCodec.encodeJson(payload);
      final decoded = ScheduleTransferCodec.decode(jsonText);
      expect(decoded.courseCount, 1);
      expect(decoded.schedule.courses.single.name, '摄影艺术');
      expect(
        ScheduleTransferCodec.suggestedFilename(payload),
        '室友_课表_A_2026-2027-1_课表.renai.json',
      );

      // Bare ScheduleData JSON fallback.
      final bare = ScheduleTransferCodec.decode(jsonEncode(schedule.toJson()));
      expect(bare.courseCount, 1);
      expect(bare.schedule.courses.single.name, '摄影艺术');
    });

    test('encodes UTF-8 BOM CSV cleanly with proper escaping', () {
      const quotedCourse = Course(
        name: '数据结构, "算法"',
        teacher: '李教授',
        room: '信息楼302',
        day: 1,
        sections: [1, 2],
        weeks: [1, 3, 5, 7],
        flag: '实验课',
      );
      final schedule = ScheduleData(
        semester: '2026-2027-1',
        timeModeId: 'renai',
        weekdays: ScheduleData.weekdayNames,
        slots: defaultTimetableSlots,
        courses: const [sampleCourse, quotedCourse],
        notes: const [],
        fetchedAt: DateTime(2026, 9, 16),
      );
      final payload = ScheduleTransferCodec.buildPayload(
        schedule: schedule,
        termKey: '2026-2027-1',
        termLabel: '2026-2027 学年 · 第1学期',
        label: '测试课表',
        now: DateTime(2026, 9, 16),
      );
      final csv = ScheduleTransferCodec.encodeCsv(
        payload,
        slots: defaultTimetableSlots,
      );
      expect(csv.startsWith('\uFEFF星期,节次,上课时间,课程名称,教室,教师,周次,备注'), isTrue);
      expect(csv, contains('"数据结构, ""算法"""'));
      expect(csv, contains('1-7周(单)'));
      expect(csv, contains('08:00-09:35'));
      expect(
        ScheduleTransferCodec.suggestedFilename(payload, extension: 'csv'),
        '测试课表_2026-2027-1_课表.csv',
      );
    });

    test('renders valid high-resolution PNG bytes in light and dark mode', () async {
      final schedule = ScheduleData(
        semester: '2026-2027-1',
        timeModeId: 'renai',
        weekdays: ScheduleData.weekdayNames,
        slots: defaultTimetableSlots,
        courses: const [sampleCourse, friendCourse],
        notes: const [],
        fetchedAt: DateTime(2026, 9, 16),
      );
      final payload = ScheduleTransferCodec.buildPayload(
        schedule: schedule,
        termKey: '2026-2027-1',
        termLabel: '2026-2027 学年 · 第1学期',
        label: '高清导出测试',
        now: DateTime(2026, 9, 16),
      );
      for (final dark in [false, true]) {
        final png = await ScheduleImageExporter.renderPng(
          payload: payload,
          slots: defaultTimetableSlots,
          week: 2,
          calendar: SemesterCalendar(DateTime(2026, 9, 7)),
          dark: dark,
        );
        // PNG magic header: 89 50 4E 47 0D 0A 1A 0A
        expect(png.length, greaterThan(1000));
        expect(png.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      }
    });

    test('rejects invalid payloads with readable FormatException', () {
      expect(
        () => ScheduleTransferCodec.decode('   '),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => ScheduleTransferCodec.decode('RENAI_KB1:!!!not-base64!!!'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => ScheduleTransferCodec.decode('{"format":"other","schedule":{}}'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => ScheduleTransferCodec.decode(
          jsonEncode({
            'format': ScheduleTransferCodec.formatId,
            'version': 99,
            'schedule': {'courses': []},
          }),
        ),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => ScheduleTransferCodec.decode(
          jsonEncode({
            'courses': [
              {'name': '坏课', 'day': 9, 'sections': [1], 'weeks': [1]},
            ],
          }),
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('AppState schedule import persistence', () {
    test('saves, renames, deletes friend schedules without touching own schedule', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final state = _TransferTestState(prefs);
      addTearDown(state.dispose);

      state.showCourses(const [sampleCourse]);

      final friendPayload = ScheduleTransferCodec.buildPayload(
        schedule: ScheduleData(
          semester: '2026-2027-1',
          timeModeId: 'renai',
          weekdays: ScheduleData.weekdayNames,
          slots: defaultTimetableSlots,
          courses: const [friendCourse],
          notes: const [],
          fetchedAt: state.now(),
          weekCount: 20,
        ),
        termKey: '2026-2027-1',
        termLabel: '2026-2027 学年 · 第1学期',
        label: '室友小王',
        now: state.now(),
      );

      final saved = await state.saveImportedSchedule(friendPayload);
      expect(saved, isNotNull);
      expect(state.importedSchedules.length, 1);
      expect(state.schedule!.courses.single.name, '数据结构');

      expect(await state.renameImportedSchedule(saved!.id, '小王课表'), isTrue);
      expect(state.importedSchedules.single.label, '小王课表');

      // Reload from prefs and confirm persistence.
      final reloaded = AppState(prefs);
      addTearDown(reloaded.dispose);
      await reloaded.load();
      expect(reloaded.importedSchedules.length, 1);
      expect(reloaded.importedSchedules.single.label, '小王课表');
      expect(reloaded.hasOfflineData, isTrue);

      expect(await reloaded.deleteImportedSchedule(saved.id), isTrue);
      expect(reloaded.importedSchedules, isEmpty);
    });

    test('importScheduleAsCurrent replaces schedule and clears stale local edits', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final state = _TransferTestState(prefs);
      addTearDown(state.dispose);

      // Seed a stale edit on the target term.
      const termKey = '2026-2027-1';
      await prefs.setString(
        '${AppState.editsPrefix}$termKey',
        CourseBook(termKey, ScheduleData(
          semester: termKey,
          timeModeId: 'renai',
          weekdays: ScheduleData.weekdayNames,
          slots: defaultTimetableSlots,
          courses: const [],
          notes: const [],
          fetchedAt: state.now(),
        )).change(
          'local-old',
          CourseEdit('local-old', sampleCourse),
        ).encode(),
      );

      final payload = ScheduleTransferCodec.buildPayload(
        schedule: ScheduleData(
          semester: termKey,
          timeModeId: 'renai',
          weekdays: ScheduleData.weekdayNames,
          slots: defaultTimetableSlots,
          courses: const [friendCourse],
          notes: const [],
          fetchedAt: state.now(),
          weekCount: 20,
        ),
        termKey: termKey,
        termLabel: '2026-2027 学年 · 第1学期',
        semesterStart: DateTime(2026, 9, 7),
        label: '同班同学',
        now: state.now(),
      );

      expect(await state.importScheduleAsCurrent(payload), isTrue);
      expect(state.schedule!.courses.single.name, '摄影艺术');
      expect(state.scheduleMeta!.notice, '导入自「同班同学」');
      expect(state.calibratedStart, DateTime(2026, 9, 7));
      expect(prefs.getString('${AppState.editsPrefix}$termKey'), isNull);
    });
  });

  group('TimetableScreen export & import UI', () {
    late _TransferTestState state;
    late _FakeTransferToolsBridge bridge;
    String clipboardText = '';

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      state = _TransferTestState(await SharedPreferences.getInstance());
      bridge = _FakeTransferToolsBridge();
      clipboardText = '';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map;
              clipboardText = '${args['text'] ?? ''}';
              return null;
            }
            if (call.method == 'Clipboard.getData') {
              return <String, dynamic>{'text': clipboardText};
            }
            return null;
          });
      addTearDown(() {
        dismissWarmOverlayToast();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
        state.dispose();
      });
    });

    Future<void> pumpTimetable(WidgetTester t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 780);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        AnimatedBuilder(
          animation: state,
          builder: (_, _) => MaterialApp(
            theme: AppTheme.light(state.palette.name, true),
            home: Scaffold(
              body: TimetableScreen(state: state, toolsBridge: bridge),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('one-click copy share code, export file, and import friend schedule via clipboard', (
      t,
    ) async {
      state.showCourses(const [sampleCourse]);
      await pumpTimetable(t);
      expect(find.text('数据结构'), findsOneWidget);

      // 1. Open transfer sheet and export own schedule.
      await t.tap(find.byKey(const ValueKey('timetable-more')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('timetable-transfer-entry')));
      await t.pumpAndSettle();

      // Redundant copy subtitles should stay removed.
      expect(find.textContaining('包含每节课的起止时间配置'), findsNothing);
      expect(find.textContaining('口令已采用本地精简压缩'), findsNothing);

      await t.enterText(
        find.byKey(const ValueKey('transfer-export-label')),
        '我的主课表',
      );
      await t.tap(find.byKey(const ValueKey('transfer-copy-code')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 250));
      expect(clipboardText, contains('【仁爱校园课表】我的主课表'));
      expect(clipboardText, contains(ScheduleTransferCodec.shareCodePrefix));
      // Inline button feedback + top overlay toast above the sheet.
      expect(find.text('已复制课表口令'), findsOneWidget);
      expect(find.byKey(const ValueKey('warm-overlay-toast')), findsOneWidget);

      // Export high-res PNG image and trigger quick share action from toast.
      await t.tap(find.byKey(const ValueKey('transfer-export-image')));
      await t.runAsync(() async {
        for (var i = 0; i < 40 && bridge.lastSavedImageBytes == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      });
      await t.pump();
      await t.pump(const Duration(milliseconds: 250));
      expect(bridge.lastSavedImageFilename, endsWith('.png'));
      expect(bridge.lastSavedImageBytes, isNotNull);
      expect(
        find.byKey(const ValueKey('warm-overlay-toast-action')),
        findsOneWidget,
      );
      await t.tap(find.byKey(const ValueKey('warm-overlay-toast-action')));
      await t.pump();
      expect(bridge.lastSharedImageFilename, endsWith('.png'));
      expect(bridge.lastSharedImageBytes, isNotNull);

      // Export CSV table file.
      await t.tap(find.byKey(const ValueKey('transfer-export-csv')));
      await t.pumpAndSettle();
      expect(bridge.lastExportedFilename, endsWith('.csv'));
      expect(bridge.lastExportedMimeType, 'text/csv');
      expect(bridge.lastExportedContent, contains('数据结构'));

      await t.tap(find.byKey(const ValueKey('transfer-export-file')));
      await t.pumpAndSettle();
      expect(bridge.lastExportedFilename, contains('我的主课表'));
      expect(bridge.lastExportedMimeType, 'application/json');
      expect(bridge.lastExportedContent, contains('数据结构'));

      // 2. Put a friend's share code in clipboard and import as friend schedule.
      final friendPayload = ScheduleTransferCodec.buildPayload(
        schedule: ScheduleData(
          semester: '2026-2027-1',
          timeModeId: 'renai',
          weekdays: ScheduleData.weekdayNames,
          slots: defaultTimetableSlots,
          courses: const [friendCourse],
          notes: const [],
          fetchedAt: state.now(),
          weekCount: 20,
        ),
        termKey: '2026-2027-1',
        termLabel: '2026-2027 学年 · 第1学期',
        label: '室友小李',
        now: state.now(),
      );
      clipboardText = '给你发下课表 ${ScheduleTransferCodec.encodeShareCode(friendPayload)}';

      await t.tap(find.byKey(const ValueKey('transfer-tab-import')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('transfer-import-clipboard')));
      await t.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('transfer-import-preview')),
        findsOneWidget,
      );
      expect(find.text('确认保存并查看'), findsOneWidget);

      await t.ensureVisible(
        find.byKey(const ValueKey('transfer-confirm-import')),
      );
      await t.tap(find.byKey(const ValueKey('transfer-confirm-import')));
      await t.pumpAndSettle();

      // Now viewing friend's timetable!
      expect(find.text('摄影艺术'), findsOneWidget);
      expect(find.text('数据结构'), findsNothing);
      expect(find.byKey(const ValueKey('timetable-back-mine')), findsOneWidget);

      // Tap "切回我的" returns to own timetable.
      await t.tap(find.byKey(const ValueKey('timetable-back-mine')));
      await t.pumpAndSettle();
      expect(find.text('数据结构'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('timetable-switch-pill')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('unauthenticated empty timetable supports one-click file import as current schedule', (
      t,
    ) async {
      final payload = ScheduleTransferCodec.buildPayload(
        schedule: ScheduleData(
          semester: '2026-2027-1',
          timeModeId: 'renai',
          weekdays: ScheduleData.weekdayNames,
          slots: defaultTimetableSlots,
          courses: const [friendCourse],
          notes: const [],
          fetchedAt: state.now(),
          weekCount: 20,
        ),
        termKey: '2026-2027-1',
        termLabel: '2026-2027 学年 · 第1学期',
        label: '同班课表',
        now: state.now(),
      );
      bridge.nextPickedFileContent = ScheduleTransferCodec.encodeJson(payload);

      await pumpTimetable(t);
      expect(find.byKey(const ValueKey('timetable-empty-import')), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('timetable-empty-import')));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const ValueKey('transfer-import-file')));
      await t.pumpAndSettle();
      expect(find.text('确认设为我的课表'), findsOneWidget);

      await t.ensureVisible(
        find.byKey(const ValueKey('transfer-confirm-import')),
      );
      await t.tap(find.byKey(const ValueKey('transfer-confirm-import')));
      await t.pumpAndSettle();

      expect(state.schedule, isNotNull);
      expect(find.text('摄影艺术'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
