import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';

export function resolveBrainDir() {
  const candidates = [
    process.env.CONTEXT_TOWER_BRAIN_DIR,
    path.join(os.homedir(), '.gemini', 'antigravity', 'brain'),
    'D:\\Antigravity History\\brain',
  ].filter(Boolean);

  for (const dir of candidates) {
    try {
      if (fs.existsSync(dir) && fs.statSync(dir).isDirectory()) {
        return dir;
      }
    } catch (_) {}
  }
  return candidates[0];
}

export function classifyFile(filePath, toolName = '') {
  if (toolName === 'run_command' || toolName === 'search_web') return 'cmd';
  const ext = (String(filePath || '').split('.').pop() || '').toLowerCase();
  if (['md', 'txt', 'pdf', 'doc', 'docx', 'rst', 'org', 'log'].includes(ext)) return 'doc';
  if (['py', 'ts', 'tsx', 'js', 'jsx', 'mjs', 'cjs', 'lua', 'sh', 'ps1', 'bat', 'go', 'rs', 'cpp', 'c', 'h', 'java', 'cs', 'html', 'css', 'vue', 'svelte'].includes(ext)) return 'code';
  if (['json', 'jsonl', 'yaml', 'yml', 'toml', 'ini', 'xml', 'csv', 'pbtxt', 'env', 'cfg'].includes(ext)) return 'config';
  return 'cmd';
}

export function getBasename(p) {
  const clean = String(p || '').replace(/\\/g, '/').replace(/^"|"$/g, '');
  const parts = clean.split('/').filter(Boolean);
  return parts[parts.length - 1] || clean || 'unknown';
}

function unquote(val) {
  return String(val ?? '').trim().replace(/^"|"$/g, '').replace(/\\n/g, ' ').replace(/\s+/g, ' ').trim();
}

function extractSystemTaskTitle(content) {
  const raw = String(content || '');
  if (!raw || /<latest_browser_step_result\b/i.test(raw) || /Reminder:\s*work efficiently/i.test(raw)) {
    return '';
  }
  const msgMatch = raw.match(/\[Message\][^\n]*?\bcontent=([\s\S]+)/);
  if (msgMatch) {
    return msgMatch[1].replace(/<\/SYSTEM_MESSAGE>[\s\S]*$/i, '').replace(/\s+/g, ' ').trim().slice(0, 72);
  }
  const tagMatch = raw.match(/<SYSTEM_MESSAGE>\s*([\s\S]*?)\s*<\/SYSTEM_MESSAGE>/i);
  const cleaned = (tagMatch ? tagMatch[1] : raw).replace(/\s+/g, ' ').trim();
  return cleaned.slice(0, 72);
}

function formatToolCallItem(tc, perToken, stepIndex, idxInStep) {
  const name = tc.name || 'tool';
  const args = tc.args || {};
  let rawPath = args.Path || args.path || args.FilePath || args.ScriptPath || '';
  rawPath = String(rawPath).replace(/^"|"$/g, '').replace(/\\\\/g, '\\').trim();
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
    else action = 'read';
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
    const bAct = unquote(args.action || args.Action || args.command || '');
    const intent = unquote(args.intention || args.intent || args.url || args.Url || args.selector || '');
    const tag = bAct ? `Browser:${bAct}` : 'Browser';
    displayName = intent ? `${tag} · ${intent.slice(0, 24)}` : `${tag} #${stepIndex}`;
    fullPath = `browser/${bAct || 'step'}/${(intent || `step-${stepIndex}-${idxInStep}`).slice(0, 56)}`;
    action = 'run';
  } else if (name === 'invoke_subagent') {
    const role = unquote(args.Role || args.TypeName || 'subagent');
    displayName = `Subagent: ${role.slice(0, 24)}`;
    fullPath = `subagent/${role.slice(0, 48)}`;
    action = 'run';
  } else {
    const hint = unquote(args.Action || args.action || args.query || args.url || args.Name || args.focus || '');
    displayName = hint ? `${name}: ${hint.slice(0, 22)}` : name;
    fullPath = hint ? `tool/${name}/${hint.slice(0, 48)}` : `tool/${name}#${stepIndex}-${idxInStep}`;
    action = 'run';
  }

  return {
    name: displayName,
    path: fullPath,
    type: classifyFile(fullPath, name),
    action,
    tokens: perToken,
    isLocalFile,
  };
}

