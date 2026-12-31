import 'dart:math' as math;

import 'combat_rules.dart';
import 'config.dart';
import 'entities.dart';
import 'hud_state.dart';

/// Tactical flanking & move selection brain for Harbor Punks, Neon Strikers,
/// Dock Bruisers, and 2-Phase Kingpin Big Malik.
class EnemyAiDirector {
  EnemyAiDirector(this.rng);

  final math.Random rng;

  /// Rebalances left/right flanking slots so enemies surround ROCK instead of
  /// stacking on a single side in a conga line.
  void rebalanceFlanks(List<Fighter> enemies, Fighter player) {
    var leftCount = 0;
    var rightCount = 0;
    for (final e in enemies) {
      if (e.hp <= 0 || e.state == FighterState.down) continue;
      if (e.side < 0) {
        leftCount++;
      } else {
        rightCount++;
      }
    }
    if ((leftCount - rightCount).abs() < 2) return;
    for (final e in enemies) {
      if (e.hp <= 0 ||
          (e.state != FighterState.idle && e.state != FighterState.walk)) {
        continue;
      }
      if (leftCount > rightCount + 1 && e.side < 0 && e.x > player.x - 40) {
        e.side = 1;
        leftCount--;
        rightCount++;
        break;
      } else if (rightCount > leftCount + 1 &&
          e.side > 0 &&
          e.x < player.x + 40) {
        e.side = -1;
        rightCount--;
        leftCount++;
        break;
      }
    }
  }

  /// Moves [enemy] toward their assigned flanking ring slot around [player].
  void stepApproach(
    Fighter enemy,
    Fighter player,
    Difficulty difficulty,
    double step,
    double Function(double x, double margin) clampToView,
  ) {
    enemy.facing = player.x >= enemy.x ? 1 : -1;
    final holding = enemy.aiCooldown > 0.16;
    final baseRing = switch (enemy.ed.kind) {
      EnemyKind.striker => 132.0,
      EnemyKind.kingpin => 92.0,
      EnemyKind.bruiser => 86.0,
      EnemyKind.punk => 78.0,
    };
    final ring = baseRing + 10.0 * enemy.size;
    final sway = holding
        ? math.sin(enemy.animTime * 1.45 + enemy.strafePhase) * 14.0
        : 0.0;
    final targetX = player.x + enemy.side * (ring + sway);
    final targetY =
        (player.y +
                enemy.laneOffset +
                (holding
                    ? math.sin(
                            enemy.animTime * 1.15 + enemy.strafePhase * 1.7,
                          ) *
                          6.0
                    : 0.0))
            .clamp(kLaneTop, kLaneBottom)
            .toDouble();

    final dx = targetX - enemy.x;
    final dy = targetY - enemy.y;
    final speed =
        enemy.ed.speed *
        difficulty.enemySpeedScale *
        (enemy.enraged ? 1.24 : 1.0);
    final atRing = dx.abs() < 60 && dy.abs() < 28;
    final factor = holding && atRing ? 0.52 : 1.0;
    final stepX = speed * factor * step;
    final stepY = speed * 0.80 * factor * step;
    final nextX = enemy.x + dx.clamp(-stepX, stepX).toDouble();
    final nextY = enemy.y + dy.clamp(-stepY, stepY).toDouble();
    final movedX = (nextX - enemy.x).abs();
    final movedY = (nextY - enemy.y).abs();
    final moved = movedX > 0.05 || movedY > 0.05;

    enemy.x = clampToView(nextX, 36);
    enemy.y = nextY.clamp(kLaneTop, kLaneBottom).toDouble();

    if (moved) {
      if (enemy.state != FighterState.walk) {
        enemy.setState(FighterState.walk);
        enemy.walkTime = 0;
      }
      final distPerSec = step > 0
          ? math.sqrt(movedX * movedX + movedY * movedY) / step
          : speed;
      final cadence = (distPerSec / kPlayerSpeedX).clamp(0.55, 1.15);
      enemy.walkTime += step * cadence;
    } else if (enemy.state != FighterState.idle) {
      enemy.setState(FighterState.idle);
    }
  }

