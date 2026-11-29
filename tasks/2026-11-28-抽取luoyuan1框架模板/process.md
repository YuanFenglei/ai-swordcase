# 任务：抽取 luoyuan1 Harness 框架为独立可复用模板

1. **归属**：无（工作台通用基础设施）
2. **状态**：已完成（36 个文件全部就绪，4 项脚本验收 + 脱敏扫描 + 链接锚点检查全部 0 错误）
3. **当前结论与未测边界**：
    1. 已将 `luoyuan1` 框架去个性化、去业务/公司/图谱耦合后抽入 `harness-template/`，复制改名即可作为独立项目工作区被 AI 启用。
    2. 尚未在实际新建项目中做一次跨多轮长任务的端到端演练。
4. **改动切片**：新建 `harness-template/`（36 个文件，覆盖入口 `AGENTS.md`/`CLAUDE.md`/`README.md`/`index.md`、治理 `规则.md`/`流程.md`/`版本控制.md`、`tasks/`、`功能/`、`经验/`、`代码地图/`、`资料地图/`、`工具/board_data.py` 与 4 个框架通用 Skill）。
5. **下一步**：
    1. 用户按需复制 `harness-template/` 改名为目标项目名即可启用。
    2. 如需微调默认模板字段或补充项目规范再另行迭代。

## 关键拍板与边界

1. **[拍板/纠偏]** 抽取范围收敛：
    1. 初版计划一并抽取 `功能/关系图谱/` 与 `skills/relation-graph/` → 彻底剔除关系图谱/知识图谱相关全部文件、引用与校验域，且非框架本身的私有 Skill 均不包含。
    2. 只保留功能、task、经验与 `AGENTS.md` 入口体系 → 降低新项目工作区复杂度，保持模板轻快自洽。

## 验收结果

1. `python 经验/检索/search.py --check` / `--facets`：exit 0，`checked: 0, errors: []`。
2. `python skills/feature-overview/scripts/校验并同步总纲.py --check`：exit 0，总纲卡片 0 张，漂移 0 条。
3. `python skills/board-contract/scripts/校验功能数据.py`：
    1. exit 0，全绿，0 FAIL。
    2. 初始化无子看板仅 1 条预期 WARN。
4. `python skills/html-deliverable/scripts/render_c4_plantuml.py --help`：exit 0。
5. 全目录与模板卫生检查：
    1. 全目录脱敏扫描与 Markdown 相对路径/标题锚点审计：0 残留、0 断链。
    2. `AGENTS.md` 与 `CLAUDE.md` 字节一致。
    3. 已清理模板内 `__pycache__`。
