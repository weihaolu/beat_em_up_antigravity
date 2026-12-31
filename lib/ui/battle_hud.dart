import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/hud_state.dart';
import 'arcade_theme.dart';

/// Full 1280x720 arcade HUD drawn over the Flame world.
class GameHud extends StatelessWidget {
  const GameHud({
    super.key,
    required this.data,
    required this.highScore,
    required this.showTouchControls,
    required this.onPause,
  });

  final HudData data;
  final int highScore;
  final bool showTouchControls;
  final VoidCallback onPause;

  @override
  Widget build(BuildContext context) {
    final best = math.max(highScore, data.score);
    return Stack(
      children: [
        // Top-left player status plate (HP + trailing drain, Rage, Plasma pips)
        Positioned(left: 20, top: 14, child: _PlayerPlate(data: data)),

        // Top-center Harbor District + Difficulty + Clock
        Positioned(
          top: 14,
          left: 0,
          right: 0,
          child: Center(child: _StagePlate(data: data)),
        ),

        // Boss health bar (single-pass CustomPainter + Phase-2 Overdrive tag)
        if (data.bossVisible)
          Positioned(
            top: 86,
            left: 0,
            right: 0,
            child: Center(child: _BossBar(data: data)),
          ),

        // Top-right score & high score plate
        Positioned(
          right: 20,
          top: 14,
          child: _ScorePlate(score: data.score, highScore: best),
        ),

        // Pause button
        Positioned(
          right: 20,
          top: 112,
          child: _PauseButton(onPressed: onPause),
        ),

        // Live Combo + D..SSS Style Rank counter
        if (data.combo >= 2)
          Positioned(right: 28, top: 176, child: _ComboStyleCard(data: data)),

        // GO! -> ADVANCE prompt
        if (data.advance)
          const Positioned(right: 44, top: 312, child: _GoPrompt()),

        // Desktop controls legend
        if (!showTouchControls)
          const Positioned(
            left: 0,
            right: 0,
            bottom: 12,
            child: Center(child: _ControlsStrip()),
          ),
      ],
    );
  }
}

class _PlayerPlate extends StatelessWidget {
  const _PlayerPlate({required this.data});

  final HudData data;

