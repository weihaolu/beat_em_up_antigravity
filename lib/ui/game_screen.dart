import 'dart:async';
import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/harbor_brawl_game.dart';
import '../game/hud_state.dart';
import '../services/audio_director.dart';
import 'arcade_theme.dart';
import 'battle_hud.dart';
import 'battle_overlays.dart';
import 'touch_pad.dart';

enum _OverlayMode { none, pause, results, gameover }

/// Hosts [HarborBrawlGame], keyboard/touch input routing, HUD, and overlays.
class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.initialHighScore,
    required this.difficulty,
    required this.initialShowTouch,
    required this.audio,
    required this.onStageFinished,
    required this.onToggleSound,
    required this.onToggleTouch,
    required this.onExitToTitle,
    this.soundOn = true,
  });

  final int initialHighScore;
  final Difficulty difficulty;
  final bool initialShowTouch;
  final SoundService audio;
  final ValueChanged<StageResult> onStageFinished;
  final VoidCallback onToggleSound;
  final ValueChanged<bool> onToggleTouch;
  final VoidCallback onExitToTitle;
  final bool soundOn;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  final FocusNode _focusNode = FocusNode(debugLabel: 'game');
  final Set<LogicalKeyboardKey> _heldKeys = <LogicalKeyboardKey>{};

  late HarborBrawlGame _game;
  late int _runId;
  int _runCounter = 0;
  late bool _showTouch;
  int _highScore = 0;
  _OverlayMode _overlay = _OverlayMode.none;
  StageResult? _result;
  bool _rotatePaused = false;
  bool _lastPortrait = false;

  static final Set<LogicalKeyboardKey> _leftKeys = {
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.keyA,
  };
  static final Set<LogicalKeyboardKey> _rightKeys = {
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.keyD,
  };
  static final Set<LogicalKeyboardKey> _upKeys = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.keyW,
  };
  static final Set<LogicalKeyboardKey> _downKeys = {
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.keyS,
  };
  static final Set<LogicalKeyboardKey> _attackKeys = {
    LogicalKeyboardKey.keyJ,
    LogicalKeyboardKey.keyZ,
  };
  static final Set<LogicalKeyboardKey> _jumpKeys = {
    LogicalKeyboardKey.keyK,
    LogicalKeyboardKey.keyX,
  };
  static final Set<LogicalKeyboardKey> _specialKeys = {
    LogicalKeyboardKey.keyL,
    LogicalKeyboardKey.keyC,
    LogicalKeyboardKey.space,
  };
  static final Set<LogicalKeyboardKey> _energyKeys = {
    LogicalKeyboardKey.keyI,
    LogicalKeyboardKey.keyE,
  };
  static final Set<LogicalKeyboardKey> _guardKeys = {
    LogicalKeyboardKey.keyU,
    LogicalKeyboardKey.keyH,
  };
  static final Set<LogicalKeyboardKey> _dashKeys = {
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.keyM,
  };
  static final Set<LogicalKeyboardKey> _pauseKeys = {
    LogicalKeyboardKey.escape,
    LogicalKeyboardKey.keyP,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _highScore = widget.initialHighScore;
    _showTouch = widget.initialShowTouch || _isMobilePlatform;
    _beginRun();
    unawaited(widget.audio.preloadSfx());
  }

  bool get _isMobilePlatform =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.fuchsia;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    final portrait = size.height > size.width;
    if (portrait == _lastPortrait) return;
    _lastPortrait = portrait;
    if (!_isMobilePlatform) return;
    if (portrait) {
      if (_overlay == _OverlayMode.none) {
        _rotatePaused = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _overlay == _OverlayMode.none) _pause();
        });
      }
    } else if (_rotatePaused) {
      _rotatePaused = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _overlay == _OverlayMode.pause) _resume();
      });
    }
  }

  @override
  void didUpdateWidget(covariant GameScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialHighScore > _highScore) {
      _highScore = widget.initialHighScore;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed &&
        _overlay == _OverlayMode.none &&
        _game.isReady &&
        !_game.isSimulationPaused) {
      _pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusNode.dispose();
    super.dispose();
  }

  void _beginRun() {
    _runId = ++_runCounter;
    _game = HarborBrawlGame(
      initialHighScore: _highScore,
      difficulty: widget.difficulty,
      sound: widget.audio,
      onVictory: (result) => _onFinished(result, true),
      onGameOver: (result) => _onFinished(result, false),
    );
    _overlay = _OverlayMode.none;
    _result = null;
    _heldKeys.clear();
    _game.input.clearHeld();
    _game.input.clearQueued();
    widget.audio.playMusic('bgm_battle.mp3', volume: 0.46);
    _requestFocusSoon();
  }

  void _requestFocusSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  void _onFinished(StageResult result, bool victory) {
    if (!mounted) return;
    _highScore = math.max(_highScore, result.highScore);
    widget.onStageFinished(result);
    _clearKeys();
    widget.audio.pauseMusic();
    setState(() {
      _result = result;
      _overlay = victory ? _OverlayMode.results : _OverlayMode.gameover;
    });
    _requestFocusSoon();
  }

  void _clearKeys() {
    _heldKeys.clear();
    _game.input.clearHeld();
    _game.input.clearQueued();
  }

  void _syncHeldKeys() {
    final input = _game.input;
    input.left = _heldKeys.any(_leftKeys.contains);
    input.right = _heldKeys.any(_rightKeys.contains);
    input.up = _heldKeys.any(_upKeys.contains);
    input.down = _heldKeys.any(_downKeys.contains);
    input.setGuard(_heldKeys.any(_guardKeys.contains));
  }

  bool _isMappedKey(LogicalKeyboardKey key) {
    return _leftKeys.contains(key) ||
        _rightKeys.contains(key) ||
        _upKeys.contains(key) ||
        _downKeys.contains(key) ||
        _attackKeys.contains(key) ||
        _jumpKeys.contains(key) ||
        _specialKeys.contains(key) ||
        _energyKeys.contains(key) ||
        _guardKeys.contains(key) ||
        _dashKeys.contains(key) ||
        _pauseKeys.contains(key);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (!_isMappedKey(key)) return KeyEventResult.ignored;

    if (_overlay != _OverlayMode.none) {
      if (event is KeyUpEvent) return KeyEventResult.handled;
      if (event is! KeyDownEvent) return KeyEventResult.handled;
      if (_overlay == _OverlayMode.pause) {
        if (_pauseKeys.contains(key)) _resume();
        if (key == LogicalKeyboardKey.keyR) _restart();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter ||
          key == LogicalKeyboardKey.space) {
        _restart();
      } else if (key == LogicalKeyboardKey.escape) {
        _quitToTitle();
      }
      return KeyEventResult.handled;
    }

    if (event is KeyUpEvent) {
      _heldKeys.remove(key);
      _syncHeldKeys();
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      return KeyEventResult.ignored;
    }

    if (_pauseKeys.contains(key)) {
      _pause();
      return KeyEventResult.handled;
    }
    if (!_game.isReady) return KeyEventResult.handled;

    final input = _game.input;
    if (_attackKeys.contains(key)) {
      input.queueAttack();
    } else if (_jumpKeys.contains(key)) {
      input.queueJump();
    } else if (_specialKeys.contains(key)) {
      input.queueSpecial();
    } else if (_energyKeys.contains(key)) {
      input.queueEnergy();
    } else if (_dashKeys.contains(key)) {
      input.queueDash();
    } else {
      if (_leftKeys.contains(key) && !_heldKeys.contains(key)) {
        input.registerDirectionTap(-1);
      } else if (_rightKeys.contains(key) && !_heldKeys.contains(key)) {
        input.registerDirectionTap(1);
      }
      _heldKeys.add(key);
      _syncHeldKeys();
    }
    return KeyEventResult.handled;
  }

  void _pause() {
    if (_overlay != _OverlayMode.none) return;
    _game.setPaused(true);
    _clearKeys();
    widget.audio.pauseMusic();
    setState(() => _overlay = _OverlayMode.pause);
  }

  void _resume() {
    if (_overlay != _OverlayMode.pause) return;
    _game.setPaused(false);
    widget.audio.resumeMusic();
    setState(() => _overlay = _OverlayMode.none);
    _requestFocusSoon();
  }

  void _restart() {
    _clearKeys();
    setState(_beginRun);
    if (_lastPortrait && _isMobilePlatform) {
      _rotatePaused = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _overlay == _OverlayMode.none) _pause();
      });
    }
  }

  void _quitToTitle() {
    _clearKeys();
    _rotatePaused = false;
    widget.onExitToTitle();
  }

  void _handleBack() {
    switch (_overlay) {
      case _OverlayMode.none:
        _pause();
      case _OverlayMode.pause:
        _resume();
      case _OverlayMode.results:
      case _OverlayMode.gameover:
        _quitToTitle();
    }
  }

  void _toggleTouch() {
    final next = !_showTouch;
    setState(() => _showTouch = next);
    widget.onToggleTouch(next);
  }

  @override
  Widget build(BuildContext context) {
    final gameInput = _game.input;
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: Material(
        color: Colors.black,
        child: StageBox(
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(
              width: 1280,
              height: 720,
              child: Focus(
                focusNode: _focusNode,
                autofocus: true,
                onKeyEvent: _onKey,
                onFocusChange: (hasFocus) {
                  if (!hasFocus) _clearKeys();
                },
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (event) {
                    if (event.kind == PointerDeviceKind.touch &&
                        !_showTouch &&
                        _overlay == _OverlayMode.none) {
                      setState(() => _showTouch = true);
                      widget.onToggleTouch(true);
                    }
                    _focusNode.requestFocus();
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      GameWidget(
                        key: ValueKey('game-$_runId'),
                        game: _game,
                        loadingBuilder: (context) => const _LoadingCard(),
                      ),
                      ValueListenableBuilder<HudData>(
                        valueListenable: _game.hud,
                        builder: (context, hud, _) {
                          final overlayOpen = _overlay != _OverlayMode.none;
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              RepaintBoundary(
                                child: GameHud(
                                  data: hud,
                                  highScore: _highScore,
                                  showTouchControls: _showTouch,
                                  onPause: _pause,
                                ),
                              ),
                              if (_showTouch && !overlayOpen)
                                RepaintBoundary(
                                  child: TouchControls(
                                    input: gameInput,
                                    specialReady: hud.specialReady,
                                    breakReady: hud.breakReady,
                                    plasmaReady: hud.plasmaReady,
                                  ),
                                ),
                              RepaintBoundary(
                                child: WaveBanner(
                                  title: hud.banner,
                                  subtitle: hud.bannerSub,
                                  token: hud.bannerToken,
                                ),
                              ),
                              RepaintBoundary(
                                child: FightCallout(token: hud.fightToken),
                              ),
                              RepaintBoundary(
                                child: SpecialCallout(token: hud.specialToken),
                              ),
                              RepaintBoundary(
                                child: FlashOverlay(token: hud.flashToken),
                              ),
                            ],
                          );
                        },
                      ),
                      const IgnorePointer(
                        child: RepaintBoundary(child: Scanlines(opacity: 0.05)),
                      ),
                      if (_overlay == _OverlayMode.pause)
                        PauseOverlay(
                          soundOn: widget.soundOn,
                          showTouchControls: _showTouch,
                          onResume: _resume,
                          onRestart: _restart,
                          onQuit: _quitToTitle,
                          onToggleSound: widget.onToggleSound,
                          onToggleTouch: _toggleTouch,
                        ),
                      if (_overlay == _OverlayMode.results && _result != null)
                        ResultsOverlay(
                          result: _result!,
                          onPlayAgain: _restart,
                          onTitle: _quitToTitle,
                        ),
                      if (_overlay == _OverlayMode.gameover && _result != null)
                        GameOverOverlay(
                          result: _result!,
                          wave: _game.waveIndex + 1,
                          waveCount: _game.hud.value.waveCount,
                          onRetry: _restart,
                          onTitle: _quitToTitle,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: ArcadeColors.ink,
      child: Center(
        child: Text(
          'LOADING HARBOR STREET...',
          style: arcadeLabel(12, color: ArcadeColors.gold, letterSpacing: 1.8),
        ),
      ),
    );
  }
}
