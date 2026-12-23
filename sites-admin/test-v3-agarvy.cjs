'use strict';
// Riktade prov av projekt-, team- och beslutsvyn i den genererade v3-sidan.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const index=fs.readFileSync(path.join(__dirname,'v3/index.html'),'utf8');
const udd=(a,b)=>{
 const i=index.indexOf(a),j=index.indexOf(b,i+a.length);
 assert(i>=0&&j>i,'Byggd ägarvy och ordinarie routning finns');
 return index.slice(i,j);
};
const rollkod=udd('// ---------- v3: Company map','// ---------- v3:');
const vyskod=udd('// ---------- v3: beslutsunderlag','// ---------- v3: start');
const notiskod=udd('// Projektets olästa notiser','// ---------- v3: paritet C etapp B');
const ruttskod=udd('// ---------- v3: rutter','let valtProjekt=null;');
const nejkod=udd('function vidNejText(v){','// Ägarbesluten i kön');
const U=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const P=U(1),G=U(2),D=U(3),tid='2026-12-01T10:00:00Z';
const esc=s=>String(s??'').replace(/[<>&"]/g,c=>({'<':'&lt;','>':'&gt;','&':'&amp;','"':'&quot;'}[c]));
const har=(s,v)=>assert(s.includes(v),v);
const saknar=(s,v)=>assert(!s.includes(v),'Läckte eller antog: '+v);
const k={esc,console,LASRYTM:{BAKGRUND_MS:300000},lasSlinga:()=>{},BYGGDA:{},tid:v=>v,document:{hidden:false,addEventListener(){}},
 UUID_RE:/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/,
 schemaCheck:()=>true,V3_SCHEMAS:{handelse:{}},apAgarklass:()=>true,
 $:()=>({hidden:false}),aktuellRutt:{id:'projektsida'},inloggadId:U(9),omritning:null};
vm.createContext(k);
vm.runInContext(nejkod+'\n'+rollkod+'\n'+vyskod+'\n'+ruttskod+'\nconst PF_UUID=UUID_RE;\n'+notiskod,k);
k.notisProv=[
 {project_id:P,typ:'forslag_klart',ref_id:D,text:'Förslag <för P>'},
 {project_id:G,typ:'fraga',text:'Grannprojektets fråga'}
];
vm.runInContext('agarNotiserAgare=inloggadId;agarNotiserData=notisProv;',k);
const notiser=k.agarProjektNotiserYta(P);
har(notiser,'1 oläst · 1 förslag eller fråga');
har(notiser,'href="#projekt/'+P+'/forslag/'+D+'"');
har(notiser,'&lt;för P&gt;');
saknar(notiser,'Grannprojektets fråga');
har(k.agarProjektNotiserYta(G),'Grannprojektets fråga');

assert.equal(k.tolkaHash('#projektsida/'+P).projekt,P);
assert.equal(k.tolkaHash('#projektsida/'+P+'/team/qa').detalj.id,'qa');
assert.equal(k.tolkaHash('#projektsida/'+P+'/team/sales').detalj.id,'sales');
assert.equal(k.tolkaHash('#projektsida/'+P+'/beslut/'+D).detalj.id,D);
assert.equal(k.tolkaHash('#projektsida/'+P+'/team/constructor').detalj,undefined);

function roll(projekt_id,id,vad){
 return {projekt_id,id,vad,roll:'qa',varfor:'Riskprovet gick till omprov',status:'pagar',belagg:'Rökprov #7',
  nasta_steg:'Läs provets utfall',tid,kalla:'rokprov'};
}
const team=k.agarTeamHtml(P,'qa',{hamtat:tid,roller:{data:{lage:'ok',rader:[
 roll(P,1,'<img src=x onerror=alert(1)>'),roll(G,2,'Grannprojektets privata prov')
]}}});
har(team,'Nästa resultat eller steg');
har(team,'Riskprovet gick till omprov');
har(team,'&lt;img');
har(team,'Senast hämtat');
har(team,'Senaste källhändelse');
saknar(team,'<img');
saknar(team,'Grannprojektets privata prov');
const fri=k.agarTeamHtml(P,'qa',{hamtat:tid,roller:{data:{lage:'ok',rader:[
 {...roll(P,3,'Intern modellkonversation'),kalla:'roll'}
]}}});
saknar(fri,'Intern modellkonversation');
const sales=k.agarTeamHtml(P,'sales',{hamtat:tid,roller:{data:{lage:'ok',rader:[]}}});
har(sales,'Aktuell rollstatus saknas. Oklart om teamet arbetar.');
const roster=k.agarRollista({ok:true,perRoll:new Map([[P+'|utvecklare',{rad:roll(P,4,'Kodarbete')} ]])},P);
for(const label of ['Engineering','Development','Customer Intelligence','Sales','Marketing','Customer Care','Finance','Risk &amp; Compliance'])har(roster,label);
har(roster,'Minst 1 av 8 team');
har(roster,'Rollstatus saknas för 7 team');
saknar(roster,'0 av 8');

const projektledare=k.agarTeamHtml(P,'projektledare',{hamtat:tid,projektledare:{
 forslag:{data:[{atgard:'bestall_byggorder',kontroll:'godkand',mal:'En ny delorder i kön',created_at:tid}]},
 verkstallighet:{data:[{lage:'vantar_slutbevis',updated_at:tid}]}
},kopplatBeslut:{data:[{id:D,project_id:P,rubrik:'Fråga med explicit 390-bindning',risk:'En lagrad beslutsrisk',
 alternativ:['Ett lagrat alternativ']}]}});
har(projektledare,'godkände förslaget i skuggläge');
har(projektledare,'Väntar på slutverifiering');
saknar(projektledare,'Slutgrinden passerad');
har(projektledare,'href="#projektsida/'+P+'/beslut/'+D+'"');
har(projektledare,'<dt>Alternativ i kopplat beslutsunderlag</dt><dd>Ett lagrat alternativ</dd>');
har(projektledare,'<dt>Risk i kopplat beslutsunderlag</dt><dd>En lagrad beslutsrisk</dd>');
const felkopplat=k.agarTeamHtml(P,'projektledare',{hamtat:tid,
 kopplatBeslut:{data:[{id:D,project_id:G,rubrik:'Beslut i grannprojektet',risk:'Risk från annat projekt',alternativ:['Fel alternativ']}]}});
saknar(felkopplat,'Beslut i grannprojektet');
saknar(felkopplat,'Risk från annat projekt');
saknar(felkopplat,'Fel alternativ');

const r={id:D,project_id:P,rubrik:'Stanna eller fortsätt',status:'misslyckad',svar:'ja',svar_av:'Tobias',
 fragat_av:'Projektledaren',
 skapad_at:tid,besvarad_at:tid,verkstalld_at:tid,omklassificerad_at:tid,omklassificerad_skal:'Ägaren måste avgöra den ekonomiska frågan.',
 kommentar:'Kommentar till ett faktiskt svar',resultat:'Order skapades inte',rekommendation:'Prova begränsat',
 risk:'Bind inte budgeten före svar',detaljer:'<script>källa</script>',alternativ:[{titel:'A',konsekvens:'Vänta'},'B']};
const beslut=k.agarBeslutHtml(P,D,{hamtat:tid,beslut:{data:[r]},beslutshand:{data:[
 {tid,typ:'beslut',rubrik:r.rubrik,aktor:'agaren',detalj:'Svar: misslyckad'},
 {tid,typ:'verkstallt',rubrik:'Sparad verkställighet',aktor:r.fragat_av}
]},agarkrav:false});
har(beslut,'Verkställandet misslyckades');
har(beslut,'<dt>Faktiskt beslut</dt><dd>Ja</dd>');
har(beslut,'Order skapades inte');
har(beslut,'Ägaren måste avgöra den ekonomiska frågan.');
har(beslut,'<dt>Sparad svarare</dt><dd>Tobias</dd>');
har(beslut,'Svar sparades · Tobias');
saknar(beslut,'Svar: misslyckad');
har(beslut,'<dt>Ställd av</dt><dd>Projektledaren</dd>');
har(beslut,'<dt>Verkställare</dt><dd class="dampad">Okänt i sparat underlag</dd>');
har(beslut,'Sparad verkställighet');
saknar(beslut,'Sparad verkställighet · Projektledaren');
har(beslut,'A · Vänta');
har(beslut,'&lt;script&gt;källa');
saknar(beslut,'Svara i den ordinarie beslutskön');
const utanLogg=k.agarBeslutHtml(P,D,{hamtat:tid,beslut:{data:[r]},beslutshand:{fel:true}});
har(utanLogg,'Svar sparades · Tobias');
har(utanLogg,'Verkställande registrerades');
har(utanLogg,'Händelseloggen kunde inte läsas');

(async()=>{
 const filter=[];
 k.setTimeout=setTimeout;k.clearTimeout=clearTimeout;
 k.sb={from(tabell){
  const q={select(){return q;},eq(col,val){filter.push([tabell,col,val]);return q;},
   order(){return q;},in(){return q;},limit(){return q;},
   then(klar){return Promise.resolve({data:tabell==='zeus_agarbeslut'?[{...r,project_id:G}]:[],error:null}).then(klar);}};
  return q;
 }};
 const data=await k.agarLasBeslut(P,D);
 assert.equal(data.beslut.fel,true,'Serverrad från fel projekt nekas');
 assert.equal(data.beslut.data,null);
 for(const t of ['zeus_agarbeslut','zeus_handelselogg'])assert(filter.some(([x,f,v])=>x===t&&f==='project_id'&&v===P));

 let signalet,reads=0,n=0,stangda=0;
 const scheman=new Map(),settla=()=>new Promise(setImmediate);
 k.setTimeout=(f)=>{scheman.set(n, f);return n++;};
 k.clearTimeout=id=>scheman.delete(id);
 k.omritaOmMojligt=()=>{reads++;return Promise.resolve();};
 k.sb={channel(topic,cfg){
  assert.equal(topic,'zeus-agarvy');assert.equal(cfg.config.private,true);
  return {on(niva,{event},cb){assert.equal(niva,'broadcast');assert.equal(event,'underlag_andrat');signalet=cb;return this;},
   subscribe(){return this;}};
 },removeChannel(){stangda++;return Promise.resolve();}};
 const korTimer=()=>{const [key,call]=scheman.entries().next().value;scheman.delete(key);call();};
 k.agarRealtimeSynka();
 let klart;
 k.omritning={p:new Promise(r=>{klart=r;})};
 signalet({payload:{rubrik:'Får aldrig bli projektdata'}});
 signalet({});
 assert.equal(scheman.size,1,'Samma snabba signaler ger en läsplan');
 korTimer();
 assert.equal(reads,0,'Läsningen inväntar ordinarie pågående hämtning');
 k.omritning=null;klart();await settla();
 assert.equal(scheman.size,1,'Efterföljarens läsning tappas inte');
 korTimer();await settla();assert.equal(reads,1);
 k.inloggadId=null;k.agarRealtimeSynka();assert.equal(stangda,1);
 signalet({});assert.equal(scheman.size,0,'Gammal kanal får inte påverka en utloggad vy');
 console.log('Ägarvyn: roller, beslut, projektscope och privat realtime OK');
})().catch(e=>{console.error(e);process.exitCode=1;});
