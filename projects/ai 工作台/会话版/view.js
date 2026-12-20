'use strict';
const $=s=>document.querySelector(s),$$=s=>[...document.querySelectorAll(s)];
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const icon=n=>`<svg class="icon" aria-hidden="true"><use href="#i-${n==='sliders'?'grid':n}"></use></svg>`;
function runningBorder(n,width=178){
    if(n.state!=='running')return '';
    const w=width+6,mid=w/2;
    const d=`M${mid},2 H${w-14} Q${w-2},2 ${w-2},14 V104 Q${w-2},116 ${w-14},116 H14 Q2,116 2,104 V14 Q2,2 14,2 H${mid}`;
    const delay=-(animationClock.elapsed%3.2);
    return `<svg class="execution-ring" viewBox="0 0 ${w} 118" preserveAspectRatio="none" aria-hidden="true"><path class="ring-track" d="${d}" pathLength="100"/><path class="ring-orbit ring-trail" d="${d}" pathLength="100" style="animation-delay:${delay}s"/><path class="ring-orbit ring-head" d="${d}" pathLength="100" style="animation-delay:${delay}s"/></svg>`;
}
const host=window.chrome.webview,V=$('#viewport'),W=$('#world'),mode=$('#mode')
const colors={'已完成':'#70d5ad','进行中':'#b4a0ff','受阻':'#ed8494','待确认':'#e8b963','待办':'#909aae'}
const states={'已完成':'ok','进行中':'running','受阻':'failed','待确认':'waiting'}
const animationClock={elapsed:0}
const add=(p,t,v='',c='')=>{const el=document.createElement(t);el.textContent=v;el.className=c;p.append(el);return el}
const btn=(p,t,f,c='')=>{const b=add(p,'button',t,c);b.onclick=f;return b}
const json=(key,fallback)=>JSON.parse(localStorage.getItem(key)||'null')??fallback
let records=[],catalog=[],rows=[],current,level='',selected='',nodes=[],edges=[],page='props',tab='events',drag=null
let x=0,y=0,z=1,follow=true,mini=true,branch=0
const get=id=>current?.nodes.find(n=>n.id===id)
const children=id=>current.nodes.filter(n=>(n.parent||'')===id)
const key=()=>JSON.stringify([current.id,level])
const positions=()=>key()+mode.value
const active=()=>current.nodes.find(n=>n.status==='进行中')||current.nodes.at(-1)
const timestamp=t=>t?.slice(5,16).replace('T',' ')||''
$$('[data-icon]').forEach(e=>e.innerHTML=icon(e.dataset.icon))
function tree(){
 const nav=$('#tree'),scroll=nav.scrollTop,q=$('#search').value.toLowerCase()
 nav.replaceChildren()
 for(const r of rows){
  if(q&&![r.title,r.goal,r.id,r.source,...r.nodes.flatMap(n=>[n.title,...n.files])].join(' ').toLowerCase().includes(q))continue
  const b=btn(nav,'',()=>{level='';selected='';choose(r,true)},'session'+(r===current?' chosen':''))
  b.title=r.id+' · 选中后点击顶部会话 ID 复制'
  add(b,'span',r.title);add(b,'small',r.source+' · '+r.activity+'   '+timestamp(r.updated))
  if(r===current)for(const n of r.nodes){
   const t=btn(nav,n.title,()=>locate(n.id),'tree-step'+(n.id===selected?' selected':''))
   t.style.paddingLeft=n.parent?'30px':'15px'
   add(t,'i','','dot').style.color=colors[n.status]
  }
 }
 nav.scrollTop=scroll
}
function choose(r,reset){
 if(!r)return
 current=r;localStorage.lastSession=r.id
 if(!get(level))level=''
 if(reset){page='props';follow=true;selected='';level=''}
 const a=active()
 if(follow&&a&&a.status==='进行中'){level=a.parent||'';selected=a.id}
 else if(reset)selected=r.nodes.find(n=>!n.parent&&n.status==='待确认')?.id||''
 mode.value=localStorage[key()]||children(level).find(n=>n.line)?.line||'时间轴'
 const done=r.nodes.filter(n=>n.status==='已完成').length
 $('h1').textContent=r.title; $('h1').title=r.title
 $('.crumbs').textContent=r.source+'  /  '+r.id
 $('.heading-row .tag').textContent=r.activity
 $('.workspace-sub').textContent=r.goal||'未登记结构化目标';$('.workspace-sub').title=r.goal
 $('.left-title .tag').textContent=rows.length+' 个'
 $('#source').textContent='本地文件监听 · 已登记 '+rows.length
 $('#run-status').textContent=r.source+' · '+r.activity
 $('#progress-label').textContent=done+' / '+r.nodes.length+' 已完成'
 $('#progress').style.width=100*done/(r.nodes.length||1)+'%'
 arrange(reset);bottom()
}
function arrange(reset){
 const ns=children(level)
 nodes=ns.map((n,i)=>({...n,nodeId:n.id,boxId:'main',state:states[n.status]||'pending',
  dependsOn:n.after??(i?[ns[i-1].id]:[])}))
 if(!nodes.some(n=>n.id===selected))selected=nodes[0]?.id||''
 edges=[]
 if(nodes.length){
  const model=WorkbenchLayout.layout({eventsMode:true,nodes,boxes:[{boxId:'main'}]})
  edges=model.edges
  const saved=json(positions(),{})
  // Separate sibling branches around their common origin.
  const rowsById=new Map(nodes.map(n=>[n.id,(n.y-155)*.69]))
  if(mode.value!=='时间轴'){
   for(const n of [...nodes].sort((a,b)=>b.x-a.x)){
    const kids=nodes.filter(c=>c.dependsOn[0]===n.id)
    if(kids.length)rowsById.set(n.id,kids.reduce((sum,c)=>sum+rowsById.get(c.id),0)/kids.length)
   }
  }
  const used=new Map()
  nodes.forEach((n,i)=>{
   const dx=n.x-60,dy=(n.y-155)*.7
   if(mode.value!=='时间轴'){
    let offset=rowsById.get(n.id)
    const col=used.get(dx)||[]
    while(col.some(y=>Math.abs(y-offset)<165))offset+=185
    col.push(offset);used.set(dx,col)
    if(mode.value==='树型'){n.x=offset*1.3;n.y=dx*.8}
    else{n.x=dx;n.y=offset}
   }
   else {n.x=dx;n.y=dy}
   if(Object.hasOwn(saved,n.id))Object.assign(n,saved[n.id])
  })
 }
 $('#blueprint-nav').hidden=!level
 $('#blueprint-crumbs').textContent=get(level)?.title||''
 tree();paint();inspect()
 if(reset)fit()
 else if(follow&&nodes.length)fit()
}
function lineFor(n){return localStorage[key()+'line:'+n.id]||n.line||mode.value}
function curve(a,b){
 const dx=b.x-a.x,dy=b.y-a.y
 const v=Math.abs(dy)>Math.abs(dx)*.85
 const sx=a.x+89+(v?0:Math.sign(dx)*89),sy=a.y+56+(v?Math.sign(dy)*56:0)
 const tx=b.x+89-(v?0:Math.sign(dx)*89),ty=b.y+56-(v?Math.sign(dy)*56:0)
 const mx=(sx+tx)/2,my=(sy+ty)/2
 if(lineFor(b)==='分叉')return 'M'+sx+','+sy+' Q'+(v?sx:mx)+','+(v?my:sy)+' '+mx+','+my+' T'+tx+','+ty
 if(lineFor(b)==='树型')return v?'M'+sx+' '+sy+' V'+my+' H'+tx+' V'+ty:'M'+sx+' '+sy+' H'+mx+' V'+ty+' H'+tx
 return 'M'+sx+','+sy+' C'+(v?[sx,my,tx,my]:[mx,sy,mx,ty]).join(',')+' '+tx+','+ty
}
function wires(){
 const map=new Map(nodes.map(n=>[n.id,n]))
 const svg=$('.wires')
 svg.innerHTML='<defs><marker id="arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="6" markerHeight="6" orient="auto"><path fill="#9caacf" d="M0 0L10 5L0 10Z"/></marker></defs>'+edges.map(e=>{
  const a=map.get(e.from),b=map.get(e.to)
  e.d=curve(a,b)
  return '<path class="wire '+(a.state==='ok'?'done':'')+'" style="stroke-width:' +([e.from,e.to].includes(selected)?2.8:1.6)+'" d="'+e.d+'" marker-end="url(#arrow)"/>'
 }).join('')
}
function paint(){
 W.innerHTML='<svg class="wires"></svg>'
 if(!nodes.length){add(W,'div','暂无成果节点 · 等待 AI 写入本会话记录','empty');transform();return}
 nodes.forEach((n,i)=>{
  const b=add(W,'button','','node '+n.state+(n.id===selected?' selected':''))
  b.dataset.node=n.id;b.style.cssText='left:'+n.x+'px;top:'+n.y+'px;--op:'+colors[n.status]
  b.title=n.purpose||n.result||n.title
  b.innerHTML=runningBorder(n)+'<div class="node-top"><div class="op-icon">'+icon(n.state==='ok'?'check':n.state==='running'?'play':'grid')+'</div><span class="node-number">'+String(i+1).padStart(2,'0')+'</span><span class="level">'+esc(n.status)+'</span></div>'
  add(b,'div',n.title,'node-title')
  const kids=children(n.id)
  const foot=add(b,'div',n.files.length+' 个文件','node-foot')
  add(foot,'span',kids.length?'下钻 ↘ '+kids.length:timestamp(n.at),'result')
  b.ondblclick=()=>{if(kids.length)locate(kids[0].id)}
  b.onkeydown=e=>{if(e.key==='Enter')locate(n.id)}
 })
 wires();transform()
}
function bounds(){
 const xs=nodes.map(n=>n.x),ys=nodes.map(n=>n.y)
 return nodes.length?[Math.min(...xs),Math.min(...ys),Math.max(...xs)+178,Math.max(...ys)+112]:[0,0,200,100]
}
function fit(){
 const [l,t,r,b]=bounds()
 z=Math.max(.04,Math.min(1.12,(V.clientWidth-70)/(r-l),Math.max(65,V.clientHeight-(mini?170:90))/(b-t)))
 x=(V.clientWidth-(l+r)*z)/2;y=(V.clientHeight-(t+b)*z)/2+(mini?34:0)
 if(!nodes.length){x=24;y=60}
 transform()
}
function center(n){if(n){x=V.clientWidth/2-(n.x+89)*z;y=V.clientHeight/2-(n.y+56)*z;transform()}}
function transform(){
 W.style.transform='translate('+x+'px,'+y+'px) scale('+z+')'
 $('#zoom-text').textContent=Math.round(z*100)+'%'
 $('#follow').setAttribute('aria-pressed',follow)
 $('#minimap').hidden=!mini||!nodes.length
 $('#minimap-toggle').setAttribute('aria-pressed',mini)
 if(!mini||!nodes.length)return
 const [l,t,r,b]=bounds(),svg=$('#minimap svg')
 svg.setAttribute('viewBox',[l-45,t-45,r-l+90,b-t+90].join(' '))
 $('#minimap-dots').innerHTML=nodes.map(n=>'<rect x="'+n.x+'" y="'+n.y+'" width="178" height="112" rx="9" fill="'+(colors[n.status]||'#8790a2')+'"/>').join('')
 $('#minimap-wires').innerHTML=edges.map(e=>'<path fill="none" stroke="#999" stroke-width="5" d="'+e.d+'"/>').join('')
 for(const [k,v] of Object.entries({x:-x/z,y:-y/z,width:V.clientWidth/z,height:V.clientHeight/z}))$('#minimap-viewport').setAttribute(k,v)
}
function locate(id,auto=false){
 const n=get(id);if(!n)return
 follow=auto;selected=id
 if((n.parent||'')!==level){level=n.parent||'';mode.value=localStorage[key()]||'时间轴';arrange(true)}
 else{tree();paint();inspect()}
 center(nodes.find(n=>n.id===id))
}

