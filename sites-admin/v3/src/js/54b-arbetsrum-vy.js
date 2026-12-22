// ---------- v3: Arbetsrum → visning ----------
// Tre delar: vänster huvud och områdesflikar, mitten samtalsytan och agentens arbete, höger resultat.
// På smal skärm staplas de. Varje sektion ritas ur sin egen källa. Formulär ligger i <details>, så att
// omritningen var 30:e sekund väntar medan ägaren skriver. Knappar är avstängda medan ett anrop pågår och
// efter ett svar som inte kunde bekräftas, tills ägaren har läst om läget.
let arbData=null,arbUpptagen=false,arbOsaker=false,arbMeddelande='',arbGen=0,arbValt=null;
const arbFlik=new Map(),arbUtkast={};
const arbKan=()=>!!arbData&&!arbUpptagen&&!arbOsaker;
const arbAv=()=>arbKan()?'':' disabled';
function arbKnapp(atgard,text,extra='',klass=''){return '<button type="button"'+(klass?' class="'+klass+'"':'')+' data-arb-atgard="'+atgard+'"'+extra+arbAv()+'>'+esc(text)+'</button>';}
const arbChip=s=>{const [t,k]=ARB_STATUS[s]||['Okänd status',''];return '<span class="chip'+(k?' '+k:'')+'">'+esc(t)+'</span>';};
// Leveransens utfall bredvid körningens status: ur byggordern som uppdraget hör till, annars inget.
const ARB_UTFALL={godkand:['Leverans godkänd','projekt'],underkand:['Leverans underkänd','fel'],stoppad:['Leverans stoppad',''],granskas:['Granskas',''],byggs:['Byggs','']};
function arbUtfallChip(d,t){
 if(d.order?.fel)return '';
 const o=arbOrderFor(d.order?.data,t.id),u=o&&ARB_UTFALL[o.status];
 return u?' <span class="chip'+(u[1]?' '+u[1]:'')+'">'+esc(u[0])+'</span>':'';
}
const arbOkandRuta=(rubrik,fel,id)=>'<section class="kort arb-del" id="'+id+'"><h2>'+esc(rubrik)+'</h2><p class="tom" role="alert">'+esc(fel)+'. Inget visas som tomt. Uppdatera och försök igen.</p></section>';

// ---- vänster: projektets huvud ----
// Projektets läge (308): undefined är okänt, null att projektet saknas i läget, annars raden.
// Ett arkiverat projekt (arArkiverad, som Cockpit och Portfölj) följs inte av läget: arbAvvecklat, inte okänt läge.
const arbAvvecklat=d=>arArkiverad(d.projekt?.data);
const arbLage=d=>d.lage?.fel||!d.lage?undefined:d.lage.data;
const arbVantarKnapp=v=>v&&v.kalla==='arende'?'Öppna åtgärdslistan':v&&v.kalla==='fraga'?'Svara under Produktförslag':'Svara i beslutskön';
// Nästa steg (vantar_dig utan poster) är redan Arbetsrummets egen rad: ingen länk till beslutskön. En stoppad del
// hanteras i Styrning och får en länk dit.
const arbVantarLank=(v,pid)=>lageStoppadDel(v)&&pid?' <a href="'+lageVantarHref(v,pid)+'">Öppna Styrning →</a>'
 :v&&v.kalla==='nasta_steg'?'':' <a href="'+lageVantarHref(v,pid)+'">'+esc(arbVantarKnapp(v))+' →</a>';
