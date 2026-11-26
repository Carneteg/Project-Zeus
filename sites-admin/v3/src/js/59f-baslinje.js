// ---------- v3: Projekt → Under huven, en ny baslinje (237 zeus_projektanalys_igen) ----------
// Ägaren ber Zeus läsa repot igen med samma läsdjup och skriva en ny baslinjerapport med den aktiva mallen.
// Funktionen kräver ägarens session och sätter behovs i zeus_projekt_underlag_ko; läsningen tas vid nästa
// körning varje timme, och analysen begärs när läsningen är klar. Kortet läser kön (behovs, pågående omgång,
// läsdjup, hinder), den senaste rapporten (zeus_projektanalys) och om ett analysuppdrag redan väntar eller körs
// (agent_tasks med samma prefix som zeus_projektanalys_begar). Knappen är spärrad så länge en läsning eller en
// analys redan är beställd eller pågår. Kan läget inte läsas går knappen att använda och databasens egna
// spärrar gäller; spärrtexten visas utan prefix. Anropet går bara ut efter bekräftelsen.
// Källan (Qodo #634): insamlingen tar bara ett projekt som har något att läsa (zeus_underlag_finns): ett importerat
// repo, ett eget repo i organisationen som är klart (zeus_underlag_repo_last) eller en aktiv ägarfil. Saknas allt
// det är knappen spärrad med det skälet, eftersom en beställning annars aldrig blir läst. Ett importerat repo vars
// åtkomst inte är verifierad läses när verifieringen är klar, och det sägs i stället för "nästa körning".
// Meddelandet sparas per projekt och skrivs bara i sidan, och vyn läses bara om, när just det projektets Under
// huven visas; har ägaren bytt projekt medan anropet pågick rörs den nya vyn inte.
const BL_AKTIVA=['pending','queued','claimed','running','waiting_approval'];
const BL_STATUS={vantar_svar:'väntar på ditt svar i beslutskön',godkand:'godkänd',justeras:'justeras',ersatt:'ersatt',inaktuell:'inaktuell'};
const BL_OBEKRAFTAT='Svaret kunde inte bekräftas. En ny baslinje kan ha beställts. Uppdatera och kontrollera läget före ett nytt försök.';
const BL_MALPROFIL_OBEKRAFTAT='Svaret kunde inte bekräftas. Målprofilen kan ha sparats. Uppdatera och kontrollera läget före ett nytt försök.';
const BL_DELAT_REPO='Carneteg/zeus-produkter';
const blUpptagna=new Set(),blMeddelanden=new Map();
const blArKo=(k,pid)=>!!k&&k.project_id===pid&&typeof k.behovs==='boolean'&&(k.pagaende_omgang===null||Number.isInteger(k.pagaende_omgang))
 &&Number.isInteger(k.omgang)&&(k.djup==='standard'||k.djup==='djup')&&uhText(k.hinder);
const blArInfra=(i,pid)=>!!i&&i.project_id===pid&&typeof i.repo==='string'&&uhText(i.slug)&&typeof i.status==='string'&&typeof i.importerad==='boolean'&&typeof i.sjalv==='boolean';
const blArAnalys=a=>!!a&&Number.isInteger(a.version)&&Number.isInteger(a.mall_version)&&typeof a.status==='string'&&typeof a.skapad_at==='string';

