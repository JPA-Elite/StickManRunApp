import 'dart:math';

import 'package:flutter/foundation.dart';

import '../settings/game_settings.dart';
import '../settings/legendary_defs.dart';
import '../settings/skill_controller.dart';
import '../settings/skill_defs.dart';
import 'entities.dart';
import 'level_config.dart';

enum GameStatus { ready, running, levelComplete, gameOver }

/// An obstacle that scrolled off the left edge, parked with the world scroll
/// position at which it was removed so TIME REWIND can bring it back into the
/// world (restored at its recorded position when the scroll re-descends to it).
@immutable
class _CulledObstacle {
  final Obstacle obstacle;
  final double culledScrollPx;

  const _CulledObstacle({
    required this.obstacle,
    required this.culledScrollPx,
  });
}

/// A power-up that scrolled off the left edge, parked with the world scroll
/// position at which it was removed so TIME REWIND can bring it back into the
/// world, like obstacles.
@immutable
class _CulledPowerUp {
  final PowerUp powerUp;
  final double culledScrollPx;

  const _CulledPowerUp({
    required this.powerUp,
    required this.culledScrollPx,
  });
}

/// A coin that scrolled off the left edge, parked with the world scroll
/// position at which it was removed so TIME REWIND can bring it back into the
/// world, like obstacles.
@immutable
class _CulledCoin {
  final Coin coin;
  final double culledScrollPx;

  const _CulledCoin({
    required this.coin,
    required this.culledScrollPx,
  });
}

@immutable
class StickmanRunSnapshot {
  final GameStatus status;
  final int levelIndex;
  final int score;
  final int coins;
  final double distanceMeters;

  /// Stickman life, 0..100. Reaching 0 ends the game.
  final double lifePercent;

  /// Seconds remaining of the red hit-flash effect (0 when no flash).
  final double damageFlashSec;

  /// Seconds remaining of post-hit invulnerability (blinks the stickman).
  final double damageGraceSec;

  /// Seconds remaining of the green heal flash overlay.
  final double healFlashSec;

  final bool shieldActive;
  final double shieldRemainingSec;

  final bool magnetActive;
  final double magnetRemainingSec;

  final bool crawlingActive;
  final double crawlRemainingSec;

  final bool smashActive;
  final double smashRemainingSec;
  final double smashCooldownSec;

  final Stickman stickman;
  final List<Obstacle> obstacles;
  final List<Coin> coinsOnTrack;
  final List<PowerUp> powerUps;
  final List<SmashDebris> smashDebris;
  final List<SmashScorePopup> smashScorePopups;

  /// Hit reactions on obstacles: dust/spark bursts + floating damage numbers.
  final List<ObstacleHitFx> hitFx;

  /// Cinematic bursts shown where obstacles break.
  final List<ObstacleDeathFx> obstacleDeaths;

  /// Remaining seconds of the per-hit camera shake (0 when calm).
  final double hitShakeSec;

  /// Current shake strength 0..1 (fades with [hitShakeSec]).
  final double hitShakePower;

  final double timeSec;

  /// Total number of times the stickman has taken damage this run. The UI uses
  /// changes in this value to trigger haptic feedback on each hit.
  final int hitCount;

  /// Total number of skill damage events (obstacles destroyed by legendary skills).
  /// The UI uses changes in this value to trigger haptic feedback.
  final int skillDamageCount;

  /// Active visual theme index (0..4) for the RANDOM/endless level. Themes
  /// cycle every 500 meters; 0 for normal levels.
  final int randomThemeIndex;

  /// Theme index active just before the current one, used to crossfade the
  /// cinematic transition when the endless theme rotates (0 for normal levels).
  final int randomThemeIndexPrev;

  /// Seconds remaining of the cinematic theme-change transition (0 when no
  /// transition is playing).
  final double themeTransitionSec;

  /// Seconds remaining of the entrance cinematic (start/retry/restart) during
  /// which the HUD and controls are hidden (0 when none). Mid-run scene
  /// changes leave this at 0 so gameplay stays fully responsive.
  final double entranceCinematicSec;

  /// Current combo chain count (consecutive smashes without taking a hit).
  final int combo;

  /// Current score multiplier from an active combo (1.0 when no combo).
  final double comboMult;

  const StickmanRunSnapshot({
    required this.status,
    required this.levelIndex,
    required this.score,
    required this.coins,
    required this.distanceMeters,
    required this.lifePercent,
    required this.damageFlashSec,
    required this.damageGraceSec,
    required this.healFlashSec,
    required this.shieldActive,
    required this.shieldRemainingSec,
    required this.magnetActive,
    required this.magnetRemainingSec,
    required this.crawlingActive,
    required this.crawlRemainingSec,
    required this.smashActive,
    required this.smashRemainingSec,
    required this.smashCooldownSec,
    required this.stickman,
    required this.obstacles,
    required this.coinsOnTrack,
    required this.powerUps,
    required this.smashDebris,
    required this.smashScorePopups,
    this.hitFx = const [],
    this.obstacleDeaths = const [],
    this.hitShakeSec = 0,
    this.hitShakePower = 0,
    required this.timeSec,
required this.hitCount,
      required this.skillDamageCount,
      required this.randomThemeIndex,
    required this.randomThemeIndexPrev,
    required this.themeTransitionSec,
    this.entranceCinematicSec = 0,
    this.combo = 0,
    this.comboMult = 1.0,
    this.autoStrikeSec = 0,
    this.autoStrikeLeapProgress = 0,
    this.autoStrikeLeapFromX = 0,
    this.autoStrikeLeapToX = 0,
    this.tempestSec = 0,
    this.reverseSec = 0,
    this.roadSweepSec = 0,
    this.goldRushSec = 0,
    this.goldRushSplashSec = 0,
    this.gameOverKickSec = 0,
    this.levelTimeSec = 0,
    this.sweepFireballs = const [],
    this.sweepShakeSec = 0,
    this.sweepShockwaves = const [],
    this.tempestZaps = const [],
    this.reversing = false,
  });

  /// Remaining seconds of the AUTO-STRIKE legendary auto-attack window.
  final double autoStrikeSec;

  /// Progress (0..1) of a teleport dash in flight; 0 when no teleport is
  /// currently animating. The painter uses this to draw the flying trail.
  final double autoStrikeLeapProgress;

  /// World-space X the teleport started from.
  final double autoStrikeLeapFromX;

  /// World-space X the teleport lands/strikes at.
  final double autoStrikeLeapToX;

  /// Remaining seconds of the TEMPEST legendary invincibility window.
  final double tempestSec;

  /// Remaining seconds of the TIME REWIND legendary rewind window (0 when
  /// not active).
  final double reverseSec;

  /// Remaining seconds of the ROAD SWEEP legendary sweeping window (0 when
  /// not active).
  final double roadSweepSec;

  /// Remaining seconds of the GOLD RUSH legendary window (0 when not
  /// active). While active, on-screen obstacles turn into coins.
  final double goldRushSec;

  /// Seconds remaining of the GOLD RUSH activation cinematic splash (0 when
  /// none). The painter draws a golden bloom + headline while it runs.
  final double goldRushSplashSec;

  /// Seconds remaining of the fatal-hit camera kick (0 when calm). The
  /// painter adds a sharp shake + red flash while it runs.
  final double gameOverKickSec;

  /// Seconds spent actually running this level (excludes menus/paused time).
  /// Used to accumulate the player's lifetime play time on the profile page.
  final double levelTimeSec;

  /// Fireballs raining from the sky during ROAD SWEEP (empty when no sweep
  /// is active). Each explodes on impact, wiping obstacles in its blast.
  final List<SweepFireball> sweepFireballs;

  /// Remaining seconds of the ROAD SWEEP camera kick (0 when calm).
  final double sweepShakeSec;

  /// Expanding ring/flash impacts where the sweep blade shattered obstacles.
  final List<SweepShockwave> sweepShockwaves;

  /// Lightning strikes spawned by the TEMPEST storm zap (empty when none).
  final List<TempestZap> tempestZaps;

  /// True while the TIME REWIND legendary is unscrolling the world.
  final bool reversing;
}

class StickmanRunEngine {
  final List<LevelConfig> levels;
  final Random _rng;
  GameSettings _settings;

  /// Active skill effects (always-on once owned).
  SkillConfig _skills;

  /// Owned legendary skills (single-purchase, combo/hold-triggered).
  final Set<LegendarySkill> _legendaries;

  /// Upgrade tier (0..5) of each owned legendary, used to scale effect
  /// duration and damage.
  final Map<LegendarySkill, int> _legendaryTiers;

  /// Extra attack power from the player's rank (+50 per rank above ROOKIE).
  final int _rankAttackBonus;

  StickmanRunEngine({
    List<LevelConfig>? levels,
    int? seed,
    GameSettings? settings,
    SkillConfig? skills,
    Set<LegendarySkill> legendaries = const {},
    Map<LegendarySkill, int>? legendaryTiers,
    int rankAttackBonus = 0,
  }) : levels = levels ?? LevelConfig.all(),
       _rng = Random(seed),
       _settings = settings ?? const GameSettings(),
       _skills = skills ?? const SkillConfig(),
       _legendaries = legendaries,
       _legendaryTiers = legendaryTiers ?? const {},
       _rankAttackBonus = rankAttackBonus;

  /// Total attack power used by smash hits and legendary skills: base plus
  /// skill bonuses plus the rank bonus.
  int get _attackPower => _skills.attackPower + _rankAttackBonus;

  /// True when the player owns the given legendary skill.
  bool owns(LegendarySkill id) => _legendaries.contains(id);

  /// True while the live guided tutorial owns spawning and collision safety.
  bool get tutorialMode => _tutorialMode;

  /// Enables/disables live tutorial mode. Call [start] after disabling to
  /// begin a normal run with regular hazards.
  void setTutorialMode(bool enabled) {
    _tutorialMode = enabled;
  }

  /// Upgrade tier (0..5) of a legendary skill.
  int _legendaryTier(LegendarySkill id) => _legendaryTiers[id] ?? 0;

  /// Effect window seconds for a legendary at its current tier.
  double _legendaryDurationSec(LegendarySkill id) =>
      LegendaryDef.forId(id).durationSec(_legendaryTier(id));

  /// Damage/coin multiplier for a legendary at its current tier.
  double _legendaryDamageMult(LegendarySkill id) =>
      LegendaryDef.forId(id).damageMult(_legendaryTier(id));

  late LevelConfig _level;

  // Viewport-dependent constants (set via resize()).
  double _width = 360;
  double _height = 640;
  double _groundY = 460;
  double _stickmanX = 110;

  // Game entities (world-space in screen pixels).
  Stickman _stickman = const Stickman(x: 110, y: 460, vy: 0);

  final List<Obstacle> _obstacles = [];
  final List<Coin> _coins = [];
  final List<PowerUp> _powerUps = [];
  final List<SmashDebris> _smashDebris = [];
  final List<SmashScorePopup> _smashScorePopups = [];

  // --- Obstacle health + hit reaction state ---
  /// Dust/spark bursts + damage numbers spawned by hits.
  final List<ObstacleHitFx> _hitFx = [];

  /// Cinematic bursts spawned when obstacles break.
  final List<ObstacleDeathFx> _obstacleDeaths = [];

  /// Remaining seconds of the per-hit freeze (all motion paused).
  double _hitFreezeSec = 0;

  /// Remaining seconds of the per-hit camera shake, its full length and its
  /// strength (0..1). A kill or legendary hit shakes harder than a plain hit.
  double _hitShakeSec = 0;
  double _hitShakeDur = 0;
  double _hitShakeAmp = 0;

  /// Remaining real seconds of the legendary-hit slow motion.
  double _slowMoRealSec = 0;

  /// Next unique obstacle id assigned by [_makeObstacle].
  int _nextObstacleId = 1;

  /// GOLD RUSH: ids of obstacles already damaged in the current window.
  final Set<int> _goldRushHitIds = {};

  /// Hit-freeze lengths (seconds): plain hit, kill or legendary hit.
  static const double _hitFreezeHitSec = 0.04;
  static const double _hitFreezeBreakSec = 0.07;

  /// Camera-shake lengths (seconds) and strengths for hit vs kill/legendary.
  static const double _hitShakeHitSec = 0.12;
  static const double _hitShakeBreakSec = 0.20;
  static const double _hitShakeHitAmp = 0.55;
  static const double _hitShakeBreakAmp = 1.0;

