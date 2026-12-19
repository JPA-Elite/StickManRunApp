import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../settings/game_settings.dart';
import '../settings/settings_controller.dart';
import 'button_customize_screen.dart';
import 'coin_amount.dart';
import 'first_visit_hint.dart';
import 'haptics.dart';
import 'tour_replay_signal.dart';

/// Arcade-Console style settings screen.
///
/// Panels use the game's visual language: black + dark panel fills, yellow
/// 2px borders, monospace section headers, chunky lever switches and
/// segmented controls with a glowing active segment.
class SettingsScreen extends StatelessWidget {
  /// Optional targets used by the first-open coach tour to spotlight the real
  /// control-scheme row and button-customize entry.
  final GlobalKey? controlsTourKey;
  final GlobalKey? customizeTourKey;

  const SettingsScreen({
    super.key,
    this.controlsTourKey,
    this.customizeTourKey,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 26),
          onPressed: () {
            playPageClose();
            Navigator.of(context).pop();
          },
        ),
        title: const Text(
          'SETTINGS',
          style: TextStyle(
            color: Colors.yellow,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListenableBuilder(
            listenable: SettingsController.instance,
            builder: (context, _) {
              final settings = SettingsController.instance.settings;
              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const FirstVisitHint(
                      id: 'settings',
                      text:
                          'BUTTONS mode: tap CUSTOMIZE to drag and resize the '
                          'on-screen buttons.',
                    ),
                    _SettingsPanel(
                      title: 'GAMEPLAY',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SettingRow(
                            label: 'DIFFICULTY',
                            control: _SegmentGroup<GameDifficulty>(
                              options: GameDifficulty.values,
                              selected: settings.difficulty,
                              labelOf: (d) => d.label,
                              onSelected: SettingsController.instance
                                  .setDifficulty,
                            ),
                          ),
                          const _RowDivider(),
                          _SettingRow(
                            key: controlsTourKey,
                            label: 'CONTROLS',
                            control: _SegmentGroup<ControlScheme>(
                              options: ControlScheme.values,
                              selected:
                                  settings.controlScheme ?? ControlScheme.buttons,
                              labelOf: (s) => s.label,
                              onSelected: SettingsController.instance
                                  .setControlScheme,
                            ),
                          ),
                           const _RowDivider(),
                           _ButtonPlacementSection(
                             key: customizeTourKey,
                             enabled: settings.controlScheme ==
                                 ControlScheme.buttons,
                           ),
                           const _RowDivider(),
                           _SettingRow(
                             label: 'VIBRATIONS',
                             control: _ArcadeSwitch(
                               value: settings.vibrationsEnabled,
                               onChanged: (value) {
                                 if (value) {
                                   vibrate(HapticIntensity.medium);
                                 }
                                 SettingsController.instance
                                     .setVibrationsEnabled(value);
                               },
                             ),
                           ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SettingsPanel(
                      title: 'AUDIO',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SettingRow(
                            label: 'BACKGROUND MUSIC',
                            control: _ArcadeSwitch(
                              value: settings.musicEnabled,
                              onChanged:
                                  SettingsController.instance.setMusicEnabled,
                            ),
                          ),
                          _ArcadeSlider(
                            value: settings.musicVolume,
                            onChanged:
                                SettingsController.instance.setMusicVolume,
                          ),
                          const _RowDivider(),
                          _SettingRow(
                            label: 'SOUND EFFECTS',
                            control: _ArcadeSwitch(
                              value: settings.sfxEnabled,
                              onChanged:
                                  SettingsController.instance.setSfxEnabled,
                            ),
                          ),
                          _ArcadeSlider(
                            value: settings.sfxVolume,
                            onChanged:
                                SettingsController.instance.setSfxVolume,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SettingsPanel(
                      title: 'APPEARANCE',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SettingRow(
                            label: 'STICKMAN COLOR',
                            control: _StickmanColorPicker(
                              selected: settings.stickmanColor,
                              onSelected: SettingsController.instance
                                  .setStickmanColor,
                            ),
                          ),
                          const _RowDivider(),
                          _SettingRow(
                            label: 'COIN SIZE',
                            control: _SegmentGroup<CoinSize>(
                              options: CoinSize.values,
                              selected: settings.coinSize,
                              labelOf: (s) => s.label,
                              onSelected: SettingsController.instance
                                  .setCoinSize,
                            ),
                          ),
                          const _RowDivider(),
                          _SettingRow(
                            label: 'HIGH-CONTRAST OUTLINES',
                            control: _ArcadeSwitch(
                              value: settings.highContrast,
                              onChanged: SettingsController.instance
                                  .setHighContrast,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SettingsPanel(
                      title: 'DATA',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: _ArcadeResetButton(
                          onPressed: () => _confirmReset(context),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _SettingsPanel(
                      title: 'INFO',
                      child: Column(
                        children: [
                          _InfoRow(
                            label: 'TUTORIAL',
                            onTap: () {
                              playPageOpen();
                              // Return to the home route and replay the full
                              // coach tour without changing first-run state.
                              TourReplaySignal.requestReplay();
                            },
                          ),
                          _InfoRow(
                            label: 'ABOUT',
                            onTap: () => _showAbout(context),
                          ),
                          _InfoRow(
                            label: 'PRIVACY POLICY',
                            onTap: () => _openExternalUrl(
                              context,
                              _privacyPolicyUrl,
                            ),
                          ),
                          _InfoRow(
                            label: 'TERMS OF USE',
                            onTap: () => _openExternalUrl(
                              context,
                              _termsOfUseUrl,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _confirmReset(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF111318),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Colors.yellow, width: 2),
        ),
        title: const Text(
          'RESET SETTINGS?',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.yellow,
            fontWeight: FontWeight.w900,
            letterSpacing: 1,
          ),
        ),
        content: const Text(
          'All settings will be restored to their defaults.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(
              'CANCEL',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              SettingsController.instance.reset();
              Navigator.of(dialogContext).pop();
            },
            child: const Text(
              'RESET',
               style: TextStyle(
                 color: Colors.white,
                 fontWeight: FontWeight.w900,
               ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openExternalUrl(BuildContext context, String url) async {
    final launched = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the link.')),
      );
    }
  }

  void _showAbout(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const _GameInfoScreen(
          title: 'ABOUT',
          sections: _aboutSections,
        ),
      ),
     );
   }
 }

const String _privacyPolicyUrl =
    'https://jpastack.com/apps/stickman-run-app/privacy-policy';
const String _termsOfUseUrl =
    'https://jpastack.com/apps/stickman-run-app/terms-of-use';

/// One titled block of an info/legal page: a heading plus paragraphs.
const List<_InfoSection> _aboutSections = [
    _InfoSection(
      heading: 'WELCOME TO STICKMAN RUN',
      paragraphs: [
        'Stickman Run is a fast-paced arcade runner in which you guide a '
            'stick figure through increasingly challenging levels packed with '
            'obstacles, coins, and power-ups. Designed as a pick-up-and-play '
            'experience, the game blends reflex-based platforming with a '
            'progression system of skills, legendary abilities, daily rewards, '
            'and a coin wallet used to upgrade your runner.',
      ],
    ),
    _InfoSection(
      heading: 'HOW TO PLAY',
      paragraphs: [
        'Jump over ground obstacles, crawl beneath high obstacles, and smash '
            'obstacles when they are close. Collect coins for points, grab '
            'shield and magnet boosts, and survive as long as you can — the '
            'difficulty scales up the farther you run.',
        'Controls can be switched in Settings:\n'
            '• BUTTONS mode — on-screen JUMP, CRAWL, and SMASH buttons.\n'
            '• GESTURES mode — swipe up to jump, swipe down to crawl, tap to smash.\n'
            'In BUTTONS mode, open Settings → CUSTOMIZE to drag buttons to a new '
            'spot, resize them with − / +, then tap SAVE CHANGES.',
      ],
    ),
    _InfoSection(
      heading: 'GAME FEATURES',
      paragraphs: [
        '• Five themed levels plus an endless mode with rotating scenes.\n'
            '• Twelve upgradeable skills and five legendary abilities.\n'
            '• Daily check-in streaks, daily missions, and rank progression.\n'
            '• A coin economy for purchasing skills, legendaries, and packs.\n'
            '• Full local customization: controls, difficulty, colors, and more.',
      ],
    ),
    _InfoSection(
      heading: 'VERSION & SUPPORT',
      paragraphs: [
        'This application is a standalone offline game. All progress, '
            'settings, and purchases are stored locally on your device and are '
            'never transmitted to any server.',
        'For support or feedback, contact the developer at '
            'jpaserver.admin@gmail.com.',
      ],
    ),
  ];

/// One titled block of an info/legal page: a heading plus one or more
/// paragraphs of body text.
class _InfoSection {
  final String heading;
  final List<String> paragraphs;

  const _InfoSection({required this.heading, required this.paragraphs});
}

/// Reusable full-screen info page for About / Privacy Policy / Terms of Use.
/// Renders structured sections with yellow headings over a dark panel, with
/// a last-updated line in the header area.
class _GameInfoScreen extends StatelessWidget {
  final String title;
  final List<_InfoSection> sections;

  const _GameInfoScreen({
    required this.title,
    required this.sections,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 26),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: Colors.yellow,
            fontWeight: FontWeight.w900,
            letterSpacing: 1,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Last-updated line.
                Text(
                  'Last updated: August 2026',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.5),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 16),
                for (var i = 0; i < sections.length; i++) ...[
                  _SectionCard(section: sections[i]),
                  if (i < sections.length - 1) const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A dark panel containing one titled section of an info/legal page.
class _SectionCard extends StatelessWidget {
  final _InfoSection section;

  const _SectionCard({required this.section});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF111318),
        border: Border.all(
          color: Colors.yellow.withValues(alpha: 0.5),
          width: 1.5,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 5,
                height: 18,
                decoration: BoxDecoration(
                  color: Colors.yellow,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  section.heading,
                  style: const TextStyle(
                    color: Colors.yellow,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final para in section.paragraphs) ...[
            Text(
              para,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                height: 1.55,
              ),
            ),
            if (para != section.paragraphs.last) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

/// A bordered panel with a monospace yellow header (the "console" look).
class _SettingsPanel extends StatelessWidget {
  final String title;
  final Widget child;

  const _SettingsPanel({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF111318),
        border: Border.all(color: Colors.yellow, width: 2),
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.yellow,
              fontWeight: FontWeight.w900,
              fontSize: 13,
              letterSpacing: 1.6,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// Label on the left, control on the right, minimum 44px tall touch target.
class _SettingRow extends StatelessWidget {
  final String label;
  final Widget control;

  const _SettingRow({super.key, required this.label, required this.control});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 13,
                letterSpacing: 0.6,
              ),
            ),
          ),
          const SizedBox(width: 12),
          control,
        ],
      ),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Divider(color: Colors.white12, height: 1),
    );
  }
}

/// Button placement editor for BUTTONS mode. Opens the full-screen layout
/// editor where each button can be moved and resized independently. Greyed
/// out in gestures mode (only usable in buttons mode).
class _ButtonPlacementSection extends StatelessWidget {
  final bool enabled;

  const _ButtonPlacementSection({super.key, required this.enabled});

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1.0 : 0.35,
      child: IgnorePointer(
        ignoring: !enabled,
        child: SizedBox(
          width: double.infinity,
          height: 44,
          child: ElevatedButton.icon(
            icon: const Icon(Icons.tune, size: 20),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const ButtonCustomizeScreen(),
              ),
            ),
            label: const Text(
              'CUSTOMIZE',
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.yellow,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 4,
            ),
          ),
        ),
      ),
    );
  }
}

/// Yellow 3-segment control with the active segment filled yellow.
class _SegmentGroup<T> extends StatelessWidget {
  final List<T> options;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelected;

  const _SegmentGroup({
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.yellow, width: 2),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++)
            _SegmentButton<T>(
              option: options[i],
              label: labelOf(options[i]),
              active: options[i] == selected,
              onTap: () => onSelected(options[i]),
              showLeftBorder: i > 0,
            ),
        ],
      ),
    );
  }
}

class _SegmentButton<T> extends StatelessWidget {
  final T option;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool showLeftBorder;

  const _SegmentButton({
    required this.option,
    required this.label,
    required this.active,
    required this.onTap,
    required this.showLeftBorder,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 38,
        constraints: const BoxConstraints(minWidth: 68),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? Colors.yellow : Colors.transparent,
          boxShadow: active
              ? [
                  BoxShadow(
                    color: Colors.yellow.withOpacity(0.35),
                    blurRadius: 10,
                    spreadRadius: 0,
                  ),
                ]
              : null,
          border: showLeftBorder
              ? const Border(
                  left: BorderSide(color: Colors.black, width: 2),
                )
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.black : Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 12,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}

/// Thick lever-style toggle: yellow track + white knob when on.
class _ArcadeSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ArcadeSwitch({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 58,
        height: 32,
        decoration: BoxDecoration(
          color: value ? Colors.yellow : const Color(0xFF111318),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: value ? Colors.yellow : Colors.white,
            width: 2,
          ),
          boxShadow: value
              ? [
                  BoxShadow(
                    color: Colors.yellow.withOpacity(0.4),
                    blurRadius: 10,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: value ? Colors.black : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Yellow-accented volume slider used under the AUDIO toggles. Compact height
/// so it lines up with its toggle row.
class _ArcadeSlider extends StatelessWidget {
  final double value;
  final ValueChanged<double> onChanged;

  const _ArcadeSlider({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: Slider(
        value: value.clamp(0.0, 1.0),
        onChanged: onChanged,
        activeColor: Colors.yellow,
        inactiveColor: Colors.white24,
      ),
    );
  }
}

/// Four color swatches; each shows a mini stickman preview in that color.
class _StickmanColorPicker extends StatelessWidget {
  static const List<int> _swatches = [
    0xFFFFFFFF, // white
    0xFFFFFF00, // yellow
    0xFF00FFFF, // cyan
    0xFFFF4C4C, // red
  ];

  final int selected;
  final ValueChanged<int> onSelected;

  const _StickmanColorPicker({
    required this.selected,
    required this.onSelected,
  });

  static Color _iconColorFor(int swatch) {
    final c = Color(swatch);
    final luminance =
        (0.299 * c.red + 0.587 * c.green + 0.114 * c.blue) / 255.0;
    return luminance > 0.5 ? Colors.black : Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final color in _swatches)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: GestureDetector(
              onTap: () => onSelected(color),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(color),
                  border: Border.all(
                    color: color == selected ? Colors.yellow : Colors.black,
                    width: color == selected ? 3 : 2,
                  ),
                  boxShadow: color == selected
                      ? [
                          BoxShadow(
                            color: Colors.yellow.withOpacity(0.4),
                            blurRadius: 10,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: _StickmanIcon(
                    color: _iconColorFor(color),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Tiny stickman glyph used to preview a color swatch.
class _StickmanIcon extends StatelessWidget {
  final Color color;

  const _StickmanIcon({required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(22, 26),
      painter: _StickmanIconPainter(color: color),
    );
  }
}

class _StickmanIconPainter extends CustomPainter {
  final Color color;

  const _StickmanIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    final cx = size.width / 2;
    final bottom = size.height;

    canvas.drawCircle(Offset(cx, size.height * 0.16), size.width * 0.2, paint);

    final torsoY = size.height * 0.34;
    final hipY = size.height * 0.68;
    canvas.drawLine(Offset(cx, torsoY), Offset(cx, hipY), paint);

    canvas.drawLine(
      Offset(cx, torsoY),
      Offset(cx - size.width * 0.42, size.height * 0.52),
      paint,
    );
    canvas.drawLine(
      Offset(cx, torsoY),
      Offset(cx + size.width * 0.42, size.height * 0.52),
      paint,
    );

    canvas.drawLine(
      Offset(cx, hipY),
      Offset(cx - size.width * 0.32, bottom),
      paint,
    );
    canvas.drawLine(
      Offset(cx, hipY),
      Offset(cx + size.width * 0.32, bottom),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _StickmanIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ArcadeResetButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _ArcadeResetButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.black,
          foregroundColor: Colors.yellow,
          side: const BorderSide(color: Colors.yellow, width: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w900,
            letterSpacing: 1,
          ),
        ),
        child: const Text('RESET SETTINGS'),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _InfoRow({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white54, size: 22),
          ],
        ),
      ),
    );
  }
}
