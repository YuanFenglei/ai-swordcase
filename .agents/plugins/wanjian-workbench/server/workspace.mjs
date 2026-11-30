import fs from 'node:fs';
import path from 'node:path';
import { execFile, execFileSync } from 'node:child_process';
import { promisify } from 'node:util';
import {
  classifyFile,
  extractMdSummary,
  parseAgentsHarness,
  parseBoardDataJs,
  parseMarkdownTables,
  parseRulesTable,
  parseSkill,
  parseTaskProcess,
  toPosix,
  widgetBadge,
} from './parsers.mjs';

const execFileAsync = promisify(execFile);

/**
 * Resolve PLUGIN_ROOT and REPO_ROOT purely via relative path — ZERO hardcoded machine paths.
 * Plugin lives at <repo_root>/.agents/plugins/wanjian-workbench/
 * Server runs from either server/index.mjs or dist/server.cjs (both 1 level below PLUGIN_ROOT).
 */
function resolveRoots() {
  const entryDir = typeof __dirname === 'string'
    ? __dirname
    : path.dirname(path.resolve(process.argv[1] || '.'));
  const pluginRoot = path.resolve(entryDir, '..');

  // Relative path up 3 levels: .agents/plugins/wanjian-workbench -> <repo_root>
  let repoRoot = path.resolve(pluginRoot, '..', '..', '..');

  // Fallback walk-up if launched from an unexpected nested location
  if (!fs.existsSync(path.join(repoRoot, 'AGENTS.md')) && !fs.existsSync(path.join(repoRoot, '.git'))) {
    let cursor = pluginRoot;
    for (let i = 0; i < 6; i++) {
      const parent = path.dirname(cursor);
      if (parent === cursor) break;
      cursor = parent;
      if (fs.existsSync(path.join(cursor, 'AGENTS.md')) || fs.existsSync(path.join(cursor, '.git'))) {
        repoRoot = cursor;
        break;
      }
    }
  }

  return { pluginRoot, repoRoot };
}

export const { pluginRoot: PLUGIN_ROOT, repoRoot: REPO_ROOT } = resolveRoots();

const IGNORED_SEGMENTS = new Set([
  '.git',
  'node_modules',
  '.godot',
  '__pycache__',
  '.vscode',
  '.idea',
  '临时备份',
  'dist',
]);

function isIgnoredRelPath(relPosix) {
  const parts = relPosix.split('/');
  for (let i = 0; i < parts.length; i++) {
    const seg = parts[i];
    if (IGNORED_SEGMENTS.has(seg)) {
      // Allow top-level or non-plugin files; ignore plugin build/node_modules
      if (seg === 'dist' && !relPosix.startsWith('.agents/plugins/')) continue;
      return true;
    }
  }
  if (relPosix.startsWith('.agents/plugins/wanjian-workbench/')) return true;
  if (relPosix.endsWith('.pyc') || relPosix.endsWith('.uid') || relPosix.endsWith('.import')) return true;
  return false;
}

/**
 * Safely resolve a repo-relative path to an absolute path, blocking traversal outside REPO_ROOT.
 */
export function resolveRepoFile(relPath) {
  const cleaned = toPosix(relPath);
  const abs = path.resolve(REPO_ROOT, cleaned);
  const relCheck = path.relative(REPO_ROOT, abs);
  if (relCheck.startsWith('..') || path.isAbsolute(relCheck)) {
    throw new Error(`路径越界：仅允许访问仓库根目录下的相对路径 (${relPath})`);
  }
  return { abs, rel: toPosix(relCheck) };
}

export function toFileUri(relPath) {
  const { abs } = resolveRepoFile(relPath);
  const norm = abs.replace(/\\/g, '/');
  return norm.startsWith('/') ? `file://${encodeURI(norm)}` : `file:///${encodeURI(norm)}`;
}

// ============================================================================
// Live Workspace Watcher & Recent Activity Ring Buffer
// ============================================================================

class WorkspaceWatcher {
  constructor() {
    this.revision = 1;
    this.recentEvents = [];
    this.watcher = null;
    this.debounceMap = new Map();
    this.seedInitialRecent();
    this.startWatch();
  }

