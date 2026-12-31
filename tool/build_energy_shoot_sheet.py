"""Builds ROCK's alternating-arm ENERGY VOLLEY animation from the
supplied 12-frame sprite sheet (assets/raw/hero_shoot_alt/sheet.webp).

The sheet is two rows of six frames.  Both rows draw the shot toward the
viewer's right, so they become two different firing-arm cycles:
  top row    = idle (frame 0) + right windup/charge/blast/recoil/recover
  bottom row = idle (frame 6) + right windup/charge/blast/recoil/recover

Every orb travels in the direction ROCK is facing while the two rows alternate
the firing arm.  Mirrored copies of all action cycles provide the facing-left
version:
  facing right: idle, top R, bottom R, top R, bottom R
  facing left : idle, top L, bottom L, top L, bottom L

The game's click-driven chain uses only shooting-arm poses, so each row's
5-frame cycle is charge, charge hold, blast, recoil, recoil hold.  The top row
has its own recoil frame; the bottom row's last two frames are neutral return
poses, so its raised-palm frame is used as the recoil after the bottom blast.
The sheet's idle and both-elbows-back windup are never part of the firing
cycles: repeated clicks flow straight from one arm into the other, and ROCK
returns to idle only after the clicks stop and the hold expires.  The sequence
sheet and GIF below preview four arm cycles (top, bottom, top, bottom) with no
idle or neutral frame between them.

Every frame is scaled uniformly to the 243px hero figure height and planted
on a 360x260 hero canvas by the centre of its feet, so ROCK stays on the same
ground point through both lunges.

Run:  py -3 tool/build_energy_shoot_sheet.py
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "assets" / "raw" / "hero_shoot_alt"
FRAMES = RAW / "frames"
HERO = ROOT / "assets" / "images" / "hero"
SHEET = RAW / "sheet.webp"

FRAMES.mkdir(parents=True, exist_ok=True)
HERO.mkdir(parents=True, exist_ok=True)

SCALE = 243.0 / 720.0  # target hero figure height / top-left idle height (720px)
CANVAS_W, CANVAS_H = 360, 260
ANCHOR_X = 180  # feet centre on the runtime canvas
ROW_RANGES = [("right", 0, 760), ("left", 780, 1512)]
BACKDROP = (18, 22, 38, 255)


def _extract_raw_frames() -> dict[int, float]:
    """Splits the sheet by connected components and returns foot offsets.

    Detached spark clusters are given to the nearest frame body (distance
    transform), so every plasma star and every stray spark stays with the
    pose that produced it.  Frames are saved at source resolution as
    frames/raw_00.png .. raw_11.png; the value is the feet centre measured
    from the left edge of each cropped frame, in source pixels.
    """
    src = Image.open(SHEET).convert("RGBA")
    arr = np.asarray(src)
    alpha = arr[:, :, 3]
    foot_rel: dict[int, float] = {}

    for order_base, (row_name, y0, y1) in zip((0, 6), ROW_RANGES):
        sub = alpha[y0:y1]
        labels, _ = ndimage.label(sub > 0, structure=np.ones((3, 3), dtype=int))
        objects = ndimage.find_objects(labels)
        comps = []
        for i, sl in enumerate(objects):
            if sl is None:
                continue
            area = int((labels[sl] == (i + 1)).sum())
            if area < 30:
                continue
            comps.append(
                {
                    "label": i + 1,
                    "area": area,
                    "x0": sl[1].start,
                    "x1": sl[1].stop,
                    "y0": sl[0].start + y0,
                    "y1": sl[0].stop + y0,
                    "sy0": sl[0].start,
                    "sy1": sl[0].stop,
                }
            )
        mains = sorted((c for c in comps if c["area"] >= 10000), key=lambda c: c["x0"])
        assert len(mains) == 6, f"{row_name}: expected 6 main frames, found {len(mains)}"
        owners = {m["label"]: idx for idx, m in enumerate(mains)}

        # Put each detached spark cluster with the closest frame body.
        distances = [
            ndimage.distance_transform_edt(~(labels == m["label"])) for m in mains
        ]
        for small in comps:
            if small["area"] >= 10000 or small["area"] < 30 or small["x0"] <= 4:
                continue
            sl = (slice(small["sy0"], small["sy1"]), slice(small["x0"], small["x1"]))
            comp_mask = labels[sl] == small["label"]
            owners[small["label"]] = min(
                range(6), key=lambda k: float(distances[k][sl][comp_mask].min())
            )

        for idx, main in enumerate(mains):
            keep = np.zeros_like(labels, dtype=bool)
            for label, owner in owners.items():
                if owner == idx:
                    keep |= labels == label
            ys, xs = np.where(keep)
            bx0, bx1, by0, by1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
            crop = arr[y0 + by0 : y0 + by1, bx0:bx1].copy()
            crop[~keep[by0:by1, bx0:bx1]] = 0
            order = order_base + idx
            Image.fromarray(crop, "RGBA").save(FRAMES / f"raw_{order:02d}.png")

            # Foot centre: centre of the X extent in the lowest 19 rows.
            body_keep = keep & (labels == main["label"])
            bys, bxs = np.where(body_keep)
            low = bys >= bys.max() - 18
            foot_rel[order] = (float(bxs[low].min()) + float(bxs[low].max())) / 2.0 - float(bx0)
            print(
                f"{order:02d} {row_name}[{idx}] "
                f"bbox=({int(bx0)},{int(y0 + by0)},{int(bx1)},{int(y0 + by1)}) "
                f"foot_rel={foot_rel[order]:.1f}"
            )
    return foot_rel


def _scale_premultiplied(img: Image.Image, width: int, height: int) -> Image.Image:
    """LANCZOS resize with premultiplied alpha (no dark edge fringes)."""
    arr = np.asarray(img.convert("RGBA")).astype(np.float32)
    alpha = arr[:, :, 3]
    premul = np.clip(arr[:, :, :3] * (alpha[:, :, None] / 255.0), 0, 255).astype(np.uint8)
    premul_resized = np.asarray(
        Image.fromarray(premul, "RGB").resize((width, height), Image.LANCZOS)
    ).astype(np.float32)
    alpha_resized = np.asarray(
        Image.fromarray(alpha.astype(np.uint8), "L").resize((width, height), Image.LANCZOS)
    ).astype(np.float32)
    rgb = np.zeros_like(premul_resized)
    nz = alpha_resized > 0.5
    rgb[nz] = np.clip(premul_resized[nz] * 255.0 / alpha_resized[nz, None], 0, 255)
    out = np.zeros((height, width, 4), dtype=np.uint8)
    out[:, :, :3] = rgb.astype(np.uint8)
    out[:, :, 3] = np.clip(alpha_resized, 0, 255).astype(np.uint8)
    out[out[:, :, 3] < 6] = 0
    return Image.fromarray(out, "RGBA")


def _build_runtime_frames(foot_rel: dict[int, float]) -> dict[str, Image.Image]:
    placed: dict[tuple[int, bool], Image.Image] = {}

    def place(raw_index: int, mirror: bool = False) -> Image.Image:
        key = (raw_index, mirror)
        if key in placed:
            return placed[key]
        raw = Image.open(FRAMES / f"raw_{raw_index:02d}.png").convert("RGBA")
        width = max(1, round(raw.width * SCALE))
        height = max(1, round(raw.height * SCALE))
        image = _scale_premultiplied(raw, width, height)
        if mirror:
            image = image.transpose(Image.FLIP_LEFT_RIGHT)
            x = round(ANCHOR_X - (image.width - foot_rel[raw_index] * SCALE))
        else:
            x = round(ANCHOR_X - foot_rel[raw_index] * SCALE)
        canvas = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
        y = CANVAS_H - image.height
        assert 0 <= x and x + image.width <= CANVAS_W and 0 <= y, (
            f"raw_{raw_index} mirror={mirror} overflows canvas: x={x} y={y} w={image.width}"
        )
        canvas.alpha_composite(image, (x, y))
        placed[key] = canvas
        return canvas

    out: dict[str, Image.Image] = {}
    out["shoot_alt_idle"] = place(0)
    out["shoot_alt_bottom_idle"] = place(6)
    for n in range(5):
        out[f"shoot_alt_top_r_{n}"] = place(1 + n)
        out[f"shoot_alt_top_l_{n}"] = place(1 + n, mirror=True)
        out[f"shoot_alt_bottom_r_{n}"] = place(7 + n)
        out[f"shoot_alt_bottom_l_{n}"] = place(7 + n, mirror=True)
    for name, image in out.items():
        image.save(HERO / f"{name}.png")
    return out


def _save_sheets(frames: dict[str, Image.Image]) -> None:
    def grid(images: list[Image.Image], columns: int, name: str) -> Image.Image:
        rows = (len(images) + columns - 1) // columns
        sheet = Image.new("RGBA", (CANVAS_W * columns, CANVAS_H * rows), BACKDROP)
        for i, image in enumerate(images):
            sheet.alpha_composite(
                image, (CANVAS_W * (i % columns), CANVAS_H * (i // columns))
            )
        sheet.save(RAW / name)
        return sheet

    extracted = [frames["shoot_alt_idle"]]
    extracted += [frames[f"shoot_alt_top_r_{n}"] for n in range(5)]
    extracted += [frames["shoot_alt_bottom_idle"]]
    extracted += [frames[f"shoot_alt_bottom_r_{n}"] for n in range(5)]
    grid(extracted, 6, "extracted_12_sheet.png")

    top_r = [frames[f"shoot_alt_top_r_{n}"] for n in range(5)]
    top_l = [frames[f"shoot_alt_top_l_{n}"] for n in range(5)]
    bottom_r = [frames[f"shoot_alt_bottom_r_{n}"] for n in range(5)]
    bottom_l = [frames[f"shoot_alt_bottom_l_{n}"] for n in range(5)]
    # Runtime firing cycles: charge, charge hold, blast, recoil, recoil hold.
    # The top row uses its own recoil pose (raw 4). The bottom row's raw 10/11
    # are neutral return frames, so raw 7 (raised palm) is the recoil hold
    # after raw 9's blast. No idle or neutral frame is included.
    def top_cycle(images: list[Image.Image]) -> list[Image.Image]:
        return [images[1], images[1], images[2], images[3], images[3]]

    def bottom_cycle(images: list[Image.Image]) -> list[Image.Image]:
        return [images[1], images[1], images[2], images[0], images[0]]

    sequence = [
        *top_cycle(top_r),
        *bottom_cycle(bottom_r),
        *top_cycle(top_r),
        *bottom_cycle(bottom_r),
    ]
    grid(sequence, 5, "sequence_sheet.png")

    # 12.5 fps preview of four alternating arm cycles (matches in-game pacing).
    gif_frames = []
    for image in sequence:
        bg = Image.new("RGBA", (CANVAS_W, CANVAS_H), BACKDROP)
        bg.alpha_composite(image)
        gif_frames.append(bg.convert("P", palette=Image.ADAPTIVE, colors=128))
    gif_frames[0].save(
        RAW / "sequence_preview.gif",
        save_all=True,
        append_images=gif_frames[1:],
        duration=80,
        loop=0,
        disposal=2,
    )


def main() -> None:
    foot_rel = _extract_raw_frames()
    frames = _build_runtime_frames(foot_rel)
    _save_sheets(frames)
    print(
        f"Wrote {len(frames)} runtime frames, sheets and a 20-frame 12.5 fps GIF preview."
    )


if __name__ == "__main__":
    main()
