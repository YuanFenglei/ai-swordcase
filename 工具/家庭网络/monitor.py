import os, time, json, threading, secrets, subprocess, re, http.client, socket, ssl
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import quote
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from concurrent.futures import ThreadPoolExecutor
from collections import defaultdict, deque
import psutil, yaml
import ctypes, msvcrt
from slowroute import SlowRoutes
from routehistory import Journal, Evidence
from urllib.parse import urlsplit, parse_qs

root = Path(__file__).parent
config = Path(os.environ['APPDATA'])/'io.github.clash-verge-rev.clash-verge-rev'/'clash-verge.yaml'
cache = {}
def settings():
    stamp = config.stat().st_mtime_ns
    if stamp not in cache:
        data = yaml.safe_load(config.read_text(encoding='utf-8'))
        cache.clear()
        cache[stamp] = data
        return data
    return cache[stamp]

PIPE_DIR = '\\\\.\\pipe\\'

def controller_pipe(configured):
    try:
        return open(configured, 'r+b', buffering=0)
    except FileNotFoundError:
        # Verge can launch a different build with the same instance suffix.
        suffix = configured.rsplit('-', 1)[-1]
        if not re.fullmatch(r'[a-fA-F0-9]{64}', suffix):
            raise
        matches = [name for name in os.listdir(PIPE_DIR)
                   if name.startswith('verge-mihomo-') and name.endswith('-' + suffix)]
        if len(matches) != 1:
            raise
    stream = open(PIPE_DIR + matches[0], 'r+b', buffering=0)
    try:
        # Verify the connected server before sending the controller secret.
        pid = ctypes.c_ulong()
        handle = ctypes.c_void_p(msvcrt.get_osfhandle(stream.fileno()))
        if not ctypes.windll.kernel32.GetNamedPipeServerProcessId(handle, ctypes.byref(pid)):
            raise ctypes.WinError()
        if psutil.Process(pid.value).name().lower() != 'verge-mihomo.exe':
            raise PermissionError('Unexpected Clash pipe owner')
        return stream
    except Exception:
        stream.close()
        raise

class Pipe:
    def makefile(self,*args):
        return self.file

def api(path, body=None):
    cfg = settings()
    p = Pipe()
    data = json.dumps(body).encode() if body else b''
    method = 'PUT' if body else 'GET'
    for attempt in range(100):
        try:
            stream = controller_pipe(cfg['external-controller-pipe'])
            break
        except OSError as e:
            if e.errno!=22 or attempt==99:
                raise
            time.sleep(.02)
    with stream as p.file:
        p.file.write((f"{method} /{path} HTTP/1.1\r\nHost: localhost\r\nAuthorization: Bearer {cfg.get('secret','')}\r\nContent-Type: application/json\r\nContent-Length: {len(data)}\r\nConnection: close\r\n\r\n").encode()+data)
        r = http.client.HTTPResponse(p)
        r.begin()
        raw = r.read()
        if r.status not in (200,204):
            raise ValueError(r.status)
        return json.loads(raw or b'{}')

data_dir = Path(os.environ['LOCALAPPDATA'])/'HomeNetWatch'
data_dir.mkdir(exist_ok=True)
prefs = data_dir/'rules.json'
rules = json.loads(prefs.read_text()) if prefs.exists() else {}
lock = threading.RLock()
wake = threading.Event()
journal = Journal(data_dir)
events = deque(maxlen=100)
history = deque(maxlen=150)
state = dict(rows=[], nodes={}, apps=[], subs=[], status='正在检测', hint='等待首轮探测', network='', checked=0)
failures, switched, recoveries = {}, {}, {}
sub_alerts, sub_stale_warned = {}, set()
def log(msg):
    events.appendleft(time.strftime('%H:%M:%S')+'  '+msg)
    journal.write('system','',msg)

