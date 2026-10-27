// 143: ägaren lägger till ett avgränsat krav i ett pågående projekt utan att
// skriva om tidigare krav. Databasen äger version, idempotens, mandat och budget.
RPC_SCHEMAS['zeus_projekt_lagg_till.args.schema']=@contract("rpc/zeus_projekt_lagg_till.args.schema.json");
RPC_SCHEMAS['zeus_projekt_lagg_till.response.schema']=@contract("rpc/zeus_projekt_lagg_till.response.schema.json");

let projektTillaggBusy=false,projektTillaggUtkast={};
const PROJEKT_TILLAGG_STATUS={mottagen:'Mottaget',inplanerad:'Inplanerat',byggs:'Pågår',verifierad:'Verifierat klart',hinder:'Hinder',ersatt:'Ersatt'};
const PROJEKT_TILLAGG_VANTAR={aktivt_uppdrag:'Pågående delsteg avslutas först',nodstopp:'Zeus är stoppad',mandat:'Nytt mandat krävs',kvot:'Körkvoten är nådd',budget:'Budgeten räcker inte',schema:'Väntar på nästa säkra körning'};

function projektTillaggRader(pid){
  const d=typeof thinData==='object'&&thinData?thinData.zeus_projekt_tillagg_status:null;
  if(!d||d.error)return undefined;
  return d.rows.filter(r=>r.project_id===pid).sort((a,b)=>new Date(b.uppdaterad_at||b.mottagen_at||0)-new Date(a.uppdaterad_at||a.mottagen_at||0));
}
function projektTillaggBas(pid){
  const d=typeof thinData==='object'&&thinData?thinData.zeus_projekt_forlopp:null;
  if(!d||d.error)return undefined;
  const r=d.rows.find(row=>row.project_id===pid);
  const bas=r?r.kravversion??0:undefined,u=projektTillaggUtkast[pid];
  if(u?.konflikt_bas_version!==undefined){
    if(bas===u.konflikt_bas_version)return undefined;
    if(bas!==undefined)delete u.konflikt_bas_version;
  }
  return bas;
}
function projektTillaggStatusHtml(r){
  const vant=r.vantar_pa_forklaring||PROJEKT_TILLAGG_VANTAR[r.vantar_pa]||r.hinder||'';
  const leverans=r.url&&/^https:\/\//i.test(r.url)?' · <a href="'+esc(r.url)+'" target="_blank" rel="noopener">Öppna leverans</a>':'';
  return '<li><div class="pj-rad"><b>'+esc(r.text)+'</b><span class="pj-chip">'+esc(PROJEKT_TILLAGG_STATUS[r.status]||r.status)+'</span></div>'
    +'<p class="muted">Kravversion '+esc(r.kravversion)+' · mottaget '+esc(new Date(r.mottagen_at).toLocaleString('sv-SE'))+(vant?' · '+esc(vant):'')+leverans+'</p></li>';
}
function projektTillaggHtml(pid,rader,bas,u={}){
  if(rader===undefined||bas===undefined)return '<h4>Lägg till i projektet</h4><p class="muted">Tillägg och aktuell kravversion kunde inte hämtas. Inget skickas medan läget är okänt.</p>';
  const text=esc(u.text||''),disabled=projektTillaggBusy?' disabled':'';
  return '<h4>Lägg till i projektet</h4><p class="muted">Beskriv bara det som ska tillkomma. Zeus sparar det som en ny kravversion och tar upp det vid nästa säkra steg inom befintligt mandat och budget.</p>'
    +'<label>Nytt tillägg <textarea id="projektTillaggText" rows="4" minlength="10" maxlength="1000" placeholder="Exempel: Lägg till e-postprenumerationer och en sida för sponsorer"'+disabled+'>'+text+'</textarea></label>'
    +'<div class="pj-rad"><span class="muted">Utgår från kravversion '+esc(bas)+'. Inget bygge direktstartas.</span><button type="button" class="primary" data-projekt-tillagg-skicka="'+esc(pid)+'"'+disabled+'>Skicka till Zeus</button></div>'
    +'<p id="projektTillaggMessage" role="status" aria-live="polite"></p>'
    +'<h5>Tidigare tillägg</h5>'+(rader.length?'<ol class="pj-lista">'+rader.map(projektTillaggStatusHtml).join('')+'</ol>':'<p class="muted">Inga tillägg har skickats ännu.</p>');
}
function projektTillaggSparaUtkast(pid){
  if(!pid)return;
  const el=$('projektTillaggText'),u=projektTillaggUtkast[pid]||(projektTillaggUtkast[pid]={});
  const text=el?el.value:u.text||'';
  if(String(text).trim()!==String(u.text||'').trim()){delete u.request_id;delete u.bas_version;}
  u.text=text;
}
function projektTillaggHarUtkast(){return Object.values(projektTillaggUtkast).some(u=>String(u?.text||'').trim());}
function projektTillaggArgs(pid){
  projektTillaggSparaUtkast(pid);
  const u=projektTillaggUtkast[pid]||(projektTillaggUtkast[pid]={});
  if(!u.request_id)u.request_id=crypto.randomUUID();
  if(u.bas_version===undefined)u.bas_version=projektTillaggBas(pid);
  return {p_projekt:pid,p_text:String(u.text||'').trim(),p_request_id:u.request_id,p_bas_version:u.bas_version};
}
function projektTillaggUtkastSamma(u,args){return !!u&&String(u.text||'').trim()===args.p_text&&u.request_id===args.p_request_id&&u.bas_version===args.p_bas_version;}
function renderProjektTillagg(pid){
  const detail=$('projektVy');if(!detail||!pid)return;
  let box=$('projektTillagg');if(!box){box=document.createElement('section');box.id='projektTillagg';box.className='project-forlopp';(detail.querySelector?.('.project-v2-main')||detail).append(box);}
  const rader=projektTillaggRader(pid),bas=projektTillaggBas(pid),u=projektTillaggUtkast[pid]||(projektTillaggUtkast[pid]={});
  const sig=JSON.stringify([pid,rader===undefined?'okänt':rader,bas===undefined?'okänt':bas,projektTillaggBusy]);
  if(box.dataset.sig===sig)return;
  box.dataset.sig=sig;box.dataset.pid=pid;box.innerHTML=projektTillaggHtml(pid,rader,bas,u);
  if(!box.dataset.ready){box.dataset.ready='true';
    box.addEventListener('click',e=>{const b=e.target.closest('[data-projekt-tillagg-skicka]');if(b)projektTillaggSkicka(b.dataset.projektTillaggSkicka);});
    box.addEventListener('input',()=>projektTillaggSparaUtkast(box.dataset.pid));
  }
}
function resetProjektTillagg(){projektTillaggBusy=false;projektTillaggUtkast={};$('projektTillagg')?.remove();}
async function projektTillaggSkicka(pid){
  if(projektTillaggBusy||!KEY_UUID.test(pid)||!sb)return;
  const args=projektTillaggArgs(pid),schema=RPC_SCHEMAS['zeus_projekt_lagg_till.args.schema'];
  if(!schemaCheck(schema,args)){
    const m=$('projektTillaggMessage');if(m)m.textContent='Skriv ett tillägg på 10–1000 tecken.';return;
  }
  const generation=thinGeneration,client=sb;
  projektTillaggBusy=true;const m=$('projektTillaggMessage');if(m)m.textContent='Skickar tillägget…';
  let r;
  try{r=await client.rpc('zeus_projekt_lagg_till',args);}catch(err){r={error:err};}
  if(generation!==thinGeneration||client!==sb){if(generation===thinGeneration)projektTillaggBusy=false;return;}
  projektTillaggBusy=false;
  const visas=$('projektTillagg')?.dataset.pid===pid;
  let sparad=false,konflikt=false;
  try{
    if(r?.error)throw r.error;
    const svar=r?.data;
    if(!schemaCheck(RPC_SCHEMAS['zeus_projekt_lagg_till.response.schema'],svar)||svar.project_id!==pid||svar.request_id!==args.p_request_id||svar.bas_version!==args.p_bas_version)throw Error('Svaret kunde inte bekräftas.');
    if(projektTillaggUtkastSamma(projektTillaggUtkast[pid],args)){
      delete projektTillaggUtkast[pid];
      const falt=$('projektTillaggText');if(visas&&falt)falt.value='';
    }
    sparad=true;
    thinMessage(svar.ny?'Tillägget är mottaget som kravversion '+svar.kravversion+'.':'Samma tillägg var redan mottaget som kravversion '+svar.kravversion+'.');
  }catch(err){
    const text=String(err?.message||'').replace(/^.*(?:zeus_spärr|zeus_konflikt):\s*/,'')||'Tillägget kunde inte bekräftas.';
    const u=projektTillaggUtkast[pid];
    if(/kraven har ändrats|inaktuell|senaste version/i.test(text)&&u&&u.request_id===args.p_request_id&&String(u.text||'').trim()===args.p_text){
      delete u.bas_version;u.konflikt_bas_version=args.p_bas_version;konflikt=true;
    }
    const status=$('projektTillaggMessage');
    if(visas&&status)status.textContent=text;else thinMessage('Tillägget för det tidigare projektet kunde inte bekräftas: '+text);
  }
  if(sparad)await loadThin(true);
  if(konflikt){
    const aktuell=()=>generation===thinGeneration&&client===sb&&typeof aktivtProjekt==='function'&&aktivtProjekt()===pid;
    if(aktuell()){
      thinMessage('Projektkraven ändrades. Zeus uppdaterar basversionen; ditt utkast finns kvar.');
      renderProjektTillagg(pid);
    }
    try{await loadThin(true);}finally{if(aktuell())renderProjektTillagg(pid);}
  }
}
