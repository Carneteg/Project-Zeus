// 140: ägarens produktkrav per projekt (Tobias 2026-10-20, #86). Beställda krav och acceptans följer med
// bygget och granskas; förslag är inte beslutade. Bara ägarens inloggade session sparar, via RPC:n, och
// mandatets låsta acceptanskriterier (118) ändras aldrig här.
RPC_SCHEMAS['zeus_projekt_satt_produktkrav.args.schema']=@contract("rpc/zeus_projekt_satt_produktkrav.args.schema.json");
RPC_SCHEMAS['zeus_projekt_satt_produktkrav.response.schema']=@contract("rpc/zeus_projekt_satt_produktkrav.response.schema.json");
let produktkravBusy=false,produktkravUtkast={};
function produktkravRad(pid){const d=typeof thinData==='object'&&thinData?thinData.zeus_projekt_produktkrav:null;if(!d||d.error)return undefined;return d.rows.filter(r=>r.project_id===pid).sort((a,b)=>b.version-a.version)[0]||null;}
function produktkravRader(text){return String(text??'').split('\n').map(x=>x.trim()).filter(Boolean);}
function produktkravLista(items){return items&&items.length?`<ul>${items.map(x=>`<li>${esc(x)}</li>`).join('')}</ul>`:'<p class="muted">Inga.</p>';}
function produktkravHtml(pid,r,u={}){
 if(r===undefined)return '<h4>Produktkrav</h4><p class="muted">Produktkraven kunde inte hämtas. Det är okänt, inte tomt.</p>';
 const nu=r?`<p>Version ${esc(r.version)} · källa ${esc(r.kalla)} · sparad ${esc(new Date(r.created_at).toLocaleString('sv-SE'))}</p>
  <h5>Beställda krav</h5>${produktkravLista(r.bestallda)}<h5>Acceptans</h5>${produktkravLista(r.acceptans)}<h5>Förslag, inte beslutade</h5>${produktkravLista(r.forslag)}`
  :'<p class="muted">Inga produktkrav sparade. Bygget följer idékortet, mandatet och de låsta acceptanskriterierna.</p>';
 const varde=(k,lista)=>esc(u[k]??(lista||[]).join('\n'));
 return `<h4>Produktkrav</h4><p class="muted">Beställda krav och acceptans följer med bygget och granskas. Förslag byggs inte utan ett nytt beslut från dig. Mandatets låsta acceptanskriterier ändras inte här.</p>${nu}
 <details data-produktkrav-del="form"${u.open?' open':''}><summary>${r?'Spara en ny version':'Lägg till produktkrav'}</summary>
  <label>Beställda krav, ett per rad <textarea id="produktkravBestallda" rows="5">${varde('bestallda',r?.bestallda)}</textarea></label>
  <label>Acceptans, en punkt per rad <textarea id="produktkravAcceptans" rows="4">${varde('acceptans',r?.acceptans)}</textarea></label>
  <label>Förslag som inte är beslutade, ett per rad <textarea id="produktkravForslag" rows="3">${varde('forslag',r?.forslag)}</textarea></label>
  <label>Källa <input id="produktkravKalla" maxlength="120" value="${esc(u.kalla??(r?.kalla||'agaren'))}" placeholder="agaren eller github:Carneteg/Project-Zeus#86"></label>
  <button type="button" class="primary" data-produktkrav-spara="${esc(pid)}">Spara produktkrav</button></details>
 <p id="produktkravMessage" role="status" aria-live="polite"></p>`;
}
// Samma krav som skickades, normaliserat som i argumenten. Ett fält som inte rörts räknas som oförändrat.
function produktkravUtkastSamma(u,args){
 if(!u)return true;
 const lika=(a,b)=>a.length===b.length&&a.every((x,i)=>x===b[i]);
 return (u.bestallda===undefined||lika(produktkravRader(u.bestallda),args.p_bestallda))
  &&(u.acceptans===undefined||lika(produktkravRader(u.acceptans),args.p_acceptans))
  &&(u.forslag===undefined||lika(produktkravRader(u.forslag),args.p_forslag))
  &&(u.kalla===undefined||String(u.kalla).trim()===args.p_kalla);
}
function produktkravArgs(pid){return {p_projekt:pid,p_bestallda:produktkravRader($('produktkravBestallda')?.value),
 p_acceptans:produktkravRader($('produktkravAcceptans')?.value),p_forslag:produktkravRader($('produktkravForslag')?.value),
 p_kalla:String($('produktkravKalla')?.value??'').trim()};}
