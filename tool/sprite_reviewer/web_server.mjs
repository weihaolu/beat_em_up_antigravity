import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { buildSpriteCatalog, mimeTypeFor } from './catalog.mjs';
import {
  clearFeedback,
  loadFeedback,
  saveFeedback,
} from './feedback_store.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const WORKSPACE_ROOT = path.resolve(__dirname, '..', '..');
const APP_HTML_PATH = path.join(__dirname, 'dist', 'app.html');

function parsePort() {
  const idx = process.argv.indexOf('--port');
  if (idx !== -1 && process.argv[idx + 1]) {
    const n = Number(process.argv[idx + 1]);
    if (Number.isInteger(n) && n > 0 && n < 65536) return n;
  }
  return Number(process.env.PORT || 4173);
}

function sendJson(res, status, data) {
  const body = JSON.stringify(data);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
  });
  res.end(body);
}

function readJsonBody(req, maxBytes = 25 * 1024 * 1024) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    req.on('data', (chunk) => {
      total += chunk.length;
      if (total > maxBytes) {
        reject(new Error('Request body too large'));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      try {
        const text = Buffer.concat(chunks).toString('utf8');
        resolve(text ? JSON.parse(text) : {});
      } catch (err) {
        reject(err);
      }
    });
    req.on('error', reject);
  });
}

const server = http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url || '/', 'http://127.0.0.1');

    if (req.method === 'GET' && (url.pathname === '/' || url.pathname === '/index.html')) {
      if (!fs.existsSync(APP_HTML_PATH)) {
        res.writeHead(500, { 'Content-Type': 'text/plain; charset=utf-8' });
        res.end('UI bundle missing. Run: node tool/sprite_reviewer/build_ui.mjs');
        return;
      }
      const html = fs.readFileSync(APP_HTML_PATH, 'utf8');
      res.writeHead(200, {
        'Content-Type': 'text/html; charset=utf-8',
        'Cache-Control': 'no-store',
      });
      res.end(html);
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/catalog') {
      const catalog = buildSpriteCatalog(WORKSPACE_ROOT);
      sendJson(res, 200, { catalog });
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/feedback') {
      const feedback = loadFeedback(WORKSPACE_ROOT);
      sendJson(res, 200, { feedback });
      return;
    }

    if (req.method === 'POST' && url.pathname === '/api/feedback') {
      const body = await readJsonBody(req);
      const saved = saveFeedback(WORKSPACE_ROOT, body);
      sendJson(res, 200, saved);
      return;
    }

    if (req.method === 'DELETE' && url.pathname === '/api/feedback') {
      const cleared = clearFeedback(WORKSPACE_ROOT);
      sendJson(res, 200, cleared);
      return;
    }

    if (req.method === 'GET' && url.pathname === '/asset') {
      const rel = url.searchParams.get('file') || '';
      const normalized = path.normalize(rel).replace(/^([/\\])+/, '');
      const fullPath = path.resolve(WORKSPACE_ROOT, normalized);
      const assetsRoot = path.resolve(WORKSPACE_ROOT, 'assets');
      if (
        !fullPath.toLowerCase().startsWith(assetsRoot.toLowerCase() + path.sep) ||
        !fs.existsSync(fullPath)
      ) {
        res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
        res.end('Asset not found');
        return;
      }
      res.writeHead(200, {
        'Content-Type': mimeTypeFor(fullPath),
        'Cache-Control': 'no-store',
      });
      fs.createReadStream(fullPath).pipe(res);
      return;
    }

    res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('Not found');
  } catch (err) {
    sendJson(res, 500, { error: err?.message || String(err) });
  }
});

const port = parsePort();
server.listen(port, '127.0.0.1', () => {
  console.log(`STREET FURY Sprite Reviewer listening at http://127.0.0.1:${port}/`);
});
