# -*- coding: utf-8 -*-
"""功能看板数据契约校验器（skills/board-contract）。

从工作区根目录校验两类看板数据，输出逐条 PASS/FAIL/WARN 中文报告，末尾汇总计数；
有任何 FAIL 时 exit 1，全绿（WARN 不算 FAIL）exit 0。

两域：
  board     功能/*/看板.data.js（window.BOARD_DATA，容忍注释/非引号键/尾逗号）
  overview  功能/看板.data.js（透传 skills/feature-overview/scripts/校验并同步总纲.py --check）

用法（从工作区根目录运行）：
  python skills/board-contract/scripts/校验功能数据.py [--only board|overview]

纪律：纯标准库；只读不改任何数据文件。
"""
import argparse
import glob
import io
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))  # scripts → board-contract → skills → 库根
FEAT_DIR = os.path.join(ROOT, "功能")
OVERVIEW_SCRIPT = os.path.join(ROOT, "skills", "feature-overview", "scripts", "校验并同步总纲.py")

DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
BAD_HREF_SCHEMES = ("http:", "https:", "javascript:", "data:")

RESULTS = []


def report(domain, level, path, loc, msg):
    RESULTS.append({
        "domain": domain, "level": level,
        "file": os.path.relpath(path, ROOT).replace("\\", "/") if path else "-",
        "loc": loc, "msg": msg,
    })


def ok(domain, path, loc, msg):
    report(domain, "PASS", path, loc, msg)


def bad(domain, path, loc, msg):
    report(domain, "FAIL", path, loc, msg)


def warn(domain, path, loc, msg):
    report(domain, "WARN", path, loc, msg)


sys.path.insert(0, os.path.join(ROOT, "工具"))
from board_data import parse_board_text


def _is_nonempty_str(v):
    return isinstance(v, str) and v.strip() != ""


def _check_progress_entry(path, col, idx, item):
    loc = "progress.%s[%d]" % (col, idx)
    if not isinstance(item, dict):
        bad("board", path, loc, "条目必须是对象")
        return
    if not _is_nonempty_str(item.get("title")):
        bad("board", path, loc + ".title", "title 必填且非空")
    else:
        ok("board", path, loc + ".title", "title 非空")
    if "kind" in item:
        if item["kind"] in ("feature", "bug"):
            ok("board", path, loc + ".kind", "kind=%s 合法" % item["kind"])
        else:
            bad("board", path, loc + ".kind",
                'kind 只能是 "feature"/"bug"，实际 %r' % (item["kind"],))
    if "task" in item:
        t = item["task"]
        if isinstance(t, str) and t.startswith("tasks/"):
            ok("board", path, loc + ".task", "task 指针合法: %s" % t)
        else:
            bad("board", path, loc + ".task", 'task 必须是字符串且以 "tasks/" 开头，实际 %r' % (t,))


def _check_arch(path, arch):
    if not isinstance(arch, dict):
        bad("board", path, "arch", "arch 必须是对象")
        return
    nodes = arch.get("nodes")
    if nodes is None:
        return
    if not isinstance(nodes, list):
        bad("board", path, "arch.nodes", "nodes 必须是数组")
        return
    ids = set()
    for i, n in enumerate(nodes):
        loc = "arch.nodes[%d]" % i
        if not isinstance(n, dict):
            bad("board", path, loc, "节点必须是对象")
            continue
        nid = n.get("id")
        if not _is_nonempty_str(nid):
            bad("board", path, loc + ".id", "id 必填且非空")
        else:
            ids.add(nid)
        if not _is_nonempty_str(n.get("label")):
            bad("board", path, loc + ".label", "label 必填且非空")
        for k in ("col", "row"):
            v = n.get(k)
            if isinstance(v, bool) or not isinstance(v, int):
                bad("board", path, "%s.%s" % (loc, k), "%s 必须是整数，实际 %r" % (k, v))
        if _is_nonempty_str(nid) and _is_nonempty_str(n.get("label")) \
                and all(isinstance(n.get(k), int) and not isinstance(n.get(k), bool) for k in ("col", "row")):
            ok("board", path, loc, "节点 %s 结构完整" % nid)
    edges = arch.get("edges")
    if edges is None:
        return
    if not isinstance(edges, list):
        bad("board", path, "arch.edges", "edges 必须是数组")
        return
    for i, e in enumerate(edges):
        loc = "arch.edges[%d]" % i
        if not isinstance(e, dict):
            bad("board", path, loc, "边必须是对象")
            continue
        problems = [k for k in ("from", "to") if e.get(k) not in ids]
        if problems:
            bad("board", path, loc,
                "端点不在 nodes id 集合内: %s" % ", ".join("%s=%r" % (k, e.get(k)) for k in problems))
        else:
            ok("board", path, loc, "边 %s→%s 端点闭合" % (e.get("from"), e.get("to")))


