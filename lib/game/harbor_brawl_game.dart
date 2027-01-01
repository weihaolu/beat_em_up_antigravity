import 'dart:math' as math;

import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../services/audio_director.dart';
import 'combat_rules.dart';
import 'config.dart';
import 'enemy_ai.dart';
import 'entities.dart';
import 'hud_state.dart';
import 'input_buffer.dart';
import 'sprites.dart';
import 'vfx.dart';

typedef ResultCallback = void Function(StageResult result);

/// Complete 2.5D arcade beat-'em-up engine built on Flame.
class HarborBrawlGame extends FlameGame {
  HarborBrawlGame({
    required int initialHighScore,
    this.difficulty = Difficulty.hardcore,
    this.sound,
    this.onVictory,
    this.onGameOver,
  }) : _highScore = initialHighScore,
       hud = ValueNotifier<HudData>(HudData(difficulty: difficulty)) {
    _ai = EnemyAiDirector(_rng);
  }

  final Difficulty difficulty;
  final SoundService? sound;
  final ResultCallback? onVictory;
  final ResultCallback? onGameOver;

  final ValueNotifier<HudData> hud;
  final InputBuffer input = InputBuffer();

  late GameSprites sprites;
  late Fighter player;
  late final EnemyAiDirector _ai;

  final List<Fighter> enemies = [];
  final List<PickupItem> pickups = [];
  final List<PlasmaBolt> bolts = [];
  final List<ShockwaveHazard> shockwaves = [];
  final List<Vfx> _fxBack = [];
  final List<Vfx> _fxFront = [];

  final math.Random _rng = math.Random(1989);
  final ComboStyleTracker combo = ComboStyleTracker();
  final RageMeter rage = RageMeter();
  final PlasmaClip plasma = PlasmaClip();

  bool _simPaused = false;
  bool get isSimulationPaused => _simPaused;
  bool _ready = false;
  bool get isReady => _ready;
  double get cameraX => _camX;

  GamePhase phase = GamePhase.intro;
  int waveIndex = 0;
  bool awaitingAdvance = false;
  int lives = 3;
  int baseScore = 0;
  int defeated = 0;
  int damageTaken = 0;
  int parriesLanded = 0;
  int reflectionsLanded = 0;
  double playTime = 0;

  int _highScore;
  int get highScore => _highScore;

  double _introTimer = 2.2;
  bool _fightAnnounced = false;
  double _victoryTimer = 0;
  bool _victoryDone = false;
  bool _gameOverDone = false;

  double _activeArenaX = kCameraMinX;
  double _camX = kCameraMinX;
  double _camY = 360;
  double _camZoom = 1.0;

  double _shakeTime = 0;
  double _shakeDuration = 0.18;
  double _shakeMagnitude = 0;
  double _hitstopTime = 0;
  double _slowMoTime = 0;
  double _rebalanceTimer = 0;

  String _banner = '';
  String _bannerSub = '';
  double _bannerTimer = 0;
  int _bannerToken = 0;
  int _flashToken = 0;
  int _specialToken = 0;
  int _fightToken = 0;
  int _parryToken = 0;
  int _breakToken = 0;

  double _wallTime = 0;
  double _specialFxTimer = 0;
  double _bossEmberTimer = 0;
  double _lightningFlash = 0;

  static const Color _flame = Color(0xFFFF8A2B);
  static const Color _flameHot = Color(0xFFFFD34D);
  static const Color _flameRed = Color(0xFFFF4D2E);
  static const Color _cyan = Color(0xFF34A8FF);
  static const Color _cyanHot = Color(0xFF9AF7FF);
  static const Color _cyanCore = Color(0xFFEAFBFF);
  static const Color _enemyPlasma = Color(0xFFFF38B8);
  static const Color _enemyPlasmaHot = Color(0xFFFFA3E6);
  static const Color _gold = Color(0xFFFFDF5D);

  static const List<double> _hitFlashMatrix = [
    1.85, 0, 0, 0, 38,
    0, 1.85, 0, 0, 38,
    0, 0, 1.85, 0, 38,
    0, 0, 0, 1, 0,
  ];

  static const List<double> _enemyBoltMatrix = [
    0.35, 0.45, 0.95, 0, 35,
    0.05, 0.12, 0.25, 0, 0,
    0.25, 0.35, 0.85, 0, 25,
    0, 0, 0, 1, 0,
  ];

  static const List<double> _reflectedBoltMatrix = [
    0.65, 0.55, 0.45, 0, 40,
    0.35, 0.65, 0.40, 0, 28,
    0.05, 0.15, 0.20, 0, 0,
    0, 0, 0, 1, 0,
  ];

  // -------------------------------------------------------------------------
  // Lifecycle
  // -------------------------------------------------------------------------

  @override
  Future<void> onLoad() async {
    sprites = await GameSprites.load();
    camera.viewport = FixedResolutionViewport(
      resolution: Vector2(kViewWidth, kViewHeight),
    );
    camera.viewfinder.anchor = Anchor.center;
    await world.add(BackgroundLayer(this));
    await world.add(ActorsLayer(this));
    _beginRun();
    camera.viewfinder.position = Vector2(_camX, _camY);
    camera.viewfinder.zoom = 1.0;
    _ready = true;
  }

  void _beginRun() {
    player = Fighter.player(x: kPlayerStartX, y: kPlayerStartY);
    enemies.clear();
    pickups.clear();
    bolts.clear();
    shockwaves.clear();
    _fxBack.clear();
    _fxFront.clear();
    combo.reset();
    rage.reset();
    plasma.reset();

    phase = GamePhase.intro;
    waveIndex = 0;
    awaitingAdvance = false;
    lives = 3;
    baseScore = 0;
    defeated = 0;
    damageTaken = 0;
    parriesLanded = 0;
    reflectionsLanded = 0;
    playTime = 0;

    _introTimer = 2.2;
    _fightAnnounced = false;
    _victoryTimer = 0;
    _victoryDone = false;
    _gameOverDone = false;
    _activeArenaX = kWaves[0].arenaX;
    _camX = kCameraMinX;
    _camY = 360;
    _camZoom = 1.0;
    _shakeTime = 0;
    _shakeMagnitude = 0;
    _hitstopTime = 0;
    _slowMoTime = 0;
    _specialFxTimer = 0;
    _bossEmberTimer = 0;
    _lightningFlash = 0;

    _setBanner('STAGE 1', 'HARBOR GATE · ${difficulty.label}', 1.65);
    _spawnWaveEnemies(kWaves[0]);
    _syncHud();
  }

  void setPaused(bool value) {
    _simPaused = value;
    input.clearQueued();
    if (value) input.clearHeld();
  }

  void _setBanner(String text, String sub, double seconds) {
    _banner = text;
    _bannerSub = text.isEmpty ? '' : sub;
    _bannerTimer = text.isEmpty ? 0 : seconds;
    _bannerToken++;
  }

  void _clearBanner() {
    if (_banner.isEmpty && _bannerSub.isEmpty) return;
    _banner = '';
    _bannerSub = '';
    _bannerTimer = 0;
  }

  void _sfx(String file, {double volume = 1.0}) {
    sound?.sfx(file, volume: volume);
  }

  void _addScore(int rawPoints) {
    final scaled =
        (rawPoints * difficulty.scoreMultiplier * combo.grade.multiplier)
            .round();
    baseScore += scaled;
  }

  // -------------------------------------------------------------------------
  // Main update loop
  // -------------------------------------------------------------------------

  @override
  void update(double dt) {
    if (!_ready) return;
    super.update(dt);
    if (_simPaused) return;
    final rawStep = dt.clamp(0.0, 0.05).toDouble();
    _wallTime += rawStep;
    if (_lightningFlash > 0) {
      _lightningFlash = math.max(0, _lightningFlash - rawStep * 2.4);
    }

    // Impact freeze-frames: camera shake still rattles, inputs stay buffered!
    if (_hitstopTime > 0) {
      _hitstopTime = math.max(0, _hitstopTime - rawStep);
      _updateCamera(rawStep);
      return;
    }

    double step = rawStep;
    if (_slowMoTime > 0) {
      _slowMoTime = math.max(0, _slowMoTime - rawStep);
      step = rawStep * 0.30;
    }

    if (_bannerTimer > 0) {
      _bannerTimer -= rawStep;
      if (_bannerTimer <= 0) _clearBanner();
    }

    switch (phase) {
      case GamePhase.intro:
        _updateIntro(step);
      case GamePhase.active:
        _updateActive(step);
      case GamePhase.victory:
      case GamePhase.gameOver:
        player.tickTrailingHp(step);
        _updateFx(step);
        _updateCamera(rawStep);
    }
    _syncHud();
  }

  void _updateIntro(double step) {
    input.clearQueued();
    player.animTime += step;
    for (final enemy in enemies) {
      enemy.animTime += step;
      if (enemy.hitFlash > 0) {
        enemy.hitFlash = math.max(0, enemy.hitFlash - step);
      }
    }
    _updateFx(step);
    _introTimer -= step;
    if (!_fightAnnounced && _introTimer <= 0.62) {
      _fightAnnounced = true;
      _fightToken++;
      _sfx('start.wav', volume: 0.85);
    }
    if (_introTimer <= 0) {
      phase = GamePhase.active;
      _introTimer = 0;
    }
    _updateCamera(step);
  }

  void _updateActive(double step) {
    playTime += step;
    combo.tick(step);
    plasma.tick(step);
    input.tick(step);
    player.tickTrailingHp(step);
    for (final e in enemies) {
      e.tickTrailingHp(step);
    }

    _updatePlayer(step);
    _updateEnemies(step);
    _updateBolts(step);
    _updateShockwaves(step);
    _updateBowlingCollisions();
    _separateFighters();
    _updatePickups(step);
    _updateWaves(step);
    _updateBossAtmosphere(step);
    _updateFx(step);
    _updateCamera(step);
  }

  void _updateFx(double step) {
    for (final fx in _fxBack) {
      fx.update(step);
    }
    for (final fx in _fxFront) {
      fx.update(step);
    }
    _fxBack.removeWhere((fx) => fx.isDone);
    _fxFront.removeWhere((fx) => fx.isDone);
  }

  // -------------------------------------------------------------------------
  // Camera & Hitstop
  // -------------------------------------------------------------------------

  void _updateCamera(double step) {
    double target;
    if (phase == GamePhase.intro) {
      target = kCameraMinX;
    } else if (awaitingAdvance || _victoryTimer > 0) {
      final lead = player.facing * 52.0;
      target = (player.x + lead).clamp(kCameraMinX, kCameraMaxX).toDouble();
    } else {
      target = _activeArenaX.clamp(kCameraMinX, kCameraMaxX).toDouble();
    }
    final blend = 1 - math.exp(-5.8 * step);
    _camX += (target - _camX) * blend;
    _camY = 360;

    final targetZoom = _slowMoTime > 0 ? 1.065 : 1.0;
    _camZoom += (targetZoom - _camZoom) * (1 - math.exp(-8 * step));
    camera.viewfinder.zoom = _camZoom;

    double sx = 0;
    double sy = 0;
    if (_shakeTime > 0) {
      _shakeTime = math.max(0, _shakeTime - step);
      final k = _shakeTime <= 0
          ? 0.0
          : _shakeMagnitude * (_shakeTime / _shakeDuration);
      sx = (_rng.nextDouble() * 2 - 1) * k;
      sy = (_rng.nextDouble() * 2 - 1) * k * 0.72;
    }
    camera.viewfinder.position = Vector2(_camX + sx, _camY + sy);
  }

  void _shake(double magnitude, {double duration = 0.18}) {
    if (magnitude <= 0) return;
    if (_shakeTime <= 0 || magnitude >= _shakeMagnitude) {
      _shakeMagnitude = magnitude;
      _shakeDuration = duration;
      _shakeTime = duration;
    }
  }

  void _hitstop(double seconds) {
    if (seconds > _hitstopTime) _hitstopTime = seconds;
  }

  double _clampToView(double x, double margin) {
    final lo = math.max(margin, _camX - kViewWidth / 2 + margin);
    final hi = math.min(kWorldWidth - margin, _camX + kViewWidth / 2 - margin);
    if (lo >= hi) return (lo + hi) / 2;
    return x.clamp(lo, hi).toDouble();
  }

  // -------------------------------------------------------------------------
  // Wave director
  // -------------------------------------------------------------------------

  void _spawnWaveEnemies(WaveDef wave) {
    for (var i = 0; i < wave.spawns.length; i++) {
      final spawn = wave.spawns[i];
      _spawnSingleEnemy(
        spawn.kind,
        spawn.x,
        spawn.y,
        side: i.isEven ? 1 : -1,
        drop: spawn.drop,
        delayIndex: i,
        firstWave: wave.index == 0,
      );
    }
  }

  Fighter _spawnSingleEnemy(
    EnemyKind kind,
    double x,
    double y, {
    required int side,
    PickupKind? drop,
    int delayIndex = 0,
    bool firstWave = false,
  }) {
    final def = EnemyDefs.of(kind);
    final enemy = Fighter.enemy(
      def: def,
      x: x.clamp(60.0, kWorldWidth - 60.0).toDouble(),
      y: y.clamp(kLaneTop, kLaneBottom).toDouble(),
      side: side,
      laneOffset: def.isBoss
          ? (delayIndex.isEven ? -8.0 : 8.0)
          : (_rng.nextDouble() * 2 - 1) *
                (kind == EnemyKind.bruiser ? 16 : 26),
      hpScale: difficulty.enemyHpScale,
      spawnDrop: drop,
    );
    enemy.aiCooldown =
        0.75 +
        delayIndex * 0.18 +
        _rng.nextDouble() * 0.4 +
        (firstWave ? 0 : 0.32);
    enemy.strafePhase = _rng.nextDouble() * math.pi * 2;
    enemy.animTime = _rng.nextDouble() * 3;
    enemy.facing = player.x >= enemy.x ? 1 : -1;
    enemies.add(enemy);
    _fxBack.add(
      GroundRingVfx(
        x: enemy.x,
        y: enemy.y,
        startRadius: 10,
        endRadius: 58 * enemy.size,
        color: def.barColor,
        thickness: 4,
        life: 0.48,
      ),
    );
    _spawnDust(enemy.x, enemy.y, 4);
    return enemy;
  }

  void _startWave(int index) {
    waveIndex = index;
    final wave = kWaves[index];
    awaitingAdvance = false;
    _activeArenaX = wave.arenaX;
    _setBanner(
      wave.banner,
      wave.isBoss
          ? '${wave.subtitle} · ${EnemyDefs.kingpin.intro}'
          : wave.subtitle,
      1.7,
    );
    _spawnWaveEnemies(wave);
    if (wave.isBoss) {
      _sfx('boss.wav', volume: 0.92);
      _shake(7, duration: 0.38);
      _lightningFlash = 0.85;
    }
  }

  void _updateWaves(double step) {
    if (_victoryTimer > 0) {
      _victoryTimer -= step;
      if (_victoryTimer <= 0) _finishVictory();
      return;
    }
    if (!awaitingAdvance) {
      final anyAlive = enemies.any((e) => e.hp > 0);
      if (!anyAlive) {
        final wave = kWaves[waveIndex];
        if (wave.isBoss) {
          _victoryTimer = 1.9;
          _setBanner('STAGE CLEAR', 'HARBOR STREET IS FREE', 1.9);
          _shake(6, duration: 0.32);
        } else {
          awaitingAdvance = true;
          _clearBanner();
          _sfx('select.wav', volume: 0.45);
        }
      }
    }
    if (awaitingAdvance &&
        waveIndex + 1 < kWaves.length &&
        player.x >= kWaves[waveIndex + 1].triggerX) {
      _startWave(waveIndex + 1);
    }
  }

  // -------------------------------------------------------------------------
  // Player state machine (100% manual directional aiming — never auto-faces)
  // -------------------------------------------------------------------------

  void _faceForAttack() {
    final ax = input.axisX;
    if (ax.abs() > 0.15) {
      player.facing = ax > 0 ? 1 : -1;
    }
  }

  void _updatePlayer(double step) {
    final p = player;
    p.animTime += step;
    p.stateTime += step;
    if (p.hitFlash > 0) p.hitFlash = math.max(0, p.hitFlash - step);
    if (p.invuln > 0) p.invuln = math.max(0, p.invuln - step);
    if (p.parryWindowTimer > 0) {
      p.parryWindowTimer = math.max(0, p.parryWindowTimer - step);
    }
    if (p.guardHitTimer > 0) {
      p.guardHitTimer = math.max(0, p.guardHitTimer - step);
    }
    if (p.dashCooldown > 0) {
      p.dashCooldown = math.max(0, p.dashCooldown - step);
    }

    final ax = input.axisX;
    final ay = input.axisY;

    // Activate fresh Perfect Parry / Counter window whenever guard is freshly
    // tapped from an actionable ground state.
    if (input.parryJustPressed &&
        (p.state == FighterState.idle ||
            p.state == FighterState.walk ||
            p.state == FighterState.run ||
            p.state == FighterState.guard ||
            p.state == FighterState.attack)) {
      input.consumeParryTap();
      p.parryWindowTimer = difficulty.parryWindow;
      p.guardHitTimer = 0;
      p.setState(FighterState.guard);
      p.vx = 0;
      p.vy = 0;
      if (ax.abs() > 0.15) {
        p.facing = ax > 0 ? 1 : -1;
      }
    }

    switch (p.state) {
      case FighterState.idle:
      case FighterState.walk:
        if (input.guardHeld) {
          p.setState(FighterState.guard);
          p.vx = 0;
          p.vy = 0;
          return;
        }
        if (p.dashCooldown <= 0 && input.consumeDash()) {
          _startPlayerDash(ax);
          return;
        }
        final runDir = input.consumeRun();
        if (runDir != 0) {
          _startPlayerRun(runDir);
          return;
        }
        _updatePlayerGround(p, step, ax, ay);
        if (input.consumeSpecial()) {
          _startSpecial();
        } else if (input.consumeJump()) {
          _startPlayerJump();
        } else if (input.consumeAttack()) {
          _faceForAttack();
          _startPlayerAttack(0);
        } else if (input.consumeEnergy()) {
          _startPlasmaVolley();
        }

      case FighterState.run:
        _updatePlayerRun(p, step, ax, ay);

      case FighterState.guard:
        if (ax.abs() > 0.35 && p.guardHitTimer <= 0) {
          p.facing = ax > 0 ? 1 : -1;
        }
        p.x = _clampToView(p.x + p.vx * step, 42);
        p.vx *= math.exp(-10 * step);
        if (p.dashCooldown <= 0 && input.consumeDash()) {
          _startPlayerDash(ax);
          return;
        }
        if (input.consumeSpecial()) {
          _startSpecial();
          return;
        }
        if (input.consumeJump()) {
          _startPlayerJump();
          return;
        }
        if (input.consumeAttack()) {
          _faceForAttack();
          _startPlayerAttack(0);
          return;
        }
        if (!input.guardHeld &&
            p.parryWindowTimer <= 0 &&
            p.guardHitTimer <= 0) {
          final runDir = input.consumeRun();
          if (runDir != 0) {
            _startPlayerRun(runDir);
          } else {
            p.setState(FighterState.idle);
          }
        }

      case FighterState.counter:
        _updatePlayerCounter(p, step);

      case FighterState.dash:
        _updatePlayerDash(p, step, ay);

      case FighterState.jump:
        _updatePlayerJump(p, step, ax, ay);

      case FighterState.attack:
        _updatePlayerAttack(p, step);

      case FighterState.special:
        _updatePlayerSpecial(p, step);

      case FighterState.energy:
        _updatePlayerEnergy(p, step);

      case FighterState.hurt:
        // Emergency BLITZ BREAK: spend 50% RAGE while stunned to blast foes away!
        if (rage.canBreak && input.consumeSpecial()) {
          _triggerBlitzBreak();
          return;
        }
        p.x += p.vx * step;
        p.vx *= math.exp(-8.2 * step);
        p.x = _clampToView(p.x, 42);
        p.y = p.y.clamp(kLaneTop, kLaneBottom).toDouble();
        if (p.stateTime >= p.hurtTimer) {
          p.setState(FighterState.idle);
        }

      case FighterState.down:
        _updatePlayerDown(p, step);

      case FighterState.windup:
      case FighterState.bossLeap:
      case FighterState.stunned:
        break;
    }
  }

