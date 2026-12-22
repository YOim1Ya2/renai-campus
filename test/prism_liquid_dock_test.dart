import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/ui/prism_liquid_dock.dart';

void main() {
  testWidgets('Prism dock selects on tap and commits a drag only on release', (
    tester,
  ) async {
    final changes = <int>[];
    var index = 0;
    const icon = IconData(0x2600);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(padding: EdgeInsets.only(bottom: 24)),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 360,
              child: StatefulBuilder(
                builder: (context, setState) => PrismLiquidDock(
                  index: index,
                  items: const [
                    (icon: icon, label: '今日'),
                    (icon: icon, label: '课表'),
                    (icon: icon, label: '校园'),
                    (icon: icon, label: '设置'),
                  ],
                  onChanged: (value) {
                    changes.add(value);
                    setState(() => index = value);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(PrismLiquidDock)).height, 64 + 12 + 24);
    for (final label in ['课表', '校园', '设置', '今日']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(changes, [1, 2, 3, 0]);

    final start = tester.getCenter(find.text('今日'));
    final end = tester.getCenter(find.text('校园'));
    final drag = await tester.startGesture(start);
    await tester.pumpAndSettle();
    await drag.moveTo(end + const Offset(22, 0));
    await tester.pumpAndSettle();
    expect(changes.last, 0);
    await drag.up();
    await tester.pumpAndSettle();
    expect(changes, [1, 2, 3, 0, 2]);

    final cancelled = await tester.startGesture(end);
    await cancelled.moveTo(start);
    await tester.pumpAndSettle();
    await cancelled.cancel();
    await tester.pumpAndSettle();
    expect(changes, [1, 2, 3, 0, 2]);
  });
}
