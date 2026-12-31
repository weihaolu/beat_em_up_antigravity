import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import * as esbuild from 'esbuild';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const distDir = path.join(__dirname, 'dist');
fs.mkdirSync(distDir, { recursive: true });

const css = fs.readFileSync(path.join(__dirname, 'ui', 'styles.css'), 'utf8');

const buildResult = await esbuild.build({
  entryPoints: [path.join(__dirname, 'ui', 'client.js')],
  bundle: true,
  format: 'iife',
  target: ['es2022'],
  minify: true,
  write: false,
  define: {
    'process.env.NODE_ENV': '"production"',
  },
});

const jsCode = buildResult.outputFiles[0].text;
// Escape </script so inline embedding in HTML can never terminate the tag early.
const safeJs = jsCode.replace(/<\/script/gi, '<\\/script');

const html = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>STREET FURY — Sprite Reviewer</title>
  <style>
${css}
  </style>
</head>
<body>
  <div id="app" class="app-shell"></div>
  <div id="toast" class="toast" role="status" aria-live="polite"></div>
  <script>
${safeJs}
  </script>
</body>
</html>
`;

const outHtmlPath = path.join(distDir, 'app.html');
fs.writeFileSync(outHtmlPath, html, 'utf8');
const kb = (Buffer.byteLength(html, 'utf8') / 1024).toFixed(1);
console.log(`Built ${outHtmlPath} (${kb} KB)`);
