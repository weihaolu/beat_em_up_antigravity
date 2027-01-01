import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import 'config.dart';
import 'sprites.dart';

/// Renders bold outlined arcade text centered on [center].
void paintArcadeText(
  Canvas canvas,
  String text,
  Offset center, {
  required double fontSize,
  required Color color,
  Color stroke = const Color(0xFF0A0B14),
  double strokeWidth = 6,
  double alpha = 1,
  double scale = 1,
  double rotation = 0,
  double letterSpacing = 0,
  String fontFamily = 'Bungee',
  bool shadow = true,
}) {
  if (alpha <= 0.01 || text.isEmpty) return;
  final key = Object.hash(
    text,
    fontSize,
    color,
    stroke,
    strokeWidth,
    letterSpacing,
    fontFamily,
    shadow,
  );
  // Text layout is expensive: reuse laid-out painters across frames (LRU) and
  // apply per-frame fades with a small alpha layer instead of re-layouting.
  var painters = _arcadeTextCache.remove(key);
  painters ??= _layoutArcadeText(
    text,
    fontSize: fontSize,
    color: color,
    stroke: stroke,
    strokeWidth: strokeWidth,
    letterSpacing: letterSpacing,
    fontFamily: fontFamily,
    shadow: shadow,
  );
  _arcadeTextCache[key] = painters;
  if (_arcadeTextCache.length > 96) {
    final evicted = _arcadeTextCache.remove(_arcadeTextCache.keys.first);
    evicted?.fill.dispose();
    evicted?.stroke.dispose();
  }
  final fill = painters.fill;

  canvas.save();
  canvas.translate(center.dx, center.dy);
  if (rotation != 0) canvas.rotate(rotation);
  if (scale != 1) canvas.scale(scale);
  final offset = Offset(-fill.width / 2, -fill.height / 2);
  final fade = alpha < 0.995;
  if (fade) {
    final pad = strokeWidth + fontSize * 0.2;
    canvas.saveLayer(
      Rect.fromLTWH(
        offset.dx - pad,
        offset.dy - pad,
        fill.width + pad * 2,
        fill.height + pad * 2,
      ),
      Paint()..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0)),
    );
  }
  painters.stroke.paint(canvas, offset);
  fill.paint(canvas, offset);
  if (fade) canvas.restore();
  canvas.restore();
}

/// Insertion-ordered map used as a small LRU of laid-out arcade text.
final Map<int, ({TextPainter fill, TextPainter stroke})> _arcadeTextCache =
    <int, ({TextPainter fill, TextPainter stroke})>{};

