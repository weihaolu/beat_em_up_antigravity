import 'package:flame/sprite.dart';

import 'config.dart';

/// Loads every sprite once during [HarborBrawlGame.onLoad].
/// Figure heights normalize differently-cropped source canvases to one crisp
/// belt-scaled character size, with soles anchored on the bottom pixel row.
class GameSprites {
  GameSprites({
    required this.background,
    required this.stance,
    required this.ready,
    required this.windup,
    required this.punch,
    required this.guardFrames,
    required this.punchFrames,
    required this.uppercutFrames,
    required this.swingFrames,
    required this.counterFrames,
    required this.jumpKickFrames,
    required this.walkStart,
    required this.walkFrames,
    required this.runFrames,
    required this.special,
    required this.jumpFrames,
    required this.fallFrames,
    required this.getUpFrames,
    required this.energyLeftArm,
    required this.energyRightArm,
    required this.energyOrbLaunch,
    required this.energyOrbFlight,
    required this.energyOrbBurst,
    required this.pickups,
    required this.idleSouth,
    required this.idleEast,
    required this.idleWest,
    required this.idleNorth,
  });

  final Sprite background;
  final Sprite stance;
  final Sprite ready;
  final Sprite windup;
  final Sprite punch;

  /// 4-frame expressive Blocking / Guard set: guard raise, active high guard,
  /// block-impact brace recoil, and parry-ready flash poise.
  final List<Sprite> guardFrames;

  /// Smooth 8-frame Right Punch (Hit 1) straight-cross cycle.
  final List<Sprite> punchFrames;

  /// 6-frame Chin-Height Left Uppercut (Hit 2: punch_05 -> chin peak, 340x270).
  final List<Sprite> uppercutFrames;

  /// 8-frame Shoulder-Height Right Swing Finisher (Hit 3, starts from uppercut_05).
  final List<Sprite> swingFrames;

  /// 6-frame Parry Deflect -> Explosive Counter Strike sequence.
  final List<Sprite> counterFrames;

  /// 4-frame Airborne Flying Jump Kick sequence.
  final List<Sprite> jumpKickFrames;

  /// Full 8-frame guard-drop + first-step intro into the walk loop (facing right).
  final List<Sprite> walkStart;

  /// Smooth 12-frame symmetric original brawler walk loop (facing right).
  final List<Sprite> walkFrames;

  /// High-energy 12-frame alternating sprint cycle (facing right).
  final List<Sprite> runFrames;

  final List<Sprite> special;

  /// Smooth 12-pose jump arc: guard, pre-crouch, deep takeoff crouch, launch,
  /// rising leap, rising tuck, apex tuck, apex uncoil, descent brace,
  /// touchdown absorb, deep landing crouch, landing rise.
  final List<Sprite> jumpFrames;

  /// Crisp knockdown sequence: hit recoil, recoil stagger, airborne, tumble,
  /// landing, lying rest.
  final List<Sprite> fallFrames;

  /// Crisp get-up sequence: lying, seated, hand-plant, kneeling, rising,
  /// standing guard.
  final List<Sprite> getUpFrames;

  /// Facing-right 5-frame shooting cycle for the far/left arm:
  /// gather, charge, blast, recoil, recovery.
  final List<Sprite> energyLeftArm;

  /// Facing-right 5-frame shooting cycle for the near/right arm:
  /// gather, charge, blast, recoil, recovery.
  final List<Sprite> energyRightArm;

  /// Energy orb phases: 4 launch/acceleration, 2 cruise, 4 dissolve frames.
  final List<Sprite> energyOrbLaunch;
  final List<Sprite> energyOrbFlight;
  final List<Sprite> energyOrbBurst;
  final Map<PickupKind, Sprite> pickups;
  final Sprite idleSouth;
  final Sprite idleEast;
  final Sprite idleWest;
  final Sprite idleNorth;

  static const double stanceFigureHeight = 254;
  static const double readyFigureHeight = 254;
  static const double windupFigureHeight = 254;
  static const double punchFigureHeight = 254;
  static const double walkFigureHeight = 254;
  static const double runFigureHeight = 254;
  static const double specialFigureHeight = 243;

  // Jump, fall, and get-up frames are normalized onto uniform crisp 125-color
  // pixel-art canvases matching walk/run (upright standing height = 254 px).
  static const double jumpFigureHeight = 254;
  static const double fallFigureHeight = 254;
  static const double getUpFigureHeight = 254;

  static const double jumpWidth = 260;
  static const double jumpHeight = 280;
  static const double fallWidth = 300;
  static const double fallHeight = 280;
  static const double getUpWidth = 300;
  static const double getUpHeight = 280;

  /// Visible figure height ratios (visibleHeight / figureHeight) used to widen
  /// the ground shadow naturally as a knocked-down fighter lies flat.
  static const List<double> fallPoseHeightRatios = [
    1.00,
    1.00,
    0.87,
    0.55,
    0.41,
    0.30,
  ];
  static const List<double> getUpPoseHeightRatios = [
    0.29,
    0.44,
    0.55,
    0.67,
    0.93,
    1.00,
  ];