  /// Duration of the legendary-hit slow motion (real seconds).
  static const double _slowMoLegendarySec = 0.08;

  /// Life of a hit burst / damage number.
  static const double _hitFxDurationSec = 0.55;

  /// Cap on live hit bursts / damage numbers. Skills that hit many obstacles
  /// at once drop the oldest so the screen stays readable and paint stays
  /// cheap.
  static const int _maxHitFx = 10;

  /// Cap on live obstacle death bursts.
  static const int _maxObstacleDeaths = 12;

  /// Life of an obstacle death burst.
  static const double _deathFxDurationSec = 0.45;

  /// Short slow motion added on a killing blow (real seconds).
  static const double _slowMoKillSec = 0.045;

  /// Cap on live smash debris particles.
  static const int _maxSmashDebris = 140;

  /// Seconds the obstacle health bar stays visible after a hit.
  static const double _healthBarShowSec = 1.5;

  /// Seconds the white hit-flash tint stays on a hit obstacle.
  static const double _hitFlashSec = 0.08;

  /// Max health for each obstacle type (strongest to weakest): rolling rock
  /// 360, pendulum mine 330, stalagmite 300, cactus 270, laser 230,
  /// fireball 200, drone 170, bat 150, fire jet 120, spike 100.
  static double obstacleMaxHealth(ObstacleType type) {
    switch (type) {
      case ObstacleType.spike:
        return 100;
      case ObstacleType.fireJet:
        return 120;
      case ObstacleType.bat:
        return 150;
      case ObstacleType.drone:
        return 170;
      case ObstacleType.fireball:
        return 200;
      case ObstacleType.laser:
        return 230;
      case ObstacleType.cactus:
        return 270;
      case ObstacleType.stalagmite:
        return 300;
      case ObstacleType.pendulumMine:
        return 330;
      case ObstacleType.rollingRock:
        return 360;
    }
  }

  /// Turn radius (px) used for the realistic tumble during knockback. A
  /// smaller radius gives more spins over the same flight distance.
  static double _knockSpinRadius(Obstacle o) =>
      max(10.0, o.width * 0.35 + o.height * 0.20);

  /// Air obstacles do not spin when knocked back. They bounce along the
  /// flight path instead.
  static bool isAirObstacle(ObstacleType type) {
    switch (type) {
      case ObstacleType.fireJet:
      case ObstacleType.fireball:
      case ObstacleType.laser:
      case ObstacleType.bat:
      case ObstacleType.drone:
        return true;
      case ObstacleType.spike:
      case ObstacleType.cactus:
      case ObstacleType.rollingRock:
      case ObstacleType.stalagmite:
      case ObstacleType.pendulumMine:
        return false;
    }
  }

  /// Knockback flight speed (px/s) to the far right edge when an obstacle
  /// survives a hit: light 2200, medium 1800, heavy 1500.
  static double _knockBackSpeed(ObstacleType type) {
    switch (type) {
      case ObstacleType.spike:
      case ObstacleType.fireJet:
      case ObstacleType.bat:
        return 2200;
      case ObstacleType.drone:
      case ObstacleType.fireball:
      case ObstacleType.laser:
      case ObstacleType.cactus:
        return 1800;
      case ObstacleType.stalagmite:
      case ObstacleType.pendulumMine:
      case ObstacleType.rollingRock:
        return 1500;
    }
  }

  GameStatus _status = GameStatus.ready;

  /// When true the run is the live guided tutorial: no random spawning, no
  /// obstacle damage, slower scroll, and practice hazards are placed by the
  /// tutorial steps through the helpers below.
  bool _tutorialMode = false;

  /// HUD
  int _score = 0;
  int _coinsCollected = 0;
  double _distanceMeters = 0;

  /// Total signed world scroll in px (grows forward, shrinks during TIME
  /// REWIND). Drives obstacle restore from the rewind history.
  double _scrollPx = 0;

  /// Obstacles that scrolled off the left edge, kept so TIME REWIND can
  /// un-scroll them back into the world.
  final List<_CulledObstacle> _culledObstacles = [];

  /// Power-ups that scrolled off the left edge, kept so TIME REWIND can
  /// un-scroll them back into the world.
  final List<_CulledPowerUp> _culledPowerUps = [];

  /// Coins that scrolled off the left edge, kept so TIME REWIND can un-scroll
  /// them back into the world.
  final List<_CulledCoin> _culledCoins = [];

  // Heal power-up rule: a heal is guaranteed at each 500m milestone
  // (500/1000/1500/...), and each 500m segment gets at most one bonus heal
  // via a single 10% roll when the segment starts. Flags are consumed by
  // the next obstacle column spawn.
  static const double _healMilestoneMeters = 500;
  static const double _healBonusChance = 0.10;
  int _lastHealMilestone = 0;
  bool _healMilestoneDue = false;

  /// Distance (meters) at which the current segment's one bonus heal appears,
  /// or null when this segment rolled no bonus.
  double? _segmentBonusAtMeters;
  bool _segmentBonusHealDue = false;

  // Life: 0..100. Big obstacles -10, small -5. game over at 0.
  double _lifePercent = 100.0;

  // Post-hit invulnerability (seconds) so a touching column doesn't drain HP.
  double _damageGraceSec = 0;
  // Seconds remaining of the red hit-flash effect.
  double _damageFlashSec = 0;
  // Seconds remaining of the green heal-flash effect.
  double _healFlashSec = 0;

  // Power-ups timers
  double _shieldRemainingSec = 0;
  double _magnetRemainingSec = 0;

  // Crawl (lower head while still running)
  double _crawlRemainingSec = 0;

  // Double jump: the stickman can jump once more while airborne, then must
  // land again before jumping again. 1 = one extra air-jump remaining.
  int _airJumpsLeft = 1;

  // Smash (punch/destroy front obstacle). The obstacle hit itself lands
  // instantly when the button is pressed; this duration only drives the
  // on-screen punch animation + shake so the 8-frame sequence is readable
  // instead of flashing by.
  double _smashActiveSec = 0;
  double _smashCooldownSecRemaining = 0;
  static const double _smashDurationSec = 0.7;

  // --- Skill-driven combo / buff state ---
  int _comboCount = 0;
  double _comboWindowSec = 0;
  double _comboMult = 1.0;
  double _perfectLandingBoostSec = 0;
  double _shieldChargeMeters = 0;
  double _overdriveSec = 0;
  int _coinStreak = 0;
  double _coinStreakBurstSec = 0;
  bool _wasAirborne = false;

  // --- Legendary skill state ---
  /// Remaining seconds of AUTO-STRIKE auto-attack window.
  double _autoStrikeSec = 0;
  /// Remaining seconds of the current AUTO-STRIKE cinematic leap toward a
  /// target. While non-zero the stickman dashes across the road to the
  /// obstacle, leaping through anything in the way.
  double _autoStrikeLeapSec = 0;
  double _autoStrikeLeapFromX = 0;
  double _autoStrikeLeapToX = 0;
  /// Remaining seconds of TEMPEST invincibility + slow-motion window.
  double _tempestSec = 0;
  /// Remaining seconds of TIME REWIND (world scrolled backwards).
  double _reverseSec = 0;

  /// Full length of the last TIME REWIND window, used to keep the right-edge
  /// cull disabled for the same period after the window ends so obstacles
  /// pushed back by the rewind can scroll back into view instead of being
  /// deleted.
  double _reverseWindowSec = 0;
  double _reverseReentrySec = 0;
  /// Remaining seconds of ROAD SWEEP sweeping window.
  double _roadSweepSec = 0;
  /// Seconds before the next interval sweep attack fires while sweeping.
  double _roadSweepDelaySec = 0;

  /// Fireballs raining from the sky during ROAD SWEEP.
  final List<SweepFireball> _sweepFireballs = [];

  /// Starting fall speed (px/s) of a sweeping fireball.
  static const double _sweepFireballStartVy = 420;

  /// Downward acceleration (px/s²) of a sweeping fireball.
  static const double _sweepFireballGravity = 2600;

  /// Remaining seconds of the ROAD SWEEP camera kick.
  double _sweepShakeSec = 0;

  /// Expanding ring/flash impacts where the sweep blade shattered obstacles.
  final List<SweepShockwave> _sweepShockwaves = [];

  /// Lightning strikes spawned by the TEMPEST storm zap.
  final List<TempestZap> _tempestZaps = [];

  /// Seconds before the next TEMPEST lightning strike.
  double _tempestZapDelaySec = 0;

  /// Interval between TEMPEST lightning strikes while the window is active.
  static const double _tempestZapIntervalSec = 0.8;
  /// Remaining seconds of the GOLD RUSH conversion window.
  double _goldRushSec = 0;

  /// Seconds remaining of the GOLD RUSH activation cinematic splash.
  double _goldRushSplashSec = 0;

  /// Duration of the GOLD RUSH activation cinematic splash.
  static const double goldRushSplashDurationSec = 1.4;

  // Prevent “instant death” from the very first spawn right after START RUN.
  // (First obstacle column can overlap slightly due to resize/layout rounding.)
  double _collisionGraceSec = 0;

  // Extra grace right after a tap jump (prevents immediate “instant death”
  // before the first visible jump frame on some devices).
  double _postJumpCollisionGraceSec = 0;

  // Require the first obstacle column to not appear immediately after START RUN.
  // Ensures the first obstacle is visible for at least a few seconds.
  double _initialObstacleDelaySec = 0;

  // Loop timers
  double _spawnTimerSec = 0;
  double _spawnTick = 0;
  double _levelTimeSec = 0;

  // Obstacles spawn cadence adapts to difficulty.
  // Deterministic base cadence, then randomized per spawn so gaps vary.
  double _baseSpawnEverySec = 1;
  double _nextSpawnEverySec = 1;

  // Coin size (visual + collision) from user settings.
  double _coinRadiusMultiplier = 1.0;

  double _timeSec = 0;

  /// Total damage events this run (drives per-hit haptic feedback).
  int _hitCount = 0;
  int _skillDamageCount = 0;

  /// Seconds remaining of the fatal-hit camera kick (0 = calm). Set when the
  /// run ends so the death moment lands with a sharp shake + red flash.
  double _gameOverKickSec = 0;

  /// Duration of the fatal-hit camera kick.
  static const double gameOverKickDurationSec = 0.6;

  /// Cycled visual theme index (0..4) for the RANDOM/endless level.
  int _randomThemeIndex = 0;

  /// Previous cycled theme index, used to crossfade cinematic transitions.
  int _randomThemeIndexPrev = 0;

  /// Seconds remaining of the cinematic theme-change transition (0 = none).
  double _themeTransitionSec = 0;

  /// Seconds remaining of the entrance cinematic (0 = none). Set only by
  /// [triggerCinematic] (start/retry/restart), so mid-run scene changes stay
  /// purely visual and never suppress input.
  double _entranceCinematicSec = 0;

  /// Duration of the cinematic theme-change transition.
  static const double themeTransitionDurationSec = 1.4;

  /// Last 500m milestone crossed for the RANDOM/endless level. A change here
  /// (independent of the drawn theme index) triggers exactly one theme draw.
  int _randomThemeBand = 0;

  /// Shuffled "bag" of the five visual themes (0..4) for the RANDOM/endless
  /// level. Consumed one per milestone; refilled with a fresh shuffle so no
  /// theme repeats until all five have been shown. The currently displayed
  /// theme is never inside the bag.
  final List<int> _randomThemeBag = [];

  /// Draws the next endless theme from the shuffled bag, refilling (and
  /// reshuffling) the bag whenever it runs dry. A freshly-refilled bag never
  /// yields the currently displayed theme as its first draw, so the same scene
  /// never shows twice in a row across a cycle boundary.
  int _nextRandomTheme() {
    if (_randomThemeBag.isEmpty) {
      _randomThemeBag.addAll([0, 1, 2, 3, 4]);
      _randomThemeBag.shuffle(_rng);
      while (_randomThemeBag.isNotEmpty &&
          _randomThemeBag.first == _randomThemeIndex) {
        _randomThemeBag.shuffle(_rng);
      }
    }
    return _randomThemeBag.removeAt(0);
  }

  /// Triggers the cinematic bloom + theme-name banner transition on demand
  /// (e.g. when the player starts or restarts a run).
  void triggerCinematic() {
    _themeTransitionSec = themeTransitionDurationSec;
    _entranceCinematicSec = themeTransitionDurationSec;
  }

