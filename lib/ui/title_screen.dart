import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/hud_state.dart';
import 'arcade_theme.dart';
import 'battle_overlays.dart';

/// 1280x720 neon-noir Title Screen with Difficulty selector & Best Rank medal.
class TitleScreen extends StatefulWidget {
  const TitleScreen({
    super.key,
    required this.highScore,
    required this.bestRank,
    required this.difficulty,
    required this.soundOn,
    required this.onSelectDifficulty,
    required this.onStart,
    required this.onToggleSound,
    required this.onFirstInteraction,
  });

  final int highScore;
  final StageRank? bestRank;
  final Difficulty difficulty;
  final bool soundOn;
  final ValueChanged<Difficulty> onSelectDifficulty;
  final VoidCallback onStart;
  final VoidCallback onToggleSound;
  final VoidCallback onFirstInteraction;

  @override
  State<TitleScreen> createState() => _TitleScreenState();
}

class _TitleScreenState extends State<TitleScreen>
    with SingleTickerProviderStateMixin {
  final FocusNode _focusNode = FocusNode(debugLabel: 'title');
  late final AnimationController _heroBob = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat(reverse: true);
  bool _showHowTo = false;
  bool _interacted = false;

  @override
  void dispose() {
    _focusNode.dispose();
    _heroBob.dispose();
    super.dispose();
  }

  void _interact() {
    if (_interacted) return;
    _interacted = true;
    widget.onFirstInteraction();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape && _showHowTo) {
      setState(() => _showHowTo = false);
      return KeyEventResult.handled;
    }
    if (!_showHowTo &&
        (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyA)) {
      _interact();
      final idx =
          (widget.difficulty.index - 1 + Difficulty.values.length) %
          Difficulty.values.length;
      widget.onSelectDifficulty(Difficulty.values[idx]);
      return KeyEventResult.handled;
    }
    if (!_showHowTo &&
        (key == LogicalKeyboardKey.arrowRight ||
            key == LogicalKeyboardKey.keyD)) {
      _interact();
      final idx = (widget.difficulty.index + 1) % Difficulty.values.length;
      widget.onSelectDifficulty(Difficulty.values[idx]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.gameButtonA) {
      _interact();
      if (_showHowTo) {
        setState(() => _showHowTo = false);
      } else {
        widget.onStart();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyH) {
      _interact();
      setState(() => _showHowTo = !_showHowTo);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ArcadeColors.ink,
      child: StageBox(
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: 1280,
            height: 720,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) {
                _interact();
                _focusNode.requestFocus();
              },
              child: Focus(
                focusNode: _focusNode,
                autofocus: true,
                onKeyEvent: _onKey,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/images/street_bg.jpg',
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.medium,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Color(0xF5070912),
                            Color(0xEA0B0D1B),
                            Color(0x8A0B0D1B),
                            Color(0x280B0D1B),
                          ],
                          stops: [0.0, 0.42, 0.68, 1.0],
                        ),
                      ),
                    ),
                    Positioned(
                      right: 108,
                      top: 58,
                      child: CustomPaint(
                        size: const Size(430, 430),
                        painter: _NeonSunPainter(),
                      ),
                    ),
                    Positioned(
                      right: 112,
                      bottom: 22,
                      child: AnimatedBuilder(
                        animation: _heroBob,
                        builder: (context, child) {
                          final t = Curves.easeInOut.transform(_heroBob.value);
                          return Transform.translate(
                            offset: Offset(0, -5 + 10 * t),
                            child: child,
                          );
                        },
                        child: Image.asset(
                          'assets/images/ui/hero_bust.png',
                          height: 600,
                          filterQuality: FilterQuality.none,
                          isAntiAlias: false,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 68,
                      top: 40,
                      child: _TitleLeftColumn(
                        highScore: widget.highScore,
                        bestRank: widget.bestRank,
                        difficulty: widget.difficulty,
                        soundOn: widget.soundOn,
                        onSelectDifficulty: (d) {
                          _interact();
                          widget.onSelectDifficulty(d);
                        },
                        onStart: () {
                          _interact();
                          widget.onStart();
                        },
                        onHowTo: () {
                          _interact();
                          setState(() => _showHowTo = true);
                        },
                        onToggleSound: () {
                          _interact();
                          widget.onToggleSound();
                        },
                      ),
                    ),
                    const IgnorePointer(child: _TitleMotes()),
                    const IgnorePointer(child: Scanlines(opacity: 0.06)),
                    if (_showHowTo)
                      HowToPlayOverlay(
                        onClose: () => setState(() => _showHowTo = false),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TitleLeftColumn extends StatelessWidget {
  const _TitleLeftColumn({
    required this.highScore,
    required this.bestRank,
    required this.difficulty,
    required this.soundOn,
    required this.onSelectDifficulty,
    required this.onStart,
    required this.onHowTo,
    required this.onToggleSound,
  });

  final int highScore;
  final StageRank? bestRank;
  final Difficulty difficulty;
  final bool soundOn;
  final ValueChanged<Difficulty> onSelectDifficulty;
  final VoidCallback onStart;
  final VoidCallback onHowTo;
  final VoidCallback onToggleSound;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 680,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(width: 26, height: 3, color: ArcadeColors.cyan),
              const SizedBox(width: 10),
              Text(
                'HARBOR SYNDICATE EDITION  ·  2.5D BEAT \'EM UP',
                style: arcadeLabel(
                  9.5,
                  color: ArcadeColors.cyan,
                  letterSpacing: 1.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const ArcadeHeadline(
            'STREET',
            fontSize: 118,
            fill: ArcadeColors.paper,
            shadow: ArcadeColors.cyan,
            strokeWidth: 12,
            shadowOffset: Offset(7, 8),
            letterSpacing: 3,
          ),
          Transform.translate(
            offset: const Offset(-4, -24),
            child: const ArcadeHeadline(
              'FURY',
              fontSize: 162,
              fill: ArcadeColors.gold,
              shadow: ArcadeColors.hot,
              strokeWidth: 14,
              shadowOffset: Offset(9, 10),
              letterSpacing: 4,
            ),
          ),
          Transform.translate(
            offset: const Offset(2, -26),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  color: ArcadeColors.hot,
                  child: Text(
                    '3 DISTRICTS · 5 WAVES',
                    style: arcadeLabel(9.5, color: ArcadeColors.ink, height: 1),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'PARRY. JUGGLE. REFLECT. BREAK THE SYNDICATE.',
                  style: arcadeLabel(
                    8.5,
                    color: ArcadeColors.paper.withValues(alpha: 0.88),
                  ),
                ),
              ],
            ),
          ),
          // Difficulty selector pills
          Row(
            children: [
              for (final d in Difficulty.values) ...[
                _DifficultyChip(
                  difficulty: d,
                  selected: d == difficulty,
                  onTap: () => onSelectDifficulty(d),
                ),
                const SizedBox(width: 10),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${difficulty.tagline}  ·  SCORE ${(difficulty.scoreMultiplier).toStringAsFixed(2)}X',
            style: arcadeLabel(8, color: ArcadeColors.muted),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 14,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ArcadeButton(
                label: 'START GAME',
                fontSize: 22,
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 16,
                ),
                icon: const Icon(
                  Icons.play_arrow_rounded,
                  color: ArcadeColors.ink,
                  size: 28,
                ),
                onPressed: onStart,
              ),
              ArcadeButton(
                label: 'HOW TO PLAY',
                primary: false,
                accent: ArcadeColors.cyan,
                fontSize: 16,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
                onPressed: onHowTo,
              ),
              _SoundToggle(soundOn: soundOn, onTap: onToggleSound),
            ],
          ),
          const SizedBox(height: 16),
          // High Score + Best Rank ribbon
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: ArcadeColors.ink.withValues(alpha: 0.78),
              border: Border.all(
                color: ArcadeColors.gold.withValues(alpha: 0.58),
                width: 1.6,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const PixelStar(size: 12, color: ArcadeColors.gold),
                const SizedBox(width: 9),
                Text(
                  'HI-SCORE',
                  style: arcadeLabel(8.5, color: ArcadeColors.muted),
                ),
                const SizedBox(width: 12),
                Text(
                  formatScore(highScore),
                  style: arcadeDisplay(20, color: ArcadeColors.gold),
                ),
                if (bestRank != null) ...[
                  const SizedBox(width: 16),
                  Text(
                    'BEST RANK',
                    style: arcadeLabel(8, color: ArcadeColors.muted),
                  ),
                  const SizedBox(width: 8),
                  RankMedal(rank: bestRank!, size: 30),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DifficultyChip extends StatelessWidget {
  const _DifficultyChip({
    required this.difficulty,
    required this.selected,
    required this.onTap,
  });

  final Difficulty difficulty;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = switch (difficulty) {
      Difficulty.brawler => ArcadeColors.cyan,
      Difficulty.hardcore => ArcadeColors.gold,
      Difficulty.furious => ArcadeColors.hot,
    };
    return GestureDetector(
      key: ValueKey('diff-${difficulty.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? accent : ArcadeColors.ink.withValues(alpha: 0.78),
          border: Border.all(color: accent, width: 2.2),
        ),
        child: Text(
          difficulty.label,
          style: arcadeLabel(
            8.5,
            color: selected ? ArcadeColors.ink : accent,
            height: 1.0,
          ),
        ),
      ),
    );
  }
}

class _SoundToggle extends StatelessWidget {
  const _SoundToggle({required this.soundOn, required this.onTap});

  final bool soundOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const ValueKey('title-sound-toggle'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: ArcadeColors.ink.withValues(alpha: 0.8),
          border: Border.all(
            color: soundOn ? ArcadeColors.cyan : ArcadeColors.dim,
            width: 2.5,
          ),
        ),
        child: Icon(
          soundOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
          color: soundOn ? ArcadeColors.cyan : ArcadeColors.dim,
          size: 26,
        ),
      ),
    );
  }
}

class _NeonSunPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFDF5D), Color(0xFFFF8638), Color(0xFFFF368A)],
        stops: [0.0, 0.55, 0.94],
      ).createShader(rect);
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    canvas.drawCircle(center, radius, paint);
    final stripe = Paint()..color = const Color(0xFF0B0D1B);
    for (var i = 0; i < 6; i++) {
      final y = size.height * (0.55 + i * 0.075);
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 4.0 + i * 2.2), stripe);
    }
    canvas.restore();
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..color = const Color(0xAA47EEFF),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TitleMotes extends StatefulWidget {
  const _TitleMotes();

  @override
  State<_TitleMotes> createState() => _TitleMotesState();
}

class _TitleMotesState extends State<_TitleMotes>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) =>
          CustomPaint(painter: _MotePainter(_ctrl.value)),
    );
  }
}

class _MotePainter extends CustomPainter {
  const _MotePainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var i = 0; i < 26; i++) {
      final seed = i * 12.9898 + 4.1;
      final x = (seed * 78.233) % size.width;
      final baseY = (seed * 37.719) % size.height;
      final y = (baseY - t * (34 + (i % 5) * 14) + size.height) % size.height;
      final twinkle = 0.5 + 0.5 * math.sin(t * 22 + i * 1.7);
      paint.color = (i % 4 == 0 ? ArcadeColors.cyan : ArcadeColors.gold)
          .withValues(alpha: 0.14 + 0.32 * twinkle);
      final s = 1.6 + (i % 3) * 0.9;
      canvas.drawRect(Rect.fromLTWH(x, y, s, s), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MotePainter old) => old.t != t;
}