({TextPainter fill, TextPainter stroke}) _layoutArcadeText(
  String text, {
  required double fontSize,
  required Color color,
  required Color stroke,
  required double strokeWidth,
  required double letterSpacing,
  required String fontFamily,
  required bool shadow,
}) {
  final weight = fontFamily == 'PressStart' ? FontWeight.w400 : FontWeight.w700;
  final base = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSize,
    height: 1.0,
    letterSpacing: letterSpacing,
    fontWeight: weight,
  );
  final fill = TextPainter(
    text: TextSpan(
      text: text,
      style: base.copyWith(
        color: color,
        shadows: shadow
            ? [
                Shadow(
                  color: const Color(0xFF06070F).withValues(alpha: 0.9),
                  offset: Offset(fontSize * 0.07, fontSize * 0.09),
                ),
              ]
            : null,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final strokePainter = TextPainter(
    text: TextSpan(
      text: text,
      style: base.copyWith(
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeJoin = StrokeJoin.round
          ..color = stroke,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  return (fill: fill, stroke: strokePainter);
}

abstract class Vfx {
  Vfx(this.life);

  final double life;
  double age = 0;

  bool get isDone => age >= life;
  double get progress => (age / life).clamp(0.0, 1.0);

  void update(double dt) {
    age += dt;
  }

  void render(Canvas canvas);
}

class SparkVfx extends Vfx {
  SparkVfx({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.color,
    this.size = 3.2,
    this.gravity = 900,
    this.drag = 2.2,
    double life = 0.42,
  }) : super(life);

  final double x;
  final double y;
  final double vx;
  final double vy;
  final Color color;
  final double size;
  final double gravity;
  final double drag;

  double _dx(double t) => vx * (1 - math.exp(-drag * t)) / drag;
  double _dy(double t) =>
      vy * (1 - math.exp(-drag * t)) / drag + 0.5 * gravity * t * t;

  @override
  void render(Canvas canvas) {
    final p = progress;
    final alpha = (1 - p) * (1 - p);
    final cx = x + _dx(age);
    final cy = y + _dy(age);
    final tailT = math.max(0.0, age - 0.036);
    final tx = x + _dx(tailT);
    final ty = y + _dy(tailT);
    final paint = Paint()
      ..color = color.withValues(alpha: alpha)
      ..strokeWidth = size * (1 - p * 0.65)
      ..strokeCap = StrokeCap.round
      ..blendMode = BlendMode.plus;
    canvas.drawLine(Offset(tx, ty), Offset(cx, cy), paint);
    canvas.drawCircle(Offset(cx, cy), size * 0.75 * (1 - p * 0.5), paint);
  }
}

class FlameMoteVfx extends Vfx {
  FlameMoteVfx({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.size,
    double life = 0.55,
    this.gravity = -165,
    this.drag = 1.8,
    this.seed = 0,
    this.violet = false,
  }) : super(life);

  final double x;
  final double y;
  final double vx;
  final double vy;
  final double size;
  final double gravity;
  final double drag;
  final int seed;
  final bool violet;

  @override
  void render(Canvas canvas) {
    final p = progress;
    final t = age;
    final cx =
        x +
        vx * (1 - math.exp(-drag * t)) / drag +
        math.sin(t * 18 + seed) * 5 * p;
    final cy =
        y + vy * (1 - math.exp(-drag * t)) / drag + 0.5 * gravity * t * t;
    final s = size * (0.55 + 0.65 * math.sin(math.pi * math.min(1, p * 1.15)));

    final hot = violet ? const Color(0xFFFFDDFB) : const Color(0xFFFFF6C8);
    final mid1 = violet ? const Color(0xFFF37CFF) : const Color(0xFFFFD34D);
    final mid2 = violet ? const Color(0xFFB33CFF) : const Color(0xFFFF8A2B);
    final cool = violet ? const Color(0xFF5D18A8) : const Color(0xFFD9342B);

    final Color core;
    if (p < 0.25) {
      core = Color.lerp(hot, mid1, p / 0.25)!;
    } else if (p < 0.6) {
      core = Color.lerp(mid1, mid2, (p - 0.25) / 0.35)!;
    } else {
      core = Color.lerp(mid2, cool, (p - 0.6) / 0.4)!;
    }
    final alpha = p > 0.7 ? ((1 - p) / 0.3).clamp(0.0, 1.0) : 1.0;
    canvas.drawCircle(
      Offset(cx, cy),
      s * 1.25,
      Paint()
        ..color = core.withValues(alpha: 0.52 * alpha)
        ..blendMode = BlendMode.plus,
    );
    final rect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: s * 1.25,
      height: s * 1.5,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(s * 0.35)),
      Paint()..color = core.withValues(alpha: alpha),
    );
    canvas.drawCircle(
      Offset(cx, cy - s * 0.1),
      s * 0.34,
      Paint()..color = hot.withValues(alpha: 0.9 * alpha),
    );
  }
}

class DustVfx extends Vfx {
  DustVfx({
    required this.x,
    required this.y,
    required this.vx,
    required this.radius,
    double life = 0.44,
  }) : super(life);

  final double x;
  final double y;
  final double vx;
  final double radius;

  @override
  void render(Canvas canvas) {
    final p = progress;
    final alpha = (1 - p) * 0.36;
    final r = radius * (0.45 + p * 1.22);
    final cx = x + vx * age;
    final cy = y - 6 - p * 10;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy), width: r * 2, height: r * 0.9),
      Paint()..color = const Color(0xFFD8C7B0).withValues(alpha: alpha),
    );
  }
}

class GroundRingVfx extends Vfx {
  GroundRingVfx({
    required this.x,
    required this.y,
    required this.startRadius,
    required this.endRadius,
    required this.color,
    this.thickness = 5,
    this.groundSquash = 0.36,
    double life = 0.45,
    this.fadePower = 1.4,
  }) : super(life);

  final double x;
  final double y;
  final double startRadius;
  final double endRadius;
  final Color color;
  final double thickness;
  final double groundSquash;
  final double fadePower;

  @override
  void render(Canvas canvas) {
    final p = progress;
    final r = ui.lerpDouble(
      startRadius,
      endRadius,
      Curves.easeOutCubic.transform(p),
    )!;
    final alpha = math.pow(1 - p, fadePower).toDouble();
    final paint = Paint()
      ..color = color.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness * (1 - p * 0.6)
      ..blendMode = BlendMode.plus;
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(1, groundSquash);
    canvas.drawCircle(Offset.zero, r, paint);
    canvas.restore();
  }
}

