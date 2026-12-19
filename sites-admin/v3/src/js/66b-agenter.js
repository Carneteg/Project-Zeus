// ---------- v3: Agenter (mockup v7, Tobias 2026-12-19: "vad kan vi göra mer för att det skall bli likt PandaOS?",
// steg 2, ja 06:30 "ja till din plan, kör") ----------
// En sida med en ruta per AI-modell (puls när den arbetar, senast aktiv, dagens anrop och kostnad) och dagens logg,
// och en sida per modell (#agenter/<leverantör>) med vad den har gjort i dag. Källan är Växelns anropslogg
// zeus_vaxel_log, läst med SELECT under ägarens inloggning (RLS). Samma regler som Idag (66-idag.js): hoppad är inget
// arbete; en reservation yngre än 15 min pågår; kostnad räknas bara för avslutade anrop (klar, fel), eftersom Växeln
// skriver reservationens maxbelopp redan vid reservationen. Okänt visas som okänt, aldrig 0. Sidan styr ingenting:
// den visar bara (ingen paus- eller startknapp; sådant finns i Växeln och kräver dess spärrar).
const AGENT_GRANS=1000;
const AGENT_PROVIDER_RE=/^[a-z0-9_]{1,40}$/;
const agentLas=()=>lasVy('zeus_vaxel_log',CK_SCHEMAS.vaxel,q=>q.neq('status','hoppad').order('created_at',{ascending:false}).limit(AGENT_GRANS)).catch(()=>null);
const agentKlocka=iso=>{if(!iso)return '–';const d=new Date(iso);return Number.isNaN(d.getTime())?'–':d.toLocaleTimeString('sv-SE',{hour:'2-digit',minute:'2-digit'});};
// Samma regel som Idag: en reservation yngre än IDAG_PAGAR_MS pågår; en äldre är inte avslutad (Växeln gör om den till osaker senare).
const agentPagar=(r,nu)=>r.status==='reserverad'&&nu-Date.parse(r.created_at)<IDAG_PAGAR_MS;
function agentStatusText(r,nu=Date.now()){
 if(r.status==='reserverad')return agentPagar(r,nu)?'pågår':'inte avslutat';
 if(r.status==='klar')return 'klar';
 if(r.status==='fel')return 'misslyckades';
 if(r.status==='osaker')return 'osäkert utfall';
 return String(r.status||'okänt läge');
}
// Raderna sedan midnatt, och om dagen är komplett: når läsningen taket och den äldsta raden är från i dag kan fler
// anrop i dag finnas, och då är antal och summa golv ("minst").
function agentIdag(rader,nu=Date.now()){
 const start=idagMidnatt(nu);
 const idag=(rader||[]).filter(r=>r&&r.status!=='hoppad'&&typeof r.provider==='string'&&Date.parse(r.created_at)>=start);
 const sista=Array.isArray(rader)&&rader.length?Date.parse(rader[rader.length-1]?.created_at):NaN;
 const minst=Array.isArray(rader)&&rader.length>=AGENT_GRANS&&(!Number.isFinite(sista)||sista>=start);
 return {idag,minst};
}
function agentLista(rader,nu=Date.now()){
 // nu skickas vidare överallt, så att en körning som passerar midnatt räknar mot samma tidpunkt.
 const lage=idagModeller(rader,nu),{idag,minst}=agentIdag(rader,nu);
 return lage.map(m=>{
  const egna=idag.filter(r=>r.provider===m.provider),k=idagKostnad(egna,nu);
  return {...m,idagAntal:egna.length,kostnad:k,pagar:egna.filter(r=>agentPagar(r,nu)).length,ejAvslutat:egna.filter(r=>r.status==='reserverad'&&!agentPagar(r,nu)).length,minst};
 });
}
function agentLageText(m){
 const t={arbetar:'Arbetar nu',nyss:'Aktiv nyss',vilar:'Vilar'}[m.lage]||'Okänt läge';
 return m.lage==='arbetar'?t:t+' · senast '+ckSedanText(m.senastIso);
}
// Kostnaden för avslutade anrop, med samma regel som Idag (idagBeloppText): okänd när inget belopp är känt men anrop har
// okänd debitering (osaker, eller klar/fel utan läsbart belopp), annars minst när något saknas. Pågående anrop har ännu
// ingen kostnad.
function agentKostnadText(k,minst){return idagBeloppText(k.summa,k.kanda,k.utan,minst);}
function agentIkon(m){
 return '<span class="ag-ikon" style="--nod:'+ckFarg(m.provider)+'">'+(m.lage==='arbetar'?'<span class="ay-nod-puls" aria-hidden="true"></span>':'')
  +'<span class="ag-ikon-bokstav" data-lage="'+esc(m.lage)+'" aria-hidden="true">'+esc(String(m.namn).slice(0,1).toUpperCase())+'</span></span>';
}
function agentLoggHtml(rader,visaModell,nu=Date.now()){
 if(!rader.length)return '<p class="dampad">Inga anrop i dag.</p>';
 return '<ol class="ag-logg">'+rader.map(r=>{
  const avslutad=IDAG_KOSTNAD_KLAR.has(r.status),k=Number(r.kostnad_sek);
  return '<li style="--nod:'+ckFarg(r.provider)+'"><span class="dampad ag-tid">'+esc(agentKlocka(r.created_at))+'</span>'
   +(visaModell?'<b>'+esc(idagModellNamn(r.provider))+'</b>':'')
   +'<span>'+esc(idagKlassText(r.klass))+'</span>'
   +'<span class="ag-status" data-status="'+esc(r.status==='reserverad'&&!agentPagar(r,nu)?'inte-avslutat':String(r.status||''))+'">'+esc(agentStatusText(r,nu))+'</span>'
   +'<span class="dampad ag-kr">'+(avslutad&&r.kostnad_sek!==null&&r.kostnad_sek!==''&&Number.isFinite(k)?esc(kr(k)):avslutad||r.status==='osaker'?'kostnad okänd':'reserverat')+'</span></li>';
 }).join('')+'</ol>';
}
const AGENT_OKANT='<p class="dampad" role="status">Växelns anropslogg kunde inte läsas, så agenternas läge, arbete och kostnad är okända.</p>';
function agenterHtml(rader,nu=Date.now()){
 // Sidhuvudet bär redan sidans beskrivning (RUTTER i 10-rutter.js), så ingen egen inledning här.
 let h='<div class="ag" data-agenter>';
 if(rader===null)return h+'<section class="kort">'+AGENT_OKANT+'</section></div>';
 const lista=agentLista(rader,nu),{idag,minst}=agentIdag(rader,nu);
 if(!lista.length)return h+'<section class="kort"><p class="tom">Inga anrop i loggen.</p></section></div>';
 h+='<ul class="ag-rutnat">'+lista.map(m=>'<li><a class="kort ag-kort" data-lage="'+esc(m.lage)+'" href="#agenter/'+esc(m.provider)+'">'+agentIkon(m)
  +'<span class="ag-kort-text"><b>'+esc(m.namn)+'</b><span class="dampad">'+esc(m.modell||'okänd modell')+'</span>'
  +'<span class="ag-lage">'+esc(agentLageText(m))+(m.lage==='arbetar'?'<span class="ay-vag" aria-hidden="true"><i></i><i></i><i></i></span>':'')+'</span>'
  +'<small class="dampad">I dag: '+(minst?'minst ':'')+esc(String(m.idagAntal))+' anrop · '+esc(agentKostnadText(m.kostnad,minst))+'</small></span></a></li>').join('')+'</ul>';
 h+='<section class="kort" id="agentLogg" aria-labelledby="agentLoggRubrik"><h2 id="agentLoggRubrik">Loggen i dag</h2>'
  +(minst?'<p class="dampad">Fler anrop i dag än de '+esc(String(AGENT_GRANS))+' som lästes; de äldsta syns inte.</p>':'')
  +agentLoggHtml(idag.slice(0,100),true,nu)+(idag.length>100?'<p class="dampad">Visar de 100 senaste av '+esc(String(idag.length))+(minst?' eller fler':'')+'.</p>':'')
  +'<p class="dampad" style="font-size:12px">Ur Växelns anropslogg. Överhoppade anrop räknas inte som arbete. Kostnad räknas för avslutade anrop. <a href="#zeus/vaxeln">Växeln →</a></p></section></div>';
 return h;
}
function agentHtml(rader,provider,nu=Date.now()){
 const tillbaka='<p><a href="#agenter">← Alla agenter</a></p>';
 if(rader===null)return '<div class="ag" data-agent>'+tillbaka+'<section class="kort">'+AGENT_OKANT+'</section></div>';
 const m=agentLista(rader,nu).find(x=>x.provider===provider);
 if(!m)return '<div class="ag" data-agent>'+tillbaka+'<section class="kort"><p class="tom" role="status">Agenten '+esc(idagModellNamn(provider))+' har inga anrop bland de '+esc(String(AGENT_GRANS))+' senaste i Växelns logg.</p></section></div>';
 const {idag,minst}=agentIdag(rader,nu),egna=idag.filter(r=>r.provider===provider);
 const perKlass=new Map();for(const r of egna)perKlass.set(idagKlassText(r.klass),(perKlass.get(idagKlassText(r.klass))||0)+1);
 const ruta=(etikett,varde)=>'<div class="ag-ruta"><span class="dampad">'+esc(etikett)+'</span><b>'+esc(varde)+'</b></div>';
 const k=m.kostnad;
 return '<div class="ag" data-agent="'+esc(provider)+'">'+tillbaka+'<div class="ag-delad">'
  +'<section class="kort ag-huvud ay-sidokort" data-lage="'+esc(m.lage)+'" aria-labelledby="agentRubrik"><div class="ag-huvud-rad">'+agentIkon(m)
  +'<div><h2 id="agentRubrik">'+esc(m.namn)+'</h2><span class="dampad">'+esc(m.modell||'okänd modell')+'</span>'
  +'<span class="ag-lage">'+esc(agentLageText(m))+(m.lage==='arbetar'?'<span class="ay-vag" aria-hidden="true"><i></i><i></i><i></i></span>':'')+'</span></div></div>'
  +'<div class="ag-rutor">'+ruta('Senast aktiv',m.senastIso?ckSedanText(m.senastIso):'okänt')+ruta('Anrop i dag',(minst?'minst ':'')+m.idagAntal)
  +ruta('Kostnad i dag',agentKostnadText(k,minst))+'</div>'
  +'<p class="dampad">Kostnaden gäller avslutade anrop.'+(m.pagar?' '+esc(String(m.pagar))+' anrop pågår och har ingen kostnad ännu.':'')+(m.ejAvslutat?' '+esc(String(m.ejAvslutat))+(m.ejAvslutat===1?' anrop är inte avslutat':' anrop är inte avslutade')+' och har ingen kostnad ännu.':'')
  +(k.utan?' '+esc(String(k.utan))+' anrop har okänd kostnad (osäkert utfall eller saknat belopp) och ingår inte i summan.':'')+'</p>'
  +(perKlass.size?'<h3 class="ay-sidorubrik">Uppgifter i dag</h3><ul class="ag-klasser">'+[...perKlass.entries()].sort((a,b)=>b[1]-a[1]).map(([t,n])=>'<li><span>'+esc(t)+'</span><b>'+esc(String(n))+'</b></li>').join('')+'</ul>':'')
  +'<p class="idag-lankar"><a href="#zeus/vaxeln">Modellval och priser i Växeln →</a></p></section>'
  +'<section class="kort" aria-labelledby="agentLoggRubrik"><h2 id="agentLoggRubrik">Det här har '+esc(m.namn)+' gjort i dag</h2>'
  +agentLoggHtml(egna.slice(0,100),false,nu)+(egna.length>100?'<p class="dampad">Visar de 100 senaste av '+esc(String(egna.length))+'.</p>':'')+'</section></div></div>';
}
async function vyAgenter(_projekt,detalj){
 const nr=sekvNy('agenter'),provider=detalj?.typ==='agent'?detalj.id:null;
 const rader=await agentLas();
 if(!sekvAktuell('agenter',nr)||aktuellRutt?.id!=='agenter')return;
 $('vy').innerHTML=provider?agentHtml(rader,provider):agenterHtml(rader);
}
