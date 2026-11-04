// ---------- v3: Cockpit (O5) — agent- och projektnivå med riktig data ----------
// Flik Agenter: växelns leverantörer med verklig aktivitet ur zeus_vaxel_log, budget
// ur zeus_modell_budget_status, felkö ur zeus_felko och beslutskö (192). Flik Projekt:
// cellerna ur zeus_projekt_status, budget ur zeus_cell_ekonomi, milstolpar ur
// zeus_milstolpar_status och händelser ur zeus_handelselogg.
// Inget är simulerat: varje siffra kommer ur en kontrakterad vy, en vy som inte kan
// läsas visar felet ärligt (felRuta), och en leverantör utan aktivitet visas som
// inaktiv — aldrig som påhittat sysselsatt. Vyn läses om var 20:e sekund (10-rutter).
// Ägaråtgärder: pausa/återuppta via samma RPC som Styrning (zeus_projekt_pausa, 210/215);
// beslut besvaras i Beslutskön (länk), så att svar går genom beprövad kodväg.
const CK_SCHEMAS={
 vaxel:@contract("views/zeus_vaxel_log.row.schema.json"),
 projekt:@contract("views/zeus_projekt_status.row.schema.json"),
 mbudget:@contract("views/zeus_modell_budget_status.row.schema.json"),
 milstolpar:@contract("views/zeus_milstolpar_status.row.schema.json"),
 felko:@contract("views/zeus_felko.row.schema.json"),
};
const CK_FARG={anthropic:'var(--moln)',mistral:'var(--zeus)',gemini_vertex_eu:'var(--projekt)',gemini_aistudio:'var(--projekt)',moonshot:'var(--du)',openai:'var(--dampad)',jev:'var(--varning)'};
const ckFarg=p=>CK_FARG[p]||'var(--lank)';
const CK_LEV_NAMN={anthropic:'Anthropic (Claude)',mistral:'Mistral',gemini_vertex_eu:'Gemini (Vertex EU)',gemini_aistudio:'Gemini (AI Studio)',moonshot:'Moonshot (Kimi)',openai:'OpenAI (Codex)',jev:'Jev'};
const ckLevNamn=p=>CK_LEV_NAMN[p]||p;
const lasVaxelLogg=()=>lasVy('zeus_vaxel_log',CK_SCHEMAS.vaxel,q=>q.order('created_at',{ascending:false}).limit(120));
const lasProjektStatus=()=>lasVy('zeus_projekt_status',CK_SCHEMAS.projekt,q=>q);
const lasModellBudget=()=>lasVy('zeus_modell_budget_status',CK_SCHEMAS.mbudget,q=>q);
const lasMilstolparStatus=()=>lasVy('zeus_milstolpar_status',CK_SCHEMAS.milstolpar,q=>q.limit(400));
const lasFelko=()=>lasVy('zeus_felko',CK_SCHEMAS.felko,q=>q.order('felko_at',{ascending:false}).limit(50));
function ckSedan(iso){if(!iso)return null;const s=(Date.now()-Date.parse(iso))/1000;if(!Number.isFinite(s)||s<0)return null;return s;}
function ckSedanText(iso){const s=ckSedan(iso);if(s===null)return 'aldrig';if(s<90)return 'just nu';if(s<3600)return Math.round(s/60)+' min sedan';if(s<86400)return Math.round(s/3600)+' h sedan';return Math.round(s/86400)+' d sedan';}
// Status ur verklig aktivitet: aktiv <15 min, väntar <6 h, annars inaktiv. Felkö visas
// separat som fel — ingen status hittas på.
function ckLevStatus(senast){const s=ckSedan(senast);if(s===null)return 'inaktiv';if(s<900)return 'aktiv';if(s<21600)return 'vantar';return 'inaktiv';}
function ckAggregera(vaxel,mbudget){
 const per={};
 for(const r of vaxel){
  if(!r||!r.provider)continue;
  const a=per[r.provider]||(per[r.provider]={provider:r.provider,modeller:new Set(),anrop:0,fel:0,klar:0,senast:null,senaste:null,kostnad60:0});
  a.anrop++;a.modeller.add(r.model);
  a.kostnad60+=Number(r.kostnad_sek)||0;
  if(r.status==='fel')a.fel++;if(r.status==='klar')a.klar++;
  if(!a.senast||(r.created_at||'')>a.senast){a.senast=r.created_at;a.senaste=r;}
 }
 const budget={},tak={};
 for(const b of mbudget){
  if(!b||!b.provider)continue;
  budget[b.provider]=(budget[b.provider]||0)+(Number(b.forbrukat_manad_sek)||0);
  tak[b.provider]=(tak[b.provider]||0)+(Number(b.tak_sek_manad)||0);
 }
 return {per,budget,tak};
}

