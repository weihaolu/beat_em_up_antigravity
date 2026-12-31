/**
 * Deterministic Canvas2D preview renderers mirroring lib/game/vfx.dart
 * and _drawMeteorBullseye in lib/game/harbor_brawl_game.dart.
 * Every renderer draws a clean snapshot at normalized progress p in [0, 1].
 */

function easeOutQuad(t) {
  return 1 - (1 - t) * (1 - t);
}

function easeOutCubic(t) {
  return 1 - Math.pow(1 - t, 3);
}

function clamp(v, lo, hi) {
  return Math.max(lo, Math.min(hi, v));
}

function lerp(a, b, t) {
  return a + (b - a) * t;
}

function lerpColor(c1, c2, t) {
  const r = Math.round(lerp(c1[0], c2[0], t));
  const g = Math.round(lerp(c1[1], c2[1], t));
  const b = Math.round(lerp(c1[2], c2[2], t));
  return [r, g, b];
}

function rgba(rgb, a) {
  return `rgba(${rgb[0]},${rgb[1]},${rgb[2]},${clamp(a, 0, 1).toFixed(3)})`;
}

export function renderProceduralVfx(ctx, kind, progress, width, height, options = {}) {
  const p = clamp(progress ?? 0, 0, 1);
  const cx = width / 2;
  const cy = height / 2;
  const facing = options.flipH ? -1 : 1;

  ctx.save();
  switch (kind) {
    case 'swing_arc': {
      const alpha = (1 - p) * (1 - p);
      const radius = 78 * (0.88 + p * 0.18);
      const startAngle = -0.95 + p * 0.25;
      const sweep = 1.75 * (1 - p * 0.28);
      ctx.translate(cx - 10 * facing, cy);
      ctx.scale(facing, 0.74);
      ctx.globalCompositeOperation = 'lighter';
      ctx.lineCap = 'round';
      // Outer flame/gold smear
      ctx.strokeStyle = rgba([255, 211, 77], 0.78 * alpha);
      ctx.lineWidth = 15 * (1 - p * 0.55);
      ctx.beginPath();
      ctx.arc(0, 0, radius, startAngle, startAngle + sweep);
      ctx.stroke();
      // White-hot core
      ctx.strokeStyle = rgba([255, 255, 255], 0.9 * alpha);
      ctx.lineWidth = 15 * 0.38 * (1 - p * 0.65);
      ctx.beginPath();
      ctx.arc(0, 0, radius, startAngle + 0.12, startAngle + 0.12 + sweep * 0.72);
      ctx.stroke();
      break;
    }

    case 'star_burst': {
      const grow = p < 0.3 ? easeOutQuad(p / 0.3) : 1.0;
      const r = 64 * (0.45 + 0.55 * grow) * (1 + p * 0.15);
      const alpha = p < 0.55 ? 1.0 : clamp((1 - p) / 0.45, 0, 1);
      const age = p * 0.21;
      const spikes = 8;
      const pts = [];
      for (let i = 0; i < spikes * 2; i++) {
        const angle = 0.3 + (i * Math.PI) / spikes + age * 0.85;
        const outer = i % 2 === 0 ? (i % 4 === 0 ? r : r * 0.72) : r * 0.26;
        pts.push([cx + Math.cos(angle) * outer, cy + Math.sin(angle) * outer]);
      }
      ctx.save();
      ctx.globalCompositeOperation = 'lighter';
      ctx.filter = 'blur(8px)';
      ctx.fillStyle = rgba([255, 200, 87], 0.45 * alpha);
      ctx.beginPath();
      pts.forEach(([x, y], i) => (i === 0 ? ctx.moveTo(x, y) : ctx.lineTo(x, y)));
      ctx.closePath();
      ctx.fill();
      ctx.restore();

      ctx.fillStyle = rgba([255, 200, 87], alpha);
      ctx.beginPath();
      pts.forEach(([x, y], i) => (i === 0 ? ctx.moveTo(x, y) : ctx.lineTo(x, y)));
      ctx.closePath();
      ctx.fill();

      ctx.fillStyle = rgba([255, 255, 255], 0.9 * alpha);
      ctx.beginPath();
      pts.forEach(([x, y], i) => {
        const ix = cx + (x - cx) * 0.5;
        const iy = cy + (y - cy) * 0.5;
        if (i === 0) ctx.moveTo(ix, iy);
        else ctx.lineTo(ix, iy);
      });
      ctx.closePath();
      ctx.fill();
      break;
    }

    case 'parry_flash': {
      const alpha = clamp(1 - p, 0, 1);
      const r = 24 + easeOutCubic(p) * 86;
      ctx.globalCompositeOperation = 'lighter';
      ctx.strokeStyle = rgba([99, 245, 255], alpha * 0.92);
      ctx.lineWidth = 5 * (1 - p * 0.65);
      ctx.beginPath();
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.stroke();

      ctx.fillStyle = rgba([255, 255, 255], alpha * 0.95);
      const drawDiamond = (rx, ry) => {
        ctx.beginPath();
        ctx.moveTo(cx - rx, cy);
        ctx.lineTo(cx, cy - ry);
        ctx.lineTo(cx + rx, cy);
        ctx.lineTo(cx, cy + ry);
        ctx.closePath();
        ctx.fill();
      };
      drawDiamond(r * 1.15, 7 * alpha);
      drawDiamond(7 * alpha, r * 1.15);
      break;
    }

    case 'flame_motes': {
      const life = 0.55;
      const t = p * life;
      const motes = [
        { ox: -36, oy: 24, vx: -28, vy: -95, size: 15, seed: 1, violet: false },
        { ox: -14, oy: 34, vx: 18, vy: -120, size: 18, seed: 2, violet: false },
        { ox: 12, oy: 28, vx: -12, vy: -105, size: 14, seed: 3, violet: false },
        { ox: 34, oy: 32, vx: 32, vy: -85, size: 13, seed: 4, violet: false },
        { ox: -4, oy: 12, vx: 4, vy: -135, size: 16, seed: 5, violet: false },
        // Right side preview: Big Malik Overdrive violet embers
        { ox: 88, oy: 28, vx: 14, vy: -100, size: 16, seed: 7, violet: true },
        { ox: 108, oy: 18, vx: -12, vy: -118, size: 14, seed: 8, violet: true },
      ];
      for (const m of motes) {
        const drag = 1.8;
        const gravity = -165;
        const mx =
          cx -
          28 +
          m.ox +
          (m.vx * (1 - Math.exp(-drag * t))) / drag +
          Math.sin(t * 18 + m.seed) * 5 * p;
        const my =
          cy +
          24 +
          m.oy +
          (m.vy * (1 - Math.exp(-drag * t))) / drag +
          0.5 * gravity * t * t;
        const s = m.size * (0.55 + 0.65 * Math.sin(Math.PI * Math.min(1, p * 1.15)));
        const hot = m.violet ? [255, 221, 251] : [255, 246, 200];
        const mid1 = m.violet ? [243, 124, 255] : [255, 211, 77];
        const mid2 = m.violet ? [179, 60, 255] : [255, 138, 43];
        const cool = m.violet ? [93, 24, 168] : [217, 52, 43];
        const core =
          p < 0.25
            ? lerpColor(hot, mid1, p / 0.25)
            : p < 0.6
            ? lerpColor(mid1, mid2, (p - 0.25) / 0.35)
            : lerpColor(mid2, cool, (p - 0.6) / 0.4);
        const alpha = p > 0.7 ? clamp((1 - p) / 0.3, 0, 1) : 1.0;

        ctx.save();
        ctx.globalCompositeOperation = 'lighter';
        ctx.fillStyle = rgba(core, 0.52 * alpha);
        ctx.beginPath();
        ctx.arc(mx, my, s * 1.25, 0, Math.PI * 2);
        ctx.fill();
        ctx.restore();

        ctx.fillStyle = rgba(core, alpha);
        ctx.beginPath();
        ctx.roundRect(mx - s * 0.625, my - s * 0.75, s * 1.25, s * 1.5, s * 0.35);
        ctx.fill();

        ctx.fillStyle = rgba(hot, 0.9 * alpha);
        ctx.beginPath();
        ctx.arc(mx, my - s * 0.1, s * 0.34, 0, Math.PI * 2);
        ctx.fill();
      }
      break;
    }

    case 'sparks': {
      const life = 0.42;
      const age = p * life;
      const tailT = Math.max(0, age - 0.036);
      const alpha = (1 - p) * (1 - p);
      const palette = [
        [255, 242, 176],
        [255, 200, 87],
        [255, 122, 61],
        [154, 247, 255],
      ];
      ctx.globalCompositeOperation = 'lighter';
      ctx.lineCap = 'round';
      for (let i = 0; i < 14; i++) {
        const ang = (i / 14) * Math.PI * 2 + 0.22;
        const spd = 220 + ((i * 73) % 210);
        const vx = Math.cos(ang) * spd + 50 * facing;
        const vy = Math.sin(ang) * spd - 85;
        const drag = 2.2;
        const grav = 900;
        const pos = (t) => [
          cx + (vx * (1 - Math.exp(-drag * t))) / drag,
          cy + (vy * (1 - Math.exp(-drag * t))) / drag + 0.5 * grav * t * t,
        ];
        const [x1, y1] = pos(tailT);
        const [x2, y2] = pos(age);
        const col = palette[i % palette.length];
        const sz = i % 3 === 0 ? 4.2 : 3.1;
        ctx.strokeStyle = rgba(col, alpha);
        ctx.lineWidth = sz * (1 - p * 0.65);
        ctx.beginPath();
        ctx.moveTo(x1, y1);
        ctx.lineTo(x2, y2);
        ctx.stroke();

        ctx.fillStyle = rgba(col, alpha);
        ctx.beginPath();
        ctx.arc(x2, y2, sz * 0.75 * (1 - p * 0.5), 0, Math.PI * 2);
        ctx.fill();
      }
      break;
    }

    case 'rings': {
      ctx.globalCompositeOperation = 'lighter';
      // Ground ring
      const gr = lerp(18, 120, easeOutCubic(p));
      const ga = Math.pow(1 - p, 1.4);
      ctx.save();
      ctx.translate(cx, cy + 44);
      ctx.scale(1, 0.36);
      ctx.strokeStyle = rgba([255, 138, 43], ga);
      ctx.lineWidth = 7 * (1 - p * 0.6);
      ctx.beginPath();
      ctx.arc(0, 0, gr, 0, Math.PI * 2);
      ctx.stroke();
      ctx.restore();

      // Air ring
      const ar = lerp(14, 72, easeOutQuad(p));
      const aa = (1 - p) * (1 - p);
      ctx.strokeStyle = rgba([154, 247, 255], aa);
      ctx.lineWidth = 6 * (1 - p * 0.7);
      ctx.beginPath();
      ctx.arc(cx, cy - 22, ar, 0, Math.PI * 2);
      ctx.stroke();
      break;
    }

    case 'meteor_bullseye': {
      const pulse = 0.55 + 0.45 * Math.sin(p * Math.PI * 2);
      ctx.globalCompositeOperation = 'lighter';
      for (const r of [78, 44, 16]) {
        ctx.strokeStyle = rgba([255, 66, 168], 0.65 * pulse);
        ctx.lineWidth = r === 78 ? 4 : 2.5;
        ctx.beginPath();
        ctx.ellipse(cx, cy + 12, r, r * 0.36, 0, 0, Math.PI * 2);
        ctx.stroke();
      }
      break;
    }

    default:
      break;
  }
  ctx.restore();
}
