// Exercise the component with a controlled animation frame and no network.
const assert=require('assert').strict;
const frames=[];
global.window={};
global.document={body:{getAttribute:()=>null},querySelector:()=>null,removeEventListener(){}};
global.HTMLElement=class {};
global.customElements={get:()=>null,define:(name,cls)=>global.View=cls};
global.requestAnimationFrame=fn=>frames.push(fn);
const code=require('fs').readFileSync(__dirname+'/../../../www/xplot/xplot.js','utf8');
require('vm').runInThisContext(code);
function flush(){assert.equal(frames.length,1);frames.shift()();}
function plot(horizontal,vertical,left,top,width=400){
  const m=new View();
  const attrs={'sync-horizontal':horizontal,'sync-vertical':vertical,
    'padding-left':left,'padding-right':5,'padding-top':top,'padding-bottom':10};
  const svg={
    getAttribute:key=>key==='width'?width:key==='height'?200:attrs[key.slice(11)]??null,
    getBoundingClientRect:()=>({width,height:200,left:0,top:0})
  };
  Object.assign(m,{ownerDocument:document,isConnected:true,attrs,html:{},count:0,
    getAttribute:k=>m.html[k],hasAttribute:k=>k in m.html,
    querySelector:()=>svg,schedule:()=>m.count++,read:(external=true)=>readLayout(m,svg,external)});
  m.read();
  return m;
}
async function test(){
  const a=plot('g','g',10,40),b=plot('g',null,20,90),c=plot(null,'g',100,50);
  const d=plot(null,null,100,100);
  flush();
  assert.deepEqual(a.padding,{left:20,top:50});
  assert.equal(a.count,1);
  assert.equal(d.layoutBatch,undefined);
  a.read();flush();assert.equal(a.count,1);
  b.attrs['configured-padding-left']=80;b.read();flush();assert.equal(a.padding.left,80);
  delete b.attrs['configured-padding-left'];b.read();flush();assert.equal(a.padding.left,20);
  a.html['sync-horizontal']='other';a.read();flush();assert.deepEqual(a.padding,{top:50});
  delete a.html['sync-horizontal'];a.read();flush();
  const bad=plot('g',null,30,10,500);flush();assert.equal(a.padding.left,undefined);
  bad.disconnectedCallback();flush();assert.equal(a.padding.left,20);
  a.layoutRounds=4;b.attrs['padding-left']=60;b.read(false);flush();assert.equal(a.padding.left,20);
  b.read();flush();assert.equal(a.padding.left,60);
  const batch=a.layoutBatch;
  b.disconnectedCallback();flush();assert.deepEqual(a.padding,{top:50});
  b.read();flush();assert.equal(a.padding.left,60);
  let release;
  global.fetch=url=>{
    assert.match(url,/padding_left=60/);
    assert.match(url,/padding_top=50/);
    assert.match(url,/range=day/);
    return new Promise(resolve=>{release=resolve;});
  };
  const stale=a.fetchPlot({range:'day',offset:0,now:10});
  a.disconnectedCallback();release({ok:true});
  await assert.rejects(stale,{name:'AbortError'});
  global.fetch=async()=>({ok:false,status:503});
  await assert.rejects(b.fetchPlot(),/HTTP 503/);
  b.disconnectedCallback();c.disconnectedCallback();flush();
  assert.equal(batch.members.size,0);
}
test().catch(error=>{console.error(error);process.exitCode=1;});
