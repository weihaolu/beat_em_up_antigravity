import 'package:flutter/material.dart';

import '../game/hud_state.dart';

/// Shared neon-noir arcade palette, typography, and custom pixel-art widgets.
abstract final class ArcadeColors {
  static const Color ink = Color(0xFF080A14);
  static const Color inkSoft = Color(0xFF101526);
  static const Color panel = Color(0xFF161C33);
  static const Color paper = Color(0xFFF6F4EE);
  static const Color muted = Color(0xFFA5B0CC);
  static const Color dim = Color(0xFF5D6785);

  static const Color gold = Color(0xFFFFD84D);
  static const Color amber = Color(0xFFFF952E);
  static const Color hot = Color(0xFFFF4655);
  static const Color cyan = Color(0xFF47EEFF);
  static const Color electric = Color(0xFF3DA5FF);
  static const Color green = Color(0xFF5CFFA0);
  static const Color magenta = Color(0xFFE05CFF);
}

TextStyle arcadeDisplay(
  double size, {
  Color color = ArcadeColors.paper,
  double letterSpacing = 0.8,
  double height = 1.0,
}) {
  return TextStyle(
    fontFamily: 'Bungee',
    fontSize: size,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
    fontWeight: FontWeight.w700,
  );
}

TextStyle arcadeLabel(
  double size, {
  Color color = ArcadeColors.paper,
  double letterSpacing = 0.8,
  double height = 1.25,
}) {
  return TextStyle(
    fontFamily: 'PressStart',
    fontSize: size,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
  );
}

TextStyle arcadeBody(
  double size, {
  Color color = ArcadeColors.paper,
  double height = 1.12,
}) {
  return TextStyle(
    fontFamily: 'VT323',
    fontSize: size,
    color: color,
    height: height,
  );
}

String formatScore(int value) {
  final s = value.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return buf.toString();
}

String formatTime(int totalSeconds) {
  final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
  final s = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

Color styleGradeColor(StyleGrade grade) {
  return switch (grade) {
    StyleGrade.none => ArcadeColors.muted,
    StyleGrade.d => ArcadeColors.muted,
    StyleGrade.c => ArcadeColors.cyan,
    StyleGrade.b => ArcadeColors.green,
    StyleGrade.a => ArcadeColors.amber,
    StyleGrade.s => ArcadeColors.gold,
    StyleGrade.sss => ArcadeColors.magenta,
  };
}

Color stageRankColor(StageRank rank) {
  return switch (rank) {
    StageRank.c => ArcadeColors.muted,
    StageRank.b => ArcadeColors.cyan,
    StageRank.a => ArcadeColors.green,
    StageRank.s => ArcadeColors.gold,
    StageRank.sPlus => ArcadeColors.magenta,
  };
}

/// Centers a strict 16:9 arcade stage inside any window or phone screen.
class StageBox extends StatelessWidget {
  const StageBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: AspectRatio(aspectRatio: 16 / 9, child: child),
      ),
    );
  }
}

