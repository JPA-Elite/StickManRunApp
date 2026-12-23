import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/game/app/stickman_run_app.dart';
import 'package:flutter_app/game/audio/audio_controller.dart';
import 'package:flutter_app/game/settings/daily_mission.dart';
import 'package:flutter_app/game/settings/daily_streak.dart';
import 'package:flutter_app/game/settings/game_settings.dart';
import 'package:flutter_app/game/settings/onboarding_controller.dart';
import 'package:flutter_app/game/settings/score_history.dart';
import 'package:flutter_app/game/settings/settings_controller.dart';
import 'package:flutter_app/game/settings/shop.dart';
import 'package:flutter_app/game/settings/skill_controller.dart';
import 'package:flutter_app/game/ui/button_customize_screen.dart';
import 'package:flutter_app/game/ui/coach_tour_overlay.dart';
import 'package:flutter_app/game/ui/daily_streak_screen.dart';
import 'package:flutter_app/game/ui/live_tutorial_overlay.dart';
import 'package:flutter_app/game/ui/profile_screen.dart';
import 'package:flutter_app/game/ui/score_history_screen.dart';
import 'package:flutter_app/game/ui/settings_screen.dart';
import 'package:flutter_app/game/ui/shop_screen.dart';
import 'package:flutter_app/game/ui/skills_screen.dart';
import 'package:flutter_app/game/ui/stickman_guide.dart';
import 'package:flutter_app/game/ui/stickman_run_screen.dart';

import 'fake_audio_players.dart';

