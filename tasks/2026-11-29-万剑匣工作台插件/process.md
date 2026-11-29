# 任务：制作「万剑匣工作台」Antigravity MCP App 插件

1. **归属**：[功能/万剑匣工作台/](../../功能/万剑匣工作台/README.md)（放置于仓库 `.agents/plugins/wanjian-workbench/`）
2. **状态**：已完成 MVP、单文件打包与首页卡片墙/功能统计优化，并正式纳入本仓库 `功能/` 体系
3. **当前结论与未测边界**：
    1. 插件以 `CUSTOMIZATION_SCOPE_WORKSPACE` 落在 `.agents/plugins/wanjian-workbench/`，通过相对路径 `${PLUGIN_ROOT}` 向上推导仓库根，已将前端打包为 `dist/app.html`（764.9 KiB）、服务端打包为免装依赖的 `dist/server.cjs`（1.38 MiB），克隆即用。
    2. 待用户在 Antigravity 侧边栏/全页实机验证新卡片墙与功能统计观感。
4. **改动切片**：
    1. 新建 `.agents/plugins/wanjian-workbench/`（`plugin.json`、`mcp_config.json`、`package.json`、`assets/logo.svg`、`scripts/build.mjs`、`server/{index,workspace,parsers}.mjs`、`web/{template.html,styles.css,icons.js,markdown.js,widgets.js,app.js}`、`dist/{app.html,server.cjs}`）。
    2. 新建本仓库功能目录 `功能/{Index.md,看板.data.js,万剑匣工作台/{README.md,看板.data.js}}`。
    3. 更新 `.gitignore` 忽略 `.agents/plugins/*/node_modules/`。
5. **下一步**：用户在 Antigravity 侧边栏 `+` 菜单或左侧全局栏试用「万剑匣工作台」，根据实机观感与日常研发体验继续迭代。

## 关键拍板与边界

1. **[拍板/纠偏]** 初版提出支持多外部项目路径并可选放全局 `~/.gemini/config/plugins/` → 改为直接放本仓库 `.agents/plugins/wanjian-workbench/`，第一版只适配万剑匣仓库，禁止写死本机路径，完全以 GitHub 仓库克隆根目录与相对路径加载 → 保证克隆即用、零环境配置成本。
2. **[拍板/纠偏]** 明确不引入 Neta Studio 无限画板，聊天保留在 Antigravity 原生会话，插件专注监听本地目录变化并以专属可视化控件自动展示功能/Task/经验/Skill/Harness 模板与游戏文档 → 贴合独立游戏研发 + 知识库/Skill 驱动核心场景。
3. **[拍板/纠偏]** 初版界面与活快照中存在大量 `（...）` 括号说明且 Skill 按钮会调用 `app.sendMessage` 直接发送 → 全面去括号改用 `?`/`i` 交互式 Tips 气泡、将 Task `改动切片`（修改文件范围）重构为默认折叠的可展开清单、彻底移除 `app.sendMessage` 统一改为「复制到剪贴板 + 挂入聊天上下文 + 底部只读复用栏」 → 正文简洁无噪音且绝不误触发自动发送。
4. **[根因实测]** 两次插件消失的根因与边界：
    1. 直接触发均为手工调用 HTTP `RefreshMcpServers`：该接口只重拉 `isGlobal: true` 全局 MCP 并卸载工作区级 `wanjian-workbench_workbench`（时间戳实证：`17:13:38` 被卸载 → `17:16:37` 新回合触发宿主重载恢复 `MCP_SERVER_STATUS_READY`）。
    2. `GetAllPlugins({})` 全局查询不含 `CUSTOMIZATION_SCOPE_WORKSPACE` 插件，故全局插件列表页默认不显示工作区级插件。以后改插件严禁调用 HTTP `RefreshMcpServers`。
5. **[拍板/纠偏]** 上层卡片与单文件页信息过载、全文直接堆在页面下方 → 重构为「上层纯分类清单/列表 + 去除所有内联完整正文（统一留右上角跳转原文按钮）+ 正文按 `##` 标题自动切片为独立展示区（Task 拆为核心快照/修改清单/拍板/章节，看板拆为进度/需求/架构/流程，Harness 拆为模块清单/路由/判定/巡检）」 → 前期只保留必要展示区，后续按需做加法。
6. **[拍板/纠偏]** 上一轮误删首页总览与 Skill 卡片墙、反而在总览保留了与左下导航栏重复的「最近变动」清单 → 彻底移除首页总览的「最近变动」清单，恢复「核心资产卡片墙」与「Skill 卡片墙」，并将「万剑匣工作台」正式登记为本仓库 `功能/` 下的功能、在首页顶部 KPI 大方块新增「功能」统计 → 消除信息重复并强化高频资产直达。

## 验收结果

1. **构建打包**：`npm run build` 生成 `dist/app.html`（747.2 KiB，符合 <10 MiB MCP App 单文件规范）与 `dist/server.cjs`（1377.2 KiB，克隆后零 `node_modules` 即可运行）。
2. **硬编码路径扫描**：正则扫描插件配置、服务端与前端源码，0 处本机绝对路径残留。
3. **MCP 协议端到端冒烟**（`_local/smoke_mcp.mjs`）：`initialize`、`tools/list`（7 工具）、`resources/read`（`text/html;profile=mcp-app`）、`open_wanjian_workbench`（50.2 KiB 紧凑载荷）、`app_inspect_file`（实测解析 `task-process` 与 `feature-board`）、`app_run_health_checks`（4 项全绿：`exp-check` / `overview-check` / `board-check` / `agents-sync`，并修复了 Windows pyenv `.bat` shim 需 `shell: true` 才能调用的问题）。
4. **Antigravity 自动发现与注册**：`GetAllPlugins` 确认识别为 `CUSTOMIZATION_SCOPE_WORKSPACE`，`disabled: false`，`mcpServers: ["wanjian-workbench_workbench"]`，`RefreshMcpServers` 返回 `{}`。