class AirRingVfx extends Vfx {
  AirRingVfx({
    required this.x,
    required this.y,
    required this.startRadius,
    required this.endRadius,
    required this.color,
    this.thickness = 6,
    double life = 0.30,
  }) : super(life);

  final double x;
  final double y;
  final double startRadius;
  final double endRadius;
  final Color color;
  final double thickness;

  @override
  void render(Canvas canvas) {
    final p = progress;
    final r = ui.lerpDouble(
      startRadius,
      endRadius,
      Curves.easeOutQuad.transform(p),
    )!;
    final alpha = (1 - p) * (1 - p);
    canvas.drawCircle(
      Offset(x, y),
      r,
      Paint()
        ..color = color.withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness * (1 - p * 0.7)
        ..blendMode = BlendMode.plus,
    );
  }
}

/// Crisp crescent swing/punch smear arc drawn in front of a fighter.
class SwingArcVfx extends Vfx {
  SwingArcVfx({
    required this.x,
    required this.y,
    required this.facing,
    required this.radius,
    required this.color,
    this.thickness = 12,
    this.startAngle = -0.95,
    this.sweep = 1.75,
    this.verticalScale = 0.74,
    double life = 0.15,
  }) : super(life);

  final double x;
  final double y;
  final int facing;
  final double radius;
  final Color color;
  final double thickness;
  final double startAngle;
  final double sweep;
  final double verticalScale;

  @override
  void render(Canvas canvas) {
    final p = progress;
    final alpha = (1 - p) * (1 - p);
    final rect = Rect.fromCircle(
      center: Offset.zero,
      radius: radius * (0.88 + p * 0.18),
    );
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(facing.toDouble(), verticalScale);
    final outer = Paint()
      ..color = color.withValues(alpha: 0.76 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness * (1 - p * 0.55)
      ..strokeCap = StrokeCap.round
      ..blendMode = BlendMode.plus;
    canvas.drawArc(
      rect,
      startAngle + p * 0.25,
      sweep * (1 - p * 0.28),
      false,
      outer,
    );
    final core = Paint()
      ..color = Colors.white.withValues(alpha: 0.88 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness * 0.38 * (1 - p * 0.65)
      ..strokeCap = StrokeCap.round
      ..blendMode = BlendMode.plus;
    canvas.drawArc(
      rect,
      startAngle + 0.12 + p * 0.28,
      sweep * 0.72,
      false,
      core,
    );
    canvas.restore();
  }
}

class StarBurstVfx extends Vfx {
  StarBurstVfx({
    required this.x,
    required this.y,
    required this.radius,
    required this.color,
    double life = 0.21,
    this.rotation = 0.3,
  }) : super(life);

  final double x;
  final double y;
  final double radius;
  final Color color;
  final double rotation;

  @override
  void render(Canvas canvas) {
    final p = progress;
    final grow = p < 0.3 ? Curves.easeOutQuad.transform(p / 0.3) : 1.0;
    final r = radius * (0.45 + 0.55 * grow) * (1 + p * 0.15);
    final alpha = p < 0.55 ? 1.0 : ((1 - p) / 0.45).clamp(0.0, 1.0);
    final points = <Offset>[];
    const spikes = 8;
    for (var i = 0; i < spikes * 2; i++) {
      final angle = rotation + i * math.pi / spikes + age * 0.85;
      final outer = i.isEven ? (i % 4 == 0 ? r : r * 0.72) : r * 0.26;
      points.add(
        Offset(x + math.cos(angle) * outer, y + math.sin(angle) * outer),
      );
    }
    final path = Path()..addPolygon(points, true);
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.35 * alpha)
        ..blendMode = BlendMode.plus
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: alpha));
    final inner = Path()
      ..addPolygon(
        points
            .map((o) => Offset(x + (o.dx - x) * 0.5, y + (o.dy - y) * 0.5))
            .toList(),
        true,
      );
    canvas.drawPath(
      inner,
      Paint()..color = Colors.white.withValues(alpha: 0.88 * alpha),
    );
  }
}

/// Time-dilation diamond flash for Perfect Parry & Projectile Reflection.
class ParryFlashVfx extends Vfx {
  ParryFlashVfx({required this.x, required this.y}) : super(0.32);

  final double x;
  final double y;

