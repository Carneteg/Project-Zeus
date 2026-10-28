// ---------- Projektsidans sidhuvud och områden ----------
// Tobias 2026-10-27 (mockup C): projektsidan visar fas, mål, vad som väntar på ägaren och vad Zeus
// arbetar med just nu, och därefter projektets arbete per område: Produkt, Marknadsföring,
// Försäljning och Support, var och en med byggt, pågår/ska byggas och backlogg. Allt läses ur data
// som redan finns: portföljen (board_projects), projektets uppdrag (agent_tasks via board_project_id eller
// projekt_id), förloppet (133), systemkartan (123) och tilläggen (143). Support har ingen källa ännu och visas som ej igång. Läsfel visas som okänt.
const PROJEKT_OMRADEN={produkt:'Produkt',marknad:'Marknadsföring',forsaljning:'Försäljning',support:'Support'};
// Slice 5: projektets flikar. Plan först; områdena behåller sina nycklar men heter som i designen.
const PROJEKT_FLIKAR={plan:'Plan',produkt:'Bygge',marknad:'Marknad',forsaljning:'Försäljning',support:'Support'};
const PROJEKT_KOLUMNER={byggt:'Byggt',pagar:'Pågår och ska byggas',backlogg:'Backlogg'};
const PROJEKT_KOMPONENT={finns:'Finns',delvis:'Delvis',saknas:'Saknas'};

