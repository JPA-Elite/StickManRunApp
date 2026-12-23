import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/game/audio/audio_controller.dart';
import 'package:flutter_app/game/settings/legendary_defs.dart';
import 'package:flutter_app/game/settings/skill_controller.dart';
import 'package:flutter_app/game/settings/skill_defs.dart';
import 'package:flutter_app/game/ui/run_sprites.dart';
import 'package:flutter_app/game/ui/skill_demo_preview.dart';
import 'package:flutter_app/game/ui/skills_screen.dart';
import 'package:flutter_app/game/ui/stickman_run_painter.dart';

import 'fake_audio_players.dart';

/// Assets the skill preview demos are expected to load. Every one of these
/// must also be part of the live level sprite set ([runSpriteAssets]).
const Set<String> _expectedDemoSprites = {
  'assets/images/forest_background.png',
  'assets/sprites/stickman_run_1.png',
  'assets/sprites/stickman_run_2.png',
  'assets/sprites/stickman_run_3.png',
  'assets/sprites/stickman_run_4.png',
  'assets/sprites/stickman_run_5.png',
  'assets/sprites/stickman_run_6.png',
  'assets/sprites/stickman_attack_1.png',
  'assets/sprites/stickman_attack_2.png',
  'assets/sprites/stickman_attack_3.png',
  'assets/sprites/stickman_attack_4.png',
  'assets/sprites/stickman_attack_5.png',
  'assets/sprites/stickman_attack_6.png',
  'assets/sprites/stickman_attack_7.png',
  'assets/sprites/stickman_attack_8.png',
  'assets/images/cactus_obstacle.png',
  'assets/images/spike_obstacle.png',
  'assets/images/stalagmite_obstacle.png',
  'assets/images/drone_obstacle.png',
  'assets/images/fireball_obstacle.png',
  'assets/sprites/coin.png',
  'assets/sprites/magnet.png',
  'assets/sprites/shield.png',
};

StickmanRunPainter _demoPainter(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find
        .descendant(
          of: find.byType(SkillDemoPreview),
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is StickmanRunPainter,
          ),
        )
        .first,
  );
  return paint.painter! as StickmanRunPainter;
}

