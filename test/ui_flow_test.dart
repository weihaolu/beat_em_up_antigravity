import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:street_fury/app.dart';
import 'package:street_fury/game/config.dart';
import 'package:street_fury/game/hud_state.dart';
import 'package:street_fury/services/preferences_service.dart';

import 'test_fonts.dart';
import 'test_harness.dart';

void main() {
  testWidgets(
    'title screen supports difficulty switching and combat manual modal',
    (tester) async {
      await loadTestFonts();
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const StreetFuryApp(
          initialSettings: SavedSettings(highScore: 12400, soundOn: false),
          persistSettings: false,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('START GAME'), findsOneWidget);
      expect(find.text('12,400'), findsOneWidget);

      // Switch difficulty to FURIOUS
      await tester.tap(find.byKey(const ValueKey('diff-furious')));
      await tester.pump();
      expect(find.textContaining('RELENTLESS SYNDICATE'), findsOneWidget);

      // Open and close How To Play manual
      await tester.tap(find.text('HOW TO PLAY'));
      await tester.pump();
      expect(find.byKey(const ValueKey('howto-overlay')), findsOneWidget);
      await tester.tap(find.text('GOT IT'));
      await tester.pump();
      expect(find.byKey(const ValueKey('howto-overlay')), findsNothing);
    },
  );

  testWidgets(
    'keyboard double-tap run, guard + direction dash, guard, pause, resume, and quit to title work cleanly',
    (tester) async {
      final game = await launchHarborGame(tester, viaKeyboard: true);
      simulate(game, 2.4);
      expect(game.phase, GamePhase.active);

      // Double-tap D triggers sustained Running
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
      game.update(0.05);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
      game.update(0.05);
      expect(game.player.state, FighterState.run);
      expect(game.player.facing, 1);
      simulate(game, 0.20);
      expect(game.player.state, FighterState.run);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
      simulate(game, 0.20);
      expect(game.player.state, FighterState.idle);

      // Holding GUARD (U) and pressing a direction triggers a Step-Dash that way
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyU);
      game.update(0.05);
      expect(game.player.state, FighterState.guard);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      game.update(0.05);
      expect(game.player.state, FighterState.dash);
      expect(game.player.facing, -1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyU);
      simulate(game, 0.40);
      expect(game.player.state, FighterState.idle);

      // Shift no longer dashes on its own
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      game.update(0.05);
      expect(game.player.state, isNot(FighterState.dash));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      simulate(game, 0.30);

      // Hold U triggers Active Guard
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyU);
      game.update(0.05);
      expect(game.player.state, FighterState.guard);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyU);
      simulate(game, 0.25);
      expect(game.player.state, FighterState.idle);

      // Pause & resume via P, then quit
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.pump();
      expect(find.byKey(const ValueKey('pause-overlay')), findsOneWidget);
      expect(game.isSimulationPaused, isTrue);

      await tester.tap(find.text('RESUME'));
      await tester.pump();
      expect(find.byKey(const ValueKey('pause-overlay')), findsNothing);
      expect(game.isSimulationPaused, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.tap(find.text('QUIT'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('START GAME'), findsOneWidget);
    },
  );

  testWidgets(
    'mobile portrait shows rotate overlay and auto-pauses active fight',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final game = await launchHarborGame(tester);
        simulate(game, 2.4);
        expect(game.isSimulationPaused, isFalse);

        // Rotate phone upright into portrait
        tester.view.physicalSize = const Size(390, 844);
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const ValueKey('rotate-overlay')), findsOneWidget);
        expect(game.isSimulationPaused, isTrue);

        // Rotate back to landscape
        tester.view.physicalSize = const Size(844, 390);
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const ValueKey('rotate-overlay')), findsNothing);
        expect(game.isSimulationPaused, isFalse);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
