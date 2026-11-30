import { App, applyDocumentTheme, applyHostStyleVariables } from '@modelcontextprotocol/ext-apps';
import { z } from 'zod';
import { ICONS } from './icons.js';
import { escapeHtml } from './markdown.js';
import {
  formatRelTime,
  renderExperienceView,
  renderFeaturesView,
  renderFilesView,
  renderHarnessView,
  renderOpenedFileTab,
  renderOverview,
  renderSkillsView,
  renderTasksView,
  renderWorldbookView,
} from './widgets.js';

const app = new App({ name: 'wanjian-workbench', version: '0.1.0' }, {});

const NAV_ITEMS = [
  { id: 'overview', label: '工作台总览', icon: ICONS.overview },
  { id: 'features', label: '功能看板', icon: ICONS.board, countKey: 'features' },
  { id: 'tasks', label: 'Task 活快照', icon: ICONS.task, countKey: 'tasks' },
  { id: 'experience', label: '经验与知识', icon: ICONS.experience, countKey: 'knowledge' },
  { id: 'skills', label: 'Skill 卡片墙', icon: ICONS.skill, countKey: 'skills' },
  { id: 'harness', label: 'Harness 模板', icon: ICONS.harness },
  { id: 'worldbook', label: '游戏世界书', icon: ICONS.worldbook, countKey: 'projects' },
  { id: 'files', label: '全部文件', icon: ICONS.files },
];

const state = {
  snapshot: null,
  fileTree: null,
  activeView: 'overview',
  activeTabId: 'view:overview', // 'view:<id>' or 'file:<relPath>'
  openTabs: [], // [{ id, relPath, title, badge, file, mode: 'preview'|'edit', draft }]
  railCollapsed: window.innerWidth < 760,
  autoFollow: true,
  lastRevision: 0,
  pollingInFlight: false,
  searchOpen: false,
  searchQuery: '',
  previewStack: [], // [{ id, relPath, title, badge, file, loading, error, activeZone, boardZone, boardHorizon }]
  previewSeq: 0,
  promptTrayText: '',
  toast: null,
  toastTimer: null,
  capabilities: {
    updateModelContext: false,
    openLinks: false,
  },
  // Sub-view UI states
  wallFilter: 'all',
  taskFilter: 'all',
  boardHorizon: 'all',
  boardZone: 'progress',
  featureBoardMode: null,
  expTab: 'knowledge',
  expQuery: '',
  expIncludeHistory: false,
  skillScope: 'all',
  harnessTab: 'blueprint',
  worldbookTab: 'projects',
  healthReport: null,
  healthRunning: false,
};

function showToast(msg) {
  state.toast = msg;
  if (state.toastTimer) clearTimeout(state.toastTimer);
  state.toastTimer = setTimeout(() => {
    state.toast = null;
    render();
  }, 3200);
  render();
}

function applyThemeFromHost(ctx) {
  if (!ctx) return;
  if (ctx.theme) {
    applyDocumentTheme(ctx.theme);
    document.documentElement.setAttribute('data-theme', ctx.theme);
  }
  if (ctx.styles?.variables) {
    applyHostStyleVariables(ctx.styles.variables);
  }
}

async function callServer(name, args = {}) {
  const res = await app.callServerTool({ name, arguments: args });
  return res?.structuredContent || {};
}

async function refreshSnapshot(quiet = true) {
  try {
    const data = await callServer('app_get_snapshot', {});
    if (data.snapshot) {
      state.snapshot = data.snapshot;
      state.lastRevision = data.snapshot.revision || state.lastRevision;
      render();
    }
  } catch (err) {
    if (!quiet) showToast(`刷新失败：${err.message}`);
  }
}

async function loadFileTree() {
  try {
    const data = await callServer('app_list_tree', { maxDepth: 3 });
    state.fileTree = data.tree || [];
    render();
  } catch (err) {
    showToast(`目录读取失败：${err.message}`);
  }
}

async function openFileTab(relPath, { autoOpened = false, showSource = false } = {}) {
  const clean = String(relPath || '').replace(/\\/g, '/').replace(/^\/+/, '');
  if (!clean) return;
  const tabId = `file:${clean}`;
  let tab = state.openTabs.find((t) => t.id === tabId);
  if (!tab) {
    tab = {
      id: tabId,
      relPath: clean,
      title: clean.split('/').pop() || clean,
      badge: null,
      file: null,
      mode: 'preview',
      activeZone: null,
      eventFilter: 'all',
      draft: null,
    };
    state.openTabs = [...state.openTabs.slice(-5), tab];
  }
  if (showSource) tab.mode = 'edit';
  state.activeTabId = tabId;
  if (window.innerWidth < 680) state.railCollapsed = true;
  render();

  try {
    const data = await callServer('app_inspect_file', { relPath: clean });
    if (data.file) {
      tab.file = data.file;
      tab.badge = data.file.badge;
      tab.title = data.file.name;
      if (tab.mode !== 'edit') tab.draft = null;
      render();
      if (autoOpened) {
        showToast(`自动跟随 · ${data.file.name} · ${data.file.badge?.label || 'FILE'} 控件`);
      }
    }
  } catch (err) {
    showToast(`无法打开 ${clean}：${err.message}`);
  }
}

