// ---------- v3: Zeus just nu → läget per kort och Senast hänt ----------
// Läget räknas bara ur det vyn redan läser (beslutskön, felkön, audit, styrningen, instruktionerna och byggordrarna).
// Okänt är okänt: en källa som inte kan läsas ger läget "Okänt", aldrig grönt. Inga siffror hittas på:
// texterna för röda kort bygger på auditradens eget bevis.
let kartaData=null;
// niva -> [etikett, chipklass]. Grönt ok, gult väntar på dig eller varning, rött fel.
const KARTA_LAGE={ok:['Allt ok','projekt'],vantar:['Väntar på dig','hog'],varning:['Varning','hog'],fel:['Fel','fel'],okand:['Okänt','fel'],info:['Inget att mäta','']};
const kartaAntal=(n,en,flera)=>n+' '+(n===1?en:flera);
// 420: felköns antal ur källan (zeus_agarlage), null när den inte kunde läsas.
function kartaFelkoN(D){return D?.agarlage?.data?alFelkoAntal(D.agarlage.data):null;}
// En åtgärd som text och länk. n lägger till antalet ur datan: 'ko' (väntar i beslutskön) eller 'felko'.
function kartaAtgardText(a){
 if(!a||!a.t||!a.h)return null;
 const n=a.n==='ko'?kartaData?.ko?.data?.length:a.n==='felko'?kartaFelkoN(kartaData):0;
 return [a.t+(n>0?' ('+n+(a.n==='ko'?' väntar':' fastnade')+')':''),a.h];
}
function kartaUnika(lista){const sett=new Set();return lista.filter(a=>{const k=a.t+'|'+a.h;if(sett.has(k))return false;sett.add(k);return true;});}
// Vad som är fel och nästa steg för en röd auditrad, i klartext.
function kartaAuditFel(a,namn){
 const b=String(a.bevis||''),pid=a.project_id,cell=namn||'Cellen';
 const roadmap={t:'Öppna Roadmap och audit',h:pid?'#projekt/'+pid+'/roadmap':'#zeus/roadmap'};
 const f=(vad,nasta,atgarder,exempel)=>({vad,nasta,atgarder:kartaUnika(atgarder.concat(roadmap)),exempel});
 switch(a.kontroll){
  case 'stabil_drift':return f('Driften är inte stabil: '+b+'. Ett dygn räknas som stabilt först när självtesterna, exekveraren, växeln, budgeten och felkön är gröna hela dygnet.',
   'Öppna Läge och drift och se i tabellen Stabil körning vilka kontroller som var röda. Börja med den första som står efter "senast rött".',
   [{t:'Öppna Läge och drift',h:'#zeus'}],'Felsök varför exekveraren var röd senaste dygnet.');
  case 'nycklar':return f('En eller flera leverantörsnycklar fungerar inte: '+b+'. Anrop till de leverantörerna misslyckas tills nyckeln är bytt.',
   'Öppna Växeln och leverantörer och byt nyckeln som är markerad med fel nyckel. Claude ser aldrig nyckelvärdena.',
   [{t:'Öppna Växeln och nycklarna',h:'#zeus/vaxeln'}],'Stäng av leverantören med fel nyckel tills jag har bytt den.');
  case 'molnet':return f('Molnkörningarna senaste dygnet: '+b+'. Mer än hälften misslyckades.',
   'Öppna Läge och drift och läs orsaken till de misslyckade körningarna. Är det samma orsak flera gånger, be Codex rätta den.',
   [{t:'Öppna Läge och drift',h:'#zeus'}],'Ta reda på varför molnkörningarna misslyckas och rätta det.');
  case 'sjalvtester':return f('Självtesterna i databasen är inte gröna: '+b+'.',
   'Öppna Läge och drift och se vilken funktion som är röd under Stabil körning och självtester. Be Codex rätta den.',
   [{t:'Öppna Läge och drift',h:'#zeus'}],'Rätta självtestet som är rött.');
  case 'budget':return f(cell+' har förbrukat mer än byggbudgeten: '+b+'.',
   'Höj byggbudgeten eller minska scope i cellens Styrning, annars pausas bygget.',
   pid?[{t:'Öppna cellens Styrning',h:'#projekt/'+pid+'/styrning'}]:[{t:'Öppna Ekonomi',h:'#ekonomi'}],'Minska scope så att bygget ryms i budgeten.');
  case 'senaste_bygge':return f(cell+', senaste bygget: '+b+'.',
   'Öppna cellens Arbetsrum och läs varför. Zeus kör om ett stannat bygge själv; går det inte vidare får du en fråga i beslutskön.',
   pid?[{t:'Öppna Arbetsrum',h:'#projekt/'+pid+'/arbetsrum'},{t:'Öppna beslutskön',h:'#beslut',n:'ko'}]:[{t:'Öppna byggkartan',h:'#byggkarta'}],'Kör om delen med en starkare modell.');
  default:return f(a.rubrik+': '+b+'.','Läs beviset i Roadmap och audit. Be Codex rätta det om det behövs.',[],'Ta reda på varför '+a.rubrik+' är rött och rätta det.');
 }
}
// Läget för ett kort i ritningen eller skyddsnäten. d.kalla säger vilken data som avgör.
function kartaKortLage(d,D){
 const ut={lage:{niva:'info',text:'Det här kortet har ingen egen kontroll. Det som väntar på dig står i beslutskön.'},fel:[],atgarder:d.atgarder||[]};
 const k=d.kalla||'',okand=(namn,x)=>({niva:'okand',text:namn+' kunde inte läsas ('+x.fel+'). Läget är okänt.'});
 if(k==='ko'){
  const n=D.ko.data?.length||0;
  ut.lage=D.ko.fel?okand('Beslutskön',D.ko):n?{niva:'vantar',text:kartaAntal(n,'fråga väntar','frågor väntar')+' på ditt svar i beslutskön.'}:{niva:'ok',text:'Inget väntar på ditt svar.'};
 }else if(k==='felko'){
  // 420: antalet är källans count(*), inte listans längd (listan är de 50 senaste).
  const n=kartaFelkoN(D);
  if(n===null)ut.lage=okand('Felköns antal',{fel:D.agarlage?.fel||'källan zeus_agarlage'});
  else if(D.felko.fel&&n)ut.lage={niva:'fel',text:n+' uppdrag har fastnat i felkön. Listan kunde inte läsas ('+D.felko.fel+').'};
  else if(n){const f0=D.felko.data?.[0];ut.lage={niva:'fel',text:n+' uppdrag har fastnat i felkön.'};
   ut.fel=[{vad:n+' uppdrag kom inte vidare efter alla omförsök.'+(f0?' Senast: '+String(f0.mal||f0.id).slice(0,120)+'.':''),
    nasta:'Stoppvakten frågar dig om varje fastnat uppdrag i beslutskön. Svara där, eller öppna felkön i Läge och drift och välj Kör igen.'}];}
  else ut.lage={niva:'ok',text:'Inga uppdrag har fastnat.'};
 }else if(k==='instr'){
  const n=(D.instr.data||[]).filter(i=>i.status==='ny'||i.status==='pagar').length;
  ut.lage=D.instr.fel?okand('Instruktionerna',D.instr):{niva:'ok',text:n?kartaAntal(n,'instruktion väntar','instruktioner väntar')+' på Claudes svar. Inget väntar på dig.':'Claude har inga obesvarade instruktioner.'};
 }else if(k==='bryggan'){
  const ej=[['byggordrarna',D.bygg],['beslutskön',D.ko],['roadmapen',D.road],['audit',D.audit],['cellerna',D.celler],['styrningen',D.styr],['felkön',D.felko],['händelseloggen',D.hand],['instruktionerna',D.instr]].filter(([,x])=>x&&x.fel).map(([n])=>n);
  if(ej.length){ut.lage={niva:'fel',text:kartaAntal(ej.length,'källa','källor')+' kunde inte läsas.'};
   ut.fel=[{vad:'Sidan kunde inte läsa '+ej.join(', ')+'. Det som visas för dem är okänt, inte tomt.',nasta:'Uppdatera sidan. Står felet kvar, skriv till Claude här nedanför.'}];}
  else ut.lage={niva:'ok',text:'Sidan läser läget ur databasen nu och var 30:e sekund. Alla källor gick att läsa.'};
 }else if(k.startsWith('audit:')||k==='budget'||k==='bygge'){
  const kontroll=k.startsWith('audit:')?k.slice(6):k==='budget'?'budget':'senaste_bygge';
  if(D.audit.fel)ut.lage=okand('Audit',D.audit);
  else{
   const rader=D.audit.data.filter(a=>a.kontroll===kontroll),roda=rader.filter(a=>a.lage==='fel'),gula=rader.filter(a=>a.lage==='varning');
   const namn=a=>a.project_id?(D.cellNamn[a.project_id]||'Cellen')+': ':'';
   if(!rader.length)ut.lage={niva:'info',text:'Audit har ingen kontroll för det här ännu.'};
   else if(roda.length){ut.fel=roda.map(a=>kartaAuditFel(a,a.project_id?D.cellNamn[a.project_id]:''));
    ut.lage={niva:'fel',text:'Rött: det här fungerar inte just nu. Se vad som är fel och nästa steg nedan.'};
    ut.atgarder=kartaUnika(ut.fel.flatMap(f=>f.atgarder).concat(ut.atgarder));}
   else if(gula.length)ut.lage={niva:'varning',text:'Gult i audit: '+gula.map(a=>namn(a)+a.bevis).join('; ')+'.'};
   else if(rader.some(a=>a.lage==='info'))ut.lage={niva:'info',text:'Pågår: '+rader.filter(a=>a.lage==='info').map(a=>namn(a)+a.bevis).join('; ')+'.'};
   else ut.lage={niva:'ok',text:rader.length===1?'Grönt i audit: '+rader[0].bevis+'.':'Alla '+rader.length+' kontroller i audit är gröna.'};
  }
 }else if(k==='grind'){
  if(D.styr.fel)ut.lage=okand('Styrningen',D.styr);
  else{const grona=D.styr.data.filter(s=>s.grind_gron).map(s=>D.cellNamn[s.project_id]||String(s.projekt||'Cellen'));
   ut.lage=grona.length?{niva:'vantar',text:'Grinden till nästa steg är grön för '+grona.join(', ')+'. Steg upp kräver ditt ja.'}:{niva:'info',text:'Ingen cell har grön grind till nästa steg än.'};}
 }
 return ut;
}
// Läget för en projektcell: rött i audit först, sedan frågor som väntar på dig, sedan gult.
// Det som väntar på dig i cellen kommer ur projektens läge (308), samma rad som Arbetsrum och Portfölj.
// Okänt läge är okänt: cellen blir aldrig grön med "inget väntar på dig" när läget inte kunde läsas.
function kartaCellLage(c,D){
 const pid=c.project_id,atgarder=[{t:'Öppna cellens Styrning',h:'#projekt/'+pid+'/styrning'},{t:'Öppna Arbetsrum',h:'#projekt/'+pid+'/arbetsrum'}];
 const lr=D.lage&&!D.lage.fel?lageRad(pid,D.lage.data):undefined;
 const fragor=lageAntalVantar(lr);
 // Åtgärderna per källa (Codex på #815): ägarens ärenden visas i Cockpitens åtgärdslista, beslut i beslutskön, och
 // vantar_dig utan poster (nästa steg) i Arbetsrum. Var och en räknas för sig.
 const dig=lageDig(lr)||[],arenden=dig.filter(v=>lageVantarTyp(v)==='arende').length,nasta=dig.some(v=>lageVantarTyp(v)==='nasta'),beslut=dig.filter(v=>lageVantarTyp(v)==='beslut').length;
 if(nasta)atgarder.unshift({t:'Nästa steg i Arbetsrum',h:'#projekt/'+pid+'/arbetsrum'});
 if(arenden)atgarder.unshift({t:'Öppna åtgärdslistan ('+arenden+' '+(arenden===1?'ärende':'ärenden')+')',h:'#cockpit'});
 if(beslut)atgarder.unshift({t:'Svara i beslutskön ('+beslut+' väntar)',h:'#beslut'});
 if(D.audit.fel)return {lage:{niva:'okand',text:'Audit kunde inte läsas; cellens läge är okänt.'},fel:[],atgarder};
 const rader=D.audit.data.filter(a=>a.project_id===pid),roda=rader.filter(a=>a.lage==='fel'),gula=rader.filter(a=>a.lage==='varning');
 const namn=String(c.namn).split(':')[0];
 if(roda.length){const fel=roda.map(a=>kartaAuditFel(a,namn));
  return {lage:{niva:'fel',text:'Rött: det här fungerar inte just nu. Se vad som är fel och nästa steg nedan.'},fel,atgarder:kartaUnika(atgarder.concat(fel.flatMap(f=>f.atgarder)))};}
 // Qodo på #815: okänt läge döljer inte gult i audit; båda står i texten.
 if(fragor===null)return {lage:{niva:'okand',text:lageOkandText(lr)+' Om något väntar på dig i cellen är okänt.'+(gula.length?' Gult i audit: '+gula.map(a=>a.rubrik+': '+a.bevis).join('; ')+'.':'')},fel:[],atgarder};
 if(fragor)return {lage:{niva:'vantar',text:kartaAntal(fragor,'sak i cellen väntar','saker i cellen väntar')+' på dig: '+lageDig(lr).map(lageVantarText).join('; ')+'.'},fel:[],atgarder};
 if(gula.length)return {lage:{niva:'varning',text:'Gult i audit: '+gula.map(a=>a.rubrik+': '+a.bevis).join('; ')+'.'},fel:[],atgarder};
 return {lage:{niva:'ok',text:'Inget rött i audit och inget väntar på dig.'+(lageVilande(lr).length?' '+lageVilandeText(lr):'')},fel:[],atgarder};
}

