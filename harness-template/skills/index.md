# 工作区 Skill 索引

[返回总索引](../index.md)

本索引登记本框架自带的通用功能/看板/建模 Skill。冷启动不加载正文；命中对应触发场景时再点读目标 `SKILL.md`。项目新增自定义 Skill 时追加到下表即可。

| Skill | 触发场景 |
| --- | --- |
| [feature-overview](feature-overview/SKILL.md) | 维护 `功能/Index.md` 功能清单与总纲看板 `功能/看板.data.js`，校验并按功能同步 `counts`。 |
| [html-deliverable](html-deliverable/SKILL.md) | 制作自包含交互式 HTML 交付件，或新建/编辑各功能进度看板 `功能/{功能名}/看板.html` + `看板.data.js` 与 PlantUML 阅读层 SVG。 |
| [board-contract](board-contract/SKILL.md) | 功能看板数据契约校验器：校验各功能 `看板.data.js` 与总纲 `功能/看板.data.js`，改数据后自检报红，只校验不改数据。 |
| [c4-modeling](c4-modeling/SKILL.md) | 任意功能系统的完整建模工作流：C4 静态结构、行为视图与 ADR 决策视图（as-is 逆向与 to-be 新需求并行，Mermaid 为源）。 |
