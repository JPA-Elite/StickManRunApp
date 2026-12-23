import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../engine/entities.dart';
import '../engine/level_config.dart' as lc;
import '../engine/stickman_run_engine.dart';

/// Icon shown on the leading chip of each HUD leaderboard plate.
enum BadgeIcon { star, coin }

class StickmanRunPainter extends CustomPainter {
  final StickmanRunSnapshot snapshot;
  final lc.LevelConfig level;
  final double width;
  final double height;
  final Color stickmanColor;
  final bool highContrast;
  final Map<String, ui.Image> sprites;
  final Map<String, Color> spriteColors;

  /// When false the top HUD plates, life bar and combo plaque are omitted.
  /// Used by preview thumbnails/demos that should focus on the action.
  final bool showHud;

  /// When false the level title + distance readout are omitted (previews).
  final bool showLevelLabel;

  StickmanRunPainter({
    super.repaint,
    required this.snapshot,
    required this.level,
    required this.width,
    required this.height,
    this.stickmanColor = Colors.white,
    this.highContrast = false,
    this.sprites = const {},
    this.spriteColors = const {},
    this.showHud = true,
    this.showLevelLabel = true,
  });

  /// Run sprite sizing: the sheet figures are near-square, so at the full
  /// stickman height they render far wider than the slim hand-drawn runner.
  /// Scale the sprite down and squeeze it slightly so it reads as the same
  /// lean character instead of a large, bulky one.
  static const double _runSpriteScale = 0.85;
  static const double _runSpriteWidthFactor = 0.78;

  /// Punch-sequence sprite sizing: the attack sheet's figures are drawn ~27%
  /// smaller than the run sheet's, so the sprite is scaled up ([_attackSpriteScale]
  /// > 1) until the body matches the run figure's size, keeping the character
  /// consistent when a smash swaps the run cycle for the punch animation. The
  /// width factor keeps it just as lean as the run sprite.
  static const double _attackSpriteScale = 1.16;
  static const double _attackSpriteWidthFactor = 0.78;

  /// Crawl slide sprite sizing: the slide sheet's figures are drawn small, so
  /// the sprite is scaled up so the upright end frame matches the run body;
  /// the crouched start frames then render at the natural duck height. The
  /// width factor keeps the character as lean as the run sprite.
  static const double _crawlSpriteScale = 1.58;
  static const double _crawlSpriteWidthFactor = 0.63;

  /// Duration of the crawl slide (matches the engine's crawl duration).
  static const double _crawlDurationSec = 0.8;

  /// How much to sink the stickman's feet below its resting Y so it reads as
  /// planted on the road. A tiny fraction of the body height, applied only at
  /// draw time (physics/collision are untouched).
  static const double _groundContactSinkFrac = 0.02;

  /// Duration of the smash punch window (matches the engine's smash duration).
  /// Fast enough to feel snappy while every pose in the 8-frame punch
  /// sequence stays readable; the obstacle hit itself lands instantly.
  static const double _smashWindowSec = 0.7;

  /// Duration of the cinematic theme-change transition (matches the engine).
  static const double _themeTransitionDurationSec = 1.4;

  /// Latest punching fist position + strength, used by the smash FX.
  Offset? _punchFist;
  double _punchStrength = 0;

  /// Shoulder (trail start) of the current punch, used by the comet trail.
  Offset? _punchOrigin;

  /// Progress (0..1) through the smash window, used by the smash FX to time
  /// the punch pop, fade and sparks.
  double _punchProgress = 0;

  /// The five themed levels used by the RANDOM/endless palette cycling.
  static final List<lc.LevelConfig> _cycleThemes = lc.LevelConfig.all()
      .where((l) => l.levelIndex >= 1 && l.levelIndex <= 5)
      .toList();

  /// Visuals for a specific cycled theme index (RANDOM borrows one of the five
  /// level palettes keyed by [idx]; normal levels always use their own).
  lc.LevelVisuals _visualsFor(int idx) {
    if (level.levelIndex == 6) {
      return _cycleThemes[idx.clamp(0, _cycleThemes.length - 1)].visuals;
    }
    return level.visuals;
  }

  /// Seed index that mirrors a given theme (used for deterministic layouts and
  /// per-theme accent colors). For RANDOM this maps the cycled palette to the
  /// corresponding level index so existing per-level branch logic works.
  int _seedIndexFor(int idx) {
    if (level.levelIndex == 6) {
      return _cycleThemes[0].levelIndex + idx.clamp(0, _cycleThemes.length - 1);
    }
    return level.levelIndex;
  }

  /// Visuals that should actually be drawn this frame.
  lc.LevelVisuals get _activeVisuals => _visualsFor(snapshot.randomThemeIndex);

  /// Seed index mirroring the active theme.
  int get _themeSeedIndex => _seedIndexFor(snapshot.randomThemeIndex);

