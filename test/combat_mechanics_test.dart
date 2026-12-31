import 'package:flutter_test/flutter_test.dart';
import 'package:street_fury/game/combat_rules.dart';
import 'package:street_fury/game/config.dart';
import 'package:street_fury/game/entities.dart';
import 'package:street_fury/game/harbor_brawl_game.dart';
import 'package:street_fury/game/hud_state.dart';

import 'test_harness.dart';

void _enterActive(HarborBrawlGame game) {
  simulate(game, 2.4);
  expect(game.phase, GamePhase.active);
}

void _clearArena(HarborBrawlGame game) {
  game.enemies.clear();
  game.pickups.clear();
  game.bolts.clear();
  game.shockwaves.clear();
  game.player
    ..x = 500
    ..y = 640
    ..z = 0
    ..vz = 0
    ..vx = 0
    ..vy = 0
    ..invuln = 0
    ..parryWindowTimer = 0
    ..dashCooldown = 0
    ..comboQueued = false
    ..attackStep = 0
    ..setState(FighterState.idle);
  game.input.clearHeld();
  game.input.clearQueued();
}

Fighter _enemy(EnemyDef def, double x, double y, {double cooldown = 99}) {
  return Fighter.enemy(
    def: def,
    x: x,
    y: y,
    side: 1,
    laneOffset: 0,
  )..aiCooldown = cooldown;
}