function arbNuHtml(d){
 const lage=arbLage(d);
 const nu=d.uppdrag.fel?{lage:'okand'}:pfArbetarNu(d.pid,d.uppdrag.data);
 const rows=d.uppdrag.fel?[]:d.uppdrag.data.rader.filter(t=>arbHor(t,d.pid));
 // Det som väntar på ägaren kommer bara ur läget; okänt läge är okänt, aldrig "inget väntar".
 const dig=lageDig(lage),behov=lageBehoverDig(lage);
 // Uppgiftens waiting_approval följer läget (Qodo på #815): säger läget att du inte behövs (pausat, avvecklat) står inget
 // om ditt godkännande. Okänt läge (null) gates inte, utom för arkiverade som läget inte följer.
 const vantarRad=rows.find(t=>t.status==='waiting_approval');
 const vantar=behov===false||(behov===null&&arbAvvecklat(d))?undefined:vantarRad;
 // Qodo på #821: säger läget att du inte behövs fast projektet varken är pausat eller avvecklat, och ett uppdrag ändå
 // väntar på godkännande, är det en motsägelse. Den visas, aldrig "Inget väntar på dig".
 const motsagelse=!vantar&&vantarRad&&behov===false&&lage.lage!=='pausad'&&!arbAvvecklat(d)?vantarRad:undefined;
 const ruta=(klass,text)=>'<p class="arb-nu'+(klass?' arb-nu-'+klass:'')+'">'+text+'</p>';
 const beslut='<a href="#beslut">Öppna beslutskön →</a>';
 const okandText='<b class="styr-okand">Okänt vad Zeus arbetar med.</b> '
  +(d.uppdrag.fel?'Projektets uppdrag kunde inte läsas.':'Projektet har fler än '+ARB_UPPDRAG_MAX+' uppdrag.');
 const okandNot=nu.lage==='okand'?' '+okandText:'';
 const digOkand=dig===null&&!arbAvvecklat(d)?' <span class="styr-okand">Om något väntar på dig är okänt.</span>':'';
 // Codex på #821: motsägelsen och pausen prövas före "Zeus arbetar nu", så ett uppdrag som körs inte döljer dem.
 if(motsagelse)return ruta('stopp','<b>Motsägelse i data:</b> uppdraget '+esc(arbTitel(motsagelse))
  +' väntar på ditt godkännande, men projektets läge säger att du inte behövs. '+beslut+okandNot);
 // Pausat: uppdraget som väntar på godkännande står kvar till efter pausen (samma ord som lageVilandeText).
 if(!vantar&&vantarRad&&behov===false&&lage.lage==='pausad')return ruta('','<b>Projektet är pausat.</b> <span class="dampad">Står kvar till efter pausen: '
  +esc(arbTitel(vantarRad))+' väntar på godkännande.</span>'+okandNot);
 if(nu.lage==='kor')return ruta('pagar','<b>Zeus arbetar nu med:</b> '+esc(arbTitel(nu.uppdrag))
  +(dig&&dig.length?' <span>Projektet har också något som väntar på dig.</span>':digOkand));
 if(vantar)return ruta('vantar','<b>Väntar på ditt godkännande:</b> '+esc(arbTitel(vantar))+' '+beslut+okandNot);
 if(dig&&dig.length){const v=dig[0];
  return ruta('vantar','<b>Väntar på dig.</b> '+esc(lageVantarText(v))+(dig.length>1?' <span class="dampad">(och '+(dig.length-1)+' till)</span>':'')
   +arbVantarLank(v,d.pid)+okandNot);}
 if(nu.lage==='ko')return ruta('','<b>Nästa i kön:</b> '+esc(arbTitel(nu.uppdrag))+digOkand);
 if(nu.lage==='okand')return ruta('',okandText+digOkand);
 const order=d.order?.fel?null:arbSenasteOrdrar(d.order?.data).sort((a,b)=>String(b.uppdaterad_at).localeCompare(String(a.uppdaterad_at)))[0];
 if(order&&['stoppad','underkand'].includes(order.status))return ruta('stopp','<b>Senaste byggdelen '
  +(order.status==='stoppad'?'stoppades':'underkändes')+'.</b> Öppna Styrning för orsak och nästa steg.'+digOkand);
 const senaste=[...rows].sort((a,b)=>String(b.created_at).localeCompare(String(a.created_at)))[0];
 if(senaste&&['failed',...ARB_AVBRUTEN].includes(senaste.status))return ruta('stopp','<b>Senaste uppdraget '
  +(senaste.status==='failed'?'fastnade':'avbröts')+'.</b> Inget nytt uppdrag körs eller är köat.'+digOkand);
 return ruta('','<b>Inget uppdrag körs just nu.</b> '
  +(lageVilande(lage).length?'<span class="dampad">'+esc(lageVilandeText(lage))+'</span>':arbAvvecklat(d)?'<span class="dampad">'+esc(LAGE_AVVECKLAT)+'</span>':dig===null?'<span class="styr-okand">Det som väntar på dig är okänt eftersom läget inte kunde läsas.</span>':'Inget väntar på dig. Se Plan för nästa steg.'));
}
// Läget ur 308: nästa steg, vem som agerar, varför och motsägelserna i data. Okänt läge sägs i klartext.
function arbLageHtml(d){
 const r=arbLage(d);
 if(arbAvvecklat(d))return '<p class="arb-lage dampad" role="status" data-arb-lage="avvecklat">'+esc(LAGE_AVVECKLAT)+'</p>';
 if(!lageKant(r))return '<p class="arb-lage styr-okand" role="status" data-arb-lage="okand">'+esc(lageOkandText(r))+'</p>';
 return '<div class="arb-lage" data-arb-lage="'+esc(r.lage)+'"><p><b>Nästa steg:</b> '+esc(r.nasta_steg)+'</p>'
  +(r.varfor?'<p class="dampad">Varför: '+esc(r.varfor)+'</p>':'')+lageMotsagelserHtml(r)+'</div>';
}
function arbHuvud(d){
 const p=d.projekt.data,pid=d.pid;
 const status=p?{aktiv:['Aktivt','projekt'],pausad:['Pausat','fel'],dödad:['Avvecklat','']}[p.status]:null;
 let h='<section class="kort arb-huvud" id="arbHuvud"><div class="rad"><h2>'+esc(p?p.name:'Projekt')+'</h2>'+(status?'<span class="chip '+status[1]+'">'+status[0]+'</span>':'')+'</div>';
 if(d.projekt.fel)return h+'<p class="tom" role="alert">'+esc(d.projekt.fel)+'. Projektets läge är okänt.</p></section>';
 if(!p)return h+'<p class="tom" role="alert">Projektet finns inte i portföljen. <a href="#portfolj">Öppna Portföljen</a></p></section>';
 const r=d.forlopp.data,lr=arbLage(d);
 const budget=d.forlopp.fel?'<b class="styr-okand">okänd</b>':!r?'<b>ingen byggbudget ännu</b>':'<b class="num">'+kr(r.budget_kvar_sek)+'</b> <span class="dampad">av '+kr(r.budget_bygge_sek)+'</span>';
 // Station, läge och vem ur projektens läge (308), inte board_projects.phase.
 h+='<dl class="arb-fakta"><div><dt>Station</dt><dd>'+(lageKant(lr)?'<b>'+esc(lageStationText(lr))+'</b>'+(lr.sedan?' <span class="dampad">sedan '+esc(tid(lr.sedan))+'</span>':''):arbAvvecklat(d)?'<b>Avvecklat</b>':'<b class="styr-okand">okänd</b>')+'</dd></div>'
  +(lageKant(lr)?'<div><dt>Läge</dt><dd><span class="chip'+(lageChip(lr)?' '+lageChip(lr):'')+'">'+esc(lageLageText(lr))+'</span></dd></div>'
   +'<div><dt>Vem</dt><dd>'+esc(LAGE_VEM[lr.vem]||'okänt')+(lageBehoverDig(lr)?' <span class="chip hog">Behöver dig</span>':'')+'</dd></div>':'')
  +'<div><dt>Budget kvar</dt><dd>'+budget+'</dd></div></dl>';
 h+=arbLageHtml(d);
 // Vad Zeus gör nu för projektet (24c projektHuvudHtml). Okända uppdrag visas som okänt.
 h+=arbNuHtml(d);
 h+='<p><a href="#projekt/'+esc(pid)+'/styrning">Plan, budget och mandat i Styrning →</a></p>';
 h+='<p role="status" aria-live="polite" id="arbStatus" class="'+(arbOsaker?'styr-fel':'dampad')+'">'+esc(arbMeddelande)+'</p>'
  +(arbOsaker?'<div class="rad"><button type="button" data-arb-atgard="kontrollerat">Jag har kontrollerat läget</button><span class="dampad">Uppdatera och kontrollera först om åtgärden redan genomförts. Ingen automatisk omsändning.</span></div>':'');
 return h+'</section>';
}

