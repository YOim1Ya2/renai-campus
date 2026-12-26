import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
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

      // Light paper stays airy (>90% luminance -> unstained liquid glass).
      expect(
        light.colorScheme.surface.computeLuminance(),
        greaterThan(0.88),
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
      final darkCardShape =
          dark.cardTheme.shape! as RoundedSuperellipseBorder;
      expect(darkCardShape.side.color, const Color(0x1AFFFFFF));
      expect(darkCardShape.side.width, closeTo(0.8, 0.01));

      for (final (label, theme) in [('light', light), ('dark', dark)]) {
        final cs = theme.colorScheme;
        expect(
          _contrastRatio(cs.onSurface, cs.surface),
          greaterThanOrEqualTo(4.5),
          reason: '${palette.name} $label onSurface/surface contrast',
        );
        expect(
          _contrastRatio(cs.onSurfaceVariant, cs.surface),
          greaterThanOrEqualTo(4.5),
          reason: '${palette.name} $label onSurfaceVariant/surface contrast',
        );
        expect(
          _contrastRatio(cs.onSurfaceVariant, cs.surfaceContainerLowest),
          greaterThanOrEqualTo(4.5),
          reason: '${palette.name} $label onSurfaceVariant/card contrast',
        );
      }
    }
  });

  test('darkModeEnabled defaults false and persists in SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = AppState(prefs);
    addTearDown(state.dispose);
    await state.load();
    expect(state.darkModeEnabled, isFalse);

    await state.setDarkMode(true);
    expect(state.darkModeEnabled, isTrue);
    expect(prefs.getBool(AppState.darkModeKey), isTrue);

    final reloaded = AppState(prefs);
    addTearDown(reloaded.dispose);
    await reloaded.load();
    expect(reloaded.darkModeEnabled, isTrue);
  });

  testWidgets('RenaiApp wires themeMode, Duration.zero theme animation, and Settings toggle', (
    tester,
  ) async {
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
    expect(app.themeMode, ThemeMode.light);
    expect(app.themeAnimationDuration, Duration.zero);

    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    feedback.clear();

    final darkSwitch = find.byKey(const ValueKey('dark-mode-switch'));
    await tester.scrollUntilVisible(
      darkSwitch,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(darkSwitch);
    await tester.pump();
    await tester.pumpAndSettle();

    app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(state.darkModeEnabled, isTrue);
    expect(app.themeMode, ThemeMode.dark);
    expect(prefs.getBool(AppState.darkModeKey), isTrue);
    expect(feedback, hasLength(1));

    // Switch palette chip cleanly while in dark mode.
    final skyChip = find.byKey(const ValueKey('palette-sky'));
    await tester.ensureVisible(skyChip);
    await tester.pumpAndSettle();
    await tester.tap(skyChip);
    await tester.pumpAndSettle();
    expect(state.palette, AppPalette.sky);
    expect(feedback, hasLength(2));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('ThemeShockwaveHost handles reduced motion, rapid triggers, and disposal', (
    tester,
  ) async {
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
    expect(find.byKey(const ValueKey('theme-shockwave-overlay')), findsNothing);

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
  });

  testWidgets('main tab pages use BouncingScrollPhysics with AlwaysScrollableScrollPhysics', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = _SignedInState(await SharedPreferences.getInstance());
    addTearDown(state.dispose);

    void expectBouncing(Widget page) {
      final scroll = tester.widget<Scrollable>(
        find.descendant(
          of: find.byWidget(page),
          matching: find.byType(Scrollable),
        ).first,
      );
      expect(scroll.physics, isA<BouncingScrollPhysics>());
      expect(scroll.physics!.parent, isA<AlwaysScrollableScrollPhysics>());
    }

    final today = TodayScreen(state: state, active: true, onOpen: (_) {});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: today)));
    expectBouncing(today);

    final campus = CampusScreen(state: state);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: campus)));
    expectBouncing(campus);

    final settings = SettingsScreen(state: state);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: settings)));
    expectBouncing(settings);
  });
}