def route():
    cmd = """$r=Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Sort-Object {$_.RouteMetric+$_.InterfaceMetric} | Select-Object -First 1; [Console]::OutputEncoding=[Text.Encoding]::UTF8; Write-Output $r.InterfaceAlias; Write-Output $r.NextHop"""
    return subprocess.check_output(['powershell.exe','-NoProfile','-Command',cmd],creationflags=0x08000000,timeout=10).decode('utf8').strip().splitlines()

def ping(addr):
    result = subprocess.run(['ping','-n','3','-w','1200',addr],capture_output=True,
                            creationflags=0x08000000,timeout=8)
    replies = b'\n'.join(line for line in result.stdout.splitlines() if line.count(b'=')<3)
    samples = [('<1' if op==b'<' else int(ms)) for op,ms in
               re.findall(rb'([=<])\s*(\d+)\s*ms',replies,re.I)]
    if not samples:
        return None
    values = [1 if x=='<1' else x for x in samples]
    return dict(samples=samples,avg=round(sum(values)/len(values),1),sub=all(x=='<1' for x in samples))

def direct(host):
    info = dict(host=host,ok=False,steps={})
    started = time.perf_counter()
    def elapsed():
        return (time.perf_counter()-started)*1000
    def phase(key,fn,*args,**kwargs):
        info['phase']=key
        start=elapsed()
        try:
            return fn(*args,**kwargs)
        finally:
            info['steps'][key]=round(elapsed()-start,2)
    try:
        ctx = phase('init',ssl.create_default_context)
        ips = phase('dns',socket.getaddrinfo,host,443,0,socket.SOCK_STREAM)
        for family,kind,proto,_,addr in ips[:3]:
            info['ip']=addr[0]
            sock=socket.socket(family,kind,proto)
            sock.settimeout(4)
            try:
                phase('tcp',sock.connect,addr)
                break
            except OSError:
                sock.close()
                info['steps']['retry']=info['steps'].get('retry',0)+info['steps'].pop('tcp')
        else:
            raise ConnectionError()
        with sock, phase('tls',ctx.wrap_socket,sock,server_hostname=host) as conn:
            req=f'GET / HTTP/1.1\r\nHost: {host}\r\nUser-Agent: Python-urllib/3.13\r\nConnection: close\r\n\r\n'
            def read_response():
                conn.sendall(req.encode('ascii'))
                with http.client.HTTPResponse(conn) as response:
                    response.begin()
                    info['http']=response.status
                    response.read(1)
            phase('wait',read_response)
            info['ok']=200<=info['http']<400
    except Exception as err:
        info['error']=type(err).__name__
    info['total']=round(elapsed(),2)
    info['ping']=safe(ping,info['ip']) if info.get('ip') else None
    return info

providers = {}
provider_meta = {}
def inventory():
    p = api('proxies')['proxies']
    entries = api('providers/proxies')['providers']
    sources = {}
    meta = {}
    for name in ('Hitun','可可云','CHL'):
        entry = entries.get(name,{})
        PLIST = entry.get('proxies',[])
        meta[name] = {'count': len(PLIST), 'updatedAt': entry.get('updatedAt','')}
        if name in ('Hitun','可可云','CHL'):
            for node in PLIST:
                n = node['name']
                if n not in p:
                    sources[n] = name
                    p[n] = node
    providers.clear()
    providers.update(sources)
    provider_meta.clear()
    provider_meta.update(meta)
    return p

def delay(node):
    path = 'proxies/'+quote(node,safe='')+'/delay'
    if node in providers:
        path = 'providers/proxies/'+quote(providers[node],safe='')+'/'+quote(node,safe='')+'/healthcheck'
    for url in ['https://www.gstatic.com/generate_204','https://cp.cloudflare.com/generate_204']:
        try:
            ms = api(path+'?timeout=4500&url='+quote(url,safe=''))['delay']
            if ms > 0:
                return ms
        except ValueError as e:
            if e.args[0] not in (503,504):
                return -1
            continue
        except Exception:
            return -1

