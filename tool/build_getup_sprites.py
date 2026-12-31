"""Builds ROCK's GET-UP sprites on a uniform centered crisp 125-color
pixel-art canvas (300x280, figureHeight=254, matching walk/run/jump/fall).

Reads original keyframes from assets/raw/hero_anim/getup_sources/orig_getup_00..05.png.
When all 6 onion-skin triptych in-betweens (ib_0_1.jpg .. ib_4_5.jpg, ib_5_s.jpg)
are present in getup_sources, builds the full 12-frame sequence; otherwise builds
the crisp 6-frame normalized keyframe set.
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

from build_hero_sprites import extract_components, remove_chroma_green
from build_walk_sprites import load_palette, quantize_to_palette, soften_crown_black_tips

ROOT = Path(__file__).resolve().parent.parent
ORIG_WALK_DIR = ROOT / "assets" / "raw" / "hero_anim" / "walk_orig"
GETUP_SRC_DIR = ROOT / "assets" / "raw" / "hero_anim" / "getup_sources"
HERO_OUT = ROOT / "assets" / "images" / "hero"
RAW_SHEETS = ROOT / "assets" / "raw" / "hero_anim" / "sheets"

CANVAS_W, CANVAS_H = 300, 280
GETUP_FIGURE_HEIGHT = 254.0
ORIG_UPRIGHT_H = 662.0  # original getup_05 standing height


def clean_small_blobs(im: Image.Image, max_blob_area: int = 180) -> Image.Image:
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


def place_centered(
    im: Image.Image,
    target_h: int,
    palette: np.ndarray,
    *,
    anchor_x: float = CANVAS_W / 2.0,
    y_bottom: int = CANVAS_H,
) -> Image.Image:
    tw = max(1, round(im.width * target_h / im.height))
    small = im.resize((tw, target_h), Image.BOX)
    q = clean_small_blobs(quantize_to_palette(small, palette))
    if target_h >= 210:
        q = soften_crown_black_tips(q)

    a = np.asarray(q)[:, :, 3] > 128
    ys, xs = np.where(a)
    y0, y1 = int(ys.min()), int(ys.max())
    x0, x1 = int(xs.min()), int(xs.max())
    cx = float(np.median(xs))
    dx = int(round(anchor_x - cx))
    dy = y_bottom - (y1 + 1)

    dx = max(-x0, min(CANVAS_W - 1 - x1, dx))
    dy = max(-y0, min(CANVAS_H - 1 - y1, dy))

    c = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
    c.alpha_composite(q, (dx, dy))
    return c


def _middle_of_triptych(path: Path) -> Image.Image:
    rgba = remove_chroma_green(Image.open(path))
    comps = extract_components(rgba, expected=3, min_main_area=3000)
    return comps[1]["image"]


def build_getup(src_dir: Path, qa_dir: Path | None) -> None:
    HERO_OUT.mkdir(parents=True, exist_ok=True)
    RAW_SHEETS.mkdir(parents=True, exist_ok=True)

    palette = load_palette(ORIG_WALK_DIR)
    sc = GETUP_FIGURE_HEIGHT / ORIG_UPRIGHT_H

    orig_keys: list[tuple[Image.Image, int]] = []
    for i in range(6):
        im = Image.open(src_dir / f"orig_getup_{i:02d}.png").convert("RGBA")
        th = max(1, round(im.height * sc))
        orig_keys.append((im, th))

    ib_names = ["ib_0_1.jpg", "ib_1_2.jpg", "ib_2_3.jpg", "ib_3_4.jpg", "ib_4_5.jpg", "ib_5_s.jpg"]
    has_all_ibs = all((src_dir / name).exists() for name in ib_names)

    if has_all_ibs:
        ib_heights = [
            round((orig_keys[0][1] + orig_keys[1][1]) / 2),
            round((orig_keys[1][1] + orig_keys[2][1]) / 2),
            round((orig_keys[2][1] + orig_keys[3][1]) / 2),
            round((orig_keys[3][1] + orig_keys[4][1]) / 2),
            round((orig_keys[4][1] + orig_keys[5][1]) / 2),
            round((orig_keys[5][1] + GETUP_FIGURE_HEIGHT) / 2),
        ]
        ibs = [(_middle_of_triptych(src_dir / fn), th) for fn, th in zip(ib_names, ib_heights)]
        ordered = [
            orig_keys[0], ibs[0],
            orig_keys[1], ibs[1],
            orig_keys[2], ibs[2],
            orig_keys[3], ibs[3],
            orig_keys[4], ibs[4],
            orig_keys[5], ibs[5],
        ]
    else:
        ordered = orig_keys

    imgs: list[Image.Image] = []
    for i, (im, th) in enumerate(ordered):
        c = place_centered(im, th, palette)
        c.save(HERO_OUT / f"getup_{i:02d}.png")
        imgs.append(c)
        a = np.asarray(c)[:, :, 3] > 128
        ys, xs = np.where(a)
        print(f"  getup_{i:02d}: fig={xs.max()-xs.min()+1:3d}x{ys.max()-ys.min()+1:3d} y=({ys.min():3d}..{ys.max():3d})")

    cols = 6
    rows = (len(imgs) + cols - 1) // cols
    sheet = Image.new("RGBA", (CANVAS_W * cols, CANVAS_H * rows), (0, 0, 0, 0))
    for i, im in enumerate(imgs):
        sheet.alpha_composite(im, (CANVAS_W * (i % cols), CANVAS_H * (i // cols)))
    sheet.save(RAW_SHEETS / "getup_sheet.png")
    print(f"Wrote {len(imgs)} getup frames ({CANVAS_W}x{CANVAS_H}, figureHeight={GETUP_FIGURE_HEIGHT}).")

    if qa_dir is not None:
        qa_dir.mkdir(parents=True, exist_ok=True)
        bg = (18, 22, 38, 255)
        qa = Image.new("RGBA", (CANVAS_W * cols, (CANVAS_H + 20) * rows), bg)
        draw = ImageDraw.Draw(qa)
        for i, im in enumerate(imgs):
            r, col = i // cols, i % cols
            rx, ry = col * CANVAS_W, r * (CANVAS_H + 20) + 20
            draw.line([(rx + CANVAS_W // 2, ry), (rx + CANVAS_W // 2, ry + CANVAS_H)], fill=(255, 255, 255, 40))
            draw.line([(rx, ry + CANVAS_H - 1), (rx + CANVAS_W, ry + CANVAS_H - 1)], fill=(255, 220, 80, 110))
            qa.alpha_composite(im, (rx, ry))
            draw.text((rx + 8, ry - 16), f"GETUP {i:02d}", fill=(255, 230, 120, 255))
        qa.save(qa_dir / f"qa_getup_{len(imgs)}_sheet.png")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--src-dir", type=Path, default=GETUP_SRC_DIR)
    parser.add_argument("--qa-dir", type=Path, default=None)
    args = parser.parse_args()
    build_getup(args.src_dir, args.qa_dir)


if __name__ == "__main__":
    main()
