import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/ui/ascii_dither_header.dart';
import 'package:renai_campus/core/ui/dot_matrix_loader.dart';
import 'package:renai_campus/features/auth/tjrac_login_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';

void main() {
  const portal = ValueKey('portal');
  Future<void> launch(
    WidgetTester tester, {
    bool supported = true,
    bool showWelcome = false,
    bool loading = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    var original = !supported;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: StatefulBuilder(
          builder: (context, setState) => LoginView(
            showWelcome: showWelcome,
            original: original,
            loading: loading,
            canSwitch: supported,
            onSwitch: () => setState(() => original = !original),
            onSync: () {},
            portal: const Focus(
              autofocus: true,
              child: ColoredBox(key: portal, color: Color(0xFFF2F0EA)),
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
    for (final inset in [80.0, 180.0, 340.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pump();
      expect(tester.getSize(form).height, initialHeight);
    }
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

    // Tapping the collapsed top header strip unfocuses the portal cleanly.
    await tester.tap(find.byKey(const ValueKey('login-dismiss-keyboard')));
    await tester.pump();
    expect(focus.hasPrimaryFocus, isFalse);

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

  testWidgets(
    'original mode locks portal height across keyboard animation frames',
    (tester) async {
    await launch(tester, supported: false);
    final form = find.byKey(portal);
    final initialHeight = tester.getSize(form).height;
    for (final inset in [60.0, 160.0, 280.0, 340.0, 180.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pump();
      expect(
        tester.getSize(form).height,
        initialHeight,
        reason: 'WebView height must never resize at inset=$inset',
      );
    }
    },
  );

  testWidgets(
    'loading overlay uses DotMatrixLoader instead of Material spinner',
    (tester) async {
    await launch(tester, loading: true);
    expect(find.byType(DotMatrixLoader), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'welcome screen shares mountain instance and transitions to login',
    (tester) async {
    await launch(tester, showWelcome: true);
    expect(find.text('仁爱校园'), findsOneWidget);
    expect(find.text('课表 · 成绩 · 校园生活，一处轻览'), findsOneWidget);
    expect(find.text('使用教务账号登录'), findsOneWidget);
    expect(find.text('直连官方教务页面，不存储明文密码'), findsOneWidget);
    expect(find.textContaining('跳过'), findsNothing);
    expect(find.textContaining('先逛逛'), findsNothing);

    final mountainFinder = find.byType(AsciiDitherHeader);
    expect(mountainFinder, findsOneWidget);
    final mountainElement = tester.element(mountainFinder);

    // Portal must keep a real laid-out size (never hidden by Opacity(0) or Offstage)
    // while focus and pointer input remain blocked during the welcome screen.
    final formFinder = find.byKey(portal);
    expect(tester.getSize(formFinder).width, greaterThan(300));
    expect(tester.getSize(formFinder).height, greaterThan(260));
    expect(
      find.ancestor(
        of: formFinder,
          matching: find.byWidgetPredicate(
            (w) => w is Opacity && w.opacity == 0.0,
          ),
      ),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: formFinder,
        matching: find.byWidgetPredicate((w) => w is Offstage && w.offstage),
      ),
      findsNothing,
    );
    final formElement = tester.element(formFinder);
    expect(Focus.of(formElement).hasPrimaryFocus, isFalse);

    await tester.tap(find.byKey(const ValueKey('welcome-login-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    // Exact same AsciiDitherHeader element continues uninterrupted.
    expect(mountainFinder, findsOneWidget);
    expect(tester.element(mountainFinder), same(mountainElement));
    expect(find.text('使用教务系统账号登录'), findsOneWidget);
    expect(find.byKey(const ValueKey('manual_login_sync')), findsOneWidget);
    expect(find.byKey(portal).hitTestable(), findsOneWidget);
    },
  );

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