  StickmanRunSnapshot snapshot() {
    return StickmanRunSnapshot(
      status: _status,
      levelIndex: _level.levelIndex,
      score: _score,
      coins: _coinsCollected,
      distanceMeters: _distanceMeters,
      lifePercent: _lifePercent,
      damageFlashSec: _damageFlashSec,
      damageGraceSec: _damageGraceSec,
      healFlashSec: _healFlashSec,
      shieldActive: _shieldRemainingSec > 0,
      shieldRemainingSec: _shieldRemainingSec,
      magnetActive: _magnetRemainingSec > 0,
      magnetRemainingSec: _magnetRemainingSec,
      crawlingActive: _crawlRemainingSec > 0,
      crawlRemainingSec: _crawlRemainingSec,
      smashActive: _smashActiveSec > 0,
      smashRemainingSec: _smashActiveSec,
      smashCooldownSec: _smashCooldownSecRemaining,
      stickman: _stickman,
      obstacles: List.unmodifiable(_obstacles),
      coinsOnTrack: List.unmodifiable(_coins),
      powerUps: List.unmodifiable(_powerUps),
      smashDebris: List.unmodifiable(_smashDebris),
      smashScorePopups: List.unmodifiable(_smashScorePopups),
      hitFx: List.unmodifiable(_hitFx),
      obstacleDeaths: List.unmodifiable(_obstacleDeaths),
      hitShakeSec: _hitShakeSec,
      hitShakePower: _hitShakeDur > 0
          ? _hitShakeAmp * (_hitShakeSec / _hitShakeDur).clamp(0.0, 1.0)
          : 0,
      timeSec: _timeSec,
      hitCount: _hitCount,
      skillDamageCount: _skillDamageCount,
      randomThemeIndex: _randomThemeIndex,
      randomThemeIndexPrev: _randomThemeIndexPrev,
      themeTransitionSec: _themeTransitionSec,
      entranceCinematicSec: _entranceCinematicSec,
      combo: _comboCount,
      comboMult: _comboMult,
      autoStrikeSec: _autoStrikeSec,
      autoStrikeLeapProgress: _autoStrikeLeapProgress(),
      autoStrikeLeapFromX: _autoStrikeLeapFromX,
      autoStrikeLeapToX: _autoStrikeLeapToX,
      tempestSec: _tempestSec,
      reverseSec: _reverseSec,
      roadSweepSec: _roadSweepSec,
      goldRushSec: _goldRushSec,
      goldRushSplashSec: _goldRushSplashSec,
      gameOverKickSec: _gameOverKickSec,
      levelTimeSec: _levelTimeSec,
      sweepFireballs: List.unmodifiable(_sweepFireballs),
      sweepShakeSec: _sweepShakeSec,
      sweepShockwaves: List.unmodifiable(_sweepShockwaves),
      tempestZaps: List.unmodifiable(_tempestZaps),
      reversing: _reverseSec > 0,
    );
  }

  void resize(double width, double height) {
    _width = max(1, width);
    _height = max(1, height);

    _groundY = _height * 0.78;

    // Stickman should start very near the left edge, but keep a bit more padding.
    _stickmanX = max(18.0, _width * 0.06);

    // Keep stickman aligned to the resized ground.
    // If we're resting (or not running yet), snap to ground so tap jump works reliably.
    // Ground snap:
    // - When NOT running: be forgiving to make taps/jumps consistent.
    // - When running: be strict; otherwise it cancels the first frames of a jump
    //   (resize happens every build, and early jump height can still be < snap tolerance).
    final isRunning = _status == GameStatus.running;
    final snapTolerancePx = isRunning ? 4.0 : 20.0;

    final nearGround = (_stickman.y - _groundY).abs() < snapTolerancePx;
    final isResting = _stickman.vy.abs() < 0.01;

    if (!isRunning || (nearGround && isResting)) {
      _stickman = _stickman.copyWith(y: _groundY);
    } else {
      // Don’t “pull” stickman down/up due to layout/viewport groundY shifts.
      // Only prevent it from going *below* the ground line.
      final clampedY = _stickman.y > _groundY ? _groundY : _stickman.y;
      _stickman = _stickman.copyWith(y: clampedY);
    }

    _resetWorldForViewport();
  }

  void start({int levelIndex = 1}) {
    final idx = (levelIndex - 1).clamp(0, levels.length - 1);
    _level = levels[idx];

    // Apply the global difficulty preset to this level's tuning.
    final difficulty = _settings.difficulty;
    final t = _level.tuning;
    _level = _level.copyWith(
      tuning: t.copyWith(
        speed: t.speed * difficulty.speedMultiplier,
        obstacleSpawnEvery:
            t.obstacleSpawnEvery * difficulty.spawnIntervalMultiplier,
        coinChance: (t.coinChance * difficulty.coinMultiplier).clamp(0.0, 1.0),
        powerUpChance: (t.powerUpChance * difficulty.powerUpMultiplier).clamp(
          0.0,
          1.0,
        ),
      ),
    );

    _coinRadiusMultiplier = _settings.coinSize.radiusMultiplier;

    _obstacles.clear();
    _coins.clear();
    _powerUps.clear();
    _smashDebris.clear();
    _smashScorePopups.clear();
    _hitFx.clear();
    _obstacleDeaths.clear();
    _goldRushHitIds.clear();
    _hitFreezeSec = 0;
    _hitShakeSec = 0;
    _hitShakeDur = 0;
    _hitShakeAmp = 0;
    _slowMoRealSec = 0;
    _nextObstacleId = 1;

    _status = GameStatus.ready;
    _score = 0;
    _coinsCollected = 0;
    _gameOverKickSec = 0;
    _distanceMeters = 0;
    _scrollPx = 0;
    _culledObstacles.clear();
    _culledPowerUps.clear();
    _culledCoins.clear();
    _lastHealMilestone = 0;
    _healMilestoneDue = false;
    _segmentBonusAtMeters = null;
    _segmentBonusHealDue = false;
    _lifePercent = _skills.startLife;
    _damageGraceSec = 0;
    _damageFlashSec = 0;
    _healFlashSec = 0;

    _shieldRemainingSec = 0;
    _magnetRemainingSec = 0;
    _crawlRemainingSec = 0;

    // Reset legendary skill state between runs.
    _autoStrikeSec = 0;
    _autoStrikeLeapSec = 0;
    _tempestSec = 0;
    _reverseSec = 0;
    _reverseWindowSec = 0;
    _reverseReentrySec = 0;
    _roadSweepSec = 0;
    _roadSweepDelaySec = 0;
    _sweepFireballs.clear();
    _sweepShakeSec = 0;
    _sweepShockwaves.clear();
    _tempestZaps.clear();
    _tempestZapDelaySec = 0;
    _goldRushSec = 0;
    _goldRushSplashSec = 0;

    // Reset legendary skill cooldowns so they are ready for the new run.
    SkillController.instance.resetLegendaryCooldowns();

    _initialObstacleDelaySec = 0;
    _spawnTimerSec = 0;
    _spawnTick = 0;
    _levelTimeSec = 0;

    _timeSec = 0;
    _randomThemeBand = 0;
    _randomThemeIndex = 0;
    _randomThemeIndexPrev = 0;
    // The starting scene (theme 0) is already displayed, so the first bag
    // holds the other four themes. Once it runs dry all five have been shown
    // and the next refill draws a full new shuffle.
    _randomThemeBag
      ..clear()
      ..addAll([1, 2, 3, 4])
      ..shuffle(_rng);
    _themeTransitionSec = 0;
    _entranceCinematicSec = 0;
    _hitCount = 0;
    _skillDamageCount = 0;

    _comboCount = 0;
    _comboWindowSec = 0;
    _comboMult = 1.0;
    _perfectLandingBoostSec = 0;
    _shieldChargeMeters = 0;
    _overdriveSec = 0;
    _coinStreak = 0;
    _coinStreakBurstSec = 0;

    // Place stickman at ground.
    _stickman = Stickman(x: _stickmanX, y: _groundY, vy: 0);
    _airJumpsLeft = 1;

    _recomputeSpawnCadence();
    _rollNextSpawnInterval();
  }

  /// Applies live setting changes (e.g. changed from the in-pause settings
  /// screen) without resetting the current run. Difficulty multipliers are
  /// re-derived from the pristine level tuning so they aren't double-applied.
  void updateSettings(GameSettings settings) {
    _settings = settings;

    final difficulty = _settings.difficulty;
    final base = levels[_level.levelIndex - 1];
    final t = base.tuning;
    _level = _level.copyWith(
      tuning: t.copyWith(
        speed: t.speed * difficulty.speedMultiplier,
        obstacleSpawnEvery:
            t.obstacleSpawnEvery * difficulty.spawnIntervalMultiplier,
        coinChance: (t.coinChance * difficulty.coinMultiplier).clamp(0.0, 1.0),
        powerUpChance: (t.powerUpChance * difficulty.powerUpMultiplier).clamp(
          0.0,
          1.0,
        ),
      ),
    );

    _coinRadiusMultiplier = _settings.coinSize.radiusMultiplier;

    _recomputeSpawnCadence();
    _rollNextSpawnInterval();
  }

  void startRunning() {
    if (_status == GameStatus.ready ||
        _status == GameStatus.levelComplete ||
        _status == GameStatus.gameOver) {
      // If game over/complete, treat startRunning as “restart current level”.
      if (_status == GameStatus.gameOver ||
          _status == GameStatus.levelComplete) {
        start(levelIndex: _level.levelIndex);
      }

      _status = GameStatus.running;

      // Short invulnerability window for the first spawn.
      _collisionGraceSec = 0.25;

      // Extra safety window when the player has the endless-stamina skill.
      if (_level.levelIndex == 6 && _skills.endlessStamina > 0) {
        _collisionGraceSec =
            max(_collisionGraceSec, _skills.endlessStartGraceSec);
      }

      // Delay the very first obstacle/coin/power-up column so it is
      // visible for at least ~3 seconds after the run begins.
      _initialObstacleDelaySec = 3.0;

      // Start spawn timer from 0; actual spawning is gated by _initialObstacleDelaySec.
      _spawnTimerSec = 0;
    }
  }

  void jump() {
    // Make jump resilient: if we were not in running state for any reason,
    // attempt to enter running first, then apply the impulse.
    if (_status != GameStatus.running) {
      startRunning();
    }
    if (_status != GameStatus.running) return;

    // Only allow a jump while on the ground — no re-jumping or floating while
    // airborne. This stops the stickman from bouncing repeatedly on taps.
    final onGround = (_groundY - _stickman.y).abs() < 4.0;

    // Double jump: on the ground we do the full jump; while airborne we allow
    // one extra mid-air jump that cuts the fall, then no more until landing.
    if (onGround) {
      // Full jump.
      const jumpHeightPx = 120.0;
      _stickman = _stickman.copyWith(
        y: _groundY - jumpHeightPx,
        vy: _level.tuning.jumpVelocity,
      );

      // Grant back the extra air jump for when the player leaves the ground.
      _airJumpsLeft = 1;

      // Critical for "tap near obstacle" timing:
      // if the tap happens late, the stickman may still intersect on the
      // first frame after the jump. A short grace window makes jumps reliable.
      _postJumpCollisionGraceSec = 0.12;
    } else if (_airJumpsLeft > 0) {
      // Mid-air double jump: heave upward off whatever vertical velocity we
      // currently have so it feels like a distinct second impulse.
      _stickman = _stickman.copyWith(vy: _level.tuning.jumpVelocity);
      _airJumpsLeft = 0;
    }
  }

  void crawl() {
    // Make crawl resilient: if we were not running yet, start first.
    if (_status != GameStatus.running) {
      startRunning();
    }
    if (_status != GameStatus.running) return;

    // Duration for crawl/crouch. Long enough for the 12-frame slide
    // sequence to read (crouch start -> low sprint -> rise back up).
    _crawlRemainingSec = 0.8;

    // If you crawl right after a jump, keep the short post-jump
    // invulnerability window (so it doesn't feel unfair).
  }

