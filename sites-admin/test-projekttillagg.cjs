// 143/#120: projektets tilläggsruta är versionsbunden, idempotent och sessionssäker.
const fs=require('fs'),vm=require('vm'),assert=require('assert'),path=require('path');
const root=path.join(__dirname,'..');
let source=fs.readFileSync(path.join(__dirname,'src/js/21a-projekttillagg.js'),'utf8');
source=source.replace(/@contract\("([^"]+)"\)/g,(_,rel)=>JSON.stringify(JSON.parse(fs.readFileSync(path.join(root,'contracts',rel),'utf8'))));
const P='11111111-1111-4111-8111-111111111111',Q='22222222-2222-4222-8222-222222222222';
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const thinSource=fs.readFileSync(path.join(__dirname,'src/js/02-thin-ui.js'),'utf8');
const tabsSource=fs.readFileSync(path.join(__dirname,'src/js/22-projektflikar.js'),'utf8');
const navSource=fs.readFileSync(path.join(__dirname,'src/js/14-navigation.js'),'utf8');
function schemaCheck(s,v){
 if(s.type==='object'){
  if(!v||typeof v!=='object'||Array.isArray(v))return false;
  if((s.required||[]).some(k=>!Object.hasOwn(v,k)))return false;
  if(s.additionalProperties===false&&Object.keys(v).some(k=>!Object.hasOwn(s.properties||{},k)))return false;
  return Object.entries(v).every(([k,x])=>!s.properties?.[k]||schemaCheck(s.properties[k],x));
 }
 const types=Array.isArray(s.type)?s.type:[s.type];
 if(types.includes('null')&&v===null)return true;
 if(types.includes('string'))return typeof v==='string'&&(s.minLength===undefined||v.length>=s.minLength)&&(s.maxLength===undefined||v.length<=s.maxLength)&&(!s.pattern||new RegExp(s.pattern).test(v))&&(!s.enum||s.enum.includes(v));
 if(types.includes('integer'))return Number.isInteger(v)&&(s.minimum===undefined||v>=s.minimum)&&(!s.enum||s.enum.includes(v));
 if(types.includes('boolean'))return typeof v==='boolean';
 return false;
}
function miljo(){
 const els={projektTillaggText:{value:'Lägg till en sida för sponsorer'},projektTillaggMessage:{textContent:''},projektVy:{querySelector(){return null;},append(n){els[n.id]=n;}}};
 els.projektTillagg={dataset:{pid:P},innerHTML:'',addEventListener(){},remove(){delete els.projektTillagg;}};
 let uuidNr=0;
 const m={els,calls:[],pending:[],msgs:[],loads:0};
 m.client={rpc:(name,args)=>{m.calls.push([name,args]);return new Promise((res,rej)=>m.pending.push({res,rej}));}};
 const c={RPC_SCHEMAS:{},thinData:{zeus_projekt_tillagg_status:{rows:[],error:false},zeus_projekt_forlopp:{rows:[{project_id:P,kravversion:4}],error:false}},KEY_UUID:/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i,
  esc,schemaCheck,$:id=>els[id],document:{createElement:()=>({dataset:{},innerHTML:'',className:'',id:'',addEventListener(){},remove(){delete els[this.id];}})},
  crypto:{randomUUID:()=>`00000000-0000-4000-8000-${String(++uuidNr).padStart(12,'0')}`},thinGeneration:1,
  sb:m.client,thinMessage:t=>m.msgs.push(t),loadThin:async()=>{m.loads++;}};
 c.activeProjekt=P;c.aktivtProjekt=()=>c.activeProjekt;
 vm.createContext(c);vm.runInContext(source,c);m.c=c;m.busy=()=>vm.runInContext('projektTillaggBusy',c);return m;
}
const svar=(args,ny=true)=>({data:{tillagg_id:7,project_id:args.p_projekt,request_id:args.p_request_id,kravversion:5,bas_version:args.p_bas_version,status:'mottagen',ny},error:null});
const tick=()=>new Promise(r=>setImmediate(r));