def safe(fn,*args):
    try:
        return fn(*args)
    except Exception:
        return None

def groups(proxies):
    return {k:v for k,v in proxies.items() if v['type']=='Selector' and k!='GLOBAL' and len(v['all'])>1}


POLICIES = {
    'GitHub': {
        'primary': '可可云 日本2',
        'area': '日本→Hitun新港',
        'tiers': [('keke', ('日本', '香港', '新加坡')), ('hitun', ('新加坡', '香港', '日本'))],
    },
    'YouTube': {
        'primary': '可可云 日本2',
        'area': '日本→Hitun港新',
        'tiers': [('keke', ('日本', '香港', '新加坡')), ('hitun', ('香港', '新加坡'))],
    },
    '国外视频': {
        'primary': '可可云 日本2',
        'area': '日本→Hitun港新',
        'tiers': [('keke', ('日本', '香港', '新加坡')), ('hitun', ('香港', '新加坡'))],
    },
    '其他国外': {
        'primary': '可可云 新加坡3',
        'area': '新加坡→Hitun新港',
        'tiers': [('keke', ('新加坡', '香港', '日本')), ('hitun', ('新加坡', '香港'))],
    },
    '香港专线': {
        'primary': '可可云 香港3',
        'area': '香港→Hitun港',
        'tiers': [('keke', ('香港',)), ('hitun', ('香港',))],
    },
    'Google 与 Gemini': {
        'primary': 'chl宽带',
        'area': 'CHL→日本',
        # 严格单区（仅日本，不跨区）
        'tiers': [('hitun', ('日本',)), ('keke', ('日本',))],
    },
    'OpenAI 与 ChatGPT': {
        'primary': 'chl宽带',
        'area': 'CHL→日本',
        # 严格单区（仅日本，不跨区）
        'tiers': [('keke', ('日本',)), ('hitun', ('日本',))],
    },
}
AREAS = {k: v['area'] for k, v in POLICIES.items()}

HITUN_PREFERRED = {
    '🇸🇬 Large 新加坡07', '🇸🇬 Large 新加坡03', '🇸🇬 Large 新加坡05',
    '🇸🇬 Large 新加坡09', '🇸🇬 Lil 新加坡05',
    '🇺🇸 Large 美国03', '🇺🇸 Lil 美国03', '🇺🇸 Lil 美国05',
    '🇯🇵 Large 日本03', '🇯🇵 Large 日本05', '🇯🇵 Large 日本06', '🇯🇵 Lil 日本05',
}
BAD_NODE_KEYWORDS = ('倍率', '10x', '官网', '未授权', '过期', '剩余', '升级', '客户端', '绑定', '重新导入', 'ke123')
TIER_CANDIDATE_LIMIT = 8

def is_compatible_fallback(p, n):
    v = p.get(n, {})
    if not v:
        return False
    if v.get('type') == 'Selector' and len(v.get('all', [])) == 1 and v.get('now') == 'COMPATIBLE':
        return True
    return v.get('type') in ('Compatible', 'Direct')

def provider_of(n):
    if '|' in n:
        return 'keke'
    if 'Large ' in n or 'Lil ' in n:
        return 'hitun'
    if n == 'chl宽带':
        return 'chl'
    return ''

def is_usable_node(p, n):
    if leaf(p, n) != n:
        return False
    low = n.lower()
    return not any(k in low for k in BAD_NODE_KEYWORDS)

def leaf(p,n):
    v = p.get(n,{})
    if v.get('type')=='Selector' and len(v['all'])==1:
        n = v['now']
        v = p.get(n,{})
    if not v or 'all' in v or v.get('type') in ('Direct','Reject','RejectDrop','Pass','Compatible'):
        return ''
    return n

