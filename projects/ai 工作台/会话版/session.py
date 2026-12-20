"""One compact, resumable snapshot per Codex conversation."""
import argparse, json, os, uuid
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
STORE = ROOT / '_local' / 'ai-sessions'

def update(args, store=STORE):
    key = str(uuid.UUID(args.session))
    path = store / key / 'events.json'
    data = json.loads(path.read_text('utf-8')) if path.exists() else dict(
        id=key, title='', goal='', nodes=[], decisions=[])
    if args.show:
        return data
    data['source'] = args.source or data.get('source') or ('Antigravity' if args.session == os.getenv('ANTIGRAVITY_CONVERSATION_ID') else 'Codex')
    now = datetime.now().astimezone().isoformat(timespec='seconds')
    for field in ('title','goal'):
        value = getattr(args,field)
        if value:
            if field == 'goal' and data[field] and data[field] != value:
                data['decisions'].append(dict(at=now, before=data[field], after=value,
                                              reason=args.reason or '调整会话目标'))
            data[field] = value
    if not data['title'] or not data['goal']:
        raise ValueError('首次登记需指定 --title 和 --goal')
    if args.change:
        before,after,reason = args.change
        data['decisions'].append(dict(at=now,before=before,after=after,reason=reason))
    if args.node:
        node = next((n for n in data['nodes'] if n['id']==args.node),None)
        if node is None:
            node = dict(id=args.node,title=args.node,status='待办',result='',files=[])
            data['nodes'].append(node)
        for field in ('status','result'):
            if getattr(args,field):
                node[field] = getattr(args,field)
        if args.files is not None:
            node['files'] = [str((ROOT / f).resolve(strict=True).relative_to(ROOT).as_posix()) for f in args.files]
        for k in ('purpose','parent','after','compare','line'):
            v=getattr(args,k)
            if v is not None: node[k]=v
        if node.get('compare'):
            import re
            if not re.fullmatch(r'https://github\.com/[\w.-]+/[\w.-]+/(compare|commit|pull)/[A-Za-z0-9._/-]+',node['compare']):
                raise ValueError('请提供 GitHub 的 compare、commit 或 pull 链接')
        ids={n['id']:n for n in data['nodes']}
        checked=set()
        def validate(k,stack):
            if k in checked:return
            if k not in ids or k in stack:raise ValueError('关系引用不存在或形成循环')
            n=ids[k]
            if n.get('parent'):validate(n['parent'],stack|{k})
            for a in n.get('after',[]):
                if a not in ids or ids[a].get('parent','')!=n.get('parent',''):raise ValueError('前驱必须在同层')
                validate(a,stack|{k})
            checked.add(k)
        for k in ids:validate(k,set())
        node['at'] = now
    elif args.status or args.result or args.files:
        raise ValueError('需指定 --node')
    data['updated'] = now
    path.parent.mkdir(parents=True,exist_ok=True)
    tmp = path.with_suffix('.tmp')
    tmp.write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n','utf-8')
    tmp.replace(path)
    return data

def parse(argv=None):
    p=argparse.ArgumentParser()
    p.add_argument('--session',default=os.getenv('ANTIGRAVITY_CONVERSATION_ID') or os.getenv('CODEX_THREAD_ID'))
    for k in ('title','goal','node','result','reason'):
        p.add_argument('--'+k)
    p.add_argument('--source',choices=['Codex','Antigravity'])
    for k in ('purpose','parent','compare'):
        p.add_argument('--'+k)
    p.add_argument('--line',choices=['时间轴','树型','分叉'])
    p.add_argument('--after',nargs='*')
    p.add_argument('--status',choices=['待办','进行中','待确认','受阻','已完成'])
    p.add_argument('--files',nargs='*')
    p.add_argument('--change',nargs=3,metavar=('原决定','新决定','原因'))
    p.add_argument('--show',action='store_true')
    a=p.parse_args(argv)
    if not a.session:
        p.error('未找到 CODEX_THREAD_ID，请用 --session 指定会话 UUID')
    return a

if __name__=='__main__':
    print(json.dumps(update(parse()),ensure_ascii=False,indent=2))