// Renderingen skiljer läsfel från tom lista, isolerar projekt och escaper källdata.
{
 const m=miljo(),c=m.c;
 assert(c.projektTillaggHtml(P,undefined,4).includes('Inget skickas medan läget är okänt'));
 const rows=[{project_id:P,text:'<img onerror=1>',status:'hinder',kravversion:5,mottagen_at:'2026-10-27T10:00:00Z',hinder:'Budgeten räcker inte'},
  {project_id:Q,text:'Annat projekt',status:'verifierad',kravversion:2,mottagen_at:'2026-10-27T09:00:00Z'}];
 c.thinData.zeus_projekt_tillagg_status={rows,error:false};
 const own=c.projektTillaggRader(P),html=c.projektTillaggHtml(P,own,4,{});
 assert.strictEqual(c.projektTillaggBas(P),4,'basversionen kommer från den projektunika förloppsraden, inte ett globalt kravutsnitt');
 assert.strictEqual(c.projektTillaggBas(Q),undefined,'saknad projektunik rad är okänd, aldrig bas 0');
 assert.strictEqual(own.length,1);assert(html.includes('Hinder')&&html.includes('Kravversion 5')&&html.includes('Budgeten räcker inte'));
 assert(!html.includes('<img onerror')&&!html.includes('Annat projekt'));
 assert(html.includes('Utgår från kravversion 4')&&html.includes('Inget bygge direktstartas'));
 assert(!/request\.jwt|claims|service_role/.test(source));
 assert(tabsSource.includes("if(typeof renderProjektTillagg==='function')renderProjektTillagg(id);"),'rutan monteras på projektets egen flik');
 assert(!thinSource.includes("renderProjektTillagg(row.project_id)"),'den äldre projektdetaljen skapar inte ett andra formulär med dubbla id:n');
 assert(thinSource.includes("VIEW_SCHEMAS.zeus_projekt_tillagg_status")&&thinSource.includes("sb.from('zeus_projekt_tillagg_status')"),'statusvyn valideras och läses');
 assert(thinSource.includes("async function thinReadProjektTillagg()")&&thinSource.includes(".order('tillagg_id',{ascending:true}).range(start,start+199)")&&!thinSource.includes("zeus_projekt_tillagg_status')q=q.order('uppdaterad_at',{ascending:false}).limit(200)"),'tilläggshistoriken pagineras på oföränderligt stigande id och får inte kapas globalt');
 assert(thinSource.includes("resetProjektTillagg()")&&navSource.includes("projektTillaggHarUtkast()"),'utloggning rensar och omladdning skyddar utkast');
 console.log('PASS projekttillägg renderas projektisolerat, escapad och fail-closed vid okänd läsning');
}