let previewModalMounted = false;

function buildPreviewHeaderInnerHtml(depth) {
  return `
    <div class="preview-modal-title-group">
      ${
        depth > 1
          ? `<button type="button" class="btn preview-back-btn" data-action="pop-preview" title="返回上一级（右键）">← 返回</button>`
          : ''
      }
      <span class="pixel-badge">只读</span>
      <div class="preview-modal-crumb">
        ${state.previewStack
          .map((fr, idx) =>
            idx === depth - 1
              ? `<span class="preview-crumb-current">${escapeHtml(fr.title)}</span>`
              : `<button type="button" class="preview-crumb-link" data-action="jump-preview-depth" data-depth="${idx}">${escapeHtml(fr.title)}</button><span class="preview-crumb-sep">/</span>`,
          )
          .join('')}
      </div>
    </div>
    <div class="preview-modal-actions">
      <span class="preview-hint">右键${depth > 1 ? '返回上一级' : '缩回'}</span>
      <button type="button" class="icon-btn" title="${depth > 1 ? '关闭浮窗' : '缩回浮窗'}" data-action="close-preview-all">${ICONS.close}</button>
    </div>
  `;
}

function buildPreviewBodyInnerHtml(top) {
  const previewState = {
    ...state,
    boardZone: top.boardZone || 'progress',
    boardHorizon: top.boardHorizon || 'all',
  };
  return top.error
    ? `<div class="empty-box">无法读取 ${escapeHtml(top.relPath)}：${escapeHtml(top.error)}</div>`
    : renderOpenedFileTab(top, previewState, { readOnly: true });
}

function syncPreviewModalInPlace({ resetScroll = false } = {}) {
  const depth = state.previewStack.length;
  if (depth === 0) {
    render();
    return;
  }
  const modal = document.querySelector('.preview-modal');
  const header = modal?.querySelector('.preview-modal-header');
  const body = modal?.querySelector('.preview-modal-body');
  if (!modal || !header || !body) {
    render();
    return;
  }
  const top = state.previewStack[depth - 1];
  modal.setAttribute('aria-label', top.title);
  header.innerHTML = buildPreviewHeaderInnerHtml(depth);
  body.innerHTML = buildPreviewBodyInnerHtml(top);
  if (resetScroll) body.scrollTop = 0;
}

async function pushPreviewModal(relPath, { reset = false } = {}) {
  const clean = String(relPath || '').replace(/\\/g, '/').replace(/^\/+/, '');
  if (!clean) return;
  if (!reset && state.previewStack.length > 0) {
    const currentTop = state.previewStack[state.previewStack.length - 1];
    if (currentTop.relPath === clean) return;
  }

  const wasOpen = state.previewStack.length > 0;
  const frame = {
    id: ++state.previewSeq,
    relPath: clean,
    title: clean.split('/').pop() || clean,
    badge: null,
    file: null,
    loading: true,
    error: null,
    activeZone: null,
    eventFilter: 'all',
    boardZone: 'progress',
    boardHorizon: 'all',
  };

  state.previewStack = reset ? [frame] : [...state.previewStack, frame];
  if (wasOpen) {
    syncPreviewModalInPlace({ resetScroll: true });
  } else {
    render();
  }

  try {
    const data = await callServer('app_inspect_file', { relPath: clean });
    const target = state.previewStack.find((item) => item.id === frame.id);
    if (!target) return;
    if (data.file) {
      target.file = data.file;
      target.badge = data.file.badge;
      target.title = data.file.name;
    } else {
      target.error = '未返回文件内容';
    }
    target.loading = false;
    syncPreviewModalInPlace();
  } catch (err) {
    const target = state.previewStack.find((item) => item.id === frame.id);
    if (!target) return;
    target.loading = false;
    target.error = err.message;
    syncPreviewModalInPlace();
  }
}

function popPreviewModal() {
  if (state.previewStack.length === 0) return false;
  state.previewStack = state.previewStack.slice(0, -1);
  if (state.previewStack.length > 0) {
    syncPreviewModalInPlace({ resetScroll: true });
  } else {
    render();
  }
  return true;
}

function closeAllPreviewModals() {
  if (state.previewStack.length === 0) return;
  state.previewStack = [];
  render();
}

