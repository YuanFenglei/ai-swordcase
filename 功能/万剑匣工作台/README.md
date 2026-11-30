# 万剑匣工作台

## 一句话定义与边界

- **定位**：位于本仓库 `.agents/plugins/wanjian-workbench/` 的工作区级 Antigravity MCP App 插件，纯相对路径加载、克隆即用。
- **能力边界**：专注本地目录实时监听与可视化控件呈现（卡片墙、Task 活快照、功能看板、经验与知识库、Skill 卡片墙、Harness 模板蓝图、游戏世界书、文件树与轻量编辑）；聊天保留在 Antigravity 原生会话，插件只提供「复制提示词 / 挂入上下文」，严禁自动发送消息。
- **当前状态**：第一版 MVP 与零依赖单文件打包已落地，正在持续优化界面层级与交互逻辑。
- **进度看板**：[看板.data.js](看板.data.js)（总纲见 [../Index.md](../Index.md)）

## 在 Codex 中打开

在本地 Codex 聊天输入「打开万剑匣工作台」。工作台卡片出现后，点击卡片标题旁的双箭头【在标签页中打开应用】，工作台就会在聊天右侧打开。此次桌面实测中，空白新标签页的【打开】与【更多工具和快捷方式】均未列出工作台。

1. 首次安装或移动仓库后，在仓库根目录运行 `node .agents/plugins/wanjian-workbench/scripts/install-codex.mjs`。需要本机已安装 Node.js 和 Codex CLI。
2. 在新的本地 Codex 聊天输入「打开万剑匣工作台」。插件连接安装时选择的仓库，两个宿主共用该仓库的服务和界面。Codex 内的【跳转原文】会打开工作台自己的文件编辑页。
3. 更新插件源码后，在插件目录运行 `npm run build`，再开新聊天加载新版本。安装入口见[安装脚本](../../.agents/plugins/wanjian-workbench/scripts/install-codex.mjs)。

## 核心需求与验收标准

1. **零硬编码、克隆即用**：服务端与前端均由 `${PLUGIN_ROOT}` 相对路径推导仓库根，打包为 `dist/server.cjs` 与 `dist/app.html`，克隆仓库后免 `npm install` 直接被 Antigravity 发现。
2. **专属控件与信息分层**：首页总览通过 KPI 大方块（含功能/Task/经验/Skill/独立游戏）与卡片墙提供高频资产直达；左侧栏底部常驻「最近变动」实时监听流；打开单文件时按类型渲染专属控件或按标题切片，不直接堆叠全文。
3. **只读协作安全护栏**：任何 Skill 或文档复用按钮只复制到剪贴板并挂入聊天上下文，绝不调用 `sendMessage` 自动发送。
4. **Harness 巡检集成**：内置调用 `harness-template` 校验脚本，一键返回 4 项健康检查结果。

## 架构与代码入口

- **插件清单与入口**：`.agents/plugins/wanjian-workbench/plugin.json`、`mcp_config.json`
- **MCP 服务端**：`.agents/plugins/wanjian-workbench/server/{index,workspace,parsers}.mjs`
- **前端单页控件**：`.agents/plugins/wanjian-workbench/web/{app,widgets,icons,markdown}.js`、`styles.css`、`template.html`
- **构建脚本与产物**：`.agents/plugins/wanjian-workbench/scripts/build.mjs` → `dist/{app.html,server.cjs}`

## 关键约束（不可偏离）

- 禁止写死任何本机绝对路径；文件读写严格校验不越出仓库根目录。
- 修改插件后严禁手工调用 HTTP `RefreshMcpServers`（会导致工作区级 MCP 被卸载）。
- 首页总览不再重复堆叠「最近变动」清单（左下导航栏已有常驻最近变动），保留核心资产卡片墙。