  @override
  Widget build(BuildContext context) {
    return ArcadePanel(
      padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
      fill: ArcadeColors.inkSoft.withValues(alpha: 0.92),
      border: data.guarding ? ArcadeColors.cyan : ArcadeColors.gold,
      accent: ArcadeColors.cyan,
      cut: 10,
      shadowOffset: const Offset(4, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              border: Border.all(
                color: data.guarding ? ArcadeColors.cyan : ArcadeColors.paper,
                width: 2.2,
              ),
              gradient: const LinearGradient(
                colors: [Color(0xFF25305A), Color(0xFF10152B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: const [
                BoxShadow(color: Colors.black, offset: Offset(3, 3)),
              ],
            ),
            child: ClipRect(
              child: Image.asset(
                'assets/images/ui/hero_face.png',
                fit: BoxFit.cover,
                filterQuality: FilterQuality.none,
                isAntiAlias: false,
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 338,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(
                      'ROCK',
                      style: arcadeDisplay(
                        18,
                        color: ArcadeColors.gold,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      color: const Color(0xFF223055),
                      child: Text(
                        'WAVE ${data.wave}/${data.waveCount}',
                        style: arcadeLabel(
                          7,
                          color: ArcadeColors.cyan,
                          height: 1.0,
                        ),
                      ),
                    ),
                    if (data.guarding) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 3,
                        ),
                        color: ArcadeColors.cyan,
                        child: Text(
                          'GUARD',
                          style: arcadeLabel(
                            6.5,
                            color: ArcadeColors.ink,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    for (var i = 0; i < 3; i++) ...[
                      PixelHeart(size: 18, empty: i >= data.lives),
                      const SizedBox(width: 2),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                SegmentedMeter(
                  fraction: data.hpFraction,
                  trailingFraction: data.trailingHpFraction,
                  segments: 24,
                  height: 14,
                  color: data.hpFraction <= 0.25
                      ? ArcadeColors.hot
                      : (data.hpFraction <= 0.5
                            ? ArcadeColors.amber
                            : ArcadeColors.green),
                ),
                const SizedBox(height: 6),
                // RAGE meter (50% BLITZ BREAK marker + 100% FLAME FLUTTER)
                Row(
                  children: [
                    Text(
                      'RAGE',
                      style: arcadeLabel(
                        7,
                        color: data.specialReady
                            ? ArcadeColors.gold
                            : (data.breakReady
                                  ? ArcadeColors.cyan
                                  : ArcadeColors.muted),
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: SegmentedMeter(
                        fraction: data.rageFraction,
                        segments: 16,
                        height: 9,
                        midMarker: true,
                        color: data.specialReady
                            ? ArcadeColors.gold
                            : ArcadeColors.amber,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      data.specialReady
                          ? 'FLAME!'
                          : (data.breakReady ? 'BRK ${data.rage}%' : '${data.rage}%'),
                      style: arcadeLabel(
                        7.5,
                        color: data.specialReady
                            ? ArcadeColors.gold
                            : (data.breakReady
                                  ? ArcadeColors.cyan
                                  : ArcadeColors.muted),
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                // Plasma Orb Charge Pips (one orb per pip)
                Row(
                  children: [
                    Text(
                      'PLASMA',
                      style: arcadeLabel(
                        6.8,
                        color: ArcadeColors.electric,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Row(
                        children: [
                          for (var i = 0; i < data.maxPlasmaCharges; i++) ...[
                            Expanded(
                              child: _PlasmaPip(
                                filled: i < data.plasmaCharges,
                                progress: i == data.plasmaCharges
                                    ? data.plasmaRecharge
                                    : 0.0,
                              ),
                            ),
                            if (i < data.maxPlasmaCharges - 1)
                              const SizedBox(width: 2.5),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${data.plasmaCharges}/${data.maxPlasmaCharges}',
                      style: arcadeLabel(
                        7.0,
                        color: data.plasmaReady
                            ? ArcadeColors.cyan
                            : ArcadeColors.dim,
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlasmaPip extends StatelessWidget {
  const _PlasmaPip({
    required this.filled,
    required this.progress,
  });

  final bool filled;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 8,
      decoration: BoxDecoration(
        color: const Color(0xFF141B30),
        border: Border.all(
          color: filled ? ArcadeColors.cyan : ArcadeColors.dim,
          width: 1.4,
        ),
      ),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: filled ? 1.0 : progress.clamp(0.0, 1.0),
        child: ColoredBox(
          color: filled
              ? ArcadeColors.cyan
              : ArcadeColors.electric.withValues(alpha: 0.55),
        ),
      ),
    );
  }
}

/// High-performance single-pass segmented bar with optional trailing damage bar.
class SegmentedMeter extends StatelessWidget {
  const SegmentedMeter({
    super.key,
    required this.fraction,
    required this.segments,
    required this.height,
    required this.color,
    this.trailingFraction = 0,
    this.midMarker = false,
    this.glow = false,
  });

  final double fraction;
  final double trailingFraction;
  final int segments;
  final double height;
  final Color color;
  final bool midMarker;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SegmentedMeterPainter(
          fraction: fraction.clamp(0.0, 1.0),
          trailingFraction: trailingFraction.clamp(0.0, 1.0),
          segments: segments,
          color: color,
          midMarker: midMarker,
          glow: glow,
        ),
      ),
    );
  }
}

class _SegmentedMeterPainter extends CustomPainter {
  const _SegmentedMeterPainter({
    required this.fraction,
    required this.trailingFraction,
    required this.segments,
    required this.color,
    required this.midMarker,
    required this.glow,
  });

  final double fraction;
  final double trailingFraction;
  final int segments;
  final Color color;
  final bool midMarker;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (glow) {
      canvas.drawRect(
        rect.inflate(3),
        Paint()..color = color.withValues(alpha: 0.16),
      );
      canvas.drawRect(
        rect.inflate(1.5),
        Paint()..color = color.withValues(alpha: 0.28),
      );
    } else {
      canvas.drawRect(
        rect.shift(const Offset(2, 2)),
        Paint()..color = const Color(0xAA000000),
      );
    }
    canvas.drawRect(rect, Paint()..color = const Color(0xFF171C30));
    canvas.drawRect(
      rect.deflate(0.8),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = ArcadeColors.ink,
    );

    final inner = rect.deflate(2.5);
    if (inner.width <= 0 || inner.height <= 0 || segments <= 0) return;

    // Trailing white damage-drain bar beneath the live segments.
    if (trailingFraction > fraction + 0.005) {
      canvas.drawRect(
        Rect.fromLTWH(
          inner.left,
          inner.top,
          inner.width * trailingFraction,
          inner.height,
        ),
        Paint()..color = const Color(0xB8FFFFFF),
      );
    }

    const gap = 2.0;
    final segW = (inner.width - gap * (segments - 1)) / segments;
    final activeTotal = fraction * segments;
    for (var i = 0; i < segments; i++) {
      final fill = (activeTotal - i).clamp(0.0, 1.0);
      if (fill <= 0) break;
      final r = Rect.fromLTWH(
        inner.left + i * (segW + gap),
        inner.top,
        segW * fill,
        inner.height,
      );
      canvas.drawRect(r, Paint()..color = color);
      canvas.drawRect(
        Rect.fromLTWH(r.left, r.top, r.width, r.height * 0.32),
        Paint()..color = Colors.white.withValues(alpha: 0.28),
      );
    }

    if (midMarker) {
      final midX = rect.left + rect.width * 0.5;
      canvas.drawLine(
        Offset(midX, rect.top),
        Offset(midX, rect.bottom),
        Paint()
          ..color = ArcadeColors.cyan.withValues(alpha: 0.85)
          ..strokeWidth = 1.8,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SegmentedMeterPainter old) =>
      old.fraction != fraction ||
      old.trailingFraction != trailingFraction ||
      old.color != color;
}

class _StagePlate extends StatelessWidget {
  const _StagePlate({required this.data});

  final HudData data;

  @override
  Widget build(BuildContext context) {
    return ArcadePanel(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
      border: ArcadeColors.cyan,
      accent: ArcadeColors.gold,
      cut: 8,
      shadowOffset: const Offset(3, 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const PixelStar(size: 10, color: ArcadeColors.cyan),
          const SizedBox(width: 8),
          Text(
            data.district,
            style: arcadeLabel(
              9,
              color: ArcadeColors.paper,
              letterSpacing: 1.2,
              height: 1.0,
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            color: const Color(0xFF232C4D),
            child: Text(
              data.difficulty.label,
              style: arcadeLabel(
                7,
                color: ArcadeColors.gold,
                height: 1.0,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            formatTime(data.timeSeconds),
            style: arcadeDisplay(19, color: ArcadeColors.gold),
          ),
        ],
      ),
    );
  }
}

class _BossBar extends StatelessWidget {
  const _BossBar({required this.data});

  final HudData data;

  @override
  Widget build(BuildContext context) {
    final barColor = data.bossEnraged
        ? const Color(0xFFFF4692)
        : ArcadeColors.magenta;
    return SizedBox(
      width: 500,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 16,
                color: barColor,
              ),
              const SizedBox(width: 6),
              Text(
                data.bossName,
                style: arcadeLabel(10, color: ArcadeColors.paper, height: 1.0),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                color: barColor,
                child: Text(
                  data.bossEnraged ? 'OVERDRIVE' : 'KINGPIN',
                  style: arcadeLabel(
                    7,
                    color: ArcadeColors.ink,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SegmentedMeter(
            fraction: data.bossFraction,
            trailingFraction: data.bossTrailingFraction,
            segments: 34,
            height: 15,
            color: barColor,
            glow: true,
          ),
        ],
      ),
    );
  }
}

class _ScorePlate extends StatelessWidget {
  const _ScorePlate({required this.score, required this.highScore});

  final int score;
  final int highScore;

  @override
  Widget build(BuildContext context) {
    return ArcadePanel(
      padding: const EdgeInsets.fromLTRB(18, 9, 16, 9),
      border: ArcadeColors.cyan,
      accent: ArcadeColors.gold,
      cut: 10,
      shadowOffset: const Offset(4, 4),
      child: SizedBox(
        width: 196,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'SCORE',
              style: arcadeLabel(7, color: ArcadeColors.cyan, height: 1.0),
            ),
            const SizedBox(height: 4),
            Text(
              formatScore(score),
              style: arcadeDisplay(24, color: ArcadeColors.gold),
            ),
            const SizedBox(height: 4),
            Text(
              'HI ${formatScore(highScore)}',
              style: arcadeLabel(7.5, color: ArcadeColors.muted, height: 1.0),
            ),
          ],
        ),
      ),
    );
  }
}

class _PauseButton extends StatelessWidget {
  const _PauseButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const ValueKey('hud-pause-button'),
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: ArcadeColors.inkSoft.withValues(alpha: 0.88),
          border: Border.all(color: ArcadeColors.paper, width: 2),
          boxShadow: const [
            BoxShadow(color: Colors.black, offset: Offset(3, 3)),
          ],
        ),
        child: const Icon(
          Icons.pause_rounded,
          color: ArcadeColors.paper,
          size: 24,
        ),
      ),
    );
  }
}

class _ComboStyleCard extends StatelessWidget {
  const _ComboStyleCard({required this.data});

  final HudData data;

  @override
  Widget build(BuildContext context) {
    final grade = data.style;
    final accent = styleGradeColor(grade);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (grade != StyleGrade.none)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: ArcadeColors.ink.withValues(alpha: 0.88),
                  border: Border.all(color: accent, width: 2),
                ),
                child: Text(
                  '${grade.letter} · ${grade.title}',
                  style: arcadeLabel(8, color: accent, height: 1.0),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${grade.multiplier.toStringAsFixed(2)}x',
                style: arcadeLabel(8, color: ArcadeColors.gold, height: 1.0),
              ),
            ],
          ),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            ArcadeHeadline(
              'X${data.combo}',
              fontSize: 42,
              fill: ArcadeColors.gold,
              shadow: ArcadeColors.hot,
              strokeWidth: 6,
              shadowOffset: const Offset(3, 4),
            ),
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'HIT COMBO',
                style: arcadeLabel(8, color: ArcadeColors.paper, height: 1.0),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        SizedBox(
          width: 172,
          child: SegmentedMeter(
            fraction: data.comboFraction,
            segments: HudData.comboBarSegments,
            height: 7,
            color: accent,
          ),
        ),
      ],
    );
  }
}

class _GoPrompt extends StatefulWidget {
  const _GoPrompt();

  @override
  State<_GoPrompt> createState() => _GoPromptState();
}

class _GoPromptState extends State<_GoPrompt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) => Transform.translate(
        offset: Offset(8 * _ctrl.value, 0),
        child: child,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ArcadeHeadline(
            'GO! >>',
            fontSize: 38,
            fill: ArcadeColors.gold,
            shadow: ArcadeColors.hot,
            strokeWidth: 6,
            shadowOffset: Offset(4, 4),
          ),
          const SizedBox(height: 4),
          Text(
            'ADVANCE',
            style: arcadeLabel(8.5, color: ArcadeColors.paper, height: 1.0),
          ),
        ],
      ),
    );
  }
}

class _ControlsStrip extends StatelessWidget {
  const _ControlsStrip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: ArcadeColors.ink.withValues(alpha: 0.78),
        border: Border.all(color: Colors.white24, width: 1.4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const KeyCap('WASD'),
          Text('MOVE / 2x RUN', style: arcadeLabel(7.5, color: ArcadeColors.muted, height: 1)),
          _sep(),
          const KeyCap('J', accent: ArcadeColors.gold),
          Text('COMBO / +UP LAUNCH', style: arcadeLabel(7.5, color: ArcadeColors.gold, height: 1)),
          _sep(),
          const KeyCap('K', accent: ArcadeColors.cyan),
          Text('JUMP', style: arcadeLabel(7.5, color: ArcadeColors.cyan, height: 1)),
          _sep(),
          const KeyCap('U', accent: ArcadeColors.green),
          Text('GUARD / PARRY', style: arcadeLabel(7.5, color: ArcadeColors.green, height: 1)),
          _sep(),
          const KeyCap('SHIFT', accent: ArcadeColors.cyan),
          Text('DASH', style: arcadeLabel(7.5, color: ArcadeColors.cyan, height: 1)),
          _sep(),
          const KeyCap('I', accent: ArcadeColors.electric),
          Text('PLASMA', style: arcadeLabel(7.5, color: ArcadeColors.electric, height: 1)),
          _sep(),
          const KeyCap('L', accent: ArcadeColors.amber),
          Text('FLAME / BREAK', style: arcadeLabel(7.5, color: ArcadeColors.amber, height: 1)),
          _sep(),
          const KeyCap('P', accent: ArcadeColors.muted),
          Text('PAUSE', style: arcadeLabel(7.5, color: ArcadeColors.muted, height: 1)),
        ],
      ),
    );
  }

  Widget _sep() => Container(
    width: 1.5,
    height: 14,
    margin: const EdgeInsets.symmetric(horizontal: 9),
    color: Colors.white12,
  );
}

// ===========================================================================
// Animated HUD Callouts (Wave Banner, FIGHT!, Special/Break, Flash)
// ===========================================================================

class WaveBanner extends StatelessWidget {
  const WaveBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.token,
  });