  static const double energyCastFigureHeight = 359;
  static const double energyCastWidth = 460;
  static const double energyCastHeight = 384;

  static const double actionWidth = 340;
  static const double actionHeight = 270;
  static const double uppercutHeight = actionHeight;
  static const double walkWidth = 256;
  static const double walkHeight = 260;
  static const double runWidth = 300;
  static const double runHeight = 260;
  static const double animWidth = 256;
  static const double animHeight = 260;

  static Future<GameSprites> load() async {
    Future<Sprite> s(String path) => Sprite.load(path);
    String two(int i) => i.toString().padLeft(2, '0');
    final results = await Future.wait<Sprite>([
      s('street_bg.jpg'),
      s('hero/stance.png'),
      for (var i = 0; i < 4; i++) s('hero/guard_${two(i)}.png'),
      for (var i = 0; i < 8; i++) s('hero/punch_${two(i)}.png'),
      for (var i = 0; i < 6; i++) s('hero/uppercut_${two(i)}.png'),
      for (var i = 0; i < 8; i++) s('hero/swing_${two(i)}.png'),
      for (var i = 0; i < 6; i++) s('hero/counter_${two(i)}.png'),
      for (var i = 0; i < 4; i++) s('hero/jump_kick_${two(i)}.png'),
      for (var i = 0; i < 8; i++) s('hero/walk_start_${two(i)}.png'),
      for (var i = 0; i < 12; i++) s('hero/walk_${two(i)}.png'),
      for (var i = 0; i < 12; i++) s('hero/run_${two(i)}.png'),
      for (var i = 0; i < 16; i++) s('hero/warmup_${two(i)}.png'),
      for (var i = 0; i < 12; i++) s('hero/jump_${two(i)}.png'),
      for (var i = 0; i < 6; i++) s('hero/fall_${two(i)}.png'),
      for (var i = 0; i < 6; i++) s('hero/getup_${two(i)}.png'),
      for (var i = 0; i < 5; i++) s('hero/shoot_l_${two(i)}.png'),
      for (var i = 0; i < 5; i++) s('hero/shoot_r_${two(i)}.png'),
      for (var i = 0; i < 4; i++) s('fx/orb_launch_${two(i)}.png'),
      for (var i = 0; i < 2; i++) s('fx/orb_fly_${two(i)}.png'),
      for (var i = 0; i < 4; i++) s('fx/orb_hit_${two(i)}.png'),
      s('pickups/hotdog.png'),
      s('pickups/tape.png'),
      s('pickups/energy.png'),
      s('hero/idle_south.png'),
      s('hero/idle_east.png'),
      s('hero/idle_west.png'),
      s('hero/idle_north.png'),
    ]);

    var k = 0;
    List<Sprite> take(int n) {
      final list = results.sublist(k, k + n);
      k += n;
      return list;
    }

    final background = results[k++];
    final stance = results[k++];
    final guardFrames = take(4);
    final ready = guardFrames[1];
    final punchFrames = take(8);
    final uppercutFrames = take(6);
    final swingFrames = take(8);
    final counterFrames = take(6);
    final jumpKickFrames = take(4);
    final windup = punchFrames[2];
    final punch = punchFrames[4];
    final walkStart = take(8);
    final walkFrames = take(12);
    final runFrames = take(12);
    final special = take(16);
    final jumpFrames = take(12);
    final fallFrames = take(6);
    final getUpFrames = take(6);
    final energyLeftArm = take(5);
    final energyRightArm = take(5);
    final energyOrbLaunch = take(4);
    final energyOrbFlight = take(2);
    final energyOrbBurst = take(4);
    final hotdog = results[k++];
    final tape = results[k++];
    final energy = results[k++];
    final idleSouth = results[k++];
    final idleEast = results[k++];
    final idleWest = results[k++];
    final idleNorth = results[k++];

    return GameSprites(
      background: background,
      stance: stance,
      ready: ready,
      windup: windup,
      punch: punch,
      guardFrames: guardFrames,
      punchFrames: punchFrames,
      uppercutFrames: uppercutFrames,
      swingFrames: swingFrames,
      counterFrames: counterFrames,
      jumpKickFrames: jumpKickFrames,
      walkStart: walkStart,
      walkFrames: walkFrames,
      runFrames: runFrames,
      special: special,
      jumpFrames: jumpFrames,
      fallFrames: fallFrames,
      getUpFrames: getUpFrames,
      energyLeftArm: energyLeftArm,
      energyRightArm: energyRightArm,
      energyOrbLaunch: energyOrbLaunch,
      energyOrbFlight: energyOrbFlight,
      energyOrbBurst: energyOrbBurst,
      pickups: {
        PickupKind.hotdog: hotdog,
        PickupKind.tape: tape,
        PickupKind.energy: energy,
      },
      idleSouth: idleSouth,
      idleEast: idleEast,
      idleWest: idleWest,
      idleNorth: idleNorth,
    );
  }
}
