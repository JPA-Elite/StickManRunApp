import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/entities.dart';
import '../engine/stickman_run_engine.dart';
import '../audio/audio_controller.dart';
import '../audio/sound_effects.dart';
import '../settings/game_settings.dart';
import '../settings/legendary_defs.dart';
import '../settings/onboarding_controller.dart';
import '../settings/score_history.dart';
import '../settings/settings_controller.dart';
import '../settings/daily_mission.dart';
import '../settings/daily_streak.dart';
import '../settings/skill_controller.dart';
import 'haptics.dart';
import 'live_tutorial_overlay.dart';
import 'stickman_guide.dart';
import 'menu_backdrop.dart';
import 'settings_screen.dart';
import 'stickman_run_painter.dart';

class StickmanRunScreen extends StatefulWidget {
  final int initialLevel;

  /// Launches the live interactive tutorial instead of the ready card.
  final bool liveTutorial;

  /// True when replayed from Settings / Stickman Guide: closing returns to the
  /// previous screen and never changes tour completion.
  final bool tutorialReplay;

  const StickmanRunScreen({
    super.key,
    required this.initialLevel,
    this.liveTutorial = false,
    this.tutorialReplay = false,
  });

  @override
  State<StickmanRunScreen> createState() => _StickmanRunScreenState();
}

