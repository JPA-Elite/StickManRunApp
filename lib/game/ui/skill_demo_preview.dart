import 'dart:math';

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../engine/entities.dart';
import '../engine/level_config.dart' as lc;
import '../engine/stickman_run_engine.dart';
import '../settings/legendary_defs.dart';
import '../settings/skill_defs.dart';
import 'run_sprites.dart';
import 'stickman_run_painter.dart';

/// Sprites needed by the skill demo previews. All of them go through the same
/// `decodeRunSprite` pipeline (and the same asset paths) as the live game, so
/// the previews use the exact hero frames, backgrounds, obstacles and pickups
/// seen during levels.
const List<String> _demoSpriteAssets = [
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
  'assets/images/forest_background.png',
  'assets/images/cactus_obstacle.png',
  'assets/images/spike_obstacle.png',
  'assets/images/stalagmite_obstacle.png',
  'assets/images/drone_obstacle.png',
  'assets/images/fireball_obstacle.png',
  'assets/sprites/coin.png',
  'assets/sprites/magnet.png',
  'assets/sprites/shield.png',
];

/// One decoded sprite plus its dominant color, matching the live game's
/// sprite/spriteColors maps.
class _CachedSprite {
  final ui.Image? image;
  final Color? dominant;

  const _CachedSprite(this.image, this.dominant);
}

/// App-lifetime per-asset cache: decoding font/obstacle/hero art is expensive,
/// and modal previews open repeatedly. Images live for the app lifetime (like
/// the live run screen's sprite cache) so they are never disposed while a
/// preview can still paint them.
final Map<String, Future<_CachedSprite>> _spriteCache = {};

bool _needsDominantColor(String asset) {
  if (asset.endsWith('_background.png')) return false;
  if (asset.contains('/stickman_')) return false;
  return true;
}

Future<_CachedSprite> _loadSprite(String asset) {
  return _spriteCache.putIfAbsent(asset, () async {
    final image = await decodeRunSprite(asset);
    final dominant = image == null || !_needsDominantColor(asset)
        ? null
        : await dominantSpriteColor(image);
    return _CachedSprite(image, dominant);
  });
}

class _DemoAssets {
  final Map<String, ui.Image> sprites;
  final Map<String, Color> spriteColors;

  const _DemoAssets(this.sprites, this.spriteColors);

  static final _DemoAssets empty = _DemoAssets(const {}, const {});
}

Future<_DemoAssets>? _assetsFuture;

Future<_DemoAssets> _loadDemoAssets() {
  return _assetsFuture ??= () async {
    final entries = await Future.wait(
      _demoSpriteAssets.map((asset) async {
        final cached = await _loadSprite(asset);
        return MapEntry(asset, cached);
      }),
    );
    final sprites = <String, ui.Image>{};
    final colors = <String, Color>{};
    for (final entry in entries) {
      final image = entry.value.image;
      final dominant = entry.value.dominant;
      if (image != null) sprites[entry.key] = image;
      if (dominant != null) colors[entry.key] = dominant;
    }
    return _DemoAssets(sprites, colors);
  }();
}

/// Starts decoding the demo sprites early (e.g. from tests or a screen's
/// initState) so the first preview modal opens without a loading frame.
@visibleForTesting
Future<void> precacheSkillDemoAssets() => _loadDemoAssets();

/// Animated skill demo drawn with [StickmanRunPainter] and the same processed
/// sprites as gameplay. Used by the skills page preview modal.
class SkillDemoPreview extends StatefulWidget {
  final SkillId? skillId;
  final LegendarySkill? legendaryId;

  /// Pins the demo to a fixed 0..1 phase instead of animating. Intended for
  /// tests and golden captures.
  final double? debugPhase;

  const SkillDemoPreview.standard(this.skillId, {super.key, this.debugPhase})
    : legendaryId = null,
      assert(skillId != null);

  const SkillDemoPreview.legendary(
    this.legendaryId, {
    super.key,
    this.debugPhase,
  }) : skillId = null,
       assert(legendaryId != null);

  @override
  State<SkillDemoPreview> createState() => _SkillDemoPreviewState();
}

