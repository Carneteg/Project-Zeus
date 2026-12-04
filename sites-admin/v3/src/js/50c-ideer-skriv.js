// ---------- v3: Idéer → skrivningar ----------
// Varje skrivning gäller en idé eller ett underlag som visas, prövas mot args-kontraktet, kräver confirm()
// och räknas klar först när svaret följer response-kontraktet och gäller samma rad. Ett obekräftat svar
// låser nya försök tills ägaren har uppdaterat och kontrollerat läget; inget skickas om automatiskt.
const ideFalt=(form,n)=>form.querySelector('[name="'+n+'"]');
const ideVarde=(form,n)=>String(ideFalt(form,n)?.value??'').trim();
const ideMandatVal=form=>[...(form.querySelectorAll('[name="mandat"]:checked')||[])].map(n=>n.value);
const ideRad=id=>(ideRaderna()||[]).find(x=>x.ide_id===id)||null;
// Bara idén som visas i kortet kan ändras.
const ideVisad=id=>id&&id===ideValdId?ideRad(id):null;
function ideBudgetVarden(form){return IDE_BUDGET_POSTER.map(([k])=>{const v=ideVarde(form,k);return v===''?NaN:Number(v);});}
function ideSummering(form,row){
 const sum=form.querySelector('[data-ide-summering]');if(!sum)return;
 const b=ideBudgetVarden(form),ok=b.every(v=>Number.isFinite(v)&&v>=0),total=ok?b.reduce((a,c)=>a+c,0):null;
 const mandat=ideMandatVal(form).map(k=>IDE_MANDAT[k]),k=ideKriterier(ideFalt(form,'kriterier')?.value,row.board_utlatande),tot=form.querySelector('[data-ide-total]');
 if(tot)tot.textContent=ok?kr(total):'Fyll i alla fyra posterna (0 går bra)';
 sum.innerHTML='<li><strong>Version:</strong> '+esc(row.board_version??'–')+(ideAgarBeslut(row)?' (ditt beslut utan Styrelsen)':' av Styrelsens utlåtande')+'</li><li><strong>Total budget:</strong> '+(ok?esc(kr(total)):'ej ifylld')+'</li><li><strong>Zeus får:</strong> '+esc(mandat.join(', ')||'inga externa handlingar')+'</li><li><strong>Acceptanskriterier:</strong> '+(k?k.length+' st, sätts automatiskt':'kunde inte sättas')+'</li>';
 const btn=form.querySelector('[data-ide-godkann-knapp]');
 if(btn)btn.textContent=(ok?'Bygg '+row.titel+' för högst '+kr(total):'Godkänn version '+(row.board_version??'–'))+(form.dataset.mot==='1'?' (mot rekommendationen)':'');
}
const ideSparr=e=>String(e?.message||'').includes('zeus_spärr:');
const IDE_OBEKRAFTAT='Svaret kunde inte bekräftas. Åtgärden kan ha genomförts. Uppdatera idélistan och kontrollera status före ett nytt försök. Automatisk omsändning är avstängd.';
// Gemensam väg för idéns RPC:er. Returnerar svaret när det är bekräftat, annars null.
async function ideSkriv({rpc,args,argsSchema,svarSchema,fraga,kontroll,klart}){
 if(!ideKanSkriva()||!schemaCheck(argsSchema,args))return null;
 if(!confirm(fraga))return null;
 ideUpptagen=true;ideMeddelande='Skickar…';ideRita();
 try{
  const r=await sb.rpc(rpc,args);
  if(ideSparr(r.error)){ideMeddelande=ideSparrText(r.error.message);if(ideMeddelande.includes('senaste utlåtande'))setTimeout(()=>vyIdeer(),0);return null;}
  if(r.error||!schemaCheck(svarSchema,r.data)||!kontroll(r.data))throw new Error('obekräftat');
  ideMeddelande=klart;ideRedigerar=false;ideKriterieUtkast=null;return r;
 }catch{ideOsaker=true;ideMeddelande=IDE_OBEKRAFTAT;return null;}
 finally{ideUpptagen=false;}
}
async function ideEfter(r,beslutFor=null){if(r)await vyIdeer(beslutFor);else ideRita();return !!r;}
// ---- knappar på kortet: avslå, radera, kör Styrelsen igen ----
async function ideAtgard(atgard,id){
 const row=ideVisad(id);if(!row||!ideKanSkriva())return false;
 if(atgard==='avsla'){
  if(!['analys','vantar_godkannande'].includes(row.status))return false;
  const r=await ideSkriv({rpc:'zeus_ide_besluta',args:{p_ide:row.ide_id,p_beslut:'avslagen',p_kommentar:null},argsSchema:IDE_V3.beslutaArgs,svarSchema:IDE_V3.beslutaSvar,
   fraga:'Avslå '+row.titel+'? Idén flyttas till Avslagna. Där kan du återuppta den i Arkiv eller radera den.',kontroll:d=>d.ide_id===row.ide_id&&d.status==='avslagen',klart:'Idén är avslagen och visas under Avslagna.'});
  if(r)ideValdId=null;return ideEfter(r);
 }
 if(atgard==='radera'){
  if(row.status!=='avslagen')return false;
  const r=await ideSkriv({rpc:'zeus_ide_radera',args:{p_ide:row.ide_id},argsSchema:IDE_V3.raderaArgs,svarSchema:IDE_V3.raderaSvar,
   fraga:'Radera '+row.titel+' permanent?\nIdén, Styrelsens utlåtanden och det uppladdade underlaget tas bort och kan inte återställas. Kostnaderna för analysen finns kvar i kostnadsuppföljningen.',kontroll:d=>d.ide_id===row.ide_id&&d.raderad===true,klart:'Idén är raderad.'});
  if(r&&r.data.filer.length){try{const rm=await sb.storage.from(IDE_UPP_HINK).remove(r.data.filer);if(rm.error)throw new Error();}catch{ideMeddelande+=' Filen kunde inte tas bort ur lagringen; den ligger kvar privat.';}}
  if(r)ideValdId=null;return ideEfter(r);
 }
 if(atgard==='styrelsen-igen'){
  const p=ideProcess(row);
  if(row.status!=='analys'||p.lage!=='blockerad'||p.roll!=='board'||!row.board_uppdrag_i_felko||row.board_uppdrag_status!=='failed'||!row.board_uppdrag_id)return false;
  const r=await ideSkriv({rpc:'zeus_felko_atgard',args:{p_task_id:row.board_uppdrag_id,p_atgard:'kor_igen'},argsSchema:DRIFT_V3.felkoArgs,svarSchema:DRIFT_V3.felkoSvar,
   fraga:'Kör Styrelsen igen för '+row.titel+'?\nEtt nytt modellanrop debiteras.',kontroll:d=>d==='kor_igen',klart:'Styrelsen körs igen. Idén går till Väntar på dig när utlåtandet är klart.'});
  return ideEfter(r);
 }
 return false;
}
// ---- formulär på kortet: godkänn, mer research, gå vidare utan Styrelsen, kostnadstak ----
async function ideGodkann(form){
 const row=ideVisad(form.dataset.ideId),fel=t=>{const p=form.querySelector('[data-ide-falt-fel]');if(p)p.textContent=t;ideMeddelande=t;return false;};
 if(!row||!ideKanBesluta(row))return false;
 if(form.dataset.boardSha!==row.board_sha)return fel('Utlåtandet har ändrats. Uppdatera och läs den nya versionen.');
 const b=ideBudgetVarden(form),mandat=ideMandatVal(form),kriterier=ideKriterier(ideFalt(form,'kriterier')?.value,row.board_utlatande),designref=ideVarde(form,'designref')||null,mots=ideFalt(form,'motsagelse');
 if(mots&&!mots.checked)return fel('Utlåtandet anger olika totalbelopp. Bekräfta under Budget att dina belopp är ditt entydiga beslut innan du godkänner.');
 if(b.some(v=>!Number.isFinite(v)||v<0||v>99999999.99||Math.abs(v*100-Math.round(v*100))>0.00001)||mandat.includes('annonser')&&b[2]<=0||mandat.includes('utskick')&&b[3]<=0)return fel('Ange alla fyra budgetbelopp (0 går bra), högst två decimaler. Annonser och kalla utskick kräver en egen budget större än 0.');
 if(!kriterier||designref!==null&&(!/^https:\/\/\S+$/.test(designref)||designref.length>2000))return fel('Ange 3–5 olika produktprov om Styrelsens förslag behöver kompletteras. Designreferensen är valfri och ska vara en https-länk.');
 const args={p_ide:row.ide_id,p_board_sha:row.board_sha,p_budget_bygge_sek:b[0],p_budget_verktyg_sek:b[1],p_budget_annonser_sek:b[2],p_budget_utskick_sek:b[3],p_mandat:mandat,p_acceptanskriterier:kriterier,p_designreferens:designref,p_kommentar:ideVarde(form,'kommentar')||null};
 const total=b.reduce((a,c)=>a+c,0);
 const fraga=(IDE_MOT.includes(row.board_kod)&&!ideAgarBeslut(row)?'Styrelsen rekommenderar '+row.board_kod+'. Du godkänner ändå.\n\n':'')+'Bygg '+row.titel+' för högst '+kr(total)+'?\nDitt ja gäller också baslinjen (Proceed), avsikten och byggplanen så länge planen ryms i budgeten. Mer pengar, en annan målgrupp eller större omfattning frågas igen.\nTotal budget: '+kr(total)+'\nMandatet låses vid godkännandet; nya handlingar läggs till som mandattillägg och mer pengar som budgethöjning.\nBygge: '+kr(b[0])+'\nVerktyg: '+kr(b[1])+'\nAnnonser: '+kr(b[2])+'\nUtskick: '+kr(b[3])
  +'\nMandat: '+(mandat.map(x=>IDE_MANDAT[x]).join(', ')||'inga externa handlingar')+'\nAcceptanskriterier (låses):\n'+kriterier.map((k,n)=>(n+1)+'. '+k).join('\n')+(designref?'\nDesignreferens: '+designref:'')+'\nVersion '+row.board_version+' · '+row.board_sha;
 const r=await ideSkriv({rpc:'zeus_ide_godkann_kriterier',args,argsSchema:IDE_V3.godkannArgs,svarSchema:IDE_V3.godkannSvar,fraga,
  kontroll:d=>d.ide_id===row.ide_id&&d.status==='godkand'&&Math.abs(d.budget_sek-total)<=0.001&&JSON.stringify([...d.mandat].sort())===JSON.stringify([...mandat].sort()),
  klart:'Godkännandet är sparat för exakt denna version, budget och mandat.'});
 if(r)ideValdId=null;return ideEfter(r);
}
async function ideResearch(form){
 const row=ideVisad(form.dataset.ideId),fraga=ideVarde(form,'fraga');
 if(!row||!ideKanForska(row))return false;
 if(fraga.length<10||fraga.length>1000){ideMeddelande='Skriv en fråga på 10–1 000 tecken.';ideRita();return false;}
 const r=await ideSkriv({rpc:'zeus_ide_besluta',args:{p_ide:row.ide_id,p_beslut:'mer_research',p_kommentar:fraga},argsSchema:IDE_V3.beslutaArgs,svarSchema:IDE_V3.beslutaSvar,
  fraga:'Starta en ny analysrond för '+row.titel+'?\nExpertgranskningarna, Domaren och Styrelsen utreder din fråga. Nya modellanrop debiteras inom idéns tak.',kontroll:d=>d.ide_id===row.ide_id&&d.status==='analys',klart:'En ny analysrond har startats med din fråga.'});
 return ideEfter(r);
}
async function ideOverstyr(form){
 const vy=vyNummer,row=ideVisad(form.dataset.ideId),m=ideVarde(form,'motivering');
 if(!row||row.status!=='analys')return false;
 const p=ideProcess(row);if(p.lage!=='blockerad'||p.roll!=='board'||!row.domare_utlatande)return false;
 if(m.length<20||m.length>2000){ideMeddelande='Skriv en motivering på 20–2 000 tecken.';ideRita();return false;}
 const r=await ideSkriv({rpc:'zeus_ide_board_overstyr',args:{p_ide:row.ide_id,p_motivering:m},argsSchema:IDE_V3.overstyrArgs,svarSchema:IDE_V3.overstyrSvar,
  fraga:'Gå vidare med '+row.titel+' utan Styrelsens utlåtande?\nDin motivering sparas som beslutet. Du godkänner sedan budget och acceptanskriterier som vanligt.',kontroll:d=>d.ide_id===row.ide_id&&d.status==='vantar_godkannande',klart:''});
 if(vy!==vyNummer||row.ide_id!==ideValdId)return !!r;
 return ideEfter(r,row.ide_id);
}
async function ideTak(form){
 const row=ideVisad(form.dataset.ideId);
 if(!row||!['analys','vantar_godkannande'].includes(row.status))return false;
 const args={p_ide:row.ide_id,p_tak_sek:Number(ideVarde(form,'tak')),p_motivering:ideVarde(form,'motivering')};
 if(ideVarde(form,'tak')===''||!Number.isFinite(args.p_tak_sek)||!schemaCheck(IDE_V3.takArgs,args)){ideMeddelande='Ange ett tak på 0–500 kr och en motivering (minst tre tecken).';ideRita();return false;}
 const r=await ideSkriv({rpc:'zeus_ide_satt_tak',args,argsSchema:IDE_V3.takArgs,svarSchema:IDE_V3.takSvar,
  fraga:'Sätt taket för '+row.titel+' till '+args.p_tak_sek+' kr per rond?\nDet gäller direkt och sparas med din motivering.',kontroll:d=>d.ide_id===row.ide_id&&Number(d.tak_sek)===args.p_tak_sek,klart:'Taket för idén är nu '+kr(args.p_tak_sek)+' per rond.'});
 return ideEfter(r);
}
async function ideRitaOmKarta(typ,id){
 const row=ideRad(ideValdId);if(!row)return false;
 const ide=typ==='ide';
 if(ide?row.ide_id!==id||row.status!=='vantar_godkannande':row.status!=='godkand'||row.project_id!==id)return false;
 const r=await ideSkriv(ide
  ?{rpc:'zeus_systemkarta_rita_om_ide',args:{p_ide:id},argsSchema:IDE_V3.ritaIdeArgs,svarSchema:IDE_V3.ritaIdeSvar,fraga:'Rita om systemkartan?\nZeus jämför idén med det som finns just nu. Ett modellanrop debiteras.',kontroll:d=>d.ide_id===id,klart:'Zeus ritar om systemkartan. Den visas här när den är klar.'}
  :{rpc:'zeus_systemkarta_rita_om',args:{p_projekt:id},argsSchema:IDE_V3.ritaArgs,svarSchema:IDE_V3.ritaSvar,fraga:'Rita om systemkartan?\nZeus jämför projektet med det som finns just nu. Ett modellanrop debiteras.',kontroll:d=>d.project_id===id,klart:'Zeus ritar om systemkartan. Den visas här när den är klar.'});
 return ideEfter(r);
}
// ---- Fyll i själv (zeus_ide_skapa) ----
const IDE_KORTFALT=['problem','malgrupp','konkurrenter','intaktsmodell','kostnad','risker','stoppvillkor'];
function ideSkapaArgs(form){
 const kort={};for(const k of IDE_KORTFALT)kort[k]=ideVarde(form,k);
 kort.efterfragan=[{belagg:ideVarde(form,'belagg'),kalla:ideVarde(form,'kalla'),url:ideVarde(form,'url'),signal:ideVarde(form,'signal')}];
 return {p_titel:ideVarde(form,'titel'),p_kort:kort,p_bevakning_task:null};
}
async function ideSkapa(form){
 if(!ideKanSkriva())return false;
 const args=ideSkapaArgs(form);
 if(!schemaCheck(IDE_V3.skapaArgs,args)||JSON.stringify(args.p_kort).length>20000||args.p_kort.efterfragan.some(x=>!safeUrl(x.url))){ideMeddelande='Fyll i hela idékortet och minst en källa: https-adress, källans namn, belägg (minst tre tecken) och vad belägget visar.';ideRita();return false;}
 const r=await ideSkriv({rpc:'zeus_ide_skapa',args,argsSchema:IDE_V3.skapaArgs,svarSchema:IDE_V3.skapaSvar,
  fraga:'Skicka '+args.p_titel+' till analys?\nAlla aktiva expertgranskningar, Domaren och Styrelsen bedömer idén. Modellanropen debiteras inom idéns tak.',kontroll:d=>d.status==='analys',klart:'Idén är mottagen och analyseras av alla aktiva expertgranskningar, Domaren och Styrelsen.'});
 if(r){form.reset?.();ideOppna.delete('sjalv');}
 return ideEfter(r);
}
// ---- uppladdning till lagringen zeus-ideunderlag och analysuppdraget (110) ----
// Laddar upp privat och skapar analysuppdraget. Sant bara när databasen bekräftat underlaget.
async function ideUppSkicka(fil,filnamn,not,fraga){
 if(ideUppUpptagen||ideUppOsaker||!ideRaderna())return false;
 const ext=filnamn.split('.').pop(),sokvag=crypto.randomUUID()+'/'+filnamn,args={p_sokvag:sokvag,p_anteckning:not||null};
 if(!Object.hasOwn(IDE_UPP_TYPER,ext)||!schemaCheck(IDE_V3.skickaArgs,args)){ideUppMeddelande='Filnamnet eller anteckningen följer inte kontraktet. Inget laddades upp.';ideRita();return false;}
 if(!confirm(fraga))return false;
 ideUppUpptagen=true;ideUppMeddelande='Laddar upp privat…';ideRita();
 try{
  const up=await sb.storage.from(IDE_UPP_HINK).upload(sokvag,fil,{contentType:IDE_UPP_TYPER[ext],upsert:false});
  if(up.error){ideUppMeddelande='Uppladdningen nekades: '+String(up.error.message||'okänt fel').slice(0,300);return false;}
  const sent=await sb.rpc('zeus_ide_underlag_skicka',args);
  if(ideSparr(sent.error)){
   // Nekat uppdrag: inget underlag pekar ut filen, så den tas bort igen (ägarens raderingspolicy, 122).
   const orsak=ideSparrText(sent.error.message);let bort=false;
   try{const rm=await sb.storage.from(IDE_UPP_HINK).remove([sokvag]);bort=!rm.error;}catch{}
   ideKompFel='Nekades: '+orsak;
   ideUppMeddelande='Uppdraget nekades: '+orsak+(bort?' Den uppladdade filen togs bort igen.':' Den uppladdade filen kunde inte tas bort. Sökväg: '+sokvag)+' Ingen automatisk omsändning.';return false;}
  if(sent.error||!schemaCheck(IDE_V3.skickaSvar,sent.data))throw new Error('obekräftat');
  if(sent.data.aterbrukad===true){
   // 388: samma innehåll eller samma begärande-ID var redan lämnat; databasen gav samma underlag tillbaka. Den nya filen
   // pekas inte ut och tas bort, men bara när den inte är underlagets egen fil (samma sokvag vid en omsändning).
   const egen=sent.data.sokvag===sokvag;let bort=egen;
   if(!egen){try{const rm=await sb.storage.from(IDE_UPP_HINK).remove([sokvag]);bort=!rm.error;}catch{}}
   ideKompFel='';ideUppMeddelande='Samma underlag var redan lämnat. Inget nytt uppdrag skapades; följ det under Dina underlag.'+(bort?'':' Den nya kopian kunde inte tas bort. Sökväg: '+sokvag);return true;}
  ideKompFel='';ideUppMeddelande='Underlaget är mottaget. Zeus hämtar det från kön, analyserar och skapar ett idékort. Följ varje steg under Dina underlag.';return true;
 }catch{ideUppOsaker=true;ideUppMeddelande='Svaret kunde inte bekräftas. Filen kan vara uppladdad och uppdraget kan ha skapats. Uppdatera status innan ett nytt försök. Ingen automatisk omsändning. Sökväg: '+sokvag;return false;}
 finally{ideUppUpptagen=false;}
}
async function ideLadda(form){
 if(ideUppUpptagen||ideUppOsaker||!ideRaderna())return false;
 const not=ideVarde(form,'not'),meddela=t=>{ideUppMeddelande=t;ideRita();return false;};
 if(not.length>500)return meddela('Anteckningen får vara högst 500 tecken.');
 let fil,filnamn;
 if(ideUppKalla==='text'){const t=ideVarde(form,'text');if(!t)return meddela('Klistra in text först.');fil=new Blob([t],{type:IDE_UPP_TYPER.txt});filnamn='egen_ide.txt';}
 else{fil=ideFalt(form,'fil')?.files?.[0];filnamn=fil&&ideUppFilnamn(fil.name);if(!filnamn)return meddela('Välj en .txt-, .md-, .pdf- eller .docx-fil.');}
 if(fil.size<1||fil.size>IDE_UPP_MAX)return meddela('Underlaget måste vara mellan 1 byte och 10 MB.');
 const ok=await ideUppSkicka(fil,filnamn,not,'Ladda upp '+(ideUppKalla==='text'?'den inklistrade texten':filnamn)+' och starta analysen?\nUnderlaget lagras privat. Zeus läser det och skapar ett idékort; analysen är ett debiterat modellanrop.');
 if(ok){form.reset?.();ideUppKalla='fil';await vyIdeer();}else ideRita();
 return ok;
}
// ---- komplettera, kör ändå ----
const ideUnderlagRad2=id=>(ideUnderlagen()||[]).find(r=>r.underlag_id===id)||null;
function ideKompOppna(id){
 const x=ideUnderlagRad2(id);if(!x||x.lage!=='ofullstandigt'||ideKompAv(x))return false;
 ideKomp=id;ideKompFel='';ideKompText=ideKompMall(x);ideKompLage='val';ideKompNot='';ideKompVal={};ideRita();return true;
}
function ideKompStang(){ideKomp=null;ideKompFel='';ideKompText='';ideKompNot='';ideKompLage='val';ideKompVal={};}
async function ideKomplettera(form){
 const x=ideUnderlagRad2(form.dataset.underlag);if(!x||x.underlag_id!==ideKomp||ideUppUpptagen||ideUppOsaker)return false;
 const markering='[KOMPLETTERAR:'+x.underlag_id+']',meddela=t=>{ideUppMeddelande=t;ideKompFel=t;ideRita();return false;};
 let fil,namn,not=markering;
 if(ideKompLage==='fil'){
  const vald=ideFalt(form,'fil')?.files?.[0],fn=vald&&ideUppFilnamn(vald.name),egen=ideKompNot.trim();
  if(!fn)return meddela('Välj en .txt-, .md-, .pdf- eller .docx-fil.');
  if(vald.size<1||vald.size>IDE_UPP_MAX)return meddela('Filen måste vara mellan 1 byte och 10 MB.');
  if(egen.length>IDE_KOMP_NOT_MAX)return meddela('Anteckningen får vara högst '+IDE_KOMP_NOT_MAX+' tecken.');
  fil=vald;namn=ideKompNamn(x,fn.split('.').pop());not=markering+(egen?' '+egen:'');
 }else if(ideKompLage==='val'){
  const r=ideValText(x,ideKompVal);
  if(r.saknar.length)return meddela('Välj ett svar för '+r.saknar.map(f=>IDE_FALT_KORT[f]||f).join(', ')+'.');
  fil=new Blob([r.text],{type:IDE_UPP_TYPER.md});namn=ideKompNamn(x);not=markering+(r.korAnda?' [KOR_ANDA]':'');
 }else{
  const text=ideKompText.trim(),svar=text.split('\n').filter(l=>!l.startsWith('## ')).join('').replace(/\s/g,'');
  if(svar.length<20)return meddela('Skriv svaren under rubrikerna innan du skickar.');
  fil=new Blob([text],{type:IDE_UPP_TYPER.md});namn=ideKompNamn(x);
  if(fil.size>IDE_UPP_MAX)return meddela('Kompletteringen är för lång.');
 }
 const ok=await ideUppSkicka(fil,namn,not,'Skicka kompletteringen till '+x.filnamn+'?\nZeus läser originalet och kompletteringen som ett underlag och gör om analysen. Det är ett nytt debiterat modellanrop.');
 if(ok){ideKompStang();await vyIdeer();}else ideRita();
 return ok;
}
async function ideKorAnda(id){
 const x=ideUnderlagRad2(id);if(!x||x.lage!=='ofullstandigt'||ideKompAv(x)||ideUppUpptagen||ideUppOsaker)return false;
 const r=ideValText(x,{},true);
 const ok=await ideUppSkicka(new Blob([r.text],{type:IDE_UPP_TYPER.md}),ideKompNamn(x),'[KOMPLETTERAR:'+x.underlag_id+'] [KOR_ANDA]',
  'Kör ändå med '+x.filnamn+'?\n\nZeus skapar idékortet med luckorna märkta'+(x.saknas?.length?' ('+x.saknas.map(f=>IDE_FALT_KORT[f]||f).join(', ')+')':'')+'. Zeus förslag används som antaganden; resten står som okänt. Styrelsen ser luckorna. Det är ett nytt debiterat modellanrop.');
 if(ok)await vyIdeer();else ideRita();
 return ok;
}
// ---- analysera igen och höj budget (samma uppdrag och samma lagrade fil via felkön) ----
async function ideOmkor(taskId,hojTill=0){
 const x=(ideUnderlagen()||[]).find(r=>r.taskId===taskId),args={p_task_id:taskId,p_atgard:'kor_igen'};
 if(!x||ideOmUpptagen||ideOmOsaker||!schemaCheck(DRIFT_V3.felkoArgs,args))return false;
 if(hojTill&&(x.failureKind!=='budget'||!(x.budgetSek<hojTill)))return false;
 if(!hojTill&&x.failureKind==='budget')return false;
 if(!confirm(hojTill?'Höj budgeten för '+x.filnamn+' från '+x.budgetSek+' till '+hojTill+' kr och analysera igen?\n\nDet som redan förbrukats räknas in; omförsöket kan kosta upp till mellanskillnaden. Bara det här uppdraget påverkas.':'Analysera '+x.filnamn+' igen?\n\nSamma lagrade fil analyseras igen i molnet. Det är ett nytt debiterat modellanrop inom uppdragets budget.'))return false;
 ideOmUpptagen=true;ideUppMeddelande=hojTill?'Höjer budgeten…':'Köar analysen igen…';ideRita();
 let ok=false;
 try{
  if(hojTill){
   const hb=await sb.from('agent_tasks').update({budget_sek:hojTill}).eq('id',taskId).eq('status','failed').select('id,budget_sek');
   if(ideSparr(hb.error)){ideUppMeddelande='Budgeten nekades: '+ideSparrText(hb.error.message);return false;}
   if(hb.error||!Array.isArray(hb.data)||hb.data.length!==1||Number(hb.data[0].budget_sek)!==hojTill)throw new Error('obekräftat');
  }
  const {data,error}=await sb.rpc('zeus_felko_atgard',args);
  if(ideSparr(error)){ideUppMeddelande='Nekades: '+ideSparrText(error.message);return false;}
  if(error||!schemaCheck(DRIFT_V3.felkoSvar,data)||data!=='kor_igen')throw new Error('obekräftat');
  ideUppMeddelande='Analysen är köad igen. Följ statusen nedan.';ok=true;return true;
 }catch{ideOmOsaker=true;ideUppMeddelande='Svaret kunde inte bekräftas. Analysen kan redan vara köad. Uppdatera status innan ett nytt försök.';return false;}
 finally{ideOmUpptagen=false;if(ok)await vyIdeer();else ideRita();}
}
// ---- val i tratten ----
function ideFragaByt(text){if(!ideRedigerar)return true;if(!confirm(text))return false;ideRedigerar=false;ideKriterieUtkast=null;return true;}
// Adressen följer valet på Idéer-sidan, så att en omladdning öppnar den idé som visas och inte en gammal länk.
// replaceState ger varken hashchange eller ny ruttning. Rör aldrig adressen på en annan sida.
function ideAdress(hash){try{if(typeof history!=='undefined'&&/^#ideer(\/|$)/.test(location.hash)&&location.hash!==hash)history.replaceState?.(null,'',hash);}catch{}}
async function ideValj(id){
 if(ideUpptagen||id===ideValdId||!ideRad(id)||!ideFragaByt('Byt idé och kasta osparade beslutsfält?'))return;
 ideLankMeddelande='';ideValdId=id;ideFlik=ideFlikFor(ideRad(id));ideFlikVald=true;ideAdress('#ideer/'+id);await ideVisa();
}
// Länken Öppna idén i ett beslutskort (41-beslut.js) och adressen #ideer/<ide_id> (10-rutter.js). Väljer idén i rätt
// flik, rullar till beslutspanelen och sätter fokus på dess rubrik. Samma skydd som ett val i listan: inget byte
// medan en skrivning pågår (ideUpptagen), och frågan om osparade beslutsfält ställs först. Finns idén inte i listan
// läses listan om en gång; finns den inte då heller visas ett meddelande, så att klicket aldrig är utan verkan.
const IDE_LANK_MS=15000;
function ideLankVisa(id,text){
 ideLankMeddelande=text;ideRullaMal={id,till:Date.now()+IDE_LANK_MS};
 ideRita();
 return !text;
}
async function ideOppnaLank(id){
 id=String(id||'');
 // En tom adress (#ideer/) är vanliga Idéer: ingen idé att öppna och inget meddelande.
 if(!id)return true;
 const giltig=IDE_UUID.test(id),mal=()=>({id,till:Date.now()+IDE_LANK_MS});
 // Pågår en skrivning ändras inget val; vyn rullar till idén bara om det är den som redan visas.
 if(ideUpptagen){const samma=giltig&&ideValdId===id;return ideLankVisa(samma?id:null,samma?'':'En åtgärd pågår. Vänta tills den är klar och tryck sedan Öppna idén igen.');}
 const adress=()=>{try{if(typeof history!=='undefined'&&location.hash!=='#ideer/'+id)history.replaceState?.(null,'','#ideer/'+id);}catch{}};
 const vald=giltig&&id===ideValdId?ideRad(id):null;
 if(vald&&ideFlik===ideFlikFor(vald)){
  // Idén visas redan: ingen omritning, så osparade beslutsfält står kvar. Bara rullning och fokus.
  ideRullaMal=mal();
  if(ideLankMeddelande&&!ideRedigerar){ideLankMeddelande='';ideRita();}else{ideRulla();ideRullaMal=null;}
  adress();return true;
 }
 if(!ideFragaByt('Byt idé och kasta osparade beslutsfält?'))return false;
 if(!giltig)return ideLankVisa(null,'Länken pekar inte på en idé. Välj idén i listan nedan.');
 if(!ideRad(id)){
  // Kortet i rutan kan vara nyare än idélistan: läs om den en gång innan idén sägs saknas.
  await vyIdeer();
  if(ideUpptagen)return false;
 }
 const r=ideRad(id);
 if(!r){
  if(!ideRaderna())return ideLankVisa(null,'Idéerna kunde inte läsas, så idén kan inte öppnas. Tryck Uppdatera och försök igen.');
  if(ideKontraktFel.some(x=>x.ide_id===id))return ideLankVisa(null,'Idén kan inte visas: raden följer inte kontraktet. Den står under "Kunde inte visas som idé" nedan.');
  return ideLankVisa(null,'Idén finns inte i idélistan. Den kan vara raderad eller redan avgjord. Tryck Uppdatera för att läsa listan på nytt.');
 }
 ideLankMeddelande='';ideValdId=id;ideFlik=ideFlikFor(r);ideFlikVald=true;ideRullaMal=mal();
 // Adressen pekar på idén också efter ett klick på Idéer-sidan (replaceState ger ingen hashchange och ingen omläsning).
 adress();
 await ideVisa();
 return true;
}
async function ideByFlik(k){
 if(ideUpptagen||!IDE_FLIKAR.some(([f])=>f===k)||!ideFragaByt('Byt flik och kasta osparade beslutsfält?'))return;
 ideLankMeddelande='';ideFlik=k;ideFlikVald=true;ideValdId=null;ideAdress('#ideer');await ideVisa();
}
async function ideUppdatera(){
 if(ideUpptagen)return;
 if(ideRedigerar&&!confirm('Uppdatera listan och kasta osparade beslutsfält?'))return;
 ideRedigerar=false;ideKriterieUtkast=null;await vyIdeer();
 if((ideOsaker||ideUppOsaker||ideOmOsaker)&&ideRaderna()&&confirm('Listan är nu hämtad. Har du kontrollerat om den tidigare åtgärden redan genomförts? Gör inget nytt försök om statusen fortfarande är oklar.')){ideOsaker=ideUppOsaker=ideOmOsaker=false;ideMeddelande='';ideRita();}
}
async function ideFormular(form){
 const typ=form.dataset.ideForm;
 if(typ==='godkann')return ideGodkann(form);
 if(typ==='research')return ideResearch(form);
 if(typ==='overstyr')return ideOverstyr(form);
 if(typ==='tak')return ideTak(form);
 if(typ==='skapa')return ideSkapa(form);
 if(typ==='ladda')return ideLadda(form);
 if(typ==='komplettera')return ideKomplettera(form);
 return false;
}
document.addEventListener('submit',e=>{const f=e.target?.closest?.('[data-ide-form]');if(!f)return;e.preventDefault();ideFormular(f);});
document.addEventListener('click',e=>{
 const t=e.target?.closest?.('[data-ide-atgard],[data-ide-valj],[data-ide-flik],[data-ide-uppdatera],[data-ide-visa],[data-ide-oppna],[data-ide-komp],[data-ide-komp-avbryt],[data-ide-kor-anda],[data-ide-omkor],[data-ide-hoj],[data-ide-karta-ide],[data-ide-karta-projekt]');
 if(!t)return;const d=t.dataset;
 if(d.ideAtgard)ideAtgard(d.ideAtgard,d.ideId);
 // Öppna idén: på Idéer-sidan öppnas idén på plats (adressen ändras inte av en länk dit man redan står). På andra
 // sidor, och vid klick som öppnar en ny flik, gäller länkens adress #ideer/<ide_id>.
 else if(d.ideOppna){if(aktuellRutt?.id!=='ideer'||e.button>0||e.ctrlKey||e.metaKey||e.shiftKey||e.altKey)return;e.preventDefault?.();ideOppnaLank(d.ideOppna);}
 else if(d.ideValj)ideValj(d.ideValj);
 else if(d.ideFlik)ideByFlik(d.ideFlik);
 else if(t.hasAttribute('data-ide-uppdatera'))ideUppdatera();
 else if(d.ideVisa){const r=ideRad(d.ideVisa);if(r)ideValj(d.ideVisa);else{ideUppMeddelande='Idén finns ännu inte i listan. Uppdatera om en stund.';ideRita();}}
 else if(d.ideKomp)ideKompOppna(d.ideKomp);
 else if(t.hasAttribute('data-ide-komp-avbryt')){if((ideKompText.trim()||ideKompNot.trim())&&!confirm('Kasta kompletteringen du skrivit?'))return;ideKompStang();ideRita();}
 else if(d.ideKorAnda)ideKorAnda(d.ideKorAnda);
 else if(d.ideOmkor)ideOmkor(d.ideOmkor);
 else if(d.ideHoj)ideOmkor(d.ideHoj,IDE_BUDGET_HOJD);
 else if(d.ideKartaIde)ideRitaOmKarta('ide',d.ideKartaIde);
 else if(d.ideKartaProjekt)ideRitaOmKarta('projekt',d.ideKartaProjekt);
});
function ideIndata(e){
 const t=e.target;if(!t?.closest)return;
 const g=t.closest('[data-ide-form="godkann"]');
 if(g){
  ideRedigerar=true;
  if(t===ideFalt(g,'kriterier'))ideKriterieUtkast={id:g.dataset.ideId,sha:g.dataset.boardSha,text:t.value};
  const r=ideRad(g.dataset.ideId);if(r)ideSummering(g,r);return;
 }
 if(t.closest('[data-ide-form="research"],[data-ide-form="overstyr"]'))ideRedigerar=true;
 if(t.matches?.('[data-ide-komp-text]'))ideKompText=t.value;
 if(t.matches?.('[data-ide-komp-not]'))ideKompNot=t.value;
 const eg=t.dataset?.ideKompEgen;if(eg)ideKompVal[eg]={...(ideKompVal[eg]||{}),val:'egen',egen:t.value};
}
document.addEventListener('input',ideIndata);
document.addEventListener('change',e=>{
 ideIndata(e);const t=e.target;if(!t?.dataset)return;
 const vf=t.dataset.ideKompVal;
 if(vf!==undefined){ideKompVal[vf]={...(ideKompVal[vf]||{}),val:t.value};if(t.value==='egen'){ideRita();$('vy').querySelector('[data-ide-komp-egen="'+vf+'"]')?.focus();}return;}
 if(t.hasAttribute?.('data-ide-komp-lage')){ideKompLage=['fil','text'].includes(t.value)?t.value:'val';ideRita();return;}
 if(t.hasAttribute?.('data-ide-kallval')){ideUppKalla=t.value==='text'?'text':'fil';const f=t.closest('form');if(f){ideFalt(f,'fil').closest('label').hidden=ideUppKalla==='text';ideFalt(f,'text').closest('label').hidden=ideUppKalla!=='text';}}
});