// ---- vänster: områdesflikar (24c projektOmradenHtml) ----
// Plan: station, mål, det som väntar på dig och nästa steg. Station, väntar och nästa steg kommer ur läget (308).
// Byggstartens hinder (481). Kartan kan bara kvitteras när den finns och är ritad klart; databasen prövar
// samma sak (RLS agare_karta_481). Ett läsfel visas som okänt, aldrig som att bygget får starta.
function arbStartHtml(d){
 const s=d.start;
 if(!s)return '';
 if(s.fel)return '<p class="styr-okand" role="status" data-arb-start="okand">Byggstartens hinder kunde inte läsas och är okända.</p>';
 const r=s.data;
 if(!r||r.project_id!==d.pid)return '';
 const komp=d.karta&&!d.karta.fel&&Array.isArray(d.karta.data)?d.karta.data:null;
 const n=st=>komp?komp.filter(k=>k.status===st).length:0;
 const kanKvittera=!r.karta&&typeof r.karta_id==='string'&&!!komp;
 return '<div class="styr-ruta varn" role="status" data-arb-start="hinder"><b>Bygget får inte starta än</b>'
  +'<p>'+esc(r.nasta_steg||'Okänt hinder.')+'</p>'
  +(r.karta?'':komp?'<p class="dampad">Systemkartan har '+komp.length+' delar: '+n('finns')+' finns, '+n('delvis')+' delvis, '+n('saknas')+' saknas. Hela kartan visas under fliken Bygge.</p>'
   :'<p class="dampad">Systemkartan är inte klar ännu. När Zeus har ritat den kan du godkänna den här.</p>')
  +(kanKvittera?'<p>'+arbKnapp('godkann-karta','Godkänn systemkartan',' data-karta="'+esc(r.karta_id)+'"')+'</p>':'')
  +'</div>';
}
function arbPlanHtml(d){
 const p=d.projekt.data,r=d.forlopp.fel?undefined:d.forlopp.data,meta=[],lr=arbLage(d);
 if(lageKant(lr))meta.push('<li>Station: <b>'+esc(lageStationText(lr))+'</b>'+(lr.sedan?' sedan '+esc(tid(lr.sedan)):'')+'</li>');
 const m=d.mal.fel?null:styrMalText(d.mal.data);
 if(m)meta.push('<li>Mål: <b class="'+(m.okand?'styr-okand':'')+'">'+esc(m.tal)+'</b>'+(p.goal_deadline?' före '+esc(p.goal_deadline):'')+' <span class="dampad">'+esc(m.kalla)+'</span></li>');
 else if(p.goal_metric)meta.push('<li>Mål: <b>'+esc(p.goal_metric)+'</b>'+(p.goal_deadline?' före '+esc(p.goal_deadline):'')+'</li>');
 if(d.mal.fel)meta.push('<li class="dampad">Det mätbara målet kunde inte läsas och är okänt.</li>');
 else if(!m&&!p.goal_metric)meta.push('<li class="dampad">Inget mål är satt för projektet än.</li>');
 if(r&&Number.isFinite(Number(r.trolig_total_sek)))meta.push('<li>Trolig total: <b class="num">'+kr(r.trolig_total_sek)+'</b></li>');
 // Budgetvarningen ur förloppet står för sig (som före 1b): den räknas inte i "Väntar på dig" och ändrar inte läget.
 const bv=pfBudgetVarningHtml(pfBudgetVarning(r,d.pid),'arb-budgetvarning');
 const lista=(meta.length?'<ul class="arb-lista">'+meta.join('')+'</ul>':'')+(bv?'<p class="styr-ruta varn" role="status">'+bv+'</p>':'')+arbStartHtml(d);
 if(arbAvvecklat(d))return lista+'<p class="dampad" role="status" data-arb-lage="avvecklat">'+esc(LAGE_AVVECKLAT)+'</p>';
 if(!lageKant(lr))return lista+'<p class="styr-okand" role="status" data-arb-lage="okand">'+esc(lageOkandText(lr))+' Det som väntar på dig och nästa steg är okända.</p>';
 const dig=lageDig(lr);
 return lista+lageMotsagelserHtml(lr)
  +(dig.length?'<div class="styr-ruta varn" role="status"><b>Väntar på dig · '+dig.length+'</b><ul>'+dig.map(v=>'<li><span>'+esc(lageVantarText(v))+'</span>'
    +(v.skapad_at?'<br><span class="dampad">sedan '+esc(tid(v.skapad_at))+'</span>':'')
    +(lageStoppadDel(v)&&d.pid?'<br><a class="knapp-lank" href="'+lageVantarHref(v,d.pid)+'">Öppna Styrning →</a>':v.kalla==='nasta_steg'?'':'<br><a class="knapp-lank" href="'+lageVantarHref(v,d.pid)+'">'+esc(arbVantarKnapp(v))+' →</a>')+'</li>').join('')+'</ul></div>':lageVilande(lr).length?'<p class="dampad" data-arb-vilande>'+esc(lageVilandeText(lr))+'</p>':'<p class="dampad">Inget i projektet väntar på dig just nu.</p>')
  +'<p><b>Nästa steg:</b> '+esc(lr.nasta_steg)+' <span class="dampad">· '+esc(LAGE_VEM[lr.vem]||'okänt')+'</span></p>'
  +(lr.varfor?'<p class="dampad">Varför: '+esc(lr.varfor)+'</p>':'');
}
function arbOmradenHtml(d){
 const pid=d.pid,val=arbFlik.get(pid)||'plan';
 const uppdrag=d.uppdrag.fel?undefined:d.uppdrag.data,karta=d.karta.fel?undefined:d.karta.data,tillagg=d.tillagg.fel?undefined:d.tillagg.data;
 const order=d.order?.fel?undefined:(d.order?.data||[]),forlopp=d.forlopp.fel?undefined:d.forlopp.data;
 const poster=arbOmradePoster(pid,uppdrag,karta,tillagg,order,forlopp);
 const tal=(k,c)=>arbTal(poster[k][c].length,poster.okanda.has(k+'.'+c));
 // Marknad och försäljning har inga byggordrar eller driftsättning; där visas planerat, pågår och klart.
 const laner=k=>k==='produkt'?ARB_LANER:['planerat','pagar','byggt'];
 const antal=k=>k==='plan'?(()=>{if(arbAvvecklat(d))return '';const n=lageAntalVantar(arbLage(d));return n===null?'läget okänt':n?n+' väntar på dig':'';})():k==='support'?'':laner(k).map(c=>{const t=tal(k,c),[en,fler]=k!=='produkt'&&c==='byggt'?['klar','klara']:ARB_TAL_ETIKETT[c];return t+' '+(t==='1'?en:fler);}).join(' · ');
 const tomt=k=>![...ARB_LANER,'misslyckad','underkand'].some(c=>poster[k][c].length)&&!ARB_LANER.some(c=>poster.okanda.has(k+'.'+c));
 const flikId=k=>'arb-flik-'+k;
 const flikar='<div class="arb-flikar" role="tablist" aria-label="Projektets områden">'+Object.keys(ARB_FLIKAR).map(k=>{const a=antal(k);return '<button type="button" role="tab" id="'+flikId(k)+'" aria-controls="arbOmradePanel" tabindex="'+(k===val?0:-1)+'" data-arb-flik="'+k+'" aria-selected="'+(k===val)+'">'+esc(ARB_FLIKAR[k])+(a?' <small>'+esc(a)+'</small>':'')+'</button>';}).join('')+'</div>';
 const noter=[];
 if(d.karta.fel)noter.push('Systemkartan kunde inte läsas; produktens komponenter är okända, inte tomma.');
 else if(!karta)noter.push('Projektet har ingen systemkarta ännu.');
 if(d.order?.fel)noter.push('Byggordrarna kunde inte läsas; vad som är byggt och godkänt är okänt.');
 if(d.tillagg.fel)noter.push('Tilläggen kunde inte läsas och är okända.');
 if(d.uppdrag.fel)noter.push('Projektets uppdrag kunde inte läsas; pågående och klart arbete är okänt, inte tomt.');
 else if(uppdrag.partiell)noter.push('Projektet har fler än '+ARB_UPPDRAG_MAX+' uppdrag; talen för uppdrag är minimivärden.');
 let innehall;
 if(val==='plan')innehall=arbPlanHtml(d);
 else if(val==='support')innehall='<p class="dampad">Ingen support är kopplad än. Zeus har ännu inget supportområde för projekt; det läggs till som ett eget beslut.</p>';
 else if(val==='marknad'&&tomt('marknad'))innehall='<p class="dampad">Ingen marknad har startat. Marknadsföringen börjar när bygget är levererat och projektet har mandat att publicera.</p>';
 else if(val==='forsaljning'&&tomt('forsaljning'))innehall='<p class="dampad">Ingen betallänk än. Försäljningen startar när projektet har en betallänk och mandat att ta betalt.</p><p><a href="#kunder">Målgrupp, utskick och svar finns under Kunder →</a></p>';
 else{
  const tom={planerat:'Inget planerat.',pagar:'Inget bygge eller körning pågår.',byggt:val==='produkt'?'Inget byggt som väntar på granskning.':'Inget klart ännu.',testat:'Inget godkänt i granskningen ännu.',driftsatt:'Inget driftsatt ännu.'};
  innehall='<div class="arb-banor arb-banor-'+laner(val).length+'">'+laner(val).map(c=>'<div class="arb-bana" data-arb-kolumn="'+c+'"><h3><span>'+esc(val!=='produkt'&&c==='byggt'?'Klart':ARB_KOLUMNER[c])+'</span><span class="num">'+esc(tal(val,c))+'</span></h3>'
   +(poster[val][c].length?'<ul>'+poster[val][c].map(x=>'<li><b>'+esc(x.titel)+'</b><span class="dampad">'+esc([x.kalla,x.etikett,x.datum?tid(x.datum):''].filter(Boolean).join(' · '))+'</span></li>').join('')+'</ul>'
    :'<p class="dampad">'+esc(poster.okanda.has(val+'.'+c)?'Okänt: underlaget kunde inte läsas.':tom[c])+'</p>')+'</div>').join('')+'</div>';
  const und=poster[val].underkand;
  if(und.length)innehall+='<p class="styr-not" role="status">'+esc(und.length+(und.length===1?' del är underkänd':' delar är underkända')+' i granskningen och räknas inte som byggda: '+und.map(x=>x.titel).join(', ')+'.')+'</p>';
  const fel=poster[val].misslyckad.length;
  if(fel)innehall+='<p class="styr-not" role="status">'+esc(arbTal(fel,!!uppdrag?.partiell))+' uppdrag i området har fastnat och räknas inte som pågående. Kör igen finns i <a href="#projekt/'+esc(pid)+'/styrning">Styrning</a>.</p>';
  if(val==='forsaljning')innehall+='<p><a href="#kunder">Målgrupp, utskick och svar finns under Kunder →</a></p>';
 }
 return '<section class="kort arb-del" id="arbOmraden"><h2>Områden</h2>'+flikar
  +(noter.length&&val!=='plan'?'<p class="dampad" role="status">'+esc(noter.join(' '))+'</p>':'')
  +'<div class="arb-panel" role="tabpanel" id="arbOmradePanel" aria-labelledby="'+flikId(val)+'" tabindex="0">'+innehall+'</div></section>';
}

