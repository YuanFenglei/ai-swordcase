# AI 工程协作工作区框架模板

本目录是一套**去个性化、零外部耦合、开箱即用**的 AI 协作工作区 Harness 骨架，聚焦**功能、Task、经验与入口路由**四大核心，不包含任何个人习惯、业务数据或特定仓库绑定。

## 如何启用

1. 复制本目录，将目录名改为你的项目名（例如 `my-project/`）。
2. 用 AI 编码助手（Antigravity / Cursor / Claude Code / Codex 等）直接将该目录作为工作区打开，AI 会自动读取根目录的 [AGENTS.md](AGENTS.md) / [CLAUDE.md](CLAUDE.md) 启用整套框架。
3. （可选）首次使用时按需填写 [AGENTS.md](AGENTS.md) 顶部的「项目锚点」（填完后同步到 [CLAUDE.md](CLAUDE.md)）；如需个人沟通风格或团队规范，可在根目录新增文档并在动作路由登记。

## 内置核心模块

| 目录/文件 | 作用 |
| --- | --- |
| [AGENTS.md](AGENTS.md) / [CLAUDE.md](CLAUDE.md) | 动作路由与硬底线入口（两者保持同步） |
| [index.md](index.md) | 目录分层与全局导航 |
| [规则.md](规则.md) | 任务留痕判定表（免建黑名单 + 动工边界懒建）、Skill 激活、通用验收与检索边界 |
| [流程.md](流程.md) | 经验检索与采纳协议、单文件 `process.md` 留痕、功能先行与阶段收尾、看板回写 |
| [版本控制.md](版本控制.md) | Git/SVN 通用读写安全护栏与凭据红线 |
| [tasks/](tasks/README.md) | 单次执行任务留痕目录（`tasks/{YYYY-MM-DD}-{名称}/process.md` + `_local/`） |
| [功能/](功能/Index.md) | 跨任务功能总纲、ADR 决策门槛、总纲看板与子功能看板 |
| [经验/](经验/index.md) | 分类准入的可复用经验库 + 零依赖多维渐进检索器 `经验/检索/search.py` |
| [代码地图/](代码地图/index.md) / [资料地图/](资料地图/index.md) | 跨任务复用的代码符号入口与资料导航索引 |
| [skills/](skills/index.md) | 框架自带的 4 个功能/看板/建模通用 Skill（`feature-overview`、`html-deliverable`、`board-contract`、`c4-modeling`） |
| `工具/board_data.py` | 共用的零依赖 `window.BOARD_DATA` 解析器 |

## 健康检查命令（在工作区根目录执行，需 Python 3.9+）

```powershell
python 经验/检索/search.py --check
python skills/feature-overview/scripts/校验并同步总纲.py --check
python skills/board-contract/scripts/校验功能数据.py
```
