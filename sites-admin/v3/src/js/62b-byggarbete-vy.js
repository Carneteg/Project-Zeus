// Läsningstid, källans rapport och den enskilda händelsen har olika betydelse.
function byggarbeteTid(varde){
 if(!varde||!Number.isFinite(Date.parse(varde)))return 'okänd tid';
 return '<time datetime="'+esc(varde)+'">'+esc(khTid(varde))+'</time>';
}
function byggarbeteLista(rader,rad,tomt,grans,id){
 if(!Array.isArray(rader))return '<p class="dampad" role="alert">Kunde inte läsa källan. Läget är okänt.</p>';
 if(!rader.length)return '<p class="dampad">'+esc(tomt)+'</p>';
 const lista=del=>'<ul class="byggarbete-lista">'+del.map(rad).join('')+'</ul>';
 const forsta=lista(rader.slice(0,grans));
 return rader.length<=grans?forsta:forsta+'<details id="'+id+'"><summary>Visa ytterligare '+(rader.length-grans)
  +'</summary>'+lista(rader.slice(grans))+'</details>';
}
function byggarbetePrRapport(tidpunkt,last){
 const alder=last-Date.parse(tidpunkt);
 const tidslage=Number.isFinite(alder)&&alder>=0?alderText(Math.floor(alder/1000))+' före avläsningen':'okänd ålder';
 return byggarbeteTid(tidpunkt)+' ('+esc(tidslage)+')';
}
function byggarbeteArbetssynk(arbete,pr,last){
 if(!arbete)return '';
 const synk=Date.parse(arbete.synkad_at),andring=Date.parse(pr.uppdaterad_at),rapport=Date.parse(pr.kalla_at);
 const klocka=byggarbeteTid(arbete.synkad_at);
 if(!Number.isFinite(synk)||!Number.isFinite(andring)||!Number.isFinite(last)||synk>last)
  return '<span>Arbetsläge med okänd färskhet · '+klocka+'</span>';
 const stangd=['stangd','mergad'].includes(arbete.pr_lage);
 if(synk<andring||last-synk>VANTAR_SYNK_MAX_MS||(stangd&&synk<rapport))
  return '<span>Äldre arbetsläge · '+klocka+'</span>';
 if(stangd&&!(synk>rapport))return '<span>Motstridiga PR-statusar · arbetsläge '+klocka+'</span>';
 return '<span>Arbetsläget '+klocka+' · '+esc(UTV_PR[arbete.pr_lage]||'okänd status')+'</span>';
}
function byggarbetePr(data){
 const last=Date.parse(data.lastAt);
 const oppna=Array.isArray(data.pagar)?data.pagar.filter(r=>r.typ==='pr')
  .sort((a,b)=>Date.parse(b.uppdaterad_at)-Date.parse(a.uppdaterad_at)||b.nummer-a.nummer):null;
 const arbeten=new Map((data.arbete||[]).filter(r=>r.typ==='pr').map(r=>[r.pr,r]));
 const rapporttider=new Set((oppna||[]).map(r=>r.kalla_at));
 const gemensam=rapporttider.size===1;
 function rad(r){
  const nr=Number.isSafeInteger(r.nummer)&&r.nummer>0?r.nummer:null;
  const titel=esc(r.rubrik||'Titel saknas');
  const arbete=arbeten.get(r.nummer);
  // 305 saknar head_sha. Visa arbetslägets separat daterade PR-status, aldrig dess CI eller härledda nästa steg.
  const arbetslage=byggarbeteArbetssynk(arbete,r,last);
  return '<li><div class="byggarbete-titel">'+(nr?'<a href="https://github.com/Carneteg/Project-Zeus/pull/'+nr+'">#'+nr+' '+titel+'</a>':titel)
   +'<span class="chip">'+esc(HEM_AGENTNAMN[r.agent]||'Okänd part')+'</span></div><div class="byggarbete-meta"><span>PR ändrad '+byggarbeteTid(r.uppdaterad_at)+'</span>'
   +(gemensam?'':'<span>PR-rapport '+byggarbetePrRapport(r.kalla_at,last)+'</span>')+arbetslage+'</div></li>';
 }
 return '<section class="kort byggarbete-panel" id="byggarbete-pr"><h2>Öppna PR:er</h2>'
  +'<p class="dampad">Parten kommer från PR-grenens prefix.'+(gemensam?' Senaste PR-rapport '+byggarbetePrRapport(oppna[0].kalla_at,last)+'.':'')+'</p>'
  +byggarbeteLista(oppna,rad,'Inga öppna PR:er eller utkast i den avlästa listan.',5,'byggarbete-pr-fler')
  +(!Array.isArray(data.arbete)?'<p class="dampad" role="alert">Det kompletterande arbetsläget kunde inte läsas.</p>':'')+'</section>';
}
function byggarbeteHandelser(rader){
 const senaste=Array.isArray(rader)?[...rader].sort((a,b)=>Date.parse(b.tid)-Date.parse(a.tid)||b.id-a.id).slice(0,12):null;
 function rad(r){
  const pr=Number.isSafeInteger(r.pr)&&r.pr>0;
  const ref=pr&&/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(r.repo)&&r.repo.split('/').every(del=>del!=='.'&&del!=='..')
   ?'<a href="https://github.com/'+esc(r.repo)+'/pull/'+r.pr+'">'+esc(r.repo)+'#'+r.pr+'</a>'
   :pr?'#'+r.pr:'';
  return '<li><div class="byggarbete-titel"><strong>'+esc(KH_HANDELSE[r.handelse]||'Okänd händelse')+'</strong> '+ref+'</div>'
   +'<div class="byggarbete-meta"><span>Utförd av '+esc(r.aktor||'okänd aktör')+(r.via_app?' via '+esc(r.via_app):'')
   +' · '+esc(KH_NAMN[r.aktor_part]||'okänd part')+'</span>'+byggarbeteTid(r.tid)+'</div>'
   +(r.gren?'<code class="byggarbete-gren">'+esc(r.gren)+'</code>':'')+'</li>';
 }
 return '<section class="kort byggarbete-panel" id="byggarbete-handelser"><h2>Senaste kodhändelser</h2>'
  +byggarbeteLista(senaste,rad,'Inga registrerade kodhändelser.',6,'byggarbete-handelser-fler')+'</section>';
}
function byggarbeteProjekt(rader){
 const ordning={vantar_dig:0,blockerad:1,zeus_arbetar:2,klar:3,pausad:4};
 const sorterade=Array.isArray(rader)?[...rader].sort((a,b)=>(ordning[a.lage]??5)-(ordning[b.lage]??5)
  ||String(a.projekt).localeCompare(String(b.projekt),'sv')):null;
 function rad(r){
  const status=lageLageText(r),vantande=lageDig(r),vilande=lageVilandeText(r);
  const namn=esc(r.projekt||'Projekt utan namn');
  return '<li><div class="byggarbete-titel">'+(r.project_id?'<a href="#projekt/'+esc(encodeURIComponent(r.project_id))+'/arbetsrum">'+namn+'</a>':namn)
   +'<span class="chip '+esc(lageChip(r))+'">'+esc(status)+'</span></div><div class="byggarbete-meta"><span>'+esc(lageStationText(r))
   +'</span> · <span>Ansvarig: '+esc(LAGE_VEM[r.vem]||'Okänd')+'</span> · <span>Läge sedan '+byggarbeteTid(r.sedan)+'</span></div>'
   +(r.lage==='blockerad'?'<p><strong>Hinder:</strong> '+esc(r.varfor||'Okänd orsak')+'</p>':r.varfor?'<p>'+esc(r.varfor)+'</p>':'')
   +(vantande?.some(v=>v.kalla!=='nasta_steg')?'<p><strong>Väntar på dig:</strong> '+esc(vantande.filter(v=>v.kalla!=='nasta_steg').map(lageVantarText).join(' · '))+'</p>':'')
   +(vilande?'<p class="dampad">'+esc(vilande)+'</p>':'')
   +'<p><strong>Nästa steg:</strong> '+esc(r.nasta_steg||'Okänt')+'</p>'+lageMotsagelserHtml(r)+'</li>';
 }
 return '<section class="kort byggarbete-panel" id="byggarbete-projekt"><h2>Projektens läge</h2>'
  +byggarbeteLista(sorterade,rad,'Inga projekt i lägesrapporten.',6,'byggarbete-projekt-fler')+'</section>';
}
function byggarbeteHtml(data){
 return '<div class="byggarbete"><p class="dampad byggarbete-last">Vyn avläst '+byggarbeteTid(data.lastAt)+' (svensk tid). Synlig flik läses om var 30:e sekund vid normal svarstid. Enskilda underagenter utan egen rapport har ingen registrerad livssignal.</p>'
  +byggarbetePr(data)+byggarbeteHandelser(data.handelser)+byggarbeteProjekt(data.projekt)+'</div>';
}