  seedInitialRecent() {
    const candidates = [];
    const scanDir = (dir, depth = 0) => {
      if (depth > 4) return;
      let entries;
      try {
        entries = fs.readdirSync(dir, { withFileTypes: true });
      } catch {
        return;
      }
      for (const ent of entries) {
        const full = path.join(dir, ent.name);
        const rel = toPosix(path.relative(REPO_ROOT, full));
        if (isIgnoredRelPath(rel)) continue;
        if (ent.isDirectory()) {
          if (ent.name === '_local' || ent.name === 'remotion') continue;
          scanDir(full, depth + 1);
        } else if (ent.isFile()) {
          const ext = path.extname(ent.name).toLowerCase();
          if (!['.md', '.js', '.json', '.html', '.py', '.gd'].includes(ext)) continue;
          try {
            const st = fs.statSync(full);
            const widgetType = classifyFile(rel);
            candidates.push({
              relPath: rel,
              name: ent.name,
              widgetType,
              badge: widgetBadge(widgetType),
              eventType: 'existing',
              mtimeMs: st.mtimeMs,
              size: st.size,
            });
          } catch {
            // ignore
          }
        }
      }
    };
    scanDir(REPO_ROOT, 0);
    candidates.sort((a, b) => b.mtimeMs - a.mtimeMs);
    this.recentEvents = candidates.slice(0, 20);
  }

  startWatch() {
    try {
      this.watcher = fs.watch(REPO_ROOT, { recursive: true }, (eventType, filename) => {
        if (!filename) return;
        const rel = toPosix(String(filename));
        if (isIgnoredRelPath(rel)) return;

        // Debounce rapid double-writes from editors/agents
        const prev = this.debounceMap.get(rel);
        if (prev) clearTimeout(prev);
        this.debounceMap.set(
          rel,
          setTimeout(() => {
            this.debounceMap.delete(rel);
            this.recordChange(rel, eventType);
          }, 120),
        );
      });
      this.watcher.on('error', () => {
        // non-fatal on unsupported fs
      });
    } catch {
      // recursive watch unsupported on some platforms; manual refresh still works
    }
  }

  recordChange(relPath, eventType) {
    const abs = path.join(REPO_ROOT, relPath);
    let exists = false;
    let st = null;
    try {
      st = fs.statSync(abs);
      exists = st.isFile();
    } catch {
      exists = false;
    }

    if (!exists) {
      // File deleted or directory event
      if (st && st.isDirectory()) return;
      this.revision += 1;
      this.recentEvents = this.recentEvents.filter((e) => e.relPath !== relPath);
      return;
    }

    const widgetType = classifyFile(relPath);
    const entry = {
      relPath,
      name: path.basename(relPath),
      widgetType,
      badge: widgetBadge(widgetType),
      eventType: eventType === 'rename' ? 'created' : 'modified',
      mtimeMs: st.mtimeMs || Date.now(),
      size: st.size,
      live: true,
    };

    this.revision += 1;
    this.recentEvents = [entry, ...this.recentEvents.filter((e) => e.relPath !== relPath)].slice(0, 30);
  }

  getPollState() {
    return {
      revision: this.revision,
      latest: this.recentEvents[0] || null,
      liveCount: this.recentEvents.filter((e) => e.live).length,
      recentEvents: this.recentEvents.slice(0, 14),
    };
  }
}

export const watcher = new WorkspaceWatcher();

// ============================================================================
// Domain Data Loaders (Relative to REPO_ROOT)
// ============================================================================

function safeReadUtf8(absPath) {
  try {
    return fs.readFileSync(absPath, 'utf8');
  } catch {
    return null;
  }
}

function collectTasksIn(baseRel) {
  const tasksDir = baseRel ? path.join(REPO_ROOT, baseRel, 'tasks') : path.join(REPO_ROOT, 'tasks');
  if (!fs.existsSync(tasksDir) || !fs.statSync(tasksDir).isDirectory()) return [];
  const items = [];
  for (const ent of fs.readdirSync(tasksDir, { withFileTypes: true })) {
    if (!ent.isDirectory()) continue;
    const procAbs = path.join(tasksDir, ent.name, 'process.md');
    if (!fs.existsSync(procAbs)) continue;
    const rel = toPosix(path.relative(REPO_ROOT, procAbs));
    const raw = safeReadUtf8(procAbs);
    if (raw == null) continue;
    const st = fs.statSync(procAbs);
    const parsed = parseTaskProcess(raw, rel, path.join(tasksDir, ent.name));
    items.push({
      ...parsed,
      scope: baseRel || 'root',
      mtimeMs: st.mtimeMs,
    });
  }
  items.sort((a, b) => (b.date || '').localeCompare(a.date || '') || b.mtimeMs - a.mtimeMs);
  return items;
}

