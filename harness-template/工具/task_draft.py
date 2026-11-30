#!/usr/bin/env python3
"""任务草稿快照工具（载体 B：可读 .patch + 本地私有 refs/drafts/ 树指针）。

特点：
1. 零第三方依赖（仅 Python 3.9+ 标准库 + 系统 git）。
2. 使用临时 GIT_INDEX_FILE 构建树对象与统一补丁，绝不污染用户真实暂存区、git log、git branch 或远端。
3. 支持修改文件、新建未跟踪文件与删除文件；自动跳过二进制大资源（如立绘 PNG）并明示清单。
4. restore 时只作用于本任务涉及的文件，绝不误伤任务外脏文件；恢复前自动留保底草稿，移除的新建文件移入 _trash/。
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

# Ensure clean UTF-8 output on Windows consoles
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")

MANIFEST_VERSION = 1
MAX_TEXT_BYTES = 2 * 1024 * 1024  # 2 MiB default ceiling for text snapshots

BINARY_EXTENSIONS = {
    ".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".ico", ".psd", ".tga", ".exr", ".hdr",
    ".wav", ".ogg", ".mp3", ".flac", ".aac", ".m4a",
    ".mp4", ".mov", ".webm", ".avi", ".mkv",
    ".zip", ".7z", ".rar", ".tar", ".gz", ".bz2", ".xz",
    ".exe", ".dll", ".so", ".dylib", ".pyd", ".pyc", ".class", ".o", ".obj",
    ".ttf", ".otf", ".woff", ".woff2", ".eot",
    ".pdf", ".fbx", ".glb", ".gltf", ".blend", ".aseprite", ".sqlite", ".db",
}

IGNORED_SEGMENTS = {
    ".git",
    "_local",
    "node_modules",
    "__pycache__",
    ".godot",
    "临时备份",
}


class DraftError(RuntimeError):
    """Domain error with human-readable message."""


def to_posix(p: str | Path) -> str:
    s = str(p).replace("\\", "/")
    while s.startswith("./"):
        s = s[2:]
    return s.lstrip("/")


def now_iso() -> str:
    return dt.datetime.now(dt.timezone.utc).astimezone().isoformat(timespec="seconds")


def run_git(
    repo_root: Path,
    args: list[str],
    *,
    env: dict[str, str] | None = None,
    text: bool = True,
    check: bool = True,
) -> subprocess.CompletedProcess[Any]:
    cmd = ["git", "-C", str(repo_root), "-c", "core.quotepath=false", *args]
    run_env = dict(os.environ)
    if env:
        run_env.update(env)
    proc = subprocess.run(
        cmd,
        env=run_env,
        capture_output=True,
        text=text,
        encoding="utf-8" if text else None,
        errors="replace" if text else None,
        check=False,
    )
    if check and proc.returncode != 0:
        err = proc.stderr if text else proc.stderr.decode("utf-8", errors="replace")
        raise DraftError(f"git 命令失败 ({' '.join(args)}): {err.strip()}")
    return proc


def resolve_repo_root(hint_path: Path) -> Path:
    probe = hint_path if hint_path.exists() else hint_path.parent
    if not probe.exists():
        probe = Path.cwd()
    if probe.is_file():
        probe = probe.parent
    proc = subprocess.run(
        ["git", "-C", str(probe), "rev-parse", "--show-toplevel"],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        check=False,
    )
    if proc.returncode != 0 or not proc.stdout.strip():
        raise DraftError(f"未在 {probe} 找到 Git 仓库根目录。")
    return Path(proc.stdout.strip()).resolve()


def resolve_task_context(task_arg: str) -> tuple[Path, Path, str, str]:
    raw_path = Path(task_arg)
    if not raw_path.is_absolute():
        raw_path = (Path.cwd() / raw_path).resolve()
    else:
        raw_path = raw_path.resolve()

    if raw_path.is_file() and raw_path.name.lower() == "process.md":
        task_dir = raw_path.parent
    else:
        task_dir = raw_path

    repo_root = resolve_repo_root(task_dir)
    try:
        rel_task = task_dir.relative_to(repo_root)
    except ValueError as exc:
        raise DraftError(f"任务目录不在当前 Git 仓库内：{task_dir}") from exc

    task_rel_posix = to_posix(rel_task)
    if not task_rel_posix or task_rel_posix == ".":
        raise DraftError("请指定具体的任务目录（例如 tasks/2026-11-30-任务名），不能直接指向仓库根目录。")

    slug_hash = hashlib.sha1(task_rel_posix.encode("utf-8")).hexdigest()[:12]
    task_slug = f"task-{slug_hash}"
    return repo_root, task_dir, task_rel_posix, task_slug


def normalize_repo_rel_path(repo_root: Path, raw_file: str) -> str:
    p = Path(raw_file)
    if p.is_absolute():
        abs_p = p.resolve()
    else:
        # Prefer path relative to repo_root; fall back to cwd if explicitly given relative to cwd
        cand_repo = (repo_root / p).resolve()
        cand_cwd = (Path.cwd() / p).resolve()
        abs_p = cand_repo if cand_repo.exists() or not cand_cwd.exists() else cand_cwd
    try:
        rel = abs_p.relative_to(repo_root)
    except ValueError as exc:
        raise DraftError(f"路径越出仓库根目录：{raw_file}") from exc
    norm = to_posix(rel)
    if not norm or norm == ".":
        raise DraftError(f"无效文件路径：{raw_file}")
    return norm


def has_ignored_segment(rel_posix: str) -> bool:
    parts = [seg for seg in rel_posix.split("/") if seg]
    return any(seg in IGNORED_SEGMENTS for seg in parts)


def is_binary_or_oversized(abs_path: Path, max_bytes: int = MAX_TEXT_BYTES) -> tuple[bool, str]:
    if not abs_path.exists() or not abs_path.is_file():
        return False, ""
    ext = abs_path.suffix.lower()
    if ext in BINARY_EXTENSIONS:
        return True, f"二进制资源扩展名 ({ext})"
    try:
        size = abs_path.stat().st_size
    except OSError:
        return False, ""
    if size > max_bytes:
        return True, f"文件超过体积上限 ({size} bytes > {max_bytes})"
    try:
        with abs_path.open("rb") as fh:
            head = fh.read(8192)
        if b"\x00" in head:
            return True, "检测到 NUL 字节（疑似二进制）"
    except OSError:
        return False, ""
    return False, ""


def get_head_sha(repo_root: Path) -> str:
    proc = run_git(repo_root, ["rev-parse", "--verify", "HEAD"], check=False)
    if proc.returncode != 0 or not proc.stdout.strip():
        raise DraftError("当前 Git 仓库尚无初始提交（HEAD 不存在），请先完成至少一次初始 commit。")
    return proc.stdout.strip()


def discover_dirty_files(repo_root: Path) -> list[str]:
    proc = run_git(repo_root, ["status", "--porcelain=v1", "-z", "-uall"], text=False)
    tokens = proc.stdout.split(b"\x00")
    found: list[str] = []
    seen: set[str] = set()
    i = 0
    while i < len(tokens):
        raw = tokens[i]
        if not raw:
            i += 1
            continue
        entry = raw.decode("utf-8", errors="replace")
        if len(entry) < 4:
            i += 1
            continue
        xy = entry[:2]
        path1 = to_posix(entry[3:])
        if xy[0] in ("R", "C") or xy[1] in ("R", "C"):
            path2 = to_posix(tokens[i + 1].decode("utf-8", errors="replace")) if i + 1 < len(tokens) else ""
            i += 2
            for p in (path1, path2):
                if p and p not in seen:
                    seen.add(p)
                    found.append(p)
        else:
            i += 1
            if path1 and path1 not in seen:
                seen.add(path1)
                found.append(path1)
    return found


def get_head_tree_entries(repo_root: Path, rev: str, paths: list[str]) -> dict[str, tuple[str, str]]:
    """Return {rel_posix: (mode, blob_sha)} for files present in `rev`."""
    if not paths:
        return {}
    proc = run_git(repo_root, ["ls-tree", "-z", rev, "--", *paths], text=False, check=False)
    if proc.returncode != 0:
        return {}
    result: dict[str, tuple[str, str]] = {}
    for rec in proc.stdout.split(b"\x00"):
        if not rec:
            continue
        tab_idx = rec.find(b"\t")
        if tab_idx < 0:
            continue
        meta = rec[:tab_idx].decode("utf-8", errors="replace").split()
        fpath = to_posix(rec[tab_idx + 1 :].decode("utf-8", errors="replace"))
        if len(meta) >= 3 and meta[1] == "blob":
            result[fpath] = (meta[0], meta[2])
    return result


def load_manifest(drafts_dir: Path, task_rel_posix: str, task_slug: str) -> dict[str, Any]:
    manifest_path = drafts_dir / "manifest.json"
    if manifest_path.exists():
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
        data.setdefault("version", MANIFEST_VERSION)
        data.setdefault("taskDir", task_rel_posix)
        data.setdefault("taskSlug", task_slug)
        data.setdefault("trackedFiles", [])
        data.setdefault("drafts", [])
        return data
    return {
        "version": MANIFEST_VERSION,
        "taskDir": task_rel_posix,
        "taskSlug": task_slug,
        "baseHead": "",
        "trackedFiles": [],
        "drafts": [],
    }


def save_manifest(drafts_dir: Path, manifest: dict[str, Any]) -> None:
    drafts_dir.mkdir(parents=True, exist_ok=True)
    manifest_path = drafts_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def next_draft_id(manifest: dict[str, Any]) -> str:
    max_num = 0
    for d in manifest.get("drafts", []):
        did = str(d.get("id", ""))
        if did.startswith("r") and did[1:].isdigit():
            max_num = max(max_num, int(did[1:]))
    return f"r{max_num + 1:02d}"


def cmd_save(
    repo_root: Path,
    task_dir: Path,
    task_rel_posix: str,
    task_slug: str,
    note: str,
    explicit_files: list[str] | None = None,
    *,
    include_binary: bool = False,
    auto_backup: bool = False,
) -> dict[str, Any]:
    head_sha = get_head_sha(repo_root)
    drafts_dir = task_dir / "_local" / "drafts"
    manifest = load_manifest(drafts_dir, task_rel_posix, task_slug)

    if explicit_files:
        candidates = [normalize_repo_rel_path(repo_root, f) for f in explicit_files]
    else:
        dirty = discover_dirty_files(repo_root)
        prev_tracked = list(manifest.get("trackedFiles", []))
        candidates = list(dict.fromkeys([*dirty, *prev_tracked]))

    scope_files: list[str] = []
    skipped_files: list[dict[str, str]] = []
    for rel_p in candidates:
        if has_ignored_segment(rel_p):
            skipped_files.append({"path": rel_p, "reason": "忽略目录（如 _local/ 或 node_modules/）"})
            continue
        abs_p = repo_root / rel_p
        if abs_p.is_dir():
            continue
        if not include_binary and abs_p.exists():
            is_bin, reason = is_binary_or_oversized(abs_p)
            if is_bin:
                skipped_files.append({"path": rel_p, "reason": reason})
                continue
        scope_files.append(rel_p)

    scope_files = sorted(set(scope_files))
    if not scope_files:
        raise DraftError("未检测到可存档的文本改动文件（二进制资源与 _local/ 已自动跳过；可用 --files 显式指定）。")

    draft_id = next_draft_id(manifest)
    tree_ref = f"refs/drafts/{task_slug}/{draft_id}"
    patch_name = f"{draft_id}.patch"
    drafts_dir.mkdir(parents=True, exist_ok=True)

    head_entries = get_head_tree_entries(repo_root, head_sha, scope_files)
    file_records: list[dict[str, Any]] = []
    stats = {"files": 0, "added": 0, "modified": 0, "deleted": 0, "unchanged": 0}

    with tempfile.TemporaryDirectory(prefix="task_draft_idx_") as tmpdir:
        temp_index = os.path.join(tmpdir, "index")
        idx_env = {"GIT_INDEX_FILE": temp_index}

        # Seed temporary index from HEAD (NEVER touches real .git/index)
        run_git(repo_root, ["read-tree", head_sha], env=idx_env)

        for rel_p in scope_files:
            abs_p = repo_root / rel_p
            in_head = rel_p in head_entries
            if abs_p.exists() and abs_p.is_file():
                # Hash exact raw bytes (--no-filters preserves BOM & CRLF byte-for-byte)
                blob_sha = run_git(
                    repo_root,
                    ["hash-object", "-w", "--no-filters", "--", str(abs_p)],
                    env=idx_env,
                ).stdout.strip()
                if in_head:
                    mode = head_entries[rel_p][0]
                elif os.name != "nt" and os.access(abs_p, os.X_OK):
                    mode = "100755"
                else:
                    mode = "100644"
                run_git(
                    repo_root,
                    ["update-index", "--add", "--cacheinfo", f"{mode},{blob_sha},{rel_p}"],
                    env=idx_env,
                )
                if not in_head:
                    st = "A"
                    stats["added"] += 1
                elif head_entries[rel_p][1] != blob_sha:
                    st = "M"
                    stats["modified"] += 1
                else:
                    st = "U"
                    stats["unchanged"] += 1
                file_records.append({"path": rel_p, "status": st, "mode": mode, "blobSha": blob_sha})
            else:
                run_git(repo_root, ["update-index", "--force-remove", "--", rel_p], env=idx_env, check=False)
                if in_head:
                    st = "D"
                    stats["deleted"] += 1
                else:
                    st = "X"  # absent in both HEAD and current working tree
                file_records.append({"path": rel_p, "status": st, "mode": "", "blobSha": ""})

        tree_sha = run_git(repo_root, ["write-tree"], env=idx_env).stdout.strip()
        run_git(repo_root, ["update-ref", tree_ref, tree_sha])

        # Export readable unified diff against HEAD strictly for scope_files
        diff_proc = run_git(
            repo_root,
            ["diff", "--cached", "--no-ext-diff", head_sha, "--", *scope_files],
            env=idx_env,
            text=False,
        )
        (drafts_dir / patch_name).write_bytes(diff_proc.stdout)

    stats["files"] = len([f for f in file_records if f["status"] != "X"])

    if not manifest.get("baseHead"):
        manifest["baseHead"] = head_sha

    merged_tracked = sorted(set(manifest.get("trackedFiles", [])) | set(scope_files))
    manifest["trackedFiles"] = merged_tracked

    draft_entry = {
        "id": draft_id,
        "createdAt": now_iso(),
        "note": note.strip() or ("自动保底备份" if auto_backup else "未填写备注"),
        "autoBackup": auto_backup,
        "baseHead": head_sha,
        "treeSha": tree_sha,
        "treeRef": tree_ref,
        "patchFile": patch_name,
        "files": file_records,
        "skippedFiles": skipped_files,
        "stats": stats,
    }
    manifest["drafts"].append(draft_entry)
    save_manifest(drafts_dir, manifest)

    return {
        "ok": True,
        "action": "save",
        "taskDir": task_rel_posix,
        "draft": draft_entry,
    }


def cmd_list(repo_root: Path, task_dir: Path, task_rel_posix: str, task_slug: str) -> dict[str, Any]:
    drafts_dir = task_dir / "_local" / "drafts"
    manifest = load_manifest(drafts_dir, task_rel_posix, task_slug)
    return {
        "ok": True,
        "action": "list",
        "taskDir": task_rel_posix,
        "baseHead": manifest.get("baseHead", ""),
        "trackedFiles": manifest.get("trackedFiles", []),
        "drafts": manifest.get("drafts", []),
    }


def cmd_show(
    repo_root: Path,
    task_dir: Path,
    task_rel_posix: str,
    task_slug: str,
    draft_id: str,
    *,
    include_patch: bool = False,
) -> dict[str, Any]:
    drafts_dir = task_dir / "_local" / "drafts"
    manifest = load_manifest(drafts_dir, task_rel_posix, task_slug)
    draft = next((d for d in manifest.get("drafts", []) if d.get("id") == draft_id), None)
    if not draft:
        raise DraftError(f"未找到草稿 {draft_id}（任务：{task_rel_posix}）。")
    patch_text = ""
    if include_patch:
        patch_path = drafts_dir / draft["patchFile"]
        if patch_path.exists():
            patch_text = patch_path.read_text(encoding="utf-8", errors="replace")
    return {
        "ok": True,
        "action": "show",
        "taskDir": task_rel_posix,
        "draft": draft,
        "patch": patch_text,
    }


def cmd_restore(
    repo_root: Path,
    task_dir: Path,
    task_rel_posix: str,
    task_slug: str,
    target: str,
    *,
    no_backup: bool = False,
) -> dict[str, Any]:
    drafts_dir = task_dir / "_local" / "drafts"
    manifest = load_manifest(drafts_dir, task_rel_posix, task_slug)
    drafts = manifest.get("drafts", [])
    if not drafts:
        raise DraftError(f"任务 {task_rel_posix} 尚无任何草稿记录。")

    target_tree = ""
    target_scope_extra: list[str] = []
    if target == "base":
        base_head = manifest.get("baseHead") or drafts[0].get("baseHead") or get_head_sha(repo_root)
        target_tree = base_head
    else:
        draft = next((d for d in drafts if d.get("id") == target), None)
        if not draft:
            raise DraftError(f"未找到目标草稿 {target}（可用：{', '.join(d['id'] for d in drafts)} 或 base）。")
        # Prefer pinned ref; fall back to treeSha if ref was pruned
        ref_check = run_git(repo_root, ["rev-parse", "--verify", draft["treeRef"]], check=False)
        target_tree = draft["treeRef"] if ref_check.returncode == 0 else draft["treeSha"]
        sha_check = run_git(repo_root, ["cat-file", "-t", target_tree], check=False)
        if sha_check.returncode != 0 or sha_check.stdout.strip() != "tree":
            raise DraftError(f"目标草稿 {target} 的 Git 树对象不可用：{target_tree}")
        target_scope_extra = [f["path"] for f in draft.get("files", [])]

    all_task_files = sorted(set(manifest.get("trackedFiles", [])) | set(target_scope_extra))
    if not all_task_files:
        raise DraftError("任务草稿清单中无可恢复的文件。")

    backup_draft = None
    if not no_backup:
        backup_res = cmd_save(
            repo_root,
            task_dir,
            task_rel_posix,
            task_slug,
            f"restore 前自动保底备份（目标：{target}）",
            explicit_files=all_task_files,
            include_binary=True,
            auto_backup=True,
        )
        backup_draft = backup_res["draft"]

    # Read exact blob map from target_tree ONLY for all_task_files (never touches unrelated files!)
    target_entries = get_head_tree_entries(repo_root, target_tree, all_task_files)

    restored_files: list[str] = []
    trashed_files: list[dict[str, str]] = []
    trash_stamp = dt.datetime.now().strftime("%Y%m%d-%H%M%S")
    trash_root = drafts_dir / "_trash" / f"{trash_stamp}-{target}"

    for rel_p in all_task_files:
        abs_p = repo_root / rel_p
        if rel_p in target_entries:
            mode, blob_sha = target_entries[rel_p]
            raw_bytes = run_git(repo_root, ["cat-file", "blob", blob_sha], text=False).stdout
            abs_p.parent.mkdir(parents=True, exist_ok=True)
            abs_p.write_bytes(raw_bytes)
            if os.name != "nt" and mode == "100755":
                try:
                    os.chmod(abs_p, 0o755)
                except OSError:
                    pass
            restored_files.append(rel_p)
        else:
            if abs_p.exists() and abs_p.is_file():
                dest = trash_root / rel_p
                dest.parent.mkdir(parents=True, exist_ok=True)
                shutil.move(str(abs_p), str(dest))
                trashed_files.append({"path": rel_p, "movedTo": to_posix(dest.relative_to(repo_root))})

    return {
        "ok": True,
        "action": "restore",
        "taskDir": task_rel_posix,
        "target": target,
        "targetTree": target_tree,
        "backupDraftId": backup_draft["id"] if backup_draft else None,
        "restoredFiles": restored_files,
        "trashedFiles": trashed_files,
    }


def cmd_prune(
    repo_root: Path,
    task_dir: Path,
    task_rel_posix: str,
    task_slug: str,
    *,
    delete_patches: bool = False,
) -> dict[str, Any]:
    prefix = f"refs/drafts/{task_slug}/"
    proc = run_git(repo_root, ["for-each-ref", "--format=%(refname)", prefix], check=False)
    refs = [line.strip() for line in proc.stdout.splitlines() if line.strip()]
    for ref in refs:
        run_git(repo_root, ["update-ref", "-d", ref], check=False)

    removed_dir = False
    drafts_dir = task_dir / "_local" / "drafts"
    if delete_patches and drafts_dir.exists():
        shutil.rmtree(drafts_dir)
        removed_dir = True

    return {
        "ok": True,
        "action": "prune",
        "taskDir": task_rel_posix,
        "deletedRefs": refs,
        "removedDraftsDir": removed_dir,
    }


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="task_draft.py",
        description="任务草稿快照工具（载体 B：可读 .patch + 本地私有 refs/drafts/ 树指针零冲突恢复）",
    )
    sub = p.add_subparsers(dest="command", required=True)

    p_save = sub.add_parser("save", help="保存当前任务代码/文档草稿（含 .patch 与 refs/drafts/ 树指针）")
    p_save.add_argument("task_dir", help="任务目录路径（如 tasks/2026-11-30-任务名）")
    p_save.add_argument("note", nargs="?", default="", help="本版草稿一句话备注")
    p_save.add_argument("--files", nargs="+", help="显式指定纳入草稿的仓库相对文件路径（避免带入无关脏文件）")
    p_save.add_argument("--include-binary", action="store_true", help="强制包含二进制或超大文件（默认跳过）")
    p_save.add_argument("--json", action="store_true", help="输出 JSON 格式结果")

    p_list = sub.add_parser("list", help="列出指定任务的草稿快照时间线")
    p_list.add_argument("task_dir", help="任务目录路径")
    p_list.add_argument("--json", action="store_true", help="输出 JSON 格式结果")

    p_show = sub.add_parser("show", help="查看某版草稿的文件清单与补丁内容")
    p_show.add_argument("task_dir", help="任务目录路径")
    p_show.add_argument("draft_id", help="草稿编号（如 r01）")
    p_show.add_argument("--patch", action="store_true", help="同时打印 .patch 完整差异")
    p_show.add_argument("--json", action="store_true", help="输出 JSON 格式结果")

    p_restore = sub.add_parser("restore", help="一键零冲突恢复到指定草稿或基线（恢复前自动保底备份）")
    p_restore.add_argument("task_dir", help="任务目录路径")
    p_restore.add_argument("target", help="目标草稿编号（如 r01）或 base（回到动工前基线）")
    p_restore.add_argument("--no-backup", action="store_true", help="跳过恢复前自动保底备份（不推荐）")
    p_restore.add_argument("--json", action="store_true", help="输出 JSON 格式结果")

    p_prune = sub.add_parser("prune", help="清理指定任务的本地 refs/drafts/ 私有引用")
    p_prune.add_argument("task_dir", help="任务目录路径")
    p_prune.add_argument("--delete-patches", action="store_true", help="同时删除 _local/drafts/ 目录")
    p_prune.add_argument("--json", action="store_true", help="输出 JSON 格式结果")

    return p


def print_human(res: dict[str, Any]) -> None:
    act = res.get("action")
    if act == "save":
        d = res["draft"]
        st = d["stats"]
        print(f"[已存档] {d['id']} | {d['note']}")
        print(f"  树指针：{d['treeRef']} ({d['treeSha'][:10]})")
        print(f"  补丁文件：{res['taskDir']}/_local/drafts/{d['patchFile']}")
        print(f"  改动统计：共 {st['files']} 文件（新增 {st['added']} / 修改 {st['modified']} / 删除 {st['deleted']}）")
        if d.get("skippedFiles"):
            print(f"  已跳过 {len(d['skippedFiles'])} 个非文本/忽略文件：")
            for sk in d["skippedFiles"][:8]:
                print(f"    - {sk['path']} ({sk['reason']})")
    elif act == "list":
        drafts = res.get("drafts", [])
        print(f"任务：{res['taskDir']}（共 {len(drafts)} 版草稿，基线 {res.get('baseHead', '')[:10] or '无'}）")
        for d in drafts:
            tag = "[自动备份]" if d.get("autoBackup") else ""
            st = d.get("stats", {})
            print(f"  - {d['id']} {d['createdAt']} | 文件 {st.get('files', 0)} | {tag}{d['note']}")
    elif act == "show":
        d = res["draft"]
        print(f"草稿：{d['id']} | {d['createdAt']} | {d['note']}")
        print(f"树指针：{d['treeRef']} ({d['treeSha'][:10]})")
        for f in d.get("files", []):
            print(f"  [{f['status']}] {f['path']}")
        if res.get("patch"):
            print("\n--- PATCH ---")
            print(res["patch"])
    elif act == "restore":
        print(f"[已恢复] 任务 {res['taskDir']} -> {res['target']}")
        if res.get("backupDraftId"):
            print(f"  保底备份：{res['backupDraftId']}（如需撤销本次恢复，直接 restore 到 {res['backupDraftId']}）")
        print(f"  已还原文件：{len(res['restoredFiles'])} 个")
        for f in res["restoredFiles"]:
            print(f"    - {f}")
        if res.get("trashedFiles"):
            print(f"  已安全移入 _trash：{len(res['trashedFiles'])} 个新建文件")
            for tf in res["trashedFiles"]:
                print(f"    - {tf['path']} -> {tf['movedTo']}")
    elif act == "prune":
        print(f"[已清理] 任务 {res['taskDir']}：移除 {len(res['deletedRefs'])} 条 refs/drafts 引用"
              f"{'，并删除 _local/drafts/' if res.get('removedDraftsDir') else '（保留 .patch 补丁）'}")


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        repo_root, task_dir, task_rel_posix, task_slug = resolve_task_context(args.task_dir)
        if args.command == "save":
            res = cmd_save(
                repo_root,
                task_dir,
                task_rel_posix,
                task_slug,
                args.note,
                args.files,
                include_binary=args.include_binary,
            )
        elif args.command == "list":
            res = cmd_list(repo_root, task_dir, task_rel_posix, task_slug)
        elif args.command == "show":
            res = cmd_show(repo_root, task_dir, task_rel_posix, task_slug, args.draft_id, include_patch=args.patch)
        elif args.command == "restore":
            res = cmd_restore(repo_root, task_dir, task_rel_posix, task_slug, args.target, no_backup=args.no_backup)
        elif args.command == "prune":
            res = cmd_prune(
                repo_root,
                task_dir,
                task_rel_posix,
                task_slug,
                delete_patches=args.delete_patches,
            )
        else:
            raise DraftError(f"未知命令：{args.command}")

        if getattr(args, "json", False):
            print(json.dumps(res, ensure_ascii=False, indent=2))
        else:
            print_human(res)
        return 0
    except DraftError as exc:
        if getattr(args, "json", False):
            print(json.dumps({"ok": False, "error": str(exc)}, ensure_ascii=False))
        else:
            print(f"[错误] {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
