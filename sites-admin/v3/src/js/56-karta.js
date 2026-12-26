// ---------- v3: Zeus just nu ----------
// Ritningen över hela Zeus och läget just nu (Tobias 2026-11-02: "lägg till detta i kommandobryggan och
// uppdatera det löpande", "man skall kunna klicka på varje kort och administrera det i kommandobryggan
// samtidigt som du får informationen om vad som skall göras med den").
//  - Ritningen, ett ärendes väg och skyddsnäten står i KARTA nedan och ändras i koden när arkitekturen
//    ändras. test-v3-karta.cjs kräver att KARTA.migration är den senaste migrationen i drift enligt
//    supabase/migrations/STATUS.json, så ett kvitto som flyttar en migration till i_drift måste också
//    uppdatera kartan.
//  - Väntar på dig, pågår, runt hörnet, cellerna och senast hänt läses ur databasen varje gång vyn
//    ritas (och var 30:e sekund medan vyn är öppen). En källa som inte kan läsas visas som okänd.
//  - Byggordrarna och planerna läses direkt (zeus_byggorder, zeus_byggplaner; ägaren får läsa båda): en del i
//    byggplanen visar vilken modell som bygger och granskar, och Senaste bygge och granskning visar senaste
//    ordern i den godkända planen, inte en stoppad order ur en ersatt plan (56a-karta-lage.js).
//  - Varje kort går att klicka på (Tobias 2026-11-03: "vad skall jag göra här? Det måste framgå tydligare").
//    Panelen visar Läge (grönt, gult eller rött och vad det betyder), vad kortet är, vad som är fel och
//    nästa steg för röda kort, Det här kan du göra (länkar ur kortets atgarder) och sist fältet
//    "Säg till Codex": instruktionen sparas med zeus_claude_instruktion_skapa (198) och
//    Codex läser och svarar på den. Skrivningen kräver bekräftelse, args och svar prövas mot
//    kontrakten, och ett obekräftat svar låser fältet tills sidan har laddats om.
const KARTA={
 migration:'515',
 datum:'2026-12-26',
 // Varje kort: k (nyckel), rubrik, text (vad kortet är), atgarder (vad du kan göra: t text, h länk, n räknare
 // 'ko' eller 'felko'), kalla (vilken data som avgör läget, se kartaKortLage), exempel (för Säg till Codex)
 // och mig (migrationen som införde kortet).
 vaningar:[
  {niva:'du',namn:'Du',text:'Ägaren. Säger ja eller nej; inget annat behövs.',delar:[
   {k:'bryggan',rubrik:'Kommandobryggan',text:'Den här sidan. Här ser du läget, svarar på frågor och säger till Codex vad som ska göras. Den gamla sidan finns kvar för det som inte har flyttat hit än.',kalla:'bryggan',
    atgarder:[{t:'Öppna beslutskön',h:'#beslut',n:'ko'},{t:'Gå till Hem',h:'#hem'},{t:'Så funkar Zeus',h:'#zeus/sa-funkar'}],exempel:'Visa kostnaden per cell överst på Hem.'},
   {k:'beslutsko',rubrik:'Beslutskön',text:'Ett ställe för alla frågor: merge, drift, budget, steg upp och stoppvaktens frågor. Ditt ja verkställs.',kalla:'ko',
    atgarder:[{t:'Öppna beslutskön',h:'#beslut',n:'ko'}],exempel:'Samla alla merge-frågor i en fråga per dag.'},
   {k:'claude',rubrik:'Codex · samordnar',text:'Samordnar och bygger rättningarna. Exakt kodversion granskas och provas utifrån risk före merge. Produktionsmigrationer och C-listan väntar på ditt beslut.',kalla:'instr',mig:'198',
    atgarder:[{t:'Öppna Utveckling av Zeus',h:'#zeus/utveckling'}],exempel:'Prioritera felkön före nya funktioner i veckan.'}],
   pilar:['ja eller nej','beställningar och idéer','↑ frågor, kvitton och larm']},
  {niva:'zeus',namn:'Zeus · systemet',text:'Kontrollplanet i databasen: regler, köer och pengar.',delar:[
   {k:'ideer',rubrik:'Idéflödet',text:'Idébevakning och dina underlag → Rådet (experter och domare) → The board → idékort till dig.',
    atgarder:[{t:'Öppna idéerna',h:'#ideer'}],exempel:'Leta efter idéer inom digitala mallar för småföretag.'},
   {k:'byggplan',rubrik:'Byggplan och ordrar',text:'En godkänd plan delas i byggordrar med mål, klart-när, sökvägar och budget. Modell väljs per order.',kalla:'bygge',
    atgarder:[{t:'Öppna byggkartan',h:'#byggkarta'}],exempel:'Dela del 3 i två mindre ordrar.'},
   {k:'uppdrag',rubrik:'Uppdrag och felkö',text:'Uppdrag med omförsök. Det som inte går vidare hamnar i felkön.',kalla:'felko',
    atgarder:[{t:'Visa felkön',h:'#zeus',n:'felko'},{t:'Öppna beslutskön',h:'#beslut',n:'ko'}],exempel:'Avfärda uppdrag i felkön som är äldre än en vecka.'},
   {k:'sjalvlakning',rubrik:'Självläkning och stoppvakt',text:'Zeus kör själv om ett stannat bygge två gånger. Står något still frågar stoppvakten dig, var tionde minut.',mig:'197',
    atgarder:[{t:'Öppna Inställningar',h:'#zeus/installningar'}],exempel:'Låt stoppvakten fråga först efter fyra timmar.'},
   {k:'fasgrind',rubrik:'Styrning och fasgrind',text:'Steg Idé 0 → Skala 5, milstolpar, kill-kriterier och bevis. Steg upp kräver grön grind och ditt ja.',kalla:'grind',mig:'195',
    atgarder:[{t:'Öppna Portföljen',h:'#portfolj'}],exempel:'Lägg till ett kill-kriterium om noll köp efter 30 dagar.'},
   {k:'tradar',rubrik:'Trådar och Zeus-dialog',text:'Cellens arbetsrum: Beställ, Planera, Felsök och Fråga. Zeus svarar i tråden med cellens kontext.',mig:'196',
    atgarder:[{t:'Öppna Portföljen och välj en cell',h:'#portfolj'}],exempel:'Låt Zeus sammanfatta varje tråd när den stängs.'}],
   pilar:['pg_cron väcker molnet varje minut','varje modellanrop går genom Växeln']},
  {niva:'moln',namn:'Molnet',text:'GitHub Actions och Växeln. Gör jobbet och loggar varje krona.',delar:[
   {k:'vaxeln',rubrik:'Växeln',text:'Väljer leverantör och modell per uppgiftsklass, reserverar budget och loggar kostnaden per anrop. En modell får granska först när den har klarat ett granskarprov: Växeln ger den en liten ändring med ett känt fel, och ett klarat prov skrivs som godkännande (373).',kalla:'audit:nycklar',
    atgarder:[{t:'Öppna Växeln och nycklarna',h:'#zeus/vaxeln'}],exempel:'Använd en billigare modell för idébevakningen.'},
   {k:'cloud-run',rubrik:'zeus-cloud-run',text:'Zeus egna uppdrag: idébevakning, Rådet, The board och planering.',kalla:'audit:molnet',
    atgarder:[{t:'Öppna Läge och drift',h:'#zeus'},{t:'Öppna Utveckling av Zeus',h:'#zeus/utveckling'}],exempel:'Kör idébevakningen en gång om dagen i stället för varje timme.'},
   {k:'project-build',rubrik:'zeus-project-build',text:'En byggorder i projektets eget repo: Zeus bedömer delens storlek och väljer modell (Sonnet, Opus eller Kimi), byggaren läser och uppdaterar byggjournalen, provar i en låst container och öppnar en PR. CI och kriteriebevis krävs före merge. AI-granskning är valfri; intern verifiering redovisas som intern. Mandat, budget och nödvändiga ägarbeslut gäller. Misslyckas ett försök byter Zeus till en starkare modell.',kalla:'bygge',mig:'199',
    atgarder:[{t:'Öppna byggkartan',h:'#byggkarta'}],exempel:'Börja alltid med den större modellen för betalflöden.'}],
   pilar:['kod, PR och förhandsvisning','↑ utfall, kostnad och lärdomar']},
  {niva:'projekt',namn:'Projektcellerna',text:'Varje projekt är en egen cell med eget repo, budget och mål.',delar:[],celler:true}
 ],
 vag:[['Idé','bevakning eller ditt underlag'],['Rådet','experter och domare'],['The board','kör, avvakta eller stoppa'],
  ['Godkänn idé','mandat och budget',true],['Byggplan','delar med budget',true],['Byggorder','en del i taget i molnet'],
  ['PR, CI och verifiering','kriteriebevis och riskbaserad kontroll'],['Steg upp','fasgrind med bevis',true],['Lansering och intäkt','Stripe, utskick och besök']],
 nat:[
  {k:'budgettak',rubrik:'Budgettak',text:'Hela Zeus delar totaltaket 5 000 kr i månaden enligt ägarbeslut 8 november. Gamla cell-, pilot- och orderbudgetar gäller inte som tak sedan migration 252. Aktuell förbrukning och reservationer visas i Ekonomi.',kalla:'budget',
   atgarder:[{t:'Öppna Ekonomi',h:'#ekonomi'}],exempel:'Varna mig när en cell har använt 80 procent av budgeten.'},
  {k:'nodstopp',rubrik:'Nödstopp',text:'En knapp i Läge och drift stoppar alla körningar och nya modellanrop.',
   atgarder:[{t:'Öppna Läge och drift och nödstoppet',h:'#zeus'}],exempel:'Lägg nödstoppet även på Hem.'},
  {k:'tva-nycklar',rubrik:'Verifierad kvalitet',text:'AI-granskning är valfri. Exakt kodversion, grön CI, kriteriebevis och inga blockerande säkerhetsfynd krävs. Kritisk risk kräver isolerat prov, återställning och uttryckligt ägarbeslut.',
   atgarder:[{t:'Öppna Växeln och nycklarna',h:'#zeus/vaxeln'}],exempel:'Lägg till frivillig AI-granskning av betalflöden.'},
  {k:'sjalvlakning-nat',rubrik:'Självläkning',text:'Ett bygge som stannar för att byggaren tappar tråden körs om av Zeus, sista gången med större klass.',kalla:'bygge',
   atgarder:[{t:'Öppna Inställningar',h:'#zeus/installningar'}],exempel:'Kör om tre gånger i stället för två.'},
  {k:'stoppvakt',rubrik:'Stoppvakten',text:'Ett fastnat uppdrag eller en cell som stått still i 2 timmar blir en fråga till dig, med orsak och förslag.',kalla:'felko',
   atgarder:[{t:'Öppna beslutskön',h:'#beslut',n:'ko'},{t:'Visa felkön',h:'#zeus',n:'felko'}],exempel:'Fråga mig bara om celler, inte om Zeus egna uppdrag.'}]
};
const KARTA_V3={
 felko:@contract("views/zeus_felko.row.schema.json"),
 styrning:@contract("views/zeus_cell_styrning.row.schema.json"),
 instr:@contract("views/zeus_claude_instruktioner.row.schema.json"),
 skapaArgs:@contract("rpc/zeus_claude_instruktion_skapa.args.schema.json"),
 skapaSvar:@contract("rpc/zeus_claude_instruktion_skapa.response.schema.json")
};
// Korten som visas just nu: nyckel -> {rubrik, text, lage:{niva,text}, fel:[{vad,nasta}], atgarder:[{t,h}], exempel, projekt}.
// Byggs om vid varje ritning. Läget räknas fram i 56a-karta-lage.js ur samma data som vyn redan läser.
let kartaKort={};
let kartaOppen=null;          // nyckeln för det öppna kortet
let kartaUtkast={};           // osparad text per kort, så att omritningen inte tappar den
let kartaSkickar=false, kartaLast=false, kartaMeddelande='';
let kartaInstr={data:[]};
let kartaGen=0;               // omläsningens nummer: en äldre omläsning ritar aldrig över en nyare
const KARTA_STATUS={ny:['Ny','hog'],pagar:['Pågår','zeus'],klar:['Klar','projekt'],avbojd:['Avböjd','fel']};
async function kartaLas(fn){try{return {data:await fn()};}catch(e){return {fel:e.message||'kunde inte läsas'};}}
function kartaNyckel(s){return String(s).toLowerCase().replace(/[åä]/g,'a').replace(/ö/g,'o').replace(/[^a-z0-9:_/.-]+/g,'-').replace(/^-+|-+$/g,'').slice(0,100)||'kort';}
function kartaOkand(rubrik,fel){return '<li class="karta-rad"><span class="chip fel">Okänt</span><b>'+esc(rubrik)+'</b><span class="dampad">'+esc(fel)+'</span></li>';}
function kartaNy(m){return m?' <span class="karta-ny">'+(m===KARTA.migration?'ny · ':'')+esc(m)+'</span>':'';}
function kartaOppna(k){return (kartaInstr.data||[]).filter(i=>i.kort===k&&(i.status==='ny'||i.status==='pagar')).length;}
// Registrerar ett kort och ger attributen som gör det klickbart.
function kartaReg(k,o){kartaKort[k]=o;const n=kartaOppna(k);
 return ' data-karta-kort="'+esc(k)+'" role="button" tabindex="0" aria-haspopup="dialog" aria-label="'+esc(o.rubrik)+': öppna"'+(n?' data-till-claude="'+n+'"':'');}
