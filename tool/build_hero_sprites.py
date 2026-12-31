"""Builds ROCK's alternating-arm ENERGY SHOOT sprites from the clean
chroma-keyed source sheets.
(Walk sprites are built via tool/build_walk_sprites.py and run sprites via
tool/build_run_sprites.py.)

Outputs:
  assets/raw/hero_anim/sheets/energy_shoot_sheet.png  (2x5 clean RGBA sheet)

  assets/images/hero/shoot_l_00.png .. shoot_l_04.png (5-frame left-arm shot)
  assets/images/hero/shoot_r_00.png .. shoot_r_04.png (5-frame right-arm shot)

Also writes visual QA contact sheets and animated GIFs when --qa-dir is given.
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
HERO_OUT = ROOT / "assets" / "images" / "hero"
RAW_SHEETS = ROOT / "assets" / "raw" / "hero_anim" / "sheets"
RAW_SOURCES = ROOT / "assets" / "raw" / "hero_anim" / "sources"


def remove_chroma_green(img: Image.Image) -> np.ndarray:
    """Removes solid #00FF00 chroma-key green with zero green halo while
    preserving white highlights, dark outlines, yellow hair, and cyan plasma.
    """
    rgb = np.asarray(img.convert("RGB"), dtype=np.float32)
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    max_rb = np.maximum(r, b)
    g_excess = g - max_rb

    # Definite background green (exterior + enclosed gaps between legs/arms).
    bg_seed = (g > 125.0) & (g_excess > 38.0)

    # Remove tiny isolated specks in background mask? No — keep all green gaps
    # (even small triangles between arm & torso).
    fg_mask = ~bg_seed

    # Boundary band (2px around background) where JPEG anti-aliasing blends
    # green into dark outlines, hair tips, or cyan plasma edges.
    dilated_bg = ndimage.binary_dilation(bg_seed, iterations=2)
    edge_band = fg_mask & dilated_bg

    alpha = np.where(fg_mask, 255.0, 0.0)
    out_r = r.copy()
    out_g = g.copy()
    out_b = b.copy()

    # On boundary pixels with green spill, compute clean alpha and despill G.
    spill = edge_band & (g_excess > 10.0)
    if np.any(spill):
        # Estimate opacity from green dominance. For bright hair/cyan pixels,
        # keep solid alpha so bright tips are never eaten.
        a_from_green = np.clip(1.0 - g_excess / 235.0, 0.0, 1.0)
        # Bright foreground signal (yellow hair or cyan plasma)
        bright_fg = np.clip((max_rb - 45.0) / 140.0, 0.0, 1.0)
        a_est = np.maximum(a_from_green, bright_fg * 0.95)
        # Crisp arcade cutoff: drop faint green-only JPEG halo pixels.
        a_est = np.where(a_est < 0.35, 0.0, a_est)
        # Snap strong edges to solid opaque for crisp pixel-art outlines.
        a_est = np.where(a_est > 0.78, 1.0, a_est)

        alpha = np.where(spill, a_est * 255.0, alpha)

        # Despill: clamp G down to max(R, B) (or slightly below for warm tones)
        # so zero greenish fringe survives on outlines or cyan flares.
        despilled_g = np.minimum(out_g, max_rb)
        out_g = np.where(spill, despilled_g, out_g)

    # Global green-despill pass: ROCK and his cyan plasma have zero pure-green
    # pixels, so clamping any remaining green excess removes 100% of JPEG
    # chroma fringe without altering skin, hair, navy, white, or cyan hues.
    any_spill = fg_mask & (g_excess > 10.0)
    if np.any(any_spill):
        out_g = np.where(any_spill, np.minimum(out_g, max_rb), out_g)

    # Clear RGB where fully transparent.
    dead = alpha < 8.0
    out = np.zeros((rgb.shape[0], rgb.shape[1], 4), dtype=np.uint8)
    out[:, :, 0] = np.where(dead, 0, np.clip(out_r, 0, 255)).astype(np.uint8)
    out[:, :, 1] = np.where(dead, 0, np.clip(out_g, 0, 255)).astype(np.uint8)
    out[:, :, 2] = np.where(dead, 0, np.clip(out_b, 0, 255)).astype(np.uint8)
    out[:, :, 3] = np.where(dead, 0, np.clip(alpha, 0, 255)).astype(np.uint8)
    return out


def extract_components(
    rgba: np.ndarray,
    expected: int,
    *,
    min_main_area: int = 8000,
    keep_sparks: bool = False,
    row_band: int = 250,
) -> list[dict]:
    """Splits an RGBA sprite sheet into sorted frame crops with metadata."""
    alpha = rgba[:, :, 3]
    labels, _ = ndimage.label(alpha > 0, structure=np.ones((3, 3), dtype=int))
    objects = ndimage.find_objects(labels)

    comps = []
    for idx, sl in enumerate(objects):
        if sl is None:
            continue
        area = int((labels[sl] == (idx + 1)).sum())
        if area < 4:
            continue
        comps.append(
            {
                "label": idx + 1,
                "area": area,
                "y0": sl[0].start,
                "y1": sl[0].stop,
                "x0": sl[1].start,
                "x1": sl[1].stop,
            }
        )

    mains = [c for c in comps if c["area"] >= min_main_area]
    mains.sort(key=lambda c: (c["y0"] // row_band, c["x0"]))
    assert len(mains) == expected, f"Expected {expected} main figures, found {len(mains)}"

    owners = {m["label"]: i for i, m in enumerate(mains)}
    if keep_sparks:
        distances = [
            ndimage.distance_transform_edt(~(labels == m["label"])) for m in mains
        ]
        for small in comps:
            if small["area"] >= min_main_area:
                continue
            sl = (slice(small["y0"], small["y1"]), slice(small["x0"], small["x1"]))
            mask = labels[sl] == small["label"]
            if small["area"] < 14:
                # Keep tiny detached dots only if they are genuine cyan sparks.
                patch = rgba[sl][mask]
                is_cyan = (
                    (patch[:, 2].astype(int) > 130)
                    & (patch[:, 2].astype(int) - patch[:, 0].astype(int) > 20)
                ).any()
                if not is_cyan:
                    continue
            best_k = min(
                range(len(mains)),
                key=lambda k: float(distances[k][sl][mask].min()),
            )
            best_dist = float(distances[best_k][sl][mask].min())
            if best_dist <= 95.0:
                owners[small["label"]] = best_k

    frames = []
    for i, main in enumerate(mains):
        keep = np.zeros_like(labels, dtype=bool)
        for lab, owner in owners.items():
            if owner == i:
                keep |= labels == lab
        ys, xs = np.where(keep)
        x0, x1 = int(xs.min()), int(xs.max()) + 1
        y0, y1 = int(ys.min()), int(ys.max()) + 1
        crop = rgba[y0:y1, x0:x1].copy()
        crop[~keep[y0:y1, x0:x1]] = 0

        # Body-only mask (excluding detached energy sparks) for accurate anchors.
        body = keep[y0:y1, x0:x1] & (labels[y0:y1, x0:x1] == main["label"])
        bys, bxs = np.where(body)
        by0, by1 = int(bys.min()), int(bys.max()) + 1
        bh = by1 - by0

        # Foot center (lowest 18px of body)
        low = bys >= (by1 - 18)
        foot_cx = (float(bxs[low].min()) + float(bxs[low].max())) / 2.0

        # Pelvis center (40%..60% of body height, unaffected by swinging arms)
        mid = (bys >= by0 + int(bh * 0.40)) & (bys <= by0 + int(bh * 0.60))
        torso_cx = float(np.median(bxs[mid])) if np.any(mid) else foot_cx

        # Head top/center (top 18% of body)
        head = bys <= by0 + int(bh * 0.18)
        head_cx = float(np.median(bxs[head])) if np.any(head) else torso_cx

        frames.append(
            {
                "crop": crop,
                "image": Image.fromarray(crop, "RGBA"),
                "src_y0": y0,
                "src_y1": y1,
                "body_y0": y0 + by0,
                "body_y1": y0 + by1,
                "body_h": bh,
                "foot_cx": foot_cx,
                "torso_cx": torso_cx,
                "head_cx": head_cx,
                "w": x1 - x0,
                "h": y1 - y0,
            }
        )
    return frames


def scale_premultiplied(img: Image.Image, width: int, height: int) -> Image.Image:
    """Premultiplied-alpha LANCZOS resize with crisp edge alpha cleanup."""
    if img.size == (width, height):
        return img
    arr = np.asarray(img.convert("RGBA")).astype(np.float32)
    alpha = arr[:, :, 3]
    premul = np.clip(arr[:, :, :3] * (alpha[:, :, None] / 255.0), 0, 255).astype(np.uint8)
    premul_r = np.asarray(
        Image.fromarray(premul, "RGB").resize((width, height), Image.LANCZOS)
    ).astype(np.float32)
    alpha_r = np.asarray(
        Image.fromarray(alpha.astype(np.uint8), "L").resize((width, height), Image.LANCZOS)
    ).astype(np.float32)
    rgb = np.zeros_like(premul_r)
    nz = alpha_r > 0.5
    rgb[nz] = np.clip(premul_r[nz] * 255.0 / alpha_r[nz, None], 0, 255)
    out = np.zeros((height, width, 4), dtype=np.uint8)
    out[:, :, :3] = rgb.astype(np.uint8)
    out[:, :, 3] = np.clip(alpha_r, 0, 255).astype(np.uint8)
    out[out[:, :, 3] < 24] = 0
    return Image.fromarray(out, "RGBA")


def place_on_canvas(
    frame: dict,
    canvas_w: int,
    canvas_h: int,
    anchor_x: float,
    *,
    scale: float = 1.0,
    anchor_mode: str = "foot",
    y_lift: int = 0,
) -> tuple[Image.Image, float]:
    """Places a frame onto a shared transparent canvas with bottom-sole grounding."""
    img: Image.Image = frame["image"]
    if abs(scale - 1.0) > 1e-4:
        w = max(1, round(img.width * scale))
        h = max(1, round(img.height * scale))
        img = scale_premultiplied(img, w, h)
    else:
        scale = 1.0

    ref_x = frame["foot_cx"] if anchor_mode == "foot" else frame["torso_cx"]
    x = round(anchor_x - ref_x * scale)
    y = canvas_h - img.height - y_lift

    assert 0 <= x and x + img.width <= canvas_w and 0 <= y and y + img.height <= canvas_h, (
        f"Frame overflows {canvas_w}x{canvas_h}: x={x} y={y} w={img.width} h={img.height}"
    )
    canvas = Image.new("RGBA", (canvas_w, canvas_h), (0, 0, 0, 0))
    canvas.alpha_composite(img, (x, y))
    return canvas, x


def save_grid(
    images: list[Image.Image],
    columns: int,
    out_path: Path,
    backdrop: tuple[int, int, int, int] | None = None,
) -> Image.Image:
    w, h = images[0].size
    rows = (len(images) + columns - 1) // columns
    bg = backdrop if backdrop is not None else (0, 0, 0, 0)
    sheet = Image.new("RGBA", (w * columns, h * rows), bg)
    for i, img in enumerate(images):
        sheet.alpha_composite(img, (w * (i % columns), h * (i // columns)))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path)
    return sheet


def save_gif(images: list[Image.Image], out_path: Path, fps: float) -> None:
    backdrop = (20, 24, 42, 255)
    frames = []
    for img in images:
        bg = Image.new("RGBA", img.size, backdrop)
        bg.alpha_composite(img)
        frames.append(bg.convert("P", palette=Image.ADAPTIVE, colors=200))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    frames[0].save(
        out_path,
        save_all=True,
        append_images=frames[1:],
        duration=round(1000 / fps),
        loop=0,
        disposal=2,
    )


def measure_blast_muzzle(canvas: Image.Image, anchor_x: float) -> tuple[float, float]:
    """Finds the bright cyan-white plasma burst center on a shooting canvas."""
    arr = np.asarray(canvas)
    r, g, b, a = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2], arr[:, :, 3]
    cyan = (a > 128) & (b > 180) & (g > 150) & (b.astype(int) - r.astype(int) > 35)
    ys, xs = np.where(cyan)
    if len(xs) == 0:
        return 0.0, 0.0
    # Use the right-side center of the burst (where the orb leaves the flare)
    cx = float(np.percentile(xs, 60)) - anchor_x
    cy = float(canvas.height - np.median(ys))
    return cx, cy


def build_all(source_dir: Path, qa_dir: Path | None) -> None:
    HERO_OUT.mkdir(parents=True, exist_ok=True)
    RAW_SHEETS.mkdir(parents=True, exist_ok=True)

    # ------------------------------------------------------------------
    # 1. ENERGY SHOOTING (Left Arm 5 frames + Right Arm 5 frames = 10)
    # ------------------------------------------------------------------
    e_left_rgba = remove_chroma_green(
        Image.open(source_dir / "energy_left_arm_sheet.jpg")
    )
    e_right_rgba = remove_chroma_green(
        Image.open(source_dir / "energy_right_arm_sheet.jpg")
    )
    e_left_raw = extract_components(e_left_rgba, expected=5, keep_sparks=True)
    e_right_raw = extract_components(e_right_rgba, expected=5, keep_sparks=True)

    # Target standing height = 359px to match stance.png 1:1!
    # Energy canvas = 460x384 (gives generous room right of anchor for full
    # arm extension + plasma starburst while staying bottom-center anchored).
    E_CANVAS_W, E_CANVAS_H = 460, 384
    E_ANCHOR_X = 230.0
    E_TARGET_H = 359.0

    # Uniform scale per strip based on its standing height so natural tiny
    # action dips stay intact and BOTH arms have identical stature to stance.png!
    left_ref_h = float(np.median([f["body_h"] for f in e_left_raw]))
    right_ref_h = float(np.median([f["body_h"] for f in e_right_raw]))
    left_scale = E_TARGET_H / left_ref_h
    right_scale = E_TARGET_H / right_ref_h

    shoot_left_imgs: list[Image.Image] = []
    shoot_right_imgs: list[Image.Image] = []

    print(f"Energy left ref_h={left_ref_h:.1f} scale={left_scale:.4f}")
    for i, f in enumerate(e_left_raw):
        c, _ = place_on_canvas(
            f, E_CANVAS_W, E_CANVAS_H, E_ANCHOR_X, scale=left_scale, anchor_mode="foot"
        )
        c.save(HERO_OUT / f"shoot_l_{i:02d}.png")
        shoot_left_imgs.append(c)

    print(f"Energy right ref_h={right_ref_h:.1f} scale={right_scale:.4f}")
    for i, f in enumerate(e_right_raw):
        c, _ = place_on_canvas(
            f, E_CANVAS_W, E_CANVAS_H, E_ANCHOR_X, scale=right_scale, anchor_mode="foot"
        )
        c.save(HERO_OUT / f"shoot_r_{i:02d}.png")
        shoot_right_imgs.append(c)

    save_grid(
        shoot_left_imgs + shoot_right_imgs,
        5,
        RAW_SHEETS / "energy_shoot_sheet.png",
    )

    # Measure exact world-space muzzle coordinates (at kBaseFighterHeight=190)
    l_dx, l_dy = measure_blast_muzzle(shoot_left_imgs[2], E_ANCHOR_X)
    r_dx, r_dy = measure_blast_muzzle(shoot_right_imgs[2], E_ANCHOR_X)
    px_to_world = 190.0 / E_TARGET_H
    print(
        f"Muzzle LEFT  blast: canvas=({l_dx:.1f}, {l_dy:.1f}) -> world forward={l_dx*px_to_world:.1f}, height={l_dy*px_to_world:.1f}"
    )
    print(
        f"Muzzle RIGHT blast: canvas=({r_dx:.1f}, {r_dy:.1f}) -> world forward={r_dx*px_to_world:.1f}, height={r_dy*px_to_world:.1f}"
    )

    # ------------------------------------------------------------------
    # 2. Visual QA comparison sheets & animated GIFs
    # ------------------------------------------------------------------
    if qa_dir is not None:
        qa_dir.mkdir(parents=True, exist_ok=True)
        dark_bg = (18, 22, 38, 255)
        save_grid(
            shoot_left_imgs + shoot_right_imgs,
            5,
            qa_dir / "qa_energy_sheet.png",
            backdrop=dark_bg,
        )
        save_gif(
            shoot_left_imgs + shoot_right_imgs,
            qa_dir / "qa_energy.gif",
            fps=12.5,
        )

        # Side-by-side scale comparison at EXACT runtime render height (190px):
        stance = Image.open(HERO_OUT / "stance.png").convert("RGBA")
        samples = [
            ("STANCE", stance, 359.0),
            ("SHOOT L", shoot_left_imgs[2], E_TARGET_H),
            ("SHOOT R", shoot_right_imgs[2], E_TARGET_H),
        ]
        cell_w, cell_h = 260, 260
        comp = Image.new("RGBA", (cell_w * len(samples), cell_h), dark_bg)
        draw = ImageDraw.Draw(comp)
        ground_y = 240
        head_y = ground_y - 190
        draw.line([(0, ground_y), (comp.width, ground_y)], fill=(255, 220, 80, 180), width=1)
        draw.line([(0, head_y), (comp.width, head_y)], fill=(80, 230, 255, 180), width=1)
        for idx, (label, img, fig_h) in enumerate(samples):
            sc = 190.0 / fig_h
            rw = round(img.width * sc)
            rh = round(img.height * sc)
            scaled = img.resize((rw, rh), Image.NEAREST)
            cx = idx * cell_w + cell_w // 2
            comp.alpha_composite(scaled, (cx - rw // 2, ground_y - rh))
            draw.text((idx * cell_w + 10, 8), label, fill=(240, 244, 255, 255))
        comp.save(qa_dir / "qa_scale_lineup.png")
        print(f"Wrote QA sheets & GIFs to {qa_dir}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-dir", type=Path, default=RAW_SOURCES)
    parser.add_argument("--qa-dir", type=Path, default=None)
    args = parser.parse_args()
    build_all(args.source_dir, args.qa_dir)


if __name__ == "__main__":
    main()
