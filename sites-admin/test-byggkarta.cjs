// Byggkartan: alla aktiva projekt i fyra lägen. Provet kör kartan mot de riktiga
// funktionerna i 14a-utveckling.js och 24a-projektutveckling.js, inte mot kopior,
// så att en ändring där också prövas här.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');

const src=f=>fs.readFileSync(__dirname+'/src/js/'+f,'utf8');
const utv=src('14a-utveckling.js'),pju=src('24a-projektutveckling.js'),source=src('28-byggkarta.js');
const mellan=(text,fran,till)=>{const i=text.indexOf(fran),j=text.indexOf(till,i+fran.length);assert(i>=0&&j>i,'hittar '+fran);return text.slice(i,j);};
const helper=utv.slice(0,utv.indexOf('// ---------- Dashboard DOM ----------'))
  +mellan(utv,'function utvCard(','function utvProjectSection(')
  +mellan(pju,'function projektUtvecklingPoster(','function projektUtvecklingLane(');

const els={byggkartaMessage:{textContent:''},byggkartaSummary:{innerHTML:''},byggkartaBody:{innerHTML:''}};
const ctx={
  console,Date,URL,
  document:{createElement:()=>({textContent:''}),head:{append(){}}},
  $:id=>els[id]||null,
  esc:value=>String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
  pfFel:null,
  PF:{
    projects:[
      {id:'p1',name:'Projekt ett',status:'aktiv'},
      {id:'p2',name:'Projekt <två>',status:'pausad',next_action:'Skriv erbjudandet',updated_at:'2026-10-24T09:00:00Z'},
      {id:'p3',name:'Stoppat projekt',status:'dödad'}
    ],
    tasks:[
      {id:'a',board_project_id:'p1',status:'completed',goal:'Klar A',created_at:'2026-10-20T10:00:00Z'},
      {id:'b',board_project_id:'p1',status:'running',goal:'Pågår B',created_at:'2026-10-21T10:00:00Z'},
      {id:'c',board_project_id:'p1',status:'pending',goal:'Nästa C',created_at:'2026-10-22T10:00:00Z'},
      {id:'d',board_project_id:'p1',status:'failed',goal:'Blockerad D',created_at:'2026-10-23T10:00:00Z'},
      {id:'e',board_project_id:'p2',status:'completed',goal:'P2 klar',created_at:'2026-10-24T10:00:00Z'},
      {id:'f',board_project_id:'p3',status:'completed',goal:'Stoppat får inte synas',created_at:'2026-10-25T10:00:00Z'}
    ]
  },
  loadPortfolio:async function(){},
  loadThin:async function(){}
};
vm.createContext(ctx);
vm.runInContext(helper+source+';this.bkPoster=bkPoster;this.renderByggkarta=renderByggkarta;',ctx);

const poster=ctx.bkPoster();
assert.equal(poster.length,6,'fyra uppdrag i p1, ett i p2 och p2:s nästa steg; inget från stoppat projekt');
assert(!poster.some(x=>x.project.id==='p3'),'stoppat projekt får inte visas');
const body=els.byggkartaBody.innerHTML;
assert(!body.includes('Stoppat får inte synas'),'stoppat projekts uppdrag får inte läcka in');
for(const lage of ['byggt','pagar','nasta','blockerat'])assert(body.includes('data-byggkarta-lage="'+lage+'"'),'kartan saknar fältet '+lage);
assert(body.includes('class="pju-lanes"')&&body.includes('class="pju-lane"'),'kartan använder projektflikens lane-stil');
assert(body.includes('class="utv-card"'),'korten ritas av den riktiga utvCard');
assert(body.includes('Projekt ett')&&body.includes('Projekt &lt;två&gt;'),'varje kort märks med projektets namn, escapat');
assert(body.includes('Skriv erbjudandet'),'projektets nästa steg kommer från projektUtvecklingPoster');
assert(els.byggkartaSummary.innerHTML.includes('<span>Byggt</span><b>2</b>'),'sammanräkningen visar två byggda');
assert(els.byggkartaMessage.textContent.includes('Aktiva projekt: 2'),'meddelandet räknar aktiva projekt');

// Läsfel: okänt, aldrig tomt.
ctx.PF.projects=[];ctx.pfFel='nätverk';ctx.renderByggkarta();
assert(els.byggkartaMessage.textContent.includes('okänd'),'läsfel visas som okänt');
assert(els.byggkartaBody.innerHTML.includes('kunde inte uppdateras'),'läsfel varnar i kartan');
assert(!/service_role|SUPABASE_SERVICE/.test(source),'kartan innehåller ingen servernyckel');

// Vyn går att nå: VYER har den och Projekt-vyn länkar dit.
const nav=src('15-nav.js');
assert(nav.includes("byggkarta:{etikett:'Byggkarta'")&&nav.includes("post:'projects'"),'Byggkarta är en vy under Projekt');
const layout=fs.readFileSync(__dirname+'/src/layout.html','utf8');
const projekt=mellan(layout,'<section id="view-projects"','<section id="view-');
assert(projekt.includes('<a href="#byggkarta" id="byggkartaLank">'),'Projekt-vyn länkar till byggkartan');
assert(layout.includes('<section id="view-byggkarta" class="app-view" data-view="byggkarta" hidden>'),'vyn finns i layouten');

const built=fs.readFileSync(__dirname+'/index.html','utf8');
assert(built.includes(source),'den byggda enkelfilen innehåller byggkartan');
assert(built.includes('href="#byggkarta"'),'den byggda enkelfilen innehåller länken');

console.log('PASS byggkartan: aktiva projekt i fyra lägen med riktiga funktioner, läsfel okänt och en väg dit från Projekt');