// ---- SVG-karta: mittnod + noder i ring, flödeslinjer med verklig aktivitetsstatus ----
const CK_NS='http://www.w3.org/2000/svg';
function ckSvgEl(t,attrs,text){const e=document.createElementNS(CK_NS,t);for(const k in attrs)e.setAttribute(k,attrs[k]);if(text!=null)e.textContent=text;return e;}
function ckNodKarta(svg,{mitt,mittEtikett,mittSub,noder}){
 const W=900,H=420;
 svg.setAttribute('viewBox','0 0 '+W+' '+H);
 svg.setAttribute('role','img');
 svg.setAttribute('aria-label',mittEtikett+' med '+noder.length+' noder');
 while(svg.firstChild)svg.removeChild(svg.firstChild);
 const cx=W*0.5,cy=H*0.5,rx=W*0.36,ry=H*0.34;
 const pos=noder.map((n,i)=>{
  const v=-Math.PI/2+i*2*Math.PI/Math.max(noder.length,1);
  return {...n,x:cx+rx*Math.cos(v),y:cy+ry*Math.sin(v)};
 });
 for(const n of pos){
  const linje=ckSvgEl('path',{class:'flode-linje '+(n.aktiv?'aktiv':n.dampad?'inaktiv':''),style:'stroke:'+n.farg,d:'M'+cx+','+cy+' C'+(cx+n.x)/2+','+(cy+n.y)/2+' '+(cx+n.x)/2+','+(cy+n.y)/2+' '+n.x+','+n.y});
  svg.appendChild(linje);
 }
 for(const n of pos){
  const g=ckSvgEl('g',{class:'nod-grupp',role:'button',tabindex:'0','data-ck-nod':n.id,'aria-label':n.namn+', '+n.sub});
  if(n.aktiv)g.appendChild(ckSvgEl('circle',{class:'statusring',cx:n.x,cy:n.y,r:30,fill:'none',style:'stroke:'+n.farg,'stroke-width':2,opacity:.0}));
  const kropp=ckSvgEl('circle',{class:'nod-kropp',cx:n.x,cy:n.y,r:26,fill:'var(--yta)',style:'stroke:'+n.farg,'stroke-width':2});
  const prick=ckSvgEl('circle',{cx:n.x,cy:n.y,r:8,style:'fill:'+n.farg});
  const namn=ckSvgEl('text',{class:'nod-text',x:n.x,y:n.y+40,'text-anchor':'middle','font-size':11,fill:'var(--text)'},n.namn);
  const sub=ckSvgEl('text',{class:'nod-text',x:n.x,y:n.y+54,'text-anchor':'middle','font-size':9,fill:'var(--dampad)'},n.sub);
  g.append(kropp,prick,namn,sub);
  svg.appendChild(g);
 }
 const mg=ckSvgEl('g',{class:'nod-grupp','aria-label':mittEtikett});
 mg.appendChild(ckSvgEl('circle',{cx:cx,cy:cy,r:34,fill:'var(--yta)',style:'stroke:var(--du)','stroke-width':2.5}));
 mg.appendChild(ckSvgEl('circle',{cx:cx,cy:cy,r:12,style:'fill:var(--du)'}));
 mg.appendChild(ckSvgEl('text',{class:'nod-text',x:cx,y:cy+50,'text-anchor':'middle','font-size':12,'font-weight':'600',fill:'var(--text)'},mittEtikett));
 mg.appendChild(ckSvgEl('text',{class:'nod-text',x:cx,y:cy+65,'text-anchor':'middle','font-size':9,fill:'var(--du)'},mittSub));
 svg.appendChild(mg);
}

