// ---------- v3: Beslutskortens klartext ----------
// Tobias 2026-12-08: "det är omöjligt för mig att förstå detta när det ser ut som det gör och är skrivet som det är".
// Varje kort i Beslutskön ska gå att besluta från på några sekunder, på svenska och utan fackord:
//   1. en rubrik som säger vad det gäller, 2. en mening om varför beslutet behövs,
//   3. Zeus rekommendation och vad Ja och Nej leder till, 4. hashar, länkar, ID:n och PR-nummer under Detaljer.
// Översättningen görs här i klienten och ändrar ingenting i databasen. Det är med avsikt: vakterna och
// självtesterna i G0 känner igen frågorna på deras ursprungliga text (t.ex. 'Skyddad merge: #<nr> ' i 272/320 och
// 'Utredning behöver ditt beslut%' i 306), så en ändrad text i databasen skulle kunna bryta dem. Originaltexten
// visas alltid oförändrad i Detaljer, så inget döljs: klartexten är en läsning av samma fråga, inget nytt beslut.
// Okända korttyper får den allmänna städningen (ID:n och länkar flyttas till Detaljer, kända fackord byts ut).
const KT_UUID=/\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/gi;
const KT_SHA=/\b(?=[0-9a-f]*\d)(?=[0-9a-f]*[a-f])[0-9a-f]{7,40}\b/g;
const KT_URL=/https?:\/\/[^\s)]+/g;
const KT_MODELL=/\b(?:anthropic|openai|google|gemini_vertex_eu|moonshot|deepseek|xiaomi_mimo|mistral|xai)\/[\w.\-]+(?:\s*\(nivå \d+\))?/gi;
// Ord och fraser som byts mot vardagssvenska. Bara hela fraser som betyder samma sak i alla kort.
const KT_ORD=[
 [/\bsquash-mergas\b/g,'läggs in'],[/\bautomatmerge\b/g,'automatisk inläggning'],[/\bproduktionsmigration\b/g,'ändring i den riktiga databasen'],
 [/\bför denna head\b/g,'för den här versionen'],[/\bpå denna head\b/g,'på den här versionen'],[/\bexakt head\b/g,'exakt version'],
 [/\bmergas\b/g,'läggs in'],[/\bmergad\b/g,'inlagd'],[/\bmergen\b/g,'inläggningen'],[/\bmerga\b/g,'lägga in'],[/\bmerge\b/g,'inläggning'],
 [/\bCI är grön\b/g,'de automatiska testerna är godkända'],[/\bnär CI är grön\b/g,'när de automatiska testerna är godkända'],
 [/\bi felkön\b/g,'i listan över fel'],[/\bCockpit\b/g,'Kommandobryggan'],[/\bmain\b/g,'huvudkoden'],
 [/\bdriftflödet\b/g,'den vanliga installationen'],[/\bverkställaren\b/g,'Zeus automatik'],
];
const kt=v=>typeof v==='string'?v.trim():'';
function ktStada(t){
 let s=kt(t);if(!s)return '';
 s=s.replace(KT_URL,'').replace(KT_UUID,'').replace(KT_SHA,'').replace(KT_MODELL,'AI-modellen');
 // Hänvisningar till migrationsnummer och interna granskningar: "(316)", "(269, 320)", "(Qodo …)", "(som Kör igen i felkön)".
 s=s.replace(/\s*\((?:\d{3}(?:[,\s–-]+\d{3})*|Qodo[^()]*|Codex[^()]*|som [^()]*i felkön|[^()]*\b\d{3}:s?\b[^()]*)\)/g,'');
 // Bakåtlänkar som "Tobias 2026-11-07" i en förklaring.
 s=s.replace(/\s*\(Tobias \d{4}-\d{2}-\d{2}[^()]*\)/g,'');
 for(const [re,ny] of KT_ORD)s=s.replace(re,ny);
 return s.replace(/\[[A-ZÅÄÖ_]{3,}[^\]]*\]/g,'').replace(/\s+([.,;:])/g,'$1').replace(/\(\s*\)/g,'').replace(/[ \t]{2,}/g,' ').replace(/^[\s.,;:–-]+/,'').trim();
}
// Första meningen (eller raden) som inte bara är teknik: "Exakt kodversion:", "CI:", "Order …", "Ärende …".
const KT_TEKNIKRAD=/^(?:Exakt kodversion|CI|Åtgärd|Riskbaserad verifiering|Frivillig AI-granskning|Order|Ärende|Rekommendation)\b/i;
function ktForstaMening(t){
 const rader=kt(t).split(/\n+/).map(x=>x.trim()).filter(x=>x&&!KT_TEKNIKRAD.test(x));
 const r=(rader[0]||'').replace(/^Varför:\s*/i,'');
 const m=/^(.+?[.!?])(?:\s|$)/.exec(r);
 return ktStada(m?m[1]:r);
}
// En rad "Etikett: text" ur en förklaring (t.ex. "Varför: …" eller "Rekommendation: …").
function ktRad(t,etikett){const m=new RegExp('(?:^|\\n)\\s*'+etikett+':\\s*([^\\n]+)','i').exec(kt(t));return m?m[1].trim():'';}
// Projektets namn utan underrubrik ("Polymorphic AI Engine: AI som …" → "Polymorphic AI Engine").
function ktProjekt(r){return kt(r&&r.projekt).split(':')[0].trim();}
function ktMedProjekt(p,t){return p&&!t.startsWith(p)?p+': '+t:t;}
// PR-titlar börjar ofta med en intern kod ("AGARBESLUT:", "X5:", "K12b:", "433:"). Koden översätts eller tas bort,
// och ett avslutande migrationsnummer i parentes ("(433)") flyttas till Detaljer.
const KT_PR_PREFIX=[[/^(?:AGARBESLUT|Ägarbeslut|Styrfiler|Styrförtydligande)\b[^:]*:\s*/i,'Zeus regler: '],[/^DRIFT_JA\b[^:]*:\s*/i,'Tillstånd att installera i databasen: '],
 [/^Drift-ja\b[^:]*:\s*/i,'Tillstånd att installera i databasen: '],[/^CI(?:-[\wåäö]+)?:\s*/i,'automatiska tester: '],[/^Kvitto:\s*/i,'Kvitto: '],[/^Växeln:\s*/i,'modellväxeln: ']];
