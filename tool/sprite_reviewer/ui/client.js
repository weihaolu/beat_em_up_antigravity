import {
  App,
  applyDocumentTheme,
  applyHostStyleVariables,
} from '@modelcontextprotocol/ext-apps';
import { renderProceduralVfx } from './vfx_renderer.js';

// ---------------------------------------------------------------------------
// Application State
// ---------------------------------------------------------------------------
const state = {
  transport: 'connecting', // 'mcp' | 'http' | 'connecting'
  mcpApp: null,
  hostCaps: {},
  catalog: null,

  categoryId: 'character',
  animationId: 'walk',
  frameIndex: 0,

  // Playback
  playing: true,
  speed: 1.0,
  customFps: null,
  loopMode: 'loop', // 'loop' | 'pingpong' | 'once'
  pingDir: 1,
  lastTickMs: 0,
  accumMs: 0,

  // Viewport & Overlays
  tool: 'inspect', // 'inspect' | 'pin' | 'box'
  zoom: 'fit', // 'fit' | number
  panX: 0,
  panY: 0,
  scaleMode: 'game', // 'game' | 'native'
  backdrop: 'dark', // 'dark' | 'checker' | 'magenta' | 'white' | 'street'
  tintByGroup: {
    character: 'rock',
    orb: 'player_cyan',
  },
  flipH: false,
  onionSkin: false,
  onionOpacity: 0.35,
  showGuides: true,
  showBBox: false,
  showGrid: false,
  stanceGhost: false,
  compareMode: false,
  compareRef: null, // { file, label, figureHeight, width, height }

  // Interaction
  hoverPixel: null, // { x, y, hex, a }
  dragPan: null,
  dragBox: null, // { x0, y0, x1, y1 } in sprite px
  lastFlaggedFilmIdx: null,
  previewModalOpen: false,
  sending: false,
  loadingCount: 0,

  // Feedback queue: Map<frameId, FeedbackEntry>
  feedbackMap: new Map(),
  generalNote: '',

  // Caches
  imageCache: new Map(), // file -> HTMLImageElement
  fileMtimeCache: new Map(), // file -> mtimeMs (for auto-invalidating modified sprites!)
  imageLoading: new Set(),
  analysisCache: new Map(), // file -> { x0, y0, x1, y1, w, h, footCx, headCx, opaqueCount }
  tintCache: new Map(), // `${file}::${tintId}` -> HTMLCanvasElement
};

// Stage geometry snapshot from last draw, used for accurate pixel hit-testing
let lastStageGeom = null;
let stageResizeObserver = null;
let saveDraftTimer = null;
let toastTimer = null;

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------
function esc(str) {
  return String(str ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function showToast(msg, duration = 2600) {
  const el = document.getElementById('toast');
  if (!el) return;
  el.textContent = msg;
  el.classList.add('show');
  if (toastTimer) clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove('show'), duration);
}

function getCurrentAnim() {
  if (!state.catalog) return null;
  return (
    state.catalog.animations.find((a) => a.id === state.animationId) ||
    state.catalog.animations[0] ||
    null
  );
}

function getCurrentFrame() {
  const anim = getCurrentAnim();
  if (!anim || anim.frames.length === 0) return null;
  const idx = Math.max(0, Math.min(state.frameIndex, anim.frames.length - 1));
  return anim.frames[idx];
}

function getActiveTint(anim) {
  if (!anim?.tintGroup || !state.catalog) return null;
  const list = state.catalog.tintPresets?.[anim.tintGroup] || [];
  const chosenId = state.tintByGroup[anim.tintGroup] || list[0]?.id;
  return list.find((t) => t.id === chosenId) || list[0] || null;
}

function getEffectiveFps(anim) {
  const base = state.customFps ?? anim?.fps ?? 12;
  return Math.max(0.5, base * state.speed);
}

function hasWeightedTiming(anim) {
  return Boolean(
    state.customFps == null &&
      anim?.frames?.some((f) => Number.isFinite(f.durationMs) && f.durationMs > 0)
  );
}

function getFrameDurationMs(anim, frameIndex = state.frameIndex) {
  if (state.customFps == null) {
    const f = anim?.frames?.[frameIndex];
    if (f && Number.isFinite(f.durationMs) && f.durationMs > 0) {
      return Math.max(8, f.durationMs / Math.max(0.05, state.speed));
    }
  }
  return 1000 / getEffectiveFps(anim);
}

async function copyTextToClipboard(text) {
  try {
    if (navigator.clipboard && navigator.clipboard.writeText) {
      await navigator.clipboard.writeText(text);
      return true;
    }
  } catch {
    // Fallback below
  }
  try {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    const ok = document.execCommand('copy');
    document.body.removeChild(ta);
    return ok;
  } catch {
    return false;
  }
}

// ---------------------------------------------------------------------------
// Transport Layer (MCP App + Standalone HTTP Fallback)
// ---------------------------------------------------------------------------
async function callBackend(toolName, args = {}) {
  if (state.transport === 'mcp' && state.mcpApp) {
    const result = await state.mcpApp.callServerTool({
      name: toolName,
      arguments: args,
    });
    if (result?.isError) {
      const msg = result.content?.[0]?.text || `Tool ${toolName} failed`;
      throw new Error(msg);
    }
    if (result?.structuredContent) return result.structuredContent;
    const text = result?.content?.[0]?.text;
    return text ? JSON.parse(text) : {};
  }

  // Standalone HTTP mode
  if (toolName === 'get_sprite_catalog') {
    const r = await fetch('/api/catalog');
    return r.json();
  }
  if (toolName === 'load_review_feedback') {
    const r = await fetch('/api/feedback');
    return r.json();
  }
  if (toolName === 'save_review_feedback') {
    const r = await fetch('/api/feedback', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(args),
    });
    return r.json();
  }
  if (toolName === 'clear_review_feedback') {
    const r = await fetch('/api/feedback', { method: 'DELETE' });
    return r.json();
  }
  throw new Error(`Unsupported HTTP tool: ${toolName}`);
}

async function initTransport() {
  const isFramed = window.parent && window.parent !== window;

  if (isFramed) {
    const app = new App({ name: 'StreetFurySpriteReviewer', version: '1.0.0' }, {});
    let initialCatalogFromHost = null;

    app.ontoolinput = ({ arguments: args }) => {
      if (args?.animationId) state.animationId = args.animationId;
      if (args?.categoryId) state.categoryId = args.categoryId;
      if (typeof args?.frameIndex === 'number') state.frameIndex = args.frameIndex;
    };

    app.ontoolresult = (result) => {
      const sc = result?.structuredContent;
      if (sc?.catalog) {
        initialCatalogFromHost = sc.catalog;
        applyCatalog(sc.catalog, sc.initialSelection);
      }
      if (sc?.feedback) {
        applyLoadedFeedback(sc.feedback);
      }
      if (state.catalog) {
        renderShell();
      }
    };

    app.onhostcontextchanged = (ctx) => {
      if (ctx?.theme) applyDocumentTheme(ctx.theme);
      if (ctx?.styles?.variables) applyHostStyleVariables(ctx.styles.variables);
      drawStage();
    };

    try {
      await Promise.race([
        app.connect(),
        new Promise((_, reject) =>
          setTimeout(() => reject(new Error('MCP host handshake timed out')), 2500)
        ),
      ]);
      state.mcpApp = app;
      state.transport = 'mcp';
      state.hostCaps = app.getHostCapabilities() || {};
      const ctx = app.getHostContext();
      if (ctx?.theme) applyDocumentTheme(ctx.theme);
      if (ctx?.styles?.variables) applyHostStyleVariables(ctx.styles.variables);

      // Give ontoolresult a short beat to deliver initial catalog, otherwise fetch directly.
      await new Promise((r) => setTimeout(r, 150));
      if (!initialCatalogFromHost && !state.catalog) {
        const res = await callBackend('get_sprite_catalog', {});
        if (res?.catalog) applyCatalog(res.catalog);
        if (res?.feedback) applyLoadedFeedback(res.feedback);
      }
      renderShell();
      return;
    } catch (err) {
      console.warn('Falling back to HTTP standalone mode:', err?.message);
    }
  }

  // Standalone browser mode
  state.transport = 'http';
  try {
    const [catRes, fbRes] = await Promise.all([
      callBackend('get_sprite_catalog'),
      callBackend('load_review_feedback'),
    ]);
    if (catRes?.catalog) applyCatalog(catRes.catalog);
    if (fbRes?.feedback) applyLoadedFeedback(fbRes.feedback);
    renderShell();
  } catch (err) {
    document.getElementById('app').innerHTML = `<div style="padding:24px;color:#fb7185">
      <h3>Unable to load Sprite Reviewer data</h3>
      <p>${esc(err?.message || err)}</p>
    </div>`;
  }
}

function applyCatalog(catalog, initialSelection = null) {
  // Auto-evict any sprite whose file modification time changed on disk
  for (const anim of catalog?.animations || []) {
    for (const f of anim.frames || []) {
      if (!f.file || !f.mtimeMs) continue;
      const prev = state.fileMtimeCache.get(f.file);
      if (prev !== undefined && prev !== f.mtimeMs) {
        state.imageCache.delete(f.file);
        state.analysisCache.delete(f.file);
        for (const key of [...state.tintCache.keys()]) {
          if (key.startsWith(`${f.file}::`)) state.tintCache.delete(key);
        }
      }
      state.fileMtimeCache.set(f.file, f.mtimeMs);
    }
  }
  state.catalog = catalog;
  if (initialSelection?.animationId) {
    const found = catalog.animations.find((a) => a.id === initialSelection.animationId);
    if (found) {
      state.animationId = found.id;
      state.categoryId = found.category;
    }
  } else if (initialSelection?.categoryId) {
    const firstInCat = catalog.animations.find(
      (a) => a.category === initialSelection.categoryId
    );
    if (firstInCat) {
      state.categoryId = firstInCat.category;
      state.animationId = firstInCat.id;
    }
  } else {
    const existing = catalog.animations.find((a) => a.id === state.animationId);
    if (!existing && catalog.animations.length > 0) {
      state.animationId = catalog.animations[0].id;
      state.categoryId = catalog.animations[0].category;
    }
  }
  if (typeof initialSelection?.frameIndex === 'number') {
    state.frameIndex = initialSelection.frameIndex;
  }
  preloadActiveAnimation();
}

function applyLoadedFeedback(feedback) {
  if (!feedback) return;
  state.generalNote = feedback.generalNote || '';
  state.feedbackMap.clear();
  if (Array.isArray(feedback.items)) {
    for (const item of feedback.items) {
      if (!item?.id) continue;
      state.feedbackMap.set(item.id, {
        ...item,
        tags: Array.isArray(item.tags) ? [...item.tags] : [],
        annotations: Array.isArray(item.annotations) ? [...item.annotations] : [],
        note: item.note || '',
      });
    }
  }
}

// ---------------------------------------------------------------------------
// Image Loading, Pixel Analysis & Exact 4x5 Matrix Tinting
// ---------------------------------------------------------------------------
function loadImageFromSrc(file, src) {
  return new Promise((resolve) => {
    const img = new Image();
    img.onload = () => {
      state.imageCache.set(file, img);
      analyzeImage(file, img);
      resolve(img);
    };
    img.onerror = () => resolve(null);
    img.src = src;
  });
}