  void _updatePlayerGround(Fighter f, double step, double ax, double ay) {
    final moving = ax.abs() > 0.05 || ay.abs() > 0.05;
    if (ax.abs() > 0.05) f.facing = ax > 0 ? 1 : -1;
    if (moving) {
      final length = math.sqrt(ax * ax + ay * ay);
      final norm = math.max(1.0, length);
      f.x += ax / norm * kPlayerSpeedX * step;
      f.y += ay / norm * kPlayerSpeedY * step;
      if (f.state != FighterState.walk) {
        f.setState(FighterState.walk);
        f.walkTime = 0;
      }
      f.walkTime += step;
    } else {
      if (f.state != FighterState.idle) f.setState(FighterState.idle);
    }
    f.x = _clampToView(f.x, 42);
    f.y = f.y.clamp(kLaneTop, kLaneBottom).toDouble();
    f.z = 0;
    f.vz = 0;
  }

  void _startPlayerRun(int dir) {
    final p = player;
    final normDir = dir > 0 ? 1 : -1;
    p.facing = normDir;
    p.runDir = normDir;
    p.setState(FighterState.run);
    p.runTime = 0;
    p.runDustTimer = 0.08;
    p.runGraceTimer = kRunGraceDuration;
    p.vx = 0;
    p.vy = 0;
    p.z = 0;
    p.vz = 0;
    _spawnDust(p.x - normDir * 14, p.y, 3);
    _sfx('whoosh.wav', volume: 0.24);
  }

  void _updatePlayerRun(Fighter p, double step, double ax, double ay) {
    if (input.guardHeld) {
      p.setState(FighterState.guard);
      p.vx = 0;
      p.vy = 0;
      return;
    }
    if (p.dashCooldown <= 0 && input.consumeDash()) {
      _startPlayerDash(ax.abs() > 0.1 ? ax : p.runDir.toDouble());
      return;
    }
    if (input.consumeSpecial()) {
      _startSpecial();
      return;
    }
    if (input.consumeJump()) {
      _startPlayerJump(fromRun: true);
      return;
    }
    if (input.consumeAttack()) {
      p.facing = p.runDir;
      _startPlayerAttack(0, customSpec: kDashBlitzAttack);
      return;
    }
    if (input.consumeEnergy()) {
      _startPlasmaVolley();
      return;
    }

    final reverseRun = input.consumeRun();
    if (reverseRun != 0 && reverseRun != p.runDir) {
      _startPlayerRun(reverseRun);
      return;
    }

    if (p.runGraceTimer > 0) {
      p.runGraceTimer = math.max(0, p.runGraceTimer - step);
    }

    final holdingRunDir =
        (p.runDir > 0 && ax > 0.12) || (p.runDir < 0 && ax < -0.12);
    final reversing =
        (p.runDir > 0 && ax < -0.12) || (p.runDir < 0 && ax > 0.12);
    if (reversing || (!holdingRunDir && p.runGraceTimer <= 0)) {
      if (p.runTime >= 0.22) {
        _spawnDust(p.x + p.runDir * 10, p.y, 2);
      }
      if (ax.abs() > 0.05 || ay.abs() > 0.05) {
        _updatePlayerGround(p, step, ax, ay);
      } else {
        p.setState(FighterState.idle);
      }
      return;
    }

    p.facing = p.runDir;
    p.x = _clampToView(p.x + p.runDir * kPlayerRunSpeedX * step, 42);
    p.y = (p.y + ay * kPlayerRunSpeedY * step)
        .clamp(kLaneTop, kLaneBottom)
        .toDouble();
    p.z = 0;
    p.vz = 0;
    p.runTime += step;

    p.runDustTimer -= step;
    if (p.runDustTimer <= 0) {
      p.runDustTimer = 0.19;
      _spawnDust(p.x - p.runDir * 16, p.y, 1);
    }
  }

  void _startPlayerDash(double ax) {
    final p = player;
    final dir = input.dashDirectionHint != 0
        ? input.dashDirectionHint
        : (ax.abs() > 0.15 ? (ax > 0 ? 1 : -1) : p.facing);
    p.facing = dir;
    p.setState(FighterState.dash);
    p.vx = dir * kDashSpeed;
    p.invuln = math.max(p.invuln, kDashInvuln);
    p.dashCooldown = kDashCooldown;
    p.afterimageTimer = 0;
    _spawnDust(p.x, p.y, 4);
    _sfx('whoosh.wav', volume: 0.42);
  }

  void _updatePlayerDash(Fighter p, double step, double ay) {
    p.x = _clampToView(p.x + p.vx * step, 42);
    p.y = (p.y + ay * kPlayerSpeedY * 0.65 * step)
        .clamp(kLaneTop, kLaneBottom)
        .toDouble();
    p.vx *= math.exp(-3.4 * step);

    p.afterimageTimer -= step;
    if (p.afterimageTimer <= 0) {
      p.afterimageTimer = 0.055;
      _fxBack.add(
        AfterimageVfx(
          sprite: sprites.runFrames[6],
          x: p.x,
          y: p.y,
          z: 0,
          facing: p.facing,
          figureHeight: GameSprites.runFigureHeight,
          sourceWidth: GameSprites.runWidth,
          sourceHeight: GameSprites.runHeight,
          color: _cyanHot,
          alphaScale: 0.42,
          life: 0.22,
        ),
      );
    }

    // Pressing PUNCH mid-dash launches the shoulder BLITZ attack!
    if (input.consumeAttack()) {
      _startPlayerAttack(0, customSpec: kDashBlitzAttack);
      return;
    }
    if (input.consumeJump()) {
      _startPlayerJump();
      return;
    }
    if (p.stateTime >= kDashDuration) {
      p.vx = 0;
      p.setState(FighterState.idle);
    }
  }

  void _startPlayerAttack(int stepIndex, {AttackSpec? customSpec}) {
    final p = player;
    p.setState(FighterState.attack);
    p.attackStep = stepIndex;
    if (customSpec != null) {
      p.activeAttackSpec = customSpec;
    } else if (stepIndex == kAttackChain.length - 1 && input.axisY < -0.38) {
      // Holding UP on the 4th combo hit unleashes the SKYWARD Rising Uppercut!
      p.activeAttackSpec = kUppercutFinisher;
    } else {
      p.activeAttackSpec = kAttackChain[stepIndex];
    }
    p.attackHitDone = false;
    p.comboQueued = false;
    p.airAttackUsed = false;
    p.airAttackTimer = -1;
    p.z = 0;
    p.vz = 0;
    p.vx = 0;
    p.vy = 0;
  }

  void _updatePlayerAttack(Fighter p, double step) {
    final spec = p.activeAttackSpec ?? kAttackChain[p.attackStep];

    // Allow dash-canceling or jump-canceling after an attack's active frame!
    if (p.attackHitDone) {
      if (p.dashCooldown <= 0 && input.consumeDash()) {
        _startPlayerDash(input.axisX);
        return;
      }
      if (input.consumeJump()) {
        _startPlayerJump();
        return;
      }
      if (input.consumeSpecial() && rage.isFull) {
        _startSpecial();
        return;
      }
    }

    if (!p.attackHitDone && p.stateTime >= spec.activeAt) {
      p.attackHitDone = true;
      final prevX = p.x;
      p.x = _clampToView(p.x + p.facing * spec.lunge, 42);

      final depth = depthScaleAt(p.y);
      final heavyArc = spec.knockdown || spec.damage >= 18;
      final isUpper = spec.tag == 'left_uppercut' || spec.tag == 'uppercut';
      final isSkyward = spec.tag == 'uppercut';
      final isSwing = spec.tag == 'right_swing' || spec.tag == 'blitz';
      _sfx('whoosh.wav', volume: (isUpper || isSwing) ? 0.52 : 0.36);

      if (isUpper || isSwing) {
        _spawnDust(prevX - p.facing * 12, p.y, isUpper ? 3 : 2);
      }
      if (isUpper) {
        // Crisp 85ms speed-ghost of the mid-arc launch frame sells explosive upward snap.
        _fxBack.add(
          AfterimageVfx(
            sprite: sprites.uppercutFrames[2],
            x: prevX + p.facing * (spec.lunge * 0.35),
            y: p.y,
            z: p.z,
            facing: p.facing,
            figureHeight: GameSprites.punchFigureHeight,
            color: _gold,
            sourceWidth: GameSprites.actionWidth,
            sourceHeight: GameSprites.uppercutHeight,
            life: 0.085,
            alphaScale: 0.44,
          ),
        );
      }
      _fxFront.add(
        SwingArcVfx(
          x: p.x + p.facing * (isSwing ? 38 : (isUpper ? 34 : 26)),
          y: p.y - (isSkyward ? 126 : (isUpper ? 116 : 108)) * depth,
          facing: p.facing,
          radius: isSwing ? 82 : (isSkyward ? 76 : (isUpper ? 66 : 56)),
          color: isSwing
              ? _flameHot
              : (isUpper ? _gold : _cyanHot),
          thickness: isSwing ? 15 : (isUpper ? 16 : 10),
          startAngle: isUpper ? 0.95 : (isSwing ? -1.05 : -0.95),
          sweep: isUpper ? -1.85 : (isSwing ? 2.05 : 1.75),
          verticalScale: isUpper ? 1.05 : (isSwing ? 0.48 : 0.72),
          life: isUpper ? 0.13 : (heavyArc ? 0.17 : 0.13),
        ),
      );

      final landed = _playerStrike(
        moveTag: spec.tag,
        reach: spec.reach,
        depthTolerance: 36,
        damage: spec.damage,
        launchVx: spec.launchVx,
        launchVz: spec.launchVz,
        knockdown: spec.knockdown,
        bowlsEnemies: spec.bowlsEnemies,
        word: spec.word,
        shake: spec.shake,
        rageGain: spec.rageGain,
        hitstop: spec.hitstop,
      );
      // Melee finishers & blitz attacks recharge +1 Plasma Orb immediately!
      if (landed && spec.knockdown) {
        plasma.grant(1);
      }
    }

    if (p.stateTime > 0.05 && input.consumeAttack()) {
      p.comboQueued = true;
    }

    final isChainAttack =
        p.activeAttackSpec == null ||
        (p.activeAttackSpec != kDashBlitzAttack);
    final chainTime = spec.chainAt ?? spec.duration;
    // Seamless pose-to-pose handoff: chain Right Punch (punch_05) directly
    // into Left Uppercut (uppercut_00), and Left Uppercut (uppercut_05)
    // directly into Right Swing (swing_00) without snapping back to idle!
    if (isChainAttack &&
        p.comboQueued &&
        p.attackStep < kAttackChain.length - 1 &&
        p.stateTime >= chainTime) {
      _faceForAttack();
      _startPlayerAttack(p.attackStep + 1);
      return;
    }

    if (p.stateTime >= spec.duration) {
      p.setState(FighterState.idle);
      p.attackStep = 0;
      p.activeAttackSpec = null;
      p.comboQueued = false;
      p.attackHitDone = false;
    }
  }

  void _startPlayerJump({bool fromRun = false}) {
    final p = player;
    p.setState(FighterState.jump);
    p.vz = kJumpVelocity;
    p.z = 0.01;
    p.vx = 0;
    p.vy = 0;
    p.runningJump = fromRun;
    p.airAttackUsed = false;
    p.airAttackHitDone = false;
    p.airAttackTimer = -1;
    p.landing = false;
    p.landTimer = 0;
    _spawnDust(p.x, p.y, 3);
    _sfx('jump.wav', volume: 0.5);
  }

  void _updatePlayerJump(Fighter p, double step, double ax, double ay) {
    if (p.landing) {
      p.z = 0;
      p.vz = 0;
      if (input.consumeAttack()) {
        p.landing = false;
        p.landTimer = 0;
        _faceForAttack();
        _startPlayerAttack(0);
        return;
      }
      if (p.dashCooldown <= 0 && input.consumeDash()) {
        p.landing = false;
        p.landTimer = 0;
        _startPlayerDash(ax);
        return;
      }
      final runDir = input.consumeRun();
      if (runDir != 0) {
        p.landing = false;
        p.landTimer = 0;
        _startPlayerRun(runDir);
        return;
      }
      p.landTimer -= step;
      if (p.landTimer <= 0) {
        p.landing = false;
        p.landTimer = 0;
        p.setState(FighterState.idle);
      }
      return;
    }

    if (ax.abs() > 0.05) p.facing = ax > 0 ? 1 : -1;
    final length = math.sqrt(ax * ax + ay * ay);
    final norm = math.max(1.0, length);
    final airSpeedX = p.runningJump ? kAirRunControlSpeed : kAirControlSpeed;
    p.x += ax / norm * airSpeedX * step;
    p.y += ay / norm * kPlayerSpeedY * 0.9 * step;
    p.x = _clampToView(p.x, 42);
    p.y = p.y.clamp(kLaneTop, kLaneBottom).toDouble();

    p.vz -= kGravity * step;
    p.z += p.vz * step;

    if (!p.airAttackUsed && input.consumeAttack()) {
      p.airAttackUsed = true;
      p.airAttackHitDone = false;
      p.airAttackTimer = 0;
      _sfx('whoosh.wav', volume: 0.36);
    }
    if (p.airAttackTimer >= 0) {
      p.airAttackTimer += step;
      if (!p.airAttackHitDone && p.airAttackTimer >= kAirAttackActiveAt) {
        p.airAttackHitDone = true;
        final depth = depthScaleAt(p.y);
        _fxFront.add(
          SwingArcVfx(
            x: p.x + p.facing * 34,
            y: p.y - p.z - 82 * depth,
            facing: p.facing,
            radius: 74,
            color: _flameHot,
            thickness: 14,
            startAngle: -0.45,
            sweep: 1.25,
            verticalScale: 0.64,
            life: 0.16,
          ),
        );
        _playerStrike(
          moveTag: 'jump_kick',
          reach: kAirAttackReach,
          depthTolerance: 44,
          damage: kAirAttackDamage,
          launchVx: 305,
          launchVz: 245,
          knockdown: true,
          bowlsEnemies: false,
          word: 'KICK!',
          shake: 8.5,
          rageGain: 7,
          hitstop: 0.048,
        );
      }
    }

    if (p.z <= 0 && p.vz < 0) {
      p.z = 0;
      p.vz = 0;
      p.runningJump = false;
      p.airAttackUsed = false;
      p.airAttackHitDone = false;
      p.airAttackTimer = -1;
      p.landing = true;
      p.landTimer = kJumpLandingTime;
      _spawnDust(p.x, p.y, 4);
      _sfx('land.wav', volume: 0.45);
    }
  }

  // -------------------------------------------------------------------------
  // Specials: FLAME FLUTTER (100% Rage), BLITZ BREAK (50% Rage), PLASMA VOLLEY
  // -------------------------------------------------------------------------

  void _startSpecial() {
    final p = player;
    if (!rage.consumeFull()) {
      _sfx('move.wav', volume: 0.45);
      return;
    }
    p.setState(FighterState.special);
    p.attackStep = 0;
    p.activeAttackSpec = null;
    p.comboQueued = false;
    p.attackHitDone = false;
    p.specialTicksDone = 0;
    p.airAttackUsed = false;
    p.airAttackTimer = -1;
    p.z = 0;
    p.vz = 0;
    p.vx = 0;
    p.vy = 0;

    _specialToken++;
    _flashToken++;
    _specialFxTimer = 0;
    _shake(8, duration: 0.35);
    _sfx('special.wav', volume: 0.95);
    _fxBack.add(
      GroundRingVfx(
        x: p.x,
        y: p.y,
        startRadius: 24,
        endRadius: 210,
        color: _flame,
        thickness: 8,
        life: 0.58,
      ),
    );
    _fxFront.add(
      AirRingVfx(
        x: p.x,
        y: p.y - 96,
        startRadius: 20,
        endRadius: 145,
        color: _flameHot,
        thickness: 6,
        life: 0.34,
      ),
    );
    _spawnSpecialFlames(p, 12);
    _spawnSpecialAfterimage(p);
  }

  void _updatePlayerSpecial(Fighter p, double step) {
    while (p.specialTicksDone < kSpecialTicks &&
        p.stateTime >=
            kSpecialFirstTick + p.specialTicksDone * kSpecialTickGap) {
      final finalTick = p.specialTicksDone == kSpecialTicks - 1;
      p.specialTicksDone++;
      p.x = _clampToView(p.x + p.facing * 3.4, 42);
      _playerStrike(
        moveTag: 'flame_flutter',
        reach: kSpecialRadius,
        depthTolerance: kSpecialDepth,
        damage: kSpecialTickDamage,
        launchVx: finalTick ? 400 : -45, // Inward vortex pull until final boom!
        launchVz: finalTick ? 280 : 0,
        knockdown: finalTick,
        bowlsEnemies: finalTick,
        word: finalTick ? 'INFERNO!' : '',
        shake: finalTick ? 11 : 2.5,
        rageGain: 0,
        hitstop: 0,
        bothSides: true,
        special: true,
      );
      _spawnSpecialFlames(p, finalTick ? 12 : 3);
      _spawnSpecialAfterimage(p);
      if (finalTick) {
        _fxBack.add(
          GroundRingVfx(
            x: p.x,
            y: p.y,
            startRadius: 38,
            endRadius: 245,
            color: _flameRed,
            thickness: 9,
            life: 0.55,
          ),
        );
      }
    }
    _specialFxTimer -= step;
    if (_specialFxTimer <= 0) {
      _specialFxTimer = 0.05;
      _spawnSpecialAfterimage(p);
    }
    if (p.stateTime >= kSpecialDuration) {
      p.setState(FighterState.idle);
      p.invuln = math.max(p.invuln, 0.38);
    }
  }

  void _triggerBlitzBreak() {
    if (!rage.consumeBreak()) return;
    final p = player;
    p.setState(FighterState.idle);
    p.invuln = 0.65;
    p.vx = 0;
    p.vy = 0;
    p.hitFlash = 0;
    _breakToken++;
    _flashToken++;
    _sfx('special.wav', volume: 0.82);
    _shake(10, duration: 0.28);

    _fxBack.add(
      GroundRingVfx(
        x: p.x,
        y: p.y,
        startRadius: 22,
        endRadius: 195,
        color: _cyanHot,
        thickness: 8,
        life: 0.45,
      ),
    );
    _fxFront.add(ParryFlashVfx(x: p.x, y: p.y - 102));
    _comicWord('BREAK!', p.x, p.y - 172, heavy: true, special: true);

    for (final enemy in enemies) {
      if (enemy.hp <= 0 || enemy.state == FighterState.down) continue;
      if ((enemy.x - p.x).abs() <= kBlitzBreakRadius &&
          (enemy.y - p.y).abs() <= 64) {
        final dir = enemy.x >= p.x ? 1.0 : -1.0;
        _damageEnemy(
          enemy,
          kBlitzBreakDamage,
          dir,
          launchVx: 360,
          launchVz: 245,
          knockdown: true,
          bowlsEnemies: false,
          special: true,
          moveTag: 'blitz_break',
          word: '',
          shake: 6,
          rageGain: 0,
          hitstop: 0,
        );
      }
    }
  }

  void _startPlasmaVolley() {
    final p = player;
    if (!plasma.spend()) {
      _plasmaEmptyNotice();
      return;
    }
    _faceForAttack();
    p.energyFirstDir = p.facing;
    p.setState(FighterState.energy);
    p.attackStep = 0;
    p.activeAttackSpec = null;
    p.comboQueued = false;
    p.attackHitDone = false;
    p.airAttackUsed = false;
    p.airAttackTimer = -1;
    p.energyNextArm = 0;
    p.energyActiveArm = 0;
    p.energyPendingShots = 1;
    p.energyCycleTime = 0;
    p.energyHoldTime = 0;
    p.energyFiring = false;
    p.energyCycleFired = false;
    p.z = 0;
    p.vz = 0;
    p.vx = 0;
    p.vy = 0;
    _beginEnergyArmCycle(p);

    _fxBack.add(
      GroundRingVfx(
        x: p.x,
        y: p.y,
        startRadius: 16,
        endRadius: 92,
        color: _cyan,
        thickness: 5,
        life: 0.30,
      ),
    );
    _sfx('energy_charge.mp3', volume: 0.55);
  }

  double _lastPlasmaNotice = -10;

