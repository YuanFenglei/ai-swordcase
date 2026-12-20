"""Single-console HTTP relay. The isolated core listens on loopback only."""
import asyncio, ctypes as ct, http.client, json, os, secrets, socket, struct
import subprocess, threading, time
from pathlib import Path
from urllib.parse import quote
import psutil, yaml

HOST='192.168.31.90'
DEVICE='192.168.31.25'
MAC=bytes.fromhex('38c6ceadc073')
PORT=17891
EXE=Path(r'F:\clash verge\verge-mihomo.exe')
MODES=('自动','香港','日本','关闭')
URL='https://www.nintendo.com/'
DIR=Path(os.environ['LOCALAPPDATA'])/'HomeNetWatch'/'Switch'
PREF=DIR/'mode.txt'

def matches(address):
    if address!=DEVICE:
        return False
    ip=lambda x:struct.unpack('=I',socket.inet_aton(x))[0]
    mac=ct.create_string_buffer(8)
    size=ct.c_ulong(8)
    code=ct.windll.iphlpapi.SendARP(ip(address),ip(HOST),mac,ct.byref(size))
    return code==0 and size.value==6 and mac.raw[:6]==MAC

def nodes():
    result=[]
    for p in json.loads((DIR/'nodes.json').read_text('utf8')):
        result.append(dict(p,name='可可云 '+p['name'].split('|')[0]))
    base=Path(os.environ['APPDATA'])/'io.github.clash-verge-rev.clash-verge-rev'
    path=base/'profiles/RISDii9D044P.yaml'
    try:
        meta=yaml.safe_load((base/'profiles.yaml').read_text('utf8')) or {}
        for item in meta.get('items',[]):
            if item.get('name')=='Hitun' and item.get('file'):
                cand=base/'profiles'/item['file']
                if cand.exists():
                    path=cand
                    break
    except (OSError,KeyError,ValueError,yaml.YAMLError):
        pass
    try:
        allowed=('anytls','ssr','ss','trojan','vless','vmess','hysteria2')
        for p in yaml.safe_load(path.read_text('utf8'))['proxies']:
            name=p.get('name','')
            if p.get('type') in allowed and '倍率' not in name and '应急' not in name and any(r in name for r in ('香港','日本')):
                result.append(dict(p,name='Hitun '+name))
    except (OSError,KeyError,ValueError,yaml.YAMLError):
        pass
    return result

def freeport():
    with socket.socket() as s:
        s.bind(('127.0.0.1',0))
        return s.getsockname()[1]

def supervise(proc):
    # Windows job kills only this child if the tray app terminates the worker.
    k=ct.WinDLL('kernel32',use_last_error=True)
    k.CreateJobObjectW.restype=ct.c_void_p
    job=ct.c_void_p(k.CreateJobObjectW(None,None))
    limits=ct.create_string_buffer(144 if ct.sizeof(ct.c_void_p)==8 else 112)
    struct.pack_into('I',limits,16,0x2000)
    if not (job.value and k.SetInformationJobObject(job,9,limits,len(limits))
            and k.AssignProcessToJobObject(job,ct.c_void_p(int(proc._handle)))):
        err=ct.WinError(ct.get_last_error())
        if job.value:k.CloseHandle(job)
        raise err
    return job