function analyzeImage(file, img) {
  try {
    const c = document.createElement('canvas');
    c.width = img.naturalWidth;
    c.height = img.naturalHeight;
    const ctx = c.getContext('2d', { willReadFrequently: true });
    ctx.drawImage(img, 0, 0);
    const data = ctx.getImageData(0, 0, c.width, c.height).data;
    let x0 = c.width;
    let y0 = c.height;
    let x1 = -1;
    let y1 = -1;
    let opaqueCount = 0;

    for (let y = 0; y < c.height; y++) {
      for (let x = 0; x < c.width; x++) {
        const a = data[(y * c.width + x) * 4 + 3];
        if (a > 12) {
          opaqueCount++;
          if (x < x0) x0 = x;
          if (x > x1) x1 = x;
          if (y < y0) y0 = y;
          if (y > y1) y1 = y;
        }
      }
    }

    if (opaqueCount === 0) {
      state.analysisCache.set(file, {
        x0: 0, y0: 0, x1: 0, y1: 0, w: 0, h: 0, footCx: c.width / 2, headCx: c.width / 2, opaqueCount: 0,
      });
      return;
    }

    // Foot center (bottom 12% of opaque figure)
    const h = y1 - y0 + 1;
    const footMinY = y1 - Math.max(4, Math.round(h * 0.08));
    let fx0 = c.width;
    let fx1 = -1;
    const headMaxY = y0 + Math.max(4, Math.round(h * 0.18));
    let hxSum = 0;
    let hxN = 0;

    for (let y = y0; y <= y1; y++) {
      for (let x = x0; x <= x1; x++) {
        const a = data[(y * c.width + x) * 4 + 3];
        if (a > 12) {
          if (y >= footMinY) {
            if (x < fx0) fx0 = x;
            if (x > fx1) fx1 = x;
          }
          if (y <= headMaxY) {
            hxSum += x;
            hxN++;
          }
        }
      }
    }

    state.analysisCache.set(file, {
      x0,
      y0,
      x1,
      y1,
      w: x1 - x0 + 1,
      h,
      footCx: fx1 >= fx0 ? Math.round(((fx0 + fx1) / 2) * 10) / 10 : Math.round(((x0 + x1) / 2) * 10) / 10,
      headCx: hxN > 0 ? Math.round((hxSum / hxN) * 10) / 10 : Math.round(((x0 + x1) / 2) * 10) / 10,
      opaqueCount,
      pixels: data,
      imgW: c.width,
      imgH: c.height,
    });
  } catch {
    // Ignore canvas read failure
  }
}

function getTintedDrawable(file, img, tint) {
  if (!img || !tint || !tint.matrix) return img;
  const key = `${file}::${tint.id}`;
  const cached = state.tintCache.get(key);
  if (cached) return cached;

  const c = document.createElement('canvas');
  c.width = img.naturalWidth;
  c.height = img.naturalHeight;
  const ctx = c.getContext('2d', { willReadFrequently: true });
  ctx.drawImage(img, 0, 0);
  const imgData = ctx.getImageData(0, 0, c.width, c.height);
  const d = imgData.data;
  const m = tint.matrix;

  for (let i = 0; i < d.length; i += 4) {
    if (d[i + 3] === 0) continue;
    const r = d[i];
    const g = d[i + 1];
    const b = d[i + 2];
    const a = d[i + 3];
    d[i] = Math.max(0, Math.min(255, Math.round(m[0] * r + m[1] * g + m[2] * b + m[3] * a + m[4])));
    d[i + 1] = Math.max(0, Math.min(255, Math.round(m[5] * r + m[6] * g + m[7] * b + m[8] * a + m[9])));
    d[i + 2] = Math.max(0, Math.min(255, Math.round(m[10] * r + m[11] * g + m[12] * b + m[13] * a + m[14])));
    d[i + 3] = Math.max(0, Math.min(255, Math.round(m[15] * r + m[16] * g + m[17] * b + m[18] * a + m[19])));
  }

  ctx.putImageData(imgData, 0, 0);
  state.tintCache.set(key, c);
  return c;
}

async function ensureFilesLoaded(files) {
  const unique = [...new Set(files.filter((f) => f && !state.imageCache.has(f) && !state.imageLoading.has(f)))];
  if (unique.length === 0) return;

  unique.forEach((f) => state.imageLoading.add(f));
  state.loadingCount += unique.length;
  updateLoadingBanner();

  try {
    if (state.transport === 'http') {
      const bust = Date.now();
      await Promise.all(
        unique.map((file) =>
          loadImageFromSrc(file, `/asset?file=${encodeURIComponent(file)}&v=${bust}`)
        )
      );
    } else if (state.transport === 'mcp') {
      // Estimate file sizes from catalog so every batch stays safely below 450 KB raw (~600 KB base64)
      const sizeLookup = new Map();
      for (const anim of state.catalog?.animations || []) {
        for (const f of anim.frames) {
          if (f.file && f.bytes) sizeLookup.set(f.file, f.bytes);
        }
      }

      const batches = [];
      let cur = [];
      let curBytes = 0;
      for (const file of unique) {
        const est = sizeLookup.get(file) || 120000;
        if (cur.length > 0 && (curBytes + est > 380000 || cur.length >= 8)) {
          batches.push(cur);
          cur = [];
          curBytes = 0;
        }
        cur.push(file);
        curBytes += est;
      }
      if (cur.length > 0) batches.push(cur);

      // Run up to 3 batches concurrently (well below the 24 in-flight MCP limit)
      let cursor = 0;
      const worker = async () => {
        while (cursor < batches.length) {
          const batch = batches[cursor++];
          try {
            const res = await callBackend('get_sprite_images', { files: batch });
            const images = res?.images || {};
            await Promise.all(
              Object.entries(images).map(([file, dataUrl]) =>
                loadImageFromSrc(file, dataUrl)
              )
            );
            refreshFilmstripThumbnails();
            drawStage();
          } catch (err) {
            console.error('Batch sprite load failed:', err);
          }
        }
      };
      await Promise.all([worker(), worker(), worker()]);
    }
  } finally {
    unique.forEach((f) => state.imageLoading.delete(f));
    state.loadingCount = Math.max(0, state.loadingCount - unique.length);
    updateLoadingBanner();
    refreshFilmstripThumbnails();
    updateMetricsReadout();
    drawStage();
  }
}

function preloadActiveAnimation() {
  const anim = getCurrentAnim();
  if (!anim) return;
  const files = anim.frames.filter((f) => !f.procedural).map((f) => f.file);
  if (state.stanceGhost && state.catalog?.referenceAssets?.stance) {
    files.push(state.catalog.referenceAssets.stance);
  }
  if (state.backdrop === 'street' && state.catalog?.referenceAssets?.streetBg) {
    files.push(state.catalog.referenceAssets.streetBg);
  }
  if (state.compareMode && state.compareRef?.file) {
    files.push(state.compareRef.file);
  }
  ensureFilesLoaded(files);
}

// ---------------------------------------------------------------------------
// Feedback Queue & Draft Persistence
// ---------------------------------------------------------------------------
function ensureFeedbackEntry(anim, frame) {
  let entry = state.feedbackMap.get(frame.id);
  if (!entry) {
    const tint = getActiveTint(anim);
    entry = {
      id: frame.id,
      animationId: anim.id,
      animationName: anim.name,
      category: anim.category,
      frameIndex: frame.frameIndex,
      frameNumber: frame.frameNumber,
      totalFrames: frame.totalFrames,
      file: frame.file,
      filename: frame.filename,
      role: frame.role,
      width: frame.width,
      height: frame.height,
      buildScript: anim.buildScript || null,
      tint: tint?.id || null,
      procedural: Boolean(frame.procedural),
      vfxKind: frame.vfxKind || null,
      progress: frame.progress ?? null,
      tags: [],
      annotations: [],
      note: '',
    };
    state.feedbackMap.set(frame.id, entry);
  }
  return entry;
}

function toggleFrameFlag(anim, frame, forceState = null) {
  const exists = state.feedbackMap.has(frame.id);
  const next = forceState === null ? !exists : forceState;
  if (next && !exists) {
    ensureFeedbackEntry(anim, frame);
  } else if (!next && exists) {
    state.feedbackMap.delete(frame.id);
  }
  scheduleDraftSave();
  renderAnimStrip();
  renderFilmstrip();
  renderFeedbackPanel();
  updateTransportButtons();
  drawStage();
}

function scheduleDraftSave() {
  if (saveDraftTimer) clearTimeout(saveDraftTimer);
  saveDraftTimer = setTimeout(() => {
    persistFeedback(false).catch(() => {});
  }, 550);
}

function buildFeedbackPayload(includeSnapshots = false) {
  const items = [];
  for (const entry of state.feedbackMap.values()) {
    const out = { ...entry };
    if (includeSnapshots) {
      out.annotatedDataUrl = renderAnnotatedSnapshot(entry);
    }
    items.push(out);
  }
  return {
    generalNote: state.generalNote,
    items,
  };
}

async function persistFeedback(includeSnapshots = false) {
  const payload = buildFeedbackPayload(includeSnapshots);
  return callBackend('save_review_feedback', payload);
}

function buildClientMarkdownPreview() {
  const lines = ['## Sprite Review Feedback (STREET FURY)', ''];
  if (state.generalNote.trim()) {
    lines.push(`**Overall note:** ${state.generalNote.trim()}`, '');
  }
  const items = [...state.feedbackMap.values()];
  if (items.length === 0) {
    lines.push('_No frames flagged yet. Click "Flag Frame" or pin/box a spot on the sprite._');
    return lines.join('\n');
  }
  lines.push(`**Flagged frames (${items.length}):**`, '');
  items.forEach((item, idx) => {
    const dims = item.width && item.height ? ` · ${item.width}×${item.height}px` : '';
    const role = item.role ? ` · _${item.role}_` : '';
    lines.push(
      `### ${idx + 1}. ${item.animationName} — Frame #${item.frameNumber}/${item.totalFrames} (0-based index \`${item.frameIndex}\`)${role}`
    );
    lines.push(`- **Asset:** \`${item.file}\`${dims}`);
    if (item.buildScript) lines.push(`- **Build script:** \`${item.buildScript}\``);
    if (item.tags?.length) {
      lines.push(`- **Issues:** ${item.tags.map((t) => `\`${t}\``).join(', ')}`);
    }
    if (item.annotations?.length) {
      const desc = item.annotations.map((ann, aIdx) =>
        ann.type === 'pin'
          ? `Pin #${aIdx + 1} at sprite px \`(${ann.x}, ${ann.y})\`${ann.label ? ` ("${ann.label}")` : ''}`
          : `Box #${aIdx + 1} at sprite px \`(${ann.x}, ${ann.y})\` size \`${ann.w}×${ann.h}px\`${ann.label ? ` ("${ann.label}")` : ''}`
      );
      lines.push(`- **Marked regions:** ${desc.join('; ')}`);
    }
    lines.push(`- **Feedback:** ${item.note?.trim() || '_(flagged for inspection)_'}`);
    lines.push('');
  });
  lines.push(
    'Please inspect the flagged frame(s) (and any annotated snapshots saved in `.sprite-review/annotated/`) and fix the described issues.'
  );
  return lines.join('\n');
}

/**
 * Generates a high-contrast annotated PNG (nearest-neighbor upscaled so Antigravity
 * can visually inspect the exact circled/pinned pixels via read_file).
 */
