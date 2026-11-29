import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import esbuild from 'esbuild';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT = path.resolve(__dirname, '..');

const result = await esbuild.build({
  entryPoints: [path.join(ROOT, 'web', 'app.js')],
  bundle: true,
  minify: true,
  format: 'iife',
  target: ['es2022'],
  write: false,
  platform: 'browser',
});

const bundledJs = result.outputFiles[0].text;
const template = fs.readFileSync(path.join(ROOT, 'web', 'template.html'), 'utf8');

if (!template.includes('<!-- __APP_BUNDLE__ -->')) {
  throw new Error('web/template.html missing <!-- __APP_BUNDLE__ --> placeholder');
}

// Escape </script> inside bundled JS and use function replacer so "$`" / "$&" in JS are never expanded!
const safeJs = bundledJs.replace(/<\/script/gi, '<\\/script');
const finalHtml = template.replace('<!-- __APP_BUNDLE__ -->', () => `<script>\n${safeJs}\n</script>`);

fs.mkdirSync(path.join(ROOT, 'dist'), { recursive: true });
const outPath = path.join(ROOT, 'dist', 'app.html');
fs.writeFileSync(outPath, finalHtml, 'utf8');

const kb = (Buffer.byteLength(finalHtml, 'utf8') / 1024).toFixed(1);
console.log(`[build] wrote ${outPath} (${kb} KiB)`);
