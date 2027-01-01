# STREET FURY — Project & Character Consistency Guidelines

Persistent workspace instructions for all future edits, sprite generation, audio assets, and combat changes in this repository.

## 1. Canonical Character Identity (ROCK)
Every hero animation sprite (and enemy recolor, which derives from hero sprites via `ColorFilter.matrix`) MUST stay 100% consistent with ROCK's canonical design:
- **Canonical reference assets:**
  - `assets/images/hero/stance.png` (backed up from `assets/raw/hero_anim/combat_sources/orig_ready.png`)
  - `assets/raw/hero_anim/walk_orig/` (canonical 125-color original palette and side-profile walk proportions)
- **Visual design invariants (facing RIGHT):**
  - Chunky 16-bit arcade beat-'em-up pixel art (clean dark outlines, crisp cel-shaded bands — never smooth painterly/higher-resolution shading that pops out next to existing frames).
  - Spiky bright golden-blond hair, clean eyes (avoid overly heavy black sunglass-like eye shadow patches), light gray hoodie collar.
  - Open royal-blue sleeveless hoodie-vest with tan pocket stripe, visible white tank top underneath, dark belt with silver buckle.
  - Muscular bare arms, royal-blue fingerless fighting gloves, dark navy-purple cargo joggers, white/blue high-top sneakers.
- **Zero visual FX baked into character PNGs:** Never bake glow trails, motion smears, shields, or ground shadows into character sprites; all FX are rendered procedurally in `lib/game/vfx.dart` and `lib/game/harbor_brawl_game.dart`.

## 2. Sprite Generation & Pixel-Art Consistency Pipeline
When adding or fixing any animation frames:
1. **Always check existing raw sources first** (`assets/raw/hero_anim/`) before generating new artwork.
2. **Always anchor generation visually to existing canonical frames on flat `#00FF00` chroma green:**
   - Build a clean nearest-neighbor 2× reference strip in scratch (`ref_*.png`) containing ROCK's actual rendered sprites (`stance.png`, `ready.png`, `punch_04.png`, `jump_05.png`, or the exact neighboring frames for in-betweens).
   - For **in-between frames**, use a **3-frame bracketed triptych** (`[exact LEFT neighbor] | [empty #00FF00 center] | [exact RIGHT neighbor]`) so scale, style, face, vest angle, and limb phase stay locked.
   - For **opposite-side limbs** (when generators tend to mirror/revert to the reference pose), paint a **rough color-blocked pose blueprint** directly onto the `#00FF00` reference slot and omit conflicting same-side reference poses.
   - Keep wide empty `#00FF00` spacing between sprites, aligned on a shared ground baseline, with zero text/borders/shadows.
3. **Never ship raw AI output directly — always process through `tool/build_*.py`:**
   - Store all raw source strips under `assets/raw/hero_anim/<set>_sources/` so every runtime asset in `assets/images/hero/` is 100% reproducible.
   - Extract single-row horizontal strips with `row_band=10000` in `extract_components(...)` so crouching/tall poses never scramble left-to-right order.
   - **Palette & sharpness:** Snap all opaque pixels to the exact 125-color original hero palette (`load_palette(ORIG_WALK_DIR)`) using `mode_quantize_downscale` (quantize high-res first, then majority-vote downscale) + `soften_crown_black_tips` so outlines stay razor-sharp without muddy anti-aliased fringes.
   - **Uniform per-strip scaling (never squash/stretch crouches or reaches):** Compute ONE uniform scale factor from a standing reference frame in the strip and apply it to every frame in that strip.
     - Standing height: `~244–245 px` normalized to `figureHeight = 254.0`.
     - Give tall overhead reaches (e.g., skyward uppercut) extra canvas height (`340×340` with `Anchor.bottomCenter`) rather than shrinking the character.
   - **Head-core horizontal anchoring:** Lock ROCK's horizontal head core to `+11 px` right of canvas center (`139` on `256 px` walk canvases, `181` on `340 px` combat canvases; `+16 px` = `166` on `300 px` sprint canvases) using golden hair pixels (`_find_head_cx`) so idle ↔ walk ↔ guard ↔ attacks never jitter horizontally.
4. **Always inspect a QA contact sheet** (with vertical head-anchor and horizontal ground/crown guides) at high resolution before finalizing, and keep `tool/sprite_reviewer/catalog.mjs` updated so every animation is inspectable in the **Sprite Reviewer**.

## 3. Combat & Gameplay Rules
- **Manual aiming only (no auto-aim / no auto-face):** Never automatically turn ROCK toward the nearest enemy on idle, guard, punch, or plasma shooting. Always honor explicit player facing/steering.
- **3-hit melee combo:** `Right Punch` (`punch_00..07`) → `Left Uppercut` (`uppercut_00..05`, 6 frames, chin-height, chains directly from `punch_05` and ends on chin peak with no ready reset) → `Right Swing` (`swing_00..07`, shoulder-height heavy bowling finisher, chains directly from `uppercut_05`; holding UP triggers `SKYWARD!` uppercut launcher).
- **Jump attack:** Airborne `Flying Jump Kick` (`jump_kick_00..03`).
- **Blocking, Counter & Telegraphs:**
  - Normal enemy attacks: hold Guard mitigates 75% with `guard_02` Block Brace recoil; timed Guard triggers `FighterState.counter` (`counter_00..05`).
  - Gold `COUNTER!` (`AttackDefenseType.counterOnly`): crushes passive hold-guard; timed Guard launches Counter Strike with bonus damage & stagger.
  - Crimson `! DODGE !` (`AttackDefenseType.dodgeOnly`): pierces both Guard and Parry; evading with Step-Dash or Jump rewards `PERFECT DODGE!`.

## 4. Audio & Tooling Environment (Windows)
- **Python 3 (Pillow / NumPy / SciPy):** Use `C:\Users\Weihao\AppData\Local\Programs\Python\Python311\python.exe` (`python` on PATH may point to Python 2.7).
- **ElevenLabs SFX:** Use `elevenlabs text-to-sound-effects convert --model-id eleven_text_to_sound_v3 --output-format mp3_44100_128` into `assets/audio/` and register new clips in `SoundService.sfxFiles` (`lib/services/audio_director.dart`).
- **Verification before finishing:** Always run `flutter analyze` (0 issues) and `flutter test --no-pub` (all tests passing) after runtime or asset changes.