function renderAnnotatedSnapshot(entry) {
  try {
    const headerH = 38;
    const pad = 20;
    let srcW = entry.width || 320;
    let srcH = entry.height || 240;
    let drawable = null;

    if (!entry.procedural) {
      const img = state.imageCache.get(entry.file);
      if (!img) return null;
      srcW = img.naturalWidth;
      srcH = img.naturalHeight;
      const anim = state.catalog?.animations.find((a) => a.id === entry.animationId);
      const tintList = anim?.tintGroup ? state.catalog?.tintPresets?.[anim.tintGroup] : null;
      const tint = tintList?.find((t) => t.id === entry.tint) || null;
      drawable = getTintedDrawable(entry.file, img, tint);
    }

    const scale = Math.max(1, Math.min(8, Math.ceil(520 / Math.max(srcW, srcH))));
    const drawW = srcW * scale;
    const drawH = srcH * scale;
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(520, drawW + pad * 2);
    canvas.height = headerH + drawH + pad * 2;
    const ctx = canvas.getContext('2d');

    // Background + subtle checkerboard behind sprite
    ctx.fillStyle = '#0f131d';
    ctx.fillRect(0, 0, canvas.width, canvas.height);

    // Header banner
    ctx.fillStyle = '#182032';
    ctx.fillRect(0, 0, canvas.width, headerH);
    ctx.fillStyle = '#38bdf8';
    ctx.font = 'bold 14px ui-monospace, Consolas, monospace';
    ctx.fillText(
      `${entry.animationName} · Frame #${entry.frameNumber}/${entry.totalFrames} (idx ${entry.frameIndex})`,
      12,
      16
    );
    ctx.fillStyle = '#cbd5e1';
    ctx.font = '12px ui-monospace, Consolas, monospace';
    ctx.fillText(`${entry.file}  (${srcW}x${srcH}px · ${scale}x)`, 12, 32);

    const ox = Math.floor((canvas.width - drawW) / 2);
    const oy = headerH + pad;

    // Checkerboard inside sprite frame
    const cell = 12;
    for (let y = 0; y < drawH; y += cell) {
      for (let x = 0; x < drawW; x += cell) {
        ctx.fillStyle = ((x / cell + y / cell) & 1) === 0 ? '#171d2c' : '#20283d';
        ctx.fillRect(ox + x, oy + y, Math.min(cell, drawW - x), Math.min(cell, drawH - y));
      }
    }

    ctx.imageSmoothingEnabled = false;
    if (entry.procedural) {
      ctx.save();
      ctx.translate(ox, oy);
      ctx.scale(scale, scale);
      renderProceduralVfx(ctx, entry.vfxKind, entry.progress ?? 0, srcW, srcH, {});
      ctx.restore();
    } else if (drawable) {
      ctx.drawImage(drawable, ox, oy, drawW, drawH);
    }

    // Frame outline
    ctx.strokeStyle = 'rgba(255,255,255,0.25)';
    ctx.lineWidth = 1;
    ctx.strokeRect(ox - 0.5, oy - 0.5, drawW + 1, drawH + 1);

    // Draw annotations
    const anns = entry.annotations || [];
    anns.forEach((ann, idx) => {
      const labelNum = `#${idx + 1}`;
      if (ann.type === 'pin') {
        const px = ox + (ann.x + 0.5) * scale;
        const py = oy + (ann.y + 0.5) * scale;
        ctx.strokeStyle = '#ffffff';
        ctx.lineWidth = 4;
        ctx.beginPath();
        ctx.arc(px, py, 10, 0, Math.PI * 2);
        ctx.stroke();

        ctx.strokeStyle = '#f43f5e';
        ctx.lineWidth = 2.5;
        ctx.beginPath();
        ctx.arc(px, py, 10, 0, Math.PI * 2);
        ctx.stroke();

        ctx.fillStyle = '#f43f5e';
        ctx.beginPath();
        ctx.arc(px, py, 3.5, 0, Math.PI * 2);
        ctx.fill();

        const tag = ann.label ? `${labelNum} ${ann.label}` : `${labelNum} (${ann.x},${ann.y})`;
        ctx.font = 'bold 12px ui-monospace, Consolas, monospace';
        const tw = ctx.measureText(tag).width + 10;
        const bx = Math.min(canvas.width - tw - 4, px + 14);
        const by = Math.max(headerH + 4, py - 10);
        ctx.fillStyle = 'rgba(225, 29, 72, 0.94)';
        ctx.fillRect(bx, by, tw, 20);
        ctx.fillStyle = '#ffffff';
        ctx.fillText(tag, bx + 5, by + 14);
      } else if (ann.type === 'box') {
        const rx = ox + ann.x * scale;
        const ry = oy + ann.y * scale;
        const rw = Math.max(scale, ann.w * scale);
        const rh = Math.max(scale, ann.h * scale);

        ctx.fillStyle = 'rgba(251, 191, 36, 0.16)';
        ctx.fillRect(rx, ry, rw, rh);
        ctx.strokeStyle = '#0f172a';
        ctx.lineWidth = 4;
        ctx.strokeRect(rx, ry, rw, rh);
        ctx.strokeStyle = '#fbbf24';
        ctx.lineWidth = 2.2;
        ctx.strokeRect(rx, ry, rw, rh);

        const tag = ann.label ? `${labelNum} ${ann.label}` : `${labelNum} ${ann.w}x${ann.h}`;
        ctx.font = 'bold 12px ui-monospace, Consolas, monospace';
        const tw = ctx.measureText(tag).width + 10;
        const ty = Math.max(headerH + 4, ry - 22);
        ctx.fillStyle = '#fbbf24';
        ctx.fillRect(rx, ty, tw, 20);
        ctx.fillStyle = '#0f172a';
        ctx.fillText(tag, rx + 5, ty + 14);
      }
    });

    return canvas.toDataURL('image/png');
  } catch (err) {
    console.warn('Snapshot render skipped:', err);
    return null;
  }
}

// ---------------------------------------------------------------------------
// Direct Antigravity Actions
// ---------------------------------------------------------------------------
async function ensureFlaggedFilesLoaded() {
  const needed = [...state.feedbackMap.values()]
    .filter((e) => !e.procedural && e.file)
    .map((e) => e.file);
  if (needed.length > 0) {
    await ensureFilesLoaded(needed);
  }
}

async function handleSendToAntigravity() {
  if (state.sending) return;
  if (state.feedbackMap.size === 0 && !state.generalNote.trim()) {
    showToast('Flag at least one frame or enter a note first.');
    return;
  }
  state.sending = true;
  renderFeedbackFooter();
  try {
    await ensureFlaggedFilesLoaded();
    const saved = await persistFeedback(true);
    const md = saved.markdown || buildClientMarkdownPreview();

    if (state.transport === 'mcp' && state.mcpApp && state.hostCaps?.message) {
      const res = await state.mcpApp.sendMessage({
        role: 'user',
        content: [{ type: 'text', text: md }],
      });
      if (res?.isError) {
        showToast('Host declined sending message — copied prompt to clipboard instead.', 3600);
        await copyTextToClipboard(md);
      } else {
        showToast(
          `Sent ${saved.itemCount} flagged frame(s) directly to Antigravity!`,
          3200
        );
      }
    } else {
      await copyTextToClipboard(md);
      showToast('Saved to .sprite-review/ & copied feedback prompt!');
    }
  } catch (err) {
    showToast(`Send failed: ${err?.message || err}`, 3600);
  } finally {
    state.sending = false;
    renderFeedbackFooter();
  }
}

async function handleAttachToChat() {
  if (state.sending) return;
  if (state.feedbackMap.size === 0 && !state.generalNote.trim()) {
    showToast('Flag at least one frame first to attach context.');
    return;
  }
  state.sending = true;
  renderFeedbackFooter();
  try {
    await ensureFlaggedFilesLoaded();
    const saved = await persistFeedback(true);
    const md = saved.markdown || buildClientMarkdownPreview();
    if (state.transport === 'mcp' && state.mcpApp && state.hostCaps?.updateModelContext) {
      const items = [...state.feedbackMap.values()];
      const label =
        items.length === 1
          ? `Sprite: ${items[0].filename} (#${items[0].frameNumber})`
          : `Sprite Review (${items.length} frames)`;
      const desc = items.map((i) => `${i.animationName} #${i.frameNumber}`).join(', ');
      await state.mcpApp.updateModelContext({
        content: [
          {
            type: 'text',
            text: md,
            _meta: {
              'com.google.antigravity/ui': {
                label,
                description: desc,
              },
            },
          },
        ],
      });
      showToast(`Attached "${label}" to your next Antigravity message!`, 3200);
    }
  } catch (err) {
    showToast(`Attach failed: ${err?.message || err}`, 3600);
  } finally {
    state.sending = false;
    renderFeedbackFooter();
  }
}

async function handleCopyPrompt() {
  if (state.feedbackMap.size === 0 && !state.generalNote.trim()) {
    // Even with empty queue, copy the currently viewed frame identifier!
    const anim = getCurrentAnim();
    const frame = getCurrentFrame();
    if (anim && frame) {
      const line = `${anim.name} — Frame #${frame.frameNumber}/${frame.totalFrames} (0-based index \`${frame.frameIndex}\`) · \`${frame.file}\``;
      await copyTextToClipboard(line);
      showToast('Copied current frame reference to clipboard!');
    }
    return;
  }
  try {
    await ensureFlaggedFilesLoaded();
    const saved = await persistFeedback(true);
    const md = saved.markdown || buildClientMarkdownPreview();
    const ok = await copyTextToClipboard(md);
    showToast(
      ok
        ? `Copied feedback for ${saved.itemCount} frame(s) & saved to .sprite-review/`
        : 'Saved to .sprite-review/latest_feedback.md (clipboard unavailable)'
    );
  } catch (err) {
    showToast(`Error: ${err?.message || err}`, 3200);
  }
}

async function handleReloadSprites() {
  state.imageCache.clear();
  state.analysisCache.clear();
  state.tintCache.clear();
  try {
    const res = await callBackend('get_sprite_catalog', {});
    if (res?.catalog) {
      state.catalog = res.catalog;
      renderShell();
      preloadActiveAnimation();
      showToast('Reloaded all sprites fresh from disk!');
    }
  } catch (err) {
    showToast(`Reload failed: ${err?.message || err}`);
  }
}

// ---------------------------------------------------------------------------
// Canvas Stage Rendering
// ---------------------------------------------------------------------------
function getFrameDrawScale(anim, frame, tint) {
  if (state.scaleMode === 'native' || frame.procedural) {
    return 1.0;
  }
  const fh = frame.figureHeight || anim.figureHeight;
  if (!fh) return 1.0;
  const baseH = anim.baseHeight || 190;
  const tintSize = tint?.size || 1.0;
  return (baseH * tintSize) / fh;
}

function drawBackdrop(ctx, w, h, groundY) {
  if (state.backdrop === 'white') {
    ctx.fillStyle = '#f8fafc';
    ctx.fillRect(0, 0, w, h);
    return;
  }
  if (state.backdrop === 'magenta') {
    ctx.fillStyle = '#ff00ff';
    ctx.fillRect(0, 0, w, h);
    return;
  }
  if (state.backdrop === 'checker') {
    const cell = 14;
    for (let y = 0; y < h; y += cell) {
      for (let x = 0; x < w; x += cell) {
        ctx.fillStyle = (((x / cell) | 0) + ((y / cell) | 0)) % 2 === 0 ? '#1e2433' : '#2a3245';
        ctx.fillRect(x, y, cell, cell);
      }
    }
    return;
  }
  if (state.backdrop === 'street' && state.catalog?.referenceAssets?.streetBg) {
    const bg = state.imageCache.get(state.catalog.referenceAssets.streetBg);
    if (bg) {
      const scale = Math.max(w / bg.naturalWidth, h / bg.naturalHeight);
      const dw = bg.naturalWidth * scale;
      const dh = bg.naturalHeight * scale;
      ctx.imageSmoothingEnabled = true;
      ctx.drawImage(bg, (w - dw) / 2, h - dh, dw, dh);
      ctx.fillStyle = 'rgba(8, 10, 18, 0.28)';
      ctx.fillRect(0, 0, w, h);
      return;
    }
  }
  // Default 'dark' studio backdrop with subtle asphalt plane
  const grad = ctx.createLinearGradient(0, 0, 0, h);
  grad.addColorStop(0, '#0d111a');
  grad.addColorStop(0.75, '#131926');
  grad.addColorStop(1, '#182032');
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, w, h);

  if (groundY < h) {
    ctx.fillStyle = 'rgba(56, 189, 248, 0.04)';
    ctx.fillRect(0, groundY, w, h - groundY);
  }
}

function drawTintedOnion(ctx, img, dx, dy, dw, dh, colorHex, alpha, flipH) {
  const off = document.createElement('canvas');
  off.width = img.naturalWidth;
  off.height = img.naturalHeight;
  const octx = off.getContext('2d');
  octx.drawImage(img, 0, 0);
  octx.globalCompositeOperation = 'source-atop';
  octx.fillStyle = colorHex;
  octx.fillRect(0, 0, off.width, off.height);

  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.imageSmoothingEnabled = false;
  if (flipH) {
    ctx.translate(dx + dw, dy);
    ctx.scale(-1, 1);
    ctx.drawImage(off, 0, 0, dw, dh);
  } else {
    ctx.drawImage(off, dx, dy, dw, dh);
  }
  ctx.restore();
}

function computeZoomFactor(viewW, viewH, logicalW, logicalH) {
  if (typeof state.zoom === 'number') return state.zoom;
  const pad = 64;
  const fit = Math.min((viewW - pad) / Math.max(1, logicalW), (viewH - pad) / Math.max(1, logicalH));
  return Math.max(0.25, Math.min(6, fit));
}

