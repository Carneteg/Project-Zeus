// ---------- Uppdrag (design v2) ----------
// Tobias 2026-10-22: Uppdragsvyn i samma stil som projektsidan och översikten. Fyra nyckeltal som också
// filtrerar listan, uppdragen som rader, beställningarna under och förslagsformuläret hopfällt under
// "Lämna ett nytt förslag". Bara visning: samma läsning av agent_tasks som förut och inga nya skrivningar.
const D2U_TAL=[['active','Pågår',t=>['pending','claimed','running'].includes(t.status),'I kö eller körs nu'],
 ['waiting_approval','Väntar ditt beslut',t=>t.status==='waiting_approval','Godkänn eller neka'],
 ['completed','Klara',t=>t.status==='completed','Bland de 50 senaste'],
 ['failed','Misslyckade',t=>t.status==='failed','Felet står i raden']];
function d2UppdragTal(){
 const el=$('d2uTal');if(!el)return;
 const rader=Array.isArray(taskRader)?taskRader:null,valt=$('taskFilter')?.value||'all';
 const html=D2U_TAL.map(([v,namn,f,hint])=>{const n=rader?rader.filter(f).length:null;
  return '<button type="button" class="d2u-tal-knapp'+(valt===v?' vald':'')+(v==='failed'&&n?' fel':v==='waiting_approval'&&n?' beslut':'')+'" data-d2u-filter="'+v+'" aria-pressed="'+(valt===v)+'"><span>'+esc(namn)+'</span><strong>'+(n==null?'–':n)+'</strong><small>'+esc(hint)+'</small></button>';}).join('');
 if(el.dataset.ritad!==html){el.innerHTML=html;el.dataset.ritad=html;}
}
function d2UppdragOppnaForslag(){const d=$('d2uForslag');if(!d)return;d.open=true;d.scrollIntoView?.({block:'start'});setTimeout(()=>$('proposalTitle')?.focus(),50);}
function d2UppdragOrdna(){
 const vy=$('view-tasks');if(!vy||vy.dataset.d2Ordnad)return;
 const forslag=$('card-command'),live=$('card-live'),leverans=$('card-delivery'),lista=$('card-tasks');
 if(!forslag||!live||!leverans||!lista)return;
 vy.dataset.d2Ordnad='1';
 const topp=document.createElement('section');topp.className='d2u-topp';topp.setAttribute('aria-label','Uppdragen i siffror');
 topp.innerHTML='<div class="d2o-rubrik"><h3>Läget</h3><button type="button" class="primary" id="d2uNytt">Nytt förslag</button></div><div class="d2u-tal" id="d2uTal"></div>';
 const mer=document.createElement('details');mer.className='d2p-merbox d2u-forslag';mer.id='d2uForslag';mer.innerHTML='<summary>Lämna ett nytt förslag</summary>';
 lista.classList.add('d2u-lista');
 vy.append(topp,live,lista,leverans,mer);mer.append(forslag);
 // Ett påbörjat förslag (text eller rådets svar) ska inte gömmas bakom den hopfällda rutan.
 if($('proposalTitle')?.value||$('goal')?.value||$('proposalCouncils')?.textContent.trim())mer.open=true;
 d2UppdragTal();
}
document.addEventListener('click',e=>{
 const t=e.target;if(!t?.closest)return;
 if(t.closest('#d2uNytt')){d2UppdragOppnaForslag();return;}
 const k=t.closest('[data-d2u-filter]');if(!k)return;
 const sel=$('taskFilter');if(!sel)return;
 sel.value=sel.value===k.dataset.d2uFilter?'all':k.dataset.d2uFilter;loadTasks();
});
// Uppdragen som rader i samma stil som körningarna på projektsidan. Knapparna och detaljerna behåller
// sina data-attribut, så loadTasks kopplar Följ arbetet och Avbryt som förut.
renderTaskCards=function(tasks,expanded=new Set()){
 if(!tasks.length)return '<p class="d2p-tom">Inga uppdrag matchar filtret eller sökningen.</p>';
 return '<ul class="d2p-korningar d2u-rader">'+tasks.map(t=>{
  const avbrytbar=['pending','claimed','running','waiting_approval'].includes(t.status),fel=t.status==='failed';
  const text=fel?'Misslyckades'+(t.i_felko?', ligger i felkön under Drift':'')+'. Felet finns under Tekniska detaljer.':String(t.result||(avbrytbar?'Arbete återstår.':'Inget resultat registrerat.'));
  const tecken=Array.from(text),kort=tecken.length>160?tecken.slice(0,159).join('')+'…':text;
  const chip={klar:'klar',blockerad:'fel',kors:'pagar',koad:'pagar',vantar_dig:'beslut'}[TASK_LAGE[t.status]]||'';
  return '<li class="task-card" data-task-status="'+esc(t.status)+'"><div><b>'+esc(taskTitle(t))+'</b><small>'+esc(taskDatum(t.created_at))+' · '+esc(taskSek(t.cost_sek))+'</small><p class="d2u-text">'+esc(kort)+'</p>'
   +'<details data-task-id="'+esc(t.id)+'"'+(expanded.has(String(t.id))?' open':'')+'><summary>Tekniska detaljer</summary><dl class="ux-teknik"><dt>Uppdrags-id</dt><dd><code>'+esc(t.id)+'</code></dd><dt>Instruktion till agenten</dt><dd class="full-text">'+esc(t.goal)+'</dd><dt>'+(fel?'Fel':'Resultat')+'</dt><dd class="full-text">'+esc(t.result||t.error||'–')+'</dd></dl></details></div>'
   +'<div class="d2u-hoger"><span class="d2p-chip '+chip+'">'+esc(taskStatusLabel(t.status))+'</span><div class="task-actions"><button data-detail="'+esc(t.id)+'" data-goal="'+esc(t.goal)+'">Följ arbetet</button>'+(avbrytbar?'<button data-cancel="'+esc(t.id)+'" class="danger">Avbryt</button>':'')+'</div></div></li>';
 }).join('')+'</ul>';
};
const _d2uLoadTasks=loadTasks;
loadTasks=async function(){const r=await _d2uLoadTasks.apply(this,arguments);d2UppdragOrdna();d2UppdragTal();return r;};
// 11-styrelsemote.js band knapparna till den ursprungliga funktionen; bind om så att nyckeltalen följer med.
$('refresh').onclick=()=>loadTasks();$('taskFilter').onchange=()=>loadTasks();
d2UppdragOrdna();
// ---------- End uppdrag ----------
