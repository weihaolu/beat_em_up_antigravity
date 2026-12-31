import 'package:flutter_test/flutter_test.dart';
import 'package:street_fury/game/combat_rules.dart';
import 'package:street_fury/game/hud_state.dart';

void main() {
  test('ComboStyleTracker rewards move variety and climbs D -> SSS grades', () {
    final tracker = ComboStyleTracker(window: 2.0);
    expect(tracker.grade, StyleGrade.none);

    const tags = ['jab', 'cross', 'hook', 'uppercut', 'air_smash', 'blitz'];
    for (var i = 0; i < 16; i++) {
      tracker.registerHit(moveTag: tags[i % tags.length], baseStyle: 1.4);
    }
    expect(tracker.count, 16);
    expect(tracker.grade, StyleGrade.sss);

    tracker.tick(2.1);
    expect(tracker.count, 0);
    expect(tracker.grade, StyleGrade.none);
  });

  test('RageMeter supports both 50% BLITZ BREAK and 100% FLAME FLUTTER', () {
    final rage = RageMeter();
    rage.gain(55);
    expect(rage.canBreak, isTrue);
    expect(rage.isFull, isFalse);
    expect(rage.consumeFull(), isFalse);
    expect(rage.consumeBreak(), isTrue);
    expect(rage.value, 5);

    rage.gain(120);
    expect(rage.isFull, isTrue);
    expect(rage.consumeFull(), isTrue);
    expect(rage.value, 0);
  });

  test('PlasmaClip spends, recharges over time, and refills on grant', () {
    final clip = PlasmaClip(maxCharges: 3, rechargeSeconds: 2.0);
    expect(clip.charges, 3);
    expect(clip.spend(), isTrue);
    expect(clip.spend(), isTrue);
    expect(clip.spend(), isTrue);
    expect(clip.spend(), isFalse);
    expect(clip.charges, 0);

    clip.tick(1.0);
    expect(clip.charges, 0);
    expect(clip.rechargeFraction, closeTo(0.5, 0.01));

    clip.tick(1.1);
    expect(clip.charges, 1);

    clip.grant(1);
    expect(clip.charges, 2);
  });

  test('HudData quantized equality suppresses sub-segment repaint churn', () {
    const a = HudData(combo: 5, comboFraction: 0.99);
    const b = HudData(combo: 5, comboFraction: 0.97);
    expect(a, equals(b));

    const c = HudData(combo: 5, comboFraction: 0.50);
    expect(a, isNot(equals(c)));
  });

  test('computeStageRank awards S+ for high-score low-damage technical clear', () {
    final rank = computeStageRank(
      victory: true,
      totalScore: 56000,
      damageTaken: 0,
      maxCombo: 28,
      parries: 3,
      lives: 3,
    );
    expect(rank, StageRank.sPlus);
  });
}