  void _plasmaEmptyNotice() {
    if (_wallTime - _lastPlasmaNotice < 0.45) return;
    _lastPlasmaNotice = _wallTime;
    _sfx('move.wav', volume: 0.4);
    _fxFront.add(
      FloatingTextVfx(
        x: player.x,
        y: player.y - 185,
        text: 'RECHARGING',
        color: _cyanHot,
        fontSize: 10,
        rise: 26,
        life: 0.55,
      ),
    );
  }

  void _beginEnergyArmCycle(Fighter p) {
    if (p.energyPendingShots <= 0) return;
    p.energyPendingShots -= 1;
    // Allow explicit manual left/right aiming between rapid shots (never auto-aim).
    final ax = input.axisX;
    if (ax.abs() > 0.35) {
      final manualDir = ax > 0 ? 1 : -1;
      p.facing = manualDir;
      p.energyFirstDir = manualDir;
    }
    p.energyActiveArm = p.energyNextArm;
    p.energyNextArm = 1 - p.energyActiveArm;
    p.energyCycleTime = 0;
    p.energyCycleFired = false;
    p.energyFiring = true;
    p.energyHoldTime = 0;
  }

  /// Jump / dash (and punch once the chain is resting) cancel the volley.
  /// Queued but unfired shots are refunded to the plasma clip.
  bool _tryEnergyCancel(Fighter p, {required bool resting}) {
    void refund() {
      if (p.energyPendingShots > 0) {
        plasma.grant(p.energyPendingShots);
        p.energyPendingShots = 0;
      }
      p.energyFiring = false;
    }

    if (p.dashCooldown <= 0 && input.consumeDash()) {
      refund();
      _startPlayerDash(input.axisX);
      return true;
    }
    final runDir = input.consumeRun();
    if (runDir != 0) {
      refund();
      _startPlayerRun(runDir);
      return true;
    }
    if (input.consumeJump()) {
      refund();
      _startPlayerJump();
      return true;
    }
    if (rage.isFull && input.specialQueued) {
      input.consumeSpecial();
      refund();
      _startSpecial();
      return true;
    }
    if (resting && input.consumeAttack()) {
      refund();
      _faceForAttack();
      _startPlayerAttack(0);
      return true;
    }
    if (resting && input.hasDirection) {
      refund();
      p.energyHoldTime = 0;
      p.setState(FighterState.idle);
      _updatePlayerGround(p, 0, input.axisX, input.axisY);
      return true;
    }
    return false;
  }

  void _updatePlayerEnergy(Fighter p, double step) {
    // Every press queues exactly one orb, paid for with one plasma pip.
    final presses = input.takeEnergyPresses();
    for (var i = 0; i < presses; i++) {
      if (p.energyPendingShots >= 6) break;
      if (plasma.spend()) {
        p.energyPendingShots++;
      } else {
        _plasmaEmptyNotice();
        break;
      }
    }

    if (!p.energyFiring) {
      if (p.energyPendingShots > 0) {
        // A press during the hold continues the chain with the other arm.
        _beginEnergyArmCycle(p);
      } else {
        if (_tryEnergyCancel(p, resting: true)) return;
        p.energyHoldTime += step;
        if (p.energyHoldTime + 1e-9 >= kEnergyHoldDuration) {
          p.energyHoldTime = 0;
          p.setState(FighterState.idle);
        }
        return;
      }
    }

    p.energyCycleTime += step;
    if (!p.energyCycleFired && p.energyCycleTime + 1e-9 >= kEnergyFireTime) {
      p.energyCycleFired = true;
      // Every orb travels in the direction ROCK faced when the chain began.
      _spawnPlayerBolt(p, p.energyActiveArm, p.energyFirstDir);
    }
    if (p.energyCycleFired && _tryEnergyCancel(p, resting: false)) return;

    if (p.energyCycleTime + 1e-9 >= kEnergyCycleDuration) {
      p.energyCycleTime -= kEnergyCycleDuration;
      if (p.energyPendingShots > 0) {
        // Straight into the other arm's charge; no idle or windup frame.
        _beginEnergyArmCycle(p);
      } else {
        p.energyFiring = false;
        p.energyHoldTime = 0;
      }
    }
  }

  void _spawnPlayerBolt(Fighter p, int armIndex, int dir) {
    final depth = depthScaleAt(p.y);
    // Spawn directly on the rendered palm burst of the active shooting arm.
    final forward = armIndex == 0
        ? kEnergySpawnLeftForward
        : kEnergySpawnRightForward;
    final z = kEnergySpawnHeight * depth;
    final startX = p.x + dir * forward * depth;
    bolts.add(
      PlasmaBolt(
        x: startX,
        y: p.y,
        z: z,
        facing: dir,
        vx: dir * kEnergyOrbLaunchSpeed,
        cruiseSpeed: kEnergyOrbSpeed,
        fromPlayer: true,
        damage: kEnergyDamage,
      ),
    );

    final muzzleY = p.y - z;
    _fxFront.add(
      AirRingVfx(
        x: startX,
        y: muzzleY,
        startRadius: 7,
        endRadius: 34,
        color: _cyanHot,
        thickness: 4,
        life: 0.19,
      ),
    );
    for (var i = 0; i < 5; i++) {
      final spread = (_rng.nextDouble() * 2 - 1) * 0.85;
      final speed = 150 + _rng.nextDouble() * 190;
      _fxFront.add(
        SparkVfx(
          x: startX,
          y: muzzleY,
          vx: dir * math.cos(spread) * speed,
          vy: math.sin(spread) * speed,
          color: i.isEven ? _cyanHot : _cyanCore,
          size: 3.3,
          gravity: 0,
          drag: 3.2,
          life: 0.22,
        ),
      );
    }
    _sfx('energy_blast.mp3', volume: 0.65);
  }

  void _spawnEnemyBolt(Fighter enemy, {double laneShift = 0}) {
    final y = (enemy.y + laneShift).clamp(kLaneTop, kLaneBottom).toDouble();
    final depth = depthScaleAt(y);
    final z = 106 * enemy.size * depth;
    final startX = enemy.x + enemy.facing * (44 * enemy.size);
    final dmg =
        ((enemy.isBoss ? 18 : 12) * difficulty.enemyDamageScale).round();
    bolts.add(
      PlasmaBolt(
        x: startX,
        y: y,
        z: z,
        facing: enemy.facing,
        vx: enemy.facing * (enemy.isBoss ? kEnemyOrbSpeed * 1.12 : kEnemyOrbSpeed),
        fromPlayer: false,
        damage: dmg,
      ),
    );
    _fxFront.add(
      AirRingVfx(
        x: startX,
        y: y - z,
        startRadius: 8,
        endRadius: 38,
        color: _enemyPlasmaHot,
        thickness: 4,
        life: 0.22,
      ),
    );
    _sfx('energy_enemy_blast.mp3', volume: 0.62);
  }

  void _reflectBolt(PlasmaBolt bolt, {required bool viaParry}) {
    bolt.fromPlayer = true;
    bolt.reflected = true;
    bolt.facing = player.facing != 0 ? player.facing : -bolt.facing;
    bolt.vx = bolt.facing * kEnergyOrbSpeed * 1.18;
    bolt.cruiseSpeed = kEnergyOrbSpeed * 1.18;
    bolt.damage = 30;
    bolt.age = 0;

    reflectionsLanded++;
    if (viaParry) {
      parriesLanded++;
      _parryToken++;
    }
    rage.gain(14);
    plasma.grant(1);
    combo.addBonusStyle(20);
    _addScore(300);

    _fxFront.add(ParryFlashVfx(x: bolt.x, y: bolt.y - bolt.z));
    _comicWord('REFLECT!', bolt.x, bolt.y - bolt.z - 42, special: true);
    _hitstop(0.055);
    _shake(7, duration: 0.2);
    _sfx('energy_reflect.mp3', volume: 0.85);
  }

  void _updateBolts(double step) {
    if (bolts.isEmpty) return;
    final p = player;
    for (final bolt in bolts) {
      if (bolt.consumed) {
        bolt.hitAge += step;
        continue;
      }
      bolt.age += step;
      final fromX = bolt.x;
      final speed = bolt.vx.abs();
      if (speed < bolt.cruiseSpeed) {
        const accel =
            (kEnergyOrbSpeed - kEnergyOrbLaunchSpeed) / kEnergyOrbAccelTime;
        bolt.vx =
            bolt.facing * math.min(bolt.cruiseSpeed, speed + accel * step);
      }
      bolt.x += bolt.vx * step;

      if (bolt.fromPlayer) {
        for (final enemy in enemies) {
          if (enemy.hp <= 0 || enemy.state == FighterState.down) continue;
          final depthGap = (enemy.y - bolt.y).abs();
          if (depthGap > kEnergyDepthTolerance + 8 * enemy.size) continue;
          final edge = kEnergyHitRadius + enemy.bodyRadius * 0.82;
          // Swept test: cover every pixel travelled this step so a close
          // enemy or a fast step can never be tunnelled through.
          if (enemy.x < math.min(fromX, bolt.x) - edge ||
              enemy.x > math.max(fromX, bolt.x) + edge) {
            continue;
          }

          bolt.consumed = true;
          bolt.hitAge = 0;
          _damageEnemy(
            enemy,
            bolt.damage,
            bolt.facing.toDouble(),
            launchVx: bolt.reflected ? 370 : 220,
            launchVz: bolt.reflected ? 250 : 0,
            knockdown: bolt.reflected,
            bowlsEnemies: bolt.reflected,
            special: false,
            energy: !bolt.reflected,
            moveTag: bolt.reflected ? 'reflect_bolt' : 'plasma_bolt',
            word: bolt.reflected ? 'ZAP!' : '',
            shake: bolt.reflected ? 9 : 2.5,
            rageGain: bolt.reflected ? 10 : 0,
            hitstop: bolt.reflected ? 0.045 : 0,
          );
          break;
        }
      } else {
        // Enemy bolt vs ROCK: can be jumped over, parried/reflected, or guarded!
        if (p.hp <= 0 ||
            p.state == FighterState.down ||
            p.state == FighterState.special ||
            p.z >= 58) {
          continue;
        }
        // Active extended punch/air-smash fist bats enemy plasma bolts back!
        final spec = p.activeAttackSpec ?? kAttackChain[p.attackStep];
        final fistActive =
            (p.state == FighterState.attack &&
                p.stateTime >= spec.activeAt &&
                p.stateTime <= spec.activeAt + 0.13) ||
            (p.state == FighterState.jump &&
                p.airAttackTimer >= kAirAttackActiveAt &&
                p.airAttackTimer <= kAirAttackActiveAt + 0.15);
        final relBoltX = (bolt.x - p.x) * p.facing;
        if (fistActive &&
            (p.y - bolt.y).abs() <= 46 &&
            relBoltX >= -20 &&
            relBoltX <= spec.reach + 32) {
          _reflectBolt(bolt, viaParry: false);
          continue;
        }

        if ((p.y - bolt.y).abs() > 34) continue;
        if ((p.x - bolt.x).abs() > kEnergyHitRadius + p.bodyRadius * 0.78) {
          continue;
        }

        if (p.parryWindowTimer > 0) {
          p.parryWindowTimer = 0;
          _reflectBolt(bolt, viaParry: true);
        } else {
          bolt.consumed = true;
          bolt.hitAge = 0;
          _damagePlayer(bolt.damage, bolt.x - bolt.facing * 20, false);
        }
      }
    }

    bolts.removeWhere(
      (b) =>
          (b.consumed && b.hitAge >= kEnergyOrbDissolveTime) ||
          (!b.consumed &&
              (b.age >= kEnergyOrbLife ||
                  (b.x - _camX).abs() > kViewWidth / 2 + 120 ||
                  b.x < -80 ||
                  b.x > kWorldWidth + 80)),
    );
  }

  void _updateShockwaves(double step) {
    if (shockwaves.isEmpty) return;
    final p = player;
    for (final wave in shockwaves) {
      wave.age += step;
      if (wave.hitPlayer || wave.isDone) continue;
      // Ground shockwaves miss an airborne player (jump to punish Big Malik!).
      if (p.z >= 28 ||
          p.hp <= 0 ||
          p.state == FighterState.down ||
          p.state == FighterState.special ||
          p.invuln > 0) {
        continue;
      }
      final dx = p.x - wave.x;
      final dy = (p.y - wave.y) / 0.38; // Match ground ellipse squash
      final dist = math.sqrt(dx * dx + dy * dy);
      final r = wave.currentRadius;
      if ((dist - r).abs() <= 24) {
        wave.hitPlayer = true;
        _damagePlayer(
          wave.damage,
          wave.x,
          true,
          defenseType: AttackDefenseType.dodgeOnly,
        );
      }
    }
    shockwaves.removeWhere((w) => w.isDone);
  }

  // -------------------------------------------------------------------------
  // Player damage, Guard, Perfect Parry / Counter, Perfect Dodge & Respawn
  // -------------------------------------------------------------------------

  void _triggerPerfectDodge(Fighter? attacker) {
    final p = player;
    if (attacker != null) {
      if (attacker.perfectDodgeAwarded) return;
      attacker.perfectDodgeAwarded = true;
    }
    rage.gain(kPerfectDodgeRageBonus);
    combo.addBonusStyle(18);
    _addScore(kPerfectDodgeScore);
    final depth = depthScaleAt(p.y);
    final fxY = p.y - p.z - 110 * depth;
    _fxFront.add(
      AirRingVfx(
        x: p.x,
        y: fxY,
        startRadius: 12,
        endRadius: 68,
        color: _cyanHot,
        thickness: 4.5,
        life: 0.24,
      ),
    );
    _fxFront.add(
      FloatingTextVfx(
        x: p.x,
        y: fxY - 46,
        text: 'PERFECT DODGE!',
        color: _gold,
        fontSize: 12,
        rise: 34,
        life: 0.72,
      ),
    );
    _sfx('whoosh.wav', volume: 0.55);
  }

  void _triggerPerfectParry({
    Fighter? attacker,
    required double impactX,
    AttackDefenseType defenseType = AttackDefenseType.normal,
  }) {
    final p = player;
    final isCounterOnly = defenseType == AttackDefenseType.counterOnly;
    p.parryWindowTimer = 0;
    p.guardHitTimer = 0;
    p.invuln = math.max(p.invuln, kCounterDuration + 0.14);
    parriesLanded++;
    _parryToken++;
    rage.gain(isCounterOnly ? kParryRageBonus + 6 : kParryRageBonus);
    plasma.grant(1);
    combo.addBonusStyle(isCounterOnly ? 32 : 24);
    _addScore(isCounterOnly ? 500 : 350);

    // Launch ROCK's dedicated Parry Deflect -> Explosive Counter animation!
    p.setState(FighterState.counter);
    p.counterHitDone = false;
    p.counterTarget = attacker;
    p.counterSourceType = defenseType;
    p.vx = 0;
    p.vy = 0;
    p.z = 0;
    p.vz = 0;
    if (attacker != null && (attacker.x - p.x).abs() > 4) {
      p.facing = attacker.x >= p.x ? 1 : -1;
    }

    final depth = depthScaleAt(p.y);
    final fxY = p.y - 110 * depth;
    _fxFront.add(ParryFlashVfx(x: impactX, y: fxY));
    _fxBack.add(
      GroundRingVfx(
        x: p.x,
        y: p.y,
        startRadius: 16,
        endRadius: isCounterOnly ? 175 : 145,
        color: isCounterOnly ? _gold : _cyanHot,
        thickness: 6,
        life: 0.38,
      ),
    );
    _comicWord(
      isCounterOnly ? 'COUNTER!' : 'PARRY!',
      p.x,
      fxY - 48,
      special: true,
    );
    _hitstop(isCounterOnly ? 0.080 : 0.068);
    _shake(isCounterOnly ? 8.5 : 7, duration: 0.24);
    _sfx('energy_reflect.mp3', volume: 0.82);

    if (attacker != null && attacker.hp > 0) {
      attacker.setState(FighterState.stunned);
      attacker.stunTimer = attacker.isBoss
          ? (isCounterOnly ? 1.15 : 0.85)
          : (isCounterOnly ? kCounterOnlyStunDuration : kParryStunDuration);
      attacker.vx = (attacker.x >= p.x ? 1 : -1) * 140.0;
      attacker.z = 0;
      attacker.vz = 0;
      attacker.struck = true;
      _fxFront.add(
        FloatingTextVfx(
          x: attacker.x,
          y: attacker.y - 196 * attacker.size,
          text: isCounterOnly ? 'COUNTERED!' : 'STAGGERED!',
          color: isCounterOnly ? _gold : _cyanHot,
          fontSize: 11,
          rise: 30,
          life: 0.80,
        ),
      );
    }
  }

  void _updatePlayerCounter(Fighter p, double step) {
    // Allow responsive combo follow-up after the counter strike lands!
    if (p.counterHitDone && p.stateTime >= kCounterActiveAt + 0.14) {
      if (input.consumeAttack()) {
        _faceForAttack();
        _startPlayerAttack(0);
        return;
      }
      if (p.dashCooldown <= 0 && input.consumeDash()) {
        _startPlayerDash(input.axisX);
        return;
      }
    }

    if (!p.counterHitDone && p.stateTime >= kCounterActiveAt) {
      p.counterHitDone = true;
      final isSpecialCounter =
          p.counterSourceType == AttackDefenseType.counterOnly;
      p.x = _clampToView(p.x + p.facing * 24, 42);
      final depth = depthScaleAt(p.y);
      _fxFront.add(
        SwingArcVfx(
          x: p.x + p.facing * 36,
          y: p.y - 108 * depth,
          facing: p.facing,
          radius: 82,
          color: isSpecialCounter ? _gold : _cyanHot,
          thickness: 15,
          startAngle: -0.95,
          sweep: 1.95,
          life: 0.18,
        ),
      );
      _sfx('hit_heavy.wav', volume: 0.88);

      // Connect the counter strike directly onto the staggered attacker while
      // preserving their stunned punish window if they survive!
      final primary = p.counterTarget;
      final counterDmg = isSpecialCounter
          ? kCounterSpecialDamage
          : kCounterDamage;
      if (primary != null &&
          primary.hp > 0 &&
          (primary.x - p.x).abs() <= 165 &&
          (primary.y - p.y).abs() <= 54) {
        final keepStun = primary.stunTimer;
        final wasStunned = primary.state == FighterState.stunned;
        final dir = primary.x >= p.x ? 1.0 : -1.0;
        _damageEnemy(
          primary,
          counterDmg,
          dir,
          launchVx: 145,
          launchVz: 0,
          knockdown: false,
          bowlsEnemies: false,
          special: false,
          moveTag: 'counter_strike',
          word: 'SMASH!',
          shake: 8,
          rageGain: 4,
          hitstop: 0.044,
        );
        if (primary.hp > 0 && wasStunned) {
          primary.setState(FighterState.stunned);
          primary.stunTimer = math.max(keepStun, 0.75);
          primary.vx = dir * 130.0;
        }
      }
      // Push back any other enemies crowding ROCK during the counter burst.
      for (final other in enemies) {
        if (other == primary || other.hp <= 0 || other.state == FighterState.down) {
          continue;
        }
        final relX = (other.x - p.x) * p.facing;
        if (relX >= -24 && relX <= 148 && (other.y - p.y).abs() <= 46) {
          _damageEnemy(
            other,
            (counterDmg * 0.65).round(),
            other.x >= p.x ? 1.0 : -1.0,
            launchVx: 260,
            launchVz: 180,
            knockdown: true,
            bowlsEnemies: false,
            special: false,
            moveTag: 'counter_splash',
            word: '',
            shake: 5,
            rageGain: 2,
            hitstop: 0,
          );
        }
      }
    }

    if (p.stateTime >= kCounterDuration) {
      p.counterTarget = null;
      p.counterHitDone = false;
      p.setState(FighterState.idle);
    }
  }

