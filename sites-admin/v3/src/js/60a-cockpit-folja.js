// Godkänd nodkarta 2026-11-07: kartor, centrum och kort använder samma arbetsbild.
let ckMotionChoice=null;
try{ckMotionChoice=localStorage.getItem('zeus.cockpit.rorelse');}catch{}
// Systemets rörelseval gäller tills ägaren uttryckligen väljer på eller av här.
function ckMotionEnabled(){return ckMotionChoice==='pa'||(ckMotionChoice!=='av'&&mcRorelse());}
function ckBild(d){return d.arbetsbild||ckArbetsbild(d);}
function ckBildUppdatera(d){
 const b=ckArbetsbild(d);
 if(ckInaktuellNu()){
  for(const t of b.tasks)if(t.active){t.active=false;t.state='unknown';t.stale=true;t.reason='Visar senast kända data';}
  b.activeCount=null;b.confirmedActiveCount=0;
  b.unknownCount=b.tasks.filter(t=>t.state==='unknown').length;
 }
 d.arbetsbild=b;return b;
}
function ckArbetsAntalText(d){
 const b=ckBild(d),n=b.confirmedActiveCount;
 return b.activeCount===null?(n?'Minst '+n+' uppdrag arbetar':'Arbete: okänt'):n?n+' uppdrag arbetar':b.unknownCount?'Ingen färsk arbetssignal':'Inget aktivt jobb';
}
function ckAktivaKorningar(d){
 return ckBild(d).tasks.filter(t=>t.active).map(t=>({...t,lev:t.provider,modell:t.model,via:t.role,task_id:t.taskId,project_id:t.projectId,startad_at:t.signalAt?new Date(t.signalAt).toISOString():null}));
}
function ckProjektNamn(d,id){
 if(!id)return 'Projekt ej kopplat';
 const p=d.projekt.find(p=>p.project_id===id);
 return p?(ckArSjalv(p,d.infra)?'Zeus egen utveckling':p.namn):'Projekt '+String(id).slice(0,8);
}
const CK_ARBETSLAGE={working:'Arbetar',unknown:'Signal saknas',waiting:'Behöver beslut',queued:'I kö',completed:'Körning avslutad',failed:'Fel',cancelled:'Avbrutet'};
function ckTaskLink(t){return t.projectId?'#projekt/'+encodeURIComponent(t.projectId)+'/arbetsrum':'#zeus';}
function ckArbetsKort(d,t){
 const f=t.provider?ckFarg(t.provider):'var(--du)',modell=t.model||'Modell ej rapporterad';
 const latest=t.latest||{},next=t.next||{};
 return '<button type="button" class="ck-work-card '+esc(t.state)+'" data-ck-nod="task:'+esc(t.id)+'" data-active="'+t.active+'" data-task-id="'+esc(t.taskId||t.id)+'" style="--work-color:'+f+'">'
  +'<span class="ck-work-head"><span class="ck-work-icon" aria-hidden="true">'+esc(({openai:'◎',anthropic:'A',gemini_aistudio:'✧',gemini_vertex_eu:'V',mistral:'M',moonshot:'K'})[t.provider]||'ϟ')+'</span><b title="Senast observerade modell för detta uppdrag">'+esc(modell)+'</b><span aria-hidden="true">↗</span></span>'
  +'<span class="ck-work-meta">'+esc([t.role,ckProjektNamn(d,t.projectId)].filter(Boolean).join(' · '))+'</span>'
  +'<span class="ck-work-status '+(t.state==='unknown'?'okand':t.state==='waiting'?'blockerad':'')+'">'+esc(CK_ARBETSLAGE[t.state]||t.status)+(t.signalAt?' · '+esc(ckSedanText(new Date(t.signalAt).toISOString())):'')+'</span>'
  +'<span class="ck-work-now"><b>Nu</b> '+esc(t.title||'Uppdrag utan beskrivning')+(t.reason?'<small>'+esc(t.reason)+'</small>':'')+'</span>'
  +'<span class="ck-work-last"><b>Senast</b> '+esc(latest.text||'Inget resultat rapporterat')+'</span>'
  +(t.repoWarning?'<span class="ck-work-last ck-work-repo" role="note"><b>Repo</b> '+esc(t.repoWarning.text)+'</span>':'')
  +'<span class="ck-work-next"><b>Härnäst</b> '+esc(next.text||'Ingen nästa uppgift registrerad')+(next.state==='planned'?'<small>Planerad · modell väljs vid start</small>':'')+'</span></button>';
}
function ckFoljArbetet(d,filter=null){
 const b=ckBild(d),tasks=filter?b.tasks.filter(filter):b.tasks;
 const current=tasks.filter(t=>!t.terminal),recent=tasks.filter(t=>t.terminal).slice(0,3);
 const rows=[...current,...recent];
 return '<section class="ck-follow" '+(filter?'':'data-ck-k="follow"')+'><div class="ck-paneltitel"><h2>Följ arbetet</h2><span>Nu → senast → härnäst</span></div>'
  +(b.unavailable.length||b.partial?'<p class="kalla-otillganglig" role="status">Arbetsbilden är ofullständig. '+esc(b.unavailable.join(' · '))+(b.partial?' Visar ett begränsat urval.':'')+'</p>':'')
  +'<div class="ck-work-grid">'+(rows.length?rows.map(t=>ckArbetsKort(d,t)).join(''):'<p class="dampad">'+(b.activeCount===null?'Uppdragen kunde inte läsas.':'Inga pågående uppdrag. Nästa registrerade uppgifter visas under Runt hörnet.')+'</p>')+'</div></section>';
}
function ckUppdragLada(d,id){
 const t=ckBild(d).tasks.find(t=>t.id===id);
 if(!t)return '<div class="lh"><h3>Uppdraget finns inte i aktuellt urval</h3><button type="button" data-ck-stang>Stäng ✕</button></div>';
 return '<div class="lh"><div><h3>'+esc(t.title)+'</h3><div class="roll">'+esc(ckProjektNamn(d,t.projectId))+'</div></div><button type="button" class="stang" data-ck-stang>Stäng ✕</button></div><div class="kropp">'
  +'<div class="ck-orderkort"><b>'+esc(CK_ARBETSLAGE[t.state]||t.status)+'</b><p>'+esc(t.model||'Modell ej rapporterad')+(t.provider?' · '+esc(ckLevNamn(t.provider)):'')+'</p>'
  +'<p>Rapporterad kostnad: '+(t.costSek==null?'okänd':esc(kr(t.costSek)))+(t.costSek!=null&&!t.terminal?' · hittills':'')+'</p>'
  +'<p>'+esc(t.reason||'')+'</p><p>Senaste signal: '+esc(t.signalAt?tid(new Date(t.signalAt).toISOString()):'saknas')+'</p></div>'
  +'<div class="cockpit-sektion">Senast gjort</div><p>'+esc(t.latest?.text||'Inget resultat rapporterat')+'</p>'
  +'<div class="cockpit-sektion">Härnäst</div><p>'+esc(t.next?.text||'Ingen nästa uppgift registrerad')+'</p>'
  +(t.next?.state==='planned'?'<p class="dampad">Planerad. Modell väljs vid start; ordningsföljden kan ändras av beroenden.</p>':'')
  +'<div class="cockpit-sektion">Spårbarhet</div><p class="dampad">Uppdrag '+esc(t.taskId||t.id)+'</p>'
  +'<p class="dampad">Körning avslutad är inte samma sak som verifierad eller driftsatt leverans.</p>'
  +'<a href="'+ckTaskLink(t)+'">Öppna arbetsrummet och bevis →</a></div>';
}
function ckKommandeLada(d){
 const b=ckBild(d),rows=b.upcoming||b.tasks.filter(t=>t.state==='queued');
 return '<div class="lh"><div><h3>Runt hörnet</h3><div class="roll">Registrerade uppgifter och beroenden</div></div><button type="button" class="stang" data-ck-stang>Stäng ✕</button></div><div class="kropp">'
  +(rows.length?rows.map(t=>'<div class="ck-orderkort"><b>'+esc(t.text||t.title||t.titel||'Planerat uppdrag')+'</b><p>'+esc(ckProjektNamn(d,t.projectId||t.project_id))+'</p><p>'+esc(t.next?.text||t.reason||'Planerad · startordning ej bekräftad')+'</p><p class="dampad">Modell väljs vid start</p></div>').join(''):'<p class="dampad">'+(b.unavailable.length?'Kommande arbete är okänt medan en källa saknas.':'Ingen kommande uppgift registrerad.')+'</p>')+'</div>';
}
// Visuell åldring utan nätanrop: ett enskilt uppdrag kan tappa sin signal mellan två läsningar.
let ckTickSignature='';
function ckArbetsTick(){
 if(!ckData||aktuellRutt?.id!=='cockpit'||document.hidden)return;
 const b=ckBildUppdatera(ckData),sig=JSON.stringify([ckInaktuellNu(),ckMotionEnabled(),b.tasks.map(t=>[t.id,t.active,t.state])]);
 if(sig===ckTickSignature)return;ckTickSignature=sig;ckLive.pagar=ckPagarIds(ckData);ckApplicera(ckData);
}