class Core:
    def __init__(self):
        self.secret=secrets.token_hex(32)
        self.port=freeport()
        self.control=freeport()
        while self.port==self.control:self.control=freeport()
        self.proc=self.job=None
        self.items=nodes()

    def api(self,path,body=None,timeout=3):
        c=http.client.HTTPConnection('127.0.0.1',self.control,timeout=timeout)
        try:
            c.request('GET' if body is None else 'PUT','/'+path,
                      None if body is None else json.dumps(body),
                      {'Authorization':'Bearer '+self.secret,'Content-Type':'application/json'})
            r=c.getresponse()
            if r.status not in (200,204):raise OSError('core HTTP '+str(r.status))
            return json.loads(r.read() or '{}')
        finally:c.close()

    def start(self,mode):
        groups=[]
        for region in MODES[:3]:
            choices=[]
            for provider in ('可可云','Hitun'):
                names=[p['name'] for p in self.items if p['name'].startswith(provider+' ') and (region=='自动' or region in p['name'])]
                if not names:continue
                key=provider+' · '+region
                choices.append(key)
                groups.append(dict(name=key,type='url-test',proxies=names,url=URL,interval=600,lazy=True,tolerance=25,timeout=5000))
            groups.append(dict(name=region,type='fallback',proxies=choices,url=URL,interval=300,lazy=True,timeout=5000))
        groups.append(dict(name='Switch',type='select',proxies=list(MODES[:3])))
        cfg={'port':self.port,'allow-lan':False,'mode':'rule','ipv6':False,
             'external-controller':'127.0.0.1:'+str(self.control),'secret':self.secret,
             'log-level':'warning','profile':{'store-selected':False},'proxies':self.items,
             'proxy-groups':groups,'rules':['DST-PORT,80/443,Switch','MATCH,REJECT']}
        file=DIR/('run-'+secrets.token_hex(8)+'.json')
        file.write_text(json.dumps(cfg,ensure_ascii=False),encoding='utf8')
        try:
            self.proc=subprocess.Popen([str(EXE),'-d',str(DIR),'-f',str(file)],cwd=DIR,
                  creationflags=0x08000000,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            self.job=supervise(self.proc)
            for i in range(80):
                if self.proc.poll()!=None:raise RuntimeError('core exit')
                try:
                    self.select(mode)
                    ports={x.laddr.port for x in psutil.Process(self.proc.pid).net_connections('tcp') if x.status=='LISTEN' and x.laddr.ip=='127.0.0.1'}
                    if {self.port,self.control}<=ports:return
                except OSError:pass
                time.sleep(.1)
            raise TimeoutError()
        finally:file.unlink(missing_ok=True)

    def select(self,mode):
        self.api('proxies/Switch',{'name':mode})

    def current(self):
        ps=self.api('proxies')['proxies']
        key='Switch'
        for _ in range(5):
            if not ps[key].get('now'):break
            key=ps[key]['now']
        history=ps[key].get('history',[])
        return key,history[-1]['delay'] if history else None

    def close(self):
        if self.proc and self.proc.poll() is None:
            self.proc.terminate()
            self.proc.wait(timeout=5)
        if self.job:
            ct.windll.kernel32.CloseHandle(self.job)
            self.job=None

class Switch:
    def __init__(self):
        self.mode=PREF.read_text('utf8').strip() if PREF.exists() else '香港'
        if self.mode not in MODES:self.mode='关闭'
        self.status='启动中'
        self.node=''
        self.delay=None
        self.core=None
        self.clients=set()
        self.total=self.rate=self.last=0
        self.count=0
        self.lock=threading.Lock()

    def setmode(self,mode):
        if mode not in MODES:raise ValueError()
        with self.lock:
            PREF.write_text(mode,encoding='utf8')
            if self.mode!=mode:
                self.status='切换中'
                self.mode=mode

    def view(self):
        return dict(mode=self.mode,status=self.status,host=HOST,port=PORT,ip=DEVICE,
                    node=self.node,delay=self.delay,down=self.rate,total=self.total,
                    active=len(self.clients),count=self.count,last=self.last)

    async def relay(self,reader,writer):
        task=asyncio.current_task()
        try:
            addr=writer.get_extra_info('peername')[0]
            if addr!=DEVICE or len(self.clients)>=64 or self.status!='就绪':return
            self.clients.add(task)
            if not await asyncio.to_thread(matches,addr):return
            await self.forward(reader,writer)
        except (OSError,asyncio.IncompleteReadError,TimeoutError):pass
        finally:
            self.clients.discard(task)
            writer.close()

    async def forward(self,reader,writer):
        first=await asyncio.wait_for(reader.readexactly(4),8)
        if first not in (b'CONN',b'GET ',b'POST',b'HEAD',b'PUT ',b'OPTI',b'PATC',b'DELE'):return
        if self.status!='就绪' or not self.core or self.core.proc.poll()!=None:return
        src,dst=await asyncio.wait_for(asyncio.open_connection('127.0.0.1',self.core.port),3)
        self.count+=1
        self.last=time.time()
        dst.write(first)
        async def pump(r,w,download):
            while True:
                data=await asyncio.wait_for(r.read(65536),180)
                if not data:break
                w.write(data)
                if download:self.total+=len(data)
                await asyncio.wait_for(w.drain(),60)
        tasks=[asyncio.create_task(pump(reader,dst,False)),asyncio.create_task(pump(src,writer,True))]
        try:await asyncio.wait(tasks,return_when=asyncio.FIRST_COMPLETED)
        finally:
            for t in tasks:t.cancel()
            dst.close()
            await asyncio.gather(*tasks,return_exceptions=True)

    async def run(self):
        while True:
            if self.mode=='关闭':
                self.status='已关闭'
                await asyncio.sleep(.4)
                continue
            try:
                core=self.core=Core()
                applied=self.mode
                await asyncio.to_thread(core.start,applied)
                server=await asyncio.start_server(self.relay,HOST,PORT)
                async with server:
                    prev,t=self.total,time.monotonic()
                    while self.mode!='关闭':
                        if core.proc.poll()!=None:raise RuntimeError()
                        if applied!=self.mode:
                            applied=self.mode
                            await asyncio.to_thread(core.select,applied)
                        self.node,self.delay=await asyncio.to_thread(core.current)
                        if applied==self.mode:self.status='就绪'
                        await asyncio.sleep(1)
                        now=time.monotonic()
                        self.rate=round((self.total-prev)/(now-t))
                        prev,t=self.total,now
            except Exception as e:
                self.status='启动异常 · '+type(e).__name__+'，稍后重试'
            finally:
                for task in self.clients.copy():task.cancel()
                if self.core:self.core.close()
                self.core=None
                self.node=''
                self.delay=None
                self.rate=0
            if self.mode!='关闭':await asyncio.sleep(8)

    def start(self):
        asyncio.run(self.run())
