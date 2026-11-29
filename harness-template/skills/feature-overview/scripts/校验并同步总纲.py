# -*- coding: utf-8 -*-
"""功能总纲校验与同步（skills/feature-overview）。

校验 功能/看板.data.js 清单卡片与两处权威的一致性：
  1. counts：对 board 非空的卡片，比较卡片 counts 与 功能/{dir}/看板.data.js
     的 progress.todo/doing/done 三个数组长度；board 为空的卡片跳过 counts。
  2. 清单行：每张卡片（含 board 为空）必须在 功能/Index.md「功能清单」
     表格里有指向该 dir 的行。
  3. horizon：每张卡片必须明确标为 short/medium/long/pending。

纪律：脚本不生成 summary/note 措辞，不改 column/summary/note；--sync 只替换
counts 段与 meta.updated，其余文本（含注释、格式）原样保留。

用法（从库根运行）：
  python skills/feature-overview/scripts/校验并同步总纲.py [--check]
  python skills/feature-overview/scripts/校验并同步总纲.py --sync <dir或title>

exit：0 无漂移/同步成功；1 有漂移；2 --sync 找不到卡片或同步目标无子看板。
"""
from __future__ import print_function

import argparse
import io
import json
import tempfile
import os
import re
import sys
from datetime import date

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))  # skills/feature-overview/scripts/ → 库根
FEAT_DIR = os.path.join(ROOT, "功能")
HUB_PATH = os.path.join(FEAT_DIR, "看板.data.js")
INDEX_PATH = os.path.join(FEAT_DIR, "Index.md")
sys.path.insert(0, os.path.join(ROOT, "工具"))
from board_data import parse_board_text

COLUMNS = ("todo", "doing", "done")
HORIZONS = ("short", "medium", "long", "pending")


def load_hub():
    with io.open(HUB_PATH, encoding="utf-8-sig") as stream:
        return parse_board_text(stream.read())


def load_feature_board(dir_name):
    with io.open(feature_board_path(dir_name), encoding="utf-8-sig") as stream:
        return parse_board_text(stream.read())


def feature_board_path(dir_name):
    return os.path.join(FEAT_DIR, dir_name.strip().strip("/"), "看板.data.js")


def progress_counts(board_obj):
    progress = board_obj.get("progress") or {}
    return {c: len(progress.get(c) or []) for c in COLUMNS}


def list_rows_with_dirs():
    """Index.md「功能清单」表格里出现的入口链接 dir 集合（带尾斜杠）。"""
    text = io.open(INDEX_PATH, encoding="utf-8").read()
    sec = text.split("## 功能清单", 1)
    if len(sec) < 2:
        return set()
    dirs = set()
    section = re.split(r"(?m)^## ", sec[1], maxsplit=1)[0]
    for m in re.finditer(r"\[[^\]]*\]\(([^)]+?/)\)", section):
        dirs.add(m.group(1))
    return dirs


def card_key_dir(card):
    return (card.get("dir") or "").strip()


def collect_drift(cards):
    """返回漂移条目列表：{id, kind, expect, actual}。"""
    drift = []
    listed = list_rows_with_dirs()
    for card in cards:
        cid = card.get("id")
        d = card_key_dir(card)
        if card.get("horizon") not in HORIZONS:
            drift.append({"id": cid, "kind": "horizon",
                          "expect": "short / medium / long / pending",
                          "actual": card.get("horizon")})
        if d and d not in listed:
            drift.append({"id": cid, "kind": "清单缺行",
                          "expect": "Index.md 功能清单含 (%s)" % d,
                          "actual": "无该行"})
        if (card.get("board") or "").strip() == "":
            continue  # 无子看板：counts 手工维护，只查清单行
        path = feature_board_path(d)
        if not os.path.isfile(path):
            drift.append({"id": cid, "kind": "子看板缺失",
                          "expect": os.path.relpath(path, ROOT), "actual": "文件不存在"})
            continue
        try:
            actual = progress_counts(load_feature_board(d))
        except Exception as e:
            drift.append({"id": cid, "kind": "子看板解析失败",
                          "expect": "可解析的 window.BOARD_DATA", "actual": str(e)})
            continue
        want = card.get("counts") or {}
        if not isinstance(want, dict):
            drift.append({"id": cid, "kind": "counts", "expect": actual, "actual": want})
            continue
        for c in COLUMNS:
            if type(want.get(c)) is not int or want[c] != actual[c]:
                drift.append({"id": cid, "kind": "counts.%s" % c,
                              "expect": actual[c], "actual": want.get(c)})
    for directory in sorted(listed - {card_key_dir(card) for card in cards}):
        drift.append({"id": directory, "kind": "总纲缺卡",
                      "expect": "清单中的功能有总纲卡片", "actual": "无该卡片"})
    return drift


