import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/ambient_background.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/timetable_background.dart';
import 'package:renai_campus/core/ui/ambient_koi_background.dart';
import 'package:renai_campus/core/ui/ambient_surface_scope.dart';
import 'package:renai_campus/core/ui/koi_simulation.dart';
import 'package:renai_campus/core/ui/warm_grouped_card.dart';
import 'package:renai_campus/core/ui/warm_scroll_edge_fade.dart';
import 'package:renai_campus/features/schedule/timetable_screen.dart';
import 'package:renai_campus/features/settings/ambient_background_page.dart';
import 'package:renai_campus/features/settings/settings_screen.dart';
import 'package:renai_campus/features/shell/home_shell.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSecureStorage extends FlutterSecureStorage {
  final Map<String, String> _store = <String, String>{};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _store[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _store.remove(key);
    } else {
      _store[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _store.remove(key);
  }
}

class _TestAppState extends AppState {
  _TestAppState(super.prefs)
    : super(clock: () => DateTime(2026, 9, 16, 9, 30));

  bool signedIn = true;

  @override
  bool get hasSession => signedIn;

  void attachSampleSchedule() {
    final term = defaultSemester;
    schedule = ScheduleData(
      semester: term.key,
      timeModeId: 'renai',
      weekdays: ScheduleData.weekdayNames,
      slots: slots,
      notes: const [],
      fetchedAt: DateTime(2026, 9, 16, 9, 30),
      courses: const [
        Course(
          name: '高等数学',
          day: 3,
          sections: [3, 4],
          weeks: [1, 2, 3],
          room: '东楼201',
          teacher: '王老师',
          rawWeeks: '1-3周',
          rawPeriod: '3-4节',
          flag: '',
        ),
      ],
    );
  }
}