  @override
  void paint(Canvas canvas, Size size) {
    // NOTE: no screen shake on smash — the punch impact plays steady while
    // damage, game-over and sweep kicks keep their own shakes below.

    // Shake + red vignette while the stickman is taking damage.
    if (snapshot.damageFlashSec > 0) {
      final p = (snapshot.damageFlashSec / 0.35).clamp(0.0, 1.0);
      final t = snapshot.timeSec * 90.0;
      canvas.translate(sin(t) * p * 5.0, cos(t * 0.7) * p * 3.0);
    }

    // Fatal-hit camera kick: a sharper shake on the killing blow so the
    // death moment lands with impact before the overlay takes over.
    if (snapshot.gameOverKickSec > 0) {
      final p =
          (snapshot.gameOverKickSec / StickmanRunEngine.gameOverKickDurationSec)
              .clamp(0.0, 1.0);
      final t = snapshot.timeSec * 110.0;
      canvas.translate(sin(t) * p * 12.0, cos(t * 0.8) * p * 7.0);
    }

    // Camera kick from ROAD SWEEP blade launches and impact shatters.
    if (snapshot.sweepShakeSec > 0) {
      final p = (snapshot.sweepShakeSec / 0.16).clamp(0.0, 1.0);
      final t = snapshot.timeSec * 140.0;
      canvas.translate(sin(t) * p * 7.0, cos(t * 1.3) * p * 4.0);
    }

    // Smash hit camera shake: small on a hit, stronger on a kill or
    // legendary hit. Strength fades with the timer.
    if (snapshot.hitShakeSec > 0 && snapshot.hitShakePower > 0) {
      final t = snapshot.timeSec * 130.0;
      canvas.translate(
        sin(t) * snapshot.hitShakePower * 5.5,
        cos(t * 1.3) * snapshot.hitShakePower * 3.5,
      );
    }

    final groundY = height * 0.78;

    // Background.
    _fillBackground(canvas);

    // Ground band — one cinematic asphalt road used by every level.
    final roadRect = Rect.fromLTWH(0, groundY, width, height - groundY);
    final groundPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF333333), Color(0xFF161616)],
      ).createShader(roadRect);
    canvas.drawRect(roadRect, groundPaint);

    // Center road marking (dashed, real-road style).
    final dashPaint = Paint()
      ..color = const Color(0xFFFFCF4D).withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;

    final yLine = groundY + 28;

    const dashLen = 26.0;
    const gapLen = 26.0;
    const period = dashLen + gapLen;

    // Animate dashes with distance so it feels like the ground is moving.
    final shift = (snapshot.distanceMeters * 100.0) % period;

    for (double x = -period; x < width + period; x += period) {
      final startX = x - shift;
      canvas.drawLine(
        Offset(startX, yLine),
        Offset(startX + dashLen, yLine),
        dashPaint,
      );
    }

    if (showLevelLabel) _drawLevelLabel(canvas);

    // Order: background obstacles first, then foreground. Two passes avoid a
    // per-frame list copy and sort.
    final obstacles = snapshot.obstacles;
    for (final o in obstacles) {
      if (!o.foreground) _drawObstacle(canvas, o);
    }
    for (final o in obstacles) {
      if (o.foreground) _drawObstacle(canvas, o);
    }

    // Coins.
    for (final c in snapshot.coinsOnTrack) {
      _drawCoin(canvas, c);
    }

    // Power-ups.
    for (final p in snapshot.powerUps) {
      _drawPowerUp(canvas, p);
    }

    // Smash debris particles.
    _drawSmashDebris(canvas);

    // Cinematic bursts where obstacles broke.
    _drawObstacleDeaths(canvas);

    // Floating score popups.
    _drawSmashScorePopups(canvas);

    // ROAD SWEEP fire rain + TEMPEST lightning strikes + impact explosions.
    _drawSweepFireballs(canvas);
    _drawTempestZaps(canvas);
    _drawSweepShockwaves(canvas);

    // AUTO-STRIKE teleport: while the leap is in flight the body is hidden and a
    // blazing streak paints the crossing — vanish ring, speed lines and trailing
    // ghosts hug the flying path; the solid figure reappears at the landing spot.
    final tp = snapshot.autoStrikeLeapProgress;
    final isTeleporting = tp > 0.01 && tp < 1.0;
    if (isTeleporting) {
      _drawStrikeTeleportTrail(canvas);
    }

    // Stickman. During post-hit invulnerability the body fades in and out
    // (flicker) to communicate the grace window. During TIME REWIND it gets a
    // cinematic temporal fade instead: a slow, dreamy pulse with a cool cyan
    // tint matching the rewind shockwave.
    if (snapshot.damageGraceSec > 0) {
      final flickerAlpha =
          0.25 + 0.6 * (0.5 + 0.5 * sin(snapshot.timeSec * 24));
      // Generous clip region that also covers the power-up aura + countdown
      // badges above the head, so the flicker never cuts them in half.
      final stickmanW = _stickmanWidthPx();
      final stickmanH = _stickmanHeightPx();
      final reach = stickmanH * 1.4;
      final flickerRect = Rect.fromLTWH(
        snapshot.stickman.x - stickmanW * 0.5 - reach,
        snapshot.stickman.y - reach,
        stickmanW + reach * 2,
        reach + stickmanH * 0.2,
      );
      canvas.saveLayer(
        flickerRect,
        Paint()..color = Colors.white.withValues(alpha: flickerAlpha),
      );
      _drawStickman(canvas, snapshot.stickman);
      canvas.restore();
    } else if (snapshot.reversing) {
      final stickmanW = _stickmanWidthPx();
      final stickmanH = _stickmanHeightPx();
      final reach = stickmanH * 1.4;
      final fadeRect = Rect.fromLTWH(
        snapshot.stickman.x - stickmanW * 0.5 - reach,
        snapshot.stickman.y - reach,
        stickmanW + reach * 2,
        reach + stickmanH * 0.2,
      );
      final pulse = 0.45 + 0.4 * (0.5 + 0.5 * sin(snapshot.timeSec * 5));
      canvas.saveLayer(
        fadeRect,
        Paint()..color = const Color(0xFF00E5FF).withValues(alpha: pulse),
      );
      _drawStickman(canvas, snapshot.stickman);
      canvas.restore();
    } else {
      _drawStickman(canvas, snapshot.stickman);
    }

    // Smash strike FX (shock rings, comic burst, slash arc, trail, sparks).
    if (snapshot.smashActive) {
      _drawSmashFx(canvas);
    }

    // Obstacle health bars + hit reactions stay on top of the smash burst so
    // the damage number and remaining health are always readable.
    for (final o in snapshot.obstacles) {
      _drawObstacleHealthBar(canvas, o);
    }
    _drawHitFx(canvas);

    // HUD ornaments (top-right).
    // Hide HUD when the overlay is showing (ready/game-over/level-complete)
    // to prevent SCORE/COINS from overlapping the overlay card.
    if (showHud &&
        snapshot.status == GameStatus.running &&
        snapshot.entranceCinematicSec <= 0) {
      _drawHud(canvas, groundY: groundY);
      _drawLifeBar(canvas, groundY: groundY);
      if (snapshot.combo > 1) _drawCombo(canvas, groundY: groundY);
    }

    // Red flash overlay while taking damage — brighter and stronger on the
    // fatal hit, so the kill reads clearly through the camera kick.
    final fatalFlash = snapshot.gameOverKickSec > 0
        ? (snapshot.gameOverKickSec / StickmanRunEngine.gameOverKickDurationSec)
              .clamp(0.0, 1.0)
        : 0.0;
    if (snapshot.damageFlashSec > 0 || fatalFlash > 0) {
      final alpha = max(
        snapshot.damageFlashSec / 0.35,
        fatalFlash,
      ).clamp(0.0, 1.0);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, width, height),
        Paint()..color = Colors.red.withValues(alpha: alpha * 0.22),
      );
    }

    // Green flash overlay while collecting a heal power-up.
    if (snapshot.healFlashSec > 0) {
      final alpha = (snapshot.healFlashSec / 0.45).clamp(0.0, 1.0);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, width, height),
        Paint()..color = Colors.greenAccent.withValues(alpha: alpha * 0.16),
      );
    }

    // Cinematic theme-change transition: soft bloom + incoming theme banner.
    if (snapshot.themeTransitionSec > 0) {
      _drawThemeTransition(canvas);
    }

    // GOLD RUSH activation cinematic splash: golden bloom, expanding coin
    // rings/sparks and a GOLD RUSH headline that flashes in and fades out.
    if (snapshot.goldRushSplashSec > 0) {
      _drawGoldRushSplash(canvas);
    }
  }

  /// Cinematic splash when GOLD RUSH activates: a golden bloom pulse, coin
  /// sparks radiating from center and a big GOLD RUSH headline that flashes
  /// in fast, then fades out.
  void _drawGoldRushSplash(Canvas canvas) {
    final total = StickmanRunEngine.goldRushSplashDurationSec;
    final p = (1 - snapshot.goldRushSplashSec / total).clamp(0.0, 1.0);
    // Fast attack (peak at 20% in), slow fade-out.
    final strength = p < 0.2 ? p / 0.2 : ((1 - p) / 0.8).clamp(0.0, 1.0);
    if (strength <= 0.01) return;

    final center = Offset(width / 2, height * 0.42);

    // Golden radial bloom.
    final bloomRect = Rect.fromCircle(
      center: center,
      radius: max(width, height) * 0.8,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, height),
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFD700).withValues(alpha: 0.5 * strength),
            const Color(0xFFFF8A00).withValues(alpha: 0.16 * strength),
            Colors.transparent,
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(bloomRect),
    );

    // Expanding gold rings from the center (shockwave feel).
    final reach = max(width, height) * 0.55;
    canvas.drawCircle(
      center,
      40 + p * reach,
      Paint()
        ..color = const Color(0xFFFFD700).withValues(alpha: 0.6 * strength)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 + 4 * (1 - strength),
    );
    canvas.drawCircle(
      center,
      20 + p * reach * 0.7,
      Paint()
        ..color = const Color(0xFFFFBF00).withValues(alpha: 0.35 * strength)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Coin sparks radiating outward.
    for (var i = 0; i < 14; i++) {
      final a = i / 14.0 * 2 * pi;
      final dist = p * reach * (0.75 + 0.25 * ((i * 37) % 10) / 10);
      canvas.drawCircle(
        Offset(center.dx + cos(a) * dist, center.dy + sin(a) * dist * 0.6),
        2.5 + 2.5 * (1 - p),
        Paint()..color = const Color(0xFFFFBF00).withValues(alpha: strength),
      );
    }

    // Headline.
    final tp = TextPainter(
      text: TextSpan(
        text: 'GOLD RUSH',
        style: TextStyle(
          fontSize: 38,
          fontWeight: FontWeight.w900,
          letterSpacing: 6,
          color: Colors.white.withValues(alpha: strength),
          shadows: [
            Shadow(
              color: const Color(0xFFFFD700).withValues(alpha: 0.9 * strength),
              blurRadius: 30,
              offset: Offset.zero,
            ),
            Shadow(
              color: const Color(0xFFFF8A00).withValues(alpha: 0.95 * strength),
              blurRadius: 10,
              offset: Offset.zero,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(
        (width - tp.width) / 2,
        height * 0.40 - (1 - strength) * 20 - tp.height / 2,
      ),
    );
  }

  void _drawThemeTransition(Canvas canvas) {
    final p = (1 - snapshot.themeTransitionSec / _themeTransitionDurationSec)
        .clamp(0.0, 1.0);
    // Pulse 0 → peak (midpoint) → 0.
    final strength = sin(p * pi).clamp(0.0, 1.0);
    if (strength <= 0.01) return;

    // Soft radial bloom centered slightly above the road.
    final bloomRect = Rect.fromCircle(
      center: Offset(width / 2, height * 0.4),
      radius: max(width, height) * 0.75,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, height),
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.5 * strength),
            Colors.white.withValues(alpha: 0.12 * strength),
            Colors.transparent,
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(bloomRect),
    );

    // Incoming theme name fading in center-screen with a gentle lift.
    final name = _visualsFor(snapshot.randomThemeIndex).name;
    final accentBase = _flutterColor(
      _visualsFor(snapshot.randomThemeIndex).topColor,
    );
    final hsl = HSLColor.fromColor(accentBase);
    final accent = hsl
        .withLightness((hsl.lightness * 0.55 + 0.6).clamp(0.0, 1.0))
        .withSaturation(0.85)
        .toColor();
    final t = strength;
    final tp = TextPainter(
      text: TextSpan(
        text: name,
        style: TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w900,
          letterSpacing: 6,
          color: Colors.white.withValues(alpha: t),
          shadows: [
            Shadow(
              color: accent.withValues(alpha: 0.8 * t),
              blurRadius: 26,
              offset: Offset.zero,
            ),
            Shadow(
              color: accent.withValues(alpha: 0.95 * t),
              blurRadius: 9,
              offset: Offset.zero,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(
        (width - tp.width) / 2,
        height * 0.38 - (1 - t) * 14 - tp.height / 2,
      ),
    );
  }

  void _fillBackground(Canvas canvas) {
    // Endless/RANDOM cinematic theme rotation: crossfade the outgoing theme
    // backdrop out while the incoming theme fades in.
    if (level.levelIndex == 6 && snapshot.themeTransitionSec > 0) {
      final p = 1 - snapshot.themeTransitionSec / _themeTransitionDurationSec;
      if (snapshot.randomThemeIndexPrev != snapshot.randomThemeIndex) {
        _drawBackdrop(
          canvas,
          _seedIndexFor(snapshot.randomThemeIndexPrev),
          opacity: 1 - p,
        );
      }
      _drawBackdrop(
        canvas,
        _seedIndexFor(snapshot.randomThemeIndex),
        opacity: p,
      );
      return;
    }

    _drawBackdrop(canvas, _themeSeedIndex);
  }

  void _drawBackdrop(Canvas canvas, int seedIndex, {double opacity = 1.0}) {
    final visuals = _visualsFor(_seedIndexToTheme(seedIndex));
    final top = _flutterColor(visuals.topColor);
    final bottom = _flutterColor(visuals.bottomColor);

    // Theme scenery images used as the sky/backdrop.
    final backdropAsset = switch (seedIndex) {
      1 => 'assets/images/forest_background.png',
      2 => 'assets/images/desert_background.png',
      3 => 'assets/images/nightcity_background.png',
      4 => 'assets/images/darkcave_background.png',
      5 => 'assets/images/volcano_background.png',
      _ => null,
    };
    if (backdropAsset != null) {
      final backdrop = sprites[backdropAsset];
      if (backdrop != null) {
        final dstH = height * 0.78;
        final iw = backdrop.width.toDouble();
        final ih = backdrop.height.toDouble();
        final scale = max(width / iw, dstH / ih);
        final sw = width / scale;
        final sh = dstH / scale;
        final src = Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh);
        canvas.drawImageRect(
          backdrop,
          src,
          Rect.fromLTWH(0, 0, width, dstH),
          Paint()
            ..filterQuality = FilterQuality.medium
            ..color = Colors.white.withValues(alpha: 0.85 * opacity),
        );
        return;
      }
    }

    // Solid two-tone bands for “brutalist cartoon” vibe (no gradients).
    final topRect = Rect.fromLTWH(0, 0, width, height * 0.58);
    final bottomRect = Rect.fromLTWH(0, height * 0.58, width, height * 0.42);

    final topPaint = Paint()..color = top.withValues(alpha: opacity);
    final bottomPaint = Paint()..color = bottom.withValues(alpha: opacity);

    canvas.drawRect(topRect, topPaint);
    canvas.drawRect(bottomRect, bottomPaint);
  }

  /// Converts a [seedIndex] (1..5) back into a cycled theme index (0..4) for
  /// [RANDOM] lookups, or returns the raw index for normal levels.
  int _seedIndexToTheme(int seedIndex) {
    if (level.levelIndex == 6) {
      final base = _cycleThemes[0].levelIndex;
      final theme = seedIndex - base;
      return theme.clamp(0, _cycleThemes.length - 1);
    }
    return seedIndex;
  }

  void _drawVillageScene(
    Canvas canvas,
    double topY,
    double groundY, {
    required double scrollX,
  }) {
    // Deterministic layout per level.
    final rng = Random(_themeSeedIndex * 7777);

    // We avoid per-object modulo wrapping (which causes visible “popping/flicker”).
    // Instead we tile the scene twice (offset + span) so there is always a copy
    // covering the viewport while shift wraps.
    //
    // Far layer (smaller, further)
    final farCount = 18;
    final farSpan = width + 220;
    final farSpacing = farSpan / farCount;
    final farSpeed = 1.0;

    final farShift = (scrollX * farSpeed) % farSpan;

    for (int i = 0; i < farCount; i++) {
      final baseX = (i * farSpacing + rng.nextDouble() * 30) % farSpan;

      // Smaller/fainter so it doesn't intrude into the obstacle band.
      final size = 0.45 + rng.nextDouble() * 0.25;
      final y = groundY - (70 + rng.nextDouble() * 22) * size;

      final x1 = baseX - farShift - 110;
      final x2 = x1 + farSpan;

      if (x1 > -60 && x1 < width + 60) {
        _drawTree(
          canvas,
          Offset(x1, y),
          leafFill: const Color.fromARGB(255, 8, 92, 20),
          trunkFill: const Color.fromARGB(255, 62, 34, 0),
          scale: size,
          outlineAlpha: 0.9,
        );
      }
      if (x2 > -60 && x2 < width + 60) {
        _drawTree(
          canvas,
          Offset(x2, y),
          leafFill: const Color.fromARGB(255, 8, 92, 20),
          trunkFill: const Color.fromARGB(255, 62, 34, 0),
          scale: size,
          outlineAlpha: 0.9,
        );
      }
    }

    // Near layer (smaller + houses, but much fainter so obstacles stay readable)
    final nearCount = 12;
    final nearSpan = width + 240;
    final nearSpacing = nearSpan / nearCount;
    final nearSpeed = 1.15;

    final nearShift = (scrollX * nearSpeed) % nearSpan;

    for (int i = 0; i < nearCount; i++) {
      final baseX = (i * nearSpacing + rng.nextDouble() * 40) % nearSpan;

      // Smaller, so roofs/windows don't compete with obstacle silhouettes.
      final size = 0.55 + rng.nextDouble() * 0.22;

      // Push the whole layer upward.
      final y = groundY - (95 + rng.nextDouble() * 38) * size;

      // Mix: fewer items become houses.
      final isHouse = rng.nextDouble() < 0.25;

      final x1 = baseX - nearShift - 120;
      final x2 = x1 + nearSpan;

      if (isHouse) {
        final w = 34 + rng.nextDouble() * 18;
        final h = 26 + rng.nextDouble() * 18;

        if (x1 > -60 && x1 < width + 60) {
          _drawHouse(
            canvas,
            topLeft: Offset(x1, y),
            widthPx: w * size,
            heightPx: h * size,
            fill: const Color.fromARGB(255, 220, 220, 220),
            roof: const Color.fromARGB(255, 70, 70, 70),
            outline: Paint()
              ..color = Colors.black.withOpacity(0.95)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
            window: Colors.black.withOpacity(0.25),
          );
        }
        if (x2 > -60 && x2 < width + 60) {
          _drawHouse(
            canvas,
            topLeft: Offset(x2, y),
            widthPx: w * size,
            heightPx: h * size,
            fill: const Color.fromARGB(38, 220, 220, 220),
            roof: const Color.fromARGB(80, 70, 70, 70),
            outline: Paint()
              ..color = Colors.black.withOpacity(0.14)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.0,
            window: Colors.black.withOpacity(0.08),
          );
        }
      } else {
        if (x1 > -60 && x1 < width + 60) {
          _drawTree(
            canvas,
            Offset(x1, y),
            leafFill: const Color.fromARGB(70, 8, 112, 26),
            trunkFill: const Color.fromARGB(70, 86, 46, 0),
            scale: size,
            outlineAlpha: 0.4,
          );
        }
        if (x2 > -60 && x2 < width + 60) {
          _drawTree(
            canvas,
            Offset(x2, y),
            leafFill: const Color.fromARGB(255, 8, 112, 26),
            trunkFill: const Color.fromARGB(255, 86, 46, 0),
            scale: size,
            outlineAlpha: 1.0,
          );
        }
      }
    }
  }

  void _drawTree(
    Canvas canvas,
    Offset baseTopLeft, {
    required Color leafFill,
    required Color trunkFill,
    required double scale,
    required double outlineAlpha,
  }) {
    final outline = Paint()
      ..color = Colors.black.withOpacity(outlineAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    final trunkW = 10 * scale;
    final trunkH = 30 * scale;

    final trunkRect = Rect.fromLTWH(
      baseTopLeft.dx + 6 * scale,
      baseTopLeft.dy + trunkH,
      trunkW,
      trunkH * 0.9,
    );

    // Leaves: triangle stack.
    final trunkPaint = Paint()..color = trunkFill;
    final leafPaint = Paint()..color = leafFill;

    final tip = Offset(baseTopLeft.dx + 16 * scale, baseTopLeft.dy);
    final left = Offset(
      baseTopLeft.dx + 6 * scale,
      baseTopLeft.dy + 28 * scale,
    );
    final right = Offset(
      baseTopLeft.dx + 26 * scale,
      baseTopLeft.dy + 28 * scale,
    );

    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(right.dx, right.dy)
      ..lineTo(left.dx, left.dy)
      ..close();

    canvas.drawPath(path, leafPaint);
    canvas.drawPath(path, outline);

    final trunkOutline = outline;
    final trunkR = RRect.fromRectAndRadius(
      trunkRect,
      Radius.circular(4 * scale),
    );
    canvas.drawRRect(trunkR, trunkPaint);
    canvas.drawRRect(trunkR, trunkOutline);
  }

  void _drawHouse(
    Canvas canvas, {
    required Offset topLeft,
    required double widthPx,
    required double heightPx,
    required Color fill,
    required Color roof,
    required Paint outline,
    required Color window,
  }) {
    final bodyRect = Rect.fromLTWH(topLeft.dx, topLeft.dy, widthPx, heightPx);
    final bodyPaint = Paint()..color = fill;

    // Roof = triangle.
    final roofPeak = Offset(
      topLeft.dx + widthPx / 2,
      topLeft.dy - heightPx * 0.18,
    );
    final roofLeft = Offset(topLeft.dx, topLeft.dy);
    final roofRight = Offset(topLeft.dx + widthPx, topLeft.dy);

    final roofPath = Path()
      ..moveTo(roofPeak.dx, roofPeak.dy)
      ..lineTo(roofRight.dx, roofRight.dy)
      ..lineTo(roofLeft.dx, roofLeft.dy)
      ..close();

    final houseOutlinePaint = outline;

    canvas.drawPath(roofPath, Paint()..color = roof);
    canvas.drawPath(roofPath, houseOutlinePaint);

    canvas.drawRRect(
      RRect.fromRectAndRadius(bodyRect, Radius.circular(6)),
      bodyPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bodyRect, Radius.circular(6)),
      houseOutlinePaint,
    );

    // Windows: 2x2 blocks.
    final winW = widthPx * 0.18;
    final winH = heightPx * 0.18;

    final wPaint = Paint()..color = window;
    final wOutline = Paint()
      ..color = Colors.black.withOpacity(0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final win1 = Rect.fromLTWH(
      topLeft.dx + widthPx * 0.18,
      topLeft.dy + heightPx * 0.36,
      winW,
      winH,
    );
    final win2 = Rect.fromLTWH(
      topLeft.dx + widthPx * 0.64,
      topLeft.dy + heightPx * 0.36,
      winW,
      winH,
    );
    final win3 = Rect.fromLTWH(
      topLeft.dx + widthPx * 0.18,
      topLeft.dy + heightPx * 0.62,
      winW,
      winH,
    );
    final win4 = Rect.fromLTWH(
      topLeft.dx + widthPx * 0.64,
      topLeft.dy + heightPx * 0.62,
      winW,
      winH,
    );

    for (final r in [win1, win2, win3, win4]) {
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(3)), wPaint);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(3)),
        wOutline,
      );
    }

    // Chimney.
    final chimW = widthPx * 0.12;
    final chimH = heightPx * 0.22;
    final chimRect = Rect.fromLTWH(
      topLeft.dx + widthPx * 0.72,
      topLeft.dy - chimH * 0.02,
      chimW,
      chimH,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(chimRect, Radius.circular(3)),
      Paint()..color = Colors.black.withOpacity(0.9),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(chimRect, Radius.circular(3)),
      wOutline,
    );
  }

  void _drawLevelLabel(Canvas canvas) {
    final label = _activeVisuals.name;
    final accent = _levelAccentColor();

    // Slow neon pulse so the sign feels alive.
    final pulse = 0.65 + 0.35 * (0.5 + 0.5 * sin(snapshot.timeSec * 2.2));

    final textPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.5,
          color: Colors.white.withValues(alpha: 0.95),
          shadows: [
            // Outer wide halo.
            Shadow(
              color: accent.withValues(alpha: 0.35 * pulse),
              blurRadius: 22,
              offset: Offset.zero,
            ),
            // Mid glow.
            Shadow(
              color: accent.withValues(alpha: 0.75 * pulse),
              blurRadius: 9,
              offset: Offset.zero,
            ),
            // Tight tube core.
            Shadow(
              color: Colors.white.withValues(alpha: 0.9),
              blurRadius: 2,
              offset: Offset.zero,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final left = 14.0;
    final top = 14.0;
    textPainter.paint(canvas, Offset(left, top));

    // Neon accent icon to the right of the title (varies by level theme).
    // Material Icons cover forest, moon, and fire; cactus and bat are drawn manually.
    final iconX = left + textPainter.width + 14;
    final iconTop = top + textPainter.height * 0.15;
    final iconH = textPainter.height * 0.7;
    final iconRect = Rect.fromLTWH(iconX, iconTop, 14, iconH);

    if (level.levelIndex == 6) {
      // RANDOM — dice icon.
      _drawNeonIcon(
        canvas,
        icon: Icons.casino,
        rect: iconRect,
        accent: accent,
        pulse: pulse,
      );
    } else if (_themeSeedIndex == 2) {
      // DESERT — manual cactus.
      _drawCactusIcon(canvas, rect: iconRect, accent: accent, pulse: pulse);
    } else if (_themeSeedIndex == 4) {
      // DARK CAVE — manual bat.
      _drawBatIcon(canvas, rect: iconRect, accent: accent, pulse: pulse);
    } else {
      // Material Icons (forest, moon, fire).
      final IconData icon;
      switch (_themeSeedIndex) {
        case 1:
          icon = Icons.forest;
        case 3:
          icon = Icons.nightlight_round;
        case 5:
          icon = Icons.local_fire_department;
        default:
          icon = Icons.flash_on;
      }
      _drawNeonIcon(
        canvas,
        icon: icon,
        rect: iconRect,
        accent: accent,
        pulse: pulse,
      );
    }

    // Distance readout tucked below the title (live-updates every frame).
    _drawDistanceLabel(
      canvas,
      left: left,
      top: top + textPainter.height + 6,
      accent: accent,
      pulse: pulse,
    );
  }

  /// Small neon "distance" line under the level title, e.g. "⇔ 123 M".
  void _drawDistanceLabel(
    Canvas canvas, {
    required double left,
    required double top,
    required Color accent,
    required double pulse,
  }) {
    const fontSize = 13.0;

    // Runner glyph sized to the text.
    final iconH = fontSize * 1.15;
    final iconRect = Rect.fromLTWH(left, top + 1, iconH * 0.8, iconH);
    _drawNeonIcon(
      canvas,
      icon: Icons.directions_run,
      rect: iconRect,
      accent: accent,
      pulse: pulse * 0.7,
    );

    final valuePainter = TextPainter(
      text: TextSpan(
        text: '${snapshot.distanceMeters.round()} M',
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          letterSpacing: 1,
          color: Colors.white.withValues(alpha: 0.9),
          shadows: [
            Shadow(
              color: accent.withValues(alpha: 0.6 * pulse),
              blurRadius: 6,
              offset: Offset.zero,
            ),
            Shadow(
              color: Colors.black.withValues(alpha: 0.8),
              blurRadius: 1,
              offset: Offset(1, 1),
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    valuePainter.paint(
      canvas,
      Offset(
        left + iconRect.width + 6,
        top + (iconH - valuePainter.height) / 2 + 0.5,
      ),
    );
  }

  /// Renders a Material Icon with a soft neon glow behind the crisp glyph.
  void _drawNeonIcon(
    Canvas canvas, {
    required IconData icon,
    required Rect rect,
    required Color accent,
    required double pulse,
  }) {
    final iconH = rect.height;
    canvas.saveLayer(
      rect.inflate(18),
      Paint()..color = const Color(0x00FFFFFF),
    );
    final glowIcon = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: iconH,
          color: accent.withValues(alpha: 0.55 * pulse),
          shadows: [
            Shadow(
              color: accent.withValues(alpha: 0.9 * pulse),
              blurRadius: 12,
              offset: Offset.zero,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    glowIcon.paint(canvas, Offset(rect.left, rect.top));
    canvas.restore();

    final iconPainter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: iconH,
          color: accent.withValues(alpha: 0.95),
          shadows: const [
            Shadow(color: Colors.black, blurRadius: 0, offset: Offset(1, 1)),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    iconPainter.paint(canvas, Offset(rect.left, rect.top));
  }

  /// Simple neon cactus icon (two arms + body).
  void _drawCactusIcon(
    Canvas canvas, {
    required Rect rect,
    required Color accent,
    required double pulse,
  }) {
    final cx = rect.center.dx;
    final bodyW = rect.width * 0.35;
    final bodyH = rect.height;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - bodyW / 2, rect.top, bodyW, bodyH),
      Radius.circular(bodyW / 2),
    );
    final fill = Paint()..color = accent.withValues(alpha: 0.9);
    final glow = Paint()
      ..color = accent.withValues(alpha: 0.55 * pulse)
      ..style = PaintingStyle.fill
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawRRect(body, glow);
    canvas.drawRRect(body, fill);
    // Left arm.
    final armW = bodyW * 0.6;
    final armH = bodyW * 0.5;
    final leftArm = RRect.fromRectAndRadius(
      Rect.fromLTWH(rect.left - armW, rect.top + bodyH * 0.3, armW, armH),
      Radius.circular(armW / 2),
    );
    canvas.drawRRect(leftArm, fill);
    // Right arm.
    final rightArm = RRect.fromRectAndRadius(
      Rect.fromLTWH(rect.right, rect.top + bodyH * 0.55, armW, armH),
      Radius.circular(armW / 2),
    );
    canvas.drawRRect(rightArm, fill);
  }

  /// Simple neon bat icon (wings spread).
  void _drawBatIcon(
    Canvas canvas, {
    required Rect rect,
    required Color accent,
    required double pulse,
  }) {
    final c = rect.center;
    final wingW = rect.width * 0.7;
    final wingH = rect.height * 0.5;
    final fill = Paint()..color = accent.withValues(alpha: 0.9);
    final glow = Paint()
      ..color = accent.withValues(alpha: 0.55 * pulse)
      ..style = PaintingStyle.fill
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8);
    // Left wing.
    final leftWing = Path()
      ..moveTo(c.dx, c.dy)
      ..quadraticBezierTo(
        rect.left,
        rect.top + rect.height * 0.2,
        c.dx - wingW,
        c.dy - wingH,
      )
      ..quadraticBezierTo(c.dx - wingW * 0.5, c.dy, c.dx, c.dy)
      ..close();
    canvas.drawPath(leftWing, glow);
    canvas.drawPath(leftWing, fill);
    // Right wing.
    final rightWing = Path()
      ..moveTo(c.dx, c.dy)
      ..quadraticBezierTo(
        rect.right,
        rect.top + rect.height * 0.2,
        c.dx + wingW,
        c.dy - wingH,
      )
      ..quadraticBezierTo(c.dx + wingW * 0.5, c.dy, c.dx, c.dy)
      ..close();
    canvas.drawPath(rightWing, glow);
    canvas.drawPath(rightWing, fill);
    // Body.
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        c.dx - rect.width * 0.1,
        c.dy,
        rect.width * 0.2,
        rect.height * 0.4,
      ),
      Radius.circular(rect.width * 0.05),
    );
    canvas.drawRRect(body, fill);
  }

  /// Bright accent used by the level banner ribbon so it pops against the sky.
  Color _levelAccentColor() {
    final base = _flutterColor(_activeVisuals.topColor);
    final hsl = HSLColor.fromColor(base);
    final lighter = hsl
        .withLightness((hsl.lightness * 0.55 + 0.6).clamp(0.0, 1.0))
        .withSaturation(0.85)
        .toColor();
    return lighter;
  }

  void _drawStickman(Canvas canvas, Stickman stickman) {
    final w = _stickmanWidthPx();
    final h = _stickmanHeightPx();
    final effectiveH = snapshot.crawlingActive ? h * 0.58 : h;

    // AUTO-STRIKE teleport: during the blink the body is hidden mid-flight —
    // only the vanish/impact rings, speed streaks and trailing ghosts paint
    // the leap. The solid figure reappears at the landing spot when the blink
    // resolves.
    final tp = snapshot.autoStrikeLeapProgress;
    if (tp > 0.01 && tp < 1.0) {
      return;
    }

    // Center stickman on X. stickman.y is bottom.
    final cx = stickman.x;
    // Sink the figure slightly into the road so the feet visibly touch the
    // asphalt instead of hovering.
    final bottomY = stickman.y + h * _groundContactSinkFrac;

    // Run-cycle bob: bounce with each stride while running.
    final isRunning = snapshot.status == GameStatus.running;
    final inAirFactor = stickman.vy < -5 ? 0.45 : 1.0;
    final phase = snapshot.timeSec * 10.0;
    final bobAmp = effectiveH * 0.035;
    final bob = isRunning && !snapshot.crawlingActive
        ? -sin(phase).abs() * bobAmp * inAirFactor
        : 0.0;
    final bodyBottom = bottomY + bob;

    // --- Smash punch animation ---
    // Progress across the smash window (0 = start, 1 = done).
    final smashActive = snapshot.smashActive;
    final smashProgress = smashActive
        ? (1 - snapshot.smashRemainingSec / _smashWindowSec).clamp(0.0, 1.0)
        : 0.0;
    // Triangle wave: fist extends fast (0→1 by ~35% of the window), holds
    // briefly, then recoils. This reads as a sharp, punchy strike.
    final punchExtend = smashActive
        ? (smashProgress < 0.35
              ? smashProgress / 0.35
              : ((1 - smashProgress) / 0.65).clamp(0.0, 1.0))
        : 0.0;

    // Sprites only: the 8-frame punch sequence replaces the run cycle during a
    // smash, the 12-frame slide sequence plays during a crawl, and the 6-frame
    // run cycle plays otherwise. Nothing is hand-drawn as a fallback.
    final runFrame = _currentRunFrame();
    final attackFrame = _currentAttackFrame();
    final crawlFrame = _currentCrawlFrame();

    final double auraCenterX;
    final double auraHeadY;
    if (crawlFrame != null) {
      // The slide sprite's ducked head sits lower than the run sprite's;
      // hover the aura just above it.
      auraCenterX = cx;
      auraHeadY = bodyBottom - h * 0.65;
    } else {
      final drawH = effectiveH * _runSpriteScale;
      auraCenterX = cx;
      auraHeadY = bodyBottom - drawH + drawH * 0.14;
    }

    if (attackFrame != null) {
      _drawAttackFrameSprite(
        canvas,
        attackFrame,
        cx: cx,
        bottomY: bodyBottom,
        // Use the full (upright) body height, not the crawl-shrunk
        // effectiveH. Otherwise attacking right after a crawl (while the
        // 0.8s crawl window is still active) renders the attack sprite at
        // the crouched height and the stickman appears small.
        h: h,
      );

      // Smash punch feedback on top of the punch sprite: the lead fist
      // tracks the sprite's drawn fist (in front of the body at chest
      // height) so the streak trail + impact burst still sell the strike.
      // It only activates once the arm is visibly extended, so the trail
      // doesn't clash with the chambered stance/wind-up poses.
      if (smashActive && punchExtend > 0.35) {
        final drawH = h * _attackSpriteScale;
        final reach = drawH * (0.18 + punchExtend * 0.45);
        final fistY = bodyBottom - drawH * 0.47;
        final leadFist = Offset(cx + reach, fistY);
        _punchFist = leadFist;
        _punchOrigin = Offset(cx, fistY);
        _punchStrength = punchExtend;
        _punchProgress = smashProgress;
      } else {
        _punchFist = null;
        _punchOrigin = null;
        _punchStrength = 0;
        _punchProgress = 0;
      }
    } else if (crawlFrame != null) {
      // 12-frame slide sequence: crouch start -> low sprint -> rise back
      // to the running posture as the crawl ends.
      _drawCrawlFrameSprite(
        canvas,
        crawlFrame,
        cx: cx,
        bottomY: bodyBottom,
        h: h,
      );
      _punchFist = null;
      _punchOrigin = null;
      _punchStrength = 0;
      _punchProgress = 0;
    } else if (runFrame != null) {
      _drawRunFrameSprite(
        canvas,
        runFrame,
        cx: cx,
        bottomY: bodyBottom,
        h: effectiveH,
      );

      // Smash punch feedback on the sprite body: the lead fist sits in front
      // of the figure at shoulder height so the streak trail + impact burst
      // still sell the strike.
      if (smashActive) {
        final drawH = effectiveH * _runSpriteScale;
        final reach = w * (0.45 + punchExtend * 0.75);
        final fistY = bodyBottom - drawH + drawH * 0.30;
        final leadFist = Offset(cx + reach, fistY);
        _punchFist = leadFist;
        _punchOrigin = Offset(cx + w * 0.10, fistY);
        _punchStrength = punchExtend;
        _punchProgress = smashProgress;
      } else {
        _punchFist = null;
        _punchOrigin = null;
        _punchStrength = 0;
        _punchProgress = 0;
      }
    } else {
      // Sprites are still decoding: draw no fallback body.
      _punchFist = null;
      _punchOrigin = null;
      _punchStrength = 0;
      _punchProgress = 0;
      return;
    }

    // Power-up auras + countdown badges around the stickman.
    final powerupCenter = Offset(auraCenterX, auraHeadY);

    // Shield halo: solid yellow ring.
    if (snapshot.shieldActive) {
      final haloPaint = Paint()
        ..color = Colors.yellow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5;
      canvas.drawCircle(powerupCenter, effectiveH * 0.22, haloPaint);
    }

    // Magnet aura: dashed cyan ring mirroring the shield halo.
    if (snapshot.magnetActive) {
      _drawDashedCircle(
        canvas,
        center: powerupCenter,
        radius: effectiveH * 0.27,
        color: Colors.cyanAccent,
        strokeWidth: 4,
        dashLength: 6,
        gapLength: 6,
      );
    }

    // Countdown badges — side-by-side above the head when both are active.
    // Clamp vertically so the badge is never clipped when the stickman jumps
    // high (or during screen shake) and would otherwise leave the canvas top.
    const badgeRadius = 11.0;
    final badgeY = (auraHeadY - effectiveH * 0.09 - badgeRadius - 5).clamp(
      badgeRadius + 6.0,
      height,
    );
    final showShield = snapshot.shieldActive && snapshot.shieldRemainingSec > 0;
    final showMagnet = snapshot.magnetActive && snapshot.magnetRemainingSec > 0;

    if (showShield && showMagnet) {
      final gap = badgeRadius + 4;
      _drawPowerBadge(
        canvas,
        center: Offset(auraCenterX - gap, badgeY),
        secs: snapshot.shieldRemainingSec.ceil(),
        ringColor: Colors.yellow,
        type: PowerUpType.shield,
      );
      _drawPowerBadge(
        canvas,
        center: Offset(auraCenterX + gap, badgeY),
        secs: snapshot.magnetRemainingSec.ceil(),
        ringColor: Colors.cyanAccent,
        type: PowerUpType.magnet,
      );
    } else if (showShield) {
      _drawPowerBadge(
        canvas,
        center: Offset(auraCenterX, badgeY),
        secs: snapshot.shieldRemainingSec.ceil(),
        ringColor: Colors.yellow,
        type: PowerUpType.shield,
      );
    } else if (showMagnet) {
      _drawPowerBadge(
        canvas,
        center: Offset(auraCenterX, badgeY),
        secs: snapshot.magnetRemainingSec.ceil(),
        ringColor: Colors.cyanAccent,
        type: PowerUpType.magnet,
      );
    }
  }

  /// Run-cycle sprite for the current gait phase, or null when the run frames
  /// aren't loaded yet (the painter then draws no body). The run
  /// cycle advances 6 frames per full stride (2π of [snapshot.timeSec] phase,
  /// matching the procedural legs' foot swap at [pi]).
  ui.Image? _currentRunFrame() {
    // Freeze on a single frame once the game is over so the runner stops
    // cycling through the stride. The engine keeps advancing snapshot.timeSec
    // through the fatal cinematic (needed for the death-cam shake), so the
    // phase here can't be used once the status leaves `running`.
    if (snapshot.status == GameStatus.gameOver) {
      return sprites['assets/sprites/stickman_run_1.png'];
    }
    final phase = snapshot.timeSec * 10.0;
    // Full stride cycle spans 2π; 6 frames per cycle.
    final frame = ((phase / (2 * pi)) * 6).floor() % 6;
    return sprites['assets/sprites/stickman_run_${frame + 1}.png'];
  }

  /// Draws a run-cycle frame anchored by its feet at [bottomY], centered on
  /// [cx], scaled so the figure is [h] pixels tall (the stickman's height).
  /// The sheet figures are near-square, so the sprite is additionally scaled
  /// down and squeezed horizontally to keep the runner lean instead of bulky.
  void _drawRunFrameSprite(
    Canvas canvas,
    ui.Image image, {
    required double cx,
    required double bottomY,
    required double h,
  }) {
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final drawH = h * _runSpriteScale;
    final drawW = drawH * _runSpriteWidthFactor;
    final dst = Rect.fromLTWH(cx - drawW / 2, bottomY - drawH, drawW, drawH);
    final effectiveColor = _effectiveStickmanColor();
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = ColorFilter.mode(effectiveColor, BlendMode.srcIn),
    );
  }

  /// Picks the punch-sequence sprite frame for the current point in the smash
  /// window (0.18s, 8 frames: stance -> wind-up -> thrust -> impact ->
  /// follow-through -> recovery -> walk-back -> neutral). The impact frame
  /// lingers longest so the strike reads clearly.
  ui.Image? _currentAttackFrame() {
    if (!snapshot.smashActive || snapshot.smashRemainingSec <= 0) return null;
    final p = (1 - snapshot.smashRemainingSec / _smashWindowSec).clamp(
      0.0,
      1.0,
    );
    // Key-pose timings across the smash window: every pose gets a readable
    // beat (~0.07-0.17s), the impact frame sits right where the screen shake
    // peaks, and the recovery plays out so each move is visible.
    const timings = [0.00, 0.10, 0.20, 0.32, 0.44, 0.54, 0.64, 0.76];
    var idx = 0;
    for (var i = 0; i < timings.length; i++) {
      if (p >= timings[i]) idx = i;
    }
    return sprites['assets/sprites/stickman_attack_${idx + 1}.png'];
  }

  /// Draws a punch-sequence frame anchored by its feet at [bottomY], centered
  /// on [cx], scaled so the body matches the run sprite's size (the attack
  /// sheet's figures are drawn smaller, hence [_attackSpriteScale] > 1).
  void _drawAttackFrameSprite(
    Canvas canvas,
    ui.Image image, {
    required double cx,
    required double bottomY,
    required double h,
  }) {
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final drawH = h * _attackSpriteScale;
    final drawW = drawH * _attackSpriteWidthFactor;
    final dst = Rect.fromLTWH(cx - drawW / 2, bottomY - drawH, drawW, drawH);
    final effectiveColor = _effectiveStickmanColor();
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = ColorFilter.mode(effectiveColor, BlendMode.srcIn),
    );
  }

  /// Picks the crawl slide frame for the current point in the crawl window
  /// (0.8s, 12 frames: crouch start -> low sprint -> rise back to running).
  ui.Image? _currentCrawlFrame() {
    if (!snapshot.crawlingActive || snapshot.crawlRemainingSec <= 0) {
      return null;
    }
    final p = (1 - snapshot.crawlRemainingSec / _crawlDurationSec).clamp(
      0.0,
      1.0,
    );
    final idx = (p * 12).floor().clamp(0, 11);
    return sprites['assets/sprites/stickman_crawl_${idx + 1}.png'];
  }

  /// Draws a crawl slide frame anchored by its feet at [bottomY], centered on
  /// [cx], scaled so the upright end frame matches the run sprite's body size
  /// (the slide sheet's figures are drawn small, hence [_crawlSpriteScale] > 1).
  void _drawCrawlFrameSprite(
    Canvas canvas,
    ui.Image image, {
    required double cx,
    required double bottomY,
    required double h,
  }) {
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final drawH = h * _crawlSpriteScale;
    final drawW = drawH * _crawlSpriteWidthFactor;
    final dst = Rect.fromLTWH(cx - drawW / 2, bottomY - drawH, drawW, drawH);
    final effectiveColor = _effectiveStickmanColor();
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = ColorFilter.mode(effectiveColor, BlendMode.srcIn),
    );
  }

  /// Blazing speed lines trailing the AUTO-STRIKE teleport. Ghost afterimages
  /// of the stickman flicker along the path from the starting X toward the
  /// current flying body, fading with distance. A flash ring marks the
  /// departure point and an impact ring blooms at the landing position so the
  /// instant blink reads as a true teleport strike.
  void _drawStrikeTeleportTrail(Canvas canvas) {
    final tp = snapshot.autoStrikeLeapProgress;
    if (tp <= 0.01 || tp >= 1.0) return;

    final h = _stickmanHeightPx();
    final w = _stickmanWidthPx();
    final color = _effectiveStickmanColor();
    final bodyCenterY = snapshot.stickman.y - h * 0.5;

    // Teleport departure flash ring at the original position: it expands and
    // fades fast, as if the stickman blinked away.
    final from = snapshot.autoStrikeLeapFromX;
    final away = (1 - tp).clamp(0.0, 1.0);
    if (from.isFinite && from > 0) {
      final ringRadius = h * (0.25 + away * 0.55);
      final flash = Paint()
        ..color = const Color(0xFFFFD700).withValues(alpha: 0.55 * away)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      canvas.drawCircle(Offset(from, bodyCenterY), ringRadius, flash);
    }

    // Horizontal speed streaks behind the flying body.
    final streakPaint = Paint()
      ..color = color.withValues(alpha: 0.30)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3;
    final backX = snapshot.stickman.x;
    for (int i = 0; i < 5; i++) {
      final j = i / 5.0;
      final y = bodyCenterY + (j - 0.5) * h * 0.9;
      final len = w * (0.5 + 0.6 * (1 - j));
      canvas.drawLine(
        Offset(backX - len * 1.6, y),
        Offset(backX - len * 0.55, y),
        streakPaint,
      );
    }

    // Afterimage ghosts hugging the flying body: a tight trail just behind the
    // current X, fading with distance. They never reach back to the origin —
    // the stickman there is hidden, marked only by the departure flash ring.
    final to = snapshot.autoStrikeLeapToX;
    final current = backX;
    // The leap travels in either direction (outbound to the target, return
    // flight home), so measure the span in absolute terms. Guard the span so
    // the clamp range is always valid (8.0..span) — a degenerate span simply
    // renders no ghosts instead of throwing.
    final span = (to - from).abs();
    final trailLen = span >= 8.0 ? (w * 1.8).clamp(8.0, span) : 0.0;
    if (trailLen > 8.0) {
      for (int i = 1; i <= 4; i++) {
        final g = i / 5.0;
        final ghostX = current - trailLen * g;
        final dist = ((current - ghostX) / trailLen).clamp(0.0, 1.0);
        final alpha = 0.34 * (1 - dist) * (1 - tp * 0.4);
        if (alpha <= 0.01) continue;
        _drawStickmanGhost(canvas, ghostX, bodyCenterY, alpha, h);
      }
    }

    // Impact bloom at the destination where the strike lands.
    final impact = Paint()
      ..color = const Color(0xFFFFD700).withValues(alpha: 0.45 * tp)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;
    canvas.drawCircle(Offset(to, bodyCenterY), h * (0.18 + tp * 0.4), impact);
  }

  /// A fading sprite silhouette of the stickman used as a teleport ghost.
  void _drawStickmanGhost(
    Canvas canvas,
    double cx,
    double cy,
    double alpha,
    double h,
  ) {
    final image =
        _currentRunFrame() ?? sprites['assets/sprites/stickman_run_1.png'];
    if (image == null) return;
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final drawH = h * _runSpriteScale;
    final drawW = drawH * _runSpriteWidthFactor;
    final dst = Rect.fromCenter(
      center: Offset(cx, cy),
      width: drawW,
      height: drawH,
    );
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = ColorFilter.mode(
          _effectiveStickmanColor().withValues(alpha: alpha),
          BlendMode.srcIn,
        ),
    );
  }

  /// Draws a power-up countdown badge: dark circle, colored ring, a tiny
  /// type glyph in the top interior, and the remaining seconds below it.
  void _drawPowerBadge(
    Canvas canvas, {
    required Offset center,
    required int secs,
    required Color ringColor,
    required PowerUpType type,
  }) {
    const badgeRadius = 11.0;
    canvas.drawCircle(
      center,
      badgeRadius,
      Paint()..color = const Color(0xE6141B2E),
    );
    canvas.drawCircle(
      center,
      badgeRadius,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    if (type == PowerUpType.shield) {
      _drawShieldGlyph(
        canvas,
        Offset(center.dx, center.dy - 7),
        size: 7,
        color: ringColor,
      );
    } else if (type == PowerUpType.magnet) {
      _drawMagnetGlyph(
        canvas,
        Offset(center.dx, center.dy - 7),
        size: 7,
        color: ringColor,
      );
    }

    final textPainter = TextPainter(
      text: TextSpan(
        text: '$secs',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: Colors.white,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(
        center.dx - textPainter.width / 2,
        center.dy + 3 - textPainter.height / 2,
      ),
    );
  }

  /// Tiny rounded shield outline used inside the shield badge.
  void _drawShieldGlyph(
    Canvas canvas,
    Offset c, {
    required double size,
    required Color color,
  }) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(c.dx - size / 2, c.dy - size * 0.15)
      ..lineTo(c.dx, c.dy - size * 0.4)
      ..lineTo(c.dx + size / 2, c.dy - size * 0.15)
      ..lineTo(c.dx + size * 0.38, c.dy + size * 0.3)
      ..lineTo(c.dx, c.dy + size * 0.4)
      ..lineTo(c.dx - size * 0.38, c.dy + size * 0.3)
      ..close();
    canvas.drawPath(path, paint);
  }

  /// Tiny "U"-shaped magnet outline used inside the magnet badge.
  void _drawMagnetGlyph(
    Canvas canvas,
    Offset c, {
    required double size,
    required Color color,
  }) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final halfW = size / 2;
    final legTop = c.dy - size / 2;
    final legBottom = c.dy + size * 0.05;
    canvas.drawLine(
      Offset(c.dx - halfW, legTop),
      Offset(c.dx - halfW, legBottom),
      paint,
    );
    canvas.drawLine(
      Offset(c.dx + halfW, legTop),
      Offset(c.dx + halfW, legBottom),
      paint,
    );
    canvas.drawArc(
      Rect.fromCenter(center: c, width: size, height: size * 0.55),
      pi,
      pi,
      false,
      paint,
    );
  }

  /// Draws a dashed circle (used for the magnet aura).
  void _drawDashedCircle(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color color,
    required double strokeWidth,
    required double dashLength,
    required double gapLength,
  }) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final total = dashLength + gapLength;
    final segments = (2 * pi * radius / total).ceil();
    for (var i = 0; i < segments; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        i * total / radius,
        dashLength / radius,
        false,
        paint,
      );
    }
  }

  /// Smash strike FX drawn over the runner after the punch lands. Layers,
  /// bottom to top: comet trail behind the fist, warm screen wash, expanding
  /// shock rings, a comic POP starburst with a dark ink outline, a forward
  /// air-slash arc and flying spark glints. The burst grows and gains rings
  /// with the combo chain so high combos hit harder on screen. Timed by the
  /// smash window progress, so every punch sprite pose stays readable.
  void _drawSmashFx(Canvas canvas) {
    final fist = _punchFist;
    final s = _punchStrength;
    if (fist == null || s <= 0.02) return;

    final p = _punchProgress;
    final w = _stickmanWidthPx();
    final h = _stickmanHeightPx();
    final minDim = min(w, h);
    final comboBoost = snapshot.combo.clamp(0, 6);
    final comboScale = 1.0 + comboBoost * 0.06;

    // The burst opens fast as the arm locks out (p 0.19..0.35), holds at full
    // size, then fades while the punch recoils (p 0.44..0.72).
    final hit = ((p - 0.19) / 0.16).clamp(0.0, 1.0);
    final fade = (1 - (p - 0.44) / 0.28).clamp(0.0, 1.0);
    final pop = s * fade;
    // Sized to stay balanced with the runner: the pop reads clearly but never
    // grows wider than the character's body.
    final baseSize = minDim * 0.40 * comboScale;

    // Wind-up glint: a small star on the fist that grows as the arm thrusts.
    if (hit <= 0.01 && pop > 0.01) {
      _drawSparkle(
        canvas,
        fist,
        baseSize * 0.16 * s,
        Colors.white.withValues(alpha: pop),
        const Color(0xFFFFD23F).withValues(alpha: pop),
      );
    }
    if (pop <= 0.01) return;

    const inkColor = Color(0xFF1B1B22);
    const gold = Color(0xFFFFC93C);
    const hotGold = Color(0xFFFFE45C);

    // --- 1. Comet trail behind the fist, fading back toward the shoulder. ---
    final origin = _punchOrigin ?? Offset(fist.dx - w * 0.8, fist.dy);
    final tailX = origin.dx.clamp(fist.dx - w * 1.6, fist.dx);
    final tailY = origin.dy.clamp(fist.dy - minDim * 0.5, fist.dy + minDim * 0.5);
    final halfH = baseSize * 0.30 * s;
    final trail = Path()
      ..moveTo(fist.dx, fist.dy - halfH)
      ..quadraticBezierTo(
        fist.dx - (fist.dx - tailX) * 0.55,
        fist.dy - halfH * 0.85,
        tailX,
        tailY,
      )
      ..quadraticBezierTo(
        fist.dx - (fist.dx - tailX) * 0.55,
        fist.dy + halfH * 0.85,
        fist.dx,
        fist.dy + halfH,
      )
      ..close();
    canvas.drawPath(
      trail,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
          colors: [
            Colors.white.withValues(alpha: 0.65 * pop),
            hotGold.withValues(alpha: 0.32 * pop),
            hotGold.withValues(alpha: 0),
          ],
        ).createShader(
          Rect.fromLTRB(tailX, fist.dy - halfH, fist.dx, fist.dy + halfH),
        ),
    );

    // Crisp speed lines trailing the fist (kept from the old trail, brighter).
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45 * pop)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 3; i++) {
      final y = fist.dy + (i - 1) * (halfH * 1.15);
      final len = baseSize * (0.65 + i * 0.20);
      canvas.drawLine(
        Offset(fist.dx - len, y),
        Offset(fist.dx - baseSize * 0.12, y),
        linePaint,
      );
    }

    // --- 2. Warm screen wash: a soft gold flash that sells the hit without
    // hiding the road. ---
    final washAlpha = 0.11 * pop;
    if (washAlpha > 0.005) {
      final washRadius = max(width, height) * 0.8;
      canvas.drawRect(
        Rect.fromLTWH(0, 0, width, height),
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFF3B0).withValues(alpha: washAlpha),
              gold.withValues(alpha: washAlpha * 0.45),
              gold.withValues(alpha: 0),
            ],
            stops: const [0.0, 0.45, 1.0],
          ).createShader(Rect.fromCircle(center: fist, radius: washRadius)),
      );
    }

    // --- 3. Shock rings racing outward from the fist. ---
    final ringCount = 2 + (comboBoost >= 3 ? 1 : 0);
    for (int i = 0; i < ringCount; i++) {
      final t = (hit * 1.15 - i * 0.22).clamp(0.0, 1.0);
      if (t <= 0.01) continue;
      final radius = baseSize * (0.35 + t * 0.90);
      final ringAlpha = pop * (0.85 - i * 0.22) * (1 - t * 0.55);
      if (ringAlpha <= 0.01) continue;
      canvas.drawCircle(
        fist,
        radius,
        Paint()
          ..color = hotGold.withValues(alpha: ringAlpha * 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.0 - i * 1.1,
      );
      canvas.drawCircle(
        fist,
        radius,
        Paint()
          ..color = Colors.white.withValues(alpha: ringAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 - i * 0.4,
      );
    }

    // --- 4. Air-slash arc in front of the fist: two stacked glowing arcs
    // that sweep forward with the strike. Faint during the wind-up, bright on
    // the lock-out so it reads as the punch's air blade. ---
    final arcAlpha = pop * (0.35 + 0.65 * hit);
    final arcR = baseSize * (0.70 + hit * 0.30);
    final sweep = 0.95 - hit * 0.25;
    final arcRect = Rect.fromCircle(center: fist, radius: arcR);
    canvas.drawArc(
      arcRect,
      -sweep,
      sweep * 2,
      false,
      Paint()
        ..color = hotGold.withValues(alpha: 0.55 * arcAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = arcR * 0.24
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawArc(
      Rect.fromCircle(center: fist, radius: arcR * 1.06),
      -sweep * 0.85,
      sweep * 1.7,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85 * arcAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = arcR * 0.075
        ..strokeCap = StrokeCap.round,
    );

    // --- 5. Comic POP starburst, placed just ahead of the fist so the fist
    // still reads. Uneven sin-hashed spikes make it look hand drawn. ---
    final popCenter = Offset(fist.dx + baseSize * 0.30 * hit, fist.dy);
    final eased = hit + sin(hit * pi) * 0.10;
    final burstScale = (0.30 + eased * 0.70);
    final spikeCount = 10 + comboBoost;
    final rotation = snapshot.timeSec * 2.2;
    Path burstPath(double radiusFactor) {
      final path = Path();
      for (int i = 0; i < spikeCount * 2; i++) {
        final outer = i.isEven;
        final k = i / (spikeCount * 2);
        final wobble = 1.0 + 0.22 * sin(i * 2.3 + k * 9.0);
        final r = baseSize * radiusFactor * burstScale * (outer ? wobble : 0.50);
        final a = rotation + k * 2 * pi;
        final x = popCenter.dx + cos(a) * r;
        final y = popCenter.dy + sin(a) * r * 0.92;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      path.close();
      return path;
    }

    final outerBurst = burstPath(1.0);
    canvas.drawPath(
      outerBurst,
      Paint()..color = const Color(0xFFFFFBEA).withValues(alpha: 0.94 * pop),
    );
    canvas.drawPath(
      outerBurst,
      Paint()
        ..color = inkColor.withValues(alpha: pop)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      burstPath(0.64),
      Paint()..color = gold.withValues(alpha: 0.96 * pop),
    );
    canvas.drawPath(
      burstPath(0.32),
      Paint()..color = Colors.white.withValues(alpha: pop),
    );

    // --- 6. Spark glints fanning out in front of the fist. ---
    const sparkCount = 5;
    for (int i = 0; i < sparkCount; i++) {
      final a = -0.85 + i * (1.7 / (sparkCount - 1));
      final dist =
          baseSize * (0.55 + hit * 0.75) * (0.9 + 0.2 * sin(i * 1.7));
      final c = Offset(
        fist.dx + cos(a) * dist,
        fist.dy + sin(a) * dist * 0.85,
      );
      final sr =
          baseSize * (0.10 + 0.06 * sin(i * 2.1)) * (1 - hit * 0.35);
      _drawSparkle(
        canvas,
        c,
        sr,
        Colors.white.withValues(alpha: pop),
        gold.withValues(alpha: pop),
      );
    }
  }

  /// Four-point sparkle glint: a colored diamond cross with a round core.
  void _drawSparkle(
    Canvas canvas,
    Offset c,
    double r,
    Color inner,
    Color outer,
  ) {
    if (r <= 0.2) return;
    final path = Path();
    const points = 4;
    for (int i = 0; i < points * 2; i++) {
      final a = -pi / 2 + i * pi / points;
      final k = i.isEven ? r : r * 0.28;
      final x = c.dx + cos(a) * k;
      final y = c.dy + sin(a) * k;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = outer);
    canvas.drawCircle(c, r * 0.26, Paint()..color = inner);
  }

  void _drawObstacle(Canvas canvas, Obstacle o) {
    // Skip obstacles fully off screen (including hit survivors parked just
    // past the right edge) so their sprite, flash, cracks and bar cost nothing.
    if (o.x > width + 120 || o.x + o.width < -120) return;
    _drawSprite(canvas, o);
  }

  /// Small health bar above an obstacle. It is hidden until the obstacle takes
  /// damage, stays 1.5s after the last hit, fades out, and pulses red when the
  /// obstacle has under 30% health left.
  void _drawObstacleHealthBar(Canvas canvas, Obstacle o) {
    if (o.maxHp <= 0 || o.hp >= o.maxHp || o.barSec <= 0) return;
    if (o.x > width + 40 || o.x + o.width < -40) return;
    final fadeIn = ((1.5 - o.barSec) / 0.12).clamp(0.0, 1.0);
    final fadeOut = (o.barSec / 0.35).clamp(0.0, 1.0);
    var alpha = min(fadeIn, fadeOut).clamp(0.0, 1.0);
    if (alpha <= 0.01) return;

    final ratio = (o.hp / o.maxHp).clamp(0.0, 1.0);
    final low = ratio < 0.3;
    if (low) {
      alpha *= 0.65 + 0.35 * (0.5 + 0.5 * sin(snapshot.timeSec * 16));
    }

    final w = (o.width * 1.15).clamp(28.0, 56.0);
    const h = 5.5;
    final left = o.x + o.width / 2 - w / 2;
    final top = o.y - 10.0;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left - 1.5, top - 1.5, w + 3, h + 3),
        const Radius.circular(4),
      ),
      Paint()
        ..color = const Color(0xFF1B1B22).withValues(alpha: 0.88 * alpha),
    );
    final fillColor = Color.lerp(
      const Color(0xFFFF4D3A),
      const Color(0xFFFFB03A),
      ratio,
    )!;
    final fillW = max(0.0, (w - 2) * ratio);
    if (fillW > 0.01) {
      // Rounded fill direct (no save/clip) keeps the bar cheap to paint.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left + 1, top + 1, fillW, h - 2),
          const Radius.circular(2.5),
        ),
        Paint()..color = fillColor.withValues(alpha: alpha),
      );
    }
  }

  /// Dark zigzag crack lines on a damaged obstacle: each surviving hit adds
  /// one crack across the sprite.
  void _drawObstacleCracks(Canvas canvas, Obstacle o, Rect dst) {
    final paint = Paint()
      ..color = const Color(0xFF1B1B22).withValues(alpha: 0.62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final c = dst.center;
    for (var i = 0; i < o.cracks; i++) {
      final seed = o.type.index * 7.3 + o.id * 1.7 + i * 3.1;
      final angle = -0.9 + i * 1.05 + sin(seed) * 0.5;
      final len = dst.height * (0.34 + 0.08 * i);
      final path = Path();
      for (var s = 0; s <= 3; s++) {
        final t = s / 3;
        final wobble = (s == 0 || s == 3)
            ? 0.0
            : sin(seed + s * 2.4) * len * 0.16;
        final x =
            c.dx + cos(angle) * len * (t - 0.5) + cos(angle + pi / 2) * wobble;
        final y =
            c.dy + sin(angle) * len * (t - 0.5) + sin(angle + pi / 2) * wobble;
        if (s == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  /// Asset path for an obstacle type's sprite, or null if it has none.
  String? _spriteAssetFor(ObstacleType type) {
    switch (type) {
      case ObstacleType.spike:
        return 'assets/images/spike_obstacle.png';
      case ObstacleType.cactus:
        return 'assets/images/cactus_obstacle.png';
      case ObstacleType.stalagmite:
        return 'assets/images/stalagmite_obstacle.png';
      case ObstacleType.rollingRock:
        return 'assets/images/rollingrock_obstacle.png';
      case ObstacleType.drone:
        return 'assets/images/drone_obstacle.png';
      case ObstacleType.laser:
        return 'assets/images/laser_obstacle.png';
      case ObstacleType.bat:
        return 'assets/images/bat_obstacle.png';
      case ObstacleType.fireJet:
        return 'assets/images/firejet_obstacle.png';
      case ObstacleType.fireball:
        return 'assets/images/fireball_obstacle.png';
      case ObstacleType.pendulumMine:
        return 'assets/images/pendulummine_obstacle.png';
    }
  }

  /// Obstacles that stand on the ground get their sprite scaled to the full
  /// hitbox height and anchored at the base. Flying obstacles are centered
  /// with the whole sprite visible (BoxFit.contain) so the hitbox stays fair.
  bool _groundAnchored(ObstacleType type) =>
      type == ObstacleType.spike ||
      type == ObstacleType.cactus ||
      type == ObstacleType.stalagmite ||
      type == ObstacleType.rollingRock;

  /// Draws the obstacle's sprite. Does nothing while its sprite is loading.
  void _drawSprite(Canvas canvas, Obstacle o) {
    final asset = _spriteAssetFor(o.type);
    if (asset == null) return;
    final image = sprites[asset];
    if (image == null) return;

    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final boxW = o.width;
    final boxH = o.height;

    final double drawW;
    final double drawH;
    final bool ground = _groundAnchored(o.type);
    if (ground) {
      // Ground obstacles are pinned by their base to the road (the hitbox
      // bottom). A slight overshoot makes the base visibly sit ON the asphalt
      // instead of hovering just above it.
      final bump = o.type == ObstacleType.rollingRock
          ? 1.25
          : o.type == ObstacleType.cactus || o.type == ObstacleType.stalagmite
          ? 1.08
          : 1.04;
      drawH = boxH * bump;
      drawW = src.width * (drawH / src.height);
    } else {
      // Center the whole sprite, but bump its size so flying obstacles read
      // larger than their (deliberately forgiving) gameplay hitbox.
      final bump = o.type == ObstacleType.bat || o.type == ObstacleType.drone
          ? 1.25
          : 1.0;
      var scale = min(boxW / src.width, boxH / src.height) * 1.35 * bump;
      if (o.type == ObstacleType.laser) {
        // The laser beam is very wide and thin; scale it to roughly the
        // hitbox height so it reads as a proper beam instead of a sliver.
        scale = (boxH / src.height) * 1.5;
      } else if (o.type == ObstacleType.pendulumMine) {
        // Make the swinging mine read larger than its small hitbox.
        scale = (boxH / src.height) * 1.6;
      }
      drawW = src.width * scale;
      drawH = src.height * scale;
    }

    // Air obstacles bounce up and down while knocked back instead of spinning.
    final bounce = _airKnockBounce(o);
    final dst = Rect.fromLTWH(
      o.x + (boxW - drawW) / 2,
      (ground
              ? o.y +
                    boxH -
                    drawH +
                    (o.type == ObstacleType.rollingRock
                        ? boxH * 0.12
                        : boxH * 0.1)
              : o.y + (boxH - drawH) / 2) +
          bounce,
      drawW,
      drawH,
    );

    // Draw rotation plus the realistic tumble while flying back right after a
    // surviving hit. Air obstacles never tumble.
    final rotation = StickmanRunEngine.isAirObstacle(o.type)
        ? o.rotation
        : o.rotation + o.knockSpin;
    canvas.save();
    if (rotation != 0) {
      final cx = o.x + boxW / 2;
      final cy = o.y + boxH / 2 + bounce;
      canvas.translate(cx, cy);
      canvas.rotate(rotation);
      canvas.translate(-cx, -cy);
    }
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Colors.white.withValues(alpha: 0.85),
    );
    // White hit-flash tint: the obstacle blinks white right after a hit.
    if (o.hitFlashSec > 0) {
      final a = (o.hitFlashSec / 0.08).clamp(0.0, 1.0);
      canvas.drawImageRect(
        image,
        src,
        dst,
        Paint()
          ..filterQuality = FilterQuality.low
          ..colorFilter = ColorFilter.mode(
            Colors.white.withValues(alpha: 0.85 * a),
            BlendMode.srcATop,
          ),
      );
    }
    // Cracks from surviving hits.
    if (o.cracks > 0) _drawObstacleCracks(canvas, o, dst);
    canvas.restore();
  }

  /// Cache of laid-out damage number painters. Creating a stroked TextPainter
  /// for every hit every frame is costly when skills hit many obstacles at
  /// once, so layouts are reused by quantized style (size, alpha, colour).
  static final Map<String, TextPainter> _damageTextCache = {};
  static const int _damageTextCacheMax = 300;

  TextPainter _damageTextPainter({
    required String text,
    required double fontSize,
    required int rgb,
    required double alpha,
    required bool stroke,
  }) {
    final sizeQ = (fontSize * 2).round() / 2;
    final alphaQ = (alpha * 20).round().clamp(0, 20) / 20;
    final key = '$text|$sizeQ|$alphaQ|$rgb|${stroke ? 1 : 0}';
    final cached = _damageTextCache[key];
    if (cached != null) return cached;
    final color = Color.fromARGB(
      (alphaQ * 255).round(),
      (rgb >> 16) & 0xFF,
      (rgb >> 8) & 0xFF,
      rgb & 0xFF,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: sizeQ,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
          foreground: stroke
              ? (Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 4.0
                  ..strokeJoin = StrokeJoin.round
                  ..color = color)
              : null,
          color: stroke ? null : color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    if (_damageTextCache.length >= _damageTextCacheMax) {
      _damageTextCache.clear();
    }
    _damageTextCache[key] = tp;
    return tp;
  }

  /// Vertical bounce offset (negative is up) for an air obstacle that is
  /// flying back after a hit. The hops shrink as the obstacle travels.
  double _airKnockBounce(Obstacle o) {
    if (o.knockDist <= 0 || !StickmanRunEngine.isAirObstacle(o.type)) {
      return 0;
    }
    const hopLen = 42.0;
    final phase = (o.knockDist / hopLen) % 1.0;
    final decay = exp(-o.knockDist / 300.0);
    final amp = 24.0 + 20.0 * decay;
    return -sin(phase * pi) * amp;
  }

  /// Draws eye-catching cinematic bursts where obstacles break: a bright
  /// flash, expanding material-colored shock rings and flying streaks.
  void _drawObstacleDeaths(Canvas canvas) {
    final bursts = snapshot.obstacleDeaths;
    if (bursts.isEmpty) return;
    for (final f in bursts) {
      if (f.x < -140 || f.x > width + 140) continue;
      final total = f.totalSec <= 0 ? 0.45 : f.totalSec;
      final t = (1 - f.remainingSec / total).clamp(0.0, 1.0);
      final fade = (1 - t).clamp(0.0, 1.0);
      if (fade <= 0.01) continue;
      final c = Offset(f.x, f.y);
      final base = _spriteFill(f.obstacleType);
      final color = Color.lerp(base, Colors.white, 0.35)!;
      final maxR = max(24.0, f.radius * 0.9);
      final ease = Curves.easeOut.transform(t);

      // Hot core flash: strongest at the start, then collapses.
      final flash = (1.0 - (t / 0.35)).clamp(0.0, 1.0);
      if (flash > 0.01) {
        canvas.drawCircle(
          c,
          maxR * (0.35 + 0.5 * ease),
          Paint()
            ..color = color.withValues(alpha: 0.40 * flash),
        );
        canvas.drawCircle(
          c,
          maxR * (0.20 + 0.3 * ease),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.85 * flash),
        );
      }

      // Expanding shock rings: a bright white inner ring and a wider colored
      // ring chasing behind it.
      final ringR = maxR * (0.25 + 1.3 * ease);
      canvas.drawCircle(
        c,
        ringR,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.75 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (4.0 * (1 - t)).clamp(0.8, 4.0),
      );
      canvas.drawCircle(
        c,
        ringR * 1.20,
        Paint()
          ..color = color.withValues(alpha: 0.45 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (6.0 * (1 - t)).clamp(0.8, 6.0),
      );

      // Fast radial streaks blasting out of the break point.
      final streakT = (t / 0.6).clamp(0.0, 1.0);
      if (streakT < 1.0) {
        final streakA = (1.0 - streakT) * 0.9;
        final paint = Paint()
          ..color = Colors.white.withValues(alpha: streakA)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2 * (1.0 - streakT) + 0.5
          ..strokeCap = StrokeCap.round;
        const count = 10;
        final seed = f.x * 0.031 + f.y * 0.017;
        for (var i = 0; i < count; i++) {
          final a = seed + i * (2 * pi / count) + sin(seed + i) * 0.22;
          final inner = maxR * (0.42 + 0.5 * streakT);
          final outer = inner + maxR * (0.30 + 0.5 * (1.0 - streakT));
          canvas.drawLine(
            Offset(c.dx + cos(a) * inner, c.dy + sin(a) * inner),
            Offset(c.dx + cos(a) * outer, c.dy + sin(a) * outer),
            paint,
          );
        }
      }
    }
  }

  /// Draws hit reactions on obstacles: a short dust and spark burst at the
  /// contact point plus a floating damage number.
  void _drawHitFx(Canvas canvas) {
    if (snapshot.hitFx.isEmpty) return;

    for (final f in snapshot.hitFx) {
      if (f.x < -60 || f.x > width + 60) continue;
      final total = f.totalSec <= 0 ? 0.55 : f.totalSec;
      final age = (1 - f.remainingSec / total).clamp(0.0, 1.0);
      final fade = (1 - ((age - 0.55) / 0.45)).clamp(0.0, 1.0);
      if (fade <= 0.01) continue;

      final sizeBase = f.legendary ? 1.25 : (f.killed ? 1.1 : 0.85);

      // Dust and sparks: burst outward in the first part of the effect, then
      // thin out and fade.
      final burstT = (age / 0.45).clamp(0.0, 1.0);
      if (burstT < 1.0) {
        _drawHitBurst(
          canvas,
          center: Offset(f.x, f.y),
          t: burstT,
          sizeBase: sizeBase,
          hot: f.legendary,
          material: f.obstacleType,
        );
      }

      // Damage number: rises and fades, pops in at the start.
      final pop = age < 0.18
          ? 0.7 + (age / 0.18) * 0.3
          : 1.0;
      final fontSize =
          (f.killed ? 19.0 : 16.0) * (f.legendary ? 1.15 : 1.0) * pop;
      final rise = 26.0 * age;
      final text = '-${f.damage}';
      final strokeTp = _damageTextPainter(
        text: text,
        fontSize: fontSize,
        rgb: 0x1B1B22,
        alpha: fade,
        stroke: true,
      );
      final fillTp = _damageTextPainter(
        text: text,
        fontSize: fontSize,
        rgb: f.legendary ? 0xFFE45C : 0xFFD23F,
        alpha: fade,
        stroke: false,
      );
      canvas.save();
      canvas.translate(
        f.x - fillTp.width / 2,
        f.y - 42 - rise - fillTp.height / 2,
      );
      strokeTp.paint(canvas, Offset.zero);
      fillTp.paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  /// Short, realistic impact burst: material-tinted dust puffs that spread and
  /// fade, plus a few thin sparks flying off the contact point.
  void _drawHitBurst(
    Canvas canvas, {
    required Offset center,
    required double t,
    required double sizeBase,
    required bool hot,
    ObstacleType? material,
  }) {
    final strength = (1.0 - t).clamp(0.0, 1.0);
    final seed = center.dx * 0.137 + center.dy * 0.071;
    final dustBase = material == null
        ? const Color(0xFFB9B0A2)
        : Color.lerp(_spriteFill(material), const Color(0xFFB9B0A2), 0.55)!;
    final dustPaint = Paint()
      ..color = dustBase.withValues(alpha: 0.28 * strength);

    const dustCount = 7;
    final spread = Curves.easeOut.transform(t);
    for (var i = 0; i < dustCount; i++) {
      final angle =
          seed + i * (2 * pi / dustCount) + sin(seed + i * 1.7) * 0.35;
      final speed = 0.7 + 0.5 * (0.5 + 0.5 * sin(seed * 3 + i * 2.3));
      final dist = (6.0 + 20.0 * spread) * sizeBase * speed;
      final pos = Offset(
        center.dx + cos(angle) * dist,
        center.dy + sin(angle) * dist - 6.0 * t,
      );
      final r = (2.0 + 5.0 * t) * sizeBase * (0.7 + 0.3 * sin(seed + i));
      canvas.drawCircle(pos, r, dustPaint);
    }

    // Thin sparks: fast at first, then gone before the dust fades.
    final sparkT = (t / 0.75).clamp(0.0, 1.0);
    if (sparkT < 1.0) {
      final sparkPaint = Paint()
        ..color = (hot
                ? const Color(0xFFFFE9A8)
                : const Color(0xFFFFF4D6))
            .withValues(alpha: 0.85 * (1.0 - sparkT))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 * sizeBase * (1.0 - sparkT) + 0.6
        ..strokeCap = StrokeCap.round;
      const sparkCount = 4;
      for (var i = 0; i < sparkCount; i++) {
        final angle = seed * 1.7 + i * (2 * pi / sparkCount) + 0.5;
        final start = (7.0 + 9.0 * sparkT) * sizeBase;
        final len = 10.0 * (1.0 - sparkT) * sizeBase;
        final p1 = Offset(
          center.dx + cos(angle) * start,
          center.dy + sin(angle) * start - 4.0 * sparkT,
        );
        final p2 = Offset(
          center.dx + cos(angle) * (start + len),
          center.dy + sin(angle) * (start + len) - 4.0 * sparkT,
        );
        canvas.drawLine(p1, p2, sparkPaint);
      }
    }
  }

  Color _flutterColor(int argb) => Color(argb);

  /// Stickman color with automatic contrast: on a light/white background the
  /// stickman is drawn black so it stays clearly visible.
  Color _effectiveStickmanColor() {
    final bg = _flutterColor(_activeVisuals.topColor);
    final luminance =
        (0.299 * bg.red + 0.587 * bg.green + 0.114 * bg.blue) / 255.0;
    return luminance > 0.65 ? Colors.black : stickmanColor;
  }

  void _drawCoin(Canvas canvas, Coin c) {
    final phase = c.phase;
    final bob = sin(phase) * 2.0;
    final center = Offset(c.x, c.y + bob);
    final r = c.radius;

    final sprite = sprites['assets/sprites/coin.png'];
    if (sprite == null) return;
    _drawSpriteCentered(canvas, sprite, center: center, size: r * 1.8);

    // Sparkle glint: a flickering 4-point twinkle over the coin.
    _drawSparkleGlint(canvas, center: center, phase: phase, scale: r);
  }

  /// Draws [image] centered at [center] with the sprite's longest side sized
  /// to [size], preserving aspect ratio.
  void _drawSpriteCentered(
    Canvas canvas,
    ui.Image image, {
    required Offset center,
    required double size,
  }) {
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final scale = size / max(image.width, image.height);
    final w = image.width * scale;
    final h = image.height * scale;
    final dst = Rect.fromCenter(center: center, width: w, height: h);
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  /// A flickering 4-point twinkle used to highlight collectibles.
  /// [scale] sizes the glint relative to the underlying icon.
  void _drawSparkleGlint(
    Canvas canvas, {
    required Offset center,
    required double phase,
    required double scale,
  }) {
    final twinkle = (sin(snapshot.timeSec * 6.0 + phase) + 1) / 2; // 0..1
    final flare = 0.5 + twinkle * 0.7; // 0.5..1.2
    final sparklePaint = Paint()
      ..color = Colors.white.withOpacity(0.35 + twinkle * 0.6)
      ..style = PaintingStyle.fill;

    final fl = scale * 1.8 * flare;
    final sw = scale * 0.28;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(phase + snapshot.timeSec * 2.0);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: fl * 2, height: sw),
      sparklePaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: sw, height: fl * 2),
      sparklePaint,
    );
    canvas.restore();
  }

  void _drawPowerUp(Canvas canvas, PowerUp p) {
    final outline = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;

    final fill = Paint()..color = _powerFill(p.type);

    final cx = p.x;
    final cy = p.y;
    final s = p.size;

    if (p.type == PowerUpType.heal25 || p.type == PowerUpType.heal50) {
      // Heart: small for +25%, larger with sparkle for +50%.
      final isBig = p.type == PowerUpType.heal50;
      final r = s * (isBig ? 0.5 : 0.34);
      _drawHeart(canvas, center: Offset(cx, cy), radius: r, paint: fill);
      _drawHeart(canvas, center: Offset(cx, cy), radius: r, paint: outline);
      // Highlight glint on both hearts so they read as collectible.
      _drawSparkleGlint(
        canvas,
        center: Offset(cx - s * 0.1, cy - s * 0.15),
        phase: p.phase,
        scale: s * (isBig ? 0.35 : 0.22),
      );
      return;
    }

    if (p.type == PowerUpType.shield) {
      final sprite = sprites['assets/sprites/shield.png'];
      if (sprite != null) {
        _drawSpriteCentered(
          canvas,
          sprite,
          center: Offset(cx, cy),
          size: s * 1.0,
        );
      }
      _drawSparkleGlint(
        canvas,
        center: Offset(cx, cy),
        phase: p.phase,
        scale: s * 0.5,
      );
      return;
    }

    // Magnet.
    final magnetSprite = sprites['assets/sprites/magnet.png'];
    if (magnetSprite != null) {
      _drawSpriteCentered(
        canvas,
        magnetSprite,
        center: Offset(cx, cy),
        size: s * 1.0,
      );
      _drawSparkleGlint(
        canvas,
        center: Offset(cx, cy),
        phase: p.phase,
        scale: s * 0.5,
      );
      return;
    }
  }

  /// Draws a classic heart shape centered at [center] with the given radius.
  void _drawHeart(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Paint paint,
  }) {
    final r = radius;
    final cx = center.dx;
    final cy = center.dy;
    final path = Path()
      ..moveTo(cx, cy + r * 0.9)
      ..cubicTo(
        cx - r * 1.5,
        cy + r * 0.2,
        cx - r * 1.1,
        cy - r * 0.7,
        cx,
        cy - r * 0.15,
      )
      ..cubicTo(
        cx + r * 1.1,
        cy - r * 0.7,
        cx + r * 1.5,
        cy + r * 0.2,
        cx,
        cy + r * 0.9,
      )
      ..close();
    canvas.drawPath(path, paint);
  }

  void _drawHud(Canvas canvas, {required double groundY}) {
    final outline = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    // Leaderboard plates: darker fill so the icon chip + values pop.
    final badgeFill = Paint()
      ..color = const Color(0xCC000000).withValues(alpha: 0.45);

    double y = 14;
    double x = width - 160;

    // Score plate (star chip).
    _drawBadge(
      canvas,
      x: x,
      y: y,
      w: 145,
      h: 40,
      title: 'SCORE',
      value: snapshot.score.toString(),
      badgeFill: badgeFill,
      outline: outline,
      icon: BadgeIcon.star,
      accent: const Color(0xFFFFD700),
    );
    y += 46;

    // Coins plate (coin chip).
    _drawBadge(
      canvas,
      x: x,
      y: y,
      w: 145,
      h: 40,
      title: 'COINS',
      value: snapshot.coins.toString(),
      badgeFill: badgeFill,
      outline: outline,
      icon: BadgeIcon.coin,
      accent: const Color(0xFFFFBF00),
    );
  }

  /// Bottom-center combo multiplier plaque, shown while a combo chain is live.
  void _drawCombo(Canvas canvas, {required double groundY}) {
    final isRunning = snapshot.status == GameStatus.running;
    if (!isRunning || snapshot.combo < 2) return;

    final cx = width / 2;
    final cy = groundY - height * 0.22;

    final pulse = 0.7 + 0.3 * sin(snapshot.timeSec * 6);
    final bg = Paint()
      ..color = Colors.black.withValues(alpha: 0.6)
      ..style = PaintingStyle.fill;
    final border = Paint()
      ..color = const Color(0xFFFFD700).withValues(alpha: 0.8 + pulse * 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: 120, height: 44),
      const Radius.circular(12),
    );
    canvas.drawRRect(rect, bg);
    canvas.drawRRect(rect, border);

    final tp = TextPainter(
      text: TextSpan(
        text: '${snapshot.combo}×   COMBO',
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.5,
          color: const Color(0xFFFFD700),
          shadows: [
            Shadow(
              color: const Color(0xFFFFD700).withValues(alpha: 0.6 * pulse),
              blurRadius: 12,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2));
  }

  void _drawBadge(
    Canvas canvas, {
    required double x,
    required double y,
    required double w,
    required double h,
    required String title,
    required String value,
    required Paint badgeFill,
    required Paint outline,
    required BadgeIcon icon,
    required Color accent,
  }) {
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, w, h),
      const Radius.circular(10),
    );
    canvas.drawRRect(rrect, badgeFill);
    canvas.drawRRect(rrect, outline);

    // Leading accent bar (leaderboard "rank" feel).
    final accentBar = Paint()..color = accent;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y + 5, 4, h - 10),
        const Radius.circular(2),
      ),
      accentBar,
    );

    // Icon chip on the left.
    final chipCenter = Offset(x + 22, y + h / 2);
    canvas.drawCircle(
      chipCenter,
      12,
      Paint()
        ..color = accent.withValues(alpha: 0.22)
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      chipCenter,
      12,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    if (icon == BadgeIcon.star) {
      _drawStar(canvas, center: chipCenter, radius: 7, color: accent);
    } else {
      _drawCoinIcon(canvas, center: chipCenter, radius: 7);
    }

    final textX = x + 38;

    final titlePainter = TextPainter(
      text: TextSpan(
        text: title,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w900,
          color: Colors.white70,
          letterSpacing: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final valuePainter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w900,
          color: accent,
          letterSpacing: 0.5,
          shadows: const [
            Shadow(color: Colors.black, blurRadius: 0, offset: Offset(1, 1)),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    // Layout inside badge: title near top, value around lower-middle.
    final titleY = y + 6;
    final valueCenterY = y + h * 0.62;
    titlePainter.paint(canvas, Offset(textX, titleY));
    valuePainter.paint(
      canvas,
      Offset(textX, valueCenterY - valuePainter.height / 2),
    );
  }

  /// Draws a 4-point star/sparkle silhouette.
  void _drawStar(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color color,
  }) {
    final cx = center.dx;
    final cy = center.dy;
    final r = radius;
    final path = Path();
    const points = 4;
    for (var i = 0; i < points * 2; i++) {
      final rad = (i.isEven ? r : r * 0.4);
      final a = -3.14159 / 2 + i * 3.14159 / points;
      final px = cx + rad * cos(a);
      final py = cy + rad * sin(a);
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  /// Draws a gold coin: filled circle with an inner ring and a dollar glyph
  /// in the center, matching the [Icons.monetization_on] look used in the
  /// skills page and home header.
  void _drawCoinIcon(
    Canvas canvas, {
    required Offset center,
    required double radius,
  }) {
    final sprite = sprites['assets/sprites/coin.png'];
    if (sprite == null) return;
    _drawSpriteCentered(canvas, sprite, center: center, size: radius * 2.4);
  }

  double _stickmanWidthPx() => max(32.0, width * 0.12);
  double _stickmanHeightPx() => max(90.0, height * 0.22);

  /// Bottom-center life indicator: circular stickman head + HP bar + % text.
  /// Rendered in the ground band, below the dashed highway line.
  void _drawLifeBar(Canvas canvas, {required double groundY}) {
    // Slight scale-down so the indicator occupies less screen space.
    final s = 0.78;
    final barW = 230.0 * s;
    final barH = 46.0 * s;
    final bottomPad = 8.0;
    final left = (width - barW) / 2;
    final top = height - barH - bottomPad;

    // Guard against overlapping the right-side control buttons on narrow screens.
    if (left < 6) {
      return;
    }

    final life = snapshot.lifePercent.clamp(0.0, 100.0);

    // Container pill.
    final container = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, barW, barH),
      Radius.circular(barH / 2),
    );
    canvas.drawRRect(container, Paint()..color = const Color(0x99000000));
    canvas.drawRRect(
      container,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Low-HP pulse: bar + text steady once life < 30%.
    final lowHp = life < 30;
    final pulse = lowHp
        ? (0.6 + 0.4 * (0.5 + 0.5 * sin(snapshot.timeSec * 8)))
        : 1.0;

    // Left: circular stickman head avatar.
    final headRadius = 16.0 * s;
    final headPadding = 30.0 * s;
    final headCenter = Offset(left + headPadding, top + barH / 2);
    canvas.drawCircle(
      headCenter,
      headRadius,
      Paint()
        ..color = snapshot.damageFlashSec > 0
            ? Colors.red
            : _effectiveStickmanColor(),
    );
    canvas.drawCircle(
      headCenter,
      headRadius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    // Simple face so the avatar reads as the stickman's head.
    // Damage -> angry; collecting a heal -> happy; otherwise neutral.
    final angry = snapshot.damageGraceSec > 0 || snapshot.damageFlashSec > 0;
    final happy = snapshot.healFlashSec > 0;
    final eyePaint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    if (happy) {
      // Wide smiling eyes (shorter upward arcs).
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(headCenter.dx - 3.5 * s, headCenter.dy - 3 * s),
          width: 5 * s,
          height: 5 * s,
        ),
        pi,
        pi,
        false,
        eyePaint,
      );
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(headCenter.dx + 3.5 * s, headCenter.dy - 3 * s),
          width: 5 * s,
          height: 5 * s,
        ),
        pi,
        pi,
        false,
        eyePaint,
      );
    } else if (angry) {
      // Drooping (upside-down V) brows for an angry look.
      canvas.drawLine(
        Offset(headCenter.dx - 6 * s, headCenter.dy - 4 * s),
        Offset(headCenter.dx - 3 * s, headCenter.dy - 1 * s),
        eyePaint,
      );
      canvas.drawLine(
        Offset(headCenter.dx + 3 * s, headCenter.dy - 1 * s),
        Offset(headCenter.dx + 6 * s, headCenter.dy - 4 * s),
        eyePaint,
      );
    } else {
      canvas.drawLine(
        Offset(headCenter.dx - 5 * s, headCenter.dy - 2 * s),
        Offset(headCenter.dx - 2 * s, headCenter.dy - 2 * s),
        eyePaint,
      );
      canvas.drawLine(
        Offset(headCenter.dx + 2 * s, headCenter.dy - 2 * s),
        Offset(headCenter.dx + 5 * s, headCenter.dy - 2 * s),
        eyePaint,
      );
    }
    if (happy) {
      // Big happy smile.
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(headCenter.dx, headCenter.dy + 3 * s),
          width: 10 * s,
          height: 7 * s,
        ),
        0,
        pi,
        false,
        eyePaint,
      );
    } else if (angry) {
      // Frowning mouth curve.
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(headCenter.dx, headCenter.dy + 5 * s),
          width: 10 * s,
          height: 6 * s,
        ),
        pi + 0.15,
        pi - 0.3,
        false,
        eyePaint,
      );
    } else {
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(headCenter.dx, headCenter.dy + 3 * s),
          width: 10 * s,
          height: 6 * s,
        ),
        0.15,
        pi - 0.3,
        false,
        eyePaint,
      );
    }

    // Right: HP bar.
    final br = 9.0 * s;
    final barX = headCenter.dx + headRadius + br;
    final barW0 = barW - (barX - left) - br;
    final barHh = 14.0 * s;
    final barYB = top + barH / 2 - barHh / 2;
    final barRect = Rect.fromLTWH(barX, barYB, barW0, barHh);
    final track = RRect.fromRectAndRadius(barRect, Radius.circular(7 * s));
    canvas.drawRRect(track, Paint()..color = const Color(0x66000000));
    final fill = RRect.fromRectAndRadius(
      Rect.fromLTWH(barX, barYB, barW0 * life / 100, barHh),
      Radius.circular(7 * s),
    );
    canvas.drawRRect(
      fill,
      Paint()..color = _hpColor(life).withValues(alpha: 0.55 * pulse + 0.45),
    );

    // Percentage text centered inside the bar.
    final tp = TextPainter(
      text: TextSpan(
        text: '${life.round()}%',
        style: TextStyle(
          fontSize: 14.0 * s * pulse,
          fontWeight: FontWeight.w900,
          color: Colors.white.withValues(alpha: 0.6 * pulse + 0.4),
          shadows: const [
            Shadow(color: Colors.black, blurRadius: 0, offset: Offset(1, 1)),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(barX + barW0 / 2 - tp.width / 2, top + barH / 2 - tp.height / 2),
    );
  }

  Color _hpColor(double life) {
    if (life < 25) return const Color(0xFFE74C3C);
    if (life < 50)
      return Color.lerp(
        const Color(0xFFF1C40F),
        const Color(0xFFE74C3C),
        (50 - life) / 25,
      )!;
    return Color.lerp(
      const Color(0xFF2ECC71),
      const Color(0xFFF1C40F),
      (100 - life) / 50,
    )!;
  }

  Color _spriteFill(ObstacleType type) {
    final asset = _spriteAssetFor(type);
    final dominant = asset == null ? null : spriteColors[asset];
    return dominant ?? _obstacleFill(type);
  }

  Color _obstacleFill(ObstacleType type) {
    switch (type) {
      case ObstacleType.spike:
        return Colors.white70;
      case ObstacleType.cactus:
        return const Color.fromARGB(255, 18, 124, 32);
      case ObstacleType.stalagmite:
        return const Color.fromARGB(255, 206, 147, 216);
      case ObstacleType.rollingRock:
        return Colors.brown;
      case ObstacleType.drone:
      case ObstacleType.laser:
      case ObstacleType.bat:
      case ObstacleType.fireJet:
      case ObstacleType.fireball:
      case ObstacleType.pendulumMine:
        return _flyingObstacleFill(type);
    }
  }

  /// Flying/hanging obstacles get bright, level-aware accent colors so they
  /// always stand out against each level's sky instead of blending in
  /// (e.g. black bat/drone were invisible on the dark blue Night City sky).
  Color _flyingObstacleFill(ObstacleType type) {
    switch (_themeSeedIndex) {
      case 1: // FOREST – dark green sky
        switch (type) {
          case ObstacleType.drone:
            return Colors.cyanAccent;
          case ObstacleType.bat:
            return Colors.purpleAccent;
          default:
            return _defaultFlyingFill(type);
        }
      case 2: // DESERT – tan sky
        switch (type) {
          case ObstacleType.pendulumMine:
            return Colors.grey.shade300;
          default:
            return _defaultFlyingFill(type);
        }
      case 3: // NIGHT CITY – dark blue sky
        switch (type) {
          case ObstacleType.drone:
            return Colors.yellowAccent;
          case ObstacleType.bat:
            return Colors.orangeAccent;
          default:
            return _defaultFlyingFill(type);
        }
      case 4: // DARK CAVE – purple sky
        switch (type) {
          case ObstacleType.drone:
            return Colors.cyanAccent;
          case ObstacleType.bat:
            return Colors.orangeAccent;
          case ObstacleType.pendulumMine:
            return Colors.grey.shade300;
          default:
            return _defaultFlyingFill(type);
        }
      case 5: // VOLCANO – dark red sky
        switch (type) {
          case ObstacleType.drone:
            return Colors.yellowAccent;
          case ObstacleType.laser:
            return Colors.cyanAccent;
          case ObstacleType.fireJet:
            return Colors.amber;
          case ObstacleType.fireball:
            return Colors.yellowAccent;
          default:
            return _defaultFlyingFill(type);
        }
      default:
        return _defaultFlyingFill(type);
    }
  }

  Color _defaultFlyingFill(ObstacleType type) {
    switch (type) {
      case ObstacleType.drone:
        return Colors.black87;
      case ObstacleType.laser:
        return Colors.redAccent;
      case ObstacleType.bat:
        return Colors.black;
      case ObstacleType.fireJet:
        return Colors.orangeAccent;
      case ObstacleType.fireball:
        return Colors.deepOrangeAccent;
      case ObstacleType.pendulumMine:
        return Colors.grey;
      default:
        return Colors.black;
    }
  }

  Color _powerFill(PowerUpType type) {
    switch (type) {
      case PowerUpType.shield:
        return Colors.yellow;
      case PowerUpType.magnet:
        return Colors.cyanAccent;
      case PowerUpType.heal25:
        return const Color(0xFFE74C3C);
      case PowerUpType.heal50:
        return const Color(0xFFFF2D55);
    }
  }

  /// Deterministic pseudo-random in [0,1) from an integer seed. Stable across
  /// frames for the same seed, so procedural particles never flicker.
  double _hashUnit(int seed) {
    var h = seed * 374761393 + 668265263;
    h = (h ^ (h >> 13)) * 1274126177;
    h = h ^ (h >> 16);
    return ((h & 0x7FFFFFFF) % 10000) / 10000.0;
  }

  /// Draws the ROAD SWEEP fire rain: fireballs tumbling down from the sky with
  /// a blazing flame trail, using the fireball obstacle sprite. Explosions on
  /// impact are drawn by [_drawSweepShockwaves].
  void _drawSweepFireballs(Canvas canvas) {
    final balls = snapshot.sweepFireballs;
    if (balls.isEmpty) return;

    final sprite = sprites['assets/images/fireball_obstacle.png'];

    for (final fb in balls) {
      const size = 52.0;
      final c = Offset(fb.x, fb.y);

      // Blazing vertical flame trail above the fireball.
      final trailRect = Rect.fromLTWH(fb.x - 9, fb.y - 150, 18, 150);
      canvas.drawRect(
        trailRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              const Color(0xFFFFD700).withValues(alpha: 0.85),
              const Color(0xFFFF6A00).withValues(alpha: 0.4),
              const Color(0xFFFF2D00).withValues(alpha: 0.0),
            ],
          ).createShader(trailRect),
      );
      canvas.drawRect(
        Rect.fromLTWH(fb.x - 4, fb.y - 150, 8, 150),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.white.withValues(alpha: 0.5),
              const Color(0xFFFFB300).withValues(alpha: 0.2),
              const Color(0xFFFF2D00).withValues(alpha: 0.0),
            ],
          ).createShader(trailRect),
      );

      // Warm glow behind the fireball body.
      canvas.drawCircle(
        c,
        size * 0.85,
        Paint()..color = const Color(0xFFFF8A00).withValues(alpha: 0.3),
      );

      if (sprite != null) {
        final src = Rect.fromLTWH(
          0,
          0,
          sprite.width.toDouble(),
          sprite.height.toDouble(),
        );
        canvas.save();
        canvas.translate(fb.x, fb.y);
        canvas.rotate(fb.y * 0.04); // tumble while falling
        canvas.drawImageRect(
          sprite,
          src,
          Rect.fromCenter(center: Offset.zero, width: size, height: size),
          Paint()..filterQuality = FilterQuality.low,
        );
        canvas.restore();
      }
    }
  }

  /// Draws expanding ring + flash impacts from legendary explosions, synced
  /// to the engine's shatter moments, plus a burst of rising particles.
  /// Gold for fire-based impacts (road sweep), cyan for temporal ones.
  void _drawSweepShockwaves(Canvas canvas) {
    final waves = snapshot.sweepShockwaves;
    if (waves.isEmpty) return;
    for (final s in waves) {
      final t = 1 - (s.remainingSec / 0.6).clamp(0.0, 1.0); // 0 -> 1
      final fade = (1 - t).clamp(0.0, 1.0);
      final c = Offset(s.x, s.y);
      final gold = s.hue == ShockwaveHue.gold;
      final flashColor = gold
          ? const Color(0xFFFF8A00)
          : const Color(0xFF00E5FF);
      final ringColor = gold ? const Color(0xFFFFD700) : Colors.cyanAccent;

      // Flash burst at the impact point.
      canvas.drawCircle(
        c,
        6 + t * 38,
        Paint()..color = flashColor.withValues(alpha: 0.45 * fade),
      );
      canvas.drawCircle(
        c,
        4 + t * 24,
        Paint()..color = Colors.white.withValues(alpha: 0.8 * fade),
      );

      // Expanding shockwave rings.
      final radius = 10 + t * 105;
      canvas.drawCircle(
        c,
        radius,
        Paint()
          ..color = ringColor.withValues(alpha: 0.5 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (7 * (1 - t)).clamp(1.0, 7.0),
      );
      canvas.drawCircle(
        c,
        radius * 0.72,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.8 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (3 * (1 - t)).clamp(1.0, 3.0),
      );

      // Rising particles from the blast, staggered so they keep flowing out.
      for (var i = 0; i < 8; i++) {
        final r = _hashUnit(s.x.round() * 911 + i * 37);
        final emberT = (t + r * 0.3) % 1.0;
        if (emberT >= 0.9) continue;
        final ex = s.x + (r - 0.5) * 80 * emberT;
        final ey = s.y - emberT * 95 - r * 24;
        final esize = (3.4 - emberT * 2.0).clamp(1.0, 3.4);
        final ealpha = ((1 - emberT) * 0.85).clamp(0.0, 1.0);
        canvas.drawCircle(
          Offset(ex, ey),
          esize,
          Paint()..color = flashColor.withValues(alpha: ealpha),
        );
      }
    }
  }

  /// Draws TEMPEST lightning strikes: a jagged cyan bolt from the sky to the
  /// strike point with a flickering shape and a bright flash at impact.
  void _drawTempestZaps(Canvas canvas) {
    final zaps = snapshot.tempestZaps;
    if (zaps.isEmpty) return;
    for (final z in zaps) {
      final t = 1 - (z.remainingSec / 0.35).clamp(0.0, 1.0); // 0 -> 1
      final fade = (1 - t).clamp(0.0, 1.0);
      final c = Offset(z.x, z.y);

      // Flash at the strike point.
      canvas.drawCircle(
        c,
        4 + t * 30,
        Paint()..color = Colors.white.withValues(alpha: 0.8 * fade),
      );
      canvas.drawCircle(
        c,
        3 + t * 18,
        Paint()..color = Colors.cyanAccent.withValues(alpha: 0.55 * fade),
      );

      // Jagged lightning bolt from the sky down to the strike point. The
      // horizontal jitter flickers with time so the bolt looks alive.
      final bolt = Path()..moveTo(z.x, 0);
      var bx = z.x;
      const segs = 7;
      final flicker = 0.6 + 0.4 * sin(snapshot.timeSec * 60 + z.seed);
      for (var i = 1; i <= segs; i++) {
        final py = z.y * i / segs;
        if (i < segs) {
          bx = z.x + (_hashUnit(z.seed + i * 31) - 0.5) * 34 * flicker;
        }
        bolt.lineTo(bx, py);
      }
      canvas.drawPath(
        bolt,
        Paint()
          ..color = Colors.cyanAccent.withValues(alpha: 0.85 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(
        bolt,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.95 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  /// Draws smash debris particles — small colored fragments that fly outward
  /// and fade out when an obstacle is destroyed.
  void _drawSmashDebris(Canvas canvas) {
    if (snapshot.smashDebris.isEmpty) return;

    for (final d in snapshot.smashDebris) {
      final alpha = (d.remainingSec / 0.5).clamp(0.0, 1.0);
      if (alpha <= 0.01) continue;

      final baseColor = _spriteFill(d.obstacleType);
      final color = baseColor.withOpacity(alpha);

      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;

      canvas.save();
      canvas.translate(d.x, d.y);
      // Use position-based seed so rotation stays stable for each particle.
      canvas.rotate(((d.x * 1000 + d.y * 1000).toInt() % 628) / 100.0);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: d.size,
          height: d.size * 0.6,
        ),
        paint,
      );
      canvas.restore();
    }
  }

  /// Draws floating "+N" score popups that rise and fade when an obstacle
  /// is smashed.
  void _drawSmashScorePopups(Canvas canvas) {
    if (snapshot.smashScorePopups.isEmpty) return;

    for (final p in snapshot.smashScorePopups) {
      final t = 1 - (p.remainingSec / 0.8).clamp(0.0, 1.0); // 0 -> 1 over life
      final alpha = (1 - t).clamp(0.0, 1.0);
      if (alpha <= 0.01) continue;

      // Pop-in scale: grows from 0.6 -> 1.0 in the first 25% of life.
      final scale = t < 0.25 ? (0.6 + (t / 0.25) * 0.4) : 1.0;

      final text = p.score >= 0 ? '+${p.score}' : '${p.score}';
      final color = p.score >= 0 ? Colors.yellow : const Color(0xFFFF4D4D);
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: 22 * scale,
            fontWeight: FontWeight.w900,
            color: color.withOpacity(alpha),
            letterSpacing: 0.5,
            shadows: [
              Shadow(
                color: Colors.black.withOpacity(alpha * 0.8),
                offset: const Offset(1.5, 1.5),
                blurRadius: 0,
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      canvas.save();
      canvas.translate(p.x - tp.width / 2, p.y - tp.height / 2);
      tp.paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant StickmanRunPainter oldDelegate) {
    return oldDelegate.snapshot != snapshot ||
        oldDelegate.level != level ||
        oldDelegate.stickmanColor != stickmanColor ||
        oldDelegate.highContrast != highContrast ||
        oldDelegate.showHud != showHud ||
        oldDelegate.showLevelLabel != showLevelLabel ||
        !identical(oldDelegate.sprites, sprites) ||
        !identical(oldDelegate.spriteColors, spriteColors);
  }
}