// ---- Senast hänt: Tid | Vad | Utfall ----
// Tekniska ord ur loggen på svenska. Okända ord med understreck blir ord med mellanslag.
const HANT_ORD={bygge_fel:'byggfel',runtime_fel:'körfel',start_uteblev:'starten uteblev',forvantade_fel:'förväntade fel',ersatt_plan:'ersatt av en ny plan',fel_nyckel:'fel nyckel',
 runnerkostnad_over_reservation:'körkostnaden blev högre än reservationen',runnerkostnad_okand_eller_ogiltig:'körkostnaden är okänd'};
// Statusordet först i detaljen -> [bricka, chipklass, förklaring när inget annat finns, vikt vid sammanslagning].
const HANT_STATUS={verkstalld:['Verkställd','projekt','',2],klar:['Klar','projekt','',1],godkand:['Klar','projekt','Godkänd',1],ja:['Klar','projekt','Du svarade ja',1],
 beviljad:['Klar','projekt','Beviljad',1],nej:['Klar','','Du svarade nej',1],avslagen:['Klar','','Avslagen',1],sankt:['Klar','','Sänkt',1],inaktuell:['Klar','','Inaktuell',1],omklassificerad:['Klar','','Omklassificerad · ärende',1],
 misslyckad:['Misslyckad','fel','',3],underkand:['Misslyckad','fel','Underkänd',3],stoppad:['Misslyckad','fel','Stoppad',3],avbruten:['Misslyckad','fel','Avbruten',3],
 bygge_fel:['Misslyckad','fel','Byggfel',3],vantar:['Väntar','hog','',1],begard:['Väntar','hog','Begärd',1],startad:['Väntar','hog','Körs',1]};