  /// Smash — destroys any obstacle within reach in front of the stickman.
  void smash() {
    if (_status != GameStatus.running) return;
    if (_smashCooldownSecRemaining > 0) return;

    _smashActiveSec = _smashDurationSec;
    _smashCooldownSecRemaining = _skills.smashCooldownSec;

    // The attack range matches the farthest extent of the punch animation's
    // impact spark: body lean + fully extended fist + burst radius.
    final w = _stickmanWidthPx();
    final h = _stickmanHeightPx();
    final s = min(w, h) * 0.5;
    final smashRange = 1.3 * w + 2.0 * s;

    // Hit every obstacle within smash range (in front of stickman). Each hit
    // deals the player's attack power. A survivor is knocked back and keeps
    // its remaining health; an obstacle at 0 HP breaks with the old effect.
    double? firstHitX;
    double? firstHitY;
    int hitCount = 0;
    final hitIndices = <int>[];
    for (var i = 0; i < _obstacles.length; i++) {
      final o = _obstacles[i];
      final dist = o.x - _stickman.x;
      if (dist < 0 || dist > smashRange) continue;

      // Vertical reach follows the stickman's current height so the punch
      // can smash flying obstacles while the stickman is airborne.
      final verticalHit =
          o.y + o.height > _stickman.y - _stickmanHeightPx() * 1.6;
      if (!verticalHit) continue;
      hitIndices.add(i);
    }
    for (final i in hitIndices.reversed) {
      final o = _obstacles[i];
      // The live tutorial's smash target always breaks in one hit.
      final dmg = _tutorialMode
          ? max(o.maxHp, 1.0)
          : _attackPower.toDouble();
      final killed = _damageObstacleAt(i, dmg, legendary: false);
      if (killed) {
        _spawnSmashDebris(o);
        _obstacles.removeAt(i);
      }
      if (firstHitX == null) {
        firstHitX = o.x + o.width / 2;
        firstHitY = o.y + o.height / 2;
      }
      hitCount++;
    }

    // Only award points and show a popup when an obstacle was actually defeated.
    if (hitCount > 0) {
      // Combo: consecutive smash streaks without taking a hit amplify score.
      if (_skills.comboRamp > 0) {
        _comboWindowSec = _skills.comboWindowSec;
        _comboCount = min(_comboCount + 1, _skills.comboCap);
        final k = _comboCount;
        _comboMult = 1.0 + (0.5 * _skills.comboRamp) * (k - 1);
      }

      // Overdrive: a brief invulnerability window after striking.
      if (_skills.overdrive > 0) {
        _overdriveSec = max(_overdriveSec, _skills.overdriveWindowSec);
      }

      final mult = _comboMult;
      final gained = (5 * hitCount * mult).round();
      _score += gained;
      _smashScorePopups.add(
        SmashScorePopup(
          x: firstHitX!,
          y: firstHitY!,
          remainingSec: 0.8,
          score: gained,
        ),
      );
    }
  }

  /// Damage dealt by a legendary skill at its current tier.
  double _legendaryAttack(LegendarySkill id) =>
      _attackPower * _legendaryDamageMult(id);

  /// Applies [damage] to the obstacle at [index].
  ///
  /// Spawns the hit burst + damage number and starts the hit-freeze, camera
  /// shake and (for legendary hits) slow motion. When the hit empties health
  /// it returns true and leaves the obstacle in the list so the caller can
  /// spawn the break debris and remove it. When the obstacle survives it is
  /// updated in place: health drops, cracks grow, the white flash and health
  /// bar start, and the obstacle is knocked back to the far right edge.
  bool _damageObstacleAt(
    int index,
    double damage, {
    required bool legendary,
  }) {
    final o = _obstacles[index];
    final dmg = max(1, damage.round());
    final newHp = max(0.0, o.hp - dmg);
    final killed = newHp <= 0;
    final cx = o.x + o.width / 2;
    final cy = o.y + o.height / 2;

    if (_hitFx.length >= _maxHitFx) _hitFx.removeAt(0);
    _hitFx.add(
      ObstacleHitFx(
        x: cx,
        y: cy,
        remainingSec: _hitFxDurationSec,
        totalSec: _hitFxDurationSec,
        damage: dmg,
        killed: killed,
        legendary: legendary,
        obstacleType: o.type,
      ),
    );

    // Hit-freeze: plain hit 0.04s, kill or legendary hit 0.07s.
    _hitFreezeSec = max(
      _hitFreezeSec,
      (killed || legendary) ? _hitFreezeBreakSec : _hitFreezeHitSec,
    );

    // Camera shake: bigger on a kill or legendary hit. A stronger shake
    // replaces a weaker one that is still fading.
    final shakeDur = (killed || legendary)
        ? _hitShakeBreakSec
        : _hitShakeHitSec;
    final shakeAmp = (killed || legendary)
        ? _hitShakeBreakAmp
        : _hitShakeHitAmp;
    final currentAmp = _hitShakeDur > 0
        ? _hitShakeAmp * (_hitShakeSec / _hitShakeDur)
        : 0.0;
    if (shakeAmp >= currentAmp) {
      _hitShakeAmp = shakeAmp;
      _hitShakeDur = shakeDur;
      _hitShakeSec = shakeDur;
    }

    if (legendary) {
      _slowMoRealSec = max(_slowMoRealSec, _slowMoLegendarySec);
    } else if (killed) {
      // A killing blow gets a tiny slow-mo beat so the break reads clearly.
      _slowMoRealSec = max(_slowMoRealSec, _slowMoKillSec);
    }

    if (killed) {
      _spawnObstacleDeath(o, cx, cy);
      return true;
    }

    _obstacles[index] = o.copyWith(
      hp: newHp,
      cracks: min(3, o.cracks + 1),
      hitFlashSec: _hitFlashSec,
      barSec: _healthBarShowSec,
      // Knockback: fly back to the far right edge. Ground obstacles tumble;
      // air obstacles bounce without spinning (both handled in _updateWorld).
      knockVx: _knockBackSpeed(o.type),
      knockSpin: 0,
      knockDist: 0,
    );
    return false;
  }

  /// Spawns a cinematic death burst at an obstacle's center when it breaks.
  void _spawnObstacleDeath(Obstacle o, double cx, double cy) {
    if (_obstacleDeaths.length >= _maxObstacleDeaths) {
      _obstacleDeaths.removeAt(0);
    }
    _obstacleDeaths.add(
      ObstacleDeathFx(
        x: cx,
        y: cy,
        remainingSec: _deathFxDurationSec,
        totalSec: _deathFxDurationSec,
        radius: max(o.width, o.height),
        obstacleType: o.type,
      ),
    );
  }

  /// Decays the death bursts.
  void _updateObstacleDeaths(double dtSec) {
    for (var i = _obstacleDeaths.length - 1; i >= 0; i--) {
      final f = _obstacleDeaths[i];
      final rem = f.remainingSec - dtSec;
      if (rem <= 0) {
        _obstacleDeaths.removeAt(i);
        continue;
      }
      _obstacleDeaths[i] = f.copyWith(remainingSec: rem);
    }
  }

  /// Decays the hit bursts + damage numbers.
  void _updateHitFx(double dtSec) {
    for (var i = _hitFx.length - 1; i >= 0; i--) {
      final f = _hitFx[i];
      final rem = f.remainingSec - dtSec;
      if (rem <= 0) {
        _hitFx.removeAt(i);
        continue;
      }
      _hitFx[i] = f.copyWith(remainingSec: rem);
    }
  }

  // ---------------------------------------------------------------------------
  // Legendary skill triggers
  // ---------------------------------------------------------------------------

  /// Activates a legendary skill that is owned and currently not already
  /// active. Returns true when the effect started.
  bool triggerLegendary(LegendarySkill skill) {
    if (!_legendaries.contains(skill)) return false;
    if (_status != GameStatus.running) return false;

    switch (skill) {
      case LegendarySkill.autoStrike:
        if (_autoStrikeSec > 0) return false;
        _autoStrikeSec = _legendaryDurationSec(skill);
        return true;
      case LegendarySkill.reverseRun:
        if (_reverseSec > 0) return false;
        _reverseSec = _legendaryDurationSec(skill);
        _reverseWindowSec = _reverseSec;
        return true;
      case LegendarySkill.roadSweep:
        if (_roadSweepSec > 0) return false;
        _roadSweepSec = _legendaryDurationSec(skill);
        _roadSweepDelaySec = 0;
        // Activate with an instant wipe of every obstacle visible on screen,
        // then the rain keeps clearing new ones for the rest of the window.
        _explodeAt(_stickman.x, _groundY - 4);
        return true;
      case LegendarySkill.tempest:
        if (_tempestSec > 0) return false;
        _tempestSec = _legendaryDurationSec(skill);
        _tempestZapDelaySec = 0;
        return true;
      case LegendarySkill.goldRush:
        if (_goldRushSec > 0) return false;
        _goldRushSec = _legendaryDurationSec(skill);
        _goldRushSplashSec = goldRushSplashDurationSec;
        _convertObstaclesToCoins();
        return true;
    }
  }

  /// Converts every on-screen obstacle into a small burst of coins at its
  /// center and clears them off the road. Used by the GOLD RUSH legendary,
  /// both on trigger and throughout its window. Upgraded tiers burst more
  /// coins per obstacle.
  void _convertObstaclesToCoins() {
    if (_obstacles.isEmpty) return;
    final count = (3 * _legendaryDamageMult(LegendarySkill.goldRush)).round();
    for (var idx = _obstacles.length - 1; idx >= 0; idx--) {
      final o = _obstacles[idx];
      // Each obstacle is damaged once per GOLD RUSH window so a survivor is
      // not drained by every frame of the window.
      if (o.id != 0 && _goldRushHitIds.contains(o.id)) continue;
      if (o.id != 0) _goldRushHitIds.add(o.id);
      final cx = o.x + o.width / 2;
      final cy = o.y + o.height / 2;
      final killed = _damageObstacleAt(
        idx,
        _legendaryAttack(LegendarySkill.goldRush),
        legendary: true,
      );
      if (!killed) continue;
      _skillDamageCount++;
      final radius = (5.5 + _rng.nextDouble() * 2.5) * _coinRadiusMultiplier;
      for (var i = 0; i < count; i++) {
        _coins.add(
          Coin(
            x: cx + (i - 1) * 18.0,
            y: cy + (i % 2 == 0 ? 0 : 18.0),
            radius: radius,
            phase: _rng.nextDouble() * 10,
          ),
        );
      }
      _obstacles.removeAt(idx);
    }
  }

  /// Auto-strike update: while the AUTO-STRIKE window is active the stickman
  /// bounces home → obstacle → home in a cinematic flying-strike. Each leap
  /// blink makes the body travel from its origin to the landing spot while it
  /// is hidden mid-air (only the vanishing ring, speed streaks and trailing
  /// ghosts are visible); it appears solid only at the endpoints — the resting
  /// home lane and, on arrival, right beside the target it strikes. After each
  /// strike it bounces back home before going after the next obstacle.
  void _updateAutoStrike(double dtSec) {
    if (_autoStrikeSec <= 0) {
      // Window over: ease back to the resting position.
      _autoStrikeLeapSec = 0;
      _glideStickmanTo(_stickmanX, dtSec);
      return;
    }

    // Active blink: the body is mid-flight, hidden, traveling from → to.
    if (_autoStrikeLeapSec > 0) {
      _autoStrikeLeapSec -= dtSec;
      final p = (1 - _autoStrikeLeapSec / _autoStrikeLeapDuration).clamp(0.0, 1.0);
      final x =
          _autoStrikeLeapFromX + (_autoStrikeLeapToX - _autoStrikeLeapFromX) * p;
      _stickman = _stickman.copyWith(x: x);
      return;
    }

    // Grounded at an endpoint. Find the nearest obstacle ahead.
    final reach = _autoStrikeReach();
    Obstacle? target;
    double bestDist = 1e9;
    for (final o in _obstacles) {
      final d = o.x - _stickman.x;
      if (d < 0) continue;
      if (d < bestDist) {
        bestDist = d;
        target = o;
      }
    }

    if (target == null) {
      // Nothing ahead: ease back home while the window is still open.
      _glideStickmanTo(_stickmanX, dtSec);
      return;
    }

    if (bestDist > reach) {
      // Obstacle beyond reach: launch the outbound flight onto it. The body
      // disappears here and appears at the landing spot when the blink ends.
      // The landing is NOT clamped to the screen edge — obstacles spawn beyond
      // the right edge, so long-distance targets are still reachable.
      final toX = max(_stickmanX, target.x - reach);
      final fromX = _stickman.x;
      _autoStrikeLeapFromX = fromX;
      _autoStrikeLeapToX = toX;
      _autoStrikeLeapSec = _autoStrikeLeapDuration;
      return;
    }

    // Beside the obstacle: strike it, then launch the return flight home so the
    // stickman never lingers at the target between strikes. Upgraded tiers hit
    // harder; a survivor is knocked back and struck again on the next pass.
    final idx = _obstacles.indexOf(target);
    if (idx >= 0) {
      final killed = _damageObstacleAt(
        idx,
        _legendaryAttack(LegendarySkill.autoStrike),
        legendary: true,
      );
      if (killed) {
        _spawnSmashDebris(target);
        _skillDamageCount++;
        final gained =
            (5 * _comboMult * _legendaryDamageMult(LegendarySkill.autoStrike))
                .round();
        _score += gained;
        _smashScorePopups.add(
          SmashScorePopup(
            x: target.x + target.width / 2,
            y: target.y + target.height / 2,
            remainingSec: 0.8,
            score: gained,
          ),
        );
        _obstacles.removeAt(idx);
      }
    }

    _autoStrikeLeapFromX = _stickman.x;
    _autoStrikeLeapToX = _stickmanX;
    _autoStrikeLeapSec = _autoStrikeLeapDuration;
  }

