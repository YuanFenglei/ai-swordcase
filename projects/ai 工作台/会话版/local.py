"""Read-only desktop helpers. No chat content or application RPC."""
import json, sqlite3, subprocess, sys, uuid
from pathlib import Path
from datetime import datetime, timezone
from urllib.parse import unquote

ROOT=Path(__file__).resolve().parents[3]

def sessions(ids,db=None):
    if not ids:return {"rows":[]}
    db=db or Path.home()/'.gemini/antigravity/conversation_summaries.db'
    if not db.exists(): return {'rows':[], 'notice':'未找到 Antigravity 摘要库'}
    rows=[]
    sql='''select conversation_id,last_modified_time,workspace_uris,status,killed,not_fully_idle
           from conversation_summaries where conversation_id=?'''
    with sqlite3.connect(db.as_uri()+'?mode=ro',uri=True,timeout=.5) as con:
        for session_id in ids:
            row=con.execute(sql,(session_id,)).fetchone()
            if not row:continue
            key,ts,uris,status,killed,busy=row
            try:
                if not any(unquote(u).rstrip('/').casefold()==unquote(ROOT.as_uri()).casefold() for u in json.loads(uris)):continue
                key=str(uuid.UUID(key))
                dt=datetime.fromisoformat(ts).astimezone()
                state='未知'
                if killed:state='已中断'
                elif status=='CASCADE_RUN_STATUS_IDLE' and not busy:state='空闲'
                elif status=='CASCADE_RUN_STATUS_RUNNING':
                    state='运行中' if 0<=(datetime.now(timezone.utc)-dt).total_seconds()<600 else '待核实'
                rows.append(dict(id=key,activity=state))
            except (TypeError,ValueError):continue
    return {'rows':rows}

def preview(req):
    rel=req['file']
    file=(ROOT/rel).resolve()
    path=file.relative_to(ROOT).as_posix()
    if '.git' in file.parts or not path or ':' in path:raise ValueError('路径无效')
    if req['mode']=='diff':
        def git(*args):
            return subprocess.run(['git','--literal-pathspecs','-c','core.quotePath=false',*args],cwd=ROOT,
                stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=8,creationflags=subprocess.CREATE_NO_WINDOW)
        if not git('ls-files','--error-unmatch','--',path).returncode or git('cat-file','-e','HEAD:'+path).returncode==0:
            r=git('diff','--no-ext-diff','--no-textconv','HEAD','--',path)
            if r.returncode:raise ValueError('Git 差异读取失败')
            return dict(text=r.stdout[:300000].decode('utf8','replace')+('\n…已截断' if len(r.stdout)>300000 else '') or '相对 HEAD 无变化')
    if file.stat().st_size>12*1024*1024:raise ValueError('超过 12 MiB，请定位文件查看')
    b=file.read_bytes()
    if req['mode']=='image' and file.suffix.lower() in ['.png','.webp','.jpg','.jpeg','.gif']:
        import base64
        return dict(image='data:image/'+file.suffix[1:].replace('jpg','jpeg')+';base64,'+base64.b64encode(b).decode())
    if b'\0' in b[:4096]:return dict(text='二进制文件，请使用图片预览或定位文件')
    text=b[:300000].decode('utf8','replace')+('\n…已截断' if len(b)>300000 else '')
    if req['mode']=='diff':text='未跟踪文件\n'+'\n'.join('+'+s for s in text.splitlines())
    return dict(text=text)

if __name__=='__main__':
    try:
        print(json.dumps(sessions(json.load(sys.stdin)) if sys.argv[1]=='sessions' else preview(json.load(sys.stdin)),ensure_ascii=False))
    except Exception as e:print(json.dumps(dict(rows=[],notice=str(e))))