/// Chamfered cyberpunk-arcade HUD/menu panel with crisp stepped shadow.
class ArcadePanel extends StatelessWidget {
  const ArcadePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.fill = const Color(0xEB101526),
    this.border = ArcadeColors.gold,
    this.accent = ArcadeColors.cyan,
    this.cut = 12,
    this.shadowOffset = const Offset(5, 6),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color fill;
  final Color border;
  final Color accent;
  final double cut;
  final Offset shadowOffset;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ChamferPanelPainter(
        fill: fill,
        border: border,
        accent: accent,
        cut: cut,
        shadowOffset: shadowOffset,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _ChamferPanelPainter extends CustomPainter {
  const _ChamferPanelPainter({
    required this.fill,
    required this.border,
    required this.accent,
    required this.cut,
    required this.shadowOffset,
  });

  final Color fill;
  final Color border;
  final Color accent;
  final double cut;
  final Offset shadowOffset;

  Path _oct(Rect r, double c) {
    return Path()
      ..moveTo(r.left + c, r.top)
      ..lineTo(r.right - c, r.top)
      ..lineTo(r.right, r.top + c)
      ..lineTo(r.right, r.bottom - c)
      ..lineTo(r.right - c, r.bottom)
      ..lineTo(r.left + c, r.bottom)
      ..lineTo(r.left, r.bottom - c)
      ..lineTo(r.left, r.top + c)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final path = _oct(rect, cut);
    canvas.drawPath(
      path.shift(shadowOffset),
      Paint()..color = const Color(0xCC000000),
    );
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = border,
    );
    // Corner accent ticks
    final tick = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..color = accent;
    canvas.drawLine(
      Offset(cut + 3, 4),
      Offset(cut + 28, 4),
      tick,
    );
    canvas.drawLine(
      Offset(size.width - cut - 28, size.height - 4),
      Offset(size.width - cut - 3, size.height - 4),
      tick,
    );
  }

  @override
  bool shouldRepaint(covariant _ChamferPanelPainter old) =>
      old.fill != fill || old.border != border || old.accent != accent;
}

/// Outlined, hard-shadowed comic arcade headline.
class ArcadeHeadline extends StatelessWidget {
  const ArcadeHeadline(
    this.text, {
    super.key,
    required this.fontSize,
    this.fill = ArcadeColors.gold,
    this.stroke = ArcadeColors.ink,
    this.shadow = ArcadeColors.hot,
    this.strokeWidth = 8,
    this.shadowOffset = const Offset(5, 6),
    this.letterSpacing = 2.0,
  });

  final String text;
  final double fontSize;
  final Color fill;
  final Color stroke;
  final Color shadow;
  final double strokeWidth;
  final Offset shadowOffset;
  final double letterSpacing;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(
      fontFamily: 'Bungee',
      fontSize: fontSize,
      height: 0.96,
      letterSpacing: letterSpacing,
      fontWeight: FontWeight.w700,
    );
    return Stack(
      children: [
        Transform.translate(
          offset: shadowOffset,
          child: Text(
            text,
            style: base.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = strokeWidth
                ..strokeJoin = StrokeJoin.round
                ..color = stroke,
            ),
          ),
        ),
        Transform.translate(
          offset: shadowOffset,
          child: Text(text, style: base.copyWith(color: shadow)),
        ),
        Text(
          text,
          style: base.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeWidth
              ..strokeJoin = StrokeJoin.round
              ..color = stroke,
          ),
        ),
        Text(text, style: base.copyWith(color: fill)),
      ],
    );
  }
}

class ArcadeButton extends StatefulWidget {
  const ArcadeButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.accent = ArcadeColors.gold,
    this.fontSize = 20,
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
    this.icon,
    this.minWidth = 0,
  });

  final String label;
  final VoidCallback onPressed;
  final bool primary;
  final Color accent;
  final double fontSize;
  final EdgeInsetsGeometry padding;
  final Widget? icon;
  final double minWidth;

  @override
  State<ArcadeButton> createState() => _ArcadeButtonState();
}