function ktPrTitel(t){
 let s=kt(t);
 for(const [re,ny] of KT_PR_PREFIX)if(re.test(s)){s=s.replace(re,ny);return ktStada(s.replace(/\s*\(\d{3}(?:[,\s–-]+\d{3})*\)\s*$/,''));}
 s=s.replace(/^(?:[A-ZÅÄÖ]{1,3}\d+[a-z]?|\d{3})(?:\s+steg\s+\d+)?\s*[:·—–-]\s*/,'');
 return ktStada(s.replace(/\s*\(\d{3}(?:[,\s–-]+\d{3})*\)\s*$/,''));
}
const ktKr=v=>{const n=Number(String(v).replace(',','.'));return Number.isFinite(n)?n.toLocaleString('sv-SE',{maximumFractionDigits:2})+' kr':v+' kr';};
// Tekniska uppgifter för Detaljer: länkar, ID:n, kodversioner och PR-nummer ur frågans alla texter.
function ktDetaljer(r,a){
 const ut=[],sett=new Set(),add=(l,v,href)=>{const k=l+'|'+v;if(v&&!sett.has(k)){sett.add(k);ut.push({l,v,href:href||''});}};
 const allt=[r&&r.rubrik,a&&a.rubrik,a&&a.forklaring,r&&r.beskrivning,a&&a.vid_ja,a&&a.vid_nej,a&&a.rekommendation,a&&a.bunt].map(kt).join('\n');
 if(a&&Number.isInteger(a.pr_nummer))add('PR-nummer','#'+a.pr_nummer);
 const o=a&&a._overlamning;
 if(o&&o.pr){add('PR-nummer','#'+o.pr);const u='https://github.com/Carneteg/project-zeus/pull/'+o.pr;add('Ändringen på GitHub',u,u);}
 if(o&&o.gren)add('Gren',o.gren);
 for(const m of allt.matchAll(/(?:^|[^\w&])#(\d{2,5})\b/g))add('PR-nummer','#'+m[1]);
 for(const m of allt.matchAll(/(Ärende|Order|Uppdrag)\s+([0-9a-f]{8}-[0-9a-f-]{27})/gi))add(m[1][0].toUpperCase()+m[1].slice(1).toLowerCase(),m[2]);
 for(const m of allt.matchAll(/Exakt kodversion:\s*([0-9a-f]{7,40})/gi))add('Kodversion',m[1]);
 for(const m of allt.matchAll(/riskklass\s+(\w+)/gi))add('Riskklass',m[1]);
 for(const m of allt.matchAll(KT_MODELL))add('AI-modell',m[0].replace(/[.,;]+$/,''));
 for(const m of allt.matchAll(KT_URL)){
  const u=m[0].replace(/[.,;]+$/,'');
  add(/\/checks\b/.test(u)?'Testresultat':/pullrequestreview|#issuecomment/.test(u)?'Granskning':/\/pull\/\d+/.test(u)?'Ändringen på GitHub':'Länk',u,u);
 }
 return ut;
}
// Vem som skrev en överlämning (476:s skrivare_476).
const KT_SKRIVARE={codex:['Codex','Codex'],claude:['Claude','Claudes'],om:['Driftansvarig','Driftansvariges']};
// "14 dec" ur en tidsstämpel, eller tomt.
function ktDag(t){const d=Date.parse(t||'');return Number.isFinite(d)?'den '+new Date(d).toLocaleDateString('sv-SE',{day:'numeric',month:'short',timeZone:'Europe/Stockholm'}).replace('.',''):'';}
// 476:s kort pekar bara på ett ärende. Läs ärendets PR, gren, skrivare och senaste rörelse, och PR-titeln ur
// zeus_agent_pr, med ägarens session (RLS is_admin). Går det inte att läsa blir kortet ändå begripligt, bara utan titel.
async function ktLasOverlamning(rader){
 const ref=new Map();
 for(const a of rader||[]){const m=/^overlamning476:(?:merge:)?([0-9a-f-]{36})$/i.exec(kt(a&&a.bunt));if(m)ref.set(a.id,m[1]);}
 if(!ref.size)return;
 try{
  const {data:ar,error}=await sb.from('zeus_arende').select('id,rubrik,pr_nummer,gren_476,skrivare_476,senast_sedd_at').in('id',[...new Set(ref.values())]);
  if(error||!Array.isArray(ar))return;
  const prs=[...new Set(ar.map(x=>x.pr_nummer).filter(Number.isInteger))];let titlar=new Map();
  if(prs.length){const {data:pr}=await sb.from('zeus_agent_pr').select('pr_nummer,titel').in('pr_nummer',prs);if(Array.isArray(pr))titlar=new Map(pr.map(x=>[x.pr_nummer,x.titel]));}
  const per=new Map(ar.map(x=>[x.id,x]));
  for(const a of rader){const x=per.get(ref.get(a.id));if(x)a._overlamning={pr:Number.isInteger(x.pr_nummer)?x.pr_nummer:null,titel:kt(titlar.get(x.pr_nummer)),rubrik:kt(x.rubrik),gren:kt(x.gren_476),skrivare:kt(x.skrivare_476),senast:x.senast_sedd_at};}
 }catch{/* kortet visas utan titel */}
}
// Varje korttyp: känns igen på bunt, fragat_av eller rubrik, och ger rubrik, varför, rekommendation, ja och nej.
// Returnerar null när typen inte känns igen; då gäller den allmänna städningen.
function ktTyp(r,a){
 const rub=kt(a&&a.rubrik)||kt(r.rubrik),bunt=kt(a&&a.bunt),av=kt(a&&a.fragat_av),fk=kt(a&&a.forklaring)||kt(r.beskrivning);
 const vj=kt(a&&a.vid_ja),vn=kt(a&&a.vid_nej),rek=kt(a&&a.rekommendation),p=ktProjekt(r);
 let m;
 // Produktförslag (431): vad Zeus vill bygga, före byggplanen.
 if(r.kalla==='produktforslag')return {typ:'produktforslag',rubrik:ktMedProjekt(p,'Ska Zeus bygga så här?'),varfor:fk,rek:'',ja:'',nej:''};
 // 497: databasens kort säger själv vad som har hänt, vad det påverkar, vad Zeus rekommenderar och vad ett ja startar.
 if(/^(utredning269|overlamning476):/.test(bunt)&&/^Zeus lägger (ärendet|arbetet) hos /.test(vj)){
  const o=(a&&a._overlamning)||{},paverkan=ktStada(kt(a&&a.risk)),svar={rek:ktStada(rek),ja:ktStada(vj),nej:ktStada(vn)};
  if(bunt.startsWith('overlamning476:')){
   const vad=o.titel?'”'+ktKortTitel(ktPrTitel(o.titel))+'”':'en ändring i Zeus';
   if(/^Lägg in en godkänd ändring:/.test(kt(a&&a.rubrik)))return {typ:'overlamning',rubrik:'Lägg in en godkänd ändring: '+vad,
    varfor:'Ändringen är granskad och godkänd, men bara du får lägga in den.'+(o.pr?' Den finns på GitHub (länken finns under Detaljer).':'')+(paverkan?' '+paverkan:''),...svar};
   return {typ:'overlamning',rubrik:'Tre granskningar utan godkännande: '+vad,
    varfor:'Din regel är att du då avgör om arbetet ska fortsätta.'+(o.pr?' Skälen står på GitHub (länken finns under Detaljer).':'')+(paverkan?' '+paverkan:''),...svar};
  }
  return {typ:'utredning',rubrik:ktMedProjekt(p,ktStada(rub)),varfor:ktStada(fk+(paverkan?' '+paverkan:'')),...svar};
 }
 // Överlämningsvakten (476): en överlämnad PR eller uppgift har stått still, eller driftansvarig (OM) har inte kvitterat den.
 // Databasens kort säger bara "Ärende <id>", så PR-titeln, vem som lämnade över och sedan när läses ur ärendet
 // (ktLasOverlamning, ägarens session). Ingenting läser svaret: Ja och Nej stänger bara kortet.
 if(bunt.startsWith('overlamning476:')){
  const o=(a&&a._overlamning)||{},[vem,vems]=KT_SKRIVARE[o.skrivare]||['En agent','En agents'],sedan=ktDag(o.senast);
  const vad=o.titel?'”'+ktKortTitel(ktPrTitel(o.titel))+'”':o.pr?'en ändring på GitHub':o.rubrik?'”'+ktKortTitel(o.rubrik)+'”':'ett arbete';
  const om=/kvitterat|kvittens/i.test(rub);
  return {typ:'overlamning',rubrik:vems+(o.pr?' ändring står still: ':' överlämning står still: ')+vad,
   varfor:om?vem+' har lämnat över arbetet för kontroll, men driftansvarig har inte bekräftat att arbetet har tagits emot.'
    :vem+' har lämnat över arbetet för kontroll, och det har inte rört sig'+(sedan?' sedan '+sedan:' på länge')+'. Zeus vakt skickar därför frågan till dig.',
   rek:(o.pr?'Läs ändringen (länken finns under Detaljer) och avgör':'Avgör')+' om någon ska ta över arbetet. Svaret här startar ingenting.',
   ja:'Det sparas att arbetet ska följas upp för hand. Inget startar av sig självt: be Claude eller Codex ta upp det.',
   nej:'Arbetet får vänta. Inget ändras och inget startar.'};
 }
 // Skyddad merge (272/316/320/395): en ändring som bara får gå in med ägarens ja.
 if((m=/^Skyddad merge: #(\d+)\s+(.*)$/s.exec(rub))){
  const titel=ktPrTitel(m[2]),risk=(/riskklass\s+(\w+)/i.exec(fk)||[])[1]||'',regler=/^Zeus regler|^Tillstånd/.test(titel);
  const vantarKvalitet=/väntar på giltigt kvalitetsbevis/i.test(vj);
  return {typ:'skyddad',titel,vantarKvalitet,rubrik:'Godkänn ändring i Zeus – '+titel.replace(/^Zeus regler: /,'regler: '),
   varfor:regler?'Ändringen rör Zeus regler, och sådana får bara ändras med ditt ja.':risk==='kritisk'?'Ändringen räknas som hög risk, så den får bara gå in med ditt ja.':'Den här ändringen får bara gå in med ditt ja.',
   // Databasens rekommendation är neutral (läs och avgör själv), så klartexten är det också.
   rek:vantarKvalitet?'Läs vad ändringen gör och svara. Lägg inte in den förrän Kommandobryggan visar att den är provad.':'Läs vad ändringen gör och svara Ja om du godkänner den.',
   ja:vantarKvalitet?'Ditt ja sparas. Zeus provar först att ändringen fungerar och går att ta tillbaka, och säger till när du kan lägga in den. Inget läggs in automatiskt.':'Ditt ja sparas. Du lägger sedan själv in ändringen på GitHub (länken finns under Detaljer). Inget läggs in automatiskt.',
   nej:'Ändringen läggs inte in. Underlaget sparas.'};
 }
 // Utredning (269): Zeus har försökt lösa ett problem och gett upp efter försöksgränsen.
 if(bunt.startsWith('utredning269:')||/^Utredning behöver ditt beslut:/.test(rub)){
  const arende=rub.replace(/^Utredning behöver ditt beslut:\s*/,''),forsok=(/(\d+) misslyckade försök/.exec(fk)||[])[1]||'';
  const kat=kt(a&&a.kategori);
  const orsak=/\(429\)/.test(fk)?' AI-leverantören stoppade anropen för att de var för många.':/\(402\)/.test(fk)?' AI-leverantören nekade för att saldot var slut.':/kräver en ägaråtgärd/.test(fk)?' Det här kräver något som bara du kan göra.':'';
  const qa=/^QA gav inget giltigt prov på (\S+) försök för (.+)$/s.exec(arende);
  const nyckel=kat==='nyckel',budget=kat==='budget_over_mandat';
  // 335 (kategori konto) använder samma bunt men en egen fråga: modellen kan inte väljas, och ägaren gör åtgärden själv.
  if(kat==='konto'||/^Utredningen kan inte välja modell:/.test(arende))return {typ:'utredning',
   rubrik:ktMedProjekt(p,'Zeus kan inte välja AI-modell för ”'+ktStada(arende.replace(/^Utredningen kan inte välja modell:\s*/,''))+'”'),
   varfor:'Det beror på kontot hos AI-leverantören, inte på en saknad nyckel. Zeus försöker inte igen utan ditt besked.',
   rek:ktStada(rek),ja:'Ditt beslut sparas. Provet, påfyllningen eller pausen gör du i Kommandobryggan eller hos leverantören; svaret startar inget själv.',
   nej:'Det står kvar pausat, och det som bygger på det väntar också.'};
  return {typ:'utredning',
   rubrik:qa?ktMedProjekt(p,'”'+ktStada(qa[2])+'” blev inte godkänd'):ktMedProjekt(p,'Zeus har fastnat: '+ktStada(arende)),
   varfor:(qa?'Zeus byggde det '+(qa[1]==='två'?'två gånger':qa[1]+' gånger')+' och testet underkände varje försök.':'Zeus har försökt lösa det'+(forsok?' '+forsok+' gånger':'')+' utan att lyckas.')+orsak+' Zeus försöker inte igen utan ditt besked.',
   rek:nyckel?'Ja – kontrollera kopplingen under Nycklar.':budget?'Ta ställning till budgeten. Ett ja här ändrar ingen budget.':'Ja – låt någon rätta det för hand.',
   ja:nyckel?'Du rättar kopplingen under Nycklar. Svaret i sig startar inget och kostar inget.':budget?'Ditt besked sparas. Ingen budget ändras och inget startar av svaret.':'Det markeras att det ska rättas för hand. Obs: inget startar av sig självt, någon måste ta upp det.',
   nej:'Det står kvar pausat, och det som bygger på det väntar också.'};
 }
 // Vakterna (217): någon ändrade koden eller databasen utanför den vanliga vägen.
 if(av==='merge_vakt'||av==='ddl_vakt'){
  const db=av==='ddl_vakt';
  return {typ:'vakt',rubrik:db?'Zeus databas ändrades utanför den vanliga vägen':'Zeus kod ändrades utan att gå via dig',
   varfor:'Om det var du, eller någon du bad om det, kan du svara Ja. Annars bör det utredas.',
   rek:'Nej – låt Claude utreda, om du inte själv gjorde eller bad om ändringen.',
   ja:'Du känner till ändringen och godkänner den i efterhand. Inget mer görs.',
   nej:'Claude tar reda på vem som gjorde ändringen och vad den påverkar. Inget återställs utan ditt ja.'};
 }
 // Stoppvakten (197): ett bygge eller projekt står still.
 if(av==='stoppvakt'){
  const varfor=ktVersal(ktStada(ktRad(fk,'Varför'))||ktForstaMening(fk)),rekRad=rek||ktRad(fk,'Rekommendation');
  if((m=/^Zeus har stannat:\s*(.*)$/s.exec(rub)))return {typ:'stopp',rubrik:ktMedProjekt(p,'bygget av ”'+ktKortTitel(m[1])+'” har stannat'),varfor,rek:ktStada(rekRad),ja:ktStada(vj),nej:ktStada(vn)};
  if((m=/^Projektet har inget nästa steg:\s*(.*)$/s.exec(rub)))return {typ:'stopp',rubrik:ktStada(m[1])+': inget nästa steg är planerat',varfor,rek:ktStada(rekRad),ja:ktStada(vj),nej:ktStada(vn)};
  if((m=/^Projektet står still:\s*(.*)$/s.exec(rub)))return {typ:'stopp',rubrik:ktStada(m[1])+' står still',varfor,rek:ktStada(rekRad),ja:ktStada(vj),nej:ktStada(vn)};
 }
 // Byggdelar som stoppats av kostnads- eller tidstaket, saknad budget, tidsbedömning eller förbedömning.
 if((m=/^Del (\d+) stoppad vid (kostnadstak|tidstak):\s*(.*)$/s.exec(rub))){
  const tak=(/taket \(([\d.]+) (kr|min)\)/.exec(fk)||[]),kost=(/Kostnad ([\d.]+) kr/.exec(fk)||[])[1];
  return {typ:'tak',rubrik:ktMedProjekt(p,'”'+ktKortTitel(m[3])+'” '+(m[2]==='tidstak'?'tog för lång tid':'blev dyrare än taket')),
   varfor:(m[2]==='tidstak'?'Försöket fick ta högst '+(tak[1]||'?')+' min och stoppades.':'Försöket fick kosta högst '+(tak[1]?ktKr(tak[1]):'?')+' och stoppades.')+(kost?' Det kostade '+ktKr(kost)+'.':''),
   rek:/förbedömningen/.test(rek)?'Ja – kör igen. Zeus väljer själv en starkare modell om det behövs.':ktStada(rek),
   ja:/^Claude genomför rekommendationen/.test(vj)?'Zeus gör som rekommendationen säger och kör delen igen.':ktStada(vj),nej:ktStada(vn)};
 }
 if((m=/^Del (\d+) väntar på ditt ja till tiden:\s*(.*)$/s.exec(rub))){
  const min=(/väntas behöva (\d+) min/.exec(fk)||[])[1],kost=(/Kostnaden väntas bli ([\d.]+) kr/.exec(fk)||[])[1],max=(/högst (\d+) min/.exec(fk)||[])[1];
  return {typ:'tid',rubrik:ktMedProjekt(p,'godkänn byggtid'+(min?' '+min+' min':'')+' för ”'+ktKortTitel(m[2])+'”'),
   varfor:'Delen behöver längre tid än vad Zeus får ge den utan att fråga.'+(min?' Zeus räknar med '+min+' min':'')+(kost?' och ungefär '+ktKr(kost):'')+(min?'.':''),
   rek:ktStada(rek)||'Ja.',ja:'Delen byggs'+(max?' och får ta högst '+max+' min':'')+'.',nej:ktStada(vn)};
 }
 if((m=/^Budgeten räcker inte för Del (\d+):\s*(.*)$/s.exec(rub))){
  const kvar=(/Kvar av orderns budget: ([\d.]+) kr/.exec(fk)||[])[1],pris=(/≈\s*([\d.]+) kr/.exec(fk)||[])[1];
  return {typ:'budget',rubrik:ktMedProjekt(p,'Budgeten räcker inte för ”'+ktKortTitel(m[2])+'”'),
   varfor:(kvar?ktKr(kvar)+' finns kvar':'Budgeten räcker inte')+(pris?', men den billigaste lämpliga modellen väntas kosta ungefär '+ktKr(pris):'')+'.',
   rek:ktStada(rek),ja:'Budgeten höjs så att den billigaste lämpliga modellen ryms, och delen körs igen.',nej:ktStada(vn)};
 }
 if((m=/^Del (\d+) pausad:\s*(.*)$/s.exec(rub)))return {typ:'paus',rubrik:ktMedProjekt(p,'”'+ktKortTitel(m[2])+'” är pausad'),varfor:ktForstaMening(fk),rek:ktStada(rek),ja:/^Claude genomför rekommendationen/.test(vj)?'Zeus gör som rekommendationen säger och kör delen igen.':ktStada(vj),nej:ktStada(vn)};
 if((m=/^Stoppad del i (.+?): del \d+\s+(.*)$/s.exec(rub)))return {typ:'stoppad_del',rubrik:ktStada(m[1])+': delen ”'+ktKortTitel(m[2])+'” har stoppats',varfor:'Byggaren kunde inte bygga delen så som den var beskriven.',rek:ktStada(rek),ja:ktStada(vj),nej:ktStada(vn)};
 if((m=/^Byggorder stoppad:\s*(.*)$/s.exec(rub)))return {typ:'order_stopp',rubrik:ktMedProjekt(p,'”'+ktKortTitel(m[1])+'” underkändes'),varfor:ktForstaMening(fk),rek:ktStada(rek)||'Ja – låt Zeus föreslå en ny plan för delen.',ja:ktStada(vj),nej:ktStada(vn)};
 // Projektpulsen: osäker kostnad och tjänster som behövs.
 if((m=/^Osäker modellkostnad att stämma av:\s*([\d.]+) kr/.exec(rub)))return {typ:'avstamning',rubrik:'Bokför en osäker AI-kostnad på '+ktKr(m[1]),
  varfor:'Ett anrop till en AI-modell fick inget kvitto. Tills kostnaden är bokförd kan modellen inte användas.',
  rek:'Ja, om du inte har ett exakt belopp från leverantören. Beloppet är det högsta det kan ha kostat.',
  ja:'Hela beloppet bokförs, spärren hävs och modellen provas igen.',nej:'Inget bokförs. Modellen är spärrad tills någon stämmer av det exakta beloppet.'};
 if((m=/^(.+): (\d+) tjänst\(er\) behövs$/.exec(rub)))return {typ:'tjanster',rubrik:ktStada(m[1])+' behöver '+(m[2]==='1'?'ett konto':m[2]+' konton')+' hos en extern tjänst',varfor:ktForstaMening(fk),rek:ktStada(rek),ja:ktStada(vj),nej:ktStada(vn)};
 // Ägarens avsikt, startunderlaget (baslinjen) och dess hinder.
 if(bunt==='agarens_avsikt'&&(m=/^(.+): ägarens avsikt \((\d+) frågor\)$/s.exec(rub)))return {typ:'avsikt',rubrik:ktStada(m[1])+': '+m[2]+' frågor som bara du kan svara på',
  varfor:'Zeus gissar aldrig vad du vill med projektet. Det som beror på svaren väntar; allt annat fortsätter.',rek:ktStada(rek),
  ja:'Skriv ett svar per fråga i kommentaren. Svaren sparas och det som väntade planeras.',nej:'Inget sparas. Zeus frågar igen tidigast om 7 dagar.'};
 if(bunt==='baslinje'&&(m=/^⚡?\s*Zeus Project Base\w+ Rep\w+:\s*(.*)$/s.exec(rub)))return {typ:'baslinje',rubrik:ktStada(m[1])+': stämmer Zeus bild av projektet?',
  varfor:'Zeus har läst projektet och skrivit vad som finns, vad som saknas och vart det ska. Inget planeras förrän du har godkänt bilden.',
  rek:'Läs rapporten. Svara Ja om den stämmer, annars Nej och skriv vad som ska ändras.',
  ja:'Bilden blir projektets mål, och Zeus börjar planera första steget. En kommentar sparas som dina egna ord.',
  nej:'Skriv vad som ska ändras i kommentaren. Zeus gör en ny version, och planeringen väntar på den.'};
 if(bunt.startsWith('baslinjehinder270:')&&(m=/^Baslinjerapport saknas:\s*(.*)$/s.exec(rub)))return {typ:'baslinjehinder',rubrik:ktStada(m[1])+': Zeus bild av projektet saknas',
  varfor:'Förra läsningen av projektet sparades aldrig, så projektet står still.',rek:'Ja – låt Zeus läsa projektet igen.',
  ja:'Zeus läser projektet igen. Du får sedan godkänna den nya bilden för sig.',nej:'Ingen ny läsning. Projektet står kvar stilla.'};
 // Driftfrågan (scripts/agent_aktivitet.py): texten är redan skriven i vardagsord och visas som den är.
 if(av==='driftfraga')return {typ:'drift',rubrik:rub,varfor:fk,rek:kt(rek),ja:kt(vj),nej:kt(vn)};
 // Merge och drift som någon har frågat om för hand.
 if((m=/^Merga Zeus självbygge:\s*del \d+,\s*(.*)$/s.exec(rub)))return {typ:'sjalvbygge',rubrik:'Godkänn Zeus eget bygge – '+ktKortTitel(m[1]),varfor:'Zeus har byggt en del av sig själv. Testerna och granskaren har godkänt den.',rek:ktStada(rek),ja:ktStada(vj),nej:ktStada(vn)};
 if((m=/^(?:Merga|Godkänn kodmerge av)\s*#?(\d+)?[^:]*:\s*(.*)$/s.exec(rub)))return {typ:'merge',rubrik:'Godkänn ändring i Zeus – '+ktPrTitel(m[2]),varfor:ktForstaMening(fk),rek:ktStada(rek||ktRad(fk,'Rekommendation')),ja:ktStada(vj),nej:ktStada(vn)};
 if((m=/^(?:Kör migration|Driftsätt migration|Installera migration)\s+\d+\s*(?:i drift)?\s*[:(]\s*(.*?)\)?\s*(?:i drift)?$/s.exec(rub)))return {typ:'drift',rubrik:'Installera ändring i Zeus databas – '+ktStada(m[1]),varfor:ktForstaMening(fk),rek:ktStada(rek||ktRad(fk,'Rekommendation')),ja:ktStada(vj),nej:ktStada(vn)};
 return null;
}
const ktVersal=t=>t?t[0].toUpperCase()+t.slice(1):t;
// Långa del- och uppdragstitlar kortas till första meningen, högst ~70 tecken.
function ktKortTitel(t){
 let s=ktStada(t).replace(/\s*\(#\d+\)\s*$/,'').replace(/^Del \d+:\s*/,'');
 const m=/^(.{20,}?[.!?])\s/.exec(s);if(m)s=m[1].replace(/[.]$/,'');
 if(s.length>70){s=s.slice(0,70);const j=s.lastIndexOf(' ');if(j>35)s=s.slice(0,j);s=s.replace(/[\s,;:.—–-]+$/,'')+'…';}
 return s;
}
// Klartexten för ett kort i kön. r är köns rad, a ägarbeslutets hela rad (eller null när den inte kunde läsas).
function beslutKlartext(r,a){
 a=a&&typeof a==='object'?a:null;
 const typ=ktTyp(r,a)||{typ:'allman',rubrik:ktStada(r.rubrik)||kt(r.rubrik),varfor:ktStada(r.beskrivning),
  rek:ktStada(a&&a.rekommendation)||ktStada(ktRad(a&&a.forklaring,'Rekommendation')),ja:ktStada(a&&a.vid_ja),nej:ktStada(a&&a.vid_nej)};
 // En översättning som blev tom faller tillbaka på originalet, så att kortet aldrig tappar sin fråga.
 if(!typ.rubrik)typ.rubrik=kt(r.rubrik);
 if(!typ.ja&&a)typ.ja=kt(a.vid_ja);if(!typ.nej&&a)typ.nej=kt(a.vid_nej);
 return {...typ,rek:typ.rek||'',varfor:typ.varfor||'',detaljer:ktDetaljer(r,a)};
}
function beslutKlartextDetaljHtml(k){
 if(!k||!k.detaljer||!k.detaljer.length)return '';
 return '<div class="cockpit-sektion">Teknisk information</div><dl class="beslut-teknik">'+k.detaljer.map(d=>'<dt>'+esc(d.l)+'</dt><dd class="num">'
  +(d.href&&/^https:\/\/github\.com\//.test(d.href)?'<a href="'+esc(d.href)+'" target="_blank" rel="noopener">'+esc(d.v)+'</a>':esc(d.v))+'</dd>').join('')+'</dl>';
}

// ---------- Fastnade uppdrag i klartext ----------
// Uppdragets mål är hela instruktionen till agenten, ofta flera tusen tecken. Listorna visar en kort rubrik och en
// mening om vad som stannade; hela texten ligger oförändrad under Detaljer.
const UT_MARKOR=/^(?:\s*[[［][^\]］]*(?:[\]］]|$))+\s*/;
const UT_TYPER=[
 [/[[［]BYGGPLAN\b/,'Byggplan'],[/[[［]PROJEKTLEDARE\b/,'Projektledarens nästa åtgärd'],[/[[［]UTREDNING\b/,'Utredning av ett fel i Zeus'],
 [/[[［]ROLL:forslagspanel\b/,'Granskning av produktförslaget'],[/[[［]IDÉBEVAKNING\b/,'Sökning efter nya produktidéer'],
];
const utKort=(s,max=90)=>{const t=Array.from(s);if(t.length<=max)return s;const k=t.slice(0,max-1).join(''),j=k.lastIndexOf(' ');return (j>max/2?k.slice(0,j):k).replace(/[\s,;:.–-]+$/,'')+'…';};
function uppdragTitel(mal){
 const s=kt(mal);if(!s)return 'Uppdrag utan beskrivning';
 const markorer=(UT_MARKOR.exec(s)||[''])[0],text=s.slice(markorer.length).trim();
 const typ=UT_TYPER.find(([re])=>re.test(markorer));
 if(typ){const p=/projektet\s+["“”]([^"“”\n]+)["“”]/.exec(text);return utKort(typ[1]+(p?' för '+p[1]:''));}
 const rad=text.split('\n').map(x=>x.trim()).find(Boolean);
 return utKort(rad||markorer.replace(/[[\]［］]/g,' ').replace(/\s+/g,' ').trim());
}
// Vad som stannade, i en mening. Ordningen spelar roll: texter som börjar med ett fast fel prövas först, eftersom
// de kan citera agentens svar längre fram. Okända fel gissas aldrig.
// Bara uppdragets egen gräns löses av att uppdragets budget höjs. Månadstak, arbetsyta, dygnstak och andra gränser gör det inte.
const UT_EGEN_BUDGET=/budget_sp(?:ä|a)rr:\s*(?:uppdraget har förbrukat|uppdragets (?:budget|tak))/;
const UT_BUDGET=/budget_sp(?:ä|a)rr/;
const UT_STOPP=[
 [/^(?:\[[^\]]*\]\s*)?Agenten blev inte godkänd i verifieringen: verifieraren kunde inte köras/,'Zeus egen kontroll kunde inte köras, så resultatet är inte bedömt.'],
 [/^(?:\[[^\]]*\]\s*)?Agenten blev inte godkänd i verifieringen/,'Resultatet klarade inte Zeus egen kontroll.'],
 [/^Planeringsförslaget nekades/,'Den föreslagna planen bröt mot en av Zeus regler.'],
 [/^Agenten avslutade med text/,'Agenten svarade utan att spara något resultat.'],
 [/^(?:Bygget stoppades:\s*)?byggaren stoppade/i,'Byggaren kunde inte klara uppdraget som det är skrivet.'],
 [/governance_escalation/,'AI-modellen stoppade och hänvisade till en av Zeus regler.'],
 [UT_EGEN_BUDGET,'Uppdragets budget tog slut.'],
 [/budget_sp(?:ä|a)rr: gemensamt månadstak/,'Månadens gemensamma budgetgräns är nådd.'],
 [/budget_sp(?:ä|a)rr: arbetsytan/,'Arbetsytans budget räcker inte.'],
 [/budget_sp(?:ä|a)rr: panelen är pausad/,'Granskningspanelen är pausad.'],
 [/budget_sp(?:ä|a)rr/,'En budgetgräns stoppade uppdraget.'],
 [/orderns budget tog slut|Stoppad vid kostnadstak/,'Bygget nådde sin kostnadsgräns.'],
 [/Stoppad vid tidstak/,'Bygget tog för lång tid.'],
 [/kravprov: skribenten gav inte ett giltigt prov/,'Zeus fick inte fram giltiga prov för alla krav.'],
 [/kravprov: byggaren ändrade låsta prov/,'Byggaren ändrade prov som är låsta.'],
 [/kravprov: (?:orderns krav går inte igenom|gick igenom före bygget)/,'Det som byggdes klarade inte alla krav.'],
 [/kravprov:/,'Proven av kraven stoppade bygget.'],
 [/K1 stoppar/,'Produkten uppfyllde inte Zeus kvalitetskrav.'],
 [/CI är röd|provet .+ gick inte igenom/,'De automatiska testerna blev inte godkända.'],
 [/Förbedömningen/,'Kontrollen före bygget stoppade uppdraget.'],
 [/stämmas av före nytt anrop/,'Ett tidigare försök är inte avstämt, så Zeus fick inte fortsätta.'],
 [/ingen_modell/,'Ingen AI-modell var tillgänglig.'],
 [/(?:nådde|klipptes vid) max_tokens/,'AI-svaret blev för långt och klipptes av.'],
 [/upprepat misslyckat anrop/,'Ett steg misslyckades, och Zeus stoppade innan det upprepades.'],
 [/nådde stegtaket|Stoppad vid stegtak/,'Uppdraget blev inte klart inom tillåtet antal steg.'],
 [/avbröts av GitHub/,'GitHub avbröt körningen.'],
];
// Texten, knappen och budgetformuläret utgår från samma träff, så att de aldrig säger emot varandra.
function utStopp(fel){const s=kt(fel);return UT_STOPP.find(([re])=>re.test(s))||[null,'Uppdraget stannade av ett tekniskt fel.'];}
function stoppText(fel){return utStopp(fel)[1];}
function utEgenBudget(fel){return utStopp(fel)[0]===UT_EGEN_BUDGET;}
// Vad Kör igen gör. Säger databasen att felet inte går att lösa genom att köra igen står det här också.
function korIgenText(orsak,fel){
 const re=utStopp(fel)[0];
 if(re===UT_EGEN_BUDGET)return 'Kör igen hjälper först när uppdragets budget har höjts.';
 if(re&&re.source.startsWith(UT_BUDGET.source))return 'Kör igen hjälper bara om den spärren har släppt.';
 return /inte att lösa genom att köra igen/.test(kt(orsak))?'Kör igen startar om uppdraget, men hjälper bara om felet har rättats.':'Kör igen startar om uppdraget.';
}
