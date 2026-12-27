import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/ui/paper_haptics.dart';
import 'package:renai_campus/core/ui/warm_glass_sheet.dart';
import 'package:renai_campus/features/settings/settings_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Object?> feedback;

  setUp(() {
    feedback = <Object?>[];
    PaperHaptics.setStrength(HapticStrength.medium);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            feedback.add(call.arguments);
          }
          return null;
        });
  });

  tearDown(() {
    PaperHaptics.setStrength(HapticStrength.medium);
  });

  test('defaults to medium and maps all 4 strengths accurately', () {
    expect(PaperHaptics.strength.value, HapticStrength.medium);

    PaperHaptics.setStrength(HapticStrength.off);
    PaperHaptics.tick();
    PaperHaptics.tap();
    PaperHaptics.confirm();
    PaperHaptics.preview(HapticStrength.off);
    expect(feedback, isEmpty);

    PaperHaptics.setStrength(HapticStrength.soft);
    PaperHaptics.tick();
    PaperHaptics.tap();
    PaperHaptics.confirm();
    expect(feedback, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.selectionClick',
    ]);

    feedback.clear();
    PaperHaptics.setStrength(HapticStrength.medium);
    PaperHaptics.tick();
    PaperHaptics.tap();
    PaperHaptics.confirm();
    expect(feedback, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.lightImpact',
    ]);

    feedback.clear();
    PaperHaptics.setStrength(HapticStrength.strong);
    PaperHaptics.tick();
    PaperHaptics.tap();
    PaperHaptics.confirm();
    expect(feedback, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.lightImpact',
      'HapticFeedbackType.mediumImpact',
    ]);
  });

  test('preview triggers target tap feedback regardless of current strength', () {
    PaperHaptics.setStrength(HapticStrength.off);
    PaperHaptics.preview(HapticStrength.off);
    PaperHaptics.preview(HapticStrength.soft);
    PaperHaptics.preview(HapticStrength.medium);
    PaperHaptics.preview(HapticStrength.strong);
    expect(feedback, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.lightImpact',
    ]);
  });

  test('AppState persists haptic strength and syncs PaperHaptics on load', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = AppState(prefs);
    await state.load();
    expect(state.hapticStrength, HapticStrength.medium);
    expect(PaperHaptics.strength.value, HapticStrength.medium);

    await state.setHapticStrength(HapticStrength.strong);
    expect(PaperHaptics.strength.value, HapticStrength.strong);
    expect(prefs.getString(AppState.hapticStrengthKey), 'strong');

    PaperHaptics.setStrength(HapticStrength.off);
    final reopened = AppState(prefs);
    await reopened.load();
    expect(reopened.hapticStrength, HapticStrength.strong);
    expect(PaperHaptics.strength.value, HapticStrength.strong);
  });

  testWidgets('SettingsScreen segmented control previews, saves and supports dark groove', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = AppState(prefs);
    addTearDown(state.dispose);

    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 900);
    addTearDown(t.view.reset);

    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SettingsScreen(state: state)),
      ),
    );
    await t.pumpAndSettle();

    final section = find.text('触感反馈');
    await t.scrollUntilVisible(
      section,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    for (final label in ['关闭', '轻柔', '适中', '强劲']) {
      expect(find.text(label), findsOneWidget);
    }

    await t.tap(find.byKey(const ValueKey('haptic-strong')));
    await t.pumpAndSettle();
    expect(state.hapticStrength, HapticStrength.strong);
    expect(prefs.getString(AppState.hapticStrengthKey), 'strong');
    expect(feedback, ['HapticFeedbackType.lightImpact']);

    feedback.clear();
    await t.tap(find.byKey(const ValueKey('haptic-off')));
    await t.pumpAndSettle();
    expect(state.hapticStrength, HapticStrength.off);
    expect(prefs.getString(AppState.hapticStrengthKey), 'off');
    expect(feedback, isEmpty);

    await t.tap(find.byKey(const ValueKey('haptic-soft')));
    await t.pumpAndSettle();
    expect(state.hapticStrength, HapticStrength.soft);
    expect(feedback, ['HapticFeedbackType.selectionClick']);

    // Verify dark mode uses deep charcoal #141413 groove.
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(AppPalette.warmPaper.name),
        home: Scaffold(body: SettingsScreen(state: state)),
      ),
    );
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('haptic-medium')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    final container = t.widget<Container>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('haptic-medium')),
            matching: find.byType(Container),
          )
          .first,
    );
    final deco = container.decoration! as BoxDecoration;
    expect(deco.color, const Color(0xFF141413));
  });

  testWidgets('WarmGlassBackdrop skips blur when collapsed or reduced motion', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: WarmGlassBackdrop(progress: 0.0),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);

    await t.pumpWidget(
      const MaterialApp(
        home: WarmGlassBackdrop(progress: 0.01),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);

    await t.pumpWidget(
      const MaterialApp(
        home: WarmGlassBackdrop(progress: 0.5),
      ),
    );
    expect(find.byType(BackdropFilter), findsOneWidget);

    await t.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: WarmGlassBackdrop(progress: 1.0),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);

    await t.pumpWidget(
      const MaterialApp(
        home: WarmGlassBackdrop(progress: 1.0, skipBlur: true),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    final scrim = t.widget<ColoredBox>(find.byType(ColoredBox).last);
    expect(scrim.color, const Color(0x521C1917));
  });
}
