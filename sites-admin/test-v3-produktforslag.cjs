// Projekt → Produktförslag (431): vyn ritas ur de tre tabellerna och spärren, och ägarens svar går bara till de tre
// kontrakterade RPC:erna med exakt förslag, version och fråga. Ett läsfel är okänt, inte tomt; före 431 i drift säger vyn
// att fasen inte är installerad.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const root=process.argv[2]||path.resolve(__dirname,'..');
const source=p=>fs.readFileSync(path.join(root,p),'utf8');
const readJs=f=>source('sites-admin/v3/src/js/'+f).replace(/@contract\("([^"]+)"\)/g,(_,p)=>JSON.stringify(JSON.parse(source('contracts/'+p))));
const pid='6d8f06ac-0000-4000-8000-000000000431',f1='11111111-1111-4111-8111-111111111111',f2='22222222-2222-4222-8222-222222222222',q1='33333333-3333-4333-8333-333333333333';
const forslag=(o={})=>({id:f2,project_id:pid,version:2,status:'forslag',vad:'En sida med badplatsernas vatten i dag',for_vem:'Badgäster i kommunen',
 funktioner:['Visa senaste prov','Visa karta'],ingar_inte:['App'],krav:[{text:'Tre platser visas',matt:'Räkna platserna'}],
 ytor:[{yta:'hemsida',mockup:'https://claude.ai/artifact/x'},{yta:'admin',mockup:'javascript:alert(1)'}],team:[{roll:'pm',rad:'Två dagar, 40 kr'},{roll:'designer',rad:'Mockup per yta'}],
 kostnad_sek:40,tid_dagar:2,andringar:{fran_version:1,lagt_till:[{falt:'funktioner',text:'Visa karta'}],borttaget:[{falt:'funktioner',text:'Visa vattenstånd'}],andrat:['vad']},
 agarens_svar:null,agarens_kommentar:null,besvarad_at:null,skapad_at:'2026-12-08T08:00:00Z',...o});