function drawSingleSprite(ctx, anim, frame, anchorScreenX, anchorScreenY, zoom, tint, options = {}) {
  const baseScale = getFrameDrawScale(anim, frame, tint);
  const totalScale = baseScale * zoom;
  const anchor = frame.anchor || anim.anchor || { x: 0.5, y: 1.0 };

  let srcW = frame.width || 256;
  let srcH = frame.height || 256;
  let drawable = null;

  if (!frame.procedural) {
    const img = state.imageCache.get(frame.file);
    if (img) {
      srcW = img.naturalWidth;
      srcH = img.naturalHeight;
      drawable = getTintedDrawable(frame.file, img, tint);
    }
  }

  const drawW = srcW * totalScale;
  const drawH = srcH * totalScale;
  const ax = state.flipH ? 1 - anchor.x : anchor.x;
  const dx = anchorScreenX - drawW * ax;
  const dy = anchorScreenY - drawH * anchor.y;

  ctx.save();
  ctx.imageSmoothingEnabled = false;
  if (options.alpha !== undefined) ctx.globalAlpha = options.alpha;

  if (frame.procedural) {
    ctx.translate(dx, dy);
    ctx.scale(totalScale, totalScale);
    renderProceduralVfx(ctx, frame.vfxKind, frame.progress ?? 0, srcW, srcH, {
      flipH: state.flipH,
    });
  } else if (drawable) {
    if (state.flipH) {
      ctx.translate(dx + drawW, dy);
      ctx.scale(-1, 1);
      ctx.drawImage(drawable, 0, 0, drawW, drawH);
    } else {
      ctx.drawImage(drawable, dx, dy, drawW, drawH);
    }
  } else {
    ctx.strokeStyle = 'rgba(255,255,255,0.2)';
    ctx.setLineDash([4, 4]);
    ctx.strokeRect(dx, dy, drawW, drawH);
  }
  ctx.restore();

  return { dx, dy, drawW, drawH, srcW, srcH, totalScale, baseScale, anchor };
}

function drawStage() {
  const canvas = document.getElementById('stageCanvas');
  if (!canvas) return;
  const rect = canvas.getBoundingClientRect();
  if (rect.width < 10 || rect.height < 10) return;

  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const targetW = Math.round(rect.width * dpr);
  const targetH = Math.round(rect.height * dpr);
  if (canvas.width !== targetW || canvas.height !== targetH) {
    canvas.width = targetW;
    canvas.height = targetH;
  }

  const ctx = canvas.getContext('2d');
  ctx.save();
  ctx.scale(dpr, dpr);
  const w = rect.width;
  const h = rect.height;

  const anim = getCurrentAnim();
  const frame = getCurrentFrame();
  if (!anim || !frame) {
    drawBackdrop(ctx, w, h, h * 0.78);
    ctx.restore();
    return;
  }

  const tint = getActiveTint(anim);
  const baseScale = getFrameDrawScale(anim, frame, tint);
  const logicalW = (frame.width || 256) * baseScale;
  const logicalH = (frame.height || 256) * baseScale;
  const effectiveW = state.compareMode ? logicalW * 2.15 : logicalW;
  const zoom = computeZoomFactor(w, h, effectiveW, logicalH);

  const anchor = frame.anchor || anim.anchor || { x: 0.5, y: 1.0 };
  const isGroundAnchored = anchor.y >= 0.95;

  const baseAnchorY = isGroundAnchored ? h * 0.8 + state.panY : h * 0.5 + state.panY;
  const centerX = state.compareMode ? w * 0.68 + state.panX : w * 0.5 + state.panX;
  const refCenterX = w * 0.30 + state.panX;

  drawBackdrop(ctx, w, h, baseAnchorY);

  // Reference comparison panel (left side when Compare is ON)
  if (state.compareMode) {
    const refObj = getCompareReference(anim);
    if (refObj) {
      ctx.save();
      ctx.strokeStyle = 'rgba(255,255,255,0.12)';
      ctx.setLineDash([4, 4]);
      ctx.beginPath();
      ctx.moveTo(w * 0.49, 0);
      ctx.lineTo(w * 0.49, h);
      ctx.stroke();
      ctx.restore();

      const refFrame = {
        file: refObj.file,
        width: refObj.width || 360,
        height: refObj.height || 408,
        figureHeight: refObj.figureHeight || 359,
        anchor: refObj.anchor || anchor,
        procedural: false,
      };
      drawSingleSprite(ctx, anim, refFrame, refCenterX, baseAnchorY, zoom, tint);

      ctx.fillStyle = 'rgba(11, 14, 22, 0.82)';
      ctx.fillRect(10, 44, 155, 22);
      ctx.fillStyle = '#fbbf24';
      ctx.font = 'bold 11px ui-monospace, Consolas, monospace';
      ctx.fillText(`REF: ${refObj.label}`, 16, 59);
    }
  }

  // Alignment Guides (behind sprite)
  if (state.showGuides) {
    ctx.save();
    if (isGroundAnchored) {
      // Ground baseline (gold)
      ctx.strokeStyle = 'rgba(251, 191, 36, 0.62)';
      ctx.lineWidth = 1;
      ctx.setLineDash([6, 4]);
      ctx.beginPath();
      ctx.moveTo(0, baseAnchorY + 0.5);
      ctx.lineTo(w, baseAnchorY + 0.5);
      ctx.stroke();

      // 190px normalized head height line (cyan) for characters
      if (anim.category === 'character') {
        const tintSize = tint?.size || 1.0;
        const headLineH =
          state.scaleMode === 'game'
            ? (anim.baseHeight || 190) * tintSize * zoom
            : (frame.figureHeight || anim.figureHeight || 254) * zoom;
        const headY = baseAnchorY - headLineH;
        ctx.strokeStyle = 'rgba(56, 189, 248, 0.55)';
        ctx.beginPath();
        ctx.moveTo(0, headY + 0.5);
        ctx.lineTo(w, headY + 0.5);
        ctx.stroke();
        ctx.setLineDash([]);
        ctx.fillStyle = 'rgba(56, 189, 248, 0.85)';
        ctx.font = '10px ui-monospace, Consolas, monospace';
        ctx.fillText(
          state.scaleMode === 'game' ? `${Math.round(190 * tintSize)}px head` : `${frame.figureHeight || anim.figureHeight}px figH`,
          8,
          Math.max(54, headY - 4)
        );
      }
    } else {
      // Horizontal anchor line
      ctx.strokeStyle = 'rgba(251, 191, 36, 0.45)';
      ctx.lineWidth = 1;
      ctx.setLineDash([5, 4]);
      ctx.beginPath();
      ctx.moveTo(0, baseAnchorY + 0.5);
      ctx.lineTo(w, baseAnchorY + 0.5);
      ctx.stroke();
    }

    // Vertical anchor axis
    ctx.strokeStyle = 'rgba(255, 255, 255, 0.2)';
    ctx.setLineDash([4, 4]);
    ctx.beginPath();
    ctx.moveTo(centerX + 0.5, 0);
    ctx.lineTo(centerX + 0.5, h);
    ctx.stroke();
    ctx.restore();
  }

  // Stance Ghost Overlay (exact 190px game scale reference)
  if (
    state.stanceGhost &&
    anim.category === 'character' &&
    state.catalog?.referenceAssets?.stance
  ) {
    const stanceFile = state.catalog.referenceAssets.stance;
    const stanceImg = state.imageCache.get(stanceFile);
    const stanceAnim = state.catalog.animations.find((a) => a.id === 'combat_poses');
    const stanceMeta = stanceAnim?.frames?.find((f) => f.file === stanceFile);
    if (stanceImg) {
      const stanceFrame = {
        file: stanceFile,
        width: stanceImg.naturalWidth,
        height: stanceImg.naturalHeight,
        figureHeight: stanceMeta?.figureHeight || stanceAnim?.figureHeight || 254,
        anchor: { x: 0.5, y: 1.0 },
      };
      drawSingleSprite(ctx, anim, stanceFrame, centerX, baseAnchorY, zoom, null, {
        alpha: 0.26,
      });
    }
  }

  // Onion Skin (Prev = Crimson, Next = Cyan)
  if (state.onionSkin && !frame.procedural && anim.frames.length > 1) {
    const prevIdx = (state.frameIndex - 1 + anim.frames.length) % anim.frames.length;
    const nextIdx = (state.frameIndex + 1) % anim.frames.length;
    const drawGhost = (idx, colorHex) => {
      const gf = anim.frames[idx];
      const gImg = state.imageCache.get(gf.file);
      if (!gImg) return;
      const gScale = getFrameDrawScale(anim, gf, tint) * zoom;
      const gw = gImg.naturalWidth * gScale;
      const gh = gImg.naturalHeight * gScale;
      const ga = gf.anchor || anim.anchor || { x: 0.5, y: 1.0 };
      const gax = state.flipH ? 1 - ga.x : ga.x;
      drawTintedOnion(
        ctx,
        gImg,
        centerX - gw * gax,
        baseAnchorY - gh * ga.y,
        gw,
        gh,
        colorHex,
        state.onionOpacity,
        state.flipH
      );
    };
    drawGhost(prevIdx, '#f43f5e');
    drawGhost(nextIdx, '#38bdf8');
  }

  // Main Frame
  const geom = drawSingleSprite(ctx, anim, frame, centerX, baseAnchorY, zoom, tint);
  lastStageGeom = { ...geom, zoom, anim, frame, centerX, baseAnchorY };

  // Pixel Grid (when zoomed in enough that 1 source pixel >= 3.5 screen px)
  if (state.showGrid && geom.totalScale >= 3.5) {
    ctx.save();
    ctx.strokeStyle = 'rgba(255, 255, 255, 0.08)';
    ctx.lineWidth = 1;
    ctx.beginPath();
    for (let x = 0; x <= geom.srcW; x++) {
      const sx = Math.round(geom.dx + x * geom.totalScale) + 0.5;
      ctx.moveTo(sx, geom.dy);
      ctx.lineTo(sx, geom.dy + geom.drawH);
    }
    for (let y = 0; y <= geom.srcH; y++) {
      const sy = Math.round(geom.dy + y * geom.totalScale) + 0.5;
      ctx.moveTo(geom.dx, sy);
      ctx.lineTo(geom.dx + geom.drawW, sy);
    }
    ctx.stroke();
    ctx.restore();
  }

  // Opaque Bounding Box Overlay
  if (state.showBBox && !frame.procedural) {
    const info = state.analysisCache.get(frame.file);
    if (info && info.opaqueCount > 0) {
      const bx0 = state.flipH ? geom.srcW - 1 - info.x1 : info.x0;
      const rx = geom.dx + bx0 * geom.totalScale;
      const ry = geom.dy + info.y0 * geom.totalScale;
      const rw = info.w * geom.totalScale;
      const rh = info.h * geom.totalScale;
      ctx.save();
      ctx.strokeStyle = '#e879f9';
      ctx.lineWidth = 1.5;
      ctx.setLineDash([4, 3]);
      ctx.strokeRect(rx, ry, rw, rh);
      ctx.restore();
    }
  }

  // Shoot Muzzle Spawn Reticle (exact world offset from combat_rules.dart)
  if (state.showGuides && frame.muzzle) {
    const dir = state.flipH ? -1 : 1;
    const scaleToWorld =
      state.scaleMode === 'game'
        ? (tint?.size || 1.0) * zoom
        : ((frame.figureHeight || 359) / 190) * zoom;
    const mx = centerX + dir * frame.muzzle.forward * scaleToWorld;
    const my = baseAnchorY - frame.muzzle.height * scaleToWorld;
    ctx.save();
    ctx.strokeStyle = '#22d3ee';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(mx, my, 9, 0, Math.PI * 2);
    ctx.moveTo(mx - 14, my);
    ctx.lineTo(mx + 14, my);
    ctx.moveTo(mx, my - 14);
    ctx.lineTo(mx, my + 14);
    ctx.stroke();
    ctx.fillStyle = '#22d3ee';
    ctx.font = 'bold 10px ui-monospace, Consolas, monospace';
    ctx.fillText('ORB SPAWN', mx + 12, my - 6);
    ctx.restore();
  }

  // Anchor Crosshair Dot (Orb Core (2/3, 0.5) or Ground Anchor)
  if (state.showGuides) {
    ctx.save();
    ctx.fillStyle = '#fbbf24';
    ctx.strokeStyle = '#0f172a';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(centerX, baseAnchorY, 4, 0, Math.PI * 2);
    ctx.fill();
    ctx.stroke();
    ctx.restore();
  }

  // Existing Pin / Box Annotations on this frame
  const fb = state.feedbackMap.get(frame.id);
  const anns = fb?.annotations || [];
  anns.forEach((ann, idx) => drawAnnotationOverlay(ctx, geom, ann, idx + 1));

  // In-progress drag box
  if (state.dragBox) {
    const b = normalizeBox(state.dragBox);
    drawAnnotationOverlay(
      ctx,
      geom,
      { type: 'box', x: b.x, y: b.y, w: b.w, h: b.h, label: `${b.w}×${b.h}` },
      anns.length + 1,
      true
    );
  }

  // Update Zoom readout chip
  const zoomChip = document.getElementById('zoomChip');
  if (zoomChip) {
    zoomChip.textContent = `${Math.round(zoom * 100)}%`;
  }

  ctx.restore();
}

