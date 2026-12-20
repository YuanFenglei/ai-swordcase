"""Local event history. Only candidate domains are tracked, never paths or request bodies."""
import sqlite3
import threading
import time
from datetime import datetime
from contextlib import closing

class Journal:
    def __init__(self,folder):
        self.path=folder/'history.sqlite3'
        self.guard=threading.Lock()
        self.error=''
        self.cleanup=0
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('CREATE TABLE IF NOT EXISTS events (id INTEGER PRIMARY KEY, stamp REAL, kind TEXT, host TEXT, title TEXT, detail TEXT)')
            db.execute('CREATE INDEX IF NOT EXISTS event_time ON events(stamp)')
            db.commit()

    def write(self,kind,host,title,detail='',stamp=None):
        try:
            with self.guard, closing(sqlite3.connect(self.path,timeout=1)) as db:
                now=time.time()
                db.execute('INSERT INTO events(stamp,kind,host,title,detail) VALUES (?,?,?,?,?)',
                           (stamp or now,kind,host,title,detail))
                if now>=self.cleanup:
                    db.execute('DELETE FROM events WHERE stamp < ?',(now-30*86400,))
                    self.cleanup=now+3600
                db.commit()
                self.error=''
        except (OSError,sqlite3.Error):
            self.error='历史记录写入失败，请检查磁盘'

    def read(self,scope='',q='',before=0):
        sql='SELECT id,stamp,kind,host,title,detail FROM events WHERE stamp>=?'
        args=[time.time()-30*86400]
        if scope=='route':
            sql+=' AND kind!="system"'
        elif scope=='system':
            sql+=' AND kind="system"'
        elif scope=='issue':
            sql+=' AND kind IN ("warn","miss")'
        if q:
            sql+=' AND instr(lower(host||" "||title||" "||detail),lower(?))>0'
            args.append(q[:160])
        if before:
            sql+=' AND id<?'
            args.append(before)
        with closing(sqlite3.connect(self.path)) as db:
            rows=db.execute(sql+' ORDER BY id DESC LIMIT 101',args).fetchall()
        return dict(error=self.error,more=len(rows)>100,rows=rows[:100])

class Evidence:
    def __init__(self,journal,is_hk):
        self.write=journal.write
        self.is_hk=is_hk
        self.live={}
        self.origins={}
        self.reasons={}

    def blocked(self,host,reason):
        if self.reasons.get(host)!=reason:
            self.write('warn',host,'暂未转发',reason)
            self.reasons[host]=reason

    def changed(self,active):
        for h in list(self.live):
            if h not in active and self.live[h]['hk']:
                if not self.live[h]['ok']:
                    self.write('miss',h,'香港转发未验证','有效期内未采样到符合条件的新连接')
                self.write('route',h,'已撤销临时规则','等待新连接验证原线路')
                self.live[h]=dict(hk=False,after=time.time(),ok=False,seen=set())
        for h in active:
            if h not in self.live or not self.live[h]['hk']:
                self.live[h]=dict(hk=True,after=time.time(),ok=False,seen=set())
                self.write('route',h,'规则已加载','HomeSlowHK · 15 分钟，等待新连接')

    def observe(self,conns,previous,tracker,queue):
        now=time.time()
        for h,watch in list(self.live.items()):
            if not watch['hk'] and now-watch['after']>300:
                if not watch['ok']:
                    self.write('miss',h,'恢复未验证','撤销后 5 分钟内未采样到符合条件的新连接')
                del self.live[h]
        for c in conns:
            h=(c['metadata'].get('host') or '').lower().rstrip('.')
            chains=c.get('chains') or []
            if h in tracker.windows and c.get('rule')=='Match' and '其他国外' in chains:
                self.origins[h]=' → '.join(reversed(chains))
            watch=self.live.get(h)
            if not watch:
                continue
            try:
                started=datetime.fromisoformat(c['start'].replace('Z','+00:00')).timestamp()
            except (KeyError,TypeError,ValueError,AttributeError):
                continue
            if started<=watch['after']:
                continue
            rule=c.get('rule','')
            payload=c.get('rulePayload','')
            key=(rule,payload,tuple(chains))
            if key in watch['seen']:
                continue
            watch['seen'].add(key)
            ok=(rule=='RuleSet' and payload=='HomeSlowHK' and '香港专线' in chains and
                bool(chains) and self.is_hk(chains[0])) if watch['hk'] else (
                rule=='Match' and '其他国外' in chains and '香港专线' not in chains)
            if ok:
                watch['ok']=True
            title=('已确认转香港' if watch['hk'] else '已确认恢复兜底') if ok else '新连接与预期不符'
            detail=f'{rule} {payload} · '+(' → '.join(reversed(chains)) or '未知线路')
            self.write('ok' if ok else 'warn',h,title,detail)
        for h,(age,size) in tracker.windows.items():
            if h in queue and previous.get(h,(0,0))[0]<30:
                self.write('route',h,'持续慢速触发',f'{age:.0f} 秒 · {queue[h]} KB/s · '+self.origins.get(h,'其他国外'))
        for h,(age,size) in previous.items():
            if h not in tracker.windows:
                if 10<=age<30:
                    self.write('skip',h,'未满 30 秒',f'持续 {age:.0f} 秒 · 平均 {size/age/1024:.1f} KB/s · 采样中断、连接结束或速率离开阈值')
                self.origins.pop(h,None)
                self.reasons.pop(h,None)