// ---- vänster: lägg till i projektet (21a) ----
function arbLaggTillHtml(d){
 const pid=d.pid,bas=arbBasVersion(d),u=arbUtkast[pid]||{};
 let h='<section class="kort arb-del" id="arbLaggTill"><h2>Lägg till i projektet</h2>';
 if(d.projekt.data?.status==='dödad')return h+'<p class="dampad" role="status" data-arb-lagg-dold>Projektet är avslutat och tar inte emot tillägg.</p></section>';
 // Förloppet har en rad för varje projekt med mandat, och databasen nekar tillägg utan mandat (143).
 if(!d.tillagg.fel&&!d.forlopp.fel&&!d.forlopp.data)return h+'<p class="dampad" role="status" data-arb-lagg-dold>Projektet har inget godkänt mandat ännu, så det kan inte ta emot tillägg.</p></section>';
 if(d.tillagg.fel||bas===undefined)return h+'<p class="tom" role="alert">Tilläggen eller aktuell kravversion kunde inte läsas. Inget kan skickas medan läget är okänt.</p></section>';
 h+='<details data-arb-details="lagg"'+(String(u.text||'').trim()?' open':'')+'><summary>Beskriv ett nytt tillägg</summary><form class="formular" data-arb-form="lagg">'
  +'<p class="dampad">Beskriv bara det som ska tillkomma. Zeus sparar det som en ny kravversion och tar upp det vid nästa säkra steg inom befintligt mandat och budget. Inget bygge direktstartas.</p>'
  // Byggplanens delar är låsta; planeringen (185/327) läser kraven först när nästa plan skrivs.
  +(d.planer?.data?.length?'<p class="dampad">Projektet byggs efter en byggplan. Tillägget kommer med när nästa plan skrivs, inte i delar som redan är planerade.</p>':d.planer?.fel?'<p class="dampad">Byggplanen kunde inte läsas, så det är okänt när tillägget kommer med.</p>':'')
  +'<label>Nytt tillägg (10–1000 tecken)<textarea name="text" rows="4" minlength="10" maxlength="1000" placeholder="Till exempel: lägg till e-postprenumerationer och en sida för sponsorer">'+esc(u.text||'')+'</textarea></label>'
  +'<div class="rad"><span class="dampad">Utgår från kravversion '+esc(bas)+'.</span><button type="submit" class="primar"'+arbAv()+'>Skicka till Zeus</button></div></form></details>';
 const rader=d.tillagg.data;
 h+='<h3>Tidigare tillägg · '+rader.length+'</h3>'+(rader.length?'<ul class="arb-lista">'+rader.slice(0,10).map(r=>{
  const vant=r.vantar_pa_forklaring||ARB_TILLAGG_VANTAR[r.vantar_pa]||r.hinder||'',url=safeUrl(r.url);
  return '<li><div class="rad"><b>'+esc(r.text)+'</b><span class="chip'+(r.status==='verifierad'?' projekt':r.status==='hinder'?' fel':'')+'">'+esc(ARB_TILLAGG_STATUS[r.status]||r.status)+'</span></div>'
   +'<span class="dampad">Kravversion '+esc(r.kravversion)+' · mottaget '+esc(tid(r.mottagen_at))+(vant?' · '+esc(vant):'')+'</span>'
   +(url&&/^https:/i.test(url)?' <a href="'+esc(url)+'" target="_blank" rel="noopener noreferrer">Öppna leverans</a>':'')+'</li>';}).join('')+'</ul>'
  :'<p class="dampad">Inga tillägg har skickats ännu.</p>');
 return h+'</section>';
}