function drawAnnotationOverlay(ctx, geom, ann, num, preview = false) {
  ctx.save();
  if (ann.type === 'pin') {
    const sx = state.flipH ? geom.srcW - 1 - ann.x : ann.x;
    const px = geom.dx + (sx + 0.5) * geom.totalScale;
    const py = geom.dy + (ann.y + 0.5) * geom.totalScale;

    ctx.strokeStyle = '#0f172a';
    ctx.lineWidth = 4;
    ctx.beginPath();
    ctx.arc(px, py, 8, 0, Math.PI * 2);
    ctx.stroke();

    ctx.strokeStyle = '#f43f5e';
    ctx.lineWidth = 2.2;
    ctx.beginPath();
    ctx.arc(px, py, 8, 0, Math.PI * 2);
    ctx.stroke();

    ctx.fillStyle = '#f43f5e';
    ctx.beginPath();
    ctx.arc(px, py, 3, 0, Math.PI * 2);
    ctx.fill();

    const text = ann.label ? `#${num} ${ann.label}` : `#${num}`;
    ctx.font = 'bold 11px ui-monospace, Consolas, monospace';
    const tw = ctx.measureText(text).width + 8;
    ctx.fillStyle = 'rgba(225, 29, 72, 0.92)';
    ctx.fillRect(px + 10, py - 10, tw, 18);
    ctx.fillStyle = '#ffffff';
    ctx.fillText(text, px + 14, py + 3);
  } else if (ann.type === 'box') {
    const x0 = state.flipH ? geom.srcW - (ann.x + ann.w) : ann.x;
    const rx = geom.dx + x0 * geom.totalScale;
    const ry = geom.dy + ann.y * geom.totalScale;
    const rw = Math.max(2, ann.w * geom.totalScale);
    const rh = Math.max(2, ann.h * geom.totalScale);

    ctx.fillStyle = preview ? 'rgba(56, 189, 248, 0.18)' : 'rgba(251, 191, 36, 0.16)';
    ctx.fillRect(rx, ry, rw, rh);
    ctx.strokeStyle = '#0f172a';
    ctx.lineWidth = 3.5;
    ctx.strokeRect(rx, ry, rw, rh);
    ctx.strokeStyle = preview ? '#38bdf8' : '#fbbf24';
    ctx.lineWidth = 1.8;
    if (preview) ctx.setLineDash([4, 3]);
    ctx.strokeRect(rx, ry, rw, rh);
    ctx.setLineDash([]);

    const text = ann.label ? `#${num} ${ann.label}` : `#${num}`;
    ctx.font = 'bold 11px ui-monospace, Consolas, monospace';
    const tw = ctx.measureText(text).width + 8;
    ctx.fillStyle = preview ? '#38bdf8' : '#fbbf24';
    ctx.fillRect(rx, Math.max(4, ry - 18), tw, 17);
    ctx.fillStyle = '#0f172a';
    ctx.fillText(text, rx + 4, Math.max(16, ry - 5));
  }
  ctx.restore();
}

function normalizeBox(b) {
  const x = Math.min(b.x0, b.x1);
  const y = Math.min(b.y0, b.y1);
  const w = Math.max(1, Math.abs(b.x1 - b.x0) + 1);
  const h = Math.max(1, Math.abs(b.y1 - b.y0) + 1);
  return { x, y, w, h };
}

function getCompareReference(anim) {
  if (state.compareRef) return state.compareRef;
  if (anim.category === 'character' && state.catalog?.referenceAssets?.stance) {
    const stanceFile = state.catalog.referenceAssets.stance;
    const stanceAnim = state.catalog.animations.find((a) => a.id === 'combat_poses');
    const stanceMeta = stanceAnim?.frames?.find((f) => f.file === stanceFile);
    return {
      file: stanceFile,
      label: 'stance.png',
      figureHeight: stanceMeta?.figureHeight || stanceAnim?.figureHeight || 254,
      width: stanceMeta?.width || 340,
      height: stanceMeta?.height || 270,
      anchor: { x: 0.5, y: 1.0 },
    };
  }
  const first = anim.frames[0];
  if (first && !first.procedural) {
    return {
      file: first.file,
      label: first.filename,
      figureHeight: first.figureHeight || anim.figureHeight,
      width: first.width,
      height: first.height,
      anchor: first.anchor || anim.anchor,
    };
  }
  return null;
}

function screenToSpritePixel(clientX, clientY) {
  const canvas = document.getElementById('stageCanvas');
  if (!canvas || !lastStageGeom) return null;
  const rect = canvas.getBoundingClientRect();
  const sx = clientX - rect.left;
  const sy = clientY - rect.top;
  const g = lastStageGeom;
  const rawX = Math.floor((sx - g.dx) / g.totalScale);
  const rawY = Math.floor((sy - g.dy) / g.totalScale);
  const x = state.flipH ? g.srcW - 1 - rawX : rawX;
  const y = rawY;
  const inside = x >= 0 && x < g.srcW && y >= 0 && y < g.srcH;
  return {
    x: Math.max(0, Math.min(g.srcW - 1, x)),
    y: Math.max(0, Math.min(g.srcH - 1, y)),
    inside,
  };
}