function collectFeaturesIn(baseRel) {
  const featDir = baseRel ? path.join(REPO_ROOT, baseRel, '功能') : path.join(REPO_ROOT, '功能');
  const result = {
    scope: baseRel || 'root',
    exists: false,
    indexRel: null,
    indexTables: [],
    overviewBoard: null,
    subBoards: [],
    adrs: [],
  };
  if (!fs.existsSync(featDir) || !fs.statSync(featDir).isDirectory()) return result;
  result.exists = true;

  const indexAbs = path.join(featDir, 'Index.md');
  if (fs.existsSync(indexAbs)) {
    result.indexRel = toPosix(path.relative(REPO_ROOT, indexAbs));
    result.indexTables = parseMarkdownTables(safeReadUtf8(indexAbs) || '');
  }

  const ovAbs = path.join(featDir, '看板.data.js');
  if (fs.existsSync(ovAbs)) {
    const rel = toPosix(path.relative(REPO_ROOT, ovAbs));
    result.overviewBoard = parseBoardDataJs(safeReadUtf8(ovAbs) || '', rel);
  }

  for (const ent of fs.readdirSync(featDir, { withFileTypes: true })) {
    if (!ent.isDirectory()) continue;
    if (ent.name === 'ADR') {
      const adrDir = path.join(featDir, 'ADR');
      for (const f of fs.readdirSync(adrDir)) {
        if (!f.endsWith('.md')) continue;
        const abs = path.join(adrDir, f);
        const rel = toPosix(path.relative(REPO_ROOT, abs));
        const meta = extractMdSummary(safeReadUtf8(abs) || '', f);
        result.adrs.push({ name: f, relPath: rel, title: meta.title, summary: meta.summary });
      }
      continue;
    }
    if (ent.name === '已废弃') continue;

    const subBoardAbs = path.join(featDir, ent.name, '看板.data.js');
    const hubAbs = path.join(featDir, ent.name, 'README.md');
    const hubRel = fs.existsSync(hubAbs) ? toPosix(path.relative(REPO_ROOT, hubAbs)) : null;
    if (fs.existsSync(subBoardAbs)) {
      const rel = toPosix(path.relative(REPO_ROOT, subBoardAbs));
      result.subBoards.push({
        featureName: ent.name,
        hubRel,
        ...parseBoardDataJs(safeReadUtf8(subBoardAbs) || '', rel),
      });
    }
  }

  // Also include the sample sub-board template under harness-template so user can preview it!
  if (baseRel === 'harness-template') {
    const sampleAbs = path.join(REPO_ROOT, 'harness-template', 'skills', 'html-deliverable', 'templates', '功能看板数据样例.data.js');
    if (fs.existsSync(sampleAbs)) {
      const rel = toPosix(path.relative(REPO_ROOT, sampleAbs));
      result.sampleBoard = parseBoardDataJs(safeReadUtf8(sampleAbs) || '', rel);
    }
  }

  return result;
}