const hantOversatt=s=>String(s??'').replace(/\b[a-z]+(?:_[a-z]+)+\b/g,w=>HANT_ORD[w]||w.replace(/_/g,' '));
// Rubriken utan tekniska prefix som "[BYGGORDER 1414d1d3-…]".
const hantVad=r=>String(r??'').replace(/^(\s*\[[^\]]{0,160}\])+\s*/,'').trim()||String(r??'');
const hantTid=v=>tid(v).replace(/\./g,'');
function hantUtfall(e){
 let d=String(e.detalj??'').trim();
 if(e.typ==='beslut')d=d.replace(/^Svar:\s*/,'');
 const delar=d.split(' · '),ord=delar[0].trim(),rest=hantOversatt(delar.slice(1).join(' · ')).trim();
 if(e.typ==='installning'){const h={insert:'Lagt till',update:'Ändrat',delete:'Borttaget'}[ord];return {bricka:'Ändrad',klass:'zeus',forklaring:h?[h,rest].filter(Boolean).join(': '):hantOversatt(d),vikt:1};}
 const s=HANT_STATUS[ord];
 if(s){const extra=[s[2],rest].filter(Boolean).join(': ');return {bricka:s[0],klass:s[1],forklaring:extra,vikt:s[3]};}
 const fri=hantOversatt(d);
 return {bricka:'Klar',klass:'',forklaring:fri,vikt:0};
}
// Raderna nyast först; samma rubrik (utan prefix) och samma minut slås ihop. Den viktigaste
// händelsen behålls (misslyckad före verkställd före klar).
function hantRader(lista){
 const ut=[],index=new Map();
 for(const e of lista||[]){
  const vad=hantVad(e.rubrik),ms=Date.parse(e.tid),nyckel=vad+'|'+(Number.isFinite(ms)?Math.floor(ms/6e4):e.tid);
  const rad={tid:e.tid,vad,...hantUtfall(e)};
  if(index.has(nyckel)){const i=index.get(nyckel);if(rad.vikt>ut[i].vikt)ut[i]=rad;continue;}
  index.set(nyckel,ut.length);ut.push(rad);
 }
 return ut;
}
function hantTabell(rader){
 if(!rader.length)return '<p class="dampad">Inget har hänt ännu.</p>';
 return '<div class="hant" role="table" aria-label="Senast hänt"><div class="hant-rad hant-huvud" role="row"><span role="columnheader">Tid</span><span role="columnheader">Vad</span><span role="columnheader">Utfall</span></div>'
  +rader.map(r=>'<div class="hant-rad" role="row"><span class="hant-tid" role="cell">'+esc(hantTid(r.tid))+'</span>'
   +'<span class="hant-vad" role="cell" title="'+esc(r.vad)+'">'+esc(r.vad)+'</span>'
   +'<span class="hant-utfall" role="cell"><span class="chip'+(r.klass?' '+r.klass:'')+'">'+esc(r.bricka)+'</span>'+(r.forklaring?'<span class="hant-forklaring" title="'+esc(r.forklaring)+'">'+esc(r.forklaring.slice(0,160))+'</span>':'')+'</span></div>').join('')+'</div>';
}

