import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import {
  RESOURCE_MIME_TYPE,
  registerAppResource,
  registerAppTool,
} from '@modelcontextprotocol/ext-apps/server';
import { z } from 'zod';

import { pathToFileURL } from 'node:url';
import { readAssetDataUrl } from './catalog.mjs';

const CATALOG_MODULE_PATH = path.join(path.dirname(fileURLToPath(import.meta.url)), 'catalog.mjs');

async function buildFreshCatalog(workspaceRoot) {
  const mtime = fs.statSync(CATALOG_MODULE_PATH).mtimeMs;
  const mod = await import(`${pathToFileURL(CATALOG_MODULE_PATH).href}?v=${mtime}`);
  return mod.buildSpriteCatalog(workspaceRoot);
}
import {
  clearFeedback,
  loadFeedback,
  saveFeedback,
} from './feedback_store.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const APP_URI = 'ui://street-fury-sprite-reviewer/app.html';

function resolveWorkspaceRoot() {
  const idx = process.argv.indexOf('--workspace');
  if (idx !== -1 && process.argv[idx + 1]) {
    return path.resolve(process.argv[idx + 1]);
  }
  if (process.env.SPRITE_REVIEWER_WORKSPACE) {
    return path.resolve(process.env.SPRITE_REVIEWER_WORKSPACE);
  }
  return path.resolve(__dirname, '..', '..');
}

const WORKSPACE_ROOT = resolveWorkspaceRoot();
const APP_HTML_PATH =
  process.env.SPRITE_REVIEWER_HTML || path.join(__dirname, 'dist', 'app.html');

function readAppHtml() {
  if (!fs.existsSync(APP_HTML_PATH)) {
    throw new Error(
      `Sprite Reviewer UI bundle missing at ${APP_HTML_PATH}. Run: node tool/sprite_reviewer/build_ui.mjs`
    );
  }
  return fs.readFileSync(APP_HTML_PATH, 'utf8');
}