const _tourKey = 'onboarding_tour_version_v1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AudioController audio;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    OnboardingController.instance.debugResetForTests();
    final fakes = <FakeAudioPlayer>[];
    final sfx = FakeSfxEngine();
    audio = AudioController(
      playerFactory: () {
        final f = FakeAudioPlayer();
        fakes.add(f);
        return f;
      },
      sfxEngine: sfx,
    );
    AudioController.testInstance = audio;
    await audio.initialize();
    await SettingsController.instance.load();
  });

  tearDown(() {
    AudioController.testInstance = null;
  });

  Future<void> setLandscape(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
  }

  Future<void> pumpTutorialScreen(
    WidgetTester tester, {
    bool replay = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: StickmanRunScreen(
          initialLevel: 1,
          liveTutorial: true,
          tutorialReplay: replay,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(640, 360),
  }) async {
    await setLandscape(tester, size);
    await tester.pumpWidget(const StickmanRunApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
  }

  Future<void> finishButtonsTutorial(WidgetTester tester) async {
    await press(tester, find.byKey(const ValueKey('jump-button')));
    expect(find.text('CRAWL!'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('crawl-button')));
    expect(find.text('SMASH!'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('smash-button')));
    expect(find.text('COLLECT COINS!'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('tutorial-next')));
    expect(find.text('PAUSE & GUIDE'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('tutorial-next')));
    expect(find.text('GESTURES & BUTTONS'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('tutorial-next')));
    expect(find.text('CUSTOMIZE BUTTONS'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('tutorial-next')));
    expect(find.text("YOU'RE READY!"), findsOneWidget);
  }

  Future<void> finishGesturesTutorial(WidgetTester tester) async {
    await tester.fling(
      find.byType(StickmanRunScreen),
      const Offset(0, -260),
      1000,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('CRAWL!'), findsOneWidget);
    await tester.fling(
      find.byType(StickmanRunScreen),
      const Offset(0, 260),
      1000,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('SMASH!'), findsOneWidget);
    await tester.tapAt(const Offset(320, 240));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('COLLECT COINS!'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('tutorial-next')));
    expect(find.text('PAUSE & GUIDE'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('tutorial-next')));
    expect(find.text('GESTURES & BUTTONS'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('tutorial-next')));
    expect(find.text('CUSTOMIZE BUTTONS'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('tutorial-next')));
    expect(find.text("YOU'RE READY!"), findsOneWidget);
  }

  String tourProgress(int zeroBasedStep) =>
      '${zeroBasedStep + 1} / ${CoachTourStep.values.length}';

  Future<void> advanceCoachTourToPlayLevel(
    WidgetTester tester, {
    bool buttonsMode = false,
  }) async {
    for (final step in CoachTourStep.values) {
      if (step == CoachTourStep.playLevel) {
        continue;
      }
      // GESTURES mode skips the button-editor steps entirely.
      if (!buttonsMode &&
          (step == CoachTourStep.buttonPlacement ||
              step == CoachTourStep.saveLayout)) {
        continue;
      }
      expect(find.text(step.title), findsOneWidget, reason: step.name);
      expect(
        find.text(step.messageFor(buttonsMode: buttonsMode)),
        findsOneWidget,
        reason: step.name,
      );
      expect(
        find.text(tourProgress(step.index)),
        findsOneWidget,
        reason: step.name,
      );
      expect(tester.takeException(), isNull, reason: step.name);
      if (step.isActionFor(buttonsMode: buttonsMode)) {
        expect(
          find.byKey(const ValueKey('coach-next')),
          findsNothing,
          reason: step.name,
        );
        expect(
          find.byKey(const ValueKey('coach-target')),
          findsOneWidget,
          reason: step.name,
        );
        expect(find.text(step.actionHint), findsOneWidget, reason: step.name);
        final bubbleRect = tester.getRect(
          find.byKey(const ValueKey('coach-bubble')),
        );
        final targetRect = tester.getRect(
          find.byKey(const ValueKey('coach-target')),
        );
        expect(
          bubbleRect.overlaps(targetRect),
          isFalse,
          reason: '${step.name} bubble must not cover target',
        );
        await press(tester, find.byKey(const ValueKey('coach-target')));
        if (step == CoachTourStep.settings) {
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            find.byType(SettingsScreen),
            findsOneWidget,
            reason: step.name,
          );
        } else if (step == CoachTourStep.customize) {
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            find.byType(ButtonCustomizeScreen),
            findsOneWidget,
            reason: step.name,
          );
        }
      } else {
        expect(
          find.byKey(const ValueKey('coach-target')),
          findsNothing,
          reason: step.name,
        );
        expect(
          find.byKey(const ValueKey('coach-next')),
          findsOneWidget,
          reason: step.name,
        );
        expect(find.text('GOT IT'), findsOneWidget, reason: step.name);
        await press(tester, find.byKey(const ValueKey('coach-next')));
        if (step == CoachTourStep.customize && !buttonsMode) {
          // GESTURES tip: CUSTOMIZE is disabled, so Settings closes and the
          // tour returns home for the remaining feature steps.
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.byType(SettingsScreen), findsNothing, reason: step.name);
        }
        if (step == CoachTourStep.saveLayout) {
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            find.byType(ButtonCustomizeScreen),
            findsNothing,
            reason: step.name,
          );
          expect(find.byType(SettingsScreen), findsNothing, reason: step.name);
        }
      }
    }
  }

  group('OnboardingController', () {
    test('fresh prefs needs the tour without writing completion', () async {
      await OnboardingController.instance.load();
      expect(OnboardingController.instance.loaded, isTrue);
      expect(OnboardingController.instance.needsTour, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(_tourKey), isNull);
    });

    test(
      'daily mission keys alone do not count as legacy player data',
      () async {
        SharedPreferences.setMockInitialValues({
          'daily_mission_mission_v1': '{}',
          'daily_mission_completed_v1': false,
        });
        OnboardingController.instance.debugResetForTests();
        await OnboardingController.instance.load();
        expect(OnboardingController.instance.needsTour, isTrue);
      },
    );

    test(
      'existing legacy data without a completion marker still shows the tour '
      'once until finished or skipped',
      () async {
        SharedPreferences.setMockInitialValues({'skill_wallet_v1': 420});
        OnboardingController.instance.debugResetForTests();
        await OnboardingController.instance.load();
        expect(OnboardingController.instance.needsTour, isTrue);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(_tourKey), isNull);

        await OnboardingController.instance.completeTour();
        expect(OnboardingController.instance.needsTour, isFalse);
        expect(prefs.getInt(_tourKey), OnboardingController.tourVersion);
      },
    );

    test(
      'an older tour version marker still requires the current tour',
      () async {
        SharedPreferences.setMockInitialValues({_tourKey: 1});
        OnboardingController.instance.debugResetForTests();
        await OnboardingController.instance.load();
        expect(OnboardingController.instance.needsTour, isTrue);
      },
    );

    test('completeTour persists and survives a fresh load', () async {
      await OnboardingController.instance.load();
      expect(OnboardingController.instance.needsTour, isTrue);
      await OnboardingController.instance.completeTour();
      expect(OnboardingController.instance.needsTour, isFalse);

      OnboardingController.instance.debugResetForTests();
      await OnboardingController.instance.load();
      expect(OnboardingController.instance.needsTour, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(_tourKey), OnboardingController.tourVersion);
    });

    test('markHintSeen persists once', () async {
      await OnboardingController.instance.load();
      expect(OnboardingController.instance.hintSeen('settings'), isFalse);
      await OnboardingController.instance.markHintSeen('settings');
      expect(OnboardingController.instance.hintSeen('settings'), isTrue);

      OnboardingController.instance.debugResetForTests();
      await OnboardingController.instance.load();
      expect(OnboardingController.instance.hintSeen('settings'), isTrue);
    });
  });

  group('First-open coach tour', () {
    test('copy explains both controls/gestures and button customization', () {
      final controls = CoachTourStep.controls.message.toLowerCase();
      expect(controls, contains('buttons'));
      expect(controls, contains('gestures'));
      expect(controls, contains('swipe up to jump'));
      expect(controls, contains('swipe down to crawl'));
      expect(controls, contains('tap to smash'));

      final customize = CoachTourStep.customize.message.toLowerCase();
      expect(customize, contains('customize'));
      expect(customize, contains('move'));
      expect(customize, contains('resize'));
      expect(CoachTourStep.customize.actionHint, 'TAP CUSTOMIZE');

      final placement = CoachTourStep.buttonPlacement.message.toLowerCase();
      expect(placement, contains('drag'));
      expect(placement, contains('resize'));

      final save = CoachTourStep.saveLayout.message.toLowerCase();
      expect(save, contains('save changes'));
      expect(save, contains('reset'));

      final gesturesTip = CoachTourStep.customize
          .messageFor(buttonsMode: false)
          .toLowerCase();
      expect(gesturesTip, contains('buttons mode only'));
      expect(CoachTourStep.customize.isActionFor(buttonsMode: false), isFalse);
      expect(CoachTourStep.customize.isActionFor(buttonsMode: true), isTrue);
    });

    testWidgets(
      'GESTURES mode tour explains gestures and turns CUSTOMIZE into a tip '
      'instead of opening the disabled button editor',
      (tester) async {
        await setLandscape(tester, const Size(640, 360));
        SettingsController.instance.setControlScheme(ControlScheme.gestures);
        await OnboardingController.instance.load();
        await pumpApp(tester);

        await press(tester, find.byKey(const ValueKey('home-play')));
        for (final step in <CoachTourStep>[
          CoachTourStep.profile,
          CoachTourStep.shop,
          CoachTourStep.guide,
          CoachTourStep.sound,
          CoachTourStep.dailyStreak,
        ]) {
          expect(find.text(step.title), findsOneWidget, reason: step.name);
          await press(tester, find.byKey(const ValueKey('coach-next')));
        }

        // SETTINGS is an action step and opens the real Settings page.
        expect(find.text(CoachTourStep.settings.title), findsOneWidget);
        await press(tester, find.byKey(const ValueKey('coach-target')));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(SettingsScreen), findsOneWidget);

        // CONTROLS explains both button and gesture play.
        expect(find.text(CoachTourStep.controls.title), findsOneWidget);
        expect(find.text(CoachTourStep.controls.message), findsOneWidget);
        await press(tester, find.byKey(const ValueKey('coach-next')));

        // CUSTOMIZE is disabled in GESTURES mode, so it becomes a plain tip.
        expect(find.text(CoachTourStep.customize.title), findsOneWidget);
        expect(
          find.text(CoachTourStep.customize.messageFor(buttonsMode: false)),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('coach-target')), findsNothing);
        expect(find.byKey(const ValueKey('coach-next')), findsOneWidget);
        await press(tester, find.byKey(const ValueKey('coach-next')));
        await tester.pump(const Duration(milliseconds: 400));

        // Move/resize/save steps are skipped; the tour returns home.
        expect(find.byType(SettingsScreen), findsNothing);
        expect(find.byType(ButtonCustomizeScreen), findsNothing);
        expect(find.text(CoachTourStep.levels.title), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'fresh install opens on the normal welcome Play page; entering the '
      'main home page starts the frozen tour, explains every feature, then '
      'continues into the live controls tutorial',
      (tester) async {
        await setLandscape(tester, const Size(640, 360));
        await OnboardingController.instance.load();
        await pumpApp(tester);

        // Welcome page: normal big Play button, never covered or frozen by
        // the coach tour.
        expect(find.text('STICKMAN\nRUN'), findsOneWidget);
        expect(find.byKey(const ValueKey('home-play')), findsOneWidget);
        expect(find.byKey(const ValueKey('coach-tour-overlay')), findsNothing);
        expect(find.text('PROFILE & RANK'), findsNothing);
        expect(find.byKey(const ValueKey('coach-target')), findsNothing);
        expect(OnboardingController.instance.needsTour, isTrue);
        expect(tester.takeException(), isNull);

        // Tapping Play enters the main game home page, where the tour starts
        // frozen on the first real feature step.
        await press(tester, find.byKey(const ValueKey('home-play')));
        expect(find.text('PLAY LEVEL'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('coach-tour-overlay')),
          findsOneWidget,
        );
        expect(find.text('PROFILE & RANK'), findsOneWidget);
        expect(
          find.text(
            'Score points to climb ranks. Tap your avatar to see progress.',
          ),
          findsOneWidget,
        );
        expect(find.text(tourProgress(0)), findsOneWidget);
        expect(find.byKey(const ValueKey('coach-target')), findsNothing);
        expect(find.byKey(const ValueKey('coach-next')), findsOneWidget);
        expect(find.byKey(const ValueKey('coach-skip')), findsOneWidget);
        expect(find.text('SKIP'), findsOneWidget);
        expect(find.text('GOT IT'), findsOneWidget);
        expect(OnboardingController.instance.needsTour, isTrue);
        expect(tester.takeException(), isNull);

        // Underlying level-select controls stay frozen during feature steps.
        await tester.tapAt(const Offset(320, 320));
        await tester.pump(const Duration(milliseconds: 80));
        expect(find.byType(StickmanRunScreen), findsNothing);
        expect(find.text('PROFILE & RANK'), findsOneWidget);

        // Home features, Settings (controls/gestures), the Customize Buttons
        // tip (no button editor in GESTURES mode) and the remaining home
        // features each get their own popup.
        await advanceCoachTourToPlayLevel(tester);

        // Final step requires tapping the real PLAY LEVEL target.
        expect(find.text('READY TO RUN?'), findsOneWidget);
        expect(
          find.text('Tap PLAY LEVEL to start your first run!'),
          findsOneWidget,
        );
        expect(find.text('TAP PLAY LEVEL'), findsOneWidget);
        expect(find.byKey(const ValueKey('coach-target')), findsOneWidget);
        expect(find.byKey(const ValueKey('coach-next')), findsNothing);
        expect(find.text('PLAY LEVEL'), findsOneWidget);
        expect(find.byType(SettingsScreen), findsNothing);
        expect(find.byType(ButtonCustomizeScreen), findsNothing);

        await press(tester, find.byKey(const ValueKey('coach-target')));
        await tester.pump(const Duration(milliseconds: 400));

        // Enters the in-game live tutorial; first-run state not persisted yet.
        // A fresh install defaults to GESTURES mode.
        expect(find.byType(StickmanRunScreen), findsOneWidget);
        expect(find.text('JUMP!'), findsOneWidget);
        expect(find.text('Swipe UP on the screen to hop.'), findsOneWidget);
        expect(find.byKey(const ValueKey('jump-button')), findsNothing);
        expect(
          find.byKey(const ValueKey('live-tutorial-overlay')),
          findsOneWidget,
        );
        expect(OnboardingController.instance.needsTour, isTrue);
        expect(
          (await SharedPreferences.getInstance()).getInt(_tourKey),
          isNull,
        );

        await finishGesturesTutorial(tester);
        expect(find.text("YOU'RE READY!"), findsOneWidget);
        await press(tester, find.byKey(const ValueKey('tutorial-finish')));

        expect(OnboardingController.instance.needsTour, isFalse);
        expect(
          find.byKey(const ValueKey('live-tutorial-overlay')),
          findsNothing,
        );
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(_tourKey), OnboardingController.tourVersion);

        // Real Level 1 run begins after the final CTA.
        await tester.pump(const Duration(milliseconds: 1600));
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byTooltip('Pause'), findsOneWidget);
      },
    );

    testWidgets(
      'SKIP on the main home tour dismisses it, completes only first-run '
      'state, and leaves normal home and level flow working',
      (tester) async {
        await setLandscape(tester, const Size(640, 360));
        await OnboardingController.instance.load();
        await pumpApp(tester);

        // Welcome Play page stays untouched.
        expect(find.byKey(const ValueKey('coach-tour-overlay')), findsNothing);
        expect(find.byKey(const ValueKey('home-play')), findsOneWidget);

        await press(tester, find.byKey(const ValueKey('home-play')));
        expect(
          find.byKey(const ValueKey('coach-tour-overlay')),
          findsOneWidget,
        );
        expect(find.text('PROFILE & RANK'), findsOneWidget);
        expect(find.text('SKIP'), findsOneWidget);

        await press(tester, find.byKey(const ValueKey('coach-skip')));

        expect(find.byKey(const ValueKey('coach-tour-overlay')), findsNothing);
        expect(find.text('PROFILE & RANK'), findsNothing);
        expect(find.text('PLAY LEVEL'), findsOneWidget);
        expect(OnboardingController.instance.needsTour, isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(_tourKey), OnboardingController.tourVersion);

        // Normal home flow works without the tour: opening a run starts the
        // regular game without the live tutorial.
        await press(tester, find.text('PLAY LEVEL'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(StickmanRunScreen), findsOneWidget);
        expect(find.byKey(const ValueKey('coach-tour-overlay')), findsNothing);
        expect(
          find.byKey(const ValueKey('live-tutorial-overlay')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'closing without finishing leaves the welcome page clean and restarts '
      'the tour when re-entering the main home page',
      (tester) async {
        await setLandscape(tester, const Size(640, 360));
        await OnboardingController.instance.load();
        await pumpApp(tester);

        expect(find.byKey(const ValueKey('coach-tour-overlay')), findsNothing);
        await press(tester, find.byKey(const ValueKey('home-play')));
        expect(find.text('PROFILE & RANK'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('coach-tour-overlay')),
          findsOneWidget,
        );

        // Close the app mid-tour (no completion persisted yet).
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        expect(OnboardingController.instance.needsTour, isTrue);

        await tester.pumpWidget(const StickmanRunApp());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));

        // Reopen always shows the normal welcome Play page without overlay.
        expect(find.text('STICKMAN\nRUN'), findsOneWidget);
        expect(find.byKey(const ValueKey('home-play')), findsOneWidget);
        expect(find.byKey(const ValueKey('coach-tour-overlay')), findsNothing);
        expect(find.text('PLAY LEVEL'), findsNothing);

        // Entering the main home page starts the tour again from step one.
        await press(tester, find.byKey(const ValueKey('home-play')));
        expect(
          find.byKey(const ValueKey('coach-tour-overlay')),
          findsOneWidget,
        );
        expect(find.text('PROFILE & RANK'), findsOneWidget);
        expect(find.text(tourProgress(0)), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'legacy prefs without a completion marker still show the tour when '
      'entering the main home page',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'skill_wallet_v1': 420,
          'score_history_v1': '[]',
        });
        OnboardingController.instance.debugResetForTests();
        await setLandscape(tester, const Size(640, 360));
        await OnboardingController.instance.load();
        await pumpApp(tester);

        expect(find.byKey(const ValueKey('coach-tour-overlay')), findsNothing);
        await press(tester, find.byKey(const ValueKey('home-play')));
        expect(
          find.byKey(const ValueKey('coach-tour-overlay')),
          findsOneWidget,
        );
        expect(find.text('PROFILE & RANK'), findsOneWidget);
        expect(OnboardingController.instance.needsTour, isTrue);
      },
    );

    testWidgets(
      'tour starts when onboarding finishes loading after widget mount',
      (tester) async {
        await setLandscape(tester, const Size(640, 360));
        expect(OnboardingController.instance.loaded, isFalse);
        await tester.pumpWidget(const StickmanRunApp());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));

        expect(OnboardingController.instance.loaded, isTrue);
        expect(find.byKey(const ValueKey('coach-tour-overlay')), findsNothing);
        expect(find.byKey(const ValueKey('home-play')), findsOneWidget);

        await press(tester, find.byKey(const ValueKey('home-play')));
        expect(
          find.byKey(const ValueKey('coach-tour-overlay')),
          findsOneWidget,
        );
        expect(find.text('PROFILE & RANK'), findsOneWidget);
      },
    );

    testWidgets(
      'returning player opens normal home and level select without the tour',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          _tourKey: OnboardingController.tourVersion,
        });
        OnboardingController.instance.debugResetForTests();
        await OnboardingController.instance.load();

        await pumpApp(tester);

        expect(find.text('STICKMAN\nRUN'), findsOneWidget);
        expect(find.byKey(const ValueKey('coach-tour-overlay')), findsNothing);
        expect(find.text('WELCOME!'), findsNothing);

        await press(tester, find.byKey(const ValueKey('home-play')));
        expect(find.text('PLAY LEVEL'), findsOneWidget);
        expect(find.byKey(const ValueKey('coach-tour-overlay')), findsNothing);
        expect(find.byType(StickmanRunScreen), findsNothing);
      },
    );

    testWidgets(
      'coach tour is overflow-free at every supported landscape size',
      (tester) async {
        for (final size in <Size>[
          const Size(640, 360),
          const Size(800, 360),
          const Size(1280, 800),
        ]) {
          await setLandscape(tester, size);
          SharedPreferences.setMockInitialValues({});
          OnboardingController.instance.debugResetForTests();
          await OnboardingController.instance.load();

          await tester.pumpWidget(const StickmanRunApp());
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 80));

          expect(find.text('STICKMAN\nRUN'), findsOneWidget, reason: '$size');
          expect(tester.takeException(), isNull, reason: 'welcome $size');
          expect(
            find.byKey(const ValueKey('coach-tour-overlay')),
            findsNothing,
            reason: 'welcome must stay free of the tour at $size',
          );

          await press(tester, find.byKey(const ValueKey('home-play')));

          await advanceCoachTourToPlayLevel(tester);

          expect(
            find.text(CoachTourStep.playLevel.title),
            findsOneWidget,
            reason: 'play level $size',
          );
          expect(
            find.text(tourProgress(CoachTourStep.playLevel.index)),
            findsOneWidget,
            reason: 'play level progress $size',
          );
          expect(tester.takeException(), isNull, reason: 'play level $size');
          final bubble = tester.getRect(
            find.byKey(const ValueKey('coach-bubble')),
          );
          final target = tester.getRect(
            find.byKey(const ValueKey('coach-target')),
          );
          expect(
            bubble.overlaps(target),
            isFalse,
            reason: 'PLAY LEVEL bubble must not cover target at $size',
          );
          expect(find.byKey(const ValueKey('coach-target')), findsOneWidget);

          await press(tester, find.byKey(const ValueKey('coach-skip')));
          expect(
            find.byKey(const ValueKey('coach-tour-overlay')),
            findsNothing,
          );
          await tester.pumpWidget(const SizedBox());
          await tester.pump();
        }
      },
    );
  });

  group('Replay entry points', () {
    testWidgets(
      'Settings TUTORIAL replays the full coach tour using CLOSE / DONE and '
      'never changes completion',
      (tester) async {
        await setLandscape(tester, const Size(640, 360));
        SharedPreferences.setMockInitialValues({
          _tourKey: OnboardingController.tourVersion,
          // Existing saved BUTTONS choice must be preserved on upgrade.
          'game_control_scheme': 'buttons',
        });
        OnboardingController.instance.debugResetForTests();
        await OnboardingController.instance.load();
        await SettingsController.instance.load();
        final prefs = await SharedPreferences.getInstance();

        await pumpApp(tester);
        await press(tester, find.byKey(const ValueKey('home-play')));
        expect(find.text('PLAY LEVEL'), findsOneWidget);

        await press(tester, find.byTooltip('Settings'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(SettingsScreen), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('TUTORIAL'),
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await press(tester, find.text('TUTORIAL'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump();

        // Root returns to the main game home route and starts the coach tour
        // in replay mode on its first feature step.
        expect(find.byType(SettingsScreen), findsNothing);
        expect(find.byType(StickmanRunScreen), findsNothing);
        expect(
          find.byKey(const ValueKey('coach-tour-overlay')),
          findsOneWidget,
        );
        expect(find.text('PROFILE & RANK'), findsOneWidget);
        expect(find.text(tourProgress(0)), findsOneWidget);
        expect(find.text('PLAY LEVEL'), findsOneWidget);
        expect(find.text('CLOSE'), findsOneWidget);
        expect(find.text('SKIP'), findsNothing);
        expect(OnboardingController.instance.needsTour, isFalse);

        await advanceCoachTourToPlayLevel(tester, buttonsMode: true);
        expect(find.text('READY TO RUN?'), findsOneWidget);
        await press(tester, find.byKey(const ValueKey('coach-target')));
        await tester.pump(const Duration(milliseconds: 400));

        // Gameplay replay uses CLOSE / DONE; completing it returns home and
        // never mutates the saved completion version.
        expect(find.byType(StickmanRunScreen), findsOneWidget);
        expect(find.text('JUMP!'), findsOneWidget);
        expect(find.text('CLOSE'), findsOneWidget);
        expect(find.text('SKIP'), findsNothing);

        await finishButtonsTutorial(tester);
        expect(find.text('DONE'), findsOneWidget);
        await press(tester, find.byKey(const ValueKey('tutorial-finish')));
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byType(StickmanRunScreen), findsNothing);
        expect(find.text('PLAY LEVEL'), findsOneWidget);
        expect(find.byKey(const ValueKey('coach-tour-overlay')), findsNothing);
        expect(OnboardingController.instance.needsTour, isFalse);
        expect(prefs.getInt(_tourKey), OnboardingController.tourVersion);
      },
    );

    testWidgets(
      'Stickman Guide REPLAY TUTORIAL starts the coach tour and CLOSE exits '
      'without changing completion',
      (tester) async {
        await setLandscape(tester, const Size(800, 400));
        SharedPreferences.setMockInitialValues({
          _tourKey: OnboardingController.tourVersion,
        });
        OnboardingController.instance.debugResetForTests();
        await OnboardingController.instance.load();
        final prefs = await SharedPreferences.getInstance();

        await pumpApp(tester, size: const Size(800, 400));
        await press(tester, find.byKey(const ValueKey('home-play')));
        await press(tester, find.byTooltip('How to Play'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('STICKMAN GUIDE'), findsOneWidget);

        await tester.ensureVisible(find.text('REPLAY TUTORIAL'));
        await tester.pump();
        await press(tester, find.text('REPLAY TUTORIAL'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump();

        expect(find.text('STICKMAN GUIDE'), findsNothing);
        expect(
          find.byKey(const ValueKey('coach-tour-overlay')),
          findsOneWidget,
        );
        expect(find.text('PROFILE & RANK'), findsOneWidget);
        expect(find.text(tourProgress(0)), findsOneWidget);
        expect(find.text('CLOSE'), findsOneWidget);
        expect(find.text('SKIP'), findsNothing);

        await press(tester, find.byKey(const ValueKey('coach-skip')));
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byKey(const ValueKey('coach-tour-overlay')), findsNothing);
        expect(find.text('PROFILE & RANK'), findsNothing);
        expect(find.text('PLAY LEVEL'), findsOneWidget);
        expect(OnboardingController.instance.needsTour, isFalse);
        expect(prefs.getInt(_tourKey), OnboardingController.tourVersion);
      },
    );
  });

  group('Live controls tutorial (in-game)', () {
    testWidgets(
      'BUTTONS tutorial advances by real JUMP/CRAWL/SMASH presses then LET\'S RUN',
      (tester) async {
        await setLandscape(tester, const Size(640, 360));
        // BUTTONS is no longer the default; select it explicitly.
        SettingsController.instance.setControlScheme(ControlScheme.buttons);
        await OnboardingController.instance.load();
        await pumpTutorialScreen(tester);

        expect(find.text('JUMP!'), findsOneWidget);
        expect(find.text('Tap the yellow arrow to hop.'), findsOneWidget);
        expect(find.byKey(const ValueKey('jump-button')), findsOneWidget);
        expect(find.byKey(const ValueKey('tutorial-next')), findsNothing);

        await press(tester, find.byKey(const ValueKey('jump-button')));
        expect(find.text('CRAWL!'), findsOneWidget);
        expect(find.text('Tap the blue arrow to duck.'), findsOneWidget);
        expect(OnboardingController.instance.needsTour, isTrue);

        await press(tester, find.byKey(const ValueKey('crawl-button')));
        expect(find.text('SMASH!'), findsOneWidget);
        expect(find.text('Tap the red button to break it.'), findsOneWidget);

        await press(tester, find.byKey(const ValueKey('smash-button')));
        expect(find.text('COLLECT COINS!'), findsOneWidget);
        expect(find.text('They are worth points!'), findsOneWidget);
        expect(find.byKey(const ValueKey('tutorial-next')), findsOneWidget);

        await press(tester, find.byKey(const ValueKey('tutorial-next')));
        expect(find.text('PAUSE & GUIDE'), findsOneWidget);
        expect(
          find.text('Pause opens SETTINGS and the Guide anytime.'),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('tutorial-next')), findsOneWidget);

        // After pause: how gestures work and how to customize buttons from
        // Pause -> SETTINGS.
        await press(tester, find.byKey(const ValueKey('tutorial-next')));
        expect(find.text('GESTURES & BUTTONS'), findsOneWidget);
        expect(
          find.text(
            'Pause, then SETTINGS, switches to GESTURES: swipe up to jump, '
            'swipe down to crawl, tap to smash.',
          ),
          findsOneWidget,
        );

        await press(tester, find.byKey(const ValueKey('tutorial-next')));
        expect(find.text('CUSTOMIZE BUTTONS'), findsOneWidget);
        expect(
          find.text(
            'Pause, then SETTINGS, then CUSTOMIZE. Move and resize buttons, '
            'then SAVE CHANGES.',
          ),
          findsOneWidget,
        );

        await press(tester, find.byKey(const ValueKey('tutorial-next')));
        expect(find.text("YOU'RE READY!"), findsOneWidget);
        expect(find.text('LET\'S RUN!'), findsOneWidget);

        await press(tester, find.byKey(const ValueKey('tutorial-finish')));
        expect(OnboardingController.instance.needsTour, isFalse);
        expect(
          find.byKey(const ValueKey('live-tutorial-overlay')),
          findsNothing,
        );
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(_tourKey), OnboardingController.tourVersion);

        // The real Level 1 run starts right after the final CTA.
        await tester.pump(const Duration(milliseconds: 1600));
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byTooltip('Pause'), findsOneWidget);
      },
    );

    testWidgets(
      'GESTURES tutorial advances by real swipe up, swipe down, and tap',
      (tester) async {
        await setLandscape(tester, const Size(640, 360));
        SettingsController.instance.setControlScheme(ControlScheme.gestures);
        await OnboardingController.instance.load();
        await pumpTutorialScreen(tester);

        expect(find.byKey(const ValueKey('jump-button')), findsNothing);
        expect(find.byKey(const ValueKey('crawl-button')), findsNothing);
        expect(find.byKey(const ValueKey('smash-button')), findsNothing);
        expect(find.text('JUMP!'), findsOneWidget);
        expect(find.text('Swipe UP on the screen to hop.'), findsOneWidget);

        await tester.fling(
          find.byType(StickmanRunScreen),
          const Offset(0, -260),
          1000,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(find.text('CRAWL!'), findsOneWidget);
        expect(find.text('Swipe DOWN on the screen to duck.'), findsOneWidget);

        await tester.fling(
          find.byType(StickmanRunScreen),
          const Offset(0, 260),
          1000,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(find.text('SMASH!'), findsOneWidget);
        expect(find.text('Tap the screen to break it.'), findsOneWidget);

        await tester.tapAt(const Offset(320, 240));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(find.text('COLLECT COINS!'), findsOneWidget);

        await press(tester, find.byKey(const ValueKey('tutorial-next')));
        expect(find.text('PAUSE & GUIDE'), findsOneWidget);

        await press(tester, find.byKey(const ValueKey('tutorial-next')));
        expect(find.text('GESTURES & BUTTONS'), findsOneWidget);
        expect(
          find.text(
            'GESTURES: swipe up to jump, swipe down to crawl, tap to smash. '
            'Pause, then SETTINGS, switches to BUTTONS.',
          ),
          findsOneWidget,
        );

        await press(tester, find.byKey(const ValueKey('tutorial-next')));
        expect(find.text('CUSTOMIZE BUTTONS'), findsOneWidget);
        expect(
          find.text(
            'Customize buttons works in BUTTONS mode only. Pause, then '
            'SETTINGS, and pick BUTTONS.',
          ),
          findsOneWidget,
        );

        await press(tester, find.byKey(const ValueKey('tutorial-next')));
        expect(find.text("YOU'RE READY!"), findsOneWidget);

        await press(tester, find.byKey(const ValueKey('tutorial-finish')));
        expect(OnboardingController.instance.needsTour, isFalse);
        expect(
          find.byKey(const ValueKey('live-tutorial-overlay')),
          findsNothing,
        );
      },
    );

    testWidgets('every live step is overflow-free across sizes and schemes', (
      tester,
    ) async {
      final sizes = <Size>[
        const Size(640, 360),
        const Size(800, 360),
        const Size(1280, 800),
      ];

      for (final size in sizes) {
        await setLandscape(tester, size);
        for (final scheme in ControlScheme.values) {
          final settings = GameSettings(controlScheme: scheme);
          for (final step in LiveTutorialStep.values) {
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  backgroundColor: Colors.black,
                  body: Stack(
                    children: [
                      Positioned.fill(
                        child: LiveTutorialOverlay(
                          key: ValueKey('${scheme.name}-${step.name}-$size'),
                          step: step,
                          settings: settings,
                          screenSize: size,
                          replay: false,
                          onInfoNext: () {},
                          onFinish: () {},
                          onSkip: () {},
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 120));
            expect(
              tester.takeException(),
              isNull,
              reason: '$step in ${scheme.name} at $size',
            );
            expect(find.byKey(const ValueKey('tutorial-skip')), findsOneWidget);
          }
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      }
    });

    testWidgets(
      'in-game replay uses CLOSE / DONE and never changes completion',
      (tester) async {
        await setLandscape(tester, const Size(640, 360));
        SharedPreferences.setMockInitialValues({
          _tourKey: OnboardingController.tourVersion,
        });
        OnboardingController.instance.debugResetForTests();
        await OnboardingController.instance.load();
        expect(OnboardingController.instance.needsTour, isFalse);

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const StickmanRunScreen(
                          initialLevel: 1,
                          liveTutorial: true,
                          tutorialReplay: true,
                        ),
                      ),
                    ),
                    child: const Text('OPEN TOUR'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('OPEN TOUR'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('JUMP!'), findsOneWidget);
        expect(find.text('CLOSE'), findsOneWidget);
        expect(find.text('SKIP'), findsNothing);

        await press(tester, find.byKey(const ValueKey('tutorial-skip')));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('OPEN TOUR'), findsOneWidget);
        expect(OnboardingController.instance.needsTour, isFalse);

        // Reopen and finish via the final CTA: returns without mutating prefs.
        await tester.tap(find.text('OPEN TOUR'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await finishGesturesTutorial(tester);
        expect(find.text('DONE'), findsOneWidget);
        await press(tester, find.byKey(const ValueKey('tutorial-finish')));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('OPEN TOUR'), findsOneWidget);
        expect(OnboardingController.instance.needsTour, isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(_tourKey), OnboardingController.tourVersion);
      },
    );
  });

  group('First-visit hints', () {
    testWidgets('stay hidden until onboarding state has loaded', (
      tester,
    ) async {
      await setLandscape(tester, const Size(640, 360));
      expect(OnboardingController.instance.loaded, isFalse);
      await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('first-visit-hint-settings')),
        findsNothing,
      );
    });

    testWidgets('each hint shows once, dismisses, and persists', (
      tester,
    ) async {
      await setLandscape(tester, const Size(640, 360));
      await OnboardingController.instance.load();
      await SkillController.instance.load();
      await ShopController.instance.load();
      await DailyMissionController.instance.load();
      await DailyStreakController.instance.load();
      await ScoreHistoryController.instance.load();

      final cases = <(String, Widget, String)>[
        ('skills_standard', const SkillsScreen(), 'Owned skills are always ON'),
        ('shop', const ShopScreen(), 'welcome bonus'),
        ('daily_streak', const DailyStreakScreen(), 'Check in daily'),
        ('daily_mission', const DailyStreakScreen(), 'best run today'),
        ('profile', const ProfileScreen(), 'rank up from ROOKIE to LEGEND'),
        (
          'score_history',
          const ScoreHistoryScreen(),
          'Per-level bests and recent runs',
        ),
        ('settings', const SettingsScreen(), 'tap CUSTOMIZE'),
        (
          'guide',
          const StickmanGuideScreen(),
          'quick reference for every obstacle',
        ),
      ];

      for (final (id, screen, copy) in cases) {
        await tester.pumpWidget(MaterialApp(home: screen));
        await tester.pump();
        final hint = find.byKey(ValueKey('first-visit-hint-$id'));
        expect(hint, findsOneWidget, reason: '$id hint should show');
        expect(
          find.textContaining(copy, findRichText: true),
          findsWidgets,
          reason: '$id copy',
        );
        expect(tester.takeException(), isNull, reason: '$id overflow');

        await tester.ensureVisible(hint);
        await tester.pump();

        final dismiss = find.descendant(
          of: hint,
          matching: find.byTooltip('Dismiss tip'),
        );
        await tester.tap(dismiss);
        await tester.pump();

        expect(OnboardingController.instance.hintSeen(id), isTrue, reason: id);
        expect(hint, findsNothing, reason: '$id hidden after dismiss');
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getBool('onboarding_hint_${id}_v1'),
          isTrue,
          reason: '$id persisted',
        );

        // Re-pumping the screen keeps the hint dismissed.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(MaterialApp(home: screen));
        await tester.pump();
        expect(hint, findsNothing, reason: '$id stays dismissed');
      }

      // Legendary tab has its own hint.
      await tester.pumpWidget(const MaterialApp(home: SkillsScreen()));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('first-visit-hint-skills_legendary')),
        findsNothing,
      );
      await tester.tap(find.text('★ LEGENDARY'));
      await tester.pumpAndSettle();
      final legHint = find.byKey(
        const ValueKey('first-visit-hint-skills_legendary'),
      );
      expect(legHint, findsOneWidget);
      expect(
        find.textContaining('Equip up to 2 legendaries', findRichText: true),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(
        find.descendant(of: legHint, matching: find.byTooltip('Dismiss tip')),
      );
      await tester.pump();
      expect(
        OnboardingController.instance.hintSeen('skills_legendary'),
        isTrue,
      );
    });

    testWidgets('dismissed hints stay hidden across a fresh load', (
      tester,
    ) async {
      await setLandscape(tester, const Size(640, 360));
      SharedPreferences.setMockInitialValues({
        'onboarding_tour_version_v1': OnboardingController.tourVersion,
        'onboarding_hint_settings_v1': true,
      });
      OnboardingController.instance.debugResetForTests();
      await OnboardingController.instance.load();

      await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('first-visit-hint-settings')),
        findsNothing,
      );
      expect(OnboardingController.instance.hintSeen('settings'), isTrue);
    });
  });
}