async function saveActiveFile() {
  const tab = state.openTabs.find((t) => t.id === state.activeTabId);
  if (!tab || !tab.file) return;
  const editor = document.getElementById('active-file-editor');
  const content = editor ? editor.value : tab.draft ?? tab.file.raw;
  try {
    const res = await callServer('app_save_file', { relPath: tab.relPath, content });
    if (res.saved) {
      tab.draft = null;
      tab.mode = 'preview';
      await openFileTab(tab.relPath);
      await refreshSnapshot(true);
      showToast(`已保存 ${tab.relPath}`);
    }
  } catch (err) {
    showToast(`保存失败：${err.message}`);
  }
}

async function runHealthChecks() {
  if (state.healthRunning) return;
  state.healthRunning = true;
  state.activeView = 'harness';
  state.activeTabId = 'view:harness';
  state.harnessTab = 'health';
  render();
  try {
    const data = await callServer('app_run_health_checks', { targetRel: 'harness-template' });
    state.healthReport = data.report || null;
    state.harnessTab = 'health';
    showToast(state.healthReport?.ok ? 'Harness 健康巡检全部通过' : '巡检发现需要关注的项');
  } catch (err) {
    showToast(`巡检失败：${err.message}`);
  } finally {
    state.healthRunning = false;
    render();
  }
}

async function copyTextSafe(text) {
  try {
    if (navigator.clipboard && typeof navigator.clipboard.writeText === 'function') {
      await navigator.clipboard.writeText(text);
      return true;
    }
  } catch {
    // Fallback below when sandbox blocks Async Clipboard API
  }
  try {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.setAttribute('readonly', '');
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    ta.style.left = '-9999px';
    document.body.appendChild(ta);
    ta.select();
    const ok = document.execCommand('copy');
    document.body.removeChild(ta);
    return !!ok;
  } catch {
    return false;
  }
}

/**
 * Unified non-sending chat handoff:
 * 1) Copy prompt text to clipboard (so user can Ctrl+V straight into chat input, NEVER auto-sends).
 * 2) When in aux_pane, also attach file/prompt as pending context pill on the user's next message.
 * 3) Display a lightweight copy tray bar at the bottom so user can see/re-copy immediately.
 */
async function copyPromptForChat({ promptText, relPath = '' }) {
  const copied = await copyTextSafe(promptText);
  state.promptTrayText = promptText;

  let attached = false;
  if (state.capabilities.updateModelContext) {
    try {
      let contextBody = promptText;
      if (relPath) {
        const data = await callServer('app_inspect_file', { relPath });
        const excerpt = (data.file?.raw || '').slice(0, 2800);
        contextBody = `${promptText}\n\n[引用文件: ${relPath}]\n${excerpt}`;
      }
      await app.updateModelContext({
        content: [{ type: 'text', text: contextBody }],
      });
      attached = true;
    } catch {
      // non-fatal
    }
  }

  render();
  if (copied && attached) {
    showToast('已复制提示词并挂入聊天框上下文，按 Ctrl+V 粘贴（不会自动发送）');
  } else if (copied) {
    showToast('已复制提示词到剪贴板，请直接 Ctrl+V 粘贴到聊天框');
  } else if (attached) {
    showToast('已挂入聊天框上下文；也可在下方栏手动复制提示词');
  } else {
    showToast('已在下方栏生成提示词，点击选中 Ctrl+C 复制到聊天框');
  }
}

async function openInHostAuxPane(fileUri, relPath) {
  if (!fileUri) return;
  const openSource = () => {
    closeAllPreviewModals();
    return openFileTab(relPath, { showSource: true });
  };
  if (/codex|chatgpt|openai/i.test(app.getHostVersion()?.name || '')) return openSource();
  try {
    const res = await app.request(
      {
        method: 'com.google.antigravity/toggle-aux-pane',
        params: { tabType: 'fileView', uri: fileUri },
      },
      z.object({ isError: z.boolean().optional() }).passthrough(),
    );
    if (res?.isError) return openSource();
  } catch {
    return openSource();
  }
}

// ============================================================================
// Live File Change Polling Loop (syncs changes from Antigravity / other agents)
// ============================================================================

async function pollLocalChanges() {
  if (!state.snapshot || state.pollingInFlight || document.hidden) return;
  state.pollingInFlight = true;
  try {
    const poll = await callServer('app_poll_changes', {});
    if (poll.revision && poll.revision > state.lastRevision) {
      state.lastRevision = poll.revision;
      await refreshSnapshot(true);

      // Refresh currently open file tab if it is not being edited
      const currentTab = state.openTabs.find((t) => t.id === state.activeTabId);
      if (currentTab && currentTab.mode !== 'edit') {
        await openFileTab(currentTab.relPath);
      }

      // Auto-follow newest live change in dedicated widget!
      if (state.autoFollow && poll.latest?.live && poll.latest.relPath) {
        await openFileTab(poll.latest.relPath, { autoOpened: true });
      }
    }
  } catch {
    // ignore transient poll abort
  } finally {
    state.pollingInFlight = false;
  }
}

