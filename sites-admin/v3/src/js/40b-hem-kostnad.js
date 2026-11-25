// ---------- v3: Hem → projektkostnader senaste sju dygn ----------
let hemKostnadsLasning=null;
function lasHemProjektkostnad(start,nu){
 if(hemKostnadsLasning&&nu<hemKostnadsLasning.nasta)return hemKostnadsLasning.lofte;
 const lofte=ekLasPoster({start,slut:new Date(nu).toISOString()},q=>q.in('kalla',['ai','github']).not('project_id','is',null));
 hemKostnadsLasning={nasta:nu+LASRYTM.BAKGRUND_MS,lofte};
 return lofte;
}
function hemProjektkostnadHtml(poster,celler){
 const titel='<h3>Kostnad per projekt · senaste 7 dagarna</h3>';
 if(poster===null)return titel+'<p class="dampad">Projektkostnaderna kunde inte läsas.</p>';
 const namn=new Map(celler.filter(c=>c.niva==='projekt').map(c=>[c.project_id,String(c.namn).split(':')[0]]));
 const perProjekt=new Map();
 for(const p of poster){
  if(!p.project_id||(p.kalla!=='ai'&&p.kalla!=='github'))continue;
  const rad=perProjekt.get(p.project_id)||{ai:0n,github:0n};
  rad[p.kalla]+=ekEnheter(p.belopp_sek);
  perProjekt.set(p.project_id,rad);
 }
 if(!perProjekt.size)return titel+'<p class="dampad">Inga modell- eller molnkostnader registrerade för projekt under perioden.</p>';
 const rader=[...perProjekt].sort(([,a],[,b])=>a.ai+a.github>b.ai+b.github?-1:a.ai+a.github<b.ai+b.github?1:0);
 return titel+'<div class="tabell-rull" tabindex="0" role="region" aria-label="Kostnad per projekt"><table class="tabell"><thead><tr><th>Projekt</th><th class="num">Växeln</th><th class="num">Molnet</th><th class="num">Totalt</th></tr></thead><tbody>'
  +rader.map(([id,rad])=>'<tr><td>'+esc(namn.get(id)||'Okänt projekt')+'</td><td class="num">'+ekKr(rad.ai)+'</td><td class="num">'+ekKr(rad.github)+'</td><td class="num">'+ekKr(rad.ai+rad.github)+'</td></tr>').join('')
  +'</tbody></table></div>';
}