function renderProjektProduktkrav(pid){
 const detail=$('projectDriftDetail');if(!detail||!pid)return;
 let box=$('projektProduktkrav');if(!box){box=document.createElement('section');box.id='projektProduktkrav';box.className='project-forlopp';detail.append(box);}
 const r=produktkravRad(pid),u=produktkravUtkast[pid]||(produktkravUtkast[pid]={});
 // Rita bara om när kraven ändras, så att det ägaren skriver finns kvar vid uppdateringar.
 // Läsfel (undefined) och lyckad tom läsning (null) ger samma JSON; lässtatusen måste vara med (#94 R1).
 const sig=JSON.stringify([pid,r===undefined?'okänt':'läst',r??null]);if(box.dataset.sig===sig)return;box.dataset.sig=sig;box.dataset.pid=pid;
 const a=document.activeElement,fokus=a&&box.contains(a)&&a.id?a.id:null;
 box.innerHTML=produktkravHtml(pid,r,u);
 if(fokus)$(fokus)?.focus();
 if(!box.dataset.ready){box.dataset.ready='true';
  box.addEventListener('click',e=>{const b=e.target.closest('[data-produktkrav-spara]');if(b)produktkravSpara(b.dataset.produktkravSpara);});
  const spara=()=>produktkravSparaUtkast(box.dataset.pid);
  box.addEventListener('input',spara);box.addEventListener('toggle',spara,true);
 }
}
function produktkravSparaUtkast(pid){
 if(!pid)return;const u=produktkravUtkast[pid]||(produktkravUtkast[pid]={});
 u.bestallda=$('produktkravBestallda')?.value;u.acceptans=$('produktkravAcceptans')?.value;u.forslag=$('produktkravForslag')?.value;
 u.kalla=$('produktkravKalla')?.value;u.open=document.querySelector('#projektProduktkrav [data-produktkrav-del="form"]')?.open;
}
// Utloggning eller sessionsbyte: inget utkast, ingen upptagen knapp och ingen ruta följer med till nästa session.
function resetProduktkrav(){produktkravBusy=false;produktkravUtkast={};$('projektProduktkrav')?.remove();}
async function produktkravSpara(pid){
 if(produktkravBusy||!KEY_UUID.test(pid)||!sb)return;
 const args=produktkravArgs(pid);
 if(!schemaCheck(RPC_SCHEMAS['zeus_projekt_satt_produktkrav.args.schema'],args)){
  $('produktkravMessage').textContent='Ange 1–30 beställda krav och högst 30 acceptanspunkter och förslag, 10–1000 tecken per rad och utan dubbletter. Källan är agaren eller github:ägare/repo#nummer.';return;}
 if(!confirm(`Spara ${args.p_bestallda.length} beställda krav, ${args.p_acceptans.length} acceptanspunkter och ${args.p_forslag.length} förslag för projektet? Mandatets låsta kriterier ändras inte.`))return;
 // Svaret binds till sessionen (generation och klient) och till projektet det gällde.
 const generation=thinGeneration,client=sb;
 produktkravBusy=true;$('produktkravMessage').textContent='Sparar produktkraven…';
 let r;
 try{r=await client.rpc("zeus_projekt_satt_produktkrav",{p_projekt:args.p_projekt,p_bestallda:args.p_bestallda,p_acceptans:args.p_acceptans,p_forslag:args.p_forslag,p_kalla:args.p_kalla});}
 catch(err){r={error:err};}
 // Ett sent svar efter utloggning eller sessionsbyte skriver ingenting och laddar inget.
 if(generation!==thinGeneration||client!==sb){if(generation===thinGeneration)produktkravBusy=false;return;}
 produktkravBusy=false;
 // Visar sidan nu ett annat projekt hamnar utfallet i den allmänna raden, aldrig i det projektets ruta.
 const visas=$('projektProduktkrav')?.dataset.pid===pid;
 let sparad=false;
 try{
  if(r?.error)throw r.error;
  if(!schemaCheck(RPC_SCHEMAS['zeus_projekt_satt_produktkrav.response.schema'],r?.data)||r.data.project_id!==pid)throw Error('Svaret kunde inte bekräftas.');
  // Har ägaren skrivit vidare medan anropet pågick finns det nyare utkastet kvar (#94 R2).
  if(produktkravUtkastSamma(produktkravUtkast[pid],args))delete produktkravUtkast[pid];
  sparad=true;
  thinMessage(r.data.ny?`Produktkraven är sparade som version ${r.data.version}. De följer med från nästa bygguppdrag.`:`Inget ändrades: samma krav finns redan som version ${r.data.version}.`);}
 catch(err){const text=String(err?.message||'').replace(/^.*zeus_spärr:\s*/,'')||'Produktkraven kunde inte bekräftas.';
  if(visas)$('produktkravMessage').textContent=text;else thinMessage('Produktkraven för det tidigare projektet kunde inte bekräftas: '+text);}
 // Ett fel i den efterföljande läsningen gör inte en bekräftad sparning till ett fel.
 if(sparad)await loadThin(true);
}
