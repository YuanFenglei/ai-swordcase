"""Run with Python, Playwright and local Edge."""
import json, tempfile
from pathlib import Path
from playwright.sync_api import sync_playwright
from session import update,parse
from local import preview
BASE=Path(__file__).resolve().parent
def test():
 with tempfile.TemporaryDirectory() as tmp, sync_playwright() as pw:
    def record(*args):return update(parse(['--session','00000000-0000-0000-0000-000000000001',*args]),Path(tmp))
    record('--title','试用会话','--goal','观察本轮产出与关键变化','--node','结构化记录','--status','已完成','--files','AGENTS.md')
    record('--node','桌面界面','--after','结构化记录','--status','已完成')
    record('--node','流程图画布','--after','桌面界面','--status','进行中','--files','AGENTS.md','--change','列表','流程图','保留原生界面')
    record('--node','Antigravity 检测','--after','结构化记录','--status','待确认')
    r=record('--node','子层','--parent','流程图画布')
    r['activity']='运行中'
    try:record('--node','结构化记录','--after','流程图画布')
    except ValueError:pass
    else:raise AssertionError('cycle')
    browser=pw.chromium.launch(channel='msedge',headless=True)
    p=browser.new_page(viewport={'width':1370,'height':810})
    p.set_default_timeout(2400)
    errors=[]
    p.on('pageerror',lambda err:errors.append(str(err)))
    p.add_init_script("window.chrome.webview={addEventListener:(k,f)=>window.receive=f,postMessage:x=>window.message=x}")
    def show():
        p.goto((BASE/'index.html').as_uri())
        p.evaluate('r=>receive({data:{rows:[r]}})',r)
    show()
    assert not errors,errors
    assert p.locator('.node').count()==4 and p.locator('.wire').count()==3
    p.locator('#links').click()
    shot=BASE.parents[2]/'_local/canvas-check.png'
    shot.parent.mkdir(exist_ok=True)
    p.screenshot(path=str(shot))
    n=p.locator('[data-node="流程图画布"]')
    def position():return n.evaluate('e=>e.style.left')
    old=position()
    a=n.bounding_box()
    p.mouse.move(a['x']+32,a['y']+60);p.mouse.down();p.mouse.move(a['x']+68,a['y']+135,steps=8);p.mouse.up()
    new=position()
    assert old!=new,(old,new)
    p.reload();p.evaluate('r=>receive({data:{rows:[r]}})',r)
    assert position()==new
    n.dblclick()
    assert p.locator('.node').count()==1
    p.locator('#links').click()
    assert '流程图画布' in p.inner_text('#info')
    p.keyboard.press('Escape')
    assert p.locator('.node').count()==4
    layouts=set()
    for mode in ['树型','分叉','时间轴']:
        p.select_option('#mode',label=mode)
        assert p.locator('.wire').count()==3
        layouts.add(p.locator('.node').evaluate_all('els=>JSON.stringify(els.map(e=>[e.style.left,e.style.top]))'))
    assert len(layouts)==3
    p.locator('#arrange').click()
    assert position()==old
    p.locator('#props').click()
    p.locator('#info .artifact button').nth(1).click()
    req=json.loads(p.evaluate('message')[8:])
    result=preview(req)
    assert 'text' in result
    p.evaluate('preview=>receive({data:{preview}})',result)
    assert p.inner_text('#modal-content')
    p.locator('#close-modal').click()
    r['nodes'][2]['files']=['_local/canvas-check.png']
    r['nodes'][2]['compare']='https://github.com/example/repo/compare/base...head'
    p.evaluate('r=>receive({data:{rows:[r]}})',r)
    p.locator('#info .artifact button').first.click()
    req=json.loads(p.evaluate('message')[8:])
    result=preview(req)
    assert result['image'].startswith('data:image/png')
    p.evaluate('preview=>receive({data:{preview}})',result)
    p.wait_for_function('document.querySelector("#modal-content img").naturalWidth>0')
    p.locator('#close-modal').click()
    p.locator('#info .file-row').click()
    assert p.evaluate('message')=='github:'+r['nodes'][2]['compare']
    p.evaluate('receive({data:{catalog:{rows:[{id:"other",source:"Antigravity",title:"其他会话",updated:"2026",activity:"空闲",goal:"",nodes:[],decisions:[]}]}}})')
    assert p.locator('.session').count()==1
    assert (Path(tmp)/r['id']/'events.json').is_file()
    p.evaluate("r=>receive({data:{rows:[r,{id:'other',source:'Antigravity',title:'其他会话',updated:'2026',goal:'',nodes:[],decisions:[]}]}})",r)
    assert p.locator('.session').count()==2
    p.locator('.session').last.click()
    assert not p.locator('.node').count()
    p.locator('.session').first.click()
    assert p.locator('.node').count()==4
    p.evaluate('receive({data:{rows:[]}})')
    assert not p.locator('.session,.node').count()
    assert not errors,errors
    browser.close()
    print('PASS')
if __name__=='__main__':test()