def find_card(cards, name):
    key = name.strip().strip("/")
    for card in cards:
        if card_key_dir(card).strip("/") == key:
            return card
    for card in cards:
        if (card.get("title") or "") == name.strip():
            return card
    for card in cards:
        if (card.get("id") or "") == name.strip():
            return card
    return None


def sync_counts(name):
    """只替换指定卡片的 counts 段与 meta.updated；其余文本原样保留。"""
    with io.open(HUB_PATH, encoding="utf-8", newline="") as stream:
        text = stream.read()
    spans = {}
    cards = parse_board_text(text, spans).get("features") or []
    card = find_card(cards, name)
    if not card:
        print("找不到卡片：%s（按 dir/title/id 均未命中）" % name)
        return 2
    if (card.get("board") or "").strip() == "":
        print("卡片 %s 无子看板（board 为空），counts 手工维护，--sync 不适用。" % card.get("id"))
        return 2
    actual = progress_counts(load_feature_board(card_key_dir(card)))

    index = cards.index(card)
    changes = []
    for key in COLUMNS:
        span = spans.get(("features", index, "counts", key))
        if span is None:
            print("卡片 %s 缺少 counts.%s，未写入。" % (card.get("id"), key))
            return 2
        start, end = span
        if text[start:end] != str(actual[key]):
            changes.append((start, end, str(actual[key])))
    if not changes:
        print("卡片 %s 的 counts 已一致，无需写入。" % card.get("id"))
        return 0

    updated = spans.get(("meta", "updated"))
    if updated:
        changes.append((*updated, json.dumps(str(date.today()))))
    out = text
    for start, end, replacement in sorted(changes, reverse=True):
        out = out[:start] + replacement + out[end:]
    descriptor, temp_name = tempfile.mkstemp(dir=os.path.dirname(HUB_PATH))
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8", newline="") as stream:
            stream.write(out)
        with io.open(HUB_PATH, encoding="utf-8", newline="") as stream:
            if stream.read() != text:
                print("总纲在同步期间已更新，请重试。")
                return 2
        os.replace(temp_name, HUB_PATH)
    finally:
        if os.path.exists(temp_name):
            os.unlink(temp_name)
    print("卡片 %s：%s → %s" % (card.get("id"), card.get("counts"), actual))
    return 0


def main():
    ap = argparse.ArgumentParser(description="功能总纲（功能/看板.data.js）一致性校验与 counts 同步")
    ap.add_argument("--check", action="store_true", help="查漂移（默认）；有漂移 exit 1")
    ap.add_argument("--sync", metavar="DIR或TITLE", help="只同步该卡片 counts 与 meta.updated")
    args = ap.parse_args()

    if args.sync:
        sys.exit(sync_counts(args.sync))

    cards = (load_hub().get("features") or [])
    drift = collect_drift(cards)
    print("总纲卡片 %d 张；漂移 %d 条。" % (len(cards), len(drift)))
    for x in drift:
        print("  [%s] %s：期望 %s，实际 %s" % (x["id"], x["kind"], x["expect"], x["actual"]))
    if drift:
        print("有漂移。counts 漂移可用 --sync <dir或title> 只同步计数；清单缺行需人工补 Index.md。")
        sys.exit(1)
    print("无漂移。")
    sys.exit(0)


if __name__ == "__main__":
    main()