class _SkillDemoPreviewState extends State<SkillDemoPreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Future<_DemoAssets> _assets;
  late final double _loopSec;

  @override
  void initState() {
    super.initState();
    _loopSec = _loopSecondsFor(widget.skillId, widget.legendaryId);
    _assets = _loadDemoAssets();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(microseconds: (_loopSec * 1000000).round()),
    );
    final debugPhase = widget.debugPhase;
    if (debugPhase != null) {
      _controller.value = debugPhase.clamp(0.0, 1.0);
    } else if (_isTestBinding) {
      // A repeating animation would keep `pumpAndSettle` busy forever in
      // widget tests. Render a representative mid-effect frame instead.
      _controller.value = _defaultTestPhaseFor(
        widget.skillId,
        widget.legendaryId,
      );
    } else {
      _controller.repeat();
    }
  }

  /// True under flutter_test's binding (Automated/Live test bindings both
  /// contain `TestWidgetsFlutterBinding` in their runtime type name).
  bool get _isTestBinding {
    final name = WidgetsBinding.instance.runtimeType.toString();
    return name.contains('TestWidgetsFlutterBinding');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        color: const Color(0xFF0B1020),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: FutureBuilder<_DemoAssets>(
          future: _assets,
          builder: (context, snapshot) {
            final assets = snapshot.data ?? _DemoAssets.empty;
            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final height = constraints.maxHeight;
                if (width <= 0 || height <= 0) {
                  return const SizedBox.shrink();
                }
                return AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final timeSec = _controller.value * _loopSec;
                    final frame = _buildDemoFrame(
                      skillId: widget.skillId,
                      legendaryId: widget.legendaryId,
                      width: width,
                      height: height,
                      timeSec: timeSec,
                      loopSec: _loopSec,
                    );
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        RepaintBoundary(
                          child: CustomPaint(
                            painter: StickmanRunPainter(
                              snapshot: frame.snapshot,
                              level: lc.LevelConfig.all().first,
                              width: width,
                              height: height,
                              sprites: assets.sprites,
                              spriteColors: assets.spriteColors,
                              showHud: false,
                              showLevelLabel: false,
                            ),
                          ),
                        ),
                        if (frame.effect != _DemoEffect.none)
                          IgnorePointer(
                            child: CustomPaint(
                              painter: _DemoEffectPainter(
                                effect: frame.effect,
                                progress: frame.effectProgress,
                                snapshot: frame.snapshot,
                              ),
                            ),
                          ),
                        Positioned(
                          left: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                              ),
                            ),
                            child: const Text(
                              'LIVE DEMO',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 7.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.9,
                              ),
                            ),
                          ),
                        ),
                        if (!snapshot.hasData)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: Center(
                                child: Text(
                                  'LOADING DEMO…',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.7),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (frame.badge.isNotEmpty)
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: 8,
                            child: Align(
                              alignment: Alignment.bottomLeft,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.62),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: frame.accent.withValues(alpha: 0.55),
                                  ),
                                ),
                                child: Text(
                                  frame.badge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: frame.accent,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Scene construction helpers
// ---------------------------------------------------------------------------

const double _strideCycleSec = 2 * pi / 10;

/// A representative moment of each demo used when animations are frozen in
/// widget tests (no repeating ticker, so `pumpAndSettle` can complete).
double _defaultTestPhaseFor(SkillId? skillId, LegendarySkill? legendaryId) {
  if (legendaryId != null) {
    switch (legendaryId) {
      case LegendarySkill.autoStrike:
        return 0.28;
      case LegendarySkill.reverseRun:
        return 0.36;
      case LegendarySkill.roadSweep:
        return 0.30;
      case LegendarySkill.tempest:
        return 0.36;
      case LegendarySkill.goldRush:
        return 0.22;
    }
  }
  switch (skillId) {
    case SkillId.coinMagnet:
      return 0.36;
    case SkillId.healEfficiency:
      return 0.52;
    case SkillId.smashMastery:
    case SkillId.ironFist:
      return 0.42;
    case SkillId.coinBaron:
      return 0.36;
    case SkillId.endlessStamina:
      return 0.36;
    case SkillId.comboRamp:
      return 0.45;
    case SkillId.perfectLanding:
      return 0.72;
    case SkillId.rebound:
      return 0.54;
    case SkillId.shieldCharge:
      return 0.47;
    case SkillId.overdrive:
      return 0.36;
    case SkillId.coinStreak:
      return 0.58;
    case SkillId.fortitude:
    case null:
      return 0.36;
  }
}

double _loopSecondsFor(SkillId? skillId, LegendarySkill? legendaryId) {
  // A 3-stride loop (~1.885s) keeps punchy demos snappy; longer loops (~3.77s)
  // leave room for multi-step sequences. Both are exact multiples of the run
  // stride cycle so the hero's run frames loop seamlessly.
  const shortLoop = _strideCycleSec * 3;
  const longLoop = _strideCycleSec * 6;
  if (legendaryId != null) {
    switch (legendaryId) {
      case LegendarySkill.autoStrike:
        return shortLoop;
      case LegendarySkill.reverseRun:
      case LegendarySkill.roadSweep:
      case LegendarySkill.tempest:
      case LegendarySkill.goldRush:
        return longLoop;
    }
  }
  switch (skillId) {
    case SkillId.coinMagnet:
    case SkillId.healEfficiency:
    case SkillId.coinBaron:
    case SkillId.endlessStamina:
    case SkillId.perfectLanding:
    case SkillId.rebound:
    case SkillId.shieldCharge:
      return shortLoop;
    case SkillId.smashMastery:
    case SkillId.ironFist:
    case SkillId.comboRamp:
    case SkillId.overdrive:
    case SkillId.coinStreak:
    case SkillId.fortitude:
    case null:
      return longLoop;
  }
}

class _DemoFrame {
  final StickmanRunSnapshot snapshot;
  final String badge;
  final Color accent;
  final _DemoEffect effect;
  final double effectProgress;

  const _DemoFrame({
    required this.snapshot,
    required this.badge,
    this.accent = const Color(0xFFFFD700),
    this.effect = _DemoEffect.none,
    this.effectProgress = 0,
  });
}

enum _DemoEffect { none, landingBurst, overdriveAura, speedLines }

double _coinRadius(double width) => (width * 0.024).clamp(6.2, 8.8);

double _runnerX(double width) => max(18.0, width * 0.20);

Obstacle _cactusAt(
  double x,
  double groundY, {
  double width = 28,
  double height = 56,
}) {
  return Obstacle(
    type: ObstacleType.cactus,
    x: x,
    y: groundY - height,
    width: width,
    height: height,
  );
}

Obstacle _spikeAt(
  double x,
  double groundY, {
  double width = 22,
  double height = 38,
}) {
  return Obstacle(
    type: ObstacleType.spike,
    x: x,
    y: groundY - height,
    width: width,
    height: height,
  );
}

Obstacle _stalagmiteAt(
  double x,
  double groundY, {
  double width = 24,
  double height = 54,
}) {
  return Obstacle(
    type: ObstacleType.stalagmite,
    x: x,
    y: groundY - height,
    width: width,
    height: height,
  );
}

Obstacle _droneAt(
  double x,
  double groundY, {
  double width = 30,
  double height = 23,
}) {
  return Obstacle(
    type: ObstacleType.drone,
    x: x,
    y: groundY - 112,
    width: width,
    height: height,
  );
}

Obstacle _withX(Obstacle o, double x) => o.copyWith(x: x);

List<SmashDebris> _debrisBurst(
  Obstacle o,
  double age, {
  int seed = 0,
  int count = 8,
}) {
  const life = 0.45;
  if (age < 0 || age >= life) return const [];
  final cx = o.x + o.width / 2;
  final cy = o.y + o.height / 2;
  final list = <SmashDebris>[];
  for (var i = 0; i < count; i++) {
    final angle = (i / count) * 2 * pi + (seed * 0.37) + ((i * 29) % 7) * 0.12;
    final speed = 70 + ((i * 37 + seed * 17) % 95);
    final vy = sin(angle) * speed - 55;
    final remaining = life - age;
    list.add(
      SmashDebris(
        x: cx + cos(angle) * speed * age,
        y: cy + vy * age + 420 * age * age,
        vx: cos(angle) * speed,
        vy: vy + 800 * age,
        remainingSec: remaining,
        size: 3.0 + ((i * 7 + seed) % 5),
        obstacleType: o.type,
      ),
    );
  }
  return list;
}

List<SmashScorePopup> _popupAt(
  double x,
  double y,
  double age, {
  required int score,
}) {
  const life = 0.8;
  if (age < 0 || age >= life) return const [];
  return [
    SmashScorePopup(
      x: x,
      y: y - 45 * age,
      remainingSec: life - age,
      score: score,
    ),
  ];
}

StickmanRunSnapshot _baseSnapshot({
  required double width,
  required double height,
  required double timeSec,
  required double runnerX,
  double? stickmanY,
  double distanceMeters = 120,
  int score = 1250,
  int coins = 34,
  double lifePercent = 100,
  List<Obstacle> obstacles = const [],
  List<Coin> coinsOnTrack = const [],
  List<PowerUp> powerUps = const [],
  List<SmashDebris> smashDebris = const [],
  List<SmashScorePopup> smashScorePopups = const [],
  List<ObstacleHitFx> hitFx = const [],
  List<ObstacleDeathFx> obstacleDeaths = const [],
  double damageFlashSec = 0,
  double damageGraceSec = 0,
  double healFlashSec = 0,
  bool shieldActive = false,
  double shieldRemainingSec = 0,
  bool magnetActive = false,
  double magnetRemainingSec = 0,
  bool smashActive = false,
  double smashRemainingSec = 0,
  double smashCooldownSec = 0,
  int combo = 0,
  double comboMult = 1.0,
  double autoStrikeSec = 0,
  double autoStrikeLeapProgress = 0,
  double autoStrikeLeapFromX = 0,
  double autoStrikeLeapToX = 0,
  double tempestSec = 0,
  double reverseSec = 0,
  double roadSweepSec = 0,
  double goldRushSec = 0,
  double goldRushSplashSec = 0,
  List<SweepFireball> sweepFireballs = const [],
  double sweepShakeSec = 0,
  List<SweepShockwave> sweepShockwaves = const [],
  List<TempestZap> tempestZaps = const [],
  bool reversing = false,
}) {
  final groundY = height * 0.78;
  return StickmanRunSnapshot(
    status: GameStatus.running,
    levelIndex: 1,
    score: score,
    coins: coins,
    distanceMeters: distanceMeters,
    lifePercent: lifePercent.clamp(0.0, 100.0),
    damageFlashSec: damageFlashSec,
    damageGraceSec: damageGraceSec,
    healFlashSec: healFlashSec,
    shieldActive: shieldActive,
    shieldRemainingSec: shieldRemainingSec,
    magnetActive: magnetActive,
    magnetRemainingSec: magnetRemainingSec,
    crawlingActive: false,
    crawlRemainingSec: 0,
    smashActive: smashActive,
    smashRemainingSec: smashRemainingSec,
    smashCooldownSec: smashCooldownSec,
    stickman: Stickman(x: runnerX, y: stickmanY ?? groundY, vy: 0),
    obstacles: obstacles,
    coinsOnTrack: coinsOnTrack,
    powerUps: powerUps,
    smashDebris: smashDebris,
    smashScorePopups: smashScorePopups,
    hitFx: hitFx,
    obstacleDeaths: obstacleDeaths,
    timeSec: timeSec,
    hitCount: 0,
    skillDamageCount: 0,
    randomThemeIndex: 0,
    randomThemeIndexPrev: 0,
    themeTransitionSec: 0,
    entranceCinematicSec: 0,
    combo: combo,
    comboMult: comboMult,
    autoStrikeSec: autoStrikeSec,
    autoStrikeLeapProgress: autoStrikeLeapProgress,
    autoStrikeLeapFromX: autoStrikeLeapFromX,
    autoStrikeLeapToX: autoStrikeLeapToX,
    tempestSec: tempestSec,
    reverseSec: reverseSec,
    roadSweepSec: roadSweepSec,
    goldRushSec: goldRushSec,
    goldRushSplashSec: goldRushSplashSec,
    sweepFireballs: sweepFireballs,
    sweepShakeSec: sweepShakeSec,
    sweepShockwaves: sweepShockwaves,
    tempestZaps: tempestZaps,
    reversing: reversing,
  );
}

_DemoFrame _buildDemoFrame({
  required SkillId? skillId,
  required LegendarySkill? legendaryId,
  required double width,
  required double height,
  required double timeSec,
  required double loopSec,
}) {
  // Shift clock so the run frame phase loops seamlessly at t=0/L (both loop
  // lengths are exact multiples of the stride cycle).
  final clock = 10.0 + timeSec;
  if (legendaryId != null) {
    return _legendaryFrame(legendaryId, width, height, timeSec, loopSec, clock);
  }
  return _standardFrame(
    skillId ?? SkillId.coinMagnet,
    width,
    height,
    timeSec,
    loopSec,
    clock,
  );
}

// ---------------------------------------------------------------------------
// Standard skill demos
// ---------------------------------------------------------------------------

_DemoFrame _standardFrame(
  SkillId id,
  double width,
  double height,
  double tSec,
  double loopSec,
  double clock,
) {
  switch (id) {
    case SkillId.coinMagnet:
      return _demoCoinMagnet(width, height, tSec, loopSec, clock);
    case SkillId.healEfficiency:
      return _demoHealEfficiency(width, height, tSec, loopSec, clock);
    case SkillId.smashMastery:
      return _demoSmashMastery(width, height, tSec, loopSec, clock);
    case SkillId.ironFist:
      return _demoIronFist(width, height, tSec, loopSec, clock);
    case SkillId.coinBaron:
      return _demoCoinBaron(width, height, tSec, loopSec, clock);
    case SkillId.endlessStamina:
      return _demoEndlessStamina(width, height, tSec, loopSec, clock);
    case SkillId.comboRamp:
      return _demoComboRamp(width, height, tSec, loopSec, clock);
    case SkillId.perfectLanding:
      return _demoPerfectLanding(width, height, tSec, loopSec, clock);
    case SkillId.rebound:
      return _demoRebound(width, height, tSec, loopSec, clock);
    case SkillId.shieldCharge:
      return _demoShieldCharge(width, height, tSec, loopSec, clock);
    case SkillId.overdrive:
      return _demoOverdrive(width, height, tSec, loopSec, clock);
    case SkillId.coinStreak:
      return _demoCoinStreak(width, height, tSec, loopSec, clock);
    case SkillId.fortitude:
      return _demoCoinMagnet(width, height, tSec, loopSec, clock);
  }
}

_DemoFrame _demoCoinMagnet(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  final r = _coinRadius(w);
  final coins = <Coin>[];
  for (var i = 0; i < 12; i++) {
    final startX = w * (0.42 + 0.05 * i);
    final startY = groundY - 48 - sin((i / 11) * pi) * 52 - (i % 3) * 7;
    final q = (tSec * 1.15 + i * 0.085) % 1.0;
    final e = q * q;
    final x = startX + (rx + 16 - startX) * e;
    final y = startY + ((groundY - 54) - startY) * e - sin(e * pi) * 13;
    if (q < 0.93) {
      coins.add(Coin(x: x, y: y, radius: r, phase: i * 0.7 + clock));
    }
  }
  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      magnetActive: true,
      magnetRemainingSec: max(1.0, 5.0 - tSec * 1.4),
      obstacles: [_cactusAt(w * 0.86, groundY)],
      coinsOnTrack: coins,
      powerUps: [
        PowerUp(
          type: PowerUpType.magnet,
          x: w * 0.87,
          y: groundY - 120,
          size: 24,
          phase: clock * 2,
        ),
      ],
    ),
    badge: 'MAGNET PULL RANGE',
    accent: const Color(0xFF4DD8FF),
  );
}