double _wrapAngleDiff(double a, double b) {
  var d = a - b;
  while (d > math.pi) {
    d -= math.pi * 2;
  }
  while (d < -math.pi) {
    d += math.pi * 2;
  }
  return d.abs();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AmbientBackgroundConfig & AppState persistence', () {
    test('defaults to enabled inkDots and handles malformed JSON safely', () {
      expect(AmbientBackgroundConfig.defaults.enabled, isTrue);
      expect(
        AmbientBackgroundConfig.defaults.style,
        AmbientBackgroundStyle.inkDots,
      );
      expect(AmbientBackgroundConfig.defaults.summaryLabel, '水墨点阵');
      expect(AmbientBackgroundConfig.off.enabled, isFalse);
      expect(AmbientBackgroundConfig.off.summaryLabel, '未开启');

      expect(
        AmbientBackgroundConfig.decode(null),
        AmbientBackgroundConfig.defaults,
      );
      expect(
        AmbientBackgroundConfig.decode(''),
        AmbientBackgroundConfig.defaults,
      );
      expect(
        AmbientBackgroundConfig.decode('{invalid'),
        AmbientBackgroundConfig.defaults,
      );

      const asciiOff = AmbientBackgroundConfig(
        enabled: false,
        style: AmbientBackgroundStyle.ascii,
      );
      final restored = AmbientBackgroundConfig.decode(asciiOff.encode());
      expect(restored, asciiOff);
      expect(restored.summaryLabel, '未开启');

      const asciiOn = AmbientBackgroundConfig(
        enabled: true,
        style: AmbientBackgroundStyle.ascii,
      );
      expect(AmbientBackgroundConfig.decode(asciiOn.encode()), asciiOn);
      expect(asciiOn.summaryLabel, 'ASCII 字符');
    });

    test(
      'AppState persists setting, keeps on soft logout, resets to defaults on clearCache',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final secure = _FakeSecureStorage();
        final state = AppState(prefs, secure: secure);
        addTearDown(state.dispose);
        await state.load();

        expect(state.ambientBackground, AmbientBackgroundConfig.defaults);

        const target = AmbientBackgroundConfig(
          enabled: false,
          style: AmbientBackgroundStyle.ascii,
        );
        final saved = await state.setAmbientBackground(target);
        expect(saved, isTrue);
        expect(state.ambientBackground, target);

        // Reload in a fresh AppState instance.
        final reloaded = AppState(prefs, secure: secure);
        addTearDown(reloaded.dispose);
        await reloaded.load();
        expect(reloaded.ambientBackground, target);

        // Soft logout preserves appearance preference.
        await reloaded.clearSession(clearCache: false);
        expect(reloaded.ambientBackground, target);
        expect(prefs.getString(AppState.ambientBackgroundKey), isNotNull);

        // Full data clear resets ambient background back to defaults.
        await reloaded.clearSession(clearCache: true);
        expect(reloaded.ambientBackground, AmbientBackgroundConfig.defaults);
        expect(prefs.getString(AppState.ambientBackgroundKey), isNull);
      },
    );
  });

  group('KoiSchoolSimulation v3 biological spine & boundary invariants', () {
    test(
      '600-frame 120Hz dive & startle preserves exact bone lengths (<=2.5%), smooth bend (<=28 deg), and zero bottom dock leakage',
      () {
        const viewport = Size(390, 700);
        final sim = KoiSchoolSimulation();
        sim.configure(viewport, topSafe: 44);
        expect(sim.fish.length, 4);
        expect(kKoiJointCount, 14);
        expect(
          sim.fish.map((f) => f.variety).toSet(),
          KoiVariety.values.toSet(),
        );
        // Verify distinct silhouettes: Ryukin is noticeably plumper than slender minnow.
        final ryukin = sim.fish.firstWhere(
          (f) => f.variety == KoiVariety.ryukinGoldfish,
        );
        final minnow = sim.fish.firstWhere(
          (f) => f.variety == KoiVariety.slenderMinnow,
        );
        final ryukinRatio = ryukin.jointHalfW[4] / ryukin.bodyLength;
        final minnowRatio = minnow.jointHalfW[4] / minnow.bodyLength;
        expect(ryukinRatio, greaterThan(minnowRatio * 2.0));

        // Force leader koi diving straight down toward bottom dock sanctuary.
        final leader = sim.fish.first;
        leader.headX = 195;
        leader.headY = viewport.height - 96;
        leader.heading = math.pi * 0.5;

        const maxBendAllowedRad = 28.0 * math.pi / 180.0;
        const dt120Hz = 1.0 / 120.0;

        for (var frame = 0; frame < 600; frame++) {
          if (frame == 30 || frame == 220 || frame == 420) {
            // Tap directly above leader inside bottom sanctuary: must NOT
            // inject any downward escape heading.
            sim.notifyTap(Offset(leader.headX, leader.headY - 28));
            if (leader.headY >
                viewport.height - leader.bottomFieldMargin(compact: false)) {
              expect(
                math.sin(leader.startleTargetHeading),
                lessThanOrEqualTo(-0.29),
                reason:
                    'tap inside bottom sanctuary injected downward escape at frame $frame',
              );
            }
          }

          sim.step(dt120Hz);

          for (final koi in sim.fish) {
            final expectedSeg = koi.segLength;
            double? prevSegAngle;

            for (var j = 0; j < kKoiJointCount; j++) {
              // Strict bottom dock exclusion across every single spine joint.
              expect(
                koi.jointY[j],
                lessThanOrEqualTo(viewport.height),
                reason: 'fish ${koi.id} joint $j leaked below dock at frame $frame',
              );

              if (j > 0) {
                final dx = koi.jointX[j] - koi.jointX[j - 1];
                final dy = koi.jointY[j] - koi.jointY[j - 1];
                final actualSeg = math.sqrt(dx * dx + dy * dy);
                final errRatio = (actualSeg - expectedSeg).abs() / expectedSeg;
                expect(
                  errRatio,
                  lessThanOrEqualTo(0.025),
                  reason:
                      'fish ${koi.id} seg $j length drift ${(errRatio * 100).toStringAsFixed(2)}% at frame $frame',
                );

                final segAngle = math.atan2(dy, dx);
                if (prevSegAngle != null) {
                  final bend = _wrapAngleDiff(segAngle, prevSegAngle);
                  expect(
                    bend,
                    lessThanOrEqualTo(maxBendAllowedRad),
                    reason:
                        'fish ${koi.id} joint $j bent ${(bend * 180 / math.pi).toStringAsFixed(1)} deg at frame $frame',
                  );
                }
                prevSegAngle = segAngle;
              }
            }

            // Strict bottom dock exclusion on every pectoral, pelvic, and tail fin vertex.
            for (final fin in [
              ...koi.fins,
              koi.tailUpper,
              koi.tailLower,
              koi.tailWeb,
            ]) {
              expect(fin.ay, lessThanOrEqualTo(viewport.height));
              expect(fin.my, lessThanOrEqualTo(viewport.height));
              expect(fin.by, lessThanOrEqualTo(viewport.height));
            }
          }
        }
      },
    );

    test(
      'pond-window edges allow smooth grazing outside left/right/top and return cleanly without bottom breach',
      () {
        const viewport = Size(390, 700);
        final sim = KoiSchoolSimulation();
        sim.configure(viewport, topSafe: 44);

        // Aim leader smoothly toward right edge to verify open pond-window glide & return.
        final leader = sim.fish.first;
        leader.headX = viewport.width - 12;
        leader.headY = 260;
        leader.heading = 0.0;

        var grazedRight = false;
        var returnedInside = false;
        for (var i = 0; i < 720; i++) {
          sim.step(1.0 / 60.0);
          if (leader.headX > viewport.width + 4) {
            grazedRight = true;
          }
          if (grazedRight && leader.headX < viewport.width - 24) {
            returnedInside = true;
          }
          expect(leader.headX, lessThanOrEqualTo(viewport.width + leader.bodyLength));
          expect(leader.jointY[0], lessThanOrEqualTo(viewport.height));
        }

        expect(grazedRight, isTrue);
        expect(returnedInside, isTrue);
      },
    );

    test(
      'randomized ink-bloom intro varies drops & fish entries across launches while honoring spacing and zero bottom dock leakage',
      () {
        const viewport = Size(390, 700);
        final observedDropCounts = <int>{};
        final observedFirstFish = <int>{};
        final observedDropX = <double>[];

        for (var seed = 1; seed <= 20; seed++) {
          final sim = KoiSchoolSimulation(
            playEntrance: true,
            random: math.Random(seed),
          );
          sim.configure(viewport, topSafe: 44);

          expect(sim.isIntroActive, isTrue);
          expect(sim.hasActiveInkDrops, isTrue);
          expect(sim.activeInkDropCount, inInclusiveRange(1, 3));
          observedDropCounts.add(sim.activeInkDropCount);
          observedDropX.add(sim.inkDrops[0].cx);

          // Verify ink drops stay inside safe zone & maintain non-clumping spacing.
          for (var i = 0; i < sim.activeInkDropCount; i++) {
            final d = sim.inkDrops[i];
            expect(d.cx, inInclusiveRange(0.0, viewport.width));
            expect(d.cy, inInclusiveRange(44.0, viewport.height - 100.0));
            for (var j = 0; j < i; j++) {
              final dx = d.cx - sim.inkDrops[j].cx;
              final dy = d.cy - sim.inkDrops[j].cy;
              expect(math.sqrt(dx * dx + dy * dy), greaterThan(85.0));
            }
          }

          // All 4 fish start outside left/right/top edges (never below bottom dock).
          var earliestIdx = 0;
          var earliestDelay = double.infinity;
          for (final koi in sim.fish) {
            expect(koi.entryWaiting, isTrue);
            final offAllowedEdge =
                koi.headX < 0 || koi.headX > viewport.width || koi.headY < 0;
            expect(offAllowedEdge, isTrue);
            if (koi.entryDelay < earliestDelay) {
              earliestDelay = koi.entryDelay;
              earliestIdx = koi.id;
            }
            for (var j = 0; j < kKoiJointCount; j++) {
              expect(koi.jointY[j], lessThanOrEqualTo(viewport.height));
            }
          }
          observedFirstFish.add(earliestIdx);
        }

        // Across 20 launches, ink drop count, drop positions, and first fish all vary.
        expect(observedDropCounts.length, greaterThanOrEqualTo(2));
        expect(observedFirstFish.length, greaterThanOrEqualTo(3));
        expect(
          observedDropX.reduce(math.max) - observedDropX.reduce(math.min),
          greaterThan(100.0),
        );

        // Full 4.5s simulation check on a deterministic seed verifies staggered
        // emergence, intro completion, and bottom dock integrity.
        final sim = KoiSchoolSimulation(
          playEntrance: true,
          random: math.Random(42),
        );
        sim.configure(viewport, topSafe: 44);
        for (var i = 0; i < 540; i++) {
          sim.step(1.0 / 120.0);
          for (final koi in sim.fish) {
            for (var j = 0; j < kKoiJointCount; j++) {
              expect(koi.jointY[j], lessThanOrEqualTo(viewport.height));
            }
          }
        }
        expect(sim.hasActiveInkDrops, isFalse);
        expect(sim.isIntroActive, isFalse);
        for (final koi in sim.fish) {
          expect(koi.entryWaiting, isFalse);
        }

        // Replaying via triggerEntrance() re-randomizes cleanly; snapToBalancedPose() clears intro.
        final firstDropBefore = Offset(sim.inkDrops[0].cx, sim.inkDrops[0].cy);
        sim.triggerEntrance();
        expect(sim.hasActiveInkDrops, isTrue);
        final firstDropAfter = Offset(sim.inkDrops[0].cx, sim.inkDrops[0].cy);
        expect(firstDropAfter, isNot(firstDropBefore));
        sim.snapToBalancedPose();
        expect(sim.hasActiveInkDrops, isFalse);
        expect(sim.isIntroActive, isFalse);
      },
    );

    test(
      'AmbientKoiController does not swallow repeated same-coordinate taps and cooldown works',
      () {
        final ctrl = AmbientKoiController();
        addTearDown(ctrl.dispose);
        var notifications = 0;
        ctrl.addListener(() => notifications++);

        const samePos = Offset(140, 260);
        ctrl.notifyTap(samePos);
        ctrl.notifyTap(samePos);
        expect(notifications, 2);
        expect(ctrl.tapSeq, 2);

        final sim = KoiSchoolSimulation();
        sim.configure(const Size(390, 700), topSafe: 44);
        final leader = sim.fish.first;
        final tapNearLeader = Offset(leader.jointX[0] + 10, leader.jointY[0]);

        final firstReact = sim.notifyTap(tapNearLeader);
        expect(firstReact, greaterThanOrEqualTo(1));
        expect(leader.startleBoost, closeTo(1.0, 0.001));

        // Immediate repeat tap on same fish is throttled by per-fish cooldown.
        leader.startleBoost = 0.2;
        sim.notifyTap(tapNearLeader);
        expect(leader.startleBoost, closeTo(0.2, 0.001));

        // Advance past 1.2s cooldown at 120Hz -> can react again.
        for (var i = 0; i < 160; i++) {
          sim.step(1.0 / 120.0);
        }
        final secondReact = sim.notifyTap(
          Offset(leader.jointX[0] + 8, leader.jointY[0]),
        );
        expect(secondReact, greaterThanOrEqualTo(1));
      },
    );
  });

  group('AmbientKoiBackground zero-GC drawRawAtlas & lifecycle guards', () {
    testWidgets(
      'renders crisp square-cell and ascii modes at native 120Hz across DPR 1->2->3, resize, modal pause, and disableAnimations',
      (t) async {
        AmbientKoiBackground.debugAllowTickerInTests = true;
        addTearDown(() => AmbientKoiBackground.debugAllowTickerInTests = false);

        t.view.devicePixelRatio = 1.0;
        t.view.physicalSize = const Size(390, 700);
        addTearDown(t.view.reset);

        final controller = AmbientKoiController();
        addTearDown(controller.dispose);

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(AppPalette.warmPaper.name),
            home: Scaffold(
              body: AmbientKoiBackground(
                style: AmbientBackgroundStyle.inkDots,
                topSafe: 44,
                controller: controller,
              ),
            ),
          ),
        );

        // Verify consecutive 120Hz (8ms) frames advance smoothly without throttling crashes.
        for (var i = 0; i < 6; i++) {
          await t.pump(const Duration(milliseconds: 8));
        }
        controller.notifyTap(const Offset(200, 300));
        await t.pump(const Duration(milliseconds: 8));
        await t.pump(const Duration(milliseconds: 8));

        // Switch DPR 1 -> 2 and switch to dark ASCII mode.
        t.view.devicePixelRatio = 2.0;
        t.view.physicalSize = const Size(390 * 2, 700 * 2);
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(AppPalette.mint.name),
            home: Scaffold(
              body: AmbientKoiBackground(
                style: AmbientBackgroundStyle.ascii,
                topSafe: 44,
                controller: controller,
              ),
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 16));

        // Switch DPR 2 -> 3 and back to crisp square mode on compact preview size.
        t.view.devicePixelRatio = 3.0;
        t.view.physicalSize = const Size(390 * 3, 700 * 3);
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(AppPalette.warmPaper.name),
            home: const Scaffold(
              body: SizedBox(
                width: 340,
                height: 194,
                child: AmbientKoiBackground(
                  style: AmbientBackgroundStyle.inkDots,
                  enableHeaderFade: false,
                  compactPreview: true,
                ),
              ),
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 16));

        // Push a modal dialog to verify ModalRoute.isCurrentOf pause/resume.
        final ctx = t.element(find.byType(AmbientKoiBackground));
        showDialog<void>(
          context: ctx,
          builder: (_) => const AlertDialog(title: Text('遮挡测试')),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 32));
        Navigator.of(ctx).pop();
        await t.pump();

        // Reduced motion renders static balanced pose without exceptions.
        await t.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              theme: AppTheme.light(AppPalette.warmPaper.name),
              home: const Scaffold(
                body: AmbientKoiBackground(
                  style: AmbientBackgroundStyle.ascii,
                  topSafe: 44,
                ),
              ),
            ),
          ),
        );
        await t.pump();
        expect(t.takeException(), isNull);
      },
    );
  });

  group('Settings sub-page & HomeShell integration', () {
    testWidgets(
      'Settings entry defaults to 水墨点阵 and toggles ambient background via AmbientBackgroundPage',
      (t) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final state = _TestAppState(prefs);
        addTearDown(state.dispose);

        t.view.devicePixelRatio = 1.0;
        t.view.physicalSize = const Size(390, 844);
        addTearDown(t.view.reset);

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(AppPalette.warmPaper.name),
            home: Scaffold(body: SettingsScreen(state: state)),
          ),
        );
        await t.pumpAndSettle();

        final entry = find.byKey(const ValueKey('settings-ambient-background'));
        await t.scrollUntilVisible(
          entry,
          240,
          scrollable: find.byType(Scrollable).first,
        );
        expect(entry, findsOneWidget);
        expect(
          find.byKey(const ValueKey('settings-app-icon')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: entry,
            matching: find.text('水墨点阵'),
          ),
          findsOneWidget,
        );

        // Open secondary page.
        await t.tap(entry);
        await t.pumpAndSettle();
        expect(find.byType(AmbientBackgroundPage), findsOneWidget);
        expect(find.byKey(const ValueKey('ambient-bg-preview')), findsOneWidget);

        // Switch style to ASCII while enabled.
        await t.tap(find.byKey(const ValueKey('ambient-style-ascii')));
        await t.pump();
        expect(state.ambientBackground.enabled, isTrue);
        expect(state.ambientBackground.style, AmbientBackgroundStyle.ascii);

        // Toggle OFF -> verify status updates to 未开启, then back ON.
        await t.tap(find.byKey(const ValueKey('ambient-bg-toggle')));
        await t.pump();
        expect(state.ambientBackground.enabled, isFalse);
        await t.tap(find.byKey(const ValueKey('ambient-bg-toggle')));
        await t.pump();
        expect(state.ambientBackground.enabled, isTrue);

        // Return to SettingsScreen and confirm status updated.
        await t.pageBack();
        await t.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('settings-ambient-background')),
            matching: find.text('ASCII 字符'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'HomeShell mounts koi by default strictly above dockExclusion, activates rice-paper cards, toggles off cleanly, and prioritizes timetable photo',
      (t) async {
        HomeShell.resetSessionUpdateCheckForTesting();
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final state = _TestAppState(prefs);
        state.attachSampleSchedule();
        addTearDown(state.dispose);

        t.view.devicePixelRatio = 1.0;
        t.view.physicalSize = const Size(390, 844);
        t.view.viewPadding = const FakeViewPadding(top: 44, bottom: 24);
        t.view.padding = const FakeViewPadding(top: 44, bottom: 24);
        addTearDown(t.view.reset);

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(AppPalette.warmPaper.name),
            home: ListenableBuilder(
              listenable: state,
              builder: (_, _) => HomeShell(
                state: state,
                silentUpdateCheckDelay: const Duration(days: 1),
              ),
            ),
          ),
        );
        await t.pump();

        // Default ON: Positioned physical Layer isolation mounted above PrismLiquidDock.
        final layerFinder = find.byKey(const ValueKey('home-ambient-koi-layer'));
        expect(layerFinder, findsOneWidget);
        expect(find.byKey(const ValueKey('home-ambient-koi-bg')), findsOneWidget);
        final positioned = t.widget<Positioned>(layerFinder);
        // 64dp dock + 12dp bottom padding + 14dp air-gap + 24dp viewPadding.bottom = 114dp
        expect(positioned.bottom, closeTo(114.0, 0.01));
        expect(positioned.top, 0.0);
        expect(positioned.left, 0.0);
        expect(positioned.right, 0.0);

        // Verify rice-paper card translucency inside AmbientSurfaceScope.
        final groupedCardFinder = find.byType(WarmGroupedCard);
        expect(groupedCardFinder, findsWidgets);
        final cardCtx = t.element(groupedCardFinder.first);
        expect(AmbientSurfaceScope.of(cardCtx), isTrue);
        final cardBg = WarmGroupedCard.backgroundDecoration(cardCtx).color!;
        expect(cardBg.a, closeTo(0.88, 0.01));

        // Verify WarmScrollEdgeFade shortened top tail when ambient active.
        final topFade = t.widget<DecoratedBox>(
          find.byKey(const ValueKey('today-top-fade')),
        );
        final topFadeBox = t.getSize(find.byKey(const ValueKey('today-top-fade')));
        expect(topFadeBox.height, closeTo(44.0 + 10.0, 0.5));
        expect(topFade.decoration, isA<BoxDecoration>());

        // Turning OFF unmounts the koi layer cleanly.
        await state.setAmbientBackground(AmbientBackgroundConfig.off);
        await t.pump();
        expect(find.byKey(const ValueKey('home-ambient-koi-bg')), findsNothing);
        expect(
          find.byKey(const ValueKey('home-ambient-koi-layer')),
          findsNothing,
        );

        // Turn back ON and switch to Timetable tab: transparent Material when no photo is set.
        await state.setAmbientBackground(AmbientBackgroundConfig.defaults);
        await t.pump();
        await t.tap(find.text('课表').last);
        await t.pump();
        await t.pump(const Duration(milliseconds: 220));
        expect(find.byKey(const ValueKey('home-ambient-koi-bg')), findsOneWidget);

        final ttMaterial = t.widget<Material>(
          find
              .descendant(
                of: find.byType(TimetableScreen),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(ttMaterial.type, MaterialType.transparency);

        // Set a custom timetable photo -> photo layer takes priority with opaque backing.
        await state.setTimetableBackground(
          const TimetableBackgroundConfig(imagePath: '/mock/bg.png'),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 32));

        expect(
          find.byKey(const ValueKey('timetable-custom-background')),
          findsOneWidget,
        );
        final ttMaterialWithPhoto = t.widget<Material>(
          find
              .descendant(
                of: find.byType(TimetableScreen),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(ttMaterialWithPhoto.type, MaterialType.canvas);
      },
    );

    testWidgets(
      'AmbientSurfaceScope defaults to inactive and keeps cards 100% opaque outside HomeShell',
      (t) async {
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(AppPalette.warmPaper.name),
            home: const Scaffold(
              body: WarmScrollEdgeFade(
                child: WarmGroupedCard(child: SizedBox(height: 60)),
              ),
            ),
          ),
        );
        final ctx = t.element(find.byType(WarmGroupedCard));
        expect(AmbientSurfaceScope.of(ctx), isFalse);
        expect(
          WarmGroupedCard.backgroundDecoration(ctx).color!.a,
          closeTo(1.0, 0.001),
        );
      },
    );
  });
}
