import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/ui/dot_matrix_loader.dart';
import 'package:renai_campus/core/ui/reduced_glass.dart';
import 'package:renai_campus/core/ui/warm_ios_switch.dart';
import 'package:renai_campus/core/ui/warm_glass_sheet.dart';
import 'package:renai_campus/core/ui/warm_paper_dialog.dart';
import 'package:renai_campus/data/tjrac_models.dart';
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
  bool? lastClearCache;
  Future<void> Function()? onRefreshAll;

  @override
  bool get hasSession => signedIn;

  @override
  Future<void> refreshAll({bool preserveSelectedTerms = false}) async {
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
    lastClearCache = clearCache;
    signedIn = false;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<_TestAppState> pumpSettings(
    WidgetTester t, {
    bool dark = false,
    AppPalette palette = AppPalette.warmPaper,
    bool reducedGlass = false,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = _TestAppState(prefs, signedIn: true);
    state.palette = palette;
    state.themeMode = dark ? AppThemeMode.dark : AppThemeMode.light;
    addTearDown(state.dispose);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ReducedGlassScope(
        reduced: reducedGlass,
        child: MaterialApp(
          theme: dark
              ? AppTheme.dark(palette.name)
              : AppTheme.light(palette.name),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: state,
              builder: (_, _) => SettingsScreen(state: state),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return state;
  }

  Future<void> reveal(WidgetTester t, Finder finder) async {
    await t.scrollUntilVisible(
      finder,
      180,
      scrollable: find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
  }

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

        final slotsEntry = find.text('作息时间');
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
        expect(state.slots.first.timeRange, '08:00-08:45');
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
        expect(
          find.text(signedIn ? '教务已登录' : '未登录教务'),
          findsOneWidget,
        );
        expect(find.text('仅保存会话 Cookie，不存密码'), findsNothing);
        expect(find.text('桌面小组件'), findsOneWidget);
        expect(find.text('作息时间'), findsOneWidget);
        expect(find.text('添加「今日课表」到桌面'), findsNothing);
        expect(find.text('桌面直接查看今日课程'), findsNothing);
        expect(find.text('作息时间（第 1–12 节）'), findsNothing);
        expect(find.text('自定义每节课上下课时间'), findsNothing);
        expect(find.text('仅使用最近同步的考试安排'), findsNothing);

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
        expect(
          find.byKey(const ValueKey('exam-reminder-switch')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('theme-mode-control')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('theme-mode-system')), findsOneWidget);
        expect(find.byKey(const ValueKey('theme-mode-light')), findsOneWidget);
        expect(find.byKey(const ValueKey('theme-mode-dark')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('reduce-glass-switch')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('pin-schedule-widget')),
          findsOneWidget,
        );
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
            body: Center(child: WarmIosSwitch(value: true, onChanged: (_) {})),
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
            body: Center(child: WarmIosSwitch(value: true, onChanged: (_) {})),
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

      final refreshPill = find.text('刷新数据');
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

  test(
    'reduceGlass defaults false and persists in SharedPreferences',
    () async {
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
    },
  );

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

  testWidgets(
    'settings bottom actions use de-technical copy, clear spacing and neutral-vs-danger hierarchy',
    (t) async {
      for (final (dark, palette) in [
        (false, AppPalette.warmPaper),
        (true, AppPalette.warmPaper),
        (true, AppPalette.mono),
      ]) {
        final state = await pumpSettings(t, dark: dark, palette: palette);
        final logout = find.byKey(const ValueKey('settings-clear-session'));
        final clear = find.byKey(const ValueKey('settings-clear-all'));
        await reveal(t, logout);
        await reveal(t, clear);

        expect(find.text('退出登录（保留课表）'), findsOneWidget);
        expect(find.text('退出并清除全部数据'), findsOneWidget);
        expect(find.text('清除会话 Cookie'), findsNothing);
        expect(find.text('退出并清除缓存'), findsNothing);
        expect(find.byKey(const ValueKey('settings-login')), findsOneWidget);
        expect(find.text('刷新数据'), findsOneWidget);
        expect(find.text('重新登录'), findsOneWidget);

        final logoutRect = t.getRect(logout);
        final clearRect = t.getRect(clear);
        expect(clearRect.top - logoutRect.bottom, greaterThanOrEqualTo(11.5));
        expect(clearRect.width, closeTo(logoutRect.width, 0.5));
        expect(clearRect.center.dx, closeTo(logoutRect.center.dx, 0.5));

        final danger = dark ? const Color(0xFFFFB4AB) : const Color(0xFFA52E2A);
        final logoutText = t.widget<Text>(
          find.descendant(of: logout, matching: find.text('退出登录（保留课表）')),
        );
        final clearText = t.widget<Text>(
          find.descendant(of: clear, matching: find.text('退出并清除全部数据')),
        );
        expect(logoutText.style?.fontWeight, FontWeight.w500);
        expect(logoutText.style?.color, isNot(danger));
        expect(clearText.style?.fontWeight, FontWeight.w600);
        expect(clearText.style?.color, danger);

        final fillBox = t.widget<DecoratedBox>(
          find.descendant(of: clear, matching: find.byType(DecoratedBox)).first,
        );
        final clearShape = fillBox.decoration as ShapeDecoration;
        final fill = clearShape.color;
        expect(
          fill,
          dark ? const Color(0xFF1F1F1D) : WarmPaper.card,
        );
        expect(fill, isNot(const Color(0xFFFFFFFF)));
        final outline = clearShape.shape as RoundedSuperellipseBorder;
        expect(outline.side.width, 0.6);
        expect(outline.side.color, danger.withValues(alpha: 0.22));
        expect(
          t.widget<Icon>(
            find.descendant(of: clear, matching: find.byType(Icon)),
          ).icon,
          CupertinoIcons.trash,
        );
        expect(t.takeException(), isNull);

        // No callback fires merely by rendering or scrolling the hierarchy.
        expect(state.clearSessionCalls, 0);
      }
    },
  );

  testWidgets(
    'logout confirmation is reused in light and dark and keeps cached data on confirm',
    (t) async {
      for (final dark in [false, true]) {
        final state = await pumpSettings(t, dark: dark);
        final logout = find.byKey(const ValueKey('settings-clear-session'));
        await reveal(t, logout);
        await t.tap(logout);
        await t.pumpAndSettle();

        const cardKey = ValueKey('settings-logout-confirm-card');
        final card = find.byKey(cardKey);
        expect(card, findsOneWidget);
        expect(t.widget<WarmPaperFloatSurface>(card).radius, 28);
        expect(find.byType(AlertDialog), findsNothing);
        expect(
          find.descendant(of: card, matching: find.byType(WarmGlassDragHandle)),
          findsNothing,
        );
        expect(
          find.descendant(of: card, matching: find.byType(BackdropFilter)),
          findsOneWidget,
        );
        expect(find.text('退出登录？'), findsOneWidget);
        expect(
          find.text('已缓存的课表与考试安排仍会保留供离线查看，重新登录后可继续同步最新数据。'),
          findsOneWidget,
        );
        final cancel = find.byKey(
          const ValueKey('settings-logout-confirm-cancel'),
        );
        final confirm = find.byKey(
          const ValueKey('settings-logout-confirm-submit'),
        );
        expect(
          find.descendant(of: cancel, matching: find.text('取消')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: confirm, matching: find.text('确认退出')),
          findsOneWidget,
        );
        final cancelRect = t.getRect(cancel);
        final confirmRect = t.getRect(confirm);
        expect(cancelRect.right, lessThan(confirmRect.left));
        expect(confirmRect.left - cancelRect.right, closeTo(12, 0.1));
        expect(cancelRect.center.dy, closeTo(confirmRect.center.dy, 0.5));

        final cancelFill =
            (t
                        .widget<DecoratedBox>(
                          find
                              .descendant(
                                of: cancel,
                                matching: find.byType(DecoratedBox),
                              )
                              .first,
                        )
                        .decoration
                    as ShapeDecoration)
                .color;
        final confirmFill =
            (t
                        .widget<DecoratedBox>(
                          find
                              .descendant(
                                of: confirm,
                                matching: find.byType(DecoratedBox),
                              )
                              .first,
                        )
                        .decoration
                    as ShapeDecoration)
                .color;
        expect(
          cancelFill,
          dark ? const Color(0xFF2C2B28) : const Color(0xFFEFECE5),
        );
        expect(
          confirmFill,
          dark ? const Color(0xFFE8E2D6) : const Color(0xFF181816),
        );
        expect(confirmFill, isNot(const Color(0xFFFFFFFF)));
        final confirmText = t.widget<Text>(
          find.descendant(of: confirm, matching: find.text('确认退出')),
        );
        expect(confirmText.style?.color, isNot(const Color(0xFFFFB4AB)));

        await t.tap(cancel);
        await t.pumpAndSettle();
        expect(card, findsNothing);
        expect(state.clearSessionCalls, 0);

        await t.tap(logout);
        await t.pumpAndSettle();
        await t.tap(confirm);
        await t.pumpAndSettle();
        expect(state.clearSessionCalls, 1);
        expect(state.lastClearCache, isFalse);
        expect(find.byKey(cardKey), findsNothing);
        expect(t.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'destructive confirmation uses alert red, supports reduced glass, and clears with cache flag',
    (t) async {
      for (final (dark, palette, reducedGlass) in [
        (false, AppPalette.warmPaper, false),
        (true, AppPalette.warmPaper, false),
        (true, AppPalette.mono, true),
      ]) {
        final state = await pumpSettings(
          t,
          dark: dark,
          palette: palette,
          reducedGlass: reducedGlass,
        );
        final clear = find.byKey(const ValueKey('settings-clear-all'));
        await reveal(t, clear);
        await t.tap(clear);
        await t.pumpAndSettle();

        const cardKey = ValueKey('settings-clear-confirm-card');
        final card = find.byKey(cardKey);
        expect(card, findsOneWidget);
        expect(t.widget<WarmPaperFloatSurface>(card).radius, 28);
        expect(find.byType(AlertDialog), findsNothing);
        expect(
          find.descendant(of: card, matching: find.byType(WarmGlassDragHandle)),
          findsNothing,
        );
        expect(
          find.descendant(of: card, matching: find.byType(BackdropFilter)),
          reducedGlass ? findsNothing : findsOneWidget,
        );
        final decorations = t
            .widgetList<DecoratedBox>(
              find.descendant(of: card, matching: find.byType(DecoratedBox)),
            )
            .map((w) => w.decoration)
            .whereType<ShapeDecoration>();
        if (dark && !reducedGlass) {
          expect(
            decorations.any(
              (d) =>
                  d.gradient is LinearGradient &&
                  (d.gradient as LinearGradient).colors.first ==
                      WarmPaperFloatTokens.darkTop &&
                  (d.gradient as LinearGradient).colors.last ==
                      WarmPaperFloatTokens.darkBottom,
            ),
            isTrue,
          );
        } else {
          expect(
            decorations.any(
              (d) =>
                  d.gradient == null &&
                  d.color ==
                      (dark
                          ? WarmPaperFloatTokens.darkReduced
                          : (reducedGlass
                                ? WarmPaperFloatTokens.lightReduced
                                : WarmPaperFloatTokens.light)),
            ),
            isTrue,
          );
          expect(
            decorations.every((decoration) => decoration.gradient == null),
            isTrue,
          );
        }
        expect(
          decorations.any(
            (d) =>
                d.gradient == null &&
                d.color ==
                    (dark
                        ? WarmPaperFloatTokens.darkReduced
                        : WarmPaperFloatTokens.lightReduced),
          ),
          reducedGlass,
        );
        expect(find.text('退出并清除全部数据？'), findsOneWidget);
        expect(
          find.text(
            '将清空教务账号、本地课表与成绩缓存、个性化外观设置、用水码链接及已绑定的快递账号，操作无法撤销。',
          ),
          findsOneWidget,
        );
        final cancel = find.byKey(
          const ValueKey('settings-clear-confirm-cancel'),
        );
        final confirm = find.byKey(
          const ValueKey('settings-clear-confirm-submit'),
        );
        expect(cancel, findsOneWidget);
        expect(confirm, findsOneWidget);
        expect(t.getRect(cancel).right, lessThan(t.getRect(confirm).left));
        expect(
          find.descendant(of: cancel, matching: find.text('取消')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: confirm, matching: find.text('确认清除')),
          findsOneWidget,
        );

        final danger = dark ? const Color(0xFFFFB4AB) : const Color(0xFFA52E2A);
        final confirmFill =
            (t
                        .widget<DecoratedBox>(
                          find
                              .descendant(
                                of: confirm,
                                matching: find.byType(DecoratedBox),
                              )
                              .first,
                        )
                        .decoration
                    as ShapeDecoration)
                .color;
        expect(
          confirmFill,
          Color.alphaBlend(
            danger.withValues(alpha: dark ? 0.16 : 0.08),
            dark
                ? WarmPaperFloatTokens.darkReduced
                : WarmPaperFloatTokens.lightReduced,
          ),
        );
        expect(confirmFill, isNot(const Color(0xFFFFFFFF)));
        final confirmText = t.widget<Text>(
          find.descendant(of: confirm, matching: find.text('确认清除')),
        );
        expect(confirmText.style?.color, danger);
        final cancelText = t.widget<Text>(
          find.descendant(of: cancel, matching: find.text('取消')),
        );
        expect(cancelText.style?.color, isNot(danger));

        await t.tap(cancel);
        await t.pumpAndSettle();
        expect(card, findsNothing);
        expect(state.clearSessionCalls, 0);

        await t.tap(clear);
        await t.pumpAndSettle();
        await t.tap(confirm);
        await t.pumpAndSettle();
        expect(state.clearSessionCalls, 1);
        expect(state.lastClearCache, isTrue);
        expect(find.byKey(cardKey), findsNothing);
        expect(t.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'compact reminder and timetable rows stay single-line without explanatory subtitles',
    (t) async {
      final state = await pumpSettings(t);
      state.examMeta = CacheMeta(
        termKey: '2026-2027-1',
        termLabel: '2026-2027 学年 · 第1学期',
        allTerms: false,
        notice: null,
        fetchedAt: DateTime(2026, 12, 28),
      );
      state.notifyListeners();
      await t.pumpAndSettle();

      expect(find.text('2026-2027 第1学期'), findsOneWidget);
      expect(find.text('考前提醒'), findsOneWidget);
      expect(find.text('桌面小组件'), findsOneWidget);
      expect(find.text('作息时间'), findsOneWidget);
      expect(find.byKey(const ValueKey('pin-schedule-widget')), findsOneWidget);
      expect(find.text('提前 1 天'), findsOneWidget);
      expect(find.text('提前 3 天'), findsOneWidget);
      expect(find.text('提前 7 天'), findsOneWidget);
      for (final label in ['桌面小组件', '作息时间']) {
        expect(t.getSize(find.text(label)).height, lessThan(28));
      }
      for (final retired in [
        '仅使用最近同步的考试安排',
        '桌面直接查看今日课程',
        '自定义每节课上下课时间',
        '关闭实时毛玻璃与折射，提升流畅度与续航',
      ]) {
        expect(find.text(retired), findsNothing);
      }
      expect(find.byKey(const ValueKey('reduce-glass-switch')), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
