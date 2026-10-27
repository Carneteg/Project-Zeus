// ---------- Projektsidans sidhuvud och områden ----------
// Tobias 2026-10-27 (mockup C): projektsidan visar fas, mål, vad som väntar på ägaren och vad Zeus
// arbetar med just nu, och därefter projektets arbete per område: Produkt, Marknadsföring,
// Försäljning och Support, var och en med byggt, pågår/ska byggas och backlogg. Allt läses ur data
// som redan finns: portföljen (board_projects, agent_tasks), förloppet (133), systemkartan (123) och
// tilläggen (143). Support har ingen källa ännu och visas som ej igång. Läsfel visas som okänt.
const PROJEKT_OMRADEN={produkt:'Produkt',marknad:'Marknadsföring',forsaljning:'Försäljning',support:'Support'};
const PROJEKT_KOLUMNER={byggt:'Byggt',pagar:'Pågår och ska byggas',backlogg:'Backlogg'};
const PROJEKT_KOMPONENT={finns:'Finns',delvis:'Delvis',saknas:'Saknas'};

// Vilket område ett projektuppdrag hör till. Styrning (board, råd, idéunderlag) är inget område.
function projektOmradeForUppdrag(t){
  const s=String(t?.source||''),typ=String(t?.projekt_typ||'');
  if(typ==='marknad')return 'marknad';
  if(s.startsWith('stripe:'))return 'forsaljning';
  if(['board','rad','ide_underlag','selftest','kain'].includes(s))return null;
  return 'produkt';
}
function projektUppdragKolumn(t){
  const st=String(t?.status||'');
  if(['completed','done_test'].includes(st))return 'byggt';
  if(['aborted','cancelled'].includes(st))return null;
  return 'pagar';
}
// karta: komponentlistan, null (ingen karta) eller undefined (okänd). tillagg: rader eller undefined (okänd).
function projektOmradePoster(pid,tasks,karta,tillagg){
  const ut={};
  for(const k of Object.keys(PROJEKT_OMRADEN))ut[k]={byggt:[],pagar:[],backlogg:[]};
  const harKarta=Array.isArray(karta)&&karta.length>0;
  for(const t of tasks||[]){
    if(t.board_project_id!==pid)continue;
    const omrade=projektOmradeForUppdrag(t),kolumn=projektUppdragKolumn(t);
    if(!omrade||!kolumn)continue;
    // Produktens byggda delar räknas från systemkartan när den finns; körningarna står under Körningar.
    if(omrade==='produkt'&&kolumn==='byggt'&&harKarta)continue;
    ut[omrade][kolumn].push({titel:t.goal||'Uppdrag utan beskrivning',etikett:t.status,kalla:'uppdrag',datum:t.created_at});
  }
  for(const c of karta||[]){
    const kolumn=c.status==='finns'?'byggt':(c.status==='delvis'||c.status==='saknas')?'pagar':null;
    if(kolumn)ut.produkt[kolumn].push({titel:c.namn||'Namnlös komponent',etikett:PROJEKT_KOMPONENT[c.status],kalla:'systemkarta'});
  }
  for(const r of tillagg||[]){
    const kolumn=r.status==='verifierad'?'byggt':(r.status==='byggs'||r.status==='hinder')?'pagar':(r.status==='mottagen'||r.status==='inplanerad')?'backlogg':null;
    if(kolumn)ut.produkt[kolumn].push({titel:r.text||'Tillägg',etikett:r.status,kalla:'tillagg',datum:r.uppdaterad_at||r.mottagen_at});
  }
  return ut;
}
// Det ägaren behöver göra för projektet, i den ordning det är mest bindande.
function projektVantarPaDig(p,r){
  const ut=[];
  if(r&&r.kraver_atgard)ut.push(String(r.kraver_atgard));
  if(p&&p.waiting_on_owner===true&&!ut.length)ut.push('Projektet väntar på ditt beslut.');
  return ut;
}
function projektArbetarNu(pid,tasks){
  const mina=(tasks||[]).filter(t=>t.board_project_id===pid);
  const kor=mina.filter(t=>['running','claimed'].includes(t.status)).sort((a,b)=>String(b.created_at).localeCompare(String(a.created_at)));
  if(kor.length)return {lage:'kor',uppdrag:kor[0],fler:kor.length-1};
  const ko=mina.filter(t=>t.status==='pending').sort((a,b)=>String(a.created_at).localeCompare(String(b.created_at)));
  if(ko.length)return {lage:'ko',uppdrag:ko[0],fler:ko.length-1};
  return {lage:'inget'};
}