// Ett uppdrag hör till projektet via board_project_id (portföljen) eller projekt_id (projektkedjan, 081).
function projektUppdragProjekt(t){return t?.board_project_id||t?.projekt_id||null;}
// Vilket område ett projektuppdrag hör till. Styrning (board, råd, idéunderlag) är inget område.
function projektOmradeForUppdrag(t){
  const s=String(t?.source||''),typ=String(t?.projekt_typ||'');
  if(typ==='marknad')return 'marknad';
  if(s.startsWith('stripe:'))return 'forsaljning';
  if(['board','rad','ide_underlag','selftest','kain'].includes(s))return null;
  return 'produkt';
}
// Misslyckade uppdrag är varken byggda eller pågående; de räknas för sig och visas med felstatus.
function projektUppdragKolumn(t){
  const st=String(t?.status||'');
  if(['completed','done_test'].includes(st))return 'byggt';
  if(['aborted','cancelled'].includes(st))return null;
  if(st==='failed')return 'misslyckad';
  return 'pagar';
}
// uppdrag: {rader, partiell} eller undefined (okänt). karta: komponentlistan, null (ingen karta) eller
// undefined (okänd). tillagg: rader eller undefined (okända). okanda innehåller "område.kolumn" för varje
// kolumn vars underlag saknas eller är ofullständigt; där visas "okänt" eller "minst N", aldrig en nolla.
function projektOmradePoster(pid,uppdrag,karta,tillagg){
  const ut={},okanda=new Set();
  for(const k of Object.keys(PROJEKT_OMRADEN))ut[k]={byggt:[],pagar:[],backlogg:[],misslyckad:[]};
  const kartaOkand=karta===undefined,harKarta=Array.isArray(karta)&&karta.length>0;
  if(!uppdrag||uppdrag.partiell){
    for(const o of ['produkt','marknad','forsaljning'])okanda.add(o+'.pagar');
    okanda.add('marknad.byggt');okanda.add('forsaljning.byggt');
    if(!harKarta)okanda.add('produkt.byggt');
  }
  if(kartaOkand){okanda.add('produkt.byggt');okanda.add('produkt.pagar');}
  if(tillagg===undefined)for(const c of ['byggt','pagar','backlogg'])okanda.add('produkt.'+c);
  for(const t of uppdrag?.rader||[]){
    if(projektUppdragProjekt(t)!==pid)continue;
    const omrade=projektOmradeForUppdrag(t),kolumn=projektUppdragKolumn(t);
    if(!omrade||!kolumn)continue;
    // Produktens byggda delar räknas från systemkartan. Är kartan okänd får ett klart uppdrag inte
    // ersätta den och visas som verifierat byggt.
    if(omrade==='produkt'&&kolumn==='byggt'&&(harKarta||kartaOkand))continue;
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
  ut.okanda=okanda;
  return ut;
}
// Ett tal med okänt underlag visas som "minst N" eller "okänt", aldrig som en exakt nolla.
function projektTal(n,okand){return okand?(n>0?'minst '+n:'okänt'):String(n);}
// Det ägaren behöver göra för projektet, i den ordning det är mest bindande.
function projektVantarPaDig(p,r){
  const ut=[];
  if(r&&r.kraver_atgard)ut.push(String(r.kraver_atgard));
  if(p&&p.waiting_on_owner===true&&!ut.length)ut.push('Projektet väntar på ditt beslut.');
  return ut;
}
// uppdrag: {rader} eller undefined. Okända uppdrag ger lage "okand", aldrig "inget".
function projektArbetarNu(pid,uppdrag){
  if(!uppdrag)return {lage:'okand'};
  const mina=(uppdrag.rader||[]).filter(t=>projektUppdragProjekt(t)===pid);
  const kor=mina.filter(t=>['running','claimed'].includes(t.status)).sort((a,b)=>String(b.created_at).localeCompare(String(a.created_at)));
  if(kor.length)return {lage:'kor',uppdrag:kor[0],fler:kor.length-1};
  const ko=mina.filter(t=>['pending','queued'].includes(t.status)).sort((a,b)=>String(a.created_at).localeCompare(String(b.created_at)));
  if(ko.length)return {lage:'ko',uppdrag:ko[0],fler:ko.length-1};
  // En ofullständig lista utan aktiva rader bevisar inte att inget körs; aktiviteten kan ligga utanför urvalet.
  if(uppdrag.partiell)return {lage:'okand',partiell:true};
  return {lage:'inget'};
}

// Mätbart mål (171): mål, enhet och aktuellt värde ur vyn zeus_projekt_mal. Utan källa är värdet okänt,
// aldrig 0. Stripe räknar betalda Checkout-köp (brutto). Ingen rad eller inget tal ger null: sidhuvudet
// visar då fritexten i goal_metric som förut.
const PROJEKT_MAL_ENHET={betalda_kop:'betalda köp',anvandare:'användare',besokare:'besökare',annat:''};
function projektMalTal(n){return Number(n).toLocaleString('sv-SE');}
function projektMalText(rad){
  if(!rad||rad.mal==null||!Number.isFinite(Number(rad.mal)))return null;
  // Besöksräknaren räknar besök (unika per dag) i 30 dagar, inte unika besökare.
  const enhet=rad.kalla==='besok'?'besök (30 dagar)':PROJEKT_MAL_ENHET[rad.enhet]??'';
  const kant=rad.varde!=null&&Number.isFinite(Number(rad.varde));
  const kalla=!kant||!rad.verifierad?'mätvärde saknas':rad.kalla==='stripe'?'verifierat via Stripe':rad.kalla==='besok'?'mätt av besöksräknaren':'mätvärde saknas';
  return {tal:(kant?projektMalTal(rad.varde):'okänt')+' / '+projektMalTal(rad.mal)+(enhet?' '+enhet:''),kalla,okand:!kant||kalla==='mätvärde saknas'};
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
      finally{projektKartaLaddar.delete(pid);if(typeof aktivtProjekt==='function'&&aktivtProjekt()===pid)projektRitaOmBevaraFokus();}
    })();
  }
  return c||null;
}
// Projektets uppdrag läses per projekt och omfattar båda kopplingarna (board_project_id och projekt_id),
// så att projektkedjans bygg- och marknadsuppdrag (081) syns. Når svaret taket är listan ofullständig.
const PROJEKT_UPPDRAG_MAX=500;
const projektUppdragCache={},projektUppdragLaddar=new Set();
function projektUppdragLas(pid){
  const c=projektUppdragCache[pid];
  if(c&&Date.now()-c.at<60000)return c;
  if(!projektUppdragLaddar.has(pid)&&typeof sb!=='undefined'&&sb&&/^[0-9a-f-]{36}$/i.test(String(pid))){
    projektUppdragLaddar.add(pid);
    (async()=>{
      try{
        const r=await sb.from('agent_tasks').select('id,goal,status,cost_sek,created_at,board_project_id,projekt_id,source,projekt_typ')
          .or('board_project_id.eq.'+pid+',projekt_id.eq.'+pid).order('created_at',{ascending:false}).limit(PROJEKT_UPPDRAG_MAX);
        if(r.error||!Array.isArray(r.data))throw Error('uppdrag');
        projektUppdragCache[pid]={at:Date.now(),rader:r.data,partiell:r.data.length>=PROJEKT_UPPDRAG_MAX};
      }catch{projektUppdragCache[pid]={at:Date.now(),fel:true};}
      finally{projektUppdragLaddar.delete(pid);if(typeof aktivtProjekt==='function'&&aktivtProjekt()===pid)projektRitaOmBevaraFokus();}
    })();
  }
  return c||null;
}
function projektUppdrag(pid){const c=projektUppdragLas(pid);return c&&!c.fel?c:undefined;}
// Ett asynkront lässvar ritar om projektvyn. Fokus inne i vyn läggs tillbaka på samma kontroll (id,
// annars första data-attributet eller länkens adress), så att tangentbordet inte tappar platsen.
function projektFokusNyckel(el){
  if(!el||el===document.body)return null;
  if(el.id)return '#'+(typeof CSS!=='undefined'&&CSS.escape?CSS.escape(el.id):el.id);
  const d=Object.keys(el.dataset||{})[0];
  if(d){const attr='data-'+d.replace(/[A-Z]/g,m=>'-'+m.toLowerCase());return '['+attr+'="'+String(el.dataset[d]).replace(/"/g,'\\"')+'"]';}
  if(el.tagName==='A'&&el.getAttribute('href'))return 'a[href="'+el.getAttribute('href').replace(/"/g,'\\"')+'"]';
  return null;
}
function projektRitaOmBevaraFokus(){
  if(typeof ritaProjektVy!=='function')return;
  const vy=$('projektVy'),aktiv=document.activeElement;
  const nyckel=vy&&aktiv&&vy.contains(aktiv)?projektFokusNyckel(aktiv):null;
  ritaProjektVy();
  if(nyckel&&document.activeElement!==aktiv)vy.querySelector(nyckel)?.focus();
}
const projektHuvudStil=document.createElement('style');
projektHuvudStil.textContent=`
.pjh{display:grid;gap:10px}
.pjh-meta{display:flex;flex-wrap:wrap;gap:6px 18px;align-items:baseline;font-size:14px;color:var(--muted)}.pjh-meta b{color:var(--text);font-weight:600}
.pjh-meta b.pjh-okand{color:var(--warn)}.pjh-meta small{font-size:12px}
#app .pjh .pjh-mal{padding:2px 10px!important;font-size:12px!important;border-radius:999px!important}
.pjh-malsvar{margin:0;font-size:13px;color:var(--muted)}
.pjh-dig{border:1px solid color-mix(in srgb,var(--warn) 45%,transparent);background:color-mix(in srgb,var(--warn) 12%,transparent);border-radius:10px;padding:9px 13px}
.pjh-dig h3{margin:0 0 4px;font-size:15px;color:var(--warn)}.pjh-dig ul{margin:0;padding-left:18px}
.pjh-nu{display:flex;flex-wrap:wrap;gap:4px 12px;align-items:baseline;background:color-mix(in srgb,var(--primary) 12%,transparent);border-radius:10px;padding:9px 13px;font-size:14px}
.pjh-nu b{color:var(--primary)}.pjh-nu small{color:var(--muted)}
.pjo{margin-top:18px;display:grid;gap:10px}
.pjo-flikar{display:flex;flex-wrap:wrap;gap:0;border-bottom:1px solid var(--border)}
/* Temat sätter alla knappar med !important (09-dimmig-mork, 10-projektflikar); flikarna ska se ut som flikar. */
#app .pjo .pjo-flikar button{border:0!important;box-shadow:none!important;border-bottom:2px solid transparent!important;border-radius:0!important;background:none!important;padding:8px 14px!important;margin-bottom:-1px;color:var(--muted)!important;font-weight:500;display:inline-flex;gap:8px;align-items:center}
#app .pjo .pjo-flikar button[aria-selected="true"]{color:var(--text)!important;border-bottom-color:var(--primary)!important;font-weight:600}
.pjo-flikar small{font-variant-numeric:tabular-nums;color:var(--muted);font-weight:400}
.pjo-banor{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:10px}
.pjo-bana{min-width:0;border:1px solid var(--border);border-radius:12px;padding:10px;background:var(--background);display:grid;gap:8px;align-content:start}
.pjo-bana h4{margin:0;display:flex;justify-content:space-between;font-size:13px;text-transform:uppercase;letter-spacing:.05em;color:var(--muted)}
.pjo-post{background:var(--secondary);border:1px solid var(--border);border-radius:8px;padding:8px 10px;display:grid;gap:3px;min-width:0}
.pjo-post b{font-weight:600;overflow-wrap:anywhere}.pjo-post small{color:var(--muted);font-size:12px}
.pjo-tom{color:var(--muted);font-size:13px;margin:0}.pjo-not{color:var(--muted);font-size:13px;margin:0}.pjo-fel{color:var(--bad)}
.pjo-plan{display:grid;gap:12px}.pjo-plan .pjh-dig h4{margin:0 0 6px;font-size:14px}.pjo-nasta{margin:0}
.pjo-kunder{border-top:1px solid var(--border);padding-top:12px;display:grid;gap:6px}.pjo-kunder h4{margin:0;font-size:14px}.pjo-kunder-lank{color:var(--accent)}
.pjo-panel{display:grid;gap:10px}.pjo-panel:focus-visible{outline:2px solid var(--primary);outline-offset:2px;border-radius:8px}
@media(max-width:900px){.pjo-banor{grid-template-columns:minmax(0,1fr)}}
`;
document.head.append(projektHuvudStil);

function projektDatum(v){const d=new Date(v);return Number.isFinite(d.getTime())?d.toLocaleDateString('sv-SE',{day:'numeric',month:'short',timeZone:'Europe/Stockholm'}):'';}
function projektMetaHtml(p,r){
  const pid=p.id,meta=[];
  if(p.phase)meta.push('<span>Fas: <b>'+esc(p.phase)+'</b>'+(p.phase_since?' sedan '+esc(projektDatum(p.phase_since)):'')+'</span>');
  const malLas=typeof projektMalLas==='function'?projektMalLas(pid):null,mal=malLas&&!malLas.fel?projektMalText(malLas.rad):null;
  if(mal)meta.push('<span>Mål: <b'+(mal.okand?' class="pjh-okand"':'')+'>'+esc(mal.tal)+'</b>'+(p.goal_deadline?' före '+esc(projektDatum(p.goal_deadline)):'')+' <small>'+esc(mal.kalla)+'</small></span>');
  else if(p.goal_metric)meta.push('<span>Mål: <b>'+esc(p.goal_metric)+'</b>'+(p.goal_deadline?' före '+esc(projektDatum(p.goal_deadline)):'')+'</span>');
  if(malLas&&!malLas.fel&&malLas.rad)meta.push('<button type="button" class="pjh-mal" data-pj-mal="'+esc(pid)+'">'+(mal?'Ändra mål':'Sätt mätbart mål')+'</button>');
  if(r&&Number.isFinite(Number(r.trolig_total_sek)))meta.push('<span>Trolig total: <b>'+esc(Math.round(Number(r.trolig_total_sek)).toLocaleString('sv-SE'))+' kr</b></span>');
  return meta;
}
// Sidhuvudet visar bara vad Zeus gör nu; fas, mål och det som väntar på dig står under fliken Plan.
function projektHuvudHtml(p){
  const pid=p.id;
  const nu=projektArbetarNu(pid,projektUppdrag(pid));
  const nuHtml=nu.lage==='okand'
    ?(nu.partiell
      ?'<div class="pjh-nu"><b>Okänt vad Zeus arbetar med</b><small>Projektet har fler än '+PROJEKT_UPPDRAG_MAX+' uppdrag och inget aktivt fanns bland de senaste.</small></div>'
      :projektUppdragLas(pid)?.fel
      ?'<div class="pjh-nu"><b>Okänt vad Zeus arbetar med</b><small>Projektets uppdrag kunde inte läsas.</small></div>'
      :'<div class="pjh-nu"><b>Hämtar vad Zeus arbetar med…</b></div>')
    :nu.lage==='kor'
    ?'<div class="pjh-nu"><b>Zeus arbetar nu med:</b><span>'+esc(nu.uppdrag.goal||'Uppdrag utan beskrivning')+'</span><small>startat '+esc(d2Tid(nu.uppdrag.created_at))+(nu.fler>0?' · '+nu.fler+' till körs':'')+'</small></div>'
    :nu.lage==='ko'
    ?'<div class="pjh-nu"><b>Nästa i kön</b><span>'+esc(nu.uppdrag.goal||'Uppdrag utan beskrivning')+'</span><small>'+(nu.fler>0?nu.fler+' till väntar':'väntar på en ledig körning')+'</small></div>'
    :'<div class="pjh-nu"><b>Zeus arbetar inte med projektet just nu</b><small>Inget uppdrag körs eller väntar i kön.</small></div>';
  return '<div class="pjh" aria-label="Projektets läge i korthet">'
    +(typeof projektMalMeddelande==='object'&&projektMalMeddelande&&projektMalMeddelande.pid===pid&&projektMalMeddelande.text?'<p class="pjh-malsvar" role="status">'+esc(projektMalMeddelande.text)+'</p>':'')
    +nuHtml+'</div>';
}
// Planfliken: fas och mål, det som väntar på dig och nästa steg. Okänt sägs ut.
function projektPlanHtml(p){
  const pid=p.id,r=typeof forloppRad==='function'?forloppRad(pid):undefined;
  const meta=projektMetaHtml(p,r),dig=projektVantarPaDig(p,r);
  const nasta=typeof portfoljNastaSteg==='function'?portfoljNastaSteg(p,r,projektUppdragLas(pid)&&!projektUppdragLas(pid).fel?projektUppdragLas(pid):undefined):null;
  return '<div class="pjo-plan">'
    +(meta.length?'<p class="pjh-meta">'+meta.join('')+'</p>':'<p class="pjo-tom">Ingen fas eller mål är satt för projektet än.</p>')
    +(dig.length?'<div class="pjh-dig" role="status"><h4>Väntar på dig · '+dig.length+'</h4><ul>'+dig.map(x=>'<li>'+esc(x)+'</li>').join('')+'</ul></div>':'<p class="pjo-tom">Inget i projektet väntar på dig just nu.</p>')
    +(nasta?'<p class="pjo-nasta"><b>Nästa steg:</b> '+esc(nasta.text)+'</p>':'')
    +'</div>';
}
function projektPostHtml(x){
  const etikett=x.kalla==='uppdrag'?(typeof D2_UPPDRAG==='object'&&D2_UPPDRAG[x.etikett]?D2_UPPDRAG[x.etikett][0]:x.etikett)
    :x.kalla==='tillagg'?(typeof PROJEKT_TILLAGG_STATUS==='object'&&PROJEKT_TILLAGG_STATUS[x.etikett]||x.etikett):x.etikett;
  const kalla={uppdrag:'Uppdrag',systemkarta:'Systemkartan',tillagg:'Tillägg'}[x.kalla]||'';
  return '<article class="pjo-post"><b>'+esc(x.titel)+'</b><small>'+esc([kalla,etikett,x.datum?projektDatum(x.datum):''].filter(Boolean).join(' · '))+'</small></article>';
}
function projektOmradenHtml(p){
  const pid=p.id,val=projektOmradeVal.get(pid)||'plan';
  const karta=projektKarta(pid),tillagg=typeof projektTillaggRader==='function'?projektTillaggRader(pid):undefined;
  const komponenter=karta&&!karta.fel?karta.komponenter:undefined;
  const uppdragLage=projektUppdragLas(pid),uppdrag=uppdragLage&&!uppdragLage.fel?uppdragLage:undefined;
  const poster=projektOmradePoster(pid,uppdrag,komponenter,tillagg);
  const noter=[];
  if(!karta)noter.push('Systemkartan hämtas.');
  else if(karta.fel)noter.push('Systemkartan kunde inte läsas; produktens komponenter är okända, inte tomma.');
  else if(!komponenter)noter.push('Projektet har ingen systemkarta ännu.');
  if(tillagg===undefined)noter.push('Tilläggen kunde inte läsas och är okända.');
  if(!uppdragLage)noter.push('Projektets uppdrag hämtas.');
  else if(uppdragLage.fel)noter.push('Projektets uppdrag kunde inte läsas; pågående och klart arbete är okänt, inte tomt.');
  else if(uppdragLage.partiell)noter.push('Projektet har fler än '+PROJEKT_UPPDRAG_MAX+' uppdrag; talen för uppdrag är minimivärden.');
  const tal=(k,c)=>projektTal(poster[k][c].length,poster.okanda.has(k+'.'+c));
  const antal=k=>k==='plan'?(()=>{const n=projektVantarPaDig(p,typeof forloppRad==='function'?forloppRad(pid):undefined).length;return n?n+' väntar':'';})():k==='support'?'':['byggt','pagar','backlogg'].map(c=>tal(k,c)).join(' · ');
  // Ett område där allt är känt och tomt har inte startat; det sägs med ord, inte som nollor.
  const tomtOmrade=k=>!['byggt','pagar','backlogg','misslyckad'].some(c=>poster[k][c].length)&&!['byggt','pagar','backlogg'].some(c=>poster.okanda.has(k+'.'+c));
  const flikId=k=>'pjo-flik-'+pid+'-'+k,panelId='pjo-panel-'+pid;
  // Flikmönstret: en tabbstopp (den valda fliken), pilar, Home och End flyttar valet (se tangenthanteraren nedan).
  const flikar='<div class="pjo-flikar" role="tablist" aria-label="Projektets flikar">'+Object.keys(PROJEKT_FLIKAR).map(k=>{const a=antal(k);return '<button type="button" role="tab" id="'+esc(flikId(k))+'" aria-controls="'+esc(panelId)+'" tabindex="'+(k===val?0:-1)+'" data-pj-omrade="'+k+'" data-pj-projekt="'+esc(pid)+'" aria-selected="'+(k===val)+'">'+esc(PROJEKT_FLIKAR[k])+(a?' <small>'+esc(a)+'</small>':'')+'</button>';}).join('')+'</div>';
  let innehall;
  if(val==='plan'){
    innehall=projektPlanHtml(p);
  }else if(val==='support'){
    innehall='<p class="tomt">Ingen support är kopplad än. Support är ej igång: Zeus har ännu inget supportområde för projekt, och det läggs till som ett eget beslut för databasen.</p>';
  }else if(val==='marknad'&&tomtOmrade('marknad')){
    innehall='<p class="tomt">Ingen marknad har startat. Marknadsföringen börjar när bygget är levererat och projektet har mandat att publicera.</p>';
  }else if(val==='forsaljning'&&tomtOmrade('forsaljning')){
    innehall='<p class="tomt">Ingen betallänk än. Försäljningen startar när projektet har en betallänk och mandat att ta betalt.</p>'+projektKunderHtml();
  }else{
    const tomt={byggt:val==='produkt'?'Inget verifierat byggt ännu.':'Inget klart ännu.',pagar:'Inget pågår eller väntar på att byggas.',backlogg:val==='produkt'?'Inga tillägg väntar.':'Ingen backlogg registrerad för området.'};
    const okandTom='Okänt: underlaget kunde inte läsas eller hämtas fortfarande.';
    innehall='<div class="pjo-banor">'+Object.keys(PROJEKT_KOLUMNER).map(c=>'<section class="pjo-bana" data-pj-kolumn="'+c+'"><h4><span>'+esc(PROJEKT_KOLUMNER[c])+'</span><span>'+esc(tal(val,c))+'</span></h4>'+(poster[val][c].length?poster[val][c].map(projektPostHtml).join(''):'<p class="pjo-tom">'+esc(poster.okanda.has(val+'.'+c)?okandTom:tomt[c])+'</p>')+'</section>').join('')+'</div>';
    const fel=poster[val].misslyckad.length,felTal=projektTal(fel,!!uppdrag?.partiell);
    if(fel)innehall+='<p class="pjo-not pjo-fel" role="status" data-pj-misslyckade="'+fel+'">'+esc(felTal)+' uppdrag i området misslyckades och räknas inte som pågående. Felet och omkörningen finns under Körningar.</p>';
    if(val==='forsaljning')innehall+=projektKunderHtml();
  }
  return '<section class="d2p pjo" aria-label="Projektets flikar">'+flikar
    +(noter.length&&val!=='plan'?'<p class="pjo-not" role="status">'+esc(noter.join(' '))+'</p>':'')
    +'<div class="pjo-panel" role="tabpanel" id="'+esc(panelId)+'" aria-labelledby="'+esc(flikId(val))+'" tabindex="0">'+innehall+'</div></section>';
}
// Kunder: utskicken (målgrupp, mejl, kampanjer och svar) hör till försäljningen. De läses för hela Zeus,
// inte per projekt, så fliken leder till vyn Kunder i stället för att visa en del av den.
function projektKunderHtml(){
  return '<section class="pjo-kunder"><h4>Kunder</h4><p class="pjo-not">Målgrupp, mejl, kampanjer och svar finns under Kunder.</p><a class="pjo-kunder-lank" href="#outreach">Öppna Kunder →</a></section>';
}
// Valet ritar om projektvyn; fokus läggs tillbaka på den valda fliken så att tangentbordet inte tappar platsen.
function projektValjOmrade(pid,k){
  projektOmradeVal.set(pid,k);
  if(typeof ritaProjektVy==='function')ritaProjektVy();
  document.getElementById('pjo-flik-'+pid+'-'+k)?.focus();
}
document.addEventListener('click',e=>{
  const b=e.target?.closest?.('[data-pj-omrade]');if(!b)return;
  projektValjOmrade(b.dataset.pjProjekt,b.dataset.pjOmrade);
});
document.addEventListener('keydown',e=>{
  const b=e.target?.closest?.('[data-pj-omrade]');if(!b)return;
  const ordning=Object.keys(PROJEKT_FLIKAR),i=ordning.indexOf(b.dataset.pjOmrade);
  const nasta={ArrowRight:ordning[(i+1)%ordning.length],ArrowLeft:ordning[(i-1+ordning.length)%ordning.length],Home:ordning[0],End:ordning[ordning.length-1]}[e.key];
  if(!nasta)return;
  e.preventDefault();
  projektValjOmrade(b.dataset.pjProjekt,nasta);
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