setInterval(pollLocalChanges, 1600);

// ============================================================================
// Quick Search Index (Ctrl K)
// ============================================================================

function getSearchCandidates(query) {
  const snap = state.snapshot;
  if (!snap) return [];
  const items = [];
  for (const sb of snap.features?.root?.subBoards || []) {
    items.push({ label: sb.data?.meta?.feature || sb.featureName, sub: sb.relPath, badge: '功能', relPath: sb.relPath });
    if (sb.hubRel) {
      items.push({ label: `${sb.featureName} 主文档`, sub: sb.hubRel, badge: '功能', relPath: sb.hubRel });
    }
  }
  for (const t of snap.tasks || []) {
    items.push({ label: t.title, sub: t.relPath, badge: 'TASK', relPath: t.relPath });
  }
  for (const k of snap.experiences?.knowledgeDocs || []) {
    items.push({ label: k.title, sub: k.relPath, badge: '知识', relPath: k.relPath });
  }
  for (const sk of snap.skills || []) {
    items.push({ label: sk.name, sub: sk.description || sk.relPath, badge: 'SKILL', relPath: sk.relPath });
  }
  for (const m of snap.harness?.modules || []) {
    items.push({ label: m.name, sub: m.path, badge: m.badge, relPath: m.path });
  }
  for (const ev of snap.recentEvents || []) {
    if (!items.some((x) => x.relPath === ev.relPath)) {
      items.push({ label: ev.name, sub: ev.relPath, badge: ev.badge?.label || 'FILE', relPath: ev.relPath });
    }
  }

  const q = query.trim().toLowerCase();
  if (!q) return items.slice(0, 14);
  return items.filter((it) => `${it.label} ${it.sub} ${it.badge}`.toLowerCase().includes(q)).slice(0, 16);
}

// ============================================================================
// Main Render
// ============================================================================

