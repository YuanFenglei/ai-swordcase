# 任务：工作台【草稿快照】分区与 Git 提交关联联动

1. **归属**：[万剑匣工作台](../../功能/万剑匣工作台/README.md)
2. **本轮范围**：在任务详情展示草稿、补丁差异与关联的 Git 提交。

## 过程记录

1. **[决策-01]** 草稿区提供 `.patch` 差异预览，以及复制恢复、回基线、存档指令的按钮。指令写入剪贴板并挂入原生会话上下文，执行由用户触发。
2. **[决策-02]** 任务详情只读查询 `git log`，按提交说明的 `Task:` 指针或任务目录路径匹配历史，展示短 SHA、时间、标题与 `--shortstat`。
3. **[决策-03]** 根规则与模板约定同步，用户对未提交稿不满意并要求覆写时先保存草稿。获准正式提交时，在提交说明末尾附 `Task: tasks/{目录名}`。
4. 工作台完成草稿分区、统一补丁高亮预览和 Git 提交展示。子看板与功能总纲均登记该项已完成，宿主界面尚待复核。
5. **[根因]** `to_posix` 使用 `lstrip("./")`，将 `.agents/` 裁成 `agents/`，导致显式指定源码时补丁为空。根仓库和模板均改为仅剥离完整 `./` 前缀与前导 `/`，并补入点目录断言。
6. **[根因]** 本机 Windows Node 24 直接调用 `execFileSync('git', …)` 返回 `ENOENT`，提交列表静默为空。`resolveGitBinary()` 从 PATH 定位可执行文件后恢复了 Git 历史查询。
7. **[验收]** 单文件构建得到 `app.html` 790.6 KiB 与 `server.cjs` 1391.0 KiB，本机绝对路径残留为 0。
8. **[验收]** [端到端验证](_local/verify_step2.mjs) 为任务生成真实 r01，包含 5 个 `.agents/` 文件，补丁约 359.7 KiB。文件检查返回 `draftsInfo`，预览识别为 `diff` / `PATCH`。浮窗任务关联到 `1779d89`、`aef347a` 两次提交，两级看板计数均为待办 2、进行中 0、完成 8。
9. **[验收]** [草稿回归](../2026-11-30-任务草稿快照脚本与看板登记/_local/test_task_draft.py) 覆盖 7 类场景及点目录用例。[MCP 冒烟](../2026-11-29-万剑匣工作台插件/_local/smoke_mcp.mjs) 与 Harness 四项巡检通过。
10. **[下一步]** 在 Antigravity 重开工作台，复核 r01 草稿卡片、补丁着色和历史任务的 Git 提交区。
11. **[状态]** 待验收

## 已改范围

- [.agents/plugins/wanjian-workbench/server/parsers.mjs](../../.agents/plugins/wanjian-workbench/server/parsers.mjs)
- [.agents/plugins/wanjian-workbench/server/workspace.mjs](../../.agents/plugins/wanjian-workbench/server/workspace.mjs)
- [.agents/plugins/wanjian-workbench/web/widgets.js](../../.agents/plugins/wanjian-workbench/web/widgets.js)
- [.agents/plugins/wanjian-workbench/web/app.js](../../.agents/plugins/wanjian-workbench/web/app.js)
- [.agents/plugins/wanjian-workbench/web/styles.css](../../.agents/plugins/wanjian-workbench/web/styles.css)
- [.agents/plugins/wanjian-workbench/dist/app.html](../../.agents/plugins/wanjian-workbench/dist/app.html)
- [.agents/plugins/wanjian-workbench/dist/server.cjs](../../.agents/plugins/wanjian-workbench/dist/server.cjs)
- [工具/task_draft.py](../../工具/task_draft.py)
- [harness-template/工具/task_draft.py](../../harness-template/工具/task_draft.py)
- [AGENTS.md](../../AGENTS.md)
- [harness-template/版本控制.md](../../harness-template/版本控制.md)
- [功能/万剑匣工作台/看板.data.js](../../功能/万剑匣工作台/看板.data.js)
- [功能/看板.data.js](../../功能/看板.data.js)
- [任务记录](process.md)