function collectExperiences() {
  const knowledgeDocs = [];
  const knowledgeDir = path.join(REPO_ROOT, 'knowledge');
  if (fs.existsSync(knowledgeDir)) {
    for (const f of fs.readdirSync(knowledgeDir)) {
      if (!f.endsWith('.md')) continue;
      const abs = path.join(knowledgeDir, f);
      const rel = toPosix(path.relative(REPO_ROOT, abs));
      const raw = safeReadUtf8(abs) || '';
      const st = fs.statSync(abs);
      const meta = extractMdSummary(raw, f.replace(/\.md$/, ''));
      knowledgeDocs.push({
        id: `KB:${f}`,
        kind: f === 'README.md' ? '约定' : '知识库',
        title: meta.title,
        summary: meta.summary,
        relPath: rel,
        mtimeMs: st.mtimeMs,
        scope: 'root',
      });
    }
  }

  // Also scan root 经验/ AND harness-template/经验/
  const expEntries = [];
  const expDocs = [];
  for (const baseRel of ['', 'harness-template']) {
    const expDir = baseRel ? path.join(REPO_ROOT, baseRel, '经验') : path.join(REPO_ROOT, '经验');
    if (!fs.existsSync(expDir)) continue;

    const jsonAbs = path.join(expDir, '检索', '条目.json');
    if (fs.existsSync(jsonAbs)) {
      try {
        const parsed = JSON.parse(safeReadUtf8(jsonAbs) || '{"entries":[]}');
        for (const e of parsed.entries || []) {
          expEntries.push({ ...e, scope: baseRel || 'root', indexRel: toPosix(path.relative(REPO_ROOT, jsonAbs)) });
        }
      } catch {
        // ignore malformed
      }
    }

    for (const f of fs.readdirSync(expDir)) {
      if (!f.endsWith('.md')) continue;
      const abs = path.join(expDir, f);
      const rel = toPosix(path.relative(REPO_ROOT, abs));
      const raw = safeReadUtf8(abs) || '';
      const meta = extractMdSummary(raw, f.replace(/\.md$/, ''));
      expDocs.push({
        name: f,
        title: meta.title,
        summary: meta.summary,
        relPath: rel,
        scope: baseRel || 'root',
      });
    }
  }

  return {
    knowledgeDocs,
    expEntries,
    expDocs,
  };
}

function collectSkills() {
  const skills = [];
  for (const { baseRel, scope } of [
    { baseRel: 'skills', scope: '万剑匣' },
    { baseRel: 'harness-template/skills', scope: 'Harness 模板' },
  ]) {
    const dir = path.join(REPO_ROOT, baseRel);
    if (!fs.existsSync(dir)) continue;
    for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
      if (!ent.isDirectory() || ent.name === 'vendor') continue;
      const skillMd = path.join(dir, ent.name, 'SKILL.md');
      if (fs.existsSync(skillMd)) {
        const rel = toPosix(path.relative(REPO_ROOT, skillMd));
        skills.push(parseSkill(skillMd, rel, scope));
      }
    }
  }
  return skills;
}

function collectProjects() {
  const projects = [];
  const projDir = path.join(REPO_ROOT, 'projects');
  if (fs.existsSync(projDir)) {
    for (const ent of fs.readdirSync(projDir, { withFileTypes: true })) {
      if (!ent.isDirectory()) continue;
      const dir = path.join(projDir, ent.name);
      const canonAbs = path.join(dir, 'canon.md');
      const hasCanon = fs.existsSync(canonAbs);
      const canonMeta = hasCanon ? extractMdSummary(safeReadUtf8(canonAbs) || '', ent.name) : null;

      const docs = [];
      const docsDir = path.join(dir, 'docs');
      if (fs.existsSync(docsDir)) {
        for (const f of fs.readdirSync(docsDir)) {
          const abs = path.join(docsDir, f);
          if (fs.statSync(abs).isFile() && /\.(md|html|json)$/i.test(f)) {
            docs.push({
              name: f,
              relPath: toPosix(path.relative(REPO_ROOT, abs)),
              widgetType: classifyFile(toPosix(path.relative(REPO_ROOT, abs))),
            });
          }
        }
      }

      projects.push({
        name: ent.name,
        isTemplate: ent.name.startsWith('_'),
        relDir: toPosix(path.relative(REPO_ROOT, dir)),
        canonRel: hasCanon ? toPosix(path.relative(REPO_ROOT, canonAbs)) : null,
        summary: canonMeta?.summary || (docs.length ? `包含 ${docs.length} 份设计文档` : '游戏项目目录'),
        docs,
        hasGodot: fs.existsSync(path.join(dir, 'src', 'game', 'project.godot')),
      });
    }
  }

  // Root-level HTML deliverables & game workflow docs
  const deliverables = [];
  for (const f of fs.readdirSync(REPO_ROOT)) {
    const abs = path.join(REPO_ROOT, f);
    if (!fs.statSync(abs).isFile()) continue;
    if (f.endsWith('.html') || (f.endsWith('.md') && !['AGENTS.md', 'CLAUDE.md', 'README.md'].includes(f))) {
      const rel = toPosix(f);
      const widgetType = classifyFile(rel);
      deliverables.push({
        name: f,
        relPath: rel,
        widgetType,
        badge: widgetBadge(widgetType),
        size: fs.statSync(abs).size,
      });
    }
  }

  // Retrospectives (复盘/)
  const reviews = [];
  const revDir = path.join(REPO_ROOT, '复盘');
  if (fs.existsSync(revDir)) {
    for (const ent of fs.readdirSync(revDir, { withFileTypes: true })) {
      if (!ent.isDirectory()) continue;
      const subDir = path.join(revDir, ent.name);
      const files = [];
      for (const f of fs.readdirSync(subDir)) {
        const abs = path.join(subDir, f);
        if (fs.statSync(abs).isFile() && /\.(md|html|tsx)$/i.test(f)) {
          files.push({ name: f, relPath: toPosix(path.relative(REPO_ROOT, abs)) });
        }
      }
      reviews.push({ name: ent.name, files });
    }
  }

  return { projects, deliverables, reviews };
}