function fileRow(p,file){
 const row=add(p,'div','','artifact'),img=/\.(png|jpe?g|webp|gif)$/i.test(file)
 const b=btn(row,(img?'▧ ':'')+file.split('/').at(-1),()=>preview(file,img?'image':'text'))
 b.title=file
 btn(row,'差异',()=>preview(file,'diff')).title='本地 Git · 相对 HEAD'
 btn(row,'↗',()=>host.postMessage(file)).title='在资源管理器中定位'
}
function preview(file,mode){
 $('#modal-title').textContent=(mode==='diff'?'Git · HEAD 与工作区  /  ':'')+file
 $('#modal-content').textContent='读取中…';$('#modal').showModal()
 host.postMessage('preview:'+JSON.stringify({file,mode}))
}
function inspect(){
 const n=get(selected),info=$('#info');info.replaceChildren()
 for(const k of ['props','links'])$('#'+k).classList.toggle('primary',page===k)
 if(!n){add(info,'p','尚无节点。可复制会话 ID 交给 AI 登记。');btn(info,'复制会话 ID',copyID);return}
 add(info,'h2',n.title,'inspect-title')
 const section=t=>{const el=add(info,'section','','section');add(el,'div',t,'section-title');return el}
 if(page==='props'){
  add(section('目标'),'p',n.purpose||n.title)
  add(section('状态'),'div',n.status+'  ·  '+timestamp(n.at),'inspect-status').style.color=colors[n.status]
  const out=section('产出');add(out,'p',n.result||'暂无结论')
  if(n.compare)btn(out,'GitHub · 查看差异 ↗',()=>host.postMessage('github:'+n.compare),'file-row')
  for(const file of n.files)fileRow(out,file)
 }else{
  const ids=nodes.find(v=>v.id===n.id)?.dependsOn||[]
  for(const [name,items] of [['前驱',ids.map(get).filter(Boolean)],['后继',nodes.filter(v=>v.dependsOn.includes(n.id))],['下钻',children(n.id)],['父节点',[get(n.parent)].filter(Boolean)]]){
   const s=section(name)
   if(!items.length)add(s,'span','无','muted')
   for(const v of items)btn(s,v.title+'  ↗',()=>locate(v.id),'file-row')
  }
  const s=section('连线类型')
  const sel=mode.cloneNode(true);sel.id='line';sel.value=lineFor(n);sel.onchange=()=>{localStorage[key()+'line:'+n.id]=sel.value;wires();transform()}
  sel.title='当前节点的入线样式，顶部选择整层布局';s.append(sel)
  add(s,'p',n.after===undefined?'未标前驱，按同层记录顺序展示。':'按记录中的依赖连线。')
 }
}
function bottom(){
 const p=$('#events');p.replaceChildren()
 const files=[...new Set(current.nodes.flatMap(n=>n.files))]
 $('#event-count').textContent=current.decisions.length;$('#file-count').textContent=files.length
 if(tab==='files')files.forEach(f=>fileRow(p,f))
 else for(const d of [...current.decisions].reverse()){
  const row=add(p,'div','','decision');add(row,'time',timestamp(d.at));add(row,'span',d.before+' → '+d.after)
  add(row,'small',d.reason)
 }
 if(!p.children.length)add(p,'div','暂无记录','empty')
}
function copyID(){if(!current)return;navigator.clipboard.writeText(current.id).then(()=>$('#notice').textContent='已复制会话 ID').catch(()=>window.prompt('会话 ID',current.id))}
$('.crumbs').onclick=copyID;$('.crumbs').title='复制会话 ID'
for(const k of ['props','links'])$('#'+k).onclick=()=>{page=k;inspect()}
$$('[data-panel]').forEach(b=>b.onclick=()=>{tab=b.dataset.panel;$$('[data-panel]').forEach(v=>v.classList.toggle('active',v===b));bottom()})
mode.onchange=()=>{localStorage[key()]=mode.value;arrange(true)}
$('#arrange').onclick=()=>{localStorage.removeItem(positions());arrange(true)}
$('#fit').onclick=fit
$('#home').onclick=()=>locate(nodes[0]?.id)
$('#follow').onclick=()=>{follow=!follow;if(follow)locate(active()?.id,true);transform()}
$('#locate').onclick=()=>locate(active()?.id,true)
$('#next-branch').onclick=()=>{
 const options=nodes.filter(n=>edges.filter(e=>e.from===n.id).length>1||children(n.id).length||n.dependsOn.length>1)
 if(options.length)locate(options[branch++%options.length].id)
 else $('#notice').textContent='本层没有分支'
}
$('#blueprint-back').onclick=()=>locate(level)
$('#minimap-toggle').onclick=()=>{mini=!mini;transform()}
$('#close-modal').onclick=()=>$('#modal').close()
$('#search').oninput=tree
$('#reset').onclick=()=>host.postMessage('ready')
$('#download').onclick=()=>{
 host.postMessage('export:'+current.id)
}
function zoom(k,u=V.clientWidth/2,v=V.clientHeight/2){
 follow=false;const s=Math.max(.04,Math.min(3,z*k));x=u-(u-x)*s/z;y=v-(v-y)*s/z;z=s;transform()
}
$('#minus').onclick=()=>zoom(.83);$('#plus').onclick=()=>zoom(1.2)
V.onwheel=e=>{e.preventDefault();const r=V.getBoundingClientRect();zoom(Math.exp(-e.deltaY*.001),e.clientX-r.left,e.clientY-r.top)}
V.onpointerdown=e=>{
 if(!current||e.button||e.target.closest('.zoom,#minimap,#minimap-toggle'))return
 const el=e.target.closest('[data-node]'),n=el&&nodes.find(n=>n.id===el.dataset.node)
 drag={el,n,u:e.clientX,v:e.clientY,a:n?n.x:x,b:n?n.y:y}
 if(n){selected=n.id;$$('.node').forEach(b=>b.classList.toggle('selected',b===el));inspect();tree();wires()}
 follow=false;transform();(el||V).setPointerCapture(e.pointerId)
}
V.onpointermove=e=>{
 if(!drag)return
 const {el,n,u,v,a,b}=drag,dx=e.clientX-u,dy=e.clientY-v
 if(!drag.moved&&Math.hypot(dx,dy)<3)return
 drag.moved=true
 if(n){n.x=a+dx/z;n.y=b+dy/z;el.style.left=n.x+'px';el.style.top=n.y+'px';wires()}
 else{x=a+dx;y=b+dy}
 transform()
}
V.onpointerup=V.onpointercancel=()=>{
 if(!drag)return
 if(drag.n&&drag.moved)localStorage[positions()]=JSON.stringify(Object.fromEntries(nodes.map(n=>[n.id,{x:n.x,y:n.y}])))
 drag=null
 if(pending){pending=false;merge()}
}
const mapBox=$('#minimap')
function mapGo(e){
 const p=new DOMPoint(e.clientX,e.clientY).matrixTransform($('#minimap svg').getScreenCTM().inverse())
 follow=false;x=V.clientWidth/2-p.x*z;y=V.clientHeight/2-p.y*z;transform()
}
mapBox.onpointerdown=e=>{mapBox.setPointerCapture(e.pointerId);mapGo(e)}
mapBox.onpointermove=e=>{if(mapBox.hasPointerCapture(e.pointerId))mapGo(e)}
document.onkeydown=e=>{
 if(e.key==='Escape'&&level&&!$('#modal').open)locate(level)
 if(e.target===mapBox&&e.key.startsWith('Arrow')){x+=e.key==='ArrowLeft'?40:e.key==='ArrowRight'?-40:0;y+=e.key==='ArrowUp'?40:e.key==='ArrowDown'?-40:0;transform()}
}
let pending=false
function merge(){
 if(drag){pending=true;return}
 const items=new Map(),status=new Map(catalog.map(v=>[v.id,v.activity]))
 for(const r of records)items.set(r.id,{source:'Codex',...r,activity:r.source==='Antigravity'?(status.get(r.id)||'未知'):r.activity})
 rows=[...items.values()].sort((a,b)=>Number(!!b.nodes.length)-Number(!!a.nodes.length)||b.updated.localeCompare(a.updated))
 const r=items.get(current?.id||localStorage.lastSession)||rows[0]
 if(r)choose(r,r.id!==current?.id)
 else {
  current=null;selected=level='';nodes=[];edges=[]
  tree();paint();fit()
  for(const sel of ['#info','#events','.crumbs','.workspace-sub','.heading-row .tag','#run-status','#progress-label'])$(sel).replaceChildren()
  for(const sel of ['#event-count','#file-count'])$(sel).textContent='0'
  $('.left-title .tag').textContent='0 个';$('#progress').style.width='0%'
  $('#blueprint-nav').hidden=true
  $('h1').textContent='暂无已登记会话';$('#source').textContent='等待 events.json'
 }
 document.querySelectorAll('.toolbar button,.toolbar select,#download,#props,#links,[data-panel],#home').forEach(b=>b.disabled=!r)
}
host.addEventListener('message',({data})=>{
 if(typeof data==='string'){$('#notice').textContent=data;return}
 if(data.preview){
  const p=$('#modal-content');p.replaceChildren()
  if(data.preview.image){
   const im=add(p,'img');im.src=data.preview.image;im.style.width='100%';im.style.cursor='zoom-in'
   im.onclick=()=>im.style.width=im.style.width==='100%'?'auto':'100%'
  }else{
   const pre=add(p,'pre','','code')
   for(const l of (data.preview.notice||data.preview.text||'空文件').split('\n'))add(pre,'div',l||' ',l[0]==='+'?'diff-add':l[0]==='-'?'diff-del':'')
  }
  return
 }
 if(data.catalog){catalog=data.catalog.rows;$('#notice').textContent=data.catalog.notice||''}
 else{records=data.rows;if(data.errors)$('#notice').textContent=data.errors+' 份记录读取失败'}
 merge()
})
host.postMessage('ready')
