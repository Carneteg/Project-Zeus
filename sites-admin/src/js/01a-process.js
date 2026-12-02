// UX-granskningen 2026-10-19 (P0): en gemensam modell för processläge, rekommendation,
// filanalysens utfall och beslutssammanfattningen. Processläge och rekommendation är
// separata fält: STOPPA från Domaren är en rekommendation, inte en stoppad körning.
// Aktivt läge kräver en faktiskt pågående körning; okänt visas som okänt.
const UX_IKON={
 kors:'<path d="M12 4a8 8 0 1 0 8 8" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>',
 koad:'<circle cx="12" cy="12" r="8" fill="none" stroke="currentColor" stroke-width="2"/><path d="M12 8v4l3 2" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>',
 blockerad:'<circle cx="12" cy="12" r="8" fill="none" stroke="currentColor" stroke-width="2"/><path d="M12 7.5v5.5M12 16.2v.3" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>',
 klar:'<circle cx="12" cy="12" r="8" fill="none" stroke="currentColor" stroke-width="2"/><path d="m8.5 12.2 2.4 2.4 4.6-5" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>',
 vantar_dig:'<path d="M12 4 3.5 19h17L12 4Z" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/><path d="M12 10v4M12 16.8v.2" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>',
 okand:'<circle cx="12" cy="12" r="8" fill="none" stroke="currentColor" stroke-width="2"/><path d="M9.8 9.6a2.3 2.3 0 1 1 3.2 2.1c-.7.3-1 .8-1 1.5M12 16.3v.2" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>',
 info:'<circle cx="12" cy="12" r="8" fill="none" stroke="currentColor" stroke-width="2"/><path d="M12 11v5M12 8v.2" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>'
};
function uxIkon(namn){return '<svg class="ux-ikon" viewBox="0 0 24 24" width="16" height="16" aria-hidden="true" focusable="false">'+(UX_IKON[namn]||UX_IKON.info)+'</svg>';}
// lage: kors, koad, blockerad, klar, vantar_dig, okand. Färg kombineras alltid med text och ikon.
function uxChip(lage,text){return '<span class="ux-chip ux-'+esc(lage)+'">'+uxIkon(lage)+'<span>'+esc(text)+'</span></span>';}