function collectHarnessBlueprint() {
  const rootAgentsAbs = path.join(REPO_ROOT, 'AGENTS.md');
  const rootAgents = fs.existsSync(rootAgentsAbs)
    ? parseAgentsHarness(safeReadUtf8(rootAgentsAbs) || '', 'AGENTS.md')
    : null;

  const tplRoot = path.join(REPO_ROOT, 'harness-template');
  const hasTemplate = fs.existsSync(tplRoot);
  if (!hasTemplate) {
    return { hasTemplate: false, rootAgents };
  }

  const tplAgentsRaw = safeReadUtf8(path.join(tplRoot, 'AGENTS.md')) || '';
  const tplClaudeRaw = safeReadUtf8(path.join(tplRoot, 'CLAUDE.md')) || '';
  const tplRulesRaw = safeReadUtf8(path.join(tplRoot, '规则.md')) || '';
  const tplIndexRaw = safeReadUtf8(path.join(tplRoot, 'index.md')) || '';
  const codeMapRaw = safeReadUtf8(path.join(tplRoot, '代码地图', 'index.md')) || '';
  const docMapRaw = safeReadUtf8(path.join(tplRoot, '资料地图', 'index.md')) || '';

  const modules = [
    { key: 'entry', name: '入口与路由', path: 'harness-template/AGENTS.md', desc: '动作路由 + 硬底线（AGENTS.md / CLAUDE.md 双端同步）', badge: 'ENTRY' },
    { key: 'rules', name: '规则边界总线', path: 'harness-template/规则.md', desc: '任务留痕判定表、Skill 激活门禁、通用验收口径', badge: 'RULES' },
    { key: 'process', name: '工作流正文', path: 'harness-template/流程.md', desc: '经验采纳协议、单文件 process.md、功能先行、看板回写', badge: 'FLOW' },
    { key: 'features', name: '功能总纲与看板', path: 'harness-template/功能/Index.md', desc: '跨 task 复杂功能总纲、ADR 决策与三栏进度看板', badge: 'BOARD' },
    { key: 'tasks', name: '单文件 Task 留痕', path: 'harness-template/tasks/README.md', desc: '动工边界懒建 process.md + 活快照 + 决策/纠偏/根因/验收/风险 + 末尾已改范围 + _local/', badge: 'TASK' },
    { key: 'exp', name: '多维经验库', path: 'harness-template/经验/index.md', desc: '分类准入经验 + search.py 零依赖多维渐进检索', badge: 'EXP' },
    { key: 'maps', name: '代码与资料地图', path: 'harness-template/代码地图/index.md', desc: '符号入口表与资料导航表，避免全仓扫描', badge: 'MAP' },
    { key: 'vcs', name: '版本控制护栏', path: 'harness-template/版本控制.md', desc: 'Git/SVN 读写安全边界、提交授权与凭据红线', badge: 'VCS' },
  ];

  return {
    hasTemplate: true,
    rootAgents,
    agentsClaudeSynced: tplAgentsRaw.length > 0 && tplAgentsRaw === tplClaudeRaw,
    templateAgents: parseAgentsHarness(tplAgentsRaw, 'harness-template/AGENTS.md'),
    rulesTable: parseRulesTable(tplRulesRaw, 'harness-template/规则.md'),
    indexTables: parseMarkdownTables(tplIndexRaw),
    codeMapRel: 'harness-template/代码地图/index.md',
    codeMapTables: parseMarkdownTables(codeMapRaw),
    docMapRel: 'harness-template/资料地图/index.md',
    docMapTables: parseMarkdownTables(docMapRaw),
    modules,
  };
}

