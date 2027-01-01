"""Builds ROCK's consistent combat stances, 3-hit fight combo (Right Punch,
Left Uppercut, Right Swing), 4-frame Blocking/Guard set, 6-frame Counter
Strike, and 4-frame Airborne Flying Jump Kick on crisp 125-color pixel-art
canvases (`figureHeight=254`, matching walk, run, jump, fall, and get-up 1:1).

Canonical design source:
  assets/raw/hero_anim/combat_sources/orig_ready.png  (Start / Idle Stance)

Generated sources (chroma-keyed #00FF00):
  assets/raw/hero_anim/combat_sources/punch_launch_v3.jpg  (4-frame Right Punch)
  assets/raw/hero_anim/combat_sources/punch_drive_v2.jpg   (3-frame Mid-Drive)
  assets/raw/hero_anim/combat_sources/punch_recover_v3.jpg (4-frame Recovery)
  assets/raw/hero_anim/combat_sources/uppercut_v2.jpg                 (Previous canonical Chin-Height Peak Frame #6)
  assets/raw/hero_anim/combat_sources/uppercut_rot_keys_v1.jpg        (Natural torso-turn #2 & mid-drive #4)
  assets/raw/hero_anim/combat_sources/uppercut_rot_02_triptych_v1.jpg (50% mid-turn & low scoop #3)
  assets/raw/hero_anim/combat_sources/uppercut_rot_04_triptych_v1.jpg (Collarbone surging drive #5)
  assets/raw/hero_anim/combat_sources/swing_v2.jpg                    (4-frame Shoulder-Height Right Swing)
  assets/raw/hero_anim/combat_sources/swing_entry_triptych_v1.jpg     (Uppercut->Swing windup bridge)
  assets/raw/hero_anim/combat_sources/swing_recover_triptych_v1.jpg   (Swing unwinding recovery)
  assets/raw/hero_anim/combat_sources/guard_strip_v1.jpg   (4-frame Guard / Block)
  assets/raw/hero_anim/combat_sources/counter_v1.jpg       (4-frame Counter Strike)
  assets/raw/hero_anim/combat_sources/jump_kick_v1.jpg     (4-frame Flying Jump Kick)

Outputs:
  assets/images/hero/stance.png            (Idle / Start Stance, 340x270)
  assets/images/hero/ready.png             (Alias of guard_01 Active Guard, 340x270)
  assets/images/hero/punch_00..07.png      (8-frame Right Punch, 340x270)
  assets/images/hero/uppercut_00..05.png   (6-frame Chin-Height Left Uppercut: punch_05 -> chin peak, 340x270)
  assets/images/hero/swing_00..07.png      (8-frame Shoulder-Height Right Swing starting from uppercut_05, 340x270)
  assets/images/hero/guard_00..03.png      (4-frame Blocking / Guard, 340x270)
  assets/images/hero/counter_00..05.png    (6-frame Parry Counter, 340x270)
  assets/images/hero/jump_kick_00..03.png  (4-frame Flying Jump Kick, 340x270)
  assets/images/hero/windup.png            (Legacy alias of punch_02)
  assets/images/hero/punch.png             (Legacy alias of punch_04)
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
UPPERCUT_CANVAS_H = 340
COMBAT_FIGURE_HEIGHT = 254.0
# Head core offset (+11px right of canvas center) matches walk_start_00..07 and
# walk_00..11 (139 - 128 = +11) 1:1 so idle <-> walk <-> guard <-> attacks never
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


def _find_head_cx(q: Image.Image) -> float:
    """Finds ROCK's actual head horizontal center using bright golden hair
    pixels (robust even when an uppercut fist rises above the head), falling
    back to the top 18% silhouette median.
    """
    arr = np.asarray(q)
    a = arr[:, :, 3] > 128
    r = arr[:, :, 0].astype(int)
    g = arr[:, :, 1].astype(int)
    b = arr[:, :, 2].astype(int)
    hair = a & (r > 190) & (g > 135) & (b < 115) & (r - b > 85)
    hys, hxs = np.where(hair)
    if len(hxs) >= 18:
        return float(np.median(hxs))
    ys, _ = np.where(a)
    y0, y1 = int(ys.min()), int(ys.max())
    h = y1 - y0 + 1
    hmask = a & (np.arange(q.height)[:, None] <= y0 + int(h * 0.18))
    return float(np.median(np.where(hmask)[1]))


def place_by_head_anchor(
    im: Image.Image,
    target_h: int,
    palette: np.ndarray,
    *,
    canvas_w: int = CANVAS_W,
    canvas_h: int = CANVAS_H,
    anchor_x: float = HEAD_ANCHOR_X,
    x_nudge: int = 0,
    y_top_pin: int | None = None,
) -> Image.Image:
    """Places a combat pose onto the canvas anchored horizontally by ROCK's
    hair/head core (+11px from center) and vertically either bottom-aligned
    (grounded moves) or head-top pinned (airborne flying jump kick).
    """
    q = mode_quantize_downscale(im, target_h, palette)
    arr = np.asarray(q)
    a = arr[:, :, 3] > 128
    ys, xs = np.where(a)
    y0, y1 = int(ys.min()), int(ys.max())
    x0, x1 = int(xs.min()), int(xs.max())

    head_cx = _find_head_cx(q)
    dx = int(round(anchor_x - head_cx)) + x_nudge
    if y_top_pin is not None:
        dy = y_top_pin - y0
    else:
        dy = canvas_h - (y1 + 1)

    dx = max(-x0, min(canvas_w - 1 - x1, dx))
    dy = max(-y0, min(canvas_h - 1 - y1, dy))

    canvas = Image.new("RGBA", (canvas_w, canvas_h), (0, 0, 0, 0))
    canvas.alpha_composite(q, (dx, dy))
    return canvas


def _lift_to_tall_canvas(im: Image.Image, tall_h: int) -> Image.Image:
    """Bottom-aligns a standard 340x270 sprite onto a taller 340x{tall_h} canvas."""
    out = Image.new("RGBA", (im.width, tall_h), (0, 0, 0, 0))
    out.alpha_composite(im, (0, tall_h - im.height))
    return out


def _extract_row(path: Path, expected: int) -> list[dict]:
    rgba = remove_chroma_green(Image.open(path))
    return extract_components(rgba, expected=expected, min_main_area=4000, row_band=10000)


def _log_frame(name: str, label: str, im: Image.Image) -> None:
    arr = np.asarray(im)
    a = arr[:, :, 3] > 128
    ys, xs = np.where(a)
    uniq = len(np.unique(arr[a][:, :3], axis=0))
    print(
        f"  {name:14s} ({label:18s}): fig={xs.max()-xs.min()+1:3d}x{ys.max()-ys.min()+1:3d} "
        f"x=({xs.min():3d}..{xs.max():3d}) y=({ys.min():3d}..{ys.max():3d}) colors={uniq:3d}"
    )


def build_combat(src_dir: Path, qa_dir: Path | None) -> None:
    HERO_OUT.mkdir(parents=True, exist_ok=True)
    RAW_SHEETS.mkdir(parents=True, exist_ok=True)

    palette = load_palette(ORIG_WALK_DIR)

    # 1. Canonical Start / Idle Stance (from orig_ready.png)
    start_raw = Image.open(src_dir / "orig_ready.png").convert("RGBA")

    # 2. Right Punch (8 frames)
    launch = _extract_row(src_dir / "punch_launch_v3.jpg", 4)
    drive_mid = _extract_row(src_dir / "punch_drive_v2.jpg", 3)[1]["image"]
    recover = _extract_row(src_dir / "punch_recover_v3.jpg", 4)

    # 3. Natural Torso-Rotation Chin-Height Left Uppercut (6 pure frames:
    #    punch_05 -> right pullback + low launch -> 50% mid-turn scoop ->
    #    75% mid-chest drive -> 92% collarbone surge -> exact v2 Chin Peak!)
    upper_v2 = _extract_row(src_dir / "uppercut_v2.jpg", 4)
    upper_v2_scale = 245.0 / upper_v2[3]["image"].height
    up_05_h = round(upper_v2[2]["image"].height * upper_v2_scale)

    up_s1 = _extract_row(src_dir / "uppercut_bp_stage1_v1.jpg", 4)
    up_s1_scale = 244.0 / up_s1[0]["image"].height
    # Subtle +3.5% proportion lock compensates for the blueprint's slightly smaller mid-slot scale,
    # keeping head/vest/shoe volume matched while preserving a crisp -5px athletic spring load.
    up_01_h = round(up_s1[1]["image"].height * up_s1_scale * 1.035)
    up_02_h = round(up_s1[2]["image"].height * up_s1_scale * 1.035)

    up_s2 = _extract_row(src_dir / "uppercut_bp_stage2_v1.jpg", 4)
    up_s2_scale = up_05_h / up_s2[3]["image"].height
    up_03_h = round(up_s2[1]["image"].height * up_s2_scale * 1.025)
    up_04_h = round(up_s2[2]["image"].height * up_s2_scale * 1.025)

    # 4. Shoulder-Height Right Swing (8 frames starting from exact end of Left Uppercut)
    swing_strip = _extract_row(src_dir / "swing_v2.jpg", 4)
    swing_scale = 244.0 / swing_strip[0]["image"].height
    sw_entry_trip = _extract_row(src_dir / "swing_entry_triptych_v1.jpg", 3)
    sw_entry_mid = sw_entry_trip[1]["image"]
    sw_entry_h = round(sw_entry_mid.height * (up_05_h / sw_entry_trip[0]["image"].height))
    sw_rec_trip = _extract_row(src_dir / "swing_recover_triptych_v1.jpg", 3)
    sw_rec_mid = sw_rec_trip[1]["image"]
    sw_rec_h = round(sw_rec_mid.height * (245.0 / sw_rec_trip[0]["image"].height))

    # 5. Blocking / Guard (4 frames on 340x270)
    guard_strip = _extract_row(src_dir / "guard_strip_v1.jpg", 4)
    guard_scale = 244.0 / guard_strip[0]["image"].height

    # 6. Parry Counter Strike (6 frames on 340x270)
    counter_strip = _extract_row(src_dir / "counter_v1.jpg", 4)
    counter_scale = 244.0 / counter_strip[3]["image"].height

    # 7. Flying Jump Kick (4 frames on 340x270, head-pinned to match jump_05..07)
    jk_strip = _extract_row(src_dir / "jump_kick_v1.jpg", 4)
    jk_scale = 225.0 / jk_strip[3]["image"].height

    stance_im = place_by_head_anchor(start_raw, 245, palette, x_nudge=0)

    # --- Right Punch (8 frames) ---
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
        _log_frame(f"punch_{i:02d}", label, c)

    # --- Blocking / Guard (4 frames) ---
    guard_specs = [
        ("Guard Raise",     guard_strip[0]["image"], round(guard_strip[0]["image"].height * guard_scale),  0),
        ("Active Guard",    guard_strip[1]["image"], round(guard_strip[1]["image"].height * guard_scale),  0),
        ("Block Brace",     guard_strip[2]["image"], round(guard_strip[2]["image"].height * guard_scale), -6),
        ("Parry Ready",     guard_strip[3]["image"], round(guard_strip[3]["image"].height * guard_scale),  4),
    ]
    guard_imgs: list[Image.Image] = []
    for i, (label, raw_im, th, nudge) in enumerate(guard_specs):
        c = place_by_head_anchor(raw_im, th, palette, x_nudge=nudge)
        c.save(HERO_OUT / f"guard_{i:02d}.png")
        guard_imgs.append(c)
        _log_frame(f"guard_{i:02d}", label, c)

    # --- Left Uppercut (6 frames on 340x270: starts at punch_05, natural gradual
    #     torso rotation & right-arm pullback, clear low-to-chin left uppercut arc,
    #     ends on exact v2 Chin Peak!) ---
    upper_imgs: list[Image.Image] = [
        punch_imgs[5],                                                                # 00: Exact end frame of Right Punch
        place_by_head_anchor(up_s1[1]["image"],    up_01_h, palette, x_nudge=9),      # 01: Right Pullback + Low Launch
        place_by_head_anchor(up_s1[2]["image"],    up_02_h, palette, x_nudge=6),      # 02: 50% Mid-Turn Low Scoop
        place_by_head_anchor(up_s2[1]["image"],    up_03_h, palette, x_nudge=6),      # 03: 75% Mid-Chest Rising Drive
        place_by_head_anchor(up_s2[2]["image"],    up_04_h, palette, x_nudge=7),      # 04: 92% Collarbone Power Surge
        place_by_head_anchor(upper_v2[2]["image"], up_05_h, palette, x_nudge=7),      # 05: Exact v2 Chin-Height Peak (END -> Swing Start!)
    ]
    upper_labels = [
        "From Punch End",
        "Pullback + Launch",
        "Mid-Turn Scoop",
        "Mid-Chest Drive",
        "Collarbone Surge",
        "Chin-Height Peak",
    ]
    for i, (lab, c) in enumerate(zip(upper_labels, upper_imgs)):
        c.save(HERO_OUT / f"uppercut_{i:02d}.png")
        _log_frame(f"uppercut_{i:02d}", lab, c)
    for stale_i in range(len(upper_imgs), 10):
        stale_p = HERO_OUT / f"uppercut_{stale_i:02d}.png"
        if stale_p.exists():
            stale_p.unlink()

    # --- Right Swing / Haymaker Finisher (8 frames on 340x270, starting from uppercut_05) ---
    swing_imgs: list[Image.Image] = [
        upper_imgs[5],  # 00: Exact end frame of Left Uppercut (seamless handoff!)
        place_by_head_anchor(sw_entry_mid, sw_entry_h, palette, x_nudge=1),                                                # 01: Uppercut->Swing Bridge
        place_by_head_anchor(swing_strip[0]["image"], round(swing_strip[0]["image"].height * swing_scale), palette, x_nudge=-4),  # 02: Wide Shoulder Windup
        place_by_head_anchor(swing_strip[1]["image"], round(swing_strip[1]["image"].height * swing_scale), palette, x_nudge=4),   # 03: Level Hook Drive
        place_by_head_anchor(swing_strip[2]["image"], round(swing_strip[2]["image"].height * swing_scale), palette, x_nudge=12),  # 04: Full Shoulder Impact
        place_by_head_anchor(swing_strip[3]["image"], round(swing_strip[3]["image"].height * swing_scale), palette, x_nudge=14),  # 05: Level Follow-Through
        place_by_head_anchor(sw_rec_mid, sw_rec_h, palette, x_nudge=5),                                                    # 06: Early Retraction
        punch_imgs[7],  # 07: Late Recovery
    ]
    swing_labels = [
        "From Uppercut End",
        "Windup Bridge",
        "Wide Shoulder Windup",
        "Level Hook Drive",
        "Full Shoulder Impact",
        "Level Follow-Through",
        "Early Retraction",
        "Late Recovery",
    ]
    for i, (lab, c) in enumerate(zip(swing_labels, swing_imgs)):
        c.save(HERO_OUT / f"swing_{i:02d}.png")
        _log_frame(f"swing_{i:02d}", lab, c)

    # --- Parry Counter Strike (6 frames on 340x270) ---
    counter_imgs: list[Image.Image] = [
        guard_imgs[3],
        place_by_head_anchor(counter_strip[0]["image"], round(counter_strip[0]["image"].height * counter_scale), palette, x_nudge=-2),
        place_by_head_anchor(counter_strip[1]["image"], round(counter_strip[1]["image"].height * counter_scale), palette, x_nudge=5),
        place_by_head_anchor(counter_strip[2]["image"], round(counter_strip[2]["image"].height * counter_scale), palette, x_nudge=16),
        place_by_head_anchor(counter_strip[3]["image"], round(counter_strip[3]["image"].height * counter_scale), palette, x_nudge=4),
        stance_im,
    ]
    counter_labels = ["Parry Ready", "Deflect Sweep", "Counter Surge", "Counter Smash", "Counter Guard", "Return Stance"]
    for i, (lab, c) in enumerate(zip(counter_labels, counter_imgs)):
        c.save(HERO_OUT / f"counter_{i:02d}.png")
        _log_frame(f"counter_{i:02d}", lab, c)

    # --- Flying Jump Kick (4 frames on 340x270, head-top pinned to y=38) ---
    jk_specs = [
        ("Air Chamber",  jk_strip[0]["image"], round(jk_strip[0]["image"].height * jk_scale), -4, 38),
        ("Kick Snap",    jk_strip[1]["image"], round(jk_strip[1]["image"].height * jk_scale), -6, 40),
        ("Flying Kick",  jk_strip[2]["image"], round(jk_strip[2]["image"].height * jk_scale), -10, 44),
        ("Kick Retract", jk_strip[3]["image"], round(jk_strip[3]["image"].height * jk_scale), -2, 38),
    ]
    jk_imgs: list[Image.Image] = []
    for i, (lab, raw_im, th, nudge, ypin) in enumerate(jk_specs):
        c = place_by_head_anchor(raw_im, th, palette, x_nudge=nudge, y_top_pin=ypin)
        c.save(HERO_OUT / f"jump_kick_{i:02d}.png")
        jk_imgs.append(c)
        _log_frame(f"jump_kick_{i:02d}", lab, c)

    # Canonical aliases
    stance_im.save(HERO_OUT / "stance.png")
    guard_imgs[1].save(HERO_OUT / "ready.png")
    punch_imgs[2].save(HERO_OUT / "windup.png")
    punch_imgs[4].save(HERO_OUT / "punch.png")

    # Save master combat sheet (rows of 8 across)
    sheet_rows = [
        ("PUNCH",     punch_imgs),
        ("UPPERCUT",  upper_imgs),
        ("SWING",     swing_imgs),
        ("GUARD+JK",  [*guard_imgs, *jk_imgs]),
        ("COUNTER",   [*counter_imgs, stance_im, guard_imgs[1]]),
    ]
    cell_h = CANVAS_H
    sheet = Image.new("RGBA", (CANVAS_W * 8, cell_h * len(sheet_rows)), (0, 0, 0, 0))
    for r, (_, imgs) in enumerate(sheet_rows):
        for col, im in enumerate(imgs):
            sheet.alpha_composite(im, (col * CANVAS_W, r * cell_h + (cell_h - im.height)))
    sheet.save(RAW_SHEETS / "combat_sheet.png")
    print(
        "Wrote stance, guard(4), punch(8), uppercut(6), swing(8), counter(6), "
        f"jump_kick(4) (figureHeight={COMBAT_FIGURE_HEIGHT})."
    )

    if qa_dir is not None:
        qa_dir.mkdir(parents=True, exist_ok=True)
        bg = (18, 22, 38, 255)
        qa_rows = [
            [f"PUNCH {i:02d} · {s[0]}" for i, s in enumerate(punch_specs)],
            [f"UPPER {i:02d} · {l}" for i, l in enumerate(upper_labels)],
            [f"SWING {i:02d} · {l}" for i, l in enumerate(swing_labels)],
        ]
        qa_imgs = [punch_imgs, upper_imgs, swing_imgs]
        qa = Image.new("RGBA", (CANVAS_W * 8, (cell_h + 24) * len(qa_rows)), bg)
        d = ImageDraw.Draw(qa)
        for r, (labs, imgs) in enumerate(zip(qa_rows, qa_imgs)):
            for col, (lab, im) in enumerate(zip(labs, imgs)):
                rx, ry = col * CANVAS_W, r * (cell_h + 24) + 24
                d.line([(rx + int(HEAD_ANCHOR_X), ry), (rx + int(HEAD_ANCHOR_X), ry + cell_h)], fill=(255, 255, 255, 45))
                d.line([(rx, ry + cell_h - 1), (rx + CANVAS_W, ry + cell_h - 1)], fill=(255, 220, 80, 120))
                d.line([(rx, ry + 78), (rx + CANVAS_W, ry + 78)], fill=(80, 255, 160, 120))  # chin line
                d.line([(rx, ry + 98), (rx + CANVAS_W, ry + 98)], fill=(255, 140, 80, 120))  # shoulder line
                qa.alpha_composite(im, (rx, ry + (cell_h - im.height)))
                d.text((rx + 8, ry - 18), lab, fill=(255, 230, 120, 255))
        qa.save(qa_dir / "qa_combo_chain.png")
        print(f"Wrote QA sheet to {qa_dir / 'qa_combo_chain.png'}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--src-dir", type=Path, default=COMBAT_SRC_DIR)
    parser.add_argument("--qa-dir", type=Path, default=None)
    args = parser.parse_args()
    build_combat(args.src_dir, args.qa_dir)


if __name__ == "__main__":
    main()