  /// Picks an appropriate attack move when [enemy] is off cooldown and in range,
  /// or returns `null` if [enemy] should keep maneuvering.
  EnemyMove? chooseAttack(Fighter enemy, Fighter player) {
    if (enemy.aiCooldown > 0) return null;
    if (player.hp <= 0 ||
        player.state == FighterState.down ||
        player.state == FighterState.special ||
        player.invuln > 0.08) {
      return null;
    }

    final dx = (player.x - enemy.x).abs();
    final dy = (player.y - enemy.y).abs();
    final inMeleeLane = dy <= 30 + enemy.size * 6;
    final inMeleeReach =
        dx >= 34 && dx <= enemy.ed.reach - 2 + enemy.size * 10;

    // 1. Kingpin Big Malik moveset (Phase 1 & Phase 2 Overdrive).
    if (enemy.isBoss) {
      if (enemy.enraged) {
        // Phase 2: Meteor Leap Slam (Dodge-Only), Kingpin Rush (Dodge-Only),
        // Twin Orbs from range, or crushing Counter-Only / Dodge-Only melee!
        if (dx >= 170 && dx <= 390 && rng.nextDouble() < 0.45) {
          return EnemyMove.meteorSlam;
        }
        if (dy <= 34 && dx >= 145 && dx <= 330 && rng.nextDouble() < 0.55) {
          return EnemyMove.kingpinRush;
        }
        if (dy <= 42 && dx > 210 && dx <= 470) {
          return EnemyMove.twinOrbs;
        }
      } else {
        // Phase 1: occasional plasma pressure if player camps afar.
        if (dy <= 34 && dx >= 250 && dx <= 460 && rng.nextDouble() < 0.55) {
          return EnemyMove.plasmaShot;
        }
      }
      if (inMeleeLane && inMeleeReach) {
        if (enemy.attacksStarted == 0) return EnemyMove.counterStrike;
        final roll = rng.nextDouble();
        if (roll < 0.40) return EnemyMove.counterStrike;
        if (roll < 0.72) return EnemyMove.unblockableSmash;
        return EnemyMove.melee;
      }
    }

    // 2. Neon Striker specialist moveset: mid-range Counter-Only flying kick,
    // long-range plasma orb, and close Counter-Only flurry.
    if (enemy.ed.kind == EnemyKind.striker) {
      if (dy <= 26 && dx >= 148 && dx <= 248 && rng.nextDouble() < 0.62) {
        return EnemyMove.jumpKick;
      }
      if (dy <= 30 && dx > 248 && dx <= 440) {
        return EnemyMove.plasmaShot;
      }
      if (inMeleeLane && inMeleeReach) {
        return rng.nextDouble() < 0.36
            ? EnemyMove.counterStrike
            : EnemyMove.melee;
      }
    }

    // 3. Dock Bruiser: mixes Counter-Only armored haymakers and Crimson
    // Dodge-Only ground-breaker smashes (opens with a Counter-Only strike so
    // the player gets an immediate parry opportunity on first engagement).
    if (enemy.ed.kind == EnemyKind.bruiser && inMeleeLane && inMeleeReach) {
      if (enemy.attacksStarted == 0) return EnemyMove.counterStrike;
      final roll = rng.nextDouble();
      if (roll < 0.42) return EnemyMove.unblockableSmash;
      if (roll < 0.78) return EnemyMove.counterStrike;
      return EnemyMove.melee;
    }

    // 4. Harbor Punk: standard close melee plus telegraphed Counter-Only punches
    // so players learn the golden Counter indicator right from Wave 1.
    if (inMeleeLane && inMeleeReach) {
      if (enemy.attacksStarted > 0 && rng.nextDouble() < 0.30) {
        return EnemyMove.counterStrike;
      }
      return EnemyMove.melee;
    }
    return null;
  }

  double rollCooldown(Fighter enemy) {
    final base =
        enemy.ed.cooldownMin +
        rng.nextDouble() * (enemy.ed.cooldownMax - enemy.ed.cooldownMin);
    return base * (enemy.enraged ? 0.66 : 1.0);
  }
}
