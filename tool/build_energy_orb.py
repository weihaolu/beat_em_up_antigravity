"""Build the ENERGY VOLLEY projectile sprites from the motion-sheet source.

The supplied sheet (``assets/raw/energy_ball/orb_motion_sheet.png``) has three
rows of frames on a black backdrop with thin separator lines:

    row 0: 4 launch / acceleration frames (trail grows as the orb speeds up)
    row 1: 4 impact frames (the orb breaks apart and dissolves)
    row 2: 2 full-speed flight frames (long trail, squashed leading orb)

This script removes the black backdrop and separator lines, anchors every
frame on the orb's centre, pads them onto one shared canvas, and writes crisp
2x nearest-neighbour PNGs used by the game.  Run it after replacing the
source sheet:

    py -3 tool/build_energy_orb.py
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "assets/raw/energy_ball/orb_motion_sheet.png"
OUT_DIR = ROOT / "assets/images/fx"
SHEET_OUT = ROOT / "assets/raw/energy_ball/orb_motion_contact_sheet.png"

# Cell interiors, excluding the 1px separator rows/columns.  The sheet is
# 319x137 px; the columns are 74/81/81/80 px wide and the rows 46/46/43 px.
CELL_X = [(0, 74), (75, 156), (157, 238), (239,319)]
CELL_Y = [(0, 46), (47, 93), (94, 137)]

# One 96x64 logical canvas per frame.  The orb's centre sits at x=64 so the
# trail has room to grow left, and at y=32 so it stays vertically centred.
CANVAS_W, CANVAS_H = 96, 64
CENTER_X, CENTER_Y = 64, 32
SCALE = 2

# The source is a resized sheet with soft gradients.  Snapping every frame to
# one shared 16-colour palette keeps the orb crisp and pixel-art consistent
# with the rest of the game, and avoids palette flicker between frames.
PALETTE_SIZE = 16

# Background pixels are pure black.  Dark blue plasma pixels (0, 50, 169) and
# brighter must stay; this small threshold only removes backdrop/compression
# noise.
ALPHA_THRESHOLD = 14


def load_source() -> np.ndarray:
    rgb = np.array(Image.open(SOURCE).convert("RGB"))
    if rgb.shape[:2] != (137, 319):
        raise SystemExit(
            f"Expected the 319x137 motion sheet, got {rgb.shape[1]}x{rgb.shape[0]}"
        )
    # The grid separators share the orb palette, so erase them by geometry
    # before anchoring frames; they must never leak into a crop.
    rgb[:, [74, 156, 238]] = 0
    rgb[[46, 93], :] = 0
    return rgb


def frame_bounds(cell: np.ndarray) -> tuple[tuple[int, int], tuple[int, int]]:
    """Return (bright core bbox, full sprite bbox) in cell-local pixels."""
    alpha = cell.max(axis=2) > ALPHA_THRESHOLD
    yy, xx = np.where(alpha)
    if len(xx) == 0:
        raise SystemExit("Empty sprite cell in motion sheet")

    # The white-hot leading core anchors launch/flight; it is stable while
    # the blue trail grows left.  If a frame has no near-white pixels (the
    # sparsest dissolve frame) fall back to the full cloud.
    bright = cell.min(axis=2) >= 190
    by, bx = np.where(bright)
    if len(bx) == 0:
        by, bx = yy, xx

    return (
        (int(bx.min()), int(by.min()), int(bx.max()), int(by.max())),
        (int(xx.min()), int(yy.min()), int(xx.max()), int(yy.max())),
    )


def anchor_for(cell: np.ndarray, use_core: bool) -> tuple[float, float]:
    core, full = frame_bounds(cell)
    x0, y0, x1, y1 = core if use_core else full
    return (x0 + x1) / 2.0, (y0 + y1) / 2.0


def extract_frame(rgb: np.ndarray, row: int, col: int, use_core: bool) -> Image.Image:
    x0, x1 = CELL_X[col]
    y0, y1 = CELL_Y[row]
    cell = rgb[y0:y1, x0:x1]
    ax, ay = anchor_for(cell, use_core)
    dx = int(round(CENTER_X - ax))
    dy = int(round(CENTER_Y - ay))

    rgba = np.zeros((CANVAS_H, CANVAS_W, 4), dtype=np.uint8)
    visible = cell.max(axis=2) > ALPHA_THRESHOLD
    for sy in range(cell.shape[0]):
        ty = sy + dy
        if ty < 0 or ty >= CANVAS_H:
            continue
        for sx in range(cell.shape[1]):
            tx = sx + dx
            if tx < 0 or tx >= CANVAS_W or not visible[sy, sx]:
                continue
            rgba[ty, tx, :3] = cell[sy, sx]
            rgba[ty, tx, 3] = 255

    return Image.fromarray(rgba, "RGBA")


def quantize_frames(frames: list[Image.Image]) -> list[Image.Image]:
    """Snap every opaque pixel to one shared palette while keeping the mask."""
    opaque = np.concatenate(
        [
            np.array(frame)[np.array(frame)[:, :, 3] > 0][:, :3]
            for frame in frames
        ],
        axis=0,
    )
    # A one-column image is enough for Pillow's median-cut palette builder.
    palette_image = Image.fromarray(opaque.reshape(-1, 1, 3), "RGB").quantize(
        colors=PALETTE_SIZE, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE
    )

    result = []
    for frame in frames:
        rgba = np.array(frame)
        alpha = rgba[:, :, 3]
        flat = Image.fromarray(rgba[:, :, :3], "RGB").quantize(
            palette=palette_image,
            dither=Image.Dither.NONE,
        ).convert("RGB")
        quantized = np.dstack([np.array(flat), alpha])
        result.append(Image.fromarray(quantized, "RGBA"))
    return result


def upscale(frame: Image.Image) -> Image.Image:
    return frame.resize(
        (CANVAS_W * SCALE, CANVAS_H * SCALE), Image.Resampling.NEAREST
    )


def build_contact_sheet(frames: dict[str, list[Image.Image]]) -> None:
    cell_w, cell_h = CANVAS_W * SCALE, CANVAS_H * SCALE
    pad, label_h = 14, 26
    rows = [
        ("LAUNCH", frames["launch"]),
        ("DISSOLVE ON HIT", frames["hit"]),
        ("FULL-SPEED FLIGHT", frames["fly"]),
    ]
    max_cols = max(len(items) for _, items in rows)
    width = pad + max_cols * (cell_w + pad)
    height = sum(cell_h + label_h + pad for _ in rows) + pad
    sheet = Image.new("RGB", (width, height), (10, 14, 28))
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("consola.ttf", 16)
    except OSError:
        font = ImageFont.load_default()

    y = pad
    for label, items in rows:
        draw.text((pad, y), label, fill=(159, 244, 255), font=font)
        y += label_h
        for i, frame in enumerate(items):
            x = pad + i * (cell_w + pad)
            # Faint checkerboard behind each cell so transparency is visible.
            for cy in range(0, cell_h, 16):
                for cx in range(0, cell_w, 16):
                    shade = (16, 22, 40) if (cx // 16 + cy // 16) % 2 == 0 else (22, 30, 52)
                    draw.rectangle(
                        (x + cx, y + cy, x + cx + 15, y + cy + 15), fill=shade
                    )
            sheet.paste(frame, (x, y), frame)
            draw.rectangle((x, y, x + cell_w - 1, y + cell_h - 1), outline=(48, 67, 106))
        y += cell_h + pad
    sheet.save(SHEET_OUT, optimize=True)


def main() -> None:
    rgb = load_source()
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    specs = {
        "launch": (0, [0, 1, 2, 3], True),
        "hit": (1, [0, 1, 2, 3], False),
        "fly": (2, [0, 1], True),
    }
    frames: dict[str, list[Image.Image]] = {}
    logical: list[Image.Image] = []
    for name, (row, cols, use_core) in specs.items():
        items = []
        for i, col in enumerate(cols):
            frame = extract_frame(rgb, row, col, use_core)
            items.append(frame)
            logical.append(frame)
        frames[name] = items

    quantized = quantize_frames(logical)
    it = iter(quantized)
    encoded: dict[str, list[Image.Image]] = {}
    for name, items in frames.items():
        encoded[name] = []
        for i, _ in enumerate(items):
            frame = upscale(next(it))
            path = OUT_DIR / f"orb_{name}_{i:02d}.png"
            frame.save(path, optimize=True)
            encoded[name].append(frame)
            print(f"wrote {path.relative_to(ROOT)}")

    build_contact_sheet(encoded)
    print(f"wrote {SHEET_OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
