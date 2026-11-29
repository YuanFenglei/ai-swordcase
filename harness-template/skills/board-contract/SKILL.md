---
name: board-contract
description: 功能看板数据契约校验器：校验各功能 看板.data.js 与功能总纲 功能/看板.data.js，写错当场报红不静默。修改任意 看板.data.js 后验收，或用户提到校验看板数据、数据漂移时使用；只校验不改数据。
---

# board-contract（功能看板数据契约校验器）

职责边界：**只校验，不改数据**。框架提供确定性脚本，AI 负责语义填充——本 skill 负责在写错字段或路径漂移时当场报红。

## 用法（从工作区根目录运行）

```powershell
python skills/board-contract/scripts/校验功能数据.py
python skills/board-contract/scripts/校验功能数据.py --only board
python skills/board-contract/scripts/校验功能数据.py --only overview
```

- 输出逐条 `[PASS]/[FAIL]/[WARN]`（带文件路径与字段定位），末尾按域汇总；存在 `FAIL` 时 `exit 1`，全绿 `exit 0`（`WARN` 不算失败）。
- 纯 Python 标准库，无第三方依赖。

## 校验口径

1. **board（各功能看板 `功能/*/看板.data.js`）**：
    - `meta.feature`、`meta.updated`（`YYYY-MM-DD`）必填且非空。
    - `progress.todo/doing/done` 必须为数组；每条 `title` 必填，`kind` 若提供则只能为 `feature|bug`，`task` 若提供则须以 `tasks/` 开头。
    - `arch.edges` 端点须闭合在 `arch.nodes` 的 `id` 集合内；`flows[].steps[].title` 非空。
    - `c4` / `behavior` / `decision` 三段 `pages` 的 `id` 跨段全局唯一，`title` / `src` 必填且 `src` 相对看板目录真实存在，`seeAlso[].href` 禁止 `http:` / `https:` / `javascript:` / `data:` 协议。
2. **overview（总纲看板 `功能/看板.data.js`）**：
    - 委托 `skills/feature-overview/scripts/校验并同步总纲.py --check`，校验 `counts` 一致性、`horizon` 枚举及与 `功能/Index.md` 清单行的双向对应。

## 何时跑

- 修改任意 `功能/*/看板.data.js` 或 `功能/看板.data.js` 后。
- task 阶段收尾回写看板后作为收口自检。
- 报 `FAIL` 时先区分数据漂移与契约演进，禁止为凑绿私自删改校验规则。

## 契约来源

- 功能看板 `BOARD_DATA`：[html-deliverable/recipes.md](../html-deliverable/recipes.md)
- 总纲卡片：[feature-overview/SKILL.md](../feature-overview/SKILL.md)