void main() {
  testWidgets(
    '3-hit combo (Right Punch -> Left Uppercut -> Right Swing) bowls primary target and refills +1 Plasma',
    (tester) async {
      final game = await launchHarborGame(tester);
      _enterActive(game);
      _clearArena(game);
      game.player.facing = 1;

      game.plasma.spend();
      expect(game.plasma.charges, game.plasma.maxCharges - 1);

      // Give front target enough HP to survive hits 1-2 and get bowled on hit 3!
      final front = _enemy(EnemyDefs.bruiser, 580, 640);
      final rear = _enemy(EnemyDefs.punk, 670, 640);
      game.enemies.addAll([front, rear]);

      final seenTags = <String>[];
      for (var i = 0; i < 30; i++) {
        game.input.queueAttack();
        simulate(game, 0.05);
        final tag = game.player.activeAttackSpec?.tag;
        if (tag != null && (seenTags.isEmpty || seenTags.last != tag)) {
          seenTags.add(tag);
        }
        if (front.state == FighterState.down) break;
      }

      expect(seenTags, ['right_punch', 'left_uppercut', 'right_swing']);
      expect(front.state, FighterState.down);
      expect(
        game.plasma.charges,
        game.plasma.maxCharges,
        reason: 'landing the Right Swing finisher grants +1 Plasma charge',
      );

      // Let the flying bruiser bowl through the punk standing behind him!
      game.input.clearQueued();
      simulate(game, 0.45);
      expect(
        rear.hp,
        lessThan(rear.maxHp),
        reason: 'rear enemy should take collateral body-bowling damage',
      );
      expect(rear.state, FighterState.down);
    },
  );

  testWidgets('holding UP on the 3rd hit triggers SKYWARD Rising Uppercut', (
    tester,
  ) async {
    final game = await launchHarborGame(tester);
    _enterActive(game);
    _clearArena(game);
    game.player.facing = 1;

    final target = _enemy(EnemyDefs.bruiser, 576, 640);
    game.enemies.add(target);

    game.input.up = true;
    for (var i = 0; i < 30; i++) {
      // Keep ROCK aligned on the lane while chaining to hit 3.
      game.player.y = 640;
      game.input.queueAttack();
      simulate(game, 0.05);
      if (target.z > 40) break;
    }
    game.input.up = false;

    expect(target.state, FighterState.down);
    expect(target.z, greaterThan(40));
  });

  testWidgets('Step-Dash + Punch executes Dash BLITZ attack', (tester) async {
    final game = await launchHarborGame(tester);
    _enterActive(game);
    _clearArena(game);

    final punk = _enemy(EnemyDefs.punk, 675, 640);
    game.enemies.add(punk);

    game.input.queueDash(1);
    simulate(game, 0.05);
    expect(game.player.state, FighterState.dash);

    simulate(game, 0.05);
    game.input.queueAttack();
    simulate(game, 0.25);

    expect(punk.hp, lessThan(punk.maxHp));
    expect(punk.state, FighterState.down);
  });

  testWidgets(
    'double-moving right or left triggers sustained faster running and Run + Punch executes BLITZ',
    (tester) async {
      final game = await launchHarborGame(tester);
      _enterActive(game);
      _clearArena(game);

      expect(game.sprites.guardFrames.length, 4);
      expect(game.sprites.punchFrames.length, 8);
      expect(game.sprites.uppercutFrames.length, 6);
      expect(game.sprites.swingFrames.length, 6);
      expect(game.sprites.counterFrames.length, 6);
      expect(game.sprites.jumpKickFrames.length, 4);
      expect(game.sprites.walkStart.length, 8);
      expect(game.sprites.walkFrames.length, 12);
      expect(game.sprites.runFrames.length, 12);
      expect(game.sprites.jumpFrames.length, 12);
      expect(game.sprites.energyLeftArm.length, 5);
      expect(game.sprites.energyRightArm.length, 5);

      // Measure baseline walk distance over 0.25s.
      final walkStartX = game.player.x;
      game.input.right = true;
      simulate(game, 0.25);
      final walkDist = game.player.x - walkStartX;
      expect(game.player.state, FighterState.walk);
      game.input.right = false;
      simulate(game, 0.10);

      // Double-tap right triggers running, which moves faster than walking.
      game.player.x = 400;
      game.input.registerDirectionTap(1);
      simulate(game, 0.05);
      game.input.registerDirectionTap(1);
      game.input.right = true;
      game.update(0.05);
      expect(game.player.state, FighterState.run);
      expect(game.player.facing, 1);

      final runStartX = game.player.x;
      simulate(game, 0.25);
      final runDist = game.player.x - runStartX;
      expect(game.player.state, FighterState.run);
      expect(runDist, greaterThan(walkDist * 1.4));

      // Releasing direction exits run cleanly back to idle.
      game.input.right = false;
      simulate(game, 0.10);
      expect(game.player.state, FighterState.idle);

      // Double-tap left runs to the left and Punch mid-run launches BLITZ.
      game.player.x = 760;
      final punk = _enemy(EnemyDefs.punk, 560, 640);
      game.enemies.add(punk);

      game.input.registerDirectionTap(-1);
      simulate(game, 0.05);
      game.input.registerDirectionTap(-1);
      game.input.left = true;
      game.update(0.05);
      expect(game.player.state, FighterState.run);
      expect(game.player.facing, -1);

      simulate(game, 0.25);
      expect(game.player.x, lessThan(700));
      game.input.queueAttack();
      game.input.left = false;
      simulate(game, 0.30);

      expect(punk.hp, lessThan(punk.maxHp));
      expect(punk.state, FighterState.down);
    },
  );

  testWidgets(
    'Perfect Parry counters an armored Bruiser Counter-Only strike with Counter animation, damage, stun, Rage + Plasma',
    (tester) async {
      final game = await launchHarborGame(tester);
      _enterActive(game);
      _clearArena(game);
      game.plasma.spend();

      final bruiser = _enemy(EnemyDefs.bruiser, 572, 640, cooldown: 0);
      game.enemies.add(bruiser);

      // Step into windup (Bruiser opens with Gold Counter-Only counterStrike).
      simulate(game, 0.05);
      expect(bruiser.state, FighterState.windup);
      expect(bruiser.currentMoveDefense, AttackDefenseType.counterOnly);
      expect(bruiser.isArmored, isTrue);

      // Advance close to the 0.60s counterStrike impact, then tap Guard for Counter!
      simulate(game, 0.50);
      game.input.setGuard(true);
      simulate(game, 0.40);

      expect(game.player.hp, game.player.maxHp);
      expect(game.parriesLanded, 1);
      expect(bruiser.state, FighterState.stunned);
      expect(bruiser.isArmored, isFalse);
      expect(bruiser.hp, lessThan(bruiser.maxHp));
      expect(game.rage.value, greaterThanOrEqualTo(18));
      expect(game.plasma.charges, game.plasma.maxCharges);
    },
  );

  testWidgets(
    'no auto-aim: facing left never snaps toward a nearby enemy on the right when punching or shooting',
    (tester) async {
      final game = await launchHarborGame(tester);
      _enterActive(game);
      _clearArena(game);

      game.player.facing = -1;
      final rightEnemy = _enemy(EnemyDefs.punk, 570, 640);
      game.enemies.add(rightEnemy);

      // Standing idle must keep manual left facing.
      simulate(game, 0.15);
      expect(game.player.facing, -1);

      // Punching while facing left must punch left and NOT hit the enemy behind on the right.
      game.input.queueAttack();
      simulate(game, 0.40);
      expect(game.player.facing, -1);
      expect(rightEnemy.hp, rightEnemy.maxHp);

      // Shooting Plasma while facing left must fire strictly left (vx < 0).
      game.input.queueEnergy();
      simulate(game, 0.25);
      expect(game.player.facing, -1);
      final playerBolts = game.bolts.where((b) => b.fromPlayer).toList();
      expect(playerBolts, isNotEmpty);
      expect(playerBolts.first.vx, lessThan(0));
      expect(rightEnemy.hp, rightEnemy.maxHp);
    },
  );

  testWidgets(
    'Jump + Attack executes Flying Jump Kick knocking down nearby enemy',
    (tester) async {
      final game = await launchHarborGame(tester);
      _enterActive(game);
      _clearArena(game);
      game.player.facing = 1;

      final punk = _enemy(EnemyDefs.punk, 585, 640);
      game.enemies.add(punk);

      game.input.queueJump();
      simulate(game, 0.10);
      expect(game.player.state, FighterState.jump);
      expect(game.player.z, greaterThan(0));

      game.input.queueAttack();
      simulate(game, 0.20);
      expect(game.player.airAttackUsed, isTrue);
      expect(punk.hp, lessThan(punk.maxHp));
      expect(punk.state, FighterState.down);
    },
  );

  testWidgets(
    'Counter-Only attack crushes passive hold-guard while Dodge-Only attack pierces even Parry and rewards Dash dodge',
    (tester) async {
      final game = await launchHarborGame(tester);
      _enterActive(game);
      _clearArena(game);

      // 1. Passive hold-guard (parry window expired) gets Guard-Crushed by Counter-Only strike!
      final bruiser = _enemy(EnemyDefs.bruiser, 572, 640, cooldown: 99);
      bruiser
        ..currentMove = EnemyMove.counterStrike
        ..setState(FighterState.windup)
        ..stateTime = 0.50;
      game.enemies.add(bruiser);

      game.input.setGuard(true);
      game.input.consumeParryTap(); // Passive hold-guard, NOT freshly tapped parry
      game.player.setState(FighterState.guard);
      game.player.parryWindowTimer = 0;
      simulate(game, 0.25);
      expect(game.player.hp, lessThan(game.player.maxHp - 8));

      // 2. Dodge-Only unblockableSmash pierces even an active Parry window!
      _clearArena(game);
      game.player.hp = game.player.maxHp;
      final crusher = _enemy(EnemyDefs.bruiser, 572, 640, cooldown: 99);
      crusher
        ..currentMove = EnemyMove.unblockableSmash
        ..setState(FighterState.windup)
        ..stateTime = 0.58;
      game.enemies.add(crusher);

      game.input.setGuard(true);
      game.player.parryWindowTimer = 0.25;
      simulate(game, 0.25);
      expect(game.player.hp, lessThan(game.player.maxHp));
      expect(game.parriesLanded, 0);

      // 3. Step-Dashing through Dodge-Only unblockableSmash avoids damage & grants Perfect Dodge Rage!
      simulate(game, 0.10); // Drain prior hitstop before starting clean subtest
      _clearArena(game);
      game.player.hp = game.player.maxHp;
      game.rage.reset();
      final crusher2 = _enemy(EnemyDefs.bruiser, 572, 640, cooldown: 99);
      crusher2
        ..currentMove = EnemyMove.unblockableSmash
        ..setState(FighterState.windup)
        ..stateTime = 0.60;
      game.enemies.add(crusher2);

      game.input.queueDash(-1);
      simulate(game, 0.25);
      expect(game.player.hp, game.player.maxHp);
      expect(game.rage.value, greaterThanOrEqualTo(kPerfectDodgeRageBonus));
    },
  );

  testWidgets(
    'every ENERGY press fires exactly one orb, alternating shooting arms',
    (tester) async {
      final game = await launchHarborGame(tester);
      _enterActive(game);
      _clearArena(game);
      final start = game.plasma.charges;

      // Three quick presses queue three orbs with fast alternating-arm fire.
      expect(start, greaterThanOrEqualTo(10));
      game.input.queueEnergy();
      game.update(0.02);
      expect(game.player.state, FighterState.energy);
      expect(game.player.energyActiveArm, 0);
      game.input.queueEnergy();
      game.update(0.02);
      game.input.queueEnergy();
      game.update(0.02);
      expect(game.plasma.charges, start - 3);

      // First cycle fires on its blast frame, then flows swiftly into the other arm.
      simulate(game, kEnergyCycleDuration);
      expect(game.bolts.where((b) => b.fromPlayer).length, 1);
      expect(game.player.energyActiveArm, 1);

      // Additional rapid presses can chain well beyond the old 5-shot limit.
      final spawned = <PlasmaBolt>{...game.bolts.where((b) => b.fromPlayer)};
      for (var i = 0; i < 4; i++) {
        game.input.queueEnergy();
        game.update(0.02);
        spawned.addAll(game.bolts.where((b) => b.fromPlayer));
      }
      final steps = ((kEnergyCycleDuration * 6 + 0.10) / 0.05).ceil();
      for (var i = 0; i < steps; i++) {
        game.update(0.05);
        spawned.addAll(game.bolts.where((b) => b.fromPlayer));
      }
      expect(spawned.length, 7);

      // After the queue and the hold expire ROCK returns to idle.
      simulate(game, kEnergyHoldDuration + 0.25);
      expect(game.player.state, FighterState.idle);
    },
  );

  testWidgets(
    'orbs launch slow, accelerate to cruise speed, and dissolve on a single hit',
    (tester) async {
      final game = await launchHarborGame(tester);
      _enterActive(game);
      _clearArena(game);
      game.player.facing = 1;

      final punk = _enemy(EnemyDefs.punk, 820, 640);
      game.enemies.add(punk);
      game.input.queueEnergy();
      game.update(0.02);
      for (var i = 0; i < 20 && game.bolts.isEmpty; i++) {
        game.update(0.02);
      }
      expect(game.bolts, isNotEmpty);
      final orb = game.bolts.first;
      expect(orb.vx.abs(), lessThan(kEnergyOrbSpeed));
      for (var i = 0; i < 12; i++) {
        game.update(0.02);
      }
      expect(orb.consumed || orb.vx.abs() >= kEnergyOrbSpeed - 1, isTrue);

      for (var i = 0; i < 30 && !orb.consumed; i++) {
        game.update(0.02);
      }
      expect(orb.consumed, isTrue);
      final hpAfterHit = punk.hp;
      expect(hpAfterHit, lessThan(punk.maxHp));
      // The dissolving orb stays briefly but never deals damage again.
      game.update(0.05);
      expect(game.bolts.contains(orb), isTrue);
      expect(punk.hp, hpAfterHit);
      simulate(game, 0.3);
      expect(game.bolts.contains(orb), isFalse);
    },
  );

  testWidgets(
    'punching an incoming enemy PlasmaBolt REFLECTS it back into the Striker',
    (tester) async {
      final game = await launchHarborGame(tester);
      _enterActive(game);
      _clearArena(game);

      final striker = _enemy(EnemyDefs.striker, 740, 640);
      game.enemies.add(striker);
      game.bolts.add(
        PlasmaBolt(
          x: 590,
          y: 640,
          z: 100,
          facing: -1,
          vx: -420,
          fromPlayer: false,
          damage: 12,
        ),
      );

      game.input.queueAttack();
      simulate(game, 0.15);

      expect(game.reflectionsLanded, 1);
      expect(game.bolts.first.fromPlayer, isTrue);
      expect(game.bolts.first.reflected, isTrue);
      expect(game.bolts.first.vx, greaterThan(0));

      simulate(game, 0.35);
      expect(striker.hp, lessThan(striker.maxHp));
      expect(striker.state, FighterState.down);
    },
  );

  testWidgets(
    'BLITZ BREAK spends 50% Rage while hurt to escape hitstun and knock foes back',
    (tester) async {
      final game = await launchHarborGame(tester);
      _enterActive(game);
      _clearArena(game);

      final punk = _enemy(EnemyDefs.punk, 566, 640, cooldown: 0);
      game.enemies.add(punk);
      game.rage.gain(60);

      // Let the punk land a melee punch to put ROCK into hurt state.
      for (var i = 0; i < 16 && game.player.state != FighterState.hurt; i++) {
        simulate(game, 0.05);
      }
      expect(game.player.state, FighterState.hurt);

      game.input.queueSpecial();
      simulate(game, 0.10);

      expect(game.player.state, FighterState.idle);
      expect(game.hud.value.breakToken, 1);
      expect(punk.state, FighterState.down);
      expect(game.rage.value, lessThan(30));
    },
  );

  testWidgets(
    'Big Malik enters Phase-2 Overdrive below 45% HP and spawns backup',
    (tester) async {
      final game = await launchHarborGame(tester);
      _enterActive(game);
      _clearArena(game);

      final malik = _enemy(EnemyDefs.kingpin, 578, 640);
      malik.hp = malik.maxHp * 0.46;
      game.enemies.add(malik);

      game.input.queueAttack();
      simulate(game, 0.20);

      expect(malik.enraged, isTrue);
      expect(game.enemies.length, greaterThanOrEqualTo(3));
    },
  );
}
