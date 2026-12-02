#!/usr/bin/env python3
"""Helper CLI for Antigravity (Gemini 4 Neon + Hydrogen) to inspect local Codex
Desktop/CLI state, hand off plans via codex://threads/new, verify started threads,
read back execution status/replies from thread_history_1.sqlite, queue follow-ups,
and run explicitly authorized codex exec.
"""

from __future__ import annotations

import argparse
from datetime import datetime
import json
import os
from pathlib import Path
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
import urllib.parse


def find_codex_exe() -> Path:
    """Locate codex.exe dynamically via env, %LOCALAPPDATA%, or PATH."""
    env_exe = (os.environ.get("CODEX_EXE") or "").strip()
    if env_exe:
        return Path(env_exe)
    local_app = Path(os.environ.get("LOCALAPPDATA") or (Path.home() / "AppData" / "Local"))
    default_exe = local_app / "Programs" / "OpenAI" / "Codex" / "bin" / "codex.exe"
    if default_exe.is_file():
        return default_exe
    found = shutil.which("codex.exe") or shutil.which("codex")
    if found:
        return Path(found)
    return default_exe


CODEX_EXE = find_codex_exe()
CODEX_HOME = Path(os.environ.get("CODEX_HOME") or (Path.home() / ".codex"))
STATE_DB = CODEX_HOME / "state_5.sqlite"
HISTORY_DB = CODEX_HOME / "thread_history_1.sqlite"
SESSION_INDEX = CODEX_HOME / "session_index.jsonl"
HANDOFF_STATE_FILE = Path(tempfile.gettempdir()) / "antigravity_codex_last_handoff.json"

DEFAULT_SENDER = "Antigravity"
DEFAULT_REQUESTER = "用户罗源"
DEFAULT_MAX_URL_LEN = 2000

PRESET_INSTRUCTIONS: dict[str, str] = {
    "review-then-exec": "先读计划，有疑问或阻塞先提出，确认后按计划执行至验收完成。",
    "exec-direct": "按计划逐步执行至验收完成。",
    "review-only": "先只评审计划并指出风险或遗漏，暂不改代码。",
}

KNOWN_WORKSPACES: list[dict[str, str]] = []


def _configure_stdio() -> None:
    for stream_name in ("stdout", "stderr"):
        stream = getattr(sys, stream_name, None)
        if stream is not None and hasattr(stream, "reconfigure"):
            try:
                stream.reconfigure(encoding="utf-8", errors="replace")
            except Exception:
                pass


def normalize_path(raw: str) -> str:
    """Strip Windows \\\\?\\ prefix and normalize drive/path separators."""
    s = (raw or "").strip()
    if s.startswith("\\\\?\\"):
        s = s[4:]
    if not s:
        return ""
    return os.path.normpath(os.path.abspath(s))


def path_key(raw: str) -> str:
    """Case-insensitive canonical comparison key for Windows paths."""
    norm = normalize_path(raw).rstrip("\\/")
    return norm.lower()


def resolve_workspace_arg(raw_workspace: str | None) -> str:
    """Resolve explicit workspace or fall back to current working directory."""
    return normalize_path(raw_workspace or os.getcwd())


def open_sqlite_ro(db_path: Path) -> sqlite3.Connection | None:
    """Open a Codex SQLite DB strictly in read-only URI mode."""
    if not db_path.is_file():
        return None
    uri = f"file:{db_path.as_posix()}?mode=ro"
    conn = sqlite3.connect(uri, uri=True, timeout=3.0)
    conn.row_factory = sqlite3.Row
    return conn


def open_state_db_ro() -> sqlite3.Connection | None:
    return open_sqlite_ro(STATE_DB)


def open_history_db_ro() -> sqlite3.Connection | None:
    return open_sqlite_ro(HISTORY_DB)


def load_handoff_state() -> dict[str, object]:
    """Load last handoff metadata from %TEMP% (returns {} if missing/invalid)."""
    if not HANDOFF_STATE_FILE.is_file():
        return {}
    try:
        data = json.loads(HANDOFF_STATE_FILE.read_text(encoding="utf-8", errors="replace"))
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def save_handoff_state(state: dict[str, object]) -> None:
    """Persist last handoff metadata to %TEMP% without touching any repo."""
    try:
        HANDOFF_STATE_FILE.write_text(
            json.dumps(state, ensure_ascii=False, indent=2),
            encoding="utf-8",
            newline="\n",
        )
    except OSError:
        pass


