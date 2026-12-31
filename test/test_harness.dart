import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:street_fury/app.dart';
import 'package:street_fury/game/config.dart';
import 'package:street_fury/game/entities.dart';
import 'package:street_fury/game/harbor_brawl_game.dart';
import 'package:street_fury/game/hud_state.dart';
import 'package:street_fury/services/preferences_service.dart';

import 'test_fonts.dart';

Future<HarborBrawlGame> launchHarborGame(
  WidgetTester tester, {
  int highScore = 0,
  Difficulty difficulty = Difficulty.hardcore,
  bool viaKeyboard = false,
}) async {
  await loadTestFonts();
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final app = StreetFuryApp(
    initialSettings: SavedSettings(
      highScore: highScore,
      difficulty: difficulty,
      soundOn: false,
    ),
    persistSettings: false,
  );
  await tester.pumpWidget(app);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 100));

  if (viaKeyboard) {
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  } else {
    await tester.tap(find.text('START GAME'));
  }
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 100));

  final finder = find.byType(GameWidget<HarborBrawlGame>);
  expect(finder, findsOneWidget);
  final game = tester.widget<GameWidget<HarborBrawlGame>>(finder).game!;
  for (var i = 0; i < 120 && !game.isReady; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 25));
  }
  expect(game.isReady, isTrue);
  return game;
}

void simulate(HarborBrawlGame game, double seconds) {
  final steps = (seconds / 0.05).round();
  for (var i = 0; i < steps; i++) {
    game.update(0.05);
  }
}

