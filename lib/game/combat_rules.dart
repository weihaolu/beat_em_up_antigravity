import 'dart:math' as math;

import 'config.dart';
import 'hud_state.dart';

/// Tracks consecutive hits AND rewards move variety with an escalating
/// D -> C -> B -> A -> S -> SSS arcade Style Grade.
class ComboStyleTracker {
  ComboStyleTracker({this.window = 2.45});

  final double window;
  int count = 0;
  int maxCount = 0;
  double remaining = 0;
  double stylePoints = 0;
  String _lastTag = '';
  int _repeatCount = 0;

  int registerHit({String moveTag = 'jab', double baseStyle = 1.0}) {
    count += 1;
    remaining = window;
    if (count > maxCount) maxCount = count;

    if (moveTag == _lastTag) {
      _repeatCount += 1;
    } else {
      _lastTag = moveTag;
      _repeatCount = 0;
    }
    // Fresh move types climb style rapidly; spamming one move diminishes style gain.
    final varietyFactor = _repeatCount == 0
        ? 1.35
        : (1.0 / (1.0 + _repeatCount * 0.42));
    stylePoints = math.min(100, stylePoints + baseStyle * 6.2 * varietyFactor);
    return count;
  }

  void addBonusStyle(double amount) {
    if (count == 0) {
      count = 1;
      if (maxCount < 1) maxCount = 1;
    }
    remaining = window;
    stylePoints = math.min(100, stylePoints + amount);
  }

  void tick(double dt) {
    if (count == 0) return;
    remaining -= dt;
    if (remaining <= 0) {
      reset();
    }
  }

  void reset() {
    count = 0;
    remaining = 0;
    stylePoints = 0;
    _lastTag = '';
    _repeatCount = 0;
  }

  double get fraction => count == 0 ? 0 : (remaining / window).clamp(0.0, 1.0);

  StyleGrade get grade {
    if (count < 2) return StyleGrade.none;
    if (stylePoints >= 82 && count >= 14) return StyleGrade.sss;
    if (stylePoints >= 60 && count >= 10) return StyleGrade.s;
    if (stylePoints >= 40 && count >= 7) return StyleGrade.a;
    if (stylePoints >= 24 && count >= 5) return StyleGrade.b;
    if (stylePoints >= 12 && count >= 3) return StyleGrade.c;
    return StyleGrade.d;
  }
}

/// RAGE meter: 100% unleashes FLAME FLUTTER; 50% enables emergency BLITZ BREAK.
class RageMeter {
  static const double max = 100;
  static const double breakCost = 50;

  double value = 0;

  bool get isFull => value >= max;
  bool get canBreak => value >= breakCost;
  double get fraction => (value / max).clamp(0.0, 1.0);

  void gain(double amount) {
    value = math.min(max, value + amount);
  }

  bool consumeFull() {
    if (!isFull) return false;
    value = 0;
    return true;
  }

  bool consumeBreak() {
    if (!canBreak) return false;
    value = math.max(0, value - breakCost);
    return true;
  }

  void reset() {
    value = 0;
  }
}

/// Tactical plasma ammo clip (one orb per pip): recharges smoothly over time and refills
/// +1 charge immediately on melee combo finishers, parries, and reflections.
class PlasmaClip {
  PlasmaClip({
    this.maxCharges = kPlasmaMaxCharges,
    this.rechargeSeconds = kPlasmaRechargeSeconds,
  })
    : charges = maxCharges;

  final int maxCharges;
  final double rechargeSeconds;
  int charges;
  double timer = 0;

  bool get canFire => charges > 0;

  double get rechargeFraction => charges >= maxCharges
      ? 1.0
      : (timer / rechargeSeconds).clamp(0.0, 1.0);

  bool spend() {
    if (charges <= 0) return false;
    charges -= 1;
    return true;
  }

  void grant([int amount = 1]) {
    charges = math.min(maxCharges, charges + amount);
    if (charges >= maxCharges) timer = 0;
  }

  void tick(double dt) {
    if (charges >= maxCharges) {
      timer = 0;
      return;
    }
    timer += dt;
    while (timer >= rechargeSeconds && charges < maxCharges) {
      timer -= rechargeSeconds;
      charges += 1;
    }
    if (charges >= maxCharges) timer = 0;
  }

  void reset() {
    charges = maxCharges;
    timer = 0;
  }
}

