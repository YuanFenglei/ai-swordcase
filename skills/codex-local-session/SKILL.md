---
name: codex-local-session
description: >-
  Use when Antigravity (Gemini 4 Neon / Hydrogen) writes a plan or task to hand off to local
  Codex Desktop (GUI) on Windows, checks or verifies local Codex sessions and workspaces, reads
  back Codex execution status and replies from local history, queues follow-up messages to an
  active Codex thread, or runs explicitly user-authorized codex exec.
---

# 本地 Codex 会话与计划交接（codex-local-session）

Antigravity 与 Codex 共用本地工作区（如当前仓库或 `projects/<项目名>/`）。**优先把计划放在当前共享工作区的任务目录（或默认 `_local/codex-plans/`）**，深链接里只传「工作区相对路径 + 一句预设指令」，极短、直达、不踩 URL 长度限制。细则见 [codex-session-guide.md](references/codex-session-guide.md)。

> 从仓库根目录执行直接用 `python skills/codex-local-session/scripts/codex_session.py ...`；若在其他目录调用，请改为本 `SKILL.md` 同级 `scripts/codex_session.py` 的实际路径。

## 顶部速查（2 种最常用交接 + 3 条铁律）

```powershell
# 1) 计划已在工作区任务目录内（深链接只传相对路径，如 tasks/<任务目录>/plan.md）
python skills/codex-local-session/scripts/codex_session.py handoff `
  --plan-file "tasks/<任务目录>/plan.md"

# 2) 外部计划（如 Artifact 的 implementation_plan.md）自动落盘到工作区任务目录（默认 _local/codex-plans/）
python skills/codex-local-session/scripts/codex_session.py handoff `
  --plan-file "<外部计划文件.md>" --dest-dir "tasks/<任务目录>"
```

1. **新建一律走桌面端**：通过 `codex://threads/new` 预填草稿；无桌面端进程如实反馈，**禁止**擅自改用 `exec`。
2. **工作区严格对齐**：必须是已有目录；不同工作区必须分开建会话；找不到目录先问用户，**禁止**自建。
3. **消息必带头**：脚本自动前置 `【消息头】`（`发送者：Antigravity` / `请托人：用户罗源`，其他助手请托时传 `--requester`）。

## 标准闭环命令

1. **派发新计划（`handoff`）**：
   - `--workspace` 省略时默认取当前工作目录；计划在工作区内时自动转为相对路径，在工作区外时默认自动复制到 `<工作区>/_local/codex-plans/`（可用 `--dest-dir` 指定工作区内任务目录，或 `--keep-external-path` 保留原路径）。
   - `--preset` 可选：`review-then-exec`（默认）、`exec-direct`、`review-only`；可用 `--note` 补充一句短说明。
   - **重要**：深链接只预填草稿，用户点发送前**没有会话 ID**，须按 `next_action` 如实回报「等待用户点击发送」。
2. **核对已开始会话（`verify`）**：
   ```powershell
   python skills/codex-local-session/scripts/codex_session.py verify
   ```
   - 自动读取上次 `handoff` 的工作区与时间戳，确认新会话 ID 并检查 `cwd` 一致性。
3. **闭环回读执行结果（`inspect`）**：
   ```powershell
   python skills/codex-local-session/scripts/codex_session.py inspect
   ```
   - 只读查询 `thread_history_1.sqlite`，返回 `latest_turn_status`（`inProgress` / `completed` / `failed` / `interrupted`）与 Codex 末条回复正文。也可传 `--thread <UUID>` 或 `--last`。
4. **往已有活会话追发（`queue`）**：
   ```powershell
   python skills/codex-local-session/scripts/codex_session.py queue `
     --thread "<UUID>" --plan-file "tasks/<任务目录>/plan_v2.md"
   ```
   - 强制校验会话未归档且 `cwd` 与 `--workspace` 完全一致。

## Antigravity 双模型分工（Gemini 4 Neon + Hydrogen）

- **Gemini 4 Neon（规划 / 评审）**：深查代码并按 [plan-handoff-template.md](references/plan-handoff-template.md) 写出**自包含**计划文件（直接落到共享工作区任务目录）；当 `inspect` 返回阻塞或报错时，结合回复做根因分析与下一轮计划。
- **Hydrogen（执行 / 调度）**：直接运行 1 条 `handoff` / `verify` / `inspect` / `queue` 命令，用 `--plan-file` + `--preset` 传极简相对路径，按 `next_action` 精简回报。

## 特例 `exec` 与严禁事项

- 仅在用户本次明确授权（如「用 exec 发」）时可用：加 `--authorized-by-user` 运行 `exec`，且仅覆盖当批任务。
- **严禁**：修改 `%USERPROFILE%\.codex\config.toml` 或 `settings`；拉起 `app-server daemon`；传 `--dangerously-bypass-approvals-and-sandbox`、`--worktree`、`-c`；擅自提交、推送或发布。