def _check_flows(path, flows):
    if not isinstance(flows, list):
        bad("board", path, "flows", "flows 必须是数组")
        return
    for i, f in enumerate(flows):
        loc = "flows[%d]" % i
        if not isinstance(f, dict):
            bad("board", path, loc, "流程必须是对象")
            continue
        if not _is_nonempty_str(f.get("name")):
            bad("board", path, loc + ".name", "name 必填且非空")
        steps = f.get("steps")
        if not isinstance(steps, list):
            bad("board", path, loc + ".steps", "steps 必须是数组")
            continue
        for j, s in enumerate(steps):
            sloc = "%s.steps[%d]" % (loc, j)
            if not isinstance(s, dict) or not _is_nonempty_str(s.get("title")):
                bad("board", path, sloc + ".title", "step.title 必填且非空")
            else:
                ok("board", path, sloc, "step 合法: %s" % s["title"])
        if _is_nonempty_str(f.get("name")):
            ok("board", path, loc, "流程 %s 含 %d 步" % (f["name"], len(steps)))


def _check_pages(path, board_dir, obj):
    """c4/behavior/decision 三段 pages：id 跨段唯一、title/src 必填、src 文件存在等。"""
    seen_ids = {}
    for seg in ("c4", "behavior", "decision"):
        seg_obj = obj.get(seg)
        if seg_obj is None:
            continue
        if not isinstance(seg_obj, dict):
            bad("board", path, seg, "%s 段必须是对象" % seg)
            continue
        pages = seg_obj.get("pages")
        if pages is None:
            continue
        if not isinstance(pages, list):
            bad("board", path, seg + ".pages", "pages 必须是数组")
            continue
        for i, p in enumerate(pages):
            loc = "%s.pages[%d]" % (seg, i)
            if not isinstance(p, dict):
                bad("board", path, loc, "页条目必须是对象")
                continue
            pid = p.get("id")
            if not _is_nonempty_str(pid):
                bad("board", path, loc + ".id", "page id 必填且非空")
            elif pid in seen_ids:
                bad("board", path, loc + ".id",
                    "page id 重复: %s（已在 %s 出现）" % (pid, seen_ids[pid]))
            else:
                seen_ids[pid] = seg
                ok("board", path, loc + ".id", "page id 唯一: %s" % pid)
            for k in ("title", "src"):
                if not _is_nonempty_str(p.get(k)):
                    bad("board", path, "%s.%s" % (loc, k), "%s 必填且非空" % k)
            if _is_nonempty_str(p.get("src")):
                sp = os.path.normpath(os.path.join(board_dir, p["src"].replace("/", os.sep)))
                if os.path.isfile(sp):
                    ok("board", path, loc + ".src", "src 文件存在: %s" % p["src"])
                else:
                    bad("board", path, loc + ".src",
                        "src 指向的文件不存在（相对看板所在目录解析）: %s" % p["src"])
            if "seeAlso" in p:
                see = p["seeAlso"]
                if not isinstance(see, list):
                    bad("board", path, loc + ".seeAlso", "seeAlso 必须是数组")
                else:
                    for j, item in enumerate(see):
                        sloc = "%s.seeAlso[%d]" % (loc, j)
                        href = item.get("href") if isinstance(item, dict) else None
                        if not _is_nonempty_str(href):
                            bad("board", path, sloc + ".href", "href 必填且非空")
                        elif href.lower().startswith(BAD_HREF_SCHEMES):
                            bad("board", path, sloc + ".href",
                                "href 禁止 http/https/javascript/data 协议: %s" % href)
                        else:
                            ok("board", path, sloc + ".href", "href 协议合法: %s" % href)
            for k in ("legend", "evidence"):
                if k not in p:
                    continue
                v = p[k]
                if isinstance(v, str) or (isinstance(v, list) and all(isinstance(x, str) for x in v)):
                    ok("board", path, "%s.%s" % (loc, k), "%s 格式合法" % k)
                else:
                    bad("board", path, "%s.%s" % (loc, k),
                        "%s 必须是字符串数组或单字符串，实际 %s" % (k, type(v).__name__))


