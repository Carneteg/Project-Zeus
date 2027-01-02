// ---------- v3: Idéer → ritning ----------
// Allt ritas ur det som lästs (ideData, ideAux). Formulär ligger i <details> så att omritningen var
// 30:e sekund väntar medan ägaren skriver; öppna fördjupningar står kvar när vyn ritas om.
let ideOppna=new Set();
const ideOppen=k=>ideOppna.has(k)?' open':'';
const ideKallaText=r=>r.kalla==='tobias'?'Din idé':r.kalla==='github'?'Från GitHub':'Från bevakningen';
function ideStegHtml(p){
 const idx=IDE_FAS.map(x=>x[0]).indexOf(p.fas);
 return '<ol class="ide-steg" aria-label="Analysens steg">'+IDE_FAS.map(([,l],i)=>{const t=p.fas==='godkand'||p.fas==='avslagen'?'klar':i<idx?'klar':i===idx?(p.lage==='blockerad'?'blockerad':p.lage==='vantar_dig'?'vantar':p.lage==='kors'?'kors':'aktuell'):'kommande';return '<li class="ide-steg-'+t+'"'+(i===idx?' aria-current="step"':'')+'>'+esc(l)+'</li>';}).join('')+'</ol>';
}
function ideBedomningHtml(text,arkiv=false){
 const b=ideBedomning(text),komplett=b.every(x=>x.value);
 return '<div class="ide-bedomning" aria-label="Arbetsinsats, teknik och affär">'+b.map(x=>'<div class="siffra"><div class="etikett">'+esc(x.label)+'</div><div class="varde ide-varde">'+esc(x.value||'Saknas')+'</div><div class="under">'+esc(x.reason||'Styrelsen har inte angett en bedömning i detta utlåtande.')+'</div></div>').join('')+'</div>'
  +(komplett?'':'<p class="dampad">'+(arkiv?'Äldre utlåtanden saknar ibland dessa bedömningar. Inga nivåer har räknats fram i efterhand.':'Bedömningar som saknas fylls inte i automatiskt. Läs hela utlåtandet eller be om en ny analysrond.')+'</p>');
}
const ideAuxFor=r=>ideAux&&ideAux.id===r.ide_id?ideAux:null;
function ideKostnadDel(r,dis){
 const k=ideAuxFor(r)?.kostnad;
 if(!k||k.fel)return ideKostnadHtml(null);
 return k.data.lage==='ej_installerad'?ideKostnadHtml(null,'ej_installerad'):ideKostnadHtml(k.data.rad,null,dis);
}
const ideKartaDel=(d,dis)=>!d||d.fel?ideKartaHtml(null):ideKartaHtml(d.data,dis);
function ideGodkannHtml(row,dis){
 const besluta=ideKanBesluta(row),agare=ideAgarBeslut(row),mot=!agare&&IDE_MOT.includes(row.board_kod),eko=ideStyrelseEkonomi(row.board_utlatande),krit=ideAutoKriterier(row.board_utlatande);
 const kriterieText=ideKriterieUtkast?.id===row.ide_id&&ideKriterieUtkast.sha===row.board_sha?ideKriterieUtkast.text:krit.join('\n');
 const lista=r=>'<ul>'+r.map(x=>'<li>'+esc(x)+'</li>').join('')+'</ul>';
 return '<details class="ide-beslut" data-ide-oppen="beslut:'+esc(row.ide_id)+'"'+ideOppen('beslut:'+row.ide_id)+'><summary>Godkänn version '+esc(row.board_version??'–')+' med budget och mandat</summary>'
  +'<form class="formular" data-ide-form="godkann" data-ide-id="'+esc(row.ide_id)+'" data-board-sha="'+esc(row.board_sha||'')+'" data-mot="'+(mot?'1':'0')+'">'
  +(agare?'<p class="dampad">Du gick vidare utan Styrelsens utlåtande. Godkännandet gäller ditt eget beslut.</p>':mot?'<p class="ide-not">Styrelsen rekommenderar <strong>'+esc(IDE_KOD[row.board_kod]||row.board_kod)+'</strong>. Du kan ändå godkänna; beslutet är ditt.</p>':'')
  +'<fieldset class="ide-falt"><legend>1 · Budget</legend><h4>Budgetförslag från Styrelsen</h4>'+(eko.budget.length?lista(eko.budget):'<p class="dampad">Utlåtandet anger ingen budgetrad.</p>')
  +'<h4>När projektet ska stoppas</h4>'+(eko.stopp.length?lista(eko.stopp):'<p class="dampad">Utlåtandet anger inget stoppvillkor.</p>')
  +(eko.totaler.length>1?'<p class="ide-not">Utlåtandet nämner olika totalbelopp: '+esc(eko.totaler.map(v=>v+' kr').join(', '))+'. Kontrollera vilket som gäller innan du sätter din budget.</p><label class="ide-kryss"><input type="checkbox" name="motsagelse" required> Jag väljer budgeten nedan trots olika belopp i förslaget.</label>':'')
  +'<p class="dampad">Standard: 500 kr totalt, förvalt för bygge. Fördela eller ändra beloppen vid behov.</p><div class="ide-budget">'
  +IDE_BUDGET_POSTER.map(([k,l])=>'<label>'+l+' (kr)<input name="'+k+'" type="number" min="0" max="99999999.99" step="0.01" inputmode="decimal" placeholder="0" value="'+(k==='bygge'?IDE_STANDARD_BUDGET:0)+'" required></label>').join('')
  +'</div><p>Din totala budget: <strong data-ide-total>'+esc(kr(IDE_STANDARD_BUDGET))+'</strong></p></fieldset>'
  +'<fieldset class="ide-falt"><legend>2 · Mandat och acceptanskriterier</legend><p class="ide-underrubrik">Zeus får</p>'
  +Object.entries(IDE_MANDAT).map(([k,l])=>'<label class="ide-kryss"><input type="checkbox" name="mandat" value="'+k+'"'+(k==='publicera'&&row.kalla==='tobias'?' checked':'')+'> '+l+'</label>').join('')
  +(row.kalla==='tobias'?'<p class="dampad">Publicera är förvalt eftersom idén är din egen. Kryssa ur om Zeus inte ska publicera.</p>':'')
  +'<label>Produktprov som låses i mandatet<textarea name="kriterier" rows="4">'+esc(kriterieText)+'</textarea></label>'
  +'<p class="dampad">'+(krit.length>=3&&krit.length<=5?'Styrelsens förslag är ifyllda. Du kan ändra dem före godkännandet.':'Styrelsen har inte lämnat 3–5 giltiga produktprov. Vid ett byggförslag kompletterar Zeus inom rondgränsen. Om försöken tar slut får den tekniska kön ett ärende. Du kan också ange egna produktprov.')+'</p>'
  +'<label>Designreferens (valfri https-länk)<input name="designref" type="url" maxlength="2000" placeholder="https://"></label>'
  +'<label>Kommentar (valfritt)<textarea name="kommentar" maxlength="2000" rows="2"></textarea></label></fieldset>'
  +'<fieldset class="ide-falt"><legend>3 · Sammanfattning</legend><ul data-ide-summering></ul><p class="dampad">Efter godkännandet skapar Zeus projektet, ritar systemkartan och startar bygget inom budget och mandat. Mandatet låses vid godkännandet. Nya handlingar (mandattillägg) och mer pengar (budgethöjning) godkänner du separat i projektet.</p>'
  +'<p class="ide-fel" data-ide-falt-fel role="alert"></p><div class="rad"><button type="submit" class="primar" data-ide-godkann-knapp'+(besluta?dis:' disabled')+'>Godkänn version '+esc(row.board_version??'–')+(mot?' (mot rekommendationen)':'')+'</button></div></fieldset></form></details>';
}
function ideResearchHtml(row,dis){
 const max=ideMaxRonder(row);
 if(!ideKanForska(row))return '<p class="dampad">Mer research: '+esc(max===null?'taket för antalet ronder kunde inte läsas.':row.ronder>=max?'högsta antalet ronder ('+max+') är nått.':'kan begäras när Styrelsen har bedömt ronden.')+'</p>';
 return '<details data-ide-oppen="research:'+esc(row.ide_id)+'"'+ideOppen('research:'+row.ide_id)+'><summary>Mer research (rond '+esc(row.ronder+1)+' av högst '+esc(max)+')</summary><form class="formular" data-ide-form="research" data-ide-id="'+esc(row.ide_id)+'">'
  +'<label>Vad ska utredas? (10–1 000 tecken)<textarea name="fraga" minlength="10" maxlength="1000" rows="3" required></textarea></label><div class="rad"><button type="submit"'+dis+'>Starta ny analysrond</button></div></form></details>';
}
// 385: ägarens egna underlag utan belägg visar Zeus antagande under Belagd efterfrågan.
function ideAntagande(row){const a=row.kort&&row.kort.antaganden;return a&&typeof a.efterfragan==='string'&&a.efterfragan.trim()?'<li data-antagande="efterfragan"><strong>Zeus antagande:</strong> '+esc(a.efterfragan)+'</li>':'';}
function ideKortHtml(row){
 const dis=ideKanSkriva()?'':' disabled',p=ideProcess(row),rek=ideRekommendation(row),max=ideMaxRonder(row),id=esc(row.ide_id),aux=ideAuxFor(row);
 const avsla='<button type="button" class="farlig" data-ide-atgard="avsla" data-ide-id="'+id+'"'+dis+'>Avslå idén</button>';
 const styrelseSaknas=p.lage==='blockerad'&&p.roll==='board'?'Styrelsen lämnade inget utlåtande: uppdraget stoppades.':row.domare_kod?'Inget utlåtande från Styrelsen ännu.':'Styrelsen väntar på Domaren.';
 let h='<article class="kort ide-kort" data-ide-kort="'+id+'" data-ide-status="'+esc(row.status)+'">'
  +'<p class="dampad ide-overrad">'+esc(ideKallaText(row))+' · rond '+esc(row.ronder)+' av högst '+esc(max??'–')+'</p><h2>'+esc(row.titel)+'</h2>'
  +'<div class="rad ide-chips">'+ideChip(p.lage,p.rubrik)+(rek?'<span class="chip">Rekommendation från '+esc(rek.kalla)+': '+esc(rek.text)+'</span>':'')+'</div>'+ideStegHtml(p)
  +'<dl class="ide-nu"><div><dt>Aktuellt steg</dt><dd>'+esc(p.rubrik+(p.detalj||''))+(p.orsak?'<br><span class="dampad">'+esc(p.orsak)+'</span>':'')+'</dd></div><div><dt>Senaste händelse</dt><dd>'+esc(tid(p.senast||row.updated_at||row.created_at)||'okänt')+'</dd></div><div><dt>Nästa åtgärd</dt><dd>'+esc(p.nasta||'–')+'</dd></div></dl>'
  +'<p class="ide-lead">'+esc(row.kort.problem)+'</p>';
 if(row.status==='analys'&&p.lage==='blockerad'){
  h+='<section class="ide-panel" aria-label="Hantera hindret"><h3>'+(p.roll==='board'?'Styrelsen kunde inte bedöma idén':'Analysen har stannat')+'</h3><p>'+esc((p.orsak||'')+' Välj hur du vill gå vidare.')+'</p><div class="rad">'
   +(row.board_uppdrag_i_felko&&row.board_uppdrag_status==='failed'&&p.roll==='board'&&row.board_uppdrag_id?'<button type="button" class="primar" data-ide-atgard="styrelsen-igen" data-ide-id="'+id+'"'+dis+'>Kör Styrelsen igen</button>':'')
   +(p.roll!=='board'?'<a href="#zeus">Öppna fastnade uppdrag under Zeus · Läge och drift</a>':'')+avsla+'</div>'
   +(row.domare_utlatande&&p.roll==='board'&&p.overstyr?'<details data-ide-oppen="overstyr:'+id+'"'+ideOppen('overstyr:'+row.ide_id)+'><summary>Gå vidare utan Styrelsen</summary><form class="formular" data-ide-form="overstyr" data-ide-id="'+id+'"><label>Varför går du vidare utan Styrelsen? (20–2 000 tecken)<textarea name="motivering" minlength="20" maxlength="2000" rows="3" required></textarea></label><p class="dampad">Motiveringen sparas som ditt beslut i stället för Styrelsens utlåtande. Sedan godkänner du som vanligt med budget och acceptanskriterier.</p><div class="rad"><button type="submit" class="primar"'+dis+'>Spara mitt beslut</button></div></form></details>':'')
   +'</section>';
 }else if(row.status==='analys')h+='<section class="ide-panel tyst"><p>'+esc(p.lage==='kors'?'Analysen pågår. Du behöver inte göra något nu.':'Analysen väntar i kö. Inget körs just nu.')+'</p><div class="rad">'+avsla+'</div></section>';
 if(row.board_utlatande)h+='<section><h3>Styrelsens bedömning'+(row.board_sakerhet?' <span class="dampad">· säkerhet: '+esc(row.board_sakerhet)+'</span>':'')+'</h3>'+ideBedomningHtml(row.board_utlatande)+'</section>';
 if(row.status==='vantar_godkannande'){
  h+='<section aria-label="Systembehov"><h3>Systembehov</h3>'+(aux?ideKartaDel(aux.karta,dis):'<p class="dampad">Hämtar systemkartan…</p>')+'</section>';
  h+='<section class="ide-panel" data-ide-beslutspanel aria-label="Ditt beslut"><h3 tabindex="-1">Ditt beslut</h3>'+ideGodkannHtml(row,dis)+ideResearchHtml(row,dis)+'<div class="rad">'+avsla.replace('Avslå idén','Avslå')+'</div></section>';
 }
 if(row.status==='godkand'){
  const ref=safeUrl(row.designreferens);
  h+='<section class="ide-panel"><h3>Godkänd</h3><p>Bygge: <span class="num">'+kr(row.budget_bygge_sek)+'</span> · Verktyg: <span class="num">'+kr(row.budget_verktyg_sek)+'</span> · Annonser: <span class="num">'+kr(row.budget_annonser_sek)+'</span> · Utskick: <span class="num">'+kr(row.budget_utskick_sek)+'</span></p>'
   +'<p>Zeus får: '+esc((row.mandat||[]).map(x=>IDE_MANDAT[x]||x).join(', ')||'–')+'</p>'
   +(Array.isArray(row.acceptanskriterier)&&row.acceptanskriterier.length?'<h4>Låsta acceptanskriterier</h4><ol class="ide-kriterier">'+row.acceptanskriterier.map(k=>'<li>'+esc(k)+'</li>').join('')+'</ol>':'<p class="dampad">Inga låsta acceptanskriterier (godkänd före 118).</p>')
   +(ref?'<p>Designreferens: <a href="'+esc(ref)+'" target="_blank" rel="noopener noreferrer">'+esc(row.designreferens)+'</a></p>':'')
   +(row.project_id&&IDE_UUID.test(row.project_id)?'<p><a href="#projekt/'+esc(row.project_id)+'/styrning">Till projektets styrning och leveranssteg →</a></p><h4>Systemkarta</h4>'+(aux?ideKartaDel(aux.projektKarta,dis):'<p class="dampad">Hämtar systemkartan…</p>'):'')+'</section>';
 }
 if(row.status==='avslagen')h+='<section class="ide-panel"><h3>Avslagen</h3><p>Du kan återuppta idén i <a href="#arkiv">Arkiv</a> eller radera den permanent. Radering tar bort idén, Styrelsens utlåtanden och det uppladdade underlaget; kostnaderna för analysen finns kvar.</p><div class="rad"><button type="button" class="farlig" data-ide-atgard="radera" data-ide-id="'+id+'"'+dis+'>Radera permanent</button></div></section>';
 h+='<details class="ide-fordjupning" data-ide-oppen="bedomning:'+id+'"'+ideOppen('bedomning:'+row.ide_id)+'><summary>Läs hela bedömningen</summary><section><h3>Domaren'+(row.domare_kod?' · rekommendation: '+esc(IDE_KOD[row.domare_kod]||row.domare_kod):'')+'</h3><div class="ide-text">'+esc(row.domare_utlatande||'Inget utlåtande från Domaren ännu.')+'</div></section><section><h3>Styrelsen</h3><div class="ide-text">'+esc(row.board_utlatande||styrelseSaknas)+'</div></section></details>';
 h+=ideSignalHtml(row);
 if(row.status==='analys'||row.status==='vantar_godkannande')h+='<section aria-label="Analysens kostnad"><h3>Analysens kostnad</h3>'+(aux?ideKostnadDel(row,dis):'<p class="dampad">Hämtar kostnaden…</p>')+'</section>';
 const belagg=(row.kort.efterfragan||[]).map(e=>{const u=safeUrl(e.url),typ=ideSignalTyp(e);return '<li data-signal="'+typ+'"><strong>'+esc(IDE_SIGNAL.find(x=>x[0]===typ)[1])+':</strong> '+esc(e.belagg)+' — '+(u?'<a href="'+esc(u)+'" target="_blank" rel="noopener noreferrer">'+esc(e.kalla||u)+'</a>':'–')+'</li>';}).join('')+ideAntagande(row);
 const gh=row.kalla==='github'?'<p>Repo: '+(safeUrl(row.kort.github?.repo)?'<a href="'+esc(safeUrl(row.kort.github.repo))+'" target="_blank" rel="noopener noreferrer">'+esc(row.kort.github.repo)+'</a>':'–')+' · Licens: '+esc(row.kort.github?.licens||'–')+' · Trend: '+esc(row.kort.github?.trend||'–')+'</p>':'';
 h+='<details class="ide-fordjupning" data-ide-oppen="kallor:'+id+'"'+ideOppen('kallor:'+row.ide_id)+'><summary>Idékort och källor</summary>'+gh+'<div class="ide-fakta">'
  +[['problem','Problem'],['malgrupp','Målgrupp'],['intaktsmodell','Intäktsmodell'],['efterfragan','Belagd efterfrågan'],['konkurrenter','Konkurrenter'],['kostnad','Kostnad'],['risker','Risker'],['stoppvillkor','Stoppvillkor']].map(([k,l])=>'<div><h4>'+l+'</h4>'+(k==='efterfragan'?'<ul class="ide-lista-punkt">'+belagg+'</ul>':'<p>'+esc(row.kort[k]||'–')+'</p>')+'</div>').join('')
  +'</div></details>';
 return h+'</article>';
}
// ---- Dina underlag (110/111) ----
const IDE_UPP_TYPER={txt:'text/plain',md:'text/markdown',pdf:'application/pdf',docx:'application/vnd.openxmlformats-officedocument.wordprocessingml.document'};
const IDE_UPP_MAX=10485760,IDE_UPP_HINK='zeus-ideunderlag',IDE_BUDGET_HOJD=25,IDE_KOMP_NOT_MAX=440;
const IDE_FALT_KORT={titel:'titel',anvandning:'användning',problem:'problem',malgrupp:'målgrupp',efterfragan:'efterfrågan',konkurrenter:'konkurrenter',intaktsmodell:'intäktsmodell',kostnad:'kostnad',risker:'risker',stoppvillkor:'stoppvillkor'};
const IDE_FALT_FRAGA={titel:'Titel',anvandning:'Användning – hur används lösningen?',problem:'Problem – vilket problem har kunden?',malgrupp:'Målgrupp – vem köper?',efterfragan:'Efterfrågan – belägg för att någon vill ha det (källa eller länk)',konkurrenter:'Konkurrenter – vilka finns och vad tar de betalt?',intaktsmodell:'Intäktsmodell – hur och hur mycket betalar kunden?',kostnad:'Kostnad – vad kostar det att bygga och driva?',risker:'Risker',stoppvillkor:'Stoppvillkor – när lägger vi ner?'};
const IDE_STANDARDSVAR={
 malgrupp:['Småföretagare utan kodkunskap; företaget betalar','Utvecklare och tekniska team; teamet betalar','Privatpersoner; konsumenten betalar'],
 efterfragan:['Inget belägg än: testa med 5 kundintervjuer innan något byggs','Inget belägg än: testa med en enkel landningssida och mät anmälningar'],
 intaktsmodell:['Prenumeration per månad','Betalning per användning','Engångsköp','Avgift per transaktion'],
 kostnad:['Högst 500 kr i månaden under testet','Högst 2 000 kr totalt fram till första betalande kund'],
 stoppvillkor:['Ingen betalande kund inom 8 veckor','Budgeten är slut utan betalande kund','Det som kommer först av 8 veckor utan betalande kund och slut på budget'],
 risker:['Tekniken fungerar inte som tänkt','Ingen vill betala','Konkurrenter är redan bättre och billigare']};
