// ---------- v3: Hem (beställ, vad händer nu, förlopp, tidslogg) och beslutskön (beställningar, eskaleringar, godkännanden) ----------
// Samma källor och skrivningar som nuvarande sidas 02, 03, 10, 12 och 25. Beställningar och bygg
// skrivs med 46:s utvSkriv/utvAtgard/utvFormular, alltså samma RPC:er, kontrakt och bekräftelser som under
// Utveckling av Zeus. Varje källa läses för sig; en källa som inte kan läsas visas som okänd, aldrig tom.
const LEV_V3={
 // Kontraktets beskrivning nämner serverrollen; bara typ, krav och fält bäddas in, så sidan bär aldrig ordet.
 tidslogg:{type:@contract("views/zeus_tidslogg.row.schema.json#type"),required:@contract("views/zeus_tidslogg.row.schema.json#required"),properties:@contract("views/zeus_tidslogg.row.schema.json#properties")},
 vecka:@contract("views/zeus_agartid_vecka.row.schema.json")
};
const LEV_AKTIVA=['pending','claimed','running'];
const LEV_STEG=['Förslag','Expertgranskning och ronder','Styrelsen','Ditt versionsgodkännande','Bygge och leverans'];
// Var beställningen står i flödet (index i LEV_STEG). Levererad är förbi sista steget.
function levSteg(r){
 if(r.status==='levererad')return LEV_STEG.length;
 if(r.status==='godkand'||r.status==='bygge')return 4;
 if(r.status==='vantar_godkannande')return 3;
 if(r.status==='eskalerad')return r.godkannande_id?4:1;
 return 1;
}
let hemData=null,hemBestallOsaker=false,hemTidOsaker=false;
const hemUpptagen=new Set();
// Bara dessa tre källor visas på Zeus startsida. Historik/tidslogg läses enbart på Hem.
async function lasHemBas(lasKalla=las){
 const [katalog,scheman,nodstopp]=await Promise.all([
  lasKalla(()=>lasVy('zeus_rad_katalog',UTV_V3.radKatalog,q=>q)),
  lasKalla(async()=>{const d=await lasTabell(sb.from('agent_schedules').select('*').order('run_at'),'Scheman');if(!d.every(arSchema))throw new Error('Scheman har oväntad form');return d;}),
  lasKalla(async()=>{const d=await lasTabell(sb.from('zeus_installningar').select('*').eq('nyckel','nodstopp'),'Nödstoppet');if(d.length!==1||!schemaCheck(DRIFT_V3.installning,d[0])||typeof d[0].varde!=='boolean')throw new Error('Nödstoppets läge kunde inte verifieras');return d[0];})
 ]);
 return {katalog,scheman,nodstopp};
}
async function lasHemLeverans(lasKalla=las){
 const del=(namn,schema,bygg)=>lasKalla(()=>lasVy(namn,schema,bygg));
 const [bas,aktiva,bestallning,tidslogg,vecka]=await Promise.all([
  lasHemBas(lasKalla),
  lasKalla(async()=>{const d=await lasTabell(sb.from('agent_tasks').select('id,status').in('status',LEV_AKTIVA).limit(500),'Uppdragen');if(!d.every(t=>t&&typeof t.id==='string'&&LEV_AKTIVA.includes(t.status)))throw new Error('Uppdragen har oväntad form');return d;}),
  del('zeus_bestallning_status',UTV_V3.bestallning,q=>q.order('created_at',{ascending:false}).limit(100)),
  del('zeus_tidslogg',LEV_V3.tidslogg,q=>q.order('created_at',{ascending:false}).limit(20)),
  del('zeus_agartid_vecka',LEV_V3.vecka,q=>q.order('vecka',{ascending:false}).limit(4))
 ]);
 return {...bas,aktiva,bestallning,tidslogg,vecka};
}
// Vad händer nu: tre rader. Okänt skrivs Okänt, aldrig som att inget pågår.
function hemHanderNu(d){
 const n=d.aktiva.fel?null:d.aktiva.data.length;
 const arbete=n===null?['Okänt: '+d.aktiva.fel,'hog']:n?[n+' uppdrag körs eller väntar','zeus']:['Inget arbete pågår','projekt'];
 const nasta=d.scheman.fel?['Okänt: '+d.scheman.fel,'hog']:(()=>{const x=nastaSchema(d.scheman.data);return x?[x.namn+' · '+x.nar,'']:['Ingen schemalagd körning',''];})();
 const stopp=d.nodstopp.fel?['Okänt: '+d.nodstopp.fel,'hog']:d.nodstopp.data.varde?['Nödstopp är på: inget körs','fel']:['Nödstopp är av','projekt'];
 return [['Pågående arbete',arbete,'#zeus/utveckling'],['Nästa schemalagda körning',nasta,'#zeus'],['Nödstopp',stopp,'#zeus']];
}
function ritaHanderNu(d){
 return '<section class="kort" id="handerNu"><h2>Vad händer nu</h2><div class="lage-rader">'+hemHanderNu(d).map(([rubrik,[text,klass],href])=>'<div class="lage-rad"><b>'+esc(rubrik)+'</b><a href="'+esc(href)+'"><span class="chip '+klass+'">'+esc(text)+'</span></a></div>').join('')+'</div></section>';
}
function ritaHemBestall(d,kompakt=false){
 let h='<section class="kort'+(kompakt?' fk-bestall-kort':'')+'" id="hemBestall"><h2>Vad ska Zeus leverera?</h2>'+(kompakt?'':'<details'+(hemBestallOsaker?' open':'')+'><summary>Beställ</summary>');
 if(d.katalog.fel)return h+'<p class="tom" role="alert">Okänt: expertgranskningarna kunde inte läsas ('+esc(d.katalog.fel)+'). Inget kan beställas förrän katalogen är verifierad.</p>'+(kompakt?'':'</details>')+'</section>';
 const skills=utvTillgangligaSkills(d.katalog.data).sort((a,b)=>a.namn.localeCompare(b.namn,'sv'));
 h+='<form id="hemBestallForm" class="formular">'+utvFalt('hemBestallTitel','Titel','<input maxlength="200" placeholder="Beskriv vad du vill få gjort…" required>')+(kompakt?'<details'+(hemBestallOsaker?' open':'')+'><summary>Fortsätt med underlag och expertgranskning</summary>':'')+utvFalt('hemBestallFraga','Vad ska levereras?','<textarea maxlength="4000" required></textarea>')
  +'<fieldset class="arbetsytor"><legend>Expertgranskningar (1–8)</legend>'+(skills.length?skills.map(s=>'<label title="'+esc(s.beskrivning)+'"><input type="checkbox" name="skill" value="'+esc(s.id)+'"> '+esc(s.namn)+'</label>').join(''):'<p class="dampad">Inga expertgranskningar är tillgängliga för Zeus.</p>')+'</fieldset>'
  +'<div class="rad"><button type="submit" class="primar"'+(hemBestallOsaker||!skills.length?' disabled':'')+'>Beställ</button>'+(hemBestallOsaker?'<button type="button" data-hem-kontrollerat="bestall">Jag har kontrollerat beställningarna</button>':'')
  +'<span class="dampad" role="status" id="hemBestallStatus">'+(hemBestallOsaker?'Förra beställningen kunde inte bekräftas. Kontrollera förloppet först.':'Rådet utvärderar först. Inget bygge startar utan ditt godkännande.')+'</span></div>'+(kompakt?'</details>':'')+'</form>';
 return h+(kompakt?'':'</details>')+'</section>';
}
function ritaForlopp(d){
 let h='<section class="kort" id="hemForlopp"><h2>Beställning till leverans</h2><p class="dampad">'+LEV_STEG.map(esc).join(' → ')+'</p>';
 if(d.bestallning.fel)return h+'<p class="tom" role="alert">Okänt: '+esc(d.bestallning.fel)+'. Beställningarna är okända, inte tomma.</p></section>';
 const synliga=d.bestallning.data.filter(r=>r.status!=='stoppad');
 if(!synliga.length)return h+'<p class="dampad">Inga beställningar ännu.</p></section>';
 h+='<p>'+synliga.length+' beställning'+(synliga.length===1?'':'ar')+' · '+synliga.filter(r=>r.status==='levererad').length+' levererade</p><ul class="utv-lista">';
 for(const r of synliga.slice(0,10)){
  const s=levSteg(r),klar=s>=LEV_STEG.length;
  h+='<li><b>'+esc(r.titel||'Beställning')+'</b><span class="dampad">'+esc(UTV_BEST_STATUS[r.status]||'Okänd status')+' · '+esc(klar?'Levererad':'Steg '+(s+1)+' av '+LEV_STEG.length+': '+LEV_STEG[s])+' · '+esc((r.ronder||0)+' / '+(r.ronder_max||'–')+' ronder')+' · '+kr(r.forbrukat_sek)+'</span>'
   +(['vantar_godkannande','eskalerad'].includes(r.status)?'<a href="#idag">Besluta på Idag →</a>':r.status==='godkand'&&aktuellRutt?.id!=='bygguppdrag'?'<a href="#bygguppdrag">Starta under Bygguppdrag →</a>':'')+'</li>';
 }
 return h+'</ul></section>';
}
function veckansMandag(nu=new Date()){
 const dag=new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit',day:'2-digit'}).format(nu);
 const d=new Date(dag+'T12:00:00Z');d.setUTCDate(d.getUTCDate()-((d.getUTCDay()+6)%7));return d.toISOString().slice(0,10);
}
function ritaTidslogg(d){
 let h='<section class="kort" id="hemTid"><h2>Tidslogg</h2>';
 const v=d.vecka.fel?null:d.vecka.data.find(r=>r.vecka===veckansMandag());
 h+='<p class="dampad">'+(d.vecka.fel?'Registrerad tid denna vecka: okänd.':esc('Registrerad tid denna vecka: '+(v?v.minuter:0)+' min'))+'</p>';
 h+=d.tidslogg.fel?'<p class="tom" role="alert">Okänt: '+esc(d.tidslogg.fel)+'.</p>'
  :d.tidslogg.data.length?tabell('Tidslogg',['Datum','Minuter','Vad'],d.tidslogg.data.map(r=>[esc(r.datum),'<span class="num">'+esc(r.minuter)+'</span>',esc(r.vad||'')])):'<p class="dampad">Ingen tid loggad.</p>';
 h+='<details'+(hemTidOsaker?' open':'')+'><summary>Logga tid</summary><form id="hemTidForm" class="formular">'+utvFalt('hemTidMinuter','Minuter','<input type="number" min="1" max="1440" step="1" required>')+utvFalt('hemTidVad','Vad (valfritt)','<input maxlength="500">')
  +'<div class="rad"><button type="submit"'+(hemTidOsaker?' disabled':'')+'>Spara</button>'+(hemTidOsaker?'<button type="button" data-hem-kontrollerat="tid">Jag har kontrollerat tidsloggen</button>':'')
  +'<span class="dampad" role="status" id="hemTidStatus">'+(hemTidOsaker?'Förra posten kunde inte bekräftas. Kontrollera listan först.':'')+'</span></div></form></details>';
 return h+'</section>';
}
// Själva skrivningen, delad av formuläret på Hem och Zeus (63e-zeus.js). false: utfallet är okänt, och inget nytt
// försök går innan ägaren har kontrollerat (hemBestallOsaker). Den som anropar håller spärren hemUpptagen 'bestall' tills
// det egna formuläret är omritat, så att samma beställning inte kan skickas två gånger.
async function bestallningSkicka(args){
 try{
  const {data,error}=await sb.rpc('zeus_bestallning_skapa',args);
  if(error||!schemaCheck(UTV_V3.skapaSvar,data))throw new Error();
  return true;
 }catch{hemBestallOsaker=true;return false;}
}
async function hemBestall(){
 const meddela=t=>{const s=$('hemBestallStatus');if(s)s.textContent=t;};
 if(hemBestallOsaker||hemUpptagen.has('bestall'))return false;
 const katalog=hemData?.katalog;
 if(!katalog||katalog.fel){meddela('Katalogen är inte verifierad. Inget skickades.');return false;}
 const tillatna=new Set(utvTillgangligaSkills(katalog.data).map(s=>s.id));
 const valda=[...($('hemBestallForm')?.querySelectorAll?.('input[name="skill"]:checked')||[])].map(x=>x.value);
 const utkast={titel:String($('hemBestallTitel')?.value||''),fraga:String($('hemBestallFraga')?.value||'')};
 const args={p_titel:utkast.titel.trim(),p_fraga:utkast.fraga.trim(),p_skills:valda};
 if(valda.some(id=>!tillatna.has(id))||!utvGiltig(UTV_V3.skapaArgs,args)){meddela('Titel 3–200 tecken, text 10–4 000 tecken och 1–8 expertgranskningar. Inget skickades.');return false;}
 if(!confirm('Beställ "'+args.p_titel+'" med '+valda.length+' expertgranskningar? Rådets utvärdering kostar mot Zeus budget. Inget bygge startar.'))return false;
 hemUpptagen.add('bestall');meddela('Skickar…');
 try{
  if(!await bestallningSkicka(args))throw new Error();
  toast('Beställningen är skapad. Rådet utvärderar.');
  if(aktuellRutt?.id==='cockpit'){
   const form=$('hemBestallForm'),nu=[...(form?.querySelectorAll?.('input[name="skill"]:checked')||[])].map(x=>x.value);
   const samma=String($('hemBestallTitel')?.value||'')===utkast.titel&&String($('hemBestallFraga')?.value||'')===utkast.fraga&&JSON.stringify(nu)===JSON.stringify(valda);
   if(samma)form?.reset?.();
   await vyCockpit();
  }
  else if(aktuellRutt?.id==='hem')await vyHem();
  return true;
 }catch{hemBestallOsaker=true;meddela('Beställningen kunde inte bekräftas. Kontrollera förloppet innan du försöker igen.');return false;}
 finally{hemUpptagen.delete('bestall');}
}
async function hemLoggaTid(){
 const meddela=t=>{const s=$('hemTidStatus');if(s)s.textContent=t;};
 if(hemTidOsaker||hemUpptagen.has('tid'))return false;
 const minuter=Number($('hemTidMinuter')?.value),vad=String($('hemTidVad')?.value||'').trim()||null;
 if(!schemaCheck(LEV_V3.tidslogg.properties.minuter,minuter)||(vad&&[...vad].length>500)){meddela('Ange 1–1 440 hela minuter och högst 500 tecken.');return false;}
 hemUpptagen.add('tid');meddela('Sparar…');
 try{
  const {data,error}=await sb.from('zeus_tidslogg').insert({minuter,vad}).select('*').single();
  if(error||!schemaCheck(LEV_V3.tidslogg,data)||data.minuter!==minuter||(data.vad??null)!==vad)throw new Error();
  toast('Tiden är loggad.');await vyHem();return true;
 }catch{hemTidOsaker=true;meddela('Sparandet kunde inte bekräftas. Kontrollera tidsloggen innan du loggar mer.');return false;}
 finally{hemUpptagen.delete('tid');}
}
// ---- beslutskön: beställningar, eskaleringar och agenternas godkännanden besvaras här ----
let levData=null;
async function lasLevData(){
 const del=(namn,schema,bygg)=>las(()=>lasVy(namn,schema,bygg));
 const [bestallning,eskalering]=await Promise.all([
  del('zeus_bestallning_status',UTV_V3.bestallning,q=>q.order('created_at',{ascending:false}).limit(100)),
  del('zeus_eskaleringar_oppna',UTV_V3.eskalering,q=>q.order('created_at',{ascending:false}).limit(100))
 ]);
 return {bestallning,eskalering};
}
const levOkand=(vad,fel)=>'<p class="tom" role="alert">Okänt: '+esc(fel||vad+' kunde inte läsas')+'. Uppdatera sidan.</p>';
// Kroppen på en rad i kön för de tre källor som nu besvaras i v3. null = inte en av dem.
function levBeslutKropp(r){
 if(r.kalla==='bestallning'){
  if(!levData||levData.bestallning.fel)return levOkand('Beställningen',levData?.bestallning?.fel);
  const b=levData.bestallning.data.find(x=>x.bestallning_id===r.id);
  return b?utvBestallningInnehall(b,'lev'):'<p class="dampad">Beställningen finns inte längre i listan. Uppdatera sidan.</p>';
 }
 if(r.kalla==='eskalering'){
  if(!levData||levData.eskalering.fel)return levOkand('Eskaleringen',levData?.eskalering?.fel);
  const e=levData.eskalering.data.find(x=>x.eskalering_id===r.id);
  return e?'<p class="dampad">'+esc(e.titel)+' · '+esc(UTV_ESK[e.kod]||e.kod)+'</p><div class="rad"><button type="button" data-lev-atgard="fortsatt" data-id="'+esc(e.eskalering_id)+'">Fortsätt enligt reglerna</button><button type="button" class="farlig" data-lev-atgard="esk-stoppa" data-id="'+esc(e.eskalering_id)+'">Stoppa</button></div>'
   :'<p class="dampad">Eskaleringen är inte längre öppen. Uppdatera sidan.</p>';
 }
 if(r.kalla==='godkannande')return '<div class="rad"><button type="button" class="ja" data-lev-godk="approved" data-id="'+esc(r.id)+'">Godkänn</button><button type="button" class="nej" data-lev-godk="rejected" data-id="'+esc(r.id)+'">Avslå</button></div>';
 return null;
}
// Beställningar som inte står i kön (godkända, bygge, utvärdering, eskalerade): starta, återkalla, stoppa.
function ritaLevBestallningar(){
 let h='<section class="kort" id="beslutBestallningar"><h2>Beställningar och bygge</h2>';
 if(!levData||levData.bestallning.fel)return h+levOkand('Beställningarna',levData?.bestallning?.fel)+'</section>';
 const rader=levData.bestallning.data.filter(r=>!['stoppad','levererad','vantar_godkannande'].includes(r.status));
 return h+(rader.length?rader.map(r=>utvBestallningKort(r,'lev')).join(''):'<p class="dampad">Inga andra pågående beställningar.</p>')+'</section>';
}
// Själva skrivningen, delad med Idag (66a-idag-beslut.js): bara ett godkännande som fortfarande väntar ändras.
async function levGodkSkicka(id,status){
 const {data,error}=await sb.from('agent_approvals').update({status,decided_at:new Date().toISOString()}).eq('id',id).eq('status','pending').select('id,status');
 return !error&&Array.isArray(data)&&data.length===1&&data[0].id===id&&data[0].status===status;
}
async function levGodkannande(id,status){
 const meddela=t=>{const s=$('beslutStatus');if(s)s.textContent=t;};
 const r=beslutRader.find(x=>x.kalla==='godkannande'&&x.id===id);
 if(!r||!UUID_RE.test(id)||!['approved','rejected'].includes(status)||hemUpptagen.has('godk:'+id))return false;
 if(!confirm((status==='approved'?'Godkänna':'Avslå')+' "'+r.rubrik+'"?'))return false;
 hemUpptagen.add('godk:'+id);meddela('Sparar…');
 try{
  if(!await levGodkSkicka(id,status))throw new Error();
  toast(status==='approved'?'Godkänt.':'Avslaget.');await beslutLasOm();return true;
 }catch{meddela('Beslutet kunde inte bekräftas. Uppdatera sidan och kontrollera kön.');return false;}
 finally{hemUpptagen.delete('godk:'+id);}
}
document.addEventListener('click',e=>{
 const t=e.target.closest?.('[data-lev-atgard],[data-lev-godk],[data-hem-kontrollerat]');if(!t)return;
 if(t.dataset.levGodk)levGodkannande(t.dataset.id,t.dataset.levGodk);
 else if(t.dataset.levAtgard)utvAtgard(t.dataset.levAtgard,t.dataset.id,levData,beslutLasOm,'beslutStatus');
 else if(t.dataset.hemKontrollerat==='bestall'){if(confirm('Har du kontrollerat förloppet? Ett nytt försök kan skapa en beställning till.')){hemBestallOsaker=false;if(aktuellRutt?.id==='cockpit')vyCockpit();else if(aktuellRutt?.id==='hem')vyHem();else if(aktuellRutt?.id==='zeus-nu')znFormRita('[data-zn-expert]');}}
 else if(t.dataset.hemKontrollerat==='tid'){if(confirm('Har du kontrollerat om posten redan finns i tidsloggen?')){hemTidOsaker=false;vyHem();}}
});
document.addEventListener('submit',e=>{
 const f=e.target;if(!f)return;
 if(f.id==='hemBestallForm'){e.preventDefault();hemBestall();}
 else if(f.id==='hemTidForm'){e.preventDefault();hemLoggaTid();}
 else if(f.dataset?.levForm){e.preventDefault();utvFormular(f,levData,beslutLasOm,'beslutStatus');}
});
