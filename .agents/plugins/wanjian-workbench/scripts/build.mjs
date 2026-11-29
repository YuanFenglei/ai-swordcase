import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import esbuild from 'esbuild';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT = path.resolve(__dirname, '..');
const DIST_DIR = path.join(ROOT, 'dist');

fs.mkdirSync(DIST_DIR, { recursive: true });

// 1. Build single-file MCP App UI HTML
const uiResult = await esbuild.build({
  entryPoints: [path.join(ROOT, 'web', 'app.js')],
  bundle: true,
  minify: true,
  format: 'iife',
  target: ['es2022'],
  write: false,
  platform: 'browser',
});

const bundledJs = uiResult.outputFiles[0].text;
const css = fs.readFileSync(path.join(ROOT, 'web', 'styles.css'), 'utf8');
const template = fs.readFileSync(path.join(ROOT, 'web', 'template.html'), 'utf8');

if (!template.includes('<!-- __APP_STYLES__ -->') || !template.includes('<!-- __APP_BUNDLE__ -->')) {
  throw new Error('web/template.html missing <!-- __APP_STYLES__ --> or <!-- __APP_BUNDLE__ --> placeholder');
}

const safeJs = bundledJs.replace(/<\/script/gi, '<\\/script');
const safeCss = css.replace(/<\/style/gi, '<\\/style');
const finalHtml = template
  .replace('<!-- __APP_STYLES__ -->', () => `<style>\n${safeCss}\n</style>`)
  .replace('<!-- __APP_BUNDLE__ -->', () => `<script>\n${safeJs}\n</script>`);

const htmlOut = path.join(DIST_DIR, 'app.html');
fs.writeFileSync(htmlOut, finalHtml, 'utf8');
console.log(`[build] UI  -> ${htmlOut} (${(Buffer.byteLength(finalHtml, 'utf8') / 1024).toFixed(1)} KiB)`);

// 2. Build self-contained Node MCP Server (CJS) so cloned repos run with zero node_modules!
const serverOut = path.join(DIST_DIR, 'server.cjs');
await esbuild.build({
  entryPoints: [path.join(ROOT, 'server', 'index.mjs')],
  bundle: true,
  minify: false,
  format: 'cjs',
  target: ['node20'],
  platform: 'node',
  outfile: serverOut,
  banner: {
    js: '/* Wanjian Workbench MCP App Server — bundled for zero-install repo clone */',
  },
});

const srvBytes = fs.statSync(serverOut).size;
console.log(`[build] MCP -> ${serverOut} (${(srvBytes / 1024).toFixed(1)} KiB)`);