// ---- mitten: live-styrning och stopp (08) ----
function arbLiveHtml(d){
 if(d.uppdrag.fel)return arbOkandRuta('Pågår nu',d.uppdrag.fel+'; det är okänt om något körs','arbLive');
 const aktiva=d.uppdrag.data.rader.filter(t=>ARB_AKTIV.includes(t.status)).slice(0,3);
 let h='<section class="kort arb-del arb-live" id="arbLive"><h2>Pågår nu</h2>';
 if(!aktiva.length)return h+'<p class="dampad">Inget av projektets uppdrag körs just nu.'+(d.uppdrag.data.partiell?' Projektet har fler än '+ARB_UPPDRAG_MAX+' uppdrag; äldre aktiva uppdrag kan ligga utanför urvalet.':'')+'</p></section>';
 return h+aktiva.map(t=>{
  const ev=d.live.fel?null:d.live.data.filter(e=>e.task_id===t.id).slice(0,ARB_LIVE_HANDELSER).reverse(),steg=ev?arbSteg(ev):null;
  return '<article class="styr-post" data-arb-live="'+esc(t.id)+'"><div class="rad"><b>'+esc(arbTitel(t))+'</b>'+arbChip(t.status)+'</div>'
   +'<p class="dampad">'+(steg!=null?'Steg '+esc(steg)+' · ':'')+'startad '+esc(tid(t.created_at))+' · kostnad hittills '+kr(t.cost_sek)+'</p>'
   +(ev===null?'<p class="styr-not" role="alert">Körningens steg kunde inte läsas och är okända.</p>'
    :ev.length?'<ol class="arb-handelser">'+ev.map(arbHandelseRad).join('')+'</ol>':'<p class="dampad">Inga steg loggade än; körningen startar.</p>')
   +'<details data-arb-details="styr-'+esc(t.id)+'"><summary>Styr körningen</summary><form class="formular" data-arb-form="styr" data-arb-task="'+esc(t.id)+'">'
   +'<label>Din styrning (3–'+ARB_STYR_MAX+' tecken)<textarea name="text" rows="2" maxlength="'+ARB_STYR_MAX+'" required placeholder="Till exempel: hoppa över bloggen och gör klart kassan först"></textarea></label>'
   +'<p class="dampad">Zeus läser styrningen vid nästa steg. Den kan styra om arbetet men sänker aldrig en spärr: det som kräver ditt godkännande gör det fortfarande.</p>'
   +'<div class="rad"><button type="submit" class="primar"'+arbAv()+'>Skicka styrningen</button></div></form></details>'
   +'<div class="rad">'+arbKnapp('avbryt','Stoppa körningen',' data-task="'+esc(t.id)+'"','farlig')+'</div></article>';
 }).join('')+'</section>';
}
function arbHandelseRad(ev){
 const {t,pre,teknisk,varning}=arbHandelseText(ev),text=pre==null?'':String(pre);
 return '<li'+(varning?' class="varning"':'')+'><div class="rad"><span>'+esc(t)+'</span><span class="dampad arb-tid">'+esc(tid(ev.created_at))+'</span></div>'
  +(teknisk?'<details><summary>Tekniska detaljer</summary><pre>'+esc(teknisk)+(text?'\n'+esc(text):'')+'</pre></details>'
   :text?(text.length>700?'<details><summary>Visa texten</summary><pre>'+esc(text)+'</pre></details>':'<pre>'+esc(text)+'</pre>'):'')+'</li>';
}
// ---- mitten: agenthändelser och Up next ----
function arbHandelserHtml(d){
 if(d.handelser.fel)return arbOkandRuta('Agenthändelser',d.handelser.fel,'arbHandelser');
 const titel=new Map(d.uppdrag.data.rader.map(t=>[t.id,arbTitel(t)]));
 const rader=d.handelser.data;
 return '<section class="kort arb-del" id="arbHandelser"><h2>Agenthändelser</h2><p class="dampad">De senaste stegen i projektets uppdrag, nyast först.</p>'
  +(rader.length?'<ol class="arb-handelser">'+rader.map(e=>{const {t,varning}=arbHandelseText(e);return '<li'+(varning?' class="varning"':'')+'><div class="rad"><span>'+esc(t)+'</span><span class="dampad arb-tid">'+esc(tid(e.created_at))+'</span></div><span class="dampad">'+esc(titel.get(e.task_id)||'Uppdrag')+'</span></li>';}).join('')+'</ol>'
   :'<p class="dampad">Inga händelser loggade för projektets uppdrag ännu.</p>')+'</section>';
}
function arbUpNextHtml(d){
 if(d.uppdrag.fel)return arbOkandRuta('Up next',d.uppdrag.fel+'; kön är okänd, inte tom','arbUpNext');
 const ko=d.uppdrag.data.rader.filter(t=>ARB_KO.includes(t.status)).sort((a,b)=>String(a.created_at).localeCompare(String(b.created_at)));
 return '<section class="kort arb-del" id="arbUpNext"><h2>Up next · '+ko.length+'</h2><p class="dampad">Projektets köade uppdrag i den ordning de väntar.</p>'
  +(ko.length?'<ol class="arb-ko">'+ko.map(t=>'<li><div class="rad"><b>'+esc(arbTitel(t))+'</b>'+arbChip(t.status)+arbKnapp('avbryt','Avbryt',' data-task="'+esc(t.id)+'"')+'</div><span class="dampad">Köat '+esc(tid(t.created_at))+'</span></li>').join('')+'</ol>'
   :'<p class="dampad">Inget väntar i kön.'+(d.uppdrag.data.partiell?' Äldre köade uppdrag kan ligga utanför urvalet.':'')+'</p>')+'</section>';
}
// ---- mitten: uppdragen med tidslinje (12, 26) ----
function arbTidslinjeHtml(t){
 if(!arbValt||arbValt.id!==t.id)return '';
 const s=arbValt.tidslinje;
 if(!s)return '<p class="dampad">Hämtar tidslinjen…</p>';
 if(s.fel)return '<p class="styr-not" role="alert">'+esc(s.fel)+'. Tidslinjen är okänd, inte tom.</p>';
 return s.data.length?'<ol class="arb-handelser arb-tidslinje">'+s.data.map(arbHandelseRad).join('')+'</ol>':'<p class="dampad">Inga händelser loggade än; uppdraget har kanske inte startat.</p>';
}
function arbUppdragHtml(d){
 if(d.uppdrag.fel)return arbOkandRuta('Uppdrag',d.uppdrag.fel+'; uppdragen är okända, inte tomma','arbUppdrag');
 const alla=d.uppdrag.data.rader.filter(t=>!ARB_AVBRUTEN.includes(t.status)),lista=alla.slice(0,ARB_LISTA_MAX);
 return '<section class="kort arb-del" id="arbUppdrag"><h2>Uppdrag · '+esc(arbTal(alla.length,d.uppdrag.data.partiell))+'</h2><p class="dampad">Projektets uppdrag, nyast först'+(alla.length>lista.length?' (de '+ARB_LISTA_MAX+' senaste visas)':'')+'. Avbrutna uppdrag finns i <a href="#arkiv">Arkiv</a>.</p>'
  +(lista.length?lista.map(t=>{
   const fel=t.status==='failed',oppen=arbValt&&arbValt.id===t.id;
   const text=fel?'Fastnade. Felet: '+(t.error||'okänt'):String(t.result||(ARB_AVBRYTBAR.includes(t.status)?'Arbete återstår.':'Inget resultat registrerat.'));
   return '<article class="styr-post" data-arb-uppdrag="'+esc(t.id)+'"><div class="rad"><b>'+esc(arbTitel(t))+'</b>'+arbChip(t.status)+arbUtfallChip(d,t)+'</div>'
    +'<p class="dampad">'+esc(tid(t.created_at))+' · '+(t.cost_sek==null?'kostnad saknas':kr(t.cost_sek))+'</p><p>'+esc(arbKort(text))+'</p>'
    +'<div class="rad"><button type="button" data-arb-atgard="tidslinje" data-task="'+esc(t.id)+'" aria-expanded="'+(!!oppen)+'">'+(oppen?'Dölj tidslinjen':'Följ arbetet')+'</button>'
    +(ARB_AVBRYTBAR.includes(t.status)?arbKnapp('avbryt','Avbryt',' data-task="'+esc(t.id)+'"','farlig'):'')+'</div>'
    +'<details><summary>Tekniska detaljer</summary><dl class="arb-teknik"><dt>Uppdrags-id</dt><dd><code>'+esc(t.id)+'</code></dd><dt>Instruktion till agenten</dt><dd>'+esc(t.goal||'–')+'</dd><dt>'+(fel?'Fel':'Resultat')+'</dt><dd>'+esc(t.result||t.error||'–')+'</dd></dl></details>'
    +arbTidslinjeHtml(t)+'</article>';
  }).join(''):d.uppdrag.data.rader.length?'<p class="dampad">Det lästa urvalet innehåller bara avbrutna eller avslagna uppdrag. De finns i <a href="#arkiv">Arkiv</a>.</p>'
   :'<p class="dampad">Projektet har inga uppdrag ännu.</p>')+'</section>';
}

