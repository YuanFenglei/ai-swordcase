#!/usr/bin/env python3
"""只搜索经验索引元数据；命中后由调用者点读原文，不加载全部正文。"""
import argparse
import collections
import json
import re
import sys
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[2]
CATALOG = Path(__file__).with_name('条目.json')
FACETS = {'priority': 'priority', 'scene': 'scenes', 'domain': 'domains', 'function': 'functions'}


def parse_args():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('query', nargs='?', default='', help='空格分词：词间AND，每个词可命中标题/触发词/摘要/分类；不搜索全文')
    p.add_argument('--kind', choices=['自动', '经验', '偏好', '公理'], default='自动', help='默认经验及明确偏好优先；未命中才搜公理')
    for name in FACETS:
        p.add_argument('--'+name, action='append', default=[], help='精确分类值，可重复（同维OR、跨维AND）')
    p.add_argument('--id', help='精确稳定ID或旧ID；用于条目追溯')
    p.add_argument('--limit', type=int, default=5, help='最多显示条数，1至50，默认5')
    p.add_argument('--include-history', action='store_true', help='包含历史条目；历史只作追溯')
    p.add_argument('--facets', action='store_true', help='仅列出当前筛选结果的各维度及数量，再用维度下钻')
    p.add_argument('--json', action='store_true', help='结构化输出')
    p.add_argument('--check', action='store_true', help='核对索引字段、唯一ID、来源文件与标题锚点')
    args = p.parse_args()
    if not 1 <= args.limit <= 50:
        p.error('--limit 必须是1至50')
    return args


def anchor(text):
    text = re.sub(r'[`*_~]', '', text.strip().lower())
    text = re.sub(r'[^\w\-\s\u4e00-\u9fff]', '', text)
    return re.sub(r'\s+', '-', text)


def check(entries):
    errors, seen, headings = [], set(), {}
    required = {'id', 'kind', 'title', 'source', 'priority', 'scenes', 'domains', 'functions', 'triggers', 'condition', 'summary', 'status', 'evidence'}
    for e in entries:
        ident = e.get('id', '<missing>')
        if missing := required - e.keys():
            errors.append(f'{ident}: 缺字段 {sorted(missing)}')
            continue
        if ident in seen:
            errors.append(f'{ident}: 重复ID')
        seen.add(ident)
        if e['kind'] not in {'经验', '公理', '偏好'} or e['priority'] not in {'P0', 'P1', 'P2'} or e['status'] not in {'current', 'historical'}:
            errors.append(f'{ident}: 非法枚举值')
        for f in ('scenes', 'domains', 'functions', 'triggers'):
            if not isinstance(e[f], list) or not e[f] or not all(isinstance(v, str) and v for v in e[f]):
                errors.append(f'{ident}: {f} 需非空字符串列表')
        source, _, fragment = e['source'].partition('#')
        path = (ROOT / unquote(source)).resolve()
        if not path.is_relative_to(ROOT) or not path.is_file():
            errors.append(f'{ident}: 来源不存在或超出工作区 {source}')
        elif fragment:
            if source not in headings:
                content = path.read_text(encoding='utf-8-sig')
                headings[source] = {anchor(m.group(1)) for m in re.finditer(r'^#{1,6}\s+(.+)$', content, re.M)}
            if anchor(unquote(fragment)) not in headings[source]:
                errors.append(f'{ident}: 来源锚点不存在 {fragment}')
    return errors


def score(entry, terms):
    fields = [(' '.join(entry['triggers']), 6), (entry['title'], 4),
              (' '.join(entry['scenes'] + entry['domains'] + entry['functions']), 2),
              (entry['condition'] + ' ' + entry['summary'], 1)]
    result = 0
    for term in terms:
        weights = [w for content, w in fields if term in content.casefold()]
        if not weights:
            return None
        result += max(weights)
    return result


def select(entries, args):
    terms = args.query.casefold().split()
    found = []
    for e in entries:
        if e['status'] == 'historical' and not args.include_history:
            continue
        if args.id and args.id not in [e['id']] + e.get('legacy_ids', []):
            continue
        if args.kind != '自动' and e['kind'] != args.kind:
            continue
        if any(values and not set(values).intersection([e[field]] if isinstance(e[field], str) else e[field])
               for arg, field in FACETS.items() if (values := getattr(args, arg))):
            continue
        value = score(e, terms)
        if value is not None:
            found.append((value, e))
    fallback = False
    if args.kind == '自动' and not args.id:
        direct = [pair for pair in found if pair[1]['kind'] != '公理']
        if direct:
            found = direct
        else:
            found = [pair for pair in found if pair[1]['kind'] == '公理']
            fallback = bool(found)
    found.sort(key=lambda pair: (-pair[0], pair[1]['priority'], pair[1]['title']))
    return [e for _, e in found], fallback


def main():
    args = parse_args()
    try:
        entries = json.loads(CATALOG.read_text(encoding='utf-8-sig'))['entries']
    except (OSError, ValueError, KeyError) as exc:
        print(f'索引读取失败：{exc}', file=sys.stderr)
        return 2
    if args.check:
        errors = check(entries)
        print(json.dumps({'checked': len(entries), 'errors': errors}, ensure_ascii=False, indent=2))
        return 1 if errors else 0
    for arg, field in FACETS.items():
        valid = {v for e in entries for v in ([e[field]] if isinstance(e[field], str) else e[field])}
        invalid = set(getattr(args, arg)) - valid
        if invalid:
            print(f'未知 --{arg} 值：{sorted(invalid)}；使用 --facets 查看分类。', file=sys.stderr)
            return 2
    found, fallback = select(entries, args)
    result = dict(total=len(found), returned=min(len(found), args.limit), has_more=len(found)>args.limit,
                  axiom_fallback=fallback, entries=found[:args.limit])
    if args.facets:
        result = {'total': len(found), 'axiom_fallback': fallback, 'facets': {
            name: dict(sorted(collections.Counter(v for e in found for v in ([e[field]] if isinstance(e[field], str) else e[field])).items()))
            for name, field in FACETS.items()}}
    if args.json or args.facets:
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0
    print(f'命中 {result["total"]} 条，显示 {result["returned"]} 条。' + (' 本轮为公理兜底。' if fallback else ''))
    for e in result['entries']:
        print(f'\n{e["id"]} [{e["kind"]}/{e["priority"]}/{e["status"]}] {e["title"]}')
        print('触发词：' + ' / '.join(e['triggers']))
        print('条件：' + e['condition'])
        print('场景：' + ' / '.join(e['scenes']) + '；领域：' + ' / '.join(e['domains']) + '；功能：' + ' / '.join(e['functions']))
        print('定位摘要：' + e['summary'])
        print('来源（相对工作区根）：' + e['source'])
    if result['has_more']:
        print('\n结果已截断；增加场景/领域/功能筛选下钻，或谨慎提高 --limit。')
    if not found:
        print('索引未命中不代表知识不存在；换更短触发词，或以 --kind 公理 搜索决策维度。不要把低置信度候选硬套。')
    return 0


if __name__ == '__main__':
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8')
    raise SystemExit(main())
