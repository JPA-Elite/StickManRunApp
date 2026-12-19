import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/audio_controller.dart';
import '../audio/sound_effects.dart';
import '../settings/onboarding_controller.dart';
import 'coin_amount.dart';

/// Small dismissible first-visit tip banner shown once per install on a
/// feature screen.
///
/// Hidden until [OnboardingController.load] has finished so fresh prefs never
/// flash a hint before the controller knows whether the player is new.
class FirstVisitHint extends StatelessWidget {
  final String id;
  final String text;

  const FirstVisitHint({super.key, required this.id, required this.text});

  void _dismiss() {
    AudioController.effectiveInstance.play(SoundEffect.buttonClick);
    unawaited(OnboardingController.instance.markHintSeen(id));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: OnboardingController.instance,
      builder: (context, _) {
        final controller = OnboardingController.instance;
        if (!controller.loaded || controller.hintSeen(id)) {
          return const SizedBox.shrink();
        }
        const textStyle = TextStyle(
          color: Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          height: 1.25,
        );
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            key: ValueKey('first-visit-hint-$id'),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF101820),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0x804DD8FF), width: 1.2),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.lightbulb_outline_rounded,
                  color: Color(0xFF4DD8FF),
                  size: 17,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: text.contains('◆')
                        ? CoinText(text, style: textStyle)
                        : Text(text, style: textStyle),
                  ),
                ),
                IconButton(
                  onPressed: _dismiss,
                  tooltip: 'Dismiss tip',
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Colors.white70,
                    size: 17,
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