/// Deterministic tactical player bot that parries incoming windups/bolts,
/// jumps over Big Malik's Meteor Slam shockwaves, weaves plasma shots with
/// 4-hit combos, spends FLAME FLUTTER, and clears all 5 Harbor Street waves.
Map<String, Object?> runTacticalBot(
  HarborBrawlGame game, {
  double maxGameSeconds = 420,
}) {
  final input = game.input;
  var updates = 0;
  var specialsUsed = 0;
  var lastSpecialToken = game.hud.value.specialToken;
  final maxUpdates = (maxGameSeconds / 0.05).ceil();

  while (updates < maxUpdates &&
      game.phase != GamePhase.victory &&
      game.phase != GamePhase.gameOver) {
    input.stickX = 0;
    input.stickY = 0;
    input.setGuard(false);

    if (game.phase == GamePhase.active) {
      final p = game.player;

      // 1. Emergency BLITZ BREAK if stunned and holding >=50% Rage with crowd nearby.
      if (p.state == FighterState.hurt && game.rage.canBreak) {
        final closeThreats = game.enemies
            .where((e) => e.hp > 0 && (e.x - p.x).abs() < 120)
            .length;
        if (closeThreats >= 2) {
          input.queueSpecial();
        }
      }

      // 2. Jump over expanding boss Meteor Slam shockwaves!
      final incomingWave = game.shockwaves.any(
        (w) => !w.hitPlayer && ((p.x - w.x).abs() - w.currentRadius).abs() < 65,
      );
      if (incomingWave && p.z == 0) {
        input.queueJump();
      }

      // 3. React cleanly to Crimson Dodge-Only attacks (Dash/Jump!) vs
      //    Gold Counter-Only / normal attacks & enemy bolts (Parry/Counter!).
      Fighter? imminentDodgeOnly;
      for (final e in game.enemies) {
        if (e.hp <= 0 || e.currentMoveDefense != AttackDefenseType.dodgeOnly) {
          continue;
        }
        final close = (e.x - p.x).abs() < e.ed.reach + 95 &&
            (e.y - p.y).abs() < 42;
        if (close &&
            ((e.state == FighterState.windup && e.stateTime >= 0.36) ||
                e.state == FighterState.attack)) {
          imminentDodgeOnly = e;
          break;
        }
      }
      final imminentBolt = game.bolts.any(
        (b) =>
            !b.fromPlayer &&
            !b.consumed &&
            (b.y - p.y).abs() < 30 &&
            (b.x - p.x).abs() < 95 &&
            ((b.x - p.x) * b.vx < 0),
      );
      final imminentParryable = game.enemies.any((e) {
        if (e.hp <= 0 || e.state != FighterState.windup) return false;
        if (e.currentMoveDefense == AttackDefenseType.dodgeOnly) return false;
        final wDur = switch (e.currentMove) {
          EnemyMove.counterStrike => 0.60,
          EnemyMove.jumpKick => 0.56,
          _ => e.ed.windup,
        };
        return e.stateTime >= wDur - 0.14 &&
            (e.x - p.x).abs() < e.ed.reach + 42 &&
            (e.y - p.y).abs() < 38;
      });

      if (imminentDodgeOnly != null) {
        final awayDir = p.x >= imminentDodgeOnly.x ? 1 : -1;
        if (p.dashCooldown <= 0) {
          input.queueDash(awayDir);
        } else if (p.z == 0) {
          input.queueJump();
        } else {
          input.stickX = awayDir * 0.95;
        }
      } else if (imminentBolt || imminentParryable) {
        input.setGuard(true);
      } else if (game.awaitingAdvance) {
        input.stickX = 1.0;
      } else {
        // 4. Grab worthwhile pickups.
        PickupItem? wanted;
        var bestDist = double.infinity;
        for (final item in game.pickups) {
          final useful =
              (item.kind == PickupKind.hotdog && p.hp < p.maxHp * 0.85) ||
              item.kind == PickupKind.energy ||
              (item.kind == PickupKind.tape && item.age < 7);
          if (!useful) continue;
          final d = (item.x - p.x).abs() + (item.y - p.y).abs() * 1.5;
          if (d < bestDist) {
            bestDist = d;
            wanted = item;
          }
        }

        if (wanted != null && bestDist < 360) {
          final dx = wanted.x - p.x;
          final dy = wanted.y - p.y;
          input.stickX = dx.abs() > 10 ? dx.sign * 0.95 : 0;
          input.stickY = dy.abs() > 6 ? dy.sign * 0.9 : 0;
        } else {
          // 5. Engage priority target (explicitly steering toward target since
          //    auto-aim is disabled!).
          Fighter? target;
          var bestScore = double.infinity;
          for (final e in game.enemies) {
            if (e.hp <= 0 || (e.state == FighterState.down && e.z < 14)) {
              continue;
            }
            final dx = (e.x - p.x).abs();
            final dy = (e.y - p.y).abs();
            final score =
                dx +
                dy * 2.0 -
                (e.state == FighterState.stunned ? 90 : 0) -
                (e.ed.kind == EnemyKind.striker ? 25 : 0);
            if (score < bestScore) {
              bestScore = score;
              target = e;
            }
          }

          if (target != null) {
            final dx = target.x - p.x;
            final dy = target.y - p.y;
            if (game.rage.isFull && dx.abs() < 128 && dy.abs() < 46) {
              input.queueSpecial();
            } else if (game.plasma.charges >= 2 &&
                dy.abs() <= 18 &&
                dx.abs() >= 165 &&
                dx.abs() <= 340) {
              input.stickX = dx.sign * 0.5;
              input.queueEnergy();
            } else if (dy.abs() <= 18 && dx.abs() <= 118 && dx.abs() >= 28) {
              // Explicitly face the target before punching (no auto-aim).
              if (dx.abs() > 4) input.stickX = dx.sign * 0.5;
              input.queueAttack();
            } else {
              final desiredX = target.x - dx.sign * 72;
              final ex = desiredX - p.x;
              if (ex.abs() > 190 && p.dashCooldown <= 0 && dy.abs() < 26) {
                input.queueDash(ex > 0 ? 1 : -1);
              }
              input.stickX = ex.abs() > 8 ? ex.sign * 0.95 : 0;
              input.stickY = dy.abs() > 6 ? dy.sign * 0.9 : 0;
            }
          }
        }
      }
    }

    game.update(0.05);
    if (game.hud.value.specialToken != lastSpecialToken) {
      specialsUsed += game.hud.value.specialToken - lastSpecialToken;
      lastSpecialToken = game.hud.value.specialToken;
    }
    updates++;
  }

  input.clearHeld();
  input.clearQueued();
  return {
    'phase': game.phase,
    'seconds': updates * 0.05,
    'wave': game.waveIndex + 1,
    'hp': game.player.hp.round(),
    'lives': game.lives,
    'score': game.baseScore,
    'defeated': game.defeated,
    'maxCombo': game.combo.maxCount,
    'parries': game.parriesLanded,
    'reflections': game.reflectionsLanded,
    'specialsUsed': specialsUsed,
  };
}
