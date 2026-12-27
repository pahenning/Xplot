// Exercise the real request and display boundaries without a browser or timers.
const assert=require('node:assert/strict');
const run=name=>require('vm').runInThisContext(require('fs').readFileSync(__dirname+'/../../../www/xplot/'+name+'.js','utf8'));
global.window={};
global.HTMLElement=class {};
global.customElements={get:()=>null,define:(_,cls)=>global.View=cls};
global.MutationObserver=class {observe(){}};
const buttons={},plots=[],requests=[];
global.document={
 body:{getAttribute:()=>null},querySelector:()=>null,removeEventListener(){},
 querySelectorAll:k=>k.startsWith('a[')?[]:plots,importNode:x=>x,
 createElement:()=>({setAttribute(){},append(b){if(b.title)buttons[b.title]=b;}})
};
global.DOMParser=class {parseFromString(){return {documentElement:{
 localName:'svg',style:{},getAttribute:()=>null},querySelector:()=>null};}};
run('xplot');
window.XplotMedia=()=>{};
window.XplotInteraction=()=>{};
let retry=false;
global.fetch=async url=>{
 const q=new URL(url,'http://localhost').searchParams;
 requests.push({url,q});
 if(retry){retry=false;return {ok:true,json:()=>({retry_sync:true})};}
 const latest=q.has('latest')&&!q.has('live')?JSON.parse(q.get('latest')):
   {identity:q.get('dev'),pairs:{'d.y':[requests.length,0]}};
 return {ok:true,json:()=>({success:true,output:{content:''},canvas_size:{width:400},
   navigation:{group:'g',range:'day',levels:['hour','day','week']},latest})};
};
function member(device){
 return Object.assign(new View(),{isConnected:true,style:{},active:()=>true,schedule(){},
  hasAttribute:()=>false,getAttribute:k=>k==='device'?device:null,querySelector:()=>null,append(){}});
}
async function test(){
 const a=member('A'),b=member('B');
 await a.refresh();
 await a.navigate('prev');
 assert.equal(a.latest.pairs['d.y'][0],1);
 await b.refresh();
 assert.equal(b.latest.identity,'B');
 assert.equal(JSON.parse(requests.at(-1).q.get('latest')).identity,'B');
 await a.navigate('in');
 assert.equal(requests.at(-1).q.get('offset'),'0');
 assert(!requests.at(-1).q.has('live'));
 await a.refresh();
 assert(!requests.at(-1).q.has('live'));
 await a.navigate('out');
 await a.navigate('next');
 const before=a.latest;
 a.layoutDue=true;
 await a.refresh();
 assert.deepEqual(a.latest,before);
 const count=requests.length;
 for(let i=0;i<100;i++)await a.refresh();
 assert.equal(requests.length,count+100);
 assert.equal(a.latest.pairs['d.y'][0],requests.length);
 const old=await a.fetchPlot();
 await a.refresh();
 a.display(old);
 assert.equal(a.latest.pairs['d.y'][0],requests.length);
 a.disconnectedCallback();b.disconnectedCallback();
 assert.equal(a.latest,null);
 plots.push({dataset:{xplotDevice:'F',xplotBase:'/fhem'},isConnected:true,style:{},
  querySelector:()=>null,hasAttribute:()=>false,replaceChildren(){},removeAttribute(){},before(){}});
 run('navigation');
 await new Promise(resolve=>setImmediate(resolve));
 retry=true;
 await buttons.Prev.onclick();
 assert.match(requests.at(-1).url,/renderSync/);
 assert.equal(requests.at(-1).q.get('latest'),requests.at(-2).q.get('latest'));
 assert.equal(JSON.parse(requests.at(-1).q.get('latest')).identity,'F');
 await buttons['Zoom in'].onclick();
 assert(!requests.at(-1).q.has('live'));
}
test().catch(e=>{console.error(e);process.exitCode=1;});
