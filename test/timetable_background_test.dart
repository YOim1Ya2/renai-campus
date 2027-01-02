import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/platform/timetable_tools_bridge.dart';
import 'package:renai_campus/core/timetable_background.dart';
import 'package:renai_campus/core/ui/warm_overlay_toast.dart';
import 'package:renai_campus/data/tjrac_models.dart';
import 'package:renai_campus/features/schedule/timetable_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTimetableToolsBridge implements TimetableToolsBridge {
  String? nextPickedImage;
  final deletedPaths = <String>[];

  @override
  bool get supportsNativeFileActions => true;

  @override
  Future<String?> pickBackgroundImage() async => nextPickedImage;

  @override
  Future<bool> deleteBackgroundImage(String path) async {
    deletedPaths.add(path);
    return true;
  }

  @override
  Future<bool> exportScheduleFile({
    required String filename,
    required String content,
    String mimeType = 'application/json',
  }) async => true;

  @override
  Future<bool> shareScheduleFile({
    required String filename,
    required String content,
    String? subject,
  }) async => true;

  @override
  Future<bool> shareScheduleText({
    required String text,
    String? subject,
  }) async => true;

  @override
  Future<bool> saveScheduleImage({
    required String filename,
    required Uint8List bytes,
  }) async => true;

  @override
  Future<bool> shareScheduleImage({
    required String filename,
    required Uint8List bytes,
    String? subject,
  }) async => true;

  @override
  Future<String?> pickScheduleFile() async => null;
}

class _TestAppState extends AppState {
  _TestAppState(super.prefs) : super(clock: () => DateTime(2026, 9, 16, 9, 30));

  @override
  bool get hasSession => true;

  void showSampleSchedule() {
    final term = defaultSemester;
    schedule = ScheduleData(
      semester: term.key,
      timeModeId: 'renai',
      weekdays: ScheduleData.weekdayNames,
      slots: slots,
      courses: const [
        Course(
          name: '高等数学',
          day: 3,
          sections: [3, 4],
          weeks: [2],
          room: '东楼201',
          teacher: '王老师',
        ),
      ],
      notes: const [],
      fetchedAt: now(),
      weekCount: 20,
    );
    scheduleMeta = CacheMeta(
      termKey: term.key,
      termLabel: term.label,
      allTerms: false,
      notice: null,
      fetchedAt: now(),
    );
    notifyListeners();
  }
}