_DemoFrame _demoHealEfficiency(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  final hitAt = loopSec * 0.42;
  final age = tSec - hitAt;
  final powerUps = <PowerUp>[];
  if (age < 0) {
    final p = (tSec / hitAt).clamp(0.0, 1.0);
    powerUps.add(
      PowerUp(
        type: PowerUpType.heal25,
        x: w * 0.70 + (rx + 16 - w * 0.70) * p,
        y: groundY - 88 - sin(p * pi) * 38,
        size: 27,
        phase: clock * 2,
      ),
    );
  }
  // A larger heal pickup waiting ahead so both heart visuals appear.
  powerUps.add(
    PowerUp(
      type: PowerUpType.heal50,
      x: w * 0.86,
      y: groundY - 128,
      size: 29,
      phase: clock * 2 + 1.7,
    ),
  );
  final healFlash = age >= 0 ? max(0.0, 0.45 - age) : 0.0;
  final healed = age >= 0 && age < 0.55;
  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      lifePercent: 100,
      healFlashSec: healFlash,
      obstacles: [_spikeAt(w * 0.9, groundY)],
      powerUps: powerUps,
    ),
    badge: healed ? 'HEAL BOOST' : 'HEAL PICKUP',
    accent: const Color(0xFF6BFF8E),
  );
}