def check_board_file(path):
    board_dir = os.path.dirname(path)
    try:
        obj = parse_board_text(io.open(path, encoding="utf-8-sig").read())
    except Exception as e:
        bad("board", path, "(文件级)", "看板数据解析失败: %s" % e)
        return
    if not isinstance(obj, dict):
        bad("board", path, "(文件级)", "BOARD_DATA 顶层必须是对象")
        return

    meta = obj.get("meta")
    if not isinstance(meta, dict):
        bad("board", path, "meta", "meta 必填且为对象")
    else:
        for k in ("feature", "updated"):
            if _is_nonempty_str(meta.get(k)):
                ok("board", path, "meta." + k, "%s=%s" % (k, meta[k]))
            else:
                bad("board", path, "meta." + k, "meta.%s 必填且非空" % k)
        upd = meta.get("updated")
        if _is_nonempty_str(upd):
            if DATE_RE.match(upd):
                ok("board", path, "meta.updated", "日期格式合法: %s" % upd)
            else:
                bad("board", path, "meta.updated", "须为 YYYY-MM-DD，实际 %r" % upd)

    progress = obj.get("progress")
    if not isinstance(progress, dict):
        bad("board", path, "progress", "progress 必填且为对象")
    else:
        for col in ("todo", "doing", "done"):
            v = progress.get(col)
            if not isinstance(v, list):
                bad("board", path, "progress." + col, "progress.%s 必填且为数组" % col)
            else:
                ok("board", path, "progress." + col, "%s 列共 %d 条" % (col, len(v)))
                for i, item in enumerate(v):
                    _check_progress_entry(path, col, i, item)

    if obj.get("arch") is not None:
        _check_arch(path, obj["arch"])
    if obj.get("flows") is not None:
        _check_flows(path, obj["flows"])
    _check_pages(path, board_dir, obj)


def run_board_domain():
    files = sorted(glob.glob(os.path.join(FEAT_DIR, "*", "看板.data.js")))
    if not files:
        warn("board", FEAT_DIR, "(扫描)", "未发现任何 功能/*/看板.data.js（初始化阶段属正常）")
        return
    for f in files:
        check_board_file(f)
    ok("board", FEAT_DIR, "(扫描)", "共扫描 %d 个功能看板数据文件" % len(files))


def run_overview_domain():
    if not os.path.isfile(OVERVIEW_SCRIPT):
        bad("overview", OVERVIEW_SCRIPT, "(调用)", "总纲校验脚本不存在")
        return
    try:
        proc = subprocess.run(
            [sys.executable, OVERVIEW_SCRIPT, "--check"],
            cwd=ROOT, env=dict(os.environ, PYTHONIOENCODING="utf-8"),
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    except Exception as e:
        bad("overview", OVERVIEW_SCRIPT, "(调用)", "子进程拉起失败: %s" % e)
        return
    out = proc.stdout.decode("utf-8", errors="replace").strip()
    hub = os.path.join(FEAT_DIR, "看板.data.js")
    if proc.returncode == 0:
        ok("overview", hub, "校验并同步总纲.py --check", "exit 0；输出: %s" % out.replace("\n", " / "))
    else:
        bad("overview", hub, "校验并同步总纲.py --check",
            "exit %d；输出: %s" % (proc.returncode, out.replace("\n", " / ")))


DOMAINS = {
    "board": ("功能看板 BOARD_DATA", run_board_domain),
    "overview": ("功能总纲", run_overview_domain),
}


def main():
    ap = argparse.ArgumentParser(description="功能看板数据契约校验器：校验 功能看板 / 功能总纲")
    ap.add_argument("--only", choices=sorted(DOMAINS), help="只校验单个域：board|overview")
    args = ap.parse_args()

    if sys.stdout.encoding and sys.stdout.encoding.lower() != "utf-8":
        try:
            sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        except Exception:
            pass

    names = [args.only] if args.only else ["board", "overview"]
    for name in names:
        title, fn = DOMAINS[name]
        print("==== 域：%s（%s） ====" % (title, name))
        before = len(RESULTS)
        fn()
        seg = RESULTS[before:]
        for r in seg:
            print("[%s] %s | %s | %s" % (r["level"], r["file"], r["loc"], r["msg"]))
        np_ = sum(1 for r in seg if r["level"] == "PASS")
        nf = sum(1 for r in seg if r["level"] == "FAIL")
        nw = sum(1 for r in seg if r["level"] == "WARN")
        print("---- 本域小结：PASS %d / FAIL %d / WARN %d ----" % (np_, nf, nw))
        print()

    print("==== 汇总 ====")
    total_fail = 0
    for name in names:
        seg = [r for r in RESULTS if r["domain"] == name]
        np_ = sum(1 for r in seg if r["level"] == "PASS")
        nf = sum(1 for r in seg if r["level"] == "FAIL")
        nw = sum(1 for r in seg if r["level"] == "WARN")
        total_fail += nf
        print("%-10s PASS %d / FAIL %d / WARN %d" % (name, np_, nf, nw))
    if total_fail:
        print("结论：存在 %d 条 FAIL。" % total_fail)
        sys.exit(1)
    print("结论：全绿（无 FAIL）。")
    sys.exit(0)


if __name__ == "__main__":
    main()