  void _damagePlayer(
    int rawDamage,
    double fromX,
    bool heavy, {
    Fighter? attacker,
    AttackDefenseType defenseType = AttackDefenseType.normal,
  }) {
    final p = player;
    if (phase != GamePhase.active) return;
    if (p.state == FighterState.special ||
        p.state == FighterState.counter ||
        p.state == FighterState.down ||
        p.hp <= 0) {
      return;
    }
    if (p.invuln > 0) {
      if (defenseType == AttackDefenseType.dodgeOnly &&
          p.state == FighterState.dash) {
        _triggerPerfectDodge(attacker);
      }
      return;
    }

    final dir = p.x >= fromX ? 1 : -1;
    final depth = depthScaleAt(p.y);
    final hitY = p.y - 112 * depth;

    // 0. Dodge-Only (CRIMSON UNBLOCKABLE): pierces BOTH Guard AND Parry!
    if (defenseType == AttackDefenseType.dodgeOnly) {
      final triedBlock =
          p.parryWindowTimer > 0 ||
          p.state == FighterState.guard ||
          input.guardHeld;
      if (triedBlock) {
        p.parryWindowTimer = 0;
        p.guardHitTimer = 0;
        _fxFront.add(
          FloatingTextVfx(
            x: p.x,
            y: hitY - 62,
            text: 'UNBLOCKABLE!',
            color: const Color(0xFFFF385C),
            fontSize: 12,
            rise: 32,
            life: 0.72,
          ),
        );
      }
    } else {
      // 1. Check Perfect Parry / Counter window!
      if (p.parryWindowTimer > 0) {
        _triggerPerfectParry(
          attacker: attacker,
          impactX: p.x - dir * 24,
          defenseType: defenseType,
        );
        return;
      }

      // 2. Check Active Guard: blocks NORMAL attacks (75% mitigation + brace
      // animation), but Counter-Only attacks crush passive hold-guard!
      if (p.state == FighterState.guard || input.guardHeld) {
        if (defenseType == AttackDefenseType.counterOnly) {
          p.guardHitTimer = 0;
          _fxFront.add(
            FloatingTextVfx(
              x: p.x,
              y: hitY - 62,
              text: 'GUARD CRUSH!',
              color: _gold,
              fontSize: 12,
              rise: 32,
              life: 0.72,
            ),
          );
        } else {
          final chip = math.max(1, (rawDamage * kGuardChipFactor).round());
          final applied = p.hp > chip ? chip : math.max(0, p.hp.floor() - 1);
          damageTaken += applied;
          p.hp = math.max(1, p.hp - applied);
          p.vx = dir * (heavy ? 210.0 : 125.0);
          p.invuln = 0.28;
          p.guardHitTimer = kGuardHitDuration;
          _fxFront.add(
            AirRingVfx(
              x: p.x - dir * 18,
              y: hitY,
              startRadius: 8,
              endRadius: 48,
              color: _cyanHot,
              thickness: 4.5,
              life: 0.22,
            ),
          );
          for (var i = 0; i < 6; i++) {
            final ang = (_rng.nextDouble() - 0.5) * 1.6 + (dir > 0 ? math.pi : 0);
            final spd = 120 + _rng.nextDouble() * 170;
            _fxFront.add(
              SparkVfx(
                x: p.x - dir * 18,
                y: hitY,
                vx: math.cos(ang) * spd,
                vy: math.sin(ang) * spd - 35,
                color: i.isEven ? _cyanHot : Colors.white,
                size: 2.8,
                life: 0.24,
              ),
            );
          }
          _fxFront.add(
            FloatingTextVfx(
              x: p.x,
              y: hitY - 54,
              text: 'BLOCK',
              color: _cyanHot,
              fontSize: 11,
              rise: 24,
              life: 0.48,
            ),
          );
          _hitstop(0.024);
          _shake(3.5, duration: 0.14);
          _sfx('hit_light.wav', volume: 0.55);
          return;
        }
      }
    }

    // 3. Unblocked hit on ROCK.
    damageTaken += rawDamage;
    p.hp = math.max(0, p.hp - rawDamage);
    p.hitFlash = 0.14;
    p.comboQueued = false;
    p.attackStep = 0;
    p.activeAttackSpec = null;
    p.airAttackTimer = -1;
    combo.reset();
    rage.gain(heavy ? 8 : 5); // Taking punishment fuels comeback RAGE!

    _fxFront.add(
      StarBurstVfx(
        x: p.x - dir * 8,
        y: hitY,
        radius: 38,
        color: const Color(0xFFFF5F5F),
        life: 0.22,
      ),
    );
    for (var i = 0; i < 12; i++) {
      final angle = _rng.nextDouble() * math.pi * 2;
      final speed = 150 + _rng.nextDouble() * 260;
      _fxFront.add(
        SparkVfx(
          x: p.x - dir * 8,
          y: hitY,
          vx: math.cos(angle) * speed - dir * 80,
          vy: math.sin(angle) * speed - 60,
          color: i.isEven ? const Color(0xFFFF6B6B) : Colors.white,
        ),
      );
    }
    _comicWord('OUCH!', p.x, hitY - 42, heavy: heavy, hurt: true);
    _shake(heavy ? 12 : 7, duration: heavy ? 0.3 : 0.2);
    _hitstop(heavy ? 0.052 : 0.026);
    _sfx('hurt.wav', volume: 0.85);

    if (p.hp <= 0) {
      lives = math.max(0, lives - 1);
      p.downLethal = true;
      p.setState(FighterState.down);
      p.downTimer = kPlayerDownTimeLethal;
      p.facing = dir > 0 ? -1 : 1;
      p.landing = false;
      p.z = 1;
      p.vz = 285;
      p.vx = dir * 265;
      p.invuln = 2.0;
      _sfx('ko.wav', volume: 0.9);
      _fxBack.add(
        GroundRingVfx(
          x: p.x,
          y: p.y,
          startRadius: 20,
          endRadius: 135,
          color: const Color(0xFFFF5F5F),
          thickness: 6,
          life: 0.5,
        ),
      );
    } else if (heavy) {
      p.setState(FighterState.down);
      p.downLethal = false;
      p.downTimer = kPlayerDownTime;
      p.facing = dir > 0 ? -1 : 1;
      p.landing = false;
      p.z = 1;
      p.vz = 250;
      p.vx = dir * 270;
      p.invuln = 1.05;
    } else {
      p.setState(FighterState.hurt);
      p.hurtTimer = 0.28;
      p.landing = false;
      p.vx = dir * 185;
      p.invuln = 0.85;
    }
  }

  void _updatePlayerDown(Fighter p, double step) {
    _integrateLaunch(p, step, gravityScale: 1.0);
    p.x = _clampToView(p.x, 42);
    p.downTimer -= step;
    if (p.downTimer <= 0) {
      if (p.downLethal) {
        if (lives > 0) {
          _respawnPlayer();
        } else {
          _finishGameOver();
        }
      } else {
        p.z = 0;
        p.vz = 0;
        p.setState(FighterState.idle);
        p.invuln = 1.1;
      }
    }
  }

  void _respawnPlayer() {
    final p = player;
    p.hp = p.maxHp;
    p.trailingHp = p.maxHp;
    p.z = 0;
    p.vz = 0;
    p.vx = 0;
    p.vy = 0;
    p.downLethal = false;
    p.setState(FighterState.idle);
    p.invuln = 2.4;
    plasma.reset();
    p.x = _clampToView(p.x, 70);
    p.y = p.y.clamp(kLaneTop, kLaneBottom).toDouble();

    for (final enemy in enemies) {
      if (enemy.hp <= 0 || enemy.state == FighterState.down) continue;
      final dir = enemy.x >= p.x ? 1 : -1;
      enemy.vx = dir * 330;
      enemy.setState(FighterState.hurt);
      enemy.hurtTimer = 0.55;
      enemy.aiCooldown = math.max(enemy.aiCooldown, 1.2);
      enemy.struck = false;
    }
    _setBanner('SECOND WIND!', 'ROCK IS BACK', 1.15);
    _fxBack.add(
      GroundRingVfx(
        x: p.x,
        y: p.y,
        startRadius: 20,
        endRadius: 195,
        color: _cyanHot,
        thickness: 7,
        life: 0.55,
      ),
    );
    _sfx('pickup.wav', volume: 0.72);
  }

  // -------------------------------------------------------------------------
  // Player strikes, projectile reflection, air juggles & body-bowling
  // -------------------------------------------------------------------------

  bool _playerStrike({
    required String moveTag,
    required double reach,
    required double depthTolerance,
    required int damage,
    required double launchVx,
    required double launchVz,
    required bool knockdown,
    required bool bowlsEnemies,
    required String word,
    required double shake,
    required double rageGain,
    required double hitstop,
    bool bothSides = false,
    bool special = false,
  }) {
    final p = player;

    // 1. Check if this swing Bats/Reflects any incoming enemy PlasmaBolts!
    for (final bolt in bolts) {
      if (bolt.fromPlayer || bolt.consumed) continue;
      final relX = bolt.x - p.x;
      final inX = bothSides
          ? relX.abs() <= reach + 24
          : (relX * p.facing) >= -18 && (relX * p.facing) <= reach + 28;
      final inY = (bolt.y - p.y).abs() <= depthTolerance + 16;
      if (inX && inY) {
        _reflectBolt(bolt, viaParry: false);
      }
    }

    // 2. Gather enemy targets in reach.
    final hits = <Fighter>[];
    for (final enemy in enemies) {
      if (enemy.hp <= 0) continue;
      // Allow juggling airborne launched enemies (`z > 14`) even during `down`!
      final jugglable = enemy.state == FighterState.down && enemy.z > 14;
      if (enemy.state == FighterState.down && !jugglable) continue;

      final relX = enemy.x - p.x;
      final depthGap = (enemy.y - p.y).abs();
      final reachBonus = enemy.bodyRadius * 0.36;
      final depthBonus = 8 * enemy.size;
      final inX = bothSides
          ? relX.abs() <= reach + reachBonus
          : (relX * p.facing) >= -22 && (relX * p.facing) <= reach + reachBonus;
      final inY = depthGap <= depthTolerance + depthBonus;
      if (inX && inY) hits.add(enemy);
    }
    if (hits.isEmpty) return false;

    for (final enemy in hits) {
      final dir = launchVx < 0
          ? (enemy.x >= p.x ? -1.0 : 1.0) // Vortex pull inward
          : (enemy.x >= p.x ? 1.0 : -1.0);
      _damageEnemy(
        enemy,
        damage,
        dir,
        launchVx: launchVx.abs(),
        launchVz: launchVz,
        knockdown: knockdown,
        bowlsEnemies: bowlsEnemies,
        special: special,
        moveTag: moveTag,
        word: hits.length > 1 ? '' : word,
        shake: shake,
        rageGain: rageGain,
        hitstop: hitstop,
      );
    }
    if (hits.length > 1 && word.isNotEmpty) {
      final cx = hits.map((e) => e.x).reduce((a, b) => a + b) / hits.length;
      final cy = hits.map((e) => e.y).reduce((a, b) => a + b) / hits.length;
      _comicWord(word, cx, cy - 134, heavy: knockdown, special: special);
    }
    return true;
  }

  void _damageEnemy(
    Fighter enemy,
    int damage,
    double dir, {
    required double launchVx,
    required double launchVz,
    required bool knockdown,
    required bool bowlsEnemies,
    required bool special,
    required String moveTag,
    required String word,
    required double shake,
    required double rageGain,
    required double hitstop,
    bool energy = false,
  }) {
    if (enemy.hp <= 0) return;

    final wasAirborne = enemy.state == FighterState.down && enemy.z > 16;
    final isUpperHit = moveTag == 'left_uppercut' || moveTag == 'uppercut';
    final bonusStyle = wasAirborne ? 1.75 : (knockdown ? 1.35 : 1.0);
    final comboNow = combo.registerHit(moveTag: moveTag, baseStyle: bonusStyle);

    if (!special && !energy && rageGain > 0) {
      rage.gain(rageGain);
    }
    _addScore(12 * math.min<int>(comboNow, 25) + (wasAirborne ? 40 : 0));

    // Staggered (parried) enemies take 1.25x bonus counter-damage!
    final effectiveDamage = enemy.state == FighterState.stunned
        ? (damage * 1.25).round()
        : damage;
    enemy.hp = math.max(0, enemy.hp - effectiveDamage);
    enemy.hitFlash = energy ? 0.08 : (special ? (knockdown ? 0.11 : 0.0) : 0.13);

    final depth = depthScaleAt(enemy.y);
    final hitY =
        enemy.y - enemy.z - (isUpperHit ? 124 : 112) * enemy.size * depth;
    final hitX = enemy.x - dir * 8 * enemy.size;
    final heavy = !energy && (knockdown || effectiveDamage >= 18);

    _spawnHitFx(
      hitX,
      hitY,
      dir,
      enemy.size,
      heavy: heavy,
      special: special,
      energy: energy,
      upward: isUpperHit,
    );
    if (wasAirborne && !special) {
      _fxFront.add(
        FloatingTextVfx(
          x: enemy.x,
          y: hitY - 54,
          text: 'JUGGLE!',
          color: _gold,
          fontSize: 11,
          rise: 28,
          life: 0.62,
        ),
      );
    }
    if (word.isNotEmpty) {
      _comicWord(
        word,
        hitX + dir * 6,
        hitY - 46,
        heavy: heavy,
        special: special,
      );
    }
    if (shake > 0) _shake(shake, duration: heavy ? 0.26 : 0.16);

    final milestone = switch (comboNow) {
      6 => 'SAVAGE!',
      12 => 'RELENTLESS!',
      20 => 'STREET KING!',
      30 => 'UNSTOPPABLE!',
      _ => '',
    };
    if (milestone.isNotEmpty) {
      _fxFront.add(
        FloatingTextVfx(
          x: player.x,
          y: player.y - 216 * depthScaleAt(player.y),
          text: milestone,
          color: _gold,
          fontSize: 15,
          rise: 52,
          life: 1.0,
        ),
      );
    }

    if (enemy.hp <= 0) {
      if (!enemy.countedDefeat) {
        enemy.countedDefeat = true;
        defeated++;
        _addScore(enemy.ed.score + comboNow * 25);
        if (!energy) rage.gain(12);
      }
      if (!enemy.dead) {
        enemy.dead = true;
        _knockDownEnemy(
          enemy,
          dir,
          launchVx: math.max(launchVx, 380),
          launchVz: math.max(launchVz, 310),
          bowlsEnemies: true,
          lethal: true,
        );
        _onEnemyDefeated(enemy, dir);
      }
      _sfx('ko.wav', volume: 0.85);
      _shake(enemy.isBoss ? 15 : 11, duration: enemy.isBoss ? 0.45 : 0.3);
      if (enemy.isBoss) {
        _hitstop(0.14);
        _slowMoTime = 0.88;
        _lightningFlash = 1.0;
      } else if (!energy && !special) {
        _hitstop(0.046);
      }
    } else {
      if (!special || player.specialTicksDone.isEven) {
        final file = energy
            ? 'energy_hit.mp3'
            : (special
                  ? 'hit_special.wav'
                  : (heavy ? 'hit_heavy.wav' : 'hit_light.wav'));
        _sfx(
          file,
          volume: energy ? 0.68 : (special ? 0.55 : (heavy ? 0.85 : 0.72)),
        );
      }

      // Armored poise absorbs light punches unless broken by knockdown, special,
      // reflected bolt, or a prior Perfect Parry stun!
      final armored = enemy.isArmored && !knockdown && !special;
      if (armored) {
        enemy.vx = 0;
        enemy.vy = 0;
        if (!energy) _hitstop(0.020);
        _fxFront.add(
          AirRingVfx(
            x: hitX,
            y: hitY,
            startRadius: 10,
            endRadius: 46 * enemy.size,
            color: _gold,
            thickness: 4,
            life: 0.20,
          ),
        );
        _fxFront.add(
          FloatingTextVfx(
            x: enemy.x,
            y: hitY - 56,
            text: 'ARMOR!',
            color: _gold,
            fontSize: 10,
            rise: 24,
            life: 0.48,
          ),
        );
      } else if (knockdown || wasAirborne) {
        _knockDownEnemy(
          enemy,
          dir,
          launchVx: (!knockdown && wasAirborne)
              ? math.min(launchVx, 210)
              : launchVx,
          launchVz: wasAirborne ? math.max(launchVz, 240) : launchVz,
          bowlsEnemies: bowlsEnemies,
          lethal: false,
        );
        if (hitstop > 0 && !special) _hitstop(hitstop);
      } else {
        enemy.setState(FighterState.hurt);
        final chinPop = launchVz > 0 && !energy;
        enemy.hurtTimer = chinPop
            ? (enemy.isBoss ? 0.22 : 0.30)
            : (enemy.isBoss ? 0.18 : 0.25);
        enemy.vx = dir * launchVx * 0.72;
        if (chinPop) {
          // Crisp upward chin-pop stagger lift off the enemy's heels!
          enemy.z = math.max(enemy.z, 2);
          enemy.vz = enemy.isBoss ? launchVz * 0.42 : launchVz;
        } else {
          enemy.z = 0;
          enemy.vz = 0;
        }
        enemy.struck = false;
        if (hitstop > 0 && !special && !energy) _hitstop(hitstop);
      }
    }

    // Kingpin Phase-2 Overdrive transition at 45% HP!
    if (enemy.isBoss &&
        !enemy.enraged &&
        enemy.hp > 0 &&
        enemy.hp <= enemy.maxHp * 0.45) {
      _triggerKingpinOverdrive(enemy);
    }
  }

  void _triggerKingpinOverdrive(Fighter boss) {
    boss.enraged = true;
    boss.aiCooldown = 0.20;
    _lightningFlash = 1.0;
    _setBanner('BIG MALIK', 'KINGPIN OVERDRIVE!', 1.35);
    _sfx('boss.wav', volume: 0.92);
    _shake(10, duration: 0.38);
    _fxBack.add(
      GroundRingVfx(
        x: boss.x,
        y: boss.y,
        startRadius: 28,
        endRadius: 240,
        color: const Color(0xFFD85BFF),
        thickness: 9,
        life: 0.58,
      ),
    );
    if (!boss.reinforcementCalled) {
      boss.reinforcementCalled = true;
      _spawnSingleEnemy(
        EnemyKind.punk,
        _clampToView(_camX - 420, 60),
        604,
        side: -1,
        drop: PickupKind.hotdog,
      );
      _spawnSingleEnemy(
        EnemyKind.punk,
        _clampToView(_camX + 420, 60),
        672,
        side: 1,
        drop: PickupKind.energy,
      );
    }
  }

  void _knockDownEnemy(
    Fighter enemy,
    double dir, {
    required double launchVx,
    required double launchVz,
    required bool bowlsEnemies,
    required bool lethal,
  }) {
    final weight = enemy.ed.weight;
    enemy.setState(FighterState.down);
    enemy.downTimer = lethal ? kEnemyDownTimeLethal : kEnemyDownTime;
    final vxScale = weight >= 2.5 ? 0.55 : (weight > 1.3 ? 0.78 : 1.0);
    final vzScale = weight >= 2.5 ? 0.65 : 1.0;
    enemy.vx = dir * launchVx * vxScale;
    enemy.vz = (launchVz > 0 ? launchVz : (lethal ? 310.0 : 250.0)) * vzScale;
    enemy.z = math.max(enemy.z, 2);
    enemy.facing = dir > 0 ? -1 : 1;
    enemy.struck = false;
    enemy.bowlingActive = bowlsEnemies && weight < 2.5;
    enemy.bowledTargets.clear();
  }

  void _updateBowlingCollisions() {
    for (final flyer in enemies) {
      if (!flyer.bowlingActive || flyer.state != FighterState.down) continue;
      if (flyer.vx.abs() < 135) {
        flyer.bowlingActive = false;
        continue;
      }
      for (final other in enemies) {
        if (identical(flyer, other) ||
            other.hp <= 0 ||
            other.state == FighterState.down ||
            flyer.bowledTargets.contains(other)) {
          continue;
        }
        if ((other.y - flyer.y).abs() <= 28 &&
            (other.x - flyer.x).abs() <= 46) {
          flyer.bowledTargets.add(other);
          final dir = flyer.vx.sign;
          _fxFront.add(
            FloatingTextVfx(
              x: other.x,
              y: other.y - 178,
              text: 'BOWLED!',
              color: _flameHot,
              fontSize: 11,
              rise: 30,
              life: 0.65,
            ),
          );
          _damageEnemy(
            other,
            14,
            dir,
            launchVx: 270,
            launchVz: 215,
            knockdown: true,
            bowlsEnemies: false,
            special: false,
            moveTag: 'bowling',
            word: '',
            shake: 5,
            rageGain: 4,
            hitstop: 0.025,
          );
        }
      }
    }
  }

