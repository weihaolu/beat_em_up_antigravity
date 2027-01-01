import fs from 'node:fs';
import path from 'node:path';

/**
 * Reads image dimensions from PNG, JPEG, or WebP headers without native dependencies.
 */
export function readImageDimensions(filePath) {
  try {
    const fd = fs.openSync(filePath, 'r');
    const buf = Buffer.alloc(65536);
    const bytesRead = fs.readSync(fd, buf, 0, buf.length, 0);
    fs.closeSync(fd);
    if (bytesRead < 24) return { width: 0, height: 0 };

    // PNG signature: 89 50 4E 47 0D 0A 1A 0A
    if (buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4e && buf[3] === 0x47) {
      return {
        width: buf.readUInt32BE(16),
        height: buf.readUInt32BE(20),
      };
    }

    // WebP: RIFF....WEBP
    if (
      buf.toString('ascii', 0, 4) === 'RIFF' &&
      buf.toString('ascii', 8, 12) === 'WEBP'
    ) {
      const chunk = buf.toString('ascii', 12, 16);
      if (chunk === 'VP8X' && bytesRead >= 30) {
        const w = 1 + (buf[24] | (buf[25] << 8) | (buf[26] << 16));
        const h = 1 + (buf[27] | (buf[28] << 8) | (buf[29] << 16));
        return { width: w, height: h };
      }
      if (chunk === 'VP8L' && bytesRead >= 25) {
        const bits = buf.readUInt32LE(21);
        return {
          width: (bits & 0x3fff) + 1,
          height: ((bits >> 14) & 0x3fff) + 1,
        };
      }
      if (chunk === 'VP8 ' && bytesRead >= 30) {
        return {
          width: buf.readUInt16LE(26) & 0x3fff,
          height: buf.readUInt16LE(28) & 0x3fff,
        };
      }
    }

    // JPEG: FF D8
    if (buf[0] === 0xff && buf[1] === 0xd8) {
      let i = 2;
      while (i + 9 < bytesRead) {
        if (buf[i] !== 0xff) {
          i++;
          continue;
        }
        const marker = buf[i + 1];
        if (
          marker === 0xc0 ||
          marker === 0xc1 ||
          marker === 0xc2 ||
          marker === 0xc3
        ) {
          return {
            height: buf.readUInt16BE(i + 5),
            width: buf.readUInt16BE(i + 7),
          };
        }
        if (marker === 0xd8 || marker === 0xd9 || (marker >= 0xd0 && marker <= 0xd7)) {
          i += 2;
          continue;
        }
        const len = buf.readUInt16BE(i + 2);
        if (len < 2) break;
        i += 2 + len;
      }
    }
  } catch {
    // Ignore unreadable files
  }
  return { width: 0, height: 0 };
}

export function mimeTypeFor(filePath) {
  const ext = path.extname(filePath).toLowerCase();
  if (ext === '.png') return 'image/png';
  if (ext === '.jpg' || ext === '.jpeg') return 'image/jpeg';
  if (ext === '.webp') return 'image/webp';
  if (ext === '.gif') return 'image/gif';
  return 'application/octet-stream';
}

export function toPosix(p) {
  return p.split(path.sep).join('/');
}

/**
 * Parses numeric Dart constants from lib/game/sprites.dart and lib/game/combat_rules.dart
 * so figure heights, FPS, and muzzle offsets always stay in sync with the live game code.
 */
function parseDartNumericConstants(filePath) {
  const out = {};
  try {
    const src = fs.readFileSync(filePath, 'utf8');
    const re = /(?:static\s+)?const\s+(?:double|int)\s+(\w+)\s*=\s*([0-9]+(?:\.[0-9]+)?)\s*;/g;
    let m;
    while ((m = re.exec(src)) !== null) {
      out[m[1]] = Number(m[2]);
    }
  } catch {
    // Keep defaults if file missing
  }
  return out;
}

/**
 * Exact 4x5 color matrices from lib/game/config.dart and lib/game/harbor_brawl_game.dart.
 */
export const TINT_PRESETS = {
  character: [
    {
      id: 'rock',
      label: 'ROCK (Hero)',
      size: 1.0,
      accent: '#34A8FF',
      matrix: null,
    },
    {
      id: 'punk',
      label: 'Harbor Punk',
      size: 0.98,
      accent: '#FF6B3D',
      matrix: [
        0.95, 0.0, 0.55, 0, 8,
        0.0, 0.78, 0.05, 0, 0,
        0.05, 0.0, 0.22, 0, 0,
        0, 0, 0, 1, 0,
      ],
    },
    {
      id: 'striker',
      label: 'Neon Striker',
      size: 1.01,
      accent: '#38EEFF',
      matrix: [
        0.52, 0.08, 0.0, 0, 0,
        0.16, 0.94, 0.38, 0, 8,
        0.12, 0.28, 1.05, 0, 16,
        0, 0, 0, 1, 0,
      ],
    },
    {
      id: 'bruiser',
      label: 'Dock Bruiser',
      size: 1.12,
      accent: '#9BFF3D',
      matrix: [
        0.55, 0.12, 0.0, 0, 14,
        0.22, 0.95, 0.18, 0, 10,
        0.0, 0.08, 0.22, 0, 0,
        0, 0, 0, 1, 0,
      ],
    },
    {
      id: 'kingpin',
      label: 'Big Malik (Boss)',
      size: 1.32,
      accent: '#D85BFF',
      matrix: [
        0.72, 0.0, 0.32, 0, 8,
        0.0, 0.40, 0.08, 0, 0,
        0.34, 0.0, 0.70, 0, 12,
        0, 0, 0, 1, 0,
      ],
    },
  ],
  orb: [
    {
      id: 'player_cyan',
      label: 'Player Cyan',
      size: 1.0,
      accent: '#34A8FF',
      matrix: null,
    },
    {
      id: 'enemy_magenta',
      label: 'Enemy Magenta',
      size: 0.92,
      accent: '#FF38B8',
      matrix: [
        0.35, 0.45, 0.95, 0, 35,
        0.05, 0.12, 0.25, 0, 0,
        0.25, 0.35, 0.85, 0, 25,
        0, 0, 0, 1, 0,
      ],
    },
    {
      id: 'reflected_gold',
      label: 'Reflected Gold',
      size: 1.16,
      accent: '#FFDF5D',
      matrix: [
        0.65, 0.55, 0.45, 0, 40,
        0.35, 0.65, 0.40, 0, 28,
        0.05, 0.15, 0.20, 0, 0,
        0, 0, 0, 1, 0,
      ],
    },
  ],
};

