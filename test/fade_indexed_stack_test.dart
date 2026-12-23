import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/ui/fade_indexed_stack.dart';

class _Counter extends StatefulWidget {
  const _Counter(this.tab);
  final int tab;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int count = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => setState(() => count++),
    child: Center(child: Text('${widget.tab}:$count')),
  );
}

void main() {
  Future<void> render(
    WidgetTester tester,
    int index, {
    bool disabled = false,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: disabled),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: FadeIndexedStack(
          index: index,
          children: const [_Counter(0), _Counter(1), _Counter(2), _Counter(3)],
        ),
      ),
    ),
  );

  double opacity(WidgetTester t) =>
      t.widget<FadeTransition>(find.byType(FadeTransition)).opacity.value;
  Offset offset(WidgetTester t) =>
      t.widget<SlideTransition>(find.byType(SlideTransition)).position.value;

  testWidgets('only the selected tab is painted, interactive and ticking', (
    t,
  ) async {
    await render(t, 0);
    expect(opacity(t), 1);
    expect(offset(t), Offset.zero);
    expect(find.byType(_Counter), findsOneWidget);
    final tabs = find.byType(_Counter, skipOffstage: false);
    expect(tabs, findsNWidgets(4));
    for (final (index, element) in tabs.evaluate().indexed) {
      expect(
        element.findAncestorWidgetOfExactType<IgnorePointer>()!.ignoring,
        index != 0,
      );
      expect(TickerMode.valuesOf(element).enabled, index == 0);
    }
    await t.tap(find.text('0:0'));
    await t.pump();
    expect(find.text('0:1'), findsOneWidget);
  });

  testWidgets('a 220 ms entrance keeps the previous tab state alive', (
    t,
  ) async {
    await render(t, 0);
    final state = t.state(find.byType(_Counter));
    await t.tap(find.text('0:0'));
    await t.pump();
    await render(t, 1);
    expect(opacity(t), 0);
    expect(offset(t), const Offset(0, 0.015));
    await t.pump(const Duration(milliseconds: 110));
    final half = Curves.easeOutCubic.transform(0.5);
    expect(opacity(t), closeTo(half, 0.001));
    expect(offset(t).dy, closeTo(0.015 * (1 - half), 0.0001));
    await t.pumpAndSettle();
    expect(opacity(t), 1);
    expect(offset(t), Offset.zero);
    expect(find.text('1:0').hitTestable(), findsOneWidget);
    await render(t, 0);
    await t.pumpAndSettle();
    expect(t.state(find.byType(_Counter)), same(state));
    expect(find.text('0:1'), findsOneWidget);
  });

  testWidgets(
    'rapid selection restarts one transition and settles on the last tab',
    (t) async {
      await render(t, 0);
      for (final index in [1, 2, 0, 3]) {
        await render(t, index);
        expect(opacity(t), 0);
        await t.pump(const Duration(milliseconds: 32));
        expect(opacity(t), inExclusiveRange(0, 1));
      }
      await t.pumpAndSettle();
      expect(find.text('3:0').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion finishes an ongoing switch and skips later ones',
    (t) async {
      await render(t, 0);
      await render(t, 2);
      await t.pump(const Duration(milliseconds: 40));
      await render(t, 2, disabled: true);
      expect(opacity(t), 1);
      await render(t, 3, disabled: true);
      expect(opacity(t), 1);
      expect(offset(t), Offset.zero);
      expect(find.text('3:0').hitTestable(), findsOneWidget);
      expect(t.binding.transientCallbackCount, 0);
    },
  );
  testWidgets('custom duration and curve are honored', (t) async {
    Widget stack(int index) => MediaQuery(
      data: const MediaQueryData(),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: FadeIndexedStack(
          index: index,
          duration: const Duration(milliseconds: 400),
          curve: Curves.linear,
          children: const [_Counter(0), _Counter(1)],
        ),
      ),
    );
    await t.pumpWidget(stack(0));
    await t.pumpWidget(stack(1));
    await t.pump(const Duration(milliseconds: 100));
    expect(opacity(t), closeTo(0.25, 0.001));
    await t.pumpAndSettle();
    expect(opacity(t), 1);
  });
}
