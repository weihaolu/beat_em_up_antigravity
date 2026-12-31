import 'package:flutter/material.dart';

import '../game/input_buffer.dart';
import 'arcade_theme.dart';

/// Finger-down mobile touch overlay: floating analog joystick bottom-left and
/// PUNCH / JUMP / PARRY / DASH / PLASMA / FLAME cluster bottom-right.
class TouchControls extends StatelessWidget {
  const TouchControls({
    super.key,
    required this.input,
    required this.specialReady,
    required this.breakReady,
    required this.plasmaReady,
  });

  final InputBuffer input;
  final bool specialReady;
  final bool breakReady;
  final bool plasmaReady;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(left: 20, bottom: 16, child: _Joystick(input: input)),
        Positioned(
          right: 14,
          bottom: 12,
          child: SizedBox(
            width: 368,
            height: 232,
            child: Stack(
              children: [
                // DASH button
                Positioned(
                  left: 0,
                  bottom: 62,
                  child: _ActionButton(
                    letter: 'SHF',
                    caption: 'DASH',
                    size: 64,
                    accent: ArcadeColors.cyan,
                    onDown: input.queueDash,
                  ),
                ),
                // JUMP button
                Positioned(
                  left: 52,
                  bottom: 138,
                  child: _ActionButton(
                    letter: 'K',
                    caption: 'JUMP',
                    size: 72,
                    accent: ArcadeColors.cyan,
                    onDown: input.queueJump,
                  ),
                ),
                // GUARD / PARRY holdable button
                Positioned(
                  left: 142,
                  bottom: 146,
                  child: _ActionButton(
                    letter: 'U',
                    caption: 'PARRY',
                    size: 72,
                    accent: ArcadeColors.green,
                    onDown: () => input.setGuard(true),
                    onUp: () => input.setGuard(false),
                  ),
                ),
                // PLASMA button
                Positioned(
                  right: 18,
                  bottom: 128,
                  child: _ActionButton(
                    letter: 'I',
                    caption: 'PLASMA',
                    size: 76,
                    accent: plasmaReady
                        ? ArcadeColors.electric
                        : ArcadeColors.dim,
                    onDown: input.queueEnergy,
                  ),
                ),
                // FLAME / BREAK button
                Positioned(
                  left: 82,
                  bottom: 8,
                  child: _ActionButton(
                    letter: 'L',
                    caption: specialReady
                        ? 'FLAME'
                        : (breakReady ? 'BREAK' : 'RAGE'),
                    size: 78,
                    accent: specialReady
                        ? ArcadeColors.amber
                        : (breakReady ? ArcadeColors.cyan : ArcadeColors.dim),
                    highlight: specialReady,
                    onDown: input.queueSpecial,
                  ),
                ),
                // Primary PUNCH button
                Positioned(
                  right: 4,
                  bottom: 10,
                  child: _ActionButton(
                    letter: 'J',
                    caption: 'PUNCH',
                    size: 96,
                    accent: ArcadeColors.gold,
                    onDown: input.queueAttack,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Joystick extends StatefulWidget {
  const _Joystick({required this.input});

  final InputBuffer input;

  @override
  State<_Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<_Joystick> {
  static const double _size = 176;
  static const double _knob = 72;
  static const double _maxTravel = 48;

  Offset _offset = Offset.zero;
  int? _pointer;
  int _stickZone = 0;

  void _update(Offset local) {
    const center = Offset(_size / 2, _size / 2);
    final delta = local - center;
    final distance = delta.distance;
    final clamped = distance > _maxTravel
        ? delta / distance * _maxTravel
        : delta;
    setState(() => _offset = clamped);
    final sx = clamped.dx / _maxTravel;
    widget.input.stickX = sx;
    widget.input.stickY = clamped.dy / _maxTravel;

    if (sx >= 0.65 && _stickZone != 1) {
      _stickZone = 1;
      widget.input.registerDirectionTap(1);
    } else if (sx <= -0.65 && _stickZone != -1) {
      _stickZone = -1;
      widget.input.registerDirectionTap(-1);
    } else if (sx.abs() < 0.30) {
      _stickZone = 0;
    }
  }

  void _release() {
    _pointer = null;
    _stickZone = 0;
    if (_offset == Offset.zero) return;
    setState(() => _offset = Offset.zero);
    widget.input.stickX = 0;
    widget.input.stickY = 0;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_pointer != null) return;
        _pointer = e.pointer;
        _update(e.localPosition);
      },
      onPointerMove: (e) {
        if (e.pointer == _pointer) _update(e.localPosition);
      },
      onPointerUp: (e) {
        if (e.pointer == _pointer) _release();
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) _release();
      },
      child: SizedBox(
        key: const ValueKey('touch-joystick'),
        width: _size,
        height: _size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: _size - 16,
              height: _size - 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ArcadeColors.ink.withValues(alpha: 0.52),
                border: Border.all(
                  color: ArcadeColors.gold.withValues(alpha: 0.55),
                  width: 3,
                ),
              ),
            ),
            Transform.translate(
              offset: _offset,
              child: Container(
                width: _knob,
                height: _knob,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ArcadeColors.gold.withValues(alpha: 0.88),
                  border: Border.all(color: ArcadeColors.ink, width: 3),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatefulWidget {
  const _ActionButton({
    required this.letter,
    required this.caption,
    required this.size,
    required this.accent,
    required this.onDown,
    this.onUp,
    this.highlight = false,
  });

  final String letter;
  final String caption;
  final double size;
  final Color accent;
  final VoidCallback onDown;
  final VoidCallback? onUp;
  final bool highlight;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _down = false;

  void _handleDown() {
    if (_down) return;
    setState(() => _down = true);
    widget.onDown();
  }

  void _handleUp() {
    if (!_down) return;
    setState(() => _down = false);
    widget.onUp?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => _handleDown(),
      onPointerUp: (_) => _handleUp(),
      onPointerCancel: (_) => _handleUp(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 70),
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _down
              ? widget.accent.withValues(alpha: 0.88)
              : ArcadeColors.ink.withValues(alpha: 0.72),
          border: Border.all(
            color: widget.accent,
            width: widget.highlight ? 4 : 3,
          ),
          boxShadow: widget.highlight
              ? [
                  BoxShadow(
                    color: widget.accent.withValues(alpha: 0.45),
                    blurRadius: 12,
                  ),
                ]
              : const [],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              widget.letter,
              style: arcadeDisplay(
                widget.size * 0.27,
                color: _down ? ArcadeColors.ink : widget.accent,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              widget.caption,
              style: arcadeLabel(
                7,
                color: _down ? ArcadeColors.ink : ArcadeColors.paper,
                height: 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