  void _onEnemyDefeated(Fighter enemy, double dir) {
    final depth = depthScaleAt(enemy.y);
    final y = enemy.y - 92 * enemy.size * depth;
    _comicWord(
      enemy.isBoss ? 'K.O.!!' : 'K.O.!',
      enemy.x + dir * 18,
      y - 52,
      heavy: true,
      special: enemy.isBoss,
      fontSize: enemy.isBoss ? 52 : 38,
    );
    _fxFront.add(
      StarBurstVfx(
        x: enemy.x,
        y: y,
        radius: 56 * enemy.size,
        color: enemy.isBoss ? const Color(0xFFFF5FD0) : const Color(0xFFFFC857),
        life: 0.32,
      ),
    );
    _fxBack.add(
      GroundRingVfx(
        x: enemy.x,
        y: enemy.y,
        startRadius: 26,
        endRadius: 145 * enemy.size,
        color: enemy.ed.barColor,
        thickness: 6,
        life: 0.5,
      ),
    );

    final drop = enemy.spawnDrop ?? _randomDrop(enemy);
    if (drop != null) _spawnPickup(drop, enemy.x, enemy.y);
    if (enemy.isBoss) _spawnPickup(PickupKind.tape, enemy.x + 48, enemy.y);
  }

  PickupKind? _randomDrop(Fighter enemy) {
    if (enemy.spawnDrop != null) return null;
    final roll = _rng.nextDouble();
    if (roll < 0.13) return PickupKind.hotdog;
    if (roll < 0.32) return PickupKind.tape;
    return null;
  }

  // -------------------------------------------------------------------------
  // Enemy simulation & Boss moves
  // -------------------------------------------------------------------------

  void _updateEnemies(double step) {
    _rebalanceTimer -= step;
    if (_rebalanceTimer <= 0) {
      _rebalanceTimer = 0.65;
      _ai.rebalanceFlanks(enemies, player);
    }

    final toRemove = <Fighter>[];
    var tokens = 0;
    for (final enemy in enemies) {
      if (enemy.hp > 0 &&
          (enemy.state == FighterState.windup ||
              enemy.state == FighterState.bossLeap ||
              (enemy.state == FighterState.attack && !enemy.struck))) {
        tokens++;
      }
    }

    for (final enemy in enemies) {
      enemy.animTime += step;
      enemy.stateTime += step;
      if (enemy.hitFlash > 0) {
        enemy.hitFlash = math.max(0, enemy.hitFlash - step);
      }
      if (enemy.invuln > 0) enemy.invuln = math.max(0, enemy.invuln - step);
      if (enemy.aiCooldown > 0) {
        enemy.aiCooldown = math.max(0, enemy.aiCooldown - step);
      }

      switch (enemy.state) {
        case FighterState.down:
          _integrateLaunch(enemy, step, gravityScale: 0.84);
          enemy.x = _clampToView(enemy.x, 34);
          enemy.downTimer -= step;
          if (enemy.downTimer <= 0) {
            enemy.bowlingActive = false;
            if (enemy.dead) {
              toRemove.add(enemy);
            } else {
              enemy.z = 0;
              enemy.vz = 0;
              enemy.vx = 0;
              enemy.setState(FighterState.idle);
              enemy.invuln = 0.38;
              enemy.aiCooldown = math.max(enemy.aiCooldown, 0.72);
            }
          }

        case FighterState.hurt:
          enemy.x = _clampToView(enemy.x + enemy.vx * step, 34);
          enemy.vx *= math.exp(-9 * step);
          enemy.y = enemy.y.clamp(kLaneTop, kLaneBottom).toDouble();
          if (enemy.z > 0 || enemy.vz > 0) {
            enemy.vz -= kGravity * 1.25 * step;
            enemy.z += enemy.vz * step;
            if (enemy.z <= 0) {
              enemy.z = 0;
              enemy.vz = 0;
            }
          }
          if (enemy.stateTime >= enemy.hurtTimer && enemy.z <= 0) {
            enemy.setState(FighterState.idle);
            enemy.aiCooldown = math.max(enemy.aiCooldown, 0.26);
          }

        case FighterState.stunned:
          enemy.x = _clampToView(enemy.x + enemy.vx * step, 34);
          enemy.vx *= math.exp(-8 * step);
          if (enemy.stateTime >= enemy.stunTimer) {
            enemy.setState(FighterState.idle);
            enemy.aiCooldown = 0.45;
          }

        case FighterState.windup:
          enemy.facing = player.x >= enemy.x ? 1 : -1;
          final windupDur = _enemyWindupDuration(enemy);
          if (enemy.stateTime >= windupDur) {
            _beginEnemyMoveExecution(enemy);
          }

        case FighterState.bossLeap:
          _updateBossMeteorLeap(enemy, step);

        case FighterState.attack:
          _updateEnemyAttackExecution(enemy, step);

        case FighterState.idle:
        case FighterState.walk:
          _ai.stepApproach(enemy, player, difficulty, step, _clampToView);
          if (tokens < difficulty.maxAttackers) {
            final move = _ai.chooseAttack(enemy, player);
            if (move != null) {
              enemy.currentMove = move;
              enemy.attacksStarted++;
              enemy.perfectDodgeAwarded = false;
              enemy.setState(FighterState.windup);
              enemy.struck = false;
              enemy.aiCooldown = _ai.rollCooldown(enemy);
              final defType = defenseTypeForMove(move);
              if (defType == AttackDefenseType.counterOnly) {
                _sfx('telegraph_counter.mp3', volume: 0.72);
              } else if (defType == AttackDefenseType.dodgeOnly) {
                _sfx('telegraph_dodge.mp3', volume: 0.76);
              }
              tokens++;
            }
          }

        case FighterState.run:
        case FighterState.dash:
        case FighterState.guard:
        case FighterState.counter:
        case FighterState.jump:
        case FighterState.special:
        case FighterState.energy:
          break;
      }
    }

    for (final enemy in toRemove) {
      if (enemies.remove(enemy)) {
        _spawnDust(enemy.x, enemy.y, 4);
      }
    }
  }

  double _enemyWindupDuration(Fighter enemy) {
    return switch (enemy.currentMove) {
      EnemyMove.meteorSlam => 0.62,
      EnemyMove.kingpinRush => 0.62,
      EnemyMove.unblockableSmash => 0.68,
      EnemyMove.counterStrike => 0.60,
      EnemyMove.plasmaShot || EnemyMove.twinOrbs => 0.42,
      EnemyMove.jumpKick => 0.56,
      EnemyMove.melee => enemy.ed.windup,
    };
  }

  void _beginEnemyMoveExecution(Fighter enemy) {
    enemy.struck = false;
    enemy.perfectDodgeAwarded = false;
    switch (enemy.currentMove) {
      case EnemyMove.meteorSlam:
        enemy.setState(FighterState.bossLeap);
        enemy.z = 2;
        enemy.vz = 820;
        enemy.targetX = _clampToView(player.x, 70);
        enemy.targetY = player.y.clamp(kLaneTop + 8, kLaneBottom - 8);
        _spawnDust(enemy.x, enemy.y, 6);
        _sfx('jump.wav', volume: 0.75);

      case EnemyMove.jumpKick:
        enemy.setState(FighterState.attack);
        enemy.z = 4;
        enemy.vz = 420;
        enemy.vx = enemy.facing * 430;
        _spawnDust(enemy.x, enemy.y, 3);
        _sfx('jump.wav', volume: 0.55);

      case EnemyMove.kingpinRush:
        enemy.setState(FighterState.attack);
        enemy.vx = enemy.facing * 540;
        enemy.afterimageTimer = 0;
        _sfx('whoosh.wav', volume: 0.55);

      case EnemyMove.counterStrike:
        enemy.setState(FighterState.attack);
        enemy.vx = enemy.facing * 240;
        _sfx('whoosh.wav', volume: 0.42);

      case EnemyMove.unblockableSmash:
        enemy.setState(FighterState.attack);
        enemy.vx = enemy.facing * 330;
        enemy.afterimageTimer = 0;
        _sfx('whoosh.wav', volume: 0.50);

      case EnemyMove.plasmaShot:
      case EnemyMove.twinOrbs:
      case EnemyMove.melee:
        enemy.setState(FighterState.attack);
    }
  }

  void _updateBossMeteorLeap(Fighter boss, double step) {
    // Smoothly track toward the locked bullseye while airborne!
    boss.targetX = _clampToView(
      boss.targetX + (player.x - boss.targetX) * math.min(1.0, step * 1.9),
      70,
    );
    boss.x = _clampToView(
      boss.x + (boss.targetX - boss.x) * math.min(1.0, step * 4.5),
      60,
    );
    boss.y = (boss.y + (boss.targetY - boss.y) * math.min(1.0, step * 4.5))
        .clamp(kLaneTop, kLaneBottom)
        .toDouble();

    boss.vz -= kGravity * 1.05 * step;
    boss.z += boss.vz * step;

    if (boss.z <= 0 && boss.vz < 0) {
      boss.z = 0;
      boss.vz = 0;
      boss.vx = 0;
      boss.setState(FighterState.attack);
      boss.struck = true;

      // Impact: heavy direct slam + jumpable expanding purple ground shockwave!
      _sfx('hit_heavy.wav', volume: 0.92);
      _shake(13, duration: 0.36);
      _spawnDust(boss.x, boss.y, 8);
      final ringMax = 235.0;
      _fxBack.add(
        GroundRingVfx(
          x: boss.x,
          y: boss.y,
          startRadius: 22,
          endRadius: ringMax,
          color: const Color(0xFFFF4AE8),
          thickness: 9,
          life: 0.52,
        ),
      );
      shockwaves.add(
        ShockwaveHazard(
          x: boss.x,
          y: boss.y,
          maxRadius: ringMax,
          damage: (20 * difficulty.enemyDamageScale).round(),
          duration: 0.52,
        ),
      );
    }
  }

  void _updateEnemyAttackExecution(Fighter enemy, double step) {
    switch (enemy.currentMove) {
      case EnemyMove.jumpKick:
        enemy.x = _clampToView(enemy.x + enemy.vx * step, 36);
        enemy.vx *= math.exp(-2.8 * step);
        if (enemy.z > 0 || enemy.vz != 0) {
          enemy.vz -= kGravity * step;
          enemy.z = math.max(0, enemy.z + enemy.vz * step);
        }
        if (!enemy.struck && enemy.stateTime >= 0.08) {
          if ((player.x - enemy.x).abs() <= 86 &&
              (player.y - enemy.y).abs() <= 32) {
            enemy.struck = true;
            final dmg = (14 * difficulty.enemyDamageScale).round();
            _damagePlayer(
              dmg,
              enemy.x,
              true,
              attacker: enemy,
              defenseType: AttackDefenseType.counterOnly,
            );
          }
        }
        if (enemy.z <= 0 && enemy.stateTime >= 0.44) {
          enemy.z = 0;
          enemy.vx = 0;
          enemy.setState(FighterState.idle);
          enemy.aiCooldown = _ai.rollCooldown(enemy);
        }

      case EnemyMove.kingpinRush:
        enemy.x = _clampToView(enemy.x + enemy.vx * step, 42);
        enemy.vx *= math.exp(-3.2 * step);
        enemy.afterimageTimer -= step;
        if (enemy.afterimageTimer <= 0) {
          enemy.afterimageTimer = 0.06;
          _fxBack.add(
            AfterimageVfx(
              sprite: sprites.swingFrames[3],
              x: enemy.x,
              y: enemy.y,
              z: 0,
              facing: enemy.facing,
              size: enemy.size,
              figureHeight: GameSprites.punchFigureHeight,
              color: const Color(0xFFFF385C),
              alphaScale: 0.48,
              life: 0.24,
            ),
          );
        }
        if (!enemy.struck &&
            (player.x - enemy.x).abs() <= 96 &&
            (player.y - enemy.y).abs() <= 36) {
          if (player.z >= 60) {
            _triggerPerfectDodge(enemy);
          } else {
            enemy.struck = true;
            final dmg = (22 * difficulty.enemyDamageScale).round();
            _damagePlayer(
              dmg,
              enemy.x,
              true,
              attacker: enemy,
              defenseType: AttackDefenseType.dodgeOnly,
            );
          }
        }
        if (enemy.stateTime >= 0.48) {
          enemy.vx = 0;
          enemy.setState(FighterState.idle);
          enemy.aiCooldown = _ai.rollCooldown(enemy);
        }

      case EnemyMove.counterStrike:
        enemy.x = _clampToView(enemy.x + enemy.vx * step, 36);
        enemy.vx *= math.exp(-6.2 * step);
        if (!enemy.struck && enemy.stateTime >= 0.06) {
          enemy.struck = true;
          _executeEnemySpecialMelee(
            enemy,
            defenseType: AttackDefenseType.counterOnly,
            damageScale: 1.35,
            extraReach: 20,
            arcColor: _gold,
            heavy: true,
          );
        }
        if (enemy.stateTime >= 0.06 + enemy.ed.recovery + 0.08) {
          enemy.vx = 0;
          enemy.setState(FighterState.idle);
          enemy.aiCooldown = _ai.rollCooldown(enemy);
        }

      case EnemyMove.unblockableSmash:
        enemy.x = _clampToView(enemy.x + enemy.vx * step, 36);
        enemy.vx *= math.exp(-5.0 * step);
        enemy.afterimageTimer -= step;
        if (enemy.afterimageTimer <= 0 && enemy.stateTime < 0.22) {
          enemy.afterimageTimer = 0.06;
          _fxBack.add(
            AfterimageVfx(
              sprite: sprites.swingFrames[2],
              x: enemy.x,
              y: enemy.y,
              z: 0,
              facing: enemy.facing,
              size: enemy.size,
              figureHeight: GameSprites.punchFigureHeight,
              color: const Color(0xFFFF2E55),
              alphaScale: 0.44,
              life: 0.22,
            ),
          );
        }
        if (!enemy.struck && enemy.stateTime >= 0.07) {
          enemy.struck = true;
          _fxBack.add(
            GroundRingVfx(
              x: enemy.x + enemy.facing * (34 * enemy.size),
              y: enemy.y,
              startRadius: 16,
              endRadius: 112 * enemy.size,
              color: const Color(0xFFFF2E55),
              thickness: 6,
              life: 0.34,
            ),
          );
          _executeEnemySpecialMelee(
            enemy,
            defenseType: AttackDefenseType.dodgeOnly,
            damageScale: 1.55,
            extraReach: 28,
            arcColor: const Color(0xFFFF385C),
            heavy: true,
          );
        }
        if (enemy.stateTime >= 0.07 + enemy.ed.recovery + 0.14) {
          enemy.vx = 0;
          enemy.setState(FighterState.idle);
          enemy.aiCooldown = _ai.rollCooldown(enemy) + 0.20;
        }

      case EnemyMove.plasmaShot:
        if (!enemy.struck && enemy.stateTime >= 0.05) {
          enemy.struck = true;
          _spawnEnemyBolt(enemy);
        }
        if (enemy.stateTime >= 0.36) {
          enemy.setState(FighterState.idle);
          enemy.aiCooldown = _ai.rollCooldown(enemy) + 0.35;
        }

      case EnemyMove.twinOrbs:
        if (!enemy.struck && enemy.stateTime >= 0.05) {
          enemy.struck = true;
          _spawnEnemyBolt(enemy, laneShift: -18);
          _spawnEnemyBolt(enemy, laneShift: 18);
        }
        if (enemy.stateTime >= 0.44) {
          enemy.setState(FighterState.idle);
          enemy.aiCooldown = _ai.rollCooldown(enemy) + 0.4;
        }

      case EnemyMove.meteorSlam:
        if (enemy.stateTime >= 0.44) {
          enemy.setState(FighterState.idle);
          enemy.aiCooldown = _ai.rollCooldown(enemy);
        }

      case EnemyMove.melee:
        if (!enemy.struck && enemy.stateTime >= 0.05) {
          enemy.struck = true;
          _executeEnemyMeleeStrike(enemy);
        }
        if (enemy.stateTime >= 0.05 + enemy.ed.recovery) {
          enemy.setState(FighterState.idle);
          enemy.aiCooldown = _ai.rollCooldown(enemy);
        }
    }
  }

  void _executeEnemyMeleeStrike(Fighter enemy) {
    _sfx('whoosh.wav', volume: 0.28);
    final depth = depthScaleAt(enemy.y);
    _fxFront.add(
      SwingArcVfx(
        x: enemy.x + enemy.facing * (28 * enemy.size),
        y: enemy.y - 108 * enemy.size * depth,
        facing: enemy.facing,
        radius: (enemy.isBoss ? 78 : 56) * enemy.size,
        color: enemy.ed.barColor,
        thickness: enemy.isBoss ? 14 : 9,
        life: enemy.isBoss ? 0.17 : 0.13,
      ),
    );
    final p = player;
    final dx = (p.x - enemy.x).abs();
    final dy = (p.y - enemy.y).abs();
    final inRange =
        dx <= enemy.ed.reach + enemy.size * 9 && dy <= 30 + enemy.size * 8;
    final canConnect =
        p.hp > 0 &&
        p.invuln <= 0 &&
        p.state != FighterState.special &&
        p.state != FighterState.down &&
        p.z < 62;
    if (inRange && canConnect) {
      final dmg = (enemy.ed.damage * difficulty.enemyDamageScale).round();
      _damagePlayer(dmg, enemy.x, enemy.ed.heavy, attacker: enemy);
    } else if (inRange) {
      _spawnDust(p.x, p.y, 1);
    }
  }

  void _executeEnemySpecialMelee(
    Fighter enemy, {
    required AttackDefenseType defenseType,
    required double damageScale,
    required double extraReach,
    required Color arcColor,
    required bool heavy,
  }) {
    _sfx('whoosh.wav', volume: 0.42);
    final depth = depthScaleAt(enemy.y);
    _fxFront.add(
      SwingArcVfx(
        x: enemy.x + enemy.facing * (34 * enemy.size),
        y: enemy.y - 108 * enemy.size * depth,
        facing: enemy.facing,
        radius: (enemy.isBoss ? 88 : 70) * enemy.size,
        color: arcColor,
        thickness: enemy.isBoss ? 16 : 13,
        life: 0.19,
      ),
    );
    final p = player;
    final dx = (p.x - enemy.x).abs();
    final dy = (p.y - enemy.y).abs();
    final maxReach = enemy.ed.reach + extraReach + enemy.size * 9;
    final inRange = dx <= maxReach && dy <= 34 + enemy.size * 8;
    if (p.hp <= 0 ||
        p.state == FighterState.special ||
        p.state == FighterState.down) {
      return;
    }
    if (defenseType == AttackDefenseType.dodgeOnly &&
        ((p.state == FighterState.dash && dx <= maxReach + 96 && dy <= 56) ||
            (inRange && p.z >= 52))) {
      _triggerPerfectDodge(enemy);
      return;
    }
    if (!inRange) return;
    if (p.z < 62) {
      final dmg =
          (enemy.ed.damage * damageScale * difficulty.enemyDamageScale).round();
      _damagePlayer(
        dmg,
        enemy.x,
        heavy,
        attacker: enemy,
        defenseType: defenseType,
      );
    }
  }

  void _integrateLaunch(
    Fighter f,
    double step, {
    double gravityScale = 0.85,
  }) {
    if (f.z > 0 || f.vz != 0) {
      f.vz -= kGravity * gravityScale * step;
      f.z += f.vz * step;
      if (f.z <= 0) {
        f.z = 0;
        if (f.vz < -230) {
          f.vz = -f.vz * 0.26;
          _spawnDust(f.x, f.y, 3);
        } else {
          f.vz = 0;
          _spawnDust(f.x, f.y, 4);
        }
      }
    }
    f.x += f.vx * step;
    f.vx *= math.exp(-4.1 * step);
  }

