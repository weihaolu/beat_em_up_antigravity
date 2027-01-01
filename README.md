# STREET FURY — Harbor Syndicate Edition (by Antigravity)

**A ground-up rebuild of Street Fury in Flutter + Flame, using 100% of the existing sprites, background art, fonts, and ElevenLabs audio.**

Three rain-slicked harbor districts. Five escalating syndicate waves. Four distinct enemy archetypes, a two-phase Kingpin showdown against **BIG MALIK**, and a deep arcade combat engine with **Perfect Parries, Projectile Reflection, Air Juggles, Body-Bowling, Step-Dashes, Tactical Plasma Charges, Blitz Breaks, and live `D → SSS` Style Grading**.

---

## Play Right Now (Web)

```powershell
.\run_web.ps1
```

Or with Python 3:

```bash
py -3 -m http.server 8080 --directory build/web
# Open http://127.0.0.1:8080/
```

During development:

```bash
flutter run -d chrome
flutter analyze
flutter test --no-pub
flutter build web --release --no-web-resources-cdn --no-pub
```

---

## Controls

| Action | Keyboard | Mobile Touch |
|---|---|---|
| Move across lanes | `W A S D` or Arrow Keys | Floating analog gold joystick |
| Evade Step-Dash (i-frames) | Hold `U` (Guard) + press `Left`/`Right` | Hold `PARRY` + flick joystick left/right |
| Dash-Punch (`BLITZ!`) | `J` during Step-Dash | `J` during Dash |
| 4-Hit Bowling Combo (`POW → BAM → CRACK → BOOM!`) | `J` (or `Z`) × 4 | `J` button |
| Rising Uppercut Launcher (`SKYWARD!`) | Hold `W`/`Up` + 4th `J` | Tilt Up + 4th `J` |
| Jump / Air Smash (`SMASH!`) | `K` (or `X`), then `J` in air | `K`, then `J` in air |
| Active Guard & **Perfect Parry** (`PARRY!`) | Hold `U` (or `H`) / Tap on impact | `U` Parry button |
| **Reflect Enemy Plasma Bolts** (`REFLECT!`) | Punch (`J`) or Perfect Parry (`U`) bolt | `J` or `U` on bolt |
| PLASMA chain (one orb per press, 5 recharging pips) | `I` (or `E`) — tap repeatedly to chain | `I` Plasma button |
| **FLAME FLUTTER** (100% Rage vortex) | `L` (or `C` / `Space`) | `L` Flame button |
| **BLITZ BREAK** (50% Rage emergency stun-break) | `L` while taking hits (`>= 50%` Rage) | `L` while taking hits |
| Pause / Resume | `Esc` or `P` | Top-right Pause button / Back |

---

## What's New in the Ground-Up Rebuild

### 1. Expressive Arcade Combat Engine
- **150 ms Input Buffering + Hitstop Freeze-Frames**: Melee strikes pause on impact while targets vibrate horizontally, without ever swallowing your next buffered input.
- **4-Hit Combo + Directional `SKYWARD!` Uppercut + Air Juggling**: Launch enemies skyward and juggle them mid-air for bonus style and score, or bowl launched bodies horizontally through crowds (`BOWLED!`).
- **Step-Dash (Hold Guard + Direction) & `BLITZ!` Dash-Punch**: Cross up enemies with electric-cyan motion afterimages and cancel attacks into dashes or jumps.
- **Active Guard & Perfect Parry (`U`)**: Hold to absorb 75% of incoming damage with non-lethal light chip; tap just before impact to trigger a **Perfect Parry** that negates 100% of damage, staggers even armored heavy enemies (`1.25×` counter-damage), and refunds Rage + Plasma.
- **Projectile Deflection (`REFLECT!`)**: Bat or parry enemy magenta plasma bolts right back across the street at `1.18×` speed for explosive knockdown damage.
- **Tactical 5-Pip Plasma Chain**: Every press of `I` fires exactly one blue orb. Tap repeatedly and ROCK alternates his two shooting arms (top-row ↔ bottom-row cycle, 0.40 s per shot) with no idle or wind-up reset between shots; stop pressing and he holds the recoil pose briefly. Jump, dash or FLAME FLUTTER cancel the chain after a shot (unfired queued orbs are refunded). Pips recharge over time and **instantly refill `+1` whenever you land a Combo Finisher, Dash Blitz, Perfect Parry, or Reflection**.
- **Three-Phase Energy Orbs**: each orb leaves the rendered palm on a 4-frame launch trail accelerating from 520 to 920 px/s, cruises on a 2-frame flight trail, and breaks into a 4-frame dissolve at the impact point (single hit, swept collision so close enemies are never skipped). Enemy plasma and reflected bolts use the same sprites, tinted magenta / gold.
- **Dual-Tier Rage Meter**: Spend **100% RAGE** for the invulnerable **`FLAME FLUTTER`** vortex (inward vacuum pull + explosive final launch), or spend **50% RAGE** while stunned for an emergency **`BLITZ BREAK`** shockwave.
- **Live `D → SSS` Style Rank & Stage Rank Medals (`C` to `S+`)**: Mixing move types climbs your live Style multiplier up to `2.20×` (`SSS · UNSTOPPABLE!`), culminating in a persisted Stage Rank medal and High Score across **BRAWLER**, **HARDCORE**, and **FURIOUS** difficulties.

