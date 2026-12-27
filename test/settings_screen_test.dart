import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/ui/dot_matrix_loader.dart';
import 'package:renai_campus/core/ui/warm_ios_switch.dart';
import 'package:renai_campus/features/auth/tjrac_login_screen.dart';
import 'package:renai_campus/features/settings/settings_screen.dart';
import 'package:renai_campus/features/settings/timetable_slots_page.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAppState extends AppState {
  _TestAppState(super.prefs, {this.signedIn = true});

  bool signedIn;
  int refreshAllCalls = 0;
  int clearSessionCalls = 0;
  Future<void> Function()? onRefreshAll;

  @override
  bool get hasSession => signedIn;

  @override
  Future<void> refreshAll() async {
    refreshAllCalls++;
    busy = true;
    notifyListeners();
    try {
      await onRefreshAll?.call();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  @override
  Future<void> clearSession({bool clearCache = false}) async {
    clearSessionCalls++;
    await super.clearSession(clearCache: clearCache);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'settings opens TimetableSlotsPage with slots 1..12 and reset in light and dark mode',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final state = _TestAppState(prefs, signedIn: true);
      addTearDown(state.dispose);

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      for (final dark in [false, true]) {
        await t.pumpWidget(
          MaterialApp(
            theme: dark
                ? AppTheme.dark(AppPalette.warmPaper.name)
                : AppTheme.light(AppPalette.warmPaper.name),
            home: Scaffold(body: SettingsScreen(state: state)),
          ),
        );
        await t.pumpAndSettle();

        final slotsEntry = find.text('作息时间（第 1–12 节）');
        await t.ensureVisible(slotsEntry);
        await t.pumpAndSettle();
        await t.tap(slotsEntry);
        await t.pumpAndSettle();

        expect(find.byType(TimetableSlotsPage), findsOneWidget);
        expect(find.text('上午（第 1–4 节）'), findsOneWidget);
        expect(find.text('下午（第 5–8 节）'), findsOneWidget);
        expect(find.text('晚上（第 9–12 节）'), findsOneWidget);
        for (var section = 1; section <= 12; section++) {
          expect(find.byKey(ValueKey('slot-$section')), findsOneWidget);
        }
        await state.updateSlot(1, '07:50', '08:35');
        await t.pumpAndSettle();
        expect(find.text('07:50-08:35'), findsOneWidget);

        final resetBtn = find.text('恢复默认时间');
        expect(resetBtn, findsOneWidget);
        await t.ensureVisible(resetBtn);
        await t.pumpAndSettle();
        await t.tap(resetBtn);
        await t.pumpAndSettle();

        // Confirmation dialog protects against accidental reset.
        expect(find.text('确认恢复'), findsOneWidget);
        await t.tap(find.text('取消'));
        await t.pumpAndSettle();
        expect(state.slots.first.timeRange, '07:50-08:35');

        await t.tap(resetBtn);
        await t.pumpAndSettle();
        await t.tap(find.text('确认恢复'));
        await t.pumpAndSettle();
        expect(state.slots.first.timeRange, '08:20-09:05');
        expect(t.takeException(), isNull);

        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.byType(SettingsScreen), findsOneWidget);
      }
    },
  );

  testWidgets(
    'settings renders light/dark cleanly with top-visible login, reminder segments, and 7-palette aligned matrix',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final state = _TestAppState(prefs, signedIn: true);
      addTearDown(state.dispose);

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      for (final (signedIn, dark, palette) in [
        (true, false, AppPalette.warmPaper),
        (true, true, AppPalette.warmPaper),
        (false, false, AppPalette.sky),
        (false, true, AppPalette.mono),
      ]) {
        state.signedIn = signedIn;
        await state.setDarkMode(dark);
        await state.setPalette(palette);

        await t.pumpWidget(
          MaterialApp(
            theme: dark
                ? AppTheme.dark(palette.name)
                : AppTheme.light(palette.name),
            home: Scaffold(body: SettingsScreen(state: state)),
          ),
        );
        await t.pumpAndSettle();

        // settings-login must be immediately hit-testable without scrolling.
        final loginFinder = find.byKey(const ValueKey('settings-login'));
        expect(loginFinder, findsOneWidget);
        expect(loginFinder.hitTestable(), findsOneWidget);
        expect(t.getBottomLeft(loginFinder).dy, lessThan(844));

        // 3 equal-width reminder day segments remain mounted and preserve height.
        for (final label in ['提前 1 天', '提前 3 天', '提前 7 天']) {
          expect(find.text(label), findsOneWidget);
        }
        final day1Rect = t.getRect(find.text('提前 1 天'));
        final day3Rect = t.getRect(find.text('提前 3 天'));
        final day7Rect = t.getRect(find.text('提前 7 天'));
        expect(day1Rect.center.dy, closeTo(day3Rect.center.dy, 1.0));
        expect(day3Rect.center.dy, closeTo(day7Rect.center.dy, 1.0));

        // 7 palettes: WarmPaper full-width + 6 palettes in a 2x3 grid.
        final warmTile = find.byKey(const ValueKey('palette-warmPaper'));
        final creamTile = find.byKey(const ValueKey('palette-cream'));
        final mintTile = find.byKey(const ValueKey('palette-mint'));
        expect(warmTile, findsOneWidget);
        expect(creamTile, findsOneWidget);
        expect(mintTile, findsOneWidget);
        expect(
          t.getSize(warmTile).width,
          greaterThan(t.getSize(creamTile).width * 1.5),
        );
        expect(
          t.getSize(creamTile).width,
          closeTo(t.getSize(mintTile).width, 1.0),
        );
        for (final p in AppPalette.values) {
          expect(find.byKey(ValueKey('palette-${p.name}')), findsOneWidget);
          expect(find.text(p.label), findsOneWidget);
        }

        // Core keys present.
        expect(find.byKey(const ValueKey('exam-reminder-switch')), findsOneWidget);
        expect(find.byKey(const ValueKey('theme-mode-control')), findsOneWidget);
        expect(find.byKey(const ValueKey('theme-mode-system')), findsOneWidget);
        expect(find.byKey(const ValueKey('theme-mode-light')), findsOneWidget);
        expect(find.byKey(const ValueKey('theme-mode-dark')), findsOneWidget);
        expect(find.byKey(const ValueKey('reduce-glass-switch')), findsOneWidget);
        expect(find.byKey(const ValueKey('pin-schedule-widget')), findsOneWidget);
        expect(find.byKey(const ValueKey('settings-campus')), findsNothing);
        if (signedIn) {
          expect(
            find.byKey(const ValueKey('settings-clear-session')),
            findsOneWidget,
          );
        }
        expect(t.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'WarmIosSwitch uses semantic green in dark neutral themes and ink in light neutral themes',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(AppPalette.warmPaper.name),
          home: Scaffold(
            body: Center(
              child: WarmIosSwitch(value: true, onChanged: (_) {}),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      final darkTrack = t.widget<AnimatedContainer>(
        find
            .descendant(
              of: find.byType(WarmIosSwitch),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      expect(
        (darkTrack.decoration! as BoxDecoration).color,
        const Color(0xFF30C858),
      );

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: Scaffold(
            body: Center(
              child: WarmIosSwitch(value: true, onChanged: (_) {}),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      final lightTrack = t.widget<AnimatedContainer>(
        find
            .descendant(
              of: find.byType(WarmIosSwitch),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      expect(
        (lightTrack.decoration! as BoxDecoration).color,
        const Color(0xFF181816),
      );
    },
  );

  testWidgets(
    'toggling dark mode or switching palettes keeps settings scroll position',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final state = _TestAppState(prefs, signedIn: true);
      addTearDown(state.dispose);

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 760);
      addTearDown(t.view.reset);

      await t.pumpWidget(RenaiApp(state: state));
      await t.pumpAndSettle();

      await t.tap(find.text('设置'));
      await t.pumpAndSettle();

      final scrollable = find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await t.drag(scrollable, const Offset(0, -320));
      await t.pumpAndSettle();

      final scrollViewFinder = find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(SingleChildScrollView),
      );
      final originalScrollElement = t.element(scrollViewFinder);
      final saved = t.state<ScrollableState>(scrollable).position.pixels;
      expect(saved, greaterThan(150));

      // Light warmPaper -> Dark warmPaper
      await t.tap(find.byKey(const ValueKey('theme-mode-dark')));
      await t.pumpAndSettle();
      expect(state.darkModeEnabled, isTrue);
      expect(t.element(scrollViewFinder), same(originalScrollElement));
      expect(
        t.state<ScrollableState>(scrollable).position.pixels,
        closeTo(saved, 1.0),
      );

      // Dark warmPaper -> Dark sky
      await t.tap(find.byKey(const ValueKey('palette-sky')));
      await t.pumpAndSettle();
      expect(state.palette, AppPalette.sky);
      expect(t.element(scrollViewFinder), same(originalScrollElement));
      expect(
        t.state<ScrollableState>(scrollable).position.pixels,
        closeTo(saved, 1.0),
      );

      // Dark sky -> Light sky -> Light warmPaper
      await t.tap(find.byKey(const ValueKey('theme-mode-light')));
      await t.pumpAndSettle();
      expect(state.darkModeEnabled, isFalse);
      expect(t.element(scrollViewFinder), same(originalScrollElement));
      expect(
        t.state<ScrollableState>(scrollable).position.pixels,
        closeTo(saved, 1.0),
      );

      await t.tap(find.byKey(const ValueKey('palette-warmPaper')));
      await t.pumpAndSettle();
      expect(state.palette, AppPalette.warmPaper);
      expect(t.element(scrollViewFinder), same(originalScrollElement));
      expect(
        t.state<ScrollableState>(scrollable).position.pixels,
        closeTo(saved, 1.0),
      );
    },
  );

  testWidgets(
    'refresh all pill refreshes data without clearing session or opening login',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final state = _TestAppState(prefs, signedIn: true);
      final pending = Completer<void>();
      state.onRefreshAll = () => pending.future;
      addTearDown(state.dispose);

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: state,
              builder: (_, _) => SettingsScreen(state: state),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      final refreshPill = find.text('刷新全部数据');
      expect(refreshPill, findsOneWidget);
      await t.tap(refreshPill);
      await t.pump();

      expect(state.refreshAllCalls, 1);
      expect(state.clearSessionCalls, 0);
      expect(find.byType(TjracLoginScreen), findsNothing);
      expect(find.byType(DotMatrixLoader), findsOneWidget);

      // Tapping again while busy must not re-enter refreshAll.
      await t.tap(refreshPill);
      await t.pump();
      expect(state.refreshAllCalls, 1);

      pending.complete();
      await t.pumpAndSettle();
      expect(find.byType(DotMatrixLoader), findsNothing);
      expect(find.text('课表、成绩和考试已刷新'), findsOneWidget);
      expect(state.clearSessionCalls, 0);
      expect(find.byType(TjracLoginScreen), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  test('reduceGlass defaults false and persists in SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = AppState(prefs);
    addTearDown(state.dispose);
    await state.load();
    expect(state.reduceGlass, isFalse);

    await state.setReduceGlass(true);
    expect(state.reduceGlass, isTrue);
    expect(prefs.getBool(AppState.reduceGlassKey), isTrue);

    final reloaded = AppState(prefs);
    addTearDown(reloaded.dispose);
    await reloaded.load();
    expect(reloaded.reduceGlass, isTrue);
  });

  testWidgets(
    'reduce glass toggle persists preference and skips BackdropFilter across controls',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final state = _TestAppState(prefs, signedIn: true);
      addTearDown(state.dispose);

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      await t.pumpWidget(RenaiApp(state: state));
      await t.pumpAndSettle();

      // Default off: dock & today glass refresh button use BackdropFilter.
      expect(state.reduceGlass, isFalse);
      expect(find.byType(BackdropFilter), findsWidgets);

      await t.tap(find.text('设置'));
      await t.pumpAndSettle();

      final toggle = find.byKey(const ValueKey('reduce-glass-switch'));
      await t.ensureVisible(toggle);
      await t.pumpAndSettle();

      await t.tap(toggle);
      await t.pumpAndSettle();

      expect(state.reduceGlass, isTrue);
      expect(prefs.getBool(AppState.reduceGlassKey), isTrue);
      expect(find.byType(BackdropFilter), findsNothing);

      // Switch back to Today tab -> Refresh button & Dock skip BackdropFilter too.
      await t.tap(find.text('今日'));
      await t.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing);
    },
  );
}