  void _separateFighters() {
    for (var i = 0; i < enemies.length; i++) {
      final a = enemies[i];
      if (a.hp <= 0 ||
          a.state == FighterState.down ||
          a.state == FighterState.bossLeap) {
        continue;
      }
      for (var j = i + 1; j < enemies.length; j++) {
        final b = enemies[j];
        if (b.hp <= 0 ||
            b.state == FighterState.down ||
            b.state == FighterState.bossLeap) {
          continue;
        }
        if ((a.y - b.y).abs() > 24) continue;
        final minGap = 40.0 * (a.size + b.size) / 2;
        final dx = b.x - a.x;
        final gap = dx.abs();
        if (gap < minGap) {
          final dir = gap < 0.01 ? (j.isEven ? 1.0 : -1.0) : dx.sign;
          final push = (minGap - gap) * 0.5;
          a.x = _clampToView(a.x - dir * push, 34);
          b.x = _clampToView(b.x + dir * push, 34);
        }
      }
      if (a.state != FighterState.windup &&
          a.state != FighterState.attack &&
          player.state != FighterState.dash) {
        final dy = a.y - player.y;
        if (dy.abs() < 18) {
          final minGap = 44.0 * (1 + a.size) / 2;
          final dx = a.x - player.x;
          if (dx.abs() < minGap) {
            final dir = dx.abs() < 0.01 ? (a.side >= 0 ? 1.0 : -1.0) : dx.sign;
            a.x = _clampToView(player.x + dir * minGap, 34);
          }
        }
      }
    }
  }

  void _updateBossAtmosphere(double step) {
    Fighter? boss;
    for (final enemy in enemies) {
      if (enemy.isBoss &&
          enemy.hp > 0 &&
          enemy.enraged &&
          enemy.state != FighterState.down) {
        boss = enemy;
        break;
      }
    }
    if (boss == null) return;
    _bossEmberTimer -= step;
    if (_bossEmberTimer > 0) return;
    _bossEmberTimer = 0.075;
    _fxFront.add(
      FlameMoteVfx(
        x: boss.x + (_rng.nextDouble() * 2 - 1) * 58 * boss.size,
        y: boss.y - boss.z - _rng.nextDouble() * 135,
        vx: (_rng.nextDouble() * 2 - 1) * 28,
        vy: -45 - _rng.nextDouble() * 65,
        size: 9 + _rng.nextDouble() * 9,
        life: 0.45 + _rng.nextDouble() * 0.28,
        seed: _rng.nextInt(1000),
        violet: true,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Pickups & Stage Results
  // -------------------------------------------------------------------------

  void _spawnPickup(PickupKind kind, double x, double y) {
    final dir = _rng.nextBool() ? 1.0 : -1.0;
    pickups.add(
      PickupItem(
        kind: kind,
        x: x.clamp(60.0, kWorldWidth - 60.0).toDouble(),
        y: y.clamp(kLaneTop + 8, kLaneBottom).toDouble(),
        z: 46,
        vx: dir * 55,
        vz: 125,
      ),
    );
  }

  void _updatePickups(double step) {
    final claimed = <PickupItem>[];
    for (final pickup in pickups) {
      pickup.age += step;
      if (pickup.z > 0 || pickup.vz != 0) {
        pickup.vz -= 920 * step;
        pickup.z += pickup.vz * step;
        if (pickup.z <= 0) {
          pickup.z = 0;
          pickup.vz = pickup.vz.abs() > 90 ? -pickup.vz * 0.32 : 0;
        }
      }
      pickup.x = (pickup.x + pickup.vx * step)
          .clamp(40.0, kWorldWidth - 40.0)
          .toDouble();
      pickup.vx *= math.exp(-2.2 * step);
      pickup.y = pickup.y.clamp(kLaneTop + 6, kLaneBottom).toDouble();

      final p = player;
      final canCollect =
          pickup.age > 0.20 &&
          p.hp > 0 &&
          p.state != FighterState.down &&
          p.z < 46;
      if (canCollect &&
          (pickup.x - p.x).abs() < 44 &&
          (pickup.y - p.y).abs() < 30) {
        claimed.add(pickup);
      } else if (pickup.age > kPickupLife) {
        claimed.add(pickup);
      }
    }
    for (final pickup in claimed) {
      if (pickups.remove(pickup) && pickup.age <= kPickupLife) {
        _collectPickup(pickup);
      }
    }
  }

  void _collectPickup(PickupItem pickup) {
    final p = player;
    final depth = depthScaleAt(pickup.y);
    final y = pickup.y - 105 * depth;
    final Color color;
    final String text;
    final String sfxFile;
    switch (pickup.kind) {
      case PickupKind.hotdog:
        final before = p.hp;
        p.hp = math.min(p.maxHp, p.hp + pickupValue(PickupKind.hotdog));
        p.trailingHp = math.max(p.trailingHp, p.hp);
        final healed = (p.hp - before).round();
        color = const Color(0xFF8CFF7A);
        text = healed > 0 ? '+$healed HP' : 'MAX HP +250';
        if (healed == 0) _addScore(250);
        sfxFile = 'pickup.wav';
      case PickupKind.tape:
        final pts = pickupValue(PickupKind.tape);
        _addScore(pts);
        color = const Color(0xFFFFE070);
        text = '+$pts';
        sfxFile = 'tape.wav';
      case PickupKind.energy:
        rage.gain(pickupValue(PickupKind.energy).toDouble());
        plasma.grant(plasma.maxCharges);
        color = const Color(0xFFFFA24D);
        text = 'RAGE +45 · MAX PLASMA';
        sfxFile = 'pickup.wav';
    }
    _sfx(sfxFile, volume: 0.72);
    _fxBack.add(
      GroundRingVfx(
        x: pickup.x,
        y: pickup.y,
        startRadius: 12,
        endRadius: 88,
        color: color,
        thickness: 4,
        life: 0.42,
      ),
    );
    _fxFront.add(
      FloatingTextVfx(
        x: pickup.x,
        y: y - 94,
        text: text,
        color: color,
        fontSize: 13,
        life: 1.0,
      ),
    );
  }

  void _finishGameOver() {
    if (_gameOverDone) return;
    _gameOverDone = true;
    phase = GamePhase.gameOver;
    bolts.clear();
    shockwaves.clear();
    _clearBanner();
    _sfx('gameover.wav', volume: 0.85);
    onGameOver?.call(_makeResult(victory: false, bonuses: const []));
  }

  void _finishVictory() {
    if (_victoryDone) return;
    _victoryDone = true;
    phase = GamePhase.victory;
    bolts.clear();
    shockwaves.clear();
    _clearBanner();

    final bonuses = <BonusLine>[];
    final timeBonus = playTime <= 130 ? 2000 : (playTime <= 190 ? 1100 : 500);
    bonuses.add(BonusLine('SPEED CLEAR BONUS', timeBonus));
    if (damageTaken == 0) {
      bonuses.add(const BonusLine('UNTOUCHABLE BONUS', 2500));
    }
    final spare = (lives - 1) * 750;
    if (spare > 0) bonuses.add(BonusLine('SPARE LIVES', spare));
    final vitality = (player.hp / player.maxHp * 600).round();
    if (vitality > 0) bonuses.add(BonusLine('VITALITY BONUS', vitality));
    if (parriesLanded + reflectionsLanded > 0) {
      bonuses.add(
        BonusLine(
          'TECHNIQUE (${parriesLanded}P / ${reflectionsLanded}R)',
          (parriesLanded + reflectionsLanded) * 350,
        ),
      );
    }

    _sfx('victory.wav', volume: 0.9);
    onVictory?.call(_makeResult(victory: true, bonuses: bonuses));
  }

  StageResult _makeResult({
    required bool victory,
    required List<BonusLine> bonuses,
  }) {
    final bonusTotal = bonuses.fold<int>(0, (sum, line) => sum + line.points);
    final total = baseScore + bonusTotal;
    final isRecord = total > _highScore && total > 0;
    if (total > _highScore) _highScore = total;
    final rank = computeStageRank(
      victory: victory,
      totalScore: total,
      damageTaken: damageTaken,
      maxCombo: combo.maxCount,
      parries: parriesLanded + reflectionsLanded,
      lives: lives,
    );
    return StageResult(
      victory: victory,
      difficulty: difficulty,
      baseScore: baseScore,
      timeSeconds: playTime.round(),
      defeated: defeated,
      maxCombo: combo.maxCount,
      parries: parriesLanded,
      reflections: reflectionsLanded,
      lives: lives,
      hp: player.hp.round(),
      maxHp: player.maxHp.round(),
      damageTaken: damageTaken,
      bonuses: bonuses,
      highScore: _highScore,
      newRecord: isRecord,
      rank: rank,
    );
  }

  // -------------------------------------------------------------------------
  // VFX helpers & HUD synchronization
  // -------------------------------------------------------------------------

  void _spawnDust(double x, double y, int count) {
    for (var i = 0; i < count; i++) {
      _fxBack.add(
        DustVfx(
          x: x + (_rng.nextDouble() * 2 - 1) * 22,
          y: y,
          vx: (_rng.nextDouble() * 2 - 1) * 26,
          radius: 8 + _rng.nextDouble() * 10,
          life: 0.34 + _rng.nextDouble() * 0.22,
        ),
      );
    }
  }

  void _spawnHitFx(
    double x,
    double y,
    double dir,
    double targetSize, {
    required bool heavy,
    required bool special,
    bool energy = false,
    bool upward = false,
  }) {
    final primary = energy
        ? _cyanHot
        : (special
              ? _flameHot
              : (heavy ? const Color(0xFFFFC857) : const Color(0xFFFFE77A)));
    _fxFront.add(
      StarBurstVfx(
        x: x,
        y: y,
        radius: (upward ? 42.0 : (heavy ? 36.0 : 27.0)) * targetSize,
        color: primary,
        rotation: _rng.nextDouble() * math.pi,
        life: heavy ? 0.24 : 0.19,
      ),
    );
    if (heavy || energy || upward) {
      _fxFront.add(
        AirRingVfx(
          x: x,
          y: y,
          startRadius: upward ? 14 : 12,
          endRadius: (upward ? 72 : (energy ? 52 : 64)) * targetSize,
          color: upward ? Colors.white : primary,
          thickness: upward ? 6 : 5,
          life: upward ? 0.22 : 0.26,
        ),
      );
    }
    final colors = energy
        ? const [Colors.white, Color(0xFF9AF7FF), Color(0xFF34A8FF)]
        : (special
              ? const [Color(0xFFFFF1A8), Color(0xFFFFB03A), Color(0xFFFF5A1F)]
              : (heavy
                    ? const [
                        Color(0xFFFFF2B0),
                        Color(0xFFFFC857),
                        Color(0xFFFF7A3D),
                      ]
                    : const [
                        Colors.white,
                        Color(0xFFFFE77A),
                        Color(0xFF8FE3FF),
                      ]));
    final count = upward ? 16 : (heavy ? 14 : 9);
    for (var i = 0; i < count; i++) {
      final angle = _rng.nextDouble() * math.pi * 2;
      final speed =
          (heavy ? 250.0 : 170.0) + _rng.nextDouble() * (heavy ? 320.0 : 220.0);
      _fxFront.add(
        SparkVfx(
          x: x,
          y: y,
          vx: math.cos(angle) * speed + dir * (upward ? 55 : 80),
          vy: math.sin(angle) * speed - (upward ? 235 : 85),
          color: colors[i % colors.length],
          size: heavy ? 4.2 : 3.0,
          life: 0.30 + _rng.nextDouble() * 0.24,
        ),
      );
    }
  }

  void _comicWord(
    String text,
    double x,
    double y, {
    bool heavy = false,
    bool special = false,
    bool hurt = false,
    double? fontSize,
  }) {
    if (text.isEmpty) return;
    final color = hurt
        ? const Color(0xFFFF6B6B)
        : (special
              ? const Color(0xFFFFE15A)
              : (heavy ? const Color(0xFFFFB23E) : const Color(0xFFFFF07A)));
    _fxFront.add(
      ComicTextVfx(
        x: x,
        y: y,
        text: text,
        color: color,
        fontSize: fontSize ?? (special ? 44 : (heavy ? 36 : 29)),
        rotation: (_rng.nextDouble() - 0.5) * 0.24,
        rise: 42 + _rng.nextDouble() * 12,
        life: special ? 0.78 : 0.60,
        strokeWidth: special ? 7 : 6,
      ),
    );
  }

  void _spawnSpecialAfterimage(Fighter p) {
    final frames = sprites.special;
    final index = ((p.stateTime / kSpecialDuration) * frames.length)
        .floor()
        .clamp(0, frames.length - 1)
        .toInt();
    _fxBack.add(
      AfterimageVfx(
        sprite: frames[index],
        x: p.x,
        y: p.y,
        z: p.z,
        facing: p.facing,
        figureHeight: GameSprites.specialFigureHeight,
        color: _flame,
        sourceWidth: GameSprites.animWidth,
        sourceHeight: GameSprites.animHeight,
        alphaScale: 0.44,
        life: 0.28,
      ),
    );
  }

  void _spawnSpecialFlames(Fighter p, int count) {
    final centerY = p.y - 92 * depthScaleAt(p.y);
    for (var i = 0; i < count; i++) {
      final angle = _rng.nextDouble() * math.pi * 2;
      final radius = 26 + _rng.nextDouble() * 72;
      _fxFront.add(
        FlameMoteVfx(
          x: p.x + math.cos(angle) * radius,
          y: centerY + math.sin(angle) * radius * 0.72 + 22,
          vx: (_rng.nextDouble() * 2 - 1) * 105 + p.facing * 55,
          vy: -40 - _rng.nextDouble() * 135,
          size: 8 + _rng.nextDouble() * 11,
          life: 0.42 + _rng.nextDouble() * 0.34,
          seed: _rng.nextInt(1000),
        ),
      );
    }
  }

  void _syncHud() {
    Fighter? boss;
    for (final enemy in enemies) {
      if (enemy.isBoss && enemy.hp > 0) {
        boss = enemy;
        break;
      }
    }
    final next = HudData(
      hp: player.hp.round(),
      trailingHp: player.trailingHp.round(),
      maxHp: player.maxHp.round(),
      rage: rage.value.round(),
      plasmaCharges: plasma.charges,
      plasmaRecharge: plasma.rechargeFraction,
      maxPlasmaCharges: plasma.maxCharges,
      guarding: player.state == FighterState.guard,
      score: baseScore,
      lives: lives,
      combo: combo.count >= 2 ? combo.count : 0,
      comboFraction: combo.fraction,
      style: combo.grade,
      wave: waveIndex + 1,
      waveCount: kWaves.length,
      district: districtNameAt(_camX),
      difficulty: difficulty,
      timeSeconds: playTime.floor(),
      advance: awaitingAdvance && phase == GamePhase.active,
      banner: _banner,
      bannerSub: _bannerSub,
      bannerToken: _bannerToken,
      bossName: boss?.ed.name ?? '',
      bossHp: boss?.hp.round() ?? 0,
      bossTrailingHp: boss?.trailingHp.round() ?? 0,
      bossMaxHp: boss?.maxHp.round() ?? 0,
      bossEnraged: boss?.enraged ?? false,
      phase: phase,
      flashToken: _flashToken,
      specialToken: _specialToken,
      fightToken: _fightToken,
      parryToken: _parryToken,
      breakToken: _breakToken,
    );
    if (next != hud.value) hud.value = next;
  }

  // -------------------------------------------------------------------------
  // Rendering: 3-district neon harbor street + wet reflections + weather
  // -------------------------------------------------------------------------

  void renderBackground(Canvas canvas) {
    final bg = sprites.background;
    for (var seg = 0; seg < kStreetSegments; seg++) {
      final offset = seg * kViewWidth;
      if ((offset + kViewWidth / 2 - _camX).abs() > kViewWidth * 1.2) continue;
      bg.render(
        canvas,
        position: Vector2(offset, 0),
        size: Vector2(kViewWidth, kViewHeight),
      );

      // Subtle district atmosphere tint (Arcade Row cyan, Kingpin's Pier storm violet).
      if (seg == 1) {
        canvas.drawRect(
          Rect.fromLTWH(offset, 0, kViewWidth, kViewHeight),
          Paint()
            ..color = const Color(0x1426D0FF)
            ..blendMode = BlendMode.plus,
        );
      } else if (seg == 2) {
        canvas.drawRect(
          Rect.fromLTWH(offset, 0, kViewWidth, kViewHeight),
          Paint()
            ..color = const Color(0x1CA838FF)
            ..blendMode = BlendMode.plus,
        );
      }

      final slow = _wallTime;
      final lampColor = seg == 2
          ? const Color(0xFFFF7AE6)
          : const Color(0xFFFFC46B);
      _glow(
        canvas,
        offset + 822,
        198,
        255,
        lampColor,
        0.10 + 0.025 * math.sin(slow * 2.1 + seg),
      );
      _glow(
        canvas,
        offset + 880,
        298,
        80,
        const Color(0xFFFF6AD5),
        0.17 * _flicker(1.7, 0.3, seg),
      );
      _glow(
        canvas,
        offset + 956,
        334,
        98,
        const Color(0xFF52E7FF),
        0.17 * _flicker(2.3, 1.1, seg),
      );
      _glow(
        canvas,
        offset + 988,
        252,
        92,
        const Color(0xFFFF6B4A),
        0.17 * _flicker(1.9, 3.7, seg),
      );

      // Wet-asphalt neon sign sheen pools across the road plane.
      _streetSheen(
        canvas,
        offset + 822,
        626,
        155,
        26,
        lampColor,
        0.06 * _flicker(1.5, 0.2, seg),
      );
      _streetSheen(
        canvas,
        offset + 884,
        648,
        96,
        19,
        const Color(0xFFFF6AD5),
        0.08 * _flicker(1.7, 0.3, seg),
      );
      _streetSheen(
        canvas,
        offset + 956,
        652,
        114,
        21,
        const Color(0xFF52E7FF),
        0.085 * _flicker(2.3, 1.1, seg),
      );
    }

    // Distant storm lightning flash during Big Malik entrance / overdrive / K.O.
    if (_lightningFlash > 0.01) {
      canvas.drawRect(
        Rect.fromLTWH(_camX - kViewWidth / 2 - 40, 0, kViewWidth + 80, kViewHeight),
        Paint()
          ..color = const Color(0xFFE5C8FF)
              .withValues(alpha: _lightningFlash * 0.24)
          ..blendMode = BlendMode.plus,
      );
    }

    // Neon night drizzle streaks & floating harbor motes within camera view.
    final viewLeft = _camX - kViewWidth / 2 - 40;
    final motePaint = Paint();
    final rainPaint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 48; i++) {
      final seed = i * 7.31 + 1.7;
      final relX = ((seed * 137.7 - _wallTime * (22 + (i % 5) * 9)) %
                  (kViewWidth + 80) +
              (kViewWidth + 80)) %
          (kViewWidth + 80);
      final x = viewLeft + relX;
      if (i % 3 == 0) {
        final ry = (90 + (i * 83.7) + _wallTime * (255 + (i % 4) * 42)) % 600;
        rainPaint
          ..color = const Color(0xFF9FD8FF).withValues(alpha: 0.16)
          ..strokeWidth = 1.25;
        canvas.drawLine(Offset(x, ry), Offset(x - 4.0, ry + 20.0), rainPaint);
      } else {
        final y =
            150 + (i * 97.3) % 510 + math.sin(_wallTime * 0.7 + i * 1.3) * 16;
        final alpha =
            0.10 + 0.12 * (0.5 + 0.5 * math.sin(_wallTime * 1.1 + i * 2.1));
        motePaint.color =
            (i % 5 == 0 ? const Color(0xFFFFB46B) : const Color(0xFF9FD8FF))
                .withValues(alpha: alpha);
        canvas.drawRect(Rect.fromLTWH(x, y, 2.2, 2.2), motePaint);
      }
    }
  }

  double _flicker(double speed, double phase, int segment) {
    final a = math.sin(_wallTime * speed + phase + segment * 1.7);
    final b = math.sin(_wallTime * speed * 3.7 + phase * 2.3 + segment);
    return (0.82 + 0.18 * a + 0.05 * b).clamp(0.55, 1.1).toDouble();
  }

  void _glow(
    Canvas canvas,
    double cx,
    double cy,
    double radius,
    Color color,
    double alpha,
  ) {
    if (alpha <= 0.005) return;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha.clamp(0.0, 0.3)),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(rect),
    );
  }