  /// Horizontal smash reach: same depth as the manual punch animation.
  double _autoStrikeReach() {
    final w = _stickmanWidthPx();
    final h = _stickmanHeightPx();
    final s = min(w, h) * 0.5;
    return 1.3 * w + 2.0 * s;
  }

  /// Px/sec the stickman dashes toward a target while auto-striking.
  double get _autoStrikeLungeSpeed => 780.0;

  /// Duration of one auto-strike cinematic teleport blink across the road.
  double get _autoStrikeLeapDuration => 0.20;

  /// Normalized 0..1 progress of the teleport dash while it is in flight
  /// (0 when idle) so the painter can draw the flying-strike trail.
  double _autoStrikeLeapProgress() {
    if (_autoStrikeLeapSec <= 0) return 0;
    return (1 - _autoStrikeLeapSec / _autoStrikeLeapDuration).clamp(0.0, 1.0);
  }

  /// Moves the stickman horizontally toward [x] with an eased step each frame.
  void _glideStickmanTo(double x, double dtSec) {
    final diff = x - _stickman.x;
    if (diff.abs() < 0.5) return;
    final step = _autoStrikeLungeSpeed * dtSec;
    final delta = diff.abs() < step ? diff : diff.sign * step;
    _stickman = _stickman.copyWith(x: _stickman.x + delta);
  }

  /// Interval between consecutive ROAD SWEEP sweeps.
  static const double _roadSweepIntervalSec = 0.2;

  /// ROAD SWEEP update: while the 3-second window is active, fireballs rain
  /// from the sky every 0.2 seconds. Each fireball explodes on impact and
  /// wipes EVERY obstacle visible on screen with shatter debris, an expanding
  /// shockwave ring and a camera kick — 100% of on-screen obstacles are
  /// destroyed, guaranteed.
  void _updateRoadSweep(double dtSec) {
    // Decay lingering impact feedback even after the window ends.
    if (_sweepShakeSec > 0) {
      _sweepShakeSec = max(0, _sweepShakeSec - dtSec);
    }
    if (_sweepShockwaves.isNotEmpty) {
      for (var i = _sweepShockwaves.length - 1; i >= 0; i--) {
        final s = _sweepShockwaves[i];
        final newRemaining = s.remainingSec - dtSec;
        if (newRemaining <= 0) {
          _sweepShockwaves.removeAt(i);
        } else {
          _sweepShockwaves[i] = s.copyWith(remainingSec: newRemaining);
        }
      }
    }

    if (_roadSweepSec <= 0) {
      _roadSweepDelaySec = 0;
      _sweepFireballs.clear();
      return;
    }

    _roadSweepSec = max(0, _roadSweepSec - dtSec);

    // Rain: advance every fireball and explode it on ground impact.
    if (_sweepFireballs.isNotEmpty) {
      for (var i = _sweepFireballs.length - 1; i >= 0; i--) {
        final fb = _sweepFireballs[i];
        final vy = fb.vy + _sweepFireballGravity * dtSec;
        final y = fb.y + vy * dtSec;
        if (y >= _groundY - 4) {
          _explodeAt(fb.x, _groundY - 4);
          _sweepFireballs.removeAt(i);
        } else {
          _sweepFireballs[i] = fb.copyWith(y: y, vy: vy);
        }
      }
    }

    if (_roadSweepDelaySec > 0) {
      _roadSweepDelaySec -= dtSec;
      return;
    }

    _roadSweepDelaySec = _roadSweepIntervalSec;
    _sweepFireballs.add(_dropFireball());
  }

  /// Picks the next falling fireball: aimed at the nearest obstacle visible on
  /// screen when one exists (with a little jitter so it feels like rain),
  /// otherwise a random spot on the visible road ahead.
  SweepFireball _dropFireball() {
    var targetX =
        _stickman.x +
        80 +
        _rng.nextDouble() * max(40.0, _width - _stickman.x - 120);
    var bestDist = 1e9;
    for (final o in _obstacles) {
      final cx = o.x + o.width / 2;
      final d = cx - _stickman.x;
      if (d < 0) continue;
      if (cx > _width) continue; // only target obstacles seen on screen
      if (d < bestDist) {
        bestDist = d;
        targetX = cx;
      }
    }
    // Jitter so the rain doesn't look laser-guided.
    targetX = (targetX + (_rng.nextDouble() - 0.5) * 90).clamp(
      _stickman.x + 40,
      _width - 30,
    );
    return SweepFireball(x: targetX, y: -60, vy: _sweepFireballStartVy);
  }

  /// Explodes a fireball at [x], [y]: wipes EVERY obstacle visible on screen
  /// with shatter debris + score popups, plus an expanding shockwave ring +
  /// flash and a strong camera kick. ROAD SWEEP guarantees 100% of on-screen
  /// obstacles are destroyed.
  void _explodeAt(double x, double y) {
    for (var idx = _obstacles.length - 1; idx >= 0; idx--) {
      final o = _obstacles[idx];
      final cx = o.x + o.width / 2;
      // Only blast obstacles actually seen on screen.
      if (cx < 0 || cx > _width) continue;
      _destroyRoadSweepTargetAt(idx);
    }
    _sweepShockwaves.add(SweepShockwave(x: x, y: y, remainingSec: 0.5));
    _sweepShakeSec = max(_sweepShakeSec, 0.18);
  }

  /// Applies the fireball destruction effect to one obstacle: shatter debris
  /// at its center plus a score popup (scaled by the ROAD SWEEP tier), then
  /// removes it.
  void _destroyRoadSweepTargetAt(int idx) {
    if (idx < 0 || idx >= _obstacles.length) return;
    final o = _obstacles[idx];
    final cx = o.x + o.width / 2;
    final cy = o.y + o.height / 2;
    final killed = _damageObstacleAt(
      idx,
      _legendaryAttack(LegendarySkill.roadSweep),
      legendary: true,
    );
    if (!killed) return;
    _spawnSmashDebris(o);
    _skillDamageCount++;
    final gained =
        (5 * _comboMult * _legendaryDamageMult(LegendarySkill.roadSweep))
            .round();
    _score += gained;
    _smashScorePopups.add(
      SmashScorePopup(
        x: cx,
        y: cy,
        remainingSec: 0.8,
        score: gained,
      ),
    );
    _obstacles.removeAt(idx);
  }

  /// TEMPEST storm zap: while the invincibility window is active, lightning
  /// strikes the nearest obstacle visible on screen every 0.8 seconds,
  /// destroying it with shatter debris, a jagged bolt visual and tier-scaled
  /// score.
  void _updateTempestZap(double dtSec) {
    if (_tempestZaps.isNotEmpty) {
      for (var i = _tempestZaps.length - 1; i >= 0; i--) {
        final z = _tempestZaps[i];
        final rem = z.remainingSec - dtSec;
        if (rem <= 0) {
          _tempestZaps.removeAt(i);
        } else {
          _tempestZaps[i] = z.copyWith(remainingSec: rem);
        }
      }
    }

    if (_tempestSec <= 0) {
      _tempestZapDelaySec = 0;
      return;
    }
    if (_tempestZapDelaySec > 0) {
      _tempestZapDelaySec -= dtSec;
      return;
    }
    _tempestZapDelaySec = _tempestZapIntervalSec;

    // Strike the nearest obstacle visible on screen.
    Obstacle? target;
    var best = 1e9;
    for (final o in _obstacles) {
      final cx = o.x + o.width / 2;
      if (cx < 0 || cx > _width) continue;
      final d = (cx - _stickman.x).abs();
      if (d < best) {
        best = d;
        target = o;
      }
    }
    if (target == null) return;
    _strikeTempestTarget(target);
  }

  /// Destroys one obstacle with a TEMPEST lightning strike: bolt visual,
  /// shatter debris, tier-scaled score popup and a small camera kick.
  void _strikeTempestTarget(Obstacle o) {
    final cx = o.x + o.width / 2;
    final cy = o.y + o.height / 2;
    _tempestZaps.add(
      TempestZap(
        x: cx,
        y: cy,
        remainingSec: 0.35,
        seed: _rng.nextInt(1 << 20),
      ),
    );
    final idx = _obstacles.indexOf(o);
    if (idx >= 0) {
      final killed = _damageObstacleAt(
        idx,
        _legendaryAttack(LegendarySkill.tempest),
        legendary: true,
      );
      if (killed) {
        _spawnSmashDebris(o);
        _skillDamageCount++;
        final gained =
            (5 * _comboMult * _legendaryDamageMult(LegendarySkill.tempest))
                .round();
        _score += gained;
        _smashScorePopups.add(
          SmashScorePopup(x: cx, y: cy, remainingSec: 0.8, score: gained),
        );
        _obstacles.removeAt(idx);
      }
    }
    _sweepShakeSec = max(_sweepShakeSec, 0.12);
  }

  /// TIME REWIND payoff: when the rewind window ends, a temporal shockwave
  /// erupts from the stickman, destroying nearby on-screen obstacles with
  /// tier-scaled score, a cyan shockwave ring and a strong camera kick.
  void _paradoxBurst() {
    final radius = 200 + 30 * _legendaryTier(LegendarySkill.reverseRun);
    final mult = _legendaryDamageMult(LegendarySkill.reverseRun);
    for (var idx = _obstacles.length - 1; idx >= 0; idx--) {
      final o = _obstacles[idx];
      final cx = o.x + o.width / 2;
      final cy = o.y + o.height / 2;
      if (cx < 0 || cx > _width) continue;
      final dx = (cx - _stickman.x).abs();
      final dy = cy - (_groundY - 4);
      // Elliptical reach: wide horizontally, generous vertically.
      final inBurst =
          (dx * dx) / (radius * radius) +
              (dy * dy) / (radius * radius * 2.25) <=
          1.0;
      if (!inBurst) continue;
      final killed = _damageObstacleAt(
        idx,
        _attackPower * mult,
        legendary: true,
      );
      if (!killed) continue;
      _spawnSmashDebris(o);
      _skillDamageCount++;
      final gained = (5 * _comboMult * mult).round();
      _score += gained;
      _smashScorePopups.add(
        SmashScorePopup(x: cx, y: cy, remainingSec: 0.8, score: gained),
      );
      _obstacles.removeAt(idx);
    }
    _sweepShockwaves.add(
      SweepShockwave(
        x: _stickman.x,
        y: _groundY - 4,
        remainingSec: 0.6,
        hue: ShockwaveHue.cyan,
      ),
    );
    _sweepShakeSec = max(_sweepShakeSec, 0.2);
  }

  /// GOLD RUSH update: while the 10-second window is active, every on-screen
  /// obstacle is continuously converted into coins so the player farms them
  /// instead of dodging.
  void _updateGoldRush(double dtSec) {
    if (_goldRushSec <= 0) {
      return;
    }
    _convertObstaclesToCoins();
  }

  /// Spawns particle debris at the obstacle's center for the shatter effect.
  /// Debris flies outward in the direction from the stickman toward the obstacle.
  void _spawnSmashDebris(Obstacle o) {
    const debrisCount = 14;
    // Drop the oldest particles when a big area hit would push the list past
    // the cap, so debris paint never grows without bound.
    if (_smashDebris.length + debrisCount > _maxSmashDebris) {
      _smashDebris.removeRange(
        0,
        _smashDebris.length + debrisCount - _maxSmashDebris,
      );
    }
    final cx = o.x + o.width / 2;
    final cy = o.y + o.height / 2;

    // Direction from stickman center to obstacle center.
    final stickmanCenterY = _stickman.y - _stickmanHeightPx() * 0.4;
    final dx = cx - _stickman.x;
    final dy = cy - stickmanCenterY;
    final baseAngle = atan2(dy, dx);

    for (int i = 0; i < debrisCount; i++) {
      // Spread debris ±72° around the stickman→obstacle direction.
      final spread = (_rng.nextDouble() - 0.5) * pi * 0.8;
      final angle = baseAngle + spread;
      final speed = 220 + _rng.nextDouble() * 480;
      _smashDebris.add(
        SmashDebris(
          x: cx,
          y: cy,
          vx: cos(angle) * speed,
          vy: sin(angle) * speed,
          remainingSec: 0.34 + _rng.nextDouble() * 0.24,
          size: 3.0 + _rng.nextDouble() * 8.0,
          obstacleType: o.type,
        ),
      );
    }
  }