class AttackSpec {
  const AttackSpec({
    required this.tag,
    required this.duration,
    required this.activeAt,
    this.chainAt,
    required this.reach,
    required this.damage,
    required this.lunge,
    required this.knockdown,
    required this.word,
    this.launchVx = 185,
    this.launchVz = 0,
    this.bowlsEnemies = false,
    this.shake = 4,
    this.rageGain = 5,
    this.hitstop = 0.028,
  });

  final String tag;
  final double duration;
  final double activeAt;
  final double? chainAt;
  final double reach;
  final int damage;
  final double lunge;
  final bool knockdown;
  final String word;
  final double launchVx;
  final double launchVz;
  final bool bowlsEnemies;
  final double shake;
  final double rageGain;
  final double hitstop;
}

/// Three-hit signature brawler combo with seamless pose-to-pose handoffs:
///   1. Right Punch (fast straight cross; chains directly from punch_05 into Uppercut)
///   2. Left Uppercut (deliberate, readable chin-height uppercut; chains from uppercut_05 into Swing)
///   3. Right Swing (heavy shoulder-height haymaker finisher that bowls foes into crowds)
/// Holding UP on the 3rd hit swaps to the SKYWARD launcher uppercut.
const List<AttackSpec> kAttackChain = [
  AttackSpec(
    tag: 'right_punch',
    duration: 0.27,
    activeAt: 0.05,
    chainAt: 0.185,
    reach: 118,
    damage: 11,
    lunge: 14,
    knockdown: false,
    word: 'POW!',
    launchVx: 175,
    rageGain: 5,
    hitstop: 0.026,
  ),
  AttackSpec(
    tag: 'left_uppercut',
    duration: 0.32,
    activeAt: 0.095,
    chainAt: 0.265,
    reach: 136,
    damage: 18,
    lunge: 28,
    knockdown: false,
    word: 'UPPER!',
    launchVx: 170,
    launchVz: 310,
    shake: 10.5,
    rageGain: 8,
    hitstop: 0.065,
  ),
  AttackSpec(
    tag: 'right_swing',
    duration: 0.45,
    activeAt: 0.13,
    reach: 146,
    damage: 25,
    lunge: 28,
    knockdown: true,
    bowlsEnemies: true,
    word: 'BOOM!',
    launchVx: 435,
    launchVz: 255,
    shake: 11,
    rageGain: 10,
    hitstop: 0.068,
  ),
];

const AttackSpec kUppercutFinisher = AttackSpec(
  tag: 'uppercut',
  duration: 0.41,
  activeAt: 0.115,
  reach: 134,
  damage: 23,
  lunge: 24,
  knockdown: true,
  bowlsEnemies: false,
  word: 'SKYWARD!',
  launchVx: 145,
  launchVz: 485,
  shake: 10.5,
  rageGain: 10,
  hitstop: 0.068,
);

const AttackSpec kDashBlitzAttack = AttackSpec(
  tag: 'blitz',
  duration: 0.34,
  activeAt: 0.075,
  reach: 134,
  damage: 18,
  lunge: 24,
  knockdown: true,
  bowlsEnemies: true,
  word: 'BLITZ!',
  launchVx: 390,
  launchVz: 235,
  shake: 9,
  rageGain: 8,
  hitstop: 0.052,
);

// Movement & evasive action tuning.
const double kPlayerSpeedX = 224;
const double kPlayerSpeedY = 156;
const double kPlayerRunSpeedX = 396;
const double kPlayerRunSpeedY = 176;
const double kRunGraceDuration = 0.14;
const double kWalkCycleFps = 16.5;
const double kRunCycleFps = 22.0;
const double kAirControlSpeed = 198;
const double kAirRunControlSpeed = 262;
const double kDashDuration = 0.22;
const double kDashSpeed = 610;
const double kDashInvuln = 0.18;
const double kDashCooldown = 0.34;
const double kGuardChipFactor = 0.25;
const double kGuardHitDuration = 0.20;
const double kParryStunDuration = 1.25;
const double kCounterOnlyStunDuration = 1.55;
const double kParryRageBonus = 18;
const double kCounterDuration = 0.36;
const double kCounterActiveAt = 0.10;
const int kCounterDamage = 20;
const int kCounterSpecialDamage = 32;
const double kPerfectDodgeRageBonus = 12;
const int kPerfectDodgeScore = 200;