function render() {
  const root = document.getElementById('app');
  if (!state.snapshot) {
    root.innerHTML = `<div class="boot-screen"><div class="boot-spinner"></div><div class="boot-text">正在读取万剑匣仓库结构…</div></div>`;
    return;
  }

  const snap = state.snapshot;
  const activeFileTab = state.openTabs.find((t) => t.id === state.activeTabId);
  const compactPinned = state.openTabs.length >= 2;

  let mainContent = '';
  if (activeFileTab) {
    mainContent = renderOpenedFileTab(activeFileTab, state);
  } else {
    switch (state.activeView) {
      case 'tasks':
        mainContent = renderTasksView(state);
        break;
      case 'features':
        mainContent = renderFeaturesView(state);
        break;
      case 'experience':
        mainContent = renderExperienceView(state);
        break;
      case 'skills':
        mainContent = renderSkillsView(state);
        break;
      case 'harness':
        mainContent = renderHarnessView(state);
        break;
      case 'worldbook':
        mainContent = renderWorldbookView(state);
        break;
      case 'files':
        mainContent = renderFilesView(state);
        break;
      default:
        mainContent = renderOverview(state);
    }
  }

  root.innerHTML = `
    <div class="shell ${state.railCollapsed ? 'rail-collapsed' : ''}">
      <aside class="rail">
        <div class="rail-header">
          <div class="brand-pill">
            ${ICONS.logo}
            <div style="min-width:0;">
              <div class="brand-title">${escapeHtml(snap.repoName || '万剑匣')}</div>
              <div class="brand-sub">relative · rev #${snap.revision}</div>
            </div>
          </div>
          <button class="icon-btn" title="收起导航" data-action="toggle-rail">${ICONS.sidebar}</button>
        </div>

        <button class="primary-cta" data-action="run-health">
          ${ICONS.bolt} <span>Harness 健康巡检</span>
        </button>

        <nav class="rail-nav">
          ${NAV_ITEMS.map((it) => {
            const isActive = !activeFileTab && state.activeView === it.id;
            const cnt = it.countKey ? snap.counts?.[it.countKey] : null;
            return `
              <button class="nav-btn ${isActive ? 'active' : ''}" data-action="switch-view" data-view="${it.id}">
                ${it.icon}
                <span>${it.label}</span>
                ${cnt != null ? `<span class="nav-count">${cnt}</span>` : ''}
              </button>`;
          }).join('')}
          <button class="nav-btn" data-action="open-search">
            ${ICONS.search}
            <span>快速检索</span>
            <span class="kbd-hint">Ctrl K</span>
          </button>
        </nav>

        <div class="rail-divider"></div>
        <div class="rail-section-head">
          <span>最近变动</span>
          <span class="live-dot ${state.autoFollow ? '' : 'idle'}" title="实时监听中"></span>
        </div>

        <div class="rail-recent">
          ${(snap.recentEvents || [])
            .slice(0, 12)
            .map(
              (ev) => `
            <button class="recent-row ${activeFileTab?.relPath === ev.relPath ? 'active' : ''}" data-open-file="${escapeHtml(ev.relPath)}">
              <div class="recent-row-top">
                <span class="pixel-badge">${escapeHtml(ev.badge?.label || 'FILE')}</span>
                <span class="recent-row-name">${escapeHtml(ev.name)}</span>
              </div>
              <div class="recent-row-meta">
                ${ev.live ? '<span class="live-dot"></span>' : ''}
                <span>${escapeHtml(formatRelTime(ev.mtimeMs))}</span>
                <span style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">${escapeHtml(ev.relPath)}</span>
              </div>
            </button>`,
            )
            .join('')}
        </div>

        <div class="rail-footer">
          <span>万剑匣 v0.1</span>
          <span>相对路径模式</span>
        </div>
      </aside>

      <main class="workspace-card">
        <header class="tab-bar">
          ${
            state.railCollapsed
              ? `<button class="icon-btn bordered" title="展开导航" data-action="toggle-rail">${ICONS.sidebar}</button>`
              : ''
          }
          <div class="tab-strip">
            <button class="tab-pill ${!activeFileTab && state.activeView === 'overview' ? 'active' : ''}" data-action="switch-view" data-view="overview" title="工作台总览">
              ${ICONS.overview} ${compactPinned ? '' : '<span>总览</span>'}
            </button>
            <button class="tab-pill ${!activeFileTab && state.activeView === 'worldbook' ? 'active' : ''}" data-action="switch-view" data-view="worldbook" title="游戏世界书">
              ${ICONS.worldbook} ${compactPinned ? '' : '<span>世界书</span>'}
            </button>
            <button class="tab-pill ${!activeFileTab && state.activeView === 'harness' ? 'active' : ''}" data-action="switch-view" data-view="harness" title="Harness 模板">
              ${ICONS.harness} ${compactPinned ? '' : '<span>Harness</span>'}
            </button>
            ${
              !activeFileTab && !['overview', 'worldbook', 'harness'].includes(state.activeView)
                ? `<button class="tab-pill active">
                     <span>${NAV_ITEMS.find((n) => n.id === state.activeView)?.label || state.activeView}</span>
                   </button>`
                : ''
            }
            ${state.openTabs
              .map(
                (t) => `
              <button class="tab-pill ${state.activeTabId === t.id ? 'active' : ''}" data-action="focus-tab" data-tab="${escapeHtml(t.id)}" title="${escapeHtml(t.relPath)}">
                ${t.badge ? `<span class="pixel-badge" style="padding:0 4px;font-size:9px;">${escapeHtml(t.badge.label)}</span>` : ''}
                <span>${escapeHtml(t.title)}</span>
                <span class="tab-close" data-action="close-tab" data-tab="${escapeHtml(t.id)}">${ICONS.close}</span>
              </button>`,
              )
              .join('')}
          </div>

          <div class="tab-actions">
            ${
              activeFileTab?.file
                ? `
                  <div class="seg-switch">
                    <button class="seg-btn ${activeFileTab.mode === 'preview' ? 'active' : ''}" data-action="set-file-mode" data-val="preview">${ICONS.preview} 控件</button>
                    <button class="seg-btn ${activeFileTab.mode === 'edit' ? 'active' : ''}" data-action="set-file-mode" data-val="edit">${ICONS.edit} 编辑</button>
                  </div>
                  <button class="icon-btn bordered" title="复制文件引用到聊天框（不会自动发送）" data-copy-prompt-file="${escapeHtml(activeFileTab.relPath)}" data-copy-label="引用文件：${escapeHtml(activeFileTab.title)}">${ICONS.context}</button>
                  <button class="icon-btn bordered" title="打开原文件" data-action="open-in-host" data-uri="${escapeHtml(activeFileTab.file.fileUri)}" data-rel="${escapeHtml(activeFileTab.relPath)}">${ICONS.external}</button>
                `
                : `
                  <button class="follow-chip ${state.autoFollow ? 'on' : ''}" data-action="toggle-follow" title="检测到本地目录变更时自动切到对应专属控件">
                    <span class="live-dot ${state.autoFollow ? '' : 'idle'}"></span>
                    <span>${state.autoFollow ? '自动跟随' : '手动切换'}</span>
                  </button>
                  <button class="icon-btn" title="快速检索 (Ctrl K)" data-action="open-search">${ICONS.search}</button>
                  <button class="icon-btn" title="立即刷新" data-action="refresh">${ICONS.refresh}</button>
                `
            }
          </div>
        </header>

        <section class="workspace-body">${mainContent}</section>

        ${
          state.promptTrayText
            ? `<div class="prompt-tray">
                <span class="pixel-badge">已备好</span>
                <input class="prompt-tray-input" id="prompt-tray-input" readonly value="${escapeHtml(state.promptTrayText)}" />
                <button class="btn primary" data-action="recopy-tray">再次复制</button>
                <button class="icon-btn" title="关闭" data-action="close-tray">${ICONS.close}</button>
              </div>`
            : ''
        }
      </main>
    </div>

    ${
      state.searchOpen
        ? `<div class="modal-backdrop" data-action="close-search-bg">
            <div class="search-modal">
              <div class="search-input-row">
                ${ICONS.search}
                <input class="search-input" id="quick-search-input" placeholder="搜索 Task、知识库、Skill、Harness 文档或文件…" value="${escapeHtml(state.searchQuery)}" />
                <span class="kbd-hint">ESC</span>
              </div>
              <div class="search-results">
                ${getSearchCandidates(state.searchQuery)
                  .map(
                    (it) => `
                  <button class="search-item" data-open-file="${escapeHtml(it.relPath)}">
                    <span class="pixel-badge">${escapeHtml(it.badge)}</span>
                    <div style="min-width:0;flex:1;">
                      <div style="font-weight:600;font-size:12.5px;">${escapeHtml(it.label)}</div>
                      <div class="deliverable-path">${escapeHtml(it.sub)}</div>
                    </div>
                  </button>`,
                  )
                  .join('')}
              </div>
            </div>
          </div>`
        : ''
    }

    ${
      state.previewStack.length > 0
        ? (() => {
            const depth = state.previewStack.length;
            const top = state.previewStack[depth - 1];
            const enteringClass = previewModalMounted ? '' : ' is-entering';
            return `<div class="preview-backdrop" data-action="close-preview-bg">
              <div class="preview-modal${enteringClass}" role="dialog" aria-modal="true" aria-label="${escapeHtml(top.title)}">
                <header class="preview-modal-header">
                  ${buildPreviewHeaderInnerHtml(depth)}
                </header>
                <div class="preview-modal-body">
                  ${buildPreviewBodyInnerHtml(top)}
                </div>
              </div>
            </div>`;
          })()
        : ''
    }

    ${state.toast ? `<div class="toast"><span class="live-dot"></span><span>${escapeHtml(state.toast)}</span></div>` : ''}
  `;

  previewModalMounted = state.previewStack.length > 0;

  if (state.searchOpen) {
    const inp = document.getElementById('quick-search-input');
    if (inp) {
      inp.focus();
      inp.setSelectionRange(inp.value.length, inp.value.length);
    }
  }
}

