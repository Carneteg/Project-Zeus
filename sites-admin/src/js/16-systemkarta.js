// 123: systemkartan efter godkännandet (Tobias 2026-10-19). Kartan visar vilka
// system leveransen kräver, per lager, och om de finns, finns delvis eller saknas.
// Den är information och stoppar inte bygget. Ritas som SVG på sidan; inget
// externt bibliotek och ingen text från kartan tolkas som HTML.
const SYSTEMKARTA_SCHEMAS={"row":@contract("views/zeus_systemkarta_status.row.schema.json"),"rita_om.args":@contract("rpc/zeus_systemkarta_rita_om.args.schema.json"),"rita_om.response":@contract("rpc/zeus_systemkarta_rita_om.response.schema.json"),"ide.row":@contract("views/zeus_ide_systemkarta.row.schema.json"),"rita_om_ide.args":@contract("rpc/zeus_systemkarta_rita_om_ide.args.schema.json"),"rita_om_ide.response":@contract("rpc/zeus_systemkarta_rita_om_ide.response.schema.json")};
const SYSTEMKARTA_LAGER=[['anvandare','Användare'],['gransnitt','Gränssnitt'],['logik','Logik'],['data','Data'],['betalning','Betalning'],['distribution','Distribution'],['drift','Körning'],['extern','Externt']];
const SYSTEMKARTA_STATUS={finns:'Finns',delvis:'Delvis',saknas:'Saknas'};
// Utförandeläge (Tobias 2026-10-19): kartan bär Zeus förslag. Manuellt arbete blir godkänt
// först genom ett ägarbeslut; tills dess räknas det som blockerat i andelarna.
const SYSTEMKARTA_UTFORANDE={automatiskt:'Automatiskt',manuellt:'Manuellt (förslag)',blockerat:'Blockerat'};
function systemkartaAndelar(karta){
 const n={automatiskt:0,manuellt:0,blockerat:0,okant:0};
 for(const c of karta.komponenter)n[Object.hasOwn(SYSTEMKARTA_UTFORANDE,c.utforande)?c.utforande:'okant']++;
 const total=karta.komponenter.length;
 return {...n,total,sjalvstandig:total>0&&n.automatiskt===total};
}
let systemkartaBusy=false,systemkartaGeneration=0;
// Ren funktion (testas i test-systemkarta.cjs): lägen för varje ruta och linje.
function systemkartaLayout(karta){
 const used=SYSTEMKARTA_LAGER.filter(([k])=>karta.komponenter.some(c=>c.lager===k));
 const colW=176,boxW=150,boxH=46,gapY=14,top=34,pos={};
 let maxRows=0;
 used.forEach(([k],i)=>{const items=karta.komponenter.filter(c=>c.lager===k);maxRows=Math.max(maxRows,items.length);items.forEach((c,j)=>{pos[c.id]={x:12+i*colW,y:top+j*(boxH+gapY),w:boxW,h:boxH,c};});});
 const edges=(karta.kanter||[]).filter(e=>pos[e.fran]&&pos[e.till]&&e.fran!==e.till).map(e=>{const a=pos[e.fran],b=pos[e.till];return {x1:a.x+a.w,y1:a.y+a.h/2,x2:b.x,y2:b.y+b.h/2,text:e.text||''};});
 return {used,pos,edges,width:Math.max(320,24+used.length*colW),height:top+Math.max(1,maxRows)*(boxH+gapY)+10,colW};
}
function systemkartaSvg(karta){
 const L=systemkartaLayout(karta),cut=(s,n)=>{s=String(s||'');return s.length>n?s.slice(0,n-1)+'…':s;};
 let svg='<svg class="systemkarta-svg" viewBox="0 0 '+L.width+' '+L.height+'" width="'+L.width+'" height="'+L.height+'" role="img" aria-label="Systemkarta">';
 svg+='<defs><marker id="skPil" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto"><path d="M0,0 L10,5 L0,10 z" style="fill:var(--muted)"/></marker></defs>';
 L.used.forEach(([k,label],i)=>{svg+='<text class="sk-lager" x="'+(12+i*L.colW)+'" y="18">'+esc(label)+'</text>';});
 L.edges.forEach(e=>{svg+='<line class="sk-kant" x1="'+e.x1+'" y1="'+e.y1+'" x2="'+(e.x2-2)+'" y2="'+e.y2+'" marker-end="url(#skPil)"><title>'+esc(e.text)+'</title></line>';});
 Object.values(L.pos).forEach(p=>{svg+='<g class="sk-ruta sk-'+esc(p.c.status)+'"><title>'+esc(p.c.namn+' · '+SYSTEMKARTA_STATUS[p.c.status]+(SYSTEMKARTA_UTFORANDE[p.c.utforande]?' · '+SYSTEMKARTA_UTFORANDE[p.c.utforande]:'')+(p.c.atgard?' · '+p.c.atgard:p.c.kalla?' · '+p.c.kalla:''))+'</title><rect x="'+p.x+'" y="'+p.y+'" width="'+p.w+'" height="'+p.h+'" rx="7"/><text x="'+(p.x+9)+'" y="'+(p.y+19)+'">'+esc(cut(p.c.namn,22))+'</text><text class="sk-status" x="'+(p.x+9)+'" y="'+(p.y+36)+'">'+esc(SYSTEMKARTA_STATUS[p.c.status])+'</text></g>';});
 return svg+'</svg>';
}
function systemkartaHtml(row){
 const pending=['pending','claimed','running'].includes(row?.uppdrag_status);
 // 127: en idé som väntar på beslut har en egen karta; den stoppar inte godkännandet.
 const ide=!!row?.ide_id,attr=ide?'data-systemkarta-rita-ide="'+esc(row.ide_id)+'"':'data-systemkarta-rita="'+esc(row?.project_id||'')+'"';
 const knapp='<button type="button" '+attr+(pending||systemkartaBusy?' disabled':'')+'>Rita om kartan</button>';
 if(!row)return '<p class="muted">Systemkartan kunde inte hämtas. Migration 123 kan saknas i databasen.</p>';
 if(!row.karta){
  const lage=pending?'Zeus ritar systemkartan just nu. Den visas här när den är klar.':row.uppdrag_status==='failed'?'Kartuppdraget misslyckades. Rita om för att försöka igen.':'Ingen systemkarta ännu.';
  return '<p class="muted">'+esc(lage)+'</p>'+(pending?'':knapp);
 }
 const k=row.karta,by=s=>k.komponenter.filter(c=>c.status===s),saknas=[...by('saknas'),...by('delvis')],finns=by('finns');
 const A=systemkartaAndelar(k),manuella=k.komponenter.filter(c=>c.utforande==='manuellt');
 return '<p>'+esc(k.sammanfattning)+'</p><p class="sk-summa"><span class="sk-chip sk-finns">'+finns.length+' finns</span><span class="sk-chip sk-delvis">'+by('delvis').length+' delvis</span><span class="sk-chip sk-saknas">'+by('saknas').length+' saknas</span></p>'
  +'<p class="sk-summa sk-utforande" aria-label="Utförande enligt Zeus förslag"><span class="sk-chip sk-auto">'+A.automatiskt+' av '+A.total+' automatiskt</span><span class="sk-chip sk-manuellt">'+A.manuellt+' manuellt (förslag)</span><span class="sk-chip sk-blockerat">'+A.blockerat+' blockerat</span>'+(A.okant?'<span class="sk-chip">'+A.okant+' utan förslag</span>':'')+'</p>'
  +(ide&&saknas.length?'<p class="sk-fore-beslut" role="note">Före beslutet: '+saknas.length+' '+(saknas.length===1?'del saknas eller finns bara delvis':'delar saknas eller finns bara delvis')+'. Du kan godkänna ändå; det som saknas blir uppgifter i projektet.</p>':'')
  +'<p class="muted">'+(A.sjalvstandig?'Alla delar föreslås automatiska.':'Projektet är inte självständigt så länge någon del är manuell eller blockerad.')+' Manuellt arbete blir godkänt först när du beslutar det; tills dess räknas det som blockerat.</p>'
  +(manuella.length?'<h4>Föreslaget manuellt arbete</h4><ul class="sk-lista">'+manuella.map(c=>'<li><strong>'+esc(c.namn)+'</strong>: '+esc(c.manuellt_varfor||'')+'</li>').join('')+'</ul>':'')
  +'<div class="systemkarta-scroll">'+systemkartaSvg(k)+'</div>'
  +(saknas.length?'<h4>Det som saknas</h4><ul class="sk-lista">'+saknas.map(c=>'<li><strong>'+esc(c.namn)+'</strong> ('+esc(SYSTEMKARTA_STATUS[c.status].toLocaleLowerCase('sv-SE'))+'): '+esc(c.atgard||'')+(c.behov?' <span class="muted">Behövs för: '+esc(c.behov)+'</span>':'')+'</li>').join('')+'</ul>':'<p>Allt som behövs finns redan.</p>')
  +(finns.length?'<details><summary>Det som redan finns ('+finns.length+')</summary><ul class="sk-lista">'+finns.map(c=>'<li><strong>'+esc(c.namn)+'</strong> · '+esc(c.kalla||'')+'</li>').join('')+'</ul></details>':'')
  +'<p class="muted">Version '+esc(row.version)+' · ritad '+esc(new Date(row.ritad_at).toLocaleString('sv-SE'))+'. '+(ide?'Kartan är information och stoppar inte godkännandet.':'Kartan är information och stoppar inte bygget.')+'</p>'+(pending?'<p class="muted">En ny version ritas just nu.</p>':knapp);
}
async function loadSystemkarta(projectId){
 const host=document.querySelector('[data-systemkarta="'+CSS.escape(projectId)+'"]');if(!host)return;
 const generation=++systemkartaGeneration;
 try{
  const r=await sb.from('zeus_systemkarta_status').select('*').eq('project_id',projectId).limit(1);
  if(generation!==systemkartaGeneration)return;
  if(r.error||!Array.isArray(r.data)||r.data.some(x=>!schemaCheck(SYSTEMKARTA_SCHEMAS.row,x)))throw Error('unavailable');
  host.innerHTML=systemkartaHtml(r.data[0]||{project_id:projectId,karta:null,uppdrag_status:null});
 }catch{if(generation===systemkartaGeneration)host.innerHTML=systemkartaHtml(null);}
}
async function loadIdeSystemkarta(ideId){
 const host=document.querySelector('[data-ide-systemkarta="'+CSS.escape(ideId)+'"]');if(!host)return;
 const generation=++systemkartaGeneration;
 try{
  const r=await sb.from('zeus_ide_systemkarta').select('*').eq('ide_id',ideId).limit(1);
  if(generation!==systemkartaGeneration)return;
  if(r.error||!Array.isArray(r.data)||r.data.some(x=>!schemaCheck(SYSTEMKARTA_SCHEMAS['ide.row'],x)))throw Error('unavailable');
  host.innerHTML=systemkartaHtml(r.data[0]||{ide_id:ideId,karta:null,uppdrag_status:null});
 }catch{if(generation===systemkartaGeneration)host.innerHTML='<p class="muted">Systemkartan före beslutet kunde inte hämtas. Migration 127 kan saknas i databasen. Du kan besluta ändå.</p>';}
}
document.addEventListener('click',async e=>{
 const bi=e.target.closest('[data-systemkarta-rita-ide]');if(!bi||systemkartaBusy)return;
 const args={p_ide:bi.dataset.systemkartaRitaIde};
 if(!schemaCheck(SYSTEMKARTA_SCHEMAS['rita_om_ide.args'],args)||!confirm('Rita om systemkartan?\nZeus jämför idén med det som finns just nu. Ett modellanrop debiteras.'))return;
 systemkartaBusy=true;bi.disabled=true;
 try{
  const r=await sb.rpc('zeus_systemkarta_rita_om_ide',args);
  if(r.error){$('ideaMessage').textContent=String(r.error.message||'Kartan kunde inte köas.').replace(/^.*zeus_spärr:\s*/,'').slice(0,300);return;}
  if(!schemaCheck(SYSTEMKARTA_SCHEMAS['rita_om_ide.response'],r.data)||r.data.ide_id!==args.p_ide)throw Error('unconfirmed');
  $('ideaMessage').textContent='Zeus ritar om systemkartan. Den visas här när den är klar.';
 }catch{$('ideaMessage').textContent='Svaret kunde inte bekräftas. Uppdatera innan ett nytt försök.';}
 finally{systemkartaBusy=false;await loadIdeSystemkarta(args.p_ide);}
});
document.addEventListener('click',async e=>{
 const b=e.target.closest('[data-systemkarta-rita]');if(!b||systemkartaBusy)return;
 const args={p_projekt:b.dataset.systemkartaRita};
 if(!schemaCheck(SYSTEMKARTA_SCHEMAS['rita_om.args'],args)||!confirm('Rita om systemkartan?\nZeus jämför projektet med det som finns just nu. Ett modellanrop debiteras.'))return;
 systemkartaBusy=true;b.disabled=true;
 try{
  const r=await sb.rpc('zeus_systemkarta_rita_om',args);
  if(r.error){$('ideaMessage').textContent=String(r.error.message||'Kartan kunde inte köas.').replace(/^.*zeus_spärr:\s*/,'').slice(0,300);return;}
  if(!schemaCheck(SYSTEMKARTA_SCHEMAS['rita_om.response'],r.data)||r.data.project_id!==args.p_projekt)throw Error('unconfirmed');
  $('ideaMessage').textContent='Zeus ritar om systemkartan. Den visas här när den är klar.';
 }catch{$('ideaMessage').textContent='Svaret kunde inte bekräftas. Uppdatera innan ett nytt försök.';}
 finally{systemkartaBusy=false;await loadSystemkarta(args.p_projekt);}
});