### 2. Four Enemy Archetypes & Two-Phase Boss
- **Harbor Punk** (*Crimson*): Fast street flanker that dynamically circles behind ROCK rather than stacking on one side.
- **Neon Striker** (*Electric Cyan*): Agile specialist with a mid-range **Flying Jump-Kick** and long-range **Rogue Magenta Plasma Bolts** you can jump, parry, or reflect.
- **Dock Bruiser** (*Toxic Lime*): Heavyweight enforcer with **Super-Armor (Poise)** telegraphed by a pulsing gold ground ring.
- **BIG MALIK** (*Royal Violet — 2-Phase Kingpin*):
  - **Phase 1**: Armored heavy pressure and ranged plasma checks.
  - **Phase 2 (`KINGPIN OVERDRIVE` at `<= 45%` HP)**: Storm lightning erupts, reinforcements rush the pier, and Malik unleashes **Kingpin Rush**, **Twin Kingpin Orbs**, and **Dockside Meteor Leap Slam** (leaps off-screen with a tracking bullseye reticle and lands with an expanding ground shockwave you can jump over to punish!). Defeating Malik triggers a **dramatic slow-motion + camera zoom K.O. finish**.

### 3. Wet-Asphalt Reflections & Three Harbor Districts
- **3,840 px Continuous Harbor Street** across **Harbor Gate**, **Neon Arcade Row**, and **Kingpin's Pier**, each with distinct atmospheric lighting, rain drizzle streaks, neon asphalt sheen, and **real-time vertically-mirrored wet-puddle sprite reflections** underneath fighters and flying plasma bolts.
- **Trailing White Damage-Drain Bars** on ROCK, wounded street enemies, and Big Malik's 34-segment custom-painted boss bar.

### 4. New Animation Sets (ported from the original Street Fury project)
- **Six-pose jump** (crouch → leap → air tuck → descent, landing on the touchdown crouch), used by ROCK, the Neon Striker flying kick and Big Malik's Meteor Leap.
- **Six-pose knockdown** (hit recoil → stagger → airborne → tumble → landing → lying rest) and **six-pose get-up** (lying → seated → kneeling → rising → standing) for every fighter. The upright recoil poses now also drive the hurt and parry-stunned states, and the ground shadow widens as the pose gets flatter.
- **Shooting-arm animation**: 22 frames from the hero shooting sheet (separate left/right-facing art). ROCK alternates top/bottom arm cycles; Neon Strikers and Big Malik use the same recolored poses to charge and fire their magenta plasma (twin orbs use the other arm).
- Frames keep their tight canvases and are scaled per set (jump 966 px, fall 647 px, get-up 662 px tallest frame) so every pose matches the 190-unit body height.
- Source sheets live in `assets/raw/hero_anim/sheets/`, `assets/raw/hero_shoot_alt/` and `assets/raw/energy_ball/`; `tool/build_energy_orb.py` and `tool/build_energy_shoot_sheet.py` document how the runtime frames were produced. Replaced legacy frames are kept under `assets/raw/legacy/` (not bundled).
