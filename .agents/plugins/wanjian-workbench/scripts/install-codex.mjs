import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';

// Codex caches installed plugins. Keep only connection metadata in that cache
// so the file watcher, editor and UI always use this checkout.
const pluginRoot = fileURLToPath(new URL('../', import.meta.url));
const manifest = JSON.parse(fs.readFileSync(path.join(pluginRoot, 'plugin.json'), 'utf8'));
const server = path.join(pluginRoot, 'dist', 'server.cjs');
fs.accessSync(server);
fs.accessSync(path.join(pluginRoot, 'dist', 'app.html'));

const marketName = 'wanjian-local';
const market = path.join(process.env.LOCALAPPDATA || os.homedir(), 'wanjian-codex-marketplace');
const adapter = path.join(market, 'plugins', manifest.name);
function writeJson(file, data) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(data, null, 2) + '\n', 'utf8');
}

writeJson(path.join(adapter, '.codex-plugin', 'plugin.json'), {
  name: manifest.name,
  version: manifest.version,
  description: manifest.description,
  mcpServers: './.mcp.json',
  interface: {
    displayName: manifest.displayName,
    shortDescription: '查看本地万剑匣仓库的看板、任务与知识库',
    category: 'Productivity',
    defaultPrompt: ['打开万剑匣工作台'],
  },
});
writeJson(path.join(adapter, '.mcp.json'), {
  mcpServers: { wanjian_workbench: {
    type: 'stdio', command: process.execPath, args: ['--no-warnings', server], cwd: pluginRoot,
  } },
});
writeJson(path.join(market, '.agents', 'plugins', 'marketplace.json'), {
  name: marketName,
  interface: { displayName: '万剑匣' },
  plugins: [{
    name: manifest.name,
    source: { source: 'local', path: './plugins/' + manifest.name },
    policy: { installation: 'AVAILABLE', authentication: 'ON_INSTALL' },
    category: 'Productivity',
  }],
});
for (const args of [['marketplace', 'add', market], ['add', manifest.name + '@' + marketName]]) {
  execFileSync('codex', ['plugin', ...args], { stdio: 'inherit' });
}