function kartaMarke(k){const n=kartaOppna(k);return n?'<span class="karta-till-claude">'+n+' till Codex</span>':'';}
function kartaCell(c,s,D){
 const namn=String(c.namn).split(':')[0];
 // Station (313: ide…mal) och fas (board_projects.phase) är två begrepp med var sitt namn (420); stationen ur källan.
 const al=D.agarlage?.data?alProjekt(c.project_id,D.agarlage.data):null;
 const steg=(al?alStationText(al)+' · ':'')+(s&&Number.isFinite(Number(s.steg))?'Fas '+s.fas+' ('+s.steg+')':'Fas okänd')+(al?.motsagelser?.some(m=>/^Station Mål/.test(m))?' · motsägelse: stationen och fasen säger emot varandra':'');
 const grind=s?(s.grind_gron?'grinden till nästa steg är grön':(s.krav_uppfyllda+' av '+s.krav_antal+' krav uppfyllda för nästa steg')):'';
 const k='cell:'+c.project_id;
 const text=String(c.namn)+'. '+steg+(grind?' · '+grind:'')+'. Budget '+cellBudgetText(c,D.celler.data)+', förbrukat '+kr(c.forbrukat_totalt_sek)+', verifierad intäkt '+kr(c.intakt_verifierad_sek)+'.';
 const fakta=kartaCellLage(c,D);
 return '<div class="karta-del projekt"'+kartaReg(k,{rubrik:namn,text,...fakta,projekt:c.project_id,exempel:'Kör del 3 direkt när del 2 är mergad.'})+'><b>'+esc(namn)+kartaMarke(k)+'</b>'
  +'<span>'+esc(steg)+(grind?' · '+esc(grind):'')+'</span>'
  +'<span>Budget '+cellBudgetText(c,D.celler.data)+' · förbrukat '+kr(c.forbrukat_totalt_sek)+' · intäkt '+kr(c.intakt_verifierad_sek)+'</span></div>';
}
// Det som väntar på dig i projektens läge men inte i beslutskön (ärenden och nästa steg vid vantar_dig utan poster).
// null när läget är okänt.
// null när läget är okänt, eller när en cell (ett projekt som inte är avvecklat) saknar rad i läget (Codex på #815).
// Varje post klassas efter sin källa: beslut står i beslutskön och visas här bara när kön är läst och saknar dem;
// är kön okänd står den som okänd och besluten görs inte om till något annat.
function kartaLageExtra(ko,lage,celler){
 if(!lage||lage.fel||!lage.data)return null;
 if(!celler||celler.fel||!Array.isArray(celler.data))return null;
 if(!lageFullstandigt(lage.data,celler.data.filter(c=>c.niva==='projekt'&&c.project_id).map(c=>c.project_id)))return null;
 const koKand=!!ko&&!ko.fel&&Array.isArray(ko.data),iKo=new Set(koKand?ko.data.map(r=>r.id):[]);
 return [...lage.data.values()].flatMap(r=>(lageDig(r)||[]).filter(v=>!(v.id&&iKo.has(v.id))&&(lageVantarTyp(v)!=='beslut'||koKand)).map(v=>({r,v})));
}
const KARTA_VANTAR_TYP={beslut:['Beslut','Beslutet väntar på ditt svar i beslutskön.','Svara i beslutskön'],arende:['Ärende','Ett ärende väntar på dig i Cockpitens åtgärdslista.','Öppna åtgärdslistan'],nasta:['Nästa steg','Projektets nästa steg väntar på dig.','Öppna Arbetsrum'],
 fraga:['Fråga','Frågan om produktförslaget väntar på ditt svar under projektets Produktförslag.','Svara under Produktförslag']};