// ---------- Projekthuvud DOM ----------
const projektOmradeVal=new Map();
const projektKartor={},projektKartaLaddar=new Set();
// Systemkartan läses per projekt, samma läsning och kontroll som 16-systemkarta.js. Svaret sparas en minut.
function projektKarta(pid){
  const c=projektKartor[pid];
  if(c&&Date.now()-c.at<60000)return c;
  if(!projektKartaLaddar.has(pid)&&typeof sb!=='undefined'&&sb){
    projektKartaLaddar.add(pid);
    (async()=>{
      try{
        const r=await sb.from('zeus_systemkarta_status').select('*').eq('project_id',pid).limit(1);
        if(r.error||!Array.isArray(r.data)||r.data.some(x=>!schemaCheck(SYSTEMKARTA_SCHEMAS.row,x)))throw Error('karta');
        projektKartor[pid]={at:Date.now(),komponenter:r.data[0]?.karta?.komponenter||null};
      }catch{projektKartor[pid]={at:Date.now(),fel:true};}
      finally{projektKartaLaddar.delete(pid);if(typeof aktivtProjekt==='function'&&aktivtProjekt()===pid)ritaProjektVy();}
    })();
  }
  return c||null;
}
const projektHuvudStil=document.createElement('style');
projektHuvudStil.textContent=`
.pjh{display:grid;gap:10px}
.pjh-meta{display:flex;flex-wrap:wrap;gap:6px 18px;font-size:14px;color:var(--muted)}.pjh-meta b{color:var(--text);font-weight:600}
.pjh-dig{border:1px solid color-mix(in srgb,var(--amber) 45%,transparent);background:color-mix(in srgb,var(--amber) 12%,transparent);border-radius:10px;padding:9px 13px}
.pjh-dig h3{margin:0 0 4px;font-size:15px;color:var(--amber)}.pjh-dig ul{margin:0;padding-left:18px}
.pjh-nu{display:flex;flex-wrap:wrap;gap:4px 12px;align-items:baseline;background:color-mix(in srgb,var(--accent) 12%,transparent);border-radius:10px;padding:9px 13px;font-size:14px}
.pjh-nu b{color:var(--accent)}.pjh-nu small{color:var(--muted)}
.pjo{margin-top:18px;display:grid;gap:10px}
.pjo-flikar{display:flex;flex-wrap:wrap;gap:0;border-bottom:1px solid var(--border)}
/* Temat sätter alla knappar med !important (09-dimmig-mork, 10-projektflikar); flikarna ska se ut som flikar. */
#app .pjo .pjo-flikar button{border:0!important;box-shadow:none!important;border-bottom:2px solid transparent!important;border-radius:0!important;background:none!important;padding:8px 14px!important;margin-bottom:-1px;color:var(--muted)!important;font-weight:500;display:inline-flex;gap:8px;align-items:center}
#app .pjo .pjo-flikar button[aria-selected="true"]{color:var(--text)!important;border-bottom-color:var(--accent)!important;font-weight:600}
.pjo-flikar small{font-variant-numeric:tabular-nums;color:var(--muted);font-weight:400}
.pjo-banor{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:10px}
.pjo-bana{min-width:0;border:1px solid var(--border);border-radius:12px;padding:10px;background:var(--bg);display:grid;gap:8px;align-content:start}
.pjo-bana h4{margin:0;display:flex;justify-content:space-between;font-size:13px;text-transform:uppercase;letter-spacing:.05em;color:var(--muted)}
.pjo-post{background:var(--panel);border:1px solid var(--border);border-radius:8px;padding:8px 10px;display:grid;gap:3px;min-width:0}
.pjo-post b{font-weight:600;overflow-wrap:anywhere}.pjo-post small{color:var(--muted);font-size:12px}
.pjo-tom{color:var(--muted);font-size:13px;margin:0}.pjo-not{color:var(--muted);font-size:13px;margin:0}
@media(max-width:900px){.pjo-banor{grid-template-columns:minmax(0,1fr)}}
`;
document.head.append(projektHuvudStil);

