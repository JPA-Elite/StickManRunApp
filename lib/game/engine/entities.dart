import 'package:flutter/foundation.dart';

enum ObstacleType {
  spike,
  cactus,
  rollingRock,
  drone,
  laser,
  bat,
  stalagmite,
  fireJet,
  fireball,
  pendulumMine,
}

enum PowerUpType {
  shield,
  magnet,
  heal25,
  heal50,
}

@immutable
class RectF {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const RectF({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  bool intersects(RectF other) {
    return !(other.left > right || other.right < left || other.top > bottom || other.bottom < top);
  }
}

@immutable
class Obstacle {
  final ObstacleType type;

  /// World-space x coordinate (left edge).
  final double x;

  /// World-space y coordinate (top edge).
  final double y;

  final double width;
  final double height;

  /// When true, obstacle is visually “in front” (purely for painter ordering).
  final bool foreground;

  /// Optional rotation angle (for pendulums).
  final double rotation;

  /// Optional animation phase (fireball bobbing, drones, etc).
  final double phase;

  /// Unique id given to spawned obstacles (0 for demo/hand-built props). Used
  /// by GOLD RUSH to damage each obstacle only once per window.
  final int id;

  /// Current health. 0 when the obstacle has no health model (demo props).
  final double hp;

  /// Starting health (0 when the obstacle has no health model).
  final double maxHp;

  /// Seconds remaining of the white hit-flash tint (0 when not hit).
  final double hitFlashSec;

  /// Crack lines drawn on the obstacle (grows with each surviving hit).
  final int cracks;

  /// Knockback speed (px/s) pushing the obstacle away after a hit.
  final double knockVx;

  /// Extra spin angle (radians) while the obstacle flies to the far right
  /// edge after a hit. Resets to 0 when it lands so it scrolls back upright.
  final double knockSpin;

  /// Distance (px) flown during knockback. Air obstacles use this to bounce
  /// up and down along the flight path instead of spinning.
  final double knockDist;

  /// Seconds remaining to show the health bar (counts down after a hit).
  final double barSec;

  const Obstacle({
    required this.type,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.foreground = false,
    this.rotation = 0,
    this.phase = 0,
    this.id = 0,
    this.hp = 0,
    this.maxHp = 0,
    this.hitFlashSec = 0,
    this.cracks = 0,
    this.knockVx = 0,
    this.knockSpin = 0,
    this.knockDist = 0,
    this.barSec = 0,
  });

  RectF collisionRect() {
    // Slight shrink to feel better for stickman collisions.
    final inset = width * 0.08;
    return RectF(
      left: x + inset,
      right: x + width - inset,
      top: y + height * 0.05,
      bottom: y + height * 0.95,
    );
  }

  Obstacle copyWith({
    double? x,
    double? y,
    double? rotation,
    double? phase,
    double? hp,
    double? maxHp,
    double? hitFlashSec,
    int? cracks,
    double? knockVx,
    double? knockSpin,
    double? knockDist,
    double? barSec,
  }) {
    return Obstacle(
      type: type,
      x: x ?? this.x,
      y: y ?? this.y,
      width: width,
      height: height,
      foreground: foreground,
      rotation: rotation ?? this.rotation,
      phase: phase ?? this.phase,
      id: id,
      hp: hp ?? this.hp,
      maxHp: maxHp ?? this.maxHp,
      hitFlashSec: hitFlashSec ?? this.hitFlashSec,
      cracks: cracks ?? this.cracks,
      knockVx: knockVx ?? this.knockVx,
      knockSpin: knockSpin ?? this.knockSpin,
      knockDist: knockDist ?? this.knockDist,
      barSec: barSec ?? this.barSec,
    );
  }
}

/// One hit reaction on an obstacle: a dust and spark burst at the contact
/// point plus a floating damage number. Drawn for both surviving hits and
/// killing blows.
@immutable
class ObstacleHitFx {
  final double x;
  final double y;
  final double remainingSec;
  final double totalSec;

  /// Damage dealt (shown as a floating number, e.g. "-150").
  final int damage;

  /// True when this hit emptied the obstacle's health.
  final bool killed;

  /// True when the hit came from a legendary skill (bigger burst, slow-mo).
  final bool legendary;

  /// Obstacle type, used to tint the dust with the obstacle's material.
  final ObstacleType? obstacleType;

  const ObstacleHitFx({
    required this.x,
    required this.y,
    required this.remainingSec,
    this.totalSec = 0.55,
    required this.damage,
    this.killed = false,
    this.legendary = false,
    this.obstacleType,
  });

  ObstacleHitFx copyWith({double? remainingSec}) {
    return ObstacleHitFx(
      x: x,
      y: y,
      remainingSec: remainingSec ?? this.remainingSec,
      totalSec: totalSec,
      damage: damage,
      killed: killed,
      legendary: legendary,
      obstacleType: obstacleType,
    );
  }
}

/// One cinematic burst shown where an obstacle breaks: a bright flash, an
/// expanding material-colored ring and flying streaks.
@immutable
class ObstacleDeathFx {
  final double x;
  final double y;
  final double remainingSec;
  final double totalSec;
  final double radius;
  final ObstacleType obstacleType;

  const ObstacleDeathFx({
    required this.x,
    required this.y,
    required this.remainingSec,
    this.totalSec = 0.45,
    required this.radius,
    required this.obstacleType,
  });

  ObstacleDeathFx copyWith({double? remainingSec}) {
    return ObstacleDeathFx(
      x: x,
      y: y,
      remainingSec: remainingSec ?? this.remainingSec,
      totalSec: totalSec,
      radius: radius,
      obstacleType: obstacleType,
    );
  }
}

@immutable
class Coin {
  final double x;
  final double y;
  final double radius;
  final double phase;

  const Coin({
    required this.x,
    required this.y,
    required this.radius,
    required this.phase,
  });

  RectF collisionRect() {
    final r = radius;
    return RectF(
      left: x - r,
      right: x + r,
      top: y - r,
      bottom: y + r,
    );
  }

  Coin copyWith({double? x, double? y, double? phase}) {
    return Coin(
      x: x ?? this.x,
      y: y ?? this.y,
      radius: radius,
      phase: phase ?? this.phase,
    );
  }
}

@immutable
class PowerUp {
  final PowerUpType type;
  final double x;
  final double y;
  final double size;
  final double phase;

  const PowerUp({
    required this.type,
    required this.x,
    required this.y,
    required this.size,
    required this.phase,
  });

  RectF collisionRect() {
    final s = size;
    return RectF(
      left: x - s * 0.5,
      right: x + s * 0.5,
      top: y - s * 0.5,
      bottom: y + s * 0.5,
    );
  }

  PowerUp copyWith({double? x, double? y, double? phase}) {
    return PowerUp(
      type: type,
      x: x ?? this.x,
      y: y ?? this.y,
      size: size,
      phase: phase ?? this.phase,
    );
  }
}

@immutable
class SmashDebris {
  final double x;
  final double y;
  final double vx;
  final double vy;
  final double remainingSec;
  final double size;
  final ObstacleType obstacleType;

  const SmashDebris({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.remainingSec,
    required this.size,
    required this.obstacleType,
  });

  SmashDebris copyWith({
    double? x,
    double? y,
    double? vy,
    double? remainingSec,
  }) {
    return SmashDebris(
      x: x ?? this.x,
      y: y ?? this.y,
      vx: vx,
      vy: vy ?? this.vy,
      remainingSec: remainingSec ?? this.remainingSec,
      size: size,
      obstacleType: obstacleType,
    );
  }
}

@immutable
class SmashScorePopup {
  final double x;
  final double y;
  final double remainingSec;
  final int score;

  const SmashScorePopup({
    required this.x,
    required this.y,
    required this.remainingSec,
    required this.score,
  });

  SmashScorePopup copyWith({
    double? y,
    double? remainingSec,
  }) {
    return SmashScorePopup(
      x: x,
      y: y ?? this.y,
      remainingSec: remainingSec ?? this.remainingSec,
      score: score,
    );
  }
}

@immutable
class SweepFireball {
  /// A fireball raining from the sky during ROAD SWEEP. Falls straight down
  /// at [x]; explodes on impact with the road.
  final double x;
  final double y;
  final double vy;

  const SweepFireball({
    required this.x,
    required this.y,
    required this.vy,
  });

  SweepFireball copyWith({double? y, double? vy}) {
    return SweepFireball(
      x: x,
      y: y ?? this.y,
      vy: vy ?? this.vy,
    );
  }
}

/// Color treatment for an impact shockwave ring + flash.
enum ShockwaveHue { gold, cyan }

@immutable
class SweepShockwave {
  /// World-space position where an explosion/impact happened. The painter
  /// expands a ring + flash from here as it fades.
  final double x;
  final double y;
  final double remainingSec;

  /// Color treatment: gold for fire-based impacts, cyan for temporal ones.
  final ShockwaveHue hue;

  const SweepShockwave({
    required this.x,
    required this.y,
    required this.remainingSec,
    this.hue = ShockwaveHue.gold,
  });

  SweepShockwave copyWith({double? remainingSec}) {
    return SweepShockwave(
      x: x,
      y: y,
      remainingSec: remainingSec ?? this.remainingSec,
      hue: hue,
    );
  }
}

@immutable
class TempestZap {
  /// A lightning strike from the sky to (x, y) during TEMPEST. [seed] drives
  /// the bolt's jagged shape so it stays stable while flickering.
  final double x;
  final double y;
  final double remainingSec;
  final int seed;

  const TempestZap({
    required this.x,
    required this.y,
    required this.remainingSec,
    required this.seed,
  });

  TempestZap copyWith({double? remainingSec}) {
    return TempestZap(
      x: x,
      y: y,
      remainingSec: remainingSec ?? this.remainingSec,
      seed: seed,
    );
  }
}

@immutable
class Stickman {
  final double x; // fixed horizontal position (center)
  final double y; // world-space y coordinate of stickman's bottom
  final double vy;

  const Stickman({
    required this.x,
    required this.y,
    required this.vy,
  });

  RectF collisionRect({
    required double width,
    required double height,
  }) {
    return RectF(
      left: x - width * 0.5,
      right: x + width * 0.5,
      top: y - height,
      bottom: y,
    );
  }

  Stickman copyWith({double? x, double? y, double? vy}) {
    return Stickman(
      x: x ?? this.x,
      y: y ?? this.y,
      vy: vy ?? this.vy,
    );
  }
}
