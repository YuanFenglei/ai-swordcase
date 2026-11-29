---
name: feature-overview
description: 功能清单、总纲卡片状态或入口变化时维护；校验计数漂移并按功能同步 counts。普通 task 收尾且汇总信息未变时不触发。
---

# 功能总纲

功能总纲由两个载体组成；新增或移除功能须两处一致，普通状态变化仅更新受影响字段：

1. `功能/Index.md`「功能清单」表格：每行 = 功能名 + 一行摘要 + 入口链接。
2. `功能/看板.data.js`：`window.BOARD_DATA = {...}`，功能清单级三栏进度看板数据（`features[]` 每功能一张卡片）。

权威定义见 [功能/Index.md](../../功能/Index.md) 与 [流程.md](../../流程.md#功能进度看板回写)。本 skill 只管维护方式与校验同步。

## 何时使用

- 功能整体状态、汇总计数、关键摘要或入口发生变化时
- 新增或废弃功能目录，需同步清单行与总纲卡片时
- 功能整体栏位变化（`todo` / `doing` / `done` 迁移）时
- 用户提到功能总纲、总纲看板、功能清单时

## 更新方式

按[功能进度看板回写](../../流程.md#功能进度看板回写)确认存在实际变化后：

- **状态/摘要变化**：只修改总纲对应卡片的 `column`、`summary`、`note`；子功能状态以验收事实为准。
- **counts 变化**：运行下方 `--sync <dir或title>` 自动同步计数，不手工抄算；无子看板时按事实维护。
- **新增/移除功能**：保持 `功能/Index.md` 清单行与 `功能/看板.data.js` 卡片入口一致；无子看板时 `board: ""`。

总纲不走子看板引擎；只改数据，不把子功能/bug 条目摊进总纲。

## 卡片字段口径

- `column`：由该功能整体状态定——有 `doing` 条目或正在推进 → `doing`；全部验收完成 → `done`；未启动 → `todo`。
- `horizon`：目标期限，与 `column` 独立；`short`（3 天内）、`medium`（1～2 周内）、`long`（按月计）、`pending`（待定）。仅用户明确指定后才改为前三档。
- `counts`：与 `功能/{dir}/看板.data.js` 的 `progress.todo/doing/done` 三个数组长度一致；无子看板（`board: ""`）时手工维护。
- `summary`：一行结论级状态，不写流水。
- `note`：补充下一步或阻塞；无则留空。
- `dir`：带尾斜杠（如 `"模块名/"`）；`board` 无子看板时为 `""`；`hub` 指功能入口文档或目录。

## 自动化（校验并同步总纲.py）

脚本：`skills/feature-overview/scripts/校验并同步总纲.py`（从工作区根目录运行）：

```powershell
python skills/feature-overview/scripts/校验并同步总纲.py --check
python skills/feature-overview/scripts/校验并同步总纲.py --sync <功能目录或标题>
```

- 改总纲前后各跑一次 `--check`：核对 `counts`、`horizon` 及 `功能/Index.md` 清单与总纲卡片双向一致性；有漂移 `exit 1`，无漂移 `exit 0`。
- `--sync <dir或title>` 只做定向文本替换：仅更新指定卡片的 `counts` 与 `meta.updated`，保留注释和无关格式。
- 脚本不生成 `summary` / `note` 措辞，不改动 `column`。