export const ISSUE_TAGS = [
  'Alignment / Jitter',
  'Scale / Proportions',
  'Chroma / Edge Fringe',
  'Pose / Anatomy',
  'Timing / Loop Seam',
  'Palette / Shading',
  'Anchor / Muzzle',
  'Stray Pixels',
  'FX Trail / Shape',
];

function statFrame(workspaceRoot, relPath, overrides = {}) {
  const fullPath = path.join(workspaceRoot, relPath);
  if (!fs.existsSync(fullPath)) return null;
  const stat = fs.statSync(fullPath);
  const dims = readImageDimensions(fullPath);
  const posixPath = toPosix(relPath);
  return {
    file: posixPath,
    filename: path.basename(posixPath),
    width: dims.width,
    height: dims.height,
    bytes: stat.size,
    mtimeMs: Math.round(stat.mtimeMs),
    ...overrides,
  };
}

function buildAnimation(workspaceRoot, def) {
  const frames = [];
  for (let i = 0; i < def.frames.length; i++) {
    const spec = def.frames[i];
    if (spec.procedural) {
      frames.push({
        id: `${def.id}::${i}`,
        animationId: def.id,
        frameIndex: i,
        frameNumber: i + 1,
        totalFrames: def.frames.length,
        file: def.sourceCode || 'lib/game/vfx.dart',
        filename: `${def.id}_t${String(Math.round(spec.progress * 100)).padStart(3, '0')}`,
        role: spec.role,
        progress: spec.progress,
        width: def.canvasWidth || 320,
        height: def.canvasHeight || 240,
        bytes: 0,
        mtimeMs: 0,
        procedural: true,
        vfxKind: def.vfxKind,
        vfxVariant: def.vfxVariant || 'default',
      });
      continue;
    }
    const base = statFrame(workspaceRoot, spec.file, {
      id: `${def.id}::${i}`,
      animationId: def.id,
      frameIndex: i,
      frameNumber: i + 1,
      totalFrames: def.frames.length,
      role: spec.role || `Frame ${i + 1}`,
      durationMs: spec.durationMs ?? null,
      figureHeight: spec.figureHeight ?? def.figureHeight ?? null,
      anchor: spec.anchor ?? def.anchor ?? { x: 0.5, y: 1.0 },
      muzzle: spec.muzzle ?? null,
    });
    if (base) frames.push(base);
  }
  frames.forEach((f, idx) => {
    f.frameIndex = idx;
    f.frameNumber = idx + 1;
    f.totalFrames = frames.length;
    f.id = `${def.id}::${idx}`;
  });
  return {
    id: def.id,
    name: def.name,
    shortName: def.shortName || def.name,
    category: def.category,
    fps: Math.round(def.fps * 10) / 10,
    loop: def.loop ?? true,
    baseHeight: def.baseHeight ?? 190,
    figureHeight: def.figureHeight ?? null,
    anchor: def.anchor ?? { x: 0.5, y: 1.0 },
    tintGroup: def.tintGroup ?? null,
    buildScript: def.buildScript ?? null,
    sourceCode: def.sourceCode ?? 'lib/game/sprites.dart',
    description: def.description || '',
    procedural: Boolean(def.procedural),
    vfxKind: def.vfxKind || null,
    frames,
  };
}

function listImagesInDir(workspaceRoot, relDir, recursive = false) {
  const fullDir = path.join(workspaceRoot, relDir);
  if (!fs.existsSync(fullDir)) return [];
  const results = [];
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        if (recursive) walk(full);
      } else if (/\.(png|webp|jpg|jpeg)$/i.test(entry.name)) {
        results.push(toPosix(path.relative(workspaceRoot, full)));
      }
    }
  };
  walk(fullDir);
  return results.sort();
}

/**
 * Finds all numbered frames matching `<relDir>/<prefix>_<digits>.png`, sorted numerically.
 */
function findSequence(workspaceRoot, relDir, prefix) {
  const all = listImagesInDir(workspaceRoot, relDir, false);
  const re = new RegExp(`/${prefix}_(\\d+)\\.png$`, 'i');
  return all
    .map((file) => {
      const m = file.match(re);
      return m ? { file, num: Number(m[1]) } : null;
    })
    .filter(Boolean)
    .sort((a, b) => a.num - b.num)
    .map((x) => x.file);
}

function scriptIfExists(workspaceRoot, relScript) {
  return fs.existsSync(path.join(workspaceRoot, relScript)) ? relScript : null;
}