def region(n):
    match = re.fullmatch(r'(?:🇯🇵 |🇺🇸 |🇸🇬 |🇭🇰 )?(?:Large |Lil )?(日本|美国|新加坡|香港)\d+(?:\|.*)?',n)
    if not match:
        return ''
    area = match[1]
    if n.startswith('🇯') or n.startswith('🇺') or n.startswith('🇸') or n.startswith('🇭'):
        if not n.startswith({'日本':'🇯🇵','美国':'🇺🇸','新加坡':'🇸🇬','香港':'🇭🇰'}[area]):
            return ''
    return area

def candidates_by_tier(p, name):
    policy = POLICIES.get(name)
    g = p.get(name, {})
    if not policy or not g:
        return []
    current = leaf(p, g.get('now', ''))
    seen = set()
    tier_lists = []
    for prov, regions in policy['tiers']:
        matched = []
        for n in g.get('all', []):
            if n in seen or n == current:
                continue
            if not is_usable_node(p, n) or provider_of(n) != prov:
                continue
            reg = region(n)
            if reg not in regions:
                continue
            matched.append((reg, n))
        if prov == 'hitun':
            matched.sort(key=lambda item: (regions.index(item[0]), item[1] not in HITUN_PREFERRED, 'Lil ' in item[1], item[1]))
        else:
            matched.sort(key=lambda item: (regions.index(item[0]), item[1]))
        picked = [n for _, n in matched[:TIER_CANDIDATE_LIMIT]]
        if picked:
            seen.update(picked)
            tier_lists.append(picked)
    return tier_lists

def candidates(p, name):
    return [n for tier in candidates_by_tier(p, name) for n in tier]

def choose(pool, p, gs, nodes):
    tier_queues = {k: candidates_by_tier(p, k) for k in gs if k in POLICIES and rules.get(k, True)}
    choices, results = {}, dict(nodes)
    deadline = time.monotonic() + 18
    max_tiers = max((len(v) for v in tier_queues.values()), default=0)
    for ti in range(max_tiers):
        if time.monotonic() > deadline:
            break
        batch = {k: q[ti] for k, q in tier_queues.items() if k not in choices and ti < len(q)}
        if not batch:
            break
        unknown = list(dict.fromkeys(n for q in batch.values() for n in q if n not in results))
        if unknown:
            results.update(zip(unknown, pool.map(delay, unknown)))
        for k, q in batch.items():
            ok = [(results[n], n) for n in q if (results.get(n) or 0) > 0]
            if ok:
                choices[k] = min(ok, key=lambda x: x[0])[1]
    return choices, results

def decide(name, now, backup, nodes, ok, t, fast=False):
    key = (name, now, backup)
    if not ok or not backup or now not in nodes or nodes[now] is not None or (nodes.get(backup) or 0) <= 0:
        failures.pop(key, None)
        return False
    n, last = failures.get(key, (0, -1000))
    if t - last >= 25:
        n = n + 1 if t - last < 90 else 1
        failures[key] = (n, t)
    threshold = 2 if fast else 3
    return n >= threshold and t - switched.get(name, -1000) >= 300

def check_subscriptions():
    empty_subs = []
    now_ts = time.time()
    for sub in ('可可云', 'Hitun'):
        info = provider_meta.get(sub)
        if not info:
            continue
        count = info.get('count', 0)
        if count == 0:
            empty_subs.append(sub)
            if sub_alerts.get(sub) != 'empty':
                sub_alerts[sub] = 'empty'
                log(f'{sub} 订阅为空，已依赖备用节点，请检查授权或重新导入')
        else:
            if sub_alerts.get(sub) == 'empty':
                sub_alerts[sub] = 'ok'
                log(f'{sub} 订阅已恢复（{count} 个节点）')
            if sub == 'Hitun' and sub not in sub_stale_warned:
                updated = info.get('updatedAt', '')
                try:
                    dt = datetime.fromisoformat(updated.replace('Z', '+00:00'))
                    if dt.year >= 2000 and (now_ts - dt.timestamp()) > 14 * 86400:
                        sub_stale_warned.add(sub)
                        log('Hitun 订阅已超过 14 天未更新，建议在 Clash Verge 刷新以保证二级兜底可用')
                except Exception:
                    pass
    return empty_subs