// ---- Delad rendering ----
let ckFlik='agenter',ckData=null,ckLadaLyssnare=false;
function ckMat(m){
 let h='<div class="cockpit-rad">'
  +'<div class="cockpit-mat"><div class="etikett">Modellkostnad · månad</div><div class="varde" style="color:var(--du)">'+esc(m.kostnad)+'</div><div class="und">'+esc(m.kostnadUnd)+'</div><div class="stapel"><i style="width:'+m.kostnadPct+'%;background:var(--du)"></i></div></div>'
  +'<div class="cockpit-mat"><div class="etikett">Beslut väntar på dig</div><div class="varde" style="color:var(--du)">'+m.beslut+'</div><div class="und">i beslutskön (192)</div><div class="stapel"><i style="width:'+Math.min(m.beslut*14,100)+'%;background:var(--du)"></i></div></div>'
  +'<div class="cockpit-mat"><div class="etikett">Felkö</div><div class="varde" style="color:'+(m.felko?'var(--fel)':'var(--ok)')+'">'+m.felko+'</div><div class="und">'+(m.felko?'poster väntar på åtgärd':'tom — allt flyter')+'</div><div class="stapel"><i style="width:'+Math.min(m.felko*20,100)+'%;background:'+(m.felko?'var(--fel)':'var(--ok)')+'"></i></div></div>'
  +'<div class="cockpit-mat"><div class="etikett">'+esc(m.fjardeEtikett)+'</div><div class="varde" style="color:var(--projekt)">'+m.fjardeVarde+'</div><div class="und">'+esc(m.fjardeUnd)+'</div><div class="stapel"><i style="width:'+m.fjardePct+'%;background:var(--projekt)"></i></div></div>'
  +'</div>';
 return h;
}
function ckLogg(handelser,titel){
 let h='<div class="cockpit-logg"><h3>'+esc(titel)+' <span class="live-tag">LIVE</span></h3><div class="flode" id="ckFlode">';
 if(!handelser.length)h+='<p class="dampad">Inga händelser ännu — loggen fylls när systemet arbetar.</p>';
 for(const e2 of handelser.slice(0,14)){
  h+='<div class="hnd"><span class="htid">'+esc(tid(e2.tid)||'')+'</span><span class="hkalla" style="color:'+(e2.niva==='zeus'?'var(--zeus)':e2.niva==='projekt'?'var(--projekt)':'var(--dampad)')+'">'+esc(e2.aktor||e2.typ||'')+'</span><span>'+esc(e2.rubrik||'')+(e2.detalj?' <span class="dampad">'+esc(String(e2.detalj).slice(0,80))+'</span>':'')+(e2.kostnad_sek?' <span class="dampad">'+kr(e2.kostnad_sek)+'</span>':'')+'</span></div>';
 }
 return h+'</div></div>';
}

