import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/ui/paper_pressable.dart';
import 'package:renai_campus/core/ui/portal_expired_banner.dart';
import 'package:renai_campus/core/ui/reduced_glass.dart';
import 'package:renai_campus/core/ui/warm_glass_sheet.dart';
import 'package:renai_campus/core/ui/warm_grouped_card.dart';
import 'package:renai_campus/core/ui/warm_paper_dialog.dart';
import 'package:renai_campus/features/shell/onboarding_overview_sheet.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<ShapeDecoration> shapeDecorations(WidgetTester t, Finder root) => t
      .widgetList<DecoratedBox>(
        find.descendant(of: root, matching: find.byType(DecoratedBox)),
      )
      .map((box) => box.decoration)
      .whereType<ShapeDecoration>()
      .toList();

  bool hasGradient(
    List<ShapeDecoration> decorations,
    Color top,
    Color bottom,
  ) => decorations.any((decoration) {
    final gradient = decoration.gradient;
    return gradient is LinearGradient &&
        gradient.colors.first == top &&
        gradient.colors.last == bottom;
  });

  bool hasFlatFill(List<ShapeDecoration> decorations, Color color) =>
      decorations.any(
        (decoration) =>
            decoration.gradient == null && decoration.color == color,
      );

  testWidgets(
    'first-login overview uses the locked 28pt warm surface, three guide items and a restrained full-width CTA in light and dark',
    (t) async {
      const titles = ['高频直达', '离线随查', '可选无障碍辅助'];
      const bodies = [
        '今日页顶部一键取用水码、查快递取件，课表与待考自动置顶。',
        '已同步的课表、成绩与考试本地留存，教务登录过期也不影响日常看课。',
        '支持自动跳过开屏广告与快捷取链；完全在手机本地运行，不上传隐私，可随时在「设置」中按需开启或关闭。',
      ];
      for (final (dark, palette, reducedGlass) in [
        (false, AppPalette.warmPaper, false),
        (true, AppPalette.warmPaper, false),
        (true, AppPalette.mono, true),
      ]) {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final state = AppState(prefs);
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
                body: Builder(
                  builder: (context) => Center(
                    child: GestureDetector(
                      key: const ValueKey('open-overview'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => unawaited(
                        showOnboardingOverviewSheet(context, state),
                      ),
                      child: const SizedBox(width: 96, height: 44),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('open-overview')));
        await t.pumpAndSettle();

        final card = find.byKey(const ValueKey('onboarding-overview-card'));
        expect(card, findsOneWidget);
        final surface = t.widget<WarmPaperFloatSurface>(card);
        expect(surface.radius, 28);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(WarmGlassDragHandle), findsNothing);
        expect(
          find.descendant(of: card, matching: find.byType(BackdropFilter)),
          reducedGlass ? findsNothing : findsOneWidget,
        );
        final decorations = shapeDecorations(t, card);
        if (dark && !reducedGlass) {
          expect(
            hasGradient(
              decorations,
              WarmPaperFloatTokens.darkTop,
              WarmPaperFloatTokens.darkBottom,
            ),
            isTrue,
          );
        } else {
          expect(
            hasFlatFill(
              decorations,
              dark
                  ? WarmPaperFloatTokens.darkReduced
                  : (reducedGlass
                        ? WarmPaperFloatTokens.lightReduced
                        : WarmPaperFloatTokens.light),
            ),
            isTrue,
          );
          expect(
            decorations.every((decoration) => decoration.gradient == null),
            isTrue,
          );
        }

        final badges = find.descendant(
          of: card,
          matching: find.byType(WarmIconBadge),
        );
        expect(badges, findsNWidgets(3));
        const expectedIcons = [
          CupertinoIcons.bolt,
          CupertinoIcons.wifi_slash,
          CupertinoIcons.hand_raised,
        ];
        for (var i = 0; i < 3; i++) {
          expect(t.getSize(badges.at(i)), const Size(24, 24));
          expect(
            find.descendant(
              of: badges.at(i),
              matching: find.byType(DecoratedBox),
            ),
            findsNothing,
          );
          final badge = t.widget<WarmIconBadge>(badges.at(i));
          expect(badge.icon, expectedIcons[i]);
          expect(badge.iconSize, 20);
          final glyph = t.widget<Icon>(
            find.descendant(of: badges.at(i), matching: find.byType(Icon)),
          );
          expect(glyph.icon, expectedIcons[i]);
          expect(glyph.size, 20);
          expect(glyph.color, badge.foreground);
          final title = t.widget<Text>(
            find.descendant(of: card, matching: find.text(titles[i])),
          );
          expect(title.style?.fontWeight, FontWeight.w600);
          final body = t.widget<Text>(
            find.descendant(of: card, matching: find.text(bodies[i])),
          );
          expect(body.style?.fontWeight, FontWeight.w400);
        }
        for (final retired in ['付款码', '宿舍电费', '液态底栏与 7 套外观']) {
          expect(
            find.descendant(of: card, matching: find.textContaining(retired)),
            findsNothing,
          );
        }

        final start = find.byKey(const ValueKey('onboarding-overview-start'));
        final pressable = t.widget<PaperPressable>(start);
        expect(pressable.haptic, isFalse);
        expect(t.getSize(start).height, 50);
        expect(t.getSize(start).width, greaterThan(t.getSize(card).width - 50));
        final ctaFill = shapeDecorations(t, start)
            .where((decoration) => decoration.gradient == null)
            .map((decoration) => decoration.color)
            .whereType<Color>()
            .first;
        expect(ctaFill, dark ? const Color(0xFF33322F) : WarmPaper.ink);
        expect(ctaFill, isNot(const Color(0xFFFFFFFF)));
        expect(t.takeException(), isNull);

        await t.tap(start);
        await t.pumpAndSettle();
        expect(card, findsNothing);
        expect(state.onboardingOverviewSeen, isTrue);
        expect(prefs.getBool(AppState.onboardingOverviewSeenKey), isTrue);
      }
    },
  );

  testWidgets(
    'reduced motion switches the overview and its backdrop immediately',
    (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      SharedPreferences.setMockInitialValues({});
      final state = AppState(await SharedPreferences.getInstance());
      addTearDown(state.dispose);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      await t.pumpWidget(
        ReducedGlassScope(
          reduced: true,
          child: MaterialApp(
            theme: AppTheme.light(AppPalette.warmPaper.name),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: GestureDetector(
                    key: const ValueKey('open-overview'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () =>
                        unawaited(showOnboardingOverviewSheet(context, state)),
                    child: const SizedBox(width: 96, height: 44),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('open-overview')));
      await t.pump();
      final card = find.byKey(const ValueKey('onboarding-overview-card'));
      expect(card, findsOneWidget);
      expect(card.hitTestable(), findsOneWidget);
      expect(t.binding.transientCallbackCount, 0);
      expect(
        find.descendant(of: card, matching: find.byType(BackdropFilter)),
        findsNothing,
      );

      await t.tap(find.byKey(const ValueKey('onboarding-overview-start')));
      await t.pump();
      expect(card, findsNothing);
      expect(t.binding.transientCallbackCount, 0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'warm confirmation appears and resolves immediately under reduced motion',
    (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      bool? result;

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: GestureDetector(
                  key: const ValueKey('open-confirm'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    unawaited(
                      showWarmPaperConfirmDialog(
                        context: context,
                        title: '确认操作？',
                        message: '这是用于验证减弱动态效果的无障碍测试说明。',
                        cancelLabel: '取消',
                        confirmLabel: '确认',
                        cardKey: const ValueKey('reduced-confirm-card'),
                        confirmKey: const ValueKey('reduced-confirm-submit'),
                      ).then((value) => result = value),
                    );
                  },
                  child: const SizedBox(width: 96, height: 44),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('open-confirm')));
      await t.pump();
      final card = find.byKey(const ValueKey('reduced-confirm-card'));
      expect(card, findsOneWidget);
      expect(card.hitTestable(), findsOneWidget);
      expect(t.binding.transientCallbackCount, 0);
      await t.tap(find.byKey(const ValueKey('reduced-confirm-submit')));
      await t.pump();
      expect(card, findsNothing);
      expect(result, isTrue);
      expect(t.binding.transientCallbackCount, 0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'expired-session banner supports warmPaper and mono dark, reduced glass and semantic accent',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      for (final (dark, palette, reducedGlass) in [
        (false, AppPalette.warmPaper, false),
        (true, AppPalette.warmPaper, false),
        (true, AppPalette.mono, false),
        (true, AppPalette.mono, true),
      ]) {
        var loginTaps = 0;
        var closeTaps = 0;
        await t.pumpWidget(
          ReducedGlassScope(
            reduced: reducedGlass,
            child: MaterialApp(
              theme: dark
                  ? AppTheme.dark(palette.name)
                  : AppTheme.light(palette.name),
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: 390,
                    child: PortalExpiredBanner(
                      onGoToLogin: () => loginTaps++,
                      onDismiss: () => closeTaps++,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();

        final banner = find.byKey(const ValueKey('portal-expired-banner'));
        expect(banner, findsOneWidget);
        expect(t.widget<WarmPaperFloatSurface>(banner).radius, 19);
        expect(find.text(PortalExpiredBanner.copy), findsOneWidget);
        expect(find.text('去登录'), findsOneWidget);
        expect(
          find.descendant(
            of: banner,
            matching: find.byIcon(CupertinoIcons.xmark),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: banner, matching: find.byType(BackdropFilter)),
          reducedGlass ? findsNothing : findsOneWidget,
        );
        final accent = find.byKey(
          const ValueKey('portal-expired-banner-accent'),
        );
        expect(t.getSize(accent).width, 3);
        expect(
          t.widget<ColoredBox>(accent).color,
          dark ? const Color(0xFFF0A662) : const Color(0xFFC2410C),
        );
        final decorations = shapeDecorations(t, banner);
        if (dark && !reducedGlass) {
          expect(
            hasGradient(
              decorations,
              WarmPaperFloatTokens.darkTop,
              WarmPaperFloatTokens.darkBottom,
            ),
            isTrue,
          );
        } else {
          expect(
            hasFlatFill(
              decorations,
              dark
                  ? WarmPaperFloatTokens.darkReduced
                  : (reducedGlass
                        ? WarmPaperFloatTokens.lightReduced
                        : WarmPaperFloatTokens.light),
            ),
            isTrue,
          );
          expect(
            decorations.every((decoration) => decoration.gradient == null),
            isTrue,
          );
        }
        expect(
          decorations.any((decoration) => decoration.color == Colors.white),
          isFalse,
        );
        expect(t.takeException(), isNull);

        await t.tap(find.byKey(const ValueKey('portal-expired-banner-login')));
        await t.pump();
        expect(loginTaps, 1);
        await t.tap(find.byKey(const ValueKey('portal-expired-banner-close')));
        await t.pump();
        expect(closeTaps, 1);
      }
    },
  );

  testWidgets('banner host shows and hides in one frame under reduced motion', (
    t,
  ) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    SharedPreferences.setMockInitialValues({});
    final state = AppState(await SharedPreferences.getInstance());
    addTearDown(state.dispose);

    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(AppPalette.mono.name),
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(child: PortalExpiredBannerHost(state: state)),
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final banner = find.byKey(const ValueKey('portal-expired-banner'));
    expect(banner, findsNothing);

    state.sessionExpired = true;
    await state.calendarTick();
    await t.pump();
    expect(banner, findsOneWidget);
    expect(banner.hitTestable(), findsOneWidget);
    expect(t.binding.transientCallbackCount, 0);
    final opacity = t
        .widgetList<Opacity>(
          find.ancestor(of: banner, matching: find.byType(Opacity)),
        )
        .map((widget) => widget.opacity);
    expect(opacity, contains(1.0));

    await t.tap(find.byKey(const ValueKey('portal-expired-banner-close')));
    await t.pump();
    expect(banner, findsNothing);
    expect(state.sessionExpired, isFalse);
    expect(t.binding.transientCallbackCount, 0);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'batch B banner, overview and confirmation fit narrow screens with large text',
    (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      SharedPreferences.setMockInitialValues({});
      final state = AppState(await SharedPreferences.getInstance());
      addTearDown(state.dispose);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.reset);

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: 320,
                child: PortalExpiredBanner(
                  onGoToLogin: () {},
                  onDismiss: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('portal-expired-banner')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);

      await t.pumpWidget(
        ReducedGlassScope(
          reduced: true,
          child: MaterialApp(
            theme: AppTheme.light(AppPalette.warmPaper.name),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: GestureDetector(
                    key: const ValueKey('open-overview'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () =>
                        unawaited(showOnboardingOverviewSheet(context, state)),
                    child: const SizedBox(width: 96, height: 44),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('open-overview')));
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('onboarding-overview-card')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      final start = find.byKey(const ValueKey('onboarding-overview-start'));
      await t.ensureVisible(start);
      await t.pumpAndSettle();
      expect(start.hitTestable(), findsOneWidget);
      await t.tap(start);
      await t.pumpAndSettle();

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: GestureDetector(
                  key: const ValueKey('open-confirm'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    unawaited(
                      showWarmPaperConfirmDialog(
                        context: context,
                        title: '退出并清除全部数据？',
                        message: '将清空登录账号、本地课表缓存、成绩记录与个性化外观设置，操作无法撤销。',
                        cancelLabel: '取消',
                        confirmLabel: '确认清除',
                        tone: WarmConfirmTone.destructive,
                        cardKey: const ValueKey('narrow-confirm-card'),
                      ),
                    );
                  },
                  child: const SizedBox(width: 96, height: 44),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('open-confirm')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('narrow-confirm-card')), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
