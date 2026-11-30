import { ICONS, tileForWidget } from './icons.js';
import { escapeHtml, renderMarkdown, splitMarkdownSections } from './markdown.js';

export function formatRelTime(mtimeMs) {
  if (!mtimeMs) return '';
  const diff = Math.max(0, Date.now() - mtimeMs);
  const sec = Math.floor(diff / 1000);
  if (sec < 60) return `${sec}s 前`;
  const min = Math.floor(sec / 60);
  if (min < 60) return `${min}m 前`;
  const hr = Math.floor(min / 60);
  if (hr < 24) return `${hr}h 前`;
  const d = new Date(mtimeMs);
  return `${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}

export function renderTip(tipText, { alignRight = false, symbol = '?' } = {}) {
  const clean = String(tipText || '').trim();
  if (!clean) return '';
  return `<span class="tip-wrap ${alignRight ? 'align-right' : ''}" data-tip-wrap>
    <button type="button" class="tip-btn" data-action="toggle-tip" aria-label="查看说明">${escapeHtml(symbol)}</button>
    <span class="tip-popover">${escapeHtml(clean)}</span>
  </span>`;
}

export function renderTextWithTips(rawText) {
  const text = String(rawText || '');
  if (!text) return '';
  const parts = [];
  const regex = /[（(]([^()（）]{4,})[）)]/g;
  let last = 0;
  let m;
  while ((m = regex.exec(text)) !== null) {
    const before = text.slice(last, m.index);
    if (before) parts.push(escapeHtml(before));
    parts.push(renderTip(m[1].trim(), { symbol: 'i' }));
    last = regex.lastIndex;
  }
  if (last < text.length) parts.push(escapeHtml(text.slice(last)));
  return parts.join('');
}

const TASK_STATUS_META = {
  designing: { cls: 'status-designing', label: '设计中' },
  active: { cls: 'status-active', label: '进行中' },
  review: { cls: 'status-review', label: '待验收' },
  blocked: { cls: 'status-blocked', label: '已阻塞' },
  done: { cls: 'status-done', label: '已完成' },
  todo: { cls: 'status-review', label: '待验收' },
};

function statusPillHtml(statusKind, statusShort, statusDetail, fullStatus = '') {
  const meta = TASK_STATUS_META[statusKind] || TASK_STATUS_META.active;
  const label = meta.label;
  const rawFull = String(fullStatus || statusShort || '').trim();
  const detailTip = statusDetail || (rawFull && rawFull !== label ? rawFull : '');
  return `<span class="status-pill ${meta.cls}">${escapeHtml(label)}${detailTip ? renderTip(detailTip, { alignRight: true, symbol: 'i' }) : ''}</span>`;
}

// ============================================================================
// 1. Overview — KPI Grid (incl. 功能) + Core Asset Card Wall (NO duplicate Recent list!)
// ============================================================================

function buildOverviewWallCards(snap) {
  const cards = [];
  const seen = new Set();

  const pushCard = (card) => {
    if (!card.relPath || seen.has(card.relPath)) return;
    seen.add(card.relPath);
    cards.push({ ...card });
  };

  // 1) 本仓库功能（优先展示子看板，无子看板则落到主文档）
  const rootFeatures = snap.features?.root;
  const subByName = new Map((rootFeatures?.subBoards || []).map((sb) => [sb.featureName, sb]));
  const registered = rootFeatures?.overviewBoard?.data?.features || [];
  for (const f of registered) {
    const dirName = String(f.dir || '').replace(/\/+$/, '');
    const sb = subByName.get(dirName);
    const relPath = sb?.relPath || (f.board ? `功能/${f.board}` : f.hub ? `功能/${f.hub}` : '');
    const c = f.counts || {};
    const subText = f.board
      ? `待办 ${c.todo ?? 0} · 进行中 ${c.doing ?? 0} · 已完成 ${c.done ?? 0}`
      : relPath;
    pushCard({
      category: 'feature',
      relPath,
      title: f.title || dirName || '功能看板',
      sub: subText,
      badge: '功能',
      tone: 'emerald',
      widgetType: 'feature-board',
      cta: '打开看板',
    });
  }
  for (const sb of rootFeatures?.subBoards || []) {
    const prog = sb.data?.progress || {};
    pushCard({
      category: 'feature',
      relPath: sb.relPath,
      title: sb.data?.meta?.feature || sb.featureName,
      sub: `待办 ${prog.todo?.length ?? 0} · 进行中 ${prog.doing?.length ?? 0} · 已完成 ${prog.done?.length ?? 0}`,
      badge: '功能',
      tone: 'emerald',
      widgetType: 'feature-board',
      cta: '打开看板',
    });
  }

  // 2) 独立游戏项目 & 根目录交付物
  for (const p of (snap.world?.projects || []).filter((x) => !x.isTemplate)) {
    const target = p.canonRel || p.docs?.[0]?.relPath;
    if (target) {
      pushCard({
        category: 'game',
        relPath: target,
        title: p.name,
        sub: `${p.docs?.length || 0} 份设计稿${p.canonRel ? ' · canon.md' : ''}`,
        badge: p.hasGodot ? 'GODOT' : 'GAME',
        tone: 'amber',
        widgetType: 'game-canon',
        cta: '查看定稿',
      });
    }
  }
  const deliverables = [...(snap.world?.deliverables || [])].sort(
    (a, b) => (b.widgetType === 'html-deliverable' ? 1 : 0) - (a.widgetType === 'html-deliverable' ? 1 : 0),
  );
  for (const d of deliverables.slice(0, 4)) {
    pushCard({
      category: 'game',
      relPath: d.relPath,
      title: d.name.replace(/\.(md|html)$/i, ''),
      sub: d.relPath,
      badge: d.badge?.label || 'FILE',
      tone: d.badge?.tone || 'mint',
      widgetType: d.widgetType,
      cta: '打开控件',
    });
  }

  // 3) Task 活快照
  for (const t of (snap.tasks || []).slice(0, 4)) {
    const statusLabel = (TASK_STATUS_META[t.statusKind] || TASK_STATUS_META.active).label;
    pushCard({
      category: 'task',
      relPath: t.relPath,
      title: t.title,
      sub: `${t.date || 'TASK'} · ${statusLabel}`,
      badge: 'TASK',
      tone: 'amber',
      widgetType: 'task-process',
      cta: '查看快照',
    });
  }

  // 4) 知识沉淀 & Harness 蓝图
  for (const k of (snap.experiences?.knowledgeDocs || []).filter((x) => !x.relPath.endsWith('/README.md')).slice(0, 3)) {
    pushCard({
      category: 'knowledge',
      relPath: k.relPath,
      title: k.title,
      sub: k.relPath,
      badge: k.kind || '知识',
      tone: 'sky',
      widgetType: 'experience',
      cta: '阅读章节',
    });
  }
  if (snap.harness?.hasTemplate) {
    pushCard({
      category: 'knowledge',
      relPath: 'harness-template/AGENTS.md',
      title: 'Harness 模板蓝图',
      sub: 'harness-template/AGENTS.md',
      badge: '规则',
      tone: 'rose',
      widgetType: 'harness-rule',
      cta: '查看规范',
    });
  }

  return cards;
}

export function renderOverview(state) {
  const snap = state.snapshot;
  const counts = snap.counts || {};
  const wallFilter = state.wallFilter || 'all';
  const allCards = buildOverviewWallCards(snap);
  const filteredCards = wallFilter === 'all' ? allCards : allCards.filter((c) => c.category === wallFilter);

  const wallTabs = [
    { id: 'all', label: '全部', count: allCards.length },
    { id: 'feature', label: '功能', count: allCards.filter((c) => c.category === 'feature').length },
    { id: 'task', label: 'Task', count: allCards.filter((c) => c.category === 'task').length },
    { id: 'game', label: '游戏与交付', count: allCards.filter((c) => c.category === 'game').length },
    { id: 'knowledge', label: '知识与规范', count: allCards.filter((c) => c.category === 'knowledge').length },
  ].filter((t) => t.id === 'all' || t.count > 0);

  return `
    <div class="section-header">
      <div class="section-title">
        ${ICONS.logo}
        <span>${escapeHtml(snap.repoName || '万剑匣')} · 总览</span>
        ${renderTip('点击卡片弹出只读大浮窗预览，右键缩回或返回上一级；点击卡片按钮直接打开具体文档。')}
      </div>
      <div class="btn-row">
        <button class="btn" data-action="run-health">${ICONS.check} <span>巡检</span></button>
        <button class="btn primary" data-action="switch-view" data-view="harness">${ICONS.harness} <span>Harness</span></button>
      </div>
    </div>

    <div class="kpi-grid">
      <div class="kpi-card" data-action="switch-view" data-view="features">
        <div class="kpi-val">${counts.features ?? 0}</div>
        <div class="kpi-label">${ICONS.board} 功能</div>
      </div>
      <div class="kpi-card" data-action="switch-view" data-view="tasks">
        <div class="kpi-val">${counts.tasks ?? 0}</div>
        <div class="kpi-label">${ICONS.task} Task 清单</div>
      </div>
      <div class="kpi-card" data-action="switch-view" data-view="experience">
        <div class="kpi-val">${counts.knowledge ?? 0}</div>
        <div class="kpi-label">${ICONS.experience} 经验与知识</div>
      </div>
      <div class="kpi-card" data-action="switch-view" data-view="skills">
        <div class="kpi-val">${counts.skills ?? 0}</div>
        <div class="kpi-label">${ICONS.skill} Skill 卡片墙</div>
      </div>
      <div class="kpi-card" data-action="switch-view" data-view="worldbook">
        <div class="kpi-val">${counts.projects ?? 0}</div>
        <div class="kpi-label">${ICONS.worldbook} 独立游戏</div>
      </div>
    </div>

    <div class="dashed-divider">
      <span>核心资产卡片墙</span>
      <span class="count-pill">${filteredCards.length}</span>
    </div>

    <div class="chip-row">
      ${wallTabs
        .map(
          (t) => `
        <button class="chip ${wallFilter === t.id ? 'active' : ''}" data-action="set-wall-filter" data-val="${t.id}">
          <span>${t.label}</span>
          <span class="count-pill">${t.count}</span>
        </button>`,
        )
        .join('')}
    </div>

    ${
      filteredCards.length
        ? `<div class="shelf-grid">
            ${filteredCards
              .map(
                (c) => `
              <div class="deliverable-card" data-preview-file="${escapeHtml(c.relPath)}" title="左键只读浮窗预览 · 点击下方按钮打开具体文档">
                <div class="deliverable-tile tone-${escapeHtml(c.tone || 'zinc')}">
                  <span class="pixel-badge">${escapeHtml(c.badge)}</span>
                  ${tileForWidget(c.widgetType)}
                </div>
                <div class="deliverable-body">
                  <div class="deliverable-name">${escapeHtml(c.title)}</div>
                  <div class="deliverable-path">${escapeHtml(c.sub)}</div>
                  <button type="button" class="deliverable-cta" data-open-file="${escapeHtml(c.relPath)}">${escapeHtml(c.cta || '打开控件')}</button>
                </div>
              </div>`,
              )
              .join('')}
          </div>`
        : '<div class="empty-box">当前分类下暂无卡片</div>'
    }
  `;
}

// ============================================================================
// 2. Task List (Top-level Slim Inventory) & Sectioned Task Zones
// ============================================================================

function renderChangedSliceCollapsible(task) {
  const groups = task.snapshot?.changedGroups || [];
  const raw = task.snapshot?.changedSlice || '';
  if (!raw && !groups.length) return '<div class="empty-box">未记录改动切片</div>';

  const extractClickablePath = (text) => {
    const clean = text.replace(/`/g, '').trim();
    if (/^[A-Za-z0-9_.\-\u4e00-\u9fa5/]+\.(md|js|mjs|cjs|json|html|py|css|svg|gd)$/i.test(clean) && !clean.includes('{')) {
      return clean;
    }
    return '';
  };

  return `
    <div class="card">
      ${
        groups.length
          ? groups
              .map(
                (g) => `
              <details class="collapsible-box" style="margin-bottom:8px;" open>
                <summary>
                  <span><span class="collapsible-chevron">▸</span> ${escapeHtml(g.title)}${g.note ? renderTip(g.note, { symbol: 'i' }) : ''}</span>
                  <span class="count-pill">${g.items?.length || 1}</span>
                </summary>
                <div class="collapsible-body">
                  ${
                    g.items?.length
                      ? `<div class="change-file-list" style="margin-top:8px;">
                          ${g.items
                            .map((item) => {
                              const pathHint = extractClickablePath(item);
                              return pathHint
                                ? `<button type="button" class="change-file-pill clickable" data-open-file="${escapeHtml(pathHint)}">${escapeHtml(item)}</button>`
                                : `<span class="change-file-pill">${escapeHtml(item)}</span>`;
                            })
                            .join('')}
                        </div>`
                      : `<div class="section-sub" style="margin-top:6px;">${renderTextWithTips(g.title)}</div>`
                  }
                </div>
              </details>`,
              )
              .join('')
          : `<div class="snapshot-val">${renderTextWithTips(raw)}</div>`
      }
    </div>
  `;
}

