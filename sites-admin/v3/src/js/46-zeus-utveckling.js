// ---------- v3: Zeus · systemet → Utveckling av Zeus ----------
// Bygglogg och arbetsläge (zeus_arbetslage med Zeus egna ägarbeslut ovanpå, byggkedjan och felkön),
// förslag och rådet (zeus_bestallning_*, zeus_bygg_*, zeus_eskalering_svara), Zeus egna uppdrag
// (agent_tasks i Zeus arbetsyta), Utveckla Zeus (zeus_bygguppdrag_skapa), AI-arbete och systemhälsa.
// Samma källor, RPC:er och regler som nuvarande sidas 26b, 23, 14a, 27, 02 och 03. Varje källa läses
// för sig; en källa som inte kan läsas visas som okänd, aldrig som tom eller OK. Bara Zeus egna rader
// visas: ägarbeslut utan projekt, felkö och råd i arbetsytan zeus och uppdrag i Zeus arbetsyta.
const UTV_V3={
 arbetslage:@contract("views/zeus_arbetslage.row.schema.json"),
 agarbeslut:@contract("views/zeus_agarbeslut.row.schema.json"),
 bestallning:@contract("views/zeus_bestallning_status.row.schema.json"),
 eskalering:@contract("views/zeus_eskaleringar_oppna.row.schema.json"),
 bygg:@contract("views/zeus_bygg_status.row.schema.json"),
 bygguppdrag:@contract("views/zeus_bygguppdrag.row.schema.json"),
 radStatus:@contract("views/zeus_rad_status.row.schema.json"),
 radKatalog:@contract("views/zeus_rad_katalog.row.schema.json"),
 skapaArgs:@contract("rpc/zeus_bestallning_skapa.args.schema.json"),
 skapaSvar:@contract("rpc/zeus_bestallning_skapa.response.schema.json"),
 andraArgs:@contract("rpc/zeus_bestallning_andra.args.schema.json"),
 andraSvar:@contract("rpc/zeus_bestallning_andra.response.schema.json"),
 stoppaArgs:@contract("rpc/zeus_bestallning_stoppa.args.schema.json"),
 stoppaSvar:@contract("rpc/zeus_bestallning_stoppa.response.schema.json"),
 godkannArgs:@contract("rpc/zeus_bygg_godkann.args.schema.json"),
 godkannSvar:@contract("rpc/zeus_bygg_godkann.response.schema.json"),
 startaArgs:@contract("rpc/zeus_bygg_starta.args.schema.json"),
 startaSvar:@contract("rpc/zeus_bygg_starta.response.schema.json"),
 aterkallaArgs:@contract("rpc/zeus_bygg_aterkalla.args.schema.json"),
 aterkallaSvar:@contract("rpc/zeus_bygg_aterkalla.response.schema.json"),
 eskArgs:@contract("rpc/zeus_eskalering_svara.args.schema.json"),
 eskSvar:@contract("rpc/zeus_eskalering_svara.response.schema.json"),
 byggArgs:@contract("rpc/zeus_bygguppdrag_skapa.args.schema.json"),
 byggSvar:@contract("rpc/zeus_bygguppdrag_skapa.response.schema.json"),
 utfall:@contract("views/zeus_uppdrag_utfall.row.schema.json")
};
// schemaCheck prövar inte "not" och "exclusiveMinimum"; de läses här ur samma kontrakt.
function utvKontraktExtra(s,args){
 return Object.entries(s.properties||{}).every(([k,p])=>{const v=args[k];if(v===null||v===undefined)return true;
  if(p.not?.pattern&&typeof v==='string'&&new RegExp(p.not.pattern).test(v))return false;
  if(p.exclusiveMinimum!==undefined&&typeof v==='number'&&!(v>p.exclusiveMinimum))return false;
  return true;});
}
const utvGiltig=(s,args)=>schemaCheck(s,args)&&utvKontraktExtra(s,args);
// ---- bygglogg (26b) och arbetsläge (23) ----
const UTV_KOLUMNER={byggt:'Byggt',pagar:'Pågår',dig:'Väntar på dig',backlogg:'Backlogg',blockerat:'Blockerat'};
const UTV_VISA=6,UTV_LEV_DAGAR=7,UTV_LEV_VISA=12;
const UTV_ANSVARIG={claude:'Claude',codex:'Codex',tobias:'Du'};
const UTV_CI={gron:'CI grön',rod:'CI röd',kor:'CI körs',okand:'CI okänd'};
const UTV_PR={oppen:'öppen',utkast:'utkast',mergad:'mergad',stangd:'stängd'};
const UTV_OMRADE_ORD={Drift:'Kör'};
const UTV_BESLUT_TYP={merge_pr:'Merga PR',drift_migration:'Kör migration',ovrigt:'Beslut'};
function utvKolumnArbetslage(r){
 const l=String(r?.lage||'');
 if(l==='klar')return 'byggt';
 if(l==='stoppad'||r?.ansvarig==='tobias')return 'dig';
 if(l==='ej_paborjad')return 'backlogg';
 return 'pagar';
}
// Byggkedjans läge per post (14a utvLage), sedan samma kolumn som bygglogg (26b).
function utvKarnaLage(typ,r){
 const s=String(r?.status||'').toLowerCase();
 if(typ==='bestallning'){
  if(s==='levererad')return r.commit_sha&&r.tester_ok===true?'byggt':'blockerat';
  if(s==='bygge')return 'pagar';
  if(['eskalerad','stoppad'].includes(s))return 'blockerat';
  return 'nasta';
 }
 return s==='fel'?'blockerat':'nasta';
}
const utvKarnaKolumn=l=>({byggt:'byggt',pagar:'pagar',nasta:'backlogg',blockerat:'blockerat'})[l]||'backlogg';
function utvKarnaPoster(bestallningar,bygguppdrag){
 return [...bestallningar.map(r=>({typ:'bestallning',r})),...bygguppdrag.map(r=>({typ:'bygguppdrag',r}))].map(({typ,r})=>({
  lage:utvKarnaLage(typ,r),titel:r.titel||'Namnlöst bygguppdrag',ansvarig:typ==='bygguppdrag'?r.byggare||'Ej tilldelad':'Zeus byggkedja',datum:r.updated_at||r.created_at||null
 })).sort((a,b)=>new Date(b.datum||0)-new Date(a.datum||0));
}
// Arbetsläget med Zeus egna ägarbeslut ovanpå (23 arbetslageMedBeslut). Läses inte beslut blir raderna som synken skrev dem.
function utvMedBeslut(rader,beslut){
 if(!Array.isArray(beslut))return rader;
 const oppna=beslut.filter(b=>b&&(b.status==='vantar'||b.status==='ja'));
 const prFraga=nr=>oppna.find(b=>b.pr_nummer!=null&&Number(b.pr_nummer)===Number(nr));
 const ut=rader.map(r=>{
  const b=r.pr!=null&&r.lage!=='klar'?prFraga(r.pr):null;if(!b)return r;
  return b.status==='vantar'
   ?{...r,lage:'vantar',ansvarig:'tobias',vantar_pa:'Ditt svar i beslutskön',nasta:'Om du säger ja: '+b.vid_ja,beslut:'vantar'}
   :{...r,lage:'vantar',ansvarig:'claude',vantar_pa:'Inget från dig: ditt ja verkställs',nasta:r.ci==='gron'?'Mergas nu':'Mergas när CI är grön',beslut:'ja'};
 });
 const prs=new Set(rader.filter(r=>r.pr!=null).map(r=>Number(r.pr)));
 oppna.filter(b=>b.status==='vantar'&&!(b.pr_nummer!=null&&prs.has(Number(b.pr_nummer)))).forEach(b=>ut.push({
  nyckel:'beslut-'+b.id,typ:'beslut',lage:'stoppad',sak:b.rubrik,omrade:UTV_BESLUT_TYP[b.typ]||'Beslut',ansvarig:'tobias',
  vantar_pa:'Ditt svar i beslutskön',nasta:'Om du säger ja: '+b.vid_ja,ordning:-1,beslut:'vantar'}));
 return ut;
}
function utvArbetslageSammanfattning(rader){
 const n=l=>rader.filter(r=>r.lage===l).length;
 const dig=rader.filter(r=>r.lage!=='klar'&&r.ansvarig==='tobias').length;
 return n('pagar')+' pågår, '+n('vantar')+' väntar och '+n('stoppad')+' är stoppade. Frågor till dig räknas separat ur beslutskön.';
}
function utvPoster(arbetslage,karna,felko){
 const ut=[];
 for(const r of arbetslage)ut.push({kolumn:utvKolumnArbetslage(r),sak:r.sak,omrade:UTV_OMRADE_ORD[r.omrade]||r.omrade||'Övrigt',ansvarig:r.ansvarig,vantar_pa:r.vantar_pa,nasta:r.nasta,pr:r.pr,pr_lage:r.pr_lage,lank:r.lank,ci:r.ci,beslut:r.beslut||null,ordning:Number(r.ordning)||0,datum:r.andrad_at||r.synkad_at||null,levererad:r.andrad_at||null});
 for(const p of karna)ut.push({kolumn:utvKarnaKolumn(p.lage),sak:p.titel,omrade:'Byggkedjan',ansvarig:null,utforare:p.ansvarig,vantar_pa:null,nasta:null,ordning:0,datum:p.datum,levererad:p.datum});
 for(const f of felko)ut.push({kolumn:'blockerat',sak:f.mal||'Fastnat uppdrag',omrade:'Kör',ansvarig:null,vantar_pa:f.felko_orsak||null,nasta:null,ordning:0,datum:f.felko_at||null});
 return ut;
}
// Kolumner vars tal inte är verifierade visas som okända, aldrig som en verifierad nolla.
function utvOkanda(arbetslageOkant,karnaOkand,felkoOkand){
 const ut=new Set();
 if(arbetslageOkant)['byggt','pagar','dig','backlogg'].forEach(k=>ut.add(k));
 if(karnaOkand)['byggt','pagar','backlogg','blockerat'].forEach(k=>ut.add(k));
 if(felkoOkand)ut.add('blockerat');
 return ut;
}
const utvTal=(n,okand)=>!okand?String(n):n?'minst '+n:'okänt';
function utvSortera(kolumn,poster){
 const lista=poster.filter(p=>p.kolumn===kolumn);
 if(kolumn==='byggt'||kolumn==='blockerat')return lista.sort((a,b)=>String(b.datum||'').localeCompare(String(a.datum||'')));
 return lista.sort((a,b)=>a.ordning-b.ordning);
}
// Levererat: byggda poster med en verklig leveranstid inom fönstret. Synktiden är ingen leveranstid.
function utvLevererat(poster,nu,dagar){
 const grans=nu-dagar*864e5,inom=[];let utanDatum=0;
 for(const p of poster){
  if(p.kolumn!=='byggt')continue;
  const t=p.levererad?new Date(p.levererad).getTime():NaN;
  if(Number.isNaN(t)){utanDatum++;continue;}
  if(t>=grans&&t<=nu+36e5)inom.push(p);
 }
 inom.sort((a,b)=>new Date(b.levererad).getTime()-new Date(a.levererad).getTime());
 return {inom,utanDatum};
}
const utvGithub=u=>/^https:\/\/github\.com\//.test(safeUrl(u))?safeUrl(u):'';
function utvPrLank(p,medLage=true){
 const u=p.pr?utvGithub(p.lank):'';
 return u?'<a href="'+esc(u)+'" target="_blank" rel="noopener noreferrer">#'+esc(p.pr)+(medLage&&p.pr_lage?' · '+esc(UTV_PR[p.pr_lage]||p.pr_lage):'')+'</a>':'';
}
function utvPostKort(p,prio){
 const ansvarig=p.ansvarig?'<span'+(p.ansvarig==='tobias'?' class="utv-du"':'')+'>'+esc(UTV_ANSVARIG[p.ansvarig]||p.ansvarig)+'</span>':p.utforare?'<span>'+esc(p.utforare)+'</span>':'';
 const ci=p.ci?'<span>'+esc(UTV_CI[p.ci]||p.ci)+'</span>':'';
 const datum=p.kolumn==='byggt'&&p.datum?'<span>'+esc(tid(p.datum))+'</span>':'';
 const beslut=p.beslut?'<a href="#beslut">'+(p.beslut==='vantar'?'Svara i beslutskön':'Ja · verkställs')+'</a>':'';
 const rad=(etikett,v)=>v?'<span><span class="dampad">'+esc(etikett)+':</span> '+esc(v)+'</span>':'';
 return '<li><b>'+(prio?'<span class="dampad num">'+prio+'.</span> ':'')+esc(p.sak)+'</b><span class="dampad utv-meta">'+[esc(p.omrade),ansvarig,utvPrLank(p),ci,datum,beslut].filter(Boolean).join(' · ')+'</span>'+rad('Väntar på',p.vantar_pa)+rad(p.kolumn==='byggt'?'Utfall':'Nästa',p.nasta)+'</li>';
}
const UTV_BANFARG={byggt:'ok',pagar:'lank',backlogg:'dampad'};
function utvBana(kolumn,poster,tomText,okand){
 const lista=utvSortera(kolumn,poster),prio=kolumn==='backlogg',kort=(p,i)=>utvPostKort(p,prio?i+1:0);
 const resten=lista.slice(UTV_VISA);
 return '<div class="roadmap-kolumn"><h3 class="roadmap-rubrik '+UTV_BANFARG[kolumn]+'">'+esc(UTV_KOLUMNER[kolumn])+' · '+esc(utvTal(lista.length,okand))+'</h3><ul>'
  +(lista.length?lista.slice(0,UTV_VISA).map(kort).join(''):'<li class="dampad">'+esc(okand?'Okänt: underlaget kunde inte läsas.':tomText)+'</li>')+'</ul>'
  +(resten.length?'<details><summary>Visa alla '+lista.length+'</summary><ul>'+resten.map((p,i)=>kort(p,i+UTV_VISA)).join('')+'</ul></details>':'')+'</div>';
}
let utvOmrade='alla',utvData=null;
function ritaBygglogg(d){
 const alOkant=!!d.arbetslage.fel,karnaOkand=!!(d.bestallning.fel||d.bygguppdrag.fel),felkoOkand=!!d.felko.fel;
 const beslut=d.agarbeslut.fel?null:d.agarbeslut.data;
 const ko=d.beslutsko||{data:[],fel:'Beslutskön kunde inte läsas'};
 const fragor=ko.fel?[]:sorteraKo(ko.data);
 const al=alOkant?[]:utvMedBeslut([...d.arbetslage.data],beslut).sort((a,b)=>Number(a.ordning)-Number(b.ordning));
 const karna=karnaOkand?[]:utvKarnaPoster(d.bestallning.data,d.bygguppdrag.data);
 const alla=utvPoster(al,karna,felkoOkand?[]:d.felko.data);
 const omraden=[...new Set(alla.map(p=>p.omrade).filter(Boolean))].sort((a,b)=>a.localeCompare(b,'sv'));
 if(utvOmrade!=='alla'&&!omraden.includes(utvOmrade))utvOmrade='alla';
 const poster=utvOmrade==='alla'?alla:alla.filter(p=>p.omrade===utvOmrade);
 const n={byggt:0,pagar:0,dig:0,backlogg:0,blockerat:0};for(const p of poster)n[p.kolumn]++;
 const okanda=utvOkanda(alOkant,karnaOkand,felkoOkand);
 n.dig=fragor.length;if(ko.fel)okanda.add('dig');else okanda.delete('dig');
 const notiser=[];
 if(alOkant)notiser.push('Arbetsläget kunde inte läsas, så pågående arbete och backlogg är okända, inte tomma.');
 else if(!d.arbetslage.data.length)notiser.push('Synkjobbet har inte skrivit något arbetsläge än.');
 else{
  const senast=d.arbetslage.data.reduce((m,r)=>String(r.synkad_at||'')>m?String(r.synkad_at):m,'');
  const alder=senast?(Date.now()-new Date(senast).getTime())/36e5:Infinity;
  notiser.push(utvArbetslageSammanfattning(al)+' Synkat '+(tid(senast)||'okänt')+'.'+(alder>3?' Synken är äldre än tre timmar; läget kan ha ändrats.':''));
 }
 if(d.agarbeslut.fel)notiser.push('Beslutens arbetsstatus kunde inte läsas.');
 if(ko.fel)notiser.push('Beslutskön kunde inte läsas; antalet är okänt.');
 if(karnaOkand)notiser.push('Zeus byggkedja kunde inte läsas och är okänd, inte tom.');
 if(felkoOkand)notiser.push('Fastnade uppdrag kunde inte läsas och är okända, inte noll.');
 const dig=utvSortera('dig',poster),blockerat=utvSortera('blockerat',poster);
 const lev=utvLevererat(poster,Date.now(),UTV_LEV_DAGAR),levOkand=okanda.has('byggt');
 const levPost=p=>'<li><span class="num dampad">'+esc(tid(p.levererad))+'</span><span class="vad">'+(utvPrLank(p,false)?utvPrLank(p,false)+' ':'')+esc(p.sak)+'</span></li>';
 let h='<section class="kort utv-dig" id="utvDig"><h2>Väntar på dig · '+esc(utvTal(fragor.length,!!ko.fel))+'</h2>'
  +'<p class="dampad">Samma beslutskö som Hem, för Zeus och alla projekt.</p>'
  +(fragor.length?'<ul>'+fragor.slice(0,UTV_VISA).map(p=>'<li><b>'+esc(p.rubrik)+'</b> · <a href="#beslut">Svara i beslutskön</a></li>').join('')+'</ul>'
   :'<p class="dampad">'+(ko.fel?'Okänt: beslutskön kunde inte läsas.':'Inget väntar på dig just nu.')+'</p>')+'</section>';
 h+='<section class="kort" id="bygglogg"><h2>Bygglogg och arbetsläge</h2><p class="dampad" aria-live="polite">'+esc(notiser.join(' '))+'</p>'
  +'<section class="rutnat utv-tal" aria-label="Bygglogg i siffror">'+Object.keys(UTV_KOLUMNER).filter(k=>k!=='dig').map(k=>'<div class="siffra"><div class="etikett">'+esc(UTV_KOLUMNER[k])+'</div><div class="varde">'+esc(utvTal(n[k],okanda.has(k)))+'</div></div>').join('')+'</section>'
  +(omraden.length>1?'<div class="filter" role="group" aria-label="Filtrera på område">'+['alla',...omraden].map(o=>'<button type="button" data-utv-omrade="'+esc(o)+'" aria-pressed="'+(o===utvOmrade)+'">'+esc(o==='alla'?'Alla':o)+'</button>').join('')+'</div>':'')
  +'<div class="roadmap utv-banor">'+utvBana('byggt',poster,'Inget mergat eller levererat den senaste veckan.',okanda.has('byggt'))+utvBana('pagar',poster,'Inget pågår just nu.',okanda.has('pagar'))+utvBana('backlogg',poster,'Backloggen är tom. Lägg till steg i docs/arbetslage.json.',okanda.has('backlogg'))+'</div>'
  +(dig.length?'<h3>Stoppat eller ägarberoende arbete</h3><p class="dampad">Arbetsstatus; dessa rader räknas inte som frågor. Svarbara frågor visas ovan.</p><ul class="utv-lista">'+dig.map(p=>utvPostKort(p,0)).join('')+'</ul>':'')
  +'<h3>Levererat senaste '+UTV_LEV_DAGAR+' dagarna · '+esc(utvTal(lev.inom.length,levOkand))+'</h3>'
  +(lev.inom.length?'<ul class="handelser">'+lev.inom.slice(0,UTV_LEV_VISA).map(levPost).join('')+'</ul>'+(lev.inom.length>UTV_LEV_VISA?'<details><summary>Visa alla '+lev.inom.length+'</summary><ul class="handelser">'+lev.inom.slice(UTV_LEV_VISA).map(levPost).join('')+'</ul></details>':'')
   :'<p class="dampad">'+(levOkand?'Okänt: underlaget för det byggda kunde inte läsas.':'Inget levererat de senaste '+UTV_LEV_DAGAR+' dagarna.')+'</p>')
  +(lev.utanDatum?'<p class="dampad">'+lev.utanDatum+' byggda poster saknar datum och visas inte i listan.</p>':'')
  +(blockerat.length||okanda.has('blockerat')?'<h3>Blockerat · '+esc(utvTal(blockerat.length,okanda.has('blockerat')))+'</h3>'+(blockerat.length?'<ul class="utv-lista">'+blockerat.slice(0,UTV_VISA).map(p=>utvPostKort(p,0)).join('')+'</ul>':'<p class="dampad">Okänt: underlaget kunde inte läsas.</p>'):'');
 return h+'</section>';
}
// ---- förslag och rådet (02, 03) ----
const UTV_BEST_STATUS={utvardering:'Utvärdering pågår',vantar_godkannande:'Väntar ditt godkännande',godkand:'Godkänd för bygge',bygge:'Bygge pågår',levererad:'Levererad',eskalerad:'Eskalering väntar på dig',stoppad:'Stoppad'};
const UTV_ESK={budget_slut:'Budgeten tog slut',ronder_slut:'Rondtaket nåddes',tester_roda:'Leveranstesterna är röda',godkannande_aterkallat:'Bygggodkännandet återkallades'};
const UTV_RAD_STATUS={vantar:'I kö',experterna:'Expertskills arbetar',domaren:'Domaren granskar'};
const utvTillgangligaSkills=k=>k.filter(s=>s.roll==='expert'&&s.aktiv&&s.tillatna_arbetsytor.includes('zeus'));
let utvForslagOsaker=false;
const utvFalt=(namn,etikett,falt)=>'<label for="'+namn+'">'+esc(etikett)+'</label>'+falt.replace('<input','<input id="'+namn+'"').replace('<textarea','<textarea id="'+namn+'"');
// pref ger knapparnas data-attribut: utv här, lev i beslutskön (58-leverans.js).
function utvBestallningKort(r,pref='utv'){
 return '<article class="beslut niva-zeus"><div class="huvud"><span class="chip '+(r.status==='levererad'?'projekt':['eskalerad','vantar_godkannande'].includes(r.status)?'hog':'zeus')+'">'+esc(UTV_BEST_STATUS[r.status]||'Okänd status')+'</span><b>'+esc(r.titel||'Beställning')+'</b><span class="nar">'+esc(tid(r.updated_at))+'</span></div><div class="kropp">'+utvBestallningInnehall(r,pref)+'</div></article>';
}
function utvBestallningInnehall(r,pref='utv'){
 const aktiv=!['levererad','stoppad'].includes(r.status),godkann=r.status==='vantar_godkannande'&&r.bedomning_id&&r.sha,starta=r.status==='godkand'&&r.godkannande_id&&r.godkannande_status==='giltig',andra=['vantar_godkannande','eskalerad'].includes(r.status);
 const id=esc(r.bestallning_id),budget=esc(r.budget_sek!=null?r.budget_sek:'10');
 let h='<p class="dampad">'+esc((r.ronder||0)+' / '+(r.ronder_max||'–')+' ronder · förbrukat '+kr(r.forbrukat_sek))+'</p>';
 if(r.utlatande_kod)h+='<p>Rådets rekommendation: <b>'+esc(r.utlatande_kod)+'</b>'+(r.sakerhet?' · säkerhet '+esc(r.sakerhet):'')+'</p>';
 if(r.godkannande_status)h+='<p>Bygggodkännande: <b>'+(r.godkannande_status==='giltig'?'giltigt':'återkallat')+'</b>'+(r.budget_sek!=null?' · budget '+esc(kr(r.budget_sek)):'')+'</p>';
 if(r.branch||r.commit_sha)h+='<p>Leverans: '+esc(r.branch||'gren saknas')+' · <code>'+esc(r.commit_sha||'commit saknas')+'</code>'+(r.tester_ok===true?' · tester gröna':r.tester_ok===false?' · tester röda':'')+'</p>';
 if(godkann)h+='<details><summary>Godkänn exakt version</summary><form class="formular" data-'+pref+'-form="godkann" data-id="'+esc(r.bedomning_id)+'" data-sha="'+esc(r.sha)+'"><p class="dampad">Version '+esc(String(r.utlatande_version||'–'))+' · SHA <code class="utv-sha">'+esc(r.sha)+'</code></p>'
  +'<label>Omfattning (vad ska byggas?)<textarea name="omfattning" minlength="10" maxlength="4000" required></textarea></label><label>Budget (kr)<input name="budget" type="number" min="0.01" max="500" step="0.01" value="'+budget+'" required></label>'
  +'<label>Motivering (krävs när rådet inte säger KÖR)<textarea name="motivering" maxlength="2000"></textarea></label><div class="rad"><button type="submit" class="primar">Godkänn versionen</button></div></form></details>';
 if(starta)h+='<details><summary>Starta godkänt bygge</summary><form class="formular" data-'+pref+'-form="starta" data-id="'+esc(r.godkannande_id)+'"><label>Mål (vad ska levereras?)<textarea name="mal" minlength="10" maxlength="4000" required></textarea></label><label>Budget för detta bygge (kr)<input name="budget" type="number" min="0.01" max="500" step="0.01" value="'+budget+'" required></label><div class="rad"><button type="submit" class="primar">Starta bygge</button></div></form></details>';
 if(andra)h+='<details><summary>Ändra och starta ny granskningsrond</summary><form class="formular" data-'+pref+'-form="andra" data-id="'+id+'"><label>Ny fråga till rådet<textarea name="fraga" minlength="10" maxlength="4000" required></textarea></label><div class="rad"><button type="submit">Starta ny rond</button></div></form></details>';
 const knappar=(r.godkannande_id&&r.godkannande_status==='giltig'?'<button type="button" data-'+pref+'-atgard="aterkalla" data-id="'+esc(r.godkannande_id)+'">Återkalla bygggodkännande</button>':'')+(aktiv?'<button type="button" class="farlig" data-'+pref+'-atgard="stoppa" data-id="'+id+'">Stoppa beställningen</button>':'');
 return h+(knappar?'<div class="rad">'+knappar+'</div>':'');
}
function ritaRadet(d){
 let h='<section class="kort" id="radet"><h2>Förslag och rådet</h2><p class="dampad">Förslag → expertgranskningar och ronder → Styrelsen → ditt versionsgodkännande → bygge och leverans. Zeus startar inget bygge utan ditt versionsbundna godkännande och budget.</p>';
 if(d.bestallning.fel)h+='<p class="tom" role="alert">'+esc(d.bestallning.fel)+'. Beställningarna är okända, inte tomma.</p>';
 else{const synliga=d.bestallning.data.filter(r=>r.status!=='stoppad');
  h+='<h3>Beställningar · '+synliga.length+'</h3>'+(synliga.length?synliga.map(r=>utvBestallningKort(r)).join(''):'<p class="dampad">Inga beställningar. Lämna ett nytt förslag nedan.</p>');}
 h+=delkort('Öppna eskaleringar',d.eskalering,rader=>rader.map(r=>'<article class="beslut niva-zeus"><div class="huvud"><span class="chip hog">'+esc(UTV_ESK[r.kod]||r.kod)+'</span><b>'+esc(r.titel)+'</b><span class="nar">'+esc(tid(r.created_at))+'</span></div><div class="kropp"><p>'+esc(r.fraga)+'</p><div class="rad"><button type="button" data-utv-atgard="fortsatt" data-id="'+esc(r.eskalering_id)+'">Fortsätt enligt reglerna</button><button type="button" class="farlig" data-utv-atgard="esk-stoppa" data-id="'+esc(r.eskalering_id)+'">Stoppa</button></div></div></article>').join(''),'Inga öppna eskaleringar.');
 h+='<p class="dampad" role="status" id="utvRadStatus"></p>';
 h+=delkort('Senaste utvärderingar',d.radStatus,rader=>'<ul class="utv-lista">'+[...rader].sort((a,b)=>String(b.created_at).localeCompare(String(a.created_at))).slice(0,5).map(r=>'<li><b>'+esc(String(r.fraga).slice(0,160))+'</b><span class="dampad">'+esc((r.status==='klar'?(r.domare_status==='completed'?'Utlåtande klart':'Avslutat, kontrollera resultatet'):UTV_RAD_STATUS[r.status]||r.status)+' · '+tid(r.created_at))+'</span>'+(r.utlatande?'<details><summary>Rådets utlåtande</summary><p class="utv-text">'+esc(r.utlatande)+'</p></details>':'')+(r.utlatande_fil?'<span class="dampad">Hela utlåtandet: <code>'+esc(r.utlatande_fil)+'</code></span>':'')+'</li>').join('')+'</ul>','Inga utvärderingar startade ännu.');
 h+=delkort('Frysta rådsversioner',d.bygg,rader=>'<ul class="utv-lista">'+rader.slice(0,10).map(r=>'<li><b>Version '+esc(r.version)+' · '+esc(r.utlatande_kod)+'</b><span class="dampad">'+esc((r.godkannande_status==='giltig'?'Godkänd':'Ej godkänd')+' · '+kr(r.forbrukat_sek))+' · SHA <code class="utv-sha">'+esc(r.sha)+'</code></span><details><summary>Visa utlåtandet</summary><p class="utv-text">'+esc(r.utlatande)+'</p></details></li>').join('')+'</ul>','Inga frysta versioner.');
 h+=ritaNyttForslag(d);
 return h+'</section>';
}
function ritaNyttForslag(d){
 let h='<details id="utvForslagRuta"><summary>Lämna ett nytt förslag till rådet</summary>';
 if(d.radKatalog.fel)return h+'<p class="tom" role="alert">Expertgranskningarna kunde inte hämtas ('+esc(d.radKatalog.fel)+'). Förslag kan inte skickas förrän katalogen är verifierad.</p></details>';
 const ordning={expert:0,domare:1,board:2},rader=[...d.radKatalog.data].sort((a,b)=>ordning[a.roll]-ordning[b.roll]||a.namn.localeCompare(b.namn,'sv'));
 const tillgangliga=new Set(utvTillgangligaSkills(rader).map(s=>s.id));
 h+='<form id="utvForslag" class="formular">'+utvFalt('utvForslagTitel','Titel på beställningen','<input maxlength="200" required>')+utvFalt('utvForslagFraga','Vad vill du få utvärderat?','<textarea maxlength="4000" required></textarea>')
  +'<fieldset class="arbetsytor"><legend>Expertgranskningar (1–8)</legend>'+(rader.length?rader.map(s=>{const ok=tillgangliga.has(s.id),info=s.roll!=='expert';
   const status=!s.aktiv?'Pausad':!s.tillatna_arbetsytor.includes('zeus')?'Inte tillgänglig för Zeus':s.roll==='board'?'Sista bedömningen efter ronderna':s.roll==='domare'?'Sammanfattar rådets granskning':'Tillgänglig';
   return info?'<p><b>'+esc(s.namn)+'</b> <span class="dampad">'+esc(status)+'</span></p>':'<label title="'+esc(s.beskrivning)+'"><input type="checkbox" name="skill" value="'+esc(s.id)+'"'+(ok?'':' disabled')+'> '+esc(s.namn)+' <span class="dampad">'+esc(status)+'</span></label>';}).join(''):'<p class="dampad">Inga expertgranskningar är registrerade i rådskatalogen.</p>')+'</fieldset>'
  +'<div class="rad"><button type="submit" class="primar"'+(utvForslagOsaker||!tillgangliga.size?' disabled':'')+'>Skicka för utvärdering</button>'+(utvForslagOsaker?'<button type="button" data-utv-atgard="forslag-kontrollerat">Jag har kontrollerat beställningarna</button>':'')
  +'<span class="dampad" role="status" id="utvForslagStatus">'+(utvForslagOsaker?'Förra förslaget kunde inte bekräftas. Kontrollera beställningarna innan ett nytt försök.':!tillgangliga.size?'Inga expertgranskningar är tillgängliga för Zeus.':'Ett utlåtande startar aldrig ett bygge. Kostnaden räknas mot Zeus budget.')+'</span></div></form>';
 return h+'</details>';
}
// ---- Zeus egna uppdrag (agent_tasks i Zeus arbetsyta) ----
// agent_tasks har inget radkontrakt; formen prövas här, och en rad utanför Zeus arbetsyta visas aldrig.
const UTV_UPPDRAG_STATUS={pending:'I kö',claimed:'Startar',running:'Pågår',waiting_approval:'Behöver dig',completed:'Klart',failed:'Fastnat',aborted:'Avslaget',cancelled:'Avbrutet',done_test:'Klart (test)'};
const UTV_AVBRYTBAR=['pending','claimed','running','waiting_approval'];
const arUppdrag=(t,ws)=>t&&typeof t.id==='string'&&t.workspace_id===ws&&Object.hasOwn(UTV_UPPDRAG_STATUS,t.status)&&(t.goal===null||typeof t.goal==='string')&&(t.cost_sek===null||t.cost_sek===undefined||Number.isFinite(Number(t.cost_sek)))&&typeof t.created_at==='string';
async function lasZeusUppdrag(){
 const ws=await zeusWorkspaceId();if(!ws)throw new Error('Zeus arbetsyta kunde inte hittas');
 const d=await lasTabell(sb.from('agent_tasks').select('id,goal,status,cost_sek,created_at,result,error,i_felko,workspace_id').eq('workspace_id',ws).order('created_at',{ascending:false}).limit(50),'Zeus uppdrag');
 if(!d.every(t=>arUppdrag(t,ws)))throw new Error('Zeus uppdrag har oväntad form');
 return d;
}
// 292: avslutat är inte godkänt. Omdömet läses ur vyn zeus_uppdrag_utfall. Går vyn inte att läsa (till exempel
// innan migration 292 är i drift) visas omdömet som okänt, aldrig som godkänt.
const UTV_UTFALL={godkand:['Godkänt','projekt'],underkand:['Avslutat, underkänt','fel'],stoppad:['Avslutat, stoppat','fel'],ej_bedomd:['Avslutat, inget omdöme','']};
async function lasZeusUtfall(){
 const ws=await zeusWorkspaceId();if(!ws)throw new Error('Zeus arbetsyta kunde inte hittas');
 return (await lasVy('zeus_uppdrag_utfall',UTV_V3.utfall,q=>q.eq('workspace_id',ws).order('completed_at',{ascending:false}).limit(500))).filter(u=>u.workspace_id===ws);
}
function ritaZeusUppdrag(d){
 if(d.uppdrag.fel)return kortFel('Zeus egna uppdrag',d.uppdrag.fel,'zeusUppdrag');
 const r=d.uppdrag.data,n=f=>r.filter(f).length;
 const utf=d.utfall&&!d.utfall.fel&&Array.isArray(d.utfall.data)?new Map(d.utfall.data.map(u=>[u.task_id,u.utfall])):null;
 const omdome=t=>t.status!=='completed'?null:!utf?['Avslutat, omdöme okänt','']:UTV_UTFALL[utf.get(t.id)]||UTV_UTFALL.ej_bedomd;
 const godkanda=utf?n(t=>t.status==='completed'&&utf.get(t.id)==='godkand'):null;
 const rubrik=t=>{const g=String(t.goal||'Namnlöst uppdrag').trim(),a=Array.from(g);return a.length>120?a.slice(0,119).join('')+'…':g;};
 const chip=s=>s==='completed'||s==='done_test'?'projekt':s==='failed'?'fel':s==='waiting_approval'?'hog':UTV_AVBRYTBAR.includes(s)?'zeus':'';
 return '<section class="kort" id="zeusUppdrag"><h2>Zeus egna uppdrag</h2><p class="dampad">De 50 senaste uppdragen i Zeus arbetsyta: '+n(t=>['pending','claimed','running'].includes(t.status))+' pågår · '+n(t=>t.status==='waiting_approval')+' väntar på dig · '+n(t=>t.status==='completed')+' avslutade'+(utf?', varav '+godkanda+' godkända':' (omdömena kunde inte läsas)')+' · '+n(t=>t.status==='failed')+' misslyckade. Projektens uppdrag syns i projektets arbetsrum.</p>'
  +(r.length?tabell('Zeus egna uppdrag',['Uppdrag','Läge','Kostnad','Skapat',''],r.map(t=>[
    '<b>'+esc(rubrik(t))+'</b><details><summary>Detaljer</summary><p class="utv-text"><span class="dampad">Instruktion:</span> '+esc(t.goal||'–')+'</p><p class="utv-text"><span class="dampad">'+(t.status==='failed'?'Fel':'Resultat')+':</span> '+esc(t.status==='failed'?t.error||t.result||'–':t.result||'–')+'</p><p class="dampad">Id <code>'+esc(t.id)+'</code>'+(t.i_felko?' · ligger i felkön (se Läge och drift)':'')+'</p></details>',
    '<span class="chip '+(omdome(t)?omdome(t)[1]:chip(t.status))+'">'+esc(omdome(t)?omdome(t)[0]:UTV_UPPDRAG_STATUS[t.status])+'</span>',
    '<span class="num">'+kr(t.cost_sek)+'</span>',
    '<span class="dampad">'+esc(tid(t.created_at))+'</span>',
    UTV_AVBRYTBAR.includes(t.status)?'<button type="button" class="farlig" data-utv-avbryt="'+esc(t.id)+'">Avbryt</button>':''])):'<p class="dampad">Inga uppdrag i Zeus arbetsyta.</p>')
  +'<p class="dampad" role="status" id="utvUppdragStatus"></p></section>';
}
// ---- Utveckla Zeus (zeus_bygguppdrag_skapa, 02) ----
const UTV_BYGGARE={'claude-code':'Claude Code',chatgpt:'ChatGPT'};
const utvSakerIssue=u=>{try{const x=new URL(u);return x.protocol==='https:'&&x.hostname==='github.com'&&/^\/Carneteg\/Project-Zeus\/issues\/\d+$/i.test(x.pathname);}catch{return false;}};
let utvByggVantar=null;
function ritaUtveckla(d){
 let h='<section class="kort" id="utvecklaZeus"><h2>Utveckla Zeus</h2><p class="dampad">Bygguppdrag för själva Zeus blir GitHub-ärenden i Zeus repo. Förslag till andra lösningar går genom rådet.</p>';
 h+=delkort('Bygguppdrag',d.bygguppdrag,rader=>tabell('Bygguppdrag',['Titel','Ansvarig','Läge','GitHub'],rader.map(r=>[esc(r.titel),esc(UTV_BYGGARE[r.byggare]||r.byggare),'<span class="chip '+(r.status==='fel'?'fel':r.status==='skapad'?'projekt':'')+'">'+esc(r.status==='ny'?'Köat, väntar på serverfunktionen':r.status==='skapad'?'Ärende skapat':'Fel')+'</span>'+(r.status==='fel'&&r.fel?'<br><span class="dampad">'+esc(r.fel)+'</span>':''),utvSakerIssue(r.github_url)?'<a href="'+esc(r.github_url)+'" target="_blank" rel="noopener">#'+esc(r.github_nummer)+'</a>':'<span class="dampad">Inget ärende än</span>'])),'Inga bygguppdrag.');
 h+='<details><summary>Nytt bygguppdrag</summary><form id="utvBygg" class="formular"><label for="utvByggare">Ansvarig</label><select id="utvByggare">'+Object.entries(UTV_BYGGARE).map(([v,t])=>'<option value="'+v+'">'+t+'</option>').join('')+'</select>'
  +utvFalt('utvByggTitel','Titel','<input maxlength="200" required>')+utvFalt('utvByggBeskrivning','Beskrivning','<textarea maxlength="20000"></textarea>')
  +'<div class="rad"><button type="submit">Skapa bygguppdrag</button><span class="dampad" role="status" id="utvByggStatus">Ett nytt försök med samma text använder samma request-id, så inget dubbelärende skapas.</span></div></form></details>';
 return h+'</section>';
}
// ---- AI-arbete och kapacitet, systemhälsa (27) ----
function ritaAiArbete(d){
 const rad=(namn,text,klass)=>'<div class="lage-rad"><b>'+esc(namn)+'</b><span class="chip '+klass+'">'+esc(text)+'</span></div>';
 let h='<section class="kort" id="aiArbete"><h2>AI-arbete och kapacitet</h2><div class="lage-rader">';
 h+=d.radStatus.fel?rad('Aktiva råd','Okänt: '+d.radStatus.fel,'hog'):rad('Aktiva råd',String(d.radStatus.data.filter(r=>r.status!=='klar').length),'zeus');
 h+=d.radKatalog.fel?rad('Aktiva expertskills','Okänt: '+d.radKatalog.fel,'hog'):rad('Aktiva expertskills',String(d.radKatalog.data.filter(s=>s.roll==='expert'&&s.aktiv).length),'zeus');
 if(d.nycklar.fel)h+=rad('Modellkopplingar','Okänt: '+d.nycklar.fel,'hog');
 else{const st=NYCKEL_MODELLER.map(p=>nyckelStatus(d.nycklar.data,p)),ok=st.filter(s=>s.state==='ok').length;
  h+=rad('Verifierade modellkopplingar',String(ok),ok?'projekt':'fel')+rad('Saknade eller med fel',String(st.length-ok),st.length-ok?'hog':'projekt');}
 h+='</div>';
 if(!d.nycklar.fel)h+='<h3>Modellalternativ</h3>'+NYCKEL_MODELLER.map(p=>{const s=nyckelStatus(d.nycklar.data,p);return '<div class="rad agent"><b>'+esc(NYCKEL_LEVERANTORER[p]||p)+'</b><span class="chip '+s.klass+'">'+esc(s.text)+'</span></div>';}).join('');
 return h+'<p class="dampad">Model Council och Kimi Swarm startas inte härifrån: serverkontrakt med deltagarlista, quorum, kostnadstak och markering av saknade svar återstår. Nycklar ändras under <a href="#zeus/vaxeln">Växeln och leverantörer</a>.</p></section>';
}
function ritaSystemhalsa(d){
 const rad=(namn,text,klass,not)=>'<div class="lage-rad"><b>'+esc(namn)+'</b><span class="chip '+klass+'">'+esc(text)+'</span>'+(not?'<span class="dampad utv-not">'+esc(not)+'</span>':'')+'</div>';
 const okand=(namn,fel)=>rad(namn,'Okänt: '+fel,'hog');
 let h='<section class="kort" id="systemhalsa"><h2>Systemhälsa</h2><div class="lage-rader">';
 if(d.nycklar.fel)h+=okand('Säkerhet och kopplingar',d.nycklar.fel);
 else{const alla=[...NYCKEL_MODELLER,...NYCKEL_TJANSTER].map(p=>nyckelStatus(d.nycklar.data,p)),fel=alla.filter(s=>s.state==='problem').length;
  h+=rad('Säkerhet och kopplingar',fel?fel+' nycklar med fel eller okänd status':'Inga nycklar med fel',fel?'hog':'projekt','Nycklar kontrolleras var för sig; ägargrindar och skrivskydd ligger kvar.');}
 if(d.status.fel)h+=okand('Release',d.status.fel);
 else{const delar=d.status.data.delar.filter(r=>r.del==='deployment'||r.del==='commit'),samst=delar.find(r=>r.lage==='fel'||r.lage==='saknas')||delar.find(r=>r.lage==='inaktuell')||delar[0];
  const [t,k]=DRIFT_LAGEN[samst.lage];h+=rad('Release',t+': '+DRIFT_DELAR[samst.del],k,samst.detalj);}
 if(d.tester.fel)h+=okand('Tester',d.tester.fel);
 else{const t=senasteTester(d.tester.data),roda=t.filter(r=>r.ok<r.totalt);h+=rad('Tester',t.length?(roda.length?roda.length+' av '+t.length+' röda':'Senaste '+t.length+' gröna'):'Testdata saknas',roda.length?'fel':t.length?'projekt':'hog');}
 if(d.nycklar.fel)h+=okand('Modellkapacitet',d.nycklar.fel);
 else{const st=NYCKEL_MODELLER.map(p=>nyckelStatus(d.nycklar.data,p)),ok=st.filter(s=>s.state==='ok').length;h+=rad('Modellkapacitet',ok+' verifierade',ok?'projekt':'fel',(st.length-ok)+' saknade eller med fel.');}
 if(d.celler.fel)h+=okand('Ekonomi',d.celler.fel);
 else{const z=d.celler.data.find(c=>c.niva==='zeus');h+=z?rad('Ekonomi',kr(z.forbrukat_manad_sek)+' denna månad · '+cellBudgetText(z,d.celler.data),Number(z.budget_sek)>0&&Number(z.forbrukat_manad_sek)>Number(z.budget_sek)?'fel':'','Bara Zeus egen cell. Hela ekonomin finns under Ekonomi.'):okand('Ekonomi','Zeus cell saknas');}
 // 420: Zeus egna uppdrag i felkön räknas i källan (count(*) per arbetsyta), aldrig som listans längd.
 {const n=d.agarlage?.data?alFelkoAntal(d.agarlage.data,'zeus'):null;
  h+=n===null?okand('Incidenter',d.agarlage?.fel||'Felköns antal kunde inte läsas'):rad('Incidenter',n?n+' i felkön (Zeus egna uppdrag)':'Inga i felkön',n?'hog':'projekt','Teknisk skuld har inget eget kontrakt och visas därför inte som ett påhittat tal.');}
 return h+'</div></section>';
}
// ---- läsning och ritning ----
async function lasUtveckling(){
 const del=(namn,schema,bygg)=>las(()=>lasVy(namn,schema,bygg));
 const [arbetslage,agarbeslut,bestallning,eskalering,bygg,bygguppdrag,felko,radStatus,radKatalog,uppdrag,nycklar,status,tester,celler,beslutsko,utfall,agarlage]=await Promise.all([
  del('zeus_arbetslage',UTV_V3.arbetslage,q=>q.order('ordning',{ascending:true}).limit(200)),
  las(async()=>(await lasVy('zeus_agarbeslut',UTV_V3.agarbeslut,q=>q.is('project_id',null).order('skapad_at',{ascending:false}).limit(100))).filter(r=>r.project_id==null)),
  del('zeus_bestallning_status',UTV_V3.bestallning,q=>q.order('created_at',{ascending:false}).limit(100)),
  del('zeus_eskaleringar_oppna',UTV_V3.eskalering,q=>q.order('created_at',{ascending:false}).limit(100)),
  del('zeus_bygg_status',UTV_V3.bygg,q=>q.order('created_at',{ascending:false}).limit(50)),
  del('zeus_bygguppdrag',UTV_V3.bygguppdrag,q=>q.order('created_at',{ascending:false}).limit(100)),
  las(async()=>(await lasVy('zeus_felko',DRIFT_V3.felko,q=>q.eq('arbetsyta','zeus').order('felko_at',{ascending:false}).limit(100))).filter(r=>r.arbetsyta==='zeus')),
  las(async()=>(await lasVy('zeus_rad_status',UTV_V3.radStatus,q=>q.eq('arbetsyta','zeus').order('created_at',{ascending:false}).limit(100))).filter(r=>r.arbetsyta==='zeus')),
  del('zeus_rad_katalog',UTV_V3.radKatalog,q=>q),
  las(lasZeusUppdrag),
  las(lasNycklar),
  las(async()=>{const {data,error}=await sb.rpc('zeus_driftstatus');if(error||!giltigDriftstatus(data))throw new Error('Körstatus kunde inte verifieras');return data;}),
  del('zeus_selftest_logg',DRIFT_V3.sjalvtest,q=>q.order('kord_at',{ascending:false}).limit(300)),
  las(lasCeller),
  las(lasBeslutsko),
  las(lasZeusUtfall),
  las(async()=>{const a=await lasAgarlage();if(!a)throw new Error('Källan zeus_agarlage (420) kunde inte läsas');return a;})
 ]);
 return {arbetslage,agarbeslut,bestallning,eskalering,bygg,bygguppdrag,felko,radStatus,radKatalog,uppdrag,nycklar,status,tester,celler,beslutsko,utfall,agarlage};
}
function ritaUtveckling(d){
 $('vy').innerHTML=ritaBygglogg(d)+ritaRadet(d)+ritaZeusUppdrag(d)+ritaUtveckla(d)+ritaAiArbete(d)+ritaSystemhalsa(d);
}
async function vyZeusUtveckling(){utvData=await lasUtveckling();ritaUtveckling(utvData);}
// ---------- skrivningar: kontrollerade argument, ägarens bekräftelse, klart först när databasen svarat ----------
const utvUpptagen=new Set();
async function utvSkriv(nyckel,{rpc,args,argsSchema,svarSchema,fraga,lyckat,statusId,svarOk,efter=vyZeusUtveckling}){
 const meddela=t=>{const s=$(statusId);if(s)s.textContent=t;};
 if(utvUpptagen.has(nyckel))return false;
 if(!utvGiltig(argsSchema,args)){meddela('Fyll i fälten enligt kontraktet. Inget skickades.');return false;}
 if(!confirm(fraga))return false;
 utvUpptagen.add(nyckel);meddela('Skickar…');
 try{
  const {data,error}=await sb.rpc(rpc,args);
  if(error||!schemaCheck(svarSchema,data)||(svarOk&&!svarOk(data)))throw new Error();
  toast(lyckat);await efter();return true;
 }catch{meddela('Beslutet kunde inte bekräftas. Uppdatera sidan och kontrollera läget innan du försöker igen.');return false;}
 finally{utvUpptagen.delete(nyckel);}
}
// kalla är datan som visas (utvData här, levData i beslutskön); efter ritar om den vy som skrev.
const utvBestallning=(f,kalla=utvData)=>kalla?.bestallning?.data?.find(f);
async function utvAtgard(atgard,id,kalla=utvData,efter=vyZeusUtveckling,st='utvRadStatus'){
 if(atgard==='stoppa'){const r=utvBestallning(x=>x.bestallning_id===id&&!['levererad','stoppad'].includes(x.status),kalla);if(!r)return false;
  return utvSkriv('stoppa:'+id,{rpc:'zeus_bestallning_stoppa',args:{p_id:id},argsSchema:UTV_V3.stoppaArgs,svarSchema:UTV_V3.stoppaSvar,efter,svarOk:x=>x.bestallning_id===id,statusId:st,lyckat:'Beställningen är stoppad.',
   fraga:'Stoppa beställningen "'+r.titel+'" för gott? En stoppad beställning kan inte återupptas; väntande arbete avbryts och en ny beställning behövs.'});}
 if(atgard==='aterkalla'){const r=utvBestallning(x=>x.godkannande_id===id&&x.godkannande_status==='giltig',kalla);if(!r)return false;
  return utvSkriv('aterkalla:'+id,{rpc:'zeus_bygg_aterkalla',args:{p_godkannande_id:id},argsSchema:UTV_V3.aterkallaArgs,svarSchema:UTV_V3.aterkallaSvar,efter,svarOk:x=>x.id===id,statusId:st,lyckat:'Bygggodkännandet är återkallat.',
   fraga:'Återkalla bygggodkännandet för "'+r.titel+'"? Inget nytt bygge kan startas på det.'});}
 if(atgard==='fortsatt'||atgard==='esk-stoppa'){const r=kalla?.eskalering?.data?.find(x=>x.eskalering_id===id);if(!r)return false;const svar=atgard==='fortsatt'?'fortsatt':'stoppa';
  return utvSkriv('esk:'+id,{rpc:'zeus_eskalering_svara',args:{p_id:id,p_svar:svar,p_kommentar:null},argsSchema:UTV_V3.eskArgs,svarSchema:UTV_V3.eskSvar,efter,svarOk:x=>x.eskalering_id===id&&x.svar===svar,statusId:st,
   lyckat:svar==='fortsatt'?'Eskaleringen är besvarad.':'Beställningen är stoppad.',fraga:svar==='fortsatt'?'Fortsätt "'+r.titel+'" enligt reglerna?':'Stoppa "'+r.titel+'"? Beställningen stoppas för gott.'});}
 return false;
}
async function utvFormular(form,kalla=utvData,efter=vyZeusUtveckling,st='utvRadStatus'){
 const typ=form.dataset.utvForm||form.dataset.levForm,id=form.dataset.id,v=n=>String(form.querySelector?.('[name="'+n+'"]')?.value||'').trim();
 if(typ==='godkann'){const r=utvBestallning(x=>x.status==='vantar_godkannande'&&x.bedomning_id===id&&x.sha===form.dataset.sha,kalla);if(!r)return false;
  const motivering=v('motivering')||null;
  if(r.utlatande_kod!=='KÖR'&&!motivering){const s=$(st);if(s)s.textContent='Motivering krävs när rådet inte rekommenderar KÖR. Inget skickades.';return false;}
  return utvSkriv('godkann:'+id,{rpc:'zeus_bygg_godkann',args:{p_bedomning_id:id,p_sha:r.sha,p_omfattning:v('omfattning'),p_budget_sek:Number(v('budget')),p_motivering:motivering},efter,argsSchema:UTV_V3.godkannArgs,svarSchema:UTV_V3.godkannSvar,statusId:st,
   lyckat:'Versionen är godkänd. Starta bygget först efter Styrelsens slutbedömning.',fraga:'Godkänna exakt version '+(r.utlatande_version||'')+' av "'+r.titel+'" med budget '+v('budget')+' kr?'});}
 if(typ==='starta'){const r=utvBestallning(x=>x.status==='godkand'&&x.godkannande_id===id&&x.godkannande_status==='giltig',kalla);if(!r)return false;
  return utvSkriv('starta:'+id,{rpc:'zeus_bygg_starta',args:{p_godkannande_id:id,p_mal:v('mal'),p_budget_sek:Number(v('budget'))},efter,argsSchema:UTV_V3.startaArgs,svarSchema:UTV_V3.startaSvar,statusId:st,
   lyckat:'Bygget är startat.',fraga:'Starta bygget av "'+r.titel+'" med budget '+v('budget')+' kr? Kostnaden räknas mot Zeus budget.'});}
 if(typ==='andra'){const r=utvBestallning(x=>x.bestallning_id===id&&['vantar_godkannande','eskalerad'].includes(x.status),kalla);if(!r)return false;
  return utvSkriv('andra:'+id,{rpc:'zeus_bestallning_andra',args:{p_id:id,p_fraga:v('fraga')},argsSchema:UTV_V3.andraArgs,svarSchema:UTV_V3.andraSvar,efter,svarOk:x=>x.bestallning_id===id,statusId:st,
   lyckat:'En ny granskningsrond är startad.',fraga:'Starta en ny granskningsrond för "'+r.titel+'"? Ronden kostar mot Zeus budget.'});}
 return false;
}
async function skickaForslag(){
 const meddela=t=>{const s=$('utvForslagStatus');if(s)s.textContent=t;};
 if(utvForslagOsaker||utvUpptagen.has('forslag'))return false;
 const katalog=utvData?.radKatalog;
 if(!katalog||katalog.fel){meddela('Väntar på verifierad skillkatalog. Ingen beställning startas.');return false;}
 const tillatna=new Set(utvTillgangligaSkills(katalog.data).map(s=>s.id));
 const valda=[...($('utvForslag')?.querySelectorAll?.('input[name="skill"]:checked')||[])].map(x=>x.value);
 const args={p_titel:String($('utvForslagTitel')?.value||'').trim(),p_fraga:String($('utvForslagFraga')?.value||'').trim(),p_skills:valda};
 if(valda.some(id=>!tillatna.has(id))||!utvGiltig(UTV_V3.skapaArgs,args)){meddela('Ange en titel (3–200 tecken), en fråga (10–4 000 tecken) och 1–8 tillgängliga expertskills. Inget skickades.');return false;}
 if(!confirm('Skicka "'+args.p_titel+'" till rådet med '+valda.length+' expertgranskningar? Kostnaden räknas mot Zeus budget. Inget bygge startas.'))return false;
 utvUpptagen.add('forslag');meddela('Skapar beställningen och startar rådets utvärdering…');
 try{
  const {data,error}=await sb.rpc('zeus_bestallning_skapa',args);
  if(error||!schemaCheck(UTV_V3.skapaSvar,data))throw new Error();
  toast('Beställningen är skapad och rådets utvärdering pågår.');await vyZeusUtveckling();return true;
 }catch{utvForslagOsaker=true;meddela('Beställningen kunde inte bekräftas. Kontrollera beställningarna innan du skickar igen.');if(utvData)ritaUtveckling(utvData);return false;}
 finally{utvUpptagen.delete('forslag');}
}
async function skapaBygguppdrag(){
 const meddela=t=>{const s=$('utvByggStatus');if(s)s.textContent=t;};
 if(utvUpptagen.has('bygg'))return false;
 const p={p_byggare:$('utvByggare')?.value,p_titel:String($('utvByggTitel')?.value||'').trim(),p_beskrivning:String($('utvByggBeskrivning')?.value||'').trim()};
 const avtryck=JSON.stringify(p);if(!utvByggVantar||utvByggVantar.avtryck!==avtryck)utvByggVantar={avtryck,id:crypto.randomUUID()};
 const args={...p,p_request_id:utvByggVantar.id};
 if(!utvGiltig(UTV_V3.byggArgs,args)){meddela('Fyll i titel (3–200 tecken) och beskrivning enligt kontraktet. Inget skickades.');return false;}
 if(!confirm('Skapa bygguppdraget "'+p.p_titel+'" för '+(UTV_BYGGARE[p.p_byggare]||p.p_byggare)+'? Ett GitHub-ärende skapas i Zeus repo.'))return false;
 utvUpptagen.add('bygg');meddela('Skickar…');
 try{
  const {data,error}=await sb.rpc('zeus_bygguppdrag_skapa',args);
  if(error||!schemaCheck(UTV_V3.byggSvar,data))throw new Error();
  utvByggVantar=null;
  toast(data.status==='skapad'?'GitHub-ärendet är skapat.':data.status==='ny'?'Bygguppdraget är köat; inget ärende har skapats än.':'Servern rapporterar fel. Kontrollera listan före nytt försök.');
  await vyZeusUtveckling();return true;
 }catch{meddela('Resultatet kunde inte bekräftas. Ett nytt försök använder samma request-id; kontrollera listan först.');return false;}
 finally{utvUpptagen.delete('bygg');}
}
async function avbrytZeusUppdrag(id){
 const t=utvData?.uppdrag?.data?.find(x=>x.id===id),meddela=s=>{const e=$('utvUppdragStatus');if(e)e.textContent=s;};
 if(!t||!UTV_AVBRYTBAR.includes(t.status)||utvUpptagen.has('avbryt:'+id))return false;
 const ws=await zeusWorkspaceId();if(!ws||t.workspace_id!==ws)return false;
 if(!confirm('Avbryta uppdraget "'+String(t.goal||id).slice(0,120)+'"? Det körs inte vidare.'))return false;
 utvUpptagen.add('avbryt:'+id);meddela('Avbryter…');
 try{
  const {data,error}=await sb.from('agent_tasks').update({status:'cancelled',completed_at:new Date().toISOString()}).eq('id',id).eq('workspace_id',ws).in('status',UTV_AVBRYTBAR).select('id,status');
  if(error||!Array.isArray(data)||data.length!==1||data[0].id!==id||data[0].status!=='cancelled')throw new Error();
  toast('Uppdraget är avbrutet.');await vyZeusUtveckling();return true;
 }catch{meddela('Avbrottet kunde inte bekräftas. Uppdatera sidan och kontrollera uppdraget.');return false;}
 finally{utvUpptagen.delete('avbryt:'+id);}
}
document.addEventListener('click',e=>{
 const t=e.target.closest?.('[data-utv-omrade],[data-utv-atgard],[data-utv-avbryt]');if(!t)return;
 if(t.dataset.utvOmrade){utvOmrade=t.dataset.utvOmrade;if(utvData)ritaUtveckling(utvData);}
 else if(t.dataset.utvAvbryt)avbrytZeusUppdrag(t.dataset.utvAvbryt);
 else if(t.dataset.utvAtgard==='forslag-kontrollerat'){if(confirm('Har du kontrollerat beställningarna? Ett nytt försök kan skapa ytterligare en utvärdering om den första startades.')){utvForslagOsaker=false;if(utvData)ritaUtveckling(utvData);}}
 else utvAtgard(t.dataset.utvAtgard,t.dataset.id);
});
document.addEventListener('submit',e=>{
 const f=e.target;if(!f)return;
 if(f.id==='utvForslag'){e.preventDefault();skickaForslag();}
 else if(f.id==='utvBygg'){e.preventDefault();skapaBygguppdrag();}
 else if(f.dataset?.utvForm){e.preventDefault();utvFormular(f);}
});
