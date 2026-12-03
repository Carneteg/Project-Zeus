// ---------- v3: Projekt → Idéer (idétratten) ----------
// Från underlag till godkänd version: Dina underlag (uppladdning, komplettera, kör igen, höj budget),
// idétratten i flikar, idékortet med bedömningar, kostnadstak, systemkarta, mer research, Styrelsens
// överstyrning, godkänn, avslå och radera. Samma källor, RPC:er, kontrakt, lagring och regler som
// nuvarande sidas 06-ideas.js, 05-idea-files.js, 16-systemkarta.js och 18-idekostnad.js. Varje källa
// läses för sig; en källa som inte kan läsas visas som okänd, aldrig som tom. Projektnivån visar inte
// Zeus egen hälsa: molnets läge finns under Zeus · Läge och drift.
const IDE_V3={
 rad:@contract("views/zeus_ide_status.row.schema.json"),
 underlag:@contract("views/zeus_ide_underlag_status.row.schema.json"),
 kostnad:@contract("views/zeus_ide_kostnad.row.schema.json"),
 karta:@contract("views/zeus_ide_systemkarta.row.schema.json"),
 projektKarta:@contract("views/zeus_systemkarta_status.row.schema.json"),
 godkannArgs:@contract("rpc/zeus_ide_godkann_kriterier.args.schema.json"),
 godkannSvar:@contract("rpc/zeus_ide_godkann_kriterier.response.schema.json"),
 beslutaArgs:@contract("rpc/zeus_ide_besluta.args.schema.json"),
 beslutaSvar:@contract("rpc/zeus_ide_besluta.response.schema.json"),
 overstyrArgs:@contract("rpc/zeus_ide_board_overstyr.args.schema.json"),
 overstyrSvar:@contract("rpc/zeus_ide_board_overstyr.response.schema.json"),
 raderaArgs:@contract("rpc/zeus_ide_radera.args.schema.json"),
 raderaSvar:@contract("rpc/zeus_ide_radera.response.schema.json"),
 takArgs:@contract("rpc/zeus_ide_satt_tak.args.schema.json"),
 takSvar:@contract("rpc/zeus_ide_satt_tak.response.schema.json"),
 skickaArgs:@contract("rpc/zeus_ide_underlag_skicka.args.schema.json"),
 skickaSvar:@contract("rpc/zeus_ide_underlag_skicka.response.schema.json"),
 ritaIdeArgs:@contract("rpc/zeus_systemkarta_rita_om_ide.args.schema.json"),
 ritaIdeSvar:@contract("rpc/zeus_systemkarta_rita_om_ide.response.schema.json"),
 ritaArgs:@contract("rpc/zeus_systemkarta_rita_om.args.schema.json"),
 ritaSvar:@contract("rpc/zeus_systemkarta_rita_om.response.schema.json"),
 skapaSvar:@contract("rpc/zeus_ide_skapa.response.schema.json"),
 // contracts/rpc/zeus_ide_skapa.args.schema.json utan beskrivningar: kontraktets text nämner serverrollen,
 // som sidan aldrig får innehålla. test-v3-ideer.cjs håller schemat lika med kontraktet.
 skapaArgs:{title:'RPC zeus_ide_skapa(): ägaren lägger en idé (073)',type:'object',additionalProperties:false,required:['p_titel','p_kort'],properties:{
  p_titel:{type:'string',minLength:3,maxLength:200},
  p_kort:{type:'object',additionalProperties:true,required:['problem','malgrupp','efterfragan','konkurrenter','intaktsmodell','kostnad','risker','stoppvillkor'],properties:{
   problem:{type:'string',minLength:3},malgrupp:{type:'string',minLength:3},konkurrenter:{type:'string',minLength:3},intaktsmodell:{type:'string',minLength:3},kostnad:{type:'string',minLength:3},risker:{type:'string',minLength:3},stoppvillkor:{type:'string',minLength:3},
   efterfragan:{type:'array',minItems:1,items:{type:'object',required:['belagg','kalla','url','signal'],properties:{belagg:{type:'string',minLength:3},kalla:{type:'string'},url:{type:'string',pattern:'^https?://'},signal:{type:'string',enum:['teknik','kundproblem','betalningsvilja']}}}}}},
  p_bevakning_task:{type:'null'}}}
};
const IDE_STATUS={analys:'Analyseras',vantar_godkannande:'Väntar på dig',godkand:'Godkänd',avslagen:'Avslagen'};
const IDE_MANDAT={publicera:'Publicera',organiskt:'Marknadsföra organiskt',annonser:'Köpa annonser',salja:'Sälja och ta betalt',utskick:'Kalla utskick till företag'};
const IDE_KOD={'KÖR':'Kör','ÄNDRA':'Ändra','VÄNTA':'Vänta','STOPPA':'Stoppa','OKLAR':'Oklar'};
const IDE_MOT=['STOPPA','ÄNDRA','VÄNTA','OKLAR'];
const IDE_FLIKAR=[['vantar','Väntar på dig'],['analys','Analyseras'],['blockerad','Blockerade'],['godkand','Godkända'],['avslagen','Avslagna']];
const IDE_UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
// Processläget (01a-process.js ideaProcess): processläge och rekommendation hålls isär, och okänt visas som okänt.
const IDE_ROLL={expert:'Expertgranskningar',domare:'Domaren',board:'Styrelsen'};
const IDE_FAS=[['mottaget','Mottagen'],['experter','Expertgranskningar'],['domaren','Domaren'],['styrelsen','Styrelsen'],['beslut','Ditt beslut']];
const IDE_FEL=['failed','cancelled','aborted'],IDE_KOR=['claimed','running'];
// Chipets färg följer läget; texten säger alltid vad det är.
const IDE_CHIP={kors:'projekt',koad:'',blockerad:'fel',klar:'projekt',vantar_dig:'hog',okand:''};
const ideChip=(lage,text)=>'<span class="chip '+(IDE_CHIP[lage]??'')+'" data-ide-lage="'+esc(lage)+'">'+esc(text)+'</span>';
function ideProcess(row){
 if(!row)return {fas:null,lage:'okand',rubrik:'Okänt läge',nasta:''};
 if(row.status==='godkand')return {fas:'godkand',lage:'klar',rubrik:'Godkänd',nasta:row.project_id?'Följ leveransen under projektets Styrning.':'Projektet skapas.'};
 if(row.status==='avslagen')return {fas:'avslagen',lage:'klar',rubrik:'Avslagen',nasta:'Återuppta idén i Arkiv eller radera den här.'};
 if(row.status==='vantar_godkannande')return {fas:'beslut',lage:'vantar_dig',rubrik:'Väntar på ditt beslut',nasta:'Läs rekommendationen och godkänn, begär mer research eller avslå.'};
 const t=Array.isArray(row.rond_uppdrag)?row.rond_uppdrag:null;
 const senast=t&&t.length?t.map(x=>x.andrad).filter(Boolean).sort().pop():null;
 if(!t){
  if(IDE_FEL.includes(row.board_uppdrag_status))return {fas:'styrelsen',lage:'blockerad',rubrik:'Analysen blockerad',orsak:'Styrelsens uppdrag '+(row.board_uppdrag_status==='failed'?'misslyckades':'avslogs')+(row.board_uppdrag_i_felko?' och har fastnat utan automatiskt omförsök.':'.'),nasta:'Kör Styrelsen igen eller gå vidare utan Styrelsen.',roll:'board',overstyr:false};
  if(IDE_KOR.includes(row.board_uppdrag_status))return {fas:'styrelsen',lage:'kors',rubrik:'Styrelsen arbetar',nasta:'Inget att göra nu.'};
  return {fas:null,lage:'okand',rubrik:'Analysläget kunde inte verifieras',nasta:'Uppdatera sidan. Okänt räknas inte som pågående.'};
 }
 const per=r=>t.filter(x=>x.roll===r),klar=x=>x.status==='completed'||x.status==='done_test';
 const exp=per('expert'),expKlara=exp.filter(klar).length,dom=per('domare'),brd=per('board');
 const fasFor=r=>r==='expert'?'experter':r==='domare'?'domaren':'styrelsen';
 // Ägarens överstyrning går bara när databasen tar emot den (122, zeus_ide_board_overstyr): det senaste
 // Board-uppdraget i ronden (rond_uppdrag är sorterad på created_at) har misslyckats och inget uppdrag i ronden är
 // pending, claimed eller running. Då går Board före misslyckade experter (drift 2026-12-02, idé 48d7014a).
 // Ett äldre Board-uppdrag som ersatts av ett nyare blockerar inte ronden.
 const senasteBoard=brd.length?brd[brd.length-1]:null,aktiv=t.some(x=>x.status==='pending'||IDE_KOR.includes(x.status));
 // 122:163 kräver Domarens utlåtande i just den här ronden; Domaren skriver det när uppdraget blir completed.
 // row.domare_utlatande kan vara från en äldre rond och räcker inte ensamt.
 const overstyr=!!senasteBoard&&IDE_FEL.includes(senasteBoard.status)&&!aktiv&&dom.some(x=>x.status==='completed');
 const fel=overstyr?senasteBoard:t.find(x=>IDE_FEL.includes(x.status)&&!(x.roll==='board'&&x!==senasteBoard));
 if(fel){
  const r=fel.roll||'board',namn=IDE_ROLL[r]||'Ett uppdrag';
  return {fas:fasFor(r),lage:'blockerad',roll:r,overstyr:r==='board'&&overstyr,senast,rubrik:'Analysen blockerad',
   orsak:namn+(r==='expert'?': en granskning':'')+' '+(fel.status==='failed'?'misslyckades':'avslogs')+(fel.i_felko?' och har fastnat utan automatiskt omförsök.':'.'),
   nasta:r==='board'?(overstyr?'Kör Styrelsen igen eller gå vidare utan Styrelsen.':'Vänta tills rådets pågående uppdrag är klara. Sedan kan du köra Styrelsen igen eller gå vidare utan Styrelsen.'):'Kör om uppdraget under Fastnade uppdrag i Zeus · Läge och drift, eller avslå idén.'};
 }
 const pagar=t.find(x=>IDE_KOR.includes(x.status));
 const nuvarande=exp.some(x=>!klar(x))?'expert':dom.some(x=>!klar(x))||!dom.length?'domare':'board';
 const extra=exp.length?' ('+expKlara+' av '+exp.length+' expertgranskningar klara)':'';
 if(!t.length)return {fas:'mottaget',lage:'koad',senast,rubrik:'Mottagen – analysen har inte startat',nasta:'Analysen startar när molnet tar uppdraget, oftast inom några minuter.'};
 if(pagar)return {fas:fasFor(pagar.roll||nuvarande),lage:'kors',senast,rubrik:(IDE_ROLL[pagar.roll]||'Analysen')+(pagar.roll==='expert'?' pågår':' arbetar'),detalj:extra,nasta:'Inget att göra nu.'};
 if(nuvarande==='board'&&brd.length&&brd.every(klar))return {fas:'styrelsen',lage:'koad',senast,rubrik:'Styrelsen är klar – utlåtandet sparas',nasta:'Uppdatera om en stund.'};
 return {fas:fasFor(nuvarande),lage:'koad',senast,rubrik:'I kö – väntar på att molnet startar',detalj:extra,nasta:'Ingen körning pågår just nu. Molnet startar uppdraget vid behov.'};
}
function ideRekommendation(row){
 if(row?.board_kod)return {kalla:String(row.board_utlatande||'').startsWith('ÄGARENS BESLUT')?'Ditt beslut':'Styrelsen',kod:row.board_kod,text:IDE_KOD[row.board_kod]||row.board_kod};
 if(row?.domare_kod)return {kalla:'Domaren',kod:row.domare_kod,text:IDE_KOD[row.domare_kod]||row.domare_kod};
 return null;
}
function ideFlikFor(row){if(row.status==='vantar_godkannande')return 'vantar';if(row.status==='analys')return ideProcess(row).lage==='blockerad'?'blockerad':'analys';return row.status==='godkand'?'godkand':'avslagen';}
const ideAgarBeslut=row=>String(row?.board_utlatande||'').startsWith('ÄGARENS BESLUT');
const ideMaxRonder=row=>Number.isInteger(row?.max_ronder)&&row.max_ronder>0?row.max_ronder:null;
// 118: 3–5 kriterier, ett per rad, 10–300 tecken, inga dubbletter (samma regel som databasen).
function ideKriterier(text){const k=String(text||'').split(/\r?\n/).map(x=>x.trim()).filter(Boolean);if(k.length<3||k.length>5||k.some(x=>x.length<10||x.length>300)||new Set(k.map(x=>x.toLocaleLowerCase('sv-SE'))).size!==k.length)return null;return k;}
// Kriterierna sätts automatiskt ur Styrelsens nästa tester och stoppvillkor, fyllt med standardrader.
const IDE_KRITERIE_STANDARD=['Kostnaden överstiger aldrig den godkända budgeten','Inga siffror eller prestandapåståenden publiceras utan källa eller mätning','Resultatet redovisas med källor eller mätningar före nästa beslut'];
function ideKriterieForslag(text){
 const ut=[],kort=t=>{t=t.replace(/\s+/g,' ').trim().replace(/[.;]+$/,'');if(t.length<=300)return t;const k=t.slice(0,300),p=k.lastIndexOf('. ');return p>=60?k.slice(0,p):k.slice(0,297).trimEnd()+'…';};
 for(const rad of String(text||'').split(/\r?\n/).map(x=>x.trim())){
  const m=rad.match(/^(nästa\s+\d*\s*tester|stoppvillkor)[^:]*:\s*(.+)$/i);if(!m)continue;
  const stopp=/^stopp/i.test(m[1]);
  const delar=stopp?m[2].split(/;\s*/):m[2].split(/\s*\(\d+\)\s*/);
  for(const d of delar){const t=kort(d);if(t.length>=10)ut.push(stopp?kort('Stoppa om '+t.charAt(0).toLowerCase()+t.slice(1)):t);}
 }
 for(const t of IDE_KRITERIE_STANDARD)ut.push(t);
 const sett=new Set();return ut.filter(t=>{const k=t.toLocaleLowerCase('sv-SE');if(sett.has(k))return false;sett.add(k);return true;});
}
function ideAutoKriterier(text){
 const f=ideKriterieForslag(text),tester=f.filter(x=>!/^Stoppa om /.test(x)&&!IDE_KRITERIE_STANDARD.includes(x)),stopp=f.filter(x=>/^Stoppa om /.test(x));
 const ut=[...tester.slice(0,3),...stopp];
 for(const t of IDE_KRITERIE_STANDARD){if(ut.length>=3)break;if(!ut.includes(t))ut.push(t);}
 return ut.slice(0,5);
}
// Bara uttryckligen märkta bedömningar i Styrelsens frysta utlåtande räknas; inget fylls i efteråt.
function ideBedomning(text){
 const rader=String(text||'').split(/\r?\n/),falt=[
  {label:'Arbetsinsats',key:'EFFORT',values:['S','M','L'],full:{S:'Liten',M:'Medel',L:'Stor'}},
  {label:'Teknisk svårighet',key:'TEKNISK SVÅRIGHET',values:['LÅG','MEDEL','HÖG']},
  {label:'Affärspotential',key:'AFFÄRSPOTENTIAL',values:['LÅG','MEDEL','HÖG','OSÄKER']}
 ];
 return falt.map(f=>{
  const rad=rader.find(l=>l.trim().toLocaleUpperCase('sv-SE').startsWith(f.key+':'));
  const m=rad?.match(/^\s*[^:]+:\s*([^—–-]+?)\s*[—–-]\s*(.+?)\s*$/u);
  const v=m?.[1].trim().toLocaleUpperCase('sv-SE');
  return {label:f.label,value:f.values.includes(v)?(f.full?.[v]||v.toLocaleLowerCase('sv-SE')):null,reason:f.values.includes(v)?m[2].trim().slice(0,220):null};
 });
}
// Styrelsens ekonomi visas ordagrant; flera olika totalbelopp markeras före godkännandet.
function ideStyrelseEkonomi(text){
 const rader=String(text||'').split(/\r?\n/).map(x=>x.trim()).filter(Boolean);
 const budget=rader.filter(r=>/^(föreslagen\s+)?budget\b/i.test(r)),stopp=rader.filter(r=>/^stopp(villkor|gräns)\b/i.test(r));
 const totaler=new Set();
 for(const r of [...budget,...stopp]){for(const m of r.matchAll(/(?:totalt?|max(?:imalt)?|högst|totalkostnad)[^0-9]{0,24}([0-9][0-9  ]*)\s*kr|([0-9][0-9  ]*)\s*kr\s*(?:totalt|totalkostnad|i\s+total)/gi)){totaler.add((m[1]||m[2]).replace(/[  ]/g,''));}}
 return {budget,stopp,totaler:[...totaler]};
}
const IDE_STANDARD_BUDGET=500;
const IDE_BUDGET_POSTER=[['bygge','Bygge'],['verktyg','Verktyg'],['annonser','Annonser'],['utskick','Utskick']];
// 126: tekniksignal, kundproblem och betalningsvilja hålls isär; belägg utan typ är oklassade.
const IDE_SIGNAL=[['kundproblem','Kundproblem'],['betalningsvilja','Betalningsvilja'],['teknik','Tekniksignal'],['oklassad','Oklassat']];
const ideSignalTyp=e=>['teknik','kundproblem','betalningsvilja'].includes(e&&e.signal)?e.signal:'oklassad';
function ideSignaler(row){
 const s=row.signaler&&typeof row.signaler==='object'?row.signaler:null;
 if(s)return {teknik:+s.teknik||0,kundproblem:+s.kundproblem||0,betalningsvilja:+s.betalningsvilja||0,oklassad:+s.oklassad||0};
 const n={teknik:0,kundproblem:0,betalningsvilja:0,oklassad:0};for(const e of (row.kort&&row.kort.efterfragan)||[])n[ideSignalTyp(e)]++;return n;
}
function ideSignalHtml(row){
 const n=ideSignaler(row),delar=IDE_SIGNAL.filter(([k])=>k!=='oklassad'||n.oklassad).map(([k,l])=>esc(l)+': '+n[k]);
 const saknas=!n.kundproblem&&!n.betalningsvilja?'Belägg för kundproblem och betalningsvilja saknas. En tekniksignal visar inte att någon vill köpa.':!n.betalningsvilja?'Belägg för betalningsvilja saknas.':'';
 return '<p class="dampad" data-ide-signaler="'+n.teknik+','+n.kundproblem+','+n.betalningsvilja+','+n.oklassad+'">Signaler: '+delar.join(' · ')+'</p>'+(saknas?'<p class="ide-not" role="note">'+esc(saknas)+'</p>':'');
}
// ---- kostnadstak per idé och rond (128) ----
function ideKostnadSaknas(err){const t=String((err&&(err.code+' '+err.message))||'');return /PGRST205|42P01|does not exist|Could not find the table/i.test(t);}
function ideKostnadHtml(row,lage,dis=''){
 if(!row&&lage==='ej_installerad')return '<p class="dampad" data-ide-kostnad-lage="ej_installerad">Tak per idé är inte installerat än (migration 128). Rådets uppdrag begränsas i stället av budgeten per uppdrag.</p>';
 if(!row)return '<p class="tom" role="alert">Analysens kostnad kunde inte hämtas. Kostnaden är okänd.</p>';
 const kostnad=Number(row.kostnad_sek)||0,tak=Number(row.tak_sek)||0,nadd=kostnad>=tak,andel=tak>0?Math.min(100,Math.round(kostnad/tak*100)):100;
 return '<p data-ide-kostnad-nadd="'+(nadd?'1':'0')+'">Analysens kostnad i den här ronden: <strong class="num">'+kr(kostnad)+'</strong> av <span class="num">'+kr(tak)+'</span>'
  +(row.eget_tak?' <span class="dampad">(eget tak för idén'+(row.motivering?': '+esc(row.motivering):'')+')</span>':' <span class="dampad">(standardtaket)</span>')+'</p>'
  +'<div class="stapel'+(nadd?' ide-nadd':' projekt')+'" role="meter" aria-valuemin="0" aria-valuemax="100" aria-valuenow="'+andel+'" aria-label="Andel av taket"><span style="width:'+andel+'%"></span></div>'
  +(nadd?'<p class="ide-not" role="note">Taket är nått. Modellvalet gör inga fler anrop i den här ronden förrän du höjer taket eller startar en ny rond.</p>':'')
  +'<details class="ide-tak"'+(nadd?' open':'')+'><summary>Ändra taket för den här idén</summary><form class="formular" data-ide-form="tak" data-ide-id="'+esc(row.ide_id)+'">'
  +'<label>Nytt tak (kr)<input name="tak" type="number" min="0" max="500" step="1" required value="'+esc(String(Math.min(500,Math.max(tak,Math.ceil(kostnad)+10))))+'"></label>'
  +'<label>Motivering<input name="motivering" minlength="3" maxlength="500" required placeholder="Till exempel: analysen behöver en skill till"></label>'
  +'<div class="rad"><button type="submit"'+dis+'>Spara taket</button></div></form></details>';
}
// ---- systemkarta (123) och systemkarta före beslut (127): SVG utan bibliotek, text aldrig som HTML ----
const IDE_KARTA_LAGER=[['anvandare','Användare'],['gransnitt','Gränssnitt'],['logik','Logik'],['data','Data'],['betalning','Betalning'],['distribution','Distribution'],['drift','Körning'],['extern','Externt']];
const IDE_KARTA_STATUS={finns:'Finns',delvis:'Delvis',saknas:'Saknas'};
const IDE_KARTA_UTFORANDE={automatiskt:'Automatiskt',manuellt:'Manuellt (förslag)',blockerat:'Blockerat'};
function ideKartaAndelar(karta){
 const n={automatiskt:0,manuellt:0,blockerat:0,okant:0};
 for(const c of karta.komponenter)n[Object.hasOwn(IDE_KARTA_UTFORANDE,c.utforande)?c.utforande:'okant']++;
 const total=karta.komponenter.length;
 return {...n,total,sjalvstandig:total>0&&n.automatiskt===total};
}
function ideKartaLayout(karta){
 const used=IDE_KARTA_LAGER.filter(([k])=>karta.komponenter.some(c=>c.lager===k));
 const colW=176,boxW=150,boxH=46,gapY=14,top=34,pos={};
 let maxRows=0;
 used.forEach(([k],i)=>{const items=karta.komponenter.filter(c=>c.lager===k);maxRows=Math.max(maxRows,items.length);items.forEach((c,j)=>{pos[c.id]={x:12+i*colW,y:top+j*(boxH+gapY),w:boxW,h:boxH,c};});});
 const edges=(karta.kanter||[]).filter(e=>pos[e.fran]&&pos[e.till]&&e.fran!==e.till).map(e=>{const a=pos[e.fran],b=pos[e.till];return {x1:a.x+a.w,y1:a.y+a.h/2,x2:b.x,y2:b.y+b.h/2,text:e.text||''};});
 return {used,pos,edges,width:Math.max(320,24+used.length*colW),height:top+Math.max(1,maxRows)*(boxH+gapY)+10,colW};
}
function ideKartaSvg(karta){
 const L=ideKartaLayout(karta),cut=(s,n)=>{s=String(s||'');return s.length>n?s.slice(0,n-1)+'…':s;};
 let svg='<svg class="ide-karta-svg" viewBox="0 0 '+L.width+' '+L.height+'" width="'+L.width+'" height="'+L.height+'" role="img" aria-label="Systemkarta">';
 svg+='<defs><marker id="idePil" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto"><path d="M0,0 L10,5 L0,10 z" style="fill:var(--dampad)"/></marker></defs>';
 L.used.forEach(([,label],i)=>{svg+='<text class="sk-lager" x="'+(12+i*L.colW)+'" y="18">'+esc(label)+'</text>';});
 L.edges.forEach(e=>{svg+='<line class="sk-kant" x1="'+e.x1+'" y1="'+e.y1+'" x2="'+(e.x2-2)+'" y2="'+e.y2+'" marker-end="url(#idePil)"><title>'+esc(e.text)+'</title></line>';});
 Object.values(L.pos).forEach(p=>{svg+='<g class="sk-ruta sk-'+esc(p.c.status)+'"><title>'+esc(p.c.namn+' · '+IDE_KARTA_STATUS[p.c.status]+(IDE_KARTA_UTFORANDE[p.c.utforande]?' · '+IDE_KARTA_UTFORANDE[p.c.utforande]:'')+(p.c.atgard?' · '+p.c.atgard:p.c.kalla?' · '+p.c.kalla:''))+'</title><rect x="'+p.x+'" y="'+p.y+'" width="'+p.w+'" height="'+p.h+'" rx="7"/><text x="'+(p.x+9)+'" y="'+(p.y+19)+'">'+esc(cut(p.c.namn,22))+'</text><text class="sk-status" x="'+(p.x+9)+'" y="'+(p.y+36)+'">'+esc(IDE_KARTA_STATUS[p.c.status])+'</text></g>';});
 return svg+'</svg>';
}
function ideKartaHtml(row,dis=''){
 if(!row)return '<p class="tom" role="alert">Systemkartan kunde inte hämtas. Den är okänd.</p>';
 const pagar=['pending','claimed','running'].includes(row.uppdrag_status);
 const ide=!!row.ide_id,attr=ide?'data-ide-karta-ide="'+esc(row.ide_id)+'"':'data-ide-karta-projekt="'+esc(row.project_id||'')+'"';
 const knapp='<button type="button" '+attr+(pagar?' disabled':dis)+'>Rita om kartan</button>';
 if(!row.karta){
  const lage=pagar?'Zeus ritar systemkartan just nu. Den visas här när den är klar.':row.uppdrag_status==='failed'?'Kartuppdraget misslyckades. Rita om för att försöka igen.':'Ingen systemkarta ännu.';
  return '<p class="dampad">'+esc(lage)+'</p>'+(pagar?'':knapp);
 }
 const k=row.karta,by=s=>k.komponenter.filter(c=>c.status===s),saknas=[...by('saknas'),...by('delvis')],finns=by('finns');
 const A=ideKartaAndelar(k),manuella=k.komponenter.filter(c=>c.utforande==='manuellt');
 return '<p>'+esc(k.sammanfattning)+'</p><div class="rad ide-chips"><span class="chip projekt">'+finns.length+' finns</span><span class="chip hog">'+by('delvis').length+' delvis</span><span class="chip fel">'+by('saknas').length+' saknas</span></div>'
  +'<div class="rad ide-chips" aria-label="Utförande enligt Zeus förslag"><span class="chip projekt">'+A.automatiskt+' av '+A.total+' automatiskt</span><span class="chip hog">'+A.manuellt+' manuellt (förslag)</span><span class="chip fel">'+A.blockerat+' blockerat</span>'+(A.okant?'<span class="chip">'+A.okant+' utan förslag</span>':'')+'</div>'
  +(ide&&saknas.length?'<p class="ide-not" role="note">Före beslutet: '+saknas.length+' '+(saknas.length===1?'del saknas eller finns bara delvis':'delar saknas eller finns bara delvis')+'. Du kan godkänna ändå; det som saknas blir uppgifter i projektet.</p>':'')
  +'<p class="dampad">'+(A.sjalvstandig?'Alla delar föreslås automatiska.':'Projektet är inte självständigt så länge någon del är manuell eller blockerad.')+' Manuellt arbete blir godkänt först när du beslutar det; tills dess räknas det som blockerat.</p>'
  +(manuella.length?'<h4>Föreslaget manuellt arbete</h4><ul class="ide-lista-punkt">'+manuella.map(c=>'<li><strong>'+esc(c.namn)+'</strong>: '+esc(c.manuellt_varfor||'')+'</li>').join('')+'</ul>':'')
  +'<div class="ide-karta-rull" tabindex="0" role="region" aria-label="Systemkarta">'+ideKartaSvg(k)+'</div>'
  +(saknas.length?'<h4>Det som saknas</h4><ul class="ide-lista-punkt">'+saknas.map(c=>'<li><strong>'+esc(c.namn)+'</strong> ('+esc(IDE_KARTA_STATUS[c.status].toLocaleLowerCase('sv-SE'))+'): '+esc(c.atgard||'')+(c.behov?' <span class="dampad">Behövs för: '+esc(c.behov)+'</span>':'')+'</li>').join('')+'</ul>':'<p>Allt som behövs finns redan.</p>')
  +(finns.length?'<details data-ide-oppen="karta-finns"><summary>Det som redan finns ('+finns.length+')</summary><ul class="ide-lista-punkt">'+finns.map(c=>'<li><strong>'+esc(c.namn)+'</strong> · '+esc(c.kalla||'')+'</li>').join('')+'</ul></details>':'')
  +'<p class="dampad">Version '+esc(row.version)+' · ritad '+esc(tid(row.ritad_at))+'. '+(ide?'Kartan är information och stoppar inte godkännandet.':'Kartan är information och stoppar inte bygget.')+'</p>'+(pagar?'<p class="dampad">En ny version ritas just nu.</p>':knapp);
}
// Rökprovets sandlåda (343): projekt …001, idé …002. Hör inte hemma i idétratten.
const IDE_ROKPROV_PROJEKT='c0a80343-7f3b-4d2e-9b1a-343000000001';
const IDE_ROKPROV_IDE='c0a80343-7f3b-4d2e-9b1a-343000000002';
const ideArRokprov=x=>x?.ide_id===IDE_ROKPROV_IDE||x?.project_id===IDE_ROKPROV_PROJEKT;
// Trasiga kontrakt raderas inte: visas som felrader (titel + fält) utan att stoppa listan.
let ideKontraktFel=[];
// ---- läsning: varje källa för sig ----
async function ideLasRader(){
 const rader=[];const fel=[];let offset=0,total=null;ideKontraktFel=[];
 do{
  // Importerna i237 har redan projekt och inget fullständigt idékort. Filtrera på
  // servern så att även sidräkning/totalantal gäller samma vanliga idéer.
  const r=await sb.from('zeus_ide_status').select('*',{count:'exact'}).neq('kalla','import').order('created_at',{ascending:false}).order('ide_id',{ascending:false}).range(offset,offset+199);
  if(r.error||!Array.isArray(r.data)||!Number.isInteger(r.count))throw new Error('Idéerna kunde inte läsas');
  if(total!==null&&r.count!==total)throw new Error('Idélistan ändrades under läsningen');total=r.count;
  if(!r.data.length&&offset<total)throw new Error('Idélistan blev ofullständig');
  for(const x of r.data){
   if(ideArRokprov(x))continue;
   const falt=schemaFel(IDE_V3.rad,x);
   if(falt){fel.push({ide_id:x.ide_id,titel:typeof x.titel==='string'&&x.titel?x.titel:'(utan titel)',falt});continue;}
   rader.push(x);
  }
  offset+=r.data.length;
 }while(offset<total);
 if(new Set(rader.map(x=>x.ide_id)).size!==rader.length)throw new Error('Idélistan ändrades under läsningen');
 ideKontraktFel=fel;
 return rader;
}
const IDE_UPP_PREFIX='[TEXTLÄGE] [IDÉUNDERLAG] ';
async function ideLasUnderlag(){
 const rader=(await lasVy('zeus_ide_underlag_status',IDE_V3.underlag,q=>q.order('created_at',{ascending:false}).limit(100))).map(x=>({...x}));
 const fel=rader.filter(x=>x.lage==='misslyckad');
 if(fel.length){
  // Statusvyn utelämnar uppdragets detaljer med flit; bara den fasta markeringen och uuid matchas, aldrig filens innehåll.
  const t=await sb.from('agent_tasks').select('id,goal,result,error,i_felko,budget_sek').eq('status','failed').like('goal',IDE_UPP_PREFIX+'%').order('created_at',{ascending:false}).limit(100);
  if(!t.error&&Array.isArray(t.data))for(const x of fel){
   const u=t.data.find(u=>typeof u?.goal==='string'&&u.goal.startsWith(IDE_UPP_PREFIX+x.underlag_id+' '));
   if(!u)continue;
   x.failureKind=String(u.result||'').startsWith('Maximum 32 steps reached')?'max_steps':String(u.error||'').startsWith('Underlaget kunde inte läsas:')?'file_read':/budget_sp(ä|a)rr/.test(u.error||'')?'budget':null;
   x.budgetSek=Number(u.budget_sek)||0;
   if(u.i_felko===true&&IDE_UUID.test(u.id))x.taskId=u.id;
  }
 }
 return rader;
}
async function ideLasKostnad(id){
 const r=await sb.from('zeus_ide_kostnad').select('*').eq('ide_id',id).limit(1);
 if(r.error&&ideKostnadSaknas(r.error))return {lage:'ej_installerad',rad:null};
 if(r.error||!Array.isArray(r.data)||r.data.some(x=>!schemaCheck(IDE_V3.kostnad,x)))throw new Error('Kostnaden kunde inte läsas');
 return {lage:'ok',rad:r.data[0]||null};
}
// ---- tillstånd ----
let ideData=null,ideAux=null,ideFlik=null,ideFlikVald=false,ideValdId=null,ideRedigerar=false;
let ideUpptagen=false,ideOsaker=false,ideMeddelande='';
// Länken Öppna idén (50c ideOppnaLank): meddelandet när idén inte kan öppnas, och vart vyn ska rulla efter ritningen.
let ideLankMeddelande='',ideRullaMal=null,ideRitNr=0;
let ideUppUpptagen=false,ideUppOsaker=false,ideOmUpptagen=false,ideOmOsaker=false,ideUppMeddelande='',ideUppKontrollerad=0;
let ideKomp=null,ideKompLage='val',ideKompText='',ideKompNot='',ideKompVal={},ideKompFel='',ideUppKalla='fil';
const ideRaderna=()=>ideData?.rader?.data||null;
const ideUnderlagen=()=>ideData?.underlag?.data||null;
const ideKanSkriva=()=>!!ideRaderna()&&!ideUpptagen&&!ideOsaker;
function ideKanBesluta(row){return ideKanSkriva()&&row.status==='vantar_godkannande'&&/^[0-9a-f]{64}$/.test(row.board_sha||'')&&!!row.board_utlatande&&!!row.domare_utlatande;}
const ideKanForska=row=>ideKanBesluta(row)&&ideMaxRonder(row)!==null&&row.ronder<ideMaxRonder(row);
const ideAnalyserasUnderlag=()=>(ideUnderlagen()||[]).filter(x=>x.lage==='analyseras'&&!IDE_FEL.includes(x.uppdrag_status));
// Väljer flik och idé: en flik som ägaren valt står kvar; annars den första med något i.
function ideVald(){
 const rader=ideRaderna();if(!rader)return null;
 const per={};IDE_FLIKAR.forEach(([k])=>per[k]=[]);rader.forEach(r=>per[ideFlikFor(r)].push(r));
 const antal=k=>per[k].length+(k==='analys'?ideAnalyserasUnderlag().length:0);
 if(!ideFlikVald||!ideFlik)ideFlik=['vantar','blockerad','analys','godkand','avslagen'].find(k=>antal(k))||'vantar';
 const lista=per[ideFlik];
 if(!lista.some(x=>x.ide_id===ideValdId))ideValdId=lista[0]?.ide_id||null;
 return {per,antal,lista,rad:lista.find(x=>x.ide_id===ideValdId)||null};
}
// Kostnad, karta och projektkarta läses bara för den valda idén, var för sig.
async function ideLasValda(r){
 if(!r){ideAux=null;return;}
 const [kostnad,karta,projektKarta]=await Promise.all([
  ['analys','vantar_godkannande'].includes(r.status)?las(()=>ideLasKostnad(r.ide_id)):null,
  r.status==='vantar_godkannande'?las(async()=>(await lasVy('zeus_ide_systemkarta',IDE_V3.karta,q=>q.eq('ide_id',r.ide_id).limit(1)))[0]||{ide_id:r.ide_id,karta:null,uppdrag_status:null}):null,
  r.status==='godkand'&&r.project_id?las(async()=>(await lasVy('zeus_systemkarta_status',IDE_V3.projektKarta,q=>q.eq('project_id',r.project_id).limit(1)))[0]||{project_id:r.project_id,karta:null,uppdrag_status:null}):null
 ]);
 ideAux={id:r.ide_id,kostnad,karta,projektKarta};
}
async function vyIdeer(beslutFor=null){
 const vy=vyNummer;
 const [rader,underlag]=await Promise.all([las(ideLasRader),las(ideLasUnderlag)]);
 if(vy!==vyNummer||(aktuellRutt&&aktuellRutt.id!=='ideer')||(beslutFor&&beslutFor!==ideValdId))return;
 if(rader.fel)ideKontraktFel=[];
 ideData={rader,underlag};if(!underlag.fel)ideUppKontrollerad=Date.now();
 // Följ idén från Blockerade när den omlästa raden bekräftar nästa beslutssteg.
 const fortsatt=beslutFor&&ideRad(beslutFor)?.status==='vantar_godkannande';
 if(fortsatt){ideFlik='vantar';ideFlikVald=true;}
 const vald=ideVald()?.rad,valtId=ideValdId;
 await ideLasValda(vald);
 if(vy!==vyNummer||valtId!==ideValdId)return;
 let meddelande=ideMeddelande;
 if(beslutFor)meddelande=fortsatt?'Ditt beslut är sparat. Kontrollera budget och mandat och godkänn versionen.'
  :'Ditt beslut är sparat. Uppdatera idélistan för att se idéns aktuella steg.';
 ideRita(fortsatt,meddelande);
}
// Ett val i listan läser bara den valda idéns egna källor.
async function ideVisa(){await ideLasValda(ideVald()?.rad);ideRita();}
