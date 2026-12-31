import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:street_fury/game/hud_state.dart';
import 'package:street_fury/ui/arcade_theme.dart';

import 'test_harness.dart';

void main() {
  testWidgets(
    'tactical bot clears all 5 waves and 2-phase Big Malik, earning a rank and saving record',
    (tester) async {
      final game = await launchHarborGame(tester, highScore: 5000);
      final summary = runTacticalBot(game);

      expect(
        summary['phase'],
        GamePhase.victory,
        reason: 'bot summary: $summary',
      );
      // 19 base wave enemies + 2 boss Phase-2 reinforcements = 21 defeated!
      expect(summary['defeated'], greaterThanOrEqualTo(19));
      expect(game.lives, greaterThanOrEqualTo(1));

      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('results-overlay')), findsOneWidget);
      expect(find.text('STAGE CLEAR!'), findsWidgets);
      expect(game.highScore, greaterThan(5000));
      expect(find.text('NEW HIGH SCORE!'), findsOneWidget);

      await tester.tap(find.text('TITLE'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('START GAME'), findsOneWidget);
      expect(find.text(formatScore(game.highScore)), findsOneWidget);
      expect(find.text('BEST RANK'), findsOneWidget);
    },
  );
}
