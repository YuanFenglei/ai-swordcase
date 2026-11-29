#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import { z } from 'zod';
import { fetchGuiConversationMap, listSessions, loadSessionById, resolveBrainDir } from './parser.mjs';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const PLUGIN_ROOT = path.resolve(__dirname, '..');

const APP_URI = 'ui://context-tower/app.html';
const RESOURCE_MIME = 'text/html;profile=mcp-app';

function readAppHtml() {
  const htmlPath = process.env.CONTEXT_TOWER_APP_HTML || path.join(PLUGIN_ROOT, 'dist', 'app.html');
  if (!fs.existsSync(htmlPath)) {
    throw new Error(`UI bundle not found at ${htmlPath}. Run "npm run build" in ${PLUGIN_ROOT}.`);
  }
  return fs.readFileSync(htmlPath, 'utf8');
}

const server = new McpServer(
  {
    name: 'context-tower',
    version: '0.1.0',
  },
  {
    capabilities: {
      resources: {},
      tools: {},
    },
  },
);

// 1. UI Resource (fetched fresh on every open; supports instant edit-refresh)
server.registerResource(
  'Context Tower UI',
  APP_URI,
  {
    title: 'Context Tower',
    description: '2D session context tower interactive visualizer',
    mimeType: RESOURCE_MIME,
    _meta: {
      ui: {
        prefersBorder: false,
      },
    },
  },
  async (uri) => {
    const html = readAppHtml();
    return {
      contents: [
        {
          uri: uri.href,
          mimeType: RESOURCE_MIME,
          text: html,
          _meta: {
            ui: {
              prefersBorder: false,
            },
          },
        },
      ],
    };
  },
);

// 2. Main Tool + Entrypoints (aux_pane "+" menu & global left sidebar)
server.registerTool(
  'open_context_tower',
  {
    title: 'Context Tower',
    description:
      'Open the interactive 2D Context Tower visualizer to inspect Antigravity session token stacks, CHECKPOINT compactions, timeline playback, and live session monitoring.',
    inputSchema: {
      sessionId: z
        .string()
        .optional()
        .describe('Optional Antigravity conversation/session ID to open. Defaults to the latest active session.'),
      ceilingK: z
        .number()
        .min(16)
        .max(5000)
        .optional()
        .describe('Visual warning / compaction threshold in K tokens (default: 200).'),
      live: z
        .boolean()
        .optional()
        .describe('Whether to start with live polling enabled (default: true).'),
    },
    _meta: {
      ui: {
        resourceUri: APP_URI,
      },
      'com.google.antigravity/ui': {
        entrypoints: [
          { type: 'aux_pane', title: 'Context Tower' },
          { type: 'global', title: 'Context Tower' },
        ],
      },
    },
  },
  async (args = {}) => {
    const titleInfo = await fetchGuiConversationMap(true);
    const sessions = await listSessions(40);
    const requestedId = typeof args.sessionId === 'string' && args.sessionId.trim() ? args.sessionId.trim() : '';
    const initialSessionId = requestedId || (sessions[0]?.id ?? '');
    const ceilingK = typeof args.ceilingK === 'number' ? args.ceilingK : 200;
    const live = typeof args.live === 'boolean' ? args.live : true;
    const brainDir = resolveBrainDir();

    const activeMeta = sessions.find((s) => s.id === initialSessionId) || sessions[0];
    const summaryLine = activeMeta
      ? `Opened Context Tower for "${activeMeta.title}" (${activeMeta.id}, ${activeMeta.turnsCount} steps, latest ~${Math.round(activeMeta.latestTokens / 1000)}K tokens${activeMeta.hasCompaction ? ', contains CHECKPOINT compaction' : ''}). Found ${sessions.length} recent sessions (titles: ${titleInfo.source}).`
      : `Opened Context Tower (no transcript.jsonl found yet in ${brainDir}; showing demo mode).`;

    return {
      content: [{ type: 'text', text: summaryLine }],
      // Keep structuredContent compact (well below 1 MiB trajectory cap);
      // the app loads full parsed turns via app_load_session.
      structuredContent: {
        brainDir,
        initialSessionId,
        ceilingK,
        live,
        titleSource: titleInfo.source,
        sessions,
      },
    };
  },
);

// 3. App-only Tool: list recent sessions from local brain directory
server.registerTool(
  'app_list_sessions',
  {
    title: 'List Antigravity Sessions',
    description: 'App-only tool to list recent Antigravity sessions with transcript.jsonl.',
    inputSchema: {
      limit: z.number().min(1).max(80).optional(),
    },
    _meta: {
      ui: {
        visibility: ['app'],
      },
    },
  },
  async (args = {}) => {
    const titleInfo = await fetchGuiConversationMap(true);
    const sessions = await listSessions(args.limit ?? 50);
    const payload = {
      brainDir: resolveBrainDir(),
      titleSource: titleInfo.source,
      sessions,
    };
    return {
      content: [{ type: 'text', text: JSON.stringify(payload) }],
      structuredContent: payload,
    };
  },
);

// 4. App-only Tool: load & parse a single session's transcript.jsonl (supports incremental mtime/size check)
server.registerTool(
  'app_load_session',
  {
    title: 'Load Session Transcript',
    description: 'App-only tool to parse and return full turns for a specific Antigravity session.',
    inputSchema: {
      sessionId: z.string().optional(),
      sinceMtimeMs: z.number().optional(),
      sinceSize: z.number().optional(),
    },
    _meta: {
      ui: {
        visibility: ['app'],
      },
    },
  },
  async (args = {}) => {
    try {
      const data = await loadSessionById(args.sessionId || 'latest', args.sinceMtimeMs || 0, args.sinceSize || 0);
      return {
        content: [{ type: 'text', text: JSON.stringify(data) }],
        structuredContent: data,
      };
    } catch (err) {
      return {
        isError: true,
        content: [{ type: 'text', text: String(err?.message || err) }],
      };
    }
  },
);

async function main() {
  const transport = new StdioServerTransport();
  await server.connect(transport);
}

main().catch((err) => {
  console.error('[context-tower] fatal error:', err);
  process.exit(1);
});