export function buildSpriteCatalog(workspaceRoot) {
  const spConst = parseDartNumericConstants(path.join(workspaceRoot, 'lib/game/sprites.dart'));
  const crConst = parseDartNumericConstants(path.join(workspaceRoot, 'lib/game/combat_rules.dart'));

  const walkFps = crConst.kWalkCycleFps ?? 16.5;
  const runFps = crConst.kRunCycleFps ?? 22.0;
  const energyFrameTime = crConst.kEnergyCastFrameTime ?? 0.044;
  const shootFps = Math.round((1 / energyFrameTime) * 10) / 10;
  const specialDur = crConst.kSpecialDuration ?? 0.88;
  const fallDur = crConst.kFallDuration ?? 0.40;
  const getUpDur = crConst.kGetUpDuration ?? 0.34;
  const orbAccelTime = crConst.kEnergyOrbAccelTime ?? 0.13;
  const orbFlightFps = crConst.kEnergyOrbFlightFps ?? 12;
  const orbDissolveTime = crConst.kEnergyOrbDissolveTime ?? 0.24;
  const muzzleLeftFwd = crConst.kEnergySpawnLeftForward ?? 82;
  const muzzleRightFwd = crConst.kEnergySpawnRightForward ?? 86;
  const muzzleHeight = crConst.kEnergySpawnHeight ?? 152;

  const figStance = spConst.stanceFigureHeight ?? 254;
  const figReady = spConst.readyFigureHeight ?? 254;
  const figPunch = spConst.punchFigureHeight ?? 254;
  const figWalk = spConst.walkFigureHeight ?? 254;
  const figRun = spConst.runFigureHeight ?? 254;
  const figJump = spConst.jumpFigureHeight ?? 254;
  const figFall = spConst.fallFigureHeight ?? 254;
  const figGetUp = spConst.getUpFigureHeight ?? 254;
  const figSpecial = spConst.specialFigureHeight ?? 243;
  const figShoot = spConst.energyCastFigureHeight ?? 359;

  const punchFiles = findSequence(workspaceRoot, 'assets/images/hero', 'punch');
  const uppercutFiles = findSequence(workspaceRoot, 'assets/images/hero', 'uppercut');
  const swingFiles = findSequence(workspaceRoot, 'assets/images/hero', 'swing');
  const guardFiles = findSequence(workspaceRoot, 'assets/images/hero', 'guard');
  const counterFiles = findSequence(workspaceRoot, 'assets/images/hero', 'counter');
  const jumpKickFiles = findSequence(workspaceRoot, 'assets/images/hero', 'jump_kick');
  const walkStartFiles = findSequence(workspaceRoot, 'assets/images/hero', 'walk_start');
  const walkFiles = findSequence(workspaceRoot, 'assets/images/hero', 'walk');
  const runFiles = findSequence(workspaceRoot, 'assets/images/hero', 'run');
  const jumpFiles = findSequence(workspaceRoot, 'assets/images/hero', 'jump');
  const fallFiles = findSequence(workspaceRoot, 'assets/images/hero', 'fall');
  const getUpFiles = findSequence(workspaceRoot, 'assets/images/hero', 'getup');
  const specialFiles = findSequence(workspaceRoot, 'assets/images/hero', 'warmup');
  const shootLFiles = findSequence(workspaceRoot, 'assets/images/hero', 'shoot_l');
  const shootRFiles = findSequence(workspaceRoot, 'assets/images/hero', 'shoot_r');

  const orbLaunchFiles = findSequence(workspaceRoot, 'assets/images/fx', 'orb_launch');
  const orbFlyFiles = findSequence(workspaceRoot, 'assets/images/fx', 'orb_fly');
  const orbHitFiles = findSequence(workspaceRoot, 'assets/images/fx', 'orb_hit');

  const walkStartRoles = [
    'Guard Drop Start (S0)',
    'Guard Lowering (S1)',
    'Feet Gathering (S2)',
    'Stride Entry (S3)',
    'First Step Out (S4)',
    'First Weight Roll (S5)',
    'First Push-off (S6)',
    'Loop Entry (S7)',
  ];
  const walkRoles = [
    'Neutral Cross (W0)',
    'L-Step Mid (W1)',
    'L-Heel Strike (W2)',
    'L-Flat Plant (W3)',
    'L-Weight Roll (W4)',
    'L-Push-off (W5)',
    'L-Passing (W6)',
    'R-Heel Strike (W7)',
    'R-Flat Plant (W8)',
    'R-Weight Roll (S5*)',
    'R-Push-off (S6*)',
    'R-Passing (S7*)',
  ];
  const jumpRoles12 = [
    'Guard',
    'Pre-Crouch',
    'Deep Takeoff Crouch',
    'Launch',
    'Rising Leap',
    'Rising Tuck',
    'Apex Tuck',
    'Apex Uncoil',
    'Descent Brace',
    'Touchdown Absorb',
    'Deep Landing Crouch',
    'Landing Rise',
  ];
  const fallRoles = [
    'Hit Recoil (Hurt/Stun)',
    'Recoil Stagger',
    'Airborne Launch',
    'Mid-Air Tumble',
    'Ground Landing',
    'Lying Rest',
  ];
  const getUpRoles = [
    'Lying',
    'Seated',
    'Hand-Plant',
    'Kneeling',
    'Rising',
    'Standing Guard',
  ];
  const shootRoles = [
    'Gather',
    'Charge',
    'Blast (Orb Spawns)',
    'Recoil',
    'Recovery Hold',
  ];

  const punchRoles = [
    'Start Stance',
    'Coil / Load',
    'Aim / Windup',
    'Explosive Drive',
    'Full Impact Extension',
    'Follow-Through',
    'Early Retraction',
    'Late Recovery',
  ];
  const uppercutRoles = [
    'From Right Punch End (punch_05)',
    'Anticipation · Spring Coil',
    'Explosive Mid-Arc Snap Launch',
    'CHIN-HEIGHT IMPACT! (Active Key)',
    'Apex Overshoot & Overlap',
    'Heavy Grounded Settle (→ Swing)',
  ];
  const swingRoles = [
    'From Uppercut End (uppercut_05)',
    'Uppercut→Swing Windup Bridge',
    'Wide Shoulder-Height Windup',
    'Level Horizontal Hook Drive',
    'Full Shoulder-Height Impact',
    'Level Shoulder Follow-Through',
    'Early Retraction',
    'Late Recovery',
  ];
  const guardRoles = [
    'Guard Raise',
    'Active High Guard',
    'Block Impact Brace',
    'Parry-Ready Poise',
  ];
  const counterRoles = [
    'Parry-Ready Flash',
    'Deflect Sweep',
    'Coiled Counter Surge',
    'Full Counter Smash',
    'Counter Guard Recoil',
    'Return to Stance',
  ];
  const jumpKickRoles = [
    'Mid-Air Chamber',
    'Kick Snap Launch',
    'Full Flying Jump Kick',
    'Kick Retract / Descent',
  ];

  const punchDurations = [48, 28, 26, 22, 92, 58, 42, 55];
  const uppercutDurations = [28, 62, 28, 135, 64, 70];
  const swingDurations = [40, 44, 52, 24, 118, 66, 52, 62];
  const counterDurations = [45, 38, 36, 26, 130, 65];
  const jumpKickDurations = [48, 26, 145, 65];

  const defs = [
    // ---- CHARACTER ----
    {
      id: 'combat_poses',
      name: 'Combat Stances',
      shortName: 'Stances (2)',
      category: 'character',
      fps: 2,
      loop: true,
      figureHeight: figStance,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_combat_sprites.py'),
      sourceCode: 'lib/game/sprites.dart',
      description:
        'Canonical Idle / Start Stance (stance.png) and Active Guard pose (ready.png).',
      frames: [
        { file: 'assets/images/hero/stance.png', role: 'Idle / Start Stance', figureHeight: figStance },
        { file: 'assets/images/hero/ready.png', role: 'Active High Guard', figureHeight: figReady },
      ],
    },
    {
      id: 'punch',
      name: 'Combo 1 · Right Punch',
      shortName: `1: R-Punch (${punchFiles.length})`,
      category: 'character',
      fps: 22,
      loop: true,
      figureHeight: figPunch,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_combat_sprites.py'),
      sourceCode: 'lib/game/harbor_brawl_game.dart',
      description: `${punchFiles.length}-frame Combo Hit 1 straight-cross Right Punch with whip-snap impact timing (340x270, figureHeight ${figPunch}).`,
      frames: punchFiles.map((file, i) => ({
        file,
        role: punchRoles[i] || `Punch ${i + 1}`,
        durationMs: punchDurations[i] ?? null,
      })),
    },
    {
      id: 'uppercut',
      name: 'Combo 2 · Left Uppercut',
      shortName: `2: Uppercut (${uppercutFiles.length})`,
      category: 'character',
      fps: 20,
      loop: true,
      figureHeight: figPunch,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_combat_sprites.py'),
      sourceCode: 'lib/game/harbor_brawl_game.dart',
      description: `${uppercutFiles.length}-frame Capcom-structured Combo Hit 2 chin-height Left Uppercut: Spring Coil (62ms) → Explosive Snap (28ms) → Full-Power Chin IMPACT! (135ms) → Apex Overshoot (64ms) → Grounded Settle (70ms).`,
      frames: uppercutFiles.map((file, i) => ({
        file,
        role: uppercutRoles[i] || `Uppercut ${i + 1}`,
        durationMs: uppercutDurations[i] ?? null,
      })),
    },
    {
      id: 'swing',
      name: 'Combo 3 · Right Swing',
      shortName: `3: R-Swing (${swingFiles.length})`,
      category: 'character',
      fps: 18,
      loop: true,
      figureHeight: figPunch,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_combat_sprites.py'),
      sourceCode: 'lib/game/harbor_brawl_game.dart',
      description: `${swingFiles.length}-frame Combo Hit 3 shoulder-height Right Swing starting directly from uppercut_05 with heavy whip-snap timing (340x270, figureHeight ${figPunch}).`,
      frames: swingFiles.map((file, i) => ({
        file,
        role: swingRoles[i] || `Swing ${i + 1}`,
        durationMs: swingDurations[i] ?? null,
      })),
    },
    {
      id: 'combo_full',
      name: 'Full 3-Hit Combo Chain',
      shortName: 'Combo Chain (18)',
      category: 'character',
      fps: 20,
      loop: true,
      figureHeight: figPunch,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_combat_sprites.py'),
      sourceCode: 'lib/game/harbor_brawl_game.dart',
      description:
        'Unbroken 3-hit combo playback with true in-game whip-snap frame holds: Right Punch (00-05) → Left Uppercut (01-05) → Right Swing (01-07).',
      frames: [
        ...punchFiles.slice(0, 6).map((file, i) => ({
          file,
          role: `1·Punch · ${punchRoles[i] || i + 1}`,
          durationMs: punchDurations[i] ?? null,
        })),
        ...uppercutFiles.slice(1, 6).map((file, i) => ({
          file,
          role: `2·Uppercut · ${uppercutRoles[i + 1] || i + 2}`,
          durationMs: uppercutDurations[i + 1] ?? null,
        })),
        ...swingFiles.slice(1).map((file, i) => ({
          file,
          role: `3·Swing · ${swingRoles[i + 1] || i + 2}`,
          durationMs: swingDurations[i + 1] ?? null,
        })),
      ],
    },
    {
      id: 'guard',
      name: 'Blocking / Guard',
      shortName: `Guard (${guardFiles.length})`,
      category: 'character',
      fps: 6,
      loop: true,
      figureHeight: figReady,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_combat_sprites.py'),
      sourceCode: 'lib/game/harbor_brawl_game.dart',
      description: `${guardFiles.length}-frame expressive Blocking / Guard poses: Raise, Active High Guard, Block Impact Brace, and Parry-Ready Flash Poise.`,
      frames: guardFiles.map((file, i) => ({
        file,
        role: guardRoles[i] || `Guard ${i + 1}`,
      })),
    },
    {
      id: 'counter',
      name: 'Parry Counter Strike',
      shortName: `Counter (${counterFiles.length})`,
      category: 'character',
      fps: 18,
      loop: true,
      figureHeight: figPunch,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_combat_sprites.py'),
      sourceCode: 'lib/game/harbor_brawl_game.dart',
      description: `${counterFiles.length}-frame Parry Deflect -> Coiled Surge -> Explosive Counter Power Smash sequence (340x270).`,
      frames: counterFiles.map((file, i) => ({
        file,
        role: counterRoles[i] || `Counter ${i + 1}`,
        durationMs: counterDurations[i] ?? null,
      })),
    },
    {
      id: 'jump_kick',
      name: 'Flying Jump Kick',
      shortName: `Jump Kick (${jumpKickFiles.length})`,
      category: 'character',
      fps: 14,
      loop: true,
      figureHeight: figJump,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_combat_sprites.py'),
      sourceCode: 'lib/game/harbor_brawl_game.dart',
      description: `${jumpKickFiles.length}-frame airborne Flying Jump Kick (Chamber -> Snap -> Full Flying Side Kick -> Retract).`,
      frames: jumpKickFiles.map((file, i) => ({
        file,
        role: jumpKickRoles[i] || `Jump Kick ${i + 1}`,
        durationMs: jumpKickDurations[i] ?? null,
      })),
    },
    {
      id: 'walk_start',
      name: 'Walk Intro',
      shortName: `Walk Intro (${walkStartFiles.length})`,
      category: 'character',
      fps: walkFps,
      loop: false,
      figureHeight: figWalk,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_walk_sprites.py'),
      description: `${walkStartFiles.length}-frame guard-drop intro played before entering the walk loop (${walkFps} FPS).`,
      frames: walkStartFiles.map((file, i) => ({
        file,
        role: walkStartRoles[i] || `Intro ${i + 1}`,
      })),
    },
    {
      id: 'walk',
      name: 'Walk Cycle',
      shortName: `Walk (${walkFiles.length})`,
      category: 'character',
      fps: walkFps,
      loop: true,
      figureHeight: figWalk,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_walk_sprites.py'),
      description: `${walkFiles.length}-frame symmetric brawler walk loop at ${walkFps} FPS (figureHeight ${figWalk}).`,
      frames: walkFiles.map((file, i) => ({
        file,
        role: walkRoles[i] || `Walk ${i + 1}`,
      })),
    },
    {
      id: 'walk_full',
      name: 'Walk Intro + Loop',
      shortName: 'Walk Full',
      category: 'character',
      fps: walkFps,
      loop: true,
      figureHeight: figWalk,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_walk_sprites.py'),
      description: `Combined sequence showing the ${walkStartFiles.length}-frame intro flowing into the ${walkFiles.length}-frame walk loop.`,
      frames: [
        ...walkStartFiles.map((file, i) => ({
          file,
          role: `Intro · ${walkStartRoles[i] || i + 1}`,
        })),
        ...walkFiles.map((file, i) => ({
          file,
          role: `Loop · ${walkRoles[i] || i + 1}`,
        })),
      ],
    },
    {
      id: 'run',
      name: 'Run / Sprint Cycle',
      shortName: `Run (${runFiles.length})`,
      category: 'character',
      fps: runFps,
      loop: true,
      figureHeight: figRun,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_run_sprites.py'),
      description: `${runFiles.length}-frame alternating sprint cycle at ${runFps} FPS (figureHeight ${figRun}).`,
      frames: runFiles.map((file, i) => ({
        file,
        role: `Sprint ${i + 1}/${runFiles.length}`,
      })),
    },
    {
      id: 'jump',
      name: 'Jump Arc',
      shortName: `Jump (${jumpFiles.length})`,
      category: 'character',
      fps: jumpFiles.length >= 10 ? 15 : 7.5,
      loop: true,
      figureHeight: figJump,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_jump_sprites.py'),
      description: `${jumpFiles.length}-pose jump arc normalized to figureHeight ${figJump}.`,
      frames: jumpFiles.map((file, i) => ({
        file,
        role: jumpRoles12[i] || `Jump ${i + 1}`,
      })),
    },
    {
      id: 'fall',
      name: 'Knockdown / Fall',
      shortName: `Fall (${fallFiles.length})`,
      category: 'character',
      fps: Math.max(1, (fallFiles.length - 1) / fallDur),
      loop: true,
      figureHeight: figFall,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_fall_sprites.py'),
      description: `${fallFiles.length}-pose hurt & knockdown sequence (figureHeight ${figFall}). Frames 0-1 drive Hurt/Stunned; frames 1-${fallFiles.length - 1} play over ${fallDur}s.`,
      frames: fallFiles.map((file, i) => ({
        file,
        role: fallRoles[i] || `Fall ${i + 1}`,
      })),
    },
    {
      id: 'getup',
      name: 'Get Up',
      shortName: `Get Up (${getUpFiles.length})`,
      category: 'character',
      fps: Math.max(1, getUpFiles.length / getUpDur),
      loop: true,
      figureHeight: figGetUp,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_getup_sprites.py'),
      description: `${getUpFiles.length}-pose knockdown recovery played over ${getUpDur}s (figureHeight ${figGetUp}).`,
      frames: getUpFiles.map((file, i) => ({
        file,
        role: getUpRoles[i] || `Get Up ${i + 1}`,
      })),
    },
    {
      id: 'special',
      name: 'Flame Flutter (Special)',
      shortName: `Special (${specialFiles.length})`,
      category: 'character',
      fps: Math.max(1, specialFiles.length / specialDur),
      loop: true,
      figureHeight: figSpecial,
      tintGroup: 'character',
      description: `${specialFiles.length}-frame 100%-Rage FLAME FLUTTER vortex animation played over ${specialDur}s (figureHeight ${figSpecial}).`,
      frames: specialFiles.map((file, i) => ({
        file,
        role: `Vortex Pose ${i + 1}`,
      })),
    },
    {
      id: 'shoot_left',
      name: 'Energy Shoot · Left Arm',
      shortName: `Shoot L (${shootLFiles.length})`,
      category: 'character',
      fps: shootFps,
      loop: true,
      figureHeight: figShoot,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_hero_sprites.py'),
      description: `${shootLFiles.length}-frame far/left-arm plasma volley at ${shootFps} FPS (figureHeight ${figShoot}). Orb spawns on frame #3 at forward +${muzzleLeftFwd}, height ${muzzleHeight}.`,
      frames: shootLFiles.map((file, i) => ({
        file,
        role: shootRoles[i] || `Left Arm ${i + 1}`,
        muzzle: i === 2 ? { forward: muzzleLeftFwd, height: muzzleHeight } : null,
      })),
    },
    {
      id: 'shoot_right',
      name: 'Energy Shoot · Right Arm',
      shortName: `Shoot R (${shootRFiles.length})`,
      category: 'character',
      fps: shootFps,
      loop: true,
      figureHeight: figShoot,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_hero_sprites.py'),
      description: `${shootRFiles.length}-frame near/right-arm plasma volley at ${shootFps} FPS (figureHeight ${figShoot}). Orb spawns on frame #3 at forward +${muzzleRightFwd}, height ${muzzleHeight}.`,
      frames: shootRFiles.map((file, i) => ({
        file,
        role: shootRoles[i] || `Right Arm ${i + 1}`,
        muzzle: i === 2 ? { forward: muzzleRightFwd, height: muzzleHeight } : null,
      })),
    },
    {
      id: 'shoot_chain',
      name: 'Energy Shoot · Alternating L→R',
      shortName: 'Shoot Chain',
      category: 'character',
      fps: shootFps,
      loop: true,
      figureHeight: figShoot,
      tintGroup: 'character',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_hero_sprites.py'),
      description: `Full alternating-arm rapid plasma chain (Left Arm → Right Arm) at ${shootFps} FPS.`,
      frames: [
        ...shootLFiles.map((file, i) => ({
          file,
          role: `Left Arm · ${shootRoles[i] || i + 1}`,
          muzzle: i === 2 ? { forward: muzzleLeftFwd, height: muzzleHeight } : null,
        })),
        ...shootRFiles.map((file, i) => ({
          file,
          role: `Right Arm · ${shootRoles[i] || i + 1}`,
          muzzle: i === 2 ? { forward: muzzleRightFwd, height: muzzleHeight } : null,
        })),
      ],
    },
    {
      id: 'idle_dirs',
      name: 'Directional Idles',
      shortName: 'Idle 4-Way',
      category: 'character',
      fps: 2,
      loop: true,
      figureHeight: figWalk,
      tintGroup: 'character',
      description: '4-direction idle sprites (south, east, west, north).',
      frames: [
        { file: 'assets/images/hero/idle_south.png', role: 'Facing South' },
        { file: 'assets/images/hero/idle_east.png', role: 'Facing East' },
        { file: 'assets/images/hero/idle_west.png', role: 'Facing West' },
        { file: 'assets/images/hero/idle_north.png', role: 'Facing North' },
      ],
    },

    // ---- EFFECTS ----
    {
      id: 'orb_launch',
      name: 'Energy Orb · Launch',
      shortName: 'Orb Launch',
      category: 'effects',
      fps: Math.max(1, orbLaunchFiles.length / orbAccelTime),
      loop: true,
      baseHeight: 128,
      figureHeight: 128,
      anchor: { x: 2 / 3, y: 0.5 },
      tintGroup: 'orb',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_energy_orb.py'),
      description: `${orbLaunchFiles.length}-frame acceleration launch phase (${orbAccelTime}s). Core anchored at (2/3, 0.5) of the 192x128 canvas.`,
      frames: orbLaunchFiles.map((file, i) => ({
        file,
        role: `Launch ${i + 1}/${orbLaunchFiles.length}`,
      })),
    },
    {
      id: 'orb_fly',
      name: 'Energy Orb · Flight Loop',
      shortName: 'Orb Flight',
      category: 'effects',
      fps: orbFlightFps,
      loop: true,
      baseHeight: 128,
      figureHeight: 128,
      anchor: { x: 2 / 3, y: 0.5 },
      tintGroup: 'orb',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_energy_orb.py'),
      description: `${orbFlyFiles.length}-frame cruising flight loop at ${orbFlightFps} FPS with long trailing plasma tail.`,
      frames: orbFlyFiles.map((file, i) => ({
        file,
        role: `Flight Loop ${i + 1}/${orbFlyFiles.length}`,
      })),
    },
    {
      id: 'orb_hit',
      name: 'Energy Orb · Hit / Dissolve',
      shortName: 'Orb Hit',
      category: 'effects',
      fps: Math.max(1, orbHitFiles.length / orbDissolveTime),
      loop: true,
      baseHeight: 128,
      figureHeight: 128,
      anchor: { x: 2 / 3, y: 0.5 },
      tintGroup: 'orb',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_energy_orb.py'),
      description: `${orbHitFiles.length}-frame impact dissolve played over ${orbDissolveTime}s at the collision point.`,
      frames: orbHitFiles.map((file, i) => ({
        file,
        role: `Dissolve ${i + 1}/${orbHitFiles.length}`,
      })),
    },
    {
      id: 'orb_full',
      name: 'Energy Orb · Full Lifecycle',
      shortName: 'Orb Full',
      category: 'effects',
      fps: 16,
      loop: true,
      baseHeight: 128,
      figureHeight: 128,
      anchor: { x: 2 / 3, y: 0.5 },
      tintGroup: 'orb',
      buildScript: scriptIfExists(workspaceRoot, 'tool/build_energy_orb.py'),
      description: 'End-to-end orb lifecycle: launch → 2× flight loop → impact dissolve.',
      frames: [
        ...orbLaunchFiles.map((file, i) => ({
          file,
          role: `Launch ${i + 1}/${orbLaunchFiles.length}`,
        })),
        ...orbFlyFiles.map((file, i) => ({ file, role: `Flight Cycle 1 · ${i + 1}` })),
        ...orbFlyFiles.map((file, i) => ({ file, role: `Flight Cycle 2 · ${i + 1}` })),
        ...orbHitFiles.map((file, i) => ({
          file,
          role: `Dissolve ${i + 1}/${orbHitFiles.length}`,
        })),
      ],
    },

    // ---- PICKUPS & UI ----
    {
      id: 'pickups',
      name: 'Street Pickups',
      shortName: 'Pickups (3)',
      category: 'pickups_ui',
      fps: 2,
      loop: true,
      baseHeight: 36,
      figureHeight: 32,
      anchor: { x: 0.5, y: 1.0 },
      description: 'Collectible street items (32x32 native, rendered at 36x36 with colored halo).',
      frames: [
        { file: 'assets/images/pickups/hotdog.png', role: 'Hotdog (+34 HP)' },
        { file: 'assets/images/pickups/tape.png', role: 'Cassette Tape (+600 Score)' },
        { file: 'assets/images/pickups/energy.png', role: 'Energy Drink (+45 Rage & Max Plasma)' },
      ],
    },
    {
      id: 'ui_portraits',
      name: 'HUD Portraits',
      shortName: 'UI Portraits',
      category: 'pickups_ui',
      fps: 1,
      loop: true,
      baseHeight: 190,
      figureHeight: 359,
      anchor: { x: 0.5, y: 1.0 },
      description: 'Title screen hero bust and battle HUD portrait icon.',
      frames: [
        { file: 'assets/images/ui/hero_bust.png', role: 'Title Hero Bust', figureHeight: 359 },
        { file: 'assets/images/ui/hero_face.png', role: 'Battle HUD Face', figureHeight: 96 },
      ],
    },
  ];

  // Auto-discover any extra sprites added in assets/images/hero and assets/images/fx
  const knownFiles = new Set([
    ...defs.flatMap((d) => d.frames.map((f) => f.file)).filter(Boolean),
    'assets/images/hero/windup.png',
    'assets/images/hero/punch.png',
  ]);
  const extraHero = listImagesInDir(workspaceRoot, 'assets/images/hero').filter(
    (f) => !knownFiles.has(f)
  );
  if (extraHero.length > 0) {
    defs.push({
      id: 'hero_extra',
      name: 'Other Hero Sprites',
      shortName: `Extra Hero (${extraHero.length})`,
      category: 'character',
      fps: 8,
      loop: true,
      tintGroup: 'character',
      description: 'Auto-discovered additional sprites inside assets/images/hero/.',
      frames: extraHero.map((file) => ({
        file,
        role: path.basename(file, path.extname(file)),
      })),
    });
  }

  const extraFx = listImagesInDir(workspaceRoot, 'assets/images/fx').filter(
    (f) => !knownFiles.has(f)
  );
  if (extraFx.length > 0) {
    defs.push({
      id: 'fx_extra',
      name: 'Other FX Sprites',
      shortName: `Extra FX (${extraFx.length})`,
      category: 'effects',
      fps: 12,
      loop: true,
      anchor: { x: 0.5, y: 0.5 },
      description: 'Auto-discovered additional sprites inside assets/images/fx/.',
      frames: extraFx.map((file) => ({
        file,
        role: path.basename(file, path.extname(file)),
      })),
    });
  }

  // Raw source sheets
  const rawSheets = [
    ...listImagesInDir(workspaceRoot, 'assets/raw/hero_anim/sheets'),
    ...listImagesInDir(workspaceRoot, 'assets/raw/energy_ball'),
    ...listImagesInDir(workspaceRoot, 'assets/raw/hero_shoot_alt'),
  ];
  if (rawSheets.length > 0) {
    defs.push({
      id: 'raw_sheets',
      name: 'Raw & Contact Sheets',
      shortName: `Sheets (${rawSheets.length})`,
      category: 'raw_sheets',
      fps: 1,
      loop: false,
      anchor: { x: 0.5, y: 0.5 },
      description: 'Source sheets and QA contact sheets under assets/raw/.',
      frames: rawSheets.map((file) => ({
        file,
        role: path.basename(file),
      })),
    });
  }

  // Procedural Canvas VFX from lib/game/vfx.dart (10 scrubbable keyframes each)
  const procSteps = (count) =>
    Array.from({ length: count }, (_, i) => {
      const progress = count <= 1 ? 0 : i / (count - 1);
      return {
        procedural: true,
        progress,
        role: `t = ${Math.round(progress * 100)}%`,
      };
    });

  const proceduralDefs = [
    {
      id: 'vfx_swing_arc',
      name: 'Swing Arc Smear',
      shortName: 'Swing Arc',
      category: 'procedural_vfx',
      fps: 24,
      loop: true,
      procedural: true,
      vfxKind: 'swing_arc',
      sourceCode: 'lib/game/vfx.dart (SwingArcVfx)',
      description: 'Crescent melee swing arc drawn in front of fighters (0.15s life, cyan/gold/flame variants).',
      frames: procSteps(10),
    },
    {
      id: 'vfx_star_burst',
      name: 'Impact Star Burst',
      shortName: 'Star Burst',
      category: 'procedural_vfx',
      fps: 20,
      loop: true,
      procedural: true,
      vfxKind: 'star_burst',
      sourceCode: 'lib/game/vfx.dart (StarBurstVfx)',
      description: '8-spike comic hit flash with glowing halo and white core (0.21s life).',
      frames: procSteps(10),
    },
    {
      id: 'vfx_parry_flash',
      name: 'Parry / Reflect Flash',
      shortName: 'Parry Flash',
      category: 'procedural_vfx',
      fps: 18,
      loop: true,
      procedural: true,
      vfxKind: 'parry_flash',
      sourceCode: 'lib/game/vfx.dart (ParryFlashVfx)',
      description: 'Diamond cross-flare + expanding cyan ring for Perfect Parry & Projectile Reflection (0.32s life).',
      frames: procSteps(10),
    },
    {
      id: 'vfx_flame_motes',
      name: 'Flame Motes / Boss Embers',
      shortName: 'Flame Motes',
      category: 'procedural_vfx',
      fps: 16,
      loop: true,
      procedural: true,
      vfxKind: 'flame_motes',
      sourceCode: 'lib/game/vfx.dart (FlameMoteVfx)',
      description: 'Rising flame particles for FLAME FLUTTER (orange-gold) and Big Malik Overdrive (violet, 0.55s life).',
      frames: procSteps(12),
    },
    {
      id: 'vfx_sparks',
      name: 'Impact Spark Burst',
      shortName: 'Sparks',
      category: 'procedural_vfx',
      fps: 18,
      loop: true,
      procedural: true,
      vfxKind: 'sparks',
      sourceCode: 'lib/game/vfx.dart (SparkVfx)',
      description: 'Ballistic hit sparks with gravity, drag, and motion-streak tails (0.42s life).',
      frames: procSteps(10),
    },
    {
      id: 'vfx_rings',
      name: 'Ground & Air Rings',
      shortName: 'Shock Rings',
      category: 'procedural_vfx',
      fps: 16,
      loop: true,
      procedural: true,
      vfxKind: 'rings',
      sourceCode: 'lib/game/vfx.dart (GroundRingVfx & AirRingVfx)',
      description: 'Perspective-squashed ground shockwave ring (0.45s) + air burst ring (0.30s).',
      frames: procSteps(10),
    },
    {
      id: 'vfx_meteor_bullseye',
      name: 'Boss Meteor Bullseye',
      shortName: 'Meteor Reticle',
      category: 'procedural_vfx',
      fps: 16,
      loop: true,
      procedural: true,
      vfxKind: 'meteor_bullseye',
      sourceCode: 'lib/game/harbor_brawl_game.dart (_drawMeteorBullseye)',
      description: 'Big Malik Phase-2 tracking bullseye warning reticle rendered on the wet asphalt.',
      frames: procSteps(10),
    },
  ];

  const animations = [...defs, ...proceduralDefs]
    .map((d) => buildAnimation(workspaceRoot, d))
    .filter((a) => a.frames.length > 0);

  const bgExists = fs.existsSync(path.join(workspaceRoot, 'assets/images/street_bg.jpg'));
  const stanceExists = fs.existsSync(path.join(workspaceRoot, 'assets/images/hero/stance.png'));

  return {
    project: 'STREET FURY — Harbor Syndicate Edition',
    workspaceRoot: toPosix(workspaceRoot),
    generatedAt: new Date().toISOString(),
    categories: [
      { id: 'character', label: 'Character' },
      { id: 'effects', label: 'Effects' },
      { id: 'pickups_ui', label: 'Pickups & UI' },
      { id: 'raw_sheets', label: 'Raw Sheets' },
      { id: 'procedural_vfx', label: 'Procedural VFX' },
    ],
    referenceAssets: {
      streetBg: bgExists ? 'assets/images/street_bg.jpg' : null,
      stance: stanceExists ? 'assets/images/hero/stance.png' : null,
    },
    tintPresets: TINT_PRESETS,
    issueTags: ISSUE_TAGS,
    animations,
  };
}

/**
 * Safely resolves an asset path inside workspaceRoot/assets and returns a data URL.
 */
export function readAssetDataUrl(workspaceRoot, relPath) {
  const normalized = path.normalize(relPath).replace(/^([/\\])+/, '');
  const fullPath = path.resolve(workspaceRoot, normalized);
  const assetsRoot = path.resolve(workspaceRoot, 'assets');
  if (
    !fullPath.toLowerCase().startsWith(assetsRoot.toLowerCase() + path.sep) &&
    fullPath.toLowerCase() !== assetsRoot.toLowerCase()
  ) {
    throw new Error(`Refusing to read outside assets/: ${relPath}`);
  }
  if (!fs.existsSync(fullPath)) {
    throw new Error(`Asset not found: ${relPath}`);
  }
  const bytes = fs.readFileSync(fullPath);
  const mime = mimeTypeFor(fullPath);
  return {
    file: toPosix(normalized),
    mime,
    bytes: bytes.length,
    dataUrl: `data:${mime};base64,${bytes.toString('base64')}`,
  };
}