class _StickmanRunScreenState extends State<StickmanRunScreen>
    with SingleTickerProviderStateMixin {
  late final StickmanRunEngine _engine;
  late final AnimationController _controller;

  bool _paused = false;
  bool _showPauseCard = false;
  bool _confirmingRestart = false;

  /// True while the live guided tutorial is running on this screen.
  bool _tutorialActive = false;
  int _tutorialStepIndex = 0;

  /// Screen X where the smash indicator is pinned while AUTO-STRIKE is
  /// active (locked when the skill starts so it stays steady instead of
  /// chasing the teleporting stickman); null otherwise.
  double? _autoStrikeIndicatorX;

  StickmanRunSnapshot _snapshot = StickmanRunSnapshot(
    status: GameStatus.ready,
    levelIndex: 1,
    score: 0,
    coins: 0,
    distanceMeters: 0,
    lifePercent: 100,
    damageFlashSec: 0,
    damageGraceSec: 0,
    healFlashSec: 0,
    shieldActive: false,
    shieldRemainingSec: 0,
    magnetActive: false,
    magnetRemainingSec: 0,
    crawlingActive: false,
    crawlRemainingSec: 0,
    smashActive: false,
    smashRemainingSec: 0,
    smashCooldownSec: 0,
    stickman: Stickman(x: 0, y: 0, vy: 0),
    obstacles: [],
    coinsOnTrack: [],
    powerUps: [],
    smashDebris: [],
    smashScorePopups: [],
    timeSec: 0,
    hitCount: 0,
    skillDamageCount: 0,
    randomThemeIndex: 0,
    randomThemeIndexPrev: 0,
    themeTransitionSec: 0,
  );

  int _levelIndex = 1;
  late GameSettings _settings;
  final Map<String, ui.Image> _sprites = {};
  final Map<String, Color> _spriteColors = {};

  // Decode order matters: the hero run cycle first so the START RUN jump
  // never falls back to the hand-drawn body, then backgrounds, then the
  // attack/crawl sequences, with obstacles and pickups last.
  static const List<String> _spriteAssets = [
    'assets/sprites/stickman_run_1.png',
    'assets/sprites/stickman_run_2.png',
    'assets/sprites/stickman_run_3.png',
    'assets/sprites/stickman_run_4.png',
    'assets/sprites/stickman_run_5.png',
    'assets/sprites/stickman_run_6.png',
    'assets/images/forest_background.png',
    'assets/images/desert_background.png',
    'assets/images/nightcity_background.png',
    'assets/images/darkcave_background.png',
    'assets/images/volcano_background.png',
    'assets/sprites/stickman_attack_1.png',
    'assets/sprites/stickman_attack_2.png',
    'assets/sprites/stickman_attack_3.png',
    'assets/sprites/stickman_attack_4.png',
    'assets/sprites/stickman_attack_5.png',
    'assets/sprites/stickman_attack_6.png',
    'assets/sprites/stickman_attack_7.png',
    'assets/sprites/stickman_attack_8.png',
    'assets/sprites/stickman_crawl_1.png',
    'assets/sprites/stickman_crawl_2.png',
    'assets/sprites/stickman_crawl_3.png',
    'assets/sprites/stickman_crawl_4.png',
    'assets/sprites/stickman_crawl_5.png',
    'assets/sprites/stickman_crawl_6.png',
    'assets/sprites/stickman_crawl_7.png',
    'assets/sprites/stickman_crawl_8.png',
    'assets/sprites/stickman_crawl_9.png',
    'assets/sprites/stickman_crawl_10.png',
    'assets/sprites/stickman_crawl_11.png',
    'assets/sprites/stickman_crawl_12.png',
    'assets/images/cactus_obstacle.png',
    'assets/images/spike_obstacle.png',
    'assets/images/stalagmite_obstacle.png',
    'assets/images/rollingrock_obstacle.png',
    'assets/images/drone_obstacle.png',
    'assets/images/laser_obstacle.png',
    'assets/images/bat_obstacle.png',
    'assets/images/firejet_obstacle.png',
    'assets/images/fireball_obstacle.png',
    'assets/images/pendulummine_obstacle.png',
    'assets/sprites/coin.png',
    'assets/sprites/magnet.png',
    'assets/sprites/shield.png',
  ];

  /// True once every sprite asset has been attempted (success or fallback),
  /// so the lobby never waits forever on a failed decode.
  bool _spriteLoadDone = false;

  /// The run cycle is fully decoded — the opening jump can play in sprites.
  bool get _runSpritesReady {
    for (var i = 1; i <= 6; i++) {
      if (!_sprites.containsKey('assets/sprites/stickman_run_$i.png')) {
        return false;
      }
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    _settings = SettingsController.instance.settings;
    _tutorialActive = widget.liveTutorial;
    _engine = StickmanRunEngine(
      settings: _settings,
      skills: SkillController.instance.config,
      legendaries: SkillController.instance.active,
      legendaryTiers: SkillController.instance.legendaryTiers,
    );
    if (_tutorialActive) _engine.setTutorialMode(true);
    _engine.start(levelIndex: widget.initialLevel);
    _levelIndex = widget.initialLevel;
    if (_tutorialActive) {
      // Start the live demo right away (no ready card) so the world moves
      // behind the first pointer.
      _engine.startRunning();
    }
    SettingsController.instance.addListener(_onSettingsChanged);
    _loadSprites();

    _snapshot = _engine.snapshot();
    // Gameplay owns background music from here until the screen is disposed.
    AudioController.effectiveInstance.enterGameplay(_biomeForLevel());
    _syncAudioTrackersFromSnapshot();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
    _controller.addListener(_tick);
    // We start running after first frame so layout is known.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.repeat();
      if (_tutorialActive) _enterTutorialStep(0);
    });
  }

  @override
  void dispose() {
    SettingsController.instance.removeListener(_onSettingsChanged);
    _controller.dispose();
    // Hands music back to the menu theme so a gameplay track never keeps
    // looping after leaving the run.
    AudioController.effectiveInstance.exitGameplay();
    for (final image in _sprites.values) {
      image.dispose();
    }
    _sprites.clear();
    _spriteColors.clear();
    super.dispose();
  }

  /// Decodes obstacle sprites for the painter. Until they finish loading, the
  /// painter falls back to the hand-drawn neon shapes.
  Future<void> _loadSprites() async {
    for (final asset in _spriteAssets) {
      await _loadSprite(asset);
    }
    if (!mounted) return;
    setState(() => _spriteLoadDone = true);
  }

  /// Decodes obstacle sprites at a small size so their crisp, high-res detail
  /// is softened into a gentle cartoon look during play (less harsh on the
  /// eyes) while also cutting memory and paint cost.
  Future<void> _loadSprite(String asset) async {
    try {
      final data = await rootBundle.load(asset);
      final bytes = data.buffer.asUint8List();
      final isBackground =
          asset == 'assets/images/forest_background.png' ||
          asset == 'assets/images/desert_background.png' ||
          asset == 'assets/images/nightcity_background.png' ||
          asset == 'assets/images/darkcave_background.png' ||
          asset == 'assets/images/volcano_background.png';
      // Hero frames (run cycle + punch sequence) keep their full resolution
      // so the stickman stays sharp; they are neither downscaled nor
      // cartoonized.
      final isHeroSprite =
          asset.startsWith('assets/sprites/stickman_run_') ||
          asset.startsWith('assets/sprites/stickman_attack_') ||
          asset.startsWith('assets/sprites/stickman_crawl_');
      final isFullRes = isBackground || isHeroSprite;
      final size = _pngSize(bytes);
      int? targetWidth;
      int? targetHeight;
      // Obstacle sprites are decoded small for a soft cartoon look, but the
      // level background and run frames keep their full resolution.
      if (size != null && !isFullRes) {
        const maxSide = 128.0;
        final scale = maxSide / max(size.$1, size.$2);
        if (scale < 1) {
          targetWidth = (size.$1 * scale).round();
          targetHeight = (size.$2 * scale).round();
        }
      }
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: targetWidth,
        targetHeight: targetHeight,
      );
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      // Cartoonize the sprite (flat colors + ink outline) so the detailed
      // art reads as a soft cartoon during play. The laser and the level
      // background keep their original look.
      var sprite = frame.image;
      final cartoonized =
          !isHeroSprite &&
          asset != 'assets/images/laser_obstacle.png' &&
          asset != 'assets/images/cactus_obstacle.png' &&
          asset != 'assets/images/forest_background.png' &&
          asset != 'assets/images/desert_background.png' &&
          asset != 'assets/images/nightcity_background.png' &&
          asset != 'assets/images/darkcave_background.png' &&
          asset != 'assets/images/volcano_background.png';
      if (cartoonized) {
        try {
          final cartoon = await _cartoonize(frame.image);
          if (!identical(cartoon, frame.image)) {
            sprite = cartoon;
            frame.image.dispose();
          }
        } catch (_) {}
      } else if (asset == 'assets/images/cactus_obstacle.png' ||
          asset == 'assets/images/stalagmite_obstacle.png') {
        // Slightly darken the cactus/stalagmite art while keeping its
        // original colors.
        try {
          final darkened = await _darken(
            frame.image,
            factor: 0.72,
            alphaFactor: 0.9,
          );
          if (!identical(darkened, frame.image)) {
            sprite = darkened;
            frame.image.dispose();
          }
        } catch (_) {}
      } else if (isHeroSprite) {
        // Convert black silhouette to white so it can be tinted at draw time
        // with BlendMode.srcIn using the stickman color from settings.
        try {
          final inverted = await _invertColors(frame.image);
          if (!identical(inverted, frame.image)) {
            sprite = inverted;
            frame.image.dispose();
          }
        } catch (_) {}
      }
      if (!mounted) {
        sprite.dispose();
        return;
      }
      final dominant = await _dominantColor(sprite);
      if (!mounted) {
        sprite.dispose();
        return;
      }
      setState(() {
        _sprites[asset] = sprite;
        if (dominant != null) _spriteColors[asset] = dominant;
      });
    } catch (_) {
      // Keep the neon fallback if a sprite can't be loaded.
    }
  }

  /// Converts a sprite to a flat cartoon: quantized colors, boosted
  /// saturation, and a dark ink outline around transparent edges.
  Future<ui.Image> _cartoonize(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return image;
    final src = data.buffer.asUint8List();
    final w = image.width;
    final h = image.height;
    final out = Uint8List(w * h * 4);

    const q = 64; // color levels per channel (4 bands).
    const sat = 1.35;

    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        final a = src[i + 3];
        if (a < 8) continue;
        final r = src[i].toDouble();
        final g = src[i + 1].toDouble();
        final b = src[i + 2].toDouble();
        final lum = 0.299 * r + 0.587 * g + 0.114 * b;
        out[i] = (lum + (r - lum) * sat).clamp(0.0, 255.0) ~/ q * q;
        out[i + 1] = (lum + (g - lum) * sat).clamp(0.0, 255.0) ~/ q * q;
        out[i + 2] = (lum + (b - lum) * sat).clamp(0.0, 255.0) ~/ q * q;
        out[i + 3] = a;
      }
    }

    // Ink outline: darken opaque pixels that touch transparent ones.
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        if (out[i + 3] == 0) continue;
        var edge = false;
        for (var dy = -1; dy <= 1 && !edge; dy++) {
          for (var dx = -1; dx <= 1 && !edge; dx++) {
            if (dx == 0 && dy == 0) continue;
            final nx = x + dx;
            final ny = y + dy;
            if (nx < 0 || ny < 0 || nx >= w || ny >= h) {
              edge = true;
              break;
            }
            if (src[((ny * w + nx) * 4) + 3] < 64) {
              edge = true;
              break;
            }
          }
        }
        if (edge) {
          out[i] = 8;
          out[i + 1] = 8;
          out[i + 2] = 12;
          out[i + 3] = 255;
        }
      }
    }

    final buffer = await ui.ImmutableBuffer.fromUint8List(out);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: w,
      height: h,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  /// Reads the PNG width/height from its IHDR header so we can decode at a
  /// smaller size. Returns null for non-PNG data.

  /// Multiplies the RGB of every opaque pixel by [factor] (0..1 darkens,
  /// >1 brightens) while leaving the alpha untouched. Used to gently darken
  /// sprites that keep their original detail.
  Future<ui.Image> _darken(
    ui.Image image, {
    required double factor,
    double alphaFactor = 1.0,
  }) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return image;
    final src = data.buffer.asUint8List();
    final w = image.width;
    final h = image.height;
    final out = Uint8List(w * h * 4);
    for (var i = 0; i < src.length; i += 4) {
      out[i] = (src[i] * factor).round().clamp(0, 255);
      out[i + 1] = (src[i + 1] * factor).round().clamp(0, 255);
      out[i + 2] = (src[i + 2] * factor).round().clamp(0, 255);
      out[i + 3] = (src[i + 3] * alphaFactor).round().clamp(0, 255);
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(out);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: w,
      height: h,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  /// Inverts RGB of every opaque pixel (black↔white) while preserving alpha.
  /// Used to convert black stickman silhouettes to white so they can be
  /// tinted at draw time with [BlendMode.srcIn].
  Future<ui.Image> _invertColors(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return image;
    final src = data.buffer.asUint8List();
    final w = image.width;
    final h = image.height;
    final out = Uint8List(w * h * 4);
    for (var i = 0; i < src.length; i += 4) {
      final a = src[i + 3];
      if (a == 0) {
        out[i] = 0;
        out[i + 1] = 0;
        out[i + 2] = 0;
        out[i + 3] = 0;
      } else {
        out[i] = 255 - src[i];
        out[i + 1] = 255 - src[i + 1];
        out[i + 2] = 255 - src[i + 2];
        out[i + 3] = a;
      }
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(out);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: w,
      height: h,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  (int, int)? _pngSize(Uint8List bytes) {
    if (bytes.length < 24) return null;
    // PNG signature + IHDR length/type, then 4-byte big-endian width/height.
    if (bytes[0] != 0x89 ||
        bytes[1] != 0x50 ||
        bytes[2] != 0x4E ||
        bytes[3] != 0x47) {
      return null;
    }
    int readInt(int o) =>
        (bytes[o] << 24) |
        (bytes[o + 1] << 16) |
        (bytes[o + 2] << 8) |
        bytes[o + 3];
    return (readInt(16), readInt(20));
  }

  /// Approximates the sprite's main color by averaging its non-transparent
  /// pixels of a sampled subset (used for obstacle damage/debris color).
  Future<Color?> _dominantColor(ui.Image image) async {
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      final bytes = data.buffer.asUint8List();
      final pxCount = image.width * image.height;
      final stride = pxCount > 60000 ? (pxCount ~/ 60000) : 1;
      var r = 0.0, g = 0.0, b = 0.0, n = 0.0;
      for (var i = 0; i < pxCount; i += stride) {
        final o = i * 4;
        if (bytes[o + 3] < 16) continue;
        r += bytes[o];
        g += bytes[o + 1];
        b += bytes[o + 2];
        n += 1;
      }
      if (n == 0) return null;
      return Color.fromARGB(
        255,
        (r / n).round(),
        (g / n).round(),
        (b / n).round(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Reflects settings changed from the in-pause settings screen without
  /// losing the current run: rebuilds (controls/colors) and re-applies the
  /// engine-level settings (difficulty, coin size).
  void _onSettingsChanged() {
    setState(() {
      _settings = SettingsController.instance.settings;
    });
    _engine.updateSettings(_settings);
  }

  double _lastTime = 0;
  bool _wasSmashActive = false;
  int _lastHitCount = 0;
  int _lastSkillDamageCount = 0;

  // --- Audio event trackers (counter deltas drive SFX, same as haptics) ---
  int _audioLastCoins = 0;
  int _audioLastCoinStreakBucket = 0;
  int _audioLastCombo = 0;
  bool _audioWasHealing = false;
  bool _audioWasShielded = false;
  bool _audioWasMagnetized = false;
  int _audioThemeIndex = 0;
  int _audioLastSweepShockwaves = 0;
  int _audioLastTempestZaps = 0;
  bool _audioWasReversing = false;

  /// White touch trail for GESTURES mode: (position, ageSec) samples recorded
  /// from raw pointer events so swipes/taps for jump, crawl, smash and holds
  /// paint a fading line shadow while the finger is down and briefly after.
  static const Color _touchTrailColor = Colors.white;
  static const double _touchTrailMaxAgeSec = 0.45;
  static const int _touchTrailMaxPoints = 80;

  /// Maximum on-screen trail length so long swipes stay a short ribbon.
  static const double _touchTrailMaxLengthPx = 140.0;
  final List<(Offset pos, double ageSec)> _touchTrail = [];

  bool get _touchTrailActive =>
      _settings.controlScheme == ControlScheme.gestures;

  double _trailLengthPx() {
    var length = 0.0;
    for (var i = 1; i < _touchTrail.length; i++) {
      length += (_touchTrail[i].$1 - _touchTrail[i - 1].$1).distance;
    }
    return length;
  }

  void _addTrailPoint(Offset pos) {
    if (!_touchTrailActive) return;
    if (_touchTrail.length >= _touchTrailMaxPoints) {
      _touchTrail.removeAt(0);
    }
    _touchTrail.add((pos, 0));
    while (_touchTrail.length > 2 &&
        _trailLengthPx() > _touchTrailMaxLengthPx) {
      _touchTrail.removeAt(0);
    }
  }

  void _ageTouchTrail(double dtSec) {
    if (_touchTrail.isEmpty) return;
    if (!_touchTrailActive) {
      _touchTrail.clear();
      return;
    }
    for (var i = 0; i < _touchTrail.length; i++) {
      final p = _touchTrail[i];
      _touchTrail[i] = (p.$1, p.$2 + dtSec);
    }
    _touchTrail.removeWhere((p) => p.$2 > _touchTrailMaxAgeSec);
  }

  /// Biome index for music selection: levels 1-5 map directly to their
  /// biome; endless mode (6+) follows the engine's random theme index.
  int _biomeForLevel([int? snapshotThemeIndex]) {
    if (_levelIndex <= 5) return _levelIndex - 1;
    return snapshotThemeIndex ?? _snapshot.randomThemeIndex;
  }

  /// Re-baselines every audio delta-tracker so no stale cue fires after a
  /// reset/resume. Called on init, restart and resume.
  void _syncAudioTrackersFromSnapshot() {
    final s = _engine.snapshot();
    _audioLastCoins = s.coins;
    _audioLastCombo = s.combo;
    _audioLastCoinStreakBucket = s.coins ~/ 25;
    _audioWasHealing = s.healFlashSec > 0;
    _audioWasShielded = s.shieldActive;
    _audioWasMagnetized = s.magnetActive;
    _audioThemeIndex = s.randomThemeIndex;
    _audioLastSweepShockwaves = s.sweepShockwaves.length;
    _audioLastTempestZaps = s.tempestZaps.length;
    _audioWasReversing = s.reversing;
  }

  /// Maps each legendary skill to its activation sound.
  SoundEffect _soundForLegendary(LegendarySkill id) {
    switch (id) {
      case LegendarySkill.autoStrike:
        return SoundEffect.legendaryAutoStrike;
      case LegendarySkill.reverseRun:
        return SoundEffect.legendaryReverseRun;
      case LegendarySkill.roadSweep:
        return SoundEffect.legendaryRoadSweep;
      case LegendarySkill.tempest:
        return SoundEffect.legendaryTempest;
      case LegendarySkill.goldRush:
        return SoundEffect.legendaryGoldRush;
    }
  }

  /// Seconds spent on the game-over screen; drives the fatal-hit cinematic
  /// beat (the modal waits out the camera kick, then fades in).
  double _gameOverRevealSec = 0;

  /// How long the GAME OVER modal holds back while the fatal-hit camera kick
  /// (shake + red flash) plays, before the card fades in.
  static const double _gameOverRevealDelaySec = 0.6;
  static const double _gameOverRevealFadeSec = 0.35;

  // --- Legendary combo detection (in-memory, reset per run) ---
  static const int _comboWindowMicros =
      1300000; // 1.3s window for a 3-input combo
  final List<(ComboAction, int)> _comboBuffer = [];
  String _legendaryBanner = '';
  double _legendaryBannerSec = 0;

  /// Records an input action for legendary combo detection and fires a
  /// legendary skill when an owned combo is matched.
  void _recordComboInput(ComboAction action) {
    final now = DateTime.now().microsecondsSinceEpoch;
    _comboBuffer.add((action, now));
    _comboBuffer.removeWhere((e) => now - e.$2 > _comboWindowMicros);

    for (final def in LegendaryDef.all) {
      if (!_engine.owns(def.id)) continue;
      if (def.combo.isEmpty) continue; // no combo trigger (unused)
      if (action != def.combo[def.combo.length - 1]) continue;
      if (_comboMatches(def.combo)) {
        _tryTriggerLegendary(def);
        break;
      }
    }
  }

  bool _comboMatches(List<ComboAction> pattern) {
    if (_comboBuffer.length < pattern.length) return false;
    for (var i = 0; i < pattern.length; i++) {
      if (_comboBuffer[_comboBuffer.length - pattern.length + i].$1 !=
          pattern[i]) {
        return false;
      }
    }
    return true;
  }

  void _tryTriggerLegendary(LegendaryDef def) {
    if (SkillController.instance.legendaryCooldownRemainingSec(def.id) > 0) {
      return;
    }

    if (!_engine.triggerLegendary(def.id)) return;
    SkillController.instance.recordLegendaryUse(def.id);
    _comboBuffer.clear();

    AudioController.effectiveInstance.play(_soundForLegendary(def.id));
    if (_settings.vibrationsEnabled) {
      vibrate(HapticIntensity.heavy);
    }
    setState(() {
      _legendaryBanner = def.name;
      _legendaryBannerSec = 1.6;
      _snapshot = _engine.snapshot();
    });
  }

  void _tick() {
    final now = _controller.lastElapsedDuration?.inMicroseconds.toDouble() ?? 0;
    if (_lastTime == 0) {
      _lastTime = now;
      return;
    }

    final dtMicro = now - _lastTime;
    _lastTime = now;

    final dtSec = max(0.0001, dtMicro / 1e6);
    final wasRunning = _snapshot.status == GameStatus.running;
    final wasAutoStrike = _snapshot.autoStrikeSec > 0;
    _engine.tick(dtSec);

    setState(() {
      _snapshot = _engine.snapshot();
    });

    // Age the gesture touch trail so it fades shortly after liftoff.
    _ageTouchTrail(dtSec);

    // Track how long the game-over screen has been shown so the modal can
    // wait out the fatal-hit camera kick before fading in.
    _gameOverRevealSec = _snapshot.status == GameStatus.gameOver
        ? _gameOverRevealSec + dtSec
        : 0;

    // While AUTO-STRIKE is active, pin the smash indicator to the position
    // it had when the skill started so it never jumps around with the
    // stickman's teleport leaps.
    if (_snapshot.autoStrikeSec > 0) {
      _autoStrikeIndicatorX ??= _snapshot.stickman.x;
    } else if (wasAutoStrike) {
      _autoStrikeIndicatorX = null;
    }

    // Vibrate when the smash actually impacts (animation starts).
    if (!_wasSmashActive && _snapshot.smashActive) {
      AudioController.effectiveInstance.play(SoundEffect.smash);
      if (_settings.vibrationsEnabled) {
        vibrate(HapticIntensity.heavy);
      }
    }
    _wasSmashActive = _snapshot.smashActive;

    // Decay the legendary activation banner.
    if (_legendaryBannerSec > 0) {
      _legendaryBannerSec -= dtSec;
      if (_legendaryBannerSec <= 0) _legendaryBanner = '';
    }

    // Sound + vibration on every obstacle hit (damage taken).
    if (_snapshot.hitCount != _lastHitCount) {
      _lastHitCount = _snapshot.hitCount;
      AudioController.effectiveInstance.play(SoundEffect.hit);
      if (_settings.vibrationsEnabled) {
        vibrate(HapticIntensity.light);
      }
    }

    // Skill damage feedback: vibration always; plus a strike swoosh for
    // every AUTO-STRIKE hit (one voice per frame max, no matter how many
    // targets the strike wiped).
    if (_snapshot.skillDamageCount != _lastSkillDamageCount) {
      _lastSkillDamageCount = _snapshot.skillDamageCount;
      if (_snapshot.autoStrikeSec > 0) {
        AudioController.effectiveInstance.play(SoundEffect.smash);
      }
      if (_settings.vibrationsEnabled) {
        vibrate(HapticIntensity.medium);
      }
    }

    // Damage sound for each ROAD SWEEP missile landing: every fireball that
    // hits the ground adds a shockwave ring, so a growing ring count means a
    // fresh impact — even when the blast caught empty road and the
    // skill-damage counter didn't move. One voice per frame max, no matter
    // how many missiles landed in the same tick.
    final sweepShockwaveCount = _snapshot.sweepShockwaves.length;
    if (sweepShockwaveCount > _audioLastSweepShockwaves &&
        _snapshot.roadSweepSec > 0) {
      AudioController.effectiveInstance.play(SoundEffect.hit);
    }
    _audioLastSweepShockwaves = sweepShockwaveCount;

    // TIME REWIND payoff: the closing temporal shockwave gets the page-open
    // swoosh the moment the rewind window ends (falling edge of the reversing
    // flag) — fired even when the burst caught no obstacles.
    if (_audioWasReversing && !_snapshot.reversing) {
      AudioController.effectiveInstance.play(SoundEffect.menuOpen);
    }
    _audioWasReversing = _snapshot.reversing;

    // TEMPEST storm: replay the lightning stinger for every bolt that
    // appears on screen (the engine strikes about every 0.8s while the
    // window is open), not just once at activation. One voice per frame max.
    final tempestZapCount = _snapshot.tempestZaps.length;
    if (tempestZapCount > _audioLastTempestZaps &&
        _snapshot.tempestSec > 0) {
      AudioController.effectiveInstance.play(SoundEffect.legendaryTempest);
    }
    _audioLastTempestZaps = tempestZapCount;

    _fireFrameAudioCues();

    // When a run ends (game over or level complete), record score, award coins,
    // and check the daily mission.
    if (wasRunning &&
        (_snapshot.status == GameStatus.gameOver ||
            _snapshot.status == GameStatus.levelComplete)) {
      // Stinger + music fade-out, synced with the on-screen transition.
      final audio = AudioController.effectiveInstance;
      if (_snapshot.status == GameStatus.gameOver) {
        audio.play(SoundEffect.gameOver);
      } else {
        audio.play(SoundEffect.levelComplete);
      }
      audio.fadeOutForRunEnd();
      // Vibrate on obstacle-hit death (not on level complete).
      if (_snapshot.status == GameStatus.gameOver &&
          _settings.vibrationsEnabled) {
        vibrate(HapticIntensity.heavy);
      }
      // Record the finished run for the score history.
      if (_snapshot.score > 0) {
        ScoreHistoryController.instance.add(
          ScoreRecord(
            score: _snapshot.score,
            coins: _snapshot.coins,
            distanceMeters: _snapshot.distanceMeters,
            levelIndex: _snapshot.levelIndex,
            timestamp: DateTime.now(),
            durationSec: _snapshot.levelTimeSec,
          ),
        );
      }
      // Award collected coins to the skill wallet.
      SkillController.instance.awardCoins(_snapshot.coins);
      // Check daily mission score threshold.
      DailyMissionController.instance.checkScore(_snapshot.score);
      // Auto check-in for the daily streak when a run finishes.
      DailyStreakController.instance.checkIn();
      // Fully reset legendary cooldowns so no READY IN pills linger on the
      // game-over / level-complete screen and the next run starts fresh.
      SkillController.instance.resetLegendaryCooldowns();
    }
  }

  int _lastJumpMicros = 0;
  static const int _jumpCooldownMicros = 180000; // ~180ms

  /// Fires SFX + music cues derived from per-frame snapshot deltas. Mirrors
  /// the haptic pattern above: pure counter comparison, zero allocations,
  /// fire-and-forget calls — safe at 60fps.
  void _fireFrameAudioCues() {
    if (_snapshot.status != GameStatus.running) return;
    final audio = AudioController.effectiveInstance;

    // Coin pickups (+ streak every 25 coins).
    if (_snapshot.coins != _audioLastCoins) {
      if (_snapshot.coins > _audioLastCoins) {
        audio.play(SoundEffect.coinCollect);
        final bucket = _snapshot.coins ~/ 25;
        if (bucket > _audioLastCoinStreakBucket) {
          audio.play(SoundEffect.coinStreak);
          _audioLastCoinStreakBucket = bucket;
        }
      }
      _audioLastCoins = _snapshot.coins;
    }

    // Combo escalation.
    if (_snapshot.combo > _audioLastCombo && _snapshot.combo >= 2) {
      audio.play(SoundEffect.comboIncrease);
    }
    _audioLastCombo = _snapshot.combo;

    // Power-up / heal rising edges.
    if (!_audioWasHealing && _snapshot.healFlashSec > 0) {
      audio.play(SoundEffect.heal);
    }
    _audioWasHealing = _snapshot.healFlashSec > 0;

    if (!_audioWasShielded && _snapshot.shieldActive) {
      audio.play(SoundEffect.powerupShield);
    }
    _audioWasShielded = _snapshot.shieldActive;

    if (!_audioWasMagnetized && _snapshot.magnetActive) {
      audio.play(SoundEffect.powerupMagnet);
    }
    _audioWasMagnetized = _snapshot.magnetActive;

    // Biome transition: theme stinger + music switch in the same frame as
    // the visual cross-fade (single detection point = always in sync).
    if (_snapshot.randomThemeIndex != _audioThemeIndex) {
      _audioThemeIndex = _snapshot.randomThemeIndex;
      audio.play(SoundEffect.themeTransition);
      audio.updateGameplayTheme(_biomeForLevel(_snapshot.randomThemeIndex));
    }
  }

  /// Advances the live tutorial from one step to the next, placing the
  /// matching practice hazard/coins for the new step.
  void _enterTutorialStep(int index) {
    if (!mounted || !_tutorialActive) return;
    _engine.clearTutorialObstacles();
    final step = LiveTutorialStep.values[index];
    switch (step) {
      case LiveTutorialStep.jump:
        _engine.spawnTutorialJumpHazard();
        _engine.spawnTutorialCoinArc();
      case LiveTutorialStep.crawl:
        _engine.spawnTutorialCrawlHazard();
      case LiveTutorialStep.smash:
        _engine.spawnTutorialSmashTarget();
      case LiveTutorialStep.coins:
        _engine.spawnTutorialCoinLine();
      case LiveTutorialStep.pause:
      case LiveTutorialStep.controls:
      case LiveTutorialStep.customize:
      case LiveTutorialStep.ready:
        break;
    }
    setState(() {
      _tutorialStepIndex = index;
      _snapshot = _engine.snapshot();
    });
  }

  /// Advances when the player performs the real action the current step asks
  /// for (jump / crawl / smash).
  void _onTutorialAction(LiveTutorialStep action) {
    if (!_tutorialActive) return;
    if (_tutorialStepIndex >= LiveTutorialStep.values.length) return;
    if (LiveTutorialStep.values[_tutorialStepIndex] != action) return;
    final next = _tutorialStepIndex + 1;
    if (next >= LiveTutorialStep.values.length) {
      _finishTutorial();
      return;
    }
    AudioController.effectiveInstance.play(SoundEffect.buttonClick);
    _enterTutorialStep(next);
  }

  /// GOT IT button on the pointer-only tutorial steps.
  void _onTutorialInfoNext() {
    if (!_tutorialActive) return;
    final step = LiveTutorialStep.values[_tutorialStepIndex];
    if (step.isActionStep || step == LiveTutorialStep.ready) return;
    final next = _tutorialStepIndex + 1;
    if (next >= LiveTutorialStep.values.length) {
      _finishTutorial();
      return;
    }
    AudioController.effectiveInstance.play(SoundEffect.buttonClick);
    _enterTutorialStep(next);
  }

  void _finishTutorial() {
    if (!_tutorialActive) return;
    AudioController.effectiveInstance.play(SoundEffect.buttonClick);
    if (widget.tutorialReplay) {
      Navigator.of(context).maybePop();
      return;
    }
    unawaited(OnboardingController.instance.completeTour());
    _startRegularRunAfterTutorial();
  }

  void _skipTutorial() {
    if (widget.tutorialReplay) {
      AudioController.effectiveInstance.play(SoundEffect.buttonClick);
      Navigator.of(context).maybePop();
      return;
    }
    _finishTutorial();
  }

  /// Transitions the live tutorial into the real level run on the same screen.
  void _startRegularRunAfterTutorial() {
    _tutorialActive = false;
    _engine.setTutorialMode(false);
    _engine.start(levelIndex: _levelIndex);
    _engine.startRunning();
    _engine.triggerCinematic();
    _paused = false;
    _showPauseCard = false;
    _confirmingRestart = false;
    _lastTime = 0;
    _lastHitCount = 0;
    _lastSkillDamageCount = 0;
    _gameOverRevealSec = 0;
    _comboBuffer.clear();
    _legendaryBanner = '';
    _legendaryBannerSec = 0;
    _syncAudioTrackersFromSnapshot();
    AudioController.effectiveInstance.notifyRunRestarted(_biomeForLevel());
    _controller.repeat();
    setState(() {
      _snapshot = _engine.snapshot();
    });
  }

  void _restartTutorial() {
    _engine.setTutorialMode(true);
    _engine.start(levelIndex: _levelIndex);
    _engine.startRunning();
    _paused = false;
    _showPauseCard = false;
    _confirmingRestart = false;
    _lastTime = 0;
    _lastHitCount = 0;
    _lastSkillDamageCount = 0;
    _gameOverRevealSec = 0;
    _comboBuffer.clear();
    _legendaryBanner = '';
    _legendaryBannerSec = 0;
    _syncAudioTrackersFromSnapshot();
    AudioController.effectiveInstance.notifyRunRestarted(_biomeForLevel());
    _controller.repeat();
    _enterTutorialStep(0);
  }

  void _onJump() {
    debugPrint('StickmanRunScreen: _onJump fired');

    final nowMicros = DateTime.now().microsecondsSinceEpoch;
    if (nowMicros - _lastJumpMicros < _jumpCooldownMicros) return;
    _lastJumpMicros = nowMicros;

    if (!_tutorialActive) _recordComboInput(ComboAction.jump);

    _engine.startRunning();
    _engine.jump();
    _engine.tick(1 / 60.0);

    AudioController.effectiveInstance.play(SoundEffect.jump);
    if (_settings.vibrationsEnabled) {
      vibrate(HapticIntensity.heavy);
    }

    setState(() {
      _snapshot = _engine.snapshot();
    });
    _onTutorialAction(LiveTutorialStep.jump);
  }

  void _onSmash() {
    if (_snapshot.status != GameStatus.running) return;

    // Register the input for legendary combos even while the smash is
    // cooling down, so combos like attack · attack · jump can be entered
    // back-to-back without waiting out the full smash cooldown between
    // presses. The actual smash effect is still gated by the cooldown.
    if (!_tutorialActive) _recordComboInput(ComboAction.smash);

    if (_snapshot.smashCooldownSec > 0) return;

    _engine.smash();
    setState(() => _snapshot = _engine.snapshot());
    _onTutorialAction(LiveTutorialStep.smash);
  }

  /// Tap-to-jump has been removed; use the JUMP button (buttons mode)
  /// or swipe gestures to jump.
  bool get _canTapToJump => false;

  /// True while the cinematic entrance transition is playing (bloom + theme
  /// banner). The game HUD stays hidden until it finishes.
  bool get _cinematicActive => _snapshot.entranceCinematicSec > 0;

  /// In gestures mode a single tap smashes (cooldown handled by the engine).
  bool get _canTapToSmash =>
      _settings.controlScheme == ControlScheme.gestures &&
      _snapshot.status == GameStatus.running &&
      !_paused &&
      !_cinematicActive;

  /// True when swipe gestures control jump/crawl (running and not paused).
  bool get _gesturesActive =>
      _settings.controlScheme == ControlScheme.gestures &&
      _snapshot.status == GameStatus.running &&
      !_paused &&
      !_cinematicActive;

  /// True when a steady (long) press on the screen can trigger TIME REWIND:
  /// requires the skill, an active run, and no pause/cinematic overlay.
  bool get _canRewindHold =>
      _engine.owns(LegendarySkill.reverseRun) &&
      _snapshot.status == GameStatus.running &&
      !_paused &&
      !_cinematicActive;

  /// Steady long-press is the trigger for TIME REWIND. If it is ready it
  /// starts a timed rewind window and enters the shared legendary cooldown.
  void _onRewindHold() {
    _tryTriggerLegendary(LegendaryDef.forId(LegendarySkill.reverseRun));
  }

  /// Velocity (px/s) a swipe must exceed to count as jump or crawl.
  static const double _swipeVelocityThreshold = 400;

  void _onVerticalSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity < -_swipeVelocityThreshold) {
      _onJump();
    } else if (velocity > _swipeVelocityThreshold) {
      _onCrawl();
    }
  }

  void _onCrawl() {
    if (!_tutorialActive) _recordComboInput(ComboAction.crawl);
    _engine.crawl();
    AudioController.effectiveInstance.play(SoundEffect.crawl);
    if (_settings.vibrationsEnabled) {
      vibrate(HapticIntensity.light);
    }
    setState(() => _snapshot = _engine.snapshot());
    _onTutorialAction(LiveTutorialStep.crawl);
  }

  void _pause() {
    _paused = true;
    _showPauseCard = true;
    // Pause (not stop) the music so RESUME continues instantly with no reload.
    AudioController.effectiveInstance.pauseMusic();
    _controller.stop();
    setState(() {});
  }

  void _resume() {
    _paused = false;
    _showPauseCard = false;
    _lastTime = 0;
    _syncAudioTrackersFromSnapshot();
    // Re-baseline damage counters so resume itself never re-fires hit/damage
    // feedback for hits taken before the pause.
    _lastHitCount = _snapshot.hitCount;
    _lastSkillDamageCount = _snapshot.skillDamageCount;
    AudioController.effectiveInstance.resumeMusic();
    _controller.repeat();
    setState(() {});
  }

  Future<void> _confirmRestart() async {
    setState(() => _confirmingRestart = true);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF111318),
        title: const Text(
          'Restart level?',
          style: TextStyle(
            color: Colors.yellow,
            fontWeight: FontWeight.w900,
          ),
        ),
        content: const Text(
          'Your current progress in this level will be lost.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'CANCEL',
              style: TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'RESTART',
              style: TextStyle(
                color: Colors.redAccent,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
    setState(() => _confirmingRestart = false);
    if (ok == true) _restartLevel();
  }

  void _restartLevel() {
    if (_tutorialActive) {
      _restartTutorial();
      return;
    }
    _engine.start(levelIndex: _levelIndex);
    _engine.startRunning();
    _engine.triggerCinematic();
    _paused = false;
    _showPauseCard = false;
    _lastTime = 0;
    _lastHitCount = 0;
    _lastSkillDamageCount = 0;
    _comboBuffer.clear();
    _legendaryBanner = '';
    _legendaryBannerSec = 0;
    _syncAudioTrackersFromSnapshot();
    // Clears the run-end pause and restarts the level's biome track.
    AudioController.effectiveInstance.notifyRunRestarted(_biomeForLevel());
    _controller.repeat();
    setState(() {
      _snapshot = _engine.snapshot();
    });
  }

  /// Opens the stickman guide page. From the in-game hint button the run is
  /// frozen while the guide is open and resumes when it closes; from the
  /// pause card the game stays paused.
  Future<void> _openGuide() async {
    if (!_paused) {
      _paused = true;
      AudioController.effectiveInstance.pauseMusic();
      _controller.stop();
      setState(() {});
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const StickmanGuideScreen()),
    );
    if (!_showPauseCard) _resume();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;

        _engine.resize(width, height);

        return Scaffold(
          backgroundColor: Colors.black,
          body: SizedBox.expand(
            // The game surface rebuilds every animation frame (progress bars,
            // HUD pills, toggling controls). Feeding that churn into the
            // semantics tree each frame trips a framework assertion
            // (`!semantics.parentDataDirty`). Exclude the play-layer semantics
            // to keep the fast-changing widgets out of the semantics tree.
            // NOTE: Positioned children must stay direct Stack children, so the
            // ExcludeSemantics wraps the whole Stack rather than any overlay.
            child: ExcludeSemantics(
              child: Stack(
                children: [
                  Positioned.fill(
                    // Raw pointer listener (never competes with the tap /
                    // swipe / long-press recognizers below) feeding the
                    // gesture-mode touch trail.
                    child: Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: (e) => _addTrailPoint(e.localPosition),
                      onPointerMove: (e) => _addTrailPoint(e.localPosition),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _canTapToJump
                            ? _onJump
                            : (_canTapToSmash ? _onSmash : null),
                        onVerticalDragEnd: _gesturesActive
                            ? _onVerticalSwipe
                            : null,
                        onLongPressStart: _canRewindHold
                            ? (_) => _onRewindHold()
                            : null,
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: StickmanRunPainter(
                              snapshot: _snapshot,
                              level:
                                  _engine.snapshot().levelIndex ==
                                      _snapshot.levelIndex
                                  ? _engine.levels[_levelIndex - 1]
                                  : _engine.levels[(_snapshot.levelIndex - 1)
                                        .clamp(0, _engine.levels.length - 1)],
                              width: width,
                              height: height,
                              stickmanColor: Color(_settings.stickmanColor),
                              highContrast: _settings.highContrast,
                              sprites: _sprites,
                              spriteColors: _spriteColors,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Cyan line-shadow trail above the play field (gestures
                  // mode only; empty — and paint-skipped — otherwise).
                  Positioned.fill(
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _TouchTrailPainter(
                            points: _touchTrailActive
                                ? _touchTrail
                                : const [],
                            color: _touchTrailColor,
                            maxAgeSec: _touchTrailMaxAgeSec,
                          ),
                        ),
                      ),
                    ),
                  ),
                  _buildOverlay(),
                  _buildTopButtons(),
                  _buildLegendaryHud(width: width),
                  _buildSmashButton(width: width, height: height),
                  _buildJumpButton(width: width, height: height),
                  _buildCrawlButton(width: width, height: height),
                  _buildTutorialOverlay(width: width, height: height),
                  _buildPauseOverlay(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Pause + guide buttons, centered at the top. Visible only while running.
  Widget _buildTopButtons() {
    final isRunning = _snapshot.status == GameStatus.running;
    if (!isRunning || _paused || _cinematicActive)
      return const SizedBox.shrink();

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _TopCircleButton(
              icon: Icons.pause_rounded,
              tooltip: 'Pause',
              onTap: _pause,
            ),
            const SizedBox(width: 8),
            _TopCircleButton(
              icon: Icons.help_outline,
              tooltip: 'Stickman guide',
              onTap: _openGuide,
            ),
          ],
        ),
      ),
    );
  }

  /// Remaining seconds of the active duration window for [id] (0 when the
  /// skill is not currently running), used to keep READY IN pills from
  /// appearing while a skill's own duration is still on screen.
  double _activeLegendarySec(LegendarySkill id) {
    switch (id) {
      case LegendarySkill.autoStrike:
        return _snapshot.autoStrikeSec;
      case LegendarySkill.reverseRun:
        return _snapshot.reverseSec;
      case LegendarySkill.roadSweep:
        return _snapshot.roadSweepSec;
      case LegendarySkill.tempest:
        return _snapshot.tempestSec;
      case LegendarySkill.goldRush:
        return _snapshot.goldRushSec;
    }
  }

  /// Small top HUD showing the current legendary activation state: the
  Widget _buildLegendaryHud({required double width}) {
    // Never show legendary pills (duration banners or READY IN cooldowns)
    // once the run has ended — the overlay takes over the screen.
    if (_snapshot.status != GameStatus.running) return const SizedBox.shrink();

    final ownedReverse = _engine.owns(LegendarySkill.reverseRun);
    final showReverse = ownedReverse && _snapshot.reversing;
    final showAuto = _snapshot.autoStrikeSec > 0;
    final showTempest = _snapshot.tempestSec > 0;
    final showRoadSweep = _snapshot.roadSweepSec > 0;
    final showGoldRush = _snapshot.goldRushSec > 0;
    final showBanner = _legendaryBanner.isNotEmpty;

    // Cooldown pills for every owned legendary that is recharging.
    final cooldown = <Widget>[];
    for (final def in LegendaryDef.all) {
      if (!_engine.owns(def.id)) continue;
      // The cooldown pill only appears once the skill's own duration window
      // has finished, so the duration banner and READY IN never overlap.
      if (_activeLegendarySec(def.id) > 0) continue;
      final remaining = SkillController.instance.legendaryCooldownRemainingSec(
        def.id,
      );
      if (remaining <= 0) continue;
      cooldown.add(
        _hudPill(
          text:
              '${def.icon} ${def.name} READY IN ${remaining.toStringAsFixed(1)}s',
          color: const Color(0xFF9E9EA6),
        ),
      );
    }

    if (!showBanner &&
        !showReverse &&
        !showAuto &&
        !showTempest &&
        !showRoadSweep &&
        !showGoldRush &&
        cooldown.isEmpty) {
      return const SizedBox.shrink();
    }

    return Positioned(
      top: 52,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showBanner)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF3D0B22).withValues(alpha: 0.9),
                    border: Border.all(
                      color: const Color(0xFFFFD700),
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'LEGENDARY!',
                    style: TextStyle(
                      color: Color(0xFFFFD700),
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              if (showAuto ||
                  showTempest ||
                  showReverse ||
                  showRoadSweep ||
                  showGoldRush ||
                  cooldown.isNotEmpty)
                const SizedBox(height: 6),
              Builder(
                builder: (_) {
                  final parts = <Widget>[];
                  if (showAuto) {
                    parts.add(
                      _hudPill(
                        text:
                            '★ AUTO-STRIKE ${_snapshot.autoStrikeSec.toStringAsFixed(1)}s',
                        color: const Color(0xFFFFD700),
                      ),
                    );
                  }
                  if (showTempest) {
                    parts.add(
                      _hudPill(
                        text:
                            '⚡ TEMPEST ${_snapshot.tempestSec.toStringAsFixed(1)}s',
                        color: const Color(0xFF4DD8FF),
                      ),
                    );
                  }
                  if (showReverse) {
                    parts.add(
                      _hudPill(
                        text:
                            '⟲ TIME REWIND ${_snapshot.reverseSec.toStringAsFixed(1)}s',
                        color: const Color(0xFFFF8A5C),
                      ),
                    );
                  }
                  if (showRoadSweep) {
                    parts.add(
                      _hudPill(
                        text:
                            '☄ ROAD SWEEP ${_snapshot.roadSweepSec.toStringAsFixed(1)}s',
                        color: const Color(0xFFFF5C8A),
                      ),
                    );
                  }
                  if (showGoldRush) {
                    parts.add(
                      _hudPill(
                        text:
                            '◈ GOLD RUSH ${_snapshot.goldRushSec.toStringAsFixed(1)}s',
                        color: const Color(0xFFFFD700),
                      ),
                    );
                  }
                  parts.addAll(cooldown);
                  return Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    alignment: WrapAlignment.center,
                    children: parts,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hudPill({required String text, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF111318).withValues(alpha: 0.85),
        border: Border.all(color: color, width: 1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 12,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  /// Live first-run / replay tutorial coach-marks drawn over the real game
  /// controls. Hidden while paused or during the entrance cinematic.
  Widget _buildTutorialOverlay({
    required double width,
    required double height,
  }) {
    if (!_tutorialActive || _paused || _cinematicActive) {
      return const SizedBox.shrink();
    }
    if (_snapshot.status != GameStatus.running) return const SizedBox.shrink();
    if (_tutorialStepIndex < 0 ||
        _tutorialStepIndex >= LiveTutorialStep.values.length) {
      return const SizedBox.shrink();
    }
    return Positioned.fill(
      child: LiveTutorialOverlay(
        key: const ValueKey('live-tutorial-overlay'),
        step: LiveTutorialStep.values[_tutorialStepIndex],
        settings: _settings,
        screenSize: Size(width, height),
        replay: widget.tutorialReplay,
        onInfoNext: _onTutorialInfoNext,
        onFinish: _finishTutorial,
        onSkip: _skipTutorial,
      ),
    );
  }

  /// Full-screen pause card that blocks input while the game is paused.
  Widget _buildPauseOverlay() {
    if (!_showPauseCard || _confirmingRestart) {
      return const SizedBox.shrink();
    }

    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: Center(
          child: SingleChildScrollView(
            child: Container(
              width: min(340.0, MediaQuery.of(context).size.width - 32),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              decoration: BoxDecoration(
                color: Colors.black,
                border: Border.all(color: Colors.yellow, width: 2),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'PAUSED',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: Colors.yellow,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Take a breather',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _PauseActionButton(
                    label: 'RESUME',
                    icon: Icons.play_arrow_rounded,
                    onTap: _resume,
                  ),
                  const SizedBox(height: 10),
                  _PauseActionButton(
                    label: 'RESTART LEVEL',
                    icon: Icons.replay_rounded,
                    onTap: () => _confirmRestart(),
                  ),
                  const SizedBox(height: 10),
                  _PauseActionButton(
                    label: 'GUIDE',
                    icon: Icons.help_outline,
                    onTap: _openGuide,
                  ),
                  const SizedBox(height: 10),
                  _PauseActionButton(
                    label: 'SETTINGS',
                    icon: Icons.settings,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _PauseActionButton(
                    label: 'EXIT',
                    icon: Icons.exit_to_app_rounded,
                    red: true,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSmashIndicator({required double width, required double height}) {
    if (_snapshot.status != GameStatus.running) return const SizedBox.shrink();
    final isRunning = _snapshot.status == GameStatus.running;
    final canSmash = isRunning && _snapshot.smashCooldownSec <= 0;
    final ready = canSmash && !_paused;
    final fill = (1 - _snapshot.smashCooldownSec / 1.2).clamp(0.0, 1.0);

    // Position below the stickman on the ground (stable — doesn't follow
    // jumps). During AUTO-STRIKE it stays locked to its original position
    // instead of following the teleporting stickman.
    final stickmanX = _snapshot.autoStrikeSec > 0 && _autoStrikeIndicatorX != null
        ? _autoStrikeIndicatorX!
        : _snapshot.stickman.x;
    final groundY = height * 0.78;
    const indicatorWidth = 86.0;
    final left = (stickmanX - indicatorWidth / 2).clamp(
      4.0,
      width - indicatorWidth - 4.0,
    );
    final top = groundY + 8;

    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: Container(
          width: 86,
          padding: const EdgeInsets.fromLTRB(10, 5, 10, 7),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.55),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: ready
                  ? Colors.red.withOpacity(0.9)
                  : Colors.white.withOpacity(0.15),
              width: 1.5,
            ),
            boxShadow: ready
                ? [
                    BoxShadow(
                      color: Colors.red.withOpacity(0.5),
                      blurRadius: 16,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.sports_mma,
                size: 18,
                weight: 900,
                color: ready
                    ? Colors.redAccent
                    : Colors.white.withOpacity(0.45),
              ),
              const SizedBox(height: 3),
              SizedBox(
                width: 60,
                height: 4,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: isRunning ? fill : 1,
                    backgroundColor: Colors.white.withOpacity(0.1),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      ready ? Colors.redAccent : Colors.white.withOpacity(0.3),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildJumpButton({required double width, required double height}) {
    if (_settings.controlScheme == ControlScheme.gestures) {
      return const SizedBox.shrink();
    }
    if (_cinematicActive) return const SizedBox.shrink();
    if (_snapshot.status != GameStatus.running) return const SizedBox.shrink();
    final isRunning = _snapshot.status == GameStatus.running;
    final btn = 52.0 * _settings.jumpButtonScale;
    final left = (_settings.jumpButtonDx * width - btn / 2).clamp(
      0.0,
      width - btn,
    );
    final top = (_settings.jumpButtonDy * height - btn / 2).clamp(
      0.0,
      height - btn,
    );
    return Positioned(
      left: left,
      top: top,
      child: SizedBox(
        width: btn,
        height: btn,
        child: ElevatedButton(
          key: const ValueKey('jump-button'),
          onPressed: isRunning && !_paused ? _onJump : null,
          style: _circleBtnStyle(
            isRunning: isRunning,
            activeColor: Colors.yellow,
          ),
          child: Icon(
            Icons.arrow_upward,
            size: 28 * _settings.jumpButtonScale,
            weight: 900,
          ),
        ),
      ),
    );
  }

  Widget _buildCrawlButton({required double width, required double height}) {
    if (_settings.controlScheme == ControlScheme.gestures) {
      return const SizedBox.shrink();
    }
    if (_cinematicActive) return const SizedBox.shrink();
    if (_snapshot.status != GameStatus.running) return const SizedBox.shrink();
    final isRunning = _snapshot.status == GameStatus.running;
    final btn = 52.0 * _settings.crawlButtonScale;
    final left = (_settings.crawlButtonDx * width - btn / 2).clamp(
      0.0,
      width - btn,
    );
    final top = (_settings.crawlButtonDy * height - btn / 2).clamp(
      0.0,
      height - btn,
    );
    return Positioned(
      left: left,
      top: top,
      child: SizedBox(
        width: btn,
        height: btn,
        child: ElevatedButton(
          key: const ValueKey('crawl-button'),
          onPressed: isRunning && !_paused ? _onCrawl : null,
          style: _circleBtnStyle(
            isRunning: isRunning,
            activeColor: Colors.cyanAccent,
          ),
          child: Icon(
            Icons.subdirectory_arrow_left,
            size: 26 * _settings.crawlButtonScale,
            weight: 900,
          ),
        ),
      ),
    );
  }

  Widget _buildSmashButton({required double width, required double height}) {
    if (_cinematicActive) return const SizedBox.shrink();
    if (_snapshot.status != GameStatus.running) return const SizedBox.shrink();
    if (_settings.controlScheme == ControlScheme.gestures) {
      return _buildSmashIndicator(width: width, height: height);
    }
    final isRunning = _snapshot.status == GameStatus.running;
    final canSmash = isRunning && _snapshot.smashCooldownSec <= 0;
    final activeRed = const Color.fromARGB(255, 220, 50, 50);
    final glowRed = const Color.fromARGB(180, 255, 80, 80);
    final s = _settings.attackButtonScale;
    final sw = 64.0 * s;
    final sh = 72.0 * s;

    return Positioned(
      left: (_settings.attackButtonDx * width - sw / 2).clamp(0.0, width - sw),
      top: (_settings.attackButtonDy * height - sh / 2).clamp(0.0, height - sh),
      child: SizedBox(
        width: sw,
        height: sh,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Cooldown bar — thick, rounded, with glow when ready.
            SizedBox(
              width: 58 * s,
              height: 6 * s,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3 * s),
                child: LinearProgressIndicator(
                  value: isRunning ? (1 - _snapshot.smashCooldownSec / 1.2) : 1,
                  backgroundColor: Colors.white.withOpacity(0.08),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    canSmash ? glowRed : Colors.grey.withOpacity(0.5),
                  ),
                ),
              ),
            ),
            SizedBox(height: 4 * s),
            // Glowing outer ring.
            Container(
              width: 60 * s,
              height: 60 * s,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: canSmash
                    ? [
                        BoxShadow(
                          color: Colors.red.withOpacity(0.5),
                          blurRadius: 18,
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: ElevatedButton(
                key: const ValueKey('smash-button'),
                // Keep the button pressable during the smash cooldown so
                // legendary combos that start with repeated attacks (e.g.
                // GOLD RUSH: attack · attack · jump) can be entered without
                // waiting out the cooldown between presses.
                onPressed: isRunning && !_paused
                    ? () {
                        _onSmash();
                        if (_settings.vibrationsEnabled) {
                          vibrate(HapticIntensity.heavy);
                        }
                      }
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: canSmash
                      ? activeRed
                      : activeRed.withOpacity(0.15),
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white.withOpacity(0.3),
                  disabledBackgroundColor: activeRed.withOpacity(0.08),
                  shape: CircleBorder(
                    side: BorderSide(
                      color: canSmash
                          ? Colors.white.withOpacity(0.7)
                          : Colors.white.withOpacity(0.1),
                      width: 3 * s,
                    ),
                  ),
                  elevation: canSmash ? 12 : 2,
                  shadowColor: Colors.redAccent.withOpacity(0.6),
                  padding: EdgeInsets.zero,
                ),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..rotateZ(pi / 4)
                    ..scale(-1.0, 1.0, 1.0),
                  child: Icon(
                    Icons.sports_mma,
                    size: 30 * s,
                    weight: 900,
                    color: canSmash
                        ? Colors.white
                        : Colors.white.withOpacity(0.3),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  ButtonStyle _circleBtnStyle({
    required bool isRunning,
    required Color activeColor,
  }) {
    final disabled = activeColor.withOpacity(0.3);
    return ElevatedButton.styleFrom(
      backgroundColor: isRunning ? activeColor : disabled,
      foregroundColor: Colors.black,
      disabledForegroundColor: Colors.black.withOpacity(0.3),
      disabledBackgroundColor: disabled,
      shape: const CircleBorder(),
      elevation: 6,
      padding: EdgeInsets.zero,
    );
  }

  Widget _buildOverlay() {
    final isReady = _snapshot.status == GameStatus.ready;
    final isRunning = _snapshot.status == GameStatus.running;
    final isOver = _snapshot.status == GameStatus.gameOver;
    final isComplete = _snapshot.status == GameStatus.levelComplete;

    if (isRunning) return const SizedBox.shrink();

    // Fatal-hit cinematic beat: keep the world (camera shake + red flash)
    // visible for the kick's duration, then fade the modal in. A transparent
    // tap barrier blocks input so the run can't restart mid-beat (a tap would
    // otherwise call startRunning via _onJump).
    final revealProgress = isOver
        ? ((_gameOverRevealSec - _gameOverRevealDelaySec) /
                  _gameOverRevealFadeSec)
              .clamp(0.0, 1.0)
        : 1.0;
    if (isOver && revealProgress <= 0) {
      return Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
        ),
      );
    }

    final title = isReady
        ? 'STICKMAN RUN'
        : isOver
        ? 'GAME OVER'
        : 'LEVEL COMPLETE';

    final flicker =
        0.55 +
        0.45 *
            sin(
              (_controller.lastElapsedDuration?.inMicroseconds.toDouble() ??
                      0) /
                  1e6 *
                  7,
            );

    final subtitle = isReady
        ? 'TAP TO START'
        : isOver
        ? 'Score: ${_snapshot.score} • Coins: ${_snapshot.coins}'
        : 'Nice! Score: ${_snapshot.score} • Coins: ${_snapshot.coins}';

    return Positioned.fill(
      child: Opacity(
        opacity: revealProgress,
        child: Stack(
          fit: StackFit.expand,
          children: [
          // Cinematic dusk backdrop behind the overlay.
          CustomPaint(
            painter: MenuBackdropPainter(
              levelCount: _levelIndex,
              timeNow: () =>
                  (_controller.lastElapsedDuration?.inMicroseconds.toDouble() ??
                      0) /
                  1e6,
              repaint: _controller,
            ),
          ),
          // Letterbox bars (cinematic frame).
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 16,
            child: ColoredBox(color: Colors.black),
          ),
          const Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: 16,
            child: ColoredBox(color: Colors.black),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _canTapToJump ? _onJump : null,
                    child: Center(
                      child: SizedBox(
                        width: min(
                          340.0,
                          MediaQuery.of(context).size.width - 32,
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            // The main overlay card.
                            GestureDetector(
                              onTap: _canTapToJump ? _onJump : null,
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.6),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.9),
                                    width: 3,
                                  ),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: SingleChildScrollView(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const SizedBox(height: 10),
                                      Text(
                                        title,
                                        style: TextStyle(
                                          fontSize: 32,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.white,
                                          letterSpacing: 1,
                                          shadows: [
                                            const Shadow(
                                              color: Colors.black,
                                              blurRadius: 8,
                                            ),
                                            Shadow(
                                              color: isReady
                                                  ? Colors.yellowAccent
                                                  : Colors.redAccent,
                                              blurRadius: 18,
                                            ),
                                          ],
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        subtitle,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white.withOpacity(
                                            isReady ? flicker : 1.0,
                                          ),
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 14),
                                      if (!isReady)
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.white
                                                .withOpacity(0.9),
                                            foregroundColor: Colors.black,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 20,
                                              vertical: 12,
                                            ),
                                          ),
                                          onPressed: () {
                                            _engine.start(
                                              levelIndex: _levelIndex,
                                            );
                                            _engine.startRunning();
                                            _engine.triggerCinematic();
                                            // Restart music + re-baseline the
                                            // audio trackers for the new run.
                                            AudioController.effectiveInstance
                                                .notifyRunRestarted(
                                                    _biomeForLevel());
                                            setState(() {
                                              _snapshot = _engine.snapshot();
                                            });
                                          },
                                          child: const Text(
                                            'RETRY LEVEL',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        ),
                                      if (isReady)
                                        _StartRunButton(
                                          enabled:
                                              _runSpritesReady ||
                                              _spriteLoadDone,
                                          onStart: () {
                                            _engine.startRunning();
                                            _engine.jump();
                                            _engine.tick(1 / 60.0);
                                            _engine.triggerCinematic();
                                            AudioController
                                                .effectiveInstance
                                                .play(SoundEffect.jump);
                                            if (_settings.vibrationsEnabled) {
                                              vibrate(HapticIntensity.heavy);
                                            }
                                            setState(() {
                                              _snapshot = _engine.snapshot();
                                            });
                                          },
                                        ),
                                      // EXIT button.
                                      Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: ElevatedButton.icon(
                                          icon: const Icon(
                                            Icons.exit_to_app,
                                            color: Colors.black,
                                          ),
                                          onPressed: () =>
                                              Navigator.of(context).pop(),
                                          label: const Text(
                                            'EXIT',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                const Color.fromARGB(
                                                  255,
                                                  230,
                                                  70,
                                                  70,
                                                ),
                                            foregroundColor: Colors.black,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              side: const BorderSide(
                                                color: Colors.white,
                                                width: 2,
                                              ),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 22,
                                              vertical: 10,
                                            ),
                                            elevation: 6,
                                            shadowColor: Colors.redAccent
                                                .withOpacity(0.5),
                                          ),
                                        ),
                                      ),
                                      if (isComplete)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 10,
                                          ),
                                          child: Text(
                                            'Tap to start the next run (same level for now)',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.white.withOpacity(
                                                0.85,
                                              ),
                                              fontWeight: FontWeight.w700,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
        ),
      ),
    );
  }
}

class _TopCircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _TopCircleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 1.5),
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

/// START RUN lobby button. Stays in a disabled LOADING state until the hero
/// run-cycle sprites are decoded, so the opening jump always plays in
/// sprites and never falls back to the hand-drawn body.
class _StartRunButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onStart;

  const _StartRunButton({required this.enabled, required this.onStart});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.white.withOpacity(0.9),
        foregroundColor: Colors.black,
        disabledBackgroundColor: Colors.white.withOpacity(0.25),
        disabledForegroundColor: Colors.black.withOpacity(0.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
      onPressed: enabled ? onStart : null,
      child: Text(
        enabled ? 'START RUN' : 'LOADING...',
        style: const TextStyle(fontWeight: FontWeight.w900),
      ),
    );
  }
}

/// Soft smooth trail for GESTURES mode: recent touch samples joined into one
/// midpoint-smoothed curve (no pointed joints) with a blurred glow under a
/// thin bright core, fading out with age. Repaints every game frame via the
/// parent rebuild; an empty point list paints nothing.
class _TouchTrailPainter extends CustomPainter {
  final List<(Offset pos, double ageSec)> points;
  final Color color;
  final double maxAgeSec;

  const _TouchTrailPainter({
    required this.points,
    required this.color,
    required this.maxAgeSec,
  });

  /// Single smooth path through the samples (quadratic smoothing via
  /// segment midpoints, so fast swipes never look pointed).
  Path _smoothPath() {
    final path = Path()..moveTo(points.first.$1.dx, points.first.$1.dy);
    for (var i = 1; i < points.length; i++) {
      final prev = points[i - 1].$1;
      final curr = points[i].$1;
      final mid = Offset((prev.dx + curr.dx) / 2, (prev.dy + curr.dy) / 2);
      if (i == 1) {
        path.lineTo(mid.dx, mid.dy);
      } else {
        path.quadraticBezierTo(prev.dx, prev.dy, mid.dx, mid.dy);
      }
      if (i == points.length - 1) {
        path.lineTo(curr.dx, curr.dy);
      }
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final headFade =
        (1 - points.last.$2 / maxAgeSec).clamp(0.0, 1.0);
    if (headFade <= 0.01) return;
    if (points.length == 1) {
      canvas.drawCircle(
        points.first.$1,
        3.0 * headFade + 1.0,
        Paint()
          ..color = color.withValues(alpha: 0.5 * headFade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0),
      );
      return;
    }
    final path = _smoothPath();
    // Wide faint halo for softness.
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 7.0
        ..color = color.withValues(alpha: 0.10 * headFade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
    );
    // Thin bright core.
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2.5
        ..color = color.withValues(alpha: 0.55 * headFade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0),
    );
    // Soft fingertip dot on the newest sample.
    canvas.drawCircle(
      points.last.$1,
      3.0 * headFade + 1.0,
      Paint()
        ..color = color.withValues(alpha: 0.6 * headFade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0),
    );
  }

  @override
  bool shouldRepaint(covariant _TouchTrailPainter oldDelegate) {
    // The point list is mutated in place every frame (samples age out while
    // the List instance stays identical), so identity comparison would
    // freeze the trail forever. Repaint whenever the parent rebuilds — the
    // layer is tiny and the game repaints every frame anyway.
    return true;
  }
}

class _PauseActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool red;
  final VoidCallback onTap;

  const _PauseActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.red = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: ElevatedButton.icon(
        icon: Icon(icon, size: 20),
        onPressed: onTap,
        label: Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            letterSpacing: 0.8,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: red
              ? const Color.fromARGB(255, 230, 70, 70)
              : Colors.yellow,
          foregroundColor: Colors.black,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: red ? Colors.white : Colors.yellow,
              width: 2,
            ),
          ),
          elevation: 4,
        ),
      ),
    );
  }
}
