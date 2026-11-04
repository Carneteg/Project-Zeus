// ---------- v3: Hem ----------
const TRAPPAN=[5000,25000,50000,75000];
async function vyHem(){
 const vy=$('vy');
 // Beställ, vad händer nu, förlopp och tidslogg (58-leverans.js) läses var för sig och visas även om kön inte kan läsas.
 const lev=lasHemLeverans().then(d=>(hemData=d));
 try{
  const [ko,celler,trappa,audit]=await Promise.all([lasBeslutsko(),lasCeller(),lasTrappan(),lasAudit().catch(()=>null),lasPuls()]);
  const d=await lev;
  const proj=celler.filter(c=>c.niva==='projekt'),zeus=celler.find(c=>c.niva==='zeus'),tot=celler.find(c=>c.niva==='totalt');
  const nP=ko.filter(r=>r.niva==='projekt').length,nZ=ko.length-nP;
  const a=$('beslutAntal');if(a){a.hidden=!ko.length;a.textContent=ko.length;}
  pcNotisKo(ko);
  const projKost=proj.reduce((s,c)=>s+Number(c.forbrukat_manad_sek),0),projIntakt=proj.reduce((s,c)=>s+Number(c.intakt_verifierad_sek),0);
  const nasta=trappa&&trappa.next_threshold?Number(trappa.next_threshold):null;
  const andel=nasta?Math.max(0,Math.min(100,Math.round(100*Number(trappa.net_this_month)/nasta))):0;
  let h='';
  h+=ko.length?'<a class="banner" href="#beslut"><span class="antal-stort">'+ko.length+'</span><span class="text"><b>'+'beslut väntar'+' på dig</b><br><span class="dampad">'+nP+' från projekten · '+nZ+' från Zeus</span></span><span class="lank">Öppna beslutskön →</span></a>'
   :'<div class="tom">Inget väntar på dig just nu.</div>';
  const roda=(audit||[]).filter(a=>a.niva==='zeus'&&a.lage==='fel');
  if(roda.length)h+='<a class="banner" href="#zeus/roadmap" style="background:var(--fel-bg)"><span class="antal-stort" style="color:var(--fel)">'+roda.length+'</span><span class="text"><b>'+(roda.length===1?'kontroll är röd':'kontroller är röda')+' i Zeus</b><br><span class="dampad">'+esc(roda.map(a=>a.rubrik).join(', '))+'</span></span><span class="lank" style="color:var(--fel)">Öppna audit →</span></a>';
  h+=ritaHanderNu(d);
  h+='<section class="rutnat" aria-label="Läget i månaden">';
  h+='<div class="siffra"><div class="etikett">Netto i månaden, projekt</div><div class="varde">'+kr(projIntakt-projKost)+'</div><div class="under">Intäkt '+kr(projIntakt)+' · kostnad '+kr(projKost)+' · <a href="#ekonomi">per cell</a></div></div>';
  h+='<div class="siffra"><div class="etikett">Nästa milstolpe</div><div class="varde" style="font-family:var(--font);font-size:20px;font-weight:600">'+(nasta?krHel(nasta)+' i månaden':'Första kronan')+'</div><div class="stapel projekt" role="img" aria-label="'+andel+' procent av milstolpen"><span style="width:'+andel+'%"></span></div><div class="under">Trappan: '+TRAPPAN.map(krHel).join(' → ')+'</div></div>';
  h+='<div class="siffra zeus"><div class="etikett">Zeus eget arbete</div><div class="varde">'+kr(zeus?.forbrukat_manad_sek)+'</div><div class="under">Räknas inte på projekten · hela Zeus '+kr(tot?.forbrukat_manad_sek)+' av taket '+krHel(tot?.budget_sek)+'</div></div>';
  h+='</section>';
  h+=ritaHemBestall(d)+ritaForlopp(d);
  h+='<h2 class="meny-rubrik projekt" style="margin:28px 0 8px">Projekt</h2><section class="rutnat" aria-label="Projektceller">';
  for(const c of proj){
   h+='<a class="projektkort" href="#projekt/'+esc(c.project_id)+'"><span class="chip projekt">Projektcell</span><span class="namn">'+esc(String(c.namn).split(':')[0])+'</span><span class="dampad">'+esc(String(c.namn).split(':').slice(1).join(':').trim())+'</span><span class="puls-rad">'+pulsKort(c.project_id)+'</span>'
    +'<span class="tal"><span>Budget<b>'+kr(c.budget_sek)+'</b></span><span>Förbrukat<b>'+kr(c.forbrukat_totalt_sek)+'</b></span><span>Intäkt<b>'+kr(c.intakt_verifierad_sek)+'</b></span></span></a>';
  }
  h+='<a class="projektkort" href="#ideer" style="align-items:center;justify-content:center;border-style:dashed;color:var(--dampad)">+ Beställ ett nytt projekt</a></section>';
  h+=ritaTidslogg(d);
  vy.innerHTML=h;
 }catch(e){const d=await lev;vy.innerHTML=felRuta(e)+ritaHanderNu(d)+ritaHemBestall(d)+ritaForlopp(d)+ritaTidslogg(d);}
}