export function parseTranscriptJsonl(text, sessionId = 'transcript.jsonl') {
  const lines = text.split(/\r?\n/).filter((l) => l.trim());
  const events = [];
  for (const l of lines) {
    try {
      events.push(JSON.parse(l));
    } catch (_) {}
  }
  if (!events.length) {
    return {
      id: sessionId,
      title: sessionId,
      source: sessionId,
      modelName: '',
      isSubagent: false,
      hasCompaction: false,
      turns: [],
    };
  }

  const turns = [];
  let currentPrompt = '初始会话';
  let firstPrompt = '';
  let parentConversationId = '';
  let hasUserInput = false;
  let detectedModel = '';
  let prevTotal = 0;
  let pendingCheckpoint = null;
  let checkpointSeq = 0;
  let hasCompaction = false;

  for (const ev of events) {
    if (ev.type === 'USER_INPUT') {
      hasUserInput = true;
      const m = String(ev.content || '').match(/<USER_REQUEST>\s*([\s\S]*?)\s*<\/USER_REQUEST>/);
      currentPrompt = (m ? m[1] : String(ev.content || '')).replace(/\s+/g, ' ').trim().slice(0, 72) || '用户输入';
      if (!firstPrompt) firstPrompt = currentPrompt;
    } else if (ev.type === 'SYSTEM_MESSAGE') {
      if (!parentConversationId) {
        const sm = String(ev.content || '').match(/\bsender=([0-9a-fA-F-]{36})\b/);
        if (sm) parentConversationId = sm[1];
      }
      const sysTitle = extractSystemTaskTitle(ev.content);
      if (sysTitle && (!hasUserInput || currentPrompt === '初始会话')) {
        currentPrompt = `[子代理] ${sysTitle}`;
        if (!firstPrompt) firstPrompt = currentPrompt;
      }
    } else if (ev.type === 'CHECKPOINT') {
      checkpointSeq++;
      pendingCheckpoint = {
        seq: checkpointSeq,
        stepIndex: ev.step_index,
        content: String(ev.content || '').trim(),
        beforeTokens: prevTotal,
      };
    } else if (ev.type === 'PLANNER_RESPONSE') {
      if (ev.model) detectedModel = String(ev.model);
      const total = (ev.input_tokens || 0) + (ev.cache_read_tokens || 0);
      const delta = Math.max(1500, total - prevTotal);
      const heuristicCompact = prevTotal > 30000 && total > 0 && total < prevTotal * 0.72;
      const isCompaction = Boolean(pendingCheckpoint) || heuristicCompact;
      const calls = Array.isArray(ev.tool_calls) ? ev.tool_calls : [];

      const items = [];
      let summaryNote = '';
      if (isCompaction) {
        hasCompaction = true;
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
          isLocalFile: false,
        });
        pendingCheckpoint = null;
      }

      if (calls.length > 0) {
        const perToken = Math.round(Math.max(4000, delta) / calls.length);
        calls.forEach((tc, idx) => {
          items.push(formatToolCallItem(tc, perToken, ev.step_index ?? turns.length, idx));
        });
      } else if (!isCompaction) {
        items.push({
          name: `AI 回复 (${ev.output_tokens || 0} out)`,
          path: `chat/response-${ev.step_index ?? turns.length}`,
          type: 'cmd',
          action: 'reply',
          tokens: Math.max(2000, ev.output_tokens || 2000),
          isLocalFile: false,
        });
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

  if (pendingCheckpoint) {
    hasCompaction = true;
    const cp = pendingCheckpoint;
    const estAfter = Math.max(12000, Math.round((cp.content.length || 4000) / 3));
    const cpPreview = cp.content ? cp.content.slice(0, 420) + (cp.content.length > 420 ? '…' : '') : '';
    turns.push({
      turnIndex: turns.length,
      label: `第 ${turns.length + 1} 步 · 💥 CHECKPOINT 压缩`,
      prompt: currentPrompt,
      totalTokens: estAfter,
      isCompaction: true,
      summaryNote: cpPreview,
      items: [
        {
          name: `CHECKPOINT #${cp.seq} (${Math.round(cp.beforeTokens / 1000)}K → ~${Math.round(estAfter / 1000)}K)`,
          path: `checkpoint/step-${cp.stepIndex}`,
          type: 'summary',
          action: 'compact',
          tokens: estAfter,
          summaryText: cpPreview,
          isLocalFile: false,
        },
      ],
    });
  }

  return {
    id: sessionId,
    title: firstPrompt || sessionId.slice(0, 12),
    parentConversationId,
    source: sessionId.slice(0, 8),
    modelName: detectedModel,
    isSubagent: !hasUserInput,
    hasCompaction,
    turns,
  };
}

// =========================================================================
// Local Antigravity GUI Title Lookup (annotations/*.pbtxt + conversation_summaries.db)
// =========================================================================
let titleCache = { fetchedAt: 0, source: 'none', map: new Map() };

function resolveAntigravityRoot() {
  const brainDir = resolveBrainDir();
  if (brainDir) {
    const parent = path.dirname(brainDir);
    if (fs.existsSync(parent)) return parent;
  }
  const fallback = path.join(os.homedir(), '.gemini', 'antigravity');
  return fs.existsSync(fallback) ? fallback : '';
}

function parsePbtxtTitle(text) {
  // Matches protobuf text format: title:"..." (supporting escaped quotes/backslashes)
  const m = String(text || '').match(/\btitle\s*:\s*"((?:\\.|[^"\\])*)"/);
  if (!m) return '';
  try {
    return JSON.parse(`"${m[1]}"`).trim();
  } catch (_) {
    return m[1].replace(/\\"/g, '"').replace(/\\\\/g, '\\').trim();
  }
}