// ---- Flik: Agenter ----
function ckRitaAgenter(d){
 const {per,budget,tak}=ckAggregera(d.vaxel,d.mbudget);
 const levIds=[...new Set([...Object.keys(per),...Object.keys(tak)])];
 const karta='<div class="cockpit-karta" id="ckKarta"><h3 style="margin:2px 4px 8px;font-size:13px">Växelns leverantörer · verklig aktivitet</h3><svg id="ckSvg"></svg></div>';
 const mat=ckMat({
  kostnad:kr(levIds.reduce((s,p)=>s+(budget[p]||0),0)),
  kostnadUnd:'av '+kr(levIds.reduce((s,p)=>s+(tak[p]||0),0))+' i månadstak',
  kostnadPct:(()=>{const t=levIds.reduce((s,p)=>s+(tak[p]||0),0);return t?Math.min(100,Math.round(levIds.reduce((s,p)=>s+(budget[p]||0),0)/t*100)):0;})(),
  beslut:d.beslut.length,felko:d.felko.length,
  fjardeEtikett:'Aktiva leverantörer',fjardeVarde:levIds.filter(p=>ckLevStatus(per[p]?.senast)==='aktiv').length+' / '+levIds.length,
  fjardeUnd:'aktiv = händelse de senaste 15 minuterna',fjardePct:levIds.length?Math.round(levIds.filter(p=>ckLevStatus(per[p]?.senast)==='aktiv').length/levIds.length*100):0,
 });
 let kort='<div class="cockpit-kortrad">';
 for(const p of levIds){
  const a=per[p]||{modeller:new Set(),anrop:0,fel:0,senast:null};
  const st=ckLevStatus(a.senast);
  const b=budget[p]||0,t=tak[p]||0;
  kort+='<div class="cockpit-kort" data-ck-nod="lev:'+esc(p)+'" role="button" tabindex="0">'
   +'<div class="huvud"><div class="prick '+(st==='aktiv'?'pulserar':'')+'" style="background:'+ckFarg(p)+'"></div>'
   +'<div class="namn">'+esc(ckLevNamn(p))+'</div>'
   +'<div class="badge '+st+'">'+st+'</div></div>'
   +'<div class="uppgift">'+esc(a.senaste?('Senast: '+(a.senaste.model||'')+' · '+(a.senaste.klass||'')+' · '+(a.senaste.status||'')):'Ingen aktivitet registrerad ännu')+'</div>'
   +'<div class="stapel"><i style="width:'+(t?Math.min(100,Math.round(b/t*100)):0)+'%;background:'+ckFarg(p)+'"></i></div>'
   +'<div class="rad2"><span>'+(a.anrop||0)+' anrop (120 senaste)'+(a.fel?' · '+a.fel+' fel':'')+'</span><span>'+kr(b)+(t?' / '+kr(t):'')+'</span></div>'
   +'</div>';
 }
 kort+='</div>';
 return mat+'<div class="cockpit-split">'+karta+ckLogg(d.handelser,'Händelselogg · agent_events')+'</div>'+kort;
}

// ---- Flik: Projekt ----
function ckRitaProjekt(d){
 const projekt=d.projekt.filter(p=>p&&p.project_id);
 const aktiva=projekt.filter(p=>p.status==='aktiv');
 const karta='<div class="cockpit-karta" id="ckKarta"><h3 style="margin:2px 4px 8px;font-size:13px">Projektcellerna · '+aktiva.length+' aktiva av '+projekt.length+'</h3><svg id="ckSvg"></svg></div>';
 const totalt=d.celler.find(c=>c.niva==='totalt');
 const mat=ckMat({
  kostnad:kr(totalt?totalt.forbrukat_manad_sek:projekt.reduce((s,p)=>s+(Number(p.kop_sek)||0),0)),
  kostnadUnd:totalt?('av '+kr(totalt.budget_sek)+' i totaltak'):'summan av cellernas kostnader',
  kostnadPct:totalt&&totalt.budget_sek?Math.min(100,Math.round((totalt.forbrukat_manad_sek||0)/totalt.budget_sek*100)):0,
  beslut:d.beslut.length,felko:d.felko.length,
  fjardeEtikett:'Projekt i drift',fjardeVarde:aktiva.length+' / '+projekt.length,
  fjardeUnd:'aktiva celler av samtliga',fjardePct:projekt.length?Math.round(aktiva.length/projekt.length*100):0,
 });
 let kort='<div class="cockpit-kortrad">';
 for(const p of projekt){
  const cell=d.celler.find(c=>c.project_id===p.project_id);
  const b=cell?Number(cell.forbrukat_manad_sek)||0:Number(p.kop_sek)||0;
  const t=cell?Number(cell.budget_sek)||0:0;
  const st=p.status==='aktiv'?'aktiv':p.status==='pausad'?'stillast':'inaktiv';
  kort+='<div class="cockpit-kort" data-ck-nod="prj:'+esc(p.project_id)+'" role="button" tabindex="0">'
   +'<div class="huvud"><div class="prick '+(st==='aktiv'?'pulserar':'')+'" style="background:var(--projekt)"></div>'
   +'<div class="namn">'+esc(p.namn||'')+'</div>'
   +'<div class="badge '+st+'">'+esc(p.fas||st)+'</div></div>'
   +'<div class="uppgift">'+esc('Intäkt verifierad: '+kr(p.intakt_verifierad_sek)+' · '+(p.dagar_sedan_start!=null?p.dagar_sedan_start+' dagar':'')+(p.stoppkriterier&&p.stoppkriterier.length?' · stoppkriterier finns':''))+'</div>'
   +'<div class="stapel"><i style="width:'+(t?Math.min(100,Math.round(b/t*100)):0)+'%;background:var(--projekt)"></i></div>'
   +'<div class="rad2"><span>'+esc(p.status||'')+'</span><span>'+kr(b)+(t?' / '+kr(t):'')+'</span></div>'
   +'</div>';
 }
 kort+='</div>';
 return mat+'<div class="cockpit-split">'+karta+ckLogg(d.handelser,'Händelselogg · projekten')+'</div>'+kort;
}

