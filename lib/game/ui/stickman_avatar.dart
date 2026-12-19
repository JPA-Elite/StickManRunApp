import 'package:flutter/material.dart';

import '../settings/settings_controller.dart';

/// Circular avatar that shows the in-game run sprite silhouette using the
/// user's chosen stickman color, framed by a neon cyan ring.
class StickmanAvatar extends StatelessWidget {
  final double size;

  /// Optional override for the stickman stroke color. Defaults to the player's
  /// customized stickman color from [SettingsController].
  final Color? color;

  const StickmanAvatar({super.key, required this.size, this.color});

  @override
  Widget build(BuildContext context) {
    Widget avatar() {
      final Color strokeColor =
          color ?? Color(SettingsController.instance.settings.stickmanColor);
      return _avatar(strokeColor);
    }

    // With an explicit [color] the avatar never depends on settings; without
    // one it listens to the settings controller so a color change in Settings
    // repaints this avatar even when the parent doesn't rebuild it (e.g. a
    // const-constructed avatar whose element Flutter skips re-building).
    if (color != null) return avatar();
    return ListenableBuilder(
      listenable: SettingsController.instance,
      builder: (context, _) => avatar(),
    );
  }

  Widget _avatar(Color strokeColor) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xAA000000),
        border: Border.all(color: const Color(0xFF4DD8FF), width: 2.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4DD8FF).withValues(alpha: 0.45),
            blurRadius: 12,
            spreadRadius: 1,
          ),
        ],
      ),
      child: ClipOval(
        child: Padding(
          padding: EdgeInsets.all(size * 0.12),
          child: ColorFiltered(
            colorFilter: ColorFilter.mode(strokeColor, BlendMode.srcIn),
            child: Image.asset(
              'assets/sprites/stickman_run_1.png',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
            ),
          ),
        ),
      ),
    );
  }
}
