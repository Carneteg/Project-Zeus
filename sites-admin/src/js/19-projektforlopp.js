// 133: förlopp, budget och estimat per projekt i projektdetaljen (Tobias 2026-10-19: följa vad som
// byggts och vad som är kvar, se gränssnittet, höja budgeten eller minska scope när pengarna inte räcker).
RPC_SCHEMAS['zeus_projekt_hoj_budget.args.schema']=@contract("rpc/zeus_projekt_hoj_budget.args.schema.json");
RPC_SCHEMAS['zeus_projekt_hoj_budget.response.schema']=@contract("rpc/zeus_projekt_hoj_budget.response.schema.json");
RPC_SCHEMAS['zeus_projekt_satt_scope.args.schema']=@contract("rpc/zeus_projekt_satt_scope.args.schema.json");
RPC_SCHEMAS['zeus_projekt_satt_scope.response.schema']=@contract("rpc/zeus_projekt_satt_scope.response.schema.json");
let forloppBusy=false,forloppVy='dator',forloppUtkast={};
function forloppRad(pid){const d=typeof thinData==='object'&&thinData?thinData.zeus_projekt_forlopp:null;return d&&!d.error?d.rows.find(r=>r.project_id===pid)||null:undefined;}
function forloppKr(v){return v===null||v===undefined||!Number.isFinite(Number(v))?'—':Number(v).toLocaleString('sv-SE',{maximumFractionDigits:2})+' kr';}
// Tobias 2026-10-19: ett misslyckat bygge får inte visas som "Väntar på första bygget". Skilj datorns
// saknade konfiguration från molnbygget, som inte är driftsatt så länge cloud_runtime.SPLIT_BUILD_READY är False.
const MOLNBYGGE_DRIFTSATT=true;
function projektByggLage(r){
 if(!r||r.bygg_status==='klar'||Number(r.pagaende)>0||Number(r.bygg_klara)>0||!(Number(r.bygg_misslyckade)>0))return null;
 const fel=String(r.senaste_fel||''),pc=/ZEUS_PRODUKTER_REPO/.test(fel);
 return {etikett:'Bygget misslyckades',pc,
  orsak:pc?'Datorns köragent saknar inställningen ZEUS_PRODUKTER_REPO, alltså vilket repo projekten byggs i. Inget modellanrop gjordes.'
   :fel?'Senaste fel: '+fel:'Felorsaken finns inte i förloppet; se felkön under Drift.',
  moln:MOLNBYGGE_DRIFTSATT?'':'Molnbygget kan inte ta över: det är inte driftsatt än och slås på först när kedjan är granskad och testad.',
  nasta:'Ingen körning pågår, och det misslyckade uppdraget startas inte om. Schemat skapar ett nytt bygguppdrag nästa morgon (07:15 UTC) om budgeten räcker, och det misslyckas på samma sätt tills en exekverare kan bygga.'};
}
function projektByggLageHtml(l){return l?`<div class="notice warn" role="alert"><strong>${esc(l.etikett)}.</strong> ${esc(l.orsak)}${l.moln?'<br>'+esc(l.moln):''}<br><small>${esc(l.nasta)}</small></div>`:'';}
function projektInfraRad(pid){const d=typeof thinData==='object'&&thinData?thinData.zeus_projekt_infrastruktur:null;return d&&!d.error?d.rows.find(x=>x.project_id===pid)||null:undefined;}
function projektInfraStale(r,nu=Date.now()){const alder=nu-Date.parse(r&&(r.checked_at||r.created_at));return !!r&&r.status!=='klar'&&Number.isFinite(alder)&&alder>2*60*60*1000;}
function projektInfraHtml(pid){
 const r=projektInfraRad(pid);
 if(r===undefined)return '<div class="notice warn" role="status"><strong>Byggplatsens status kunde inte hämtas.</strong> Det är okänt om GitHub och Vercel är redo. Kontrollera anslutningen och uppdatera sidan.</div>';
 if(r===null)return '<div class="notice warn" role="status"><strong>Byggplats saknas i förberedelsekön.</strong> Ett godkänt projekt med publiceringsmandat ska automatiskt få en byggplats. Förberedelseflödet behöver kontrolleras.</div>';
 const titel={vantar:'Byggplatsen väntar på automatisk förberedelse',forbereder:'Förbereder GitHub och Vercel',klar:'Byggplatsen är förberedd',blockerad:'Byggplatsen är blockerad'}[r.status]||'Byggplatsens status är okänd';
 const repo=r.repo==='Carneteg/zeus-produkter'?`<a href="https://github.com/Carneteg/zeus-produkter/tree/main/${encodeURIComponent(r.slug)}" target="_blank" rel="noopener noreferrer">GitHub · ${esc(r.slug)}/</a>`:esc(r.repo||'Repo saknas');
 const plats=`<p>${repo}${r.vercel_project?' · Vercel: '+esc(r.vercel_project):' · Vercel förbereds'}</p>`;
 const stale=projektInfraStale(r);
 const hinder=r.status==='blockerad'?`<p><strong>${esc(r.service||'Systemet')}:</strong> ${esc(r.hinder||'Kontrollen behöver göras om.')}${r.http_status?' (HTTP '+esc(r.http_status)+')':''}</p>`:'';
 const nasta=r.status==='klar'?`<p>Repo, isolerad byggmapp och Vercel-mål är kontrollerade. Detta är inte ett färdigt bygge.${MOLNBYGGE_DRIFTSATT?'':' Molnbyggaren är ännu inte aktiverad; projektet väntar på den granskade byggkedjan.'}</p>`:`<p>Förberedelsen körs automatiskt på nästa schemalagda kontroll (normalt varje timme).${r.retry_at?' Tidigaste nya försök: '+esc(new Date(r.retry_at).toLocaleString('sv-SE'))+'.':''} Inget modellanrop behövs för att ordna byggplatsen.</p>`;
 return `<div class="notice ${r.status==='klar'?'':'warn'}" role="${r.status==='blockerad'||stale?'alert':'status'}"><strong>${esc(titel)}.</strong>${plats}${hinder}${nasta}${stale?'<p><strong>Automatiken verkar ha stannat.</strong> Ingen aktuell kontroll har kvitterats. Kontrollera workflowet ”Zeus approved project infrastructure” i GitHub Actions, dess behörigheter, miljögodkännande och kvarvarande körkvot.</p>':''}</div>`;
}
function projektByggHistorik(r){const i=projektInfraRad(r.project_id),l=projektByggLage(r);return i&&l?`<details><summary>Senaste misslyckade byggförsöket</summary><p>${esc(r.senaste_fel||l.orsak)}</p><p>Förutsättningarna ovan visar nuläget. Det gamla felet är historik och startar inte om ett uppdrag.</p></details>`:projektByggLageHtml(l);}
function forloppNyBudget(budget,belopp){const b=Number(belopp);return Number.isFinite(b)&&b>=1&&b<=5000?`Ny byggbudget blir <strong>${forloppKr(budget+b)}</strong>.`:'';}
function forloppHtml(r,u={}){
 if(r===undefined)return '<h4>Förlopp och budget</h4><p class="muted">Förloppet kunde inte hämtas. Det är okänt, inte tomt.</p>';
 if(r===null)return '<h4>Förlopp och budget</h4><p class="muted">Inget förlopp ännu.</p>';
 const spent=Number(r.forbrukat_bygge_sek||0),budget=Number(r.budget_bygge_sek||0),pct=budget>0?Math.min(100,Math.round(spent/budget*100)):0;
 const kvar=(r.kvar||[]).map(k=>`<li><label><input type="checkbox" data-scope-komponent value="${esc(k.namn||'')}"> <span><strong>${esc(k.namn||'Namnlös komponent')}</strong> <span class="forlopp-pill forlopp-${k.status==='saknas'?'saknas':'delvis'}">${k.status==='saknas'?'saknas':'delvis'}</span>${k.atgard?'<small>'+esc(k.atgard)+'</small>':''}</span></label></li>`).join('');
 const utanfor=(r.utanfor_scope||[]).map(n=>`<li>${esc(n)}</li>`).join('');
 const atgard=r.kraver_atgard?`<div class="notice warn" role="alert"><strong>Kräver åtgärd:</strong> ${esc(r.kraver_atgard)} Välj att höja budgeten eller minska scope nedan, annars pausas bygget.${r.senaste_fel?`<br><small>Senaste fel: ${esc(r.senaste_fel)}</small>`:''}</div>`:'';
 const estimat=r.bygg_status==='klar'?'Bygget är klart.':`Trolig total: <strong>${forloppKr(r.trolig_total_sek)}</strong> (ungefär ${esc(r.uppdrag_kvar_uppskattning)} bygguppdrag kvar à ${forloppKr(r.kostnad_per_uppdrag_uppskattning)}). Uppskattning från systemkartan och snittkostnaden hittills.`;
 const url=r.url&&r.url.startsWith('https://')?r.url:null;
 return `<h4>Förlopp och budget</h4>${projektInfraHtml(r.project_id)}${projektByggHistorik(r)}${atgard}
 <p>Byggt: ${esc(r.bygg_klara)} klara, ${esc(r.bygg_misslyckade)} misslyckade${r.pagaende?`, ${esc(r.pagaende)} pågår`:''}. Systemkartan: ${esc(r.komponenter_finns)} finns, ${esc(r.komponenter_delvis)} delvis, ${esc(r.komponenter_saknas)} saknas.</p>
 <p>Förbrukat ${forloppKr(spent)} av ${forloppKr(budget)}${Number(r.hojningar_sek)>0?` (varav höjningar ${forloppKr(r.hojningar_sek)})`:''} · kvar ${forloppKr(r.budget_kvar_sek)}</p>
 <div class="meter" role="meter" aria-label="Förbrukad byggbudget" aria-valuemin="0" aria-valuemax="100" aria-valuenow="${pct}"><span style="width:${pct}%"></span></div>
 <p>${estimat}</p>
 <details class="forlopp-panel" data-forlopp-del="hoj"${u.hoj??r.kraver_atgard?' open':''}><summary>Höj budgeten</summary><p class="muted">Läggs till som ett eget beslut; mandatet ändras inte. Högst 5 000 kr åt gången.</p>
  <div class="forlopp-snabb" role="group" aria-label="Snabbval för belopp">${[50,100,250,500].map(v=>`<button type="button" data-forlopp-snabb="${v}" aria-pressed="${String(u.belopp)===String(v)}">+${v} kr</button>`).join('')}</div>
  <label for="forloppBelopp">Belopp</label><span class="forlopp-kr"><input id="forloppBelopp" type="number" min="1" max="5000" step="1" inputmode="numeric" placeholder="0" value="${esc(u.belopp??'')}"><span aria-hidden="true">kr</span></span>
  <label for="forloppMotivering">Varför</label><input id="forloppMotivering" type="text" maxlength="500" placeholder="Till exempel: bygg klart betalningen" value="${esc(u.motivering??'')}">
  <p class="forlopp-ny" id="forloppNyBudget" aria-live="polite">${forloppNyBudget(budget,u.belopp)}</p>
  <button type="button" class="primary" data-forlopp-hoj="${esc(r.project_id)}">Höj budgeten</button></details>
 <details class="forlopp-panel" data-forlopp-del="scope"${u.scope_open??r.kraver_atgard?' open':''}><summary>Minska scope</summary><p class="muted">Bocka för det som inte ska byggas nu. Agenten läser ditt scope vid nästa uppdrag, och estimatet räknar inte med det.</p>
  ${kvar?`<ul class="plain">${kvar}</ul>`:'<p class="muted">Systemkartan har inget som saknas eller är delvis klart.</p>'}
  ${utanfor?`<p>Utanför scope nu:</p><ul>${utanfor}</ul>`:''}
  <label>Instruktion till agenten <textarea id="forloppInstruktion" maxlength="1000" rows="2" placeholder="Till exempel: bara landningssidan och betalningen">${esc(u.instruktion??r.scope_instruktion??'')}</textarea></label>
  <button type="button" class="primary" data-forlopp-scope="${esc(r.project_id)}">Spara scope</button></details>
 <h4>Förhandsvisning</h4>${url?`<p><button type="button" data-forlopp-vy="dator" aria-pressed="${forloppVy==='dator'}">Dator</button> <button type="button" data-forlopp-vy="mobil" aria-pressed="${forloppVy==='mobil'}">Mobil</button> <a href="${esc(url)}" target="_blank" rel="noopener noreferrer">Öppna i ny flik</a></p><iframe class="project-preview" title="Förhandsvisning av ${esc(r.projekt)}" src="${esc(url)}" loading="lazy" sandbox="allow-scripts allow-same-origin allow-forms" referrerpolicy="no-referrer" style="width:${forloppVy==='mobil'?'390px':'100%'};max-width:100%;height:520px;border:1px solid var(--border,#ccc);border-radius:8px"></iframe>`:'<p class="muted">Ingen publicerad adress ännu. Förhandsvisningen visas efter första lyckade bygget.</p>'}
 <p id="forloppMessage" role="status" aria-live="polite"></p>`;
}
function renderProjektForlopp(pid){
 const detail=$('projectDriftDetail');if(!detail||!pid)return;
 let box=$('projektForlopp');if(!box){box=document.createElement('section');box.id='projektForlopp';box.className='project-forlopp';detail.append(box);}
 const r=forloppRad(pid),u=forloppUtkast[pid]||(forloppUtkast[pid]={});
 // Rita bara om när förloppet ändras, så att inmatning, fokus och förhandsvisning finns kvar vid uppdateringar.
 const sig=JSON.stringify([pid,r,projektInfraRad(pid),projektInfraStale(projektInfraRad(pid)),forloppVy]);if(box.dataset.sig===sig)return;box.dataset.sig=sig;
 const a=document.activeElement,fokus=a&&box.contains(a)&&a.id?a.id:null;
 box.innerHTML=forloppHtml(r,u);
 const scope=u.scope||(r&&r.utanfor_scope)||[];box.querySelectorAll('[data-scope-komponent]').forEach(c=>{c.checked=scope.includes(c.value);});
 if(fokus)$(fokus)?.focus();
 if(!box.dataset.ready){box.dataset.ready='true';
  box.addEventListener('click',e=>{
   const hoj=e.target.closest('[data-forlopp-hoj]');if(hoj)return forloppHoj(hoj.dataset.forloppHoj);
   const sc=e.target.closest('[data-forlopp-scope]');if(sc)return forloppScope(sc.dataset.forloppScope);
   const snabb=e.target.closest('[data-forlopp-snabb]');if(snabb){const f=$('forloppBelopp');f.value=snabb.dataset.forloppSnabb;forloppSparaUtkast(pid,box);f.focus();return;}
   const vy=e.target.closest('[data-forlopp-vy]');if(vy){forloppVy=vy.dataset.forloppVy;renderProjektForlopp(pid);}
  });
  box.addEventListener('input',()=>forloppSparaUtkast(pid,box));
  box.addEventListener('change',()=>forloppSparaUtkast(pid,box));
  box.addEventListener('toggle',()=>forloppSparaUtkast(pid,box),true);
 }
}
function forloppSparaUtkast(pid,box){
 const u=forloppUtkast[pid]||(forloppUtkast[pid]={});
 u.belopp=$('forloppBelopp')?.value??'';u.motivering=$('forloppMotivering')?.value??'';u.instruktion=$('forloppInstruktion')?.value??'';
 u.scope=[...box.querySelectorAll('[data-scope-komponent]:checked')].map(c=>c.value);
 u.hoj=box.querySelector('[data-forlopp-del="hoj"]')?.open;u.scope_open=box.querySelector('[data-forlopp-del="scope"]')?.open;
 const r=forloppRad(pid),ny=$('forloppNyBudget');if(ny&&r)ny.innerHTML=forloppNyBudget(Number(r.budget_bygge_sek||0),u.belopp);
 box.querySelectorAll('[data-forlopp-snabb]').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.forloppSnabb===String(u.belopp))));
}
function forloppFel(err){return String(err?.message||'').replace(/^.*zeus_spärr:\s*/,'')||'Åtgärden kunde inte bekräftas.';}
async function forloppHoj(pid){
 if(forloppBusy||!KEY_UUID.test(pid))return;
 const args={p_projekt:pid,p_belopp_sek:Number($('forloppBelopp')?.value),p_motivering:String($('forloppMotivering')?.value||'').trim()};
 if(!schemaCheck(RPC_SCHEMAS['zeus_projekt_hoj_budget.args.schema'],args)){$('forloppMessage').textContent='Ange 1–5000 kr och skriv varför (minst 3 tecken).';return;}
 if(!confirm(`Höj byggbudgeten med ${args.p_belopp_sek} kr?`))return;
 forloppBusy=true;$('forloppMessage').textContent='Höjer budgeten…';
 try{const r=await sb.rpc("zeus_projekt_hoj_budget",{p_projekt:args.p_projekt,p_belopp_sek:args.p_belopp_sek,p_motivering:args.p_motivering});
  if(r.error)throw r.error;if(!schemaCheck(RPC_SCHEMAS['zeus_projekt_hoj_budget.response.schema'],r.data)||r.data.project_id!==pid)throw Error('Svaret kunde inte bekräftas.');
  delete forloppUtkast[pid];thinMessage(`Byggbudgeten är nu ${forloppKr(r.data.budget_bygge_sek)}.`);forloppBusy=false;await loadThin(true);}
 catch(err){forloppBusy=false;$('forloppMessage').textContent=forloppFel(err);}
}
async function forloppScope(pid){
 if(forloppBusy||!KEY_UUID.test(pid))return;
 const utanfor=[...document.querySelectorAll('#projektForlopp [data-scope-komponent]:checked')].map(c=>c.value).filter(Boolean);
 const instr=String($('forloppInstruktion')?.value||'').trim();
 const args={p_projekt:pid,p_utanfor_scope:utanfor,p_instruktion:instr||null};
 if(!schemaCheck(RPC_SCHEMAS['zeus_projekt_satt_scope.args.schema'],args)){$('forloppMessage').textContent='Scopet är för långt.';return;}
 forloppBusy=true;$('forloppMessage').textContent='Sparar scope…';
 try{const r=await sb.rpc("zeus_projekt_satt_scope",{p_projekt:args.p_projekt,p_utanfor_scope:args.p_utanfor_scope,p_instruktion:args.p_instruktion});
  if(r.error)throw r.error;if(!schemaCheck(RPC_SCHEMAS['zeus_projekt_satt_scope.response.schema'],r.data)||r.data.project_id!==pid)throw Error('Svaret kunde inte bekräftas.');
  if(forloppUtkast[pid]){delete forloppUtkast[pid].scope;delete forloppUtkast[pid].instruktion;}thinMessage('Scopet är sparat. Agenten följer det från nästa uppdrag.');forloppBusy=false;await loadThin(true);}
 catch(err){forloppBusy=false;$('forloppMessage').textContent=forloppFel(err);}
}