function extractProjectName(workspaceUrisRaw) {
  if (!workspaceUrisRaw) return '';
  try {
    const arr = JSON.parse(workspaceUrisRaw);
    const first = Array.isArray(arr) ? arr[0] : '';
    if (!first) return '';
    const decoded = decodeURIComponent(String(first)).replace(/\\/g, '/').replace(/\/+$/, '');
    const parts = decoded.split('/').filter(Boolean);
    return parts[parts.length - 1] || '';
  } catch (_) {
    return '';
  }
}

export async function fetchGuiConversationMap(force = false) {
  const now = Date.now();
  if (!force && titleCache.fetchedAt && now - titleCache.fetchedAt < 5000) {
    return titleCache;
  }

  const map = new Map();
  const rootDir = resolveAntigravityRoot();
  const sources = [];

  // 1. Read conversation_summaries.db (auto-generated GUI titles, workspace names, parent links)
  if (rootDir) {
    const dbPath = path.join(rootDir, 'conversation_summaries.db');
    if (fs.existsSync(dbPath)) {
      let db = null;
      try {
        const { DatabaseSync } = await import('node:sqlite');
        db = new DatabaseSync(dbPath, { readOnly: true });
        const rows = db
          .prepare(
            `SELECT conversation_id, title, workspace_uris, status, project_id, agent_name, parent_conversation_id
             FROM conversation_summaries`,
          )
          .all();
        for (const r of rows) {
          if (!r?.conversation_id) continue;
          map.set(String(r.conversation_id), {
            title: String(r.title || '').trim(),
            projectName: extractProjectName(r.workspace_uris),
            projectId: String(r.project_id || ''),
            parentConversationId: String(r.parent_conversation_id || ''),
            agentName: String(r.agent_name || '').trim(),
            runState: String(r.status || ''),
            pinned: false,
          });
        }
        if (rows.length > 0) sources.push('summaries-db');
      } catch (_) {
      } finally {
        try { db?.close(); } catch (_) {}
      }
    }

    // 2. Overlay annotations/*.pbtxt (user-renamed titles take highest priority, matching GUI sidebar)
    const annDir = path.join(rootDir, 'annotations');
    if (fs.existsSync(annDir)) {
      try {
        const files = fs.readdirSync(annDir);
        let annHits = 0;
        for (const f of files) {
          if (!f.endsWith('.pbtxt')) continue;
          const id = f.slice(0, -'.pbtxt'.length);
          const content = fs.readFileSync(path.join(annDir, f), 'utf8');
          const annTitle = parsePbtxtTitle(content);
          const pinned = /\bpinned\s*:\s*true\b/.test(content);
          const existing = map.get(id) || {
            title: '',
            projectName: '',
            projectId: '',
            parentConversationId: '',
            agentName: '',
            runState: '',
            pinned: false,
          };
          if (annTitle) {
            existing.title = annTitle;
            annHits++;
          }
          if (pinned) existing.pinned = true;
          map.set(id, existing);
        }
        if (annHits > 0) sources.push('annotations');
      } catch (_) {}
    }
  }

  // 3. Optional ConversationService API supplement if env vars are present
  const addr = process.env.ANTIGRAVITY_LS_ADDRESS;
  const csrf = process.env.ANTIGRAVITY_CSRF_TOKEN;
  if (addr && csrf) {
    try {
      const res = await fetch(`http://${addr}/product.v1.ConversationService/ListConversations`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Connect-Protocol-Version': '1',
          'x-antigravity-csrf-token': csrf,
        },
        body: JSON.stringify({ pageSize: 100, includeArchived: true }),
        signal: AbortSignal.timeout(2000),
      });
      if (res.ok) {
        const json = await res.json();
        const convs = Array.isArray(json?.conversations) ? json.conversations : [];
        for (const c of convs) {
          if (!c?.id) continue;
          const guiTitle = String(c.annotations?.title || c.state?.summary || '').trim();
          const existing = map.get(c.id) || {
            title: '',
            projectName: '',
            projectId: '',
            parentConversationId: '',
            agentName: '',
            runState: '',
            pinned: false,
          };
          if (guiTitle) existing.title = guiTitle;
          if (c.annotations?.pinned) existing.pinned = true;
          if (c.state?.runState) existing.runState = c.state.runState;
          map.set(c.id, existing);
        }
        if (convs.length > 0) sources.push('api');
      }
    } catch (_) {}
  }

  titleCache = {
    fetchedAt: now,
    source: sources.length ? sources.join('+') : 'transcript',
    map,
  };
  return titleCache;
}