// 496: en obesvarad fråga om produktförslaget räknas som beslut i läget men besvaras under Produktförslag.
const kartaVantarTyp=v=>v&&v.kalla==='fraga'?'fraga':lageVantarTyp(v);
function kartaRad(k,o,chip,chipKlass,under){
 return '<li class="karta-rad klickbar"'+kartaReg(k,o)+'><span class="chip '+chipKlass+'">'+esc(chip)+'</span><b>'+esc(o.rubrik)+kartaMarke(k)+'</b>'+(under?'<span class="dampad">'+esc(under)+'</span>':'')+kartaSvarHtml(o,false)+'</li>';
}
// Ett kort ur KARTA (ritningen eller skyddsnäten) med läge och åtgärder ur datan.
function kartaStatiskt(d,klass,D){
 return '<div class="karta-del '+klass+'"'+kartaReg(d.k,{rubrik:d.rubrik,text:d.text,...kartaKortLage(d,D),exempel:d.exempel})+'><b>'+esc(d.rubrik)+kartaNy(d.mig)+kartaMarke(d.k)+'</b><span>'+esc(d.text)+'</span></div>';
}
// Var en cell står i ett ärendes väg (index i KARTA.vag): intäkt → Lansering och intäkt, grön grind → Steg upp,
// annars bygger cellen (Byggorder). En cell finns först när idén är godkänd, så tidigare steg gäller inte celler.
function kartaVagSteg(c,s){
 const i=n=>KARTA.vag.findIndex(v=>v[0]===n);
 if(Number(c&&c.intakt_verifierad_sek)>0)return i('Lansering och intäkt');
 if(s&&s.grind_gron)return i('Steg upp');
 return i('Byggorder');
}
async function vyKarta(){
 const vy=$('vy'),gen=++kartaGen;
 const [ko,road,audit0,celler,styr,felko,hand,instr,bygg,lage,agarlage]=await Promise.all([
  kartaLas(()=>lasBeslutsko()),kartaLas(()=>lasRoadmap()),kartaLas(()=>lasAudit()),kartaLas(()=>lasCeller()),
  kartaLas(()=>lasVy('zeus_cell_styrning',KARTA_V3.styrning,q=>q.limit(50))),
  kartaLas(()=>lasVy('zeus_felko',KARTA_V3.felko,q=>q.order('felko_at',{ascending:false}).limit(50))),
  kartaLas(()=>lasHandelser(16)),
  kartaLas(()=>lasVy('zeus_claude_instruktioner',KARTA_V3.instr,q=>q.order('skapad_at',{ascending:false}).limit(200))),
  kartaLas(()=>lasKartaBygg()),
  // Projektens läge (308, 59g): det som väntar på dig per cell. Okänt läge är okänt, aldrig "inget väntar".
  kartaLas(async()=>{const m=await lasProjektLage();if(!m)throw new Error(LAGE_OKAND);return m;}),
  // 420: väntande beslut, felkön och stationerna ur källan, samma tal som menyn och startsidan.
  kartaLas(async()=>{const a=await lasAgarlage({tvinga:true});if(!a)throw new Error('Källan zeus_agarlage (420) kunde inte läsas');return a;})]);
 const svarBild=await kartaSvarLas(ko); // Ja och Nej på frågor som väntar (56b-karta-svar.js)
 // En nyare omläsning har startat, eller ägaren har gått till en annan vy: rita ingenting och ändra inget läge.
 if(gen!==kartaGen||(aktuellRutt&&aktuellRutt.id!=='karta'))return;
 kartaSvarSatt(svarBild);
 kartaInstr=instr.fel?{data:[],fel:instr.fel}:instr;
 const audit=kartaRattaSenasteBygge(audit0,bygg);
 kartaKort={};
 const styrMap=Object.fromEntries((styr.data||[]).map(s=>[s.project_id,s]));
 const cellNamn=Object.fromEntries((celler.data||[]).map(c=>[c.project_id,String(c.namn).split(':')[0]]));
 const D={ko,road,audit,celler,styr,felko,instr,hand,cellNamn,bygg,lage,agarlage};
 kartaData=D;
 const projektRoadmap=r=>r.niva==='projekt'&&r.project_id?'#projekt/'+r.project_id+'/roadmap':'#zeus/roadmap';
 // En roadmaprad; en del i byggplanen visar också vem som bygger och granskar (ur byggordern).
 const roadRad=(r,lageText,exempel)=>{const under=[r.detalj,kartaModellText(kartaOrderForDel(r,bygg))].filter(Boolean).join(' · ');
  return kartaRad('roadmap:'+kartaNyckel(r.rubrik),{rubrik:r.rubrik,text:[under,r.ref].filter(Boolean).join(' · '),lage:{niva:'info',text:lageText},atgarder:[{t:'Öppna Roadmap och audit',h:projektRoadmap(r)}],exempel,projekt:r.project_id||null},r.niva==='projekt'?'Projekt':'Zeus',r.niva==='projekt'?'projekt':'zeus',under);};
 let h='<p class="dampad karta-stampel">Ritningen gäller till och med migration '+esc(KARTA.migration)+' ('+esc(KARTA.datum)+'). Läget läses ur databasen nu. Klicka på ett kort för att se läget, vad du kan göra och säga till Codex.</p>';

 h+='<section class="karta-lage" aria-label="Läget nu">';
 // Väntar på dig
 h+='<div class="kort vantar"><h2>Väntar på dig · <span class="num" title="'+esc(agarlage.data?'Beslut som väntar på dig, ur källan zeus_agarlage':'Källan zeus_agarlage kunde inte läsas: okänt, inte noll')+'">'+esc(alText(agarlage.data?alVantarAntal(agarlage.data):null))+'</span> beslut'+esc(alReservNot(agarlage.data??null))+'</h2><ul class="karta-lista">';
 // Codex på #815: det som väntar per projekt i läget (308) men inte står i beslutskön, alltså ägarens ärenden och
 // vantar_dig utan poster (nästa steg), står också här. Okänt läge eller okänd kö är okänt, aldrig "inget väntar".
 const lageExtra=kartaLageExtra(ko,lage,celler);
 if(ko.fel)h+=kartaOkand('Beslutskön',ko.fel);
 if(lageExtra===null)h+=kartaOkand('Projektens läge',lage.fel||LAGE_OKAND);
 else h+=lageExtra.map(({r,v})=>kartaRad('lage:'+r.project_id+':'+(v.id||'nasta'),{rubrik:lageVantarText(v),text:r.projekt+'. '+(r.varfor||''),
   lage:{niva:'vantar',text:KARTA_VANTAR_TYP[kartaVantarTyp(v)][1]},
   atgarder:[{t:lageStoppadDel(v)?'Öppna Styrning':KARTA_VANTAR_TYP[kartaVantarTyp(v)][2],h:lageVantarHref(v,r.project_id)}],exempel:'Ta det här efter del 2.',projekt:r.project_id},
   String(r.projekt||'Projekt').split(':')[0],'projekt',KARTA_VANTAR_TYP[kartaVantarTyp(v)][0])).join('');
 if(!ko.fel&&lageExtra!==null&&!ko.data.length&&!lageExtra.length)h+='<li class="karta-rad"><span class="dampad">Inget väntar på dig just nu.</span></li>';
 else if(!ko.fel&&ko.data.length)h+=sorteraKo(ko.data).slice(0,6).map(r=>kartaRad('beslut:'+r.id,{rubrik:r.rubrik,text:r.beskrivning||'',
   lage:{niva:'vantar',text:'Frågan väntar på ditt svar.'+(r.prioritet==='hog'?' Hög prioritet.':'')+(r.forfaller_at?' Svara senast '+tid(r.forfaller_at)+'.':'')+(r.belopp_sek!=null&&r.belopp_sek!==''?' Belopp '+kr(r.belopp_sek)+'.':'')},
   atgarder:[{t:'Svara i beslutskön',h:'#beslut'}],exempel:'Vänta med det här tills del 2 är klar.',projekt:r.project_id||null,svar:r.kalla==='agarbeslut'?r.id:null},
   r.niva==='projekt'?String(r.projekt||'Projekt').split(':')[0]:'Zeus',r.prioritet==='hog'?'hog':r.niva==='projekt'?'projekt':'zeus',r.forfaller_at?'Svara senast '+tid(r.forfaller_at):'')).join('')
   +(ko.data.length>6?'<li class="karta-rad"><a href="#beslut">'+(ko.data.length-6)+' till i beslutskön →</a></li>':'');
 h+='</ul></div>';
 // Pågår
 h+='<div class="kort"><h2>Pågår</h2><ul class="karta-lista">';
 if(road.fel)h+=kartaOkand('Roadmap',road.fel);
 else{const p=road.data.filter(r=>r.kolumn==='pagar').sort((a,b)=>a.ordning-b.ordning);
  h+=p.length?p.map(r=>roadRad(r,'Pågår enligt roadmapen. Inget här väntar på dig.','Gör klart det här före nästa skiva.')).join('')
   :'<li class="karta-rad"><span class="dampad">Inget pågår i roadmapen.</span></li>';}
 const felkoN=kartaFelkoN(D);
 if(felkoN===null)h+=kartaOkand('Felkön',agarlage.fel||'antalet kunde inte läsas');
 else if(felkoN&&felko.fel)h+=kartaOkand('Felkön ('+felkoN+' uppdrag)',felko.fel);
 else if(felkoN)h+=kartaRad('felko',{rubrik:felkoN+' uppdrag i felkön',text:felko.data.slice(0,5).map(f=>(f.arbetsyta||'')+': '+String(f.mal||f.id).slice(0,90)).join('\n'),...kartaKortLage({kalla:'felko',atgarder:[{t:'Visa felkön',h:'#zeus',n:'felko'},{t:'Öppna beslutskön',h:'#beslut',n:'ko'}]},D),exempel:'Avfärda gamla Del 1 och kör om Del 2.'},'Fastnat','fel','Stoppvakten frågar dig om dem i beslutskön.');
 if(audit.data)for(const a of audit.data.filter(a=>a.lage==='fel')){
  const namn=a.project_id?cellNamn[a.project_id]:'',f=kartaAuditFel(a,namn);
  h+=kartaRad('audit:'+kartaNyckel(a.kontroll+(a.project_id?':'+a.project_id:'')),{rubrik:(namn?namn+': ':'')+a.rubrik,text:'Kontroll i audit. Källa: '+a.kalla+'.',lage:{niva:'fel',text:'Rött: det här fungerar inte just nu. Se vad som är fel och nästa steg nedan.'},fel:[f],atgarder:f.atgarder,exempel:f.exempel,projekt:a.project_id||null},'Rött','fel',a.bevis);
 }
 h+='</ul></div>';
 // Runt hörnet
 h+='<div class="kort"><h2>Runt hörnet</h2><ul class="karta-lista">';
 if(road.fel)h+=kartaOkand('Roadmap',road.fel);
 else{const p=road.data.filter(r=>r.kolumn==='planerat').sort((a,b)=>a.ordning-b.ordning).slice(0,6);
  h+=p.length?p.map(r=>roadRad(r,'Planerat i roadmapen. Inget här väntar på dig.','Ta det här före allt annat som är planerat.')).join('')
   :'<li class="karta-rad"><span class="dampad">Inget planerat i roadmapen.</span></li>';}
 h+='</ul></div></section>';

 // Ritningen
 h+='<section class="kort"><h2>Ritningen</h2><p class="dampad">Fyra våningar. Allt som bestämmer ligger i databasen. Allt som kostar pengar går genom Växeln. Allt som bygger körs i molnet, inte på din dator.</p><div class="karta-ritning">';
 for(const v of KARTA.vaningar){
  h+='<div class="karta-vaning '+v.niva+'"><div class="karta-namn"><span class="karta-etikett">'+esc(v.namn)+'</span><span class="dampad">'+esc(v.text)+'</span></div><div class="karta-delar">';
  h+=v.delar.map(d=>kartaStatiskt(d,v.niva,D)).join('');
  if(v.celler){
   if(celler.fel)h+='<div class="karta-del projekt"><b>Cellerna kunde inte läsas</b><span>'+esc(celler.fel)+'</span></div>';
   else{h+=celler.data.filter(c=>c.niva==='projekt').map(c=>kartaCell(c,styrMap[c.project_id],D)).join('')
    +'<div class="karta-del projekt tom-cell"'+kartaReg('ny-cell',{rubrik:'Nästa cell',text:'Uppstår när du godkänner ett idékort. Får mandat, budget och eget repo.',lage:{niva:'info',text:'Ingen ny cell är på väg förrän du godkänner ett idékort.'},atgarder:[{t:'Öppna idéerna',h:'#ideer'}],exempel:'Ge nästa cell högst 300 kr i byggbudget.'})+'><b>Nästa cell'+kartaMarke('ny-cell')+'</b><span>Uppstår när du godkänner ett idékort. Får mandat, budget och eget repo.</span></div>';}
  }
  h+='</div>'+(v.pilar?'<p class="karta-pilar">'+v.pilar.map(p=>'<span>'+(p.startsWith('↑')?'':'↓ ')+esc(p)+'</span>').join('')+'</p>':'')+'</div>';
 }
 h+='</div></section>';

 // Ett ärendes väg
 h+='<section class="kort"><h2>Ett ärendes väg</h2><p class="dampad">Från idé till intäkt. Orange kant betyder att det är du som säger ja.</p><ol class="karta-vag">'
  +KARTA.vag.map(([n,u,ja],i)=>{const har=(celler.data||[]).filter(c=>c.niva==='projekt'&&kartaVagSteg(c,styrMap[c.project_id])===i).map(c=>String(c.namn).split(':')[0]);
    const kl=[ja?'ja':'',har.length?'har':''].filter(Boolean).join(' ');
    return '<li'+(kl?' class="'+kl+'"':'')+'><b>'+esc(n)+'</b><span>'+esc(u)+'</span>'+(har.length?'<span class="karta-har">← '+esc(har.join(', '))+' är här</span>':'')+'</li>';}).join('')
  +'</ol><p class="karta-forklaring"><span><i class="karta-prick" style="background:var(--du)"></i>ditt ja</span><span><i class="karta-prick" style="background:var(--projekt)"></i>där cellerna står nu</span></p></section>';

 // Skyddsnät
 h+='<section class="kort"><h2>Skyddsnäten</h2><div class="karta-nat">'+KARTA.nat.map(d=>kartaStatiskt(d,'nat',D)).join('')+'</div></section>';

 // Till Codex och Senast hänt står bredvid varandra på bred skärm.
 h+='<div class="karta-par">';
 // Till Svar: alla instruktioner som inte är avslutade, och de senast avslutade.
 h+='<section class="kort"><h2>Till Codex</h2>';
 if(instr.fel)h+='<p class="dampad">Instruktionerna kunde inte läsas: '+esc(instr.fel)+'</p>';
 else{const oppna=instr.data.filter(i=>i.status==='ny'||i.status==='pagar'),klara=instr.data.filter(i=>i.status!=='ny'&&i.status!=='pagar').slice(0,5);
  h+=(oppna.length||klara.length)?'<ul class="karta-lista">'+oppna.concat(klara).map(i=>{const [t,kl]=KARTA_STATUS[i.status];return '<li class="karta-rad"><span class="chip '+kl+'">'+esc(t)+'</span><b>'+esc(i.rubrik)+': '+esc(i.text.slice(0,160))+'</b>'+(i.svar?'<span class="dampad">Svar: '+esc(i.svar.slice(0,240))+'</span>':'<span class="dampad">Skickad '+esc(tid(i.skapad_at))+'</span>')+'</li>';}).join('')+'</ul>'
   :'<p class="dampad">Inga instruktioner ännu. Klicka på ett kort och skriv vad Codex ska göra.</p>';}
 h+='</section>';
 // Senast hänt: jämn tabell med tid, vad och utfall (56a-karta-lage.js).
 h+='<section class="kort"><h2>Senast hänt</h2>';
 if(hand.fel)h+='<p class="dampad">Händelseloggen kunde inte läsas: '+esc(hand.fel)+'</p>';
 else h+=hantTabell(hantRader(hand.data).slice(0,8));
 h+='</section></div>';
 h+='<aside class="karta-panel" id="kartaPanel" role="dialog" aria-modal="false" aria-labelledby="kartaPanelRubrik"'+(kartaOppen&&kartaKort[kartaOppen]?'':' hidden')+'>'+kartaPanelHtml()+'</aside>';
 vy.innerHTML=h;
}
// Panelen: läge, vad kortet är, vad som är fel och nästa steg, vad du kan göra, och sist Säg till Codex.
function kartaPanelHtml(){
 const k=kartaOppen,o=k&&kartaKort[k];
 if(!o)return '';
 const tidigare=(kartaInstr.data||[]).filter(i=>i.kort===k).slice(0,5);
 const lage=o.lage||{niva:'info',text:''},[lageText,lageKlass]=KARTA_LAGE[lage.niva]||KARTA_LAGE.info;
 const atg=(o.atgarder||[]).map(kartaAtgardText).filter(Boolean);
 const fel=o.fel||[];
 return '<div class="karta-panel-huvud"><h2 id="kartaPanelRubrik">'+esc(o.rubrik)+'</h2><button type="button" data-karta-stang>Stäng</button></div>'
  +'<div class="karta-panel-lage '+esc(lage.niva)+'" data-karta-lage="'+esc(lage.niva)+'"><span class="karta-panel-etikett">Läge</span><span class="chip'+(lageKlass?' '+lageKlass:'')+'">'+esc(lageText)+'</span>'+(lage.text?'<span>'+esc(lage.text)+'</span>':'')+'</div>'
  +(o.text?'<p class="karta-panel-text">'+esc(o.text)+'</p>':'')
  +kartaSvarHtml(o,true)
  +(fel.length?'<section class="karta-panel-fel" aria-label="Vad som är fel"><h3>Vad är fel</h3><ul>'+fel.map(f=>'<li><p>'+esc(f.vad)+'</p><p><b>Nästa steg:</b> '+esc(f.nasta)+'</p></li>').join('')+'</ul></section>':'')
  +'<section class="karta-panel-gora" aria-label="Det här kan du göra"><h3>Det här kan du göra</h3>'
  +(atg.length?'<div class="karta-panel-lankar">'+atg.map(([t,href])=>'<a class="knapp-lank" href="'+esc(href)+'">'+esc(t)+' →</a>').join('')+'</div>':'<p class="dampad">Inget behöver göras nu.</p>')+'</section>'
  +'<section class="karta-panel-claude" aria-label="Säg till Codex"><h3>Säg till Codex</h3><p class="dampad">Skriv om du vill att Codex gör något annat. Instruktionen sparas i samordnarens kö. Svarstiden är inte verifierad. Granskning och ordinarie mandat gäller.</p>'
  +(kartaInstr.fel?'<p class="dampad" role="alert">Instruktionerna kunde inte läsas; fältet är avstängt tills de kan det.</p>':'')
  +'<label class="karta-dold" for="kartaText">Instruktion till Codex om '+esc(o.rubrik)+'</label>'
  +'<textarea id="kartaText" rows="4" maxlength="4000" placeholder="Till exempel: '+esc(o.exempel||'Kör det här först nästa pass.')+'"'+(kartaLast||kartaSkickar||kartaInstr.fel?' disabled':'')+'>'+esc(kartaUtkast[k]||'')+'</textarea>'
  +kartaSvarHint(o)
  +'<div class="rad"><button type="button" class="primar" data-karta-skicka'+(kartaLast||kartaSkickar||kartaInstr.fel?' disabled':'')+'>'+(kartaSkickar?'Skickar…':'Skicka till Codex')+'</button></div>'
  +'<p class="dampad" role="status" id="kartaStatus">'+esc(kartaMeddelande)+'</p></section>'
  +(tidigare.length?'<h3>Tidigare om det här kortet</h3><ul class="karta-lista">'+tidigare.map(i=>{const [t,kl]=KARTA_STATUS[i.status];return '<li class="karta-rad"><span class="chip '+kl+'">'+esc(t)+'</span><b>'+esc(i.text.slice(0,200))+'</b>'+(i.svar?'<span class="dampad">Svar: '+esc(i.svar)+'</span>':'<span class="dampad">Skickad '+esc(tid(i.skapad_at))+'</span>')+'</li>';}).join('')+'</ul>':'');
}
function kartaRitaPanel(){if(aktuellRutt?.id==='bygguppdrag'){bygCodexRita();return;}const p=$('kartaPanel');if(!p)return;const o=kartaOppen&&kartaKort[kartaOppen];p.hidden=!o;p.innerHTML=o?kartaPanelHtml():'';}
function kartaOppnaKort(k){if(!kartaKort[k])return;if(kartaOppen!==k)kartaMeddelande='';kartaOppen=k;kartaRitaPanel();$('kartaText')?.focus?.();}
async function kartaSkicka(){
 const k=kartaOppen,o=k&&kartaKort[k];
 if(!o||kartaSkickar||kartaLast||kartaInstr.fel)return;
 const text=String($('kartaText')?.value??kartaUtkast[k]??'').trim();
 if(text.length<3){kartaMeddelande='Skriv minst tre tecken.';kartaRitaPanel();return;}
 const args={p_kort:k,p_rubrik:String(o.rubrik).slice(0,200),p_text:text.slice(0,4000),p_request_id:crypto.randomUUID()};
 if(o.projekt)args.p_project_id=o.projekt;
 if(args.p_rubrik.length<2)args.p_rubrik='Kort';
 if(!schemaCheck(KARTA_V3.skapaArgs,args)){kartaMeddelande='Instruktionen följer inte kontraktet och skickades inte.';kartaRitaPanel();return;}
 if(!confirm('Skicka instruktionen till Codex?\n\n'+o.rubrik+': '+text.slice(0,300)))return;
 kartaSkickar=true;kartaMeddelande='';kartaRitaPanel();
 let svar=null,fel=null;
 try{const r=await sb.rpc('zeus_claude_instruktion_skapa',args);svar=r.data;fel=r.error;}catch(e){fel=e;}
 kartaSkickar=false;
 if(fel||!schemaCheck(KARTA_V3.skapaSvar,svar)){kartaLast=true;kartaMeddelande='Det gick inte att bekräfta att instruktionen sparades. Uppdatera sidan och kontrollera listan Till Codex innan du skickar igen.';kartaRitaPanel();return;}
 delete kartaUtkast[k];kartaMeddelande='Skickat. Codex läser det i nästa pass och svarar här.';
 if(aktuellRutt?.id==='bygguppdrag')await vyBygguppdrag();else await vyKarta();
}
document.addEventListener('click',e=>{
 const t=e.target;if(!t?.closest)return;
 if(t.closest('[data-karta-stang]')){kartaOppen=null;kartaMeddelande='';kartaRitaPanel();return;}
 if(t.closest('[data-karta-skicka]')){kartaSkicka();return;}
 if(t.closest('a,button,textarea,#kartaPanel'))return;
 const kort=t.closest('[data-karta-kort]');if(kort)kartaOppnaKort(kort.dataset.kartaKort);
});
document.addEventListener('keydown',e=>{
 const t=e.target;
 if(e.key==='Escape'&&kartaOppen){kartaOppen=null;kartaRitaPanel();return;}
 if((e.key==='Enter'||e.key===' ')&&t?.dataset?.kartaKort&&!t.closest?.('#kartaPanel')){e.preventDefault();kartaOppnaKort(t.dataset.kartaKort);}
});
document.addEventListener('input',e=>{if(e.target?.id==='kartaText'&&kartaOppen)kartaUtkast[kartaOppen]=e.target.value;});