const UX_ROLL={expert:'Expertgranskningar',domare:'Domaren',board:'Styrelsen'};
const UX_FAS=[['mottaget','Mottagen'],['experter','Expertgranskningar'],['domaren','Domaren'],['styrelsen','Styrelsen'],['beslut','Ditt beslut']];
const UX_FEL=['failed','cancelled','aborted'],UX_KOR=['claimed','running'];
function uxTid(v){const d=new Date(v);return Number.isNaN(d.getTime())?null:d.toLocaleString('sv-SE',{timeZone:'Europe/Stockholm',dateStyle:'short',timeStyle:'short'});}
function ideaProcess(row){
 if(!row)return {fas:null,lage:'okand',rubrik:'Okänt läge',nasta:''};
 if(row.status==='godkand')return {fas:'godkand',lage:'klar',rubrik:'Godkänd',nasta:row.project_id?'Följ leveransen under Projekt.':'Projektet skapas.'};
 if(row.status==='avslagen')return {fas:'avslagen',lage:'klar',rubrik:'Avslagen',nasta:'Återuppta eller radera idén om du vill.'};
 if(row.status==='vantar_godkannande')return {fas:'beslut',lage:'vantar_dig',rubrik:'Väntar på ditt beslut',nasta:'Läs rekommendationen och godkänn, begär mer research eller avslå.'};
 const t=Array.isArray(row.rond_uppdrag)?row.rond_uppdrag:null;
 const senast=t&&t.length?t.map(x=>x.andrad).filter(Boolean).sort().pop():null;
 if(!t){
  // Utan rondens uppdrag (äldre vy) räcker bara Styrelsens uppdrag som belägg.
  if(UX_FEL.includes(row.board_uppdrag_status))return {fas:'styrelsen',lage:'blockerad',rubrik:'Analysen blockerad',orsak:'Styrelsens uppdrag '+(row.board_uppdrag_status==='failed'?'misslyckades':'avslogs')+(row.board_uppdrag_i_felko?' och har fastnat utan automatiskt omförsök.':'.'),nasta:'Kör Styrelsen igen eller gå vidare utan Styrelsen.',roll:'board',overstyr:false};
  if(UX_KOR.includes(row.board_uppdrag_status))return {fas:'styrelsen',lage:'kors',rubrik:'Styrelsen arbetar',nasta:'Inget att göra nu.'};
  return {fas:null,lage:'okand',rubrik:'Analysläget kunde inte verifieras',nasta:'Uppdatera sidan. Okänt räknas inte som pågående.'};
 }
 const per=r=>t.filter(x=>x.roll===r),klar=x=>x.status==='completed'||x.status==='done_test';
 const exp=per('expert'),expKlara=exp.filter(klar).length,dom=per('domare'),brd=per('board');
 const fasFor=r=>r==='expert'?'experter':r==='domare'?'domaren':'styrelsen';
 // Ägarens överstyrning går bara när databasen tar emot den (122, zeus_ide_board_overstyr): det senaste
 // Board-uppdraget i ronden (rond_uppdrag är sorterad på created_at) har misslyckats och inget uppdrag i ronden är
 // pending, claimed eller running. Då går Board före misslyckade experter (drift 2026-12-02, idé 48d7014a).
 // Ett äldre Board-uppdrag som ersatts av ett nyare blockerar inte ronden.
 const senasteBoard=brd.length?brd[brd.length-1]:null,aktiv=t.some(x=>x.status==='pending'||UX_KOR.includes(x.status));
 // 122:163 kräver Domarens utlåtande i just den här ronden; Domaren skriver det när uppdraget blir completed.
 // row.domare_utlatande kan vara från en äldre rond och räcker inte ensamt.
 const overstyr=!!senasteBoard&&UX_FEL.includes(senasteBoard.status)&&!aktiv&&dom.some(x=>x.status==='completed');
 const fel=overstyr?senasteBoard:t.find(x=>UX_FEL.includes(x.status)&&!(x.roll==='board'&&x!==senasteBoard));
 if(fel){
  const r=fel.roll||'board',namn=UX_ROLL[r]||'Ett uppdrag';
  return {fas:fasFor(r),lage:'blockerad',roll:r,overstyr:r==='board'&&overstyr,senast,rubrik:'Analysen blockerad',
   orsak:namn+(r==='expert'?': en granskning':'')+' '+(fel.status==='failed'?'misslyckades':'avslogs')+(fel.i_felko?' och har fastnat utan automatiskt omförsök.':'.'),
   nasta:r==='board'?(overstyr?'Kör Styrelsen igen eller gå vidare utan Styrelsen.':'Vänta tills rådets pågående uppdrag är klara. Sedan kan du köra Styrelsen igen eller gå vidare utan Styrelsen.'):'Kör om uppdraget under Fastnade uppdrag i Kör, eller avslå idén.'};
 }
 const pagar=t.find(x=>UX_KOR.includes(x.status));
 const nuvarande=exp.some(x=>!klar(x))?'expert':dom.some(x=>!klar(x))||!dom.length?'domare':'board';
 const extra=exp.length?' ('+expKlara+' av '+exp.length+' expertgranskningar klara)':'';
 if(!t.length)return {fas:'mottaget',lage:'koad',senast,rubrik:'Mottagen – analysen har inte startat',nasta:'Analysen startar när molnet tar uppdraget, oftast inom några minuter.'};
 if(pagar)return {fas:fasFor(pagar.roll||nuvarande),lage:'kors',senast,rubrik:(UX_ROLL[pagar.roll]||'Analysen')+(pagar.roll==='expert'?' pågår':' arbetar'),detalj:extra,nasta:'Inget att göra nu.'};
 if(nuvarande==='board'&&brd.length&&brd.every(klar))return {fas:'styrelsen',lage:'koad',senast,rubrik:'Styrelsen är klar – utlåtandet sparas',nasta:'Uppdatera om en stund.'};
 return {fas:fasFor(nuvarande),lage:'koad',senast,rubrik:'I kö – väntar på att molnet startar',detalj:extra,nasta:'Ingen körning pågår just nu. Molnet startar uppdraget vid behov.'};
}
const UX_KOD={'KÖR':'Kör','ÄNDRA':'Ändra','VÄNTA':'Vänta','STOPPA':'Stoppa','OKLAR':'Oklar'};
function ideaRecommendation(row){
 if(row?.board_kod)return {kalla:String(row.board_utlatande||'').startsWith('ÄGARENS BESLUT')?'Ditt beslut':'Styrelsen',kod:row.board_kod,text:UX_KOD[row.board_kod]||row.board_kod};
 if(row?.domare_kod)return {kalla:'Domaren',kod:row.domare_kod,text:UX_KOD[row.domare_kod]||row.domare_kod};
 return null;
}
// Filanalys: att körningen är klar betyder inte att en idé skapades.
function uploadOutcome(x){
 if(x.lage==='ide_skapad')return {lage:'klar',text:'Idékort skapat'};
 if(x.lage==='ofullstandigt')return {lage:'vantar_dig',text:'Analys klar – behöver kompletteras'};
 if(x.lage==='utan_ide')return {lage:'vantar_dig',text:'Analys klar – inget idékort skapades'};
 if(x.lage==='misslyckad'||UX_FEL.includes(x.uppdrag_status))return {lage:'blockerad',text:x.uppdrag_status==='cancelled'||x.uppdrag_status==='aborted'?'Analysen avslogs':'Analysen misslyckades'};
 if(UX_KOR.includes(x.uppdrag_status))return {lage:'kors',text:'Analys pågår'};
 return {lage:'koad',text:'Mottaget – väntar i kö'};
}
// En enda beslutssammanfattning styr navigering, översikt och köer. null = okänt.
function beslutSammanfattning(){
 const ideer=typeof ideaReady!=='undefined'&&ideaReady?ideaRows.filter(x=>x.status==='vantar_godkannande'):null;
 const blockerade=typeof ideaReady!=='undefined'&&ideaReady?ideaRows.filter(x=>x.status==='analys'&&ideaProcess(x).lage==='blockerad'):null;
 const godk=typeof commandApprovalCount==='undefined'?null:commandApprovalCount;
 const projekt=typeof PF!=='undefined'&&Array.isArray(PF.requests)&&PF.loaded===true?PF.requests.filter(r=>r.status==='öppen'||r.status==='frågad').length:null;
 const underlag=typeof ideaUploadCheckedAt!=='undefined'&&ideaUploadCheckedAt?ideaUploadRows.filter(x=>['vantar_dig','blockerad'].includes(uploadOutcome(x).lage)).length:null;
 const poster=[];
 if(ideer&&ideer.length)poster.push({lage:'vantar_dig',antal:ideer.length,text:ideer.length===1?'1 idé väntar på ditt beslut: '+ideer[0].titel:ideer.length+' idéer väntar på ditt beslut',href:'#ideas'});
 if(blockerade&&blockerade.length)poster.push({lage:'blockerad',antal:blockerade.length,text:blockerade.length+(blockerade.length===1?' analys är blockerad':' analyser är blockerade')+' och behöver ditt val',href:'#ideas'});
 if(godk)poster.push({lage:'vantar_dig',antal:godk,text:godk+(godk===1?' uppdrag väntar':' uppdrag väntar')+' på ditt godkännande',href:'#card-approvals'});
 if(projekt)poster.push({lage:'vantar_dig',antal:projekt,text:projekt+(projekt===1?' projektbeslut väntar':' projektbeslut väntar'),href:'#pfQueue'});
 if(underlag)poster.push({lage:'vantar_dig',antal:underlag,text:underlag+(underlag===1?' underlag behöver':' underlag behöver')+' komplettering eller ett nytt försök',href:'#ideas'});
 const okanda=[ideer===null&&'idébeslut',godk===null&&'uppdragsgodkännanden',projekt===null&&'projektbeslut'].filter(Boolean);
 return {poster,total:poster.reduce((s,p)=>s+p.antal,0),ideer:ideer?ideer.length:null,okanda};
}
function renderNastaAtgarder(){
 const host=$('nextActions');if(!host)return;
 const s=beslutSammanfattning();
 let html=s.poster.length?'<ul class="ux-atgarder">'+s.poster.map(p=>'<li><a href="'+esc(p.href)+'">'+uxChip(p.lage,p.lage==='blockerad'?'Blockerat':'Kräver beslut')+'<span class="ux-atgard-text">'+esc(p.text)+'</span><span class="ux-pil" aria-hidden="true">→</span></a></li>').join('')+'</ul>'
  :(s.okanda.length?'':'<p class="ux-lugnt">'+uxIkon('klar')+' Inga beslut väntar just nu. Zeus säger till här när något behöver ditt beslut.</p>');
 if(s.okanda.length)html+='<p class="muted">Kunde inte kontrollera '+esc(s.okanda.join(', '))+'. Okänt räknas inte som att inget väntar.</p>';
 host.innerHTML=html;
 const nav=$('ideaCount');if(nav&&s.ideer!==null){nav.textContent=String(s.ideer);nav.hidden=s.ideer===0;}
}
// Drift: tre separata signaler. Okänt visas som okänt, aldrig som friskt.
function driftSignaler(){
 const run=String(($('overviewRun')||{}).textContent||'');
 const agent=/online/.test(run)?['klar','Köragenten svarar']:/^Molnet (startar|kör)/.test(run)?['klar',run]:/offline|Nödstopp|Ingen/.test(run)?['blockerad',run]:['okand','Köragentens status är okänd'];
 const n=typeof commandActiveTasks==='number'?commandActiveTasks:null;
 const arbete=n===null?['okand','Okänt om arbete pågår']:n>0?['kors',n+' uppdrag körs eller väntar']:['koad','Inget arbete pågår'];
 const del=typeof driftStatusData!=='undefined'&&driftStatusData?driftStatusData.delar.find(r=>r.del==='verifierad_korning'):null;
 const verif=!del?['okand','Verifierat resultat är okänt']:del.lage==='ok'?['klar','Senaste körning verifierad']:['blockerad','Senaste körning ej verifierad ('+(UX_DRIFT_LAGE[del.lage]||del.lage)+')'];
 return [['Köragent',agent],['Arbete',arbete],['Resultat',verif]];
}
const UX_DRIFT_LAGE={konfigurerad:'konfigurerad',inaktuell:'inaktuell',fel:'fel',saknas:'saknas'};
function renderDriftSignaler(){
 const host=$('driftSignaler');if(!host)return;
 host.innerHTML=driftSignaler().map(([rubrik,[lage,text]])=>'<div class="ux-signal"><span class="ux-signal-rubrik">'+esc(rubrik)+'</span>'+uxChip(lage,text)+'</div>').join('');
}
