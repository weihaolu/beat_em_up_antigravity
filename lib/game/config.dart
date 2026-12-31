import 'dart:ui' show Color;

/// Logical 16:9 arcade viewport and extended 3-district harbor street geometry.
const double kViewWidth = 1280;
const double kViewHeight = 720;
const int kStreetSegments = 3;
const double kWorldWidth = kViewWidth * kStreetSegments; // 3840 px
const double kStageHeight = 720;
const double kLaneTop = 576;
const double kLaneBottom = 690;
const double kBaseFighterHeight = 190;
const double kCameraMinX = kViewWidth / 2;
const double kCameraMaxX = kWorldWidth - kViewWidth / 2;

const double kPlayerStartX = 250;
const double kPlayerStartY = 648;
const double kPlayerMaxHp = 120;

/// 2.5D belt perspective: characters closer to the foreground render larger.
double depthScaleAt(double y) {
  final t = ((y - kLaneTop) / (kLaneBottom - kLaneTop))
      .clamp(0.0, 1.0)
      .toDouble();
  return 0.91 + 0.15 * t;
}

String districtNameAt(double x) {
  if (x < 1420) return 'HARBOR GATE';
  if (x < 2680) return 'NEON ARCADE ROW';
  return "KINGPIN'S PIER";
}

enum EnemyKind { punk, striker, bruiser, kingpin }

enum PickupKind { hotdog, tape, energy }

enum FighterState {
  idle,
  walk,
  run,
  dash,
  guard,
  counter,
  jump,
  attack,
  special,
  energy,
  windup,
  bossLeap,
  hurt,
  stunned,
  down,
}

enum EnemyMove {
  melee,
  counterStrike,
  unblockableSmash,
  jumpKick,
  plasmaShot,
  kingpinRush,
  meteorSlam,
  twinOrbs,
}

/// How an incoming enemy attack interacts with ROCK's defensive tools.
enum AttackDefenseType {
  /// Standard attack: hold Guard absorbs 75%, Parry counters, Dash/Jump dodges.
  normal,

  /// Gold-telegraphed Counter-Only attack: crushes passive hold-Guard; must be
  /// countered with timed Guard/Parry for huge counter damage + long stun!
  counterOnly,

  /// Crimson-telegraphed Dodge-Only attack: pierces BOTH Guard and Parry; must
  /// be dodged with Step-Dash, Jump, or Z-lane sidestep!
  dodgeOnly,
}

AttackDefenseType defenseTypeForMove(EnemyMove move) {
  return switch (move) {
    EnemyMove.counterStrike || EnemyMove.jumpKick => AttackDefenseType.counterOnly,
    EnemyMove.unblockableSmash ||
    EnemyMove.kingpinRush ||
    EnemyMove.meteorSlam => AttackDefenseType.dodgeOnly,
    EnemyMove.melee ||
    EnemyMove.plasmaShot ||
    EnemyMove.twinOrbs => AttackDefenseType.normal,
  };
}

class EnemyDef {
  const EnemyDef({
    required this.kind,
    required this.name,
    required this.hp,
    required this.speed,
    required this.damage,
    required this.reach,
    required this.windup,
    required this.recovery,
    required this.cooldownMin,
    required this.cooldownMax,
    required this.size,
    required this.weight,
    required this.score,
    required this.heavy,
    required this.tint,
    required this.tintMatrix,
    required this.barColor,
    this.canShoot = false,
    this.canJumpKick = false,
    this.intro,
  });

  final EnemyKind kind;
  final String name;
  final double hp;
  final double speed;
  final int damage;
  final double reach;
  final double windup;
  final double recovery;
  final double cooldownMin;
  final double cooldownMax;
  final double size;
  final double weight;
  final int score;
  final bool heavy;
  final Color tint;
  final List<double> tintMatrix;
  final Color barColor;
  final bool canShoot;
  final bool canJumpKick;
  final String? intro;

  bool get isBoss => kind == EnemyKind.kingpin;
}

class EnemyDefs {
  static const punk = EnemyDef(
    kind: EnemyKind.punk,
    name: 'HARBOR PUNK',
    hp: 46,
    speed: 128,
    damage: 9,
    reach: 100,
    windup: 0.36,
    recovery: 0.32,
    cooldownMin: 0.90,
    cooldownMax: 1.70,
    size: 0.98,
    weight: 1.0,
    score: 300,
    heavy: false,
    tint: Color(0xFFFF7A45),
    tintMatrix: [
      0.95, 0.0, 0.55, 0, 8,
      0.0, 0.78, 0.05, 0, 0,
      0.05, 0.0, 0.22, 0, 0,
      0, 0, 0, 1, 0,
    ],
    barColor: Color(0xFFFF6B3D),
  );

  static const striker = EnemyDef(
    kind: EnemyKind.striker,
    name: 'NEON STRIKER',
    hp: 62,
    speed: 146,
    damage: 11,
    reach: 106,
    windup: 0.34,
    recovery: 0.30,
    cooldownMin: 1.05,
    cooldownMax: 1.85,
    size: 1.01,
    weight: 1.1,
    score: 480,
    heavy: false,
    canShoot: true,
    canJumpKick: true,
    tint: Color(0xFF39F3FF),
    // Shifts jacket/trousers into electric cyan-teal while preserving skin/shading.
    tintMatrix: [
      0.52, 0.08, 0.0, 0, 0,
      0.16, 0.94, 0.38, 0, 8,
      0.12, 0.28, 1.05, 0, 16,
      0, 0, 0, 1, 0,
    ],
    barColor: Color(0xFF38EEFF),
  );