function resolveDisplayTitle(parsedTitle, sessionId, parentConversationId, isSubagent, guiMap) {
  const own = guiMap.get(sessionId);
  if (own?.title) return own.title;

  const effectiveParentId = own?.parentConversationId || parentConversationId;
  if (isSubagent && effectiveParentId) {
    const parent = guiMap.get(effectiveParentId);
    if (parent?.title) {
      const subLabel = own?.agentName || String(parsedTitle || '').replace(/^\[子代理\]\s*/, '').slice(0, 28);
      return subLabel ? `${parent.title} · ${subLabel}` : parent.title;
    }
  }
  return parsedTitle || sessionId.slice(0, 12);
}

// Lightweight mtime+size metadata cache for fast session listing
const metaCache = new Map();

export async function listSessions(limit = 50) {
  const brainDir = resolveBrainDir();
  if (!brainDir || !fs.existsSync(brainDir)) return [];

  const { map: guiMap } = await fetchGuiConversationMap();

  let entries = [];
  try {
    entries = fs.readdirSync(brainDir, { withFileTypes: true });
  } catch (_) {
    return [];
  }

  const candidates = [];
  for (const ent of entries) {
    if (!ent.isDirectory()) continue;
    const logPath = path.join(brainDir, ent.name, '.system_generated', 'logs', 'transcript.jsonl');
    try {
      const st = fs.statSync(logPath);
      if (st.size > 0) {
        candidates.push({ id: ent.name, logPath, mtimeMs: st.mtimeMs, size: st.size });
      }
    } catch (_) {}
  }

  candidates.sort((a, b) => b.mtimeMs - a.mtimeMs);
  const top = candidates.slice(0, Math.max(1, Math.min(limit, 80)));

  const results = [];
  for (const c of top) {
    let baseMeta;
    const cached = metaCache.get(c.id);
    if (cached && cached.mtimeMs === c.mtimeMs && cached.size === c.size) {
      baseMeta = cached.meta;
    } else {
      try {
        const text = fs.readFileSync(c.logPath, 'utf8');
        const parsed = parseTranscriptJsonl(text, c.id);
        if (!parsed.turns.length) continue;
        const lastTurn = parsed.turns[parsed.turns.length - 1];
        const peakTokens = parsed.turns.reduce((mx, t) => Math.max(mx, t.totalTokens || 0), 0);
        baseMeta = {
          id: c.id,
          parsedTitle: parsed.title,
          parentConversationId: parsed.parentConversationId || '',
          modelName: parsed.modelName,
          isSubagent: parsed.isSubagent,
          hasCompaction: parsed.hasCompaction,
          turnsCount: parsed.turns.length,
          latestTokens: lastTurn?.totalTokens || 0,
          peakTokens,
          updatedAt: new Date(c.mtimeMs).toISOString(),
          mtimeMs: c.mtimeMs,
          size: c.size,
        };
        metaCache.set(c.id, { mtimeMs: c.mtimeMs, size: c.size, meta: baseMeta });
      } catch (_) {
        continue;
      }
    }

    const guiInfo = guiMap.get(c.id);
    const parentGuiInfo = baseMeta.parentConversationId ? guiMap.get(baseMeta.parentConversationId) : null;
    const title = resolveDisplayTitle(
      baseMeta.parsedTitle,
      c.id,
      baseMeta.parentConversationId,
      baseMeta.isSubagent,
      guiMap,
    );
    results.push({
      id: baseMeta.id,
      title,
      projectName: guiInfo?.projectName || parentGuiInfo?.projectName || '',
      modelName: baseMeta.modelName,
      isSubagent: baseMeta.isSubagent,
      hasCompaction: baseMeta.hasCompaction,
      turnsCount: baseMeta.turnsCount,
      latestTokens: baseMeta.latestTokens,
      peakTokens: baseMeta.peakTokens,
      updatedAt: baseMeta.updatedAt,
      mtimeMs: baseMeta.mtimeMs,
      size: baseMeta.size,
      pinned: Boolean(guiInfo?.pinned),
      runState: guiInfo?.runState || '',
    });
  }

  return results;
}