// ============================================================================
// Event Delegation
// ============================================================================

document.addEventListener('click', (e) => {
  // Toggle Tip popovers cleanly & close others on outside click
  const tipBtn = e.target.closest('[data-action="toggle-tip"]');
  if (tipBtn) {
    e.stopPropagation();
    const wrap = tipBtn.closest('[data-tip-wrap]');
    const wasOpen = wrap?.classList.contains('open');
    document.querySelectorAll('[data-tip-wrap].open').forEach((el) => el.classList.remove('open'));
    if (wrap && !wasOpen) wrap.classList.add('open');
    return;
  }
  if (!e.target.closest('[data-tip-wrap]')) {
    document.querySelectorAll('[data-tip-wrap].open').forEach((el) => el.classList.remove('open'));
  }

  const closeTabEl = e.target.closest('[data-action="close-tab"]');
  if (closeTabEl) {
    e.stopPropagation();
    const id = closeTabEl.getAttribute('data-tab');
    state.openTabs = state.openTabs.filter((t) => t.id !== id);
    if (state.activeTabId === id) {
      state.activeTabId = state.openTabs[state.openTabs.length - 1]?.id || `view:${state.activeView}`;
    }
    render();
    return;
  }

  const openFileEl = e.target.closest('[data-open-file]');
  if (openFileEl) {
    e.preventDefault();
    e.stopPropagation();
    const targetRel = openFileEl.getAttribute('data-open-file');
    if (openFileEl.closest('.preview-modal')) {
      pushPreviewModal(targetRel, { reset: false });
      return;
    }
    state.searchOpen = false;
    state.previewStack = [];
    openFileTab(targetRel);
    return;
  }

  const previewFileEl = e.target.closest('[data-preview-file]');
  if (previewFileEl) {
    e.preventDefault();
    state.searchOpen = false;
    pushPreviewModal(previewFileEl.getAttribute('data-preview-file'), { reset: true });
    return;
  }

  const extEl = e.target.closest('[data-ext-url]');
  if (extEl) {
    e.preventDefault();
    const url = extEl.getAttribute('data-ext-url');
    if (state.capabilities.openLinks && url) app.openLink({ url });
    return;
  }

  const copyTextEl = e.target.closest('[data-copy-prompt-text]');
  if (copyTextEl) {
    e.stopPropagation();
    const promptText = copyTextEl.getAttribute('data-copy-prompt-text') || '';
    const relPath = copyTextEl.getAttribute('data-copy-rel') || '';
    if (promptText) {
      copyPromptForChat({ promptText, relPath });
    }
    return;
  }

  const copyFileEl = e.target.closest('[data-copy-prompt-file]');
  if (copyFileEl) {
    e.stopPropagation();
    const relPath = copyFileEl.getAttribute('data-copy-prompt-file');
    copyPromptForChat({
      promptText: `请参考 \`${relPath}\` 继续处理：`,
      relPath,
    });
    return;
  }

  const skillEl = e.target.closest('[data-copy-skill]');
  if (skillEl) {
    e.stopPropagation();
    const skillPath = skillEl.getAttribute('data-copy-skill');
    const skillName = skillEl.getAttribute('data-skill-name');
    copyPromptForChat({
      promptText: `请按工作区 Skill \`${skillName}\` [${skillPath}] 协助我推进当前任务：`,
      relPath: skillPath,
    });
    return;
  }

  const actionEl = e.target.closest('[data-action]');
  if (!actionEl) return;
  const action = actionEl.getAttribute('data-action');

  switch (action) {
    case 'toggle-rail':
      state.railCollapsed = !state.railCollapsed;
      render();
      break;
    case 'switch-view': {
      const view = actionEl.getAttribute('data-view');
      state.activeView = view;
      state.activeTabId = `view:${view}`;
      if (window.innerWidth < 680) state.railCollapsed = true;
      render();
      if (view === 'files' && !state.fileTree) loadFileTree();
      break;
    }
    case 'focus-tab':
      state.activeTabId = actionEl.getAttribute('data-tab');
      render();
      break;
    case 'toggle-follow':
      state.autoFollow = !state.autoFollow;
      showToast(state.autoFollow ? '已开启：本地目录变更自动切换专属控件' : '已切换为手动模式');
      break;
    case 'refresh':
      refreshSnapshot(false);
      showToast('已同步最新仓库状态');
      break;
    case 'reload-tree':
      loadFileTree();
      break;
    case 'run-health':
      runHealthChecks();
      break;
    case 'set-wall-filter':
      state.wallFilter = actionEl.getAttribute('data-val');
      render();
      break;
    case 'set-task-filter':
      state.taskFilter = actionEl.getAttribute('data-val');
      render();
      break;
    case 'set-horizon': {
      const val = actionEl.getAttribute('data-val');
      if (actionEl.closest('.preview-modal') && state.previewStack.length > 0) {
        state.previewStack[state.previewStack.length - 1].boardHorizon = val;
        syncPreviewModalInPlace();
        break;
      }
      state.boardHorizon = val;
      render();
      break;
    }
    case 'set-board-zone': {
      const val = actionEl.getAttribute('data-val');
      if (actionEl.closest('.preview-modal') && state.previewStack.length > 0) {
        state.previewStack[state.previewStack.length - 1].boardZone = val;
        syncPreviewModalInPlace();
        break;
      }
      state.boardZone = val;
      render();
      break;
    }
    case 'set-board-mode':
      state.featureBoardMode = actionEl.getAttribute('data-val');
      state.boardZone = 'progress';
      render();
      break;
    case 'set-wb-tab':
      state.worldbookTab = actionEl.getAttribute('data-val');
      render();
      break;
    case 'set-tab-zone': {
      const val = actionEl.getAttribute('data-val');
      if (actionEl.closest('.preview-modal') && state.previewStack.length > 0) {
        state.previewStack[state.previewStack.length - 1].activeZone = val;
        syncPreviewModalInPlace();
        break;
      }
      const tab = state.openTabs.find((t) => t.id === state.activeTabId);
      if (tab) {
        tab.activeZone = val;
        render();
      }
      break;
    }
    case 'set-tab-event-filter': {
      const val = actionEl.getAttribute('data-val') || 'all';
      if (actionEl.closest('.preview-modal') && state.previewStack.length > 0) {
        state.previewStack[state.previewStack.length - 1].eventFilter = val;
        syncPreviewModalInPlace();
        break;
      }
      const tab = state.openTabs.find((t) => t.id === state.activeTabId);
      if (tab) {
        tab.eventFilter = val;
        render();
      }
      break;
    }
    case 'set-exp-tab':
      state.expTab = actionEl.getAttribute('data-val');
      render();
      break;
    case 'toggle-exp-history':
      state.expIncludeHistory = !state.expIncludeHistory;
      render();
      break;
    case 'set-skill-scope':
      state.skillScope = actionEl.getAttribute('data-val');
      render();
      break;
    case 'set-harness-tab':
      state.harnessTab = actionEl.getAttribute('data-val');
      render();
      break;
    case 'set-file-mode': {
      const tab = state.openTabs.find((t) => t.id === state.activeTabId);
      if (tab) {
        if (tab.mode === 'edit') {
          const ed = document.getElementById('active-file-editor');
          if (ed) tab.draft = ed.value;
        }
        tab.mode = actionEl.getAttribute('data-val');
        render();
      }
      break;
    }
    case 'save-active-file':
      saveActiveFile();
      break;
    case 'open-in-host':
      openInHostAuxPane(actionEl.getAttribute('data-uri'), actionEl.getAttribute('data-rel'));
      break;
    case 'open-search':
      state.searchOpen = true;
      state.searchQuery = '';
      render();
      break;
    case 'close-search-bg':
      if (e.target === actionEl) {
        state.searchOpen = false;
        render();
      }
      break;
    case 'pop-preview':
      popPreviewModal();
      break;
    case 'close-preview-all':
      closeAllPreviewModals();
      break;
    case 'close-preview-bg':
      if (e.target === actionEl) {
        popPreviewModal();
      }
      break;
    case 'jump-preview-depth': {
      const depthIdx = Number(actionEl.getAttribute('data-depth'));
      if (Number.isInteger(depthIdx) && depthIdx >= 0 && depthIdx < state.previewStack.length) {
        state.previewStack = state.previewStack.slice(0, depthIdx + 1);
        syncPreviewModalInPlace({ resetScroll: true });
      }
      break;
    }
    case 'recopy-tray':
      if (state.promptTrayText) {
        copyTextSafe(state.promptTrayText).then((ok) => {
          const inp = document.getElementById('prompt-tray-input');
          if (inp) inp.select();
          showToast(ok ? '已重新复制到剪贴板，按 Ctrl+V 粘贴到聊天框' : '已全选下方提示词，按 Ctrl+C 复制');
        });
      }
      break;
    case 'close-tray':
      state.promptTrayText = '';
      render();
      break;
  }
});

