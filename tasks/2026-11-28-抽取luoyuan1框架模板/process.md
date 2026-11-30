# 任务：抽取 luoyuan1 Harness 框架为独立可复用模板

1. **归属**：无，属工作区通用基础设施。
2. **本轮范围**：从 luoyuan1 抽取可独立复制的 Harness 模板。

## 过程记录

1. **[决策-01]** 初版计划抽取关系图谱。最终范围收敛为功能、任务、经验与 AGENTS.md 入口体系，移除关系图谱文件、引用和校验域，剔除项目私有 Skill。
2. 在 `harness-template/` 整理 36 个文件，覆盖入口、治理规则、功能、经验、代码与资料地图、看板工具和 4 个通用 Skill。新项目可复制目录后改名启用。
3. **[验收]** 经验检索 `--check` 与 `--facets` 均以 0 退出，空库校验零错误。功能总纲检查得到 0 张卡片、0 条漂移。
4. **[验收]** 看板契约检查 0 FAIL，空模板缺少子看板产生 1 条预期警告。C4 渲染脚本的帮助入口以 0 退出。
5. **[验收]** 脱敏扫描无残留，相对链接与标题锚点无断链。入口 AGENTS.md 与 CLAUDE.md 字节一致，已清理模板内的 Python 缓存。
6. **[风险]** 当时未在新项目上演练跨多轮长任务。
7. **[状态]** 已完成

## 已改范围

- [harness-template/.gitignore](../../harness-template/.gitignore)
- [harness-template/AGENTS.md](../../harness-template/AGENTS.md)
- [harness-template/CLAUDE.md](../../harness-template/CLAUDE.md)
- [harness-template/README.md](../../harness-template/README.md)
- [harness-template/index.md](../../harness-template/index.md)
- [harness-template/skills/board-contract/SKILL.md](../../harness-template/skills/board-contract/SKILL.md)
- [harness-template/skills/board-contract/scripts/校验功能数据.py](../../harness-template/skills/board-contract/scripts/校验功能数据.py)
- [harness-template/skills/c4-modeling/SKILL.md](../../harness-template/skills/c4-modeling/SKILL.md)
- [harness-template/skills/c4-modeling/references/behavior-decision-modeling.md](../../harness-template/skills/c4-modeling/references/behavior-decision-modeling.md)
- [harness-template/skills/feature-overview/SKILL.md](../../harness-template/skills/feature-overview/SKILL.md)
- [harness-template/skills/feature-overview/scripts/校验并同步总纲.py](../../harness-template/skills/feature-overview/scripts/校验并同步总纲.py)
- [harness-template/skills/html-deliverable/SKILL.md](../../harness-template/skills/html-deliverable/SKILL.md)
- [harness-template/skills/html-deliverable/examples.md](../../harness-template/skills/html-deliverable/examples.md)
- [harness-template/skills/html-deliverable/recipes.md](../../harness-template/skills/html-deliverable/recipes.md)
- [harness-template/skills/html-deliverable/scripts/render_c4_plantuml.py](../../harness-template/skills/html-deliverable/scripts/render_c4_plantuml.py)
- [harness-template/skills/html-deliverable/templates/功能看板引擎.js](../../harness-template/skills/html-deliverable/templates/功能看板引擎.js)
- [harness-template/skills/html-deliverable/templates/功能看板数据样例.data.js](../../harness-template/skills/html-deliverable/templates/功能看板数据样例.data.js)
- [harness-template/skills/html-deliverable/templates/功能看板模板.html](../../harness-template/skills/html-deliverable/templates/功能看板模板.html)
- [harness-template/skills/index.md](../../harness-template/skills/index.md)
- [harness-template/tasks/README.md](../../harness-template/tasks/README.md)
- [harness-template/代码地图/index.md](../../harness-template/代码地图/index.md)
- [harness-template/功能/ADR/00-ADR模板.md](../../harness-template/功能/ADR/00-ADR模板.md)
- [harness-template/功能/AGENTS.md](../../harness-template/功能/AGENTS.md)
- [harness-template/功能/Index.md](../../harness-template/功能/Index.md)
- [harness-template/功能/看板.data.js](../../harness-template/功能/看板.data.js)
- [harness-template/功能/看板.html](../../harness-template/功能/看板.html)
- [harness-template/工具/board_data.py](../../harness-template/工具/board_data.py)
- [harness-template/流程.md](../../harness-template/流程.md)
- [harness-template/版本控制.md](../../harness-template/版本控制.md)
- [harness-template/经验/index.md](../../harness-template/经验/index.md)
- [harness-template/经验/整理状态.md](../../harness-template/经验/整理状态.md)
- [harness-template/经验/检索/README.md](../../harness-template/经验/检索/README.md)
- [harness-template/经验/检索/search.py](../../harness-template/经验/检索/search.py)
- [harness-template/经验/检索/条目.json](../../harness-template/经验/检索/条目.json)
- [harness-template/规则.md](../../harness-template/规则.md)
- [harness-template/资料地图/index.md](../../harness-template/资料地图/index.md)
- [任务记录](process.md)
