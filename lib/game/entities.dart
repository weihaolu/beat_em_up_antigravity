import 'combat_rules.dart';
import 'config.dart';

/// A fighter on the 2.5D harbor belt: [x]/[y] are ground contact coordinates
/// and [z] is altitude above the asphalt.
class Fighter {
  Fighter.player({required this.x, required this.y})
    : isPlayer = true,
      def = null,
      spawnDrop = null,
      maxHp = kPlayerMaxHp,
      hp = kPlayerMaxHp,
      trailingHp = kPlayerMaxHp,
      facing = 1 {
    laneOffset = 0;
    side = 1;
  }

  Fighter.enemy({
    required EnemyDef this.def,
    required this.x,
    required this.y,
    required this.side,
    required this.laneOffset,
    double hpScale = 1.0,
    this.spawnDrop,
  }) : isPlayer = false,
       maxHp = (def.hp * hpScale).roundToDouble(),
       hp = (def.hp * hpScale).roundToDouble(),
       trailingHp = (def.hp * hpScale).roundToDouble(),
       facing = side > 0 ? -1 : 1;

  final bool isPlayer;
  final EnemyDef? def;
  final double maxHp;
  double hp;
  double trailingHp;
  final PickupKind? spawnDrop;

  double x;
  double y;
  double z = 0;
  double vz = 0;
  double vx = 0;
  double vy = 0;
  int facing;

  FighterState state = FighterState.idle;
  double stateTime = 0;
  double animTime = 0;
  double walkTime = 0;
  double runTime = 0;
  int runDir = 1;
  double runDustTimer = 0;
  double runGraceTimer = 0;
  bool runningJump = false;

  double hitFlash = 0;
  double invuln = 0;
  double parryWindowTimer = 0;
  double guardHitTimer = 0;
  double dashCooldown = 0;
  double afterimageTimer = 0;

  double hurtTimer = 0;
  double stunTimer = 0;
  double downTimer = 0;
  bool downLethal = false;
  bool dead = false;

  /// True while a knocked-down enemy is flying horizontally fast enough to
  /// bowl into other enemies standing behind them.
  bool bowlingActive = false;
  final Set<Fighter> bowledTargets = <Fighter>{};

  // Player combat state.
  int attackStep = 0;
  AttackSpec? activeAttackSpec;
  bool comboQueued = false;
  bool attackHitDone = false;
  bool counterHitDone = false;
  Fighter? counterTarget;
  AttackDefenseType counterSourceType = AttackDefenseType.normal;
  bool airAttackUsed = false;
  bool airAttackHitDone = false;
  double airAttackTimer = -1;
  bool landing = false;
  double landTimer = 0;
  int specialTicksDone = 0;
  int energyFirstDir = 1;
  int energyNextArm = 0; // 0 = left (far) arm cycle, 1 = right (near) arm cycle
  int energyActiveArm = 0;
  int energyPendingShots = 0;
  double energyCycleTime = 0;
  double energyHoldTime = 0;
  bool energyFiring = false;
  bool energyCycleFired = false;

  // Enemy AI state.
  late int side;
  late double laneOffset;
  EnemyMove currentMove = EnemyMove.melee;
  int attacksStarted = 0;
  bool perfectDodgeAwarded = false;
  double aiCooldown = 0;
  double strafePhase = 0;
  bool struck = false;
  bool enraged = false;
  bool reinforcementCalled = false;
  bool countedDefeat = false;
  double targetX = 0;
  double targetY = 0;

  EnemyDef get ed => def!;
  double get size => isPlayer ? 1.0 : ed.size;
  double get bodyRadius => isPlayer ? 31.0 : 31.0 * ed.size;
  bool get isBoss => !isPlayer && ed.isBoss;
  AttackDefenseType get currentMoveDefense => defenseTypeForMove(currentMove);

  bool get isArmored =>
      !isPlayer &&
      ed.weight >= 1.5 &&
      state != FighterState.stunned &&
      (state == FighterState.windup ||
          state == FighterState.attack ||
          state == FighterState.bossLeap);

  void setState(FighterState next) {
    state = next;
    stateTime = 0;
  }

  void tickTrailingHp(double dt) {
    if (trailingHp > hp) {
      trailingHp = (trailingHp - dt * maxHp * 0.55).clamp(hp, maxHp);
    } else {
      trailingHp = hp;
    }
  }
}

/// Collectible item dropped on the street.
class PickupItem {
  PickupItem({
    required this.kind,
    required this.x,
    required this.y,
    this.z = 44,
    this.vx = 0,
    this.vz = 125,
  });

  final PickupKind kind;
  double x;
  double y;
  double z;
  double vx;
  double vz;
  double age = 0;
}

/// Plasma projectile fired by ROCK (cyan), Neon Strikers / Big Malik (magenta),
/// or reflected back at enemies by ROCK's punch or parry (gold-cyan!).
class PlasmaBolt {
  PlasmaBolt({
    required this.x,
    required this.y,
    required this.z,
    required this.facing,
    required this.vx,
    required this.fromPlayer,
    required this.damage,
    this.reflected = false,
    double? cruiseSpeed,
  }) : cruiseSpeed = cruiseSpeed ?? vx.abs();

  double x;
  final double y;
  final double z;
  int facing;
  double vx;
  bool fromPlayer;
  int damage;
  bool reflected;
  double age = 0;

  /// Speed the bolt accelerates to; player orbs launch slower than this.
  double cruiseSpeed;

  /// Set once the bolt connects: it stops moving and colliding, and plays
  /// its dissolve frames for [hitAge] before being removed.
  bool consumed = false;
  double hitAge = 0;
}

/// Expanding ground shockwave ring created by Big Malik's Phase-2 Meteor Slam.
/// Can be jumped over (z >= 28) or dodged/parried.
class ShockwaveHazard {
  ShockwaveHazard({
    required this.x,
    required this.y,
    required this.maxRadius,
    required this.damage,
    this.duration = 0.52,
  });

  final double x;
  final double y;
  final double maxRadius;
  final int damage;
  final double duration;
  double age = 0;
  bool hitPlayer = false;

  bool get isDone => age >= duration;
  double get currentRadius => (age / duration).clamp(0.0, 1.0) * maxRadius;
}