// Jump & flying jump kick tuning.
const double kJumpVelocity = 700;
const double kGravity = 1760;
const double kJumpAirTime = 2 * kJumpVelocity / kGravity;
const double kJumpLandingTime = 0.14;
const double kAirAttackReach = 132;
const int kAirAttackDamage = 20;
const double kAirAttackActiveAt = 0.075;

// FLAME FLUTTER & BLITZ BREAK tuning.
const double kSpecialDuration = 0.88;
const double kSpecialFirstTick = 0.08;
const double kSpecialTickGap = 0.085;
const int kSpecialTicks = 9;
const int kSpecialTickDamage = 8;
const double kSpecialRadius = 144;
const double kSpecialDepth = 58;
const double kBlitzBreakRadius = 166;
const int kBlitzBreakDamage = 14;

// PLASMA VOLLEY: click-driven alternating-arm chain. Every press queues
// exactly one orb (1/10th of the plasma bar). While shots are queued ROCK
// rapidly alternates his left (far) and right (near) shooting arms; each
// 5-frame cycle plays five distinct poses (gather, charge, blast, recoil,
// recovery) at ~22.7 fps and launches the orb on the blast frame. After the
// last shot he holds the recovery stance for [kEnergyHoldDuration]; another
// press continues with the opposite arm, or moving cancels into walk/run.
const double kEnergyCastFrameTime = 0.044;
const double kEnergyCycleDuration = 5 * kEnergyCastFrameTime;
const double kEnergyFireTime = 2 * kEnergyCastFrameTime + 0.005;
const double kEnergyHoldDuration = 0.34;
const int kEnergyDamage = 16;
const int kPlasmaMaxCharges = 10;
const double kPlasmaRechargeSeconds = 0.62;

// Orb ballistics: leaves the palm at [kEnergyOrbLaunchSpeed] and accelerates
// to [kEnergyOrbSpeed] over [kEnergyOrbAccelTime] (the 4 launch frames), then
// cruises on the 2-frame flight loop and dissolves on impact.
const double kEnergyOrbLaunchSpeed = 580;
const double kEnergyOrbSpeed = 980;
const double kEnergyOrbAccelTime = 0.13;
const double kEnergyOrbFlightFps = 12;
const double kEnergyOrbDissolveTime = 0.24;
const double kEnemyOrbSpeed = 470;
const double kEnergyOrbLife = 1.15;
const double kEnergyHitRadius = 26;
const double kEnergyDepthTolerance = 38;

// Orb spawn point measured from the rendered palm on both shooting cycles
// (460x384 art scaled to the 190px fighter height).
const double kEnergySpawnLeftForward = 82;
const double kEnergySpawnRightForward = 86;
const double kEnergySpawnHeight = 152;

// Native size of the 192x128 launch / flight / dissolve sprite canvas.
const double kEnergyOrbWidth = 192;
const double kEnergyOrbHeight = 128;

// Pickups & knockdown recovery timeline.
const double kPickupLife = 15;
const double kFallDuration = 0.40;
const double kGetUpDuration = 0.34;
const double kEnemyDownTime = 0.88;
const double kEnemyDownTimeLethal = 0.98;
const double kPlayerDownTime = 0.88;
const double kPlayerDownTimeLethal = 1.42;

int pickupValue(PickupKind kind) {
  return switch (kind) {
    PickupKind.hotdog => 34,
    PickupKind.tape => 600,
    PickupKind.energy => 45,
  };
}

StageRank computeStageRank({
  required bool victory,
  required int totalScore,
  required int damageTaken,
  required int maxCombo,
  required int parries,
  required int lives,
}) {
  if (!victory) return StageRank.c;
  var pts = 0;
  if (totalScore >= 52000) {
    pts += 4;
  } else if (totalScore >= 40000) {
    pts += 3;
  } else if (totalScore >= 28000) {
    pts += 2;
  } else {
    pts += 1;
  }
  if (damageTaken == 0) {
    pts += 3;
  } else if (damageTaken <= 45) {
    pts += 2;
  } else if (damageTaken <= 95) {
    pts += 1;
  }
  if (maxCombo >= 24) {
    pts += 2;
  } else if (maxCombo >= 12) {
    pts += 1;
  }
  if (parries >= 2) pts += 1;
  if (lives >= 3) pts += 1;

  if (pts >= 9) return StageRank.sPlus;
  if (pts >= 7) return StageRank.s;
  if (pts >= 5) return StageRank.a;
  if (pts >= 3) return StageRank.b;
  return StageRank.c;
}