  /// Updates smash debris positions, lifetimes, and removes expired particles.
  void _updateSmashDebris(double dtSec) {
    for (int i = _smashDebris.length - 1; i >= 0; i--) {
      final d = _smashDebris[i];
      final newRemaining = d.remainingSec - dtSec;
      if (newRemaining <= 0) {
        _smashDebris.removeAt(i);
        continue;
      }
      _smashDebris[i] = d.copyWith(
        x: d.x + d.vx * dtSec,
        y: d.y + d.vy * dtSec,
        vy: d.vy + 800 * dtSec, // gravity
        remainingSec: newRemaining,
      );
    }
  }

  /// Updates smash score popups (float upward, fade, and removes expired ones).
  void _updateSmashScorePopups(double dtSec) {
    for (int i = _smashScorePopups.length - 1; i >= 0; i--) {
      final p = _smashScorePopups[i];
      final newRemaining = p.remainingSec - dtSec;
      if (newRemaining <= 0) {
        _smashScorePopups.removeAt(i);
        continue;
      }
      // Float upward at ~45 px/s.
      _smashScorePopups[i] = p.copyWith(
        y: p.y - 45 * dtSec,
        remainingSec: newRemaining,
      );
    }
  }

  void tick(double dtSec) {
    // The fatal-hit camera kick keeps decaying even after the run ends so the
    // death shake settles while the game-over cinematic plays.
    _gameOverKickSec = max(0, _gameOverKickSec - dtSec);
    _hitShakeSec = max(0, _hitShakeSec - dtSec);

    if (_status != GameStatus.running) {
      _timeSec += dtSec;
      return;
    }

    // Hit-freeze: all motion stops for a few frames on a hit so it lands hard.
    if (_hitFreezeSec > 0) {
      _hitFreezeSec = max(0, _hitFreezeSec - dtSec);
      return;
    }

    // Legendary-hit slow motion: brief time dilation right after the impact.
    if (_slowMoRealSec > 0) {
      _slowMoRealSec = max(0, _slowMoRealSec - dtSec);
      dtSec = dtSec * 0.3;
    }

    _timeSec += dtSec;
    _levelTimeSec += dtSec;

    // RANDOM/endless level: rotate the visual theme every 500 meters, with a
    // cinematic transition. Themes are drawn from a shuffled bag (a fresh
    // shuffle of all five scenes) so no theme repeats until the whole set has
    // been shown.
    if (_level.levelIndex == 6) {
      // Scene duration scales by 2x each scene: scene 1 = 2, scene 2 = 4,
      // scene 3 = 6, scene 4 = 8 ... multipliers of a 250m base, i.e.
      // 500m, 1000m, 1500m, 2000m, ... The next milestone is the cumulative
      // sum of those intervals. Themes are drawn from a shuffled bag (a fresh
      // shuffle of all five scenes) so no theme repeats until all are shown.
      final nextScene = _randomThemeBand + 1;
      final nextMilestoneMeters = 100 * (nextScene * (nextScene + 1) ~/ 2);
      if (_distanceMeters >= nextMilestoneMeters) {
        _randomThemeBand = nextScene;
        _randomThemeIndexPrev = _randomThemeIndex;
        _randomThemeIndex = _nextRandomTheme();
        _themeTransitionSec = themeTransitionDurationSec;
      }
    }
    _themeTransitionSec = max(0, _themeTransitionSec - dtSec);
    _entranceCinematicSec = max(0, _entranceCinematicSec - dtSec);

    _collisionGraceSec = max(0, _collisionGraceSec - dtSec);
    _postJumpCollisionGraceSec = max(0, _postJumpCollisionGraceSec - dtSec);
    _damageGraceSec = max(0, _damageGraceSec - dtSec);
    _damageFlashSec = max(0, _damageFlashSec - dtSec);
    _healFlashSec = max(0, _healFlashSec - dtSec);

    _crawlRemainingSec = max(0, _crawlRemainingSec - dtSec);
    _smashActiveSec = max(0, _smashActiveSec - dtSec);
    _smashCooldownSecRemaining = max(0, _smashCooldownSecRemaining - dtSec);

    // Decay temporary skill-driven buffs.
    _overdriveSec = max(0, _overdriveSec - dtSec);
    _perfectLandingBoostSec = max(0, _perfectLandingBoostSec - dtSec);
    _coinStreakBurstSec = max(0, _coinStreakBurstSec - dtSec);

    // Decay legendary skill timers.
    _autoStrikeSec = max(0, _autoStrikeSec - dtSec);
    final wasReversing = _reverseSec > 0;
    _tempestSec = max(0, _tempestSec - dtSec);
    _reverseSec = max(0, _reverseSec - dtSec);
    final wasGoldRush = _goldRushSec > 0;
    _goldRushSec = max(0, _goldRushSec - dtSec);
    if (wasGoldRush && _goldRushSec <= 0) _goldRushHitIds.clear();
    _goldRushSplashSec = max(0, _goldRushSplashSec - dtSec);
    // TIME REWIND payoff: when the rewind window ends, a temporal shockwave
    // blasts nearby obstacles. The pushed-back obstacles are given a grace
    // period (matching the rewind length) to scroll back into view before the
    // right-edge cull resumes.
    if (wasReversing && _reverseSec <= 0) {
      _reverseReentrySec = _reverseWindowSec;
      _paradoxBurst();
    }
    _reverseReentrySec = max(0, _reverseReentrySec - dtSec);

    // End a combo chain when it has been inactive past its window.
    if (_comboWindowSec > 0) {
      _comboWindowSec -= dtSec;
      if (_comboWindowSec <= 0) {
        _comboWindowSec = 0;
        _comboCount = 0;
        _comboMult = 1.0;
      }
    }
    if (_magnetRemainingSec <= 0 && _coinStreakBurstSec > 0) {
      _magnetRemainingSec = _coinStreakBurstSec;
      _coinStreakBurstSec = 0;
    }

    _initialObstacleDelaySec = max(0, _initialObstacleDelaySec - dtSec);

    // Update smash debris particles.
    _updateSmashDebris(dtSec);
    _updateSmashScorePopups(dtSec);
    _updateHitFx(dtSec);
    _updateObstacleDeaths(dtSec);

    _recomputeSpawnCadence();

    _updatePowerUps(dtSec);
    _updateAutoStrike(dtSec);
    _updateRoadSweep(dtSec);
    _updateTempestZap(dtSec);
    _updateGoldRush(dtSec);
    _updateStickmanPhysics(dtSec);
    _updateWorld(dtSec);
    _handleCollisionsAndCollect();

    // Safety clamp.
    if (_stickman.y > _groundY) {
      _stickman = _stickman.copyWith(y: _groundY, vy: 0);
    }
  }

  /// Running speed rises at each 100-meter milestone reached, for every level —
  /// matching the endless scene cadence. Bumped +5% per step, capped so endless
  /// runs don't spiral out of control.
  double _steppedSpeed() {
    final step = (_distanceMeters / 200.0).floor().clamp(0, 12);
    final base = _level.tuning.speed;
    final rampMult = _level.levelIndex == 6
        ? _skills.speedRampMult
        : 1.0;
    final boosted =
        _perfectLandingBoostSec > 0 ? _skills.perfectLandingBoostPx : 0.0;
    return base * (1 + step * 0.1 * rampMult) + boosted;
  }

  void _recomputeSpawnCadence() {
    // Difficulty: ramp spawn rate slightly as coins increase.
    final base = _level.tuning.obstacleSpawnEvery;

    // Make obstacles a bit more frequent over time.
    final timeRamp = min(0.35, _levelTimeSec / 90.0 * 0.35);
    final coinRampSpawn = min(0.25, _coinsCollected / 35.0 * 0.25);

    _baseSpawnEverySec = max(0.55, base * (1 - timeRamp - coinRampSpawn));
  }

  /// Rolls a random spawn interval so obstacle gaps vary: sometimes close
  /// together, sometimes far apart (0.6x to 2.0x the base cadence).
  void _rollNextSpawnInterval() {
    _nextSpawnEverySec = _baseSpawnEverySec * (0.6 + _rng.nextDouble() * 1.4);
  }

  void _updatePowerUps(double dtSec) {
    _shieldRemainingSec = max(0, _shieldRemainingSec - dtSec);
    _magnetRemainingSec = max(0, _magnetRemainingSec - dtSec);
  }

  void _updateStickmanPhysics(double dtSec) {
    final gravity = _level.tuning.gravity;
    final nextVy = _stickman.vy + gravity * dtSec;
    final nextY = _stickman.y + nextVy * dtSec;

    // Ground collision:
    // Only clamp when we're actually falling (vy >= 0). This prevents
    // a very small/irregular dt on web from immediately snapping the jump
    // back to the ground on the first frame.
    if (nextY >= _groundY && _stickman.vy >= 0) {
      _stickman = _stickman.copyWith(y: _groundY, vy: 0);
      _airJumpsLeft = 1;
      // Perfect landing: coming down after a jump grants a speed burst.
      if (_skills.perfectLanding > 0 && _wasAirborne) {
        _perfectLandingBoostSec = _skills.perfectLandingDurationSec;
      }
      _wasAirborne = false;
      return;
    }

    _wasAirborne = true;
    _stickman = _stickman.copyWith(y: nextY, vy: nextVy);
  }

