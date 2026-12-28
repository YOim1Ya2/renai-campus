import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/ui/taut_bouncing_scroll_physics.dart';
import 'package:renai_campus/core/ui/theme_shockwave_overlay.dart';
import 'package:renai_campus/features/campus/campus_screen.dart';
import 'package:renai_campus/features/schedule/today_screen.dart';
import 'package:renai_campus/features/settings/settings_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedInState extends AppState {
  _SignedInState(super.prefs);

  @override
  bool get hasSession => true;
}

double _contrastRatio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('all 7 Route-B palettes meet lightness, charcoal dark and AA contrast targets', () {
    for (final palette in AppPalette.values) {
      final light = AppTheme.light(palette.name);
      final dark = AppTheme.dark(palette.name);

      // Light paper stays airy (>=85% luminance -> unstained liquid glass).
      expect(
        light.colorScheme.surface.computeLuminance(),
        greaterThan(0.85),
        reason: '${palette.name} light surface too dark',
      );
      // Dark paper stays ultra-deep charcoal, distinct from elevated card.
      expect(
        dark.colorScheme.surface.computeLuminance(),
        lessThan(0.02),
        reason: '${palette.name} dark surface too bright',
      );
      expect(
        dark.colorScheme.surfaceContainerLowest,
        isNot(equals(dark.colorScheme.surface)),
        reason: '${palette.name} dark card must separate from paper',
      );
      final darkCardShape = dark.cardTheme.shape! as RoundedSuperellipseBorder;
      expect(darkCardShape.side.color, const Color(0x1AFFFFFF));
      expect(darkCardShape.side.width, closeTo(0.8, 0.01));
      final lightCardShape =
          light.cardTheme.shape! as RoundedSuperellipseBorder;
      expect(lightCardShape.side.width, closeTo(0.5, 0.01));
      expect(
        lightCardShape.side.color,
        palette == AppPalette.warmPaper
            ? WarmPaper.hairline
            : light.colorScheme.outlineVariant.withValues(alpha: 0.60),
      );

      for (final (label, theme) in [('light', light), ('dark', dark)]) {
        final cs = theme.colorScheme;
        expect(
          _contrastRatio(cs.onSurface, cs.surface),
          greaterThanOrEqualTo(4.5),
          reason: '${palette.name} $label onSurface/surface contrast',
        );
        expect(
          _contrastRatio(cs.onSurfaceVariant, cs.surface),
          greaterThanOrEqualTo(5.0),
          reason: '${palette.name} $label onSurfaceVariant/surface contrast',
        );
        expect(
          _contrastRatio(cs.onSurfaceVariant, cs.surfaceContainerLowest),
          greaterThanOrEqualTo(5.0),
          reason: '${palette.name} $label onSurfaceVariant/card contrast',
        );
      }
    }
  });

  test('AppThemeMode defaults to system, persists, and migrates legacy darkMode key', () async {
    // Fresh install -> system
    SharedPreferences.setMockInitialValues({});
    var prefs = await SharedPreferences.getInstance();
    var state = AppState(prefs);
    addTearDown(state.dispose);
    await state.load();
    expect(state.themeMode, AppThemeMode.system);
    expect(state.darkModeEnabled, isFalse);

    await state.setThemeMode(AppThemeMode.dark);
    expect(state.themeMode, AppThemeMode.dark);
    expect(state.darkModeEnabled, isTrue);
    expect(prefs.getString(AppState.themeModeKey), 'dark');

    final reloaded = AppState(prefs);
    addTearDown(reloaded.dispose);
    await reloaded.load();
    expect(reloaded.themeMode, AppThemeMode.dark);

    // Legacy darkMode=true -> dark
    SharedPreferences.setMockInitialValues({AppState.darkModeKey: true});
    prefs = await SharedPreferences.getInstance();
    final migratedDark = AppState(prefs);
    addTearDown(migratedDark.dispose);
    await migratedDark.load();
    expect(migratedDark.themeMode, AppThemeMode.dark);

    // Legacy darkMode=false -> light
    SharedPreferences.setMockInitialValues({AppState.darkModeKey: false});
    prefs = await SharedPreferences.getInstance();
    final migratedLight = AppState(prefs);
    addTearDown(migratedLight.dispose);
    await migratedLight.load();
    expect(migratedLight.themeMode, AppThemeMode.light);
  });

  testWidgets(
    'RenaiApp wires 3-mode theme, precise shockwave trigger, and single haptic',
    (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = _SignedInState(prefs);
    addTearDown(state.dispose);
    final feedback = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          feedback.add(call.arguments);
        }
        return null;
      },
    );

    await tester.pumpWidget(RenaiApp(state: state));
    await tester.pumpAndSettle();

    var app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.system);
    expect(app.themeAnimationDuration, Duration.zero);

    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    feedback.clear();

    final darkSegment = find.byKey(const ValueKey('theme-mode-dark'));
    final lightSegment = find.byKey(const ValueKey('theme-mode-light'));
    final systemSegment = find.byKey(const ValueKey('theme-mode-system'));
    await tester.scrollUntilVisible(
      darkSegment,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    // System (effective light) -> Light: effective brightness unchanged -> NO shockwave, 1 haptic.
    await tester.tap(lightSegment);
    await tester.pump();
      expect(
        find.byKey(const ValueKey('theme-shockwave-overlay')),
        findsNothing,
      );
    await tester.pumpAndSettle();
    app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(state.themeMode, AppThemeMode.light);
    expect(app.themeMode, ThemeMode.light);
    expect(prefs.getString(AppState.themeModeKey), 'light');
    expect(feedback, hasLength(1));

    // Light -> Dark: effective brightness changes -> triggers shockwave + 1 haptic.
    await tester.tap(darkSegment);
    await tester.pump();
    await tester.pumpAndSettle();
    app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(state.themeMode, AppThemeMode.dark);
    expect(app.themeMode, ThemeMode.dark);
    expect(prefs.getString(AppState.themeModeKey), 'dark');
    expect(feedback, hasLength(2));

    // Dark -> System (effective light): effective brightness changes -> 1 haptic.
    await tester.tap(systemSegment);
    await tester.pumpAndSettle();
    app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(state.themeMode, AppThemeMode.system);
    expect(app.themeMode, ThemeMode.system);
    expect(feedback, hasLength(3));

    // Switch back to dark and change palette chip cleanly.
    await tester.tap(darkSegment);
    await tester.pumpAndSettle();
    final skyChip = find.byKey(const ValueKey('palette-sky'));
    await tester.ensureVisible(skyChip);
    await tester.pumpAndSettle();
    await tester.tap(skyChip);
    await tester.pumpAndSettle();
    expect(state.palette, AppPalette.sky);
    expect(feedback, hasLength(5));
    expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'ThemeShockwaveHost handles reduced motion, rapid triggers, and disposal',
    (tester) async {
    var dark = false;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ThemeShockwaveHost(
            child: StatefulBuilder(
              builder: (context, setState) => GestureDetector(
                key: const ValueKey('trigger'),
                onTap: () => ThemeShockwaveHost.maybeOf(context)?.trigger(
                  const Offset(40, 40),
                  () => setState(() => dark = !dark),
                  toDark: !dark,
                ),
                child: ColoredBox(
                  color: dark ? Colors.black : Colors.white,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // Reduced motion switches instantaneously without mounting overlay.
    await tester.tap(find.byKey(const ValueKey('trigger')));
    await tester.pump();
    expect(dark, isTrue);
      expect(
        find.byKey(const ValueKey('theme-shockwave-overlay')),
        findsNothing,
      );

    // Normal mode handles rapid consecutive triggers and safe disposal.
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: false),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ThemeShockwaveHost(
            child: StatefulBuilder(
              builder: (context, setState) => GestureDetector(
                key: const ValueKey('trigger-live'),
                onTap: () => ThemeShockwaveHost.maybeOf(context)?.trigger(
                  const Offset(40, 40),
                  () => setState(() => dark = !dark),
                  toDark: !dark,
                ),
                child: ColoredBox(
                  color: dark ? Colors.black : Colors.white,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('trigger-live')));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byKey(const ValueKey('trigger-live')));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'main tab pages use TautBouncingScrollPhysics with AlwaysScrollableScrollPhysics',
    (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final state = _SignedInState(await SharedPreferences.getInstance());
    addTearDown(state.dispose);

    Future<void> expectTautBouncing(
      Widget page, {
      bool checkOverscrollCap = false,
      bool allowsTopPullToRefresh = false,
    }) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: page)));
      final scrollableFinder = find
          .descendant(
            of: find.byWidget(page),
            matching: find.byType(Scrollable),
          )
          .first;
      final scroll = tester.widget<Scrollable>(scrollableFinder);
      expect(scroll.physics, isA<BouncingScrollPhysics>());
      expect(scroll.physics, isA<TautBouncingScrollPhysics>());
      expect(scroll.physics!.parent, isA<AlwaysScrollableScrollPhysics>());

      if (checkOverscrollCap) {
        final gesture = await tester.startGesture(
          tester.getCenter(scrollableFinder),
        );
        await gesture.moveBy(const Offset(0, 30));
        await tester.pump();
        var maxOverscrollSeen = 0.0;
        for (var i = 0; i < 10; i++) {
          await gesture.moveBy(const Offset(0, 30));
          await tester.pump();
          final position = tester
              .state<ScrollableState>(scrollableFinder)
              .position;
          final overscroll = position.minScrollExtent - position.pixels;
          if (overscroll > maxOverscrollSeen) maxOverscrollSeen = overscroll;
          expect(
            overscroll,
            lessThanOrEqualTo(allowsTopPullToRefresh ? 134.0 : 22.0),
          );
        }
        expect(
          maxOverscrollSeen,
          greaterThan(allowsTopPullToRefresh ? 64.0 : 0.0),
        );
        await gesture.up();
        await tester.pumpAndSettle();

        // Bottom edge must always stay strictly locked <= 20px even on
        // pull-to-refresh pages.
        final bottomGesture = await tester.startGesture(
          tester.getCenter(scrollableFinder),
        );
        for (var i = 0; i < 12; i++) {
          await bottomGesture.moveBy(const Offset(0, -40));
          await tester.pump();
          final position = tester
              .state<ScrollableState>(scrollableFinder)
              .position;
          final bottomOverscroll = position.pixels - position.maxScrollExtent;
          expect(bottomOverscroll, lessThanOrEqualTo(22.0));
        }
        await bottomGesture.up();
        await tester.pumpAndSettle();
      }
    }

    await expectTautBouncing(
      TodayScreen(state: state, active: true, onOpen: (_) {}),
      checkOverscrollCap: true,
      allowsTopPullToRefresh: true,
    );
    // Pull-to-refresh is an active gesture. With no usable portal cookies the
    // active-expiry confirmation must be shown and dismissed before the next tab.
    expect(
      find.byKey(const ValueKey('portal-expired-confirm-card')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('portal-expired-later')));
    await tester.pumpAndSettle();
    expect(state.sessionExpired, isFalse);
    await expectTautBouncing(
      CampusScreen(state: state),
      checkOverscrollCap: true,
    );
    await expectTautBouncing(SettingsScreen(state: state));
    },
  );
}
