// Run both frontend scripts against the Perl endpoint. Only DOM and network are simulated.
const assert=require('assert').strict;
const {execFileSync}=require('child_process');
const frames=[],plots=[],views=new WeakMap();
let mutate,scale=1000000,width=600,requests=0;
global.window={};
global.HTMLElement=class {};
global.customElements={get:()=>null,define(){}};
global.document={body:{getAttribute:()=>null},querySelectorAll:()=>plots,importNode:x=>x};
global.MutationObserver=class {constructor(fn){mutate=fn;} observe(){}};
global.requestAnimationFrame=fn=>frames.push(fn);
function parse(content){
  const root=content.match(/<svg [^>]+>/)[0];
  const attrs=Object.fromEntries([...root.matchAll(/([\w-]+)="([^"]*)"/g)].map(m=>m.slice(1)));
  const [,x,y,w,h]=content.match(/<rect x="([^"]+)" y="([^"]+)" width="([^"]+)" height="([^"]+)"[^>]* stroke="/).map(Number);
  return {localName:'svg',style:{},edges:[x,x+w,y,y+h,w,h].map(v=>+v.toFixed(5)),
    labels:content.match(/<text [^>]*>[^<]+/g).map(s=>s.split('>').pop()),
    getAttribute:k=>attrs[k]??null,getBoundingClientRect:()=>({width:+attrs.width,height:300,left:0,top:0})};
}
global.DOMParser=class {parseFromString(s){return {documentElement:parse(s),querySelector:()=>null};}};
function render(dev,padding={}){
  const args={dev};
  for(const [k,v] of Object.entries(padding))args['padding_'+k]=v;
  const r=JSON.parse(execFileSync('perl',[__dirname+'/sync_render.pl',JSON.stringify(args),scale,width]));
  return r;
}
global.fetch=async url=>{
  requests++;
  const q=new URL(url,'http://localhost').searchParams;
  const padding={};
  for(const [k,v] of q)if(k.startsWith('padding_'))padding[k.slice(8)]=v;
  return {ok:true,json:()=>render(q.get('dev'),padding)};
};
function host(name){
  return {dataset:{xplotDevice:name,xplotBase:'/fhem'},style:{},ownerDocument:document,
    nodeType:1,isConnected:true,matches:()=>true,querySelectorAll:()=>[],querySelector(){return this.svg;},
    attrs:{},hasAttribute(k){return k in this.attrs;},getAttribute(k){return this.attrs[k];},removeAttribute(){},replaceChildren(svg){this.svg=svg;}};
}
async function settle(){
  for(let n=0;n<8;n++){
    await new Promise(resolve=>setImmediate(resolve));
    if(!frames.length)return;
    frames.splice(0).forEach(fn=>fn());
  }
  assert.fail('layout did not settle');
}
function change(el,add){
  el.isConnected=add;
  mutate([{addedNodes:add?[el]:[],removedNodes:add?[]:[el]}]);
}
async function test(){
  const [a,b,c,d,solo]=['gasd','gasm','wasserd','wasserm','solo'].map(host);
  plots.push(c,b,a,solo);
  require('../../../www/xplot/xplot.js');
  window.XplotInteraction=window.XplotMedia=()=>{};
  const {readLayout}=window.XplotLayout;
  window.XplotLayout.readLayout=(m,...args)=>{views.set(m.hostElement,m);readLayout(m,...args);};
  require('../../../www/xplot/navigation.js');
  await settle();
  const original=solo.svg;
  const before=a.svg.edges[1];
  change(d,true);await settle();
  const all=[a,b,c,d];
  function check(){
    const raw=all.map(el=>parse(render(el.dataset.xplotDevice).output.content));
    const [l,r,t,bottom]=[0,1,2,3].map(i=>(i%2?Math.min:Math.max)(...raw.map(s=>s.edges[i])));
    all.forEach((el,i)=>{
      assert.deepEqual(el.svg.edges,[l,r,t,bottom,+(r-l).toFixed(5),+(bottom-t).toFixed(5)]);
      assert.deepEqual(el.svg.labels,raw[i].labels);
    });
    assert.equal(solo.svg,original);
  }
  check();
  assert.ok(a.svg.edges[1]<before);
  async function refresh(el){
    const m=views.get(el);
    const r=render(el.dataset.xplotDevice,m.padding);
    assert.ok(r.success);
    el.svg=parse(r.output.content);
    readLayout(m,el.svg,true);
  }
  const count=requests;
  for(let i=0;i<3;i++){await refresh(d);await settle();}
  assert.equal(requests,count);
  scale=100;await refresh(d);await settle();check();
  scale=10000000;await refresh(d);await settle();check();
  width=720;for(const el of all)await refresh(el);
  await settle();check();
  // Same name in the other namespace, split rows by time range.
  for(const el of [a,c]){
    el.attrs['sync-vertical']='consumable';
    readLayout(views.get(el),el.svg,true);
  }
  await settle();
  assert.deepEqual(a.svg.edges,c.svg.edges);
  assert.deepEqual(b.svg.edges,d.svg.edges);
  assert.deepEqual(a.svg.edges.slice(0,2),b.svg.edges.slice(0,2));
  assert.notDeepEqual(a.svg.edges.slice(2,4),b.svg.edges.slice(2,4));
  for(const el of [a,c]){
    delete el.attrs['sync-vertical'];
    readLayout(views.get(el),el.svg,true);
  }
  await settle();check();
  const expected=a.svg.edges;
  for(const el of all)change(el,false);
  await settle();
  for(const el of all.reverse()){change(el,true);await settle();}
  assert.deepEqual(a.svg.edges,expected);check();
  change(d,false);await settle();
  assert.ok(a.svg.edges[1]>expected[1]);
}
test().catch(e=>{console.error(e);process.exitCode=1;});
