"""Repairs and builds ROCK's original pixel-art WALK animation without replacing
its hand-pixelled 90s arcade visual style.

Fixes applied to the original `start_east_0..8` and `walk_east_0..8` frames:
  1. Closes the broken `walk_east_8 -> walk_east_0` loop seam by restoring the
     three recovery frames (`start_east_5..7`) right after `walk_east_7` and
     `walk_east_8`, forming a symmetric 6+6 = 12-frame loop using 100%
     original crisp pixel art with zero double-plant stomp (replacing the
     crouched `start_east_4` guard-drop pose with `walk_east_8` keeps the
     vertical walk bob symmetric with Step 1 and rolls smoothly onto the
     front foot while the back heel pushes off).
  2. Unifies the far (left) arm & glove on `start_east_5..7` (`walk_02..04`)
     with the slim side-profile `walk_east` arm style (`walk_east_8`,
     `walk_east_6`, `walk_east_5`) layered cleanly behind each frame's vest,
     eliminating the residual front-facing guard-fist pop and hand rotation
     between frames 2 -> 3 -> 4 -> 5 -> 6.
  3. Removes the 17-20px horizontal head/body jitter by aligning every frame's
     head core to `x = 139` (matching `stance.png`'s forward head offset and
     keeping sneakers centered on `x = 128`).
  4. Keeps the full 8-frame guard-drop + first-step intro (`start_east_0..7`
     -> `walk_start_00..07.png`) and starts the 12-frame loop on `walk_east_0`
     (which is pixel-identical to `start_east_8`), eliminating both the
     duplicate stutter and any seam between the intro and the walk loop.
  5. Softens stray black-tip pixel glitches on the top hair crown of
     `walk_east_1..8` back to the original warm brown hair-outline color.

Outputs:
  assets/images/hero/walk_start_00.png .. walk_start_07.png  (8-frame intro)
  assets/images/hero/walk_00.png       .. walk_11.png        (12-frame loop)
  assets/raw/hero_anim/sheets/walk_sheet.png                 (QA/source sheet)
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from build_hero_sprites import remove_chroma_green

ROOT = Path(__file__).resolve().parent.parent
ORIG_DIR = ROOT / "assets" / "raw" / "hero_anim" / "walk_orig"
HERO_OUT = ROOT / "assets" / "images" / "hero"
RAW_SHEETS = ROOT / "assets" / "raw" / "hero_anim" / "sheets"

CANVAS_W, CANVAS_H = 256, 260
HEAD_ANCHOR_X = 139.0  # Matches stance.png forward head lean & keeps feet centered at 128


def load_palette(orig_dir: Path) -> np.ndarray:
    pixels = []
    for pfx in ("start_east", "walk_east"):
        for i in range(9):
            arr = np.asarray(Image.open(orig_dir / f"{pfx}_{i}.png").convert("RGBA"))
            pixels.append(arr[arr[:, :, 3] > 128][:, :3])
    return np.unique(np.concatenate(pixels, axis=0), axis=0)


def quantize_to_palette(img: Image.Image, palette: np.ndarray) -> Image.Image:
    arr = np.asarray(img.convert("RGBA")).copy()
    alpha = arr[:, :, 3] >= 128
    rgb = arr[:, :, :3].astype(np.int32)
    opaque = rgb[alpha]
    dists = ((opaque[:, None, :] - palette[None, :, :].astype(np.int32)) ** 2).sum(
        axis=2
    )
    nearest = palette[dists.argmin(axis=1)]
    out = np.zeros_like(arr)
    out[alpha, :3] = nearest
    out[alpha, 3] = 255
    return Image.fromarray(out, "RGBA")


def center_on_canvas(img: Image.Image, anchor_x: float = HEAD_ANCHOR_X) -> Image.Image:
    """Aligns the sprite horizontally by its head median X with soles on bottom row."""
    arr = np.asarray(img.convert("RGBA"))
    a = arr[:, :, 3] > 128
    ys, xs = np.where(a)
    y0, y1 = int(ys.min()), int(ys.max())
    h = y1 - y0 + 1
    hmask = a & (np.arange(img.height)[:, None] <= y0 + int(h * 0.18))
    hx = float(np.median(np.where(hmask)[1]))
    dx = int(round(anchor_x - hx))
    dy = CANVAS_H - (y1 + 1)

    x0, x1 = int(xs.min()), int(xs.max())
    assert x0 + dx >= 0 and x1 + dx < CANVAS_W and y0 + dy >= 0, (
        f"Centered sprite overflows canvas: x=({x0+dx}..{x1+dx}), y0={y0+dy}"
    )
    canvas = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
    canvas.alpha_composite(img, (dx, dy))
    return canvas


def soften_crown_black_tips(img: Image.Image) -> Image.Image:
    """Replaces stray near-black pixels on the upper hair spikes (above the brow
    and right of the back-ear root) with the original warm brown hair outline.
    """
    arr = np.asarray(img.convert("RGBA")).copy()
    a = arr[:, :, 3] > 128
    ys, _ = np.where(a)
    y0 = int(ys.min())
    # Restrict strictly to the top 17 rows of the spiky blonde hair crown.
    crown = arr[y0 : y0 + 17, :, :]
    ca = crown[:, :, 3] > 128
    lum = (
        crown[:, :, 0] * 0.299 + crown[:, :, 1] * 0.587 + crown[:, :, 2] * 0.114
    )
    # Dark brown/black stray smudges at the very tips of the spikes
    stray = ca & (lum < 48)
    # Warm brown hair-outline pixel taken directly from original walk_east_0
    warm_outline = np.array([107, 47, 25], dtype=np.uint8)
    crown[stray, :3] = warm_outline
    arr[y0 : y0 + 17, :, :] = crown
    return Image.fromarray(arr, "RGBA")


def build_mid_step2(source_jpg: Path, palette: np.ndarray) -> Image.Image:
    rgba = remove_chroma_green(Image.open(source_jpg))
    a = rgba[:, :, 3] > 128
    ys, xs = np.where(a)
    crop = Image.fromarray(
        rgba[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1], "RGBA"
    )
    # Exact midpoint height between walk_east_6 (h=251) and start_east_4 (h=243)
    target_h = 247
    target_w = round(crop.width * target_h / crop.height)
    small = crop.resize((target_w, target_h), Image.BOX)
    quantized = quantize_to_palette(small, palette)
    return soften_crown_black_tips(center_on_canvas(quantized))


def transplant_far_arm(
    target_im: Image.Image,
    donor_im: Image.Image,
    *,
    dx: int = 0,
    dy: int = 0,
) -> Image.Image:
    """Replaces the far (viewer-right) arm on a `start_east_*` recovery frame
    with a matching native `walk_east_*` side-profile arm layered cleanly behind
    the target's untouched vest and trousers so the left hand never rotates or
    pops across the Step-2 return swing.
    """
    t = np.asarray(target_im.convert("RGBA")).copy()
    d = np.asarray(donor_im.convert("RGBA"))

    def compute_seam_x(arr: np.ndarray) -> dict[int, int]:
        a = arr[:, :, 3] > 128
        r = arr[:, :, 0].astype(int)
        b = arr[:, :, 2].astype(int)
        is_skin = a & (r > 135) & (r > b + 20)
        seam: dict[int, int] = {}
        for y in range(46, 152):
            if y < 110:
                sxs = [x for x in range(157, 178) if is_skin[y, x]]
                seam[y] = min(sxs) if sxs else 166
            elif y < 122:
                seam[y] = 165
            else:
                # Below y=122 trousers stay strictly at x <= 165; keep them untouched.
                seam[y] = 166
        return seam

    seamt = compute_seam_x(t)
    seamd = compute_seam_x(d)

    # Erase target's old far arm strictly right of its vest/trouser contour.
    for y in range(46, 152):
        t[y, seamt[y] : 212] = 0

    # Paint donor's side-profile far arm shifted by (dx, dy) strictly behind
    # target's untouched vest and trousers (only into transparent pixels).
    for y in range(46, 152):
        src_start = max(157, seamd[y] - 1)
        for x in range(src_start, 212):
            if d[y, x, 3] <= 128:
                continue
            tx, ty = x + dx, y + dy
            if not (0 <= tx < CANVAS_W and 0 <= ty < CANVAS_H):
                continue
            if t[ty, tx, 3] <= 128 and tx >= min(seamt.get(ty, 166), seamd[y]):
                t[ty, tx] = d[y, x]

    return Image.fromarray(t, "RGBA")


def build_walk(orig_dir: Path, qa_dir: Path | None) -> None:
    HERO_OUT.mkdir(parents=True, exist_ok=True)
    RAW_SHEETS.mkdir(parents=True, exist_ok=True)

    palette = load_palette(orig_dir)

    def orig(name: str, *, clean_crown: bool = False) -> Image.Image:
        im = center_on_canvas(Image.open(orig_dir / f"{name}.png").convert("RGBA"))
        return soften_crown_black_tips(im) if clean_crown else im

    # Full 8-frame guard-drop + first-step intro: S0 -> S1 -> S2 -> S3 -> S4 -> S5 -> S6 -> S7
    # Flows pixel-seamlessly into walk_00 = W0 (which is bit-identical to start_east_8).
    walk_start = [orig(f"start_east_{i}") for i in range(8)]
    for i, im in enumerate(walk_start):
        im.save(HERO_OUT / f"walk_start_{i:02d}.png")

    # 12-frame symmetric 6+6 walk loop (100% original crisp pixel art):
    #   Step 1 (Left leg forward):  W0 -> W1 -> W2 -> W3 -> W4 -> W5
    #   Step 2 (Right leg forward): W6 -> W7 -> W8 -> S5* -> S6* -> S7*
    w5_frame = orig("walk_east_5", clean_crown=True)
    w6_frame = orig("walk_east_6", clean_crown=True)
    w7_frame = orig("walk_east_7", clean_crown=True)
    w8_frame = orig("walk_east_8", clean_crown=True)

    # Align the Step-2 return swing (S5*, S6*, S7*) to the exact same slim
    # side-profile walk_east left hand as W5, W6, W7, W8, and W0.
    s5_fixed = transplant_far_arm(orig("start_east_5"), w8_frame, dx=-2, dy=2)
    s6_fixed = transplant_far_arm(orig("start_east_6"), w6_frame, dx=0, dy=2)
    s7_fixed = transplant_far_arm(orig("start_east_7"), w5_frame, dx=0, dy=-2)

    walk_loop = [
        orig("walk_east_0"),
        orig("walk_east_1", clean_crown=True),
        orig("walk_east_2", clean_crown=True),
        orig("walk_east_3", clean_crown=True),
        orig("walk_east_4", clean_crown=True),
        w5_frame,
        w6_frame,
        w7_frame,
        w8_frame,
        s5_fixed,
        s6_fixed,
        s7_fixed,
    ]
    for i, im in enumerate(walk_loop):
        im.save(HERO_OUT / f"walk_{i:02d}.png")

    # Save clean RGBA sheet of the 12-frame walk loop
    sheet = Image.new("RGBA", (CANVAS_W * 6, CANVAS_H * 2), (0, 0, 0, 0))
    for i, im in enumerate(walk_loop):
        sheet.alpha_composite(im, (CANVAS_W * (i % 6), CANVAS_H * (i // 6)))
    sheet.save(RAW_SHEETS / "walk_sheet.png")
    print(f"Wrote {len(walk_start)} walk_start frames and {len(walk_loop)} walk loop frames.")

    if qa_dir is not None:
        qa_dir.mkdir(parents=True, exist_ok=True)
        bg_col = (18, 22, 38, 255)
        cw = 176
        qa = Image.new("RGBA", (cw * 6, CANVAS_H * 2 + 40), bg_col)
        draw = ImageDraw.Draw(qa)
        labels = [
            "0:W0", "1:W1", "2:W2", "3:W3", "4:W4", "5:W5",
            "6:W6", "7:W7", "8:W8", "9:S5*", "10:S6*", "11:S7*",
        ]
        for i, (lab, im) in enumerate(zip(labels, walk_loop)):
            r, col = i // 6, i % 6
            rx, ry = col * cw, r * (CANVAS_H + 20) + 20
            crop = im.crop((int(HEAD_ANCHOR_X) - cw // 2, 0, int(HEAD_ANCHOR_X) + cw // 2, CANVAS_H))
            draw.line([(rx + cw // 2, ry), (rx + cw // 2, ry + CANVAS_H)], fill=(255, 255, 255, 40))
            draw.line([(rx, ry + 10), (rx + cw, ry + 10)], fill=(80, 230, 255, 90))
            qa.alpha_composite(crop, (rx, ry))
            draw.text((rx + 6, ry - 16), lab, fill=(255, 230, 120, 255))
        qa.save(qa_dir / "qa_walk_repaired.png")

        # Animated GIF preview at 16.5 fps
        gif_frames = []
        for im in walk_loop:
            bg = Image.new("RGBA", im.size, bg_col)
            bg.alpha_composite(im)
            gif_frames.append(bg.convert("P", palette=Image.ADAPTIVE, colors=160))
        gif_frames[0].save(
            qa_dir / "qa_walk_repaired.gif",
            save_all=True,
            append_images=gif_frames[1:],
            duration=60,
            loop=0,
            disposal=2,
        )

        # Alignment check: stance.png -> walk_start_00..02 -> walk_00 -> walk_05 at 190px runtime scale
        stance = Image.open(HERO_OUT / "stance.png").convert("RGBA")
        samples = [
            ("STANCE", stance, 359.0),
            ("INTRO 0 (S0)", walk_start[0], 254.0),
            ("INTRO 4 (S4)", walk_start[4], 254.0),
            ("INTRO 7 (S7)", walk_start[7], 254.0),
            ("WALK 0 (W0)", walk_loop[0], 254.0),
            ("WALK 7 (W7)", walk_loop[7], 254.0),
            ("WALK 8 (W8)", walk_loop[8], 254.0),
        ]
        cell = 230
        comp = Image.new("RGBA", (cell * len(samples), 250), bg_col)
        cd = ImageDraw.Draw(comp)
        gy, hy = 232, 232 - 190
        cd.line([(0, gy), (comp.width, gy)], fill=(255, 220, 80, 160))
        cd.line([(0, hy), (comp.width, hy)], fill=(80, 230, 255, 160))
        for i, (lab, im, fh) in enumerate(samples):
            sc = 190.0 / fh
            rw, rh = round(im.width * sc), round(im.height * sc)
            scaled = im.resize((rw, rh), Image.NEAREST)
            cx = i * cell + cell // 2
            cd.line([(cx, 20), (cx, 240)], fill=(255, 255, 255, 45))
            comp.alpha_composite(scaled, (cx - rw // 2, gy - rh))
            cd.text((i * cell + 8, 6), lab, fill=(240, 244, 255, 255))
        comp.save(qa_dir / "qa_walk_stance_lineup.png")
        print(f"Wrote QA previews to {qa_dir}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--orig-dir", type=Path, default=ORIG_DIR)
    parser.add_argument("--qa-dir", type=Path, default=None)
    args = parser.parse_args()
    build_walk(args.orig_dir, args.qa_dir)


if __name__ == "__main__":
    main()
