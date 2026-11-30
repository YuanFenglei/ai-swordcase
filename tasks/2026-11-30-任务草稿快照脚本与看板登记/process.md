# 任务：任务草稿快照脚本（载体 B）落地与工作台看板登记

1. **归属**：[万剑匣工作台](../../功能/万剑匣工作台/README.md) · 工作区 Harness 工具链
2. **本轮范围**：实现并验证任务草稿脚本，在两级看板登记后续工作。

## 过程记录

1. **[决策-01]** 采用载体 B。代码与文本草稿以 `.patch` 和 `manifest.json` 存在任务的 `_local/drafts/`，临时索引与 `git write-tree` 将树写入私有 `refs/drafts/`。二进制立绘排除在外。
2. **[决策-02]** 分两步交付。先实测脚本并登记看板，再实现工作台草稿分区及 Git `Task:` 提交展示。
3. 交付无第三方依赖的 `task_draft.py`，支持 save、list、show、restore、prune 和 `--json`。根仓库与模板副本的字节一致，帮助入口通过。
4. **[验收]** [独立临时 Git 仓库实测](_local/test_task_draft.py) 覆盖 7 类高风险场景。中文文件名、UTF-8 BOM 和 CRLF 恢复后字节一致。新建与删除文件同时进入补丁与树，回滚移除的新文件转入 `_local/drafts/_trash/`。
5. **[验收]** 连续三轮在草稿和 base 之间切换，恢复前的自动备份可撤销。主分支增加无关提交后仍可无冲突恢复，任务外脏文件及真实暂存区内容保持原状。
6. **[验收]** PNG 与 `_local/` 自动跳过并记入 `skippedFiles`。`git log` 与 `git branch` 保持原状，prune 能清除指定私有引用并按需保留补丁。
7. **[验收]** 根仓库与模板看板均可解析，两级计数一致，工作台 MCP 冒烟通过。第二步已登记为看板待办。
8. **[下一步]** [第二步任务](../2026-11-30-工作台草稿快照分区与Git提交关联/process.md) 接续草稿清单、复制恢复指令和 Git 提交展示。
9. **[状态]** 已完成

## 已改范围

- [工具/task_draft.py](../../工具/task_draft.py)
- [harness-template/工具/task_draft.py](../../harness-template/工具/task_draft.py)
- [功能/万剑匣工作台/看板.data.js](../../功能/万剑匣工作台/看板.data.js)
- [功能/看板.data.js](../../功能/看板.data.js)
- [任务记录](process.md)