/// Lets the preview's asset future (completed in the real async zone) deliver
/// its result to the FutureBuilder and repaint with real sprites.
Future<void> _settleWithAssets(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AudioController audio;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    audio = AudioController(
      playerFactory: FakeAudioPlayer.new,
      sfxEngine: FakeSfxEngine(),
    );
    AudioController.testInstance = audio;
    await audio.initialize();
  });

  tearDown(() {
    AudioController.testInstance = null;
  });

  Future<void> seedCoins(int amount) async {
    final sc = SkillController.instance;
    sc.debugResetForTests();
    if (amount > 0) await sc.awardCoins(amount);
  }

  Future<void> pumpSkills(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SkillsScreen()));
    await tester.pumpAndSettle();
  }

  Future<void> openLegendaryTab(WidgetTester tester) async {
    await tester.tap(find.text('★ LEGENDARY'));
    await tester.pumpAndSettle();
  }

  Future<void> tapCardText(WidgetTester tester, String text) async {
    final finder = find.text(text).last;
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await _settleWithAssets(tester);
  }

  // Must run before any modal tests: creates the shared demo-asset future in
  // the real async zone so it resolves for every later FutureBuilder.
  testWidgets('every skill demo paints with the exact level sprites', (
    tester,
  ) async {
    await tester.runAsync(() => precacheSkillDemoAssets());

    expect(
      runSpriteAssets.toSet().containsAll(_expectedDemoSprites),
      isTrue,
      reason: 'Preview assets must come from the live level sprite set',
    );

    final demos = <(String, Widget Function(double phase))>[
      for (final def in SkillDef.all)
        (
          'standard:${def.id.name}',
          (phase) => SkillDemoPreview.standard(def.id, debugPhase: phase),
        ),
      for (final def in LegendaryDef.all)
        (
          'legendary:${def.id.name}',
          (phase) => SkillDemoPreview.legendary(def.id, debugPhase: phase),
        ),
    ];

    var verifiedSpriteIdentity = false;
    for (final (label, build) in demos) {
      for (final phase in const [0.0, 0.31, 0.62, 0.94]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              backgroundColor: Colors.black,
              body: Center(
                child: SizedBox(width: 360, height: 250, child: build(phase)),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();

        expect(
          tester.takeException(),
          isNull,
          reason: '$label at phase $phase must paint without errors',
        );

        final painter = _demoPainter(tester);
        expect(
          painter.sprites.keys.toSet(),
          _expectedDemoSprites,
          reason: '$label should render with the same sprite set as levels',
        );
        expect(painter.showHud, isFalse);
        expect(painter.showLevelLabel, isFalse);
        expect(painter.spriteColors.keys.toSet(), {
          'assets/images/cactus_obstacle.png',
          'assets/images/spike_obstacle.png',
          'assets/images/stalagmite_obstacle.png',
          'assets/images/drone_obstacle.png',
          'assets/images/fireball_obstacle.png',
          'assets/sprites/coin.png',
          'assets/sprites/magnet.png',
          'assets/sprites/shield.png',
        });

        if (!verifiedSpriteIdentity) {
          verifiedSpriteIdentity = true;
          await tester.runAsync(() async {
            final forest = await decodeRunSprite(
              'assets/images/forest_background.png',
            );
            final run1 = await decodeRunSprite(
              'assets/sprites/stickman_run_1.png',
            );
            final cactus = await decodeRunSprite(
              'assets/images/cactus_obstacle.png',
            );
            expect(forest, isNotNull);
            expect(run1, isNotNull);
            expect(cactus, isNotNull);

            final previewForest =
                painter.sprites['assets/images/forest_background.png']!;
            final previewRun1 =
                painter.sprites['assets/sprites/stickman_run_1.png']!;
            final previewCactus =
                painter.sprites['assets/images/cactus_obstacle.png']!;

            // Same decode pipeline => identical processed dimensions.
            expect(previewForest.width, forest!.width);
            expect(previewForest.height, forest.height);
            expect(previewRun1.width, run1!.width);
            expect(previewRun1.height, run1.height);
            expect(previewCactus.width, cactus!.width);
            expect(previewCactus.height, cactus.height);

            // Same dominant-color processing used for smash debris.
            expect(
              painter.spriteColors['assets/images/cactus_obstacle.png'],
              await dominantSpriteColor(cactus),
            );

            forest.dispose();
            run1.dispose();
            cactus.dispose();
          });
        }
      }
    }
    expect(verifiedSpriteIdentity, isTrue);
  });

  testWidgets(
    'standard card tap opens preview modal with demo right and upgrades left',
    (tester) async {
      await seedCoins(100000);
      await pumpSkills(tester, const Size(800, 1800));

      await tapCardText(tester, 'COIN MAGNET');

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(SkillDemoPreview), findsOneWidget);
      expect(find.text('UPGRADE TIERS'), findsOneWidget);
      expect(find.text('CANCEL'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('UPGRADE 50'),
        ),
        findsOneWidget,
      );

      // Demo sits to the right of the upgrade tier column.
      final dialogRect = tester.getRect(find.byType(Dialog));
      final demoRect = tester.getRect(find.byType(SkillDemoPreview));
      final tiersRect = tester.getRect(find.text('UPGRADE TIERS'));
      expect(demoRect.center.dx, greaterThan(tiersRect.center.dx));
      expect(demoRect.right, lessThanOrEqualTo(dialogRect.right));
      expect(demoRect.top, greaterThanOrEqualTo(dialogRect.top));

      // Demo uses the real gameplay sprites with HUD/level chrome hidden.
      final painter = _demoPainter(tester);
      expect(painter.sprites, hasLength(_expectedDemoSprites.length));
      expect(painter.showHud, isFalse);
      expect(painter.showLevelLabel, isFalse);

      // Opening the preview must not spend coins or upgrade anything.
      final sc = SkillController.instance;
      expect(sc.tierOf(SkillId.coinMagnet), 0);
      expect(sc.wallet, 100000);

      await tester.tap(find.text('CANCEL'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(sc.tierOf(SkillId.coinMagnet), 0);
    },
  );

  testWidgets('confirming standard card preview runs processing then upgrade', (
    tester,
  ) async {
    await seedCoins(100000);
    await pumpSkills(tester, const Size(800, 1800));
    await tapCardText(tester, 'COIN MAGNET');

    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('UPGRADE 50'),
      ),
    );
    await tester.pump();
    expect(find.text('PROCESSING…'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('PROCESSING…'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('PROCESSING…'), findsNothing);
    expect(find.text('UPGRADED!'), findsOneWidget);

    final sc = SkillController.instance;
    expect(sc.tierOf(SkillId.coinMagnet), 1);
    expect(sc.wallet, 100000 - 50);

    await tester.tap(find.text('DONE'));
    await tester.pumpAndSettle();
    expect(find.text('UPGRADED!'), findsNothing);
  });

  testWidgets('maxed standard card opens read-only preview with CLOSE', (
    tester,
  ) async {
    await seedCoins(100000);
    final sc = SkillController.instance;
    final def = SkillDef.forId(SkillId.coinMagnet);
    for (var i = 0; i < def.maxTier; i++) {
      expect(await sc.upgrade(SkillId.coinMagnet), isTrue);
    }
    final walletBefore = sc.wallet;

    await pumpSkills(tester, const Size(800, 1800));
    await tapCardText(tester, 'COIN MAGNET');

    expect(find.byType(SkillDemoPreview), findsOneWidget);
    expect(find.text('UPGRADE TIERS'), findsOneWidget);
    expect(find.text('CLOSE'), findsOneWidget);
    expect(find.text('CANCEL'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(ElevatedButton),
      ),
      findsNothing,
    );

    await tester.tap(find.text('CLOSE'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(sc.wallet, walletBefore);
  });

  testWidgets(
    'unaffordable standard card preview disables the confirm button',
    (tester) async {
      await seedCoins(0);
      await pumpSkills(tester, const Size(800, 1800));
      await tapCardText(tester, 'COIN MAGNET');

      expect(find.byType(SkillDemoPreview), findsOneWidget);
      final confirmButton = find.ancestor(
        of: find.descendant(
          of: find.byType(Dialog),
          matching: find.text('UPGRADE 50'),
        ),
        matching: find.byType(ElevatedButton),
      );
      expect(confirmButton, findsOneWidget);
      expect(tester.widget<ElevatedButton>(confirmButton).onPressed, isNull);

      await tester.tap(find.text('CANCEL'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    },
  );

  testWidgets(
    'legendary unowned card tap opens preview and completes purchase',
    (tester) async {
      await seedCoins(100000);
      await pumpSkills(tester, const Size(800, 1800));
      await openLegendaryTab(tester);

      await tapCardText(tester, 'AUTO-STRIKE');

      expect(find.byType(SkillDemoPreview), findsOneWidget);
      expect(find.text('UPGRADE TIERS'), findsOneWidget);
      expect(find.text('CANCEL'), findsOneWidget);
      final demoRect = tester.getRect(find.byType(SkillDemoPreview));
      final tiersRect = tester.getRect(find.text('UPGRADE TIERS'));
      expect(demoRect.center.dx, greaterThan(tiersRect.center.dx));
      expect(_demoPainter(tester).sprites, isNotEmpty);

      final buyButton = find.descendant(
        of: find.byType(Dialog),
        matching: find.text('BUY 9000'),
      );
      expect(buyButton, findsOneWidget);
      await tester.tap(buyButton);
      await tester.pump();
      expect(find.text('PROCESSING…'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();
      expect(find.text('PROCESSING…'), findsNothing);
      expect(find.text('OWNED!'), findsOneWidget);

      final sc = SkillController.instance;
      expect(sc.hasLegendary(LegendarySkill.autoStrike), isTrue);
      expect(sc.wallet, 100000 - 9000);

      await tester.tap(find.text('DONE'));
      await tester.pumpAndSettle();
      expect(find.text('OWNED!'), findsNothing);
    },
  );

  testWidgets('legendary owned upgrade from card preview raises the tier', (
    tester,
  ) async {
    await seedCoins(100000);
    final sc = SkillController.instance;
    await sc.purchase(LegendarySkill.roadSweep);

    await pumpSkills(tester, const Size(800, 1800));
    await openLegendaryTab(tester);
    await tapCardText(tester, 'ROAD SWEEP');

    expect(find.byType(SkillDemoPreview), findsOneWidget);
    final upgradeButton = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('UPGRADE 100'),
    );
    expect(upgradeButton, findsOneWidget);
    await tester.tap(upgradeButton);
    await tester.pump();
    expect(find.text('PROCESSING…'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pumpAndSettle();
    expect(find.text('UPGRADED!'), findsOneWidget);
    expect(sc.legendaryTierOf(LegendarySkill.roadSweep), 1);

    await tester.tap(find.text('DONE'));
    await tester.pumpAndSettle();
  });

  testWidgets('legendary maxed card opens read-only preview with CLOSE', (
    tester,
  ) async {
    await seedCoins(100000);
    final sc = SkillController.instance;
    await sc.purchase(LegendarySkill.autoStrike);
    final def = LegendaryDef.forId(LegendarySkill.autoStrike);
    for (var i = 0; i < def.maxTier; i++) {
      expect(await sc.upgradeLegendary(LegendarySkill.autoStrike), isTrue);
    }
    final walletBefore = sc.wallet;

    await pumpSkills(tester, const Size(800, 1800));
    await openLegendaryTab(tester);
    await tapCardText(tester, 'AUTO-STRIKE');

    expect(find.byType(SkillDemoPreview), findsOneWidget);
    expect(find.text('CLOSE'), findsOneWidget);
    expect(find.text('CANCEL'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(ElevatedButton),
      ),
      findsNothing,
    );

    await tester.tap(find.text('CLOSE'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(sc.wallet, walletBefore);
  });

  testWidgets(
    'preview modal fits small landscape and narrow portrait screens',
    (tester) async {
      // Small landscape: side-by-side layout still fits without overflow.
      await seedCoins(100000);
      await pumpSkills(tester, const Size(640, 360));
      await tapCardText(tester, 'COIN MAGNET');

      expect(tester.takeException(), isNull);
      final smallDialog = tester.getRect(find.byType(Dialog));
      expect(smallDialog.left, greaterThanOrEqualTo(0));
      expect(smallDialog.top, greaterThanOrEqualTo(0));
      expect(smallDialog.right, lessThanOrEqualTo(640));
      expect(smallDialog.bottom, lessThanOrEqualTo(360));
      final smallDemo = tester.getRect(find.byType(SkillDemoPreview));
      final smallTiers = tester.getRect(find.text('UPGRADE TIERS'));
      expect(smallDemo.center.dx, greaterThan(smallTiers.center.dx));

      await tester.tap(find.text('CANCEL'));
      await tester.pumpAndSettle();

      // Narrow portrait: demo stacks above the upgrade info and scrolls.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await pumpSkills(tester, const Size(420, 760));
      await tapCardText(tester, 'COIN MAGNET');

      expect(tester.takeException(), isNull);
      final narrowDialog = tester.getRect(find.byType(Dialog));
      expect(narrowDialog.left, greaterThanOrEqualTo(0));
      expect(narrowDialog.right, lessThanOrEqualTo(420));
      final narrowDemo = tester.getRect(find.byType(SkillDemoPreview));
      final narrowTiers = tester.getRect(find.text('UPGRADE TIERS'));
      expect(narrowDemo.center.dy, lessThan(narrowTiers.center.dy));
      expect(narrowDemo.width, greaterThan(narrowTiers.width));

      final confirm = find.descendant(
        of: find.byType(Dialog),
        matching: find.text('UPGRADE 50'),
      );
      await tester.ensureVisible(confirm);
      await tester.pumpAndSettle();
      expect(confirm, findsOneWidget);
    },
  );
}
