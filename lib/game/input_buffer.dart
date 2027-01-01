/// Central input bridge between Flutter keyboard/touch controls and Flame.
///
/// Action presses carry a short expiration buffer (150ms) so button presses
/// made during hitstop freeze-frames or the last milliseconds of recovery
/// fire cleanly on the first legal frame instead of being dropped.
class InputBuffer {
  static const double bufferWindow = 0.15;

  bool left = false;
  bool right = false;
  bool up = false;
  bool down = false;
  bool guardHeld = false;

  /// Analog stick values from the floating touch joystick (-1..1).
  double stickX = 0;
  double stickY = 0;

  double _attackBuffer = 0;
  double _jumpBuffer = 0;
  double _specialBuffer = 0;
  double _energyBuffer = 0;
  int _energyPresses = 0;
  double _dashBuffer = 0;
  double _runBuffer = 0;
  double _parryTapWindow = 0;
  int _dashDirHint = 0;
  int _runDirHint = 0;

  // Double-tap left/right run detector for keyboard and touch stick play.
  int _lastTapDir = 0;
  double _doubleTapTimer = 0;

  double get axisX =>
      (stickX + (right ? 1 : 0) - (left ? 1 : 0)).clamp(-1.0, 1.0).toDouble();
  double get axisY =>
      (stickY + (down ? 1 : 0) - (up ? 1 : 0)).clamp(-1.0, 1.0).toDouble();

  bool get hasDirection => axisX.abs() > 0.05 || axisY.abs() > 0.05;

  bool get attackQueued => _attackBuffer > 0;
  bool get jumpQueued => _jumpBuffer > 0;
  bool get specialQueued => _specialBuffer > 0;
  bool get energyQueued => _energyBuffer > 0;
  bool get dashQueued => _dashBuffer > 0;
  bool get runQueued => _runBuffer > 0 && _runDirHint != 0;
  bool get parryJustPressed => _parryTapWindow > 0;
  int get dashDirectionHint => _dashDirHint;
  int get runDirectionHint => _runDirHint;

  void queueAttack() => _attackBuffer = bufferWindow;
  void queueJump() => _jumpBuffer = bufferWindow;
  void queueSpecial() => _specialBuffer = bufferWindow;
  void queueEnergy() {
    _energyBuffer = bufferWindow;
    _energyPresses = (_energyPresses + 1).clamp(0, 10);
  }

  /// Number of ENERGY presses since the last call (each press = one orb).
  int takeEnergyPresses() {
    final n = _energyPresses;
    _energyPresses = 0;
    _energyBuffer = 0;
    return n;
  }

  void queueDash([int dirHint = 0]) {
    _dashBuffer = bufferWindow;
    _dashDirHint = dirHint;
  }

  void queueRun(int dir) {
    if (dir == 0) return;
    _runBuffer = bufferWindow;
    _runDirHint = dir > 0 ? 1 : -1;
  }

  void setGuard(bool held) {
    if (held && !guardHeld) {
      _parryTapWindow = 0.18;
    }
    guardHeld = held;
  }

  /// Registers a fresh left/right press or stick flick.
  ///
  /// While GUARD is held, a fresh direction triggers a Step-Dash that way
  /// (guard + direction = dash). Otherwise it feeds the double-tap run detector.
  void registerDirectionTap(int dir) {
    if (dir != 0 && guardHeld) {
      queueDash(dir > 0 ? 1 : -1);
      _lastTapDir = 0;
      _doubleTapTimer = 0;
      return;
    }
    if (dir != 0 && dir == _lastTapDir && _doubleTapTimer > 0) {
      queueRun(dir);
      _lastTapDir = 0;
      _doubleTapTimer = 0;
    } else if (dir != 0) {
      _lastTapDir = dir;
      _doubleTapTimer = 0.28;
    }
  }

  bool consumeAttack() {
    if (_attackBuffer <= 0) return false;
    _attackBuffer = 0;
    return true;
  }

  bool consumeJump() {
    if (_jumpBuffer <= 0) return false;
    _jumpBuffer = 0;
    return true;
  }

  bool consumeSpecial() {
    if (_specialBuffer <= 0) return false;
    _specialBuffer = 0;
    return true;
  }

  bool consumeEnergy() {
    if (_energyBuffer <= 0) return false;
    _energyBuffer = 0;
    if (_energyPresses > 0) _energyPresses--;
    return true;
  }

  bool consumeDash() {
    if (_dashBuffer <= 0) return false;
    _dashBuffer = 0;
    return true;
  }

  /// Consumes a buffered double-tap run direction (`-1` left, `1` right, or `0`).
  int consumeRun() {
    if (_runBuffer <= 0 || _runDirHint == 0) return 0;
    final dir = _runDirHint;
    _runBuffer = 0;
    _runDirHint = 0;
    return dir;
  }

  void consumeParryTap() {
    _parryTapWindow = 0;
  }

  void tick(double dt) {
    if (_attackBuffer > 0) _attackBuffer = (_attackBuffer - dt).clamp(0.0, 1.0);
    if (_jumpBuffer > 0) _jumpBuffer = (_jumpBuffer - dt).clamp(0.0, 1.0);
    if (_specialBuffer > 0) {
      _specialBuffer = (_specialBuffer - dt).clamp(0.0, 1.0);
    }
    if (_energyBuffer > 0) {
      _energyBuffer = (_energyBuffer - dt).clamp(0.0, 1.0);
      if (_energyBuffer <= 0) _energyPresses = 0;
    }
    if (_dashBuffer > 0) _dashBuffer = (_dashBuffer - dt).clamp(0.0, 1.0);
    if (_runBuffer > 0) {
      _runBuffer = (_runBuffer - dt).clamp(0.0, 1.0);
      if (_runBuffer <= 0) _runDirHint = 0;
    }
    if (_parryTapWindow > 0) {
      _parryTapWindow = (_parryTapWindow - dt).clamp(0.0, 1.0);
    }
    if (_doubleTapTimer > 0) {
      _doubleTapTimer = (_doubleTapTimer - dt).clamp(0.0, 1.0);
      if (_doubleTapTimer <= 0) _lastTapDir = 0;
    }
  }

  void clearHeld() {
    left = false;
    right = false;
    up = false;
    down = false;
    guardHeld = false;
    stickX = 0;
    stickY = 0;
  }

  void clearQueued() {
    _attackBuffer = 0;
    _jumpBuffer = 0;
    _specialBuffer = 0;
    _energyBuffer = 0;
    _energyPresses = 0;
    _dashBuffer = 0;
    _runBuffer = 0;
    _parryTapWindow = 0;
    _dashDirHint = 0;
    _runDirHint = 0;
    _lastTapDir = 0;
    _doubleTapTimer = 0;
  }
}
