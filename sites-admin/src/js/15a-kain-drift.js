// Owner-only Kain heartbeat panel. It augments Drift without introducing a
// second timer: the existing five-second refresh calls the wrapped loader.
const KAIN_HEALTH={online:'Online',stale:'Inaktuell',offline:'Offline'};
const KAIN_ALARMS={
 emergency_stop:'Nödstoppet är aktivt.',
 no_instances:'Ingen Kain-instans har rapporterat ännu.',
 no_online_instances:'Ingen Kain-instans är online.',
 stale_instances:'Minst en Kain-instans har en inaktuell puls.',
 offline_instances:'Minst en Kain-instans är offline.',
 unknown_cost:'Minst en Kain-reservation har okänd kostnad och är fortfarande bunden.'
};
let kainDriftData=null,kainDriftError='',kainDriftLoading=false,kainDriftRenderKey='';
function ensureKainDriftCard(){
 const found=$('card-kain-drift');if(found)return found;
 const anchor=$('card-driftstatus');if(!anchor||!anchor.parentElement)return null;
 const card=document.createElement('section');card.className='card';card.id='card-kain-drift';
 card.innerHTML='<div class="row" style="justify-content:space-between"><h2>Kain i molnet</h2><button id="kainDriftRefresh" type="button">Kontrollera igen</button></div><p class="muted">Central puls, redundans, kö och budgetreservationer. Okänd kostnad visas aldrig som noll.</p><p id="kainDriftMessage" role="status" aria-live="polite">Väntar på inloggning.</p><div id="kainDriftSummary" class="drift-badges"></div><div id="kainDriftAlarms"></div><div id="kainDriftTable"></div>';
 anchor.insertAdjacentElement('afterend',card);$('kainDriftRefresh').onclick=()=>loadKainDrift();return card;
}
function validKainDrift(d){
 if(!d||d.version!==1||!Number.isFinite(Date.parse(d.generated_at))||!d.thresholds||d.thresholds.online_s!==120||d.thresholds.offline_s!==600||!d.summary||!Array.isArray(d.alarms)||!Array.isArray(d.instances))return false;
 if(d.alarms.some(x=>!Object.hasOwn(KAIN_ALARMS,x)))return false;
 return d.instances.every(r=>r&&typeof r.instance==='string'&&Object.hasOwn(KAIN_HEALTH,r.health)&&Number.isInteger(r.age_s)&&r.age_s>=0&&!Object.hasOwn(r,'token_id'));
}
function renderKainDrift(){
 if(!ensureKainDriftCard())return;
 const renderKey=JSON.stringify({error:kainDriftError,initialLoading:kainDriftLoading&&!kainDriftData,summary:kainDriftData?.summary||null,alarms:kainDriftData?.alarms||null,instances:kainDriftData?.instances||null});
 if(renderKey===kainDriftRenderKey)return;kainDriftRenderKey=renderKey;
 $('kainDriftRefresh').disabled=kainDriftLoading;
 $('kainDriftMessage').textContent=kainDriftError||(kainDriftLoading?'Hämtar Kain-status…':kainDriftData?'Rapport genererad '+driftTime(kainDriftData.generated_at)+' (Stockholm).':'Väntar på inloggning.');
 $('kainDriftMessage').classList.toggle('drift-stale',!!kainDriftError);
 let html='';
 if(kainDriftData){const s=kainDriftData.summary,red=s.redundancy==='redundant'?'Redundant':s.redundancy==='single'?'En instans':'Ingen instans';
  html='<span class="drift-badge drift-'+(s.online?'ok':'fel')+'">Online: '+s.online+'</span><span class="drift-badge drift-'+(s.stale?'inaktuell':'ok')+'">Inaktuella: '+s.stale+'</span><span class="drift-badge drift-'+(s.offline?'fel':'ok')+'">Offline: '+s.offline+'</span><span class="drift-badge drift-'+(s.redundancy==='redundant'?'ok':s.redundancy==='single'?'inaktuell':'fel')+'">Redundans: '+red+'</span><span class="drift-badge drift-'+(s.unknown_cost_count?'fel':'ok')+'">Okänd kostnad: '+s.unknown_cost_count+' · '+Number(s.unknown_cost_reserved_sek).toLocaleString('sv-SE',{minimumFractionDigits:2,maximumFractionDigits:2})+' kr reserverat</span>';
 }
 $('kainDriftSummary').innerHTML=html;
 const alarms=kainDriftData?kainDriftData.alarms.map(x=>'<li>'+esc(KAIN_ALARMS[x])+'</li>').join(''):'';
 $('kainDriftAlarms').innerHTML=alarms?'<h3>Larm</h3><ul class="blockers">'+alarms+'</ul>':'<p>Inga aktiva Kain-larm.</p>';
 const rows=kainDriftData?kainDriftData.instances.map(r=>[esc(r.instance),'<span class="drift-badge drift-'+(r.health==='online'?'ok':r.health==='stale'?'inaktuell':'fel')+'">'+esc(KAIN_HEALTH[r.health])+'</span>',esc(driftTime(r.last_seen_at)),esc(r.last_action),r.active_job_id?'<code>'+esc(r.active_job_id)+'</code><div>'+esc(r.active_job_status||'okänd')+'</div>':'Inget aktivt jobb']):[];
 $('kainDriftTable').innerHTML=rows.length?thinTable(['Instans','Läge','Senaste puls','Signal','Aktivt jobb'],rows):'<p class="muted">Ingen registrerad instanspuls.</p>';
}
async function loadKainDrift(){
 if(kainDriftLoading||!bootedUserId)return;
 kainDriftLoading=true;renderKainDrift();
 try{const {data,error}=await sb.rpc('zeus_kain_driftstatus');if(error||!validKainDrift(data))throw new Error();kainDriftData=data;kainDriftError='';}
 catch{kainDriftError='Kain-status kunde inte verifieras. Föregående data kan vara inaktuella; inget visas som friskt utan färsk puls.';}
 finally{kainDriftLoading=false;renderKainDrift();}
}
const loadDriftStatusUtanKain=loadDriftStatus;
loadDriftStatus=async function(){await Promise.all([loadDriftStatusUtanKain(),loadKainDrift()]);};
ensureKainDriftCard();renderKainDrift();