export async function loadSessionById(sessionId, sinceMtimeMs = 0, sinceSize = 0) {
  const brainDir = resolveBrainDir();
  if (!brainDir) throw new Error('未找到 Antigravity brain 目录');

  let targetId = sessionId;
  if (!targetId || targetId === 'latest') {
    const all = await listSessions(5);
    if (!all.length) throw new Error(`目录 ${brainDir} 中暂无可读的 transcript.jsonl`);
    targetId = all[0].id;
  }

  // Prevent path traversal
  if (!/^[a-zA-Z0-9._-]+$/.test(targetId)) {
    throw new Error('非法的会话 ID');
  }

  const logPath = path.join(brainDir, targetId, '.system_generated', 'logs', 'transcript.jsonl');
  if (!fs.existsSync(logPath)) {
    throw new Error(`找不到会话日志: ${targetId}`);
  }

  const st = fs.statSync(logPath);
  if (sinceMtimeMs && sinceSize && st.mtimeMs === sinceMtimeMs && st.size === sinceSize) {
    return { unchanged: true, sessionId: targetId, mtimeMs: st.mtimeMs, size: st.size };
  }

  const text = fs.readFileSync(logPath, 'utf8');
  const parsed = parseTranscriptJsonl(text, targetId);
  const { map: guiMap } = await fetchGuiConversationMap();
  parsed.title = resolveDisplayTitle(
    parsed.title,
    targetId,
    parsed.parentConversationId,
    parsed.isSubagent,
    guiMap,
  );
  parsed.source = parsed.title.slice(0, 18);

  return {
    unchanged: false,
    sessionId: targetId,
    mtimeMs: st.mtimeMs,
    size: st.size,
    updatedAt: new Date(st.mtimeMs).toISOString(),
    session: parsed,
  };
}