/**
 * Build a shallow bounded file tree for the "全部文件" explorer tab.
 */
export function buildFileTree(maxDepth = 3) {
  const walk = (absDir, depth) => {
    if (depth > maxDepth) return [];
    let entries;
    try {
      entries = fs.readdirSync(absDir, { withFileTypes: true });
    } catch {
      return [];
    }
    const dirs = [];
    const files = [];
    for (const ent of entries) {
      const full = path.join(absDir, ent.name);
      const rel = toPosix(path.relative(REPO_ROOT, full));
      if (isIgnoredRelPath(rel)) continue;
      if (ent.isDirectory()) {
        if (ent.name === 'remotion' || ent.name === 'src' && rel.includes('projects/')) {
          dirs.push({ name: ent.name, relPath: rel, isDir: true, children: [], collapsedHint: true });
          continue;
        }
        dirs.push({
          name: ent.name,
          relPath: rel,
          isDir: true,
          children: walk(full, depth + 1),
        });
      } else if (ent.isFile()) {
        const widgetType = classifyFile(rel);
        files.push({
          name: ent.name,
          relPath: rel,
          isDir: false,
          widgetType,
          badge: widgetBadge(widgetType),
        });
      }
    }
    dirs.sort((a, b) => a.name.localeCompare(b.name, 'zh-CN'));
    files.sort((a, b) => a.name.localeCompare(b.name, 'zh-CN'));
    return [...dirs, ...files];
  };

  return walk(REPO_ROOT, 0);
}

/**
 * Assemble the full workbench overview snapshot (compact, well under 1 MiB).
 */
export function getWorkspaceSnapshot() {
  const rootTasks = collectTasksIn('');
  const tplTasks = collectTasksIn('harness-template');
  const rootFeatures = collectFeaturesIn('');
  const tplFeatures = collectFeaturesIn('harness-template');
  const experiences = collectExperiences();
  const skills = collectSkills();
  const world = collectProjects();
  const harness = collectHarnessBlueprint();
  const poll = watcher.getPollState();

  const featureCount = Math.max(
    rootFeatures.overviewBoard?.data?.features?.length || 0,
    rootFeatures.subBoards.length,
  );

  return {
    repoName: path.basename(REPO_ROOT),
    revision: poll.revision,
    recentEvents: poll.recentEvents,
    tasks: [...rootTasks, ...tplTasks],
    features: {
      root: rootFeatures,
      template: tplFeatures,
    },
    experiences,
    skills,
    world,
    harness,
    counts: {
      features: featureCount,
      tasks: rootTasks.length + tplTasks.length,
      knowledge: experiences.knowledgeDocs.length + experiences.expEntries.length,
      skills: skills.length,
      projects: world.projects.filter((p) => !p.isTemplate).length,
      routes: (harness.templateAgents?.routes?.length || 0) + (harness.rootAgents?.principles?.length || 0),
    },
  };
}

let cachedGitBin = null;
function resolveGitBinary() {
  if (cachedGitBin) return cachedGitBin;
  const binName = process.platform === 'win32' ? 'git.exe' : 'git';
  const dirs = String(process.env.PATH || process.env.Path || '')
    .split(path.delimiter)
    .map((d) => d.trim().replace(/^"|"$/g, ''))
    .filter(Boolean);
  for (const dir of dirs) {
    const candidate = path.join(dir, binName);
    if (fs.existsSync(candidate)) {
      cachedGitBin = candidate;
      return cachedGitBin;
    }
  }
  cachedGitBin = 'git';
  return cachedGitBin;
}

/**
 * Read-only Git commit association for a task: matches commits referencing the task folder
 * in their commit message (e.g., "Task: tasks/...") OR modifying files under the task directory.
 */
