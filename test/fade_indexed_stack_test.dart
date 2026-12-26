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

  Finder tab(int index) => find.byWidgetPredicate(
    (widget) => widget is _Counter && widget.tab == index,
  );
  double opacity(WidgetTester t, int index) => t
      .widget<FadeTransition>(
        find.ancestor(of: tab(index), matching: find.byType(FadeTransition)),
      )
      .opacity
      .value;
  double scale(WidgetTester t, int index) => t
      .widget<ScaleTransition>(
        find.ancestor(of: tab(index), matching: find.byType(ScaleTransition)),
      )
      .scale
      .value;
  testWidgets('only the selected tab is painted, interactive and ticking', (
    t,
  ) async {
    await render(t, 0);
    expect(opacity(t, 0), 1);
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

  testWidgets('160 ms crossfade retains pages with subtle 0.992 settle', (
    t,
  ) async {
    await render(t, 0);
    final state = t.state(tab(0));
    await t.tap(find.text('0:0'));
    await t.pump();
    await render(t, 1);
    expect(opacity(t, 0), 1);
    expect(opacity(t, 1), 0);
    expect(scale(t, 0), 1.0);
    expect(scale(t, 1), closeTo(0.992, .001));
    expect(TickerMode.valuesOf(t.element(tab(0))).enabled, isFalse);
    expect(find.byType(SlideTransition), findsNothing);
    await t.pump(const Duration(milliseconds: 80));
    final half = const Cubic(0.22, 1.0, 0.36, 1.0).transform(.5);
    expect(opacity(t, 1), closeTo(half, .001));
    expect(opacity(t, 0), closeTo(1 - Curves.easeOutQuad.transform(.5), .001));
    expect(scale(t, 0), 1.0);
    expect(scale(t, 1), closeTo(0.992 + 0.008 * half, .001));
    expect(t.getCenter(tab(0)), t.getCenter(tab(1)));
    expect(find.text('0:1').hitTestable(), findsNothing);
    expect(find.text('1:0').hitTestable(), findsOneWidget);
    await t.pump(const Duration(milliseconds: 80));
    expect(opacity(t, 1), 1);
    expect(opacity(t, 0), 0);
    expect(scale(t, 1), 1.0);
    // Flutter completes its interpolation on the first tick after duration.
    await t.pump(const Duration(milliseconds: 1));
    expect(find.byType(_Counter), findsOneWidget);
    await render(t, 0);
    await t.pumpAndSettle();
    expect(t.state(tab(0)), same(state));
    expect(find.text('0:1'), findsOneWidget);
  });

  testWidgets('reversal continues from the in-flight opacity', (t) async {
    await render(t, 0);
    await render(t, 1);
    await t.pump(const Duration(milliseconds: 60));
    final before = [
      for (final i in [0, 1]) opacity(t, i),
    ];
    await render(t, 0);
    for (final i in [0, 1]) {
      expect(opacity(t, i), before[i]);
    }
    await t.pumpAndSettle();
    expect(tab(0), findsOneWidget);
    expect(tab(1), findsNothing);
  });

  testWidgets('rapid selections never stack a third page or blank the view', (
    t,
  ) async {
    await render(t, 0);
    for (final index in [1, 2, 0, 3]) {
      await render(t, index);
      expect(find.byType(_Counter), findsNWidgets(2));
      final fades = t.widgetList<FadeTransition>(find.byType(FadeTransition));
      expect(fades.any((fade) => fade.opacity.value > .45), isTrue);
      await t.pump(const Duration(milliseconds: 32));
      expect(opacity(t, index), inExclusiveRange(0, 1));
    }
    await t.pumpAndSettle();
    expect(find.byType(_Counter), findsOneWidget);
    expect(find.text('3:0').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'reduced motion finishes an ongoing switch and skips later ones',
    (t) async {
      await render(t, 0);
      await render(t, 2);
      await t.pump(const Duration(milliseconds: 40));
      await render(t, 2, disabled: true);
      expect(opacity(t, 2), 1);
      await render(t, 3, disabled: true);
      expect(opacity(t, 3), 1);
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
    expect(opacity(t, 1), closeTo(0.25, 0.001));
    await t.pumpAndSettle();
    expect(opacity(t, 1), 1);
  });
}