(async()=>{
 // En annan projekthistorik får fylla första sidan utan att äldre projektrader försvinner.
 const p0=thinSource.indexOf('async function thinReadProjektTillagg()'),p1=thinSource.indexOf('async function thinRead(table)',p0);
 assert(p0>0&&p1>p0,'den paginerade läsaren finns som egen funktion');
 const pages=[Array.from({length:200},(_,i)=>({project_id:Q,tillagg_id:i+1})),[{project_id:P,tillagg_id:201}]];
 const pctx={THIN_TABLES:{zeus_projekt_tillagg_status:()=>({select(){return this;},order(){return this;},range(start){return {data:pages[start/200]||[],error:null};}})},
  VIEW_SCHEMAS:{zeus_projekt_tillagg_status:{}},schemaCheck:()=>true,rowScope:()=>true};
 vm.createContext(pctx);vm.runInContext(thinSource.slice(p0,p1),pctx);
 const all=await pctx.thinReadProjektTillagg();assert.strictEqual(all.error,false);assert.strictEqual(all.rows.length,201);assert(all.rows.some(r=>r.project_id===P),'andra sidan läses in');

 // Normal väg och dubbelklick: exakt ett RPC, kontrakterade argument och ny läsning.
 let m=miljo(),k=m.c.projektTillaggSkicka(P);await tick();
 assert(m.busy());m.c.projektTillaggSkicka(P);assert.strictEqual(m.calls.length,1);
 const args=m.calls[0][1];assert.deepStrictEqual(Object.keys(args).sort(),['p_bas_version','p_projekt','p_request_id','p_text']);
 assert.strictEqual(args.p_bas_version,4);assert(m.c.schemaCheck(m.c.RPC_SCHEMAS['zeus_projekt_lagg_till.args.schema'],args));
 m.pending[0].res(svar(args));await k;
 assert.deepStrictEqual([m.loads,m.msgs.length,m.busy()],[1,1,false]);assert(m.msgs[0].includes('kravversion 5'));
 assert.strictEqual(vm.runInContext(`projektTillaggUtkast['${P}']`,m.c),undefined);
 assert.strictEqual(m.els.projektTillaggText.value,'','bekräftad text rensas innan omläsningen kan släppa fram ett nytt klick');

 // Osäkert nätfel behåller både request-id och basversion; ett försök till återanvänder exakt samma identitet.
 m=miljo();k=m.c.projektTillaggSkicka(P);await tick();const first={...m.calls[0][1]};m.pending[0].rej(Error('nätverk'));await k;
 assert(!m.busy());k=m.c.projektTillaggSkicka(P);await tick();assert.strictEqual(JSON.stringify(m.calls[1][1]),JSON.stringify(first));m.pending[1].res(svar(first,false));await k;
 assert(m.msgs[0].includes('redan mottaget'));

 // En ren blankstegsändring är samma semantiska text och får inte rotera request-id efter osäkert utfall.
 m=miljo();k=m.c.projektTillaggSkicka(P);await tick();const canonical={...m.calls[0][1]};m.pending[0].rej(Error('nätverk'));await k;
 m.els.projektTillaggText.value='  '+canonical.p_text+'   ';m.c.projektTillaggSparaUtkast(P);
 k=m.c.projektTillaggSkicka(P);await tick();assert.strictEqual(m.calls[1][1].p_request_id,canonical.p_request_id);assert.strictEqual(m.calls[1][1].p_bas_version,canonical.p_bas_version);
 m.pending[1].res(svar(canonical,false));await k;

 // Nyare text medan A väntar får ny idempotensnyckel och raderas inte av A:s kvitto.
 m=miljo();k=m.c.projektTillaggSkicka(P);await tick();const sent=m.calls[0][1];m.els.projektTillaggText.value='Lägg även till en tydlig kontaktsida';m.c.projektTillaggSparaUtkast(P);
 m.pending[0].res(svar(sent));await k;
 assert.strictEqual(vm.runInContext(`projektTillaggUtkast['${P}'].text`,m.c),'Lägg även till en tydlig kontaktsida');
 assert.notStrictEqual(vm.runInContext(`projektTillaggUtkast['${P}'].request_id`,m.c),sent.p_request_id);

 // Sent svar efter utloggning/sessionsbyte ger varken UI-kvitto eller omläsning.
 for(const result of ['ok','fel']){
  m=miljo();k=m.c.projektTillaggSkicka(P);await tick();const a=m.calls[0][1];m.c.thinGeneration++;m.c.sb=null;m.c.resetProjektTillagg();
  if(result==='ok')m.pending[0].res(svar(a));else m.pending[0].rej(Error('nätverk'));
  await k;assert.deepStrictEqual([m.msgs.length,m.loads,m.busy()],[0,0,false]);assert(!m.els.projektTillagg);
 }

 // Ett fel efter projektbyte skrivs i den allmänna raden, aldrig i det nya projektets formulär.
 m=miljo();k=m.c.projektTillaggSkicka(P);await tick();m.els.projektTillagg.dataset.pid=Q;m.pending[0].res({data:null,error:{message:'zeus_spärr: bara ägaren'}});await k;
 assert(!m.els.projektTillaggMessage.textContent.includes('bara ägaren'));assert(m.msgs[0].includes('tidigare projektet'));

 // Fel projekt eller request-id får aldrig bekräfta sparandet.
 m=miljo();k=m.c.projektTillaggSkicka(P);await tick();const a=m.calls[0][1];m.pending[0].res({data:{...svar(a).data,project_id:Q}});await k;
 assert.strictEqual(m.loads,0);assert(m.els.projektTillaggMessage.textContent.includes('kunde inte bekräftas'));

 // Migration 143:s verkliga konflikttext spärrar den gamla basen, uppdaterar och återanvänder samma request-id mot den nya basen.
 m=miljo();m.c.loadThin=async()=>{m.loads++;m.c.thinData.zeus_projekt_forlopp.rows[0].kravversion=5;};
 k=m.c.projektTillaggSkicka(P);await tick();const stale={...m.calls[0][1]};
 m.pending[0].res({data:null,error:{message:'zeus_konflikt: kraven har ändrats sedan du läste dem (version 5)'}});await k;
 assert.strictEqual(m.loads,1);assert.strictEqual(m.c.projektTillaggBas(P),5);assert(m.msgs.some(x=>x.includes('uppdaterar basversionen')));
 k=m.c.projektTillaggSkicka(P);await tick();assert.strictEqual(m.calls[1][1].p_bas_version,5);assert.strictEqual(m.calls[1][1].p_request_id,stale.p_request_id);
 m.pending[1].res(svar(m.calls[1][1]));await k;

 // Ett sent versionsfel för P får uppdatera data men aldrig rita P över den nu aktiva Q-fliken.
 m=miljo();m.c.loadThin=async()=>{m.loads++;m.c.thinData.zeus_projekt_forlopp.rows[0].kravversion=5;};
 k=m.c.projektTillaggSkicka(P);await tick();m.c.activeProjekt=Q;m.els.projektTillagg.dataset.pid=Q;
 m.pending[0].res({data:null,error:{message:'zeus_konflikt: kraven har ändrats sedan du läste dem (version 5)'}});await k;
 assert.strictEqual(m.els.projektTillagg.dataset.pid,Q,'P ritas inte över Q efter konflikt-refresh');
 assert(m.msgs.some(x=>x.includes('tidigare projektet'))&&!m.msgs.some(x=>x.includes('uppdaterar basversionen')),'meddelandet binds också till aktivt projekt');

 // Omskrivning/refresh tappar inte oskickad text; reload-grinden ser den.
 m=miljo();m.c.projektTillaggSparaUtkast(P);assert(m.c.projektTillaggHarUtkast());
 m.els.projektTillagg.innerHTML='orörd';m.c.renderProjektTillagg(P);const firstHtml=m.els.projektTillagg.innerHTML;
 m.c.renderProjektTillagg(P);assert.strictEqual(m.els.projektTillagg.innerHTML,firstHtml);
 console.log('PASS projekttillägg: dubbelklick, idempotent retry, nyare utkast, projektbyte och sena sessionssvar');
})().catch(e=>{console.error(e);process.exit(1);});
