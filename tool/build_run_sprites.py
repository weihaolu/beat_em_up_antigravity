"""Builds ROCK's character-consistent 12-frame RUN cycle matching the exact tall,
lean proportions, pixel density, and 125-color palette of the original walking
animation (`walk_00..11.png`) and `stance.png`.

Outputs:
  assets/images/hero/run_00.png .. run_11.png   (12-frame 300x260 crisp pixel art)
  assets/raw/hero_anim/sheets/run_sheet.png     (2x6 clean RGBA sheet)
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from build_hero_sprites import extract_components, remove_chroma_green
from build_walk_sprites import load_palette, quantize_to_palette, soften_crown_black_tips

ROOT = Path(__file__).resolve().parent.parent
ORIG_WALK_DIR = ROOT / "assets" / "raw" / "hero_anim" / "walk_orig"
RUN_SRC_DIR = ROOT / "assets" / "raw" / "hero_anim" / "run_sources"
HERO_OUT = ROOT / "assets" / "images" / "hero"
RAW_SHEETS = ROOT / "assets" / "raw" / "hero_anim" / "sheets"

CANVAS_W, CANVAS_H = 300, 260
RUN_FIGURE_HEIGHT = 254.0
HEAD_ANCHOR_X = 166.0


def build_frame(
    crop_rgba: Image.Image,
    target_h: int,
    palette: np.ndarray,
    *,
    y_lift: int = 0,
) -> Image.Image:
    """Downscales a high-res chroma-keyed sprint pose to the exact native walk
    pixel grid, snaps to the 125-color original hero palette, cleans crown tips,
    and locks head X cleanly to HEAD_ANCHOR_X.
    """
    target_w = max(1, round(crop_rgba.width * target_h / crop_rgba.height))
    small = crop_rgba.resize((target_w, target_h), Image.BOX)
    quantized = quantize_to_palette(small, palette)
    cleaned = soften_crown_black_tips(quantized)

    arr = np.asarray(cleaned)
    a = arr[:, :, 3] > 128
    ys, xs = np.where(a)
    y0, y1 = int(ys.min()), int(ys.max())
    h = y1 - y0 + 1

    hmask = a & (np.arange(cleaned.height)[:, None] <= y0 + int(h * 0.18))
    hx = float(np.median(np.where(hmask)[1]))

    dx = int(round(HEAD_ANCHOR_X - hx))
    dy = CANVAS_H - (y1 + 1) - y_lift

    x0, x1 = int(xs.min()), int(xs.max())
    dx = max(-x0, min(CANVAS_W - 1 - x1, dx))
    dy = max(-y0, min(CANVAS_H - 1 - y1, dy))

    canvas = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
    canvas.alpha_composite(cleaned, (dx, dy))
    return canvas


def _single(path: Path) -> Image.Image:
    return extract_components(remove_chroma_green(Image.open(path)), expected=1)[0]["image"]


def _middle_of_triptych(path: Path) -> Image.Image:
    return extract_components(remove_chroma_green(Image.open(path)), expected=3)[1]["image"]


def build_run(src_dir: Path, qa_dir: Path | None) -> None:
    HERO_OUT.mkdir(parents=True, exist_ok=True)
    RAW_SHEETS.mkdir(parents=True, exist_ok=True)

    palette = load_palette(ORIG_WALK_DIR)

    step1 = extract_components(
        remove_chroma_green(Image.open(src_dir / "run_step1_v3.jpg")), expected=3
    )
    step2 = extract_components(
        remove_chroma_green(Image.open(src_dir / "run_step2_v3.jpg")), expected=3
    )
    half2_keys = extract_components(
        remove_chroma_green(Image.open(src_dir / "run_half2_keys_bp_v1.jpg")), expected=4
    )

    ib_0_1 = _single(src_dir / "run_ib_0_1.jpg")
    f04_drive_a = _middle_of_triptych(src_dir / "run_f04_drive_a_triptych_v1.jpg")
    f05_push_a = half2_keys[1]["image"]
    f06_flight_b = _middle_of_triptych(src_dir / "run_f06_flight_b_triptych_v1.jpg")
    f07_wide_b = half2_keys[2]["image"]
    f08_land_b = _middle_of_triptych(src_dir / "run_f08_landing_b_triptych_v1.jpg")
    f10_drive_b = _middle_of_triptych(src_dir / "run_f10_drive_b_triptych_v1.jpg")
    ib_5_0 = _middle_of_triptych(src_dir / "run_ib_5_0_trip.jpg")

    # Smooth 12-frame symmetric sprint cycle (6 frames Step 1 + 6 frames Step 2):
    #   Anatomically locked head/torso scale across all 12 frames + smooth
    #   double-bounce vertical arc & ground contact:
    #     Step 1 (Left arm fwd):  y0 = 17 -> 19 -> 21 -> 20 -> 18 -> 18
    #     Step 2 (Right arm fwd): y0 = 18 -> 22 -> 21 -> 20 -> 18 -> 16
    specs = [
        (step1[0]["image"], 236, 7),  # 00: Wide Stride A (Left arm fwd, scaled to match cycle)
        (ib_0_1,            240, 1),  # 01: Landing A
        (step1[1]["image"], 239, 0),  # 02: Passing A
        (f04_drive_a,       238, 2),  # 03: Drive Start A (Right arm starting forward swing)
        (f05_push_a,        239, 3),  # 04: Push-off A (Right arm mid-chest fwd, Left arm back)
        (f06_flight_b,      236, 6),  # 05: Flight Opening B (Right arm rising to upper-chest)
        (f07_wide_b,        235, 7),  # 06: Wide Stride B (Right arm peak high, Left arm peak back)
        (f08_land_b,        235, 3),  # 07: Landing B (Right arm dropping down to belly, Left arm retracting)
        (step2[1]["image"], 239, 0),  # 08: Passing B
        (f10_drive_b,       239, 1),  # 09: Drive Start B (Right arm swinging back, Left arm rising)
        (step1[2]["image"], 240, 2),  # 10: Push-off B (Left arm fwd)
        (ib_5_0,            240, 4),  # 11: Flight Opening A (Left arm fwd)
    ]

    run_imgs: list[Image.Image] = []
    for i, (crop, th, lift) in enumerate(specs):
        c = build_frame(crop, th, palette, y_lift=lift)
        c.save(HERO_OUT / f"run_{i:02d}.png")
        run_imgs.append(c)

        arr = np.asarray(c)
        a = arr[:, :, 3] > 128
        ys, xs = np.where(a)
        h = ys.max() - ys.min() + 1
        hx = float(np.median(np.where(a & (np.arange(CANVAS_H)[:, None] <= ys.min() + int(h * 0.18)))[1]))
        print(f"  run_{i:02d}: w={xs.max()-xs.min()+1:3d} h={h:3d} y=({ys.min():2d}..{ys.max():3d}) head_x={hx:5.1f}")

    sheet = Image.new("RGBA", (CANVAS_W * 6, CANVAS_H * 2), (0, 0, 0, 0))
    for i, im in enumerate(run_imgs):
        sheet.alpha_composite(im, (CANVAS_W * (i % 6), CANVAS_H * (i // 6)))
    sheet.save(RAW_SHEETS / "run_sheet.png")
    print(f"Wrote 12 character-consistent run frames ({CANVAS_W}x{CANVAS_H}, figureHeight={RUN_FIGURE_HEIGHT}).")

    if qa_dir is not None:
        qa_dir.mkdir(parents=True, exist_ok=True)
        bg = (18, 22, 38, 255)
        strip = Image.new("RGBA", (CANVAS_W * 6, (CANVAS_H + 20) * 2), bg)
        sd = ImageDraw.Draw(strip)
        for i, im in enumerate(run_imgs):
            r, col = i // 6, i % 6
            rx, ry = col * CANVAS_W, r * (CANVAS_H + 20) + 20
            sd.line([(rx + int(HEAD_ANCHOR_X), ry), (rx + int(HEAD_ANCHOR_X), ry + CANVAS_H)], fill=(255, 255, 255, 40))
            sd.line([(rx, ry + 14), (rx + CANVAS_W, ry + 14)], fill=(80, 230, 255, 90))
            strip.alpha_composite(im, (rx, ry))
            sd.text((rx + 8, ry - 16), f"RUN {i:02d}", fill=(255, 230, 120, 255))
        strip.save(qa_dir / "qa_run_12_sheet.png")

        gif_frames = []
        for im in run_imgs:
            b = Image.new("RGBA", im.size, bg)
            b.alpha_composite(im)
            gif_frames.append(b.convert("P", palette=Image.ADAPTIVE, colors=160))
        gif_frames[0].save(
            qa_dir / "qa_run_12.gif",
            save_all=True,
            append_images=gif_frames[1:],
            duration=44,
            loop=0,
            disposal=2,
        )
        print(f"Wrote 12-frame run QA previews to {qa_dir}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--src-dir", type=Path, default=RUN_SRC_DIR)
    parser.add_argument("--qa-dir", type=Path, default=None)
    args = parser.parse_args()
    build_run(args.src_dir, args.qa_dir)


if __name__ == "__main__":
    main()