_DemoFrame _demoSmashMastery(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  final targetX = rx + w * 0.16;
  final events = <double>[0.20, 1.20, 2.20];
  final builders = <Obstacle Function()>[
    () => _cactusAt(targetX, groundY),
    () => _spikeAt(targetX, groundY),
    () => _droneAt(targetX, groundY - 6),
  ];

  var smashActive = false;
  var smashRemaining = 0.0;
  final obstacles = <Obstacle>[];
  final debris = <SmashDebris>[];
  final popups = <SmashScorePopup>[];
  var badge = 'QUICK RECOVERY';

  for (var i = 0; i < events.length; i++) {
    final local = tSec - events[i];
    if (local < 0 || local >= 0.7) continue;
    final impactAge = local - 0.30;
    if (impactAge < 0) {
      obstacles.add(builders[i]());
    } else {
      final o = builders[i]();
      debris.addAll(_debrisBurst(o, impactAge, seed: i * 11 + 3));
      final cx = o.x + o.width / 2;
      final cy = o.y + o.height / 2;
      popups.addAll(_popupAt(cx, cy, impactAge, score: 10));
    }
    smashActive = true;
    smashRemaining = 0.7 - local;
    badge = impactAge >= 0 ? 'SMASH!' : 'WIND-UP';
  }

  if (!smashActive) {
    // Show the next hazard approaching so the preview never looks empty.
    obstacles.add(_cactusAt(w * 0.84, groundY));
    badge = 'SMASH READY';
  }

  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      obstacles: obstacles,
      smashActive: smashActive,
      smashRemainingSec: smashRemaining,
      smashCooldownSec: smashActive ? 0.0 : 0.28,
      smashDebris: debris,
      smashScorePopups: popups,
    ),
    badge: badge,
  );
}

_DemoFrame _demoIronFist(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  const hitAt = 0.40;
  final local = tSec - hitAt;
  final cactus = _cactusAt(rx + w * 0.16, groundY);
  final maxHp = StickmanRunEngine.obstacleMaxHealth(cactus.type);
  // One base smash hit (150 attack) on a cactus: it survives with 120 HP.
  final hp = max(0.0, maxHp - 150);

  var smashActive = false;
  var smashRemaining = 0.0;
  var badge = 'IRON FIST · ATK 150';
  final obstacles = <Obstacle>[];
  final hitFx = <ObstacleHitFx>[];
  final popups = <SmashScorePopup>[];

  if (local < 0) {
    obstacles.add(cactus.copyWith(hp: maxHp, maxHp: maxHp));
  } else if (local < 0.75) {
    smashActive = local < 0.7;
    smashRemaining = max(0.0, 0.7 - local);
    if (local < 0.55) {
      hitFx.add(
        ObstacleHitFx(
          x: cactus.x + cactus.width / 2,
          y: cactus.y + cactus.height / 2,
          remainingSec: 0.55 - local,
          totalSec: 0.55,
          damage: 150,
          obstacleType: cactus.type,
        ),
      );
    }
    if (local > 0.22 && local < 1.02) {
      popups.addAll(
        _popupAt(
          cactus.x + cactus.width / 2,
          cactus.y + cactus.height / 2,
          local - 0.22,
          score: 5,
        ),
      );
    }
    // Knockback: the survivor tumbles back to the far right edge.
    const farRightGap = 60.0;
    final push = min(w + farRightGap - cactus.x, 1800.0 * local);
    final spinRadius = max(
      10.0,
      cactus.width * 0.35 + cactus.height * 0.20,
    );
    obstacles.add(
      cactus.copyWith(
        x: cactus.x + max(0.0, push),
        hp: hp,
        maxHp: maxHp,
        cracks: 1,
        hitFlashSec: max(0.0, 0.08 - local),
        barSec: max(0.0, 1.5 - local),
        knockSpin: max(0.0, push) / spinRadius,
      ),
    );
    badge = local < 0.14 ? 'IMPACT! -150' : 'ATK 150 · HP ${hp.round()}/$maxHp';
  } else {
    obstacles.add(cactus.copyWith(hp: maxHp, maxHp: maxHp));
  }

  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      obstacles: obstacles,
      smashActive: smashActive,
      smashRemainingSec: smashRemaining,
      hitFx: hitFx,
      smashScorePopups: popups,
    ),
    badge: badge,
    accent: const Color(0xFFFFB03A),
  );
}

_DemoFrame _demoCoinBaron(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  final r = _coinRadius(w) * 1.12;
  final coins = <Coin>[];
  const spanFrac = 0.74;
  final span = w * spanFrac;
  final p = (tSec / loopSec) % 1.0;
  for (var i = 0; i < 11; i++) {
    final baseX = w * 0.10 + (i / 11) * span;
    final x = rx + w * 0.025 + ((baseX - p * span) % span);
    final y = groundY - 64 - sin((i / 10) * pi * 1.8 + tSec * 2.2) * 15;
    coins.add(Coin(x: x, y: y, radius: r, phase: i * 0.8 + clock));
  }

  final popups = <SmashScorePopup>[];
  for (var i = 0; i < 3; i++) {
    final age = (tSec + i * 0.31) % 0.9;
    final x = w * (0.58 + i * 0.10);
    final y = groundY - 104 - (i % 2) * 14;
    popups.addAll(_popupAt(x, y, age, score: i == 1 ? 15 : 10));
  }

  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      coins: 58,
      score: 1480,
      obstacles: [_cactusAt(w * 0.92, groundY)],
      coinsOnTrack: coins,
      smashScorePopups: popups,
    ),
    badge: 'COIN + SCORE BOOST',
    accent: const Color(0xFFFFD700),
  );
}