def build_subs(compat_groups, nodes, p):
    now_ts = time.time()
    items = []
    # 可可云
    kk_count = (provider_meta.get('可可云') or {}).get('count', 0)
    kk_compat = any(
        POLICIES.get(g, {}).get('primary', '').startswith('可可云')
        for g in compat_groups
    )
    if kk_count == 0 or kk_compat:
        items.append({'name': '可可云', 'state': 'bad', 'detail': '订阅为空或退化为直连', 'count': kk_count, 'action': 'keke_web'})
    else:
        items.append({'name': '可可云', 'state': 'good', 'detail': f'{kk_count} 节点', 'count': kk_count, 'action': 'keke_web'})
    # Hitun
    ht_info = provider_meta.get('Hitun') or {}
    ht_count = ht_info.get('count', 0)
    ht_updated = ht_info.get('updatedAt', '')
    ht_stale = False
    if ht_count > 0 and ht_updated:
        try:
            dt = datetime.fromisoformat(ht_updated.replace('Z', '+00:00'))
            ht_stale = dt.year >= 2000 and (now_ts - dt.timestamp()) > 14 * 86400
        except Exception:
            pass
    if ht_count == 0:
        items.append({'name': 'Hitun', 'state': 'bad', 'detail': '订阅为空', 'count': ht_count, 'action': 'hitun_web'})
    elif ht_stale:
        items.append({'name': 'Hitun', 'state': 'warn', 'detail': f'{ht_count} 节点 · 超过14天未更新', 'count': ht_count, 'action': 'hitun_web'})
    else:
        items.append({'name': 'Hitun', 'state': 'good', 'detail': f'{ht_count} 节点', 'count': ht_count, 'action': 'hitun_web'})
    # CHL
    chl_count = (provider_meta.get('CHL') or {}).get('count', 0)
    chl_bad = any(
        (p.get(g, {}).get('now') == 'chl宽带') and (nodes.get(g) is None)
        for g in nodes
    )
    if chl_count == 0 or chl_bad:
        items.append({'name': 'CHL', 'state': 'bad', 'detail': '节点无响应', 'count': chl_count, 'action': ''})
    else:
        items.append({'name': 'CHL', 'state': 'good', 'detail': '正常', 'count': chl_count, 'action': ''})
    return items

