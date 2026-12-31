"""Builds ROCK's consistent combat stances and 8-frame straight-cross PUNCH cycle
on a uniform 340x270 crisp 125-color pixel-art canvas (figureHeight=254,
matching walk, run, jump, fall, and get-up 1:1).

Canonical design source:
  assets/raw/hero_anim/combat_sources/orig_ready.png  (Start / Idle Stance)

Generated sources (chroma-keyed #00FF00):
  assets/raw/hero_anim/combat_sources/guard_v2.jpg         (Defensive Guard)
  assets/raw/hero_anim/combat_sources/punch_launch_v3.jpg  (4-frame Coil, Aim, Impact, Follow-through)
  assets/raw/hero_anim/combat_sources/punch_drive_v2.jpg   (3-frame Mid-Drive triptych)
  assets/raw/hero_anim/combat_sources/punch_recover_v3.jpg (4-frame Recovery strip)

Outputs:
  assets/images/hero/stance.png            (Idle / Start Stance)
  assets/images/hero/ready.png             (Defensive Guard / Parry)
  assets/images/hero/punch_00.png .. 07    (8-frame Punch cycle)
  assets/images/hero/windup.png            (Alias of punch_02 Aim/Windup for legacy callers)
  assets/images/hero/punch.png             (Alias of punch_04 Full Impact for legacy callers)
  assets/raw/hero_anim/sheets/combat_sheet.png
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

from build_hero_sprites import extract_components, remove_chroma_green
from build_walk_sprites import load_palette, soften_crown_black_tips

ROOT = Path(__file__).resolve().parent.parent
ORIG_WALK_DIR = ROOT / "assets" / "raw" / "hero_anim" / "walk_orig"
COMBAT_SRC_DIR = ROOT / "assets" / "raw" / "hero_anim" / "combat_sources"
HERO_OUT = ROOT / "assets" / "images" / "hero"
RAW_SHEETS = ROOT / "assets" / "raw" / "hero_anim" / "sheets"

CANVAS_W, CANVAS_H = 340, 270
COMBAT_FIGURE_HEIGHT = 254.0
# Head core offset (+11px right of canvas center) matches walk_start_00..07 and
# walk_00..11 (139 - 128 = +11) 1:1 so idle <-> walk <-> guard <-> punch never
# snap horizontally when rendered with Anchor.bottomCenter.
HEAD_ANCHOR_X = CANVAS_W / 2.0 + 11.0  # 181.0


def clean_small_blobs(im: Image.Image, max_blob_area: int = 160) -> Image.Image:
    arr = np.asarray(im.convert("RGBA")).copy()
    lbl, n = ndimage.label(arr[:, :, 3] > 128, structure=np.ones((3, 3)))
    if n <= 1:
        return im
    sizes = [(lbl == k).sum() for k in range(1, n + 1)]
    main_k = int(np.argmax(sizes)) + 1
    for k in range(1, n + 1):
        if k != main_k and sizes[k - 1] < max_blob_area:
            arr[lbl == k] = 0
    return Image.fromarray(arr, "RGBA")


def mode_quantize_downscale(
    crop_rgba: Image.Image,
    target_h: int,
    palette: np.ndarray,
) -> Image.Image:
    """Quantizes high-res opaque pixels to the 125-color hero palette FIRST,
    then downscales using majority-vote (mode) per output cell so outlines stay
    razor-sharp with zero muddy anti-aliasing fringe.
    """
    arr = np.asarray(crop_rgba.convert("RGBA"))
    a = arr[:, :, 3] > 128
    ys, xs = np.where(a)
    arr = arr[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
    h, w = arr.shape[:2]

    th = max(1, int(round(target_h)))
    tw = max(1, int(round(w * th / h)))

    alpha = arr[:, :, 3] >= 128
    idx_map = np.full((h, w), -1, dtype=np.int16)
    opaque_rgb = arr[alpha, :3].astype(np.int32)
    pal32 = palette.astype(np.int32)
    nearest = np.empty(len(opaque_rgb), dtype=np.int16)
    step = 24000
    for s in range(0, len(opaque_rgb), step):
        chunk = opaque_rgb[s : s + step]
        d = ((chunk[:, None, :] - pal32[None, :, :]) ** 2).sum(axis=2)
        nearest[s : s + step] = d.argmin(axis=1)
    idx_map[alpha] = nearest

    out = np.zeros((th, tw, 4), dtype=np.uint8)
    for ty in range(th):
        y0 = int(round(ty * h / th))
        y1 = max(y0 + 1, int(round((ty + 1) * h / th)))
        for tx in range(tw):
            x0 = int(round(tx * w / tw))
            x1 = max(x0 + 1, int(round((tx + 1) * w / tw)))
            cell = idx_map[y0:y1, x0:x1].ravel()
            opa = cell[cell >= 0]
            if len(opa) * 2 < len(cell):
                continue
            vals, counts = np.unique(opa, return_counts=True)
            out[ty, tx, :3] = palette[vals[counts.argmax()]]
            out[ty, tx, 3] = 255

    im = clean_small_blobs(Image.fromarray(out, "RGBA"))
    return soften_crown_black_tips(im)


def place_by_head_anchor(
    im: Image.Image,
    target_h: int,
    palette: np.ndarray,
    *,
    anchor_x: float = HEAD_ANCHOR_X,
    x_nudge: int = 0,
) -> Image.Image:
    """Places a combat pose onto the 340x270 canvas anchored by ROCK's head
    core (top 18% of body, matching walk_00..11's +11px center offset) with a
    controlled forward lunge nudge during punch impact frames.
    """
    q = mode_quantize_downscale(im, target_h, palette)
    arr = np.asarray(q)
    a = arr[:, :, 3] > 128
    ys, xs = np.where(a)
    y0, y1 = int(ys.min()), int(ys.max())
    x0, x1 = int(xs.min()), int(xs.max())
    h = y1 - y0 + 1

    hmask = a & (np.arange(q.height)[:, None] <= y0 + int(h * 0.18))
    head_cx = float(np.median(np.where(hmask)[1]))

    dx = int(round(anchor_x - head_cx)) + x_nudge
    dy = CANVAS_H - (y1 + 1)

    dx = max(-x0, min(CANVAS_W - 1 - x1, dx))
    dy = max(-y0, min(CANVAS_H - 1 - y1, dy))

    canvas = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
    canvas.alpha_composite(q, (dx, dy))
    return canvas


def build_combat(src_dir: Path, qa_dir: Path | None) -> None:
    HERO_OUT.mkdir(parents=True, exist_ok=True)
    RAW_SHEETS.mkdir(parents=True, exist_ok=True)

    palette = load_palette(ORIG_WALK_DIR)

    # 1. Canonical Start / Idle Stance (from orig_ready.png — Frame 2)
    start_raw = Image.open(src_dir / "orig_ready.png").convert("RGBA")

    # 2. Defensive Guard / Parry
    guard_rgba = remove_chroma_green(Image.open(src_dir / "guard_v2.jpg"))
    guard_raw = extract_components(guard_rgba, expected=1, min_main_area=4000)[0]["image"]

    # 3. Punch Launch/Impact 4-strip: [0]=Coil, [1]=Aim/Windup, [2]=Impact, [3]=Follow-through
    launch_rgba = remove_chroma_green(Image.open(src_dir / "punch_launch_v3.jpg"))
    launch = extract_components(launch_rgba, expected=4, min_main_area=4000)

    # 4. Punch Mid-Drive triptych: [1] = 50% explosive right drive across chest
    drive_rgba = remove_chroma_green(Image.open(src_dir / "punch_drive_v2.jpg"))
    drive_mid = extract_components(drive_rgba, expected=3, min_main_area=4000)[1]["image"]

    # 5. Punch Recovery 4-strip: [1]=Early Retraction, [2]=Late Recovery
    recover_rgba = remove_chroma_green(Image.open(src_dir / "punch_recover_v3.jpg"))
    recover = extract_components(recover_rgba, expected=4, min_main_area=4000)

    # Target heights tuned to match walk_start_00 (243px wide stance) on the
    # 254px upright figureHeight scale so idle <-> walk <-> guard <-> punch
    # transition with zero head-height jump.
    stance_im = place_by_head_anchor(start_raw, 245, palette, x_nudge=0)
    guard_im = place_by_head_anchor(guard_raw, 242, palette, x_nudge=0)

    punch_specs = [
        ("Start Stance",     start_raw,           245,  0),  # 00
        ("Coil / Load",      launch[0]["image"],  244, -1),  # 01
        ("Aim / Windup",     launch[1]["image"],  244,  1),  # 02
        ("Explosive Drive",  drive_mid,           244,  5),  # 03
        ("Full Impact",      launch[2]["image"],  244, 10),  # 04
        ("Follow-Through",   launch[3]["image"],  244, 11),  # 05
        ("Early Retraction", recover[1]["image"], 244,  5),  # 06
        ("Late Recovery",    recover[2]["image"], 245,  1),  # 07
    ]

    punch_imgs: list[Image.Image] = []
    for i, (label, raw_im, th, nudge) in enumerate(punch_specs):
        c = stance_im if i == 0 else place_by_head_anchor(raw_im, th, palette, x_nudge=nudge)
        c.save(HERO_OUT / f"punch_{i:02d}.png")
        punch_imgs.append(c)
        a = np.asarray(c)[:, :, 3] > 128
        ys, xs = np.where(a)
        uniq = len(np.unique(np.asarray(c)[a][:, :3], axis=0))
        print(
            f"  punch_{i:02d} ({label:16s}): fig={xs.max()-xs.min()+1:3d}x{ys.max()-ys.min()+1:3d} "
            f"x=({xs.min():3d}..{xs.max():3d}) y=({ys.min():2d}..{ys.max():3d}) colors={uniq:3d}"
        )

    stance_im.save(HERO_OUT / "stance.png")
    guard_im.save(HERO_OUT / "ready.png")
    # Keep legacy single-pose aliases in sync with the 8-frame punch cycle.
    punch_imgs[2].save(HERO_OUT / "windup.png")
    punch_imgs[4].save(HERO_OUT / "punch.png")

    # Save clean RGBA sheet (row 0: stance + guard + punch 0..2, row 1: punch 3..7)
    sheet_items = [stance_im, guard_im, *punch_imgs]
    cols = 5
    rows = (len(sheet_items) + cols - 1) // cols
    sheet = Image.new("RGBA", (CANVAS_W * cols, CANVAS_H * rows), (0, 0, 0, 0))
    for i, im in enumerate(sheet_items):
        sheet.alpha_composite(im, (CANVAS_W * (i % cols), CANVAS_H * (i // cols)))
    sheet.save(RAW_SHEETS / "combat_sheet.png")
    print(f"Wrote stance, ready (guard), and 8 punch frames ({CANVAS_W}x{CANVAS_H}, figureHeight={COMBAT_FIGURE_HEIGHT}).")

    if qa_dir is not None:
        qa_dir.mkdir(parents=True, exist_ok=True)
        bg = (18, 22, 38, 255)
        labels = ["STANCE (Start)", "GUARD (Ready)", *[f"PUNCH {i:02d} · {s[0]}" for i, s in enumerate(punch_specs)]]
        qa = Image.new("RGBA", (CANVAS_W * cols, (CANVAS_H + 24) * rows), bg)
        d = ImageDraw.Draw(qa)
        for i, (lab, im) in enumerate(zip(labels, sheet_items)):
            r, col = i // cols, i % cols
            rx, ry = col * CANVAS_W, r * (CANVAS_H + 24) + 24
            d.line([(rx + int(HEAD_ANCHOR_X), ry), (rx + int(HEAD_ANCHOR_X), ry + CANVAS_H)], fill=(255, 255, 255, 45))
            d.line([(rx, ry + CANVAS_H - 1), (rx + CANVAS_W, ry + CANVAS_H - 1)], fill=(255, 220, 80, 120))
            d.line([(rx, ry + CANVAS_H - 246), (rx + CANVAS_W, ry + CANVAS_H - 246)], fill=(80, 220, 255, 90))
            qa.alpha_composite(im, (rx, ry))
            d.text((rx + 8, ry - 18), lab, fill=(255, 230, 120, 255))
        qa.save(qa_dir / "qa_combat_sheet.png")

        # Animated GIF of 8-frame punch at 20 fps
        gif_frames = []
        for im in punch_imgs:
            b = Image.new("RGBA", im.size, bg)
            b.alpha_composite(im)
            gif_frames.append(b.convert("P", palette=Image.ADAPTIVE, colors=160))
        gif_frames[0].save(
            qa_dir / "qa_punch_8.gif",
            save_all=True,
            append_images=gif_frames[1:],
            duration=50,
            loop=0,
            disposal=2,
        )
        print(f"Wrote combat QA previews to {qa_dir}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--src-dir", type=Path, default=COMBAT_SRC_DIR)
    parser.add_argument("--qa-dir", type=Path, default=None)
    args = parser.parse_args()
    build_combat(args.src_dir, args.qa_dir)


if __name__ == "__main__":
    main()