const EVENT_KIND_META = {
  decision: { label: '决策', cls: 'kind-decision' },
  correction: { label: '纠偏', cls: 'kind-correction' },
  rootcause: { label: '根因', cls: 'kind-rootcause' },
  acceptance: { label: '验收', cls: 'kind-acceptance' },
  risk: { label: '风险', cls: 'kind-risk' },
  legacy: { label: '拍板/纠偏', cls: 'kind-legacy' },
};

function renderChangedScopeSection(task) {
  const files = task.changedFiles || [];
  if (files.length > 0) {
    return `
      <div class="list-card">
        ${files
          .map(
            (f) => `
          <button type="button" class="list-row" data-open-file="${escapeHtml(f.relPath)}">
            <span class="pixel-badge">FILE</span>
            <div class="list-row-main">
              <div class="list-row-title">${escapeHtml(f.label)}</div>
              <div class="list-row-sub" style="font-family:var(--font-mono);">${escapeHtml(f.relPath)}</div>
            </div>
          </button>`,
          )
          .join('')}
      </div>
    `;
  }
  return renderChangedSliceCollapsible(task);
}

function renderEventCard(ev) {
  const tags = Array.isArray(ev.tags) && ev.tags.length > 0
    ? ev.tags
    : [{ kind: ev.kind, label: ev.label }];
  const primaryMeta = EVENT_KIND_META[tags[0].kind] || EVENT_KIND_META.legacy;
  const badgesHtml = tags
    .map((tg) => {
      const m = EVENT_KIND_META[tg.kind] || EVENT_KIND_META.legacy;
      return `<span class="decision-inline-badge ${m.cls}">${escapeHtml(tg.label || m.label)}</span>`;
    })
    .join('');
  return `
    <div class="decision-card ${primaryMeta.cls}">
      <div style="display:flex;align-items:center;gap:6px;flex-wrap:wrap;">
        ${ICONS.bolt}
        ${badgesHtml}
      </div>
      ${
        ev.to
          ? `<div class="decision-flow">
               <span class="decision-from">${renderTextWithTips(ev.from)}</span>
               <span class="decision-arrow">→</span>
               <span class="decision-to">${renderTextWithTips(ev.to)}</span>
             </div>`
          : `<div class="decision-flow"><span class="decision-to">${renderTextWithTips(ev.raw)}</span></div>`
      }
      ${ev.reason ? `<div class="decision-reason">依据：${renderTextWithTips(ev.reason)}</div>` : ''}
    </div>
  `;
}

function formatTaskSummaryLine(t) {
  const parts = [t.snapshot?.ownerShort || '通用'];
  const c = t.eventCounts || {};
  if (c.decision) parts.push(`决策 ${c.decision}`);
  if (c.correction) parts.push(`纠偏 ${c.correction}`);
  if (c.rootcause) parts.push(`根因 ${c.rootcause}`);
  if (c.acceptance) parts.push(`验收 ${c.acceptance}`);
  if (c.risk) parts.push(`风险 ${c.risk}`);
  if (c.legacy && !c.decision) parts.push(`记录 ${c.legacy}`);
  const draftCount = t.draftsInfo?.drafts?.length || 0;
  if (draftCount) parts.push(`草稿 ${draftCount}`);
  const changedCount = t.changedFiles?.length || t.snapshot?.changedGroups?.length || 0;
  if (changedCount) parts.push(`已改 ${changedCount}`);
  return parts.join(' · ');
}

