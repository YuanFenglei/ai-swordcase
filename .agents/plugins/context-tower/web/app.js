import {
  App,
  applyDocumentTheme,
  applyHostStyleVariables,
} from '@modelcontextprotocol/ext-apps/app-with-deps';

// =========================================================================
// 1. Color & Type Classification
// =========================================================================
const TYPE_META = {
  doc:     { label: '文档',     color: '#f59e0b', border: '#fcd34d', bg: 'rgba(245,158,11,0.92)' },
  code:    { label: '脚本',     color: '#3b82f6', border: '#93c5fd', bg: 'rgba(59,130,246,0.92)' },
  config:  { label: '配置',     color: '#a855f7', border: '#d8b4fe', bg: 'rgba(168,85,247,0.92)' },
  cmd:     { label: '命令/检索', color: '#64748b', border: '#94a3b8', bg: 'rgba(100,116,139,0.88)' },
  summary: { label: '压缩摘要', color: '#10b981', border: '#6ee7b7', bg: 'rgba(16,185,129,0.92)' },
  base:    { label: '系统基座', color: '#334155', border: '#475569', bg: 'rgba(51,65,85,0.95)' },
};

const DIR_PALETTE = ['#38bdf8', '#f472b6', '#a3e635', '#fb923c', '#c084fc', '#2dd4bf', '#facc15'];

function hashColor(str) {
  let h = 0;
  for (let i = 0; i < str.length; i++) h = (h * 31 + str.charCodeAt(i)) | 0;
  return DIR_PALETTE[Math.abs(h) % DIR_PALETTE.length];
}

function classifyFile(filePath, toolName = '') {
  if (toolName === 'run_command' || toolName === 'search_web') return 'cmd';
  const ext = (String(filePath || '').split('.').pop() || '').toLowerCase();
  if (['md', 'txt', 'pdf', 'doc', 'docx', 'rst', 'org', 'log'].includes(ext)) return 'doc';
  if (['py', 'ts', 'tsx', 'js', 'jsx', 'mjs', 'cjs', 'lua', 'sh', 'ps1', 'bat', 'go', 'rs', 'cpp', 'c', 'h', 'java', 'cs', 'html', 'css'].includes(ext)) return 'code';
  if (['json', 'jsonl', 'yaml', 'yml', 'toml', 'ini', 'xml', 'csv', 'pbtxt', 'env', 'cfg'].includes(ext)) return 'config';
  return 'cmd';
}

function getBasename(p) {
  const clean = String(p || '').replace(/\\/g, '/').replace(/^"|"$/g, '');
  const parts = clean.split('/').filter(Boolean);
  return parts[parts.length - 1] || clean || 'unknown';
}

function getDirname(p) {
  const clean = String(p || '').replace(/\\/g, '/').replace(/^"|"$/g, '');
  const parts = clean.split('/').filter(Boolean);
  if (parts.length <= 1) return '(root)';
  return parts.slice(-3, -1).join('/');
}

