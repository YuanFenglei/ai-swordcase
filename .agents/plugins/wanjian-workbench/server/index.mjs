import fs from 'node:fs';
import path from 'node:path';
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import { z } from 'zod';
import {
  PLUGIN_ROOT,
  buildFileTree,
  getWorkspaceSnapshot,
  inspectFile,
  runHarnessHealthChecks,
  saveRepoFile,
  watcher,
} from './workspace.mjs';

const APP_URI = 'ui://wanjian-workbench/app.html';
const RESOURCE_MIME = 'text/html;profile=mcp-app';

function readAppHtml() {
  const htmlPath = process.env.WANJIAN_APP_HTML || path.join(PLUGIN_ROOT, 'dist', 'app.html');
  if (!fs.existsSync(htmlPath)) {
    throw new Error(`UI bundle not found at ${htmlPath}. Run "npm run build" in ${PLUGIN_ROOT}.`);
  }
  return fs.readFileSync(htmlPath, 'utf8');
}

const server = new McpServer(
  {
    name: 'wanjian-workbench',
    version: '0.1.0',
  },
  {
    capabilities: {
      resources: {},
      tools: {},
    },
  },
);

// 1. UI Resource (single-file MCP App HTML)
server.registerResource(
  '万剑匣工作台 UI',
  APP_URI,
  {
    title: '万剑匣工作台',
    description: '独立游戏研发与知识库/Skill 驱动的本地 AGENTS 可视化工作台',
    mimeType: RESOURCE_MIME,
    _meta: {
      ui: {
        prefersBorder: false,
      },
    },
  },
  async (uri) => ({
    contents: [
      {
        uri: uri.href,
        mimeType: RESOURCE_MIME,
        text: readAppHtml(),
        _meta: {
          ui: {
            prefersBorder: false,
          },
        },
      },
    ],
  }),
);

// 2. Main Entrypoint Tool (aux_pane side panel + global full-page sidebar)
server.registerTool(
  'open_wanjian_workbench',
  {
    title: '万剑匣工作台',
    description:
      '打开万剑匣个人 AGENTS 可视化工作台：自动监听本地目录变更，以专属控件展示功能看板、Task 活快照、经验与知识库、Skill 卡片墙、Harness 模板蓝图与独立游戏世界书。',
    inputSchema: {
      view: z
        .enum(['overview', 'tasks', 'features', 'experience', 'skills', 'harness', 'worldbook', 'files'])
        .optional()
        .describe('可选初始视图，默认 overview（总览与最近变动）。'),
      file: z
        .string()
        .optional()
        .describe('可选仓库相对路径，打开后直接以该文件的专属控件渲染。'),
    },
    _meta: {
      ui: {
        resourceUri: APP_URI,
      },
      'openai/ui': {
        entrypoints: [{ type: 'thread' }],
      },
      'com.google.antigravity/ui': {
        entrypoints: [
          { type: 'aux_pane', title: '万剑匣工作台' },
          { type: 'global', title: '万剑匣工作台' },
        ],
      },
    },
  },
  async (args = {}) => {
    const snap = getWorkspaceSnapshot();
    const initialView = args.view || 'overview';
    const initialFile = typeof args.file === 'string' && args.file.trim() ? args.file.trim() : '';

    const summary = `已打开「万剑匣工作台」（仓库：${snap.repoName}，修订 #${snap.revision}）。当前包含 ${snap.counts.features} 个功能、${snap.counts.tasks} 个 Task、${snap.counts.knowledge} 条知识/经验、${snap.counts.skills} 个 Skill、${snap.counts.projects} 个独立游戏项目及 Harness 模板视图。`;

    return {
      content: [{ type: 'text', text: summary }],
      structuredContent: {
        initialView,
        initialFile,
        snapshot: snap,
      },
    };
  },
);

// 3. App-only tools (hidden from model, called by UI via app.callServerTool)
const APP_ONLY = { ui: { visibility: ['app'] } };

server.registerTool(
  'app_get_snapshot',
  {
    title: 'Fetch workspace snapshot',
    description: 'Return full structured snapshot of the relative workspace repository.',
    inputSchema: {},
    _meta: APP_ONLY,
  },
  async () => {
    const snapshot = getWorkspaceSnapshot();
    return {
      content: [{ type: 'text', text: `rev:${snapshot.revision}` }],
      structuredContent: { snapshot },
    };
  },
);

server.registerTool(
  'app_poll_changes',
  {
    title: 'Poll local file changes',
    description: 'Lightweight poll returning current watcher revision and recent file changes.',
    inputSchema: {},
    _meta: APP_ONLY,
  },
  async () => {
    const poll = watcher.getPollState();
    return {
      content: [{ type: 'text', text: `rev:${poll.revision}` }],
      structuredContent: poll,
    };
  },
);

server.registerTool(
  'app_inspect_file',
  {
    title: 'Inspect workspace file',
    description: 'Read a repo-relative file with dedicated widget metadata.',
    inputSchema: {
      relPath: z.string().min(1),
    },
    _meta: APP_ONLY,
  },
  async ({ relPath }) => {
    const fileData = inspectFile(relPath);
    return {
      content: [{ type: 'text', text: `loaded:${fileData.relPath}` }],
      structuredContent: { file: fileData },
    };
  },
);

server.registerTool(
  'app_save_file',
  {
    title: 'Save workspace file',
    description: 'Save edited markdown/text content back to a repo-relative file.',
    inputSchema: {
      relPath: z.string().min(1),
      content: z.string(),
    },
    _meta: APP_ONLY,
  },
  async ({ relPath, content }) => {
    const res = saveRepoFile(relPath, content);
    return {
      content: [{ type: 'text', text: `saved:${res.relPath}` }],
      structuredContent: res,
    };
  },
);

server.registerTool(
  'app_list_tree',
  {
    title: 'List repository file tree',
    description: 'Return bounded relative file tree of the repository.',
    inputSchema: {
      maxDepth: z.number().min(1).max(5).optional(),
    },
    _meta: APP_ONLY,
  },
  async ({ maxDepth = 3 } = {}) => {
    const tree = buildFileTree(maxDepth);
    return {
      content: [{ type: 'text', text: `tree:${tree.length}` }],
      structuredContent: { tree },
    };
  },
);

server.registerTool(
  'app_run_health_checks',
  {
    title: 'Run Harness health checks',
    description: 'Execute the built-in Harness verification scripts and return pass/fail status.',
    inputSchema: {
      targetRel: z.string().optional(),
    },
    _meta: APP_ONLY,
  },
  async ({ targetRel = 'harness-template' } = {}) => {
    const report = await runHarnessHealthChecks(targetRel);
    return {
      content: [{ type: 'text', text: report.ok ? 'health:ok' : 'health:issues' }],
      structuredContent: { report },
    };
  },
);

async function main() {
  const transport = new StdioServerTransport();
  await server.connect(transport);
}

main().catch((err) => {
  console.error('[wanjian-workbench] fatal:', err);
  process.exit(1);
});