// ---- höger: resultatpanelen (24a, 12) ----
function arbResultatHtml(d){
 const r=d.forlopp.data,url=r?safeUrl(r.url):'';
 let h='<section class="kort arb-del" id="arbForhand"><h2>Förhandsvisning</h2>';
 if(d.forlopp.fel)h+='<p class="tom" role="alert">'+esc(d.forlopp.fel)+'. Det är okänt om projektet är publicerat.</p>';
 else if(url&&/^https:/i.test(url))h+='<p><a class="knapp-lank" href="'+esc(url)+'" target="_blank" rel="noopener noreferrer">Öppna publicerad adress</a></p><p class="dampad arb-url">'+esc(url)+'</p>'
  +(r.bygg_status==='klar'?'<p class="dampad">Bygget är klart.</p>':'');
 else h+='<p class="dampad">Ingen publicerad adress ännu.</p>';
 h+='</section>';
 // Senaste leverans (Cockpit A): bara en godkänd leverans, dvs. en byggorder som granskningen godkände eller ett
 // verifierat tillägg. Ett avslutat uppdrag är en körning, inte en leverans; ett underkänt bygge visas aldrig
 // som klart. Källan byts mot zeus_leveranskvitto (253) i arbSenasteLeverans.
 h+='<section class="kort arb-del" id="arbLeverans"><h2>Senaste leverans</h2>';
 const ordrarFel=d.order?.fel,lev=arbSenasteLeverans(ordrarFel?[]:d.order?.data,d.tillagg.fel?[]:d.tillagg.data);
 if(ordrarFel)h+='<p class="tom" role="alert">'+esc(ordrarFel)+'. Om något är godkänt och levererat är okänt.</p>';
 else if(lev.order)h+='<p><b>'+esc('Del '+lev.order.del_nr+(lev.order.titel?': '+lev.order.titel:''))+'</b> <span class="chip projekt">Godkänd i granskningen</span></p><p class="dampad">'+esc(tid(lev.order.uppdaterad_at))+'</p>';
 else h+='<p class="dampad">Ingen leverans är godkänd ännu.</p>';
 if(!d.tillagg.fel&&lev.tillagg){const v=lev.tillagg;
  h+='<p>Senast verifierade tillägg: <b>'+esc(v.text)+'</b> <span class="dampad">kravversion '+esc(v.kravversion)+'</span>'+(safeUrl(v.url)&&/^https:/i.test(v.url)?' <a href="'+esc(safeUrl(v.url))+'" target="_blank" rel="noopener noreferrer">Öppna</a>':'')+'</p>';}
 // Senaste körningen för sig, med leveransens utfall när körningen hör till en byggorder.
 if(!d.uppdrag.fel){
  const k=d.uppdrag.data.rader.find(t=>['completed','done_test'].includes(t.status));
  if(k)h+='<p class="dampad">Senaste avslutade körning: '+esc(arbTitel(k))+' '+arbChip(k.status)+arbUtfallChip(d,k)+' · '+esc(tid(k.completed_at||k.created_at))+'</p>';
 }
 h+='</section>';
 // Loggar och länkar: molnkörningarna för projektets uppdrag, med länk till körningens logg.
 h+='<section class="kort arb-del" id="arbLoggar"><h2>Loggar och länkar</h2>';
 if(d.moln.fel)h+='<p class="tom" role="alert">'+esc(d.moln.fel)+'. Körloggarna är okända.</p>';
 else if(!d.moln.data.length)h+='<p class="dampad">Inga molnkörningar för projektets uppdrag ännu.</p>';
 else{
  const titel=new Map((d.uppdrag.data?.rader||[]).map(t=>[t.id,arbTitel(t)]));
  h+='<ul class="arb-lista">'+d.moln.data.map(k=>{const [st,kl]=ARB_MOLN_STATUS[k.status]||[k.status,''];
   return '<li><div class="rad"><b>'+esc(titel.get(k.task_id)||'Uppdrag')+'</b><span class="chip'+(kl?' '+kl:'')+'">'+esc(st)+'</span></div>'
    +'<span class="dampad">'+esc(tid(k.begard_at))+(k.sekunder!=null?' · '+esc(Math.ceil(k.sekunder/60))+' min':'')+(k.kostnad_sek!=null?' · '+kr(k.kostnad_sek):'')+(k.orsak?' · '+esc(k.orsak):'')+'</span>'
    +(k.github_run_id?' <a href="'+esc(ARB_MOLN_LOGG+encodeURIComponent(String(k.github_run_id)))+'" target="_blank" rel="noopener noreferrer">Körningens logg</a>':'')+'</li>';}).join('')+'</ul>';
 }
 h+='<p><a href="#projekt/'+esc(d.pid)+'/roadmap">Roadmap och audit för projektet →</a></p>';
 return h+'</section>';
}

