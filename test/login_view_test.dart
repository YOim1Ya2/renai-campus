import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/ui/ascii_dither_header.dart';
import 'package:renai_campus/features/auth/tjrac_login_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';

void main() {
  const portal = ValueKey('portal');
  Future<void> launch(WidgetTester tester, {bool supported = true}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    var original = !supported;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: StatefulBuilder(
          builder: (context, setState) => LoginView(
            original: original,
            loading: false,
            canSwitch: supported,
            onSwitch: () => setState(() => original = !original),
            onSync: () {},
            portal: const Focus(
              autofocus: true,
              child: ColoredBox(key: portal, color: Color(0xFFF6F5F0)),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('keyboard collapses the header while the form keeps focus', (
    tester,
  ) async {
    await launch(tester);
    final form = find.byKey(portal);
    final element = tester.element(form);
    final focus = Focus.of(element);
    final top = tester.getTopLeft(form).dy;
    final initialHeight = tester.getSize(form).height;
    expect(focus.hasPrimaryFocus, isTrue);
    expect(find.byType(AsciiDitherHeader), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
    tester.view.viewInsets = FakeViewPadding(bottom: 340);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    final halfway = tester.getTopLeft(form).dy;
    expect(tester.getSize(form).height, initialHeight);
    await tester.pump(const Duration(milliseconds: 130));
    expect(halfway, lessThan(top));
    expect(tester.getTopLeft(form).dy, lessThan(halfway));
    expect(tester.getSize(form).height, initialHeight);
    expect(tester.getBottomLeft(form).dy, lessThanOrEqualTo(504));
    expect(tester.element(form), same(element));
    expect(focus.hasPrimaryFocus, isTrue);
    tester.view.resetViewInsets();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    expect(tester.getTopLeft(form).dy, top);
    expect(tester.element(form), same(element));
    for (final size in [const Size(320, 560), const Size(640, 320)]) {
      tester.view.physicalSize = size;
      tester.view.viewInsets = FakeViewPadding(bottom: 172);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      expect(tester.getSize(form).height, greaterThan(0));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('both modes retain a single interactive portal', (tester) async {
    await launch(tester);
    final form = find.byKey(portal);
    final element = tester.element(form);
    for (final label in ['切换网页登录', '返回精简登录']) {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(form.hitTestable(), findsOneWidget);
      expect(tester.element(form), same(element));
    }
    expect(find.text('切换网页登录'), findsOneWidget);
  });

  testWidgets('an unrecognised page remains accessible', (tester) async {
    await launch(tester, supported: false);
    expect(find.textContaining('已切换到原网页'), findsOneWidget);
    expect(find.text('切换网页登录'), findsNothing);
    expect(find.byKey(portal).hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('manual_login_sync')), findsOneWidget);
  });
}
