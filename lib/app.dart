import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'game/hud_state.dart';
import 'services/audio_director.dart';
import 'services/preferences_service.dart';
import 'ui/arcade_theme.dart';
import 'ui/game_screen.dart';
import 'ui/title_screen.dart';

enum _Screen { title, game }

/// Root application shell managing navigation, difficulty, high score, rank,
/// audio/touch preferences, and the mobile portrait rotate guard.
class StreetFuryApp extends StatefulWidget {
  const StreetFuryApp({
    super.key,
    this.initialSettings = const SavedSettings(),
    this.audio,
    this.persistSettings = true,
  });

  final SavedSettings initialSettings;
  final SoundService? audio;
  final bool persistSettings;

  @override
  State<StreetFuryApp> createState() => _StreetFuryAppState();
}

class _StreetFuryAppState extends State<StreetFuryApp> {
  late final SoundService _audio;
  late int _highScore;
  StageRank? _bestRank;
  late Difficulty _difficulty;
  late bool _soundOn;
  late bool _showTouch;
  _Screen _screen = _Screen.title;

  @override
  void initState() {
    super.initState();
    _highScore = widget.initialSettings.highScore;
    _bestRank = widget.initialSettings.bestRank;
    _difficulty = widget.initialSettings.difficulty;
    _soundOn = widget.initialSettings.soundOn;
    _showTouch = widget.initialSettings.showTouchControls;
    _audio = widget.audio ?? SoundService(enabled: _soundOn);
    _audio.enabled = _soundOn;
  }

  void _onTitleInteraction() {
    _audio.playMusic('bgm_title.mp3', volume: 0.46);
    // Warm the SFX voice pool while the player is still on the title screen.
    _audio.preloadSfx();
  }

  void _selectDifficulty(Difficulty next) {
    if (_difficulty == next) return;
    setState(() => _difficulty = next);
    if (widget.persistSettings) SettingsStore.saveDifficulty(next);
  }

  void _startGame() {
    setState(() => _screen = _Screen.game);
  }

  void _exitToTitle() {
    setState(() => _screen = _Screen.title);
    _audio.playMusic('bgm_title.mp3', volume: 0.46);
  }

  Future<void> _toggleSound() async {
    final next = !_soundOn;
    setState(() => _soundOn = next);
    await _audio.setEnabled(next);
    if (widget.persistSettings) await SettingsStore.saveSoundOn(next);
  }

  void _toggleTouch(bool value) {
    if (_showTouch == value) return;
    setState(() => _showTouch = value);
    if (widget.persistSettings) SettingsStore.saveTouchControls(value);
  }

  void _onStageFinished(StageResult result) {
    if (result.highScore > _highScore) {
      setState(() => _highScore = result.highScore);
      if (widget.persistSettings) SettingsStore.saveHighScore(result.highScore);
    }
    if (result.victory &&
        (_bestRank == null || result.rank.index > _bestRank!.index)) {
      setState(() => _bestRank = result.rank);
      if (widget.persistSettings) SettingsStore.saveBestRank(result.rank);
    }
  }

  bool get _isMobileTarget =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.fuchsia;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'STREET FURY',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily: 'VT323',
        scaffoldBackgroundColor: ArcadeColors.ink,
        colorScheme: const ColorScheme.dark(
          primary: ArcadeColors.gold,
          secondary: ArcadeColors.cyan,
          surface: ArcadeColors.panel,
        ),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
      ),
      home: _screen == _Screen.title
          ? TitleScreen(
              key: const ValueKey('title-screen'),
              highScore: _highScore,
              bestRank: _bestRank,
              difficulty: _difficulty,
              soundOn: _soundOn,
              onSelectDifficulty: _selectDifficulty,
              onStart: _startGame,
              onToggleSound: _toggleSound,
              onFirstInteraction: _onTitleInteraction,
            )
          : GameScreen(
              key: const ValueKey('game-screen'),
              initialHighScore: _highScore,
              difficulty: _difficulty,
              initialShowTouch: _showTouch,
              soundOn: _soundOn,
              audio: _audio,
              onStageFinished: _onStageFinished,
              onToggleSound: _toggleSound,
              onToggleTouch: _toggleTouch,
              onExitToTitle: _exitToTitle,
            ),
      builder: (context, child) {
        final size = MediaQuery.sizeOf(context);
        final portrait = size.height > size.width;
        return Stack(
          children: [
            ?child,
            if (portrait && _isMobileTarget)
              const Positioned.fill(child: _RotateOverlay()),
          ],
        );
      },
    );
  }
}

class _RotateOverlay extends StatelessWidget {
  const _RotateOverlay();

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const ValueKey('rotate-overlay'),
      color: ArcadeColors.ink,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.screen_rotation_rounded,
                  color: ArcadeColors.gold,
                  size: 64,
                ),
                const SizedBox(height: 20),
                const ArcadeHeadline(
                  'ROTATE YOUR DEVICE',
                  fontSize: 26,
                  fill: ArcadeColors.gold,
                  shadow: ArcadeColors.hot,
                  strokeWidth: 6,
                ),
                const SizedBox(height: 14),
                Text(
                  'STREET FURY PLAYS IN LANDSCAPE',
                  textAlign: TextAlign.center,
                  style: arcadeLabel(10, color: ArcadeColors.cyan),
                ),
                const SizedBox(height: 12),
                Text(
                  'Turn your device sideways and the fight resumes right where you left off.',
                  textAlign: TextAlign.center,
                  style: arcadeBody(23, color: ArcadeColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