  static const bruiser = EnemyDef(
    kind: EnemyKind.bruiser,
    name: 'DOCK BRUISER',
    hp: 104,
    speed: 96,
    damage: 16,
    reach: 114,
    windup: 0.46,
    recovery: 0.42,
    cooldownMin: 1.35,
    cooldownMax: 2.35,
    size: 1.12,
    weight: 1.75,
    score: 680,
    heavy: true,
    tint: Color(0xFF8CFF3E),
    tintMatrix: [
      0.55, 0.12, 0.0, 0, 14,
      0.22, 0.95, 0.18, 0, 10,
      0.0, 0.08, 0.22, 0, 0,
      0, 0, 0, 1, 0,
    ],
    barColor: Color(0xFF9BFF3D),
  );

  static const kingpin = EnemyDef(
    kind: EnemyKind.kingpin,
    name: 'BIG MALIK',
    hp: 340,
    speed: 104,
    damage: 22,
    reach: 128,
    windup: 0.40,
    recovery: 0.44,
    cooldownMin: 0.85,
    cooldownMax: 1.48,
    size: 1.32,
    weight: 3.0,
    score: 3000,
    heavy: true,
    canShoot: true,
    tint: Color(0xFFD85BFF),
    tintMatrix: [
      0.72, 0.0, 0.32, 0, 8,
      0.0, 0.40, 0.08, 0, 0,
      0.34, 0.0, 0.70, 0, 12,
      0, 0, 0, 1, 0,
    ],
    barColor: Color(0xFFD85BFF),
    intro: 'SYNDICATE KINGPIN',
  );

  static EnemyDef of(EnemyKind kind) {
    return switch (kind) {
      EnemyKind.punk => punk,
      EnemyKind.striker => striker,
      EnemyKind.bruiser => bruiser,
      EnemyKind.kingpin => kingpin,
    };
  }
}

class SpawnDef {
  const SpawnDef(this.kind, this.x, this.y, {this.drop});

  final EnemyKind kind;
  final double x;
  final double y;
  final PickupKind? drop;
}

class WaveDef {
  const WaveDef({
    required this.index,
    required this.triggerX,
    required this.arenaX,
    required this.banner,
    required this.subtitle,
    required this.spawns,
    this.isBoss = false,
  });

  final int index;
  final double triggerX;
  final double arenaX;
  final String banner;
  final String subtitle;
  final List<SpawnDef> spawns;
  final bool isBoss;
}

/// Five handcrafted encounters across three harbor districts (19 base enemies + boss backup).
const List<WaveDef> kWaves = [
  WaveDef(
    index: 0,
    triggerX: 0,
    arenaX: 640,
    banner: 'WAVE 1',
    subtitle: 'HARBOR GATE',
    spawns: [
      SpawnDef(EnemyKind.punk, 860, 616),
      SpawnDef(EnemyKind.punk, 1050, 670, drop: PickupKind.tape),
      SpawnDef(EnemyKind.punk, 1150, 594, drop: PickupKind.hotdog),
    ],
  ),
  WaveDef(
    index: 1,
    triggerX: 1120,
    arenaX: 1240,
    banner: 'WAVE 2',
    subtitle: 'NEON STRIKERS',
    spawns: [
      SpawnDef(EnemyKind.punk, 1460, 666),
      SpawnDef(EnemyKind.striker, 1620, 606, drop: PickupKind.energy),
      SpawnDef(EnemyKind.punk, 1520, 590),
      SpawnDef(EnemyKind.striker, 1730, 662, drop: PickupKind.tape),
    ],
  ),
  WaveDef(
    index: 2,
    triggerX: 1760,
    arenaX: 1920,
    banner: 'WAVE 3',
    subtitle: 'NEON ARCADE ROW',
    spawns: [
      SpawnDef(EnemyKind.bruiser, 1620, 656, drop: PickupKind.hotdog),
      SpawnDef(EnemyKind.punk, 2140, 600),
      SpawnDef(EnemyKind.bruiser, 2280, 668, drop: PickupKind.tape),
      SpawnDef(EnemyKind.punk, 2340, 592),
    ],
  ),
  WaveDef(
    index: 3,
    triggerX: 2440,
    arenaX: 2560,
    banner: 'WAVE 4',
    subtitle: 'SYNDICATE GAUNTLET',
    spawns: [
      SpawnDef(EnemyKind.striker, 2240, 610),
      SpawnDef(EnemyKind.bruiser, 2820, 668, drop: PickupKind.hotdog),
      SpawnDef(EnemyKind.striker, 2940, 596, drop: PickupKind.energy),
      SpawnDef(EnemyKind.punk, 2760, 618),
      SpawnDef(EnemyKind.bruiser, 3010, 646, drop: PickupKind.tape),
    ],
  ),
  WaveDef(
    index: 4,
    triggerX: 3080,
    arenaX: 3200,
    banner: 'FINAL SHOWDOWN',
    subtitle: 'BIG MALIK',
    isBoss: true,
    spawns: [
      SpawnDef(EnemyKind.kingpin, 3540, 638, drop: PickupKind.hotdog),
      SpawnDef(EnemyKind.striker, 3360, 594, drop: PickupKind.energy),
      SpawnDef(EnemyKind.punk, 3420, 676, drop: PickupKind.hotdog),
    ],
  ),
];
