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
     tip.replaceChildren();if(!rows.length){tip.style.display='none';return;}const text=document.createElementNS(ns,'text');text.setAttribute('font-size','11');text.setAttribute('fill','#111');rows.forEach((row,i)=>{const t=document.createElementNS(ns,'tspan');t.setAttribute('x','5');t.setAttribute('y',String(14+i*14));t.textContent=row;text.append(t);});tip.append(text);tip.style.display='';const width=text.getBBox().width+10,height=rows.length*14+6;const rect=document.createElementNS(ns,'rect');rect.setAttribute('width',width);rect.setAttribute('height',height);rect.setAttribute('fill','#fff');rect.setAttribute('stroke','#888');tip.prepend(rect);tip.setAttribute('transform',`translate(${Math.max(b.x,Math.min(x+8,b.x+b.width-width))} ${b.y+4})`);}
   }
   const event='xplot-cursor';
   root.addEventListener('pointermove',ev=>{const matrix=root.getScreenCTM();if(!matrix)return;const p=new DOMPoint(ev.clientX,ev.clientY).matrixTransform(matrix.inverse());if(p.x<b.x||p.x>b.x+b.width||p.y<b.y||p.y>b.y+b.height){clear();return;}const v=fromX(p.x);draw(v);if(cfg.cursor&&cfg.cursor_group)document.dispatchEvent(new CustomEvent(event,{detail:{group:cfg.cursor_group,type:first.type,value:v,source:root}}));});
   root.addEventListener('pointerleave',()=>{clear();if(cfg.cursor&&cfg.cursor_group)document.dispatchEvent(new CustomEvent(event,{detail:{group:cfg.cursor_group,type:first.type,value:null,source:root}}));});
   if(cfg.cursor&&cfg.cursor_group){const listener=ev=>{if(!root.isConnected){document.removeEventListener(event,listener);return;}const d=ev.detail;if(d.source!==root&&d.group===cfg.cursor_group&&d.type===first.type){d.value===null?clear():draw(d.value);}};document.addEventListener(event,listener);}
  }
 };
})();