_DemoFrame _demoEndlessStamina(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  const jumpStart = 0.15;
  final jumpDur = loopSec - 0.55;
  final local = tSec - jumpStart;
  final jumping = local >= 0 && local <= jumpDur;
  final p = jumping ? (local / jumpDur).clamp(0.0, 1.0) : 0.0;
  final jumpH = (h * 0.29).clamp(58.0, 92.0);
  final yOffset = jumping ? sin(p * pi) * jumpH : 0.0;

  final coins = <Coin>[];
  for (var i = 0; i < 5; i++) {
    final q = i / 4;
    coins.add(
      Coin(
        x: rx + w * (0.02 + 0.34 * q),
        y: groundY - 72 - sin(q * pi) * jumpH * 0.62,
        radius: _coinRadius(w),
        phase: i * 0.7 + clock,
      ),
    );
  }

  final obstacles = <Obstacle>[
    _spikeAt(rx + w * 0.06, groundY, width: 24, height: 40),
    _cactusAt(w * 0.84, groundY),
  ];

  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      stickmanY: groundY - yOffset,
      distanceMeters: 240 + tSec * 190,
      obstacles: obstacles,
      coinsOnTrack: coins,
    ),
    badge: jumping ? 'CLEAN LEAP' : 'SLOW SPEED RAMP',
    accent: const Color(0xFF9BE7FF),
    effect: _DemoEffect.speedLines,
    effectProgress: jumping ? 0.9 : 0.55,
  );
}

_DemoFrame _demoComboRamp(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  final events = <double>[0.20, 1.25, 2.30];
  final types = <Obstacle Function(double x)>[
    (x) => _cactusAt(x, groundY),
    (x) => _stalagmiteAt(x, groundY),
    (x) => _spikeAt(x, groundY),
  ];

  var smashActive = false;
  var smashRemaining = 0.0;
  var combo = 0;
  final obstacles = <Obstacle>[];
  final debris = <SmashDebris>[];
  final popups = <SmashScorePopup>[];

  for (var i = 0; i < events.length; i++) {
    final local = tSec - events[i];
    if (local < 0 || local >= 0.7) {
      if (tSec >= events[i] + 0.30) combo = i + 1;
      continue;
    }
    final targetX = rx + w * (0.14 + 0.025 * i);
    final impactAge = local - 0.30;
    if (impactAge < 0) {
      obstacles.add(types[i](targetX));
    } else {
      combo = i + 1;
      final o = types[i](targetX);
      debris.addAll(_debrisBurst(o, impactAge, seed: 7 + i * 13));
      final cx = o.x + o.width / 2;
      final cy = o.y + o.height / 2;
      popups.addAll(_popupAt(cx, cy, impactAge, score: 10 + i * 5));
    }
    smashActive = true;
    smashRemaining = 0.7 - local;
  }

  if (!smashActive) {
    obstacles.add(_cactusAt(w * 0.86, groundY));
  }

  final badge = combo > 0 ? 'COMBO ×$combo' : 'BUILD A COMBO';
  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      obstacles: obstacles,
      combo: combo,
      comboMult: combo > 0 ? 1 + 0.5 * (combo - 1) : 1.0,
      smashActive: smashActive,
      smashRemainingSec: smashRemaining,
      smashDebris: debris,
      smashScorePopups: popups,
    ),
    badge: badge,
    accent: const Color(0xFF4DD8FF),
  );
}

_DemoFrame _demoPerfectLanding(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  const jumpStart = 0.15;
  const jumpDur = 0.95;
  final local = tSec - jumpStart;
  final jumping = local >= 0 && local <= jumpDur;
  final p = jumping ? (local / jumpDur).clamp(0.0, 1.0) : 0.0;
  final jumpH = (h * 0.34).clamp(60.0, 96.0);
  final yOffset = jumping ? sin(p * pi) * jumpH : 0.0;

  final landingAge = tSec - (jumpStart + jumpDur);
  final burstDuration = 0.75;
  final bursting = landingAge >= 0 && landingAge < burstDuration;

  final coins = <Coin>[];
  for (var i = 0; i < 5; i++) {
    final q = i / 4;
    coins.add(
      Coin(
        x: rx + w * (0.03 + 0.35 * q),
        y: groundY - 78 - sin(q * pi) * jumpH * 0.72,
        radius: _coinRadius(w),
        phase: i * 0.7 + clock,
      ),
    );
  }

  final badge = jumping
      ? 'CLEAN JUMP'
      : bursting
      ? 'SPEED BURST!'
      : 'PERFECT LANDING';

  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      stickmanY: groundY - yOffset,
      distanceMeters: 160 + tSec * (bursting ? 240 : 140),
      obstacles: [_spikeAt(rx + w * 0.08, groundY, width: 24, height: 42)],
      coinsOnTrack: coins,
    ),
    badge: badge,
    accent: const Color(0xFF9BE7FF),
    effect: bursting ? _DemoEffect.landingBurst : _DemoEffect.none,
    effectProgress: bursting ? (landingAge / burstDuration).clamp(0.0, 1.0) : 0,
  );
}

_DemoFrame _demoRebound(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);

  // Obstacles sweep right-to-left; the first slams into the runner near
  // mid-loop, the second passes harmlessly through during the grace flicker.
  final speed = w / loopSec;
  final firstStart = rx + w * 0.36;
  final firstX = firstStart - tSec * speed;
  final secondX = firstStart + w * 0.25 - tSec * speed;

  final hitAt = loopSec * 0.36;
  final age = tSec - hitAt;
  final graceActive = age >= 0 && age < 1.5;
  final flash = age >= 0 ? max(0.0, 0.35 - age) : 0.0;
  final grace = graceActive ? max(0.05, 1.5 - age) : 0.0;

  final obstacles = <Obstacle>[];
  if (firstX > -w * 0.18) {
    obstacles.add(_cactusAt(firstX, groundY));
  }
  if (secondX > -w * 0.18 && secondX < w + 10) {
    obstacles.add(_spikeAt(secondX, groundY));
  }

  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      lifePercent: 72,
      damageFlashSec: flash,
      damageGraceSec: grace,
      obstacles: obstacles,
    ),
    badge: graceActive ? 'HIT GRACE ACTIVE' : 'REBOUND READY',
    accent: const Color(0xFFFF9BC2),
  );
}

_DemoFrame _demoShieldCharge(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  const hitAt = 0.85;
  final hitObstacle = _cactusAt(rx + 4, groundY);
  final age = tSec - hitAt;

  final obstacles = <Obstacle>[];
  final debris = <SmashDebris>[];
  final popups = <SmashScorePopup>[];
  if (age < 0) {
    final p = (tSec / hitAt).clamp(0.0, 1.0);
    final x = w * 0.74 + (hitObstacle.x - w * 0.74) * p;
    obstacles.add(_withX(hitObstacle, x));
  } else {
    debris.addAll(_debrisBurst(hitObstacle, age, seed: 23));
    final cx = hitObstacle.x + hitObstacle.width / 2;
    final cy = hitObstacle.y + hitObstacle.height / 2;
    popups.addAll(_popupAt(cx, cy, age, score: 10));
  }

  final blocked = age >= 0 && age < 0.7;
  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      shieldActive: true,
      shieldRemainingSec: max(1.0, 7.0 - tSec * 3.0),
      obstacles: obstacles,
      smashDebris: debris,
      smashScorePopups: popups,
      powerUps: [
        PowerUp(
          type: PowerUpType.shield,
          x: w * 0.86,
          y: groundY - 124,
          size: 26,
          phase: clock * 2,
        ),
      ],
    ),
    badge: blocked ? 'SHIELD BLOCKED!' : 'SHIELD CHARGE',
    accent: const Color(0xFFFFE45C),
  );
}