class _ArcadeButtonState extends State<ArcadeButton> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.primary
        ? (_hovered ? const Color(0xFFFFE57A) : widget.accent)
        : (_hovered ? const Color(0xFF1F2847) : ArcadeColors.panel);
    final fg = widget.primary ? ArcadeColors.ink : widget.accent;
    final border = widget.primary ? ArcadeColors.ink : widget.accent;
    final shift = _pressed ? const Offset(2, 2) : Offset.zero;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onPressed,
        child: Transform.translate(
          offset: shift,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: widget.minWidth),
            child: Container(
              padding: widget.padding,
              decoration: BoxDecoration(
                color: bg,
                border: Border.all(color: border, width: 3),
                boxShadow: _pressed
                    ? const []
                    : const [
                        BoxShadow(
                          color: Color(0xCC000000),
                          offset: Offset(4, 5),
                          blurRadius: 0,
                        ),
                      ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.icon != null) ...[
                    widget.icon!,
                    const SizedBox(width: 8),
                  ],
                  Text(
                    widget.label,
                    style: arcadeDisplay(
                      widget.fontSize,
                      color: fg,
                      letterSpacing: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class KeyCap extends StatelessWidget {
  const KeyCap(
    this.label, {
    super.key,
    this.accent = ArcadeColors.paper,
    this.fontSize = 8,
  });

  final String label;
  final Color accent;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 5),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1A223D),
        border: Border.all(color: accent.withValues(alpha: 0.78), width: 1.5),
        boxShadow: const [
          BoxShadow(color: Color(0xAA000000), offset: Offset(1.5, 2)),
        ],
      ),
      child: Text(
        label,
        style: arcadeLabel(fontSize, color: accent, height: 1.0),
      ),
    );
  }
}

class PixelHeart extends StatelessWidget {
  const PixelHeart({super.key, this.size = 18, this.empty = false});

  final double size;
  final bool empty;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _HeartPainter(empty: empty),
    );
  }
}

class _HeartPainter extends CustomPainter {
  const _HeartPainter({required this.empty});

  final bool empty;

  static const List<String> _grid = [
    '.XX.XX.',
    'XXXXXXX',
    'XXXXXXX',
    '.XXXXX.',
    '..XXX..',
    '...X...',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 7;
    final fill = Paint()
      ..color = empty ? const Color(0xFF2B324D) : ArcadeColors.hot;
    final hi = Paint()..color = const Color(0xFFFF9CA6);
    for (var r = 0; r < _grid.length; r++) {
      for (var c = 0; c < 7; c++) {
        if (_grid[r][c] == 'X') {
          canvas.drawRect(
            Rect.fromLTWH(c * cell, r * cell + cell * 0.4, cell, cell),
            fill,
          );
        }
      }
    }
    if (!empty) {
      canvas.drawRect(
        Rect.fromLTWH(cell, cell * 1.4, cell, cell),
        hi,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HeartPainter old) => old.empty != empty;
}

class PixelStar extends StatelessWidget {
  const PixelStar({
    super.key,
    this.size = 12,
    this.color = ArcadeColors.gold,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _StarPainter(color),
    );
  }
}

class _StarPainter extends CustomPainter {
  const _StarPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.width / 2;
    final path = Path()
      ..moveTo(c, 0)
      ..lineTo(c * 1.28, c * 0.72)
      ..lineTo(size.width, c)
      ..lineTo(c * 1.28, c * 1.28)
      ..lineTo(c, size.height)
      ..lineTo(c * 0.72, c * 1.28)
      ..lineTo(0, c)
      ..lineTo(c * 0.72, c * 0.72)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _StarPainter old) => old.color != color;
}

class RankMedal extends StatelessWidget {
  const RankMedal({super.key, required this.rank, this.size = 54});

  final StageRank rank;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = stageRankColor(rank);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ArcadeColors.ink,
        border: Border.all(color: color, width: 3),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            offset: const Offset(3, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Text(
        rank.badge,
        style: arcadeDisplay(
          rank == StageRank.sPlus ? size * 0.44 : size * 0.54,
          color: color,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

/// Lightweight CRT scanline + subtle edge vignette overlay.
class Scanlines extends StatelessWidget {
  const Scanlines({super.key, this.opacity = 0.06});

  final double opacity;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ScanlinePainter(opacity),
      child: const SizedBox.expand(),
    );
  }
}

class _ScanlinePainter extends CustomPainter {
  const _ScanlinePainter(this.opacity);

  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black.withValues(alpha: opacity)
      ..strokeWidth = 1.2;
    for (double y = 0; y < size.height; y += 4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          radius: 0.92,
          colors: [Color(0x00000000), Color(0x55000000)],
          stops: [0.68, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _ScanlinePainter old) => old.opacity != opacity;
}