// ---------------------------------------------------------------------------
// Animation Loop
// ---------------------------------------------------------------------------
function startLoop() {
  const step = (now) => {
    if (!state.lastTickMs) state.lastTickMs = now;
    const dt = Math.min(100, now - state.lastTickMs);
    state.lastTickMs = now;

    const anim = getCurrentAnim();
    if (state.playing && anim && anim.frames.length > 1) {
      state.accumMs += dt;
      let guard = 0;
      while (state.playing && guard < 8) {
        const frameMs = getFrameDurationMs(anim, state.frameIndex);
        if (state.accumMs < frameMs) break;
        state.accumMs -= frameMs;
        advanceFrame(1, true);
        guard += 1;
      }
      if (guard >= 8) state.accumMs = 0;
    }
    requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
}

function advanceFrame(delta, fromPlayback = false) {
  const anim = getCurrentAnim();
  if (!anim || anim.frames.length === 0) return;
  const n = anim.frames.length;

  let next = state.frameIndex;
  if (fromPlayback && state.loopMode === 'pingpong' && n > 1) {
    next = state.frameIndex + state.pingDir * delta;
    if (next >= n - 1) {
      next = n - 1;
      state.pingDir = -1;
    } else if (next <= 0) {
      next = 0;
      state.pingDir = 1;
    }
  } else if (fromPlayback && state.loopMode === 'once') {
    next = state.frameIndex + delta;
    if (next >= n - 1) {
      next = n - 1;
      state.playing = false;
      updateTransportButtons();
    }
  } else {
    next = ((state.frameIndex + delta) % n + n) % n;
  }

  if (next !== state.frameIndex) {
    state.frameIndex = next;
    updateStageHud();
    highlightActiveFilmstripCard();
    updateMetricsReadout();
    updateTransportButtons();
    drawStage();
  }
}

function selectFrame(index, pause = true) {
  const anim = getCurrentAnim();
  if (!anim || anim.frames.length === 0) return;
  state.frameIndex = Math.max(0, Math.min(index, anim.frames.length - 1));
  if (pause) state.playing = false;
  state.accumMs = 0;
  updateStageHud();
  highlightActiveFilmstripCard();
  updateMetricsReadout();
  updateTransportButtons();
  highlightCurrentQueueCard();
  drawStage();
}

function selectCategory(catId) {
  state.categoryId = catId;
  const anims = (state.catalog?.animations || []).filter((a) => a.category === catId);
  if (anims.length > 0 && !anims.some((a) => a.id === state.animationId)) {
    state.animationId = anims[0].id;
    state.frameIndex = 0;
    state.customFps = null;
    state.panX = 0;
    state.panY = 0;
  }
  preloadActiveAnimation();
  renderShell();
}

function selectAnimation(animId, frameIndex = 0, pause = false) {
  const anim = state.catalog?.animations.find((a) => a.id === animId);
  if (!anim) return;
  state.categoryId = anim.category;
  state.animationId = anim.id;
  state.frameIndex = Math.max(0, Math.min(frameIndex, anim.frames.length - 1));
  state.customFps = null;
  state.accumMs = 0;
  state.panX = 0;
  state.panY = 0;
  if (pause) state.playing = false;
  preloadActiveAnimation();
  renderShell();
}

// ---------------------------------------------------------------------------
// DOM Rendering
// ---------------------------------------------------------------------------
function renderShell() {
  const root = document.getElementById('app');
  if (!root || !state.catalog) return;

  const anim = getCurrentAnim();
  const isConnected = state.transport === 'mcp' && Boolean(state.hostCaps?.message);
  const statusClass =
    state.transport === 'mcp'
      ? isConnected
        ? 'connected'
        : 'global'
      : 'standalone';
  const statusText =
    state.transport === 'mcp'
      ? isConnected
        ? 'Antigravity Connected'
        : 'Sidebar View (Copy / Save)'
      : 'Standalone Browser';

  root.innerHTML = `
    <header class="topbar">
      <div class="brand-group">
        <div class="brand-title"><span class="brand-dot"></span>STREET FURY · Sprite Reviewer</div>
        <span class="status-pill ${statusClass}">● ${statusText}</span>
      </div>
      <div class="topbar-actions">
        <button id="btnReload" title="Reload sprites fresh from disk">↻ Reload</button>
        <button id="btnPreviewPrompt" title="Preview formatted Markdown prompt">Prompt Preview</button>
      </div>
    </header>

    <nav class="category-tabs" id="categoryTabs"></nav>
    <div class="anim-strip" id="animStrip"></div>

    <main class="workspace">
      <section class="stage-column">
        <div class="stage-toolbar" id="stageToolbar"></div>

        <div class="viewport-wrap" id="viewportWrap">
          <canvas id="stageCanvas"></canvas>
          <div class="hud-badge" id="stageHud"></div>
          <div class="hud-bottom-left" id="pixelHud">Hover sprite for px coords</div>
          <div class="hud-bottom-right">
            <span class="hud-chip" id="zoomChip">100%</span>
          </div>
          <div class="loading-banner hidden" id="loadingBanner">Loading sprites…</div>
        </div>

        <div class="transport-bar" id="transportBar"></div>
        <div class="filmstrip-wrap" id="filmstrip"></div>
      </section>

      <aside class="feedback-column">
        <div class="panel-header">
          <div class="panel-title" id="queueTitle">Feedback Queue (0)</div>
          <button class="ghost" id="btnClearQueue" title="Clear all flagged frames">Clear All</button>
        </div>
        <div class="panel-scroll" id="feedbackScroll"></div>
        <div class="panel-footer" id="feedbackFooter"></div>
      </aside>
    </main>

    <div class="modal-backdrop hidden" id="previewModal">
      <div class="modal-card">
        <div class="modal-head">
          <span>Formatted Feedback Prompt</span>
          <button id="btnCloseModal">Close</button>
        </div>
        <div class="modal-body">
          <pre class="prompt-preview" id="promptPreviewText"></pre>
        </div>
      </div>
    </div>
  `;

  document.getElementById('btnReload').onclick = handleReloadSprites;
  document.getElementById('btnPreviewPrompt').onclick = openPreviewModal;
  document.getElementById('btnCloseModal').onclick = closePreviewModal;
  document.getElementById('previewModal').onclick = (e) => {
    if (e.target.id === 'previewModal') closePreviewModal();
  };
  document.getElementById('btnClearQueue').onclick = async () => {
    state.feedbackMap.clear();
    state.generalNote = '';
    await callBackend('clear_review_feedback').catch(() => {});
    renderAnimStrip();
    renderFilmstrip();
    renderFeedbackPanel();
    updateTransportButtons();
    drawStage();
    showToast('Cleared feedback queue.');
  };

  renderCategoryTabs();
  renderAnimStrip();
  renderStageToolbar();
  updateStageHud();
  renderTransportBar();
  renderFilmstrip();
  renderFeedbackPanel();
  renderFeedbackFooter();
  attachCanvasEvents();
  updateLoadingBanner();

  if (anim) {
    requestAnimationFrame(() => drawStage());
  }
}

function renderCategoryTabs() {
  const el = document.getElementById('categoryTabs');
  if (!el || !state.catalog) return;
  el.innerHTML = state.catalog.categories
    .map((cat) => {
      const flaggedInCat = [...state.feedbackMap.values()].filter(
        (f) => f.category === cat.id
      ).length;
      const badge =
        flaggedInCat > 0 ? `<span class="pill-flag-count">${flaggedInCat}</span>` : '';
      return `<button class="cat-tab ${cat.id === state.categoryId ? 'active' : ''}" data-cat="${cat.id}">${esc(cat.label)}${badge}</button>`;
    })
    .join('');

  el.querySelectorAll('.cat-tab').forEach((btn) => {
    btn.onclick = () => selectCategory(btn.dataset.cat);
  });
}

function renderAnimStrip() {
  const el = document.getElementById('animStrip');
  if (!el || !state.catalog) return;
  const list = state.catalog.animations.filter((a) => a.category === state.categoryId);
  el.innerHTML = list
    .map((a) => {
      const flagged = [...state.feedbackMap.values()].filter(
        (f) => f.animationId === a.id
      ).length;
      const fBadge =
        flagged > 0 ? `<span class="pill-flag-count">⚑ ${flagged}</span>` : '';
      return `<button class="anim-pill ${a.id === state.animationId ? 'active' : ''}" data-anim="${a.id}">
        <span>${esc(a.shortName)}</span>
        <span class="pill-count">${a.frames.length}</span>
        ${fBadge}
      </button>`;
    })
    .join('');

  el.querySelectorAll('.anim-pill').forEach((btn) => {
    btn.onclick = () => selectAnimation(btn.dataset.anim, 0, false);
  });
  renderCategoryTabs();
}

function renderStageToolbar() {
  const el = document.getElementById('stageToolbar');
  if (!el) return;
  const anim = getCurrentAnim();
  const tintList = anim?.tintGroup ? state.catalog?.tintPresets?.[anim.tintGroup] || [] : [];
  const activeTint = getActiveTint(anim);

  el.innerHTML = `
    <div class="tool-group">
      <button class="${state.tool === 'inspect' ? 'active' : ''}" data-tool="inspect" title="Inspect pixels & drag to pan (1)">Inspect</button>
      <button class="${state.tool === 'pin' ? 'active' : ''}" data-tool="pin" title="Click sprite to drop numbered pin marker (2)">+ Pin</button>
      <button class="${state.tool === 'box' ? 'active' : ''}" data-tool="box" title="Drag rectangle to highlight region (3)">□ Box</button>
      <span class="divider"></span>
      <select id="selScale" title="Render scale mode">
        <option value="game" ${state.scaleMode === 'game' ? 'selected' : ''}>Game Scale (190px)</option>
        <option value="native" ${state.scaleMode === 'native' ? 'selected' : ''}>Native 1:1 px</option>
      </select>
      <select id="selZoom" title="Viewport zoom">
        <option value="fit" ${state.zoom === 'fit' ? 'selected' : ''}>Fit</option>
        ${[1, 2, 3, 4, 6, 8]
          .map((z) => `<option value="${z}" ${state.zoom === z ? 'selected' : ''}>${z}×</option>`)
          .join('')}
      </select>
      <select id="selBackdrop" title="Backdrop">
        <option value="dark" ${state.backdrop === 'dark' ? 'selected' : ''}>Dark Studio</option>
        <option value="checker" ${state.backdrop === 'checker' ? 'selected' : ''}>Checkerboard</option>
        <option value="magenta" ${state.backdrop === 'magenta' ? 'selected' : ''}>Magenta Fringe Check</option>
        <option value="white" ${state.backdrop === 'white' ? 'selected' : ''}>White</option>
        <option value="street" ${state.backdrop === 'street' ? 'selected' : ''}>Harbor Street BG</option>
      </select>
      ${
        tintList.length > 0
          ? `<select id="selTint" title="In-game color matrix tint">
              ${tintList
                .map(
                  (t) =>
                    `<option value="${t.id}" ${activeTint?.id === t.id ? 'selected' : ''}>${esc(t.label)}</option>`
                )
                .join('')}
            </select>`
          : ''
      }
    </div>
    <div class="tool-group">
      <button class="${state.onionSkin ? 'active' : ''}" id="btnOnion" title="Onion skin prev/next frames (O)">Onion</button>
      ${
        state.onionSkin
          ? `<input type="range" id="rngOnion" class="onion-slider" min="0.1" max="0.7" step="0.05" value="${state.onionOpacity}" title="Onion opacity" />`
          : ''
      }
      <button class="${state.showGuides ? 'active' : ''}" id="btnGuides" title="Ground, 190px head, anchor & muzzle guides (G)">Guides</button>
      <button class="${state.showBBox ? 'active' : ''}" id="btnBBox" title="Opaque pixel bounding box">BBox</button>
      <button class="${state.showGrid ? 'active' : ''}" id="btnGrid" title="Pixel grid at 4x+ zoom">Grid</button>
      ${
        anim?.category === 'character'
          ? `<button class="${state.stanceGhost ? 'active' : ''}" id="btnStanceGhost" title="Overlay stance.png at exact 190px height">Stance Ghost</button>`
          : ''
      }
      <button class="${state.compareMode ? 'active' : ''}" id="btnCompare" title="Side-by-side compare against reference frame">Compare</button>
      <button class="${state.flipH ? 'active' : ''}" id="btnFlip" title="Flip horizontal (H)">⇄ Flip</button>
    </div>
  `;

  el.querySelectorAll('[data-tool]').forEach((btn) => {
    btn.onclick = () => setTool(btn.dataset.tool);
  });
  document.getElementById('selScale').onchange = (e) => {
    state.scaleMode = e.target.value;
    drawStage();
  };
  document.getElementById('selZoom').onchange = (e) => {
    state.zoom = e.target.value === 'fit' ? 'fit' : Number(e.target.value);
    state.panX = 0;
    state.panY = 0;
    drawStage();
  };
  document.getElementById('selBackdrop').onchange = (e) => {
    state.backdrop = e.target.value;
    if (state.backdrop === 'street' && state.catalog?.referenceAssets?.streetBg) {
      ensureFilesLoaded([state.catalog.referenceAssets.streetBg]);
    }
    drawStage();
  };
  const selTint = document.getElementById('selTint');
  if (selTint && anim?.tintGroup) {
    selTint.onchange = (e) => {
      state.tintByGroup[anim.tintGroup] = e.target.value;
      drawStage();
    };
  }
  document.getElementById('btnOnion').onclick = () => {
    state.onionSkin = !state.onionSkin;
    renderStageToolbar();
    drawStage();
  };
  const rngOnion = document.getElementById('rngOnion');
  if (rngOnion) {
    rngOnion.oninput = (e) => {
      state.onionOpacity = Number(e.target.value);
      drawStage();
    };
  }
  document.getElementById('btnGuides').onclick = () => {
    state.showGuides = !state.showGuides;
    renderStageToolbar();
    drawStage();
  };
  document.getElementById('btnBBox').onclick = () => {
    state.showBBox = !state.showBBox;
    renderStageToolbar();
    drawStage();
  };
  document.getElementById('btnGrid').onclick = () => {
    state.showGrid = !state.showGrid;
    renderStageToolbar();
    drawStage();
  };
  const btnStance = document.getElementById('btnStanceGhost');
  if (btnStance) {
    btnStance.onclick = () => {
      state.stanceGhost = !state.stanceGhost;
      if (state.stanceGhost && state.catalog?.referenceAssets?.stance) {
        ensureFilesLoaded([state.catalog.referenceAssets.stance]);
      }
      renderStageToolbar();
      drawStage();
    };
  }
  document.getElementById('btnCompare').onclick = () => {
    state.compareMode = !state.compareMode;
    if (state.compareMode) {
      const ref = getCompareReference(anim);
      if (ref?.file) ensureFilesLoaded([ref.file]);
    }
    renderStageToolbar();
    drawStage();
  };
  document.getElementById('btnFlip').onclick = () => {
    state.flipH = !state.flipH;
    renderStageToolbar();
    drawStage();
  };

  syncCanvasCursor();
}

function setTool(toolName) {
  state.tool = toolName;
  if (toolName !== 'inspect') state.playing = false;
  renderStageToolbar();
  updateTransportButtons();
  syncCanvasCursor();
}

function syncCanvasCursor() {
  const canvas = document.getElementById('stageCanvas');
  if (!canvas) return;
  canvas.classList.remove('tool-pin', 'tool-box', 'dragging');
  if (state.tool === 'pin') canvas.classList.add('tool-pin');
  if (state.tool === 'box') canvas.classList.add('tool-box');
}

function updateStageHud() {
  const el = document.getElementById('stageHud');
  const anim = getCurrentAnim();
  const frame = getCurrentFrame();
  if (!el || !anim || !frame) return;

  el.innerHTML = `
    <span class="hud-frame-num">#${frame.frameNumber}/${frame.totalFrames} (idx ${frame.frameIndex})</span>
    <span class="hud-file" title="${esc(frame.file)}">${esc(frame.filename)}</span>
    <span class="hud-role">${esc(frame.role)}</span>
    <button class="ghost" id="btnCopyFrameRef" style="padding:2px 6px;font-size:11px;color:#93c5fd" title="Copy exact frame reference">Copy ID</button>
    <button class="ghost" id="btnSetCompareRef" style="padding:2px 6px;font-size:11px;color:#fbbf24" title="Pin this frame as Compare reference">Set Ref</button>
  `;

  document.getElementById('btnCopyFrameRef').onclick = async () => {
    const ref = `${anim.name} — Frame #${frame.frameNumber}/${frame.totalFrames} (0-based index \`${frame.frameIndex}\`) · \`${frame.file}\``;
    await copyTextToClipboard(ref);
    showToast(`Copied: ${frame.filename} (#${frame.frameNumber})`);
  };
  document.getElementById('btnSetCompareRef').onclick = () => {
    if (frame.procedural) {
      showToast('Compare ref works on sprite frames.');
      return;
    }
    state.compareRef = {
      file: frame.file,
      label: `${frame.filename} (#${frame.frameNumber})`,
      figureHeight: frame.figureHeight || anim.figureHeight,
      width: frame.width,
      height: frame.height,
      anchor: frame.anchor || anim.anchor,
    };
    state.compareMode = true;
    renderStageToolbar();
    drawStage();
    showToast(`Pinned ${frame.filename} as Compare reference.`);
  };
}

function renderTransportBar() {
  const el = document.getElementById('transportBar');
  if (!el) return;
  const anim = getCurrentAnim();
  const speeds = [0.1, 0.25, 0.5, 1, 1.5, 2];

  el.innerHTML = `
    <div class="tool-group">
      <button id="btnFirst" title="First frame">|◀</button>
      <button id="btnPrev" title="Previous frame (← or ,)">◀</button>
      <button id="btnPlay" class="primary" title="Play / Pause (Space)"></button>
      <button id="btnNext" title="Next frame (→ or .)">▶</button>
      <button id="btnLast" title="Last frame">▶|</button>
      <span class="divider"></span>
      <select id="selLoop" title="Loop mode">
        <option value="loop" ${state.loopMode === 'loop' ? 'selected' : ''}>Loop</option>
        <option value="pingpong" ${state.loopMode === 'pingpong' ? 'selected' : ''}>Ping-Pong</option>
        <option value="once" ${state.loopMode === 'once' ? 'selected' : ''}>Once</option>
      </select>
    </div>

    <div class="tool-group">
      <div class="speed-pills">
        ${speeds
          .map(
            (s) =>
              `<button class="${state.speed === s ? 'active' : ''}" data-speed="${s}">${s}×</button>`
          )
          .join('')}
      </div>
      <span class="fps-readout" id="fpsReadout"></span>
    </div>

    <div class="tool-group">
      <button id="btnFlagCurrent" class="flag-btn" title="Flag / unflag current frame for Antigravity feedback (F)"></button>
    </div>
  `;

  document.getElementById('btnFirst').onclick = () => selectFrame(0, true);
  document.getElementById('btnPrev').onclick = () => {
    state.playing = false;
    advanceFrame(-1, false);
    updateTransportButtons();
  };
  document.getElementById('btnPlay').onclick = () => {
    state.playing = !state.playing;
    state.accumMs = 0;
    updateTransportButtons();
  };
  document.getElementById('btnNext').onclick = () => {
    state.playing = false;
    advanceFrame(1, false);
    updateTransportButtons();
  };
  document.getElementById('btnLast').onclick = () =>
    selectFrame((anim?.frames.length || 1) - 1, true);
  document.getElementById('selLoop').onchange = (e) => {
    state.loopMode = e.target.value;
    state.pingDir = 1;
  };
  el.querySelectorAll('[data-speed]').forEach((btn) => {
    btn.onclick = () => {
      state.speed = Number(btn.dataset.speed);
      renderTransportBar();
    };
  });
  document.getElementById('btnFlagCurrent').onclick = () => {
    const a = getCurrentAnim();
    const f = getCurrentFrame();
    if (!a || !f) return;
    toggleFrameFlag(a, f);
    if (state.feedbackMap.has(f.id)) {
      const ta = document.querySelector(`textarea[data-note-id="${CSS.escape(f.id)}"]`);
      if (ta) ta.focus();
    }
  };

  updateTransportButtons();
}

function updateTransportButtons() {
  const anim = getCurrentAnim();
  const frame = getCurrentFrame();
  const btnPlay = document.getElementById('btnPlay');
  if (btnPlay) {
    btnPlay.textContent = state.playing ? '❚❚ Pause' : '▶ Play';
  }
  const fpsEl = document.getElementById('fpsReadout');
  if (fpsEl && anim) {
    if (hasWeightedTiming(anim)) {
      const curMs = Math.round(getFrameDurationMs(anim, state.frameIndex));
      fpsEl.textContent = `whip · ${curMs}ms`;
    } else {
      const fps = getEffectiveFps(anim);
      fpsEl.textContent = `${fps.toFixed(1)} fps · ${Math.round(1000 / fps)}ms`;
    }
  }
  const btnFlag = document.getElementById('btnFlagCurrent');
  if (btnFlag && frame) {
    const flagged = state.feedbackMap.has(frame.id);
    btnFlag.classList.toggle('flagged', flagged);
    btnFlag.textContent = flagged
      ? `⚑ Flagged (#${frame.frameNumber})`
      : `⚑ Flag Frame #${frame.frameNumber}`;
  }
}

function renderFilmstrip() {
  const el = document.getElementById('filmstrip');
  const anim = getCurrentAnim();
  if (!el || !anim) return;

  el.innerHTML = anim.frames
    .map((f, idx) => {
      const fb = state.feedbackMap.get(f.id);
      const flagged = Boolean(fb);
      const annCount = fb?.annotations?.length || 0;
      const stem = f.filename.replace(/\.[^.]+$/, '');
      return `
        <div class="frame-card ${idx === state.frameIndex ? 'active' : ''} ${flagged ? 'flagged' : ''}" data-frame-idx="${idx}">
          <div class="frame-thumb-box" data-thumb-file="${esc(f.file)}" data-thumb-idx="${idx}">
            <button class="frame-flag-toggle ${flagged ? 'flagged' : ''}" data-flag-idx="${idx}" title="Flag frame (Shift+Click for range)">⚑</button>
            ${annCount > 0 ? `<span class="frame-ann-badge">${annCount}</span>` : ''}
          </div>
          <div class="frame-meta">
            <div class="frame-meta-top">
              <span class="frame-idx">#${f.frameNumber}</span>
              <span class="frame-stem" title="${esc(f.filename)}">${esc(stem)}</span>
            </div>
            <div class="frame-role-mini" title="${esc(f.role)}">${esc(f.role)}</div>
          </div>
        </div>
      `;
    })
    .join('');

  el.querySelectorAll('.frame-card').forEach((card) => {
    const idx = Number(card.dataset.frameIdx);
    card.onclick = (e) => {
      if (e.target.closest('.frame-flag-toggle')) return;
      selectFrame(idx, true);
    };
    card.ondblclick = (e) => {
      if (e.target.closest('.frame-flag-toggle')) return;
      const f = anim.frames[idx];
      if (f) toggleFrameFlag(anim, f);
    };
  });

  el.querySelectorAll('.frame-flag-toggle').forEach((btn) => {
    btn.onclick = (e) => {
      e.stopPropagation();
      const idx = Number(btn.dataset.flagIdx);
      const f = anim.frames[idx];
      if (!f) return;
      if (e.shiftKey && state.lastFlaggedFilmIdx !== null) {
        const lo = Math.min(state.lastFlaggedFilmIdx, idx);
        const hi = Math.max(state.lastFlaggedFilmIdx, idx);
        for (let k = lo; k <= hi; k++) {
          ensureFeedbackEntry(anim, anim.frames[k]);
        }
        scheduleDraftSave();
        renderAnimStrip();
        renderFilmstrip();
        renderFeedbackPanel();
        updateTransportButtons();
        drawStage();
      } else {
        toggleFrameFlag(anim, f);
      }
      state.lastFlaggedFilmIdx = idx;
    };
  });

  refreshFilmstripThumbnails();
}

function refreshFilmstripThumbnails() {
  const anim = getCurrentAnim();
  if (!anim) return;
  const boxes = document.querySelectorAll('.frame-thumb-box');
  boxes.forEach((box) => {
    const idx = Number(box.dataset.thumbIdx);
    const frame = anim.frames[idx];
    if (!frame) return;

    // Remove previous img/canvas only (keep flag button & badge)
    box.querySelectorAll('img, canvas').forEach((n) => n.remove());

    if (frame.procedural) {
      const c = document.createElement('canvas');
      c.width = 120;
      c.height = 84;
      const ctx = c.getContext('2d');
      ctx.save();
      ctx.scale(120 / frame.width, 84 / frame.height);
      renderProceduralVfx(ctx, frame.vfxKind, frame.progress ?? 0, frame.width, frame.height, {});
      ctx.restore();
      box.prepend(c);
    } else {
      const img = state.imageCache.get(frame.file);
      if (img) {
        const copy = document.createElement('img');
        copy.src = img.src;
        copy.alt = frame.filename;
        box.prepend(copy);
      }
    }
  });
}

function highlightActiveFilmstripCard() {
  document.querySelectorAll('.frame-card').forEach((card) => {
    const active = Number(card.dataset.frameIdx) === state.frameIndex;
    card.classList.toggle('active', active);
    if (active) {
      card.scrollIntoView({ behavior: 'smooth', block: 'nearest', inline: 'nearest' });
    }
  });
}

function highlightCurrentQueueCard() {
  const frame = getCurrentFrame();
  document.querySelectorAll('.queue-card').forEach((card) => {
    card.classList.toggle('is-current', Boolean(frame && card.dataset.entryId === frame.id));
  });
}

function renderFeedbackPanel() {
  const scroll = document.getElementById('feedbackScroll');
  const titleEl = document.getElementById('queueTitle');
  const anim = getCurrentAnim();
  const frame = getCurrentFrame();
  if (!scroll || !titleEl) return;

  const entries = [...state.feedbackMap.values()];
  titleEl.textContent = `Feedback Queue (${entries.length})`;

  const parts = [];

  // Active Animation & Frame Metrics Summary
  if (anim && frame) {
    parts.push(`
      <div class="anim-info-card">
        <div class="anim-info-title">
          <span>${esc(anim.name)}</span>
          <span style="font-family:var(--mono);font-size:11px;color:var(--fg-1)">${anim.fps} fps</span>
        </div>
        <div class="anim-info-desc">${esc(anim.description)}</div>
        <div class="metrics-grid" id="metricsGrid"></div>
      </div>
    `);
  }

  // Flagged Frame Cards
  if (entries.length === 0) {
    parts.push(`
      <div class="empty-queue">
        <div><strong>No frames flagged yet.</strong></div>
        <div>Click <strong>⚑ Flag Frame</strong> (or press <span class="kbd">F</span>), toggle ⚑ on the filmstrip, or use <strong>+ Pin</strong> / <strong>□ Box</strong> directly on the sprite to mark exact pixels.</div>
      </div>
    `);
  } else {
    const tagsList = state.catalog?.issueTags || [];
    for (const entry of entries) {
      const isCurrent = frame && entry.id === frame.id;
      const annHtml = (entry.annotations || [])
        .map((ann, idx) => {
          const coordText =
            ann.type === 'pin'
              ? `Pin #${idx + 1} (${ann.x}, ${ann.y})`
              : `Box #${idx + 1} (${ann.x},${ann.y} ${ann.w}×${ann.h})`;
          return `
            <div class="ann-row">
              <span style="color:var(--warning)">${esc(coordText)}</span>
              <input type="text" placeholder="label…" value="${esc(ann.label || '')}" data-ann-label="${esc(entry.id)}" data-ann-idx="${idx}" />
              <button class="ghost" style="padding:1px 5px;color:var(--danger)" data-del-ann="${esc(entry.id)}" data-ann-idx="${idx}" title="Remove marker">×</button>
            </div>
          `;
        })
        .join('');

      const thumbImg = !entry.procedural ? state.imageCache.get(entry.file) : null;
      const thumbHtml = thumbImg
        ? `<div class="queue-thumb"><img src="${thumbImg.src}" alt="${esc(entry.filename)}" /></div>`
        : `<div class="queue-thumb"><span style="font-family:var(--mono);font-size:10px;color:var(--fg-2)">#${entry.frameNumber}</span></div>`;

      parts.push(`
        <div class="queue-card ${isCurrent ? 'is-current' : ''}" data-entry-id="${esc(entry.id)}">
          <div class="queue-card-head">
            <div class="queue-card-left" data-jump-anim="${esc(entry.animationId)}" data-jump-idx="${entry.frameIndex}" title="Jump to this frame">
              ${thumbHtml}
              <div class="queue-card-id">
                <div class="queue-card-anim">
                  <span>${esc(entry.animationName)}</span>
                  <span class="hud-frame-num">#${entry.frameNumber}/${entry.totalFrames}</span>
                </div>
                <div class="queue-card-file">${esc(entry.file)} · ${esc(entry.role)}</div>
              </div>
            </div>
            <button class="ghost" style="padding:2px 6px;color:var(--danger)" data-remove-entry="${esc(entry.id)}" title="Remove from queue">×</button>
          </div>

          <div class="tag-chips">
            ${tagsList
              .map((tag) => {
                const on = entry.tags?.includes(tag);
                return `<button class="tag-chip ${on ? 'selected' : ''}" data-toggle-tag="${esc(tag)}" data-entry-id="${esc(entry.id)}">${esc(tag)}</button>`;
              })
              .join('')}
          </div>

          ${annHtml ? `<div class="ann-list">${annHtml}</div>` : ''}

          <textarea class="note-input" data-note-id="${esc(entry.id)}" placeholder="Describe what looks wrong on frame #${entry.frameNumber} (${esc(entry.filename)}) and how to improve it…">${esc(entry.note || '')}</textarea>
        </div>
      `);
    }
  }

  // General Note
  parts.push(`
    <div class="general-note-wrap">
      <label class="field-label" for="generalNoteInput">Overall / Cross-Frame Note (Optional)</label>
      <textarea id="generalNoteInput" class="note-input" placeholder="e.g., Overall speed feels slightly fast, or keep consistent hair silhouette across the walk cycle…">${esc(state.generalNote)}</textarea>
    </div>
  `);

  scroll.innerHTML = parts.join('');
  updateMetricsReadout();

  // Wire listeners inside queue
  scroll.querySelectorAll('[data-jump-anim]').forEach((el) => {
    el.onclick = () =>
      selectAnimation(el.dataset.jumpAnim, Number(el.dataset.jumpIdx), true);
  });

  scroll.querySelectorAll('[data-remove-entry]').forEach((btn) => {
    btn.onclick = () => {
      state.feedbackMap.delete(btn.dataset.removeEntry);
      scheduleDraftSave();
      renderAnimStrip();
      renderFilmstrip();
      renderFeedbackPanel();
      updateTransportButtons();
      drawStage();
    };
  });

  scroll.querySelectorAll('[data-toggle-tag]').forEach((btn) => {
    btn.onclick = () => {
      const entry = state.feedbackMap.get(btn.dataset.entryId);
      if (!entry) return;
      const tag = btn.dataset.toggleTag;
      if (entry.tags.includes(tag)) {
        entry.tags = entry.tags.filter((t) => t !== tag);
      } else {
        entry.tags.push(tag);
      }
      btn.classList.toggle('selected', entry.tags.includes(tag));
      scheduleDraftSave();
    };
  });

  scroll.querySelectorAll('[data-note-id]').forEach((ta) => {
    ta.oninput = () => {
      const entry = state.feedbackMap.get(ta.dataset.noteId);
      if (entry) {
        entry.note = ta.value;
        scheduleDraftSave();
      }
    };
  });

  scroll.querySelectorAll('[data-ann-label]').forEach((inp) => {
    inp.oninput = () => {
      const entry = state.feedbackMap.get(inp.dataset.annLabel);
      const idx = Number(inp.dataset.annIdx);
      if (entry?.annotations?.[idx]) {
        entry.annotations[idx].label = inp.value;
        scheduleDraftSave();
        drawStage();
      }
    };
  });

  scroll.querySelectorAll('[data-del-ann]').forEach((btn) => {
    btn.onclick = () => {
      const entry = state.feedbackMap.get(btn.dataset.delAnn);
      const idx = Number(btn.dataset.annIdx);
      if (entry?.annotations) {
        entry.annotations.splice(idx, 1);
        scheduleDraftSave();
        renderFilmstrip();
        renderFeedbackPanel();
        drawStage();
      }
    };
  });

  const genInput = document.getElementById('generalNoteInput');
  if (genInput) {
    genInput.oninput = () => {
      state.generalNote = genInput.value;
      scheduleDraftSave();
    };
  }
}

function updateMetricsReadout() {
  const grid = document.getElementById('metricsGrid');
  const anim = getCurrentAnim();
  const frame = getCurrentFrame();
  if (!grid || !anim || !frame) return;

  const info = state.analysisCache.get(frame.file);
  const opaqueText = info
    ? `${info.w}×${info.h}px`
    : frame.procedural
    ? 'Procedural'
    : '…';
  const anchorText = info
    ? `foot ${info.footCx} · head ${info.headCx}`
    : `${frame.anchor?.x?.toFixed?.(2) ?? '0.50'}, ${frame.anchor?.y?.toFixed?.(2) ?? '1.00'}`;

  grid.innerHTML = `
    <div>Canvas: <strong>${frame.width}×${frame.height}</strong></div>
    <div>Opaque: <strong>${opaqueText}</strong></div>
    <div>FigHeight: <strong>${frame.figureHeight || anim.figureHeight || '—'}</strong></div>
    <div>Center X: <strong>${anchorText}</strong></div>
  `;
}

function renderFeedbackFooter() {
  const el = document.getElementById('feedbackFooter');
  if (!el) return;
  const canMessage = state.transport === 'mcp' && Boolean(state.hostCaps?.message);
  const canContext =
    state.transport === 'mcp' && Boolean(state.hostCaps?.updateModelContext);
  const disabled = state.sending ? 'disabled' : '';

  el.innerHTML = `
    ${
      canMessage
        ? `<div class="footer-row">
            <button class="primary" id="btnSendAgy" ${disabled}>${state.sending ? 'Sending…' : '✦ Send Feedback to Antigravity'}</button>
          </div>`
        : ''
    }
    <div class="footer-row">
      ${
        canContext
          ? `<button id="btnAttachAgy" ${disabled} title="Attach selected frames as a pill on your next Antigravity message">+ Attach to Next Message</button>`
          : ''
      }
      <button id="btnCopyFeedback" class="${canMessage ? '' : 'primary'}" ${disabled}>Copy Feedback Prompt</button>
    </div>
  `;

  const btnSend = document.getElementById('btnSendAgy');
  if (btnSend) btnSend.onclick = handleSendToAntigravity;
  const btnAttach = document.getElementById('btnAttachAgy');
  if (btnAttach) btnAttach.onclick = handleAttachToChat;
  const btnCopy = document.getElementById('btnCopyFeedback');
  if (btnCopy) btnCopy.onclick = handleCopyPrompt;
}

function updateLoadingBanner() {
  const el = document.getElementById('loadingBanner');
  if (!el) return;
  el.classList.toggle('hidden', state.loadingCount <= 0);
}

function openPreviewModal() {
  const modal = document.getElementById('previewModal');
  const pre = document.getElementById('promptPreviewText');
  if (!modal || !pre) return;
  pre.textContent = buildClientMarkdownPreview();
  modal.classList.remove('hidden');
}

function closePreviewModal() {
  const modal = document.getElementById('previewModal');
  if (modal) modal.classList.add('hidden');
}

// ---------------------------------------------------------------------------
// Canvas Pointer & Keyboard Interactions
// ---------------------------------------------------------------------------
function attachCanvasEvents() {
  const canvas = document.getElementById('stageCanvas');
  if (!canvas) return;

  canvas.onpointermove = (e) => {
    const px = screenToSpritePixel(e.clientX, e.clientY);
    const hud = document.getElementById('pixelHud');
    const frame = getCurrentFrame();

    if (px && frame && hud) {
      const info = state.analysisCache.get(frame.file);
      let colorPart = '';
      if (px.inside && info?.pixels) {
        const off = (px.y * info.imgW + px.x) * 4;
        const r = info.pixels[off];
        const g = info.pixels[off + 1];
        const b = info.pixels[off + 2];
        const a = info.pixels[off + 3];
        const hex =
          '#' +
          [r, g, b].map((v) => v.toString(16).padStart(2, '0')).join('').toUpperCase();
        colorPart = ` <span class="swatch" style="background:rgba(${r},${g},${b},${(a / 255).toFixed(2)})"></span> ${hex} a=${a}`;
      }
      hud.innerHTML = px.inside
        ? `px (${px.x}, ${px.y})${colorPart}`
        : `outside sprite`;
    }

    if (state.dragPan) {
      state.panX = state.dragPan.panX + (e.clientX - state.dragPan.x);
      state.panY = state.dragPan.panY + (e.clientY - state.dragPan.y);
      drawStage();
      return;
    }

    if (state.dragBox && px) {
      state.dragBox.x1 = px.x;
      state.dragBox.y1 = px.y;
      drawStage();
    }
  };

  canvas.onpointerdown = (e) => {
    canvas.setPointerCapture(e.pointerId);
    const anim = getCurrentAnim();
    const frame = getCurrentFrame();
    if (!anim || !frame) return;

    // Middle-click or Alt-drag or Inspect tool always pans
    if (state.tool === 'inspect' || e.button === 1 || e.altKey) {
      state.dragPan = {
        x: e.clientX,
        y: e.clientY,
        panX: state.panX,
        panY: state.panY,
      };
      canvas.classList.add('dragging');
      return;
    }

    const px = screenToSpritePixel(e.clientX, e.clientY);
    if (!px) return;

    if (state.tool === 'pin') {
      const entry = ensureFeedbackEntry(anim, frame);
      entry.annotations.push({ type: 'pin', x: px.x, y: px.y, label: '' });
      scheduleDraftSave();
      renderAnimStrip();
      renderFilmstrip();
      renderFeedbackPanel();
      updateTransportButtons();
      drawStage();
      showToast(`Pinned #${entry.annotations.length} at sprite px (${px.x}, ${px.y})`);
    } else if (state.tool === 'box') {
      state.dragBox = { x0: px.x, y0: px.y, x1: px.x, y1: px.y };
      drawStage();
    }
  };

  canvas.onpointerup = (e) => {
    if (canvas.hasPointerCapture(e.pointerId)) {
      canvas.releasePointerCapture(e.pointerId);
    }
    if (state.dragPan) {
      state.dragPan = null;
      canvas.classList.remove('dragging');
    }
    if (state.dragBox) {
      const box = normalizeBox(state.dragBox);
      state.dragBox = null;
      const anim = getCurrentAnim();
      const frame = getCurrentFrame();
      if (anim && frame && (box.w >= 2 || box.h >= 2)) {
        const entry = ensureFeedbackEntry(anim, frame);
        entry.annotations.push({
          type: 'box',
          x: box.x,
          y: box.y,
          w: box.w,
          h: box.h,
          label: '',
        });
        scheduleDraftSave();
        renderAnimStrip();
        renderFilmstrip();
        renderFeedbackPanel();
        updateTransportButtons();
        showToast(`Marked region (${box.x}, ${box.y}) ${box.w}×${box.h}px`);
      }
      drawStage();
    }
  };

  canvas.ondblclick = () => {
    if (state.tool === 'inspect') {
      state.panX = 0;
      state.panY = 0;
      state.zoom = 'fit';
      renderStageToolbar();
      drawStage();
    }
  };

  canvas.onwheel = (e) => {
    e.preventDefault();
    const cur = lastStageGeom?.zoom || 1;
    const factor = e.deltaY < 0 ? 1.2 : 1 / 1.2;
    state.zoom = Math.max(0.25, Math.min(12, Math.round(cur * factor * 20) / 20));
    drawStage();
  };

  if (stageResizeObserver) stageResizeObserver.disconnect();
  stageResizeObserver = new ResizeObserver(() => drawStage());
  stageResizeObserver.observe(canvas.parentElement);
}

window.addEventListener('keydown', (e) => {
  const tag = document.activeElement?.tagName;
  if (tag === 'TEXTAREA' || tag === 'INPUT' || tag === 'SELECT') return;

  if (e.code === 'Space') {
    e.preventDefault();
    state.playing = !state.playing;
    state.accumMs = 0;
    updateTransportButtons();
  } else if (e.key === 'ArrowLeft' || e.key === ',') {
    e.preventDefault();
    state.playing = false;
    advanceFrame(-1, false);
    updateTransportButtons();
  } else if (e.key === 'ArrowRight' || e.key === '.') {
    e.preventDefault();
    state.playing = false;
    advanceFrame(1, false);
    updateTransportButtons();
  } else if (e.key.toLowerCase() === 'f') {
    const a = getCurrentAnim();
    const f = getCurrentFrame();
    if (a && f) toggleFrameFlag(a, f);
  } else if (e.key.toLowerCase() === 'o') {
    state.onionSkin = !state.onionSkin;
    renderStageToolbar();
    drawStage();
  } else if (e.key.toLowerCase() === 'g') {
    state.showGuides = !state.showGuides;
    renderStageToolbar();
    drawStage();
  } else if (e.key.toLowerCase() === 'h') {
    state.flipH = !state.flipH;
    renderStageToolbar();
    drawStage();
  } else if (e.key === '1') {
    setTool('inspect');
  } else if (e.key === '2') {
    setTool('pin');
  } else if (e.key === '3') {
    setTool('box');
  } else if (e.key === '0') {
    state.zoom = 'fit';
    state.panX = 0;
    state.panY = 0;
    renderStageToolbar();
    drawStage();
  } else if (e.key === '+' || e.key === '=') {
    const cur = lastStageGeom?.zoom || 1;
    state.zoom = Math.min(12, Math.round(cur * 1.25 * 20) / 20);
    drawStage();
  } else if (e.key === '-') {
    const cur = lastStageGeom?.zoom || 1;
    state.zoom = Math.max(0.25, Math.round((cur / 1.25) * 20) / 20);
    drawStage();
  }
});

// Boot
startLoop();
initTransport();