def load_session_index() -> dict[str, dict[str, str]]:
    """Load session_index.jsonl keyed by thread id."""
    result: dict[str, dict[str, str]] = {}
    if not SESSION_INDEX.is_file():
        return result
    try:
        with SESSION_INDEX.open("r", encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                try:
                    obj = json.loads(line)
                except json.JSONDecodeError:
                    continue
                tid = obj.get("id")
                if tid:
                    result[tid] = {
                        "thread_name": str(obj.get("thread_name") or ""),
                        "updated_at": str(obj.get("updated_at") or ""),
                    }
    except OSError:
        return result
    return result


def detect_codex_processes() -> dict[str, object]:
    """Inspect running ChatGPT/Codex desktop and CLI processes via PowerShell."""
    ps_cmd = (
        "$procs = @(Get-Process -ErrorAction SilentlyContinue | "
        "Where-Object { $_.ProcessName -match '^(ChatGPT|Codex|codex)$' } | "
        "Select-Object ProcessName, Id, Path); "
        "$procs | ConvertTo-Json -Compress"
    )
    desktop_pids: list[int] = []
    cli_pids: list[int] = []
    desktop_paths: list[str] = []
    probe_error: str | None = None

    try:
        proc = subprocess.run(
            ["powershell", "-NoProfile", "-Command", ps_cmd],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=8,
        )
        raw = (proc.stdout or "").strip()
        if raw:
            parsed = json.loads(raw)
            items = parsed if isinstance(parsed, list) else [parsed]
            for item in items:
                if not isinstance(item, dict):
                    continue
                pname = str(item.get("ProcessName") or "")
                pid = item.get("Id")
                ppath = str(item.get("Path") or "")
                if not isinstance(pid, int):
                    continue
                if pname.lower() == "chatgpt":
                    if not ppath or "openai.codex" in ppath.lower() or "chatgpt" in ppath.lower():
                        desktop_pids.append(pid)
                        if ppath and ppath not in desktop_paths:
                            desktop_paths.append(ppath)
                elif pname.lower() == "codex":
                    if "windowsapps" in ppath.lower():
                        desktop_pids.append(pid)
                        if ppath and ppath not in desktop_paths:
                            desktop_paths.append(ppath)
                    else:
                        cli_pids.append(pid)
    except Exception as exc:
        probe_error = str(exc)

    return {
        "desktop_running": len(desktop_pids) > 0,
        "desktop_pids": desktop_pids,
        "desktop_paths": desktop_paths,
        "cli_pids": cli_pids,
        "codex_exe_exists": CODEX_EXE.is_file(),
        "codex_exe": str(CODEX_EXE),
        "probe_error": probe_error,
    }


def _detect_skill_repo_root() -> str | None:
    """Detect enclosing workspace root if script sits in <repo>/skills/codex-local-session/scripts/."""
    try:
        # parents[0]=scripts, [1]=codex-local-session, [2]=skills, [3]=<repo>
        candidate = Path(__file__).resolve().parents[3]
    except IndexError:
        return None
    norm = normalize_path(str(candidate))
    low = norm.lower().replace("/", "\\")
    if "\\.gemini\\config" in low or not os.path.isdir(norm):
        return None
    return norm


def get_known_workspaces() -> list[dict[str, object]]:
    """Merge skill repo root and defaults with Codex state_5.sqlite project_roots."""
    merged: dict[str, dict[str, object]] = {}

    repo_root = _detect_skill_repo_root()
    if repo_root:
        k = path_key(repo_root)
        merged[k] = {
            "name": Path(repo_root).name,
            "path": repo_root,
            "source": "skill_repo_root",
            "exists_on_disk": True,
        }

    for item in KNOWN_WORKSPACES:
        norm = normalize_path(item["path"])
        k = path_key(norm)
        merged[k] = {
            "name": item["name"],
            "path": norm,
            "source": "guide_default",
            "exists_on_disk": os.path.isdir(norm),
        }

    conn = open_state_db_ro()
    if conn is not None:
        try:
            rows = conn.execute(
                """
                SELECT p.name AS project_name, r.path AS root_path
                FROM project_roots r
                LEFT JOIN projects p ON p.id = r.project_id
                ORDER BY p.position ASC, r.position ASC
                """
            ).fetchall()
            for row in rows:
                norm = normalize_path(row["root_path"] or "")
                if not norm:
                    continue
                k = path_key(norm)
                if k in merged:
                    merged[k]["source"] = "guide+sqlite"
                else:
                    merged[k] = {
                        "name": str(row["project_name"] or Path(norm).name),
                        "path": norm,
                        "source": "sqlite_project_roots",
                        "exists_on_disk": os.path.isdir(norm),
                    }
        except sqlite3.Error:
            pass
        finally:
            conn.close()

    return list(merged.values())


def is_known_workspace(workspace_norm: str) -> bool:
    """Check if workspace matches known project_roots, guide defaults, or thread history."""
    target_k = path_key(workspace_norm)
    for item in get_known_workspaces():
        if path_key(str(item["path"])) == target_k:
            return True
    conn = open_state_db_ro()
    if conn is not None:
        try:
            rows = conn.execute("SELECT DISTINCT cwd FROM threads WHERE cwd IS NOT NULL").fetchall()
            for row in rows:
                if path_key(str(row["cwd"])) == target_k:
                    return True
        except sqlite3.Error:
            pass
        finally:
            conn.close()
    return False


def ensure_message_header(body: str, sender: str, requester: str) -> str:
    """Prepend or validate the mandatory 【消息头】 block."""
    sender_clean = (sender or "").strip()
    requester_clean = (requester or "").strip()
    if not sender_clean or not requester_clean:
        raise ValueError("消息头必须同时包含非空的发送者与请托人。")

    text = (body or "").replace("\r\n", "\n").replace("\r", "\n").strip()
    if not text:
        raise ValueError("任务正文不能为空。")

    if text.startswith("【消息头】"):
        head_lines = "\n".join(text.splitlines()[:6])
        if "发送者：" not in head_lines or "请托人：" not in head_lines:
            raise ValueError("已有【消息头】缺少「发送者：」或「请托人：」字段。")
        return text

    return f"【消息头】\n发送者：{sender_clean}\n请托人：{requester_clean}\n\n{text}"


def build_deeplink(workspace_norm: str, full_message: str) -> str:
    """Build codex://threads/new URL using strict percent-encoding (%20 for spaces)."""
    enc_path = urllib.parse.quote(workspace_norm, safe="")
    enc_prompt = urllib.parse.quote(full_message, safe="")
    return f"codex://threads/new?path={enc_path}&prompt={enc_prompt}"


def format_ts(epoch_val: int | None) -> str:
    if not epoch_val:
        return "-"
    try:
        return datetime.fromtimestamp(int(epoch_val)).strftime("%Y-%m-%d %H:%M:%S")
    except Exception:
        return str(epoch_val)


def truncate_text(text: str, max_chars: int) -> str:
    s = (text or "").strip()
    if max_chars > 0 and len(s) > max_chars:
        return s[:max_chars] + "\n... (truncated)"
    return s


def query_threads(
    workspace: str | None = None,
    query: str | None = None,
    limit: int = 10,
    since_epoch: int | None = None,
    include_archived: bool = False,
) -> list[dict[str, object]]:
    """Query Codex threads from state_5.sqlite (ro) enriched with session_index.jsonl."""
    conn = open_state_db_ro()
    if conn is None:
        return []

    idx_map = load_session_index()
    target_key = path_key(workspace) if workspace else None
    q_lower = (query or "").strip().lower()

    results: list[dict[str, object]] = []
    try:
        sql = (
            "SELECT id, title, cwd, updated_at, created_at, archived, source, name, rollout_path "
            "FROM threads WHERE 1=1 "
        )
        params: list[object] = []
        if not include_archived:
            sql += "AND COALESCE(archived, 0) = 0 "
        if since_epoch is not None:
            sql += "AND COALESCE(updated_at, 0) >= ? "
            params.append(int(since_epoch))
        sql += "ORDER BY updated_at DESC LIMIT ?"
        fetch_limit = max(limit * 10, 100) if (target_key or q_lower) else limit
        params.append(fetch_limit)

        rows = conn.execute(sql, params).fetchall()
        for row in rows:
            tid = str(row["id"] or "")
            cwd_norm = normalize_path(str(row["cwd"] or ""))
            if target_key and path_key(cwd_norm) != target_key:
                continue

            idx_info = idx_map.get(tid, {})
            thread_name = idx_info.get("thread_name") or str(row["name"] or "")
            title = str(row["title"] or "")
            if q_lower:
                haystack = f"{tid}\n{thread_name}\n{title}\n{cwd_norm}".lower()
                if q_lower not in haystack:
                    continue

            results.append(
                {
                    "id": tid,
                    "thread_name": thread_name,
                    "title_preview": title.replace("\n", " ")[:120],
                    "cwd": cwd_norm,
                    "updated_at": int(row["updated_at"] or 0),
                    "updated_at_str": format_ts(row["updated_at"]),
                    "archived": bool(row["archived"]),
                    "source": str(row["source"] or ""),
                    "rollout_path": str(row["rollout_path"] or ""),
                }
            )
            if len(results) >= limit:
                break
    finally:
        conn.close()

    return results


def find_thread_by_id(thread_id: str) -> dict[str, object] | None:
    conn = open_state_db_ro()
    if conn is None:
        return None
    idx_map = load_session_index()
    try:
        row = conn.execute(
            "SELECT id, title, cwd, updated_at, archived, name, rollout_path, source FROM threads WHERE id = ?",
            (thread_id,),
        ).fetchone()
        if row is None:
            return None
        tid = str(row["id"])
        idx_info = idx_map.get(tid, {})
        return {
            "id": tid,
            "thread_name": idx_info.get("thread_name") or str(row["name"] or ""),
            "title_preview": str(row["title"] or "").replace("\n", " ")[:120],
            "cwd": normalize_path(str(row["cwd"] or "")),
            "updated_at": int(row["updated_at"] or 0),
            "updated_at_str": format_ts(row["updated_at"]),
            "archived": bool(row["archived"]),
            "source": str(row["source"] or ""),
            "rollout_path": str(row["rollout_path"] or ""),
        }
    finally:
        conn.close()


def get_thread_turns_summary(
    thread_id: str, max_turns: int = 3, max_chars: int = 2000
) -> dict[str, object]:
    """Read turn statuses and final agent replies from thread_history_1.sqlite (ro)."""
    empty: dict[str, object] = {
        "history_db_available": False,
        "turn_count": 0,
        "latest_turn_status": "unknown",
        "latest_duration_ms": None,
        "latest_error": None,
        "latest_agent_message": "",
        "recent_turns": [],
    }
    conn = open_history_db_ro()
    if conn is None:
        return empty

    try:
        count_row = conn.execute(
            "SELECT COUNT(*) AS cnt FROM thread_turns WHERE thread_id = ?",
            (thread_id,),
        ).fetchone()
        turn_count = int(count_row["cnt"]) if count_row else 0

        rows = conn.execute(
            """
            SELECT t.turn_id, t.status, t.error_json, t.started_at, t.completed_at,
                   t.duration_ms, t.final_agent_item_id, i.item_json
            FROM thread_turns t
            LEFT JOIN thread_items i
              ON i.thread_id = t.thread_id AND i.item_id = t.final_agent_item_id
            WHERE t.thread_id = ?
            ORDER BY COALESCE(t.completed_at, t.started_at) DESC, t.rollout_ordinal DESC
            LIMIT ?
            """,
            (thread_id, max(1, max_turns)),
        ).fetchall()

        recent_turns: list[dict[str, object]] = []
        for row in rows:
            agent_text = ""
            raw_item = row["item_json"]
            if raw_item:
                try:
                    parsed_item = json.loads(raw_item)
                    if isinstance(parsed_item, dict):
                        agent_text = str(parsed_item.get("text") or "")
                except Exception:
                    pass

            err_obj = None
            if row["error_json"]:
                try:
                    err_obj = json.loads(row["error_json"])
                except Exception:
                    err_obj = str(row["error_json"])

            recent_turns.append(
                {
                    "turn_id": str(row["turn_id"] or ""),
                    "status": str(row["status"] or "unknown"),
                    "started_at_str": format_ts(row["started_at"]),
                    "completed_at_str": format_ts(row["completed_at"]),
                    "duration_ms": row["duration_ms"],
                    "error": err_obj,
                    "agent_message": truncate_text(agent_text, max_chars),
                }
            )

        latest = recent_turns[0] if recent_turns else {}
        return {
            "history_db_available": True,
            "turn_count": turn_count,
            "latest_turn_status": latest.get("status", "unknown"),
            "latest_duration_ms": latest.get("duration_ms"),
            "latest_error": latest.get("error"),
            "latest_agent_message": latest.get("agent_message", ""),
            "recent_turns": recent_turns,
        }
    except sqlite3.Error:
        return empty
    finally:
        conn.close()


def sanitize_slug(name: str) -> str:
    cleaned = re.sub(r"[^0-9A-Za-z\u4e00-\u9fff_-]+", "_", name).strip("_")
    return cleaned[:40] or "plan"


def is_within_workspace(file_path: Path, workspace_norm: str) -> bool:
    """Return True if file_path resides inside workspace_norm (cross-drive safe)."""
    try:
        file_k = path_key(str(file_path))
        ws_k = path_key(workspace_norm)
        return os.path.commonpath([file_k, ws_k]) == ws_k
    except ValueError:
        return False


def to_workspace_display_path(file_path: Path, workspace_norm: str) -> str:
    """Use concise workspace-relative POSIX path when inside shared workspace."""
    if is_within_workspace(file_path, workspace_norm):
        rel = os.path.relpath(normalize_path(str(file_path)), workspace_norm)
        return Path(rel).as_posix()
    return normalize_path(str(file_path))


def resolve_dest_dir(workspace_norm: str, dest_dir_arg: str | None) -> Path:
    """Resolve staging directory inside workspace_norm; reject paths outside it."""
    if dest_dir_arg and dest_dir_arg.strip():
        raw = Path(dest_dir_arg.strip())
        candidate = Path(normalize_path(str(raw if raw.is_absolute() else Path(workspace_norm) / raw)))
        if not is_within_workspace(candidate, workspace_norm):
            raise ValueError(f"--dest-dir 必须位于目标工作区 {workspace_norm} 内，收到：{candidate}")
        return candidate
    return Path(workspace_norm) / "_local" / "codex-plans"


def resolve_plan_source(plan_arg: str, workspace_norm: str | None) -> Path:
    """Resolve --plan-file against CWD first, then fall back to workspace_norm."""
    raw = Path(plan_arg.strip())
    if raw.is_absolute():
        return Path(normalize_path(str(raw)))
    cwd_candidate = Path(normalize_path(str(raw)))
    if cwd_candidate.is_file():
        return cwd_candidate
    if workspace_norm:
        ws_candidate = Path(normalize_path(str(Path(workspace_norm) / raw)))
        if ws_candidate.is_file():
            return ws_candidate
    return cwd_candidate


def write_local_file(workspace_norm: str, filename: str, content: str, subdir: str = "_local") -> Path:
    local_dir = Path(workspace_norm) / subdir
    local_dir.mkdir(parents=True, exist_ok=True)
    target = local_dir / filename
    target.write_text(content, encoding="utf-8", newline="\n")
    return target


def resolve_task_body(
    args: argparse.Namespace, workspace_norm: str | None = None
) -> tuple[str, str | None, str | None, bool]:
    """Build task body from --plan-file / --prompt / --prompt-file / --message / --message-file.

    Returns (body, plan_abs_path, plan_display_path, staged_into_workspace).
    """
    if getattr(args, "plan_file", None):
        plan_path = resolve_plan_source(args.plan_file, workspace_norm)
        if not plan_path.is_file():
            raise FileNotFoundError(f"计划文件不存在：{plan_path}")
        if not workspace_norm:
            raise ValueError("使用 --plan-file 时必须提供有效工作区。")

        in_ws = is_within_workspace(plan_path, workspace_norm)
        dest_dir_arg = getattr(args, "dest_dir", None)
        force_copy = bool(getattr(args, "copy_plan_to_local", False))
        keep_external = bool(getattr(args, "keep_external_path", False))
        should_stage = bool(dest_dir_arg) or force_copy or (not in_ws and not keep_external)

        staged = False
        if should_stage:
            dest_dir = resolve_dest_dir(workspace_norm, dest_dir_arg)
            stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
            slug = sanitize_slug(plan_path.stem)
            target = dest_dir / f"{stamp}_{slug}.md"
            if not getattr(args, "dry_run", False):
                dest_dir.mkdir(parents=True, exist_ok=True)
                target.write_text(
                    plan_path.read_text(encoding="utf-8", errors="replace"),
                    encoding="utf-8",
                    newline="\n",
                )
            plan_path = target
            staged = True

        plan_abs_path = str(plan_path)
        display_path = to_workspace_display_path(plan_path, workspace_norm)

        preset_key = getattr(args, "preset", None) or "review-then-exec"
        instruction = (
            getattr(args, "instruction", None)
            or PRESET_INSTRUCTIONS.get(preset_key, PRESET_INSTRUCTIONS["review-then-exec"])
        ).strip()
        body = f"计划：{display_path}\n{instruction}"
        extra = getattr(args, "note", None) or getattr(args, "prompt", None) or getattr(args, "message", None)
        if extra and extra.strip():
            body = f"{body}\n补充：{extra.strip()}"
        return body, plan_abs_path, display_path, staged

    file_arg = getattr(args, "prompt_file", None) or getattr(args, "message_file", None)
    if file_arg:
        fpath = Path(normalize_path(file_arg))
        if not fpath.is_file():
            raise FileNotFoundError(f"输入文件不存在：{fpath}")
        return fpath.read_text(encoding="utf-8", errors="replace"), None, None, False

    text_arg = getattr(args, "prompt", None) or getattr(args, "message", None)
    if text_arg and text_arg.strip():
        return text_arg.strip(), None, None, False

    raise ValueError("必须提供任务内容（--plan-file、--prompt/--message 或对应文件参数）。")


def print_output(payload: dict[str, object], as_json: bool) -> None:
    if as_json:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return
    for key, val in payload.items():
        if isinstance(val, (list, dict)):
            print(f"{key}:")
            print(json.dumps(val, ensure_ascii=False, indent=2))
        else:
            print(f"{key}: {val}")


def cmd_status(args: argparse.Namespace) -> int:
    proc_info = detect_codex_processes()
    workspaces = get_known_workspaces()
    cwd_norm = normalize_path(os.getcwd())
    last_state = load_handoff_state()
    payload: dict[str, object] = {
        "status": "ok",
        "current_cwd": cwd_norm,
        "current_cwd_known": is_known_workspace(cwd_norm),
        **proc_info,
        "codex_home": str(CODEX_HOME),
        "state_db_exists": STATE_DB.is_file(),
        "history_db_exists": HISTORY_DB.is_file(),
        "session_index_exists": SESSION_INDEX.is_file(),
        "last_handoff": last_state or None,
        "known_workspaces": workspaces,
    }
    if args.json:
        print_output(payload, True)
        return 0

    print("=== 本地 Codex 状态 ===")
    print(f"当前工作目录: {cwd_norm} (已登记: {payload['current_cwd_known']})")
    print(f"桌面端运行中: {proc_info['desktop_running']} (PIDs: {proc_info['desktop_pids']})")
    print(f"CLI 进程 PIDs: {proc_info['cli_pids']}")
    print(f"codex.exe 存在: {proc_info['codex_exe_exists']} ({CODEX_EXE})")
    print(
        f"state_5.sqlite: {STATE_DB.is_file()} | thread_history_1.sqlite: {HISTORY_DB.is_file()} "
        f"| session_index.jsonl: {SESSION_INDEX.is_file()}"
    )
    if last_state:
        print(
            f"最近交接记录: workspace={last_state.get('workspace')} | "
            f"thread_id={last_state.get('thread_id')} | before_epoch={last_state.get('before_epoch')}"
        )
    if proc_info["probe_error"]:
        print(f"进程探测告警: {proc_info['probe_error']}")
    print("\n=== 已知工作区 ===")
    for ws in workspaces:
        mark = "OK" if ws["exists_on_disk"] else "MISSING"
        print(f"- [{mark}] {ws['path']}  ({ws['name']} / {ws['source']})")
    return 0


def cmd_list(args: argparse.Namespace) -> int:
    ws_norm = normalize_path(args.workspace) if args.workspace else None
    rows = query_threads(
        workspace=ws_norm,
        query=args.query,
        limit=args.limit,
        since_epoch=args.since_epoch,
        include_archived=args.include_archived,
    )
    if args.json:
        print_output({"status": "ok", "count": len(rows), "threads": rows}, True)
        return 0

    print(f"=== Codex 会话列表 (共 {len(rows)} 条) ===")
    for r in rows:
        name_or_title = r["thread_name"] or r["title_preview"]
        print(f"- {r['id']} | {r['updated_at_str']} | {r['cwd']} | {name_or_title}")
    return 0


def cmd_handoff(args: argparse.Namespace) -> int:
    ws_norm = resolve_workspace_arg(args.workspace)
    if not ws_norm or not os.path.isdir(ws_norm):
        print(
            f"ERROR: 工作区目录不存在：{ws_norm or args.workspace}。"
            "按规则禁止自建工作区或会话目录，请先向用户核对正确路径。",
            file=sys.stderr,
        )
        return 2

    proc_info = detect_codex_processes()
    if not args.dry_run and not proc_info["desktop_running"]:
        print(
            "ERROR: 本机未检测到运行中的 Codex 桌面端进程（ChatGPT.exe / Codex）。"
            "按规则必须如实反馈，禁止擅自改用 codex exec。",
            file=sys.stderr,
        )
        return 3

    warnings: list[str] = []
    if not is_known_workspace(ws_norm):
        warnings.append(f"提示：工作区 {ws_norm} 存在，但尚未出现在 Codex 历史 project_roots/threads 中，请确认未选错目录。")
    if not proc_info["desktop_running"]:
        warnings.append("提示：当前未检测到运行中的 Codex 桌面端进程（dry-run 仅生成预览）。")

    try:
        body, plan_file_used, plan_display_path, plan_staged = resolve_task_body(args, ws_norm)
        full_msg = ensure_message_header(body, args.sender, args.requester)
    except (ValueError, FileNotFoundError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2

    deep_link = build_deeplink(ws_norm, full_msg)
    spilled_file: str | None = None

    if len(deep_link) > args.max_url_len:
        if not args.auto_spill:
            print(
                f"ERROR: 深链接编码后长度为 {len(deep_link)}，超过上限 {args.max_url_len}。"
                "请改用 --plan-file 引用共享工作区内的计划文件，或追加 --auto-spill 自动落盘到工作区 _local/codex-plans/。",
                file=sys.stderr,
            )
            return 4
        if args.dry_run:
            spilled_path = Path(ws_norm) / "_local" / "codex-plans" / "task_dry_run.md"
            spilled_file = str(spilled_path)
            plan_display_path = to_workspace_display_path(spilled_path, ws_norm)
            plan_staged = True
        else:
            stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
            spilled_path = write_local_file(
                ws_norm, f"task_{stamp}.md", body, subdir=str(Path("_local") / "codex-plans")
            )
            spilled_file = str(spilled_path)
            plan_display_path = to_workspace_display_path(spilled_path, ws_norm)
            plan_staged = True
        compact_body = f"计划：{plan_display_path}\n{PRESET_INSTRUCTIONS['review-then-exec']}"
        full_msg = ensure_message_header(compact_body, args.sender, args.requester)
        deep_link = build_deeplink(ws_norm, full_msg)

    recent_same_ws = [
        {
            "id": r["id"],
            "thread_name": r["thread_name"] or r["title_preview"],
            "updated_at_str": r["updated_at_str"],
        }
        for r in query_threads(workspace=ws_norm, limit=3)
    ]

    before_epoch = int(time.time())
    if not args.dry_run:
        try:
            os.startfile(deep_link)
        except OSError as exc:
            print(f"ERROR: 打开深链接失败：{exc}", file=sys.stderr)
            return 5
        save_handoff_state(
            {
                "workspace": ws_norm,
                "plan_file": plan_file_used or spilled_file,
                "before_epoch": before_epoch,
                "preset": getattr(args, "preset", "review-then-exec"),
                "sender": args.sender,
                "requester": args.requester,
                "thread_id": None,
                "created_at": datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
            }
        )

    verify_cmd = f'python "{Path(__file__).resolve()}" verify'
    payload: dict[str, object] = {
        "status": "dry_run" if args.dry_run else "waiting_user_send",
        "next_action": "dry_run_ok" if args.dry_run else "report_draft_ready_wait_user_send",
        "session_id": None,
        "workspace": ws_norm,
        "workspace_verified": True,
        "preset": getattr(args, "preset", "review-then-exec"),
        "plan_file": plan_file_used or spilled_file,
        "plan_display_path": plan_display_path,
        "plan_staged_into_workspace": plan_staged,
        "url_length": len(deep_link),
        "before_epoch": before_epoch,
        "recent_same_workspace_threads": recent_same_ws,
        "warnings": warnings,
        "message_preview": full_msg,
        "deep_link": deep_link if args.dry_run else "(launched via codex://threads/new)",
        "verify_cmd": verify_cmd,
    }
    print_output(payload, args.json)
    return 0


def cmd_verify(args: argparse.Namespace) -> int:
    last_state = load_handoff_state()
    ws_raw = args.workspace or (last_state.get("workspace") if isinstance(last_state.get("workspace"), str) else None)
    ws_norm = resolve_workspace_arg(ws_raw)
    since_epoch = args.since_epoch
    if since_epoch is None and isinstance(last_state.get("before_epoch"), int):
        since_epoch = int(last_state["before_epoch"])

    rows = query_threads(
        workspace=None,
        query=args.query,
        limit=max(args.limit * 4, 20),
        since_epoch=since_epoch,
        include_archived=False,
    )
    target_k = path_key(ws_norm)
    matched: list[dict[str, object]] = []
    other_recent: list[dict[str, object]] = []
    for r in rows:
        is_match = path_key(str(r["cwd"])) == target_k
        item = {**r, "workspace_matched": is_match}
        if is_match:
            summary = get_thread_turns_summary(str(r["id"]), max_turns=1, max_chars=400)
            item["latest_turn_status"] = summary["latest_turn_status"]
            item["turn_count"] = summary["turn_count"]
            matched.append(item)
        else:
            other_recent.append(item)

    matched = matched[: args.limit]
    if matched and not args.no_save_state and last_state:
        if path_key(str(last_state.get("workspace") or "")) == target_k:
            last_state["thread_id"] = matched[0]["id"]
            save_handoff_state(last_state)

    payload: dict[str, object] = {
        "status": "started" if matched else "not_found_yet",
        "next_action": "started_ready_to_inspect_or_queue" if matched else "still_waiting_user_send",
        "workspace": ws_norm,
        "since_epoch": since_epoch,
        "matched_count": len(matched),
        "matched_threads": matched,
        "other_recent_threads": [] if matched else other_recent[:3],
    }
    print_output(payload, args.json)
    return 0


def cmd_inspect(args: argparse.Namespace) -> int:
    last_state = load_handoff_state()
    target_thread: dict[str, object] | None = None

    if args.thread:
        target_thread = find_thread_by_id(args.thread.strip())
        if target_thread is None:
            print(f"ERROR: 在 state_5.sqlite 中未找到会话：{args.thread}", file=sys.stderr)
            return 3
    else:
        ws_norm = resolve_workspace_arg(
            args.workspace or (None if args.last else str(last_state.get("workspace") or ""))
        )
        if not args.last and isinstance(last_state.get("thread_id"), str) and last_state["thread_id"]:
            target_thread = find_thread_by_id(str(last_state["thread_id"]))
        if target_thread is None and not args.last and isinstance(last_state.get("before_epoch"), int):
            candidates = query_threads(
                workspace=ws_norm,
                limit=1,
                since_epoch=int(last_state["before_epoch"]),
                include_archived=False,
            )
            if candidates:
                target_thread = candidates[0]
        if target_thread is None:
            candidates = query_threads(workspace=ws_norm, limit=1, include_archived=False)
            if candidates:
                target_thread = candidates[0]

        if target_thread is None:
            print(
                f"ERROR: 未找到可读取的 Codex 会话（工作区：{ws_norm}）。若草稿尚未点击发送，请等用户发送后再试。",
                file=sys.stderr,
            )
            return 3

    tid = str(target_thread["id"])
    turns_summary = get_thread_turns_summary(tid, max_turns=args.turns, max_chars=args.max_chars)
    latest_status = str(turns_summary.get("latest_turn_status") or "unknown")
    next_action = "running_wait" if latest_status == "inProgress" else "review_codex_reply"

    payload: dict[str, object] = {
        "status": "ok",
        "next_action": next_action,
        "thread_id": tid,
        "workspace": target_thread["cwd"],
        "thread_name": target_thread["thread_name"] or target_thread["title_preview"],
        "archived": target_thread["archived"],
        "updated_at_str": target_thread["updated_at_str"],
        **turns_summary,
    }
    print_output(payload, args.json)
    return 0


def cmd_queue(args: argparse.Namespace) -> int:
    ws_norm = resolve_workspace_arg(args.workspace)
    if not ws_norm or not os.path.isdir(ws_norm):
        print(f"ERROR: 工作区目录不存在：{ws_norm or args.workspace}", file=sys.stderr)
        return 2
    if not CODEX_EXE.is_file():
        print(f"ERROR: 未找到 codex.exe：{CODEX_EXE}", file=sys.stderr)
        return 2

    thread_info = find_thread_by_id(args.thread.strip())
    if thread_info is None:
        print(
            f"ERROR: 在 state_5.sqlite 中未找到会话 {args.thread}。若深链接草稿尚未点击发送，不能 queue。",
            file=sys.stderr,
        )
        return 3
    if thread_info["archived"]:
        print(f"ERROR: 会话 {args.thread} 已归档，不能再 queue。", file=sys.stderr)
        return 3
    if path_key(str(thread_info["cwd"])) != path_key(ws_norm):
        print(
            f"ERROR: 工作区不匹配！会话 {args.thread} 的工作区是 {thread_info['cwd']}，"
            f"而本次传入的是 {ws_norm}。不同工作区禁止混用会话。",
            file=sys.stderr,
        )
        return 4

    try:
        body, plan_file_used, plan_display_path, plan_staged = resolve_task_body(args, ws_norm)
        full_msg = ensure_message_header(body, args.sender, args.requester)
    except (ValueError, FileNotFoundError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2

    cmd = [
        str(CODEX_EXE),
        "queue",
        "--thread",
        args.thread.strip(),
        "--message",
        full_msg,
        "-C",
        ws_norm,
    ]
    if args.dry_run:
        print_output(
            {
                "status": "dry_run",
                "thread_id": args.thread.strip(),
                "workspace": ws_norm,
                "plan_file": plan_file_used,
                "plan_display_path": plan_display_path,
                "plan_staged_into_workspace": plan_staged,
                "command": cmd,
                "message_preview": full_msg,
            },
            args.json,
        )
        return 0

    proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    payload = {
        "status": "queued" if proc.returncode == 0 else "failed",
        "exit_code": proc.returncode,
        "thread_id": args.thread.strip(),
        "workspace": ws_norm,
        "plan_file": plan_file_used,
        "plan_display_path": plan_display_path,
        "plan_staged_into_workspace": plan_staged,
        "stdout": (proc.stdout or "").strip(),
        "stderr": (proc.stderr or "").strip(),
    }
    print_output(payload, args.json)
    return proc.returncode


def cmd_exec(args: argparse.Namespace) -> int:
    if not args.authorized_by_user:
        print(
            "ERROR: 未获得用户本批任务明确授权（缺少 --authorized-by-user）。"
            "按规则新建会话必须优先走桌面端深链接，禁止默认使用 codex exec。",
            file=sys.stderr,
        )
        return 2

    ws_norm = resolve_workspace_arg(args.workspace)
    if not ws_norm or not os.path.isdir(ws_norm):
        print(f"ERROR: 工作区目录不存在：{ws_norm or args.workspace}", file=sys.stderr)
        return 2
    if not CODEX_EXE.is_file():
        print(f"ERROR: 未找到 codex.exe：{CODEX_EXE}", file=sys.stderr)
        return 2

    try:
        body, plan_file_used, plan_display_path, plan_staged = resolve_task_body(args, ws_norm)
        full_msg = ensure_message_header(body, args.sender, args.requester)
    except (ValueError, FileNotFoundError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2

    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    out_file = (
        Path(normalize_path(args.output_last_message))
        if args.output_last_message
        else Path(ws_norm) / "_local" / f"codex_exec_last_{stamp}.md"
    )
    cmd = [
        str(CODEX_EXE),
        "exec",
        "--color",
        "never",
        "-C",
        ws_norm,
        "--json",
        "--output-last-message",
        str(out_file),
        "-",
    ]

    if args.dry_run:
        print_output(
            {
                "status": "dry_run",
                "workspace": ws_norm,
                "plan_file": plan_file_used,
                "plan_display_path": plan_display_path,
                "plan_staged_into_workspace": plan_staged,
                "output_last_message": str(out_file),
                "command": cmd,
                "stdin_preview": full_msg,
            },
            args.json,
        )
        return 0

    out_file.parent.mkdir(parents=True, exist_ok=True)
    proc = subprocess.run(
        cmd,
        input=full_msg,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )

    detected_thread_id: str | None = None
    for line in (proc.stdout or "").splitlines():
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            ev = json.loads(line)
        except json.JSONDecodeError:
            continue
        tid = ev.get("thread_id") or (ev.get("thread") or {}).get("id")
        if isinstance(tid, str) and tid:
            detected_thread_id = tid
            break

    last_msg_text = out_file.read_text(encoding="utf-8", errors="replace") if out_file.is_file() else ""
    payload = {
        "status": "completed" if proc.returncode == 0 else "failed",
        "exit_code": proc.returncode,
        "thread_id": detected_thread_id,
        "workspace": ws_norm,
        "plan_file": plan_file_used,
        "plan_display_path": plan_display_path,
        "plan_staged_into_workspace": plan_staged,
        "output_last_message": str(out_file),
        "last_message_preview": last_msg_text[:500],
        "stderr": (proc.stderr or "").strip(),
    }
    print_output(payload, args.json)
    return proc.returncode


def _add_handoff_args(p: argparse.ArgumentParser) -> None:
    p.add_argument("--workspace", help="目标工作区路径（默认取当前工作目录，且必须已存在）")
    src = p.add_mutually_exclusive_group(required=True)
    src.add_argument("--plan-file", help="已落盘的计划文件（.md），深链接仅传简短指令与文件绝对路径")
    src.add_argument("--prompt", help="短任务正文")
    src.add_argument("--prompt-file", help="从 UTF-8 文本文件读取任务正文")
    p.add_argument(
        "--preset",
        choices=list(PRESET_INSTRUCTIONS.keys()),
        default="review-then-exec",
        help="计划交接指令预设（默认：review-then-exec）",
    )
    p.add_argument("--instruction", help="自定义计划引导指令（覆盖 --preset）")
    p.add_argument("--note", help="配合 --plan-file 使用的简短补充说明")
    p.add_argument("--dest-dir", help="将计划落盘到目标工作区内的指定目录（相对或绝对，默认 <workspace>/_local/codex-plans/）")
    p.add_argument("--keep-external-path", action="store_true", help="外部计划不自动复制到共享工作区，保留原路径")
    p.add_argument("--copy-plan-to-local", action="store_true", help="强制将计划复制到共享工作区目标目录后再引用")
    p.add_argument("--sender", default=DEFAULT_SENDER, help=f"消息头发送者（默认：{DEFAULT_SENDER}）")
    p.add_argument("--requester", default=DEFAULT_REQUESTER, help=f"消息头请托人（默认：{DEFAULT_REQUESTER}）")
    p.add_argument("--auto-spill", action="store_true", help="URL 超长时自动把正文落盘到 <workspace>/_local/")
    p.add_argument("--max-url-len", type=int, default=DEFAULT_MAX_URL_LEN, help=f"URL 最大长度（默认：{DEFAULT_MAX_URL_LEN}）")
    p.add_argument("--dry-run", action="store_true", help="仅检查并打印深链接，不实际打开桌面端")
    p.add_argument("--json", action="store_true", help="输出 JSON 格式")
    p.set_defaults(func=cmd_handoff)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Antigravity (Neon + Hydrogen) 本地 Codex 会话管理与闭环回读脚本"
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_status = sub.add_parser("status", help="检查 Codex 桌面端进程、CLI、最近交接与已知工作区")
    p_status.add_argument("--json", action="store_true", help="输出 JSON 格式")
    p_status.set_defaults(func=cmd_status)

    p_list = sub.add_parser("list", help="只读查询最近 Codex 会话与工作区")
    p_list.add_argument("--workspace", help="按工作区目录过滤")
    p_list.add_argument("--query", help="按标题/ID/路径关键字过滤")
    p_list.add_argument("--limit", type=int, default=10, help="返回条数上限（默认 10）")
    p_list.add_argument("--since-epoch", type=int, help="仅看 updated_at >= 该时间戳的会话")
    p_list.add_argument("--include-archived", action="store_true", help="包含已归档会话")
    p_list.add_argument("--json", action="store_true", help="输出 JSON 格式")
    p_list.set_defaults(func=cmd_list)

    p_handoff = sub.add_parser("handoff", help="一键把计划或任务交接给 Codex 桌面端预填新会话")
    _add_handoff_args(p_handoff)

    p_new = sub.add_parser("new", help="handoff 的兼容别名：通过 codex://threads/new 在桌面端预填新会话")
    _add_handoff_args(p_new)

    p_verify = sub.add_parser("verify", help="用户点击发送后，核对已生成的会话 ID 与工作区")
    p_verify.add_argument("--workspace", help="期望对齐的工作区路径（默认取上次 handoff 记录或当前目录）")
    p_verify.add_argument("--since-epoch", type=int, help="只检查该时间戳之后更新的会话（默认取上次 handoff 时间）")
    p_verify.add_argument("--query", help="按关键字进一步过滤")
    p_verify.add_argument("--limit", type=int, default=5, help="返回条数上限（默认 5）")
    p_verify.add_argument("--no-save-state", action="store_true", help="不回写 thread_id 到临时状态文件")
    p_verify.add_argument("--json", action="store_true", help="输出 JSON 格式")
    p_verify.set_defaults(func=cmd_verify)

    p_inspect = sub.add_parser("inspect", help="只读回看 Codex 会话的执行状态与最新回复（thread_history_1.sqlite）")
    p_inspect.add_argument("--thread", help="目标会话 UUID（省略则自动取最近一次 handoff 或当前工作区最新会话）")
    p_inspect.add_argument("--workspace", help="按工作区定位最新会话（默认取上次 handoff 或当前目录）")
    p_inspect.add_argument("--last", action="store_true", help="忽略上次 handoff 缓存，直接取工作区最新会话")
    p_inspect.add_argument("--turns", type=int, default=3, help="返回最近轮次数（默认 3）")
    p_inspect.add_argument("--max-chars", type=int, default=2000, help="每条回复最大字符数（默认 2000）")
    p_inspect.add_argument("--json", action="store_true", help="输出 JSON 格式")
    p_inspect.set_defaults(func=cmd_inspect)

    p_queue = sub.add_parser("queue", help="往已有且工作区匹配的活会话塞入带消息头的新消息")
    p_queue.add_argument("--thread", required=True, help="目标会话 UUID")
    p_queue.add_argument("--workspace", help="必须与目标会话 cwd 一致的工作区路径（默认取当前工作目录）")
    src_q = p_queue.add_mutually_exclusive_group(required=True)
    src_q.add_argument("--message", help="追加消息正文")
    src_q.add_argument("--message-file", help="从 UTF-8 文件读取追加消息")
    src_q.add_argument("--plan-file", help="引用已落盘的计划文件")
    p_queue.add_argument("--preset", choices=list(PRESET_INSTRUCTIONS.keys()), default="review-then-exec")
    p_queue.add_argument("--instruction", help="配合 --plan-file 使用的引导指令")
    p_queue.add_argument("--note", help="配合 --plan-file 使用的简短补充说明")
    p_queue.add_argument("--dest-dir", help="将计划落盘到目标工作区内的指定目录")
    p_queue.add_argument("--keep-external-path", action="store_true", help="外部计划不自动复制到共享工作区，保留原路径")
    p_queue.add_argument("--copy-plan-to-local", action="store_true", help="强制将计划复制到共享工作区目标目录后再引用")
    p_queue.add_argument("--sender", default=DEFAULT_SENDER, help=f"消息头发送者（默认：{DEFAULT_SENDER}）")
    p_queue.add_argument("--requester", default=DEFAULT_REQUESTER, help=f"消息头请托人（默认：{DEFAULT_REQUESTER}）")
    p_queue.add_argument("--dry-run", action="store_true", help="仅校验并打印命令，不实际执行")
    p_queue.add_argument("--json", action="store_true", help="输出 JSON 格式")
    p_queue.set_defaults(func=cmd_queue)

    p_exec = sub.add_parser("exec", help="仅在用户本批明确授权时，用 codex exec 非交互运行")
    p_exec.add_argument("--authorized-by-user", action="store_true", help="必须显式传入以确认用户已授权本批用 exec")
    p_exec.add_argument("--workspace", help="目标工作区路径（-C 参数，默认取当前工作目录）")
    src_e = p_exec.add_mutually_exclusive_group(required=True)
    src_e.add_argument("--prompt", help="任务正文")
    src_e.add_argument("--prompt-file", help="从 UTF-8 文件读取任务正文")
    src_e.add_argument("--plan-file", help="引用已落盘的计划文件")
    p_exec.add_argument("--preset", choices=list(PRESET_INSTRUCTIONS.keys()), default="exec-direct")
    p_exec.add_argument("--instruction", help="配合 --plan-file 使用的引导指令")
    p_exec.add_argument("--note", help="配合 --plan-file 使用的简短补充说明")
    p_exec.add_argument("--dest-dir", help="将计划落盘到目标工作区内的指定目录")
    p_exec.add_argument("--keep-external-path", action="store_true", help="外部计划不自动复制到共享工作区，保留原路径")
    p_exec.add_argument("--copy-plan-to-local", action="store_true", help="强制将计划复制到共享工作区目标目录后再引用")
    p_exec.add_argument("--output-last-message", help="最后一条回复输出路径（默认落 <workspace>/_local/）")
    p_exec.add_argument("--sender", default=DEFAULT_SENDER, help=f"消息头发送者（默认：{DEFAULT_SENDER}）")
    p_exec.add_argument("--requester", default=DEFAULT_REQUESTER, help=f"消息头请托人（默认：{DEFAULT_REQUESTER}）")
    p_exec.add_argument("--dry-run", action="store_true", help="仅校验并打印命令，不实际执行")
    p_exec.add_argument("--json", action="store_true", help="输出 JSON 格式")
    p_exec.set_defaults(func=cmd_exec)

    return parser


def main() -> int:
    _configure_stdio()
    parser = build_parser()
    args = parser.parse_args()
    return int(args.func(args))


if __name__ == "__main__":
    raise SystemExit(main())