def inspect():
    iface,gw = route()
    state.update(network=iface,gw=gw)
    with ThreadPoolExecutor(8) as pool:
        probes = [pool.submit(safe,fn,arg) for fn,arg in [(ping,gw),(direct,'www.baidu.com'),(direct,'www.qq.com')]]
        p = safe(inventory) or {}
        gs = groups(p)
        mode = (safe(api,'configs') or {}).get('mode','')
        names = list(gs)
        compat_groups = [n for n in names if n in POLICIES and is_compatible_fallback(p, gs[n]['now'])]
        nodes = dict(zip(names,pool.map(delay,names)))
        for n in compat_groups:
            nodes[n] = None
        primary_targets = {}
        for name, g in gs.items():
            pol = POLICIES.get(name)
            if not pol or not rules.get(name, True):
                continue
            primary = pol['primary']
            if g['now'] != primary and primary in g.get('all', []) and not is_compatible_fallback(p, primary):
                primary_targets[name] = primary
        primary_futures = {k: pool.submit(delay, v) for k, v in primary_targets.items()}
        gateway,baidu,tencent = [f.result() for f in probes]
        details = [dict(host=gw,ip=gw,ping=gateway),baidu or {},tencent or {}]
        router,a,b = [(item.get('ping') or {}).get('avg') for item in details]
        web_a,web_b = [item.get('ok',False) for item in details[1:]]
        choices,results = choose(pool,p,gs,nodes)
        primary_delays = {k: f.result() for k, f in primary_futures.items()}
    empty_subs = check_subscriptions()
    rows = []
    now_mono = time.monotonic()
    with lock:
        for name,g in gs.items():
            now = g['now']
            enabled = bool(name in POLICIES and rules.get(name,True))
            backup = choices.get(name,'') if enabled else ''
            is_compat = name in compat_groups
            can_switch = bool(web_a and web_b and mode=='rule')
            if decide(name,now,backup,{**results,now:nodes[name]},can_switch,now_mono,fast=is_compat):
                try:
                    still_bad = is_compatible_fallback(p, now) or delay(now) is None
                    if still_bad and (delay(backup) or 0)>0 and api('configs')['mode']=='rule':
                        latest = inventory()
                        if latest[name]['now']==now and backup in candidates(latest,name) and (is_compatible_fallback(latest,now) or leaf(latest,now)==leaf(p,now)):
                            switched[name] = time.monotonic()
                            for rk in [k for k in recoveries if k[0]==name]:
                                recoveries.pop(rk, None)
                            api('proxies/'+quote(name,safe=''),{'name':backup})
                            if api('proxies')['proxies'][name]['now']!=backup:
                                raise ValueError()
                            reason = '（原线路退化为直连）' if is_compat else ''
                            log(f'{name} 已从 {now} 切换至 {backup}{reason}')
                            now,backup = backup,''
                            nodes[name] = results[now]
                            is_compat = False
                            if name in compat_groups:
                                compat_groups.remove(name)
                            wake.set()
                except Exception:
                    log(name+' 切换未确认，请检查 Clash')
            elif enabled and name in primary_targets and can_switch:
                primary = primary_targets[name]
                p_ms = primary_delays.get(name)
                rkey = (name, primary)
                if (p_ms or 0) > 0:
                    rn, rlast = recoveries.get(rkey, (0, -1000))
                    if now_mono - rlast >= 25:
                        rn = rn + 1 if now_mono - rlast < 90 else 1
                        recoveries[rkey] = (rn, now_mono)
                    if rn >= 3 and now_mono - switched.get(name, -1000) >= 300:
                        try:
                            if (delay(primary) or 0) > 0 and api('configs')['mode'] == 'rule':
                                latest = inventory()
                                if latest[name]['now'] == now and not is_compatible_fallback(latest, primary):
                                    switched[name] = time.monotonic()
                                    recoveries.pop(rkey, None)
                                    for fk in [k for k in failures if k[0]==name]:
                                        failures.pop(fk, None)
                                    api('proxies/'+quote(name,safe=''),{'name':primary})
                                    if api('proxies')['proxies'][name]['now']!=primary:
                                        raise ValueError()
                                    log(f'{name} 主线路恢复，已切回 {primary}')
                                    now, backup = primary, ''
                                    nodes[name] = p_ms
                                    wake.set()
                        except Exception:
                            log(name+' 回切未确认，请检查 Clash')
                else:
                    recoveries.pop(rkey, None)
            rows.append(dict(name=name,now=now,area=AREAS.get(name,''),enabled=enabled,
                             latency=nodes[name],backup=backup,delay=results.get(backup)))
        bad = [r['name'] for r in rows if r['latency'] is None]
        if not web_a and not web_b:
            status,hint = ('直连异常','网关可达，优先检查宽带上游和 DNS') if router else ('本地网络待查','网关和直连均无响应，请检查网线、路由器和宽带')
        elif not gs or mode!='rule':
            status,hint = '代理待查','未读取到 Clash 分流组或当前不在规则模式'
        elif compat_groups:
            status,hint = '代理线路异常','直连可用，以下分组已退化为直连：'+'、'.join(compat_groups)
        elif bad:
            status,hint = '代理线路异常','直连可用，异常分组有 '+'、'.join(bad)
        elif -1 in nodes.values():
            status,hint = '部分线路未测','Clash 接口忙或不可用，等待重试'
        elif not web_a or not web_b:
            status,hint = '部分直连异常','点击百度或腾讯查看 HTTPS 请求详情'
        elif not a or not b or not router:
            status,hint = '部分探测异常','HTTPS 可用，部分目标未响应 Ping'
        elif not nodes or any(not leaf(p,r['now']) for r in rows):
            status,hint = '部分线路未测','有分组使用直连或不支持的线路'
        else:
            status,hint = '网络正常','网关、国内直连和当前分组的代理探测均通过'
        if empty_subs and status == '网络正常':
            hint += f'（注意：{"、".join(empty_subs)} 订阅为空）'
        if state['status']!=status:
            log(status+' · '+hint)
        for n,ms in nodes.items():
            if bool(ms)!=bool(state['nodes'].get(n)) and (n in state['nodes'] or not ms):
                log(n+(' 恢复' if ms else ' 探测失败'))
        subs = build_subs(compat_groups, nodes, p)
        state.update(rows=rows,nodes=nodes,subs=subs,status=status,hint=hint,router=router,a=a,b=b,details=details,checked=time.time(),mode=mode)