document.addEventListener('input', (e) => {
  if (e.target.id === 'quick-search-input') {
    state.searchQuery = e.target.value;
    render();
  } else if (e.target.getAttribute('data-input') === 'exp-query') {
    state.expQuery = e.target.value;
    render();
  } else if (e.target.id === 'active-file-editor') {
    const tab = state.openTabs.find((t) => t.id === state.activeTabId);
    if (tab) tab.draft = e.target.value;
  }
});

document.addEventListener('contextmenu', (e) => {
  if (state.previewStack.length > 0) {
    e.preventDefault();
    popPreviewModal();
  }
});

document.addEventListener('keydown', (e) => {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
    e.preventDefault();
    state.searchOpen = !state.searchOpen;
    state.searchQuery = '';
    render();
  } else if (e.key === 'Escape') {
    if (state.searchOpen) {
      state.searchOpen = false;
      render();
    } else if (state.previewStack.length > 0) {
      popPreviewModal();
    }
  }
});

// ============================================================================
// MCP App Handshake (register all handlers BEFORE app.connect()!)
// ============================================================================

app.ontoolinput = ({ arguments: args }) => {
  if (args?.view) {
    state.activeView = args.view;
    state.activeTabId = `view:${args.view}`;
  }
};

app.ontoolresult = (result) => {
  const sc = result?.structuredContent;
  if (sc?.snapshot) {
    state.snapshot = sc.snapshot;
    state.lastRevision = sc.snapshot.revision || 1;
    if (sc.initialView) {
      state.activeView = sc.initialView;
      state.activeTabId = `view:${sc.initialView}`;
    }
    render();
    if (sc.initialFile) {
      openFileTab(sc.initialFile);
    }
  }
};

app.onhostcontextchanged = (ctx) => {
  applyThemeFromHost(ctx);
};

async function boot() {
  await app.connect();
  applyThemeFromHost(app.getHostContext());

  const caps = app.getHostCapabilities() || {};
  state.capabilities = {
    updateModelContext: !!caps.updateModelContext,
    openLinks: !!caps.openLinks,
  };

  if (!state.snapshot) {
    await refreshSnapshot(true);
  } else {
    render();
  }
}

boot().catch((err) => {
  const root = document.getElementById('app');
  if (root) {
    root.innerHTML = `<div class="boot-screen"><div class="boot-text">连接工作台失败：${escapeHtml(err.message)}</div></div>`;
  }
});