void main() {
  group('TimetableBackgroundConfig', () {
    test('encodes, decodes, and clamps out-of-range values', () {
      const cfg = TimetableBackgroundConfig(
        imagePath: '/data/user/0/app/files/timetable_backgrounds/bg_1.jpg',
        imageOpacity: 0.72,
        blurSigma: 8.5,
        cardOpacity: 0.90,
      );
      final decoded = TimetableBackgroundConfig.decode(cfg.encode());
      expect(decoded, cfg);
      expect(decoded.hasImage, isTrue);

      final clamped = TimetableBackgroundConfig.fromJson({
        'imagePath': '  /tmp/bg.jpg  ',
        'imageOpacity': 99,
        'blurSigma': -4,
        'cardOpacity': 0.1,
      });
      expect(clamped.imagePath, '/tmp/bg.jpg');
      expect(clamped.imageOpacity, TimetableBackgroundConfig.maxImageOpacity);
      expect(clamped.blurSigma, TimetableBackgroundConfig.minBlurSigma);
      expect(clamped.cardOpacity, TimetableBackgroundConfig.minCardOpacity);

      expect(TimetableBackgroundConfig.decode('{bad json'), TimetableBackgroundConfig.none);
      expect(TimetableBackgroundConfig.decode(null), TimetableBackgroundConfig.none);
    });
  });

  group('AppState timetable background persistence', () {
    test('persists across reload and clears on clearSession(clearCache: true)', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final state = AppState(prefs);
      addTearDown(state.dispose);

      const savedCfg = TimetableBackgroundConfig(
        imagePath: '/private/bg_test.jpg',
        imageOpacity: 0.65,
        blurSigma: 6.0,
        cardOpacity: 0.80,
      );
      expect(await state.setTimetableBackground(savedCfg), isTrue);
      expect(state.timetableBackground, savedCfg);

      final reloaded = AppState(prefs);
      addTearDown(reloaded.dispose);
      await reloaded.load();
      expect(reloaded.timetableBackground, savedCfg);

      await reloaded.clearSession(clearCache: true);
      expect(reloaded.timetableBackground, TimetableBackgroundConfig.none);
      expect(prefs.getString(AppState.timetableBackgroundKey), isNull);
    });
  });

  group('TimetableScreen custom background UI', () {
    late _TestAppState state;
    late _FakeTimetableToolsBridge bridge;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      state = _TestAppState(await SharedPreferences.getInstance());
      state.showSampleSchedule();
      bridge = _FakeTimetableToolsBridge();
      addTearDown(() {
        dismissWarmOverlayToast();
        state.dispose();
      });
    });

    Future<void> pumpTimetable(WidgetTester t, {bool dark = false}) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 780);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        AnimatedBuilder(
          animation: state,
          builder: (_, _) => MaterialApp(
            theme: AppTheme.light(state.palette.name, true),
            darkTheme: AppTheme.dark(state.palette.name, true),
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            home: Scaffold(
              body: TimetableScreen(
                state: state,
                toolsBridge: bridge,
                backgroundImageBuilder: (_, path) => ColoredBox(
                  key: ValueKey('fake-bg-img-$path'),
                  color: const Color(0xFF4477AA),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('picks background image, renders live background, adjusts sliders and removes', (
      t,
    ) async {
      bridge.nextPickedImage = '/app/files/timetable_backgrounds/bg_42.jpg';
      await pumpTimetable(t);

      expect(find.byKey(const ValueKey('timetable-custom-background')), findsNothing);

      await t.tap(find.byKey(const ValueKey('timetable-more')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('timetable-background-entry')));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const ValueKey('bg-pick-image')));
      await t.pumpAndSettle();

      expect(
        state.timetableBackground.imagePath,
        '/app/files/timetable_backgrounds/bg_42.jpg',
      );
      expect(
        find.byKey(const ValueKey('timetable-custom-background')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey(
            'fake-bg-img-/app/files/timetable_backgrounds/bg_42.jpg',
          ),
        ),
        findsWidgets,
      );

      // Sliders appear once an image is selected.
      expect(find.byKey(const ValueKey('bg-opacity-slider')), findsOneWidget);
      expect(find.byKey(const ValueKey('bg-blur-slider')), findsOneWidget);
      expect(find.byKey(const ValueKey('bg-card-opacity-slider')), findsOneWidget);

      // Drag blur slider to the right and verify it updates state.
      await t.drag(
        find.byKey(const ValueKey('bg-blur-slider')),
        const Offset(120, 0),
      );
      await t.pumpAndSettle();
      expect(state.timetableBackground.blurSigma, greaterThan(0));

      // Reset parameters back to defaults.
      await t.ensureVisible(find.byKey(const ValueKey('bg-reset-params')));
      await t.tap(find.byKey(const ValueKey('bg-reset-params')));
      await t.pumpAndSettle();
      expect(
        state.timetableBackground.blurSigma,
        TimetableBackgroundConfig.defaultBlurSigma,
      );

      // Clear background image.
      await t.ensureVisible(find.byKey(const ValueKey('bg-clear-image')));
      await t.tap(find.byKey(const ValueKey('bg-clear-image')));
      await t.pumpAndSettle();
      expect(state.timetableBackground.hasImage, isFalse);
      expect(bridge.deletedPaths, [
        '/app/files/timetable_backgrounds/bg_42.jpg',
      ]);
      expect(
        find.byKey(const ValueKey('timetable-custom-background')),
        findsNothing,
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('renders custom background cleanly in dark mode', (t) async {
      await state.setTimetableBackground(
        const TimetableBackgroundConfig(
          imagePath: '/app/bg_dark.jpg',
          imageOpacity: 0.55,
          blurSigma: 4.0,
          cardOpacity: 0.88,
        ),
      );
      await pumpTimetable(t, dark: true);
      expect(
        find.byKey(const ValueKey('timetable-custom-background')),
        findsOneWidget,
      );
      expect(find.text('高等数学'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
