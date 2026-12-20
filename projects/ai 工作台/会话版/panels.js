const panelSizes={left:238,right:302,top:110,bottom:145};
Object.assign(panelSizes,JSON.parse(localStorage.panels||"{}"));
function applyPanelSizes(){
    const width=$('.app').clientWidth;
    panelSizes.left=Math.max(160,Math.min(panelSizes.left,width-220-360));
    panelSizes.right=Math.max(220,Math.min(panelSizes.right,width-panelSizes.left-360));
    const height=$('.center').clientHeight-$('.toolbar').offsetHeight;
    panelSizes.top=Math.max(80,Math.min(panelSizes.top,height-150-80));
    const available=height-panelSizes.top;
    panelSizes.bottom=Math.max(80,Math.min(panelSizes.bottom,available-150));
    const style=$('.app').style;
    style.setProperty('--left-width',panelSizes.left+'px');
    style.setProperty('--right-width',panelSizes.right+'px');
    style.setProperty('--events-height',panelSizes.bottom+'px');
    style.setProperty('--top-height',panelSizes.top+'px');
    $$('.splitter').forEach(el=>el.setAttribute('aria-valuenow',Math.round(panelSizes[el.dataset.edge])));
    localStorage.panels=JSON.stringify(panelSizes);
}
let panelDrag=null;
for(const handle of $$('.splitter')){
    handle.addEventListener('pointerdown',e=>{
        if(e.button!==0||panelDrag)return;
        e.preventDefault();e.stopPropagation();
        panelDrag={id:e.pointerId,edge:handle.dataset.edge,x:e.clientX,y:e.clientY,...panelSizes};
        handle.setPointerCapture(e.pointerId);handle.classList.add('dragging');
        document.body.classList.add('resizing');document.body.style.setProperty('--resize-cursor',['top','bottom'].includes(panelDrag.edge)?'row-resize':'col-resize');
    });
    handle.addEventListener('pointermove',e=>{
        if(!panelDrag||e.pointerId!==panelDrag.id)return;
        const d=panelDrag,delta=['top','bottom'].includes(d.edge)?e.clientY-d.y:e.clientX-d.x;
        const desired=d[d.edge]+(['left','top'].includes(d.edge)?delta:-delta);
        panelSizes[d.edge]=['top','bottom'].includes(d.edge)?desired:Math.min(desired,$('.app').clientWidth-panelSizes[d.edge==='left'?'right':'left']-360);applyPanelSizes();
    });
    const finish=e=>{
        if(!panelDrag||e.pointerId!==panelDrag.id)return;
        panelDrag=null;handle.classList.remove('dragging');document.body.classList.remove('resizing');
        if(handle.hasPointerCapture(e.pointerId))handle.releasePointerCapture(e.pointerId);
        fit();
    };
    handle.addEventListener('pointerup',finish);handle.addEventListener('pointercancel',finish);handle.addEventListener('lostpointercapture',finish);
    handle.addEventListener('keydown',e=>{
        const edge=handle.dataset.edge,keys=['top','bottom'].includes(edge)?['ArrowUp','ArrowDown']:['ArrowLeft','ArrowRight'];
        if(!keys.includes(e.key))return;
        e.preventDefault();panelSizes[edge]+=(e.key===keys[1]?20:-20)*(['left','top'].includes(edge)?1:-1);applyPanelSizes();
    });
}
applyPanelSizes();
const panelObserver=new ResizeObserver(applyPanelSizes);
panelObserver.observe($('.app'))
new ResizeObserver(()=>{if(!panelDrag&&current)fit()}).observe(V)