export function createSpriteReviewerServer() {
  const server = new McpServer({
    name: 'street-fury-sprite-reviewer',
    version: '1.0.0',
  });

  // 1. UI HTML Resource (read fresh from disk on every view open)
  registerAppResource(
    server,
    'Street Fury Sprite Reviewer',
    APP_URI,
    {
      description:
        'Interactive character & effects sprite reviewer with frame-by-frame inspection, onion skinning, pixel annotations, and direct Antigravity feedback.',
      _meta: {
        ui: {
          prefersBorder: false,
        },
      },
    },
    async () => ({
      contents: [
        {
          uri: APP_URI,
          mimeType: RESOURCE_MIME_TYPE,
          text: readAppHtml(),
          _meta: {
            ui: {
              prefersBorder: false,
            },
          },
        },
      ],
    })
  );

  // 2. Primary Interactive Tool (visible to model + aux_pane + global sidebar)
  registerAppTool(
    server,
    'open_sprite_reviewer',
    {
      title: 'Sprite Reviewer',
      description:
        'Opens the interactive STREET FURY Sprite Reviewer for character animations, energy orb effects, pickups, raw sheets, and procedural VFX. Lets the user inspect specific frames, mark exact pixel regions, and send structured feedback directly back into the conversation.',
      inputSchema: {
        categoryId: z
          .enum(['character', 'effects', 'pickups_ui', 'raw_sheets', 'procedural_vfx'])
          .optional()
          .describe('Optional category tab to open initially.'),
        animationId: z
          .string()
          .optional()
          .describe(
            'Optional animation ID to open initially (e.g. walk, run, jump, fall, getup, special, shoot_left, shoot_right, shoot_chain, orb_launch, orb_fly, orb_hit, orb_full).'
          ),
        frameIndex: z
          .number()
          .int()
          .min(0)
          .optional()
          .describe('Optional 0-based frame index to focus initially.'),
      },
      _meta: {
        ui: {
          resourceUri: APP_URI,
        },
        'com.google.antigravity/ui': {
          entrypoints: [
            {
              type: 'aux_pane',
              title: 'Sprite Reviewer',
              hideFloatingComposer: true,
            },
            {
              type: 'global',
              title: 'Sprite Reviewer',
            },
          ],
        },
      },
    },
    async (args) => {
      const catalog = await buildFreshCatalog(WORKSPACE_ROOT);
      const feedback = loadFeedback(WORKSPACE_ROOT);
      const initialSelection = {
        categoryId: args?.categoryId,
        animationId: args?.animationId,
        frameIndex: args?.frameIndex,
      };
      const animCount = catalog.animations.length;
      const frameCount = catalog.animations.reduce(
        (sum, a) => sum + a.frames.length,
        0
      );
      const queued = feedback?.items?.length || 0;

      return {
        content: [
          {
            type: 'text',
            text: `Opened STREET FURY Sprite Reviewer (${animCount} sets, ${frameCount} frames across Character, Effects, Pickups/UI, Raw Sheets, and Procedural VFX).${
              queued > 0
                ? ` ${queued} previously flagged frame(s) loaded from .sprite-review/latest_feedback.json.`
                : ''
            }`,
          },
        ],
        structuredContent: {
          catalog,
          feedback,
          initialSelection,
        },
      };
    }
  );

  // 3. Model Tool: Read latest saved feedback & annotated snapshot paths
  server.registerTool(
    'get_sprite_review_feedback',
    {
      title: 'Get Sprite Review Feedback',
      description:
        'Reads the latest saved sprite review feedback (.sprite-review/latest_feedback.json), including exact flagged frame paths, issue tags, pixel pin/box coordinates, and saved annotated PNG snapshot paths.',
      inputSchema: {},
    },
    async () => {
      const feedback = loadFeedback(WORKSPACE_ROOT);
      const count = feedback?.items?.length || 0;
      const summary =
        count > 0
          ? feedback.markdown || JSON.stringify(feedback, null, 2)
          : 'No sprite review feedback has been saved yet.';
      return {
        content: [{ type: 'text', text: summary }],
        structuredContent: { feedback },
      };
    }
  );

  // 4. App-Only Tool: Refresh sprite catalog from disk
  registerAppTool(
    server,
    'get_sprite_catalog',
    {
      title: 'Get Sprite Catalog',
      description: 'Reads the fresh sprite animation catalog and saved feedback from disk.',
      inputSchema: {},
      _meta: {
        ui: { visibility: ['app'] },
      },
    },
    async () => {
      const catalog = await buildFreshCatalog(WORKSPACE_ROOT);
      const feedback = loadFeedback(WORKSPACE_ROOT);
      return {
        content: [{ type: 'text', text: 'Catalog refreshed.' }],
        structuredContent: { catalog, feedback },
      };
    }
  );

  // 5. App-Only Tool: Load a small batch of sprite image data URLs
  registerAppTool(
    server,
    'get_sprite_images',
    {
      title: 'Get Sprite Images',
      description:
        'Loads requested asset images as base64 data URLs in small batches.',
      inputSchema: {
        files: z
          .array(z.string())
          .max(16)
          .describe('Workspace-relative paths under assets/ to read.'),
      },
      _meta: {
        ui: { visibility: ['app'] },
      },
    },
    async ({ files }) => {
      const images = {};
      const missing = [];
      for (const rel of files) {
        try {
          const loaded = readAssetDataUrl(WORKSPACE_ROOT, rel);
          images[loaded.file] = loaded.dataUrl;
        } catch (err) {
          missing.push({ file: rel, error: err?.message || String(err) });
        }
      }
      return {
        content: [
          {
            type: 'text',
            text: `Loaded ${Object.keys(images).length} sprite image(s).`,
          },
        ],
        structuredContent: { images, missing },
      };
    }
  );

  // 6. App-Only Tool: Persist feedback + annotated PNG snapshots
  registerAppTool(
    server,
    'save_review_feedback',
    {
      title: 'Save Review Feedback',
      description:
        'Saves flagged frames, tags, notes, pixel annotations, and annotated PNG snapshots into .sprite-review/.',
      inputSchema: {
        generalNote: z.string().optional(),
        items: z.array(z.record(z.string(), z.unknown())).default([]),
      },
      _meta: {
        ui: { visibility: ['app'] },
      },
    },
    async ({ generalNote, items }) => {
      const result = saveFeedback(WORKSPACE_ROOT, {
        generalNote: generalNote || '',
        items: items || [],
      });
      return {
        content: [
          {
            type: 'text',
            text: `Saved ${result.itemCount} flagged frame(s) to ${result.feedbackFile}.`,
          },
        ],
        structuredContent: result,
      };
    }
  );

  // 7. App-Only Tool: Load feedback draft
  registerAppTool(
    server,
    'load_review_feedback',
    {
      title: 'Load Review Feedback',
      description: 'Loads saved sprite review draft from .sprite-review/.',
      inputSchema: {},
      _meta: {
        ui: { visibility: ['app'] },
      },
    },
    async () => {
      const feedback = loadFeedback(WORKSPACE_ROOT);
      return {
        content: [{ type: 'text', text: 'Loaded feedback draft.' }],
        structuredContent: { feedback },
      };
    }
  );

  // 8. App-Only Tool: Clear feedback draft
  registerAppTool(
    server,
    'clear_review_feedback',
    {
      title: 'Clear Review Feedback',
      description: 'Clears saved feedback and annotated snapshots from .sprite-review/.',
      inputSchema: {},
      _meta: {
        ui: { visibility: ['app'] },
      },
    },
    async () => {
      const res = clearFeedback(WORKSPACE_ROOT);
      return {
        content: [{ type: 'text', text: 'Cleared review feedback.' }],
        structuredContent: res,
      };
    }
  );

  return server;
}

export async function startStdioServer() {
  const server = createSpriteReviewerServer();
  const transport = new StdioServerTransport();
  await server.connect(transport);
}

const isMain =
  process.argv[1] &&
  path.resolve(process.argv[1]).toLowerCase() ===
    fileURLToPath(import.meta.url).toLowerCase();

if (isMain) {
  startStdioServer().catch((err) => {
    console.error('Sprite Reviewer MCP server error:', err);
    process.exit(1);
  });
}