_DemoFrame _demoOverdrive(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  const smashStart = 0.25;
  const impactT = 0.55;
  const overdriveDur = 1.40;
  final local = tSec - smashStart;
  final smashActive = local >= 0 && local < 0.7;
  final smashRemaining = smashActive ? 0.7 - local : 0.0;

  final target = _cactusAt(rx + w * 0.16, groundY);
  final impactAge = tSec - impactT;
  final obstacles = <Obstacle>[];
  final debris = <SmashDebris>[];
  final popups = <SmashScorePopup>[];

  if (impactAge < 0) {
    obstacles.add(target);
  } else {
    debris.addAll(_debrisBurst(target, impactAge, seed: 31));
    final cx = target.x + target.width / 2;
    final cy = target.y + target.height / 2;
    popups.addAll(_popupAt(cx, cy, impactAge, score: 15));
  }

  final overdriveActive = impactAge >= 0 && impactAge < overdriveDur;
  if (tSec >= impactT && tSec < 2.35) {
    final p = ((tSec - impactT) / 1.8).clamp(0.0, 1.0);
    final x = w * 0.78 + (rx - w * 0.34 - w * 0.78) * p;
    obstacles.add(_spikeAt(x, groundY));
  }

  final badge = smashActive
      ? 'SMASH!'
      : overdriveActive
      ? 'INVULNERABLE'
      : 'OVERDRIVE READY';

  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      obstacles: obstacles,
      smashActive: smashActive,
      smashRemainingSec: smashRemaining,
      smashDebris: debris,
      smashScorePopups: popups,
    ),
    badge: badge,
    accent: const Color(0xFFFFB347),
    effect: overdriveActive ? _DemoEffect.overdriveAura : _DemoEffect.none,
    effectProgress: overdriveActive
        ? (impactAge / overdriveDur).clamp(0.0, 1.0)
        : 0,
  );
}

_DemoFrame _demoCoinStreak(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  final r = _coinRadius(w);
  final burstAt = loopSec * 0.48;
  final burstAge = tSec - burstAt;
  final bursting = burstAge >= 0;

  final coins = <Coin>[];
  if (!bursting) {
    // Collecting a steady coin streak along the road.
    final span = w * 0.70;
    final p = (tSec / burstAt).clamp(0.0, 1.0);
    for (var i = 0; i < 8; i++) {
      final baseX = w * 0.06 + (i / 8) * span;
      final x = rx + w * 0.025 + ((baseX - p * w * 0.12) % span);
      coins.add(
        Coin(
          x: x,
          y: groundY - 58 - sin((i / 7) * pi) * 26,
          radius: r,
          phase: i * 0.7 + clock,
        ),
      );
    }
  } else {
    // Streak payoff: a magnet burst yanks a wide arc of coins inward.
    for (var i = 0; i < 13; i++) {
      final q = (burstAge * 1.25 + i * 0.075) % 1.0;
      final e = q * q;
      final startX = rx + w * (0.24 + 0.05 * i);
      final startY = groundY - 82 - (i % 4) * 22;
      final x = startX + (rx + 17 - startX) * e;
      final y = startY + ((groundY - 55) - startY) * e - sin(e * pi) * 12;
      if (q < 0.93) {
        coins.add(Coin(x: x, y: y, radius: r, phase: i * 0.8 + clock));
      }
    }
  }

  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      coins: 61,
      magnetActive: bursting,
      magnetRemainingSec: bursting ? max(0.4, 2.4 - burstAge) : 0,
      obstacles: [_cactusAt(w * 0.90, groundY)],
      coinsOnTrack: coins,
    ),
    badge: bursting ? 'STREAK! MAGNET BURST' : 'BUILD COIN STREAK',
    accent: const Color(0xFF4DD8FF),
  );
}

// ---------------------------------------------------------------------------
// Legendary skill demos
// ---------------------------------------------------------------------------

_DemoFrame _legendaryFrame(
  LegendarySkill id,
  double width,
  double height,
  double tSec,
  double loopSec,
  double clock,
) {
  switch (id) {
    case LegendarySkill.autoStrike:
      return _demoAutoStrike(width, height, tSec, loopSec, clock);
    case LegendarySkill.reverseRun:
      return _demoReverseRun(width, height, tSec, loopSec, clock);
    case LegendarySkill.roadSweep:
      return _demoRoadSweep(width, height, tSec, loopSec, clock);
    case LegendarySkill.tempest:
      return _demoTempest(width, height, tSec, loopSec, clock);
    case LegendarySkill.goldRush:
      return _demoGoldRush(width, height, tSec, loopSec, clock);
  }
}

_DemoFrame _demoAutoStrike(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final homeX = _runnerX(w);
  final target = _cactusAt(w * 0.66, groundY, width: 30, height: 60);
  final landingX = max(homeX + w * 0.16, target.x - max(34.0, w * 0.12));
  const leapDur = 0.20;
  const outStart = 0.24;
  final outEnd = outStart + leapDur;
  const impactT = 0.50;
  final retStart = impactT + 0.04;
  final retEnd = retStart + leapDur;

  var x = homeX;
  var progress = 0.0;
  var fromX = homeX;
  var toX = homeX;
  var flying = false;
  if (tSec >= outStart && tSec < outEnd) {
    final p = ((tSec - outStart) / leapDur).clamp(0.0, 1.0);
    x = homeX + (landingX - homeX) * p;
    progress = p;
    fromX = homeX;
    toX = landingX;
    flying = true;
  } else if (tSec >= outEnd && tSec < impactT) {
    x = landingX;
  } else if (tSec >= impactT && tSec < retStart) {
    x = landingX;
  } else if (tSec >= retStart && tSec < retEnd) {
    final p = ((tSec - retStart) / leapDur).clamp(0.0, 1.0);
    x = landingX + (homeX - landingX) * p;
    progress = p;
    fromX = landingX;
    toX = homeX;
    flying = true;
  } else if (tSec >= retEnd) {
    x = homeX;
  }

  final impactAge = tSec - impactT;
  final obstacles = <Obstacle>[];
  final debris = <SmashDebris>[];
  final popups = <SmashScorePopup>[];
  if (impactAge < 0) {
    obstacles.add(target);
  } else {
    debris.addAll(_debrisBurst(target, impactAge, seed: 5));
    final cx = target.x + target.width / 2;
    final cy = target.y + target.height / 2;
    popups.addAll(_popupAt(cx, cy, impactAge, score: 8));
  }

  final smashed = impactAge >= 0 && impactAge < 0.55;
  final badge = flying
      ? 'TELEPORT STRIKE'
      : smashed
      ? 'AUTO-SMASHED!'
      : 'AUTO-STRIKE';

  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: x,
      autoStrikeSec: max(0.5, 4.0 - tSec),
      autoStrikeLeapProgress: progress,
      autoStrikeLeapFromX: fromX,
      autoStrikeLeapToX: toX,
      obstacles: obstacles,
      smashDebris: debris,
      smashScorePopups: popups,
    ),
    badge: badge,
    accent: const Color(0xFFFFD700),
  );
}