function ritaArbetsrum(d){
 const huvud=arbHuvud(d);
 if(d.projekt.fel||!d.projekt.data)return '<div class="arb-rum"><div class="arb-vanster">'+huvud+'</div></div>';
 return '<div class="arb-rum">'
  +'<div class="arb-vanster" aria-label="Projektet">'+huvud+arbOmradenHtml(d)+arbLaggTillHtml(d)+'</div>'
  +'<div class="arb-mitten" aria-label="Samtal och arbete"><section id="arbTradar"></section>'+arbLiveHtml(d)+arbHandelserHtml(d)+arbUpNextHtml(d)+arbUppdragHtml(d)+'</div>'
  +'<aside class="arb-hoger" aria-label="Resultat">'+arbResultatHtml(d)+'</aside>'
  +'</div>';
}
// Trådarna byggs av en annan del (spec.tradar); sektionen ritas av den när funktionen finns.
async function arbRita(){
 if(!arbData)return;
 $('vy').innerHTML='<div data-arb-vy>'+ritaArbetsrum(arbData)+'</div>';
 if(typeof ritaArbTradar==='function'&&arbData.projekt.data){try{await ritaArbTradar(arbData.pid);}catch{}}
}
async function vyArbetsrum(projekt){
 const vy=$('vy');
 if(!arbUuid(projekt)){arbData=null;vy.innerHTML='<div class="tom">Välj ett projekt i <a href="#portfolj">Portföljen</a> för att öppna dess arbetsrum.</div>';return;}
 const gen=++arbGen;
 if(arbData&&arbData.pid!==projekt){arbValt=null;if(!arbOsaker)arbMeddelande='';}
 const d=await lasArbetsrum(projekt);
 // Tidslinjen för det valda uppdraget läses om tillsammans med resten.
 const valt=arbValt&&arbValt.pid===projekt?arbValt:null;
 const tidslinje=valt?await lasArbTidslinje(projekt,valt.id,d.uppdrag.data):null;
 // Ett sent svar för ett annat projekt eller en annan vy ritas aldrig.
 if(gen!==arbGen||aktuellRutt&&aktuellRutt.id!=='projekt/arbetsrum')return;
 if(valt&&arbValt===valt)arbValt={...valt,tidslinje};
 arbData=d;await arbRita();
}