const IDE_VAL_TEXT={zeus_tar_fram:'Zeus tar fram detta med egen sökning och anger källor.',okant:'OKÄNT. Tobias väljer att gå vidare utan detta.'};
const IDE_STANDARDFALT=['malgrupp','efterfragan','intaktsmodell','kostnad','stoppvillkor'];
function ideUppFilnamn(namn){
 const ext=String(namn).split('.').pop().toLowerCase();if(!Object.hasOwn(IDE_UPP_TYPER,ext))return null;
 const stam=String(namn).slice(0,-ext.length-1).normalize('NFKD').replace(/[̀-ͯ]/g,'').replace(/[^A-Za-z0-9._-]/g,'_').replace(/^[^A-Za-z0-9]+/,'').slice(0,195);
 return (stam||'ide')+'.'+ext;
}
function ideUtkast(x){const u=x.utkast&&typeof x.utkast==='object'&&!Array.isArray(x.utkast)?x.utkast:{};return Object.fromEntries(Object.entries(u).filter(([f,t])=>(x.saknas||[]).includes(f)&&typeof t==='string'&&t.trim()));}
const ideSaknadeFalt=x=>x.saknas?.length?x.saknas:IDE_STANDARDFALT;
function ideSvarsval(x,f){const u=ideUtkast(x);
 return [...(u[f]?[{v:'zeus_forslag',t:'Godta Zeus förslag'}]:[]),...(IDE_STANDARDSVAR[f]||[]).map((t,i)=>({v:'std:'+i,t})),{v:'zeus_tar_fram',t:'Zeus tar fram det (egen sökning med källor)'},{v:'okant',t:'Okänt – gå vidare ändå'},{v:'egen',t:'Eget svar…'}];}
