# -*- coding: utf-8 -*-
"""Render *.puml in one directory to SVG (C4, behavior, or decision). Agent-facing CLI; see html-deliverable SKILL.md."""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path


def default_extension_roots() -> list[Path]:
    home = Path(os.environ.get("USERPROFILE") or Path.home())
    return [
        home / ".vscode" / "extensions",
        home / ".cursor" / "extensions",
        home / ".vscode-oss" / "extensions",
    ]


def _version_key(ext_id: str) -> tuple[int, ...]:
    _, _, ver = ext_id.rpartition("-")
    nums: list[int] = []
    for part in ver.split("."):
        try:
            nums.append(int(part))
        except ValueError:
            return (0,)
    return tuple(nums) if nums else (0,)


def discover_jar(roots: list[Path] | None = None) -> Path | None:
    """Find plantuml.jar in editor extensions. Prefer jebbs.plantuml, newest version."""
    if roots is None:
        roots = default_extension_roots()
    jebbs: list[tuple[tuple[int, ...], Path]] = []
    others: list[tuple[tuple[int, ...], Path]] = []
    for root in roots:
        if not root.is_dir():
            continue
        try:
            entries = list(root.iterdir())
        except OSError:
            continue
        for ext in entries:
            if not ext.is_dir():
                continue
            name = ext.name.lower()
            if "plantuml" not in name:
                continue
            jar = ext / "plantuml.jar"
            if not jar.is_file():
                nested = sorted(p for p in ext.glob("**/plantuml.jar") if p.is_file())
                if not nested:
                    continue
                jar = nested[0]
            key = _version_key(ext.name)
            item = (key, jar)
            if name.startswith("jebbs.plantuml"):
                jebbs.append(item)
            else:
                others.append(item)
    pool = jebbs or others
    if not pool:
        return None
    pool.sort(key=lambda x: x[0], reverse=True)
    return pool[0][1]


def resolve_jar(explicit: str, roots: list[Path] | None = None) -> Path | None:
    if explicit:
        p = Path(explicit)
        return p if p.is_file() else None
    env = os.environ.get("PLANTUML_JAR", "").strip()
    if env:
        p = Path(env)
        if p.is_file():
            return p
    return discover_jar(roots)


def resolve_dot(explicit: str) -> Path | None:
    if explicit:
        p = Path(explicit)
        return p if p.is_file() else None
    env = os.environ.get("GRAPHVIZ_DOT", "").strip()
    if env:
        p = Path(env)
        return p if p.is_file() else None
    which = shutil.which("dot")
    if which:
        return Path(which)
    win = Path(r"C:\Program Files\Graphviz\bin\dot.exe")
    if win.is_file():
        return win
    return None


def plantuml_input_names(files: list[Path]) -> list[str]:
    """Pass basenames only. cwd is the puml dir; nested relative paths make PlantUML print 'No diagram found' and leave old SVG."""
    return [p.name for p in files]


def _output_looks_failed(text: str) -> str | None:
    if "No diagram found" in text:
        return "No diagram found"
    if "Syntax Error" in text or "syntax error" in text.lower():
        return "Syntax Error"
    return None


def _jar_missing_message() -> str:
    return (
        "error: plantuml.jar not found; searched --jar, PLANTUML_JAR, "
        "and VS Code/Cursor extension dirs (jebbs.plantuml preferred). "
        "Empty PLANTUML_JAR does not mean this machine has no jar. Pass --jar if it lives elsewhere."
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Render *.puml in one directory to SVG via PlantUML+Graphviz."
    )
    parser.add_argument(
        "--puml-dir",
        default="",
        help="Directory containing .puml files (not recursive). Required unless --print-jar.",
    )
    parser.add_argument(
        "--jar",
        default="",
        help="plantuml.jar path. Else PLANTUML_JAR, else VS Code/Cursor plantuml extensions.",
    )
    parser.add_argument("--graphviz-dot", default="", help="dot.exe path. Else GRAPHVIZ_DOT, PATH, or default Program Files.")
    parser.add_argument("--json", action="store_true")
    parser.add_argument(
        "--print-jar",
        action="store_true",
        help="Print resolved plantuml.jar path and exit. Does not render.",
    )
    args = parser.parse_args(argv)

    jar = resolve_jar(args.jar)
    if args.print_jar:
        if jar is None:
            print(_jar_missing_message(), file=sys.stderr)
            return 2
        print(str(jar))
        return 0

    if not args.puml_dir:
        print("error: --puml-dir is required unless --print-jar", file=sys.stderr)
        return 2

    puml_dir = Path(args.puml_dir)
    if not puml_dir.is_dir():
        print("error: --puml-dir is not a directory", file=sys.stderr)
        return 2
    files = sorted(p for p in puml_dir.iterdir() if p.suffix.lower() == ".puml" and p.name != "_style.puml")
    if not files:
        print("error: no .puml files (excluding _style.puml)", file=sys.stderr)
        return 2
    if jar is None:
        print(_jar_missing_message(), file=sys.stderr)
        return 2
    java = shutil.which("java")
    if not java:
        print("error: java not on PATH", file=sys.stderr)
        return 2

    env = os.environ.copy()
    dot = resolve_dot(args.graphviz_dot)
    if dot is not None:
        env["GRAPHVIZ_DOT"] = str(dot)

    names = plantuml_input_names(files)
    cmd = [
        java,
        "-Djava.awt.headless=true",
        "-jar",
        str(jar),
        "-tsvg",
        "-charset",
        "UTF-8",
        *names,
    ]
    started = time.time()
    proc = subprocess.run(
        cmd,
        cwd=str(puml_dir.resolve()),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.stdout:
        print(proc.stdout, end="")
    if proc.stderr:
        print(proc.stderr, end="", file=sys.stderr)
    if proc.returncode != 0:
        print("error: plantuml exited %s" % proc.returncode, file=sys.stderr)
        return proc.returncode or 1
    failed = _output_looks_failed((proc.stdout or "") + "\n" + (proc.stderr or ""))
    if failed:
        print("error: plantuml reported %s" % failed, file=sys.stderr)
        return 1

    svgs = [p.with_suffix(".svg") for p in files]
    missing = [str(p) for p in svgs if not p.is_file()]
    if missing:
        print("error: missing svg: " + ", ".join(missing), file=sys.stderr)
        return 1
    stale = [str(p) for p in svgs if p.stat().st_mtime < started - 2]
    if stale:
        print("error: svg not rewritten (old file left): " + ", ".join(stale), file=sys.stderr)
        return 1

    if args.json:
        print(json.dumps({"ok": True, "jar": str(jar), "svg": [str(p) for p in svgs]}, ensure_ascii=False))
    else:
        print("rendered %d svg in %s (jar=%s)" % (len(svgs), puml_dir, jar))
    return 0


if __name__ == "__main__":
    sys.exit(main())