export function collectTaskGitCommits(taskDirRel, limit = 12) {
  const cleanDir = toPosix(taskDirRel).replace(/\/+$/, '');
  if (!cleanDir) return [];
  const folderName = path.posix.basename(cleanDir);
  const FMT = '__COMMIT__%H%x1f%h%x1f%ad%x1f%an%x1f%s';
  const gitBin = resolveGitBinary();

  const runReadOnlyGit = (args) => {
    try {
      return execFileSync(gitBin, ['-C', REPO_ROOT, '-c', 'core.quotepath=false', ...args], {
        encoding: 'utf8',
        timeout: 3000,
        windowsHide: true,
        stdio: ['ignore', 'pipe', 'ignore'],
      });
    } catch {
      return '';
    }
  };

  const parseLogOutput = (raw, matchBy) => {
    const out = [];
    if (!raw) return out;
    const chunks = raw.split('__COMMIT__').filter((c) => c.trim());
    for (const chunk of chunks) {
      const lines = chunk.split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
      if (!lines.length) continue;
      const fields = lines[0].split('\x1f');
      if (fields.length < 5) continue;
      const statLine = lines.slice(1).find((l) => /\d+\s+file/.test(l)) || '';
      out.push({
        sha: fields[0],
        shortSha: fields[1],
        date: fields[2],
        author: fields[3],
        subject: fields.slice(4).join(' '),
        stat: statLine,
        matchBy,
      });
    }
    return out;
  };

  const byTrailer = parseLogOutput(
    runReadOnlyGit([
      'log',
      '-n',
      String(limit),
      '--date=format:%Y-%m-%d %H:%M',
      '--fixed-strings',
      `--grep=${folderName}`,
      `--format=${FMT}`,
      '--shortstat',
    ]),
    'trailer',
  );

  const byPath = parseLogOutput(
    runReadOnlyGit([
      'log',
      '-n',
      String(limit),
      '--date=format:%Y-%m-%d %H:%M',
      `--format=${FMT}`,
      '--shortstat',
      '--',
      cleanDir,
    ]),
    'path',
  );

  const merged = new Map();
  for (const item of [...byTrailer, ...byPath]) {
    const existing = merged.get(item.sha);
    if (!existing) {
      merged.set(item.sha, item);
    } else if (existing.matchBy !== item.matchBy) {
      existing.matchBy = 'both';
    }
  }

  return [...merged.values()]
    .sort((a, b) => (b.date || '').localeCompare(a.date || ''))
    .slice(0, limit);
}

/**
 * Open any repo-relative file and return both raw content and dedicated structured widget payload.
 */
export function inspectFile(relPath) {
  const { abs, rel } = resolveRepoFile(relPath);
  if (!fs.existsSync(abs) || !fs.statSync(abs).isFile()) {
    throw new Error(`文件不存在：${rel}`);
  }
  const st = fs.statSync(abs);
  if (st.size > 512 * 1024) {
    throw new Error(`文件过大（${Math.round(st.size / 1024)} KiB），请直接在编辑器中查看`);
  }
  const raw = fs.readFileSync(abs, 'utf8');
  const widgetType = classifyFile(rel);
  const badge = widgetBadge(widgetType);

  let structured = null;
  if (widgetType === 'task-process') {
    structured = parseTaskProcess(raw, rel, path.dirname(abs));
    structured.gitCommits = collectTaskGitCommits(structured.taskDirRel || path.posix.dirname(rel));
  } else if (widgetType === 'feature-board') {
    structured = parseBoardDataJs(raw, rel);
  } else if (widgetType === 'feature-index' || widgetType === 'harness-map') {
    structured = { tables: parseMarkdownTables(raw) };
  } else if (widgetType === 'harness-rule') {
    if (path.basename(rel) === '规则.md') {
      structured = parseRulesTable(raw, rel);
    } else if (path.basename(rel) === 'AGENTS.md' || path.basename(rel) === 'CLAUDE.md') {
      structured = parseAgentsHarness(raw, rel);
    }
  } else if (widgetType === 'skill') {
    structured = parseSkill(abs, rel, rel.startsWith('harness-template/') ? 'Harness 模板' : '万剑匣');
  } else if (widgetType === 'experience-index') {
    try {
      structured = JSON.parse(raw);
    } catch {
      structured = { entries: [] };
    }
  }

  return {
    relPath: rel,
    name: path.basename(rel),
    fileUri: toFileUri(rel),
    widgetType,
    badge,
    size: st.size,
    mtimeMs: st.mtimeMs,
    raw,
    structured,
  };
}

