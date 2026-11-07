// ---------- v3: Projekt → Under huven, en ny baslinje (237 zeus_projektanalys_igen) ----------
// Ägaren ber Zeus läsa repot igen med samma läsdjup och skriva en ny baslinjerapport med den aktiva mallen.
// Funktionen kräver ägarens session och sätter behovs i zeus_projekt_underlag_ko; läsningen tas vid nästa
// körning varje timme, och analysen begärs när läsningen är klar. Kortet läser kön (behovs, pågående omgång,
// läsdjup, hinder), den senaste rapporten (zeus_projektanalys) och om ett analysuppdrag redan väntar eller körs
// (agent_tasks med samma prefix som zeus_projektanalys_begar). Knappen är spärrad så länge en läsning eller en
// analys redan är beställd eller pågår. Kan läget inte läsas går knappen att använda och databasens egna
// spärrar gäller; spärrtexten visas utan prefix. Anropet går bara ut efter bekräftelsen.
const BL_AKTIVA=['pending','queued','claimed','running','waiting_approval'];
const BL_STATUS={vantar_svar:'väntar på ditt svar i beslutskön',godkand:'godkänd',justeras:'justeras',ersatt:'ersatt',inaktuell:'inaktuell'};
const BL_OBEKRAFTAT='Svaret kunde inte bekräftas. En ny baslinje kan ha beställts. Uppdatera och kontrollera läget före ett nytt försök.';
let blUpptagen=false,blMeddelande={pid:null,text:''};
const blArKo=(k,pid)=>!!k&&k.project_id===pid&&typeof k.behovs==='boolean'&&(k.pagaende_omgang===null||Number.isInteger(k.pagaende_omgang))
 &&Number.isInteger(k.omgang)&&(k.djup==='standard'||k.djup==='djup')&&uhText(k.hinder);
const blArAnalys=a=>!!a&&Number.isInteger(a.version)&&Number.isInteger(a.mall_version)&&typeof a.status==='string'&&typeof a.skapad_at==='string';

async function blLas(pid){
 const [ko,analys,uppdrag]=await Promise.all([
  las(async()=>{const d=await lasTabell(sb.from('zeus_projekt_underlag_ko').select('project_id,behovs,pagaende_omgang,omgang,djup,hinder').eq('project_id',pid).limit(1),'Läsningskön');if(!d.every(k=>blArKo(k,pid)))throw new Error('Läsningskön har oväntad form');return d[0]||null;}),
  las(async()=>{const d=await lasTabell(sb.from('zeus_projektanalys').select('version,mall_version,status,skapad_at').eq('project_id',pid).order('version',{ascending:false}).limit(1),'Baslinjerna');if(!d.every(blArAnalys))throw new Error('Baslinjerna har oväntad form');return d[0]||null;}),
  las(async()=>(await lasTabell(sb.from('agent_tasks').select('id,status').like('goal','[TEXTLÄGE] [PROJEKTANALYS '+pid+']%').in('status',BL_AKTIVA).limit(1),'Analysuppdragen')).length>0)
 ]);
 return {ko,analys,uppdrag};
}
// Varför knappen är spärrad, eller null när en ny baslinje kan beställas.
function blSparrad(b){
 const k=b.ko.data;
 if(!b.ko.fel&&!k)return 'Projektet följer inte baslinjen.';
 if(k&&k.pagaende_omgang!==null)return 'Zeus läser repot nu (omgång '+k.pagaende_omgang+').';
 if(k&&k.behovs)return 'En läsning är redan beställd och startar vid nästa körning (varje timme).';
 if(!b.uppdrag.fel&&b.uppdrag.data)return 'Analysen av den senaste läsningen pågår.';
 return null;
}
function blHtml(d){
 const b=d.baslinje,pid=d.pid;
 if(!b)return '';
 const k=b.ko.data,a=b.analys.data,sparr=blSparrad(b),m=blMeddelande.pid===pid?blMeddelande.text:'';
 let h='<section class="kort" id="blBaslinje"><h2>Baslinje</h2>';
 if(b.analys.fel)h+='<p role="alert">Baslinjerna kunde inte läsas. Senaste rapporten är okänd.</p>';
 else h+=a?'<p>Senaste baslinje: version <b>'+esc(String(a.version))+'</b> med mall v'+esc(String(a.mall_version))+', '+esc(BL_STATUS[a.status]||a.status)+' <span class="dampad">('+esc(tid(a.skapad_at))+')</span></p>':'<p class="dampad">Ingen baslinjerapport än.</p>';
 if(b.ko.fel)h+='<p role="alert">Läsningskön kunde inte läsas. Om en läsning redan är beställd är okänt; databasens spärrar gäller.</p>';
 else if(k)h+='<p class="dampad">Läsdjup: '+(k.djup==='djup'?'djup (alla textfiler)':'standard')+(k.omgang?' · senast lästa omgång '+k.omgang:'')+'</p>'+(k.hinder?'<p role="alert">Hinder: '+esc(k.hinder)+'</p>':'');
 if(b.uppdrag.fel)h+='<p class="dampad">Om en analys redan pågår kunde inte läsas.</p>';
 h+='<p><button type="button" data-bl-ny="'+esc(pid)+'"'+(sparr||blUpptagen?' disabled':'')+'>Starta ny baslinje</button>'+(sparr?' <span class="dampad">'+esc(sparr)+'</span>':'')+'</p>';
 return h+'<p class="dampad" role="status" id="blStatus">'+esc(m)+'</p></section>';
}
function blSatt(pid,text){blMeddelande={pid,text};const s=$('blStatus');if(s)s.textContent=text;}
function blFraga(k){
 return 'Starta en ny baslinje?\n\n'
  +'Zeus läser repot igen med samma läsdjup'+(k?' ('+(k.djup==='djup'?'djup':'standard')+')':'')+' och skriver en ny baslinjerapport med den aktiva mallen. '
  +'En djup läsning kostar ungefär 15 kr.\n\n'
  +'Läsningen startar vid nästa körning (varje timme). Rapporten kommer som en fråga i beslutskön.';
}
async function blNy(pid){
 if(!PF_UUID.test(String(pid))){blSatt(pid,'Projektet kunde inte identifieras.');return false;}
 if(blUpptagen)return false;
 const b=uhData&&uhData.pid===pid?uhData.baslinje:null;
 const sparr=b?blSparrad(b):null;
 if(sparr){blSatt(pid,sparr);return false;}
 if(!confirm(blFraga(b?.ko.data||null))){blSatt(pid,'Ingen ny baslinje beställdes.');return false;}
 blUpptagen=true;blSatt(pid,'Beställer en ny baslinje…');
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
  blSatt(pid,'En ny baslinje är beställd. Zeus läser repot vid nästa körning (varje timme).');
  toast('En ny baslinje är beställd.');
  return true;
 }finally{
  blUpptagen=false;
  if(aktuellRutt?.id==='projekt/underhuven'&&uhData?.pid===pid){if(ok)await vyProjektUnderhuven(pid);else uhRita();}
 }
}
document.addEventListener('click',e=>{const b=e.target?.closest?.('[data-bl-ny]');if(b&&!b.disabled)blNy(b.dataset.blNy);});
