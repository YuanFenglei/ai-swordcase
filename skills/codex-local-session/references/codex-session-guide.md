# 本地 Codex 会话与交接规则参考（可移植版）

本文档用于在 Windows 本机环境下由 Antigravity 调度 Codex 桌面端（GUI），所有程序与数据路径均通过环境变量或 `PATH` 动态解析，不绑定特定用户名或机器目录。

## 三条总原则

1. **新建一律走桌面端**：默认通过 `codex://threads/new` 深链接在 Codex 桌面端预填新会话草稿。**禁止**默认使用 `codex exec`（`exec` 开出的是 CLI 会话），除非用户在当前这批任务中明确授权。某次授权只覆盖当批任务。
2. **工作区必须对上**：工作区必须是已存在的目录；不同工作区必须分开建会话，绝不混用；找不到已有目录时先问用户，**禁止**自己新建工作区或会话目录。
3. **每条消息都要带头**：每一次往 Codex 会话发消息（新建、`queue`、`exec`），都必须先写 `【消息头】`，写明 `发送者：Antigravity` 以及 `请托人：用户罗源`（若由其他助手请托，写该助手名称，不得省略请托人）。

## 决策流：先看要不要新建

1. 已有**同工作区、同主题**的活会话，且用户未要求新开 → 用 `codex queue` 塞入该会话。
2. 需要新开（或用户明确要求开新会话执行新计划）→ 核对工作区存在性 → 确认本机有 Codex 桌面端进程在跑（无进程则如实反馈，**禁止**擅自切 `exec`）→ 走桌面端深链接（除非本批明确授权 `exec`）。

## 本机路径与只读数据源（动态解析）

| 项 | 路径 / 说明 |
| --- | --- |
| CLI 程序 | 优先 `$env:CODEX_EXE`，其次 `%LOCALAPPDATA%\Programs\OpenAI\Codex\bin\codex.exe` 或 `PATH` 中的 `codex.exe` |
| 桌面端进程 | `ChatGPT.exe`（`OpenAI.Codex`）及 `app-server` |
| 配置目录 | 优先 `$env:CODEX_HOME`，默认 `%USERPROFILE%\.codex`（**禁止**修改 `config.toml` 或 `settings`） |
| 会话元数据（只读） | `state_5.sqlite`（`threads.cwd` 常带 `\\?\` 前缀，需剥离）、`session_index.jsonl` |
| 会话轮次与回复（只读） | `thread_history_1.sqlite`（`thread_turns` + `thread_items`） |
| 控制套接字 | `app-server-control.sock`（经常不在；禁止为打通它改配置或拉起 `app-server daemon`） |

工作区列表由脚本所在仓库根目录及 `state_5.sqlite` 的 `project_roots` 动态读取。

## 深链接预填与闭环回读

- `codex://threads/new?path=...&prompt=...` **只预填草稿，不会自动发送**。用户点击发送前没有会话 ID、不能 `queue`；用户不在电脑前时不反复催点发送。
- 编码必须使用 `urllib.parse.quote(val, safe="")`（空格编码为 `%20`，不用 `+`）。
- **共享工作区直传计划**：Antigravity 与 Codex 共用本地工作区。优先将计划落盘到工作区任务目录（如 `tasks/<任务>/plan.md` 或默认 `_local/codex-plans/`），深链接只传极简工作区相对路径 + 一句预设指令，不把大段正文塞进 URL。
- 用户发送后，通过 `verify` 核对真实会话 ID 与工作区，并通过 `inspect` 只读查询 `thread_history_1.sqlite` 获取当前执行状态（`inProgress` / `completed` / `failed` / `interrupted`）与 Codex 末条回复要点。

## `exec` 授权规则（特例）

仅在用户明确说「用 exec 发」等授权语时使用，且仅覆盖当批任务：
- 固定参数：`codex exec --color never -C <工作区> --json --output-last-message <文件> -`
- UTF-8 标准输入带消息头；必带 `-C`（`resume` 同理，否则报 `Not inside a trusted directory`）；两任务两进程不共享工作区。
- **禁止** `--dangerously-bypass-approvals-and-sandbox`、`--worktree`、`-c`；忽略 Canva MCP / unrecognized configuration settings 无害警告；PowerShell 中写 UTF-8 `.py` 文件执行，不用 `python -c`。

## 常见坑速查

| 情况 | 正确做法 |
| --- | --- |
| 深链接预填了，但还没人按发送 | 承认会话还没开始，不把草稿当已开始；用户不在时不反复催点发送 |
| 工作区开错了 | 开前核对路径；两个任务两个会话，各走各的工作区 |
| 未经授权用 `exec` 开了新会话 | 除非本批明确授权，否则一律走桌面端深链接 |
| 复用了无关旧会话 | 明确要求新开时，必须新建 |
| 消息没带头 | 每次发送都加上 `【消息头】`（发送者 + 请托人） |
| `resume` 或 `exec` 忘了 `-C` | 必须带 `-C <工作区>`，否则报不在可信目录 |
| 本机没有 Codex 进程 | 如实反馈，不擅自改用 `exec` |
