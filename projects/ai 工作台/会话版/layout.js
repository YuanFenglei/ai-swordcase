(function(root){
'use strict';
const branchOf=n=>n.branchId||'main';
const scopeId=(id,box)=>id&&id.includes(':')?id:id?box+':'+id:null;
const kindOf=n=>n.branchKind||branchOf(n).split(/[-_:]/)[0];
const W=178,H=112,STEP=254,ROW=290,TOP=155;
function routeSeparated(edges,nodes,boxes){
    const width=n=>n.acceptance?270:W;
    const rects=nodes.map(n=>({l:n.x-10,r:n.x+width(n)+10,t:n.y-36,b:n.y+(n.acceptance?270:n.images?.length?220:150)}));
    rects.push(...boxes.map(b=>({l:b.x-10,r:b.x+500,t:b.y-10,b:b.y+65})));
    const outgoing=new Map(),incoming=new Map();
    for(const e of edges){
        const sk=e.from+':'+!!e.rollback,tk=e.to+':'+!!e.rollback;
        if(!outgoing.has(sk))outgoing.set(sk,[]);if(!incoming.has(tk))incoming.set(tk,[]);
        outgoing.get(sk).push(e);incoming.get(tk).push(e);
    }
    const port=(n,list,e)=>n.y+26+60*(list.indexOf(e)+1)/(list.length+1);
    const xs=new Set([20,...nodes.flatMap(n=>[n.x-26,n.x+width(n)+26,n.x+width(n)+42,n.x+width(n)+58])]);
    const ys=new Set([24,...rects.flatMap(r=>[r.t-26,r.b+26,r.b+42])]);
    for(const e of edges){
        const reverse=e.rollback,dir=reverse?-1:1;
        e.start=[e.a.x+(reverse?0:width(e.a)),port(e.a,outgoing.get(e.from+':'+!!reverse),e)];
        e.end=[e.b.x+(reverse?width(e.b):0),port(e.b,incoming.get(e.to+':'+!!reverse),e)];
        e.exit=[e.start[0]+dir*26,e.start[1]];e.entry=[e.end[0]-dir*26,e.end[1]];
        xs.add(e.exit[0]);xs.add(e.entry[0]);ys.add(e.exit[1]);ys.add(e.entry[1]);
    }
    const X=[...xs].sort((a,b)=>a-b),Y=[...ys].sort((a,b)=>a-b),nx=X.length;
    const index=(x,y)=>Y.indexOf(y)*nx+X.indexOf(x),point=i=>[X[i%nx],Y[Math.floor(i/nx)]];
    const clear=(a,b)=>!rects.some(r=>a[0]===b[0]?a[0]>r.l&&a[0]<r.r&&Math.max(a[1],b[1])>r.t&&Math.min(a[1],b[1])<r.b:a[1]>r.t&&a[1]<r.b&&Math.max(a[0],b[0])>r.l&&Math.min(a[0],b[0])<r.r);
    const adjacency=Array.from({length:nx*Y.length},()=>[]),used=new Map();
    for(let y=0;y<Y.length;y++)for(let x=0;x<nx;x++){
        const a=y*nx+x;
        for(const [b,d] of [[x+1<nx?a+1:-1,0],[y+1<Y.length?a+nx:-1,1]])if(b>=0&&clear(point(a),point(b))){
            const pa=point(a),pb=point(b),length=Math.abs(pa[0]-pb[0])+Math.abs(pa[1]-pb[1]),key=a+':'+b;
            adjacency[a].push({b,d,length,key});adjacency[b].push({b:a,d,length,key});
        }
    }
    for(const e of edges){
        const start=index(...e.exit),goal=index(...e.entry),dist=new Map([[start*2,0]]),prev=new Map(),heap=[];
        const push=(s,cost)=>{let i=heap.length;heap.push({s,cost});while(i){const p=(i-1)>>1;if(heap[p].cost<=cost)break;[heap[i],heap[p]]=[heap[p],heap[i]];i=p}};
        const pop=()=>{const first=heap[0],last=heap.pop();if(heap.length){heap[0]=last;let i=0;while(true){let c=i*2+1;if(c>=heap.length)break;if(c+1<heap.length&&heap[c+1].cost<heap[c].cost)c++;if(heap[i].cost<=heap[c].cost)break;[heap[i],heap[c]]=[heap[c],heap[i]];i=c}}return first};
        const estimate=i=>{const p=point(i);return Math.abs(p[0]-e.entry[0])+Math.abs(p[1]-e.entry[1])};
        push(start*2,estimate(start));let finish=null;
        while(heap.length){const {s,cost}=pop(),a=s>>1,d=s%2,known=dist.get(s);if(cost>known+estimate(a)+.001)continue;if(a===goal){finish=s;break}
            for(const edge of adjacency[a]){const next=edge.b*2+edge.d,value=known+edge.length+(d!==edge.d?38:0)+(used.get(edge.key)||0)*18;if(value<(dist.get(next)??Infinity)){dist.set(next,value);prev.set(next,{s,key:edge.key});push(next,value+estimate(edge.b))}}
        }
        if(finish===null)throw new Error('No clear display route: '+e.from+' -> '+e.to);
        const path=[];for(let s=finish;s!==undefined;){path.push(point(s>>1));const p=prev.get(s);if(p)used.set(p.key,(used.get(p.key)||0)+1);s=p?.s}
        const points=[e.start,...path.reverse(),e.end],compact=[];
        for(const p of points){while(compact.length>1){const a=compact.at(-2),b=compact.at(-1);if((a[0]===b[0]&&b[0]===p[0])||(a[1]===b[1]&&b[1]===p[1]))compact.pop();else break}compact.push(p)}
        e.points=compact;
        delete e.start;delete e.end;delete e.exit;delete e.entry;
    }
}
function automaticLanes(ns,scoped=scopeId,eventsMode=false){
    // File events describe operation kinds, not explicit branch identities.
    // Follow every kind through its dependencies; only forks and direction
    // changes need another lane. Legacy graphs retain their explicit branches.
    const main=eventsMode?ns:ns.filter(n=>branchOf(n)==='main'),byId=new Map(main.map(n=>[n.nodeId,n]));
    const parents=new Map(main.map(n=>[n.nodeId,[...new Set((n.dependsOn||[]).map(id=>scoped(id,n.boxId)))].filter(id=>byId.has(id))]));
    const children=new Map(main.map(n=>[n.nodeId,[]]));
    for(const n of main)for(const p of parents.get(n.nodeId))children.get(p).push(n.nodeId);
    const primary=new Map([...children].map(([id,cs])=>[id,cs.filter(child=>!eventsMode||
        (kindOf(byId.get(child))==='rollback')===(kindOf(byId.get(id))==='rollback')).sort((a,b)=>
        (parents.get(b).length>1)-(parents.get(a).length>1)||(children.get(b).length>0)-(children.get(a).length>0))[0]]));
    const lanes=new Map(),sources=new Map(),order=new Map([['main',0]]),pending=new Set(main.map(n=>n.nodeId));
    while(pending.size){
        const ready=[...pending].filter(id=>parents.get(id).every(p=>lanes.has(p)));
        if(!ready.length)break; // Invalid external graphs cannot hang the renderer.
        for(const id of ready){
            const ps=parents.get(id),continuations=ps.filter(p=>primary.get(p)===id);let lane;
            if(continuations.length)lane=continuations.map(p=>lanes.get(p)).sort((a,b)=>order.get(a)-order.get(b))[0];
            else if(!lanes.size)lane='main';
            else{lane='auto:'+id;sources.set(lane,ps[0]||null);order.set(lane,order.size)}
            lanes.set(id,lane);pending.delete(id);
        }
    }
    return {lanes,sources};
}
function layout(view){
    const scoped=view.eventsMode?(id=>id||null):scopeId;
    const boxes=[],lanes=[],edges=[],all=new Map(view.nodes.map(n=>[n.nodeId,n])),constraints=[];
    // Cross-entity dependencies are the order. Entity captions must not add a
    // second, contradictory execution order (A.accept -> B.entry -> A.audit).
    const interconnected=!view.eventsMode&&view.nodes.some(n=>(n.dependsOn||[]).some(id=>scoped(id,n.boxId).split(':')[0]!==n.boxId));
    const step=interconnected?340:STEP;
    const visual=new Map();
    let laneRow=0;
    // Entity boundaries are metadata, not containers. All main steps share one axis.
    for(const box of view.boxes){
        const ns=view.nodes.filter(n=>n.boxId===box.boxId),groups=new Map(),auto=automaticLanes(ns,scoped,view.eventsMode);
        for(const n of ns){n.x=60;n.y=TOP;const id=auto.lanes.get(n.nodeId)||branchOf(n);visual.set(n.nodeId,id);if(!groups.has(id))groups.set(id,[]);groups.get(id).push(n)}
        const main=groups.get('main')||[];groups.delete('main');
        const accept={nodeId:view.eventsMode?Symbol('layout boundary'):box.acceptanceNode?.nodeId||box.boxId+':accept',x:60,y:TOP,boxId:box.boxId,branchId:'main',state:view.acceptanceRun?.state||'pending',...view.acceptanceNodes?.[box.boxId],acceptance:true};
        all.set(accept.nodeId,accept);
        const entry=main[0]||accept,previous=boxes.at(-1);
        if(previous&&!interconnected)constraints.push([previous.accept,entry,356]);
        const placed=new Set(main.map(n=>n.nodeId));placed.add(accept.nodeId);
        let pending=[...groups];
        while(pending.length){
            let index=pending.findIndex(([id,part])=>{const p=auto.sources.get(id)||scoped(part[0].parentStepId,box.boxId);return !p||placed.has(p)||!ns.some(n=>n.nodeId===p)});
            if(index<0)index=0;
            const [id,part]=pending.splice(index,1)[0],automatic=auto.sources.has(id),parent=all.get(automatic?auto.sources.get(id):scoped(part[0].parentStepId,box.boxId)),kind=automatic&&!view.eventsMode?'flow':kindOf(part[0]);
            const top=TOP+(++laneRow)*ROW;
            part.forEach(n=>{n.y=top;placed.add(n.nodeId)});
            if(kind!=='rollback'){
                if(!automatic&&parent)constraints.push([parent,part[0],step]);
            }
            lanes.push({id,boxId:box.boxId,parent:parent?.nodeId,kind,part,automatic});
        }
        // Acceptance stays to the right of forward work, including child branches.
        for(const n of ns)if(kindOf(n)!=='rollback'&&scoped(n.parentStepId,n.boxId)!==accept.nodeId)constraints.push([n,accept,step]);
        boxes.push({...box,entry,accept,ns});
    }
    for(const box of boxes)for(const id of view.acceptanceNodes?.[box.boxId]?.dependsOn||[]){
        const parent=all.get(scoped(id,box.boxId));if(parent)constraints.push([parent,box.accept,step]);
    }
    for(const b of view.nodes){
        const parent=scoped(b.parentStepId,b.boxId),deps=(b.dependsOn||[]).map(id=>scoped(id,b.boxId));
        if(parent&&!deps.some(id=>branchOf(all.get(id)||{})===branchOf(b)))deps.push(parent);
        for(const id of new Set(deps)){
            const a=all.get(id);if(!a)continue;
            const rollback=kindOf(b)==='rollback';
            if(!rollback||view.eventsMode)constraints.push([a,b,rollback?-step:step]);
            edges.push({a,b,from:a.nodeId,to:b.nodeId,label:b.dependencyLabels?.[id]||'',kind:branchOf(b)!=='main'?kindOf(b):kindOf(a),rollback,merge:visual.get(a.nodeId)!==visual.get(b.nodeId)&&b.y<a.y});
        }
    }
    for(const lane of lanes)if(!view.eventsMode&&lane.kind==='rollback'){
        lane.part.forEach((n,i)=>{const previous=(n.dependsOn||[]).map(id=>all.get(scoped(id,n.boxId))).find(p=>p&&p.branchId===n.branchId)||all.get(lane.parent)||lane.part[i-1];if(previous)constraints.push([previous,n,-step])});
    }
    // Resolve signed distances in dependency order. Reverse rollback constraints
    // are solved before return branches, instead of patching x after forward layout.
    const incoming=new Map([...all.values()].map(n=>[n,[]]));
    for(const [a,b,gap] of constraints)if(a&&a!==b)incoming.get(b)?.push([a,gap]);
    const done=new Set(),pending=new Set(all.values());
    while(pending.size){const ready=[...pending].filter(n=>incoming.get(n).every(([p])=>done.has(p)));if(!ready.length)break;
        for(const n of ready){const ins=incoming.get(n);n.x=ins.length?Math.max(...ins.map(([p,gap])=>p.x+gap)):60;done.add(n);pending.delete(n)}
    }
    const shift=Math.max(0,60-Math.min(60,...[...all.values()].map(n=>n.x)));
    for(const n of all.values())n.x+=shift;
    if(interconnected){
        // Reuse free horizontal space within each entity, with deterministic
        // first-fit rows. Only coordinates change; never sort/mutate plan nodes.
        let top=TOP;
        for(const box of boxes){
            const rows=[];
            for(const n of [...box.ns,box.accept]){
                const width=n.acceptance?270:W;
                let row=rows.findIndex(part=>part.every(p=>n.x>=p.right+64||n.x+width+64<=p.left));
                if(row<0){row=rows.length;rows.push([])}
                rows[row].push({left:n.x,right:n.x+width});n.y=top+row*330;
            }
            box.headingY=top-107;
            top+=Math.max(1,rows.length)*330+100;
        }
    }
    for(const box of boxes){
        box.x=interconnected?Math.min(...box.ns.map(n=>n.x),box.accept.x):box.entry.x;box.y=box.headingY??48;box.width=Math.max(270,box.accept.x+270-box.x);box.height=TOP+H+52;
        box.acceptX=box.accept.x;box.acceptY=box.accept.y;
        const forward=box.ns.filter(n=>kindOf(n)!=='rollback');
        const outgoing=new Set(edges.filter(e=>!e.rollback&&e.a.boxId===box.boxId&&e.b.boxId===box.boxId).map(e=>e.from));
        const explicit=view.acceptanceNodes?.[box.boxId];
        const terminals=explicit?(explicit.dependsOn||[]).map(id=>all.get(scoped(id,box.boxId))).filter(Boolean):forward.filter(n=>!outgoing.has(n.nodeId));
        if(!view.eventsMode)for(const a of terminals)edges.push({a,b:box.accept,from:a.nodeId,to:box.accept.nodeId,kind:'accept',merge:branchOf(a)!=='main',active:box.accept.state==='running',done:view.passed,invalid:false,rollback:false});
    }
    for(const lane of lanes){
        lane.x=Math.min(...lane.part.map(n=>n.x));lane.y=lane.part[0].y-52;
        lane.width=Math.max(...lane.part.map(n=>n.x))+W-lane.x;lane.height=H+92;
    }
    if(interconnected)routeSeparated(edges,[...all.values()],boxes);
    for(const e of edges){
        const {a,b}=e,reverse=e.rollback,ax=a.x+(reverse?0:W),bx=b.x+(reverse?W:0),ay=a.y+H/2,by=b.y+H/2;
        // An outgoing connector belongs to its source, including acceptance and branches.
        e.state=a.state;
        if(['ready','waiting_dependency','waiting_external','blocked'].includes(e.state))e.state='pending';
        if(e.state==='excluded')e.state='unselected';
        const conditional=(a.routeLabels||[]).some(r=>scoped(r.next,a.boxId)===b.nodeId);
        if(conditional&&['ok','running','waiting'].includes(a.state)){
            e.state=a.routeTarget?(a.routeTarget===b.nodeId?a.state:'unselected'):'route_pending';
        }
        e.active=e.state==='running';e.done=e.state==='ok';e.failed=e.state==='failed';
        e.invalid=!['unselected','route_pending'].includes(e.state)&&(a.state==='invalid'||b.state==='invalid'&&!e.active&&!e.done&&!e.failed);
        const obstructed=[...all.values()].some(n=>n!==a&&n!==b&&n.y===a.y&&n.x>ax&&n.x<bx);
        const direction=reverse?-1:1,handle=Math.min(120,Math.abs(bx-ax)/2),mid=(ax+bx)/2;
        if(e.points){
            e.d=e.points.map((p,i)=>(i?'L':'M')+p[0]+','+p[1]).join('');
            const p=e.points[Math.floor(e.points.length/2)];e.labelX=p[0];e.labelY=p[1]-8;
        }else if(ay===by&&obstructed&&!reverse){
            const below=a.y+H+72;
            e.d=`M${ax},${ay}C${ax+handle},${ay} ${mid-handle},${below} ${mid},${below}C${mid+handle},${below} ${bx-handle},${by} ${bx},${by}`;
            e.labelX=mid;e.labelY=below;
        }else{
            e.d=`M${ax},${ay}C${ax+direction*handle},${ay} ${bx-direction*handle},${by} ${bx},${by}`;
            e.labelX=mid;e.labelY=(ay+by)/2;
        }
        delete e.a;delete e.b;
    }
    const width=Math.max(1180,...(view.eventsMode?[]:boxes.map(b=>b.acceptX+350)),...view.nodes.map(n=>n.x+W+80));
    if(view.eventsMode)for(const box of boxes)box.accept=null;
    return {boxes,lanes:interconnected?[]:lanes,edges,width,height:Math.max(520,...[...all.values()].map(n=>n.y+330),...edges.flatMap(e=>(e.points||[]).map(p=>p[1]+40)))};
}
function motion(paused){return {paused:!!paused,playState:paused?'paused':'running'}}
const api={layout,motion};if(typeof module!=='undefined')module.exports=api;else root.WorkbenchLayout=api;
})(typeof window!=='undefined'?window:this);
