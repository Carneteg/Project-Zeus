// ---------- v3: Under huven ----------
// Tobias 2026-12-24 godkände skissen "Under huven": nio områden med sök, för felsökning. Ordningen, namnen och
// beskrivningarna är skissens. Varje område leder till de vyer som finns i dag; ett område med en enda vy öppnar den
// direkt. Sidorna som ska bort (UH_GAMLA) nås tills de göms och står för sig, längst ned.
const UH_OMRADEN=[
 {id:'drift',namn:'Drift',text:'Körstatus, stopp, scheman och uppdrag som har fastnat',vyer:['zeus'],ord:'nödstopp felkö köragent automerge version'},
 {id:'prov',namn:'Prov och vakter',text:'Nattprov, hälsokontroller och larm',vyer:['vakter'],ord:'nattpass självtest stoppvakt hälsa'},
 {id:'bygge',namn:'Bygge och granskning',text:'Bygguppdrag, vem som gör vad, granskarens svar och ändringar på väg in',vyer:['bygge-moln','granskning-pr','zeus/utveckling','cockpit'],ord:'zeus live cockpit byggorder github pr ci merge codex claude rådet bygglogg'},
 {id:'planer',namn:'Planer',text:'Allt som är byggt och planerat, och om det fungerar',vyer:['zeus/roadmap'],ord:'roadmap audit byggplan'},
 {id:'modeller',namn:'Modeller och nycklar',text:'Leverantörer, modellval, nycklar och priser',vyer:['zeus/vaxeln','agenter'],ord:'nyckel växeln agent api openai anthropic gemini'},
 {id:'kostnader',namn:'Kostnader',text:'Per projekt, modell och dag, samt månadens tak',vyer:['ekonomi'],ord:'kostnad ekonomi budget netto intäkt pengar'},
 {id:'projekt',namn:'Projektens teknik',text:'Filer, versioner, publicering, utskick och samtalslogg',vyer:['portfolj','kunder','company-map'],projekt:true,ord:'produktförslag förslag arbetsrum styrning baslinje mandat kunder roller import'},
 {id:'installningar',namn:'Inställningar',text:'Alla inställningar och loggen över ändringar',vyer:['zeus/installningar'],ord:'inställning utseende tema mörkt ljust ändringslogg'},
 {id:'arkiv',namn:'Arkiv',text:'Avslutade projekt, avslagna idéer och kodhändelser',vyer:['arkiv','zeus/kodhandelser'],ord:'historik stoppade återuppta'}
];
const UH_GAMLA={id:'gamla',namn:'Gamla sidor',text:'Tas bort när de nya vyerna är klara',vyer:['hem','karta','alla-projekt','byggkarta','roadmap-byggare','zeus/sa-funkar'],ord:''};
const uhOmrade=id=>id===UH_GAMLA.id?UH_GAMLA:UH_OMRADEN.find(o=>o.id===id)||null;
const uhOmradeForRutt=id=>[...UH_OMRADEN,UH_GAMLA].find(o=>o.vyer.includes(id))||null;
const uhDirekt=o=>o.vyer.length===1&&!o.projekt;
const uhHref=o=>uhDirekt(o)?'#'+o.vyer[0]:'#under-huven/'+o.id;
let uhSok='',uhParitet=[];
const uhNorm=t=>String(t??'').toLowerCase();
const uhTraff=(text,ord)=>ord.every(w=>uhNorm(text).includes(w));
// Det som går att söka under ett område: vyerna, funktionerna i PARITET.json som hör till dem och, för
// Inställningar, varje inställning i registret. [text, adress].
function uhPoster(o){
 const poster=o.vyer.map(id=>[RUTT[id].etikett,'#'+id,RUTT[id].beskrivning]);
 for(const r of uhParitet)if(r.status==='byggd'&&o.vyer.includes(String(r.ny).slice(1)))poster.push([r.funktion,r.ny,'']);
 if(o.id==='installningar'&&typeof INST_REGISTER!=='undefined')
  for(const i of INST_REGISTER)poster.push([instEtikett(i),INST_ANNANSTANS[i.id]?.[0]||'#zeus/installningar',i.id+' '+i.omrade]);
 return poster;
}
function uhListaHtml(sok){
 const ord=uhNorm(sok).split(/\s+/).filter(Boolean);
 const rad=(o,traffar)=>'<li><a class="uh-rad" href="'+uhHref(o)+'"><b>'+esc(o.namn)+'</b><span>'+esc(o.text)+'</span></a>'
  +(traffar.length?'<ul class="uh-traffar">'+traffar.map(([t,h])=>'<li><a href="'+esc(h)+'">'+esc(t)+'</a></li>').join('')+'</ul>':'')+'</li>';
 const rader=(ord.length?[...UH_OMRADEN,UH_GAMLA]:UH_OMRADEN).map(o=>{
  if(!ord.length)return rad(o,[]);
  const sett=new Set(),traffar=uhPoster(o).filter(([t,h,b])=>uhTraff(t+' '+b,ord)&&!sett.has(t)&&sett.add(t)).slice(0,5);
  return traffar.length||uhTraff([o.namn,o.text,o.ord].join(' '),ord)?rad(o,traffar):'';
 }).join('');
 return rader?'<ul class="uh-lista">'+rader+'</ul>':'<p class="uh-ingen">Ingen träff. Prova ett annat ord, eller <a href="#fraga">fråga Zeus</a>.</p>';
}
function uhRadHtml(href,namn,text){return '<li><a class="uh-rad" href="'+esc(href)+'"><b>'+esc(namn)+'</b><span>'+esc(text)+'</span></a></li>';}
async function vyUnderHuven(detalj=null){
 const o=detalj?.typ==='omrade'?uhOmrade(detalj.id):null,generation=vyNummer;
 if(o){
  $('vyRubrik').textContent=o.namn;$('vyBeskrivning').textContent=o.text+'.';
  let projekt='';
  if(o.projekt){
   const kalla=await lasAgarlage();
   if(generation!==vyNummer||aktuellRutt?.id!=='under-huven')return;
   const lista=kalla&&!kalla.reserv&&Array.isArray(kalla.projekt)?kalla.projekt:null;
   projekt=(lista?'':'<p role="alert">Projekten kunde inte läsas här. De nås också via Projekt.</p>')
    +(lista||[]).map(p=>uhRadHtml('#projekt/'+p.project_id+'/teknik',String(p.projekt||'Projekt med okänt namn').split(':')[0],'Arbetsrum, styrning, filer, versioner och publicering')).join('');
  }
  $('vy').innerHTML='<ul class="uh-lista">'+projekt+o.vyer.map(id=>uhRadHtml('#'+id,RUTT[id].etikett,RUTT[id].beskrivning)).join('')+'</ul>';
  return;
 }
 uhParitet=await laddaParitet();
 if(generation!==vyNummer||aktuellRutt?.id!=='under-huven')return;
 $('vy').innerHTML='<div class="uh-sok"><label for="uhSok">Sök funktion eller inställning</label>'
  +'<input id="uhSok" type="search" autocomplete="off" value="'+esc(uhSok)+'" placeholder="Till exempel nyckel, tak eller logg"></div>'
  +'<div id="uhLista" aria-live="polite">'+uhListaHtml(uhSok)+'</div>'
  +'<p class="uh-gamla"><a href="'+uhHref(UH_GAMLA)+'">'+esc(UH_GAMLA.namn)+'</a> '+esc(UH_GAMLA.text.toLowerCase())+'.</p>';
}
document.addEventListener('input',e=>{
 if(e.target?.id!=='uhSok')return;
 uhSok=e.target.value;
 const l=$('uhLista');if(l)l.innerHTML=uhListaHtml(uhSok);
});
// Vägen tillbaka överst på en undersida. De tre huvudvyerna, Under huven och projektens sidor har ingen.
function tillbakaHtml(aktiv,detalj=null){
 const lank=(h,t)=>'<a href="'+esc(h)+'">'+esc(t)+'</a>';
 if(!aktiv)return '';
 if(aktiv.id==='under-huven')return detalj?lank('#under-huven','← Under huven'):'';
 if(['vantar','beslut'].includes(aktiv.id))return lank('#idag','← Idag');
 if(aktiv.id==='projektsida')return lank('#projekt','Alla projekt')+(detalj&&valtProjekt?'<span aria-hidden="true">/</span>'+lank('#projektsida/'+valtProjekt,'Projektet'):'');
 if(aktiv.id==='ideer')return lank('#projekt','← Projekt');
 const o=menyOmrade(aktiv)==='under-huven'?uhOmradeForRutt(aktiv.id):null;
 if(!o)return '';
 return lank('#under-huven','← Under huven')+(uhDirekt(o)?'':'<span aria-hidden="true">/</span>'+lank(uhHref(o),o.namn));
}