async function blLas(pid){
 const [ko,analys,uppdrag,infra,fil]=await Promise.all([
  las(async()=>{const d=await lasTabell(sb.from('zeus_projekt_underlag_ko').select('project_id,behovs,pagaende_omgang,omgang,djup,hinder').eq('project_id',pid).limit(1),'Läsningskön');if(!d.every(k=>blArKo(k,pid)))throw new Error('Läsningskön har oväntad form');return d[0]||null;}),
  las(async()=>{const d=await lasTabell(sb.from('zeus_projektanalys').select('version,mall_version,status,skapad_at').eq('project_id',pid).order('version',{ascending:false}).limit(1),'Baslinjerna');if(!d.every(blArAnalys))throw new Error('Baslinjerna har oväntad form');return d[0]||null;}),
  las(async()=>(await lasTabell(sb.from('agent_tasks').select('id,status').like('goal','[TEXTLÄGE] [PROJEKTANALYS '+pid+']%').in('status',BL_AKTIVA).limit(1),'Analysuppdragen')).length>0),
  las(async()=>{const d=await lasTabell(sb.from('zeus_projekt_infra').select('project_id,repo,slug,status,importerad,sjalv').eq('project_id',pid).limit(1),'Byggplatsen');if(!d.every(i=>blArInfra(i,pid)))throw new Error('Byggplatsen har oväntad form');return d[0]||null;}),
  // En egen fråga, inte Under huvens lista (högst 100 rader): finns någon aktiv ägarfil alls?
  las(async()=>{const d=await lasTabell(sb.from('zeus_projektfil_status').select('id').eq('project_id',pid).eq('anvand_i_ai',true).eq('radering_begard',false).limit(1),'Projektfilerna');return d.length>0;})
 ]);
 return {ko,analys,uppdrag,infra,fil};
}
// Vad insamlingen kan läsa, som zeus_underlag_finns: 'repo', 'verifieras' (importerat, åtkomsten inte klar),
// 'fil' (bara ägarfiler), 'ingen' eller null när det inte gick att avgöra. Ett eget repo (klart, inte Zeus eget,
// inte det delade) läses bara när det är exakt <projekt.github_org>/<slug> (zeus_projekt_repo_giltigt, 186).
// Organisationen är en Zeus-inställning, och projektvyer läser aldrig Zeus inställningar (10-rutter.js), så ett
// möjligt eget repo är okänt, inte klart: knappen är öppen och texten lovar ingen körning.
const blMojligtEget=i=>!!i&&i.status==='klar'&&!i.sjalv&&i.repo!==BL_DELAT_REPO;
function blKalla(b){
 const i=b.infra?.data,fil=b.fil?(b.fil.fel?null:b.fil.data):null;
 if(i&&i.importerad)return i.status==='klar'?'repo':'verifieras';
 if(fil)return 'fil';
 if(!b.infra||b.infra.fel||fil===null||blMojligtEget(i))return null;
 return 'ingen';
}
// Varför knappen är spärrad, eller null när en ny baslinje kan beställas.
function blSparrad(b){
 const k=b.ko.data;
 if(!b.ko.fel&&!k)return 'Projektet följer inte baslinjen.';
 if(k&&k.pagaende_omgang!==null)return 'Zeus läser repot nu (omgång '+k.pagaende_omgang+').';
 if(blKalla(b)==='ingen')return 'Det finns inget att läsa: inget repo som Zeus kan läsa och ingen projektfil som används av AI. Ladda upp en projektfil eller koppla ett repo.';
 if(k&&k.behovs)return 'En läsning är redan beställd och startar vid nästa körning (varje timme).';
 if(!b.uppdrag.fel&&b.uppdrag.data)return 'Analysen av den senaste läsningen pågår.';
 return null;
}
// Ägarens målprofil (237 zeus_malprofil_satt). JSON-formen prövas av zeus_framtid_kontroll i databasen.
function blMalprofilFranForm(fd){
 const aldrig=String(fd.get('aldrig')||'').split(/\n+/).map(s=>s.trim()).filter(Boolean);
 const steg=[];
 for(let i=1;i<=3;i++){
  const text=String(fd.get('steg'+i)||'').trim(),utfall=String(fd.get('utfall'+i)||'').trim();
  const typ=String(fd.get('typ'+i)||'bygg'),klass=typ==='agare'?'B':String(fd.get('klass'+i)||'A');
  const flyttar=String(fd.get('flyttar'+i)||'validering');
  if(text.length<5||utfall.length<3)continue;
  steg.push({nr:steg.length+1,steg:text,flyttar,utfall,typ,klass});
 }
 const n3=Number(fd.get('intakt_3m_sek')),n12=Number(fd.get('intakt_12m_sek'));
 return {
  framtid:{
   malkund:String(fd.get('malkund')||'').trim(),
   karaktar:String(fd.get('karaktar')||'').trim(),
   aldrig:aldrig.length?aldrig:['Inga externa effekter utan mandat'],
   intaktsmodell:{
    vem_betalar:String(fd.get('vem_betalar')||'').trim(),
    for_vad:String(fd.get('for_vad')||'').trim(),
    pris_ungefar:String(fd.get('pris_ungefar')||'').trim()
   },
   intakt_3m_sek:Number.isFinite(n3)?n3:0,
   intakt_12m_sek:Number.isFinite(n12)?n12:0
  },
  gap:steg
 };
}
function blMalprofilHtml(pid){
 return '<details class="bl-malprofil" id="blMalprofil"><summary>Sätt målprofil</summary>'
  +'<p class="dampad">Sparar med din inloggning via <code>zeus_malprofil_satt</code>. Databasen kontrollerar formatet (<code>zeus_framtid_kontroll</code>).</p>'
  +'<form class="formular" data-bl-malprofil="'+esc(pid)+'">'
  +'<label>Målkund <input name="malkund" required minlength="2" maxlength="500"></label>'
  +'<label>Karaktär <input name="karaktar" required minlength="5" maxlength="1000"></label>'
  +'<label>Vem betalar <input name="vem_betalar" required minlength="2" maxlength="300"></label>'
  +'<label>För vad <input name="for_vad" required minlength="2" maxlength="300"></label>'
  +'<label>Ungefärligt pris <input name="pris_ungefar" required minlength="1" maxlength="300"></label>'
  +'<label>Intäkt 3 mån (kr) <input name="intakt_3m_sek" type="number" min="0" step="1" required value="0"></label>'
  +'<label>Intäkt 12 mån (kr) <input name="intakt_12m_sek" type="number" min="0" step="1" required value="0"></label>'
  +'<label>Aldrig (en rad per gräns) <textarea name="aldrig" rows="3" maxlength="2000">Inga externa effekter utan mandat</textarea></label>'
  +'<fieldset><legend>Gap · minst tre steg</legend>'
  +[1,2,3].map(i=>'<div class="bl-gapsteg"><b>Steg '+i+'</b>'
   +'<label>Vad <input name="steg'+i+'" required minlength="5" maxlength="500"></label>'
   +'<label>Utfall <input name="utfall'+i+'" required minlength="3" maxlength="300"></label>'
   +'<label>Flyttar <select name="flyttar'+i+'"><option value="validering">validering</option><option value="intakt">intakt</option></select></label>'
   +'<label>Typ <select name="typ'+i+'"><option value="bygg">bygg</option><option value="agare">agare</option></select></label>'
   +'<label>Klass <select name="klass'+i+'"><option value="A">A</option><option value="B">B</option></select></label></div>').join('')
  +'</fieldset>'
  +'<div class="rad"><button type="submit" class="primar"'+(blUpptagna.has(pid)?' disabled':'')+'>Spara målprofil</button></div>'
  +'</form></details>';
}
// 237 zeus_malprofil_satt returns jsonb: PostgREST lämnar objektet {malprofil_id, version}.
// En RETURNS TABLE/SETOF ger i stället en lista. Båda är sparade när första raden har id och version.
function blMalprofilRad(data){
 const rad=Array.isArray(data)?data[0]:data;
 if(!rad||typeof rad!=='object'||Array.isArray(rad)||rad.malprofil_id==null||rad.version==null)return null;
 return rad;
}
// När baslinjen saknar underlag: tydlig CTA till Under huven → Projektfiler (#uhFiler).
function blLaddaUppHtml(pid){
 return '<p class="bl-ladda-upp"><button type="button" class="primar" data-bl-ladda-upp="'+esc(pid)+'">Ladda upp underlag</button>'
  +' <span class="dampad">Öppnar <a href="#projekt/'+esc(pid)+'/underhuven">Under huven → Projektfiler</a>.</span></p>';
}
function blGaTillProjektfiler(pid){
 if(!PF_UUID.test(String(pid)))return false;
 const paPlats=aktuellRutt?.id==='projekt/underhuven'&&valtProjekt===pid;
 const fokus=()=>{const s=$('uhFiler');if(!s)return false;s.scrollIntoView({behavior:'smooth',block:'start'});
  const inp=s.querySelector('input[type="file"]');if(inp&&typeof inp.focus==='function')inp.focus();return true;};
 if(paPlats){if(fokus())return true;uhRita();return fokus();}
 try{sessionStorage.setItem('zeus-bl-ladda-upp',pid);}catch(_){}
 location.hash='#projekt/'+pid+'/underhuven';
 return true;
}
function blHtml(d){
 const b=d.baslinje,pid=d.pid;
 if(!b)return '';
 const k=b.ko.data,a=b.analys.data,sparr=blSparrad(b),m=blMeddelanden.get(pid)||'',kalla=blKalla(b);
 let h='<section class="kort" id="blBaslinje"><h2>Baslinje</h2>';
 if(b.analys.fel)h+='<p role="alert">Baslinjerna kunde inte läsas. Senaste rapporten är okänd.</p>';
 else h+=a?'<p>Senaste baslinje: version <b>'+esc(String(a.version))+'</b> med mall v'+esc(String(a.mall_version))+', '+esc(BL_STATUS[a.status]||a.status)+' <span class="dampad">('+esc(tid(a.skapad_at))+')</span></p>':'<p class="dampad">Ingen baslinjerapport än.</p>';
 if(b.ko.fel)h+='<p role="alert">Läsningskön kunde inte läsas. Om en läsning redan är beställd är okänt; databasens spärrar gäller.</p>';
 else if(k)h+='<p class="dampad">Läsdjup: '+(k.djup==='djup'?'djup (alla textfiler)':'standard')+(k.omgang?' · senast lästa omgång '+k.omgang:'')+'</p>'+(k.hinder?'<p role="alert">Hinder: '+esc(k.hinder)+'</p>':'');
 if(b.uppdrag.fel)h+='<p class="dampad">Om en analys redan pågår kunde inte läsas.</p>';
 if(kalla===null)h+='<p class="dampad">Om det finns något för Zeus att läsa kunde inte avgöras; databasens spärrar gäller.</p>';
 if(kalla==='ingen')h+=blLaddaUppHtml(pid);
 h+='<p><button type="button" data-bl-ny="'+esc(pid)+'"'+(sparr||blUpptagna.has(pid)?' disabled':'')+'>Starta ny baslinje</button>'+(sparr?' <span class="dampad">'+esc(sparr)+'</span>':'')+'</p>';
 if(k)h+=blMalprofilHtml(pid);
 return h+'<p class="dampad" role="status" id="blStatus">'+esc(m)+'</p></section>';
}
// Visas just det här projektets Under huven?
const blVisas=pid=>aktuellRutt?.id==='projekt/underhuven'&&valtProjekt===pid&&uhData?.pid===pid;
function blSatt(pid,text){blMeddelanden.set(pid,text);if(!blVisas(pid))return;const s=$('blStatus');if(s)s.textContent=text;}
// När läsningen startar, ärligt efter källan.
function blNar(kalla){
 if(kalla==='verifieras')return 'Läsningen startar när appens åtkomst till repot är verifierad.';
 if(kalla===null)return 'Läsningen startar vid nästa körning (varje timme) när det finns något att läsa.';
 return 'Läsningen startar vid nästa körning (varje timme).';
}
function blFraga(k,kalla){
 return 'Starta en ny baslinje?\n\n'
  +'Zeus läser '+(kalla==='repo'||kalla==='verifieras'?'repot':'projektet')+' igen'+(kalla==='repo'||kalla==='verifieras'?'':' (repo och projektfiler)')+' med samma läsdjup'+(k?' ('+(k.djup==='djup'?'djup':'standard')+')':'')+' och skriver en ny baslinjerapport med den aktiva mallen. '
  +'En djup läsning kostar ungefär 15 kr.\n\n'
  +blNar(kalla)+' Rapporten kommer som en fråga i beslutskön.';
}
async function blNy(pid){
 if(!PF_UUID.test(String(pid))){blSatt(pid,'Projektet kunde inte identifieras.');return false;}
 if(blUpptagna.has(pid))return false;
 const d=uhData&&uhData.pid===pid?uhData:null,b=d?d.baslinje:null;
 const sparr=b?blSparrad(b):null,kalla=b?blKalla(b):null;
 if(sparr){blSatt(pid,sparr);return false;}
 if(!confirm(blFraga(b?.ko.data||null,kalla))){blSatt(pid,'Ingen ny baslinje beställdes.');return false;}
 blUpptagna.add(pid);blSatt(pid,'Beställer en ny baslinje…');
 let ok=false;
 try{
  let res;
  try{res=await sb.rpc('zeus_projektanalys_igen',{p_projekt:pid});}catch(e){res={error:e};}
  const e=res?.error;
  if(e){
   const t=String(e.message||'');
   if(/zeus_spärr/.test(t))blSatt(pid,'Nekades: '+uhSparr(e));
   else if(e.code==='42501'||/permission denied/i.test(t))blSatt(pid,'Nekades: bara ägaren begär en ny baslinje.');
   else if(e.code==='PGRST202'||/could not find the function/i.test(t))blSatt(pid,'Funktionen finns inte i databasen än (migration 237).');
   else blSatt(pid,BL_OBEKRAFTAT);
   return false;
  }
  if(!res.data||res.data.project_id!==pid||res.data.status!=='underlag_begart'){blSatt(pid,BL_OBEKRAFTAT);return false;}
  ok=true;
  blSatt(pid,'En ny baslinje är beställd. '+blNar(kalla));
  toast('En ny baslinje är beställd.');
  return true;
 }finally{
  blUpptagna.delete(pid);
  // Bara när samma projekts Under huven fortfarande visas; ett annat projekts laddning rörs inte.
  if(blVisas(pid)){if(ok)await vyProjektUnderhuven(pid);else uhRita();}
 }
}
async function blMalprofilSpara(pid,form){
 if(!PF_UUID.test(String(pid))){blSatt(pid,'Projektet kunde inte identifieras.');return false;}
 if(blUpptagna.has(pid))return false;
 const {framtid,gap}=blMalprofilFranForm(new FormData(form));
 if(gap.length<3){blSatt(pid,'Ange minst tre gapsteg med text och utfall.');return false;}
 if(!confirm('Spara målprofil för projektet?\n\nDatabasen kontrollerar formatet. En väntande baslinjefråga blir inaktuell.')){
  blSatt(pid,'Ingen målprofil sparades.');return false;}
 blUpptagna.add(pid);blSatt(pid,'Sparar målprofil…');
 let ok=false;
 try{
  let res;
  try{res=await sb.rpc('zeus_malprofil_satt',{p_projekt:pid,p_framtid:framtid,p_gap:gap});}catch(e){res={error:e};}
  const e=res?.error;
  if(e){
   const t=String(e.message||'');
   if(/zeus_spärr/.test(t))blSatt(pid,'Nekades: '+uhSparr(e));
   else if(e.code==='42501'||/permission denied/i.test(t))blSatt(pid,'Nekades: bara ägaren sätter målprofilen.');
   else if(e.code==='PGRST202'||/could not find the function/i.test(t))blSatt(pid,'Funktionen finns inte i databasen än (migration 237).');
   else blSatt(pid,BL_MALPROFIL_OBEKRAFTAT);
   return false;
  }
  const rad=blMalprofilRad(res.data);
  if(!rad){blSatt(pid,BL_MALPROFIL_OBEKRAFTAT);return false;}
  ok=true;
  blSatt(pid,'Målprofil version '+rad.version+' är sparad.');
  toast('Målprofilen är sparad.');
  return true;
 }finally{
  blUpptagna.delete(pid);
  // Vid fel: rita inte om (uhRita nollställer formuläret). Status uppdateras via blSatt.
  if(ok&&blVisas(pid))await vyProjektUnderhuven(pid);
 }
}
document.addEventListener('click',e=>{
 const ladda=e.target?.closest?.('[data-bl-ladda-upp]');
 if(ladda){e.preventDefault();blGaTillProjektfiler(ladda.dataset.blLaddaUpp);return;}
 const b=e.target?.closest?.('[data-bl-ny]');if(b&&!b.disabled)blNy(b.dataset.blNy);
});
document.addEventListener('submit',e=>{
 const f=e.target?.closest?.('form[data-bl-malprofil]');
 if(!f)return;
 e.preventDefault();
 blMalprofilSpara(f.dataset.blMalprofil,f);
});