def monitor():
    while True:
        wake.clear()
        started = time.monotonic()
        state.update(checking=True,started=time.time())
        try:
            inspect()
        except Exception as e:
            state.update(status='检测未完成',hint='请检查默认路由和 Clash · '+type(e).__name__,network='',rows=[],nodes={},checked=0)
        state.update(checking=False)
        wake.wait(max(1,60-(time.monotonic()-started)))

def hongkong_ready():
    p=inventory()
    hk=p['香港专线']['now']
    return (region(leaf(p,hk))=='香港' and (delay('香港专线') or 0)>0
            and state.get('checked',0)>time.time()-100
            and all(d.get('ok') for d in state['details'][1:]))

slow=SlowRoutes(config.parent,data_dir,api,hongkong_ready,log)
slow.audit=Evidence(journal,lambda node:region(node)=='香港')

def applications():
    conns = api('connections')['connections'] or []
    slow.observe(conns)
    ports = {c.laddr.port:c.pid for c in psutil.net_connections('tcp') if c.laddr and c.raddr and c.raddr.port==settings()['mixed-port'] and c.raddr.ip in ('127.0.0.1','::1')}
    result = {}
    for c in conns:
        m = c['metadata']
        pid = ports.get(int(m['sourcePort'])) if m['sourceIP'] in ('127.0.0.1','::1') else None
        name = m.get('process') or (safe(lambda:psutil.Process(pid).name()) if pid else None) or '未识别'
        result[c['id']] = (name,c['download'],c['upload'])
    return result

def sample():
    prev,old,then = {},{},time.monotonic()
    while True:
        time.sleep(2)
        iface = state['network']
        net = psutil.net_io_counters(pernic=True)
        apps = safe(applications)
        if state.get('available') is not None and (apps is not None)!=state['available']:
            log('Clash 连接采样已恢复' if apps is not None else 'Clash 连接采样中断，转发暂时无法核实')
        t = time.monotonic()
        dt = t-then
        totals = defaultdict(lambda:[0,0])
        for key,(name,d,u) in (apps or {}).items():
            _,x,y = old.get(key,(name,d,u))
            totals[name][0] += max(0,(d-x)/dt)
            totals[name][1] += max(0,(u-y)/dt)
        top = sorted([[k,*v] for k,v in totals.items() if sum(v)>0],key=lambda v:-sum(v[1:]))[:8]
        with lock:
            state.update(apps=top,available=apps is not None)
            if iface in net and iface in prev:
                down = max(0,(net[iface].bytes_recv-prev[iface].bytes_recv)/dt)
                up = max(0,(net[iface].bytes_sent-prev[iface].bytes_sent)/dt)
                history.append([down,up])
                if max(down,up)>=5*1024**2 and t-state.get('alert',-1000)>60:
                    state['alert']=t
                    log(f'网卡高流量 ↓ {down/1048576:.1f} ↑ {up/1048576:.1f} MB/s')
        prev,old,then = net,apps or {},t

