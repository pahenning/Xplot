(function(){
 if(window.XplotMedia)return;
 window.XplotMedia=function(svg){
  const images=[...svg.querySelectorAll('image[data-xplot-refresh]')].map(e=>({e,src:e.getAttribute('href'),due:0}));
  const videos=[...svg.querySelectorAll('video[data-xplot-video]')];
  const frames=[...svg.querySelectorAll('iframe[data-xplot-iframe]')];
  if(!images.length&&!videos.length&&!frames.length)return;
  let visible=false,timer;
  const observer=new IntersectionObserver(entries=>{visible=entries[entries.length-1].isIntersecting;tick();});
  function tick(){clearTimeout(timer);if(!svg.isConnected){observer.disconnect();document.removeEventListener('visibilitychange',tick);return;}
   const active=visible&&!document.hidden&&getComputedStyle(svg).visibility==='visible';
   for(const v of videos){if(active){if(!v.hasAttribute('src')){v.src=v.dataset.xplotVideo;if(v.dataset.autoplay)v.play().catch(()=>{});}}else if(v.hasAttribute('src')){v.pause();v.removeAttribute('src');v.load();}}
   for(const f of frames){if(active){if(!f.hasAttribute('src'))f.setAttribute('src',f.dataset.xplotIframe);}else if(f.hasAttribute('src')){f.removeAttribute('src');}}
   if(active)for(const i of images){if(Date.now()>=i.due){const u=new URL(i.src,document.baseURI);if(u.protocol!=='data:'){u.searchParams.set('_xplot',Date.now());i.e.setAttribute('href',u.href);i.e.setAttributeNS('http://www.w3.org/1999/xlink','xlink:href',u.href);}i.due=Date.now()+1000*Number(i.e.dataset.xplotRefresh);}}
   timer=setTimeout(tick,500);
  }
  (svg._xplotCleanup||(svg._xplotCleanup=[])).push(()=>{clearTimeout(timer);observer.disconnect();document.removeEventListener('visibilitychange',tick);});
  observer.observe(svg);document.addEventListener('visibilitychange',tick);tick();
 };
})();
(function(){
 if(window.XplotInteraction)return;
 const ns='http://www.w3.org/2000/svg';
 window.XplotInteraction=function(svg,result,host){
  const cfg=result.interaction;if(!cfg)return;
  const hidden=host._xplotHidden||(host._xplotHidden=new Set());
  for(const panel of cfg.panels||[]){
   const marker=[...svg.querySelectorAll('[data-xplot-panel]')].find(e=>e.getAttribute('data-xplot-panel')===panel.id);if(!marker)continue;
   const root=marker.parentNode,b=panel.box;
   const objects=[...root.querySelectorAll('[data-xplot-object]')].filter(e=>e.ownerSVGElement===root);
   const legends=[...root.querySelectorAll('[data-xplot-legend]')].filter(e=>e.ownerSVGElement===root);
   const key=id=>panel.id+':'+id;
   function apply(){for(const e of objects)e.style.display=hidden.has(key(e.dataset.xplotObject))?'none':'';for(const e of legends){const off=hidden.has(key(e.dataset.xplotLegend));e.style.opacity=off?'.35':'1';e.setAttribute('aria-pressed',String(!off));}}
   if(cfg.legend){for(const e of legends){e.style.cursor='pointer';e.setAttribute('role','button');e.setAttribute('tabindex','0');const toggle=()=>{const k=key(e.dataset.xplotLegend);hidden.has(k)?hidden.delete(k):hidden.add(k);apply();};e.addEventListener('click',toggle);e.addEventListener('keydown',ev=>{if(ev.key==='Enter'||ev.key===' '){ev.preventDefault();toggle();}});}apply();}
   if(!(cfg.cursor||cfg.tooltip)||!panel.series.length)continue;
   const line=document.createElementNS(ns,'line');line.setAttribute('stroke','#888');line.setAttribute('stroke-dasharray','3 3');line.setAttribute('pointer-events','none');line.style.display='none';root.append(line);
   const tip=document.createElementNS(ns,'g');tip.setAttribute('pointer-events','none');tip.style.display='none';root.append(tip);
   const first=panel.series[0], axis=first.box, [lo,hi]=first.range;
   const transform=v=>first.type==='log'?Math.log(v):v;
   const toX=v=>axis.x+axis.width*(transform(v)-transform(lo))/(transform(hi)-transform(lo));
   const fromX=x=>{const v=transform(lo)+(x-axis.x)/axis.width*(transform(hi)-transform(lo));return first.type==='log'?Math.exp(v):v;};
   function clear(){line.style.display=tip.style.display='none';}
   function draw(value){const x=toX(value);if(!Number.isFinite(x)||x<b.x||x>b.x+b.width){clear();return;}
    if(cfg.cursor){for(const [k,v] of Object.entries({x1:x,x2:x,y1:b.y,y2:b.y+b.height}))line.setAttribute(k,v);line.style.display='';}
    if(cfg.tooltip){const rows=[];for(const s of panel.series){if(hidden.has(key(s.id)))continue;let nearest;for(const p of s.points){if(p[2]<b.x||p[2]>b.x+b.width)continue;if(!nearest||Math.abs(p[2]-x)<Math.abs(nearest[2]-x))nearest=p;}if(nearest){const t=s.type==='time'?new Date(nearest[0]*1000).toLocaleString():Number(nearest[0].toPrecision(6));rows.push(`${s.label}: ${Number(nearest[1].toPrecision(6))} (${t})`);}}
     tip.textContent='';if(!rows.length){tip.style.display='none';return;}const text=document.createElementNS(ns,'text');text.setAttribute('font-size','11');text.setAttribute('fill','#111');rows.forEach((row,i)=>{const t=document.createElementNS(ns,'tspan');t.setAttribute('x','5');t.setAttribute('y',String(14+i*14));t.textContent=row;text.append(t);});tip.append(text);tip.style.display='';const width=text.getBBox().width+10,height=rows.length*14+6;const rect=document.createElementNS(ns,'rect');rect.setAttribute('width',width);rect.setAttribute('height',height);rect.setAttribute('fill','#fff');rect.setAttribute('stroke','#888');tip.prepend(rect);tip.setAttribute('transform',`translate(${Math.max(b.x,Math.min(x+8,b.x+b.width-width))} ${b.y+4})`);}
   }
   const event='xplot-cursor';
   root.addEventListener('pointermove',ev=>{const matrix=root.getScreenCTM();if(!matrix)return;const p=new DOMPoint(ev.clientX,ev.clientY).matrixTransform(matrix.inverse());if(p.x<b.x||p.x>b.x+b.width||p.y<b.y||p.y>b.y+b.height){clear();return;}const v=fromX(p.x);draw(v);if(cfg.cursor&&cfg.cursor_group)document.dispatchEvent(new CustomEvent(event,{detail:{group:cfg.cursor_group,type:first.type,value:v,source:root}}));});
   root.addEventListener('pointerleave',()=>{clear();if(cfg.cursor&&cfg.cursor_group)document.dispatchEvent(new CustomEvent(event,{detail:{group:cfg.cursor_group,type:first.type,value:null,source:root}}));});
   if(cfg.cursor&&cfg.cursor_group){const listener=ev=>{if(!root.isConnected){document.removeEventListener(event,listener);return;}const d=ev.detail;if(d.source!==root&&d.group===cfg.cursor_group&&d.type===first.type){d.value===null?clear():draw(d.value);}};document.addEventListener(event,listener);
    (svg._xplotCleanup||(svg._xplotCleanup=[])).push(()=>document.removeEventListener(event,listener));}
  }
 };
})();

