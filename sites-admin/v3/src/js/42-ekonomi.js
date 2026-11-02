// ---------- v3: Ekonomi ----------
// zeus_cell_ekonomi (192/193): varje projektcell och Zeus för sig, totalen mot taket ur inställningen.
const CELL_NAMN={projekt:'Projekt',zeus:'Zeus',gemensamt:'Gemensamt',totalt:'Hela Zeus'};
async function vyEkonomi(){
 const vy=$('vy');
 try{
  const [celler,handelser,kostnader,fordelning]=await Promise.all([lasCeller(),lasHandelser(30),ekKostnaderHtml(),ekFordelningHtml()]);
  const tot=celler.find(c=>c.niva==='totalt')||{},kvar=Number(tot.budget_sek)-Number(tot.forbrukat_manad_sek);
  const ordning={projekt:0,zeus:1,gemensamt:2,totalt:3};
  const rader=[...celler].sort((a,b)=>ordning[a.niva]-ordning[b.niva]);
  let h='<section class="rutnat" aria-label="Läget">'
   +'<div class="siffra"><div class="etikett">Förbrukat i månaden</div><div class="varde">'+kr(tot.forbrukat_manad_sek)+'</div><div class="under">av taket '+krHel(tot.budget_sek)+(Number.isFinite(kvar)?' · '+kr(kvar)+' kvar':'')+'</div></div>'
   +'<div class="siffra"><div class="etikett">Verifierad intäkt</div><div class="varde">'+kr(tot.intakt_verifierad_sek)+'</div><div class="under">Antagen '+kr(tot.intakt_antagen_sek)+'</div></div>'
   +'<div class="siffra"><div class="etikett">GitHub-minuter</div><div class="varde">'+kr(tot.github_manad_sek)+'</div><div class="under">Visas för sig, räknas inte mot taket</div></div></section>';
  h+='<section class="kort"><h2>Per cell</h2><p class="dampad">Netto är verifierad intäkt minus kostnad hittills. Byggkostnader räknas på projektet via byggordern.</p><div class="tabell-rull" tabindex="0" role="region" aria-label="Ekonomi per cell"><table class="tabell"><thead><tr><th>Cell</th><th class="num">Budget</th><th class="num">Förbrukat i månaden</th><th>Av budget</th><th class="num">GitHub</th><th class="num">Intäkt</th><th class="num">Netto</th></tr></thead><tbody>';
  for(const c of rader){
   const andel=Number(c.budget_sek)>0?Math.min(100,Math.round(100*Number(c.niva==='projekt'?c.forbrukat_totalt_sek:c.forbrukat_manad_sek)/Number(c.budget_sek))):null;
   const namn=c.niva==='totalt'?'Hela Zeus':(c.niva==='projekt'?'<span class="chip projekt">Projekt</span> ':c.niva==='zeus'?'<span class="chip zeus">Zeus</span> ':'<span class="chip">Gemensamt</span> ')+esc(String(c.namn).split(':')[0]);
   h+='<tr'+(c.niva==='totalt'?' class="summa"':'')+'><td>'+namn+'</td><td class="num">'+(c.budget_sek==null?'–':krHel(c.budget_sek))+'</td><td class="num">'+kr(c.forbrukat_manad_sek)+'</td><td>'
    +(andel===null?'':'<div class="stapel '+(c.niva==='projekt'?'projekt':c.niva==='zeus'?'zeus':'')+'" role="img" aria-label="'+andel+' procent av budgeten"><span style="width:'+Math.max(andel,1)+'%"></span></div>')
    +'</td><td class="num">'+kr(c.github_manad_sek)+'</td><td class="num">'+(c.niva==='zeus'||c.niva==='gemensamt'?'–':kr(c.intakt_verifierad_sek))+'</td><td class="num">'+kr(c.netto_sek)+'</td></tr>';
  }
  h+='</tbody></table></div><p class="dampad">Projektets stapel visar kostnad hittills mot byggbudgeten; Zeus och totalen visar månaden mot månadsbudgeten och taket.</p></section>';
  const medKostnad=handelser.filter(x=>x.kostnad_sek!=null).slice(0,12);
  h+='<section class="kort"><h2>Senaste händelser med kostnad</h2>'+(medKostnad.length?'<ul class="handelser">'+medKostnad.map(x=>'<li><span class="num dampad">'+esc(tid(x.tid))+'</span><span class="chip '+esc(x.niva)+'">'+(x.niva==='projekt'?'Projekt':'Zeus')+'</span><span class="vad">'+esc(x.rubrik)+'</span><span class="num">'+kr(x.kostnad_sek)+'</span></li>').join('')+'</ul>':'<p class="dampad">Inga händelser med kostnad ännu.</p>')+'</section>';
  h+=kostnader+fordelning;
  vy.innerHTML=h;
 }catch(e){vy.innerHTML=felRuta(e);}
}
