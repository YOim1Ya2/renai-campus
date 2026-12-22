import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/ui/ascii_dither_header.dart';
import 'package:renai_campus/features/auth/tjrac_login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('keyboard collapses the artwork without replacing the portal', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(await SharedPreferences.getInstance());
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(RenaiApp(state: state));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    var syncs = 0;
    const portalKey = ValueKey('official-portal');
    navigator.push(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        pageBuilder: (context, _, _) => PortalLoginView(
          portal: const SizedBox.expand(key: portalKey),
          capturing: false,
          onSync: () => syncs++,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final portal = find.byKey(portalKey);
    final original = tester.element(portal);
    expect(find.byType(AsciiDitherHeader), findsOneWidget);
    expect(find.text('天津仁爱学院'), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
    expect(tester.getSize(portal).height, greaterThanOrEqualTo(224));

    tester.view.viewInsets = FakeViewPadding(bottom: 340);
    await tester.pumpAndSettle();
    expect(find.byType(AsciiDitherHeader), findsNothing);
    expect(tester.element(portal), same(original));
    expect(tester.getBottomLeft(portal).dy, lessThanOrEqualTo(844 - 340));
    await tester.tap(find.byKey(const ValueKey('manual_login_sync')));
    await tester.pumpAndSettle();
    expect(syncs, 1);

    tester.view.resetViewInsets();
    tester.view.physicalSize = const Size(320, 560);
    await tester.pump();
    expect(tester.element(portal), same(original));
    expect(find.byType(AsciiDitherHeader), findsOneWidget);
    tester.view.physicalSize = const Size(640, 320);
    await tester.pumpAndSettle();
    expect(tester.element(portal), same(original));
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion keeps the landscape static', (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: AsciiDitherHeader(),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
}
