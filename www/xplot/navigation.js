(function () {
  'use strict';
  if (window.XplotNavigation) return;
  window.XplotNavigation = true;
  const {readLayout,forgetLayout}=window.XplotLayout;
  const views=new WeakMap();
  function cleanup(el){
    for(const fn of el.querySelector('svg')?._xplotCleanup||[])fn();
  }
  function register(el){
    const view={
      hostElement:el,ownerDocument:el.ownerDocument,padding:{},layoutRounds:0,
      querySelector:k=>el.querySelector(k),hasAttribute:k=>el.hasAttribute(k),
      getAttribute:k=>el.getAttribute(k),
      async schedule(){
        if(!view.layoutDue||view.navigating||!el.isConnected)return;
        view.layoutDue=false;
        view.layoutRounds++;
        try{
          const loaded=await load(el,view.range,view.now,true);
          display(el,loaded);
        }catch(e){if(e.name!=='AbortError')console.warn(e);}
      }
    };
    views.set(el,view);
    return view;
  }
  async function load(el, range, now, syncing=false, live=false) {
    const view=views.get(el);
    view.controller?.abort();
    const controller=view.controller=new AbortController();
    const padding=view.padding;
    const device=el.dataset.xplotDevice;
    const identity=JSON.stringify([el.dataset.xplotBase,device]);
    if(view.identity!==identity){view.latest=null;view.identity=identity;}
    const q=new URLSearchParams({dev:device});
    if(view.latest&&(syncing||range!==undefined)){
      if(live&&!syncing)q.set('live','1');
      else q.set('latest',JSON.stringify(view.latest));
    }
    for(const [side,value] of Object.entries(padding))q.set('padding_'+side,value);
    if(range!==undefined) {q.set('range',range);q.set('now',now);}
    const csrf=document.body.getAttribute('fwcsrf'); if(csrf)q.set('fwcsrf',csrf);
    async function request(endpoint) {
      const res=await fetch(el.dataset.xplotBase+'/'+endpoint+'?'+q,{credentials:'same-origin',cache:'no-store',signal:controller.signal});
      if(!res.ok) throw new Error('HTTP '+res.status);
      return res.json();
    }
    try {
      let result=await request('Xplot_showLog');
      if(result.retry_sync) result=await request('Xplot_renderSync');
      if(controller.signal.aborted)throw new DOMException('Stale','AbortError');
      if(!result.success&&Object.keys(padding).length&&/Insufficient space|exceed/i.test(result.error?.message||'')){
        view.padding={};
        return load(el,range,now,syncing,live);
      }
      if(!result.success) throw new Error('Xplot error: '+(result.error?.message||'unknown error'));
      const doc=new DOMParser().parseFromString(result.output.content,'image/svg+xml');
      if(doc.documentElement.localName!=='svg'||doc.querySelector('parsererror')) throw new Error('Invalid SVG');
      return {identity,svg:document.importNode(doc.documentElement,true),result,controller,range,now,syncing,padding};
    } catch(e) {e.device=device;throw e;}
  }
  function display(el, loaded) {
    const view=views.get(el);
    if(!view||!el.isConnected||view.controller!==loaded.controller)return;
    if(loaded.identity!==JSON.stringify([el.dataset.xplotBase,el.dataset.xplotDevice]))return;
    view.latest=loaded.result.latest;
    view.range=loaded.range;
    view.now=loaded.now;
    view.padding=loaded.padding;
    view.layoutDue=false;
    cleanup(el);
    const {svg,result}=loaded;
    const size=result.canvas_size||{};
    el.style.cssText=`width:${size.width||800}px;height:${size.height||400}px;max-width:100%;overflow:hidden`;
    svg.style.cssText='width:100%;height:100%;max-width:none;display:block';
    el.replaceChildren(svg);window.XplotInteraction?.(svg,result,el);window.XplotMedia(svg);el.removeAttribute('aria-busy');
    readLayout(view,svg,!loaded.syncing);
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
    const selector='[data-xplot-device]';
    function visit(node,fn){
      if(node.nodeType!==1)return;
      if(node.matches(selector))fn(node);
      node.querySelectorAll(selector).forEach(fn);
    }
    new MutationObserver(records=>{
      const added=new Set();
      for(const record of records){
        for(const node of record.removedNodes)visit(node,el=>{
          const view=views.get(el);
          if(!view||el.isConnected)return;
          view.controller?.abort();
          forgetLayout(view);
          cleanup(el);
          view.leave?.();
          views.delete(el);
        });
        for(const node of record.addedNodes)visit(node,el=>{
          if(el.isConnected&&!views.has(el))added.add(el);
        });
      }
      if(added.size)start([...added]);
    }).observe(document.body,{childList:true,subtree:true});
    await start([...document.querySelectorAll(selector)]);
  }
  async function start(plots){
    const initial=await Promise.all(plots.map(async el=>{
      const view=register(el);
      try {
        const loaded=await load(el);if(view!==views.get(el))return null;display(el,loaded);
        if(loaded.result.navigation) return {el,cfg:{...loaded.result.navigation,device:el.dataset.xplotDevice}};
      } catch(e) {if(view===views.get(el))showError(el,e,el.dataset.xplotDevice);}
      return null;
    }));
    const groups = new Map();
    initial.filter(item=>item&&views.has(item.el)).forEach(({el,cfg})=>{
      if (!groups.has(cfg.group)) groups.set(cfg.group, []);
      groups.get(cfg.group).push({el,cfg});
    });
    for (const members of groups.values()) {
      const cfg = members[0].cfg;
      let range = cfg.range, anchor = new Date(), offset = Number(cfg.offset || 0), anchored=false;
      const bar = document.createElement('div'); bar.className = 'xplot-navigation';
      members[0].el.before(bar);
      for(const member of members)views.get(member.el).leave=()=>{
        members.splice(members.indexOf(member),1);
        if(!members.length)bar.remove();
        else members[0].el.before(bar);
      };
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
        const active=members.slice();
        for(const {el} of active)views.get(el).navigating=true;
        const old=[range,anchor,offset,anchored];
        try {
          if(key==='in'||key==='out') {
            if(offset!==0)anchored=true;
            anchor=shift(anchor,range,offset); offset=0;
            let i=cfg.levels.indexOf(range); if(i<0)i=cfg.levels.indexOf('day');
            range=cfg.levels[Math.max(0,Math.min(cfg.levels.length-1,i+(key==='in'?-1:1)))];
          } else if(key==='prev') offset--;
          else if(offset<0) offset++;
          else {
            const now=Date.now();
            anchor=new Date(Math.min(now,shift(anchor,range,1).getTime()));
            anchored=anchor.getTime()<now;
          }
          if(!anchored&&active.some(({el})=>views.get(el).latest))anchor=new Date();
          const spec=(range+' '+offset).replace(/ /g,'_');
          const results=await Promise.all(active.map(({el,cfg})=>load(el,spec,Math.floor(anchor.getTime()/1000),
            false,!anchored&&range===cfg.range&&offset===Number(cfg.offset||0))));
          results.forEach((loaded,i)=>display(active[i].el,loaded));
          status.textContent='';
        } catch(e) {
          [range,anchor,offset,anchored]=old; status.textContent='';
          if(e.device) {
            const link=document.createElement('a');
            link.href='?detail='+encodeURIComponent(e.device); link.textContent=e.device;
            status.append(link, ': ');
          }
          status.append(document.createTextNode(e.message));
        }
        finally {
          busy=false;update();
          for(const {el} of members){
            const view=views.get(el);
            view.navigating=false;
            view.schedule();
          }
        }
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
