# 任务：制作「万剑匣工作台」Antigravity MCP App 插件

1. **归属**：[万剑匣工作台](../../功能/万剑匣工作台/README.md)
2. **本轮范围**：交付 Antigravity 工作区插件、单文件产物、首页卡片与功能看板。

## 过程记录

1. **[决策-01]** 初版考虑支持多个外部项目和全局安装。首版确定随万剑匣仓库分发，以 `${PLUGIN_ROOT}` 和相对路径定位仓库，克隆即可启动。
2. **[决策-02]** 聊天保留在 Antigravity 原生会话。插件监听本地目录，以控件展示功能、任务、经验、Skill、Harness 模板和游戏文档，范围排除 Neta Studio 无限画板。
3. **[决策-03]** 将括号说明移入提示气泡，任务修改清单默认折叠。移除 Skill 按钮的 `app.sendMessage`，采用复制、挂入聊天上下文与底部只读复用栏。
4. **[根因]** 两次插件消失均由手工调用 HTTP `RefreshMcpServers` 触发。该接口重载全局 MCP 并卸载工作区服务。一次实测 17:13:38 卸载，17:16:37 新回合触发宿主重载后恢复 `MCP_SERVER_STATUS_READY`。后续改插件避开该接口。
5. **[根因]** `GetAllPlugins({})` 的全局查询不含工作区级插件。注册检查识别出 `CUSTOMIZATION_SCOPE_WORKSPACE`、`disabled: false` 与服务 `wanjian-workbench_workbench`，刷新接口曾返回 `{}`。
6. **[决策-04]** 上层保留分类清单和原文入口，正文按二级标题切片。Task 展示快照、改动与决策，看板展示进度、需求、架构与流程，Harness 展示模块、路由、判定与巡检。
7. **[纠偏]** 上一轮误删首页核心资产与 Skill 卡片墙，并留下与左下导航重复的「最近变动」。恢复两组卡片，移除重复清单，将工作台登记为仓库功能，在首页新增功能数。
8. **[验收]** 首次所记构建产物为 `dist/app.html` 747.2 KiB、`dist/server.cjs` 1377.2 KiB。首页优化后记录分别为 764.9 KiB 与 1.38 MiB，服务端可脱离 node_modules 运行。配置和前后端源码扫描未发现本机绝对路径。
9. **[验收]** MCP 冒烟完成初始化、7 个工具枚举和 HTML 资源读取。入口载荷为 50.2 KiB，文件检查识别任务与看板。修复 Windows pyenv 的 .bat shim 调用后，经验、总纲、看板及入口同步四项巡检全绿。
10. **[下一步]** 在 Antigravity 侧边栏或全页入口试用卡片墙与功能统计，复核宿主视觉效果。
11. **[状态]** 已完成

## 已改范围

- [.agents/plugins/wanjian-workbench/assets/logo.svg](../../.agents/plugins/wanjian-workbench/assets/logo.svg)
- [.agents/plugins/wanjian-workbench/dist/app.html](../../.agents/plugins/wanjian-workbench/dist/app.html)
- [.agents/plugins/wanjian-workbench/dist/server.cjs](../../.agents/plugins/wanjian-workbench/dist/server.cjs)
- [.agents/plugins/wanjian-workbench/mcp_config.json](../../.agents/plugins/wanjian-workbench/mcp_config.json)
- [.agents/plugins/wanjian-workbench/package-lock.json](../../.agents/plugins/wanjian-workbench/package-lock.json)
- [.agents/plugins/wanjian-workbench/package.json](../../.agents/plugins/wanjian-workbench/package.json)
- [.agents/plugins/wanjian-workbench/plugin.json](../../.agents/plugins/wanjian-workbench/plugin.json)
- [.agents/plugins/wanjian-workbench/scripts/build.mjs](../../.agents/plugins/wanjian-workbench/scripts/build.mjs)
- [.agents/plugins/wanjian-workbench/server/index.mjs](../../.agents/plugins/wanjian-workbench/server/index.mjs)
- [.agents/plugins/wanjian-workbench/server/parsers.mjs](../../.agents/plugins/wanjian-workbench/server/parsers.mjs)
- [.agents/plugins/wanjian-workbench/server/workspace.mjs](../../.agents/plugins/wanjian-workbench/server/workspace.mjs)
- [.agents/plugins/wanjian-workbench/web/app.js](../../.agents/plugins/wanjian-workbench/web/app.js)
- [.agents/plugins/wanjian-workbench/web/icons.js](../../.agents/plugins/wanjian-workbench/web/icons.js)
- [.agents/plugins/wanjian-workbench/web/markdown.js](../../.agents/plugins/wanjian-workbench/web/markdown.js)
- [.agents/plugins/wanjian-workbench/web/styles.css](../../.agents/plugins/wanjian-workbench/web/styles.css)
- [.agents/plugins/wanjian-workbench/web/template.html](../../.agents/plugins/wanjian-workbench/web/template.html)
- [.agents/plugins/wanjian-workbench/web/widgets.js](../../.agents/plugins/wanjian-workbench/web/widgets.js)
- [.gitignore](../../.gitignore)
- [功能/Index.md](../../功能/Index.md)
- [功能/万剑匣工作台/README.md](../../功能/万剑匣工作台/README.md)
- [功能/万剑匣工作台/看板.data.js](../../功能/万剑匣工作台/看板.data.js)
- [功能/看板.data.js](../../功能/看板.data.js)
- [任务记录](process.md)
