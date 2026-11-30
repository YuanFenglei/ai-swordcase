import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';

/**
 * Normalize to forward-slash repo-relative path.
 */
export function toPosix(p) {
  return String(p || '').replace(/\\/g, '/').replace(/^\/+/, '');
}

/**
 * Determine dedicated widget type for any repo-relative path.
 */
export function classifyFile(relPath) {
  const p = toPosix(relPath);
  const lower = p.toLowerCase();

  if (/(^|\/)tasks\/[^/]+\/process\.md$/i.test(p)) return 'task-process';
  if (/(^|\/)功能\/(.+\/)?看板\.data\.js$/i.test(p) || /(^|\/)skills\/html-deliverable\/templates\/功能看板数据样例\.data\.js$/i.test(p)) {
    return 'feature-board';
  }
  if (/(^|\/)功能\/Index\.md$/i.test(p)) return 'feature-index';
  if (/(^|\/)功能\/ADR\/.+\.md$/i.test(p)) return 'adr';
  if (/(^|\/)经验\/检索\/条目\.json$/i.test(p)) return 'experience-index';
  if (/(^|\/)经验\/.*\.md$/i.test(p) || /(^|\/)knowledge\/.*\.md$/i.test(p)) return 'experience';
  if (/(^|\/)skills\/[^/]+\/SKILL\.md$/i.test(p)) return 'skill';
  if (/(^|\/)(AGENTS|CLAUDE|规则|流程|版本控制)\.md$/i.test(p)) return 'harness-rule';
  if (/(^|\/)(代码地图|资料地图)\/index\.md$/i.test(p)) return 'harness-map';
  if (/^projects\/[^/]+\/canon\.md$/i.test(p)) return 'game-canon';
  if (lower.endsWith('.patch') || lower.endsWith('.diff')) return 'diff';
  if (lower.endsWith('.html')) return 'html-deliverable';
  if (lower.endsWith('.md')) return 'markdown';
  if (lower.endsWith('.json') || lower.endsWith('.js') || lower.endsWith('.mjs') || lower.endsWith('.py') || lower.endsWith('.gd') || lower.endsWith('.ts') || lower.endsWith('.tsx')) {
    return 'code';
  }
  return 'file';
}

export function widgetBadge(widgetType) {
  const map = {
    'task-process': { label: 'TASK', tone: 'amber' },
    'feature-board': { label: '看板', tone: 'emerald' },
    'feature-index': { label: '功能', tone: 'emerald' },
    adr: { label: 'ADR', tone: 'violet' },
    'experience-index': { label: '经验库', tone: 'sky' },
    experience: { label: '经验', tone: 'sky' },
    skill: { label: 'SKILL', tone: 'indigo' },
    'harness-rule': { label: '规则', tone: 'rose' },
    'harness-map': { label: '地图', tone: 'teal' },
    'game-canon': { label: 'CANON', tone: 'amber' },
    diff: { label: 'PATCH', tone: 'sky' },
    'html-deliverable': { label: 'HTML', tone: 'mint' },
    markdown: { label: 'MD', tone: 'slate' },
    code: { label: 'CODE', tone: 'zinc' },
    file: { label: 'FILE', tone: 'zinc' },
  };
  return map[widgetType] || map.file;
}

/**
 * Parse lightweight YAML-like frontmatter from markdown.
 */