  final String title;
  final String subtitle;
  final int token;

  @override
  Widget build(BuildContext context) {
    if (title.isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: Center(
        child: TweenAnimationBuilder<double>(
          key: ValueKey('banner-$token'),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutBack,
          builder: (context, t, child) => Transform.scale(
            scale: 0.76 + 0.24 * t,
            child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ArcadeHeadline(
                title,
                fontSize: 74,
                fill: ArcadeColors.paper,
                shadow: ArcadeColors.hot,
                strokeWidth: 10,
                shadowOffset: const Offset(6, 7),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: ArcadeColors.ink.withValues(alpha: 0.88),
                    border: Border.all(color: ArcadeColors.gold, width: 2),
                  ),
                  child: Text(
                    '+  $subtitle  +',
                    style: arcadeLabel(
                      10,
                      color: ArcadeColors.gold,
                      letterSpacing: 1.6,
                      height: 1.0,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class FightCallout extends StatefulWidget {
  const FightCallout({super.key, required this.token});

  final int token;

  @override
  State<FightCallout> createState() => _FightCalloutState();
}

class _FightCalloutState extends State<FightCallout>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void didUpdateWidget(covariant FightCallout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.token != oldWidget.token && widget.token > 0) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = _ctrl.value;
          if (t <= 0 || t >= 1) return const SizedBox.shrink();
          final scale = t < 0.25 ? 0.5 + 2.2 * t : 1.05 + 0.1 * (t - 0.25);
          final alpha = t > 0.65 ? ((1 - t) / 0.35).clamp(0.0, 1.0) : 1.0;
          return Center(
            child: Opacity(
              opacity: alpha,
              child: Transform.scale(
                scale: scale,
                child: const ArcadeHeadline(
                  'FIGHT!',
                  fontSize: 88,
                  fill: ArcadeColors.gold,
                  shadow: ArcadeColors.hot,
                  strokeWidth: 11,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class SpecialCallout extends StatefulWidget {
  const SpecialCallout({super.key, required this.token});

  final int token;

  @override
  State<SpecialCallout> createState() => _SpecialCalloutState();
}

class _SpecialCalloutState extends State<SpecialCallout>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 760),
  );

  @override
  void didUpdateWidget(covariant SpecialCallout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.token != oldWidget.token && widget.token > 0) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = _ctrl.value;
          if (t <= 0 || t >= 1) return const SizedBox.shrink();
          final alpha = t > 0.7 ? ((1 - t) / 0.3).clamp(0.0, 1.0) : 1.0;
          return Align(
            alignment: const Alignment(0, -0.35),
            child: Opacity(
              opacity: alpha,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFFFFE37A),
                      Color(0xFFFF8A2B),
                      Color(0xFFFF3D2E),
                    ],
                  ),
                  border: Border.all(color: ArcadeColors.ink, width: 4),
                ),
                child: Text(
                  'FLAME FLUTTER!',
                  style: arcadeDisplay(
                    38,
                    color: ArcadeColors.ink,
                    letterSpacing: 2.0,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class FlashOverlay extends StatefulWidget {
  const FlashOverlay({super.key, required this.token});

  final int token;

  @override
  State<FlashOverlay> createState() => _FlashOverlayState();
}

class _FlashOverlayState extends State<FlashOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );

  @override
  void didUpdateWidget(covariant FlashOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.token != oldWidget.token && widget.token > 0) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = _ctrl.value;
          if (t <= 0 || t >= 1) return const SizedBox.shrink();
          final alpha = (1 - t) * (1 - t) * 0.38;
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 0.88,
                colors: [
                  Color.fromRGBO(255, 232, 165, alpha),
                  Color.fromRGBO(255, 120, 40, alpha * 0.5),
                  const Color(0x00FF6A1F),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
