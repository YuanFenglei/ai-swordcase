---
name: html-deliverable
description: 制作自包含的交互式 HTML 交付件（可操作演示、探索器、活文档、原理走查），以及管理各功能进度看板 功能/{功能名}/看板.html + 看板.data.js（含结构/行为/决策 PlantUML 阅读层）。短回答或无看板数据变化的普通收尾不触发。
---

# HTML 交付件与功能看板

## 何时使用

- 用户明确要求交付交互式 HTML 页面、可视化报告、探索器或对比页。
- 新建或更新 `功能/{功能名}/` 的进度看板（`看板.html` + `看板.data.js`）。
- C4 / 行为 / 决策建模文档写完 Mermaid 后，需同步功能看板阅读层（PlantUML → SVG）。
- 功能看板是否需要回写以[流程·功能进度看板回写](../../流程.md#功能进度看板回写)为准；无实际变化不触发。

## 交互式 HTML 硬规则

1. **先定单一页面职责**：在「演示 / 探索器 / 活文档 / 原理走查」中选定一种，整页围绕它服务；不能筛选、点选或下钻的纯美化 Markdown 壳视为失败。
2. **数据与渲染分离**：把可读 JSON/文本放在数据块中，由 JS 渲染列表、筛选和下钻，不手写重复 DOM。
3. **完全自包含**：内联 CSS/JS，禁止外部 CDN 与网络请求；页面保持只读。
4. 参考写法见 [recipes.md](recipes.md) 与 [examples.md](examples.md)。

## 功能看板（落盘到功能目录）

1. **固定外壳 + 共用引擎，AI 只编数据**：
    - 渲染逻辑集中在 [功能看板引擎.js](templates/功能看板引擎.js)。
    - 每个功能看板仅两个文件：`看板.html`（固定外壳，建一次后不动）与 `看板.data.js`（`window.BOARD_DATA = {...}`，唯一日常编辑对象；用 `.js` 而非 `.json` 以支持浏览器 `file://` 直接打开）。
2. **新建功能看板**：复制 [功能看板模板.html](templates/功能看板模板.html) 为 `功能/{功能名}/看板.html`（按注释修正两行 `<script src>` 相对路径）；复制 [功能看板数据样例.data.js](templates/功能看板数据样例.data.js) 为同目录 `看板.data.js` 并填写真实数据。
3. **页面布局**：默认页为进度三栏（待办分子功能区与 Bug 区）+ 核心流程图（`#page=flow`）；若存在非空 `c4.pages` / `behavior.pages` / `decision.pages`，则按两级页签分页展示。字段约定见 [recipes.md](recipes.md)。
4. **更新与验收**：达标验收后才移入「已完成」；改完 `看板.data.js` 后运行 [board-contract](../board-contract/SKILL.md) 校验契约，若总纲计数受影响则运行 [feature-overview](../feature-overview/SKILL.md) 的 `--sync`。

## PlantUML 阅读层（可选）

建模源始终是 Markdown 中的 Mermaid（见 [c4-modeling](../c4-modeling/SKILL.md)）。需在功能看板中给人提供阅读层图页时，再用 PlantUML 渲染 SVG：

1. **目录约定**：结构 → `功能/{功能名}/c4-plantuml/`；行为 → `behavior-plantuml/`；决策 → `decision-plantuml/`。没有对应视角时不建空目录。
2. **渲染命令**（需本机 Java；脚本自动检索 `--jar`、`PLANTUML_JAR` 与 VS Code / Cursor 扩展目录中的 `plantuml.jar`）：

```powershell
python skills/html-deliverable/scripts/render_c4_plantuml.py --puml-dir 功能/<功能名>/c4-plantuml --json
python skills/html-deliverable/scripts/render_c4_plantuml.py --puml-dir 功能/<功能名>/behavior-plantuml --json
python skills/html-deliverable/scripts/render_c4_plantuml.py --puml-dir 功能/<功能名>/decision-plantuml --json
```

3. 仅当 `--json` 返回 `ok: true` 且磁盘 `.svg` 真实存在后，才把相对 `看板.html` 的路径写入 `看板.data.js` 的 `pages[].src`；禁止提交空 `src` 或把 SVG 正文塞进数据文件。