// Xplot V28: standalone same-origin component, no frontend dependencies.
const groups = new Map();
// Layout membership is independent of navigation. Groups exist only for
// the duration of a batch, so changing a name cannot leave an empty group.
const layouts=new WeakMap();
const directions={horizontal:['left','right'],vertical:['top','bottom']};
function queueLayout(batch,external){
  if(external)batch.reset=true;
  if(batch.pending)return;
  batch.pending=true;
  requestAnimationFrame(()=>{
    batch.pending=false;
    const target=new Map();
    for(const m of batch.members){
      if(batch.reset)m.layoutRounds=0;
      target.set(m,{});
    }
    batch.reset=false;
    for(const dir of Object.keys(directions)){
      const horizontal=dir==='horizontal', dimension=horizontal?'width':'height';
      const sets=new Map();
      for(const m of batch.members){
        const name=m.layoutNames[dir], svg=m.querySelector('svg');
        if(!name||!svg)continue;
        const rect=svg.getBoundingClientRect();
        if(!rect[dimension])continue;
        const geometry=[rect[dimension],rect[horizontal?'left':'top'],Number(svg.getAttribute(dimension))];
        if(!sets.has(name))sets.set(name,{geometry,members:[],max:{},valid:true});
        const g=sets.get(name);
        if(geometry.some((v,i)=>Math.abs(v-g.geometry[i])>0.5))g.valid=false;
        g.members.push(m);
        for(const side of directions[dir])g.max[side]=Math.max(g.max[side]||0,m.layoutNeed[side]);
      }
      for(const g of sets.values()){
        if(!g.valid||g.members.length<2)continue;
        for(const m of g.members)for(const side of directions[dir]){
          if(m.layoutNeed[side]!==g.max[side])target.get(m)[side]=g.max[side];
        }
      }
    }
    for(const [m,padding] of target){
      const changed=JSON.stringify(padding)!==JSON.stringify(m.padding||{});
      if(!changed||m.layoutRounds>=4)continue;
      m.padding=padding;
      m.layoutDue=true;
      m.schedule();
    }
  });
}
function forgetLayout(m){
  if(m.layoutBatch){
    m.layoutBatch.members.delete(m);
    queueLayout(m.layoutBatch,true);
    m.layoutBatch=null;
  }
  m.layoutResize?.disconnect();
  m.layoutResize=null;
  m.padding={};
  m.layoutDue=false;
  m.layoutRounds=0;
}
function readLayout(m,svg,external){
  const get=k=>svg.getAttribute('data-xplot-'+k);
  const names={},need={};
  for(const dir of Object.keys(directions)){
    const key='sync-'+dir;
    names[dir]=m.hasAttribute(key)?m.getAttribute(key):get(key);
    for(const side of directions[dir]){
      if(get('padding-'+side)===null){forgetLayout(m);return;}
      need[side]=Math.max(Number(get('padding-'+side)),Number(get('configured-padding-'+side)));
    }
  }
  if(!names.horizontal&&!names.vertical){
    const restore=Object.keys(m.padding||{}).length>0;
    forgetLayout(m);
    if(restore){m.layoutDue=true;m.schedule();}
    return;
  }
  const doc=m.ownerDocument;
  if(!layouts.has(doc))layouts.set(doc,{members:new Set()});
  const batch=m.layoutBatch=layouts.get(doc);
  batch.members.add(m);
  m.layoutNames=names;
  m.layoutNeed=need;
  if(!m.layoutResize && typeof ResizeObserver!=='undefined'){
    m.layoutResize=new ResizeObserver(()=>{if(m.layoutBatch)queueLayout(m.layoutBatch,true);});
    m.layoutResize.observe(m.hostElement||m);
  }
  queueLayout(batch,external);
}
// FHEMWEB keeps its own navigation and transport, sharing the same layout batch.
window.XplotLayout={readLayout,forgetLayout};
class XplotView extends HTMLElement {
  static get observedAttributes(){return ['device','base','width','height','device-link','refresh','sync-horizontal','sync-vertical'];}
  base(){return (this.getAttribute('base')||document.querySelector('meta[name="fhemweb_url"]')?.content||'/fhem').replace(/\/+$/,'');}
  connectedCallback(){this.style.display='block';this.style.minHeight=(this.getAttribute('height')||150)+'px';this.visible=false;this.last=0;this.visibilityHandler=()=>this.schedule();document.addEventListener('visibilitychange',this.visibilityHandler);this.observer=new IntersectionObserver(entries=>{this.visible=entries[entries.length-1].isIntersecting;if(this.layoutBatch)queueLayout(this.layoutBatch,false);this.schedule();});this.observer.observe(this);}
  disconnectedCallback(){this.latest=null;forgetLayout(this);this.cleanupPlot();this.observer?.disconnect();document.removeEventListener('visibilitychange',this.visibilityHandler);clearTimeout(this.timer);this.leave();this.abort?.abort();this.visible=false;}
  attributeChangedCallback(name,oldValue,newValue){
    if(!this.isConnected||oldValue===newValue)return;
    if(name==='device'||name==='base')this.latest=null;
    if(name!=='refresh'){
      const membership=name.startsWith('sync-');
      const svg=membership&&this.querySelector('svg');
      if(svg&&this.last&&!this.loading&&!this.group?.busy){
        readLayout(this,svg,true);
      }else{
        forgetLayout(this);
        if(!membership)this.leave();
        this.last=0;
        this.abort?.abort();
      }
    }
    this.schedule();
  }
  active(){return this.isConnected&&this.visible&&!document.hidden&&getComputedStyle(this).visibility==='visible';}
  schedule(){clearTimeout(this.timer);if(!this.active()||this.loading||this.group?.busy)return;const interval=Number(this.getAttribute('refresh')||0)*1000;const due=this.layoutDue||!this.last?0:interval>0?Math.max(0,this.last+interval-Date.now()):Infinity;if(Number.isFinite(due))this.timer=setTimeout(()=>{if(this.active())this.refresh();},Math.min(due,2147483647));}
  leave(){if(this.group){this.group.members.delete(this);if(!this.group.members.size)groups.delete(this.group.key);this.group=null;}}
  async fetchPlot(state,retry=true,syncing=false,latest=this.latest){
    this.abort?.abort(); const controller=new AbortController();this.abort=controller;
    const base=this.base();
    const q=new URLSearchParams({dev:this.getAttribute('device')||'',format:'json'});
    for(const k of ['width','height','device-link'])if(this.hasAttribute(k))q.set(k.replace('-','_'),this.getAttribute(k)||'1');
    if(state)for(const k of ['range','offset','now'])q.set(k,state[k]);
    if(latest){
      // Only a live anchor can refresh. The server also compares the
      // requested level and offset with this member's own configuration.
      if(state&&!syncing&&!state.anchored&&state.range===this.initialRange&&state.offset===this.initialOffset)
        q.set('live','1');
      else if(state||syncing)q.set('latest',JSON.stringify(latest));
    }
    const padding=this.padding||(this.padding={});
    for(const side of Object.keys(padding))q.set('padding_'+side,padding[side]);
    const csrf=document.body.getAttribute('fwcsrf');if(csrf)q.set('fwcsrf',csrf);
    const response=await fetch(base.replace(/\/$/,'')+'/Xplot_render?'+q,{credentials:'same-origin',cache:'no-store',signal:controller.signal});
    if(controller.signal.aborted||controller!==this.abort)throw new DOMException('Stale','AbortError');
    if(!response.ok)throw Error('HTTP '+response.status);
    const r=await response.json();
    if(controller.signal.aborted||controller!==this.abort||padding!==this.padding)throw new DOMException('Stale','AbortError');
    if(!r.success&&retry&&Object.keys(padding).length&&/Insufficient space|exceed/i.test(r.error?.message||'')){
      this.padding={};
      return this.fetchPlot(state,false,syncing,latest);
    }
    if(!r.success)throw Error(r.error?.message||'Render failed');
    const doc=new DOMParser().parseFromString(r.output.content,'image/svg+xml');
    if(doc.documentElement.localName!=='svg'||doc.querySelector('parsererror'))throw Error('Invalid SVG');
    return {r,controller,svg:document.importNode(doc.documentElement,true)};
  }
  cleanupPlot(){
    const svg=this.querySelector('svg');
    if(svg && svg._xplotCleanup)for(const fn of svg._xplotCleanup)fn();
  }
  display({r,svg,controller},external=true){
    if(controller!==this.abort||controller.signal.aborted||!this.isConnected)return;
    this.latest=r.latest;
    if(this.group&&this.latest)this.group.hasLatest=true;
    this.cleanupPlot();
    this.textContent='';this.style.display='block';this.style.maxWidth='100%';
    if(this.group && this.group.members.values().next().value===this){
      const bar=document.createElement('div');const g=this.group;
      for(const [label,action] of [['−','out'],['+','in'],['‹','prev'],['›','next']]){
        const b=document.createElement('button');b.type='button';b.textContent=label;b.title=action;
        b.onclick=()=>this.navigate(action);bar.append(b);
      }this.append(bar);
    }
    svg.style.cssText='display:block;width:100%;height:auto;max-width:'+r.canvas_size.width+'px';this.append(svg);this.last=Date.now();window.XplotInteraction?.(svg,r,this);window.XplotMedia(svg);readLayout(this,svg,external);
  }
  async refresh(){if(this.loading||this.group?.busy||!this.active())return;this.loading=true;
    const syncing=this.layoutDue;
    this.layoutDue=false;
    if(syncing)this.layoutRounds++;
    try{
    const state=this.group?.state;
    if(!syncing&&state&&(!state.anchored||!this.group.hasLatest)&&(state.offset===0||this.latest&&state.offset===this.initialOffset))
      state.now=Math.floor(Date.now()/1000);
    const loaded=await this.fetchPlot(state,true,syncing);
    if(!this.active()||state!==this.group?.state){if(syncing)this.layoutDue=true;return;}
    const cfg=loaded.r.navigation;
    if(cfg&&!this.group){this.initialRange=cfg.range;this.initialOffset=Number(cfg.offset||0);const key=this.base()+'|'+cfg.group;
      let g=groups.get(key);if(!g){g={key,members:new Set(),levels:cfg.levels,state:{range:cfg.range,offset:this.initialOffset,now:Math.floor(Date.now()/1000)}};groups.set(key,g);}
      g.members.add(this);this.group=g;
      if(loaded.r.latest)g.hasLatest=true;
      if(g.members.size>1){
        const joined=g.state;
        const aligned=await this.fetchPlot(joined,true,false,loaded.r.latest);
        if(joined===g.state)this.display(aligned);
        return;
      }
    }this.display(loaded,!syncing);
  }catch(e){if(e.name!=='AbortError'){if(!this.last)this.textContent=e.message;this.last=Date.now();}}finally{this.loading=false;this.schedule();}}
  async navigate(action){const g=this.group;if(!g||g.busy)return;g.busy=true;
    const state={...g.state};try{
      if(action==='prev')state.offset--;else if(action==='next'){
        if(state.offset===0&&state.anchored&&g.hasLatest){state.anchored=false;state.now=Math.floor(Date.now()/1000);}
        else state.offset=Math.min(0,state.offset+1);
      }
      else {const i=g.levels.indexOf(state.range);state.range=g.levels[Math.max(0,Math.min(g.levels.length-1,i+(action==='in'?-1:1)))];
        if(state.offset!==0)state.anchored=true;
        const d=new Date(state.now*1000),parts=g.state.range.split(' '),n=(parts.length===2?Number(parts[0]):1)*state.offset,u=parts[parts.length-1].replace(/s$/,'');
        if(u==='hour')d.setHours(d.getHours()+n);else if(u==='day'||u==='week')d.setDate(d.getDate()+n*(u==='week'?7:1));else if(u==='month'){d.setDate(1);d.setMonth(d.getMonth()+n);}else if(u==='year'){d.setMonth(0,1);d.setFullYear(d.getFullYear()+n);}
        state.now=Math.floor(d.getTime()/1000);state.offset=0;}
      if(g.hasLatest&&!state.anchored&&[...g.members].some(m=>m.latest&&m.initialOffset===state.offset&&m.initialRange===state.range))
        state.now=Math.floor(Date.now()/1000);
      const members=[...g.members].filter(m=>m.active()&&!m.loading);const loaded=await Promise.all(members.map(m=>m.fetchPlot(state)));g.state=state;for(const m of g.members)if(!members.includes(m))m.last=0;members.forEach((m,i)=>{if(m.active())m.display(loaded[i]);else m.last=0;});
    }catch(e){if(e.name==='AbortError')return;const error=document.createElement('div');error.textContent=e.message;this.append(error);}finally{g.busy=false;for(const m of g.members)m.schedule();}}
}
if(!customElements.get('xplot-view'))customElements.define('xplot-view',XplotView);