const fraga=(o={})=>({id:q1,project_id:pid,forslag_id:f1,amne:'intaktsmodell',fraga:'Ska sidan bara ha besökare nu eller tjäna pengar?',varfor:'Lönsamhetskravet kräver en intäkt',avsikt_nyckel:'intaktsmodell',svar:null,svarad_at:null,skapad_at:'2026-12-08T08:01:00Z',...o});
function setup({tabeller={},fel={},aktiv=true,rpcSvar={},rpcFel=null,bekrafta=true,rutt='projekt/forslag'}={}){
 const calls=[],confirms=[],listeners={},rutor={};
 const vy={_h:'',get innerHTML(){return this._h;},set innerHTML(v){this._h=v;for(const k of Object.keys(rutor))delete rutor[k];for(const m of v.matchAll(/<textarea id="([^"]+)"/g))rutor[m[1]]={id:m[1],value:''};},
  querySelector:sel=>rutor[sel.replace(/^#/,'')]||null};
 const data={zeus_produktforslag:[forslag()],zeus_produktforslag_fraga:[fraga()],zeus_agarnotis:[{id:'44444444-4444-4444-8444-444444444444',project_id:pid,typ:'forslag_klart',text:'Produktförslag version 2 väntar på ditt svar',ref_id:f2,skapad_at:'2026-12-08T08:00:00Z',last_at:null}],
  zeus_arende:[],zeus_installningar:[{nyckel:'produktforslag.aktiv',varde:aktiv}],zeus_forslagspanel_fynd_450:[],zeus_forslagspanel_vantan_540:[],...tabeller};
 const fran=t=>{const q={_t:t};for(const m of ['select','eq','is','in','order','limit'])q[m]=()=>q;q.then=(res,rej)=>Promise.resolve(fel[t]?{data:null,error:fel[t]}:{data:data[t],error:null}).then(res,rej);return q;};
 const c=vm.createContext({document:{addEventListener:(k,fn)=>listeners[k]=fn},esc:s=>String(s).replace(/[&<>"']/g,ch=>'&#'+ch.charCodeAt(0)+';'),
  tid:s=>s?String(s):'',kr:v=>v+' kr',$:id=>id==='vy'?vy:null,confirm:q=>{confirms.push(q);return bekrafta;},aktuellRutt:{id:rutt},valtProjekt:null,
  sb:{from:fran,rpc:async(n,a)=>{calls.push([n,{...a}]);return rpcFel?{data:null,error:rpcFel}:{data:rpcSvar[n],error:null};}}});
 for(const f of ['05-schema.js','67-produktforslag.js'])vm.runInContext(readJs(f),c);
 return {c,calls,confirms,listeners,vy,data,rutor};
}
const form=(typ,ds,text='',id)=>({dataset:{pfoForm:typ,...ds},querySelector:()=>({value:text,id}),closest:()=>null});
async function submit(x,f,knapp){x.listeners.submit({target:{closest:()=>f},preventDefault:()=>{},submitter:knapp});await new Promise(setImmediate);await new Promise(setImmediate);}
module.exports=(async()=>{
 let x=setup();await vm.runInContext('vyProduktforslag',x.c)(pid);let h=x.vy.innerHTML;
 assert.match(h,/Samtal med Zeus/);assert.match(h,/Produktförslag version 2/);assert.match(h,/Ska sidan bara ha besökare nu/);
 assert.match(h,/1 ny notis/);assert.match(h,/data-pfo-last="alla"/);
 assert.match(h,/Svara på 1 fråga från Zeus innan du kan godkänna\. Väljer du Ändra: Zeus kan vänta med den nya versionen tills du har svarat på frågan/);assert.doesNotMatch(h,/data-pfo-svar="godkann"/);assert.match(h,/data-pfo-svar="andra"/);
 assert.match(h,/Ändrat sedan version 1/);assert.match(h,/Visa karta/);assert.match(h,/Visa vattenstånd/);
 // Byter ägaren projekt medan ett svar pågår ritas inte det gamla projektets förslag under det nya.
 {const y=setup();let slapp;y.c.sb.rpc=async(n,a)=>{y.calls.push([n,{...a}]);await new Promise(r=>slapp=r);return {data:{id:q1},error:null};};
  vm.runInContext("valtProjekt='"+pid+"'",y.c);await vm.runInContext('vyProduktforslag',y.c)(pid);
  await submit(y,form('fraga',{pfoFraga:q1},'Bara besökare nu','pfoSvar-'+q1));assert.equal(y.calls.length,1);
  vm.runInContext("valtProjekt='99999999-9999-4999-8999-999999999999'",y.c);y.vy.innerHTML='<p>B</p>';
  slapp();await new Promise(r=>setTimeout(r,20));assert.equal(y.vy.innerHTML,'<p>B</p>');
  // Ett flikklick medan B läses ritar inte A:s förslag, och ett svar i A:s formulär skickas inte.
  y.listeners.click({target:{closest:s=>s==='[data-pfo-flik]'?{dataset:{pfoFlik:'beslut'}}:null}});assert.equal(y.vy.innerHTML,'<p>B</p>');
  await submit(y,form('beslut',{pfoForslag:f2,pfoVersion:'2'},'x'),{dataset:{pfoSvar:'nej'}});assert.equal(y.calls.length,1);}
 // A:s svar blir klart medan B läses: B:s läsning kastas inte, och B ritas.
 {const y=setup(),pidB='99999999-9999-4999-8999-999999999999';let slappA,slappB;const fran=y.c.sb.from;
  y.c.sb.rpc=async(n,a)=>{y.calls.push([n,{...a}]);await new Promise(r=>slappA=r);return {data:{id:q1},error:null};};
  vm.runInContext("valtProjekt='"+pid+"'",y.c);await vm.runInContext('vyProduktforslag',y.c)(pid);
  await submit(y,form('fraga',{pfoFraga:q1},'Bara besökare nu','pfoSvar-'+q1));
  vm.runInContext("valtProjekt='"+pidB+"'",y.c);const vant=new Promise(r=>slappB=r);
  y.c.sb.from=t=>{const q=fran(t),th=q.then;q.then=(res,rej)=>vant.then(()=>th(res,rej));return q;};
  const lasB=vm.runInContext('vyProduktforslag',y.c)(pidB);
  slappA();await new Promise(r=>setTimeout(r,20));slappB();await lasB;
  assert.equal(vm.runInContext('pfoData.pid',y.c),pidB);assert.match(y.vy.innerHTML,/Produktförslag version 2/);
  assert.doesNotMatch(y.vy.innerHTML,/disabled>Nej/);}
 // Mockup: bara https blir länk.
 x.c.pfoFlik='mockup';vm.runInContext("pfoFlik='mockup';pfoRita()",x.c);h=x.vy.innerHTML;
 assert.match(h,/href="https:\/\/claude\.ai\/artifact\/x"/);assert.doesNotMatch(h,/javascript:/);assert.match(h,/ingen mockup än/);
 vm.runInContext("pfoFlik='team';pfoRita()",x.c);assert.match(x.vy.innerHTML,/Designer<\/b>: Mockup per yta/);
 vm.runInContext("pfoFlik='forslaget'",x.c);

 // Frågesvar: exakt fråga, trimmat svar, kontrakterat svar.
 x=setup({rpcSvar:{zeus_produktforslag_fraga_svara:{fraga_id:q1,amne:'intaktsmodell',avsikt_id:'55555555-5555-4555-8555-555555555555'}}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);
 await submit(x,form('fraga',{pfoFraga:q1},'  Bara besökare nu  '));
 assert.deepEqual(x.calls,[['zeus_produktforslag_fraga_svara',{p_fraga:q1,p_svar:'Bara besökare nu'}]]);
 assert.match(vm.runInContext('pfoMeddelande',x.c),/blev projektets avsikt/);
 // En okänd eller besvarad fråga skickas inte.
 x=setup({tabeller:{zeus_produktforslag_fraga:[fraga({svar:'Ja',svarad_at:'2026-12-08T08:05:00Z'})]}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);
 await submit(x,form('fraga',{pfoFraga:q1},'Nytt svar'));await submit(x,form('fraga',{pfoFraga:f1},'Svar'));
 assert.equal(x.calls.length,0);assert.match(x.vy.innerHTML,/Ditt svar: Ja/);assert.match(x.vy.innerHTML,/data-pfo-svar="godkann">/);

 // Beslut: godkänn med bekräftelse och exakt version.
 x=setup({tabeller:{zeus_produktforslag_fraga:[]},rpcSvar:{zeus_produktforslag_svara:{forslag_id:f2,version:2,status:'godkand'}}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);
 await submit(x,form('beslut',{pfoForslag:f2,pfoVersion:'2'}),{dataset:{pfoSvar:'godkann'}});
 assert.deepEqual(x.calls,[['zeus_produktforslag_svara',{p_forslag:f2,p_svar:'godkann',p_kommentar:null}]]);assert.equal(x.confirms.length,1);
 assert.match(vm.runInContext('pfoMeddelande',x.c),/godkänt/);
 // Fel version, fel förslag, okänt svar, nekad bekräftelse, fel vy och Ändra utan text skickar inget.
 for(const [ds,svar,opts,text] of [[{pfoForslag:f2,pfoVersion:'1'},'godkann',{}],[{pfoForslag:f1,pfoVersion:'2'},'godkann',{}],[{pfoForslag:f2,pfoVersion:'2'},'radera',{}],
   [{pfoForslag:f2,pfoVersion:'2'},'nej',{bekrafta:false}],[{pfoForslag:f2,pfoVersion:'2'},'nej',{rutt:'projekt/drift'}],[{pfoForslag:f2,pfoVersion:'2'},'andra',{},'ab']]){
  x=setup({tabeller:{zeus_produktforslag_fraga:[]},...opts});await vm.runInContext('vyProduktforslag',x.c)(pid);
  vm.runInContext("aktuellRutt={id:'"+(opts.rutt||'projekt/forslag')+"'}",x.c);
  await submit(x,form('beslut',ds,text||''),{dataset:{pfoSvar:svar}});assert.equal(x.calls.length,0,JSON.stringify([ds,svar,opts]));
 }
 // Ändra med text skickar kommentaren; ett besvarat förslag har inget beslutskort.
 x=setup({tabeller:{zeus_produktforslag_fraga:[]},rpcSvar:{zeus_produktforslag_svara:{forslag_id:f2,version:2,status:'andring'}}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);
 await submit(x,form('beslut',{pfoForslag:f2,pfoVersion:'2'},' Lägg till en karta '),{dataset:{pfoSvar:'andra'}});
 assert.deepEqual(x.calls[0],['zeus_produktforslag_svara',{p_forslag:f2,p_svar:'andra',p_kommentar:'Lägg till en karta'}]);
 x=setup({tabeller:{zeus_produktforslag:[forslag({status:'godkand',agarens_svar:'godkann',besvarad_at:'2026-12-08T09:00:00Z'})],zeus_produktforslag_fraga:[]}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);assert.doesNotMatch(x.vy.innerHTML,/data-pfo-form="beslut"/);assert.match(x.vy.innerHTML,/Du: Godkänn/);
 assert.match(x.vy.innerHTML,/godkänt och låst.*Lägg till i projektet/,'i stället för knapparna står vad som gäller');
 // Ett förslag från före 466 saknar underlaget: Godkänn visas inte, och ett inskickat Godkänn stoppas.
 x=setup({tabeller:{zeus_produktforslag:[forslag({alternativ:null,antaganden:null,farskhet:null})],zeus_produktforslag_fraga:[]}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);assert.match(x.vy.innerHTML,/saknar underlag/);assert.doesNotMatch(x.vy.innerHTML,/data-pfo-svar="godkann"/);
 await submit(x,form('beslut',{pfoForslag:f2,pfoVersion:'2'}),{dataset:{pfoSvar:'godkann'}});assert.equal(x.calls.length,0);
 // Databasens nej visas utan prefix; ett kvitto utanför kontraktet sägs osäkert.
 x=setup({tabeller:{zeus_produktforslag_fraga:[]},rpcFel:{message:'zeus_spärr: bara ägaren svarar på ett produktförslag (431)'}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);await submit(x,form('beslut',{pfoForslag:f2,pfoVersion:'2'}),{dataset:{pfoSvar:'nej'}});
 assert.equal(vm.runInContext('pfoMeddelande',x.c),'bara ägaren svarar på ett produktförslag (431)');
 x=setup({tabeller:{zeus_produktforslag_fraga:[]},rpcSvar:{zeus_produktforslag_svara:{forslag_id:f2,version:2,status:'ersatt'}}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);await submit(x,form('beslut',{pfoForslag:f2,pfoVersion:'2'}),{dataset:{pfoSvar:'nej'}});
 assert.match(vm.runInContext('pfoMeddelande',x.c),/kvitto följer inte kontraktet/);

 // Notiser: markera lästa går till RPC:n med null.
 x=setup();await vm.runInContext('vyProduktforslag',x.c)(pid);
 x.listeners.click({target:{closest:s=>s==='[data-pfo-last]'?{disabled:false,dataset:{pfoLast:'alla'}}:null}});await new Promise(setImmediate);
 assert.deepEqual(x.calls,[['zeus_agarnotis_last',{p_notis:'44444444-4444-4444-8444-444444444444'}]],'bara projektets visade notiser, aldrig null');
 // Två notiser i projektet ger två anrop med var sitt id.
 x=setup({tabeller:{zeus_agarnotis:[{id:'44444444-4444-4444-8444-444444444444',project_id:pid,typ:'fraga',text:'Fråga',ref_id:q1,skapad_at:'t',last_at:null},{id:'66666666-6666-4666-8666-666666666666',project_id:pid,typ:'forslag_klart',text:'Förslag',ref_id:f2,skapad_at:'t',last_at:null}]}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);
 x.listeners.click({target:{closest:s=>s==='[data-pfo-last]'?{disabled:false,dataset:{pfoLast:'alla'}}:null}});await new Promise(r=>setTimeout(r,5));
 assert.deepEqual(x.calls.map(c=>c[1].p_notis),['44444444-4444-4444-8444-444444444444','66666666-6666-4666-8666-666666666666']);

 // Utkast: text i en textruta står kvar efter flikbyte, omläsning och ett nekat svar; tas bort först när svaret sparats.
 x=setup({rpcFel:{message:'zeus_spärr: nej'}});await vm.runInContext('vyProduktforslag',x.c)(pid);
 const kid='pfoKommentar-'+f2,sid='pfoSvar-'+q1;
 x.listeners.input({target:{id:kid,value:'Lägg till en karta'}});x.listeners.input({target:{id:sid,value:'Bara besökare'}});
 // Kommunradar 2026-12-22: finns produkten redan visas den i stället för "ingen mockup än".
 {const m=vm.runInContext("pfoMockupHtml({ytor:[{yta:'Hemsida'},{yta:'Adminsida'}]},'https://k.test/')",x.c);
  assert.match(m,/Hemsida<\/b> <a href="https:\/\/k\.test\/"/);assert.match(m,/Adminsida<\/b> <span class="dampad">Zeus har ingen mockup och ingen adress/);assert.doesNotMatch(m,/ingen mockup än/);
  assert.match(vm.runInContext("pfoMockupHtml({ytor:[{yta:'Hemsida'}]},null,true)",x.c),/adress kunde inte läsas/);}
 x.listeners.click({target:{closest:s=>s==='[data-pfo-flik]'?{dataset:{pfoFlik:'mockup'}}:null}});
 assert.equal(x.rutor[kid].value,'Lägg till en karta');assert.equal(x.rutor[sid].value,'Bara besökare');
 await vm.runInContext('vyProduktforslag',x.c)(pid);assert.equal(x.rutor[kid].value,'Lägg till en karta','omläsning behåller texten');
 await submit(x,form('fraga',{pfoFraga:q1},'Bara besökare',sid));assert.equal(x.rutor[sid].value,'Bara besökare','nekat svar behåller texten');
 x.listeners.input({target:{id:'annat',value:'x'}});
 x=setup({rpcSvar:{zeus_produktforslag_fraga_svara:{fraga_id:q1,amne:'intaktsmodell',avsikt_id:null}}});await vm.runInContext('vyProduktforslag',x.c)(pid);
 x.listeners.input({target:{id:sid,value:'Bara besökare'}});
 await submit(x,form('fraga',{pfoFraga:q1},'Bara besökare',sid));assert.equal(vm.runInContext('pfoUtkast.has("'+sid+'")',x.c),false,'sparat svar tar bort utkastet');
 // Upptagen: ett andra svar medan det första pågår skickas inte; ett kastat fel låser inte vyn.
 x=setup({tabeller:{zeus_produktforslag_fraga:[]}});await vm.runInContext('vyProduktforslag',x.c)(pid);
 let slapp;vm.runInContext('sb',x.c).rpc=async(n,a)=>{x.calls.push([n,a]);await new Promise(r=>slapp=r);return {data:{forslag_id:f2,version:2,status:'avslagen'},error:null};};
 const forsta=submit(x,form('beslut',{pfoForslag:f2,pfoVersion:'2'}),{dataset:{pfoSvar:'nej'}});
 await new Promise(setImmediate);assert.match(x.vy.innerHTML,/data-pfo-svar="nej" disabled/);
 await submit(x,form('beslut',{pfoForslag:f2,pfoVersion:'2'}),{dataset:{pfoSvar:'nej'}});assert.equal(x.calls.length,1);slapp();await forsta;await new Promise(r=>setTimeout(r,20));
 vm.runInContext('sb',x.c).rpc=async()=>{throw new Error('nät');};
 await submit(x,form('beslut',{pfoForslag:f2,pfoVersion:'2'}),{dataset:{pfoSvar:'nej'}});
 assert.equal(vm.runInContext('pfoUpptagen',x.c),false);assert.match(vm.runInContext('pfoMeddelande',x.c),/kunde inte skickas/);
 // Meddelandet hör till sitt projekt.
 const annat='7295476e-de87-4d11-ad84-a67ec317d288';
 await vm.runInContext('vyProduktforslag',x.c)(annat);assert.doesNotMatch(x.vy.innerHTML,/kunde inte skickas/);

 // 448: visa även före första förslaget. Bara eget projekt, rätt källa och öppna ärenden.
 const stopp={project_id:pid,kalla:'produktforslag',status:'oppen',rubrik:'Tre försök <utan svar>',senast_sedd_at:'2026-12-12T08:00:00Z'};
 x=setup({tabeller:{zeus_produktforslag:[],zeus_arende:[stopp,{...stopp,project_id:f2,rubrik:'Annat projekt'},
  {...stopp,kalla:'annat',rubrik:'Annan källa'},{...stopp,status:'stangd',rubrik:'Stängt ärende'}]}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);
 assert.match(x.vy.innerHTML,/Tre försök &#60;utan svar&#62;/);assert.doesNotMatch(x.vy.innerHTML,/Annat projekt|Annan källa|Stängt ärende/);
 x=setup({fel:{zeus_arende:{message:'timeout'}}});await vm.runInContext('vyProduktforslag',x.c)(pid);
 assert.match(x.vy.innerHTML,/Det gick inte att läsa projektets förslagsstopp/);assert.match(x.vy.innerHTML,/Samtal med Zeus/);
 // Tillstånd: inte installerad, läsfel, spärren av utan förslag, okänd spärr, ogiltigt projekt.
 x=setup({fel:{zeus_produktforslag:{code:'42P01',message:'relation "zeus_produktforslag" does not exist'}}});await vm.runInContext('vyProduktforslag',x.c)(pid);
 assert.match(x.vy.innerHTML,/inte installerad än \(migration 431\)/);
 x=setup({fel:{zeus_produktforslag_fraga:{code:'500',message:'timeout'}}});await vm.runInContext('vyProduktforslag',x.c)(pid);
 assert.match(x.vy.innerHTML,/Frågorna kunde inte läsas\. Läget är okänt, inte tomt/);
 x=setup({aktiv:false,tabeller:{zeus_produktforslag:[],zeus_produktforslag_fraga:[],zeus_agarnotis:[]}});await vm.runInContext('vyProduktforslag',x.c)(pid);
 assert.match(x.vy.innerHTML,/Produktförslagsfasen är av/);assert.match(x.vy.innerHTML,/Inget produktförslag än/);
 x=setup({tabeller:{zeus_installningar:[]}});await vm.runInContext('vyProduktforslag',x.c)(pid);assert.match(x.vy.innerHTML,/Spärrens läge \(produktforslag\.aktiv\) är okänt/);
 x=setup();await vm.runInContext('vyProduktforslag',x.c)('inte-ett-id');assert.match(x.vy.innerHTML,/Välj ett projekt/);
 // Text från databasen escapas.
 const ond='<img src=x onerror=alert(1)>';
 x=setup({tabeller:{zeus_produktforslag:[forslag({vad:ond+' sida',for_vem:ond,funktioner:[ond],krav:[{text:ond,matt:ond}],team:[{roll:'pm',rad:ond}]})],zeus_produktforslag_fraga:[fraga({fraga:ond+' fråga',varfor:ond})]}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);
 for(const flik of ['forslaget','team','mockup','beslut']){vm.runInContext("pfoFlik='"+flik+"';pfoRita()",x.c);assert.doesNotMatch(x.vy.innerHTML,/<img src=x/,flik);}
 // Förslagspanelen (450): raden räknar bara den visade versionens fynd, stopp först under Detaljer; före 450 ingen rad,
 // ett läsfel är okänt, inga fynd sägs som inga fynd, och fyndens text escapas.
 const fynd=(o={})=>({forslag_id:f2,provider:'openai',lins:1,nr:1,avsnitt:'K1',citat:'Tre platser visas',typ:'krav_gar_inte_att_prova',allvar:'viktig',fraga:'Vilket prov räknar platserna?',skugga:true,skapad_at:'2026-12-13T08:00:00Z',...o});
 x=setup({tabeller:{zeus_forslagspanel_fynd_450:[fynd(),fynd({provider:'deepseek',nr:1,allvar:'stopp',typ:'byggbarhet',fraga:'Var finns provdatan?'}),fynd({provider:'deepseek',nr:2,allvar:'rad',fraga:'Räcker tre?'}),fynd({forslag_id:f1,allvar:'stopp',fraga:'Gammal version'})]}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);h=x.vy.innerHTML;
 assert.match(h,/Förslagspanelen<\/h3><p class="pfo-panel">2 modeller gav 3 fynd för version 2: 1 stopp, 1 viktigt, 1 råd\./);
 assert.match(h,/Skuggläge: projektledaren och EM har inte sett fynden/);assert.match(h,/<details class="pfo-panel-detaljer"><summary>Detaljer<\/summary>/);
 assert.ok(h.indexOf('Var finns provdatan?')<h.indexOf('Vilket prov räknar platserna?')&&h.indexOf('Vilket prov räknar platserna?')<h.indexOf('Räcker tre?'));
 assert.match(h,/kravet går inte att pröva · avsnitt K1/);assert.doesNotMatch(h,/Gammal version/);
 x=setup();await vm.runInContext('vyProduktforslag',x.c)(pid);assert.match(x.vy.innerHTML,/Inga fynd från panelen för version 2 än/);
 x=setup({fel:{zeus_forslagspanel_fynd_450:{code:'42P01',message:'relation does not exist'}}});await vm.runInContext('vyProduktforslag',x.c)(pid);
 assert.doesNotMatch(x.vy.innerHTML,/Förslagspanelen/);assert.match(x.vy.innerHTML,/Produktförslag version 2/);
 x=setup({fel:{zeus_forslagspanel_fynd_450:{code:'500',message:'timeout'}}});await vm.runInContext('vyProduktforslag',x.c)(pid);
 assert.match(x.vy.innerHTML,/Panelens fynd kunde inte läsas\. Läget är okänt, inte tomt/);
 x=setup({tabeller:{zeus_forslagspanel_fynd_450:[fynd({fraga:ond,citat:ond,avsnitt:ond,provider:ond,typ:ond,allvar:ond})]}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);assert.doesNotMatch(x.vy.innerHTML,/<img src=x/);
 // 540: väntan med sluttid, projektledarens svar per fynd (också för versionen som svaret gav), och reservlägena.
 {const om=Date.now(),iso=m=>new Date(om+m*60000).toISOString(),vantan=(o={})=>({forslag_id:f2,project_id:pid,version:2,lage:'panel',senast_at:iso(40),utfall:null,resultat_forslag_id:null,...o});
  const rita=async t=>{const y=setup({tabeller:t});await vm.runInContext('vyProduktforslag',y.c)(pid);return y.vy.innerHTML;};
  h=await rita({zeus_forslagspanel_vantan_540:[vantan()]});
  assert.match(h,/data-pfo-panel-laser>Andra modeller läser förslaget/);assert.ok(h.includes('senast '+iso(40)));assert.match(h,/Panelen läser version 2\./);assert.match(h,/data-pfo-svar="andra"/);
  h=await rita({zeus_forslagspanel_vantan_540:[vantan({senast_at:iso(-16)})]});assert.doesNotMatch(h,/data-pfo-panel-laser/);
  const svarade={zeus_produktforslag:[forslag({version:3,id:f1})],zeus_forslagspanel_vantan_540:[vantan({lage:'klar',utfall:'pm_svarade',resultat_forslag_id:f1})],
   zeus_forslagspanel_fynd_450:[fynd({skugga:false,pm_utfall:'andrat',pm_skal:'Kravet har en gräns.'}),fynd({nr:2,skugga:false,allvar:'stopp',pm_utfall:'avvisat',pm_skal:ond}),fynd({nr:3,allvar:'rad'})]};
  h=await rita(svarade);
  assert.match(h,/Panelen läste version 2\. Projektledaren svarade: 1 åtgärdat, 1 avvisat, 0 frågor till dig\./);assert.match(h,/<b>Åtgärdat:<\/b> Kravet har en gräns\./);
  assert.match(h,/3 fynd för version 2/);assert.doesNotMatch(h,/<img src=x/);assert.doesNotMatch(h,/Skuggläge/);
  h=await rita({zeus_forslagspanel_vantan_540:[vantan({lage:'klar',utfall:'pm_svarade_inte'})],zeus_forslagspanel_fynd_450:[fynd({skugga:false})]});assert.match(h,/inget giltigt svar på panelens fynd, så förslaget är oförändrat/);
  h=await rita({zeus_forslagspanel_vantan_540:[vantan({lage:'klar',utfall:'ingen_panel'})]});assert.match(h,/Panelen blev inte klar, så förslaget är oförändrat/);
  x=setup({fel:{zeus_forslagspanel_vantan_540:{code:'42P01',message:'relation does not exist'}},tabeller:{zeus_forslagspanel_fynd_450:[fynd()]}});await vm.runInContext('vyProduktforslag',x.c)(pid);assert.match(x.vy.innerHTML,/Skuggläge/);
  x=setup({fel:{zeus_forslagspanel_vantan_540:{code:'500',message:'timeout'}}});await vm.runInContext('vyProduktforslag',x.c)(pid);assert.match(x.vy.innerHTML,/Panelens läge kunde inte läsas/);}
 // 485: antaganden och alternativ visas, med källa som länk bara för https, annars märkta som overifierade; text escapas.
 x=setup({tabeller:{zeus_produktforslag:[forslag({antaganden:[{text:'Kunder vill ha mejl',kalla:'overifierad'},{text:'Spotpris per timme',kalla:'https://example.se/pris',datum:'2026-12-18'},{text:ond,kalla:'javascript:alert(1)'}],alternativ:[{text:'Gratisvyn',skillnad:'Inget larm',kalla:'overifierad'}],farskhet:'Högst en timme gammal data.'})]}});
 await vm.runInContext('vyProduktforslag',x.c)(pid);h=x.vy.innerHTML;
 assert.match(h,/<h3>Antaganden<\/h3><ul class="pfo-underlag"><li>Kunder vill ha mejl <strong class="pfo-overifierad">overifierat<\/strong><\/li>/);
 assert.match(h,/Spotpris per timme <a href="https:\/\/example\.se\/pris" target="_blank" rel="noopener noreferrer">källa<\/a><span class="dampad"> 2026-12-18<\/span>/);
 assert.doesNotMatch(h,/javascript:/);assert.doesNotMatch(h,/<img src=x/);
 assert.match(h,/<h3>Alternativ<\/h3><ul class="pfo-underlag"><li>Gratisvyn<span class="dampad"> · skillnad: Inget larm<\/span> <strong class="pfo-overifierad">overifierat<\/strong>/);
 assert.match(h,/Färskhet: Högst en timme gammal data\./);
 x=setup();await vm.runInContext('vyProduktforslag',x.c)(pid);assert.doesNotMatch(x.vy.innerHTML,/<h3>Antaganden<\/h3>/);
 console.log('test-v3-produktforslag: ok (rendering, mockup bara https, frågesvar, beslut med exakt version, nekade fall, notiser, tillstånd, escaping, förslagspanelen, antaganden 485)');
})();
if(require.main===module)module.exports.catch(err=>{console.error(err);process.exitCode=1;});