// ---- Byggordrarna: vem som bygger och granskar, och senaste bygget i den godkända planen ----
// Leverantörens namn kommer ur ckLevNamn (zeus_providers eller den allmänna namnlistan); modellnamnet görs
// läsbart ur modellsträngen i ordern. Inga modeller står i koden. En order utan vald modell visar inget.
async function lasKartaBygg(){
 const [planer,ordrar]=await Promise.all([
  lasTabell(sb.from('zeus_byggplaner').select('id,project_id,version,status').order('created_at',{ascending:false}).limit(500),'Byggplanerna'),
  lasTabell(sb.from('zeus_byggorder').select('id,plan_id,project_id,del_nr,status,kostnad_sek,utfall,bygg_leverantor,bygg_modell,granskare_leverantor,granskare_modell,created_at,uppdaterad_at').order('uppdaterad_at',{ascending:false}).limit(500),'Byggordrarna')]);
 // 230: planen som roadmapen visar per projekt, som zeus_byggplan_gallande: den godkända, annars den senast klara.
 const galler={};
 for(const p of planer){
  if(p.status!=='godkand'&&p.status!=='klar')continue;
  const g=galler[p.project_id];
  if(!g||(p.status==='godkand'&&g.status!=='godkand')||(p.status===g.status&&p.version>g.version))galler[p.project_id]=p;
 }
 return {planStatus:Object.fromEntries(planer.map(p=>[p.id,p.status])),galler:Object.fromEntries(Object.entries(galler).map(([k,p])=>[k,p.id])),ordrar};
}
// "claude-sonnet-4-6" → "Claude Sonnet 4.6", "gemini-2.5-pro" → "Gemini 2.5 Pro". Datum och sökväg tas bort.
function kartaModellNamn(m){
 const ord=String(m).split('/').pop().split('@')[0].split(/[-_\s]+/).filter(t=>t&&!/^\d{6,}$/.test(t));
 const ut=[];for(const t of ord){const siffra=/^\d+(\.\d+)*$/.test(t);
  if(siffra&&ut.length&&/^\d+(\.\d+)*$/.test(ut[ut.length-1]))ut[ut.length-1]+='.'+t;else ut.push(siffra?t:t[0].toUpperCase()+t.slice(1));}
 return ut.join(' ');
}
// Leverantören bredvid modellen: "Anthropic (Claude)" blir "Anthropic", "Gemini (Vertex EU)" blir "Vertex EU"
// när modellen redan börjar med Gemini. Utan modell visas leverantörens hela namn.
function kartaLevNamn(l,modell){
 const n=String((typeof ckLevNamn==='function'?ckLevNamn(l):l)||l),m=/^(.+?)\s*\((.+)\)$/.exec(n);
 if(!modell||!m)return n;
 // "Google Gemini (Vertex AI, EU)" med modellen Gemini … blir "Vertex AI, EU", så att Vertex och AI Studio skiljs åt.
 const ml=modell.toLowerCase();
 return m[1].split(/\s+/).some(w=>w&&ml.startsWith(w.toLowerCase()))?m[2]:m[1];
}
function kartaRoll(l,m){
 const mn=m?kartaModellNamn(m):'';
 return mn?(l?mn+' ('+kartaLevNamn(l,mn)+')':mn):l?kartaLevNamn(l,''):'';
}
function kartaModellText(o){
 if(!o)return '';
 const b=kartaRoll(o.bygg_leverantor,o.bygg_modell),g=kartaRoll(o.granskare_leverantor,o.granskare_modell);
 return [b&&'byggare '+b,g&&'granskare '+g].filter(Boolean).join(' · ');
}
// Ordern för en del i roadmapen: samma del i projektets gällande plan (godkänd, annars senast klar), senast
// skapade (som zeus_roadmap).
function kartaOrderForDel(r,B){
 if(!r||r.kalla!=='byggplan'||!B?.data)return null;
 const {planStatus,ordrar}=B.data,g=B.data.galler?.[r.project_id];
 return ordrar.filter(o=>o.project_id===r.project_id&&o.del_nr===r.ordning&&(g?o.plan_id===g:planStatus[o.plan_id]==='godkand'))
  .sort((a,b)=>String(b.created_at).localeCompare(String(a.created_at)))[0]||null;
}
// Senaste ordern för ett projekt: i den godkända planen, annars den senast ändrade i en plan med känd status som
// varken är ersatt eller spärrad (418: en spärrad plan bygger inget, så dess order är inte aktuell). En okänd eller
// saknad planstatus räknas inte som aktuell, så en framtida status måste tas ställning till här.
const KARTA_AKTUELL_PLAN=['godkand','klar','forslag','avslagen'];
function kartaSenasteOrder(pid,B){
 const {planStatus,ordrar}=B.data,egna=ordrar.filter(o=>o.project_id===pid)
  .sort((a,b)=>String(b.uppdaterad_at).localeCompare(String(a.uppdaterad_at)));
 return egna.find(o=>planStatus[o.plan_id]==='godkand')||egna.find(o=>KARTA_AKTUELL_PLAN.includes(planStatus[o.plan_id]))||null; // okänd planstatus räknas inte som aktuell
}
const KARTA_ORDER_ORD={planerad:'planerad',byggs:'byggs',granskas:'granskas',godkand:'godkänd',underkand:'underkänd',stoppad:'stoppad'};
// Auditens Senaste bygge och granskning tar senaste avslutade ordern oavsett plan, så en stoppad order ur en
// ersatt plan kan stå kvar som röd. Med byggordrarna läsbara byts raden mot senaste ordern i den godkända planen.
// Godkänd är grönt, underkänd och stoppad rött, en order som inte är klar (planerad, byggs, granskas) är info.
// Vyn zeus_audit (Roadmap och audit) har kvar den gamla regeln tills en migration rättar den.
function kartaRattaSenasteBygge(audit,B){
 if(!audit.data||!B?.data)return audit;
 const rad=(a,o)=>{
  const klar=['godkand','underkand','stoppad'].includes(o.status),mt=kartaModellText(o);
  const bevis='Del '+o.del_nr+' '+(KARTA_ORDER_ORD[o.status]||o.status)+(klar&&o.utfall?': '+String(o.utfall).slice(0,200):'')+(mt?' · '+mt:'');
  return {...a,lage:o.status==='godkand'?'ok':o.status==='underkand'||o.status==='stoppad'?'fel':'info',bevis};
 };
 const sedda=new Set();
 const data=audit.data.map(a=>{
  if(a.kontroll!=='senaste_bygge'||!a.project_id)return a;
  sedda.add(a.project_id);
  const o=kartaSenasteOrder(a.project_id,B);
  if(o)return rad(a,o);
  // Läsningen lyckades men alla projektets ordrar hör till ersatta eller spärrade planer: ingen aktuell order, inget rött.
  const egna=B.data.ordrar.filter(x=>x.project_id===a.project_id);
  if(egna.length)return {...a,lage:'info',bevis:egna.some(x=>B.data.planStatus[x.plan_id]==='sparrad')?'Ingen aktuell byggorder: planen är spärrad av ägaren och bygger inget':'Ingen aktuell byggorder: planerna är ersatta'};
  return a;
 });
 // Auditen har ingen rad förrän en order är avslutad. Ett projekts första order (planerad, byggs, granskas) visas ändå.
 for(const pid of [...new Set(B.data.ordrar.map(o=>o.project_id))]){
  if(!pid||sedda.has(pid))continue;
  const o=kartaSenasteOrder(pid,B);
  if(o)data.push(rad({niva:'projekt',project_id:pid,kontroll:'senaste_bygge',rubrik:'Senaste bygge och granskning',kalla:'byggorder'},o));
 }
 return {data};
}