/**
 * Save edited text file back to disk (strictly within REPO_ROOT).
 */
export function saveRepoFile(relPath, content) {
  const { abs, rel } = resolveRepoFile(relPath);
  if (typeof content !== 'string') throw new Error('保存内容必须为文本');
  if (isIgnoredRelPath(rel)) throw new Error(`禁止写入受保护或忽略目录：${rel}`);

  // Preserve UTF-8 BOM if original file had one
  let hasBom = false;
  if (fs.existsSync(abs)) {
    const buf = fs.readFileSync(abs);
    hasBom = buf.length >= 3 && buf[0] === 0xef && buf[1] === 0xbb && buf[2] === 0xbf;
  }
  const clean = content.replace(/^\uFEFF/, '');
  fs.writeFileSync(abs, hasBom ? `\uFEFF${clean}` : clean, 'utf8');
  watcher.recordChange(rel, 'change');
  return {
    saved: true,
    relPath: rel,
    revision: watcher.revision,
  };
}

/**
 * Run the 3 official Harness health-check scripts inside ./harness-template (relative path!).
 */
export async function runHarnessHealthChecks(targetRel = 'harness-template') {
  const cwd = targetRel ? resolveRepoFile(targetRel).abs : REPO_ROOT;
  if (!fs.existsSync(cwd)) {
    return { ok: false, targetRel, checks: [{ name: '目录检查', ok: false, output: `目录不存在: ${targetRel}` }] };
  }

  const specs = [
    {
      id: 'exp-check',
      name: '经验检索索引校验',
      cmd: 'python 经验/检索/search.py --check',
      args: ['经验/检索/search.py', '--check'],
    },
    {
      id: 'overview-check',
      name: '功能总纲一致性校验',
      cmd: 'python skills/feature-overview/scripts/校验并同步总纲.py --check',
      args: ['skills/feature-overview/scripts/校验并同步总纲.py', '--check'],
    },
    {
      id: 'board-check',
      name: '看板数据契约校验',
      cmd: 'python skills/board-contract/scripts/校验功能数据.py',
      args: ['skills/board-contract/scripts/校验功能数据.py'],
    },
  ];

  const checks = [];
  for (const spec of specs) {
    const scriptAbs = path.join(cwd, spec.args[0]);
    if (!fs.existsSync(scriptAbs)) {
      checks.push({ id: spec.id, name: spec.name, cmd: spec.cmd, ok: false, skipped: true, output: `脚本不存在：${spec.args[0]}` });
      continue;
    }
    try {
      const { stdout, stderr } = await execFileAsync('python', spec.args, {
        cwd,
        timeout: 12000,
        shell: process.platform === 'win32',
        windowsHide: true,
        env: { ...process.env, PYTHONIOENCODING: 'utf-8', PYTHONUTF8: '1' },
      });
      checks.push({
        id: spec.id,
        name: spec.name,
        cmd: spec.cmd,
        ok: true,
        output: (stdout || stderr || 'OK').trim(),
      });
    } catch (err) {
      checks.push({
        id: spec.id,
        name: spec.name,
        cmd: spec.cmd,
        ok: false,
        output: ((err.stdout || '') + '\n' + (err.stderr || err.message)).trim(),
      });
    }
  }

  // Sync check: AGENTS.md === CLAUDE.md
  const aPath = path.join(cwd, 'AGENTS.md');
  const cPath = path.join(cwd, 'CLAUDE.md');
  if (fs.existsSync(aPath) && fs.existsSync(cPath)) {
    const same = fs.readFileSync(aPath).equals(fs.readFileSync(cPath));
    checks.push({
      id: 'agents-sync',
      name: 'AGENTS.md / CLAUDE.md 同步检查',
      cmd: 'byte-compare AGENTS.md CLAUDE.md',
      ok: same,
      output: same ? '字节完全一致' : '检测到内容差异，请同步 AGENTS.md 与 CLAUDE.md',
    });
  }

  return {
    ok: checks.every((c) => c.ok),
    targetRel: targetRel || '.',
    checkedAt: new Date().toISOString(),
    checks,
  };
}