// ---- Detaljlåda ----
function ckOppnaLada(id){
 const d=ckData;if(!d)return;
 let html='';
 if(id.startsWith('lev:')){
  const p=id.slice(4),a=ckAggregera(d.vaxel,d.mbudget).per[p]||{modeller:new Set(),anrop:0,fel:0,senast:null};
  const b=ckAggregera(d.vaxel,d.mbudget).budget[p]||0,t=ckAggregera(d.vaxel,d.mbudget).tak[p]||0;
  const rader=d.vaxel.filter(r=>r.provider===p).slice(0,10);
  html='<div class="lh"><div class="prick" style="width:11px;height:11px;border-radius:50%;background:'+ckFarg(p)+'"></div><div><h3>'+esc(ckLevNamn(p))+'</h3><div class="roll">LEVERANTÖR I VÄXELN</div></div>'
   +'<button type="button" class="stang" data-ck-stang style="margin-left:auto">Stäng ✕</button></div>'
   +'<div class="kropp"><div class="cockpit-statrad">'
   +'<div class="cockpit-stat"><div class="l">Status</div><div class="v">'+ckLevStatus(a.senast)+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Senaste aktivitet</div><div class="v" style="font-size:11px">'+esc(ckSedanText(a.senast))+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Kostnad · månad</div><div class="v">'+kr(b)+(t?' / '+kr(t):'')+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Anrop (120 senaste)</div><div class="v">'+a.anrop+(a.fel?' · '+a.fel+' fel':'')+'</div></div>'
   +'</div>'
   +'<div class="cockpit-sektion">Modeller i bruk</div><p>'+esc([...a.modeller].join(', ')||'—')+'</p>'
   +'<div class="cockpit-sektion">Senaste anropen</div><div class="cockpit-historik">'
   +(rader.length?rader.map(r=>'<div class="hnd"><span class="htid">'+esc(tid(r.created_at))+'</span><span>'+esc((r.model||'')+' · '+(r.klass||'')+' · '+(r.status||'')+(r.kostnad_sek?' · '+kr(r.kostnad_sek):''))+'</span></div>').join(''):'<p class="dampad">Inga anrop registrerade ännu.</p>')
   +'</div></div>';
 }else if(id.startsWith('prj:')){
  const pid=id.slice(4),p=d.projekt.find(x=>x.project_id===pid);
  if(!p)return;
  const cell=d.celler.find(c=>c.project_id===pid);
  const milstolpar=d.milstolpar.filter(m=>m.project_id===pid);
  const handelser=d.handelser.filter(h=>h.project_id===pid).slice(0,8);
  const kanPausa=p.status==='aktiv',kanAteruppta=p.status==='pausad';
  html='<div class="lh"><div class="prick" style="width:11px;height:11px;border-radius:50%;background:var(--projekt)"></div><div><h3>'+esc(p.namn||'')+'</h3><div class="roll">'+esc('FAS '+(p.fas||'')+' · '+(p.status||''))+'</div></div>'
   +'<button type="button" class="stang" data-ck-stang style="margin-left:auto">Stäng ✕</button></div>'
   +'<div class="kropp"><div class="cockpit-statrad">'
   +'<div class="cockpit-stat"><div class="l">Status</div><div class="v">'+esc(p.status||'')+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Dagar sedan start</div><div class="v">'+(p.dagar_sedan_start!=null?p.dagar_sedan_start:'–')+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Kostnad · månad</div><div class="v">'+kr(cell?cell.forbrukat_manad_sek:p.kop_sek)+(cell&&cell.budget_sek?' / '+kr(cell.budget_sek):'')+'</div></div>'
   +'<div class="cockpit-stat"><div class="l">Intäkt verifierad</div><div class="v">'+kr(p.intakt_verifierad_sek)+'</div></div>'
   +'</div>'
   +'<div class="cockpit-sektion">Milstolpar & kill-kriterier</div>'
   +(milstolpar.length?milstolpar.map(m=>'<div class="cockpit-milstolpe"><span>'+(m.kill_utlost||m.status==='utlost'?'❌':m.status==='nadd'?'✅':'⏳')+'</span><span>'+esc(m.titel||'')+'</span>'+(m.kill_kriterium?'<span class="kill">'+esc(String(m.kill_kriterium).slice(0,60))+'</span>':'')+'</div>').join(''):'<p class="dampad">Inga milstolpar ännu.</p>')
   +'<div class="cockpit-sektion">Senaste händelser</div><div class="cockpit-historik">'
   +(handelser.length?handelser.map(h=>'<div class="hnd"><span class="htid">'+esc(tid(h.tid))+'</span><span>'+esc(h.rubrik||'')+'</span></div>').join(''):'<p class="dampad">Inga händelser ännu.</p>')
   +'</div>'
   +'<div class="cockpit-sektion">Ägarkontroller</div><div class="cockpit-knappar">'
   +(kanPausa?'<button type="button" data-ck-pausa="'+esc(pid)+'" data-namn="'+esc(p.namn||'')+'">Pausa projektet</button>':'')
   +(kanAteruppta?'<button type="button" data-ck-ateruppta="'+esc(pid)+'" data-namn="'+esc(p.namn||'')+'">Återstarta projektet</button>':'')
   +'<a class="knapp-lank" href="#projekt/'+esc(pid)+'/styrning">Öppna styrning →</a>'
   +'<a class="knapp-lank" href="#beslut">Öppna beslutskö →</a>'
   +'</div></div>';
 }
 const lada=document.getElementById('ckLada');
 if(!lada)return;
 lada.innerHTML=html;lada.classList.add('oppna');
 document.getElementById('ckBakgrund')?.classList.add('oppna');
}
function ckStangLada(){
 document.getElementById('ckLada')?.classList.remove('oppna');
 document.getElementById('ckBakgrund')?.classList.remove('oppna');
}
async function ckPausa(pid,pausa,namn){
 const fraga=pausa?('Pausa '+namn+'?\nAllt arbete i projektet stoppas: bygge, marknadsföring och utskick. Inget raderas, och du kan återstarta projektet när du vill.')
  :('Återstarta '+namn+'?\nProjektet får ta emot nya uppdrag igen, inom sitt mandat och sin budget.');
 if(!confirm(fraga))return;
 const r=await sb.rpc('zeus_projekt_pausa',{p_projekt:pid,p_pausa:pausa});
 if(r.error){toast('Åtgärden nekades: '+String(r.error.message||'').slice(0,200));return;}
 const d=r.data;
 if(d&&d.status===(pausa?'pausad':'aktiv')){toast(pausa?'Projektet är pausat.':'Projektet är återstartat.');ckStangLada();await vyCockpit();}
 else toast('Svaret kunde inte bekräftas — uppdatera sidan och kontrollera läget före ett nytt försök.');
}