  void _streetSheen(
    Canvas canvas,
    double cx,
    double cy,
    double rx,
    double ry,
    Color color,
    double alpha,
  ) {
    if (alpha <= 0.004) return;
    final rect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: rx * 2,
      height: ry * 2,
    );
    canvas.drawOval(
      rect,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha.clamp(0.0, 0.22)),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(rect),
    );
  }

  // -------------------------------------------------------------------------
  // Rendering: Wet-puddle reflections, bullseye telegraphs, actors & FX
  // -------------------------------------------------------------------------

  void renderActors(Canvas canvas) {
    // 1. Wet-asphalt vertically-mirrored sprite reflections on the road plane!
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(
        _camX - kViewWidth / 2 - 80,
        kLaneTop - 6,
        kViewWidth + 160,
        kViewHeight - kLaneTop + 20,
      ),
    );
    if (player.hp > 0 || player.state == FighterState.down) {
      _drawWetReflection(canvas, player);
    }
    for (final enemy in enemies) {
      if ((enemy.x - _camX).abs() > kViewWidth / 2 + 220) continue;
      _drawWetReflection(canvas, enemy);
    }
    canvas.restore();

    // 2. Boss Meteor Slam bullseye warning reticles on the asphalt.
    for (final enemy in enemies) {
      if (enemy.state == FighterState.bossLeap && enemy.hp > 0) {
        _drawMeteorBullseye(canvas, enemy);
      }
    }

    // 3. Back-layer ground rings and dust.
    for (final fx in _fxBack) {
      fx.render(canvas);
    }

    // 4. Depth-sorted actors, pickups, and plasma bolts.
    final drawables = <_Drawable>[];
    for (final pickup in pickups) {
      if ((pickup.x - _camX).abs() > kViewWidth / 2 + 90) continue;
      drawables.add(_Drawable(pickup.y, (c) => _drawPickup(c, pickup)));
    }
    if (player.hp > 0 || player.state == FighterState.down) {
      drawables.add(_Drawable(player.y, (c) => _drawFighter(c, player)));
    }
    for (final enemy in enemies) {
      if ((enemy.x - _camX).abs() > kViewWidth / 2 + 240) continue;
      drawables.add(_Drawable(enemy.y, (c) => _drawFighter(c, enemy)));
    }
    for (final bolt in bolts) {
      if ((bolt.x - _camX).abs() > kViewWidth / 2 + 110) continue;
      drawables.add(_Drawable(bolt.y, (c) => _drawPlasmaBolt(c, bolt)));
    }
    drawables.sort((a, b) => a.y.compareTo(b.y));
    for (final drawable in drawables) {
      drawable.draw(canvas);
    }

    // 5. Front-layer sparks, swing smears, comic impact callouts.
    for (final fx in _fxFront) {
      fx.render(canvas);
    }

    // 6. World-space pulsing lane chevrons when advancing to next wave.
    if (awaitingAdvance && phase == GamePhase.active) {
      final baseX = math.min(kWorldWidth - 70.0, _camX + kViewWidth / 2 - 76);
      final pulse = 0.5 + 0.5 * math.sin(_wallTime * 8.5);
      const arrowY = (kLaneTop + kLaneBottom) / 2;
      for (var i = 0; i < 3; i++) {
        final wave = (_wallTime * 3.8 + i * 0.35) % 1.0;
        final x = baseX + i * 16 + pulse * 6;
        final path = Path()
          ..moveTo(x - 10, arrowY - 18)
          ..lineTo(x + 8, arrowY)
          ..lineTo(x - 10, arrowY + 18)
          ..lineTo(x - 2, arrowY)
          ..close();
        canvas.drawPath(
          path,
          Paint()
            ..color = _gold.withValues(alpha: 0.28 + 0.48 * (1 - wave))
            ..blendMode = BlendMode.plus,
        );
      }
    }
  }

  void _drawWetReflection(Canvas canvas, Fighter f) {
    if (f.z > 90) return;
    final depth = depthScaleAt(f.y);
    final frame = _frameFor(f);
    final scale = kBaseFighterHeight * f.size * depth / frame.figureHeight;
    final drawW = frame.sourceWidth * scale;
    final drawH = frame.sourceHeight * scale;
    final fade = (1 - f.z / 90).clamp(0.0, 1.0) *
        (!f.isPlayer && f.dead && f.downTimer < 0.32
            ? (f.downTimer / 0.32).clamp(0.0, 1.0)
            : 1.0);
    if (fade <= 0.02) return;

    final paint = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false
      ..color = Colors.white.withValues(alpha: 0.13 * fade)
      ..colorFilter = !f.isPlayer
          ? ColorFilter.matrix(f.ed.tintMatrix)
          : const ColorFilter.mode(Color(0xFF7AC8FF), BlendMode.modulate);

    final renderFacing = frame.facingOverride ?? f.facing;
    canvas.save();
    canvas.translate(
      f.x + math.sin(_wallTime * 5 + f.y * 0.1) * 1.4,
      f.y + 4 + f.z * 0.22,
    );
    canvas.scale(renderFacing.toDouble(), -0.40);
    frame.sprite.render(
      canvas,
      position: Vector2.zero(),
      size: Vector2(drawW, drawH),
      anchor: Anchor.bottomCenter,
      overridePaint: paint,
    );
    canvas.restore();
  }

  void _drawMeteorBullseye(Canvas canvas, Fighter boss) {
    final pulse = 0.55 + 0.45 * math.sin(_wallTime * 26);
    final center = Offset(boss.targetX, boss.targetY);
    for (final r in [78.0, 44.0, 16.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: center, width: r * 2, height: r * 0.72),
        Paint()
          ..color = const Color(0xFFFF42A8).withValues(alpha: 0.58 * pulse)
          ..style = PaintingStyle.stroke
          ..strokeWidth = r == 78.0 ? 4.0 : 2.5
          ..blendMode = BlendMode.plus,
      );
    }
  }

  void _drawPickup(Canvas canvas, PickupItem pickup) {
    if (pickup.age > kPickupLife - 3 && ((pickup.age * 9).floor().isEven)) {
      return;
    }
    final sprite = sprites.pickups[pickup.kind]!;
    final bob = pickup.z > 0
        ? 0.0
        : math.sin(pickup.age * 4.2 + pickup.x * 0.01) * 3.2;
    final groundY = pickup.y;
    final centerY = groundY - pickup.z - 24 + bob;

    final sh = 1 - (pickup.z.clamp(0.0, 80.0) / 80) * 0.45;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(pickup.x, groundY + 1),
        width: 40 * sh,
        height: 11 * sh,
      ),
      Paint()..color = const Color(0x55000000),
    );

    final haloColor = switch (pickup.kind) {
      PickupKind.hotdog => const Color(0xFF7DFF8A),
      PickupKind.tape => const Color(0xFFFFE070),
      PickupKind.energy => const Color(0xFFFF9A4D),
    };
    final pulse = 0.75 + 0.25 * math.sin(pickup.age * 6);
    canvas.drawCircle(
      Offset(pickup.x, centerY),
      20 + 4 * pulse,
      Paint()
        ..color = haloColor.withValues(alpha: 0.22 * pulse)
        ..blendMode = BlendMode.plus
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawCircle(
      Offset(pickup.x, centerY),
      15,
      Paint()
        ..color = haloColor.withValues(alpha: 0.35 * pulse)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    sprite.render(
      canvas,
      position: Vector2(pickup.x, centerY + 17),
      size: Vector2(36, 36),
      anchor: Anchor.bottomCenter,
      overridePaint: Paint()..filterQuality = FilterQuality.none,
    );
  }

  void _drawPlasmaBolt(Canvas canvas, PlasmaBolt bolt) {
    final depth = depthScaleAt(bolt.y);
    final center = Offset(bolt.x, bolt.y - bolt.z);
    // The orb core sits at x=64 of the 96px logical canvas, leaving room for
    // the trail behind it: anchor that core on the bolt's world position.
    const artAnchor = Anchor(2 / 3, 0.5);
    final sizeScale = bolt.reflected ? 1.16 : (bolt.fromPlayer ? 1.0 : 0.92);
    final frameSize = Vector2(
      kEnergyOrbWidth * depth * sizeScale,
      kEnergyOrbHeight * depth * sizeScale,
    );

    final glowColor = bolt.reflected
        ? _gold
        : (bolt.fromPlayer ? _cyan : _enemyPlasma);
    final filter = bolt.reflected
        ? const ColorFilter.matrix(_reflectedBoltMatrix)
        : (bolt.fromPlayer ? null : const ColorFilter.matrix(_enemyBoltMatrix));
    final pixelPaint = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false
      ..colorFilter = filter;

    void renderSprite(Sprite sprite) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.scale(bolt.facing.toDouble(), 1);
      sprite.render(
        canvas,
        position: Vector2.zero(),
        size: frameSize,
        anchor: artAnchor,
        overridePaint: pixelPaint,
      );
      canvas.restore();
    }

    // Dissolve: the orb stays at the impact point and breaks into fragments.
    if (bolt.consumed) {
      final frames = sprites.energyOrbBurst;
      if (frames.isEmpty) return;
      final p = (bolt.hitAge / kEnergyOrbDissolveTime).clamp(0.0, 1.0);
      final frameIndex = math.min(frames.length - 1, (p * frames.length).floor());
      final flash = (1 - p) * (1 - p);
      canvas.drawCircle(
        center,
        30 * depth * (1 + 0.4 * p),
        Paint()
          ..blendMode = BlendMode.plus
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16)
          ..color = glowColor.withValues(alpha: 0.32 * flash),
      );
      renderSprite(frames[frameIndex]);
      return;
    }

    final launching = bolt.age < kEnergyOrbAccelTime;
    final frames = launching ? sprites.energyOrbLaunch : sprites.energyOrbFlight;
    if (frames.isEmpty) return;
    final int frameIndex;
    if (launching) {
      frameIndex = math.min(
        frames.length - 1,
        (bolt.age / kEnergyOrbAccelTime * frames.length).floor(),
      );
    } else {
      final flightAge = bolt.age - kEnergyOrbAccelTime;
      frameIndex = (flightAge * kEnergyOrbFlightFps).floor() % frames.length;
    }
    final speed = (bolt.vx.abs() / kEnergyOrbSpeed).clamp(0.0, 1.0);
    final pulse = 0.88 + 0.12 * math.sin(bolt.age * 26 + bolt.x * 0.015);

    // Wet street reflection directly below the bolt for crisp lane reading.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(bolt.x, bolt.y + 3),
        width: 58 * depth * pulse,
        height: 14 * depth * pulse,
      ),
      Paint()
        ..blendMode = BlendMode.plus
        ..color = glowColor.withValues(alpha: 0.25 * pulse),
    );

    // Soft electric halo that swells as the orb accelerates.
    canvas.drawCircle(
      center,
      (32 + 10 * speed) * depth * pulse,
      Paint()
        ..blendMode = BlendMode.plus
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20)
        ..color = glowColor.withValues(alpha: 0.25 + 0.12 * speed),
    );

    renderSprite(frames[frameIndex]);
  }

  _Frame _spriteFrame(
    Sprite sprite,
    double figureHeight, {
    double bob = 0,
    double poseHeightRatio = 1.0,
  }) {
    final source = sprite.srcSize;
    return _Frame(
      sprite,
      figureHeight,
      source.x,
      source.y,
      bob: bob,
      poseHeightRatio: poseHeightRatio,
    );
  }

  _Frame _energyFrame(int dir, int armIndex, int frameIndex, {double bob = 0}) {
    final frames = armIndex == 0 ? sprites.energyLeftArm : sprites.energyRightArm;
    return _Frame(
      frames[frameIndex.clamp(0, frames.length - 1)],
      GameSprites.energyCastFigureHeight,
      GameSprites.energyCastWidth,
      GameSprites.energyCastHeight,
      bob: bob,
      facingOverride: dir >= 0 ? 1 : -1,
    );
  }

  _Frame _punchFrame(int index, {double bob = 0}) {
    final frames = sprites.punchFrames;
    return _Frame(
      frames[index.clamp(0, frames.length - 1)],
      GameSprites.punchFigureHeight,
      GameSprites.actionWidth,
      GameSprites.actionHeight,
      bob: bob,
    );
  }

  _Frame _uppercutFrame(int index, {double bob = 0}) {
    final frames = sprites.uppercutFrames;
    return _Frame(
      frames[index.clamp(0, frames.length - 1)],
      GameSprites.punchFigureHeight,
      GameSprites.actionWidth,
      GameSprites.uppercutHeight,
      bob: bob,
    );
  }

  _Frame _swingFrame(int index, {double bob = 0}) {
    final frames = sprites.swingFrames;
    return _Frame(
      frames[index.clamp(0, frames.length - 1)],
      GameSprites.punchFigureHeight,
      GameSprites.actionWidth,
      GameSprites.actionHeight,
      bob: bob,
    );
  }

  _Frame _guardFrame(int index, {double bob = 0}) {
    final frames = sprites.guardFrames;
    return _Frame(
      frames[index.clamp(0, frames.length - 1)],
      GameSprites.readyFigureHeight,
      GameSprites.actionWidth,
      GameSprites.actionHeight,
      bob: bob,
    );
  }

  _Frame _counterFrame(int index, {double bob = 0}) {
    final frames = sprites.counterFrames;
    return _Frame(
      frames[index.clamp(0, frames.length - 1)],
      GameSprites.punchFigureHeight,
      GameSprites.actionWidth,
      GameSprites.actionHeight,
      bob: bob,
    );
  }

  _Frame _jumpKickFrame(int index, {double bob = 0}) {
    final frames = sprites.jumpKickFrames;
    return _Frame(
      frames[index.clamp(0, frames.length - 1)],
      GameSprites.jumpFigureHeight,
      GameSprites.actionWidth,
      GameSprites.actionHeight,
      bob: bob,
    );
  }

  _Frame _frameFor(Fighter f) {
    final S = sprites;
    switch (f.state) {
      case FighterState.idle:
        return _Frame(
          S.stance,
          GameSprites.stanceFigureHeight,
          GameSprites.actionWidth,
          GameSprites.actionHeight,
          bob: math.sin(f.animTime * 3.1 + (f.isPlayer ? 0 : 1.3)) * 1.3,
        );
      case FighterState.guard:
        if (f.guardHitTimer > 0) {
          return _guardFrame(2); // Deep block impact brace recoil!
        }
        if (f.parryWindowTimer > 0) {
          return _guardFrame(3); // Alert parry-ready flash poise!
        }
        return _guardFrame(f.stateTime < 0.055 ? 0 : 1);
      case FighterState.counter:
        final t = (f.stateTime / kCounterDuration).clamp(0.0, 0.999);
        final idx = t < 0.14
            ? 0
            : (t < 0.28
                ? 1
                : (t < 0.42
                    ? 2
                    : (t < 0.72 ? 3 : (t < 0.88 ? 4 : 5))));
        return _counterFrame(idx);
      case FighterState.dash:
        return _Frame(
          S.runFrames[6],
          GameSprites.runFigureHeight,
          GameSprites.runWidth,
          GameSprites.runHeight,
        );
      case FighterState.walk:
        final startDur = S.walkStart.length / kWalkCycleFps;
        if (f.walkTime < startDur) {
          final index = (f.walkTime * kWalkCycleFps)
              .floor()
              .clamp(0, S.walkStart.length - 1);
          return _Frame(
            S.walkStart[index],
            GameSprites.walkFigureHeight,
            GameSprites.walkWidth,
            GameSprites.walkHeight,
          );
        }
        final loopTime = f.walkTime - startDur;
        final index = (loopTime * kWalkCycleFps).floor() % S.walkFrames.length;
        return _Frame(
          S.walkFrames[index],
          GameSprites.walkFigureHeight,
          GameSprites.walkWidth,
          GameSprites.walkHeight,
        );
      case FighterState.run:
        final index = (f.runTime * kRunCycleFps).floor() % S.runFrames.length;
        return _Frame(
          S.runFrames[index],
          GameSprites.runFigureHeight,
          GameSprites.runWidth,
          GameSprites.runHeight,
        );
      case FighterState.bossLeap:
        // Smooth 5-stage airborne arc: launch, rising leap, apex tuck,
        // apex uncoil, and descent brace dropping onto the bullseye.
        final idx = f.vz > 380
            ? 3
            : (f.vz > 160
                ? 4
                : (f.vz > -120 ? 6 : (f.vz > -340 ? 7 : 8)));
        return _spriteFrame(S.jumpFrames[idx], GameSprites.jumpFigureHeight);
      case FighterState.jump:
        // Touchdown squash (frame 10) rebounds into half-rise (frame 11) before
        // returning to idle guard.
        if (f.landing) {
          final landProgress =
              (1 - f.landTimer / kJumpLandingTime).clamp(0.0, 0.999);
          final landIndex = landProgress < 0.55 ? 10 : 11;
          return _spriteFrame(
            S.jumpFrames[landIndex],
            GameSprites.jumpFigureHeight,
          );
        }
        if (f.airAttackUsed) {
          final airIdx = f.airAttackTimer < kAirAttackActiveAt * 0.55
              ? 0
              : (f.airAttackTimer < kAirAttackActiveAt
                  ? 1
                  : (f.airAttackTimer < kAirAttackActiveAt + 0.22 ? 2 : 3));
          return _jumpKickFrame(airIdx);
        }
        // Physics-synced 8-frame flight arc across frames 2..9:
        // takeoff crouch -> launch -> rising leap -> rising tuck -> apex tuck
        // -> apex uncoil -> descent brace -> touchdown absorb.
        final flight = (f.stateTime / kJumpAirTime).clamp(0.0, 0.999);
        final int frameIndex;
        if (flight < 0.06) {
          frameIndex = 2;
        } else if (flight < 0.16) {
          frameIndex = 3;
        } else if (flight < 0.29) {
          frameIndex = 4;
        } else if (flight < 0.43) {
          frameIndex = 5;
        } else if (flight < 0.58) {
          frameIndex = 6;
        } else if (flight < 0.73) {
          frameIndex = 7;
        } else if (flight < 0.88) {
          frameIndex = 8;
        } else {
          frameIndex = 9;
        }
        return _spriteFrame(
          S.jumpFrames[frameIndex],
          GameSprites.jumpFigureHeight,
        );
      case FighterState.attack:
        if (f.isPlayer) {
          final spec = f.activeAttackSpec ?? kAttackChain[f.attackStep];
          if (spec.tag == 'left_uppercut' || spec.tag == 'uppercut') {
            if (f.stateTime < spec.activeAt) {
              // Capcom frame economy: 1 crisp Spring Coil anticipation (1),
              // then 1 blazing Explosive Snap Launch (2) into impact!
              final pre = (f.stateTime / spec.activeAt).clamp(0.0, 0.999);
              return _uppercutFrame(pre < 0.68 ? 1 : 2);
            }
            // Active Money Frame (3: Chin-Height IMPACT! held for heavy punch weight),
            // followed by Apex Overshoot (4) and Heavy Grounded Settle (5 -> swing_00)!
            final postDur = math.max(0.08, spec.duration - spec.activeAt);
            final post =
                ((f.stateTime - spec.activeAt) / postDur).clamp(0.0, 0.999);
            if (post < 0.44) {
              final pop = (post / 0.28).clamp(0.0, 1.0);
              return _uppercutFrame(3, bob: -4.5 * (1.0 - pop));
            }
            return _uppercutFrame(post < 0.74 ? 4 : 5);
          }
          if (spec.tag == 'right_swing') {
            if (f.stateTime < spec.activeAt) {
              // Snappy whip buildup from uppercut_05 into shoulder-height hook:
              // quick bridge (1), loaded windup (2), blazing 1-frame hook whip (3).
              final pre = (f.stateTime / spec.activeAt).clamp(0.0, 0.999);
              final idx = pre < 0.10
                  ? 0
                  : (pre < 0.42 ? 1 : (pre < 0.80 ? 2 : 3));
              return _swingFrame(idx);
            }
            final postDur = math.max(0.08, spec.duration - spec.activeAt);
            final post =
                ((f.stateTime - spec.activeAt) / postDur).clamp(0.0, 0.999);
            final idx =
                post < 0.36 ? 4 : (post < 0.62 ? 5 : (post < 0.82 ? 6 : 7));
            return _swingFrame(idx);
          }
          if (spec.tag == 'blitz') {
            if (f.stateTime < spec.activeAt) {
              final pre = (f.stateTime / spec.activeAt).clamp(0.0, 0.999);
              return _swingFrame(pre < 0.50 ? 2 : 3);
            }
            final postDur = math.max(0.08, spec.duration - spec.activeAt);
            final post =
                ((f.stateTime - spec.activeAt) / postDur).clamp(0.0, 0.999);
            final idx =
                post < 0.38 ? 4 : (post < 0.64 ? 5 : (post < 0.84 ? 6 : 7));
            return _swingFrame(idx);
          }
          final punchChainT = spec.chainAt ?? (spec.duration * 0.68);
          if (f.stateTime < spec.activeAt) {
            // Instant responsive launch through Coil -> Aim -> Explosive Drive.
            final pre = (f.stateTime / spec.activeAt).clamp(0.0, 0.999);
            final preIdx = pre < 0.34 ? 1 : (pre < 0.68 ? 2 : 3);
            return _punchFrame(preIdx);
          }
          if (f.stateTime < punchChainT) {
            final mid = ((f.stateTime - spec.activeAt) /
                    math.max(0.04, punchChainT - spec.activeAt))
                .clamp(0.0, 0.999);
            return _punchFrame(mid < 0.55 ? 4 : 5);
          }
          final rec = ((f.stateTime - punchChainT) /
                  math.max(0.04, spec.duration - punchChainT))
              .clamp(0.0, 0.999);
          return _punchFrame(rec < 0.50 ? 6 : 7);
        }
        if (f.currentMove == EnemyMove.plasmaShot ||
            f.currentMove == EnemyMove.twinOrbs) {
          // Recolored shooting-arm cycle: blast -> recoil -> recovery.
          final armIndex = f.currentMove == EnemyMove.twinOrbs ? 1 : 0;
          final frameIdx = f.stateTime < 0.14 ? 2 : (f.stateTime < 0.26 ? 3 : 4);
          return _energyFrame(f.facing, armIndex, frameIdx);
        }
        if (f.currentMove == EnemyMove.jumpKick && f.z > 6) {
          // Real flying jump kick silhouette for Neon Strikers!
          return _jumpKickFrame(f.stateTime < 0.08 ? 1 : 2);
        }
        if (f.currentMove == EnemyMove.counterStrike ||
            f.currentMove == EnemyMove.unblockableSmash ||
            f.currentMove == EnemyMove.kingpinRush) {
          if (f.stateTime < 0.06) return _swingFrame(3);
          final sp = ((f.stateTime - 0.06) / math.max(0.12, f.ed.recovery))
              .clamp(0.0, 0.999);
          return _swingFrame(
            sp < 0.36 ? 4 : (sp < 0.62 ? 5 : (sp < 0.84 ? 6 : 7)),
          );
        }
        if (f.stateTime < 0.05) {
          return _punchFrame(3);
        }
        final ePost = ((f.stateTime - 0.05) / math.max(0.08, f.ed.recovery))
            .clamp(0.0, 0.999);
        final eIdx =
            ePost < 0.32 ? 4 : (ePost < 0.56 ? 5 : (ePost < 0.80 ? 6 : 7));
        return _punchFrame(eIdx);
      case FighterState.windup:
        if (!f.isPlayer &&
            (f.currentMove == EnemyMove.plasmaShot ||
                f.currentMove == EnemyMove.twinOrbs)) {
          // Gathering and charging palm plasma before the shot.
          final armIndex = f.currentMove == EnemyMove.twinOrbs ? 1 : 0;
          return _energyFrame(
            f.facing,
            armIndex,
            f.stateTime < 0.2 ? 0 : 1,
            bob: math.sin(f.animTime * 42) * 1.0,
          );
        }
        if (!f.isPlayer && f.currentMove == EnemyMove.jumpKick) {
          return _spriteFrame(S.jumpFrames[2], GameSprites.jumpFigureHeight);
        }
        if (!f.isPlayer && f.currentMove == EnemyMove.meteorSlam) {
          return _spriteFrame(S.jumpFrames[2], GameSprites.jumpFigureHeight,
              bob: math.sin(f.animTime * 42) * 1.4);
        }
        if (!f.isPlayer &&
            (f.currentMove == EnemyMove.counterStrike ||
                f.currentMove == EnemyMove.unblockableSmash ||
                f.currentMove == EnemyMove.kingpinRush)) {
          return _swingFrame(2, bob: math.sin(f.animTime * 46) * 1.6);
        }
        return _Frame(
          S.windup,
          GameSprites.windupFigureHeight,
          GameSprites.actionWidth,
          GameSprites.actionHeight,
          bob: math.sin(f.animTime * 42) * 1.4,
        );
      case FighterState.special:
        final index = ((f.stateTime / kSpecialDuration) * S.special.length)
            .floor()
            .clamp(0, S.special.length - 1)
            .toInt();
        return _Frame(
          S.special[index],
          GameSprites.specialFigureHeight,
          GameSprites.animWidth,
          GameSprites.animHeight,
        );
      case FighterState.energy:
        // Click-driven alternating-arm cycle: five distinct poses per arm
        // (0 gather, 1 charge, 2 blast, 3 recoil, 4 recovery). With the queue
        // empty, ROCK holds the balanced recovery stance until either another
        // press chains the opposite arm or the hold expires into idle.
        final frameOffset = f.energyFiring
            ? (f.energyCycleTime / kEnergyCastFrameTime).floor().clamp(0, 4)
            : 4;
        return _energyFrame(f.energyFirstDir, f.energyActiveArm, frameOffset);
      case FighterState.hurt:
        // Hit-recoil poses from the knockdown sheet.
        return _spriteFrame(
          S.fallFrames[f.stateTime < 0.07 ? 0 : 1],
          GameSprites.fallFigureHeight,
        );
      case FighterState.stunned:
        // Dazed: rock between the two recoil poses.
        return _spriteFrame(
          S.fallFrames[(f.animTime * 5).floor().isEven ? 0 : 1],
          GameSprites.fallFigureHeight,
          bob: math.sin(f.animTime * 32) * 2.0,
        );
      case FighterState.down:
        // Tumble onto the ground, rest, then get back up during the final
        // kGetUpDuration of the down timer. A defeated fighter stays down.
        final canGetUp = !f.dead && (!f.isPlayer || !f.downLethal || lives > 0);
        if (canGetUp && f.downTimer > 0 && f.downTimer <= kGetUpDuration) {
          final progress = (1 - f.downTimer / kGetUpDuration).clamp(0.0, 0.999);
          final index = (progress * S.getUpFrames.length)
              .floor()
              .clamp(0, S.getUpFrames.length - 1)
              .toInt();
          final ratioIdx = (progress * GameSprites.getUpPoseHeightRatios.length)
              .floor()
              .clamp(0, GameSprites.getUpPoseHeightRatios.length - 1);
          return _spriteFrame(
            S.getUpFrames[index],
            GameSprites.getUpFigureHeight,
            poseHeightRatio: GameSprites.getUpPoseHeightRatios[ratioIdx],
          );
        }
        // The upright hit-recoil pose (frame 0) is used by the hurt state;
        // the knockdown opens on the stagger (frame 1) then tumbles.
        const firstFall = 1;
        final fallCount = S.fallFrames.length - firstFall;
        final fallProgress = (f.stateTime / kFallDuration).clamp(0.0, 0.999);
        final fallIndex =
            firstFall + (fallProgress * fallCount).floor().clamp(0, fallCount - 1);
        final ratioIdx = 1 +
            (fallProgress * (GameSprites.fallPoseHeightRatios.length - 1))
                .floor()
                .clamp(0, GameSprites.fallPoseHeightRatios.length - 2);
        return _spriteFrame(
          S.fallFrames[fallIndex],
          GameSprites.fallFigureHeight,
          poseHeightRatio: GameSprites.fallPoseHeightRatios[ratioIdx],
        );
    }
  }

  void _drawFighter(Canvas canvas, Fighter f) {
    final depth = depthScaleAt(f.y);
    final frame = _frameFor(f);
    final scale = kBaseFighterHeight * f.size * depth / frame.figureHeight;
    final drawW = frame.sourceWidth * scale;
    final drawH = frame.sourceHeight * scale;

    // Ground shadow.
    final zFactor = 1 - (f.z.clamp(0.0, 260.0) / 260.0) * 0.45;
    final tumbling = f.state == FighterState.down;
    // Fall/get-up poses go from upright to lying: widen the shadow as the
    // visible pose gets flatter so the wide lying frames stay grounded.
    final poseHeightRatio = tumbling
        ? frame.poseHeightRatio.clamp(0.25, 1.0).toDouble()
        : 1.0;
    final tumbleSpread = 1.0 + (1.0 - poseHeightRatio) * 2.64;
    final shadowW = 62 * f.size * depth * zFactor * tumbleSpread;
    final shadowH = 15 * f.size * depth * zFactor * (tumbling ? 1.15 : 1.0);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(f.x, f.y + 4),
        width: shadowW,
        height: shadowH,
      ),
      Paint()..color = Color.fromRGBO(0, 0, 0, 0.38 * (tumbling ? 0.72 : 1.0)),
    );

    // Enemy telegraph rings & crimson danger lane beneath winding-up enemies.
    if (!f.isPlayer && f.state == FighterState.windup && f.hp > 0) {
      final defType = f.currentMoveDefense;
      final isRanged =
          f.currentMove == EnemyMove.plasmaShot ||
          f.currentMove == EnemyMove.twinOrbs;
      final ringPulse = 0.55 + 0.45 * math.sin(f.animTime * 30);

      if (defType == AttackDefenseType.dodgeOnly) {
        const crimson = Color(0xFFFF2E55);
        final windupDur = _enemyWindupDuration(f);
        final t = (f.stateTime / windupDur).clamp(0.0, 1.0);
        // Crimson forward danger lane strip showing unblockable strike path!
        final laneLen =
            (f.currentMove == EnemyMove.kingpinRush ? 240.0 : 152.0) *
            f.size *
            depth;
        final laneH = 44.0 * f.size * depth;
        final laneRect = Rect.fromLTWH(
          f.facing > 0 ? f.x : f.x - laneLen,
          f.y - laneH * 0.5,
          laneLen,
          laneH,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(laneRect, const Radius.circular(12)),
          Paint()
            ..color = crimson.withValues(alpha: 0.16 + 0.22 * t)
            ..blendMode = BlendMode.plus,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(laneRect, const Radius.circular(12)),
          Paint()
            ..color = crimson.withValues(alpha: 0.65 * ringPulse)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6
            ..blendMode = BlendMode.plus,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(f.x, f.y + 2),
            width: (96 + 18 * t) * f.size * depth,
            height: (26 + 6 * t) * f.size * depth,
          ),
          Paint()
            ..color = crimson.withValues(alpha: 0.78 * ringPulse)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4.5
            ..blendMode = BlendMode.plus,
        );
      } else if (defType == AttackDefenseType.counterOnly) {
        final windupDur = _enemyWindupDuration(f);
        final t = (f.stateTime / windupDur).clamp(0.0, 1.0);
        // Golden contracting timing ring — tap Guard as it peaks!
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(f.x, f.y + 2),
            width: (132 - 42 * t) * f.size * depth,
            height: (36 - 12 * t) * f.size * depth,
          ),
          Paint()
            ..color = _gold.withValues(alpha: 0.78 * ringPulse)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4.2
            ..blendMode = BlendMode.plus,
        );
      } else if (f.isArmored || isRanged) {
        final color = isRanged
            ? _enemyPlasmaHot
            : (f.enraged ? const Color(0xFFFF4A8D) : _gold);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(f.x, f.y + 2),
            width: 92 * f.size * depth,
            height: 24 * f.size * depth,
          ),
          Paint()
            ..color = color.withValues(alpha: 0.55 * ringPulse)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5
            ..blendMode = BlendMode.plus,
        );
      }
    }

    // Active Guard / Perfect Parry / Counter energy aura around ROCK.
    if (f.isPlayer &&
        (f.state == FighterState.guard || f.state == FighterState.counter)) {
      final isCounter = f.state == FighterState.counter;
      final isParryActive = f.parryWindowTimer > 0;
      final isBrace = f.guardHitTimer > 0;
      final shieldColor = isCounter
          ? _gold
          : (isParryActive ? _gold : _cyanHot);
      final shieldY = f.y - 102 * depth;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(f.x + f.facing * (isCounter ? 24 : 14), shieldY),
          width: (isBrace ? 76 : 68) * depth,
          height: (isBrace ? 116 : 126) * depth,
        ),
        Paint()
          ..color = shieldColor.withValues(
            alpha: isCounter
                ? 0.55
                : (isParryActive ? 0.52 : (isBrace ? 0.44 : 0.26)),
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = (isCounter || isParryActive || isBrace) ? 4.2 : 2.5
          ..blendMode = BlendMode.plus,
      );
    }

    if (f.isPlayer && f.state == FighterState.special) {
      canvas.drawCircle(
        Offset(f.x, f.y - 90 * depth),
        84,
        Paint()
          ..blendMode = BlendMode.plus
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26)
          ..color = _flame.withValues(
            alpha: 0.34 + 0.1 * math.sin(f.animTime * 24),
          ),
      );
    }

    if (f.isPlayer && f.state == FighterState.energy) {
      // Cool blue aura behind the shooting clip; the clip itself carries the
      // palm plasma, so no extra hand glow is drawn on top.
      final pulse = 0.5 + 0.5 * math.sin(f.animTime * 36);
      canvas.drawCircle(
        Offset(f.x, f.y - 95 * depth),
        66,
        Paint()
          ..blendMode = BlendMode.plus
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24)
          ..color = _cyan.withValues(alpha: 0.15 + 0.06 * pulse),
      );
    }

    double alpha = 1;
    if (f.invuln > 0 &&
        f.state != FighterState.special &&
        f.state != FighterState.dash &&
        f.state != FighterState.down) {
      alpha = 0.58 + 0.24 * (0.5 + 0.5 * math.sin(f.animTime * 36));
    }
    if (!f.isPlayer && f.dead && f.downTimer < 0.32) {
      alpha *= (f.downTimer / 0.32).clamp(0.0, 1.0);
    }

    final flashing = f.hitFlash > 0;
    final rattleX = flashing ? math.sin(_wallTime * 115) * 2.8 : 0.0;
    double sx = 1.0;
    double sy = 1.0;
    if (f.state == FighterState.jump) {
      if (f.landing) {
        final lt = (f.landTimer / kJumpLandingTime).clamp(0.0, 1.0);
        sx = 1.0 + 0.08 * lt;
        sy = 1.0 - 0.08 * lt;
      } else if (f.vz > 460) {
        sx = 0.94;
        sy = 1.06;
      }
    }

    final Paint paint;
    if (flashing) {
      paint = Paint()
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false
        ..color = Colors.white.withValues(alpha: alpha)
        ..colorFilter = const ColorFilter.matrix(_hitFlashMatrix);
    } else if (!f.isPlayer) {
      paint = Paint()
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false
        ..color = Colors.white.withValues(alpha: alpha)
        ..colorFilter = ColorFilter.matrix(f.ed.tintMatrix);
    } else {
      paint = Paint()
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false
        ..color = Colors.white.withValues(alpha: alpha);
    }

    final renderFacing = frame.facingOverride ?? f.facing;
    canvas.save();
    canvas.translate(f.x + rattleX, f.y - f.z + frame.bob);
    canvas.scale(renderFacing.toDouble() * sx, sy);
    frame.sprite.render(
      canvas,
      position: Vector2.zero(),
      size: Vector2(drawW, drawH),
      anchor: Anchor.bottomCenter,
      overridePaint: paint,
    );
    canvas.restore();

    // Clear visual telegraph badges & glints above Counter-Only / Dodge-Only enemies!
    if (!f.isPlayer && f.state == FighterState.windup && f.hp > 0) {
      final defType = f.currentMoveDefense;
      if (defType == AttackDefenseType.counterOnly ||
          defType == AttackDefenseType.dodgeOnly) {
        final windupDur = _enemyWindupDuration(f);
        final t = (f.stateTime / windupDur).clamp(0.0, 1.0);
        final isDodge = defType == AttackDefenseType.dodgeOnly;
        final badgeColor = isDodge ? const Color(0xFFFF385C) : _gold;
        final headY = f.y - f.z - kBaseFighterHeight * f.size * depth;
        final glintX = f.x + f.facing * (24 * f.size * depth);
        final glintY = f.y - f.z - 118 * f.size * depth;

        // Sharp 4-point glint star on the enemy's fist/chest swelling toward impact!
        final r = (18 + 26 * Curves.easeOutCubic.transform(t)) * depth;
        final flare = Path()
          ..moveTo(glintX - r, glintY)
          ..lineTo(glintX, glintY - r * 0.22)
          ..lineTo(glintX + r, glintY)
          ..lineTo(glintX, glintY + r * 0.22)
          ..close()
          ..moveTo(glintX, glintY - r)
          ..lineTo(glintX + r * 0.22, glintY)
          ..lineTo(glintX, glintY + r)
          ..lineTo(glintX - r * 0.22, glintY)
          ..close();
        canvas.drawPath(
          flare,
          Paint()
            ..color = badgeColor.withValues(alpha: 0.72 + 0.28 * t)
            ..blendMode = BlendMode.plus,
        );
        canvas.drawCircle(
          Offset(glintX, glintY),
          6.5 * depth * (0.7 + 0.5 * t),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.92)
            ..blendMode = BlendMode.plus,
        );

        // Bold overhead telegraph callout ("COUNTER!" in gold or "! DODGE !" in crimson).
        final pulse = 0.94 + 0.14 * math.sin(f.animTime * 34);
        paintArcadeText(
          canvas,
          isDodge ? '! DODGE !' : 'COUNTER!',
          Offset(f.x, headY - 22 * depth),
          fontSize: 13.5,
          color: badgeColor,
          stroke: const Color(0xFF090A12),
          strokeWidth: 4.5,
          scale: pulse,
          fontFamily: 'PressStart',
        );
      }
    }

    // Orbiting dizzy stars when an enemy is Perfect-Parry stunned!
    if (!f.isPlayer && f.state == FighterState.stunned && f.hp > 0) {
      final headY = f.y - f.z - kBaseFighterHeight * f.size * depth - 8;
      for (var i = 0; i < 3; i++) {
        final ang = _wallTime * 7.5 + i * (math.pi * 2 / 3);
        final sxPos = f.x + math.cos(ang) * 22 * f.size;
        final syPos = headY + math.sin(ang) * 6;
        canvas.drawCircle(
          Offset(sxPos, syPos),
          3.2,
          Paint()..color = _cyanHot,
        );
      }
    }

    // Floating health + white damage-drain bar above wounded non-boss enemies.
    if (!f.isPlayer && !f.isBoss && f.hp > 0 && f.hp < f.maxHp) {
      final barW = 48.0 * f.size;
      const barH = 5.0;
      final topY = f.y - f.z - kBaseFighterHeight * f.size * depth - 12;
      final left = f.x - barW / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left - 1, topY - 1, barW + 2, barH + 2),
          const Radius.circular(2),
        ),
        Paint()..color = const Color(0xD8090910),
      );
      final trailW = math.max(0.0, barW * (f.trailingHp / f.maxHp));
      canvas.drawRect(
        Rect.fromLTWH(left, topY, trailW, barH),
        Paint()..color = const Color(0xCCFFFFFF),
      );
      final fillW = math.max(0.0, barW * (f.hp / f.maxHp));
      canvas.drawRect(
        Rect.fromLTWH(left, topY, fillW, barH),
        Paint()..color = f.ed.barColor,
      );
    }
  }
}

class _Frame {
  _Frame(
    this.sprite,
    this.figureHeight,
    this.sourceWidth,
    this.sourceHeight, {
    this.bob = 0,
    this.facingOverride,
    this.poseHeightRatio = 1.0,
  });

  final Sprite sprite;
  final double figureHeight;
  final double sourceWidth;
  final double sourceHeight;
  final double bob;
  final int? facingOverride;
  final double poseHeightRatio;
}

class _Drawable {
  _Drawable(this.y, this.draw);

  final double y;
  final void Function(Canvas canvas) draw;
}

class BackgroundLayer extends Component {
  BackgroundLayer(this.game);

  final HarborBrawlGame game;

  @override
  int get priority => -10;

  @override
  void render(Canvas canvas) {
    game.renderBackground(canvas);
  }
}

class ActorsLayer extends Component {
  ActorsLayer(this.game);

  final HarborBrawlGame game;

  @override
  void render(Canvas canvas) {
    game.renderActors(canvas);
  }
}