  void _updateWorld(double dtSec) {
    // Move and spawn with world scrolling:
    // Obstacles/coins/powerups move left, stickman stays horizontally.
    var speed = _steppedSpeed();

    // The tutorial world scrolls a little slower so first-timers can read and
    // react comfortably.
    if (_tutorialMode) speed *= 0.8;

    // TEMPEST legendary: slow the world to ~50% for the window.
    if (_tempestSec > 0) speed *= 0.5;

    // TIME REWIND legendary: unscroll the world while active.
    final reversing = _reverseSec > 0 && _legendaries.contains(LegendarySkill.reverseRun);
    if (reversing) speed = -speed;

    // Convert dt & speed to px delta.
    final dx = speed * dtSec;
    _scrollPx += dx;

    // TIME REWIND: bring back obstacles, power-ups and coins that already
    // passed behind the stickman. Left-culled entities are parked in a short
    // history with the scroll position where they were removed; as the world
    // scrolls backwards the most recently passed ones are re-added at their
    // recorded position so they scroll back through the screen (spacing
    // preserved).
    if (dx < 0 && _culledObstacles.isNotEmpty) {
      while (_culledObstacles.isNotEmpty &&
          _culledObstacles.last.culledScrollPx >= _scrollPx) {
        final entry = _culledObstacles.removeLast();
        _obstacles.add(entry.obstacle);
      }
    }
    if (dx < 0 && _culledPowerUps.isNotEmpty) {
      while (_culledPowerUps.isNotEmpty &&
          _culledPowerUps.last.culledScrollPx >= _scrollPx) {
        final entry = _culledPowerUps.removeLast();
        _powerUps.add(entry.powerUp);
      }
    }
    if (dx < 0 && _culledCoins.isNotEmpty) {
      while (_culledCoins.isNotEmpty &&
          _culledCoins.last.culledScrollPx >= _scrollPx) {
        final entry = _culledCoins.removeLast();
        _coins.add(entry.coin);
      }
    }

    // Spawn logic.
    // Do not spawn obstacle columns during the initial delay window, while
    // reversing (reversing is a recovery window, not a farming tool), or in
    // tutorial mode (the live tutorial places its own practice hazards).
    if (!_tutorialMode && _initialObstacleDelaySec <= 0 && !reversing) {
      _spawnTimerSec += dtSec;
      while (_spawnTimerSec >= _nextSpawnEverySec) {
        _spawnTimerSec -= _nextSpawnEverySec;
        _spawnTick += 1;
        _spawnObstacleColumn();
        _rollNextSpawnInterval();
      }
    }

    // Scroll existing entities. Obstacles also decay their hit visuals
    // (flash, bar, wobble).
    for (var i = 0; i < _obstacles.length; i++) {
      final o = _obstacles[i];
      double nextX;
      var nextKnockVx = o.knockVx;
      var nextKnockSpin = o.knockSpin;
      var nextKnockDist = o.knockDist;
      if (o.knockVx > 0) {
        // A hit survivor is knocked back to the far right edge. During this
        // flight the scroll does not pull it back. Ground obstacles tumble
        // (spin angle grows with the distance flown over their turn radius);
        // air obstacles keep their angle and bounce along the path instead.
        // When it arrives it lands upright and scrolls in again from the
        // right side, so it must be hit again to break.
        const farRightGap = 60.0;
        final targetX = _width + farRightGap;
        final air = isAirObstacle(o.type);
        if (o.x >= targetX) {
          nextX = o.x;
          nextKnockVx = 0;
          nextKnockSpin = 0;
          nextKnockDist = 0;
        } else {
          nextX = o.x + o.knockVx * dtSec;
          final travel = max(0.0, nextX - o.x);
          if (air) {
            nextKnockSpin = 0;
            nextKnockDist = o.knockDist + travel;
          } else {
            nextKnockSpin = o.knockSpin + travel / _knockSpinRadius(o);
            nextKnockDist = 0;
          }
          if (nextX >= targetX) {
            nextX = targetX;
            nextKnockVx = 0;
            nextKnockSpin = 0;
            nextKnockDist = 0;
          }
        }
      } else {
        nextX = o.x - dx;
        nextKnockDist = 0;
      }
      // Tutorial practice hazards wait just in front of the runner so the
      // prompted JUMP / CRAWL / SMASH can always be tried at any pace.
      if (_tutorialMode) {
        final minX = _stickman.x + _stickmanWidthPx() * 0.5 + 8.0;
        if (nextX < minX) nextX = minX;
      }
      _obstacles[i] = o.copyWith(
        x: nextX,
        knockVx: nextKnockVx,
        knockSpin: nextKnockSpin,
        knockDist: nextKnockDist,
        hitFlashSec: max(0, o.hitFlashSec - dtSec),
        barSec: max(0, o.barSec - dtSec),
      );
    }
    for (var i = 0; i < _coins.length; i++) {
      _coins[i] = _coins[i].copyWith(x: _coins[i].x - dx);
    }
    for (var i = 0; i < _powerUps.length; i++) {
      _powerUps[i] = _powerUps[i].copyWith(x: _powerUps[i].x - dx);
    }

    // Magnet pull: attract coins in a straight line toward the stickman's
    // head — no orbital swirl, so coins stream directly into the head instead
    // of circling up into the sky above it. The head is at bottom - 0.88 *
    // height (stickman.y is the feet).
    if (_magnetRemainingSec > 0 && _coins.isNotEmpty) {
      final magnetRange = max(_width, _height) * 0.5 * _skills.magnetRangeMult;
      final targetX = _stickman.x;
      final targetY = _stickman.y - _stickmanHeightPx() * 0.88;
      // Strong straight-line pull so coins converge on the head quickly;
      // eased off near the target so they settle instead of overshooting.
      const double pullStrength = 900.0;
      for (var i = 0; i < _coins.length; i++) {
        final c = _coins[i];
        final dx = targetX - c.x;
        final dy = targetY - c.y;
        final dist = sqrt(dx * dx + dy * dy);
        if (dist > magnetRange || dist < 1) continue;

        // Scale the pull down as a coin approaches so it eases into the head.
        final ease = (dist / magnetRange).clamp(0.2, 1.0);
        _coins[i] = c.copyWith(
          x: c.x + (dx / dist) * pullStrength * ease * dtSec,
          y: c.y + (dy / dist) * pullStrength * ease * dtSec,
        );
      }
    }

    _distanceMeters = max(0, _distanceMeters + dx / 100.0);

    // Track heal milestones: crossing an exact 500m boundary queues a
    // guaranteed heal and rolls once (10%) for that segment's single bonus
    // heal, placed mid-segment so it stays clear of the next marker.
    final healMilestone = (_distanceMeters / _healMilestoneMeters).floor();
    if (healMilestone > _lastHealMilestone) {
      _lastHealMilestone = healMilestone;
      _healMilestoneDue = true;
      _segmentBonusAtMeters = _rng.nextDouble() <= _healBonusChance
          ? healMilestone * _healMilestoneMeters +
              100 +
              _rng.nextDouble() * 300
          : null;
    }
    // Queue the segment's bonus heal once its threshold distance is reached.
    final bonusAt = _segmentBonusAtMeters;
    if (bonusAt != null && _distanceMeters >= bonusAt) {
      _segmentBonusAtMeters = null;
      _segmentBonusHealDue = true;
    }

    // Shield charge skill: regenerate a partial shield over distance (only
    // while moving forward).
    if (_skills.shieldCharge > 0 && _shieldRemainingSec <= 0 && dx > 0) {
      _shieldChargeMeters += dx / 100.0;
      if (_shieldChargeMeters >= _skills.shieldChargeEveryMeters) {
        _shieldChargeMeters = 0;
        _shieldRemainingSec = max(_shieldRemainingSec, _skills.shieldChargeAmount);
      }
    }

    // Remove out-of-screen entities. While reversing (and during the post-
    // rewind grace) the right-edge cull is suspended so obstacles pushed back
    // by TIME REWIND scroll back into view instead of being deleted. Obstacles,
    // power-ups and coins leaving the left edge are parked in the rewind
    // history instead of being dropped.
    final leftKill = -140.0;
    final cullRight = !reversing && _reverseReentrySec <= 0;
    for (var i = _obstacles.length - 1; i >= 0; i--) {
      final o = _obstacles[i];
      if (o.x + o.width < leftKill) {
        _culledObstacles.add(
          _CulledObstacle(obstacle: o, culledScrollPx: _scrollPx),
        );
        _obstacles.removeAt(i);
      }
    }
    for (var i = _powerUps.length - 1; i >= 0; i--) {
      final p = _powerUps[i];
      if (p.x + p.size * 0.5 < leftKill) {
        _culledPowerUps.add(
          _CulledPowerUp(powerUp: p, culledScrollPx: _scrollPx),
        );
        _powerUps.removeAt(i);
      }
    }
    for (var i = _coins.length - 1; i >= 0; i--) {
      final c = _coins[i];
      if (c.x + c.radius < leftKill) {
        _culledCoins.add(
          _CulledCoin(coin: c, culledScrollPx: _scrollPx),
        );
        _coins.removeAt(i);
      }
    }
    // Prune history entries too far behind the current scroll to ever be
    // reached by a rewind (older than the longest possible rewind window).
    const maxRewindPx = 4000.0;
    while (_culledObstacles.isNotEmpty &&
        _culledObstacles.first.culledScrollPx < _scrollPx - maxRewindPx) {
      _culledObstacles.removeAt(0);
    }
    while (_culledPowerUps.isNotEmpty &&
        _culledPowerUps.first.culledScrollPx < _scrollPx - maxRewindPx) {
      _culledPowerUps.removeAt(0);
    }
    while (_culledCoins.isNotEmpty &&
        _culledCoins.first.culledScrollPx < _scrollPx - maxRewindPx) {
      _culledCoins.removeAt(0);
    }
    _obstacles.removeWhere((o) => cullRight && o.x > _width + 140);
    _coins.removeWhere((c) => cullRight && c.x > _width + 140);
    _powerUps.removeWhere((p) => cullRight && p.x > _width + 140);
  }

  // ---------------------------------------------------------------------------
  // Live tutorial helpers (no effect outside tutorial mode)
  // ---------------------------------------------------------------------------

  /// Removes practice hazards from the previous tutorial step.
  void clearTutorialObstacles() {
    if (!_tutorialMode) return;
    _obstacles.clear();
  }

  /// Low ground hazard to hop over during the JUMP lesson.
  void spawnTutorialJumpHazard() {
    if (!_tutorialMode) return;
    _obstacles.add(
      _makeObstacle(
        type: ObstacleType.spike,
        x: _width * 0.66,
        bottomY: _groundY,
      ),
    );
  }

  /// Flying hazard at standing-head height to duck under during CRAWL.
  void spawnTutorialCrawlHazard() {
    if (!_tutorialMode) return;
    final base = _makeObstacle(
      type: ObstacleType.drone,
      x: _width * 0.66,
      bottomY: _groundY,
    );
    _obstacles.add(
      base.copyWith(y: _groundY - _stickmanHeightPx() - 10.0),
    );
  }

  /// Close obstacle placed inside smash reach for the SMASH lesson.
  void spawnTutorialSmashTarget() {
    if (!_tutorialMode) return;
    final x = _stickman.x + max(72.0, _width * 0.11);
    _obstacles.add(
      _makeObstacle(
        type: ObstacleType.cactus,
        x: x,
        bottomY: _groundY,
      ),
    );
  }

  /// A small arc of coins near the first jump.
  void spawnTutorialCoinArc() {
    if (!_tutorialMode) return;
    final baseX = _width * 0.56;
    final baseY = _groundY - 78.0;
    final radius = 6.5 * _coinRadiusMultiplier;
    for (var i = 0; i < 3; i++) {
      _coins.add(
        Coin(
          x: baseX + i * 36.0,
          y: baseY - (i == 1 ? 34.0 : 0.0),
          radius: radius,
          phase: i * 1.3,
        ),
      );
    }
  }

  /// A short line of coins to collect during the COINS lesson.
  void spawnTutorialCoinLine() {
    if (!_tutorialMode) return;
    final baseX = _width * 0.68;
    final y = _groundY - 46.0;
    final radius = 6.5 * _coinRadiusMultiplier;
    for (var i = 0; i < 3; i++) {
      _coins.add(
        Coin(
          x: baseX + i * 36.0,
          y: y,
          radius: radius,
          phase: i * 1.3,
        ),
      );
    }
  }

  void _spawnObstacleColumn() {
    // Choose a rule index using ruleOrder progression.
    final ruleIndex =
        _level.ruleOrder[(_spawnTick ~/ 3) % _level.ruleOrder.length];
    final candidateRuleIndices = _level.obstacleRules
        .asMap()
        .entries
        .where((e) => e.key == ruleIndex)
        .map((e) => e.key)
        .toList();

    final chosenRule = candidateRuleIndices.isEmpty
        ? _pickWeightedRule()
        : _level.obstacleRules[candidateRuleIndices.first];

    // Spawn columns from the far right edge of the screen.
    // For the very first column, spawn much further right so it enters
    // the viewport from the right side (not appearing mid-screen).
    // Add random variation (±60px) so obstacle distances aren't identical.
    final baseX = (_spawnTick <= 1) ? (_width + 260) : (_width + 60);
    final colX = baseX + (_rng.nextDouble() - 0.5) * 200;

    final stickmanBottom = _groundY;
    final r = _rng.nextDouble();

    // Spawn coins near columns if allowed.
    if (chosenRule.spawnCoins && r <= _level.tuning.coinChance) {
      _spawnCoinsAroundColumn(colX: colX, bottomY: stickmanBottom);
    }

    // Spawn power-ups. Magnet/shield keep their rule-based odds; heals are
    // handled exclusively by the 500m / 5% heal rule below.
    final nonHealPowerUps = chosenRule.powerUps
        .where((t) => t != PowerUpType.heal25 && t != PowerUpType.heal50)
        .toList();
    if (nonHealPowerUps.isNotEmpty &&
        _rng.nextDouble() <= _level.tuning.powerUpChance) {
      _spawnPowerUpNearColumn(
        colX: colX,
        bottomY: stickmanBottom,
        available: nonHealPowerUps,
      );
    }

    // Heal rule: guaranteed at each 500m milestone; between milestones at
    // most one bonus heal per segment (rolled once when the segment started).
    if (_healMilestoneDue) {
      _healMilestoneDue = false;
      _spawnHealPowerUp(colX: colX, bottomY: stickmanBottom);
    } else if (_segmentBonusHealDue) {
      _segmentBonusHealDue = false;
      _spawnHealPowerUp(colX: colX, bottomY: stickmanBottom);
    }

    // Spawn 1-2 obstacles depending on spawnTick & difficulty.
    final obstacleCount = (_spawnTick % 8 == 0) ? 2 : 1;

    for (var j = 0; j < obstacleCount; j++) {
      final obstacleType = chosenRule
          .obstacleTypes[_rng.nextInt(chosenRule.obstacleTypes.length)];
      final obstacle = _makeObstacle(
        type: obstacleType,
        x: colX + j * 30,
        bottomY: stickmanBottom,
      );
      _obstacles.add(obstacle);
    }
  }

