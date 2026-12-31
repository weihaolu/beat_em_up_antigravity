import fs from 'node:fs';
import path from 'node:path';

const REVIEW_DIR_NAME = '.sprite-review';

export function getReviewDir(workspaceRoot) {
  return path.join(workspaceRoot, REVIEW_DIR_NAME);
}

export function getFeedbackPath(workspaceRoot) {
  return path.join(getReviewDir(workspaceRoot), 'latest_feedback.json');
}

export function getMarkdownPath(workspaceRoot) {
  return path.join(getReviewDir(workspaceRoot), 'latest_feedback.md');
}

export function getAnnotatedDir(workspaceRoot) {
  return path.join(getReviewDir(workspaceRoot), 'annotated');
}

function sanitizeFilePart(str) {
  return String(str || 'frame')
    .replace(/[^a-zA-Z0-9._-]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 64) || 'frame';
}

/**
 * Formats structured sprite review feedback into a crystal-clear Markdown
 * prompt for Antigravity, with exact file paths, frame indices, pixel
 * coordinates, and annotated snapshot paths.
 */
export function formatFeedbackMarkdown(payload) {
  const items = Array.isArray(payload?.items) ? payload.items : [];
  const generalNote = (payload?.generalNote || '').trim();
  const lines = [];
  lines.push('## Sprite Review Feedback (STREET FURY)');
  lines.push('');

  if (generalNote) {
    lines.push(`**Overall note:** ${generalNote}`);
    lines.push('');
  }

  if (items.length === 0) {
    lines.push('_No specific frames flagged._');
    return lines.join('\n');
  }

  lines.push(`**Flagged frames (${items.length}):**`);
  lines.push('');

  items.forEach((item, idx) => {
    const frameTag = `Frame #${item.frameNumber}/${item.totalFrames} (0-based index \`${item.frameIndex}\`)`;
    const dims = item.width && item.height ? ` · ${item.width}×${item.height}px` : '';
    const role = item.role ? ` · _${item.role}_` : '';
    lines.push(
      `### ${idx + 1}. ${item.animationName} — ${frameTag}${role}`
    );
    lines.push(`- **Asset:** \`${item.file}\`${dims}`);
    if (item.buildScript) {
      lines.push(`- **Build script:** \`${item.buildScript}\``);
    }
    if (item.tint && item.tint !== 'rock' && item.tint !== 'player_cyan') {
      lines.push(`- **Previewed tint:** \`${item.tint}\``);
    }
    if (Array.isArray(item.tags) && item.tags.length > 0) {
      lines.push(`- **Issues:** ${item.tags.map((t) => `\`${t}\``).join(', ')}`);
    }
    if (Array.isArray(item.annotations) && item.annotations.length > 0) {
      const desc = item.annotations.map((ann, aIdx) => {
        if (ann.type === 'pin') {
          const label = ann.label ? ` ("${ann.label}")` : '';
          return `Pin #${aIdx + 1} at sprite px \`(${ann.x}, ${ann.y})\`${label}`;
        }
        const label = ann.label ? ` ("${ann.label}")` : '';
        return `Box #${aIdx + 1} at sprite px \`(${ann.x}, ${ann.y})\` size \`${ann.w}×${ann.h}px\` (to \`(${ann.x + ann.w}, ${ann.y + ann.h})\`)${label}`;
      });
      lines.push(`- **Marked regions:** ${desc.join('; ')}`);
    }
    if (item.annotatedPath) {
      lines.push(`- **Annotated snapshot:** \`${item.annotatedPath}\``);
    }
    const note = (item.note || '').trim();
    if (note) {
      lines.push(`- **Feedback:** ${note}`);
    } else {
      lines.push(`- **Feedback:** _(flagged for inspection)_`);
    }
    lines.push('');
  });

  lines.push(
    'Please inspect the flagged frame(s) (and any annotated snapshots above) and fix the described issues.'
  );
  return lines.join('\n');
}

export function saveFeedback(workspaceRoot, payload) {
  const reviewDir = getReviewDir(workspaceRoot);
  const annotatedDir = getAnnotatedDir(workspaceRoot);
  fs.mkdirSync(annotatedDir, { recursive: true });

  const now = new Date().toISOString();
  const rawItems = Array.isArray(payload?.items) ? payload.items : [];
  const savedItems = [];

  for (let i = 0; i < rawItems.length; i++) {
    const item = { ...rawItems[i] };
    let annotatedPath = item.annotatedPath || null;

    if (
      typeof item.annotatedDataUrl === 'string' &&
      item.annotatedDataUrl.startsWith('data:image/png;base64,')
    ) {
      const b64 = item.annotatedDataUrl.slice('data:image/png;base64,'.length);
      const safeName = `${String(i + 1).padStart(2, '0')}_${sanitizeFilePart(
        item.animationId
      )}_f${String(item.frameIndex ?? 0).padStart(2, '0')}_${sanitizeFilePart(
        path.basename(item.file || 'frame', path.extname(item.file || ''))
      )}.png`;
      const absOut = path.join(annotatedDir, safeName);
      fs.writeFileSync(absOut, Buffer.from(b64, 'base64'));
      annotatedPath = `${REVIEW_DIR_NAME}/annotated/${safeName}`;
    }

    // Do not store bulky base64 strings inside latest_feedback.json
    delete item.annotatedDataUrl;
    item.annotatedPath = annotatedPath;
    savedItems.push(item);
  }

  const record = {
    version: 1,
    savedAt: now,
    generalNote: typeof payload?.generalNote === 'string' ? payload.generalNote : '',
    items: savedItems,
  };

  const markdown = formatFeedbackMarkdown(record);
  record.markdown = markdown;

  fs.writeFileSync(getFeedbackPath(workspaceRoot), JSON.stringify(record, null, 2), 'utf8');
  fs.writeFileSync(getMarkdownPath(workspaceRoot), markdown, 'utf8');

  return {
    savedAt: now,
    feedbackFile: `${REVIEW_DIR_NAME}/latest_feedback.json`,
    markdownFile: `${REVIEW_DIR_NAME}/latest_feedback.md`,
    itemCount: savedItems.length,
    annotatedPaths: savedItems.map((x) => x.annotatedPath).filter(Boolean),
    markdown,
    record,
  };
}

export function loadFeedback(workspaceRoot) {
  const filePath = getFeedbackPath(workspaceRoot);
  if (!fs.existsSync(filePath)) {
    return {
      version: 1,
      savedAt: null,
      generalNote: '',
      items: [],
      markdown: '',
    };
  }
  try {
    return JSON.parse(fs.readFileSync(filePath, 'utf8'));
  } catch {
    return {
      version: 1,
      savedAt: null,
      generalNote: '',
      items: [],
      markdown: '',
    };
  }
}

export function clearFeedback(workspaceRoot) {
  const reviewDir = getReviewDir(workspaceRoot);
  if (fs.existsSync(getFeedbackPath(workspaceRoot))) {
    fs.unlinkSync(getFeedbackPath(workspaceRoot));
  }
  if (fs.existsSync(getMarkdownPath(workspaceRoot))) {
    fs.unlinkSync(getMarkdownPath(workspaceRoot));
  }
  const annotatedDir = getAnnotatedDir(workspaceRoot);
  if (fs.existsSync(annotatedDir)) {
    for (const f of fs.readdirSync(annotatedDir)) {
      if (f.endsWith('.png')) {
        fs.unlinkSync(path.join(annotatedDir, f));
      }
    }
  }
  return { cleared: true, dir: reviewDir };
}