  @override
  void render(Canvas canvas) {
    final p = progress;
    final alpha = (1 - p).clamp(0.0, 1.0);
    final r = 24 + Curves.easeOutCubic.transform(p) * 86;
    final paint = Paint()
      ..color = const Color(0xFF63F5FF).withValues(alpha: alpha * 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5 * (1 - p * 0.65)
      ..blendMode = BlendMode.plus;
    canvas.drawCircle(Offset(x, y), r, paint);

    // 4-point cross flare
    final flare = Path()
      ..moveTo(x - r * 1.15, y)
      ..lineTo(x, y - 7 * alpha)
      ..lineTo(x + r * 1.15, y)
      ..lineTo(x, y + 7 * alpha)
      ..close()
      ..moveTo(x, y - r * 1.15)
      ..lineTo(x + 7 * alpha, y)
      ..lineTo(x, y + r * 1.15)
      ..lineTo(x - 7 * alpha, y)
      ..close();
    canvas.drawPath(
      flare,
      Paint()
        ..color = Colors.white.withValues(alpha: alpha * 0.92)
        ..blendMode = BlendMode.plus,
    );
  }
}

class ComicTextVfx extends Vfx {
  ComicTextVfx({
    required this.x,
    required this.y,
    required this.text,
    required this.color,
    this.fontSize = 34,
    this.rotation = -0.08,
    this.rise = 46,
    double life = 0.62,
    this.strokeWidth = 6,
    this.stroke = const Color(0xFF0A0B14),
  }) : super(life);

  final double x;
  final double y;
  final String text;
  final Color color;
  final double fontSize;
  final double rotation;
  final double rise;
  final double strokeWidth;
  final Color stroke;

  @override
  void render(Canvas canvas) {
    final p = progress;
    final pop = p < 0.22
        ? 0.55 + 0.6 * Curves.easeOutBack.transform(p / 0.22)
        : 1.0 + 0.06 * math.sin((p - 0.22) * 7);
    final alpha = p < 0.62 ? 1.0 : ((1 - p) / 0.38).clamp(0.0, 1.0);
    final center = Offset(x, y - rise * Curves.easeOutQuad.transform(p));
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    paintArcadeText(
      canvas,
      text,
      Offset.zero,
      fontSize: fontSize,
      color: color,
      stroke: stroke,
      strokeWidth: strokeWidth,
      alpha: alpha,
      scale: pop,
    );
    canvas.restore();
  }
}

class FloatingTextVfx extends Vfx {
  FloatingTextVfx({
    required this.x,
    required this.y,
    required this.text,
    required this.color,
    this.fontSize = 13,
    this.rise = 48,
    double life = 0.95,
    this.fontFamily = 'PressStart',
  }) : super(life);

  final double x;
  final double y;
  final String text;
  final Color color;
  final double fontSize;
  final double rise;
  final String fontFamily;

  @override
  void render(Canvas canvas) {
    final p = progress;
    final alpha = p < 0.7 ? 1.0 : ((1 - p) / 0.3).clamp(0.0, 1.0);
    final pop = p < 0.12 ? 0.8 + 0.2 * (p / 0.12) : 1.0;
    paintArcadeText(
      canvas,
      text,
      Offset(x, y - rise * Curves.easeOutCubic.transform(p)),
      fontSize: fontSize,
      color: color,
      strokeWidth: 4,
      alpha: alpha,
      scale: pop,
      fontFamily: fontFamily,
      letterSpacing: 0.4,
    );
  }
}

class AfterimageVfx extends Vfx {
  AfterimageVfx({
    required this.sprite,
    required this.x,
    required this.y,
    required this.z,
    required this.facing,
    required this.figureHeight,
    required this.color,
    this.size = 1.0,
    this.sourceWidth = GameSprites.actionWidth,
    this.sourceHeight = GameSprites.actionHeight,
    double life = 0.26,
    this.alphaScale = 0.52,
  }) : super(life);

  final Sprite sprite;
  final double x;
  final double y;
  final double z;
  final int facing;
  final double figureHeight;
  final Color color;
  final double size;
  final double sourceWidth;
  final double sourceHeight;
  final double alphaScale;

  @override
  void render(Canvas canvas) {
    final p = progress;
    final alpha = (1 - p) * alphaScale;
    final s = kBaseFighterHeight * size * depthScaleAt(y) / figureHeight;
    final paint = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false
      ..color = Colors.white.withValues(alpha: alpha)
      ..colorFilter = ColorFilter.mode(color, BlendMode.srcATop);
    canvas.save();
    canvas.translate(x, y - z);
    canvas.scale(facing.toDouble(), 1);
    sprite.render(
      canvas,
      position: Vector2.zero(),
      size: Vector2(sourceWidth * s, sourceHeight * s),
      anchor: Anchor.bottomCenter,
      overridePaint: paint,
    );
    canvas.restore();
  }
}