_DemoFrame _demoReverseRun(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  final burstT = loopSec * 0.68;
  final burstAge = tSec - burstT;

  Obstacle cactusAt(double p) => _cactusAt(w * (0.24 + 0.20 * p), groundY);
  Obstacle spikeAt(double p) => _spikeAt(w * (0.45 + 0.18 * p), groundY);
  Obstacle droneAt(double p) => _droneAt(w * (0.60 + 0.18 * p), groundY);

  final obstacles = <Obstacle>[];
  final coins = <Coin>[];
  var reversing = false;
  var reverseSec = 0.0;
  final shockwaves = <SweepShockwave>[];
  final debris = <SmashDebris>[];
  final popups = <SmashScorePopup>[];
  var isBurst = false;
  var badge = 'TIME REWIND';

  if (tSec < burstT) {
    final p = (tSec / burstT).clamp(0.0, 1.0);
    reversing = true;
    reverseSec = burstT - tSec;
    obstacles.addAll([cactusAt(p), spikeAt(p), droneAt(p)]);
    for (var i = 0; i < 5; i++) {
      final baseX = w * (0.32 + 0.08 * i);
      coins.add(
        Coin(
          x: baseX + w * 0.12 * p,
          y: groundY - 70 - sin((i / 4) * pi) * 28,
          radius: _coinRadius(w),
          phase: i * 0.8 + clock,
        ),
      );
    }
  } else {
    final age = burstAge;
    if (age >= 0 && age < 0.55) {
      isBurst = true;
      badge = 'PARADOX BURST!';
      shockwaves.add(
        SweepShockwave(
          x: rx,
          y: groundY - 4,
          remainingSec: max(0.05, 0.5 - age),
          hue: ShockwaveHue.cyan,
        ),
      );
    }
    if (age >= 0 && age < 0.5) {
      final targets = [cactusAt(1), spikeAt(1), droneAt(1)];
      for (var i = 0; i < targets.length; i++) {
        final o = targets[i];
        debris.addAll(_debrisBurst(o, age, seed: 13 + i * 7, count: 6));
        final cx = o.x + o.width / 2;
        final cy = o.y + o.height / 2;
        popups.addAll(_popupAt(cx, cy, age, score: 12));
      }
    }
  }

  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      distanceMeters: max(0.0, 220 - (reversing ? tSec * 90 : burstT * 90)),
      reversing: reversing,
      reverseSec: reverseSec,
      obstacles: obstacles,
      coinsOnTrack: coins,
      sweepShockwaves: shockwaves,
      sweepShakeSec: isBurst ? max(0.0, 0.18 - burstAge) : 0,
      smashDebris: debris,
      smashScorePopups: popups,
    ),
    badge: badge,
    accent: const Color(0xFF00E5FF),
  );
}

_DemoFrame _demoRoadSweep(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  const fallDur = 0.72;
  final impactTimes = <double>[0.68, 1.44, 2.20, 2.96];
  final xs = <double>[0.34, 0.50, 0.66, 0.82];
  final builders = <Obstacle Function(double x)>[
    (x) => _cactusAt(x, groundY),
    (x) => _spikeAt(x, groundY),
    (x) => _stalagmiteAt(x, groundY),
    (x) => _droneAt(x, groundY),
  ];

  final obstacles = <Obstacle>[];
  final fireballs = <SweepFireball>[];
  final shockwaves = <SweepShockwave>[];
  final debris = <SmashDebris>[];
  final popups = <SmashScorePopup>[];
  var shake = 0.0;
  var recentExplosion = false;

  for (var i = 0; i < impactTimes.length; i++) {
    final cx = w * xs[i] + 14;
    final o = builders[i](w * xs[i]);
    final impactT = impactTimes[i];
    final spawnT = impactT - fallDur;
    final age = tSec - impactT;

    if (tSec < impactT) {
      obstacles.add(o);
    }
    if (age >= 0) {
      if (age < 0.55) {
        shockwaves.add(
          SweepShockwave(
            x: cx,
            y: groundY - 4,
            remainingSec: max(0.05, 0.5 - age),
          ),
        );
        recentExplosion = true;
      }
      if (age < 0.5) {
        debris.addAll(_debrisBurst(o, age, seed: 19 + i * 9));
        final cy = o.y + o.height / 2;
        popups.addAll(_popupAt(cx, cy, age, score: 8));
      }
      shake = max(shake, max(0.0, 0.18 - age));
    }
    if (tSec >= spawnT && tSec < impactT) {
      final q = ((tSec - spawnT) / fallDur).clamp(0.0, 1.0);
      final y = -54 + (groundY - 4 + 54) * (q * q);
      fireballs.add(SweepFireball(x: cx, y: y, vy: 420 + 520 * q));
    }
  }

  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      roadSweepSec: max(0.5, 3.0 - tSec),
      obstacles: obstacles,
      sweepFireballs: fireballs,
      sweepShakeSec: shake,
      sweepShockwaves: shockwaves,
      smashDebris: debris,
      smashScorePopups: popups,
    ),
    badge: recentExplosion ? 'OBSTACLES WIPED!' : 'ROAD SWEEP',
    accent: const Color(0xFFFF8A00),
  );
}