from switchproxy import Switch
console = Switch()
token = secrets.token_hex(24)
host = '127.0.0.1:18767'
class Handler(BaseHTTPRequestHandler):
    def log_message(self,*args):
        pass
    def reply(self,data,mime='application/json'):
        self.send_response(200)
        self.send_header('Content-Type',mime+'; charset=utf-8')
        self.send_header('Cache-Control','no-store')
        self.send_header('X-Frame-Options','DENY')
        self.end_headers()
        self.wfile.write(data)
    def do_GET(self):
        if self.headers.get('Host')!=host:
            return self.send_error(403)
        if self.path=='/':
            return self.reply((root/'index.html').read_text(encoding='utf8').replace('__TOKEN__',token).encode(),'text/html')
        if self.path.startswith('/history?'):
            if self.headers.get('X-Key')!=token:
                return self.send_error(403)
            query=parse_qs(urlsplit(self.path).query)
            try:
                data=journal.read(query.get('scope',[''])[0],query.get('q',[''])[0],int(query.get('before',[0])[0]))
            except (ValueError,OverflowError):
                return self.send_error(400)
            return self.reply(json.dumps(data).encode())
        if self.path=='/state':
            with lock:
                data = json.dumps(dict(state,console=console.view(),history=list(history),events=list(events),rules=rules,slow=slow.view())).encode()
            return self.reply(data)
        self.send_error(404)
    def do_POST(self):
        if self.headers.get('Host')!=host or self.headers.get('Origin')!='http://'+host or self.headers.get('X-Key')!=token:
            return self.send_error(403)
        if self.path=='/check':
            wake.set()
        elif self.path in ('/slow-on','/slow-off'):
            slow.toggle(self.path=='/slow-on')
        elif self.path=='/switch':
            try:
                n=int(self.headers.get('Content-Length','0'))
                if not 0<n<=128:raise ValueError()
                mode=json.loads(self.rfile.read(n))['mode']
                console.setmode(mode)
                log('Switch 代理 · '+mode)
            except (TypeError,KeyError,ValueError):
                return self.send_error(400)
        elif self.path=='/resmon':
            subprocess.Popen([os.path.join(os.environ['SystemRoot'],'System32','resmon.exe')])
        elif self.path=='/rule':
            with lock:
                d = json.loads(self.rfile.read(min(4096,int(self.headers['Content-Length']))))
                r = next((r for r in state['rows'] if r['name']==d['name'] and r['now']==d['now']),None)
                if not r or r['name'] not in AREAS or type(d.get('enabled'))!=bool:
                    return self.send_error(409)
                rules[r['name']] = d['enabled']
                prefs.write_text(json.dumps(rules))
                r['enabled']=d['enabled']
                r['backup']=''
                failures.clear()
                wake.set()
                log(r['name']+' · '+('自动选择同区节点' if r['enabled'] else '关闭自动切换'))
        else:
            return self.send_error(404)
        self.reply(b'{}')

if __name__=='__main__':
    import sys
    server = ThreadingHTTPServer(('127.0.0.1',18767),Handler)
    log('监测已启动 · 分流记录按新连接验证')
    for fn in (monitor,sample,slow.run,console.start):
        threading.Thread(target=fn,daemon=True).start()
    if len(sys.argv)>1:
        parent = psutil.Process(int(sys.argv[1]))
        threading.Thread(target=lambda:(parent.wait(),server.shutdown()),daemon=True).start()
    server.serve_forever()
