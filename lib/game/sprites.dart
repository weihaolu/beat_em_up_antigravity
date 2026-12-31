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
    required this.walkStart,
    required this.walkLoop,
    required this.special,
    required this.jumpFrames,
    required this.fallFrames,
    required this.getUpFrames,
    required this.energyCast,
    required this.energyCastLeft,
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
  final List<Sprite> walkStart;
  final List<Sprite> walkLoop;
  final List<Sprite> special;

  /// Six-pose jump: guard (unused in flight), crouch, leap, air tuck,
  /// descent, touchdown crouch.
  final List<Sprite> jumpFrames;

  /// Six-pose knockdown: hit recoil, recoil stagger, airborne, tumble,
  /// landing, lying rest.
  final List<Sprite> fallFrames;

  /// Six-pose get-up: lying, seated, kneeling, rising, almost up, standing.
  final List<Sprite> getUpFrames;

  /// Facing-right shooting poses: frame 0 is the south idle reference, frames
  /// 1-5 are the top-row arm cycle and frames 6-10 are the bottom-row arm
  /// cycle. Each cycle is charge, charge hold, blast, recoil, recoil hold.
  final List<Sprite> energyCast;

  /// The mirrored facing-left versions of the same eleven frames.
  final List<Sprite> energyCastLeft;

  /// Energy orb phases: 4 launch/acceleration, 2 cruise, 4 dissolve frames.
  final List<Sprite> energyOrbLaunch;
  final List<Sprite> energyOrbFlight;
  final List<Sprite> energyOrbBurst;
  final Map<PickupKind, Sprite> pickups;
  final Sprite idleSouth;
  final Sprite idleEast;
  final Sprite idleWest;
  final Sprite idleNorth;

  static const double stanceFigureHeight = 359;
  static const double readyFigureHeight = 371;
  static const double windupFigureHeight = 366;
  static const double punchFigureHeight = 362;
  static const double walkFigureHeight = 254;
  static const double specialFigureHeight = 243;

  // Jump, fall and get-up frames keep each pose's tight canvas (their own
  // srcSize). These heights are the tallest frame in each set, so no pose
  // renders taller than the nominal fighter height.
  static const double jumpFigureHeight = 966;
  static const double fallFigureHeight = 647;
  static const double getUpFigureHeight = 662;

  static const double energyCastFigureHeight = 243;
  static const double energyCastWidth = 360;
  static const double energyCastHeight = 260;

  static const double actionWidth = 360;
  static const double actionHeight = 408;
  static const double walkWidth = 256;
  static const double walkHeight = 260;
  static const double animWidth = 256;
  static const double animHeight = 260;

  static Future<GameSprites> load() async {
    Future<Sprite> s(String path) => Sprite.load(path);
    String two(int i) => i.toString().padLeft(2, '0');
    final results = await Future.wait<Sprite>([
      s('street_bg.jpg'),
      s('hero/stance.png'),
      s('hero/ready.png'),
      s('hero/windup.png'),
      s('hero/punch.png'),
      for (var i = 0; i < 9; i++) s('hero/start_east_$i.png'),
      for (var i = 0; i < 9; i++) s('hero/walk_east_$i.png'),
      for (var i = 0; i < 16; i++) s('hero/warmup_${two(i)}.png'),
      for (var i = 0; i < 6; i++) s('hero/jump_${two(i)}.png'),
      for (var i = 0; i < 6; i++) s('hero/fall_${two(i)}.png'),
      for (var i = 0; i < 6; i++) s('hero/getup_${two(i)}.png'),
      s('hero/shoot_alt_idle.png'),
      for (var i = 0; i < 5; i++) s('hero/shoot_alt_top_r_$i.png'),
      for (var i = 0; i < 5; i++) s('hero/shoot_alt_top_l_$i.png'),
      for (var i = 0; i < 5; i++) s('hero/shoot_alt_bottom_r_$i.png'),
      for (var i = 0; i < 5; i++) s('hero/shoot_alt_bottom_l_$i.png'),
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
    final ready = results[k++];
    final windup = results[k++];
    final punch = results[k++];
    final walkStart = take(9);
    final walkLoop = take(9);
    final special = take(16);
    final jumpFrames = take(6);
    final fallFrames = take(6);
    final getUpFrames = take(6);
    final energyIdle = results[k++];
    final energyTopR = take(5);
    final energyTopL = take(5);
    final energyBottomR = take(5);
    final energyBottomL = take(5);

    // Only the two shooting arms are used while firing: the top row has its
    // own recoil pose, the bottom row reuses its raised-palm frame as recoil.
    // No idle, neutral or elbows-back frame is included, so chained shots
    // flow from one arm straight into the other.
    List<Sprite> topArmCycle(List<Sprite> row) =>
        [row[1], row[1], row[2], row[3], row[3]];
    List<Sprite> bottomArmCycle(List<Sprite> row) =>
        [row[1], row[1], row[2], row[0], row[0]];

    final energyCast = <Sprite>[
      energyIdle,
      ...topArmCycle(energyTopR),
      ...bottomArmCycle(energyBottomR),
    ];
    final energyCastLeft = <Sprite>[
      energyIdle,
      ...topArmCycle(energyTopL),
      ...bottomArmCycle(energyBottomL),
    ];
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
      walkStart: walkStart,
      walkLoop: walkLoop,
      special: special,
      jumpFrames: jumpFrames,
      fallFrames: fallFrames,
      getUpFrames: getUpFrames,
      energyCast: energyCast,
      energyCastLeft: energyCastLeft,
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