_DemoFrame _demoTempest(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  final zapTimes = <double>[0.35, 1.15, 1.95, 2.75];
  final xs = <double>[0.42, 0.64, 0.30, 0.82];
  final builders = <Obstacle Function(double x)>[
    (x) => _cactusAt(x, groundY),
    (x) => _droneAt(x, groundY),
    (x) => _spikeAt(x, groundY),
    (x) => _stalagmiteAt(x, groundY),
  ];

  final obstacles = <Obstacle>[];
  final zaps = <TempestZap>[];
  final debris = <SmashDebris>[];
  final popups = <SmashScorePopup>[];
  var shake = 0.0;
  var striking = false;

  for (var i = 0; i < zapTimes.length; i++) {
    final x = w * xs[i];
    final o = builders[i](x);
    final zapT = zapTimes[i];
    final age = tSec - zapT;
    final cx = o.x + o.width / 2;
    final cy = o.y + o.height / 2;

    if (age < 0) {
      obstacles.add(o);
    } else {
      if (age < 0.35) {
        striking = true;
        zaps.add(
          TempestZap(
            x: cx,
            y: cy,
            remainingSec: max(0.03, 0.35 - age),
            seed: 100 + i * 37,
          ),
        );
      }
      if (age < 0.5) {
        debris.addAll(_debrisBurst(o, age, seed: 41 + i * 7));
        popups.addAll(_popupAt(cx, cy, age, score: 7));
      }
      shake = max(shake, max(0.0, 0.12 - age));
    }
  }

  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      tempestSec: max(0.5, 4.0 - tSec),
      obstacles: obstacles,
      tempestZaps: zaps,
      sweepShakeSec: shake,
      smashDebris: debris,
      smashScorePopups: popups,
    ),
    badge: striking ? 'LIGHTNING STRIKE!' : 'TEMPEST · INVINCIBLE',
    accent: const Color(0xFF7DF9FF),
  );
}

_DemoFrame _demoGoldRush(
  double w,
  double h,
  double tSec,
  double loopSec,
  double clock,
) {
  final groundY = h * 0.78;
  final rx = _runnerX(w);
  final r = _coinRadius(w) * 1.05;

  // Three obstacles just converted into coin bursts (ground cactus, spike and
  // a flying drone), matching the engine's 3-coin-per-obstacle burst layout.
  final centers = <Offset>[
    Offset(w * 0.46, groundY - 34),
    Offset(w * 0.66, groundY - 40),
    Offset(w * 0.83, groundY - 108),
  ];
  final scatter = 1 - pow(1 - (tSec / 0.4).clamp(0.0, 1.0), 3).toDouble();
  final drift = tSec * w * 0.045;
  final coins = <Coin>[];
  for (var c = 0; c < centers.length; c++) {
    final center = centers[c];
    for (var i = 0; i < 4; i++) {
      final offsetX = (i - 1.5) * 16.0 * scatter;
      final offsetY = (i.isOdd ? 15.0 : -3.0) * scatter;
      coins.add(
        Coin(
          x: center.dx + offsetX - drift,
          y: center.dy + offsetY,
          radius: r,
          phase: c * 1.3 + i * 0.8 + clock,
        ),
      );
    }
  }

  final splash = max(0.0, 1.4 - tSec);
  return _DemoFrame(
    snapshot: _baseSnapshot(
      width: w,
      height: h,
      timeSec: clock,
      runnerX: rx,
      coins: 72,
      score: 1680,
      goldRushSec: max(0.5, 5.0 - tSec),
      goldRushSplashSec: splash,
      coinsOnTrack: coins,
    ),
    badge: tSec < 1.4 ? 'GOLD RUSH!' : 'OBSTACLES → COINS',
    accent: const Color(0xFFFFD700),
  );
}

// ---------------------------------------------------------------------------
// Extra effect overlay (landing burst / overdrive aura / speed lines)
// ---------------------------------------------------------------------------

class _DemoEffectPainter extends CustomPainter {
  final _DemoEffect effect;
  final double progress;
  final StickmanRunSnapshot snapshot;

  const _DemoEffectPainter({
    required this.effect,
    required this.progress,
    required this.snapshot,
  });

  @override
  void paint(Canvas canvas, Size size) {
    switch (effect) {
      case _DemoEffect.none:
        return;
      case _DemoEffect.landingBurst:
        _paintLandingBurst(canvas, size);
      case _DemoEffect.overdriveAura:
        _paintOverdriveAura(canvas, size);
      case _DemoEffect.speedLines:
        _paintSpeedLines(canvas, size);
    }
  }

  void _paintLandingBurst(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final fade = 1 - p;
    if (fade <= 0.01) return;
    final foot = Offset(snapshot.stickman.x, snapshot.stickman.y);
    final cyan = const Color(0xFF9BE7FF);

    // Expanding landing ring + inner ring at the runner's feet.
    canvas.drawCircle(
      foot,
      6 + p * 34,
      Paint()
        ..color = cyan.withValues(alpha: 0.65 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.drawCircle(
      foot,
      4 + p * 20,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.6 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Horizontal speed streaks behind the runner.
    for (var i = 0; i < 4; i++) {
      final y = foot.dy - 16 - i * 9;
      final len = (18 + i * 6) * (0.5 + 0.5 * sin(p * pi));
      final startX = max(2.0, foot.dx - 20 - p * 26 - i * 4);
      final endX = max(4.0, startX - len);
      canvas.drawLine(
        Offset(startX, y),
        Offset(endX, y),
        Paint()
          ..color = cyan.withValues(alpha: 0.5 * fade)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _paintOverdriveAura(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final fade = p < 0.12
        ? p / 0.12
        : p > 0.82
        ? ((1 - p) / 0.18).clamp(0.0, 1.0)
        : 1.0;
    if (fade <= 0.01) return;
    final center = Offset(
      snapshot.stickman.x,
      snapshot.stickman.y - size.height * 0.20,
    );
    final pulse = 0.75 + 0.25 * sin(snapshot.timeSec * 12);
    final radius = max(20.0, size.height * 0.15 * pulse);

    // Soft warm glow.
    canvas.drawCircle(
      center,
      radius * 1.15,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFB347).withValues(alpha: 0.28 * fade),
            const Color(0xFFFF6A00).withValues(alpha: 0.08 * fade),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 1.4)),
    );

    // Rotating double arc aura (distinct from the solid shield halo).
    for (var i = 0; i < 2; i++) {
      final start = snapshot.timeSec * 3.0 + i * pi;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        pi * 0.75,
        false,
        Paint()
          ..color = const Color(0xFFFFC857).withValues(alpha: 0.9 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _paintSpeedLines(Canvas canvas, Size size) {
    final intensity = progress.clamp(0.0, 1.0);
    if (intensity <= 0.01) return;
    final resetX = snapshot.stickman.x;
    for (var i = 0; i < 4; i++) {
      final phase = (snapshot.timeSec * 1.8 + i * 0.27) % 1.0;
      final y = size.height * (0.40 + i * 0.09);
      final len = size.width * (0.10 + i * 0.025);
      final head = resetX - 18 - phase * size.width * 0.16;
      final tail = max(2.0, head - len);
      if (head <= 4) continue;
      canvas.drawLine(
        Offset(tail, y),
        Offset(head, y),
        Paint()
          ..color = const Color(0xFF9BE7FF).withValues(alpha: 0.30 * intensity)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DemoEffectPainter oldDelegate) {
    return oldDelegate.effect != effect ||
        oldDelegate.progress != progress ||
        oldDelegate.snapshot != snapshot;
  }
}
