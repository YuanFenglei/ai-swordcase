# 任务：Harness 任务记录规范升级与工作台插件适配

1. **归属**：[万剑匣工作台](../../功能/万剑匣工作台/README.md) · [工作区 Harness](../../harness-template/流程.md#任务留痕)
2. **本轮范围**：统一任务格式，同步模板、解析器与工作台详情展示。

## 过程记录

1. **[决策-01]** 拆分旧的拍板与纠偏标签。决策只记用户需求和选择，后缀对齐功能决策 ID，纠偏只记用户对 AI 误解或误操作的指正。根因、验收、风险各用独立标记。
2. **[决策-02]** 状态固定为设计中、进行中、待验收、已阻塞、已完成，状态行只填单一枚举词。
3. **[决策-03]** 第一版保留文首 4–5 行活快照和独立验收章节，把已改文件移至文末，以相对路径链接列出。
4. **[验收]** 第一版单文件构建生成 `app.html` 778.5 KiB、`server.cjs` 1386.2 KiB，本机绝对路径残留为 0。
5. **[验收]** 第一版解析回归覆盖 6 类标签、5 个状态、7 份历史任务的状态校准与已改文件路径归一化，通过。
6. **[验收]** 第一版 MCP 协议端到端冒烟及 Harness 四项巡检通过，涵盖 exp-check、overview-check、board-check、agents-sync。
7. **[决策-04]** 11 月 30 日改用 1–3 行静态头、连续编号的追加记录和末尾已改范围。状态与下一步随正文追加，单条支持串联多个标签。工作台从时间线派生快照并兼容旧记录。
8. 同步根仓库约束、Harness 消融结论、模板流程与任务目录说明。解析器逐个识别连续标签，输出 `tags[]` 与 `kinds[]`，从时间线派生状态、结论、风险和下一步。前端按多标签联合筛选并展示范围和未测边界。
9. **[验收]** 第二版重新打包，`app.html` 为 791.3 KiB，`server.cjs` 为 1393.7 KiB，未发现本机绝对路径。原任务记录注明：追加第四项决策前旧解析回归通过，新增纯追加回归和当轮三项 Harness 巡检通过。
10. **[下一步]** 在 Antigravity 中重新打开工作台，实机复核多标签徽章、联合筛选、追加快照与已改文件跳转。
11. **[状态]** 待验收

## 已改范围

- [AGENTS.md](../../AGENTS.md)
- [knowledge/Harness消融实验结论.md](../../knowledge/Harness消融实验结论.md)
- [harness-template/流程.md](../../harness-template/流程.md)
- [harness-template/tasks/README.md](../../harness-template/tasks/README.md)
- [harness-template/功能/AGENTS.md](../../harness-template/功能/AGENTS.md)
- [.agents/plugins/wanjian-workbench/server/parsers.mjs](../../.agents/plugins/wanjian-workbench/server/parsers.mjs)
- [.agents/plugins/wanjian-workbench/server/workspace.mjs](../../.agents/plugins/wanjian-workbench/server/workspace.mjs)
- [.agents/plugins/wanjian-workbench/web/widgets.js](../../.agents/plugins/wanjian-workbench/web/widgets.js)
- [.agents/plugins/wanjian-workbench/web/app.js](../../.agents/plugins/wanjian-workbench/web/app.js)
- [.agents/plugins/wanjian-workbench/web/styles.css](../../.agents/plugins/wanjian-workbench/web/styles.css)
- [.agents/plugins/wanjian-workbench/dist/app.html](../../.agents/plugins/wanjian-workbench/dist/app.html)
- [.agents/plugins/wanjian-workbench/dist/server.cjs](../../.agents/plugins/wanjian-workbench/dist/server.cjs)
- [任务记录](process.md)