function ideValText(x,val,allaOkanda=false){const u=ideUtkast(x),falt=ideSaknadeFalt(x);
 const saknar=[];let korAnda=allaOkanda;
 const delar=falt.map(f=>{const s=allaOkanda?(u[f]?{val:'zeus_forslag'}:{val:'okant'}):(val[f]||{});let svar='';
  if(s.val==='zeus_forslag'&&u[f])svar=(allaOkanda?'Zeus förslag, ANTAGANDE och inte verifierat: ':'')+u[f];
  else if(String(s.val||'').startsWith('std:'))svar=(IDE_STANDARDSVAR[f]||[])[Number(s.val.slice(4))]||'';
  else if(s.val==='zeus_tar_fram'||s.val==='okant'){svar=IDE_VAL_TEXT[s.val];korAnda=true;}
  else if(s.val==='egen')svar=String(s.egen||'').trim();
  if(!svar||svar.length<3)saknar.push(f);
  return '## '+(IDE_FALT_FRAGA[f]||f)+'\n'+svar+'\n';});
 return {text:delar.join('\n'),saknar,korAnda};}
function ideKompMall(x){const u=ideUtkast(x);return ideSaknadeFalt(x).map(f=>'## '+(IDE_FALT_FRAGA[f]||f)+'\n'+(u[f]?u[f].trim()+'\n':'\n')).join('\n');}
function ideKompNamn(x,ext='md'){return 'komplettering-'+x.filnamn.replace(/\.[A-Za-z0-9]+$/,'').replace(/[^A-Za-z0-9._-]/g,'_').slice(0,180)+'.'+ext;}
function ideKompAv(x){const namn=Object.keys(IDE_UPP_TYPER).map(ext=>ideKompNamn(x,ext));return (ideUnderlagen()||[]).find(r=>namn.includes(r.filnamn)&&r.created_at>x.created_at)||null;}
function ideSparrText(msg){const t=String(msg||'').split('zeus_spärr:').slice(1).join('zeus_spärr:').trim().slice(0,500);const m=t.match(/^dygnets tak för underlag \((\d+)\) är nått/);return m?'Dygnets tak är nått: högst '+m[1]+' underlag per dygn, och kompletteringar räknas. Dina svar ligger kvar. Försök igen senare eller be Claude höja ide.underlag_per_dygn.':t;}
// Filanalys: att körningen är klar betyder inte att en idé skapades.
function ideUnderlagUtfall(x){
 if(x.lage==='ide_skapad')return {lage:'klar',text:'Idékort skapat'};
 if(x.lage==='ofullstandigt')return {lage:'vantar_dig',text:'Analys klar – behöver kompletteras'};
 if(x.lage==='utan_ide')return {lage:'vantar_dig',text:'Analys klar – inget idékort skapades'};
 if(x.lage==='misslyckad'||IDE_FEL.includes(x.uppdrag_status))return {lage:'blockerad',text:x.uppdrag_status==='cancelled'||x.uppdrag_status==='aborted'?'Analysen avslogs':'Analysen misslyckades'};
 if(IDE_KOR.includes(x.uppdrag_status))return {lage:'kors',text:'Analys pågår'};
 return {lage:'koad',text:'Mottaget – väntar i kö'};
}
function ideUnderlagForklaring(x){
 if(x.lage==='analyseras'&&IDE_FEL.includes(x.uppdrag_status))return x.uppdrag_status==='failed'?'Analysuppdraget misslyckades. Se felet under Fastnade uppdrag i Zeus · Läge och drift. Filen är redan mottagen; ladda inte upp den igen innan felet är utrett.':'Analysuppdraget avslogs. Skicka ett nytt underlag bara om du vill försöka igen.';
 if(x.lage==='analyseras')return x.uppdrag_status==='pending'?'Mottaget. Zeus har köat uppdraget och väntar på att molnet startar och hämtar filen. Du behöver inte skicka den igen.':(IDE_KOR.includes(x.uppdrag_status)?'Zeus arbetar med analysen. När ett idékort har skapats granskar skills och Domaren det i ronder, sedan ger Styrelsen sin bedömning inför ditt beslut.':'Analysen är ännu inte färdig. Nästa steg är att Zeus läser underlaget och skapar ett idékort.');
 if(x.lage==='ide_skapad')return 'Idékortet är skapat. Öppna idén för att följa expertgranskningar, ronder, Domaren och Styrelsen innan du tar beslut.';
 if(x.lage==='ofullstandigt'){const av=ideKompAv(x),n=Object.keys(ideUtkast(x)).length;return av?'Kompletterat. Zeus läser om underlaget tillsammans med '+av.filnamn+'.':'Zeus behöver mer information.'+(x.saknas?.length?' Saknas: '+x.saknas.map(f=>IDE_FALT_KORT[f]||f).join(', ')+'.':'')+(n?' Zeus har skrivit förslag på '+n+' av dem.':'')+' Klicka Komplettera och välj svar, eller Kör ändå om du vill gå vidare med luckorna; Zeus läser då om hela underlaget tillsammans med dem.';}
 if(x.lage==='misslyckad'&&x.failureKind==='max_steps')return 'Analysagenten nådde gränsen 32 steg utan att skapa en idé: körningen saknade filstöd och fick aldrig filens text. Filen ligger kvar privat; ladda inte upp den igen. '+(x.taskId?'Klicka Analysera igen för att köra samma fil i molnet.':'Den kan analyseras igen när molnet är igång.');
 if(x.lage==='misslyckad'&&x.failureKind==='budget')return 'Analysen stoppades av uppdragets budget ('+(x.budgetSek||'?')+' kr): originalet och alla kompletteringar blev för mycket att läsa. Innehållet är inte fel. '+(x.taskId&&x.budgetSek<IDE_BUDGET_HOJD?'Höj budgeten till '+IDE_BUDGET_HOJD+' kr och analysera igen; det som redan förbrukats räknas in.':'Ett omförsök med samma budget stoppas igen.');
 if(x.lage==='misslyckad'&&x.failureKind==='file_read')return 'Molnet kunde inte läsa filen. Se orsaken under Fastnade uppdrag och kontrollera filformatet innan du försöker igen.';
 if(x.lage==='misslyckad')return 'Analysuppdraget misslyckades. Filen är mottagen men ingen idé skapades. Se orsaken under Fastnade uppdrag; ladda inte upp samma fil igen innan felet är utrett.';
 return 'Analysen skapade ingen idé. Granska underlaget och ladda upp en tydligare beskrivning om du vill försöka igen.';
}
function ideKompHtml(x){
 const lage=(v,t)=>'<label class="ide-kryss"><input type="radio" name="lage" value="'+v+'" data-ide-komp-lage'+(ideKompLage===v?' checked':'')+'> '+t+'</label>';
 const u=ideUtkast(x);let kropp;
 if(ideKompLage==='fil')kropp='<label>Fil (.txt, .md, .pdf eller .docx, högst 10 MB)<input type="file" name="fil" accept=".txt,.md,.pdf,.docx"></label><label>Anteckning till filen (valfri, högst '+IDE_KOMP_NOT_MAX+' tecken)<textarea name="not" data-ide-komp-not rows="2" maxlength="'+IDE_KOMP_NOT_MAX+'">'+esc(ideKompNot)+'</textarea></label><p class="dampad">Filen ska svara på det som saknas'+(x.saknas?.length?': '+esc(x.saknas.map(f=>IDE_FALT_KORT[f]||f).join(', ')):'')+'. Zeus läser originalet och filen som ett underlag och gör om analysen.</p>';
 else if(ideKompLage==='text')kropp='<label>Dina svar<textarea name="text" data-ide-komp-text rows="12">'+esc(ideKompText)+'</textarea></label><p class="dampad">'+(Object.keys(u).length?'Texten under rubrikerna är Zeus förslag, inte belägg. Rätta, stryk det som inte stämmer och fyll i det som saknas.':'Skriv under varje rubrik.')+' Zeus läser originalet och dina svar som ett underlag och gör om analysen.</p>';
 else kropp=ideSaknadeFalt(x).map(f=>{const s=ideKompVal[f]||{};
   return '<div class="ide-val"><label>'+esc(IDE_FALT_FRAGA[f]||f)+'<select data-ide-komp-val="'+esc(f)+'"><option value="">Välj…</option>'+ideSvarsval(x,f).map(o=>'<option value="'+esc(o.v)+'"'+(s.val===o.v?' selected':'')+'>'+esc(o.t)+'</option>').join('')+'</select></label>'
    +(s.val==='egen'?'<input type="text" data-ide-komp-egen="'+esc(f)+'" maxlength="2000" value="'+esc(s.egen||'')+'" aria-label="Eget svar: '+esc(IDE_FALT_KORT[f]||f)+'">':'')
    +(u[f]?'<details><summary>Zeus förslag</summary><p class="dampad">'+esc(u[f])+'</p></details>':'')+'</div>';}).join('')+'<p class="dampad">Välj ett svar per rad. Okänt och Zeus tar fram betyder att Zeus går vidare och märker luckan i idékortet i stället för att fråga igen.</p>';
 return '<details open data-ide-oppen="komp:'+esc(x.underlag_id)+'"><summary>Komplettering till '+esc(x.filnamn)+'</summary><form class="formular" data-ide-form="komplettera" data-underlag="'+esc(x.underlag_id)+'"><fieldset class="ide-falt"><legend>Hur vill du komplettera?</legend>'+lage('val','Välj svar')+lage('text','Skriv själv')+lage('fil','Ladda upp en fil')+'</fieldset>'
  +kropp+(ideKompFel?'<p class="ide-fel" role="alert">'+esc(ideKompFel)+'</p>':'')+'<div class="rad"><button type="submit" class="primar"'+(ideUppUpptagen||ideUppOsaker?' disabled':'')+'>Skicka komplettering</button><button type="button" data-ide-komp-avbryt>Avbryt</button></div></form></details>';
}
function ideUnderlagRad(x){
 const u=ideUnderlagUtfall(x),omDis=ideOmUpptagen||ideOmOsaker?' disabled':'',uppDis=ideUppUpptagen||ideUppOsaker?' disabled':'';
 let knappar='';
 if(x.lage==='ide_skapad'&&x.ide_id)knappar+='<button type="button" data-ide-visa="'+esc(x.ide_id)+'">Visa idé</button>';
 if(x.lage==='misslyckad'&&x.taskId)knappar+=x.failureKind==='budget'?(x.budgetSek<IDE_BUDGET_HOJD?'<button type="button" class="primar" data-ide-hoj="'+esc(x.taskId)+'"'+omDis+'>Höj budget till '+IDE_BUDGET_HOJD+' kr och analysera igen</button>':''):'<button type="button" data-ide-omkor="'+esc(x.taskId)+'"'+omDis+'>Analysera igen</button>';
 const komp=x.lage==='ofullstandigt'&&!ideKompAv(x);
 if(komp&&ideKomp!==x.underlag_id)knappar+='<button type="button" class="primar" data-ide-komp="'+esc(x.underlag_id)+'">Komplettera</button><button type="button" data-ide-kor-anda="'+esc(x.underlag_id)+'"'+uppDis+'>Kör ändå</button>';
 return '<li class="ide-underlag" data-ide-underlag="'+esc(x.underlag_id)+'"><div class="rad"><b>'+esc(x.filnamn)+'</b><span class="dampad">'+esc(String(x.typ).toUpperCase())+' · '+Math.ceil(x.storlek/1024)+' kB · '+esc(tid(x.created_at))+'</span>'+ideChip(u.lage,u.text)+'</div>'
  +'<p>'+esc(ideUnderlagForklaring(x))+'</p>'+(knappar?'<div class="rad">'+knappar+'</div>':'')+(komp&&ideKomp===x.underlag_id?ideKompHtml(x):'')+'</li>';
}
function ideUnderlagHtml(){
 const d=ideData?.underlag;
 let h='<section class="kort" id="ideUnderlag"><h2>Dina underlag</h2>';
 if(!d||d.fel)return h+'<p class="tom" role="alert">Underlagens status kunde inte hämtas ('+esc(d?.fel||'okänt')+'). Läget är okänt, inte tomt. Ladda inte upp samma fil igen innan du kontrollerat om den togs emot.</p></section>';
 const rader=d.data,viktiga=rader.filter(x=>x.lage==='analyseras'||['misslyckad','ofullstandigt'].includes(x.lage)),visade=viktiga.length?viktiga.slice(0,3):rader.slice(0,3);
 h+=visade.length?'<ul class="ide-underlagslista">'+visade.map(ideUnderlagRad).join('')+'</ul>'+(rader.length>visade.length?'<details data-ide-oppen="aldre"'+ideOppen('aldre')+'><summary>Visa '+(rader.length-visade.length)+' äldre underlag</summary><ul class="ide-underlagslista">'+rader.filter(x=>!visade.includes(x)).map(ideUnderlagRad).join('')+'</ul></details>':'')
  :'<p class="dampad">Inga uppladdade underlag ännu. Öppna Ny idé ovan och ladda upp en fil eller klistra in text.</p>';
 return h+'<p class="dampad" role="status" id="ideUppStatus">'+esc(ideUppMeddelande)+'</p><p class="dampad">Kontrollerad '+esc(tid(ideUppKontrollerad))+'.</p></section>';
}
function ideNyHtml(){
 const dis=!ideRaderna()||ideUppUpptagen||ideUppOsaker?' disabled':'',skapaDis=ideKanSkriva()?'':' disabled',text=ideUppKalla==='text';
 const falt=(n,l,max=2000)=>'<label>'+l+'<textarea name="'+n+'" minlength="3" maxlength="'+max+'" rows="2" required></textarea></label>';
 return '<details class="ide-ny" data-ide-oppen="ny"'+ideOppen('ny')+'><summary class="primar">Ny idé</summary>'
  +intHtml()+'<h3>Har du redan ett underlag?</h3>'
  +'<ol class="ide-lista-punkt"><li><strong>Välj underlag:</strong> en fil (txt, md, pdf eller docx) eller inklistrad text.</li><li><strong>Ladda upp och analysera.</strong> Zeus läser underlaget och skapar ett idékort.</li><li><strong>Bedömning:</strong> expertgranskningar, Domaren och Styrelsen bedömer idén. Den dyker sedan upp i tratten för ditt beslut.</li></ol>'
  +'<p class="dampad">Underlaget lagras privat. Är molnet stoppat väntar uppdraget i kön och analyseras när molnet är igång igen; molnets läge syns under Zeus · Läge och drift.</p>'
  +'<form class="formular" id="ideLadda" data-ide-form="ladda"><fieldset class="ide-falt"><legend>Underlag</legend><label class="ide-kryss"><input type="radio" name="kallval" value="fil" data-ide-kallval'+(text?'':' checked')+'> Välj fil</label><label class="ide-kryss"><input type="radio" name="kallval" value="text" data-ide-kallval'+(text?' checked':'')+'> Klistra in text</label></fieldset>'
  +'<label'+(text?' hidden':'')+'>Fil (.txt, .md, .pdf eller .docx, högst 10 MB)<input name="fil" type="file" accept=".txt,.md,.pdf,.docx"></label>'
  +'<label'+(text?'':' hidden')+'>Idétext<textarea name="text" rows="7" placeholder="Beskriv din idé och eventuella källor."></textarea></label>'
  +'<label>Anteckning till analysen (valfri, högst 500 tecken)<textarea name="not" maxlength="500" rows="2"></textarea></label>'
  +'<div class="rad"><button type="submit" class="primar"'+dis+'>'+(ideUppUpptagen?'Laddar upp…':'Ladda upp och analysera')+'</button></div></form>'
  +'<details data-ide-oppen="sjalv"'+ideOppen('sjalv')+'><summary>Fyll i själv</summary><form class="formular" id="ideSkapa" data-ide-form="skapa"><label>Titel<input name="titel" minlength="3" maxlength="200" required></label>'
  +falt('problem','Problem')+falt('malgrupp','Målgrupp')+falt('intaktsmodell','Intäktsmodell')
  +'<fieldset class="ide-falt"><legend>Belagd efterfrågan</legend><label>Belägg<input name="belagg" minlength="3" maxlength="2000" required></label><label>Källa<input name="kalla" maxlength="300" required></label><label>Adress (https)<input name="url" type="url" maxlength="2000" required></label>'
  +'<label>Vad visar belägget?<select name="signal" required><option value="">Välj signaltyp</option><option value="kundproblem">Kundproblem: någon beskriver problemet själv</option><option value="betalningsvilja">Betalningsvilja: någon betalar redan eller säger att de skulle göra det</option><option value="teknik">Teknik: ny teknik, stjärnor eller trend</option></select></label></fieldset>'
  +falt('konkurrenter','Konkurrenter')+falt('kostnad','Kostnad')+falt('risker','Risker')+falt('stoppvillkor','Stoppvillkor')
  +'<div class="rad"><button type="submit"'+skapaDis+'>Skicka idékortet till analys</button></div></form></details></details>';
}
function ideListkort(r){
 const p=ideProcess(r),rek=ideRekommendation(r),vald=r.ide_id===ideValdId;
 return '<button type="button" class="ide-listkort'+(vald?' vald':'')+'" data-ide-valj="'+esc(r.ide_id)+'" aria-pressed="'+vald+'"><span class="dampad">'+esc(ideKallaText(r))+'</span><strong>'+esc(r.titel)+'</strong>'+ideChip(p.lage,p.rubrik)+(rek?'<span class="dampad">Rekommendation ('+esc(rek.kalla)+'): '+esc(rek.text)+'</span>':'')+'</button>';
}
function ideKontraktFelHtml(){
 if(!ideKontraktFel.length)return '';
 return '<section class="kort ide-kontrakt-fel" aria-label="Idéer som inte följer kontraktet"><h3>Kunde inte visas som idé</h3><p class="dampad">En rad som bryter mot kontraktet stoppar inte övriga idéer.</p><ul class="ide-lista-punkt">'
  +ideKontraktFel.map(x=>'<li class="ide-felrad" data-ide-kontrakt-fel="'+(x.ide_id?esc(x.ide_id):'')+'" data-ide-kontrakt-falt="'+esc(x.falt)+'"><strong>'+esc(x.titel)+'</strong> · fält <code>'+esc(x.falt)+'</code> följer inte kontraktet</li>').join('')
  +'</ul></section>';
}
function ideTrattHtml(){
 const d=ideData?.rader;
 if(!d||d.fel)return kortFel('Idétratten',d?.fel||'Idéerna kunde inte läsas','ideTratt');
 const v=ideVald(),tom={vantar:'Inga idéer väntar på ditt beslut.',analys:'Inga idéer analyseras just nu.',blockerad:'Inga blockerade analyser.',godkand:'Inga godkända idéer ännu.',avslagen:'Inga avslagna idéer.'};
 const underlag=ideFlik==='analys'?ideAnalyserasUnderlag().map(x=>'<div class="ide-listkort ide-listkort-underlag" data-ide-underlag-vantar="'+esc(x.underlag_id)+'"><span class="dampad">Ditt underlag</span><strong>'+esc(x.filnamn)+'</strong>'+ideChip('kors','Underlag analyseras – idékort skapas')+'<span class="dampad">Kortet dyker upp här när analysen är klar.</span></div>').join(''):'';
 let h=ideKontraktFelHtml();
 h+='<div class="filter" role="tablist" aria-label="Idétratten">'+IDE_FLIKAR.map(([k,l])=>'<button type="button" role="tab" data-ide-flik="'+k+'" aria-selected="'+(k===ideFlik)+'">'+esc(l)+' · <span class="num">'+v.antal(k)+'</span></button>').join('')+'</div>';
 h+='<div class="ide-tratt" id="ideTratt"><div class="ide-lista" role="tabpanel">'+(v.lista.length||underlag?underlag+v.lista.map(ideListkort).join(''):'<p class="tom">'+esc(tom[ideFlik])+'</p>')+'</div>'
  +'<div class="ide-detalj">'+(v.rad?ideKortHtml(v.rad):'<p class="tom">Välj en idé i listan.</p>')+'</div></div>';
 return h;
}
function ideToppHtml(meddelande=ideMeddelande){
 const rader=ideRaderna(),n=rader?rader.filter(x=>x.status==='vantar_godkannande').length:null;
 return '<section class="kort ide-topp"><div class="rad"><span class="chip projekt">Projekt</span><p class="ide-sammanfattning">'+(n===null?'Idéerna kunde inte läsas. Inga beslut kan skickas.':esc(n+(n===1?' idé väntar':' idéer väntar')+' på ditt beslut. Expertgranskningar, Domaren och sist Styrelsen bedömer varje idé.'))+'</p><button type="button" data-ide-uppdatera>Uppdatera</button></div>'
  +'<p role="status" aria-live="polite" id="ideStatus" class="'+(ideOsaker?'ide-fel':'dampad')+'">'+esc(meddelande)+'</p>'
  +(ideLankMeddelande?'<p class="ide-fel" role="alert" id="ideLankStatus" tabindex="-1">'+esc(ideLankMeddelande)+'</p>':'')+ideNyHtml()+'</section>';
}
function ideRita(oppnaBeslut=false,meddelande=ideMeddelande){
 const vy=$('vy');
 ideOppna=new Set([...(vy.querySelectorAll?.('details[data-ide-oppen][open]')||[])].map(d=>d.dataset.ideOppen));
 if(oppnaBeslut){
  ideOppna.add('beslut:'+ideValdId);ideLankMeddelande='';
  ideRullaMal={id:ideValdId,till:Date.now()+IDE_LANK_MS};
  ideAdress('#ideer/'+ideValdId);
 }
 vy.innerHTML=ideToppHtml(meddelande)+ideUnderlagHtml()+ideTrattHtml();
 const f=vy.querySelector?.('[data-ide-form="godkann"]'),r=f&&(ideRaderna()||[]).find(x=>x.ide_id===f.dataset.ideId);
 if(f&&r)ideSummering(f,r);
 // M2: områdesflikar/skal försvinner när vyn ritas om — lägg tillbaka utan att vänta på nästa navigering.
 // Återställ läget när skalet läggs tillbaka, om ägaren fortfarande har kvar fokus där vi satte det.
 const nr=++ideRitNr;ideRulla();
 const fokus=document.activeElement;
 if(typeof ofAterlaggOmrade==='function')Promise.resolve().then(()=>ofAterlaggOmrade('ideer')).catch(()=>{}).then(()=>{
  if(nr!==ideRitNr)return;
  if(document.activeElement===fokus)ideRulla();
  ideRullaMal=null;
 });
 else ideRullaMal=null;
}
// Rullar till den valda idéns beslutspanel (eller till meddelandet när idén inte kunde öppnas) och sätter fokus på
// rubriken, så att klicket alltid syns och skärmläsaren läser var ägaren hamnade. Målet gäller en kort stund.
function ideRulla(){
 const m=ideRullaMal;if(!m)return false;
 if(Date.now()>m.till){ideRullaMal=null;return false;}
 const vy=$('vy');let mal=null,rubrik=null;
 if(m.id){
  const kort=[...(vy?.querySelectorAll?.('[data-ide-kort]')||[])].find(k=>k.dataset?.ideKort===m.id);
  mal=kort?.querySelector?.('[data-ide-beslutspanel]')||kort||null;rubrik=mal?.querySelector?.('h3,h2')||null;
 }else mal=rubrik=vy?.querySelector?.('#ideLankStatus')||null;
 if(!mal)return false;
 mal.scrollIntoView?.({block:'start',behavior:'auto'});
 if(rubrik){rubrik.setAttribute?.('tabindex','-1');rubrik.focus?.({preventScroll:true});}
 return true;
}
