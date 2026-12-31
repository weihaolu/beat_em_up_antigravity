"""Builds ROCK's silky 12-frame JUMP cycle on a uniform torso-centered crisp
125-color pixel-art canvas (matching walk_00..11 and run_00..11).

Combines the 6 original jump keyframes (assets/images/hero/jump_00..05.png,
backed up in assets/raw/hero_anim/jump_sources/orig_jump_00..05.png) with 6
cleaned onion-skin triptych in-betweens:
  00: Standing guard / pre-jump      (key_00)
  01: Early takeoff crouch           (ib 0->1)
  02: Deep takeoff crouch            (key_01)
  03: Explosive launch push-off      (ib 1->2)
  04: Rising leap                    (key_02)
  05: Rising knee tuck               (ib 2->3)
  06: Peak apex air tuck             (key_03)
  07: Apex uncoil                    (ib 3->4)
  08: Descent brace                  (key_04, stray elbow pixel removed)
  09: Touchdown impact absorption    (ib 4->5)
  10: Deep landing crouch            (key_05)
  11: Rising recovery toward guard   (ib 5->0)

Outputs:
  assets/images/hero/jump_00.png .. jump_11.png (260x280, figureHeight=254)
  assets/raw/hero_anim/sheets/jump_12_sheet.png (2x6 clean RGBA sheet)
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
JUMP_SRC_DIR = ROOT / "assets" / "raw" / "hero_anim" / "jump_sources"
HERO_OUT = ROOT / "assets" / "images" / "hero"
RAW_SHEETS = ROOT / "assets" / "raw" / "hero_anim" / "sheets"

CANVAS_W, CANVAS_H = 260, 280
JUMP_FIGURE_HEIGHT = 254.0
ORIG_GUARD_H = 935.0  # original jump_00 standing guard height


def clean_small_blobs(im: Image.Image, max_blob_area: int = 220) -> Image.Image:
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
    q = soften_crown_black_tips(clean_small_blobs(quantize_to_palette(small, palette)))

    a = np.asarray(q)[:, :, 3] > 128
    ys, xs = np.where(a)
    y0, y1 = int(ys.min()), int(ys.max())
    h = y1 - y0 + 1
    # Torso center (20%..65% height) keeps body dead-steady as arms/legs tuck & extend
    tmask = a & (np.arange(q.height)[:, None] >= y0 + int(h * 0.20)) & (
        np.arange(q.height)[:, None] <= y0 + int(h * 0.65)
    )
    tx = float(np.median(np.where(tmask)[1])) if np.any(tmask) else float(np.median(xs))
    dx = int(round(anchor_x - tx))
    dy = y_bottom - (y1 + 1)

    x0, x1 = int(xs.min()), int(xs.max())
    dx = max(-x0, min(CANVAS_W - 1 - x1, dx))
    dy = max(-y0, min(CANVAS_H - 1 - y1, dy))

    c = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
    c.alpha_composite(q, (dx, dy))
    return c


def _middle_of_triptych(path: Path) -> Image.Image:
    rgba = remove_chroma_green(Image.open(path))
    comps = extract_components(rgba, expected=3, min_main_area=4000)
    return comps[1]["image"]


def _erase_stray_forearm_blob(
    im: Image.Image,
    x_cut_by_y: dict[int, int],
    y_top_clear_max_x: tuple[int, int],
    outline_rgb: tuple[int, int, int] = (72, 33, 21),
) -> Image.Image:
    """Surgically removes the stray adjacent-frame glove chunk touching the
    upper-left outer edge of ROCK's raised right forearm on jump_07/jump_08
    and restores a crisp 1px dark outline along the cleaned edge."""
    arr = np.asarray(im.convert("RGBA")).copy()
    y_top_end, x_top_max = y_top_clear_max_x
    arr[: y_top_end + 1, : x_top_max + 1] = 0
    for y, x_cut in x_cut_by_y.items():
        arr[y, : x_cut + 1] = 0
        # Restore a crisp 1px outline if the newly exposed leftmost pixel is bright skin
        nx = x_cut + 1
        if nx < arr.shape[1] and arr[y, nx, 3] > 128:
            r, g, b = int(arr[y, nx, 0]), int(arr[y, nx, 1]), int(arr[y, nx, 2])
            if r > 115 or g > 70:
                arr[y, nx, :3] = outline_rgb
    return Image.fromarray(arr, "RGBA")


def build_jump(src_dir: Path, qa_dir: Path | None) -> None:
    HERO_OUT.mkdir(parents=True, exist_ok=True)
    RAW_SHEETS.mkdir(parents=True, exist_ok=True)

    palette = load_palette(ORIG_WALK_DIR)
    sc = JUMP_FIGURE_HEIGHT / ORIG_GUARD_H

    orig_keys: list[tuple[Image.Image, int]] = []
    for i in range(6):
        im = Image.open(src_dir / f"orig_jump_{i:02d}.png").convert("RGBA")
        th = max(1, round(im.height * sc))
        orig_keys.append((im, th))

    # Extract the 5 airborne/takeoff/touchdown middle in-betweens and scale each
    # smoothly to the midpoint height between its left and right keyframes.
    # For jump_11 (rising recovery from deep landing crouch back into standing
    # guard), reuse the exact scale-matched half-crouch transition pose ib_0_1
    # so landing rebounds cleanly (deep crouch -> half-rise -> standing guard)
    # without any head/body scale pop.
    ib_files = [
        ("ib_0_1.jpg", round((orig_keys[0][1] + orig_keys[1][1]) / 2)),
        ("ib_1_2.jpg", round((orig_keys[1][1] + orig_keys[2][1]) / 2)),
        ("ib_2_3.jpg", round((orig_keys[2][1] + orig_keys[3][1]) / 2)),
        ("ib_3_4.jpg", round((orig_keys[3][1] + orig_keys[4][1]) / 2)),
        ("ib_4_5.jpg", round((orig_keys[4][1] + orig_keys[5][1]) / 2)),
    ]
    ibs = [(_middle_of_triptych(src_dir / fn), th) for fn, th in ib_files]

    ordered = [
        orig_keys[0],  # 00: Guard
        ibs[0],        # 01: Pre-crouch
        orig_keys[1],  # 02: Deep takeoff crouch
        ibs[1],        # 03: Launch push-off
        orig_keys[2],  # 04: Rising leap
        ibs[2],        # 05: Rising tuck
        orig_keys[3],  # 06: Apex tuck
        ibs[3],        # 07: Apex uncoil
        orig_keys[4],  # 08: Descent brace
        ibs[4],        # 09: Touchdown absorb
        orig_keys[5],  # 10: Deep landing crouch
        ibs[0],        # 11: Landing rise toward guard (scale-locked half-crouch)
    ]

    # Note: airborne frames (04..08) float naturally centered; grounded frames
    # (00..03, 09..11) sit firmly on the bottom sole row (y_bottom = CANVAS_H).
    jump_imgs: list[Image.Image] = []
    for i, (im, th) in enumerate(ordered):
        c = place_centered(im, th, palette)
        if i == 7:
            c = _erase_stray_forearm_blob(
                c,
                y_top_clear_max_x=(74, 85),
                x_cut_by_y={
                    75: 84, 76: 84, 77: 83, 78: 82, 79: 81,
                    80: 80, 81: 79, 82: 79, 83: 78, 84: 77, 85: 77,
                },
            )
        elif i == 8:
            c = _erase_stray_forearm_blob(
                c,
                y_top_clear_max_x=(46, 80),
                x_cut_by_y={
                    47: 79, 48: 78, 49: 78, 50: 77, 51: 76,
                    52: 75, 53: 74, 54: 73, 55: 73, 56: 72, 57: 72,
                },
            )
        c.save(HERO_OUT / f"jump_{i:02d}.png")
        jump_imgs.append(c)
        a = np.asarray(c)[:, :, 3] > 128
        ys, xs = np.where(a)
        print(f"  jump_{i:02d}: fig={xs.max()-xs.min()+1:3d}x{ys.max()-ys.min()+1:3d} y=({ys.min():3d}..{ys.max():3d})")

    sheet = Image.new("RGBA", (CANVAS_W * 6, CANVAS_H * 2), (0, 0, 0, 0))
    for i, im in enumerate(jump_imgs):
        sheet.alpha_composite(im, (CANVAS_W * (i % 6), CANVAS_H * (i // 6)))
    sheet.save(RAW_SHEETS / "jump_sheet.png")
    print(f"Wrote 12 jump frames ({CANVAS_W}x{CANVAS_H}, figureHeight={JUMP_FIGURE_HEIGHT}).")

    if qa_dir is not None:
        qa_dir.mkdir(parents=True, exist_ok=True)
        bg = (18, 22, 38, 255)
        qa = Image.new("RGBA", (CANVAS_W * 6, (CANVAS_H + 20) * 2), bg)
        draw = ImageDraw.Draw(qa)
        for i, im in enumerate(jump_imgs):
            r, col = i // 6, i % 6
            rx, ry = col * CANVAS_W, r * (CANVAS_H + 20) + 20
            draw.line([(rx + CANVAS_W // 2, ry), (rx + CANVAS_W // 2, ry + CANVAS_H)], fill=(255, 255, 255, 40))
            draw.line([(rx, ry + CANVAS_H - 1), (rx + CANVAS_W, ry + CANVAS_H - 1)], fill=(255, 220, 80, 110))
            qa.alpha_composite(im, (rx, ry))
            draw.text((rx + 8, ry - 16), f"JUMP {i:02d}", fill=(255, 230, 120, 255))
        qa.save(qa_dir / "qa_jump_12_sheet.png")

        # Animated GIF of active jump sequence (01..11) at 14 fps
        gif_frames = []
        for im in jump_imgs[1:]:
            b = Image.new("RGBA", im.size, bg)
            b.alpha_composite(im)
            gif_frames.append(b.convert("P", palette=Image.ADAPTIVE, colors=160))
        gif_frames[0].save(
            qa_dir / "qa_jump_12.gif",
            save_all=True,
            append_images=gif_frames[1:],
            duration=70,
            loop=0,
            disposal=2,
        )
        print(f"Wrote 12-frame jump QA previews to {qa_dir}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--src-dir", type=Path, default=JUMP_SRC_DIR)
    parser.add_argument("--qa-dir", type=Path, default=None)
    args = parser.parse_args()
    build_jump(args.src_dir, args.qa_dir)


if __name__ == "__main__":
    main()