function renderTaskDraftsSection(task) {
  const info = task.draftsInfo || { baseHead: '', trackedFiles: [], drafts: [] };
  const drafts = [...(info.drafts || [])].reverse();
  const taskDir = task.taskDirRel || String(task.relPath || '').replace(/\/process\.md$/i, '');
  const saveCmd = `请先为当前任务 \`${taskDir}\` 保存一版代码与文档草稿快照：\npython 工具/task_draft.py save "${taskDir}" "一句话备注"`;
  const restoreBaseCmd = `请执行任务草稿恢复脚本，将任务 \`${taskDir}\` 还原到动工前基线 base（恢复前会自动保存当前未提交现场为保底草稿）：\npython 工具/task_draft.py restore "${taskDir}" base`;

  const topBar = `
    <div class="draft-toolbar">
      <div style="display:flex;align-items:center;gap:6px;flex-wrap:wrap;">
        <span class="meta-pill">载体 B · .patch + refs/drafts</span>
        ${info.baseHead ? `<span class="meta-pill" style="font-family:var(--font-mono);">基线 ${escapeHtml(info.baseHead.slice(0, 7))}</span>` : ''}
      </div>
      <div class="btn-row">
        <button type="button" class="btn" data-copy-prompt-text="${escapeHtml(saveCmd)}">${ICONS.context} 复制存档指令</button>
        ${
          drafts.length
            ? `<button type="button" class="btn" data-copy-prompt-text="${escapeHtml(restoreBaseCmd)}">${ICONS.refresh} 复制回基线指令</button>`
            : ''
        }
      </div>
    </div>
  `;

  if (!drafts.length) {
    return `
      ${topBar}
      <div class="empty-box">
        本任务暂无草稿快照。需要保留可回退中间态时，点右上「复制存档指令」交给 AI 运行 <code>task_draft.py save</code>，后续可一键预览 .patch 或复制回滚指令。
      </div>
    `;
  }

  return `
    ${topBar}
    ${drafts
      .map((d) => {
        const restoreCmd = `请执行任务草稿恢复脚本，将任务 \`${taskDir}\` 恢复到草稿 \`${d.id}\`（恢复前会自动把当前未提交现场保存为保底草稿）：\npython 工具/task_draft.py restore "${taskDir}" ${d.id}`;
        const st = d.stats || {};
        const timeShort = d.createdAt ? d.createdAt.replace('T', ' ').slice(0, 16) : '';
        return `
          <div class="draft-card ${d.autoBackup ? 'is-backup' : ''}">
            <div class="draft-head">
              <div style="display:flex;align-items:center;gap:6px;flex-wrap:wrap;min-width:0;">
                <span class="pixel-badge">${escapeHtml(d.id)}</span>
                ${d.autoBackup ? '<span class="draft-backup-pill">自动保底</span>' : ''}
                <span class="draft-note">${escapeHtml(d.note || '未填写备注')}</span>
              </div>
              <div class="btn-row">
                ${
                  d.patchRelPath
                    ? `<button type="button" class="btn" data-open-file="${escapeHtml(d.patchRelPath)}">${ICONS.preview} 预览 .patch</button>`
                    : ''
                }
                <button type="button" class="btn primary" data-copy-prompt-text="${escapeHtml(restoreCmd)}" data-copy-rel="${escapeHtml(d.patchRelPath || '')}">${ICONS.context} 复制恢复指令</button>
              </div>
            </div>
            <div class="draft-meta">
              ${timeShort ? `<span>${escapeHtml(timeShort)}</span>` : ''}
              ${d.treeSha ? `<span style="font-family:var(--font-mono);">tree ${escapeHtml(d.treeSha.slice(0, 8))}</span>` : ''}
              <span>文件 ${st.files ?? d.files?.length ?? 0} · 新增 ${st.added ?? 0} · 修改 ${st.modified ?? 0} · 删除 ${st.deleted ?? 0}</span>
              ${d.skippedCount ? `<span>已跳过 ${d.skippedCount} 个非文本/忽略文件</span>` : ''}
            </div>
            ${
              d.files?.length
                ? `<div class="change-file-list" style="margin-top:7px;">
                    ${d.files
                      .map(
                        (f) =>
                          `<button type="button" class="change-file-pill clickable" data-open-file="${escapeHtml(f.path)}"><span class="draft-st st-${escapeHtml(f.status.toLowerCase())}">${escapeHtml(f.status)}</span> ${escapeHtml(f.path)}</button>`,
                      )
                      .join('')}
                  </div>`
                : ''
            }
          </div>
        `;
      })
      .join('')}
  `;
}

function renderTaskGitSection(task) {
  const commits = task.gitCommits || [];
  const taskDir = task.taskDirRel || String(task.relPath || '').replace(/\/process\.md$/i, '');
  const trailerText = `Task: ${taskDir}`;
  const matchLabelMap = {
    both: '指针 + 路径',
    trailer: 'Task 指针',
    path: '路径关联',
  };

  const topBar = `
    <div class="draft-toolbar">
      <span class="meta-pill">只读关联 git log · 匹配 Task 指针与任务目录历史</span>
      <button type="button" class="btn" data-copy-prompt-text="${escapeHtml(trailerText)}">${ICONS.context} 复制 Task 提交尾巴</button>
    </div>
  `;

  if (!commits.length) {
    return `
      ${topBar}
      <div class="empty-box">
        暂未检测到与本任务关联的 Git 提交。正式提交时在提交说明末尾附 <code>Task: ${escapeHtml(taskDir)}</code> 即可自动聚合至此。
      </div>
    `;
  }

  return `
    ${topBar}
    ${commits
      .map((c) => {
        const inspectCmd = `请使用只读命令 git show --stat ${c.shortSha} 帮我查看提交 ${c.shortSha}（${c.subject}）的具体改动：`;
        return `
          <div class="git-commit-card">
            <div class="draft-head">
              <div style="display:flex;align-items:center;gap:6px;flex-wrap:wrap;min-width:0;">
                <span class="git-sha-pill">${escapeHtml(c.shortSha)}</span>
                <span class="meta-pill">${escapeHtml(matchLabelMap[c.matchBy] || '路径关联')}</span>
                <span class="draft-note">${escapeHtml(c.subject)}</span>
              </div>
              <button type="button" class="btn" data-copy-prompt-text="${escapeHtml(inspectCmd)}">${ICONS.context} 复制审阅指令</button>
            </div>
            <div class="draft-meta">
              <span>${escapeHtml(c.date)}</span>
              ${c.author ? `<span>${escapeHtml(c.author)}</span>` : ''}
              ${c.stat ? `<span style="font-family:var(--font-mono);">${escapeHtml(c.stat)}</span>` : ''}
            </div>
          </div>
        `;
      })
      .join('')}
  `;
}

function renderDiffWidget(file, { readOnly = false } = {}) {
  const allLines = String(file.raw || '').split(/\r?\n/);
  const MAX_LINES = 1400;
  const truncated = allLines.length > MAX_LINES;
  const visible = truncated ? allLines.slice(0, MAX_LINES) : allLines;

  let added = 0;
  let removed = 0;
  for (const l of allLines) {
    if (l.startsWith('+') && !l.startsWith('+++')) added += 1;
    else if (l.startsWith('-') && !l.startsWith('---')) removed += 1;
  }

  const diffRows = visible
    .map((line, idx) => {
      let cls = 'diff-ctx';
      if (line.startsWith('diff --git ') || line.startsWith('index ') || line.startsWith('--- ') || line.startsWith('+++ ') || line.startsWith('new file') || line.startsWith('deleted file')) {
        cls = 'diff-file';
      } else if (line.startsWith('@@')) {
        cls = 'diff-hunk';
      } else if (line.startsWith('+')) {
        cls = 'diff-add';
      } else if (line.startsWith('-')) {
        cls = 'diff-del';
      }
      return `<div class="diff-line ${cls}"><span class="diff-ln">${idx + 1}</span><span class="diff-code">${escapeHtml(line || ' ')}</span></div>`;
    })
    .join('');

  return `
    <div class="doc-header-bar">
      <div style="min-width:0;">
        <div class="section-title" style="font-size:14px;">
          <span class="pixel-badge">PATCH</span>
          <span>${escapeHtml(file.name)}</span>
          <span class="diff-stat-add">+${added}</span>
          <span class="diff-stat-del">-${removed}</span>
        </div>
        <div class="section-sub" style="font-family:var(--font-mono);font-size:11px;">${escapeHtml(file.relPath)} · ${allLines.length} 行</div>
      </div>
      <div class="btn-row">
        <button class="btn primary" data-action="open-in-host" data-uri="${escapeHtml(file.fileUri)}" data-rel="${escapeHtml(file.relPath)}">${ICONS.external} 跳转原文</button>
      </div>
    </div>
    ${
      allLines.length === 1 && !allLines[0]
        ? '<div class="empty-box">该补丁文件为空（与基线无文本差异）</div>'
        : `<div class="diff-view">${diffRows}</div>`
    }
    ${
      truncated
        ? `<div class="section-sub" style="margin-top:8px;">仅展示前 ${MAX_LINES} 行（共 ${allLines.length} 行），点右上「跳转原文」查看完整补丁${readOnly ? '' : '或切换编辑模式'}。</div>`
        : ''
    }
  `;
}

export function renderTasksView(state) {
  const tasks = state.snapshot.tasks || [];
  const filter = state.taskFilter || 'all';
  const countBy = (kind) => tasks.filter((t) => t.statusKind === kind).length;
  const filtered = filter === 'all' ? tasks : tasks.filter((t) => t.statusKind === filter);

  const filterChips = [
    { id: 'all', label: '全部', count: tasks.length, always: true },
    { id: 'designing', label: '设计中', count: countBy('designing'), always: true },
    { id: 'active', label: '进行中', count: countBy('active'), always: true },
    { id: 'review', label: '待验收', count: countBy('review'), always: true },
    { id: 'blocked', label: '已阻塞', count: countBy('blocked'), always: false },
    { id: 'done', label: '已完成', count: countBy('done'), always: true },
  ].filter((c) => c.always || c.count > 0);

  return `
    <div class="section-header">
      <div class="section-title">
        ${ICONS.task}
        <span>Task 清单</span>
        ${renderTip('仅展示任务列表与状态；点击某条进入分区展示（快照 / 关键记录 / 已改范围 / 章节），不在此堆叠正文。')}
      </div>
    </div>

    <div class="chip-row">
      ${filterChips
        .map(
          (ch) => `
        <button class="chip ${filter === ch.id ? 'active' : ''}" data-action="set-task-filter" data-val="${ch.id}">
          <span>${ch.label}</span>${ch.count > 0 ? `<span class="count-pill">${ch.count}</span>` : ''}
        </button>`,
        )
        .join('')}
    </div>

    <div class="list-card">
      ${
        filtered.length
          ? filtered
              .map(
                (t) => `
              <div class="list-row" data-open-file="${escapeHtml(t.relPath)}">
                <span class="pixel-badge">${escapeHtml(t.date || 'TASK')}</span>
                <div class="list-row-main">
                  <div class="list-row-title">${escapeHtml(t.title)}</div>
                  <div class="list-row-sub">${escapeHtml(formatTaskSummaryLine(t))}</div>
                </div>
                <div class="list-row-right">
                  ${statusPillHtml(t.statusKind, t.snapshot?.statusShort, t.snapshot?.statusDetail, t.snapshot?.status)}
                  <button class="btn" data-copy-prompt-file="${escapeHtml(t.relPath)}">复制</button>
                </div>
              </div>`,
              )
              .join('')
          : '<div class="empty-box" style="border:none;">当前筛选下暂无 Task</div>'
      }
    </div>
  `;
}

export function renderTaskFileWidget(file, tab) {
  const t = file.structured;
  if (!t) return renderSectionedMarkdown(file, tab);

  const parsedMd = splitMarkdownSections(file.raw);
  const events = t.events || t.decisions || [];
  const hasChangedFiles = (t.changedFiles?.length || 0) > 0;
  const docSections = parsedMd.sections.filter(
    (s) => s.id !== 'intro' && !(hasChangedFiles && /^(?:已改范围|改动范围)$/.test(s.title.trim())),
  );
  const zone = tab.activeZone || 'snapshot';
  const eventFilter = tab.eventFilter || 'all';
  const s = t.snapshot || {};
  const changedCount = hasChangedFiles
    ? t.changedFiles.length
    : s.changedGroups?.reduce((n, g) => n + Math.max(1, g.items?.length || 0), 0) || 0;

  const draftCount = t.draftsInfo?.drafts?.length || 0;
  const gitCount = t.gitCommits?.length || 0;

  const zones = [
    { id: 'snapshot', label: '核心快照' },
    { id: 'events', label: '关键记录', count: events.length },
    { id: 'changes', label: '已改范围', count: changedCount },
    { id: 'drafts', label: '草稿快照', count: draftCount },
    { id: 'git', label: 'Git 提交', count: gitCount },
    ...docSections.map((sec) => ({ id: `md:${sec.id}`, label: sec.title })),
  ];
  if (t.localFiles?.length) {
    zones.push({ id: 'local', label: '_local 证据', count: t.localFiles.length });
  }

  let body = '';
  if (zone === 'snapshot') {
    body = `
      <div class="card">
        <div class="compact-kv-grid">
          <div class="snapshot-cell">
            <div class="snapshot-label">归属</div>
            <div class="snapshot-val">${escapeHtml(s.ownerShort || s.owner || '无')}${s.ownerDetail ? renderTip(s.ownerDetail, { symbol: 'i' }) : ''}</div>
          </div>
          <div class="snapshot-cell">
            <div class="snapshot-label">状态</div>
            <div class="snapshot-val">${statusPillHtml(t.statusKind, s.statusShort, s.statusDetail, s.status)}</div>
          </div>
          ${
            s.branch
              ? `<div class="snapshot-cell"><div class="snapshot-label">工作副本 / 分支</div><div class="snapshot-val">${escapeHtml(s.branch)}</div></div>`
              : ''
          }
          ${
            s.scope
              ? `<div class="snapshot-cell wide"><div class="snapshot-label">本轮范围</div><div class="snapshot-val">${renderTextWithTips(s.scope)}</div></div>`
              : ''
          }
          ${
            s.conclusion
              ? `<div class="snapshot-cell wide"><div class="snapshot-label">${s.conclusionSource === 'acceptance' ? '最新验收进展' : s.conclusionSource === 'timeline' ? '最新进展' : '当前结论与未测边界'}</div><div class="snapshot-val">${renderTextWithTips(s.conclusion)}</div></div>`
              : ''
          }
          ${
            Array.isArray(s.risks) && s.risks.length > 0
              ? `<div class="snapshot-cell wide"><div class="snapshot-label">风险与未测边界</div><div class="snapshot-val">${s.risks.map((r) => renderTextWithTips(r)).join('<br>')}</div></div>`
              : ''
          }
          ${
            s.nextStep
              ? `<div class="snapshot-cell wide"><div class="snapshot-label">下一步</div><div class="snapshot-val">${renderTextWithTips(s.nextStep)}</div></div>`
              : ''
          }
        </div>
      </div>`;
  } else if (zone === 'changes') {
    body = renderChangedScopeSection(t);
  } else if (zone === 'drafts') {
    body = renderTaskDraftsSection(t);
  } else if (zone === 'git') {
    body = renderTaskGitSection(t);
  } else if (zone === 'events' || zone === 'decisions') {
    const counts = t.eventCounts || {};
    const kinds = ['decision', 'correction', 'rootcause', 'acceptance', 'risk', 'legacy'].filter(
      (k) => (counts[k] || 0) > 0,
    );
    const activeFilter = eventFilter === 'all' || kinds.includes(eventFilter) ? eventFilter : 'all';
    const visibleEvents =
      activeFilter === 'all'
        ? events
        : events.filter((e) => (Array.isArray(e.kinds) ? e.kinds.includes(activeFilter) : e.kind === activeFilter));
    const chipBar =
      kinds.length > 1
        ? `<div class="chip-row">
            <button class="chip ${activeFilter === 'all' ? 'active' : ''}" data-action="set-tab-event-filter" data-val="all">
              <span>全部</span><span class="count-pill">${events.length}</span>
            </button>
            ${kinds
              .map(
                (k) => `
              <button class="chip ${activeFilter === k ? 'active' : ''}" data-action="set-tab-event-filter" data-val="${k}">
                <span>${EVENT_KIND_META[k].label}</span><span class="count-pill">${counts[k]}</span>
              </button>`,
              )
              .join('')}
          </div>`
        : '';
    body = visibleEvents.length
      ? `${chipBar}${visibleEvents.map(renderEventCard).join('')}`
      : '<div class="empty-box">本任务暂无决策 / 纠偏 / 根因 / 验收 / 风险记录</div>';
  } else if (zone === 'local') {
    body = `
      <div class="list-card">
        ${(t.localFiles || [])
          .map((f) =>
            f.isDir
              ? `<div class="list-row"><span class="pixel-badge">DIR</span><div class="list-row-main"><div class="list-row-title">${escapeHtml(f.name)}/</div></div></div>`
              : `<button class="list-row" data-open-file="${escapeHtml(f.relPath)}"><span class="pixel-badge">LOG</span><div class="list-row-main"><div class="list-row-title">${escapeHtml(f.name)}</div><div class="list-row-sub">${Math.max(1, Math.round((f.size || 0) / 1024))} KiB</div></div></button>`,
          )
          .join('')}
      </div>`;
  } else if (zone.startsWith('md:')) {
    const secId = zone.slice(3);
    const sec = docSections.find((x) => x.id === secId);
    body = sec
      ? `<div class="card md-body">${renderMarkdown(sec.body, file.relPath)}</div>`
      : '<div class="empty-box">该章节为空</div>';
  }

  return `
    <div class="doc-header-bar">
      <div style="min-width:0;">
        <div class="section-title" style="font-size:14px;">${ICONS.task} <span>${escapeHtml(t.title)}</span></div>
        <div class="section-sub" style="font-family:var(--font-mono);font-size:11px;">${escapeHtml(file.relPath)}</div>
      </div>
      <div class="btn-row">
        ${statusPillHtml(t.statusKind, s.statusShort, s.statusDetail, s.status)}
        <button class="btn primary" data-action="open-in-host" data-uri="${escapeHtml(file.fileUri)}" data-rel="${escapeHtml(file.relPath)}">${ICONS.external} 跳转原文</button>
      </div>
    </div>

    <div class="zone-bar">
      ${zones
        .map(
          (z) => `
        <button class="zone-tab ${zone === z.id ? 'active' : ''}" data-action="set-tab-zone" data-val="${escapeHtml(z.id)}">
          <span>${escapeHtml(z.label)}</span>
          ${z.count != null && z.count > 0 ? `<span class="count-pill">${z.count}</span>` : ''}
        </button>`,
        )
        .join('')}
    </div>

    ${body}
  `;
}

// ============================================================================
// 3. Feature Board — Zone-separated (进度 | 架构 | 流程), ZERO clutter
// ============================================================================

const HORIZON_META = {
  all: { label: '全部', tip: '' },
  short: { label: '短期', tip: '3 天内' },
  medium: { label: '中期', tip: '1～2 周' },
  long: { label: '长期', tip: '按月计' },
  pending: { label: '待定', tip: '未排期' },
};

export function renderBoardObject(parsed, state, fileUri = '') {
  if (!parsed || parsed.error || !parsed.data) {
    return `<div class="empty-box">${escapeHtml(parsed?.error || '无有效看板数据')}</div>`;
  }
  const d = parsed.data;
  const meta = d.meta || {};
  const ov = d.overview || {};
  const zone = state.boardZone || 'progress';

  const header = `
    <div class="doc-header-bar">
      <div style="min-width:0;">
        <div class="section-title" style="font-size:14px;">
          ${ICONS.board}
          <span>${escapeHtml(meta.feature || '功能看板')}</span>
          ${ov.positioning ? renderTip(ov.positioning, { symbol: 'i' }) : ''}
        </div>
        <div class="section-sub">${escapeHtml(meta.updated || '—')} · ${renderTextWithTips(meta.status || '')}</div>
      </div>
      <div class="btn-row">
        ${fileUri ? `<button class="btn primary" data-action="open-in-host" data-uri="${escapeHtml(fileUri)}" data-rel="${escapeHtml(parsed.relPath)}">${ICONS.external} 跳转原文</button>` : `<button class="btn" data-open-file="${escapeHtml(parsed.relPath)}">查看源码</button>`}
      </div>
    </div>
  `;

  if (parsed.boardKind === 'overview') {
    const horizon = state.boardHorizon || 'all';
    const allFeatures = d.features || [];
    const filtered = horizon === 'all' ? allFeatures : allFeatures.filter((f) => (f.horizon || 'pending') === horizon);
    const baseDir = String(parsed.relPath || '').includes('/') ? parsed.relPath.slice(0, parsed.relPath.lastIndexOf('/') + 1) : '';
    const colLabel = { todo: '待办', doing: '进行中', done: '已完成' };

    return `
      ${header}
      <div class="chip-row">
        ${Object.entries(HORIZON_META)
          .map(
            ([k, info]) =>
              `<button class="chip ${horizon === k ? 'active' : ''}" data-action="set-horizon" data-val="${k}" title="${escapeHtml(info.tip)}">${info.label}</button>`,
          )
          .join('')}
      </div>
      ${
        allFeatures.length === 0
          ? `<div class="empty-box">总纲尚无登记功能，可点上方「子功能样例」预览三栏结构。</div>`
          : `<div class="list-card">
              ${filtered
                .map((it) => {
                  const targetRel = it.board
                    ? `${baseDir}${it.board.replace(/\.html$/i, '.data.js')}`
                    : it.hub
                      ? `${baseDir}${it.hub}`
                      : '';
                  const cnt = it.counts
                    ? `待办 ${it.counts.todo ?? 0} · 进行中 ${it.counts.doing ?? 0} · 已完成 ${it.counts.done ?? 0}`
                    : '';
                  return `
                <div class="list-row" ${targetRel ? `data-open-file="${escapeHtml(targetRel)}"` : ''}>
                  <span class="pixel-badge">${escapeHtml(colLabel[it.column] || it.column || '待办')}</span>
                  <div class="list-row-main">
                    <div class="list-row-title">${escapeHtml(it.title || it.dir)}</div>
                    ${it.summary ? `<div class="list-row-sub">${escapeHtml(it.summary)}</div>` : ''}
                  </div>
                  <div class="list-row-right">
                    ${cnt ? `<span class="meta-pill">${escapeHtml(cnt)}</span>` : ''}
                    <span class="meta-pill">${escapeHtml(HORIZON_META[it.horizon || 'pending']?.label || '待定')}</span>
                  </div>
                </div>`;
                })
                .join('')}
            </div>`
      }
    `;
  }

  // Sub-feature board split into clean focus zones!
  const prog = d.progress || { todo: [], doing: [], done: [] };
  const todoFeatures = (prog.todo || []).filter((x) => x.kind !== 'bug');
  const todoBugs = (prog.todo || []).filter((x) => x.kind === 'bug');

  const zoneTabs = [
    { id: 'progress', label: '进度三栏', count: (prog.todo?.length || 0) + (prog.doing?.length || 0) + (prog.done?.length || 0) },
    ...(ov.requirements?.length ? [{ id: 'req', label: '核心需求', count: ov.requirements.length }] : []),
    ...(d.arch?.nodes?.length ? [{ id: 'arch', label: '架构模块', count: d.arch.nodes.length }] : []),
    ...(d.flows?.length ? [{ id: 'flows', label: '核心流程', count: d.flows.length }] : []),
  ];

  let body = '';
  if (zone === 'req') {
    body = `<div class="list-card">${(ov.requirements || [])
      .map((r, idx) => `<div class="list-row"><span class="pixel-badge">${idx + 1}</span><div class="list-row-main"><div class="list-row-title">${renderTextWithTips(r)}</div></div></div>`)
      .join('')}</div>`;
  } else if (zone === 'arch') {
    body = `
      <div class="arch-grid">
        ${(d.arch?.nodes || [])
          .map(
            (n) => `<div class="arch-node"><div style="font-weight:700;font-size:12.5px;margin-bottom:3px;">${escapeHtml(n.label)}</div><div class="section-sub">${renderTextWithTips(n.desc || '')}</div></div>`,
          )
          .join('')}
      </div>
      ${
        d.arch?.edges?.length
          ? `<div class="chip-row" style="margin-top:8px;">${d.arch.edges
              .map((e) => {
                const fn = d.arch.nodes.find((n) => n.id === e.from)?.label || e.from;
                const tn = d.arch.nodes.find((n) => n.id === e.to)?.label || e.to;
                return `<span class="chip">${escapeHtml(fn)} → ${escapeHtml(tn)}${e.label ? ` · ${escapeHtml(e.label)}` : ''}</span>`;
              })
              .join('')}</div>`
          : ''
      }`;
  } else if (zone === 'flows') {
    body = (d.flows || [])
      .map(
        (fl) => `
      <div class="card" style="margin-bottom:8px;">
        <div style="font-weight:700;margin-bottom:8px;">${escapeHtml(fl.name)}</div>
        <div class="flow-steps">
          ${(fl.steps || [])
            .map(
              (st, idx) => `<div class="flow-step">
                <div style="font-weight:700;font-size:12px;margin-bottom:3px;"><span class="pixel-badge">${idx + 1}</span> ${escapeHtml(st.title)}</div>
                <div class="section-sub">${renderTextWithTips(st.desc || '')}</div>
              </div>`,
            )
            .join('')}
        </div>
      </div>`,
      )
      .join('');
  } else {
    body = `
      <div class="kanban-grid">
        <div class="kanban-col">
          <div class="kanban-col-head"><span>待办 Todo</span><span class="pixel-badge">${(prog.todo || []).length}</span></div>
          ${todoFeatures.length ? '<div class="kanban-subhead">子功能</div>' : ''}
          ${todoFeatures
            .map((it) => `<div class="kanban-item feature"><div class="kanban-item-title">${escapeHtml(it.title)}</div>${it.note ? `<div class="kanban-item-note">${renderTextWithTips(it.note)}</div>` : ''}</div>`)
            .join('')}
          ${todoBugs.length ? '<div class="kanban-subhead">Bug</div>' : ''}
          ${todoBugs
            .map((it) => `<div class="kanban-item bug"><div class="kanban-item-title">${escapeHtml(it.title)}</div>${it.note ? `<div class="kanban-item-note">${renderTextWithTips(it.note)}</div>` : ''}</div>`)
            .join('')}
        </div>
        <div class="kanban-col">
          <div class="kanban-col-head"><span>进行中 Doing</span><span class="pixel-badge">${(prog.doing || []).length}</span></div>
          ${(prog.doing || [])
            .map((it) => `<div class="kanban-item feature"><div class="kanban-item-title">${escapeHtml(it.title)}</div>${it.since ? `<div class="section-sub">始于 ${escapeHtml(it.since)}</div>` : ''}</div>`)
            .join('')}
        </div>
        <div class="kanban-col">
          <div class="kanban-col-head"><span>已完成 Done</span><span class="pixel-badge">${(prog.done || []).length}</span></div>
          ${(prog.done || [])
            .map((it) => `<div class="kanban-item"><div class="kanban-item-title">${escapeHtml(it.title)}</div>${it.date ? `<div class="section-sub">${escapeHtml(it.date)}</div>` : ''}</div>`)
            .join('')}
        </div>
      </div>`;
  }

  return `
    ${header}
    <div class="zone-bar">
      ${zoneTabs
        .map(
          (z) => `<button class="zone-tab ${zone === z.id ? 'active' : ''}" data-action="set-board-zone" data-val="${z.id}"><span>${z.label}</span><span class="count-pill">${z.count}</span></button>`,
        )
        .join('')}
    </div>
    ${body}
  `;
}

export function renderFeaturesView(state) {
  const { root, template } = state.snapshot.features || {};
  const rootSubs = root?.subBoards || [];
  const defaultMode = root?.exists ? (rootSubs.length === 1 ? `root-sub:${rootSubs[0].featureName}` : 'root') : 'template-overview';
  const mode = state.featureBoardMode || defaultMode;

  let activeBoard = template?.overviewBoard;
  if (mode === 'root' && root?.overviewBoard) {
    activeBoard = root.overviewBoard;
  } else if (mode.startsWith('root-sub:')) {
    const name = mode.slice('root-sub:'.length);
    activeBoard = rootSubs.find((sb) => sb.featureName === name) || root?.overviewBoard || template?.overviewBoard;
  } else if (mode === 'template-sample' && template?.sampleBoard) {
    activeBoard = template.sampleBoard;
  }

  return `
    <div class="section-header">
      <div class="section-title">
        ${ICONS.board}
        <span>功能看板</span>
        ${renderTip('主仓库跨任务功能总纲与各功能子看板；按需切换进度三栏、核心需求、架构模块与核心流程。')}
      </div>
    </div>

    <div class="chip-row">
      ${root?.exists ? `<button class="chip ${mode === 'root' ? 'active' : ''}" data-action="set-board-mode" data-val="root">主仓库总纲</button>` : ''}
      ${rootSubs
        .map(
          (sb) =>
            `<button class="chip ${mode === `root-sub:${sb.featureName}` ? 'active' : ''}" data-action="set-board-mode" data-val="root-sub:${escapeHtml(sb.featureName)}">${escapeHtml(sb.data?.meta?.feature || sb.featureName)}</button>`,
        )
        .join('')}
      ${root?.indexRel ? `<button class="chip" data-open-file="${escapeHtml(root.indexRel)}">功能索引</button>` : ''}
      <button class="chip ${mode === 'template-overview' ? 'active' : ''}" data-action="set-board-mode" data-val="template-overview">Harness 总纲</button>
      <button class="chip ${mode === 'template-sample' ? 'active' : ''}" data-action="set-board-mode" data-val="template-sample">子功能样例</button>
      ${(template?.adrs || [])
        .map((a) => `<button class="chip" data-open-file="${escapeHtml(a.relPath)}">ADR</button>`)
        .join('')}
    </div>

    ${renderBoardObject(activeBoard, state)}
  `;
}

// ============================================================================
// 4. Experience & Knowledge — Slim Categorized List
// ============================================================================

export function renderExperienceView(state) {
  const exp = state.snapshot.experiences || { knowledgeDocs: [], expEntries: [], expDocs: [] };
  const tab = state.expTab || 'knowledge';
  const query = (state.expQuery || '').trim().toLowerCase();
  const includeHistory = !!state.expIncludeHistory;

  const filteredKb = (exp.knowledgeDocs || []).filter((d) =>
    !query ? true : `${d.title} ${d.summary} ${d.relPath}`.toLowerCase().includes(query),
  );
  const filteredEntries = (exp.expEntries || []).filter((e) => {
    if (!includeHistory && e.status === 'historical') return false;
    if (!query) return true;
    const hay = [e.id, e.title, e.summary, ...(e.triggers || []), ...(e.scenes || []), ...(e.domains || [])]
      .join(' ')
      .toLowerCase();
    return query.split(/\s+/).every((tok) => hay.includes(tok));
  });

  return `
    <div class="section-header">
      <div class="section-title">
        ${ICONS.experience}
        <span>经验与知识库</span>
        ${renderTip('上层仅展示分类清单；点击任意文档进入按标题切割的章节展示区。')}
      </div>
    </div>

    <div class="chip-row">
      <button class="chip ${tab === 'knowledge' ? 'active' : ''}" data-action="set-exp-tab" data-val="knowledge">
        <span>纯知识库</span><span class="count-pill">${exp.knowledgeDocs.length}</span>
      </button>
      <button class="chip ${tab === 'entries' ? 'active' : ''}" data-action="set-exp-tab" data-val="entries">
        <span>多维经验</span><span class="count-pill">${exp.expEntries.length}</span>
      </button>
      <button class="chip ${tab === 'docs' ? 'active' : ''}" data-action="set-exp-tab" data-val="docs">
        <span>规范索引</span><span class="count-pill">${exp.expDocs.length}</span>
      </button>
      <input class="search-input" style="max-width:170px;border:1px solid var(--border-subtle);border-radius:999px;padding:3px 10px;background:var(--bg-surface);font-size:12px;"
        placeholder="筛选关键词…" value="${escapeHtml(state.expQuery || '')}" data-input="exp-query" />
    </div>

    ${
      tab === 'knowledge'
        ? `<div class="list-card">
            ${
              filteredKb.length
                ? filteredKb
                    .map(
                      (k) => `
                  <div class="list-row" data-open-file="${escapeHtml(k.relPath)}">
                    <span class="pixel-badge">${escapeHtml(k.kind)}</span>
                    <div class="list-row-main">
                      <div class="list-row-title">${escapeHtml(k.title)}</div>
                      <div class="list-row-sub">${escapeHtml(k.relPath)}</div>
                    </div>
                    <div class="list-row-right">
                      <span class="meta-pill">${escapeHtml(formatRelTime(k.mtimeMs))}</span>
                      <button class="btn" data-copy-prompt-file="${escapeHtml(k.relPath)}">复制</button>
                    </div>
                  </div>`,
                    )
                    .join('')
                : '<div class="empty-box" style="border:none;">未匹配到知识文档</div>'
            }
          </div>`
        : tab === 'entries'
          ? `
            <div class="chip-row">
              <button class="chip ${includeHistory ? 'active' : ''}" data-action="toggle-exp-history">
                ${includeHistory ? '含已退役' : '仅现行'}
              </button>
              <button class="chip" data-open-file="harness-template/经验/检索/条目.json">条目.json</button>
            </div>
            <div class="list-card">
              ${
                filteredEntries.length
                  ? filteredEntries
                      .map(
                        (e) => `
                      <div class="list-row" ${e.source ? `data-open-file="${escapeHtml(e.source.split('#')[0])}"` : ''}>
                        <span class="pixel-badge">${escapeHtml(e.priority || 'P1')}</span>
                        <div class="list-row-main">
                          <div class="list-row-title">${escapeHtml(e.title)}</div>
                          <div class="list-row-sub">${escapeHtml((e.scenes || []).join(' / ') || e.id || '')}</div>
                        </div>
                        <div class="list-row-right"><span class="meta-pill">${escapeHtml(e.kind || '经验')}</span></div>
                      </div>`,
                      )
                      .join('')
                  : '<div class="empty-box" style="border:none;">当前 <code>条目.json</code> 尚无经验记录</div>'
              }
            </div>`
          : `<div class="list-card">
              ${exp.expDocs
                .map(
                  (d) => `
                <button class="list-row" data-open-file="${escapeHtml(d.relPath)}">
                  <span class="pixel-badge">${escapeHtml(d.scope === 'root' ? '主库' : '模板')}</span>
                  <div class="list-row-main">
                    <div class="list-row-title">${escapeHtml(d.title)}</div>
                    <div class="list-row-sub">${escapeHtml(d.relPath)}</div>
                  </div>
                </button>`,
                )
                .join('')}
            </div>`
    }
  `;
}

// ============================================================================
// 5. Skill Card Wall (Copy to Chat — NEVER auto-send!)
// ============================================================================

export function renderSkillsView(state) {
  const skills = state.snapshot.skills || [];
  const scopeFilter = state.skillScope || 'all';
  const filtered = scopeFilter === 'all' ? skills : skills.filter((s) => s.scope === scopeFilter);

  return `
    <div class="section-header">
      <div class="section-title">
        ${ICONS.skill}
        <span>Skill 卡片墙</span>
        ${renderTip('点击卡片进入按标题切片的 Skill 展示区；点「复制」将调用语句复制到剪贴板，不会自动发送。')}
      </div>
    </div>

    <div class="chip-row">
      <button class="chip ${scopeFilter === 'all' ? 'active' : ''}" data-action="set-skill-scope" data-val="all">
        <span>全部</span><span class="count-pill">${skills.length}</span>
      </button>
      <button class="chip ${scopeFilter === '万剑匣' ? 'active' : ''}" data-action="set-skill-scope" data-val="万剑匣">万剑匣</button>
      <button class="chip ${scopeFilter === 'Harness 模板' ? 'active' : ''}" data-action="set-skill-scope" data-val="Harness 模板">Harness 模板</button>
    </div>

    <div class="card-grid-2">
      ${filtered
        .map(
          (sk) => `
        <div class="skill-card">
          <div class="skill-card-head">
            <span class="skill-name">${escapeHtml(sk.name)}</span>
            <span class="pixel-badge">${escapeHtml(sk.scope === '万剑匣' ? '主库' : '模板')}</span>
          </div>
          <div class="skill-desc">${escapeHtml(sk.description || '无描述')}</div>
          <div class="btn-row" style="justify-content:space-between;">
            ${sk.extras?.length ? `<span class="meta-pill">脚本 ${sk.extras.length}</span>` : `<span class="meta-pill">SKILL.md</span>`}
            <div class="btn-row">
              <button class="btn" data-open-file="${escapeHtml(sk.relPath)}">查看</button>
              <button class="btn primary" data-copy-skill="${escapeHtml(sk.relPath)}" data-skill-name="${escapeHtml(sk.name)}">复制</button>
            </div>
          </div>
        </div>`,
        )
        .join('')}
    </div>
  `;
}

// ============================================================================
// 6. Harness Blueprint — Focused Sub-Zones (清单 / 路由 / 判定 / 巡检)
// ============================================================================

export function renderHarnessView(state) {
  const h = state.snapshot.harness || {};
  const health = state.healthReport;
  const subTab = state.harnessTab || 'blueprint';

  return `
    <div class="section-header">
      <div class="section-title">
        ${ICONS.harness}
        <span>Harness 模板</span>
        ${renderTip('按模块清单、动作路由、留痕判定、健康巡检四个独立展示区拆开，点击任意模块进章节视图。')}
      </div>
      <div class="btn-row">
        <button class="btn primary" data-action="run-health" ${state.healthRunning ? 'disabled' : ''}>
          ${ICONS.check} <span>${state.healthRunning ? '巡检中…' : '健康巡检'}</span>
        </button>
      </div>
    </div>

    <div class="zone-bar">
      <button class="zone-tab ${subTab === 'blueprint' ? 'active' : ''}" data-action="set-harness-tab" data-val="blueprint">模块清单</button>
      <button class="zone-tab ${subTab === 'routes' ? 'active' : ''}" data-action="set-harness-tab" data-val="routes">
        <span>动作路由</span><span class="count-pill">${h.templateAgents?.routes?.length || 0}</span>
      </button>
      <button class="zone-tab ${subTab === 'rules' ? 'active' : ''}" data-action="set-harness-tab" data-val="rules">留痕判定</button>
      <button class="zone-tab ${subTab === 'root' ? 'active' : ''}" data-action="set-harness-tab" data-val="root">主库约束</button>
      ${health ? `<button class="zone-tab ${subTab === 'health' ? 'active' : ''}" data-action="set-harness-tab" data-val="health"><span>巡检结果</span><span class="health-dot ${health.ok ? 'ok' : 'fail'}" style="margin-top:0;"></span></button>` : ''}
    </div>

    ${
      subTab === 'health' && health
        ? `<div class="card">
            <div class="section-header" style="margin-bottom:8px;">
              <div class="section-title" style="font-size:13px;">
                <span class="health-dot ${health.ok ? 'ok' : 'fail'}" style="margin-top:0;"></span>
                <span>${health.ok ? '全部通过' : '存在异常'}</span>
                <span class="meta-pill">${escapeHtml(health.targetRel)}</span>
              </div>
              <span class="section-sub">${escapeHtml(health.checkedAt?.slice(11, 19) || '')}</span>
            </div>
            ${(health.checks || [])
              .map(
                (c) => `
              <details class="collapsible-box" style="margin-bottom:6px;" ${c.ok ? '' : 'open'}>
                <summary>
                  <span style="display:inline-flex;align-items:center;gap:7px;">
                    <span class="health-dot ${c.ok ? 'ok' : 'fail'}" style="margin-top:0;"></span>
                    <span>${escapeHtml(c.name)}</span>
                  </span>
                  <span class="meta-pill">${c.ok ? 'PASS' : 'FAIL'}</span>
                </summary>
                <div class="collapsible-body">
                  <div class="meta-pill" style="margin-top:6px;width:fit-content;">${escapeHtml(c.cmd)}</div>
                  <pre class="md-pre" style="margin:0;padding:6px 8px;max-height:110px;">${escapeHtml(c.output || 'OK')}</pre>
                </div>
              </details>`,
              )
              .join('')}
          </div>`
        : subTab === 'blueprint'
          ? `
            <div class="doc-header-bar">
              <span style="font-weight:600;font-size:12.5px;">双端入口同步</span>
              <span class="status-pill ${h.agentsClaudeSynced ? 'status-done' : 'status-blocked'}">
                ${h.agentsClaudeSynced ? 'AGENTS.md ≡ CLAUDE.md' : '存在差异'}
              </span>
            </div>
            <div class="list-card">
              ${(h.modules || [])
                .map(
                  (m) => `
                <button class="list-row" data-open-file="${escapeHtml(m.path)}">
                  <span class="pixel-badge">${escapeHtml(m.badge)}</span>
                  <div class="list-row-main">
                    <div class="list-row-title">${escapeHtml(m.name)}</div>
                    <div class="list-row-sub">${escapeHtml(m.path)}</div>
                  </div>
                  <div class="list-row-right">${renderTip(m.desc, { alignRight: true, symbol: 'i' })}</div>
                </button>`,
                )
                .join('')}
            </div>`
          : subTab === 'routes'
            ? `<div class="list-card">
                ${(h.templateAgents?.routes || [])
                  .map(
                    (r) => `
                  <details class="collapsible-box" style="border:none;border-bottom:1px solid var(--border-subtle);border-radius:0;background:transparent;">
                    <summary>
                      <span style="display:inline-flex;align-items:center;gap:7px;">
                        <span class="collapsible-chevron">▸</span>
                        <span>${escapeHtml(r.trigger)}</span>
                      </span>
                      ${r.baseline ? '<span class="baseline-tag" style="margin:0;">含底线</span>' : ''}
                    </summary>
                    <div class="collapsible-body">
                      <div class="route-action" style="margin-top:6px;">${renderMarkdown(r.action, 'harness-template/AGENTS.md')}</div>
                      ${r.baseline ? `<div class="route-baseline"><span class="baseline-tag">硬底线</span>${renderTextWithTips(r.baseline)}</div>` : ''}
                    </div>
                  </details>`,
                  )
                  .join('')}
              </div>`
            : subTab === 'rules'
              ? `<div class="list-card">
                  ${(h.rulesTable?.decisionRows || [])
                    .map((row) => {
                      const pill =
                        row.tone === 'skip'
                          ? '<span class="status-pill status-blocked">免建</span>'
                          : row.tone === 'enter'
                            ? '<span class="status-pill status-done">懒建</span>'
                            : row.tone === 'override'
                              ? '<span class="status-pill status-active">覆写</span>'
                              : '<span class="status-pill status-todo">灰区</span>';
                      return `
                        <details class="collapsible-box" style="border:none;border-bottom:1px solid var(--border-subtle);border-radius:0;background:transparent;">
                          <summary>
                            <span style="display:inline-flex;align-items:center;gap:7px;">
                              <span class="collapsible-chevron">▸</span>
                              ${pill}
                              <span style="font-weight:500;">${escapeHtml(row.scene.replace(/\*\*/g, '').slice(0, 32))}</span>
                            </span>
                          </summary>
                          <div class="collapsible-body">
                            <div style="margin-top:6px;font-size:12.5px;">${renderMarkdown(row.scene, 'harness-template/规则.md')}</div>
                            <div class="section-sub">口径：${renderMarkdown(row.policy, 'harness-template/规则.md')}</div>
                          </div>
                        </details>`;
                    })
                    .join('')}
                </div>`
              : `<div class="list-card">
                  ${(h.rootAgents?.principles || [])
                    .map(
                      (p) => `
                    <details class="collapsible-box" style="border:none;border-bottom:1px solid var(--border-subtle);border-radius:0;background:transparent;">
                      <summary>
                        <span style="display:inline-flex;align-items:center;gap:7px;">
                          <span class="collapsible-chevron">▸</span>
                          <span class="pixel-badge">${escapeHtml(p.title)}</span>
                        </span>
                      </summary>
                      <div class="collapsible-body">
                        <div class="route-action" style="margin-top:6px;">${renderTextWithTips(p.desc)}</div>
                      </div>
                    </details>`,
                    )
                    .join('')}
                </div>`
    }
  `;
}

// ============================================================================
// 7. Game Worldbook — Categorized Slim Lists
// ============================================================================

export function renderWorldbookView(state) {
  const w = state.snapshot.world || { projects: [], deliverables: [], reviews: [] };
  const wbTab = state.worldbookTab || 'projects';

  return `
    <div class="section-header">
      <div class="section-title">
        ${ICONS.worldbook}
        <span>游戏世界书</span>
        ${renderTip('按游戏项目、交付物、技术复盘分类陈列；点具体文档进入按标题切片的阅读区。')}
      </div>
    </div>

    <div class="zone-bar">
      <button class="zone-tab ${wbTab === 'projects' ? 'active' : ''}" data-action="set-wb-tab" data-val="projects">
        <span>游戏项目</span><span class="count-pill">${w.projects?.length || 0}</span>
      </button>
      <button class="zone-tab ${wbTab === 'deliverables' ? 'active' : ''}" data-action="set-wb-tab" data-val="deliverables">
        <span>交付物</span><span class="count-pill">${w.deliverables?.length || 0}</span>
      </button>
      <button class="zone-tab ${wbTab === 'reviews' ? 'active' : ''}" data-action="set-wb-tab" data-val="reviews">
        <span>技术复盘</span><span class="count-pill">${w.reviews?.length || 0}</span>
      </button>
    </div>

    ${
      wbTab === 'projects'
        ? `<div class="list-card">
            ${(w.projects || [])
              .map(
                (p) => `
              <details class="collapsible-box" style="border:none;border-bottom:1px solid var(--border-subtle);border-radius:0;background:transparent;" ${p.isTemplate ? '' : 'open'}>
                <summary>
                  <span style="display:inline-flex;align-items:center;gap:7px;">
                    <span class="collapsible-chevron">▸</span>
                    <span class="pixel-badge">${p.isTemplate ? 'TEMPLATE' : p.hasGodot ? 'GODOT' : 'GAME'}</span>
                    <span>${escapeHtml(p.name)}</span>
                  </span>
                  <span class="meta-pill">${(p.docs?.length || 0) + (p.canonRel ? 1 : 0)} 份文档</span>
                </summary>
                <div class="collapsible-body">
                  <div class="change-file-list" style="margin-top:8px;">
                    ${p.canonRel ? `<button class="change-file-pill clickable" data-open-file="${escapeHtml(p.canonRel)}">canon.md</button>` : ''}
                    ${(p.docs || [])
                      .map((d) => `<button class="change-file-pill clickable" data-open-file="${escapeHtml(d.relPath)}">${escapeHtml(d.name)}</button>`)
                      .join('')}
                  </div>
                </div>
              </details>`,
              )
              .join('')}
          </div>`
        : wbTab === 'deliverables'
          ? `<div class="list-card">
              ${(w.deliverables || [])
                .map(
                  (d) => `
                <button class="list-row" data-open-file="${escapeHtml(d.relPath)}">
                  <span class="pixel-badge">${escapeHtml(d.badge?.label || 'FILE')}</span>
                  <div class="list-row-main">
                    <div class="list-row-title">${escapeHtml(d.name)}</div>
                    <div class="list-row-sub">${escapeHtml(d.relPath)}</div>
                  </div>
                  <div class="list-row-right"><span class="meta-pill">${Math.max(1, Math.round((d.size || 0) / 1024))} KiB</span></div>
                </button>`,
                )
                .join('')}
            </div>`
          : `<div class="list-card">
              ${(w.reviews || [])
                .map(
                  (r) => `
                <details class="collapsible-box" style="border:none;border-bottom:1px solid var(--border-subtle);border-radius:0;background:transparent;" open>
                  <summary>
                    <span><span class="collapsible-chevron">▸</span> ${escapeHtml(r.name)}</span>
                    <span class="count-pill">${r.files.length}</span>
                  </summary>
                  <div class="collapsible-body">
                    <div class="change-file-list" style="margin-top:8px;">
                      ${r.files.map((f) => `<button class="change-file-pill clickable" data-open-file="${escapeHtml(f.relPath)}">${escapeHtml(f.name)}</button>`).join('')}
                    </div>
                  </div>
                </details>`,
                )
                .join('')}
            </div>`
    }
  `;
}

// ============================================================================
// 8. All Files Tree Explorer & Section-Sliced Document Viewer
// ============================================================================

function renderTreeNodes(nodes) {
  return (nodes || [])
    .map((n) => {
      if (n.isDir) {
        return `
          <div>
            <div class="tree-row" style="font-weight:600;color:var(--text-secondary);">
              ${ICONS.files}
              <span>${escapeHtml(n.name)}/</span>
              ${n.collapsedHint ? `<span class="meta-pill">已折叠</span>` : ''}
            </div>
            ${n.children?.length ? `<div class="tree-node">${renderTreeNodes(n.children)}</div>` : ''}
          </div>`;
      }
      return `
        <div class="tree-row" data-open-file="${escapeHtml(n.relPath)}">
          <span class="pixel-badge">${escapeHtml(n.badge?.label || 'FILE')}</span>
          <span>${escapeHtml(n.name)}</span>
        </div>`;
    })
    .join('');
}

export function renderFilesView(state) {
  if (!state.fileTree) {
    return `<div class="empty-box">正在加载仓库文件树…</div>`;
  }
  return `
    <div class="section-header">
      <div class="section-title">${ICONS.files} <span>全部文件</span></div>
      <button class="btn" data-action="reload-tree">${ICONS.refresh} 刷新</button>
    </div>
    <div class="card">${renderTreeNodes(state.fileTree)}</div>
  `;
}

/**
 * Core Document Renderer: splits Markdown body by headings into focused display zones!
 * NEVER dumps full raw text inline; provides a clean "跳转原文" button in the header.
 */
function renderSectionedMarkdown(file, tab, { extraHeaderBadges = '', extraActionHtml = '', extraZones = [] } = {}) {
  const { docTitle, sections } = splitMarkdownSections(file.raw);
  const allZones = [
    ...extraZones,
    ...sections.map((s) => ({ id: s.id, label: s.title, body: s.body, lineCount: s.lineCount })),
  ];

  const activeId = tab.activeZone && allZones.some((z) => z.id === tab.activeZone) ? tab.activeZone : allZones[0]?.id || 'toc';
  const current = allZones.find((z) => z.id === activeId);

  return `
    <div class="doc-header-bar">
      <div style="min-width:0;">
        <div class="section-title" style="font-size:14px;">
          <span class="pixel-badge">${escapeHtml(file.badge?.label || 'MD')}</span>
          <span>${escapeHtml(docTitle || file.name)}</span>
          ${extraHeaderBadges}
        </div>
        <div class="section-sub" style="font-family:var(--font-mono);font-size:11px;">${escapeHtml(file.relPath)} · ${sections.length} 个章节</div>
      </div>
      <div class="btn-row">
        ${extraActionHtml}
        <button class="btn primary" data-action="open-in-host" data-uri="${escapeHtml(file.fileUri)}" data-rel="${escapeHtml(file.relPath)}">${ICONS.external} 跳转原文</button>
      </div>
    </div>

    ${
      allZones.length > 1
        ? `<div class="zone-bar">
            ${allZones
              .map(
                (z) => `
              <button class="zone-tab ${activeId === z.id ? 'active' : ''}" data-action="set-tab-zone" data-val="${escapeHtml(z.id)}">
                <span>${escapeHtml(z.label)}</span>
                ${z.count != null ? `<span class="count-pill">${z.count}</span>` : ''}
              </button>`,
              )
              .join('')}
          </div>`
        : ''
    }

    ${
      current?.html
        ? current.html
        : current?.body
          ? `<div class="card md-body">${renderMarkdown(current.body, file.relPath)}</div>`
          : `<div class="empty-box">该展示区暂无内容，可点右上角「跳转原文」查看原文件。</div>`
    }
  `;
}

export function renderOpenedFileTab(tab, state, { readOnly = false } = {}) {
  const file = tab.file;
  if (!file) {
    return `<div class="empty-box">正在读取 ${escapeHtml(tab.relPath)} …</div>`;
  }

  if (!readOnly && tab.mode === 'edit') {
    return `
      <div class="card">
        <div class="section-header" style="margin-bottom:8px;">
          <div class="meta-pill">${escapeHtml(file.relPath)}</div>
          <div class="btn-row">
            <button class="btn" data-action="open-in-host" data-uri="${escapeHtml(file.fileUri)}" data-rel="${escapeHtml(file.relPath)}">${ICONS.external} 跳转原文</button>
            <button class="btn primary" data-action="save-active-file">${ICONS.check} 保存</button>
          </div>
        </div>
        <textarea class="editor-area" id="active-file-editor">${escapeHtml(tab.draft ?? file.raw)}</textarea>
      </div>
    `;
  }

  if (file.widgetType === 'task-process') {
    return renderTaskFileWidget(file, tab);
  }
  if (file.widgetType === 'diff') {
    return renderDiffWidget(file, { readOnly });
  }
  if (file.widgetType === 'feature-board' && file.structured) {
    return renderBoardObject(file.structured, state, file.fileUri);
  }
  if (file.widgetType === 'harness-rule' && file.structured) {
    const extraZones = [];
    if (file.structured.routes?.length) {
      extraZones.push({
        id: 'routes-zone',
        label: '动作路由',
        count: file.structured.routes.length,
        html: `<div class="list-card">${file.structured.routes
          .map(
            (r) => `<details class="collapsible-box" style="border:none;border-bottom:1px solid var(--border-subtle);border-radius:0;background:transparent;">
              <summary><span><span class="collapsible-chevron">▸</span> ${escapeHtml(r.trigger)}</span>${r.baseline ? '<span class="baseline-tag" style="margin:0;">含底线</span>' : ''}</summary>
              <div class="collapsible-body">
                <div class="route-action" style="margin-top:6px;">${renderMarkdown(r.action, file.relPath)}</div>
                ${r.baseline ? `<div class="route-baseline"><span class="baseline-tag">硬底线</span>${renderTextWithTips(r.baseline)}</div>` : ''}
              </div>
            </details>`,
          )
          .join('')}</div>`,
      });
    }
    if (file.structured.decisionRows?.length) {
      extraZones.push({
        id: 'rules-zone',
        label: '留痕判定表',
        count: file.structured.decisionRows.length,
        html: `<div class="list-card">${file.structured.decisionRows
          .map(
            (row) => `<div class="list-row"><div class="list-row-main"><div class="list-row-title">${escapeHtml(row.scene.replace(/\*\*/g, ''))}</div><div class="list-row-sub">${escapeHtml(row.policy.replace(/\*\*/g, ''))}</div></div></div>`,
          )
          .join('')}</div>`,
      });
    }
    return renderSectionedMarkdown(file, tab, { extraZones });
  }
  if (file.widgetType === 'skill' && file.structured) {
    const sk = file.structured;
    const extraZones = [
      {
        id: 'skill-meta',
        label: 'Skill 摘要',
        html: `<div class="card">
          <div style="font-size:12.5px;margin-bottom:10px;">${renderTextWithTips(sk.description || '无描述')}</div>
          ${
            sk.extras?.length
              ? `<div class="dashed-divider" style="margin-top:4px;">附带脚本与模板</div>
                 <div class="change-file-list">
                   ${sk.extras.map((ex) => `<button type="button" class="change-file-pill clickable" data-open-file="${escapeHtml(ex.relPath)}">${escapeHtml(ex.group)}/${escapeHtml(ex.name)}</button>`).join('')}
                 </div>`
              : ''
          }
        </div>`,
      },
    ];
    return renderSectionedMarkdown(file, tab, {
      extraZones,
      extraActionHtml: `<button class="btn" data-copy-skill="${escapeHtml(sk.relPath)}" data-skill-name="${escapeHtml(sk.name)}">${ICONS.context} 复制到聊天</button>`,
    });
  }
  if (file.widgetType === 'html-deliverable') {
    const titleMatch = file.raw.match(/<title>([^<]+)<\/title>/i);
    const htmlTitle = titleMatch ? titleMatch[1].trim() : file.name;
    return `
      <div class="doc-header-bar">
        <div style="min-width:0;">
          <div class="section-title" style="font-size:14px;">
            <span class="pixel-badge">HTML</span>
            <span>${escapeHtml(htmlTitle)}</span>
            ${renderTip(readOnly ? '独立 HTML 交付件；受沙箱限制不在此执行内嵌脚本，可点「跳转原文」查看。' : '独立 HTML 交付件；受沙箱限制不在此执行内嵌脚本，请点「跳转原文」或在编辑模式查看。')}
          </div>
          <div class="section-sub" style="font-family:var(--font-mono);font-size:11px;">${escapeHtml(file.relPath)} · ${Math.max(1, Math.round(file.size / 1024))} KiB</div>
        </div>
        <div class="btn-row">
          <button class="btn primary" data-action="open-in-host" data-uri="${escapeHtml(file.fileUri)}" data-rel="${escapeHtml(file.relPath)}">${ICONS.external} 跳转原文</button>
        </div>
      </div>
      <div class="empty-box">${readOnly ? '只读预览不直接堆叠 HTML 源码正文；点击右上「跳转原文」查看原文件。' : '不直接堆叠 HTML 源码正文；点击右上「跳转原文」查看原文件，或切换顶栏「编辑」审阅源码。'}</div>
    `;
  }
  if (file.widgetType === 'code' || file.widgetType === 'experience-index' || file.widgetType === 'file') {
    const lineCount = file.raw.split(/\r?\n/).length;
    return `
      <div class="doc-header-bar">
        <div style="min-width:0;">
          <div class="section-title" style="font-size:14px;">
            <span class="pixel-badge">${escapeHtml(file.badge?.label || 'CODE')}</span>
            <span>${escapeHtml(file.name)}</span>
          </div>
          <div class="section-sub" style="font-family:var(--font-mono);font-size:11px;">${escapeHtml(file.relPath)} · ${lineCount} 行</div>
        </div>
        <div class="btn-row">
          <button class="btn primary" data-action="open-in-host" data-uri="${escapeHtml(file.fileUri)}" data-rel="${escapeHtml(file.relPath)}">${ICONS.external} 跳转原文</button>
        </div>
      </div>
      <div class="empty-box">${readOnly ? '只读预览已精简隐藏代码/数据正文；点击右上「跳转原文」在编辑器打开。' : '代码/数据正文已精简隐藏；点击右上「跳转原文」在编辑器打开，或切换顶栏「编辑」查看。'}</div>
    `;
  }
  return renderSectionedMarkdown(file, tab);
}