function projektDatum(v){const d=new Date(v);return Number.isFinite(d.getTime())?d.toLocaleDateString('sv-SE',{day:'numeric',month:'short',timeZone:'Europe/Stockholm'}):'';}
function projektHuvudHtml(p){
  const pid=p.id,r=typeof forloppRad==='function'?forloppRad(pid):undefined;
  const meta=[];
  if(p.phase)meta.push('<span>Fas: <b>'+esc(p.phase)+'</b>'+(p.phase_since?' sedan '+esc(projektDatum(p.phase_since)):'')+'</span>');
  if(p.goal_metric)meta.push('<span>Mål: <b>'+esc(p.goal_metric)+'</b>'+(p.goal_deadline?' före '+esc(projektDatum(p.goal_deadline)):'')+'</span>');
  if(r&&Number.isFinite(Number(r.trolig_total_sek)))meta.push('<span>Trolig total: <b>'+esc(Math.round(Number(r.trolig_total_sek)).toLocaleString('sv-SE'))+' kr</b></span>');
  const dig=projektVantarPaDig(p,r);
  const nu=projektArbetarNu(pid,PF.tasks);
  const nuHtml=nu.lage==='kor'
    ?'<div class="pjh-nu"><b>Zeus arbetar nu med:</b><span>'+esc(nu.uppdrag.goal||'Uppdrag utan beskrivning')+'</span><small>startat '+esc(d2Tid(nu.uppdrag.created_at))+(nu.fler>0?' · '+nu.fler+' till körs':'')+'</small></div>'
    :nu.lage==='ko'
    ?'<div class="pjh-nu"><b>Nästa i kön</b><span>'+esc(nu.uppdrag.goal||'Uppdrag utan beskrivning')+'</span><small>'+(nu.fler>0?nu.fler+' till väntar':'väntar på en ledig körning')+'</small></div>'
    :'<div class="pjh-nu"><b>Zeus arbetar inte med projektet just nu</b><small>Inget uppdrag körs eller väntar i kön.</small></div>';
  return '<div class="pjh" aria-label="Projektets läge i korthet">'
    +(meta.length?'<p class="pjh-meta">'+meta.join('')+'</p>':'')
    +(dig.length?'<div class="pjh-dig" role="status"><h3>Väntar på dig · '+dig.length+'</h3><ul>'+dig.map(x=>'<li>'+esc(x)+'</li>').join('')+'</ul></div>':'')
    +nuHtml+'</div>';
}
function projektPostHtml(x){
  const etikett=x.kalla==='uppdrag'?(typeof D2_UPPDRAG==='object'&&D2_UPPDRAG[x.etikett]?D2_UPPDRAG[x.etikett][0]:x.etikett)
    :x.kalla==='tillagg'?(typeof PROJEKT_TILLAGG_STATUS==='object'&&PROJEKT_TILLAGG_STATUS[x.etikett]||x.etikett):x.etikett;
  const kalla={uppdrag:'Uppdrag',systemkarta:'Systemkartan',tillagg:'Tillägg'}[x.kalla]||'';
  return '<article class="pjo-post"><b>'+esc(x.titel)+'</b><small>'+esc([kalla,etikett,x.datum?projektDatum(x.datum):''].filter(Boolean).join(' · '))+'</small></article>';
}
function projektOmradenHtml(p){
  const pid=p.id,val=projektOmradeVal.get(pid)||'produkt';
  const karta=projektKarta(pid),tillagg=typeof projektTillaggRader==='function'?projektTillaggRader(pid):undefined;
  const komponenter=karta&&!karta.fel?karta.komponenter:null;
  const poster=projektOmradePoster(pid,PF.tasks,komponenter,tillagg);
  const noter=[];
  if(!karta)noter.push('Systemkartan hämtas.');
  else if(karta.fel)noter.push('Systemkartan kunde inte läsas; produktens komponenter är okända, inte tomma.');
  else if(!komponenter)noter.push('Projektet har ingen systemkarta ännu.');
  if(tillagg===undefined)noter.push('Tilläggen kunde inte läsas och är okända.');
  if(typeof pfFel!=='undefined'&&pfFel)noter.push('Projektets uppdrag kunde inte uppdateras; senast lyckade data visas.');
  const antal=k=>k==='support'?'–':['byggt','pagar','backlogg'].map(c=>poster[k][c].length).join(' · ');
  const flikar='<div class="pjo-flikar" role="tablist" aria-label="Område">'+Object.keys(PROJEKT_OMRADEN).map(k=>'<button type="button" role="tab" data-pj-omrade="'+k+'" data-pj-projekt="'+esc(pid)+'" aria-selected="'+(k===val)+'">'+esc(PROJEKT_OMRADEN[k])+' <small>'+esc(antal(k))+'</small></button>').join('')+'</div>';
  let innehall;
  if(val==='support'){
    innehall='<p class="pjo-not">Support är ej igång. Zeus har ännu inget supportområde för projekt; det läggs till som ett eget beslut för databasen.</p>';
  }else{
    const tomt={byggt:val==='produkt'?'Inget verifierat byggt ännu.':'Inget klart ännu.',pagar:'Inget pågår eller väntar på att byggas.',backlogg:val==='produkt'?'Inga tillägg väntar.':'Ingen backlogg registrerad för området.'};
    innehall='<div class="pjo-banor">'+Object.keys(PROJEKT_KOLUMNER).map(c=>'<section class="pjo-bana" data-pj-kolumn="'+c+'"><h4><span>'+esc(PROJEKT_KOLUMNER[c])+'</span><span>'+poster[val][c].length+'</span></h4>'+(poster[val][c].length?poster[val][c].map(projektPostHtml).join(''):'<p class="pjo-tom">'+esc(tomt[c])+'</p>')+'</section>').join('')+'</div>';
  }
  return '<section class="d2p pjo" aria-label="Projektets arbete per område"><h3>Arbete per område</h3>'+flikar
    +(noter.length?'<p class="pjo-not" role="status">'+esc(noter.join(' '))+'</p>':'')+innehall+'</section>';
}
document.addEventListener('click',e=>{
  const b=e.target?.closest?.('[data-pj-omrade]');if(!b)return;
  projektOmradeVal.set(b.dataset.pjProjekt,b.dataset.pjOmrade);
  if(typeof ritaProjektVy==='function')ritaProjektVy();
});
// Områdena ersätter den tidigare banpanelen (24a) på samma plats, före Körningar.
projektUtvecklingHtml=function(project){return projektOmradenHtml(project);};
const projektOversiktUtanHuvud=projektOversiktHtml;
projektOversiktHtml=function(project){
  const html=projektOversiktUtanHuvud(project),marker='<div><h3>Från idé till leverans</h3>',huvud=projektHuvudHtml(project);
  return html.includes(marker)?html.replace(marker,huvud+marker):huvud+html;
};
if(typeof aktivtProjekt==='function'&&aktivtProjekt())ritaProjektVy();
// ---------- End projektsidans sidhuvud och områden ----------
