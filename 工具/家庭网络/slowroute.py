"""Temporary exact-domain routes for sustained slow downloads on MATCH only."""
import ipaddress
import json
import re
import time
import threading
from collections import defaultdict

def eligible(host):
    if not host or len(host)>253 or host.endswith(('.cn','.local','.lan','.internal','.localhost')):
        return False
    try:
        ipaddress.ip_address(host)
        return False
    except ValueError:
        return bool(re.fullmatch(r'(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}',host))

class Tracker:
    def __init__(self):
        self.last={}
        self.windows={}
        self.t=None

    def feed(self,conns,t):
        previous,self.last=self.last,{}
        dt=t-self.t if self.t is not None else 0
        self.t=t
        sizes=defaultdict(int)
        for c in conns:
            if c.get('rule')!='Match' or '其他国外' not in c.get('chains',[]):
                continue
            host=(c['metadata'].get('host') or '').lower().rstrip('.')
            if not eligible(host):
                continue
            key=(host,c['id'])
            size=c['download']
            self.last[key]=size
            sizes[host]+=max(0,size-previous.get(key,size))
        windows={}
        ready={}
        if 0<dt<=6:
            for host,size in sizes.items():
                # Require sustained incoming data. Ignore idle sockets and small heartbeats.
                if not 8192<=size/dt<256*1024:
                    continue
                age,total=self.windows.get(host,(0,0))
                age+=dt
                total+=size
                windows[host]=(age,total)
                if age>=30:
                    ready[host]=round(total/age/1024)
        self.windows=windows
        return ready

class SlowRoutes:
    def __init__(self,folder,data,api,probe,log):
        self.file=folder/'homenet-slow.yaml'
        self.pref=data/'slow-enabled.json'
        self.enabled=not self.pref.exists() or self.pref.read_text()!='false'
        self.api,self.probe,self.log=api,probe,log
        self.tracker=Tracker()
        self.active={}
        self.cooldown={}
        self.dirty=True
        self.retry=0
        self.guard=threading.Lock()
        self.queue={}
        self.status='等待 Clash'
        self.lastcheck=0
        self.audit=None

    def toggle(self,on):
        with self.guard:
            if self.audit:
                self.audit.write('route','','自动分流已开启' if on else '自动分流已关闭')
            self.pref.write_text(json.dumps(on))
            self.enabled=on
            self.tracker=Tracker()
            self.queue={}
            if not on:
                self.active={}
                self.dirty=True
            self.retry=0

    def observe(self,conns):
        with self.guard:
            previous=self.tracker.windows
            if self.enabled:
                self.queue=self.tracker.feed(conns,time.monotonic())
            if self.audit:
                self.audit.observe(conns,previous,self.tracker,self.queue)
                for h in self.queue:
                    if h in self.cooldown:
                        self.audit.blocked(h,'撤销后 5 分钟冷却中')
                    elif h not in self.active and len(self.active)>=32:
                        self.audit.blocked(h,'已达到 32 个临时域名上限')

    def publish(self):
        tmp=self.file.with_suffix('.tmp')
        content='payload:\n'+''.join('  - DOMAIN,'+h+'\n' for h in sorted(self.active))
        tmp.write_text(content if self.active else 'payload: []\n',encoding='utf8')
        tmp.replace(self.file)
        self.api('providers/rules/HomeSlowHK',{'update':True})
        if self.api('providers/rules')['providers']['HomeSlowHK']['ruleCount']!=len(self.active):
            raise ValueError('rule count')
        self.dirty=False
        if self.audit:
            self.audit.changed(self.active)

    def step(self):
        t=time.monotonic()
        with self.guard:
            self.cooldown={k:v for k,v in self.cooldown.items() if v>t}
            for h,end in list(self.active.items()):
                if end<=t:
                    del self.active[h]
                    self.cooldown[h]=t+300
                    self.dirty=True
                    self.log(h+' · 临时香港分流到期')
            if self.tracker.t is None or t-self.tracker.t>6:
                self.queue={}
            pending={h:v for h,v in self.queue.items() if h not in self.active and h not in self.cooldown}
            if self.dirty:
                self.publish()
            if not self.enabled:
                self.status='已关闭'
                return
            if not pending and t-self.lastcheck<30:
                return
            if t<self.retry:
                return
            self.lastcheck=t
        self.retry=t+30
        rules=self.api('rules')['rules']
        if [(r['type'],r['payload'],r['proxy']) for r in rules[-3:]]!=[('GeoIP','cn','DIRECT'),('RuleSet','HomeSlowHK','香港专线'),('Match','','其他国外')] or self.api('configs')['mode']!='rule':
            self.status='等待双订阅规则模式'
            if self.audit:
                for h in pending:
                    self.audit.blocked(h,self.status)
            return
        self.status='监测中'
        if not pending:
            self.retry=0
            return
        if not self.probe():
            self.status='香港线路未通过复测'
            if self.audit:
                for h in pending:
                    self.audit.blocked(h,'香港节点或直连健康检查未通过')
            return
        with self.guard:
            if not self.enabled:
                return
            added=[]
            for h in pending:
                if h in self.queue and len(self.active)<32:
                    self.active[h]=time.monotonic()+900
                    self.dirty=True
                    added.append(h)
            if self.dirty:
                self.publish()
                for h in added:
                    self.log(f'{h} · {pending[h]} KB/s，临时规则已加载，等待新连接')
            self.retry=0

    def run(self):
        while True:
            try:
                self.step()
                time.sleep(1)
            except Exception as exc:
                if self.audit and self.status!='等待 Clash 规则接口':
                    for h in set(self.active)|set(self.queue)|{''}:
                        self.audit.write('warn',h,'规则更新或检查失败',type(exc).__name__+' · 等待重试')
                self.status='等待 Clash 规则接口'
                self.dirty=True
                time.sleep(5)

    def view(self):
        t=time.monotonic()
        return dict(enabled=self.enabled,status=self.status,
                    active={k:max(0,round(v-t)) for k,v in self.active.copy().items()})

