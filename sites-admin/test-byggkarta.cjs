const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');

const source=fs.readFileSync(__dirname+'/src/js/28-byggkarta.js','utf8');

const els={
  byggkartaMessage:{textContent:''},
  byggkartaSummary:{innerHTML:''},
  byggkartaBody:{innerHTML:''},
  app:{append(){}}
};
const ctx={
  console,Date,
  document:{createElement:()=>({id:'',className:'',dataset:{},hidden:false,innerHTML:'',textContent:''}),head:{append(){}}},
  $:id=>els[id]||null,
  PF:{
    projects:[
      {id:'p1',name:'Projekt ett',status:'aktiv'},
      {id:'p2',name:'Projekt två',status:'pausad'},
      {id:'p3',name:'Stoppat projekt',status:'dödad'}
    ],
    tasks:[
      {id:'a',board_project_id:'p1',status:'completed',goal:'Klar A',created_at:'2026-10-20T10:00:00Z'},
      {id:'b',board_project_id:'p1',status:'running',goal:'Pågår B',created_at:'2026-10-21T10:00:00Z'},
      {id:'c',board_project_id:'p1',status:'queued',goal:'Nästa C',created_at:'2026-10-22T10:00:00Z'},
      {id:'d',board_project_id:'p1',status:'failed',goal:'Blockerad D',created_at:'2026-10-23T10:00:00Z'},
      {id:'e',board_project_id:'p2',status:'completed',goal:'P2 klar',created_at:'2026-10-24T10:00:00Z'},
      {id:'f',board_project_id:'p3',status:'completed',goal:'Stoppat får inte synas',created_at:'2026-10-25T10:00:00Z'}
    ]
  },
  UTV_LAGEN:{byggt:'Byggt',pagar:'Pågår',nasta:'Nästa',blockerat:'Blockerat'},
  pfFel:null,
  esc:value=>String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
  utvAktivtProjekt:project=>['aktiv','pausad'].includes(String(project?.status||'').toLowerCase()),
  utvPost:(kind,row)=>({kind,row,lage:{completed:'byggt',running:'pagar',queued:'nasta',failed:'blockerat'}[row.status],titel:row.goal,kostnad:null,datum:row.created_at}),
  utvCard:post=>'<article data-post="'+post.lage+'">'+post.titel+'</article>',
  projektUtvecklingPoster:project=>{
    const poster=(ctx.PF.tasks||[]).filter(task=>task.board_project_id===project.id).map(task=>ctx.utvPost('task',task));
    const harFramdrift=poster.some(post=>post.lage==='pagar'||post.lage==='nasta');
    if(!harFramdrift&&project.next_action)poster.push({kind:'next',row:{},lage:'nasta',titel:project.next_action,kostnad:null,datum:project.updated_at});
    return poster;
  },
  loadPortfolio:async function(){},
  loadThin:async function(){}
};
vm.createContext(ctx);
vm.runInContext(source+';this.bkPoster=bkPoster;this.bkLane=bkLane;this.renderByggkarta=renderByggkarta;',ctx);

const poster=ctx.bkPoster();
assert.equal(poster.length,5,'bara aktiva och pausade projekt ingår');
assert(poster.some(x=>x.project.id==='p1')&&poster.some(x=>x.project.id==='p2'));
assert(!poster.some(x=>x.project.id==='p3'),'stoppat projekt får inte visas');
assert(!els.byggkartaBody.innerHTML.includes('Stoppat får inte synas'),'stoppat projekts uppdrag får inte läcka in');

for(const lage of ['byggt','pagar','nasta','blockerat']){
  assert(els.byggkartaBody.innerHTML.includes('data-byggkarta-lage="'+lage+'"'),'kartan saknar fältet '+lage);
}
assert(els.byggkartaBody.innerHTML.includes('Projekt ett')&&els.byggkartaBody.innerHTML.includes('Projekt två'),'varje kort märks med projekt');
assert(els.byggkartaBody.innerHTML.includes('Klar A')&&els.byggkartaBody.innerHTML.includes('P2 klar'),'byggda kort visas');
assert(els.byggkartaBody.innerHTML.includes('Pågår B')&&els.byggkartaBody.innerHTML.includes('Blockerad D'),'pågående och blockerade kort visas');
assert(els.byggkartaSummary.innerHTML.includes('>2</b>'),'sammanräkningen visar två byggda');
assert(els.byggkartaMessage.textContent.includes('Aktiva projekt: 2'),'meddelandet räknar aktiva projekt');
assert(!/service_role|SUPABASE_SERVICE/.test(source),'kartan innehåller ingen servernyckel');

const nav=fs.readFileSync(__dirname+'/src/js/15-nav.js','utf8');
assert(nav.includes("byggkarta:{etikett:'Byggkarta'")&&nav.includes("post:'projects'"),'Byggkarta är en vy under Projekt');

const built=fs.readFileSync(__dirname+'/index.html','utf8');
assert(built.includes(source),'den byggda enkelfilen innehåller byggkartan');

console.log('PASS global build map shows active projects in four evidence states without leaking stopped work');
