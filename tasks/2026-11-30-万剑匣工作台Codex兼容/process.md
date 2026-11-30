# 万剑匣工作台 Codex 兼容

1. **归属**：[万剑匣工作台](../../功能/万剑匣工作台/README.md)
2. **本轮范围**：适配 Codex 本地插件，在桌面聊天中验证工作台入口。

## 过程记录

1. **[验收]** 适配前后均运行既有 MCP 冒烟，任务与看板解析成功，四项 Harness 巡检通过。
2. **[验收]** Codex CLI 0.170.0 已启用本地插件。独立 app-server 临时会话列出 7 个工具，入口返回万剑匣仓库快照，可读取 MCP App HTML 和 AGENTS.md。
3. **[验收]** 浏览器模拟 Codex 宿主握手，由实际 Codex 服务供数。点击【打开原文件】后，统一浏览器换行比较，编辑区正文与仓库文件一致。
4. **[纠偏]** 用户指出空白新标签页仍看不到工作台。桌面实测【更多工具和快捷方式】仅列侧边聊天、文件、变更、终端及自定义和重置操作。
5. **[验收]** 在当前桌面聊天调用工作台，点击卡片上的【在标签页中打开应用】，右侧新增并选中【万剑匣工作台】标签页，总览和资产卡片可见。
6. **[下一步]** 客户端升级时分别复核聊天卡片入口与空白新标签页的快捷方式列表。
7. **[状态]** 已完成

## 已改范围

- [.agents/plugins/wanjian-workbench/scripts/install-codex.mjs](../../.agents/plugins/wanjian-workbench/scripts/install-codex.mjs)
- [.agents/plugins/wanjian-workbench/web/app.js](../../.agents/plugins/wanjian-workbench/web/app.js)
- [.agents/plugins/wanjian-workbench/web/widgets.js](../../.agents/plugins/wanjian-workbench/web/widgets.js)
- [.agents/plugins/wanjian-workbench/dist/app.html](../../.agents/plugins/wanjian-workbench/dist/app.html)
- [功能/万剑匣工作台/README.md](../../功能/万剑匣工作台/README.md)
- [knowledge/Antigravity插件挂载与目录迁移实测.md](../../knowledge/Antigravity插件挂载与目录迁移实测.md)
- [.agents/plugins/wanjian-workbench/server/index.mjs](../../.agents/plugins/wanjian-workbench/server/index.mjs)
- [.agents/plugins/wanjian-workbench/dist/server.cjs](../../.agents/plugins/wanjian-workbench/dist/server.cjs)
- [任务记录](process.md)