function escapeHtml(s) {
  return String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

function unquote(val) {
  return String(val ?? '').trim().replace(/^"|"$/g, '').replace(/\\n/g, ' ').replace(/\s+/g, ' ').trim();
}

function toFileUri(localPath) {
  const norm = String(localPath || '').replace(/\\/g, '/');
  if (/^[a-zA-Z]:\//.test(norm)) {
    return 'file:///' + encodeURI(norm);
  }
  if (norm.startsWith('/')) {
    return 'file://' + encodeURI(norm);
  }
  return '';
}

// =========================================================================
// 2. Demo Session & Client-side Drag-and-Drop Fallback Parser
// =========================================================================
function buildDemoSession() {
  return {
    id: '__demo__',
    title: '演示剧本：角色技能系统重构（含压缩崩塌）',
    source: '演示数据',
    modelName: '',
    turns: [
      {
        turnIndex: 0, label: '第 1 轮 · 了解架构', prompt: '先帮我梳理技能系统的文档和入口配置',
        totalTokens: 16000, isCompaction: false,
        items: [
          { name: 'SKILL_SYSTEM_DESIGN.md', path: 'docs/combat/SKILL_SYSTEM_DESIGN.md', type: 'doc', action: 'read', tokens: 7000 },
          { name: 'skill_manifest.json', path: 'config/combat/skill_manifest.json', type: 'config', action: 'read', tokens: 4000 },
        ],
      },
      {
        turnIndex: 1, label: '第 2 轮 · 读取核心脚本', prompt: '查看技能释放与冷却计算逻辑',
        totalTokens: 39000, isCompaction: false,
        items: [
          { name: 'skill_caster.lua', path: 'scripts/combat/skill_caster.lua', type: 'code', action: 'read', tokens: 13000 },
          { name: 'cooldown_mgr.lua', path: 'scripts/combat/cooldown_mgr.lua', type: 'code', action: 'read', tokens: 10000 },
        ],
      },
      {
        turnIndex: 2, label: '第 3 轮 · 检查 Buff 表', prompt: '把 buff 数值表和策划文档对照看一下',
        totalTokens: 68000, isCompaction: false,
        items: [
          { name: 'buff_table.csv', path: 'config/combat/buff_table.csv', type: 'config', action: 'read', tokens: 17000 },
          { name: 'BUFF_RULES.md', path: 'docs/combat/BUFF_RULES.md', type: 'doc', action: 'read', tokens: 12000 },
        ],
      },
      {
        turnIndex: 3, label: '第 4 轮 · 排查客户端表现', prompt: '查一下特效绑定脚本与时间轴',
        totalTokens: 100000, isCompaction: false,
        items: [
          { name: 'vfx_timeline.ts', path: 'client/vfx/vfx_timeline.ts', type: 'code', action: 'read', tokens: 19000 },
          { name: 'vfx_presets.yaml', path: 'client/vfx/vfx_presets.yaml', type: 'config', action: 'read', tokens: 13000 },
        ],
      },
      {
        turnIndex: 4, label: '第 5 轮 · 跑单测定位 Bug', prompt: '运行战斗回归测试看看哪些用例挂了',
        totalTokens: 129000, isCompaction: false,
        items: [
          { name: 'pytest combat_suite', path: 'terminal/pytest combat_suite', type: 'cmd', action: 'run', tokens: 18000 },
          { name: 'skill_caster.lua', path: 'scripts/combat/skill_caster.lua', type: 'code', action: 'edit', tokens: 11000 },
        ],
      },
      {
        turnIndex: 5, label: '第 6 轮 · 补齐边界处理', prompt: '修改冷却管理器并同步更新配置表',
        totalTokens: 160000, isCompaction: false,
        items: [
          { name: 'cooldown_mgr.lua', path: 'scripts/combat/cooldown_mgr.lua', type: 'code', action: 'edit', tokens: 17000 },
          { name: 'skill_manifest.json', path: 'config/combat/skill_manifest.json', type: 'config', action: 'edit', tokens: 14000 },
        ],
      },
      {
        turnIndex: 6, label: '第 7 轮 · 读取大日志排查', prompt: '拉一下线上战斗回放日志确认残留问题',
        totalTokens: 188000, isCompaction: false,
        items: [
          { name: 'combat_replay_0921.log', path: 'logs/combat_replay_0921.log', type: 'doc', action: 'read', tokens: 28000 },
        ],
      },
      {
        turnIndex: 7, label: '第 8 轮 · 💥 触发上下文压缩', prompt: '/compact 压缩前 7 轮历史，保留核心结论与改动清单',
        totalTokens: 28000, isCompaction: true,
        summaryNote: '已将前 7 轮（188K）压缩为 28K 摘要基座：\n• 已定位并修复 skill_caster.lua 与 cooldown_mgr.lua 边界问题\n• 保留 6 个核心文件路径与回归测试结论',
        items: [
          {
            name: '压缩摘要基座 #1 (原 188K → 28K)',
            path: 'checkpoint/era-1-summary',
            type: 'summary',
            action: 'compact',
            tokens: 24000,
            summaryText: '已将前 7 轮（188K）压缩为 28K 摘要基座：\n• 已定位并修复 skill_caster.lua 与 cooldown_mgr.lua 边界问题\n• 保留 6 个核心文件路径与回归测试结论',
          },
        ],
      },
      {
        turnIndex: 8, label: '第 9 轮 · 压缩后继续验证', prompt: '重新读取修改后的技能脚本与新测试用例',
        totalTokens: 57000, isCompaction: false,
        items: [
          { name: 'skill_caster.lua', path: 'scripts/combat/skill_caster.lua', type: 'code', action: 'read', tokens: 16000 },
          { name: 'test_skill_combo.py', path: 'tests/combat/test_skill_combo.py', type: 'code', action: 'write', tokens: 13000 },
        ],
      },
      {
        turnIndex: 9, label: '第 10 轮 · 联调特效脚本', prompt: '同步修改客户端特效时间轴触发点',
        totalTokens: 85000, isCompaction: false,
        items: [
          { name: 'vfx_timeline.ts', path: 'client/vfx/vfx_timeline.ts', type: 'code', action: 'edit', tokens: 18000 },
          { name: 'vfx_presets.yaml', path: 'client/vfx/vfx_presets.yaml', type: 'config', action: 'read', tokens: 10000 },
        ],
      },
      {
        turnIndex: 10, label: '第 11 轮 · 更新设计文档', prompt: '把新规则写回文档并跑最终验证',
        totalTokens: 110000, isCompaction: false,
        items: [
          { name: 'SKILL_SYSTEM_DESIGN.md', path: 'docs/combat/SKILL_SYSTEM_DESIGN.md', type: 'doc', action: 'edit', tokens: 14000 },
          { name: 'pytest combat_suite (PASS)', path: 'terminal/pytest combat_suite', type: 'cmd', action: 'run', tokens: 11000 },
        ],
      },
    ],
  };
}

function extractSystemTaskTitle(content) {
  const raw = String(content || '');
  if (!raw || /<latest_browser_step_result\b/i.test(raw) || /Reminder:\s*work efficiently/i.test(raw)) return '';
  const msgMatch = raw.match(/\[Message\][^\n]*?\bcontent=([\s\S]+)/);
  if (msgMatch) return msgMatch[1].replace(/<\/SYSTEM_MESSAGE>[\s\S]*$/i, '').replace(/\s+/g, ' ').trim().slice(0, 68);
  const tagMatch = raw.match(/<SYSTEM_MESSAGE>\s*([\s\S]*?)\s*<\/SYSTEM_MESSAGE>/i);
  return (tagMatch ? tagMatch[1] : raw).replace(/\s+/g, ' ').trim().slice(0, 68);
}

function parseTranscriptClient(text, filename = 'transcript.jsonl') {
  const lines = text.split(/\r?\n/).filter((l) => l.trim());
  const events = [];
  for (const l of lines) {
    try { events.push(JSON.parse(l)); } catch (_) {}
  }
  if (!events.length) throw new Error('未能解析出有效的 JSONL 记录');

  const turns = [];
  let currentPrompt = '初始会话';
  let hasUserInput = false;
  let detectedModel = '';
  let prevTotal = 0;
  let pendingCheckpoint = null;
  let checkpointSeq = 0;

  for (const ev of events) {
    if (ev.type === 'USER_INPUT') {
      hasUserInput = true;
      const m = String(ev.content || '').match(/<USER_REQUEST>\s*([\s\S]*?)\s*<\/USER_REQUEST>/);
      currentPrompt = (m ? m[1] : String(ev.content || '')).replace(/\s+/g, ' ').trim().slice(0, 68) || '用户输入';
    } else if (ev.type === 'SYSTEM_MESSAGE') {
      const sysTitle = extractSystemTaskTitle(ev.content);
      if (sysTitle && (!hasUserInput || currentPrompt === '初始会话')) currentPrompt = `[子代理] ${sysTitle}`;
    } else if (ev.type === 'CHECKPOINT') {
      checkpointSeq++;
      pendingCheckpoint = { seq: checkpointSeq, stepIndex: ev.step_index, content: String(ev.content || '').trim(), beforeTokens: prevTotal };
    } else if (ev.type === 'PLANNER_RESPONSE') {
      if (ev.model) detectedModel = String(ev.model);
      const total = (ev.input_tokens || 0) + (ev.cache_read_tokens || 0);
      const delta = Math.max(1500, total - prevTotal);
      const isCompaction = Boolean(pendingCheckpoint) || (prevTotal > 30000 && total > 0 && total < prevTotal * 0.72);
      const calls = Array.isArray(ev.tool_calls) ? ev.tool_calls : [];

      const items = [];
      let summaryNote = '';
      if (isCompaction) {
        const cp = pendingCheckpoint;
        const beforeTok = cp?.beforeTokens || prevTotal;
        const cpPreview = cp?.content ? cp.content.slice(0, 420) + (cp.content.length > 420 ? '…' : '') : '';
        const tagLabel = cp ? `CHECKPOINT #${cp.seq}` : '疑似自动压缩';
        summaryNote = cpPreview || `上下文从 ${Math.round(beforeTok / 1000)}K 压缩至 ${Math.round(total / 1000)}K`;
        items.push({
          name: `${tagLabel} (${Math.round(beforeTok / 1000)}K → ${Math.round(total / 1000)}K)`,
          path: cp ? `checkpoint/step-${cp.stepIndex}` : 'checkpoint/auto-compact',
          type: 'summary',
          action: 'compact',
          tokens: Math.max(8000, total),
          summaryText: cpPreview,
        });
        pendingCheckpoint = null;
      }

      if (calls.length > 0) {
        const perToken = Math.round(Math.max(4000, delta) / calls.length);
        calls.forEach((tc, idx) => {
          const name = tc.name || 'tool';
          const args = tc.args || {};
          let rawPath = String(args.Path || args.path || args.FilePath || args.ScriptPath || '').replace(/^"|"$/g, '').replace(/\\\\/g, '\\').trim();
          let displayName = '';
          let fullPath = '';
          let action = 'read';
          let isLocalFile = false;
          if (rawPath) {
            displayName = getBasename(rawPath);
            fullPath = rawPath;
            isLocalFile = /^[a-zA-Z]:[\\/]|^\//.test(rawPath);
            if (name.includes('write')) action = 'write';
            else if (name.includes('edit')) action = 'edit';
          } else if (name === 'run_command') {
            const sum = unquote(args.toolSummary || args.CommandLine || 'shell');
            displayName = sum.slice(0, 32);
            fullPath = 'terminal/' + sum.slice(0, 60);
            action = 'run';
          } else if (name === 'search_web') {
            const q = unquote(args.query || 'web search');
            displayName = 'Web: ' + q.slice(0, 26);
            fullPath = 'web/' + q.slice(0, 60);
            action = 'run';
          } else if (name === 'webview_browser' || name.includes('browser')) {
            const bAct = unquote(args.action || args.Action || '');
            const intent = unquote(args.intention || args.intent || args.url || '');
            const tag = bAct ? `Browser:${bAct}` : 'Browser';
            displayName = intent ? `${tag} · ${intent.slice(0, 24)}` : `${tag} #${ev.step_index ?? turns.length}`;
            fullPath = `browser/${bAct || 'step'}/${(intent || `step-${ev.step_index ?? turns.length}-${idx}`).slice(0, 56)}`;
            action = 'run';
          } else {
            const hint = unquote(args.Role || args.Action || args.action || args.query || '');
            displayName = hint ? `${name}: ${hint.slice(0, 22)}` : name;
            fullPath = hint ? `tool/${name}/${hint.slice(0, 48)}` : `tool/${name}#${ev.step_index ?? turns.length}-${idx}`;
            action = 'run';
          }
          items.push({ name: displayName, path: fullPath, type: classifyFile(fullPath, name), action, tokens: perToken, isLocalFile });
        });
      } else if (!isCompaction) {
        items.push({ name: `AI 回复 (${ev.output_tokens || 0} out)`, path: `chat/response-${ev.step_index ?? turns.length}`, type: 'cmd', action: 'reply', tokens: Math.max(2000, ev.output_tokens || 2000) });
      }

      turns.push({
        turnIndex: turns.length,
        label: `第 ${turns.length + 1} 步` + (isCompaction ? ' · 💥 CHECKPOINT 压缩' : ''),
        prompt: currentPrompt,
        totalTokens: total || prevTotal + delta,
        isCompaction,
        summaryNote,
        items,
      });
      prevTotal = total || prevTotal + delta;
    }
  }
  if (!turns.length) throw new Error('未在日志中找到 PLANNER_RESPONSE 步骤');
  return { id: '__file__', title: filename, source: filename, modelName: detectedModel, turns };
}

// =========================================================================
// 3. App State
// =========================================================================
let session = buildDemoSession();
let sessionsList = [];
let selectedSessionId = '__demo__';
let lastLoadedMtime = 0;
let lastLoadedSize = 0;

let ceilingTokens = 200000;
let currentTurn = session.turns.length - 1;
let eras = [];
let hoveredBlock = null;
let playing = false;
let playTimer = null;
let liveMode = false;
let liveTimer = null;
let pollInFlight = false;

let mcpApp = null;
let mcpConnected = false;
let mcpDiag = '初始化中…';
let sessionFilterText = '';

function extractToolPayload(res) {
  if (!res || res.isError) return null;
  if (res.structuredContent && typeof res.structuredContent === 'object') {
    return res.structuredContent;
  }
  const firstText = res.content?.find?.((c) => c?.type === 'text' && typeof c.text === 'string')?.text;
  if (firstText && firstText.trim().startsWith('{')) {
    try { return JSON.parse(firstText); } catch (_) {}
  }
  return null;
}

let animTime = 0;
let wobbleDamp = 1;
let fallingDebris = [];
let dropInTurns = new Map();
let renderedBlocks = [];

function computeEras() {
  eras = [];
  let start = 0;
  let eraIdx = 1;
  for (let i = 0; i < session.turns.length; i++) {
    if (session.turns[i].isCompaction && i > start) {
      eras.push({ id: eraIdx, label: `阶段 ${eraIdx} (压缩前)`, startTurn: start, endTurn: i - 1 });
      eraIdx++;
      start = i;
    }
  }
  eras.push({
    id: eraIdx,
    label: eraIdx === 1 ? '完整会话' : `阶段 ${eraIdx} (压缩后)`,
    startTurn: start,
    endTurn: Math.max(0, session.turns.length - 1),
  });
}

function getActiveEraForTurn(t) {
  for (const e of eras) {
    if (t >= e.startTurn && t <= e.endTurn) return e;
  }
  return eras[0] || { id: 1, label: '完整会话', startTurn: 0, endTurn: 0 };
}

function buildTowerLayers(turnIdx) {
  const era = getActiveEraForTurn(turnIdx);
  const layers = [];
  if (!session.turns.length) return { era, layers, totalTokens: 0 };

  const freq = new Map();
  for (let i = era.startTurn; i <= turnIdx && i < session.turns.length; i++) {
    for (const it of session.turns[i].items) {
      freq.set(it.path, (freq.get(it.path) || 0) + 1);
    }
  }

  if (era.id === 1) {
    layers.push({
      turnIndex: -1,
      isBase: true,
      blocks: [
        {
          id: 'base-sys',
          name: '系统提示词 & 对话基础上下文',
          path: 'system/base-context',
          dir: 'system',
          type: 'base',
          action: 'base',
          tokens: 10000,
          turnIndex: -1,
          freq: 3,
        },
      ],
    });
  }

  for (let i = era.startTurn; i <= turnIdx && i < session.turns.length; i++) {
    const t = session.turns[i];
    const blocks = t.items.map((it, idx) => ({
      id: `t${i}-b${idx}`,
      name: it.name,
      path: it.path,
      dir: getDirname(it.path),
      type: it.type,
      action: it.action,
      tokens: it.tokens,
      turnIndex: i,
      turnLabel: t.label,
      prompt: t.prompt,
      summaryText: it.summaryText || (it.type === 'summary' ? (t.summaryNote || '') : ''),
      isLocalFile: Boolean(it.isLocalFile),
      freq: freq.get(it.path) || 1,
    }));
    if (t.isCompaction && blocks.length > 1 && blocks[0].type === 'summary') {
      layers.push({ turnIndex: i, isBase: true, blocks: [blocks[0]] });
      layers.push({ turnIndex: i, isBase: false, blocks: blocks.slice(1) });
    } else {
      layers.push({ turnIndex: i, isBase: t.isCompaction, blocks });
    }
  }
  return { era, layers, totalTokens: session.turns[turnIdx]?.totalTokens || 0 };
}

// =========================================================================
// 4. Canvas Rendering & Physics
// =========================================================================
const canvas = document.getElementById('towerCanvas');
const ctx = canvas.getContext('2d');
const stageWrap = document.getElementById('stageWrap');

function resizeCanvas() {
  const dpr = window.devicePixelRatio || 1;
  const rect = stageWrap.getBoundingClientRect();
  if (rect.width <= 0 || rect.height <= 0) return;
  canvas.width = Math.round(rect.width * dpr);
  canvas.height = Math.round(rect.height * dpr);
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
}
window.addEventListener('resize', resizeCanvas);
new ResizeObserver(resizeCanvas).observe(stageWrap);
resizeCanvas();

function triggerCollapseAnimation() {
  const banner = document.getElementById('collapseBanner');
  banner.classList.add('show');
  clearTimeout(banner._t);
  banner._t = setTimeout(() => banner.classList.remove('show'), 2600);

  fallingDebris = renderedBlocks.map((rb) => ({
    x: rb.x, y: rb.y, w: rb.w, h: rb.h,
    vx: (Math.random() - 0.5) * 9,
    vy: -Math.random() * 4 - 1,
    rot: 0,
    vrot: (Math.random() - 0.5) * 0.22,
    color: TYPE_META[rb.block.type]?.bg || '#64748b',
    alpha: 1,
  }));
}

function drawRoundedRect(x, y, w, h, r) {
  const rr = Math.min(r, w / 2, h / 2);
  ctx.beginPath();
  ctx.moveTo(x + rr, y);
  ctx.arcTo(x + w, y, x + w, y + h, rr);
  ctx.arcTo(x + w, y + h, x, y + h, rr);
  ctx.arcTo(x, y + h, x, y, rr);
  ctx.arcTo(x, y, x + w, y, rr);
  ctx.closePath();
}

function isRelated(a, b) {
  if (!a || !b || a.id === b.id) return false;
  if (a.type === 'base' || b.type === 'base') return false;
  if (a.path === b.path) return 'same-file';
  if (a.turnIndex === b.turnIndex) return 'same-turn';
  if (a.dir && a.dir === b.dir && a.dir !== '(root)') return 'same-dir';
  return false;
}

function render(now) {
  animTime = now * 0.001;
  const W = stageWrap.clientWidth;
  const H = stageWrap.clientHeight;
  if (W <= 0 || H <= 0) {
    requestAnimationFrame(render);
    return;
  }
  ctx.clearRect(0, 0, W, H);

  const targetDamp = hoveredBlock ? 0.0 : 1.0;
  wobbleDamp += (targetDamp - wobbleDamp) * 0.14;

  for (const [k, v] of dropInTurns.entries()) {
    const nv = Math.min(1, v + 0.07);
    if (nv >= 1) dropInTurns.delete(k);
    else dropInTurns.set(k, nv);
  }

  const { layers, totalTokens } = buildTowerLayers(currentTurn);
  const ratio = totalTokens / ceilingTokens;
  const pct = Math.round(ratio * 100);

  const groundY = H - 38;
  const ceilingY = 88;
  const usableH = Math.max(140, groundY - ceilingY);
  const centerX = W * 0.5;
  const maxTowerW = Math.min(390, W * 0.72);

  // Subtle horizontal grid
  ctx.save();
  ctx.strokeStyle = 'rgba(128,128,128,0.08)';
  ctx.lineWidth = 1;
  for (let y = groundY; y >= ceilingY - 30; y -= 40) {
    ctx.beginPath();
    ctx.moveTo(20, y);
    ctx.lineTo(W - 20, y);
    ctx.stroke();
  }
  ctx.restore();

  // Ceiling line
  const ceilColor = ratio >= 0.9 ? '#f87171' : ratio >= 0.75 ? '#fb923c' : ratio >= 0.5 ? '#fbbf24' : '#34d399';
  ctx.save();
  ctx.setLineDash([7, 6]);
  ctx.strokeStyle = ceilColor;
  ctx.globalAlpha = ratio >= 0.9 ? (0.65 + 0.35 * Math.sin(animTime * 8)) : 0.7;
  ctx.lineWidth = ratio >= 0.9 ? 2 : 1.5;
  ctx.beginPath();
  ctx.moveTo(22, ceilingY);
  ctx.lineTo(W - 22, ceilingY);
  ctx.stroke();
  ctx.setLineDash([]);
  ctx.fillStyle = ceilColor;
  ctx.font = '600 11px system-ui, sans-serif';
  const ceilLabel = ceilingTokens >= 1000000 && ceilingTokens % 1000000 === 0
    ? `${ceilingTokens / 1000000}M`
    : `${Math.round(ceilingTokens / 1000)}K`;
  ctx.fillText(`▲ 警戒/压缩阈值 ${ceilLabel} (100%)`, 28, ceilingY - 7);
  ctx.restore();

  // Ground base
  ctx.save();
  ctx.fillStyle = '#1e2436';
  drawRoundedRect(centerX - maxTowerW * 0.62, groundY, maxTowerW * 1.24, 11, 5);
  ctx.fill();
  ctx.strokeStyle = 'rgba(255,255,255,0.14)';
  ctx.stroke();
  ctx.restore();

  const targetTowerH = Math.min(usableH * 1.12, Math.max(34, ratio * usableH));
  const rawWeights = layers.map((l) => Math.max(12000, l.blocks.reduce((s, b) => s + b.tokens, 0)));
  const totalWeight = rawWeights.reduce((a, b) => a + b, 0) || 1;
  const gap = 3.5;
  const totalGaps = Math.max(0, layers.length - 1) * gap;
  const availForBlocks = Math.max(26, targetTowerH - totalGaps);

  const layerHeights = rawWeights.map((w) => Math.max(15, Math.min(50, (w / totalWeight) * availForBlocks)));
  const sumClamped = layerHeights.reduce((a, b) => a + b, 0);
  const heightScale = sumClamped > usableH * 1.08 ? (usableH * 1.08) / sumClamped : 1;

  let swayAmp = 0;
  let swayFreq = 1.4;
  let jitterAmp = 0;
  if (ratio >= 0.9) { swayAmp = 22; swayFreq = 3.8; jitterAmp = 2.2; }
  else if (ratio >= 0.75) { swayAmp = 11; swayFreq = 2.5; jitterAmp = 0.7; }
  else if (ratio >= 0.5) { swayAmp = 4.2; swayFreq = 1.5; jitterAmp = 0; }
  swayAmp *= wobbleDamp;
  jitterAmp *= wobbleDamp;

  const nextRendered = [];
  let curY = groundY - 2;

  layers.forEach((layer, lIdx) => {
    const lh = Math.max(14, layerHeights[lIdx] * heightScale);
    const heightFrac = layers.length > 1 ? lIdx / (layers.length - 1) : 0;

    const bend = Math.pow(heightFrac, 1.7) * Math.sin(animTime * swayFreq) * swayAmp;
    const staticOffset = ratio > 0.5 && !layer.isBase
      ? Math.sin(lIdx * 2.3) * Math.min(16, (ratio - 0.45) * 30) * heightFrac
      : 0;
    const jitter = heightFrac > 0.7 ? Math.sin(animTime * 27 + lIdx) * jitterAmp : 0;

    let dropOffset = 0;
    if (dropInTurns.has(layer.turnIndex)) {
      const inv = 1 - dropInTurns.get(layer.turnIndex);
      dropOffset = -inv * inv * 130;
    }

    const layerY = curY - lh + dropOffset;
    const n = layer.blocks.length;
    const hGap = 4;

    const avgFreq = layer.blocks.reduce((s, b) => s + b.freq, 0) / n;
    const layerW = layer.isBase
      ? maxTowerW * 0.98
      : maxTowerW * Math.min(0.95, Math.max(0.56, 0.72 + (avgFreq - 1) * 0.08 - heightFrac * 0.08));

    const layerLeft = centerX - layerW / 2 + bend + staticOffset + jitter;
    const tiltAngle = Math.pow(heightFrac, 1.5) * Math.sin(animTime * swayFreq) * (swayAmp * 0.0022);
    const layerTokSum = layer.blocks.reduce((s, b) => s + b.tokens, 0) || 1;
    let bx = layerLeft;

    layer.blocks.forEach((b) => {
      const bw = n === 1
        ? layerW
        : Math.max(40, (b.tokens / layerTokSum) * (layerW - hGap * (n - 1)));
      const meta = TYPE_META[b.type] || TYPE_META.cmd;
      const dirColor = hashColor(b.dir || '');

      const rel = hoveredBlock ? isRelated(hoveredBlock, b) : false;
      const isSelf = hoveredBlock && hoveredBlock.id === b.id;
      const dimmed = hoveredBlock && !isSelf && !rel;

      ctx.save();
      const cx = bx + bw / 2;
      const cy = layerY + lh / 2;
      ctx.translate(cx, cy);
      ctx.rotate(tiltAngle);
      ctx.translate(-cx, -cy);
      ctx.globalAlpha = dimmed ? 0.28 : 1.0;

      drawRoundedRect(bx, layerY, bw, lh, 4.5);
      ctx.fillStyle = meta.bg;
      ctx.fill();

      ctx.fillStyle = 'rgba(255,255,255,0.12)';
      drawRoundedRect(bx + 1, layerY + 1, bw - 2, Math.min(5, lh * 0.3), 2.5);
      ctx.fill();

      drawRoundedRect(bx, layerY, bw, lh, 4.5);
      if (isSelf) { ctx.strokeStyle = '#ffffff'; ctx.lineWidth = 2.1; }
      else if (rel) { ctx.strokeStyle = '#93c5fd'; ctx.lineWidth = 1.7; }
      else if (b.action === 'edit' || b.action === 'write') { ctx.strokeStyle = '#fb7185'; ctx.lineWidth = 1.5; }
      else { ctx.strokeStyle = 'rgba(255,255,255,0.18)'; ctx.lineWidth = 1; }
      ctx.stroke();

      if (!layer.isBase) {
        ctx.fillStyle = (b.action === 'edit' || b.action === 'write') ? '#f43f5e' : dirColor;
        drawRoundedRect(bx + 1, layerY + 1, 4.5, lh - 2, 2.5);
        ctx.fill();
      }

      if (lh >= 15 && bw >= 44) {
        ctx.fillStyle = '#ffffff';
        ctx.font = `${isSelf ? '600' : '500'} ${lh >= 24 ? 11.5 : 10}px system-ui, sans-serif`;
        ctx.textBaseline = 'middle';
        const prefix = b.action === 'edit' ? '✎ ' : b.action === 'write' ? '+ ' : '';
        let label = prefix + b.name;
        const maxTextW = bw - 16;
        while (ctx.measureText(label).width > maxTextW && label.length > 4) {
          label = label.slice(0, -2) + '…';
        }
        ctx.fillText(label, bx + 9, layerY + lh / 2 + 0.5);
      }

      ctx.restore();
      nextRendered.push({ x: bx, y: layerY, w: bw, h: lh, cx: bx + bw / 2, cy: layerY + lh / 2, block: b });
      bx += bw + hGap;
    });

    curY = layerY - gap;
  });

  renderedBlocks = nextRendered;

  if (hoveredBlock) {
    const selfRect = renderedBlocks.find((r) => r.block.id === hoveredBlock.id);
    if (selfRect) {
      for (const r of renderedBlocks) {
        const rel = isRelated(hoveredBlock, r.block);
        if (!rel || rel === 'same-turn') continue;
        ctx.save();
        const x1 = selfRect.x - 4;
        const y1 = selfRect.cy;
        const x2 = r.x - 4;
        const y2 = r.cy;
        const dist = Math.abs(y2 - y1);
        const ctrlX = Math.min(x1, x2) - Math.min(85, 24 + dist * 0.26);
        ctx.strokeStyle = rel === 'same-file' ? '#38bdf8' : 'rgba(147, 197, 253, 0.55)';
        ctx.lineWidth = rel === 'same-file' ? 2 : 1.2;
        if (rel !== 'same-file') ctx.setLineDash([4, 4]);
        ctx.beginPath();
        ctx.moveTo(x1, y1);
        ctx.quadraticCurveTo(ctrlX, (y1 + y2) / 2, x2, y2);
        ctx.stroke();
        ctx.setLineDash([]);
        ctx.fillStyle = rel === 'same-file' ? '#38bdf8' : '#93c5fd';
        ctx.beginPath(); ctx.arc(x1, y1, 2.8, 0, Math.PI * 2); ctx.fill();
        ctx.beginPath(); ctx.arc(x2, y2, 2.8, 0, Math.PI * 2); ctx.fill();
        ctx.restore();
      }
    }
  }

  if (fallingDebris.length > 0) {
    for (const d of fallingDebris) {
      d.x += d.vx; d.y += d.vy; d.vy += 0.42; d.rot += d.vrot; d.alpha -= 0.022;
      if (d.alpha > 0) {
        ctx.save();
        ctx.globalAlpha = Math.max(0, d.alpha);
        ctx.translate(d.x + d.w / 2, d.y + d.h / 2);
        ctx.rotate(d.rot);
        ctx.fillStyle = d.color;
        drawRoundedRect(-d.w / 2, -d.h / 2, d.w, d.h, 4);
        ctx.fill();
        ctx.restore();
      }
    }
    fallingDebris = fallingDebris.filter((d) => d.alpha > 0);
  }

  updateHud(totalTokens, ratio, pct);
  requestAnimationFrame(render);
}

function updateHud(totalTokens, ratio, pct) {
  const pctEl = document.getElementById('hudPct');
  const tokEl = document.getElementById('hudTokens');
  const stEl = document.getElementById('hudStatus');

  pctEl.textContent = `${pct}%`;
  tokEl.textContent = `${totalTokens.toLocaleString()} / ${ceilingTokens.toLocaleString()} tokens`;

  if (ratio >= 0.9) {
    pctEl.style.color = '#f87171'; stEl.style.color = '#fca5a5';
    stEl.textContent = '⚠ 临界 · 摇摇欲坠（建议压缩）';
  } else if (ratio >= 0.75) {
    pctEl.style.color = '#fb923c'; stEl.style.color = '#fdba74';
    stEl.textContent = '● 预警 · 明显晃动';
  } else if (ratio >= 0.5) {
    pctEl.style.color = '#fbbf24'; stEl.style.color = '#fde68a';
    stEl.textContent = '● 偏高 · 轻微偏移';
  } else {
    pctEl.style.color = '#34d399'; stEl.style.color = '#6ee7b7';
    stEl.textContent = '● 稳固 · 空间充裕';
  }
}

// =========================================================================
// 5. Hover Tooltip & Double-Click File Open (Antigravity Extension)
// =========================================================================
const tooltip = document.getElementById('tooltip');

function hitTest(clientX, clientY) {
  const rect = canvas.getBoundingClientRect();
  const mx = clientX - rect.left;
  const my = clientY - rect.top;
  for (let i = renderedBlocks.length - 1; i >= 0; i--) {
    const r = renderedBlocks[i];
    if (mx >= r.x && mx <= r.x + r.w && my >= r.y && my <= r.y + r.h) return r.block;
  }
  return null;
}

canvas.addEventListener('mousemove', (e) => {
  const hit = hitTest(e.clientX, e.clientY);
  hoveredBlock = hit;
  canvas.style.cursor = hit ? 'pointer' : 'default';

  if (hit) {
    const meta = TYPE_META[hit.type] || TYPE_META.cmd;
    const pct = ((hit.tokens / ceilingTokens) * 100).toFixed(1);
    const relCount = renderedBlocks.filter((r) => isRelated(hit, r.block)).length;
    const actionMap = { read: '读取 (read)', edit: '修改 (edit)', write: '新建 (write)', run: '执行/检索', compact: '上下文压缩', base: '系统基座', reply: '模型回复' };

    tooltip.innerHTML = `
      <div class="tt-name">${escapeHtml(hit.name)}</div>
      <div class="tt-path">${escapeHtml(hit.path)}</div>
      <div class="tt-grid">
        <span class="tt-k">类型</span><span class="tt-v" style="color:${meta.color}">${meta.label}</span>
        <span class="tt-k">操作</span><span class="tt-v">${actionMap[hit.action] || hit.action}</span>
        <span class="tt-k">本块估算</span><span class="tt-v">${hit.tokens.toLocaleString()} tok (${pct}%)</span>
        <span class="tt-k">所属轮次</span><span class="tt-v">${hit.turnIndex >= 0 ? `第 ${hit.turnIndex + 1} 轮` : '基座'}</span>
      </div>
      ${hit.summaryText ? `<div class="tt-summary"><b>摘要预览：</b>\n${escapeHtml(hit.summaryText)}</div>` : ''}
      ${relCount > 0 ? `<div class="tt-rel">🔗 已高亮 ${relCount} 块关联积木（同文件 / 同轮 / 同目录）</div>` : ''}
      ${mcpConnected && hit.isLocalFile ? `<div class="tt-rel" style="color:#6ee7b7;background:rgba(16,185,129,0.12);">💡 双击可在 Antigravity 侧边栏打开文件</div>` : ''}
    `;
    tooltip.classList.add('visible');

    const pad = 14;
    const ttW = tooltip.offsetWidth || 300;
    const ttH = tooltip.offsetHeight || 170;
    let tx = e.clientX + pad;
    let ty = e.clientY + pad;
    if (tx + ttW > window.innerWidth) tx = e.clientX - ttW - pad;
    if (ty + ttH > window.innerHeight) ty = e.clientY - ttH - pad;
    tooltip.style.left = `${Math.max(8, tx)}px`;
    tooltip.style.top = `${Math.max(8, ty)}px`;
  } else {
    tooltip.classList.remove('visible');
  }
});

canvas.addEventListener('mouseleave', () => {
  hoveredBlock = null;
  tooltip.classList.remove('visible');
});

canvas.addEventListener('dblclick', async (e) => {
  if (!mcpConnected || !mcpApp) return;
  const hit = hitTest(e.clientX, e.clientY);
  if (!hit || !hit.isLocalFile) return;
  const uri = toFileUri(hit.path);
  if (!uri) return;
  try {
    await mcpApp.request({
      method: 'com.google.antigravity/toggle-aux-pane',
      params: { tabType: 'fileView', uri },
    });
  } catch (_) {}
});

// =========================================================================
// 6. UI Sync
// =========================================================================
function formatRelativeTime(iso) {
  if (!iso) return '';
  const diffSec = Math.max(0, Math.round((Date.now() - new Date(iso).getTime()) / 1000));
  if (diffSec < 60) return `${diffSec}秒前`;
  if (diffSec < 3600) return `${Math.floor(diffSec / 60)}分钟前`;
  if (diffSec < 86400) return `${Math.floor(diffSec / 3600)}小时前`;
  return `${Math.floor(diffSec / 86400)}天前`;
}

function updateSessionTriggerLabel() {
  const labelEl = document.getElementById('sessionTriggerLabel');
  if (!labelEl) return;
  if (selectedSessionId === '__demo__') {
    labelEl.textContent = '🧱 演示剧本（含压缩崩塌）';
  } else if (selectedSessionId === 'latest') {
    const title = session?.title ? ` · ${session.title.slice(0, 18)}` : '';
    labelEl.textContent = `★ 跟随最新${title}`;
  } else {
    const found = sessionsList.find((s) => s.id === selectedSessionId);
    const prefix = found?.hasCompaction ? '💥 ' : found?.isSubagent ? '[子] ' : '';
    const title = found?.title || session?.title || selectedSessionId.slice(0, 12);
    labelEl.textContent = `${prefix}${title}`;
  }
}

function renderSessionSelect() {
  updateSessionTriggerLabel();
  const listEl = document.getElementById('sessionListEl');
  const diagEl = document.getElementById('sessionDiagText');
  const cntEl = document.getElementById('sessionCountBadge');
  if (!listEl) return;

  const q = sessionFilterText.trim().toLowerCase();
  const rows = [];

  if (mcpConnected && (!q || '最新 latest auto 跟随'.includes(q))) {
    rows.push(`
      <button class="session-opt ${selectedSessionId === 'latest' ? 'active' : ''}" data-sid="latest" type="button">
        <div class="session-opt-title">★ 自动跟随最新活跃会话</div>
        <div class="session-opt-meta"><span>对话切到新会话时自动切换</span><span>实时</span></div>
      </button>
    `);
  }

  for (const s of sessionsList) {
    const hay = `${s.title || ''} ${s.projectName || ''} ${s.id || ''} ${s.modelName || ''}`.toLowerCase();
    if (q && !hay.includes(q)) continue;
    const tag = `${s.pinned ? '📌 ' : ''}${s.hasCompaction ? '💥 ' : ''}${s.isSubagent ? '[子代理] ' : ''}`;
    const tokK = Math.round((s.latestTokens || 0) / 1000);
    const peakK = Math.round((s.peakTokens || s.latestTokens || 0) / 1000);
    const rel = formatRelativeTime(s.updatedAt);
    const proj = s.projectName ? `📁 ${escapeHtml(s.projectName)} · ` : '';
    rows.push(`
      <button class="session-opt ${selectedSessionId === s.id ? 'active' : ''}" data-sid="${escapeHtml(s.id)}" type="button">
        <div class="session-opt-title">${escapeHtml(tag + (s.title || s.id))}</div>
        <div class="session-opt-meta">
          <span>${proj}${tokK}K${peakK > tokK ? ` (峰${peakK}K)` : ''} · ${s.turnsCount}步</span>
          <span>${escapeHtml(rel)}</span>
        </div>
      </button>
    `);
  }

  if (!q || '演示 demo 剧本'.includes(q)) {
    rows.push(`
      <button class="session-opt ${selectedSessionId === '__demo__' ? 'active' : ''}" data-sid="__demo__" type="button">
        <div class="session-opt-title">🧱 演示剧本（含 200K 压缩崩塌）</div>
        <div class="session-opt-meta"><span>内置离线示例</span><span>11轮</span></div>
      </button>
    `);
  }

  listEl.innerHTML = rows.join('') || `<div style="padding:12px;font-size:11.5px;color:#94a3b8;text-align:center;">无匹配会话</div>`;
  listEl.querySelectorAll('.session-opt').forEach((btn) => {
    btn.onclick = async () => {
      closeSessionPopover();
      await selectSession(btn.dataset.sid);
    };
  });

  if (diagEl) diagEl.textContent = mcpDiag;
  if (cntEl) cntEl.textContent = `${sessionsList.length} 个本地会话`;
}

function openSessionPopover() {
  const pop = document.getElementById('sessionPopover');
  const trig = document.getElementById('sessionTrigger');
  if (!pop || !trig) return;
  const r = trig.getBoundingClientRect();
  pop.style.top = `${Math.min(window.innerHeight - 160, r.bottom + 6)}px`;
  pop.style.left = `${Math.max(8, Math.min(window.innerWidth - 390, r.left))}px`;
  pop.classList.add('open');
  renderSessionSelect();
  const inp = document.getElementById('sessionSearch');
  if (inp) setTimeout(() => inp.focus(), 10);
}

function closeSessionPopover() {
  document.getElementById('sessionPopover')?.classList.remove('open');
}

async function selectSession(val) {
  selectedSessionId = val;
  lastLoadedMtime = 0;
  lastLoadedSize = 0;
  stopPlay();
  updateSessionTriggerLabel();
  if (val === '__demo__') {
    session = buildDemoSession();
    currentTurn = session.turns.length - 1;
    syncUI();
  } else if (mcpConnected) {
    await loadSessionFromServer(val, false);
  }
}

function syncUI() {
  computeEras();
  const maxT = Math.max(0, session.turns.length - 1);
  currentTurn = Math.max(0, Math.min(maxT, currentTurn));

  const eraBar = document.getElementById('eraBar');
  const activeEra = getActiveEraForTurn(currentTurn);
  eraBar.innerHTML = eras.map((e) => `
    <button class="era-tab ${e.id === activeEra.id ? 'active' : ''}" data-end="${e.endTurn}">
      ${e.id > 1 ? '💥 ' : ''}${e.label}
    </button>
  `).join('');
  eraBar.querySelectorAll('.era-tab').forEach((btn) => {
    btn.onclick = () => setTurn(Number(btn.dataset.end), true);
  });

  const slider = document.getElementById('timelineSlider');
  slider.max = maxT;
  slider.value = currentTurn;

  const curObj = session.turns[currentTurn];
  document.getElementById('timelineLeft').textContent = `${curObj?.label || ''} · ${curObj?.prompt || ''}`.slice(0, 62);
  document.getElementById('timelineRight').textContent = `第 ${currentTurn + 1} / ${session.turns.length} 轮`;
  document.getElementById('turnCountLabel').textContent = `${session.turns.length} 轮`;
  document.getElementById('sourceTag').textContent = session.source || '演示数据';

  const hintEl = document.getElementById('hudModelHint');
  if (hintEl) {
    hintEl.textContent = session.modelName
      ? `模型: ${session.modelName} · 原生 1M`
      : '视觉/压缩阈值 · Gemini 4 原生 1M';
  }

  const markers = document.getElementById('compactionMarkers');
  markers.innerHTML = session.turns
    .filter((t) => t.isCompaction)
    .map((t) => `<span class="c-marker" style="left:${maxT ? (t.turnIndex / maxT) * 100 : 0}%" title="CHECKPOINT 压缩节点">💥</span>`)
    .join('');

  const logEl = document.getElementById('turnLog');
  logEl.innerHTML = session.turns.map((t, idx) => `
    <div class="turn-item ${idx === currentTurn ? 'current' : ''} ${t.isCompaction ? 'compaction' : ''} ${idx > currentTurn ? 'future' : ''}" data-idx="${idx}">
      <div class="turn-head">
        <span>${escapeHtml(t.label)}</span>
        <span>${Math.round(t.totalTokens / 1000)}K</span>
      </div>
      <div class="turn-desc">${escapeHtml(t.prompt)}</div>
      <div class="turn-files">
        ${t.items.map((it) => `<span class="file-chip">${escapeHtml(it.name)}</span>`).join('')}
      </div>
    </div>
  `).join('');

  logEl.querySelectorAll('.turn-item').forEach((el) => {
    el.onclick = () => setTurn(Number(el.dataset.idx), true);
  });

  const curItem = logEl.querySelector('.turn-item.current');
  if (curItem) curItem.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
}

function setTurn(nextIdx, manual = false) {
  const maxT = Math.max(0, session.turns.length - 1);
  const clamped = Math.max(0, Math.min(maxT, nextIdx));
  const prev = currentTurn;
  currentTurn = clamped;

  if (clamped !== prev && session.turns[clamped]?.isCompaction) {
    triggerCollapseAnimation();
    dropInTurns.set(clamped, 0);
  } else if (clamped > prev) {
    dropInTurns.set(clamped, 0);
  }

  if (manual && playing) stopPlay();
  syncUI();
}

function setCeilingK(k) {
  const val = Math.max(16, Math.min(5000, Number(k) || 200));
  ceilingTokens = val * 1000;
  document.getElementById('customCeiling').value = val;
  document.querySelectorAll('.ceiling-btn').forEach((b) => {
    b.classList.toggle('active', Number(b.dataset.k) === val);
  });
}

// =========================================================================
// 7. MCP Server Data Loading & Real Live Polling
// =========================================================================
async function refreshSessionsFromServer() {
  if (!mcpApp) return;
  try {
    const res = await mcpApp.callServerTool({
      name: 'app_list_sessions',
      arguments: { limit: 50 },
    });
    const sc = extractToolPayload(res);
    if (sc?.sessions) {
      sessionsList = sc.sessions;
      mcpDiag = `MCP 已连接 · ${sessionsList.length} 会话`;
      renderSessionSelect();
    } else if (res?.isError) {
      mcpDiag = `列表错误: ${res.content?.[0]?.text || 'unknown'}`;
      renderSessionSelect();
    }
  } catch (err) {
    mcpDiag = `刷新失败: ${err?.message || err}`;
    renderSessionSelect();
  }
}

async function loadSessionFromServer(sessionId, isPoll = false) {
  if (!mcpApp) return;
  if (pollInFlight) return;
  pollInFlight = true;
  try {
    const args = { sessionId };
    if (isPoll && lastLoadedMtime && lastLoadedSize) {
      args.sinceMtimeMs = lastLoadedMtime;
      args.sinceSize = lastLoadedSize;
    }
    const res = await mcpApp.callServerTool({
      name: 'app_load_session',
      arguments: args,
    });
    const sc = extractToolPayload(res);
    if (!sc) {
      if (!isPoll && res?.isError) {
        mcpDiag = `加载失败: ${res.content?.[0]?.text || 'unknown'}`;
        renderSessionSelect();
      }
      return;
    }
    if (sc.unchanged) return;

    const prevId = session.id;
    const prevLen = session.turns.length;
    const wasAtEnd = currentTurn >= prevLen - 1;

    lastLoadedMtime = sc.mtimeMs || 0;
    lastLoadedSize = sc.size || 0;
    session = sc.session;
    updateSessionTriggerLabel();

    if (isPoll && prevId === session.id && session.turns.length > prevLen) {
      const hasNewCompact = session.turns.slice(prevLen).some((t) => t.isCompaction);
      if (hasNewCompact) triggerCollapseAnimation();
      for (let i = prevLen; i < session.turns.length; i++) {
        dropInTurns.set(i, 0);
      }
      if (wasAtEnd) currentTurn = session.turns.length - 1;
      syncUI();
    } else {
      currentTurn = Math.max(0, session.turns.length - 1);
      syncUI();
    }
  } catch (err) {
    if (!isPoll) {
      mcpDiag = `读取失败: ${err?.message || err}`;
      renderSessionSelect();
    }
  } finally {
    pollInFlight = false;
  }
}

// =========================================================================
// 8. Controls Wiring
// =========================================================================
document.querySelectorAll('.ceiling-btn').forEach((b) => {
  b.onclick = () => setCeilingK(b.dataset.k);
});
document.getElementById('customCeiling').addEventListener('change', (e) => setCeilingK(e.target.value));

document.getElementById('timelineSlider').addEventListener('input', (e) => setTurn(Number(e.target.value), true));
document.getElementById('prevBtn').onclick = () => setTurn(currentTurn - 1, true);
document.getElementById('nextBtn').onclick = () => setTurn(currentTurn + 1, true);

document.getElementById('toggleAsideBtn').onclick = () => {
  document.getElementById('asidePanel').classList.toggle('collapsed');
  setTimeout(resizeCanvas, 20);
};

// Collapse sidebar automatically in very narrow side panes
if (window.innerWidth < 600) {
  document.getElementById('asidePanel').classList.add('collapsed');
}

document.getElementById('sessionTrigger').addEventListener('click', (e) => {
  e.stopPropagation();
  const pop = document.getElementById('sessionPopover');
  if (pop.classList.contains('open')) closeSessionPopover();
  else openSessionPopover();
});

document.getElementById('sessionSearch').addEventListener('input', (e) => {
  sessionFilterText = e.target.value || '';
  renderSessionSelect();
});

document.addEventListener('click', (e) => {
  const pop = document.getElementById('sessionPopover');
  const bar = document.getElementById('sessionBar');
  if (pop?.classList.contains('open') && !pop.contains(e.target) && !bar?.contains(e.target)) {
    closeSessionPopover();
  }
});

async function handleManualRefresh() {
  if (!mcpConnected) return;
  await refreshSessionsFromServer();
  if (selectedSessionId !== '__demo__') {
    lastLoadedMtime = 0;
    lastLoadedSize = 0;
    await loadSessionFromServer(selectedSessionId, false);
  }
}

document.getElementById('refreshSessionsBtn').onclick = handleManualRefresh;
document.getElementById('popoverRefreshBtn').onclick = handleManualRefresh;

function stopPlay() {
  playing = false;
  clearInterval(playTimer);
  const btn = document.getElementById('playBtn');
  btn.classList.remove('playing');
  btn.textContent = '▶';
}

document.getElementById('playBtn').onclick = () => {
  if (liveMode) stopLive();
  if (playing) { stopPlay(); return; }
  playing = true;
  const btn = document.getElementById('playBtn');
  btn.classList.add('playing');
  btn.textContent = '❚❚';
  if (currentTurn >= session.turns.length - 1) setTurn(0);
  playTimer = setInterval(() => {
    if (currentTurn >= session.turns.length - 1) { stopPlay(); return; }
    setTurn(currentTurn + 1);
  }, 1050);
};

const LIVE_POOL = [
  { name: 'damage_calc.lua', path: 'scripts/combat/damage_calc.lua', type: 'code', action: 'read', tokens: 16000 },
  { name: 'skill_caster.lua', path: 'scripts/combat/skill_caster.lua', type: 'code', action: 'edit', tokens: 18000 },
  { name: 'BALANCE_SPEC.md', path: 'docs/combat/BALANCE_SPEC.md', type: 'doc', action: 'read', tokens: 13000 },
  { name: 'ai_behavior.yaml', path: 'config/combat/ai_behavior.yaml', type: 'config', action: 'read', tokens: 15000 },
  { name: 'run_unit_tests', path: 'terminal/run_unit_tests', type: 'cmd', action: 'run', tokens: 12000 },
];

function stopLive() {
  liveMode = false;
  clearInterval(liveTimer);
  document.getElementById('liveBtn').classList.remove('live-on');
  document.getElementById('liveBtnText').textContent = '实时监控';
}

function startLive() {
  if (playing) stopPlay();
  if (liveMode) return;
  liveMode = true;
  document.getElementById('liveBtn').classList.add('live-on');
  document.getElementById('liveBtnText').textContent = mcpConnected && selectedSessionId !== '__demo__' ? '实时监控中' : '模拟堆叠中';

  if (mcpConnected && selectedSessionId !== '__demo__') {
    liveTimer = setInterval(() => {
      loadSessionFromServer(selectedSessionId, true);
    }, 2500);
  } else {
    liveTimer = setInterval(() => {
      const last = session.turns[session.turns.length - 1];
      const nextIdx = session.turns.length;
      const curTok = last ? last.totalTokens : 12000;
      if (curTok > ceilingTokens * 0.96) {
        const compacted = Math.round(ceilingTokens * 0.14);
        session.turns.push({
          turnIndex: nextIdx,
          label: `第 ${nextIdx + 1} 轮 · 💥 自动压缩`,
          prompt: '上下文逼近阈值，自动触发压缩重构',
          totalTokens: compacted,
          isCompaction: true,
          items: [{
            name: `自动压缩摘要 (${Math.round(curTok / 1000)}K → ${Math.round(compacted / 1000)}K)`,
            path: `checkpoint/live-${nextIdx}`,
            type: 'summary',
            action: 'compact',
            tokens: compacted,
          }],
        });
      } else {
        const pick = LIVE_POOL[nextIdx % LIVE_POOL.length];
        session.turns.push({
          turnIndex: nextIdx,
          label: `第 ${nextIdx + 1} 轮 · 实时调用`,
          prompt: `AI 正在处理 ${pick.name}…`,
          totalTokens: curTok + pick.tokens,
          isCompaction: false,
          items: [{ ...pick }],
        });
      }
      setTurn(session.turns.length - 1);
    }, 1350);
  }
}

document.getElementById('liveBtn').onclick = () => {
  if (liveMode) stopLive();
  else startLive();
};

function handleFile(file) {
  if (!file) return;
  const reader = new FileReader();
  reader.onload = () => {
    try {
      stopPlay();
      stopLive();
      session = parseTranscriptClient(reader.result, file.name);
      selectedSessionId = '__demo__';
      currentTurn = session.turns.length - 1;
      syncUI();
    } catch (err) {
      alert('解析失败：' + err.message);
    }
  };
  reader.readAsText(file, 'utf-8');
}

document.getElementById('fileInput').addEventListener('change', (e) => {
  handleFile(e.target.files[0]);
  e.target.value = '';
});

const dropOverlay = document.getElementById('dropOverlay');
window.addEventListener('dragover', (e) => { e.preventDefault(); dropOverlay.classList.add('show'); });
window.addEventListener('dragleave', (e) => { if (e.relatedTarget === null) dropOverlay.classList.remove('show'); });
window.addEventListener('drop', (e) => {
  e.preventDefault();
  dropOverlay.classList.remove('show');
  if (e.dataTransfer.files?.length) handleFile(e.dataTransfer.files[0]);
});

// =========================================================================
// 9. MCP Apps SDK Handshake & Lifecycle
// =========================================================================
async function initMcpBridge() {
  const badge = document.getElementById('hostBadge');

  if (window.parent === window) {
    mcpDiag = '独立浏览器模式（拖入 JSONL 或查看演示）';
    renderSessionSelect();
    syncUI();
    return;
  }

  const app = new App({ name: 'Context Tower', version: '0.1.0' }, {});
  mcpApp = app;

  let pendingToolResult = null;
  let initialLoaded = false;

  async function applyToolResult(result) {
    const sc = extractToolPayload(result);
    if (!sc) return;
    if (typeof sc.ceilingK === 'number') setCeilingK(sc.ceilingK);
    if (Array.isArray(sc.sessions)) {
      sessionsList = sc.sessions;
    }
    if (sc.initialSessionId) {
      initialLoaded = true;
      selectedSessionId = sc.initialSessionId;
      mcpDiag = `MCP 已连接 · ${sessionsList.length} 会话`;
      renderSessionSelect();
      await loadSessionFromServer(selectedSessionId, false);
      if (sc.live !== false) startLive();
    } else {
      renderSessionSelect();
    }
  }

  // Register handlers BEFORE connect() so no notification is missed
  app.onhostcontextchanged = (ctx) => {
    if (ctx?.theme) applyDocumentTheme(ctx.theme);
    if (ctx?.styles?.variables) applyHostStyleVariables(ctx.styles.variables);
  };

  app.ontoolinput = ({ arguments: args }) => {
    if (typeof args?.ceilingK === 'number') setCeilingK(args.ceilingK);
  };

  app.ontoolresult = (result) => {
    if (mcpConnected) {
      applyToolResult(result);
    } else {
      // Queue until connect() finishes so mcpConnected is guaranteed true
      pendingToolResult = result;
    }
  };

  try {
    badge.textContent = '连接 MCP…';
    await app.connect();
    mcpConnected = true;
    mcpDiag = 'MCP 已连接，正在读取会话…';

    badge.textContent = 'MCP 已连接';
    badge.classList.add('connected');

    const ctx = app.getHostContext();
    if (ctx?.theme) applyDocumentTheme(ctx.theme);
    if (ctx?.styles?.variables) applyHostStyleVariables(ctx.styles.variables);

    if (pendingToolResult) {
      const queued = pendingToolResult;
      pendingToolResult = null;
      await applyToolResult(queued);
    }

    if (!initialLoaded) {
      await refreshSessionsFromServer();
      if (sessionsList.length > 0 && selectedSessionId === '__demo__') {
        selectedSessionId = 'latest';
        renderSessionSelect();
        await loadSessionFromServer('latest', false);
        startLive();
      } else {
        renderSessionSelect();
      }
    }
  } catch (err) {
    mcpConnected = false;
    const msg = String(err?.message || err).slice(0, 60);
    mcpDiag = `MCP 握手失败: ${msg}`;
    badge.textContent = '连接异常';
    badge.title = mcpDiag;
    renderSessionSelect();
    syncUI();
  }
}

// Start rendering loop immediately + bootstrap MCP bridge
syncUI();
requestAnimationFrame(render);
initMcpBridge();