// ---- Huvudvy ----
async function vyCockpit(){
 try{
  const [vaxel,mbudget,projekt,celler,milstolpar,felko,handelser,beslut]=await Promise.all([
   lasVaxelLogg(),lasModellBudget(),lasProjektStatus(),lasCeller(),lasMilstolparStatus(),lasFelko(),lasHandelser(30),lasBeslutsko()]);
  ckData={vaxel,mbudget,projekt,celler,milstolpar,felko,handelser,beslut};
  const h='<div class="cockpit-flikar" role="tablist" aria-label="Cockpit-vyer">'
   +'<button type="button" role="tab" data-ck-flik="agenter" aria-selected="'+(ckFlik==='agenter')+'">Agenter · växeln</button>'
   +'<button type="button" role="tab" data-ck-flik="projekt" aria-selected="'+(ckFlik==='projekt')+'">Projekt · cellerna</button></div>'
   +(ckFlik==='agenter'?ckRitaAgenter(ckData):ckRitaProjekt(ckData))
   +'<div class="cockpit-bakgrund" id="ckBakgrund"></div><aside class="cockpit-lada" id="ckLada" aria-label="Detaljer"></aside>';
  $('vy').innerHTML=h;
  const svg=$('ckSvg');
  if(svg){
   if(ckFlik==='agenter'){
    const {per}=ckAggregera(vaxel,mbudget);
    const levIds=[...new Set([...Object.keys(per),...Object.keys(ckAggregera(vaxel,mbudget).tak)])];
    ckNodKarta(svg,{mitt:'Kontrollplan',mittSub:'SUPABASE',noder:levIds.map(p=>{
     const a=per[p];const st=ckLevStatus(a?.senast);
     return {id:'lev:'+p,namn:ckLevNamn(p),farg:ckFarg(p),aktiv:st==='aktiv',dampad:st==='inaktiv',sub:st==='aktiv'?'aktiv':st==='vantar'?ckSedanText(a.senast):'inaktiv'};
    })});
   }else{
    ckNodKarta(svg,{mitt:'Zeus Core',mittSub:'KONTROLLPLAN',noder:projekt.filter(p=>p&&p.project_id).map(p=>({
     id:'prj:'+p.project_id,namn:String(p.namn||'').slice(0,22),
     farg:p.status==='aktiv'?'var(--projekt)':(p.status==='pausad'||p.status==='dödad')?'var(--dampad)':'var(--varning)',
     aktiv:p.status==='aktiv',dampad:p.status==='pausad'||p.status==='dödad',
     sub:(p.fas||'')+(p.status!=='aktiv'?' · '+p.status:'')}))});
   }
  }
 }catch(e){$('vy').innerHTML=felRuta(e);}
}
// Klick: flikar, noder, lådans knappar. Delegerat på document så det överlever omrenderingar.
if(!ckLadaLyssnare){
 ckLadaLyssnare=true;
 document.addEventListener('click',e=>{
  const flik=e.target?.closest?.('[data-ck-flik]');
  if(flik){ckFlik=flik.getAttribute('data-ck-flik');vyCockpit();return;}
  const nod=e.target?.closest?.('[data-ck-nod]');
  if(nod){ckOppnaLada(nod.getAttribute('data-ck-nod'));return;}
  if(e.target?.closest?.('[data-ck-stang]')){ckStangLada();return;}
  const bak=e.target?.closest?.('#ckBakgrund');
  if(bak){ckStangLada();return;}
  const pausa=e.target?.closest?.('[data-ck-pausa]');
  if(pausa){ckPausa(pausa.getAttribute('data-ck-pausa'),true,pausa.getAttribute('data-namn')||'projektet');return;}
  const ater=e.target?.closest?.('[data-ck-ateruppta]');
  if(ater){ckPausa(ater.getAttribute('data-ck-ateruppta'),false,ater.getAttribute('data-namn')||'projektet');return;}
 });
}