  Obstacle _makeObstacle({
    required ObstacleType type,
    required double x,
    required double bottomY,
  }) {
    // Sizes roughly tuned for “stickman passability”.
    // For flying obstacles, y is set above ground.
    double width;
    double height;
    double y;

    final laneSkew = (_rng.nextDouble() - 0.5) * 24.0;

    switch (type) {
      case ObstacleType.spike:
        width = 22;
        height = 50;
        y = bottomY - height;
        break;
      case ObstacleType.stalagmite:
        width = 26;
        height = 62;
        y = bottomY - height;
        break;
      case ObstacleType.rollingRock:
        width = 34;
        height = 34;
        y = bottomY - height * 0.85;
        break;
      case ObstacleType.drone:
        width = 34;
        height = 22;
        y = bottomY - 140 - _rng.nextDouble() * 40;
        break;
      case ObstacleType.bat:
        width = 36;
        height = 24;
        y = bottomY - 160 - _rng.nextDouble() * 55;
        break;
      case ObstacleType.laser:
        width = 70;
        height = 16;
        y = bottomY - 160 - _rng.nextDouble() * 90;
        break;
      case ObstacleType.fireJet:
        width = 34;
        height = 28;
        y = bottomY - 28 - _rng.nextDouble() * 20;
        break;
      case ObstacleType.fireball:
        width = 26;
        height = 26;
        y = bottomY - 220 - _rng.nextDouble() * 90;
        break;
      case ObstacleType.pendulumMine:
        width = 26;
        height = 34;
        y = bottomY - 240 - _rng.nextDouble() * 70;
        break;
      case ObstacleType.cactus:
        width = 28;
        height = 54;
        y = bottomY - height;
        break;
    }

    // Add slight y wobble.
    y += laneSkew * 0.15;

    final needsForeground =
        type == ObstacleType.rollingRock || type == ObstacleType.pendulumMine;

    final rotation = (type == ObstacleType.pendulumMine)
        ? (_rng.nextDouble() - 0.5) * 0.6
        : 0.0;
    final phase = _rng.nextDouble() * 10;

    final maxHp = obstacleMaxHealth(type);
    return Obstacle(
      type: type,
      x: x,
      y: y,
      width: width,
      height: height,
      foreground: needsForeground,
      rotation: rotation,
      phase: phase,
      id: _nextObstacleId++,
      hp: maxHp,
      maxHp: maxHp,
    );
  }

  ObstacleSpawnRule _pickWeightedRule() {
    final total = _level.obstacleRules.fold<double>(
      0,
      (sum, r) => sum + r.weight,
    );
    final target = _rng.nextDouble() * (total == 0 ? 1 : total);

    double acc = 0;
    for (final r in _level.obstacleRules) {
      acc += r.weight;
      if (target <= acc) return r;
    }
    return _level.obstacleRules.last;
  }

  void _spawnCoinsAroundColumn({
    required double colX,
    required double bottomY,
  }) {
    // Spawn 1-3 coins.
    final count = 1 + _rng.nextInt(3);
    final baseY = bottomY - (80 + _rng.nextDouble() * 110);

    for (var i = 0; i < count; i++) {
      final radius = (5.5 + _rng.nextDouble() * 2.5) * _coinRadiusMultiplier;
      final y = baseY - i * (22 + _rng.nextDouble() * 18);
      _coins.add(
        Coin(
          x: colX + i * 18.0,
          y: y,
          radius: radius,
          phase: _rng.nextDouble() * 10,
        ),
      );
    }
  }

  void _spawnPowerUpNearColumn({
    required double colX,
    required double bottomY,
    required List<PowerUpType> available,
  }) {
    final type = available[_rng.nextInt(available.length)];
    final size = 26.0 + _rng.nextDouble() * 6.0;
    final y = bottomY - 90 - _rng.nextDouble() * 150;

    _powerUps.add(
      PowerUp(
        type: type,
        x: colX + 10,
        y: y,
        size: size,
        phase: _rng.nextDouble() * 10,
      ),
    );
  }

  /// Spawns a heal power-up near a column, picking heal25/heal50 at random
  /// from the heals the current level supports (heal25 as fallback).
  void _spawnHealPowerUp({
    required double colX,
    required double bottomY,
  }) {
    final heals = <PowerUpType>{
      for (final rule in _level.obstacleRules)
        ...rule.powerUps.where(
          (t) => t == PowerUpType.heal25 || t == PowerUpType.heal50,
        ),
    }.toList();
    final type =
        heals.isEmpty ? PowerUpType.heal25 : heals[_rng.nextInt(heals.length)];
    final size = 26.0 + _rng.nextDouble() * 6.0;
    final y = bottomY - 90 - _rng.nextDouble() * 150;

    _powerUps.add(
      PowerUp(
        type: type,
        x: colX + 10,
        y: y,
        size: size,
        phase: _rng.nextDouble() * 10,
      ),
    );
  }

  void _handleCollisionsAndCollect() {
    // Determine stickman collision rectangle using a fixed size model.
    final stickmanW = _stickmanWidthPx();
    final baseStickmanH = _stickmanHeightPx();
    // While crawling, lower head -> reduce collision box height.
    final stickmanH = _crawlRemainingSec > 0
        ? baseStickmanH * 0.58
        : baseStickmanH;

    // Magnet: if active, coins become easier to collect and are pulled
    // toward the stickman within a wide radius (50% of the screen).
    final magnetPull = _magnetRemainingSec > 0;

    // Coin collection.
    // During an AUTO-STRIKE leap the stickman is a teleport blur crossing the
    // road; it must not vacuum up coins/power-ups along the way (that made the
    // HUD coin value jump and heal-flashes flicker over the HUD). Pickups are
    // collected normally again once the stickman is grounded between strikes.
    final isAutoStrikeLeap = _autoStrikeLeapSec > 0;
    if (_coins.isNotEmpty && !isAutoStrikeLeap) {
      final magnetRange =
          magnetPull ? max(_width, _height) * 0.5 * _skills.magnetRangeMult : 42.0;
      _coins.removeWhere((c) {
        final dx = (c.x - _stickman.x).abs();
        if (dx > magnetRange) return false;

        final coinRect = c.collisionRect();
        final stickRect = _stickman.collisionRect(
          width: stickmanW,
          height: stickmanH,
        );
        final hit =
            coinRect.intersects(stickRect) || dx < 18 && _stickman.y < c.y + 18;

        if (hit) {
          _coinsCollected += 1;
          final coinGain = (10 * _skills.coinValueMult).round();
          var scoreGain = (coinGain * _skills.scoreMult).round();
          // Skill: coin streak triggers a magnet burst.
          if (_skills.coinStreak > 0) {
            _coinStreak += 1;
            if (_coinStreak % _skills.coinStreakEvery == 0) {
              _coinStreakBurstSec = _skills.coinStreakBurstSec;
            }
          }
          scoreGain = (scoreGain * _comboMult).round();
          _score += scoreGain;
          _smashScorePopups.add(
            SmashScorePopup(x: c.x, y: c.y, remainingSec: 0.8, score: scoreGain),
          );
          return true;
        }
        return false;
      });
    }

    // Power-up collection (skipped mid AUTO-STRIKE leap, see above).
    if (_powerUps.isNotEmpty && !isAutoStrikeLeap) {
      _powerUps.removeWhere((p) {
        final pr = p.collisionRect();
        final sr = _stickman.collisionRect(width: stickmanW, height: stickmanH);
        if (!pr.intersects(sr)) return false;

        if (p.type == PowerUpType.shield) {
          _shieldRemainingSec = max(_shieldRemainingSec, 6.0);
          _score += (25 * _skills.scoreMult).round();
        } else if (p.type == PowerUpType.magnet) {
          _magnetRemainingSec = max(
            _magnetRemainingSec,
            6.0 * _skills.magnetDurationMult,
          );
          _score += (25 * _skills.scoreMult).round();
        } else if (p.type == PowerUpType.heal25) {
          _lifePercent = min(100.0, _lifePercent + 25 + _skills.healBonus);
          _score += (15 * _skills.scoreMult).round();
          _healFlashSec = max(_healFlashSec, 0.35);
        } else if (p.type == PowerUpType.heal50) {
          _lifePercent = min(100.0, _lifePercent + 50 + _skills.healBonus);
          _score += (15 * _skills.scoreMult).round();
          _healFlashSec = max(_healFlashSec, 0.45);
        }

        return true;
      });
    }

    // Obstacle collisions.
    final destroyedByShield = <Obstacle>[];
    for (final o in _obstacles) {
      // If we're moving upward, make collision non-lethal so late taps don't
      // instantly kill before the jump is visually confirmed.
      if (_stickman.vy < 0) continue;

      if (_collisionGraceSec > 0 || _postJumpCollisionGraceSec > 0) continue;

      final or = o.collisionRect();
      final sr = _stickman.collisionRect(width: stickmanW, height: stickmanH);
      if (!or.intersects(sr)) continue;

      // The live tutorial never hurts the player; practice hazards are purely
      // visual targets for the coached move.
      if (_tutorialMode) continue;

      if (_shieldRemainingSec > 0) {
        destroyedByShield.add(o);
        continue;
      }

      // Invulnerable right after taking damage (grace window) so a single
      // touching column can't drain all life at once.
      if (_damageGraceSec > 0) continue;

      // Overdrive window: invulnerable right after a smash.
      if (_overdriveSec > 0) continue;

      // TEMPEST legendary: invincible for the whole window.
      if (_tempestSec > 0) continue;

      // AUTO-STRIKE legendary: the ninja plows through — obstacles in the
      // leap path get smashed instead of damaging the runner.
      if (_autoStrikeSec > 0) {
        destroyedByShield.add(o);
        continue;
      }

      // ROAD SWEEP legendary: a sweeping window — no damage taken.
      if (_roadSweepSec > 0) continue;

      // TIME REWIND legendary: unscrolling is a recovery window — no damage.
      if (_reverseSec > 0 && _legendaries.contains(LegendarySkill.reverseRun)) continue;

      _lifePercent = max(0, _lifePercent - _obstacleDamage(o.type));
      _damageGraceSec = 0.35 + _skills.damageGraceBonus;
      _damageFlashSec = 0.35;
      _hitCount += 1;
      // Getting hit resets the combo chain.
      _comboCount = 0;
      _comboMult = 1.0;
      _smashScorePopups.add(
        SmashScorePopup(
          x: o.x + o.width / 2,
          y: o.y + o.height / 2,
          remainingSec: 0.8,
          score: -_obstacleDamage(o.type),
        ),
      );

      if (_lifePercent <= 0) {
        _status = GameStatus.gameOver;
        // Fatal-hit camera kick: sharp shake + red flash on the killing blow.
        _gameOverKickSec = gameOverKickDurationSec;
        return;
      }
    }

    if (destroyedByShield.isNotEmpty) {
      for (final o in destroyedByShield) {
        _spawnSmashDebris(o);
        _score += 5;
        _smashScorePopups.add(
          SmashScorePopup(
            x: o.x + o.width / 2,
            y: o.y + o.height / 2,
            remainingSec: 0.8,
            score: 5,
          ),
        );
      }
      _obstacles.removeWhere(destroyedByShield.contains);
    }
  }

  void _resetWorldForViewport() {
    // Keep objects in the same “world” but clamp them if they are wildly off due to resize.
    _stickman = Stickman(
      x: _stickmanX,
      y: min(_stickman.y, _groundY),
      vy: _stickman.vy,
    );
  }

  double _stickmanWidthPx() {
    return max(32, _width * 0.12);
  }

  double _stickmanHeightPx() {
    return max(90, _height * 0.22);
  }

  /// Life lost on collision. Big obstacles -10, small -5.
  int _obstacleDamage(ObstacleType type) {
    switch (type) {
      case ObstacleType.stalagmite:
      case ObstacleType.cactus:
      case ObstacleType.rollingRock:
      case ObstacleType.pendulumMine:
        return 10;
      case ObstacleType.spike:
      case ObstacleType.drone:
      case ObstacleType.laser:
      case ObstacleType.bat:
      case ObstacleType.fireJet:
      case ObstacleType.fireball:
        return 5;
    }
  }
}
