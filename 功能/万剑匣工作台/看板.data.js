/* 万剑匣工作台 · 功能子看板数据（唯一权威）。
 * 条目是子功能或 bug，不是 task 流水；counts 同步回 功能/看板.data.js。
 */
window.BOARD_DATA = {
  meta: {
    feature: "万剑匣工作台",
    status: "MVP 已落地，任务草稿快照（载体 B）与工作台草稿/Git 关联联动均已完成打包验收",
    updated: "2026-11-30",
    source: "进度口径：本文件为唯一权威；主文档见 功能/万剑匣工作台/README.md"
  },
  overview: {
    positioning: "独立游戏与知识库/Skill 驱动的本地 AGENTS 可视化工作台（Antigravity 工作区级 MCP App 插件）。",
    requirements: [
      "纯相对路径加载 + 零依赖单文件打包（dist/app.html + dist/server.cjs），克隆仓库即用",
      "首页总览包含 KPI 统计（功能/Task/经验/Skill/独立游戏）与核心资产卡片墙，不与左下最近变动重复",
      "按文件类型自动路由专属控件与标题切片，不内联堆砌原文，保留右上角跳转原文与轻量编辑",
      "Skill 与文档复用统一走剪贴板复制 + 聊天上下文挂载，严禁自动发送消息"
    ]
  },
  progress: {
    todo: [
      {
        title: "支持在工作台内快捷新建 Task / 功能文档草稿",
        kind: "feature",
        note: "按需迭代，优先保持界面轻量与零噪音"
      },
      {
        title: "实机深色/浅色主题与窄侧边栏宽度细节打磨",
        kind: "feature",
        note: "随日常在 Antigravity aux_pane / 全页使用反馈持续微调"
      }
    ],
    doing: [],
    done: [
      {
        title: "工作台 Task 详情页新增【草稿快照】分区、.patch 差异预览与 Git Task 提交关联",
        date: "2026-11-30",
        task: "tasks/2026-11-30-工作台草稿快照分区与Git提交关联/",
        note: "只读解析 _local/drafts/manifest.json 与 git log，提供复制恢复/回基线/存档指令，绝不自动执行"
      },
      {
        title: "任务草稿快照工具 工具/task_draft.py（载体 B：.patch 预览 + 本地私有 refs/drafts/ 树指针零冲突恢复）",
        date: "2026-11-30",
        task: "tasks/2026-11-30-任务草稿快照脚本与看板登记/",
        note: "零第三方依赖，同步落盘至 harness-template/工具/，独立临时 Git 仓库 7 类高危场景实测全通"
      },
      {
        title: "界面逻辑优化：恢复核心资产卡片墙与 Skill 卡片墙、移除总览多余最近变动、首页 KPI 新增功能统计",
        date: "2026-11-29",
        task: "tasks/2026-11-29-万剑匣工作台插件/",
        note: "同步将万剑匣工作台登记为本仓库 功能/ 下的正式功能并打通总纲/子看板联动"
      },
      {
        title: "MCP App 插件骨架与零依赖单文件构建（server.cjs + app.html）",
        date: "2026-11-29",
        task: "tasks/2026-11-29-万剑匣工作台插件/",
        note: "纯相对路径解析仓库根，0 处本机路径硬编码"
      },
      {
        title: "本地目录实时监听（fs.watch + 增量轮询）与左下最近变动流",
        date: "2026-11-29",
        task: "tasks/2026-11-29-万剑匣工作台插件/",
        note: "支持自动跟随与手动切换模式"
      },
      {
        title: "核心专属控件（Task 活快照、功能看板、经验知识库、Skill、Harness、世界书）",
        date: "2026-11-29",
        task: "tasks/2026-11-29-万剑匣工作台插件/",
        note: "支持按 Markdown 标题自动切片与折叠改动清单"
      },
      {
        title: "非自动发送复用栏（剪贴板复制 + updateModelContext + 底部复用条）",
        date: "2026-11-29",
        task: "tasks/2026-11-29-万剑匣工作台插件/",
        note: "彻底移除 sendMessage 误触发风险"
      },
      {
        title: "内置 Harness 健康巡检（4 项校验脚本一键执行）",
        date: "2026-11-29",
        task: "tasks/2026-11-29-万剑匣工作台插件/",
        note: "适配 Windows pyenv shim，4 项全绿"
      }
    ]
  },
  arch: {
    nodes: [
      { id: "mcp", label: "MCP 服务端 (server/index.mjs)", col: 0, row: 0, desc: "注册 ui:// 资源、入口工具与 6 个 app-only 工具" },
      { id: "ws", label: "仓库扫描与监听 (workspace.mjs)", col: 1, row: 0, desc: "相对路径推导、fs.watch 环形缓冲、快照汇总与安全写回" },
      { id: "parser", label: "专属解析器 (parsers.mjs)", col: 2, row: 0, desc: "解析 Task 活快照、BOARD_DATA、Skill frontmatter、AGENTS/规则表" },
      { id: "ui", label: "前端控件层 (web/app.js + widgets.js)", col: 1, row: 1, desc: "左侧导航+最近变动流、首页卡片墙、多标签页专属控件与轻量编辑" },
      { id: "build", label: "单文件打包 (scripts/build.mjs)", col: 2, row: 1, desc: "esbuild 产物 dist/app.html 与免装依赖 dist/server.cjs" }
    ],
    edges: [
      { from: "ui", to: "mcp", label: "callServerTool" },
      { from: "mcp", to: "ws", label: "快照/轮询/读写" },
      { from: "ws", to: "parser", label: "结构化解析" },
      { from: "build", to: "mcp", label: "打包产物" }
    ]
  },
  flows: [
    {
      name: "本地变动实时同步",
      steps: [
        { title: "fs.watch 捕获改动", desc: "120ms 去抖后过滤忽略目录并更新 revision 与 recentEvents" },
        { title: "前端轻量轮询", desc: "1.6s 调 app_poll_changes，仅 revision 增长时刷新快照" },
        { title: "按模式响应", desc: "自动跟随模式下直接用对应专属控件打开最新改动文件" }
      ]
    },
    {
      name: "安全复用至聊天框",
      steps: [
        { title: "点击复制按钮", desc: "生成带相对路径的复用提示词（Skill 或引用文件）" },
        { title: "剪贴板与上下文双通道", desc: "写入剪贴板、挂入 updateModelContext 并在底部显示只读复用栏" },
        { title: "人工确认发送", desc: "用户在原生聊天框 Ctrl+V 粘贴调整后自行发送，绝不自动发出" }
      ]
    }
  ],
  c4: { source: "", pages: [] },
  behavior: { source: "", pages: [] },
  decision: { source: "", pages: [] },
  footer: "本页为「万剑匣工作台」功能进度唯一权威数据。"
};
