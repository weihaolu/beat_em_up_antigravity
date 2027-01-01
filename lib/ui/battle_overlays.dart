import 'package:flutter/material.dart';

import '../game/hud_state.dart';
import 'arcade_theme.dart';

// ===========================================================================
// PAUSE OVERLAY
// ===========================================================================

class PauseOverlay extends StatelessWidget {
  const PauseOverlay({
    super.key,
    required this.soundOn,
    required this.showTouchControls,
    required this.onResume,
    required this.onRestart,
    required this.onQuit,
    required this.onToggleSound,
    required this.onToggleTouch,
  });

  final bool soundOn;
  final bool showTouchControls;
  final VoidCallback onResume;
  final VoidCallback onRestart;
  final VoidCallback onQuit;
  final VoidCallback onToggleSound;
  final VoidCallback onToggleTouch;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      key: const ValueKey('pause-overlay'),
      child: ColoredBox(
        color: const Color(0xDC070912),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ArcadePanel(
              padding: const EdgeInsets.fromLTRB(36, 26, 36, 26),
              border: ArcadeColors.cyan,
              accent: ArcadeColors.gold,
              fill: const Color(0xF6111628),
              child: SizedBox(
                width: 720,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ArcadeHeadline(
                      'PAUSED',
                      fontSize: 56,
                      fill: ArcadeColors.paper,
                      shadow: ArcadeColors.cyan,
                      strokeWidth: 8,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'CATCH YOUR BREATH. HARBOR STREET WAITS FOR NO ONE.',
                      style: arcadeLabel(
                        8.5,
                        color: ArcadeColors.muted,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _PauseMovesSummary(touch: showTouchControls),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: _TogglePill(
                            label: 'SOUND',
                            value: soundOn ? 'ON' : 'OFF',
                            active: soundOn,
                            icon: soundOn
                                ? Icons.volume_up_rounded
                                : Icons.volume_off_rounded,
                            onTap: onToggleSound,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _TogglePill(
                            label: 'TOUCH PAD',
                            value: showTouchControls ? 'SHOWN' : 'HIDDEN',
                            active: showTouchControls,
                            icon: Icons.touch_app_rounded,
                            onTap: onToggleTouch,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ArcadeButton(
                          label: 'RESUME',
                          icon: const Icon(
                            Icons.play_arrow_rounded,
                            color: ArcadeColors.ink,
                            size: 26,
                          ),
                          minWidth: 210,
                          onPressed: onResume,
                        ),
                        const SizedBox(width: 14),
                        ArcadeButton(
                          label: 'RESTART',
                          primary: false,
                          accent: ArcadeColors.cyan,
                          fontSize: 17,
                          onPressed: onRestart,
                        ),
                        const SizedBox(width: 14),
                        ArcadeButton(
                          label: 'QUIT',
                          primary: false,
                          accent: ArcadeColors.hot,
                          fontSize: 17,
                          onPressed: onQuit,
                        ),
                      ],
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

class _PauseMovesSummary extends StatelessWidget {
  const _PauseMovesSummary({required this.touch});

  final bool touch;

  @override
  Widget build(BuildContext context) {
    final rows = touch
        ? const [
            ('JOYSTICK', 'MOVE & AIM · DOUBLE-FLICK LEFT/RIGHT TO RUN'),
            ('J · PUNCH', 'RIGHT PUNCH → LEFT UPPERCUT → RIGHT SWING'),
            ('K · JUMP', 'LEAP SHOCKWAVES / AIR FLYING KICK (K + J)'),
            ('U · GUARD', 'HOLD BLOCK · TAP ON GOLD "COUNTER!" TO COUNTER'),
            ('U + STICK · DASH', 'HOLD GUARD + FLICK TO DASH · DASH + J BLITZ'),
            ('I / L', 'PLASMA CHAIN (10 PIPS) / FLAME & BREAK'),
          ]
        : const [
            ('WASD / ARROWS', 'MOVE & AIM · DOUBLE-TAP LEFT/RIGHT TO RUN'),
            ('J (OR Z)', 'RIGHT PUNCH → LEFT UPPERCUT → RIGHT SWING'),
            ('K (OR X)', 'JUMP + J IN AIR FOR FLYING JUMP KICK'),
            ('U (OR H)', 'HOLD GUARD · TAP ON GOLD "COUNTER!" TO COUNTER'),
            ('U + LEFT/RIGHT', 'DASH: DODGE CRIMSON "! DODGE !" · PRESS J FOR BLITZ'),
            ('I / L', 'I: PLASMA BOLTS · L: FLAME (100%) / BREAK (50%)'),
          ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ArcadeColors.ink.withValues(alpha: 0.62),
        border: Border.all(color: Colors.white12, width: 1.5),
      ),
      child: Column(
        children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 175,
                    child: Text(
                      r.$1,
                      style: arcadeLabel(
                        8,
                        color: ArcadeColors.gold,
                        height: 1.1,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      r.$2,
                      style: arcadeBody(20, color: ArcadeColors.paper),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TogglePill extends StatelessWidget {
  const _TogglePill({
    required this.label,
    required this.value,
    required this.active,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool active;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? ArcadeColors.cyan : ArcadeColors.dim;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: ArcadeColors.ink.withValues(alpha: 0.72),
          border: Border.all(color: color, width: 2),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Text(label, style: arcadeLabel(8, color: ArcadeColors.paper)),
            const Spacer(),
            Text(value, style: arcadeLabel(8.5, color: color)),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// HOW TO PLAY OVERLAY
// ===========================================================================

class HowToPlayOverlay extends StatelessWidget {
  const HowToPlayOverlay({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      key: const ValueKey('howto-overlay'),
      child: ColoredBox(
        color: const Color(0xE0070912),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ArcadePanel(
              padding: const EdgeInsets.fromLTRB(32, 24, 32, 24),
              border: ArcadeColors.gold,
              accent: ArcadeColors.cyan,
              fill: const Color(0xF6111628),
              child: SizedBox(
                width: 1080,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ArcadeHeadline(
                      'COMBAT MANUAL',
                      fontSize: 46,
                      fill: ArcadeColors.gold,
                      shadow: ArcadeColors.hot,
                      strokeWidth: 7,
                    ),
                    const SizedBox(height: 16),
                    const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _GuideCard(
                            title: 'BRAWL & JUGGLE',
                            accent: ArcadeColors.gold,
                            keys: ['J', 'K'],
                            bullets: [
                              '3-hit combo: Right Punch → Left Uppercut → Right Swing finisher!',
                              'Hold UP on 3rd hit for SKYWARD Uppercut launcher.',
                              'Jump (K) + J in mid-air for a Flying Jump Kick!',
                            ],
                          ),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: _GuideCard(
                            title: 'COUNTER & DODGE',
                            accent: ArcadeColors.green,
                            keys: ['U', 'U+←→'],
                            bullets: [
                              'Gold "COUNTER!" glint: crushes hold-guard — tap U to launch a Counter Strike!',
                              'Crimson "! DODGE !" flash: unblockable — evade with Dash (hold U + Left/Right) or Jump!',
                              'Double-tap Left/Right to RUN (press J for BLITZ!); manual aim — no auto-turn.',
                            ],
                          ),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: _GuideCard(
                            title: 'PLASMA & REFLECT',
                            accent: ArcadeColors.electric,
                            keys: ['I'],
                            bullets: [
                              'Each I press fires one orb - tap fast to chain both arms (10 pips).',
                              'Pips recharge over time AND refill +1 on Finishers & Parries.',
                              'Punch or Parry magenta enemy orbs to REFLECT them back!',
                            ],
                          ),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: _GuideCard(
                            title: 'RAGE & BREAK',
                            accent: ArcadeColors.amber,
                            keys: ['L'],
                            bullets: [
                              'At 100% RAGE, press L for invulnerable FLAME FLUTTER vortex.',
                              'Trapped in enemy hits at 50%+ RAGE? Press L for BLITZ BREAK!',
                              'Mix moves to climb D -> SSS Style Rank for up to 2.2x score.',
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    ArcadeButton(
                      label: 'GOT IT',
                      minWidth: 240,
                      onPressed: onClose,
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

class _GuideCard extends StatelessWidget {
  const _GuideCard({
    required this.title,
    required this.accent,
    required this.keys,
    required this.bullets,
  });

  final String title;
  final Color accent;
  final List<String> keys;
  final List<String> bullets;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ArcadeColors.panel.withValues(alpha: 0.92),
        border: Border.all(color: accent.withValues(alpha: 0.72), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: arcadeDisplay(16, color: accent)),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final k in keys) KeyCap(k, accent: accent, fontSize: 8.5),
            ],
          ),
          const SizedBox(height: 10),
          for (final b in bullets) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 5,
                  height: 5,
                  margin: const EdgeInsets.only(top: 7, right: 7),
                  color: accent,
                ),
                Expanded(
                  child: Text(
                    b,
                    style: arcadeBody(19, color: ArcadeColors.paper),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }
}

// ===========================================================================
// STAGE CLEAR / RESULTS OVERLAY
// ===========================================================================

class ResultsOverlay extends StatelessWidget {
  const ResultsOverlay({
    super.key,
    required this.result,
    required this.onPlayAgain,
    required this.onTitle,
  });

  final StageResult result;
  final VoidCallback onPlayAgain;
  final VoidCallback onTitle;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      key: const ValueKey('results-overlay'),
      child: ColoredBox(
        color: const Color(0xDC070912),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ArcadePanel(
              padding: const EdgeInsets.fromLTRB(34, 22, 34, 22),
              border: ArcadeColors.gold,
              accent: ArcadeColors.cyan,
              fill: const Color(0xF7111628),
              child: SizedBox(
                width: 790,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        RankMedal(rank: result.rank, size: 68),
                        const SizedBox(width: 18),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const ArcadeHeadline(
                              'STAGE CLEAR!',
                              fontSize: 50,
                              fill: ArcadeColors.gold,
                              shadow: ArcadeColors.hot,
                              strokeWidth: 7,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${result.rank.title}  ·  ${result.difficulty.label}',
                              style: arcadeLabel(
                                9,
                                color: stageRankColor(result.rank),
                                letterSpacing: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (result.newRecord) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        color: ArcadeColors.gold,
                        child: Text(
                          'NEW HIGH SCORE!',
                          style: arcadeLabel(
                            10,
                            color: ArcadeColors.ink,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _StatTile(
                            label: 'TIME',
                            value: formatTime(result.timeSeconds),
                            accent: ArcadeColors.cyan,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatTile(
                            label: 'MAX COMBO',
                            value: 'x${result.maxCombo}',
                            accent: ArcadeColors.gold,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatTile(
                            label: 'PARRY / REFL',
                            value: '${result.parries} / ${result.reflections}',
                            accent: ArcadeColors.green,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatTile(
                            label: 'DAMAGE TAKEN',
                            value: '${result.damageTaken}',
                            accent: ArcadeColors.magenta,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: ArcadeColors.ink.withValues(alpha: 0.58),
                        border: Border.all(color: Colors.white12, width: 1.5),
                      ),
                      child: Column(
                        children: [
                          _ScoreLine(
                            label: 'FIGHT SCORE',
                            points: result.baseScore,
                            color: ArcadeColors.paper,
                          ),
                          for (final b in result.bonuses)
                            _ScoreLine(
                              label: b.label,
                              points: b.points,
                              color: ArcadeColors.green,
                            ),
                          const Divider(color: Colors.white24, height: 14),
                          Row(
                            children: [
                              Text(
                                'FINAL SCORE',
                                style: arcadeLabel(10, color: ArcadeColors.gold),
                              ),
                              const Spacer(),
                              Text(
                                formatScore(result.totalScore),
                                style: arcadeDisplay(
                                  30,
                                  color: ArcadeColors.gold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ArcadeButton(
                          label: 'PLAY AGAIN',
                          icon: const Icon(
                            Icons.replay_rounded,
                            color: ArcadeColors.ink,
                            size: 24,
                          ),
                          onPressed: onPlayAgain,
                        ),
                        const SizedBox(width: 14),
                        ArcadeButton(
                          label: 'TITLE',
                          primary: false,
                          accent: ArcadeColors.cyan,
                          onPressed: onTitle,
                        ),
                      ],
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

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: ArcadeColors.ink.withValues(alpha: 0.58),
        border: Border.all(color: accent.withValues(alpha: 0.6), width: 2),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: arcadeLabel(7, color: ArcadeColors.muted, height: 1.0),
          ),
          const SizedBox(height: 7),
          Text(value, style: arcadeDisplay(20, color: accent)),
        ],
      ),
    );
  }
}

class _ScoreLine extends StatelessWidget {
  const _ScoreLine({
    required this.label,
    required this.points,
    required this.color,
  });

  final String label;
  final int points;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(label, style: arcadeLabel(8, color: ArcadeColors.muted)),
          const Spacer(),
          Text('+${formatScore(points)}', style: arcadeLabel(9, color: color)),
        ],
      ),
    );
  }
}

// ===========================================================================
// GAME OVER OVERLAY
// ===========================================================================

class GameOverOverlay extends StatelessWidget {
  const GameOverOverlay({
    super.key,
    required this.result,
    required this.wave,
    required this.waveCount,
    required this.onRetry,
    required this.onTitle,
  });

  final StageResult result;
  final int wave;
  final int waveCount;
  final VoidCallback onRetry;
  final VoidCallback onTitle;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      key: const ValueKey('gameover-overlay'),
      child: ColoredBox(
        color: const Color(0xE0070912),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: ArcadePanel(
              padding: const EdgeInsets.fromLTRB(38, 26, 38, 26),
              border: ArcadeColors.hot,
              accent: ArcadeColors.magenta,
              fill: const Color(0xF7111628),
              child: SizedBox(
                width: 640,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ArcadeHeadline(
                      'GAME OVER',
                      fontSize: 64,
                      fill: ArcadeColors.hot,
                      shadow: ArcadeColors.ink,
                      stroke: ArcadeColors.paper,
                      strokeWidth: 7,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'FALLEN ON WAVE $wave/$waveCount · HARBOR SYNDICATE HOLDS THE BLOCK.',
                      textAlign: TextAlign.center,
                      style: arcadeLabel(8.5, color: ArcadeColors.muted),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: _StatTile(
                            label: 'SCORE',
                            value: formatScore(result.baseScore),
                            accent: ArcadeColors.gold,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatTile(
                            label: 'DEFEATED',
                            value: '${result.defeated}',
                            accent: ArcadeColors.hot,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatTile(
                            label: 'MAX COMBO',
                            value: 'x${result.maxCombo}',
                            accent: ArcadeColors.cyan,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ArcadeButton(
                          label: 'CONTINUE?',
                          onPressed: onRetry,
                          minWidth: 220,
                        ),
                        const SizedBox(width: 14),
                        ArcadeButton(
                          label: 'TITLE',
                          primary: false,
                          accent: ArcadeColors.cyan,
                          onPressed: onTitle,
                        ),
                      ],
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