(function () {
  'use strict';
  if (window.XplotNavigation) return;
  window.XplotNavigation = true;
  async function load(el, range, now) {
    const device=el.dataset.xplotDevice;
    const q=new URLSearchParams({dev:device});
    if(range!==undefined) {q.set('range',range);q.set('now',now);}
    const csrf=document.body.getAttribute('fwcsrf'); if(csrf)q.set('fwcsrf',csrf);
    async function request(endpoint) {
      const res=await fetch(el.dataset.xplotBase+'/'+endpoint+'?'+q,{credentials:'same-origin',cache:'no-store'});
      if(!res.ok) throw new Error('HTTP '+res.status);
      return res.json();
    }
    try {
      let result=await request('Xplot_showLog');
      if(result.retry_sync) result=await request('Xplot_renderSync');
      if(!result.success) throw new Error('Xplot error: '+(result.error?.message||'unknown error'));
      const doc=new DOMParser().parseFromString(result.output.content,'image/svg+xml');
      if(doc.documentElement.localName!=='svg'||doc.querySelector('parsererror')) throw new Error('Invalid SVG');
      return {svg:document.importNode(doc.documentElement,true),result};
    } catch(e) {e.device=device;throw e;}
  }
  function display(el, loaded) {
    const {svg,result}=loaded;
    const size=result.canvas_size||{};
    el.style.cssText=`width:${size.width||800}px;height:${size.height||400}px;max-width:100%;overflow:hidden`;
    svg.style.cssText='width:100%;height:100%;max-width:none;display:block';
    el.replaceChildren(svg);window.XplotInteraction?.(svg,result,el);window.XplotMedia(svg);el.removeAttribute('aria-busy');
  }
  function showError(el,e,device) {
    const link=document.createElement('a');
    link.href='?detail='+encodeURIComponent(device);link.textContent=device;
    el.replaceChildren(link,document.createTextNode(': '+e.message));
    el.removeAttribute('aria-busy');
  }
  async function init() {
    // FHEMWEB requires the current web instance's CSRF token for style edit.
    // Do not store that token in the device's persistent internal values.
    const csrf = document.body.getAttribute('fwcsrf');
    if (csrf) document.querySelectorAll('a[href^="?cmd=style%20edit%20"]').forEach(link => {
      const url = new URL(link.href, location.href);
      if (!url.searchParams.get('cmd').endsWith('.xplot')) return;
      if (!url.searchParams.has('fwcsrf')) link.href += '&fwcsrf='+encodeURIComponent(csrf);
    });
    const plots=Array.from(document.querySelectorAll('[data-xplot-device]'));
    const initial=await Promise.all(plots.map(async el=>{
      try {
        const loaded=await load(el);display(el,loaded);
        if(loaded.result.navigation) return {el,cfg:{...loaded.result.navigation,device:el.dataset.xplotDevice}};
      } catch(e) {showError(el,e,el.dataset.xplotDevice);}
      return null;
    }));
    const groups = new Map();
    initial.filter(Boolean).forEach(({el,cfg})=>{
      if (!groups.has(cfg.group)) groups.set(cfg.group, []);
      groups.get(cfg.group).push({el,cfg});
    });
    for (const members of groups.values()) {
      const cfg = members[0].cfg;
      let range = cfg.range, anchor = new Date(), offset = cfg.offset || 0;
      const bar = document.createElement('div'); bar.className = 'xplot-navigation';
      members[0].el.before(bar);
      const status = document.createElement('span');
      const buttons = {};
      function update() {
        buttons.next.hidden = offset === 0 && shift(anchor,range,1).getTime() > Date.now();
        buttons.in.hidden = cfg.levels.indexOf(range) === 0;
        buttons.out.hidden = cfg.levels.indexOf(range) === cfg.levels.length-1;
      }
      function shift(date, r, n) {
        const d = new Date(date), parts = r.split(' '), count = parts.length===2 ? Number(parts[0]) : 1;
        const unit = parts.at(-1).replace(/s$/,''); n*=count;
        if(unit==='hour') d.setHours(d.getHours()+n);
        else if(unit==='day'||unit==='week') d.setDate(d.getDate()+n*(unit==='week'?7:1));
        else if(unit==='month') {d.setDate(1);d.setMonth(d.getMonth()+n);}
        else if(unit==='year') {d.setMonth(0,1);d.setFullYear(d.getFullYear()+n);}
        return d;
      }
      let busy=false;
      async function action(key) {
        if(busy)return; busy=true;
        const old=[range,anchor,offset];
        try {
          if(key==='in'||key==='out') {
            anchor=shift(anchor,range,offset); offset=0;
            let i=cfg.levels.indexOf(range); if(i<0)i=cfg.levels.indexOf('day');
            range=cfg.levels[Math.max(0,Math.min(cfg.levels.length-1,i+(key==='in'?-1:1)))];
          } else if(key==='prev') offset--;
          else if(offset<0) offset++;
          else anchor=new Date(Math.min(Date.now(),shift(anchor,range,1).getTime()));
          const spec=(range+' '+offset).replace(/ /g,'_');
          const results=await Promise.all(members.map(({el})=>load(el,spec,Math.floor(anchor.getTime()/1000))));
          results.forEach((loaded,i)=>display(members[i].el,loaded));
          status.textContent='';
        } catch(e) {
          [range,anchor,offset]=old; status.textContent='';
          if(e.device) {
            const link=document.createElement('a');
            link.href='?detail='+encodeURIComponent(e.device); link.textContent=e.device;
            status.append(link, ': ');
          }
          status.append(document.createTextNode(e.message));
        }
        finally {busy=false;update();}
      }
      for(const [key,label,icon] of [['in','Zoom in','Zoom-in'],['out','Zoom out','Zoom-out'],['prev','Prev','Prev'],['next','Next','Next']]) {
        const b=document.createElement('button');b.type='button';b.title=label;b.setAttribute('aria-label',label);
        b.textContent=({in:'+',out:'−',prev:'‹',next:'›'})[key];b.onclick=()=>action(key);bar.append(b);buttons[key]=b;
      }
      bar.append(status);update();
    }
  }
  if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init);else init();
})();
