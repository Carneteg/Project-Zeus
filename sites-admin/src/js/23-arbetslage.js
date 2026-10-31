// ---------- Arbetsläge ----------
// 147 (Tobias 2026-10-22): vad som görs, vad som väntar på något och vad som är stoppat tills ägaren
// beslutar. Raderna synkas från GitHub-PR:erna och docs/arbetslage.json av synkjobbet; sidan läser bara.
// Saknas tabellen (147 är inte i drift) eller synken visas det, aldrig en tom lista som om inget pågick.
// Steg 2 (2026-10-30): synken körs när CI eller beslutskön blir klar, och beslutskön (183) läses live
// här: en PR med en fråga till Tobias visas som väntar på dig, ett ja som verkställs, och en fråga utan
// PR (t.ex. en migration) står under Stoppat tills du beslutar.
let arbetslageBeslut=null; // sätts av beslutskön (30-beslut): listan, false om läsningen föll, null = inte läst än
const ARBETSLAGE_FILER=[
 {lage:'pagar',rubrik:'Pågår nu',not:'Arbete som rör sig just nu.'},
 {lage:'vantar',rubrik:'Väntar på något',not:'Klart från utförarens sida tills det som står under Väntar på har hänt.'},
 {lage:'stoppad',rubrik:'Stoppat tills du beslutar',not:'Körning och aktivering sker aldrig utan ditt uttryckliga ja.'},
 {lage:'ej_paborjad',rubrik:'Ej påbörjat',not:'Nästa steg i tur och ordning.'},
 {lage:'klar',rubrik:'Klart senaste veckan',not:'Mergat.'}
];
const ARBETSLAGE_ANSVARIG={claude:'Claude',codex:'Codex',tobias:'Du'};
const ARBETSLAGE_CI={gron:'CI grön',rod:'CI röd',kor:'CI körs',okand:'CI okänd'};
const ARBETSLAGE_PR={oppen:'öppen',utkast:'utkast',mergad:'mergad',stangd:'stängd'};
function ensureArbetslageCard(){
 const found=$('arbetslageBody');if(found)return found;
 const anchor=$('attention');if(!anchor||!anchor.parentElement)return null;
 const card=document.createElement('section');card.className='card';card.id='card-arbetslage';
 card.innerHTML='<h2>Arbetsläge</h2><p id="arbetslageSammanfattning" class="muted" aria-live="polite">Hämtar arbetsläget…</p><div id="arbetslageBody"></div>';
 anchor.parentElement.insertBefore(card,anchor.nextSibling);
 return $('arbetslageBody');
}
function arbetslageSammanfattning(rows){
 const n=l=>rows.filter(r=>r.lage===l).length;
 const dig=rows.filter(r=>r.lage!=='klar'&&r.ansvarig==='tobias').length;
 return n('pagar')+' pågår, '+n('vantar')+' väntar och '+n('stoppad')+' är stoppade. '+(dig?dig+(dig===1?' sak väntar':' saker väntar')+' på dig.':'Inget väntar på dig just nu.');
}
// Ren funktion: arbetsläget med beslutskön ovanpå. Läses inte kön blir raderna som synken skrev dem.
function arbetslageMedBeslut(rows,beslut){
 if(!Array.isArray(beslut))return rows;
 const oppna=beslut.filter(b=>b&&(b.status==='vantar'||b.status==='ja'));
 const prFraga=nr=>oppna.find(b=>b.pr_nummer!=null&&Number(b.pr_nummer)===Number(nr));
 const ut=rows.map(r=>{
  const b=r.pr!=null&&r.lage!=='klar'?prFraga(r.pr):null;if(!b)return r;
  return b.status==='vantar'
   ?{...r,lage:'vantar',ansvarig:'tobias',vantar_pa:'Ditt svar i beslutskön, överst under Vad väntar på dig',nasta:'Om du säger ja: '+b.vid_ja,beslut:'vantar'}
   :{...r,lage:'vantar',ansvarig:'claude',vantar_pa:'Inget från dig: ditt ja verkställs',nasta:r.ci==='gron'?'Mergas nu':'Mergas när CI är grön',beslut:'ja'};
 });
 const prs=new Set(rows.filter(r=>r.pr!=null).map(r=>Number(r.pr)));
 oppna.filter(b=>b.status==='vantar'&&!(b.pr_nummer!=null&&prs.has(Number(b.pr_nummer)))).forEach(b=>ut.push({
  nyckel:'beslut-'+b.id,typ:'beslut',lage:'stoppad',sak:b.rubrik,omrade:(typeof BESLUT_TYP==='object'&&BESLUT_TYP[b.typ])||'Beslut',ansvarig:'tobias',
  vantar_pa:'Ditt svar i beslutskön, överst under Vad väntar på dig',nasta:'Om du säger ja: '+b.vid_ja,ordning:-1,beslut:'vantar'}));
 return ut;
}
function arbetslageKort(r){
 const ci=r.ci?'<span class="al-ci al-ci-'+esc(r.ci)+'">'+esc(ARBETSLAGE_CI[r.ci]||r.ci)+'</span>':'';
 const pr=r.pr&&/^https:\/\/github\.com\//.test(r.lank||'')?'<a class="al-pr" href="'+esc(r.lank)+'" target="_blank" rel="noopener noreferrer">#'+esc(r.pr)+(r.pr_lage?' · '+esc(ARBETSLAGE_PR[r.pr_lage]||r.pr_lage):'')+'</a>':'';
 const rad=(etikett,v)=>v?'<div class="al-rad"><b>'+esc(etikett)+'</b><span>'+esc(v)+'</span></div>':'';
 return '<article class="al-kort al-'+esc(r.lage)+'"><div class="al-topp"><span class="al-sak">'+esc(r.sak)+'</span>'+pr+'</div>'+
  '<div class="al-meta">'+(r.omrade?esc(r.omrade)+' · ':'')+'<span class="al-ansvarig'+(r.ansvarig==='tobias'?' al-du':'')+'">'+esc(ARBETSLAGE_ANSVARIG[r.ansvarig]||r.ansvarig)+'</span>'+(ci?' · '+ci:'')+(r.beslut?' · <a class="al-beslut" href="#card-beslut">'+(r.beslut==='vantar'?'Svara i beslutskön':'Ja · verkställs')+'</a>':'')+'</div>'+
  rad('Väntar på',r.vantar_pa)+rad(r.lage==='klar'?'Utfall':'Nästa steg',r.nasta)+'</article>';
}
function renderArbetslage(){
 const el=ensureArbetslageCard();if(!el)return;
 const sum=$('arbetslageSammanfattning');
 const data=typeof thinData==='object'&&thinData?thinData.zeus_arbetslage:null;
 if(!data){sum.textContent='Hämtar arbetsläget…';el.innerHTML='';return;}
 if(data.error){sum.textContent='Arbetsläget kunde inte hämtas. Det kräver migration 147 i bruk och synkjobbet. Okänt betyder inte att inget pågår.';el.innerHTML='';return;}
 const rows=arbetslageMedBeslut([...data.rows],arbetslageBeslut).sort((a,b)=>Number(a.ordning)-Number(b.ordning));
 if(!rows.length){sum.textContent='Synkjobbet har inte skrivit något arbetsläge än.';el.innerHTML='';return;}
 const senast=rows.reduce((m,r)=>String(r.synkad_at||'')>m?String(r.synkad_at):m,'');
 const alder=senast?(Date.now()-new Date(senast).getTime())/36e5:Infinity;
 sum.textContent=arbetslageSammanfattning(rows)+' Synkat '+blockerDate(senast)+'.'+(alder>3?' Synken är äldre än tre timmar; läget kan ha ändrats.':'')+(arbetslageBeslut===null?' Beslutskön är inte läst än.':arbetslageBeslut===false?' Beslutskön kunde inte läsas; frågor till dig kan saknas här.':'');
 el.innerHTML='<div class="al-filer">'+ARBETSLAGE_FILER.map(f=>{const k=rows.filter(r=>r.lage===f.lage);
  return '<section class="al-fil" aria-label="'+esc(f.rubrik)+'"><h3><span class="al-prick al-p-'+esc(f.lage)+'"></span>'+esc(f.rubrik)+' <span class="muted">'+k.length+'</span></h3><p class="muted al-not">'+esc(f.not)+'</p>'+
   (k.length?'<div class="al-kortlista">'+k.map(arbetslageKort).join('')+'</div>':'<p class="muted">Inget här just nu.</p>')+'</section>';}).join('')+'</div>';
}