export function parseFrontmatter(content) {
  const text = String(content || '').replace(/^\uFEFF/, '');
  const match = text.match(/^---\r?\n([\s\S]*?)\r?\n---\r?\n?/);
  if (!match) {
    return { data: {}, body: text };
  }
  const raw = match[1];
  const body = text.slice(match[0].length);
  const data = {};
  let currentKey = null;
  let currentList = null;

  for (const line of raw.split(/\r?\n/)) {
    const listItem = line.match(/^\s+-\s+(.*)$/);
    if (listItem && currentKey) {
      if (!currentList) {
        currentList = [];
        data[currentKey] = currentList;
      }
      currentList.push(listItem[1].trim().replace(/^["']|["']$/g, ''));
      continue;
    }
    const kv = line.match(/^([A-Za-z0-9_\-\u4e00-\u9fa5]+)\s*:\s*(.*)$/);
    if (kv) {
      currentKey = kv[1].trim();
      const val = kv[2].trim();
      currentList = null;
      if (val && val !== '>-' && val !== '|') {
        data[currentKey] = val.replace(/^["']|["']$/g, '');
      } else {
        data[currentKey] = '';
      }
      continue;
    }
    if (currentKey && /^\s+/.test(line) && !currentList) {
      data[currentKey] = (data[currentKey] ? `${data[currentKey]} ` : '') + line.trim();
    }
  }
  return { data, body };
}

/**
 * Extract first H1 heading and short summary snippet from markdown.
 */
export function extractMdSummary(content, fallbackTitle = '') {
  const { data, body } = parseFrontmatter(content);
  const lines = body.split(/\r?\n/);
  let title = data.name || data.title || '';
  let summary = data.description || data.scope || '';

  for (const line of lines) {
    const h1 = line.match(/^#\s+(.+)$/);
    if (h1 && !title) {
      title = h1[1].trim();
      continue;
    }
    if (!summary) {
      const trimmed = line.trim();
      if (trimmed && !trimmed.startsWith('#') && !trimmed.startsWith('---') && !trimmed.startsWith('|')) {
        summary = trimmed.replace(/^>\s*/, '').replace(/\*\*/g, '').slice(0, 140);
      }
    }
    if (title && summary) break;
  }

  return {
    title: title || fallbackTitle,
    summary,
    frontmatter: data,
  };
}

/**
 * Parse a task process.md file into structured live snapshot + single-word event tags + changed files.
 */
export function parseTaskProcess(content, relPath, absDir) {
  const text = String(content || '').replace(/^\uFEFF/, '');
  const lines = text.split(/\r?\n/);

  const posixRel = toPosix(relPath);
  const folderName = path.basename(path.dirname(posixRel));
  const dateMatch = folderName.match(/^(\d{4}-\d{2}-\d{2})-(.+)$/);
  let title = dateMatch ? dateMatch[2] : folderName;
  const date = dateMatch ? dateMatch[1] : '';

  const snapshot = {
    owner: '',
    ownerShort: '',
    ownerDetail: '',
    status: '',
    statusShort: '',
    statusDetail: '',
    statusFromStream: false,
    branch: '',
    scope: '',
    conclusion: '',
    conclusionSource: '',
    risks: [],
    changedSlice: '',
    changedGroups: [],
    nextStep: '',
    nextStepFromStream: false,
  };

  function splitLeadAndParen(val) {
    const s = String(val || '').trim();
    const m = s.match(/^([^（(]+?)\s*[（(](.+)[）)]\s*$/);
    if (m) return { short: m[1].trim(), detail: m[2].trim() };
    return { short: s, detail: '' };
  }

  function resolveRelativeRepoPath(baseRel, rawHref) {
    const href = String(rawHref || '').trim();
    if (!href || /^(?:https?:|mailto:|file:|#)/i.test(href)) return '';
    const noHash = href.split('#')[0].split('?')[0].trim();
    if (!noHash) return '';
    let decoded = noHash;
    try {
      decoded = decodeURIComponent(noHash);
    } catch {
      // keep raw
    }
    const baseDir = path.posix.dirname(toPosix(baseRel));
    const normalized = path.posix.normalize(path.posix.join(baseDir, decoded.replace(/\\/g, '/')));
    if (!normalized || normalized === '.' || normalized.startsWith('../') || normalized.startsWith('/')) {
      return '';
    }
    return normalized;
  }

  function parseChangedSliceGroups(rawSlice) {
    const text = String(rawSlice || '').trim();
    if (!text) return [];
    const segments = text
      .split(/[；;]+/)
      .map((s) => s.trim().replace(/[。.]$/, ''))
      .filter(Boolean);

    return segments.map((seg) => {
      const m = seg.match(/^([^（(]+?)\s*[（(](.+)[）)](.*)$/);
      if (!m) {
        return { title: seg, items: [], note: '' };
      }
      const head = m[1].trim();
      const inside = m[2].trim();
      const tail = m[3].trim();
      // Split by Chinese enumeration comma '、' or top-level comma (respecting braces like server/{a,b}.mjs)
      const items = [];
      let cur = '';
      let braceDepth = 0;
      for (const ch of inside) {
        if (ch === '{') braceDepth += 1;
        else if (ch === '}') braceDepth = Math.max(0, braceDepth - 1);
        if ((ch === '、' || (ch === ',' && braceDepth === 0)) && braceDepth === 0) {
          if (cur.trim()) items.push(cur.trim());
          cur = '';
        } else {
          cur += ch;
        }
      }
      if (cur.trim()) items.push(cur.trim());
      return { title: head, items, note: tail };
    });
  }

  function matchInlineTags(trimmedLine) {
    const bodyWithoutBullet = trimmedLine.replace(/^(?:[-*]|\d+\.)\s*/, '');
    const leadPrefix = bodyWithoutBullet.match(/^(【[^】]+】\s*)/);
    let rest = leadPrefix ? bodyWithoutBullet.slice(leadPrefix[1].length) : bodyWithoutBullet;
    const prefixText = leadPrefix ? leadPrefix[1] : '';

    const patterns = [
      {
        kind: 'status',
        regex: /^(?:\*\*)?(?:\[|【)状态(?:\]|】)(?:\*\*)?\s*/,
        build: () => ({ kind: 'status', label: '状态', decisionId: '' }),
      },
      {
        kind: 'next',
        regex: /^(?:\*\*)?(?:\[|【)下一步(?:\]|】)(?:\*\*)?\s*/,
        build: () => ({ kind: 'next', label: '下一步', decisionId: '' }),
      },
      {
        kind: 'decision',
        regex: /^(?:\*\*)?(?:\[|【)决策(?:[-－—:\s]+([^\]】]+))?(?:\]|】)(?:\*\*)?\s*/,
        build: (m) => {
          const id = (m[1] || '').trim();
          return { kind: 'decision', label: id ? `决策-${id}` : '决策', decisionId: id };
        },
      },
      {
        kind: 'legacy',
        regex: /^(?:\*\*)?(?:\[|【)拍板\/纠偏(?:\]|】)(?:\*\*)?\s*/,
        build: () => ({ kind: 'legacy', label: '拍板/纠偏', decisionId: '' }),
      },
      {
        kind: 'correction',
        regex: /^(?:\*\*)?(?:\[|【)纠偏(?:\]|】)(?:\*\*)?\s*/,
        build: () => ({ kind: 'correction', label: '纠偏', decisionId: '' }),
      },
      {
        kind: 'rootcause',
        regex: /^(?:\*\*)?(?:\[|【)(?:根因(?:实测|\/踩坑)?|踩坑)(?:\]|】)(?:\*\*)?\s*/,
        build: () => ({ kind: 'rootcause', label: '根因', decisionId: '' }),
      },
      {
        kind: 'acceptance',
        regex: /^(?:\*\*)?(?:\[|【)(?:验收|验证(?:\/验收)?)(?:\]|】)(?:\*\*)?\s*/,
        build: () => ({ kind: 'acceptance', label: '验收', decisionId: '' }),
      },
      {
        kind: 'risk',
        regex: /^(?:\*\*)?(?:\[|【)(?:风险(?:\/阻塞)?|阻塞)(?:\]|】)(?:\*\*)?\s*/,
        build: () => ({ kind: 'risk', label: '风险', decisionId: '' }),
      },
    ];

    const matchedTags = [];
    while (true) {
      let hit = false;
      for (const p of patterns) {
        const m = rest.match(p.regex);
        if (m) {
          matchedTags.push(p.build(m));
          rest = rest.slice(m[0].length);
          hit = true;
          break;
        }
      }
      if (!hit) break;
    }

    if (matchedTags.length === 0) return null;
    const cleaned = `${prefixText}${rest}`.trim();
    return { tags: matchedTags, cleaned };
  }

  const events = [];
  const changedFiles = [];
  const seenChangedPaths = new Set();
  let inTopSection = true;
  let currentH2 = '';
  let activeSnapshotField = null;
  let activeSnapshotItems = [];
  let activeEvent = null;
  let activeEventItems = [];
  let lastStreamStatus = '';
  let lastStreamNextStep = '';
  let lastTimelineItem = '';

  function assignSnapshotField(field, val) {
    const v = String(val || '').trim();
    if (!v) return;
    if (field === 'owner') {
      snapshot.owner = v;
      const sp = splitLeadAndParen(v);
      snapshot.ownerShort = sp.short;
      snapshot.ownerDetail = sp.detail;
    } else if (field === 'status') {
      snapshot.status = v;
      const sp = splitLeadAndParen(v);
      snapshot.statusShort = sp.short;
      snapshot.statusDetail = sp.detail;
    } else if (field === 'branch') {
      snapshot.branch = v;
    } else if (field === 'scope') {
      snapshot.scope = v;
    } else if (field === 'conclusion') {
      snapshot.conclusion = v;
      snapshot.conclusionSource = 'top';
    } else if (field === 'changedSlice') {
      snapshot.changedSlice = v;
      snapshot.changedGroups = parseChangedSliceGroups(v);
    } else if (field === 'nextStep') {
      snapshot.nextStep = v;
    }
  }

  function flushSnapshotField() {
    if (activeSnapshotField && activeSnapshotItems.length > 0) {
      assignSnapshotField(activeSnapshotField, activeSnapshotItems.join('；'));
    }
    activeSnapshotField = null;
    activeSnapshotItems = [];
  }

  function flushEvent() {
    if (activeEvent && activeEventItems.length > 0) {
      const joined = activeEventItems.join('；');
      const combined = activeEvent.raw ? `${activeEvent.raw} ${joined}` : joined;
      const parts = combined.split(/\s*→\s*/);
      activeEvent.raw = combined;
      activeEvent.from = parts[0] || combined;
      activeEvent.to = parts[1] || '';
      activeEvent.reason = parts.slice(2).join(' → ') || '';
    }
    activeEvent = null;
    activeEventItems = [];
  }

  function detectSnapshotField(key) {
    if (key.includes('归属')) return 'owner';
    if (key.includes('状态')) return 'status';
    if (key.includes('分支') || key.includes('工作副本')) return 'branch';
    if (key.includes('范围')) return 'scope';
    if (key.includes('结论') || key.includes('边界')) return 'conclusion';
    if (key.includes('改动') || key.includes('切片')) return 'changedSlice';
    if (key.includes('下一步') || key.includes('下次使用')) return 'nextStep';
    return null;
  }

  for (const rawLine of lines) {
    const isIndented = /^\s{2,}/.test(rawLine);
    const line = rawLine.trim();
    if (!line) continue;

    if (line.startsWith('# ')) {
      flushSnapshotField();
      flushEvent();
      title = line.slice(2).replace(/^任务(?:留痕)?[:：]\s*/, '').trim();
      continue;
    }
    if (line.startsWith('## ')) {
      flushSnapshotField();
      flushEvent();
      inTopSection = false;
      currentH2 = line.slice(3).trim();
      continue;
    }

    if (inTopSection) {
      if (isIndented && activeSnapshotField) {
        const subItem = line.replace(/^(?:[-*]|\d+\.)\s*/, '').trim();
        if (subItem) activeSnapshotItems.push(subItem);
        continue;
      }

      const kvBold = line.match(/^(?:(?:[-*]|\d+\.)\s*)?\*\*([^*：:]+)[：:]?\*\*[：:]?\s*(.*)$/);
      const kvPlain = !kvBold ? line.match(/^(?:(?:[-*]|\d+\.)\s*)?([^：:*#[\]]{2,12})[：:]\s*(.*)$/) : null;
      const kv = kvBold || kvPlain;
      if (kv) {
        const field = detectSnapshotField(kv[1].trim());
        if (field) {
          flushSnapshotField();
          const v = kv[2].trim();
          if (v) {
            assignSnapshotField(field, v);
          } else {
            activeSnapshotField = field;
            activeSnapshotItems = [];
          }
          continue;
        }
      }
      flushSnapshotField();
    }

    // Trailing "## 已改范围" file link list
    if (/^(?:已改范围|改动范围)$/.test(currentH2)) {
      const linkMatches = [...line.matchAll(/\[([^\]]+)\]\(([^)]+)\)/g)];
      for (const lm of linkMatches) {
        const resolved = resolveRelativeRepoPath(posixRel, lm[2]);
        if (resolved && !seenChangedPaths.has(resolved)) {
          seenChangedPaths.add(resolved);
          changedFiles.push({
            label: lm[1].trim(),
            relPath: resolved,
            rawHref: lm[2].trim(),
          });
        }
      }
      continue;
    }

    if (isIndented && activeEvent) {
      const subItem = line.replace(/^(?:[-*]|\d+\.)\s*/, '').trim();
      if (subItem) activeEventItems.push(subItem);
      continue;
    }

    const matched = matchInlineTags(line);
    if (matched) {
      flushEvent();
      const statusTag = matched.tags.find((t) => t.kind === 'status');
      const nextTag = matched.tags.find((t) => t.kind === 'next');
      const eventTags = matched.tags.filter((t) => t.kind !== 'status' && t.kind !== 'next');

      if (statusTag && matched.cleaned) {
        lastStreamStatus = matched.cleaned;
      }
      if (nextTag && matched.cleaned) {
        lastStreamNextStep = matched.cleaned;
      }

      if (eventTags.length > 0) {
        const primary = eventTags[0];
        const kinds = [...new Set(eventTags.map((t) => t.kind))];
        const parts = matched.cleaned.split(/\s*→\s*/);
        activeEvent = {
          kind: primary.kind,
          label: primary.label,
          decisionId: primary.decisionId,
          tags: eventTags,
          kinds,
          raw: matched.cleaned,
          from: parts[0] || matched.cleaned,
          to: parts[1] || '',
          reason: parts.slice(2).join(' → ') || '',
        };
        events.push(activeEvent);
        if (matched.cleaned) lastTimelineItem = matched.cleaned;
      }
      continue;
    }

    if (!inTopSection && !isIndented && /^\d+\.\s+/.test(line)) {
      const plain = line.replace(/^\d+\.\s+/, '').trim();
      if (plain) lastTimelineItem = plain;
    }

    flushEvent();
  }

  flushSnapshotField();
  flushEvent();

  // Derive live snapshot from append-only stream when present (backward compatible with top snapshot)
  if (lastStreamStatus) {
    assignSnapshotField('status', lastStreamStatus);
    snapshot.statusFromStream = true;
  }
  if (lastStreamNextStep) {
    snapshot.nextStep = lastStreamNextStep;
    snapshot.nextStepFromStream = true;
  }
  if (!snapshot.conclusion) {
    const lastAcceptance = [...events].reverse().find((e) => e.kinds?.includes('acceptance'));
    if (lastAcceptance?.raw) {
      snapshot.conclusion = lastAcceptance.raw;
      snapshot.conclusionSource = 'acceptance';
    } else if (lastTimelineItem) {
      snapshot.conclusion = lastTimelineItem;
      snapshot.conclusionSource = 'timeline';
    }
  }
  snapshot.risks = events.filter((e) => e.kinds?.includes('risk')).map((e) => e.raw).filter(Boolean);

  // Canonical 5-state classification: 设计中 / 进行中 / 待验收 / 已阻塞 / 已完成
  let statusKind = 'active';
  const st = snapshot.status.trim();
  const stShort = snapshot.statusShort.trim();
  if (/^设计中$/i.test(stShort) || /^设计中$/i.test(st)) {
    statusKind = 'designing';
  } else if (/^进行中$/i.test(stShort) || /^进行中$/i.test(st)) {
    statusKind = 'active';
  } else if (/^待验收$/i.test(stShort) || /^待验收$/i.test(st)) {
    statusKind = 'review';
  } else if (/^(?:已阻塞|阻塞中|阻塞)$/i.test(stShort) || /^(?:已阻塞|阻塞中|阻塞)$/i.test(st)) {
    statusKind = 'blocked';
  } else if (/^已完成$/i.test(stShort) || /^已完成$/i.test(st)) {
    statusKind = 'done';
  } else if (/待.*(?:验收|选|体验|确认|复看)|待验收|review/i.test(st)) {
    statusKind = 'review';
  } else if (/阻塞|暂停|blocked|失败/i.test(st)) {
    statusKind = 'blocked';
  } else if (/设计中|规划中|构思|未开始|待开始|design|todo/i.test(st)) {
    statusKind = 'designing';
  } else if (/已完成|已关闭|已交付|^完成|done|completed/i.test(st)) {
    statusKind = 'done';
  }

  const eventCounts = {
    total: events.length,
    decision: 0,
    correction: 0,
    rootcause: 0,
    acceptance: 0,
    risk: 0,
    legacy: 0,
  };
  for (const ev of events) {
    const kinds = ev.kinds || [ev.kind];
    for (const k of kinds) {
      if (k in eventCounts) eventCounts[k] += 1;
    }
  }

  // Keep `decisions` populated for backward compatibility with existing callers/tests
  const decisions = events.filter((e) => {
    const kinds = e.kinds || [e.kind];
    return kinds.some((k) => k === 'decision' || k === 'correction' || k === 'legacy');
  });

  // List sibling _local/ files and optional Carrier-B drafts manifest if present
  const localFiles = [];
  let draftsInfo = { baseHead: '', trackedFiles: [], drafts: [] };
  if (absDir) {
    const localDir = path.join(absDir, '_local');
    if (fs.existsSync(localDir) && fs.statSync(localDir).isDirectory()) {
      try {
        for (const name of fs.readdirSync(localDir)) {
          const full = path.join(localDir, name);
          const stat = fs.statSync(full);
          localFiles.push({
            name,
            relPath: toPosix(path.join(path.dirname(posixRel), '_local', name)),
            isDir: stat.isDirectory(),
            size: stat.size,
            mtimeMs: stat.mtimeMs,
          });
        }
      } catch {
        // ignore
      }

      const manifestAbs = path.join(localDir, 'drafts', 'manifest.json');
      if (fs.existsSync(manifestAbs) && fs.statSync(manifestAbs).isFile()) {
        try {
          const mf = JSON.parse(fs.readFileSync(manifestAbs, 'utf8'));
          const taskBaseRel = toPosix(path.dirname(posixRel));
          draftsInfo = {
            baseHead: String(mf.baseHead || ''),
            trackedFiles: Array.isArray(mf.trackedFiles) ? mf.trackedFiles : [],
            drafts: Array.isArray(mf.drafts)
              ? mf.drafts.map((d) => ({
                  id: String(d.id || ''),
                  createdAt: String(d.createdAt || ''),
                  note: String(d.note || ''),
                  autoBackup: !!d.autoBackup,
                  baseHead: String(d.baseHead || ''),
                  treeSha: String(d.treeSha || ''),
                  treeRef: String(d.treeRef || ''),
                  patchRelPath: d.patchFile
                    ? toPosix(path.posix.join(taskBaseRel, '_local', 'drafts', String(d.patchFile)))
                    : '',
                  files: Array.isArray(d.files)
                    ? d.files
                        .filter((f) => f && f.status !== 'X')
                        .map((f) => ({ path: String(f.path || ''), status: String(f.status || 'M') }))
                    : [],
                  skippedCount: Array.isArray(d.skippedFiles) ? d.skippedFiles.length : 0,
                  stats: d.stats || {},
                }))
              : [],
          };
        } catch {
          // ignore malformed manifest
        }
      }
    }
  }

  return {
    relPath: posixRel,
    taskDirRel: toPosix(path.dirname(posixRel)),
    folderName,
    date,
    title,
    statusKind,
    snapshot,
    events,
    eventCounts,
    decisions,
    changedFiles,
    draftsInfo,
    localFiles,
    raw: text,
  };
}

/**
 * Safely parse window.BOARD_DATA from a 看板.data.js file using an isolated VM context.
 */
export function parseBoardDataJs(content, relPath) {
  const text = String(content || '').replace(/^\uFEFF/, '');
  const sandbox = { window: {} };
  try {
    vm.runInNewContext(text, sandbox, { timeout: 150, filename: relPath || 'board.data.js' });
    const data = sandbox.window?.BOARD_DATA;
    if (!data || typeof data !== 'object') {
      return { error: '未解析到 window.BOARD_DATA 对象', relPath: toPosix(relPath), raw: text };
    }
    const isOverview = Array.isArray(data.features);
    return {
      relPath: toPosix(relPath),
      boardKind: isOverview ? 'overview' : 'feature',
      data,
      error: null,
    };
  } catch (err) {
    return {
      relPath: toPosix(relPath),
      boardKind: 'unknown',
      data: null,
      error: `BOARD_DATA 解析失败: ${err.message}`,
      raw: text,
    };
  }
}

/**
 * Parse AGENTS.md action routing & hard baselines into structured visual cards.
 */
export function parseAgentsHarness(content, relPath) {
  const text = String(content || '').replace(/^\uFEFF/, '');
  const lines = text.split(/\r?\n/);

  const anchors = [];
  const routes = [];
  const principles = [];
  let section = '';
  let currentRoute = null;

  for (const rawLine of lines) {
    const line = rawLine.trim();
    const h2 = line.match(/^##\s+(.+)$/);
    if (h2) {
      section = h2[1].trim();
      currentRoute = null;
      continue;
    }

    if (section.includes('项目锚点')) {
      const m = line.match(/^-\s*\*\*([^*：:]+)[：:]?\*\*[：:]?\s*(.+)$/);
      if (m) anchors.push({ key: m[1].trim(), value: m[2].trim() });
      continue;
    }

    if (section.includes('动作路由')) {
      const routeMatch = line.match(/^-\s*\*\*([^*：:]+)[：:]?\*\*[：:]?\s*(.+)$/);
      if (routeMatch) {
        const links = [...routeMatch[2].matchAll(/\[([^\]]+)\]\(([^)]+)\)/g)].map((lm) => ({
          label: lm[1],
          target: lm[2],
        }));
        currentRoute = {
          trigger: routeMatch[1].trim(),
          action: routeMatch[2].trim(),
          links,
          baseline: '',
        };
        routes.push(currentRoute);
        continue;
      }
      const baseMatch = line.match(/^\*\*底线\*\*[：:]\s*(.+)$/);
      if (baseMatch && currentRoute) {
        currentRoute.baseline = baseMatch[1].trim();
      }
      continue;
    }

    if (section.includes('协作原则') || section.includes('排查与证据纪律') || section.includes('Task 极简机制')) {
      const m = line.match(/^-\s*\*\*([^*：:]+)[：:]?\*\*[：:]?\s*(.+)$/);
      if (m) {
        principles.push({ section, title: m[1].trim(), desc: m[2].trim() });
      }
    }
  }

  return {
    relPath: toPosix(relPath),
    anchors,
    routes,
    principles,
    raw: text,
  };
}

/**
 * Parse 规则.md task-tracking decision table into visual rows.
 */
export function parseRulesTable(content, relPath) {
  const text = String(content || '').replace(/^\uFEFF/, '');
  const rows = [];
  let inTable = false;
  let headerSkipped = false;

  for (const rawLine of text.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (/^\|\s*场景\s*\|/.test(line)) {
      inTable = true;
      headerSkipped = false;
      continue;
    }
    if (inTable) {
      if (!line.startsWith('|')) {
        inTable = false;
        continue;
      }
      if (!headerSkipped && /^\|[\s:-]+\|/.test(line)) {
        headerSkipped = true;
        continue;
      }
      const cells = line
        .split('|')
        .slice(1, -1)
        .map((c) => c.trim());
      if (cells.length >= 2) {
        const scene = cells[0];
        const policy = cells[1];
        let tone = 'neutral';
        if (scene.includes('黑名单') || policy.includes('一律不新建')) tone = 'skip';
        else if (scene.includes('动工') || policy.includes('进入')) tone = 'enter';
        else if (scene.includes('覆写')) tone = 'override';
        else if (scene.includes('灰区')) tone = 'gray';
        rows.push({ scene, policy, tone });
      }
    }
  }

  return {
    relPath: toPosix(relPath),
    decisionRows: rows,
    raw: text,
  };
}

/**
 * Parse Markdown table rows from a doc (e.g., 功能/Index.md, 代码地图/index.md, 资料地图/index.md).
 */
export function parseMarkdownTables(content) {
  const text = String(content || '').replace(/^\uFEFF/, '');
  const tables = [];
  let currentHeading = '';
  let currentTable = null;

  for (const rawLine of text.split(/\r?\n/)) {
    const line = rawLine.trim();
    const hm = line.match(/^#{1,3}\s+(.+)$/);
    if (hm) {
      currentHeading = hm[1].trim();
      currentTable = null;
      continue;
    }
    if (line.startsWith('|') && line.endsWith('|')) {
      const cells = line
        .split('|')
        .slice(1, -1)
        .map((c) => c.trim());
      if (!currentTable) {
        currentTable = { heading: currentHeading, headers: cells, rows: [], sawSep: false };
        tables.push(currentTable);
      } else if (!currentTable.sawSep && cells.every((c) => /^[:\-\s]+$/.test(c))) {
        currentTable.sawSep = true;
      } else {
        currentTable.rows.push(cells);
      }
    } else {
      currentTable = null;
    }
  }
  return tables.filter((t) => t.headers.length > 0 && t.rows.length > 0);
}

/**
 * Parse a Skill directory (SKILL.md + bundled scripts/templates/references).
 */
export function parseSkill(absSkillMd, relPath, scope = 'root') {
  const raw = fs.readFileSync(absSkillMd, 'utf8');
  const { data, body } = parseFrontmatter(raw);
  const dir = path.dirname(absSkillMd);
  const dirName = path.basename(dir);

  const extras = [];
  for (const sub of ['scripts', 'templates', 'references', 'agents']) {
    const subDir = path.join(dir, sub);
    if (fs.existsSync(subDir) && fs.statSync(subDir).isDirectory()) {
      try {
        for (const f of fs.readdirSync(subDir)) {
          extras.push({
            group: sub,
            name: f,
            relPath: toPosix(path.join(path.dirname(relPath), sub, f)),
          });
        }
      } catch {
        // ignore
      }
    }
  }

  const headings = body
    .split(/\r?\n/)
    .filter((l) => /^##\s+/.test(l))
    .map((l) => l.replace(/^##\s+/, '').trim())
    .slice(0, 8);

  return {
    id: `${scope}:${data.name || dirName}`,
    name: data.name || dirName,
    description: data.description || extractMdSummary(body, dirName).summary,
    scope,
    relPath: toPosix(relPath),
    extras,
    headings,
  };
}
