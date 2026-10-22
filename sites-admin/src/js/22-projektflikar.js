// ---------- Projektflikar ----------
// Tobias 2026-10-20: varje projekt får en egen flik så att Zeus och projekten aldrig blandas.
// Zeus vyer ligger i #vyFlikar, projekten i en egen rad #projektFlikar med adressen
// #projekt/<id>. Bara visning: vilka flikar som är öppna sparas i webbläsaren och
// projektdata läses ur samma portföljtabeller som Projekt-vyn. Inget skrivs till Zeus.
const PROJEKTFLIK_NYCKEL='zeus_projektflikar_v1';
const PROJEKT_ID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
$('app').append($('view-projekt'));
let oppnaProjekt=flikLas(PROJEKTFLIK_NYCKEL,[]).filter(id=>typeof id==='string'&&PROJEKT_ID.test(id));
let projektLast=false;
function aktivtProjekt(){return resolveView(location.hash).projekt||null;}
// Två projekt kan ha samma namn (och samma startdag); då numreras flikarna i den ordning
// projekten skapades, så att de alltid går att skilja åt.
function projektNamn(id){
 const p=PF.projects.find(x=>x.id===id);
 if(!p)return projektLast?'Okänt projekt':'Projekt';
 const namn=p.name||'Projekt',lika=PF.projects.filter(x=>x.name===p.name);
 if(lika.length<2)return namn;
 lika.sort((x,y)=>String(x.created_at||'').localeCompare(String(y.created_at||''))||String(x.id).localeCompare(String(y.id)));
 return namn+' ('+(lika.indexOf(p)+1)+')';
}
function ritaProjektFlikar(){
 const bar=$('projektFlikar');if(!bar)return;
 const aktiv=aktivtProjekt();
 if(aktiv&&!oppnaProjekt.includes(aktiv)){oppnaProjekt.push(aktiv);flikSpara(PROJEKTFLIK_NYCKEL,oppnaProjekt);}
 const stangda=PF.projects.filter(p=>p.status==='aktiv'&&!oppnaProjekt.includes(p.id));
 const html='<span class="pj-etikett">Projekt</span>'
  +oppnaProjekt.map(id=>'<div class="pj-flik'+(id===aktiv?' aktiv':'')+'"><a href="#projekt/'+id+'"'+(id===aktiv?' aria-current="page"':'')+'>'+esc(projektNamn(id))+'</a><button type="button" class="pj-flik-stang" data-projektflik-stang="'+id+'" aria-label="Stäng projektfliken '+esc(projektNamn(id))+'">×</button></div>').join('')
  +(stangda.length?'<details class="pj-flik-meny"><summary aria-label="Öppna ett projekt i ny flik" title="Öppna ett projekt">+</summary><div>'+stangda.map(p=>'<a href="#projekt/'+p.id+'">'+esc(projektNamn(p.id))+'</a>').join('')+'</div></details>':'')
  +(!oppnaProjekt.length&&!stangda.length?'<span class="pj-tom">'+(projektLast?'Inga aktiva projekt':'Öppna ett projekt under Projekt')+'</span>':'');
 // Live-uppdateringen ritar annars om raden var femte sekund och stänger en öppen meny.
 if(bar.dataset.ritad===html)return;
 const oppen=!!bar.querySelector('.pj-flik-meny')?.open;
 bar.innerHTML=html;bar.dataset.ritad=html;
 if(oppen){const m=bar.querySelector('.pj-flik-meny');if(m)m.open=true;}
}
function stangProjektFlik(id){
 const i=oppnaProjekt.indexOf(id);if(i<0)return;
 oppnaProjekt.splice(i,1);flikSpara(PROJEKTFLIK_NYCKEL,oppnaProjekt);
 if(id===aktivtProjekt())location.hash=oppnaProjekt.length?'#projekt/'+oppnaProjekt[Math.min(i,oppnaProjekt.length-1)]:'#projects';
 ritaProjektFlikar();
}

// Produktpaneler per projekt. En panel visar bara det som finns belagt; tills projektet har
// egna tabeller är underlaget ett daterat prov och märks så, aldrig som live-data.
const PROJEKT_PANELER=[{passar:p=>/nyhetspodd|lokalnyhet/i.test(p.name||''),rita:panelLokalnyheter}];
const LOKALNYHETER_UNDERLAG={
 datum:'20 oktober 2026',
 kalla:'docs/research/2026-10-20-ai-lokalnyheter-pi-durable-news-agent.md',
 steg:[['Insamling','Prov klart, adapter saknas','pagar'],['Bedömning (Jev)','Ej startad','ej'],['Urval och ordning','Ej byggt','ej'],['Manus','Ej byggt','ej'],['Granskning','Redaktören godkänner','beslut'],['Ljud (TTS)','Ej byggt','ej'],['Publicering','Ej byggt','ej']],
 kallor:[
  ['Upplands-Bro kommun · nyheter','Behöver adapter','beslut','Inbyggd länkinsamling gav 0 poster. Sidans inbäddade lista har 382 artiklar, 5 från veckan före provet.'],
  ['Upplands-Bro kommun · evenemang','Datum saknas','fel','Länkarna till evenemangskalendern missas. Utvinningen ger publiceringsdatum men inte evenemangstid.'],
  ['Kungsängens församling · aktuellt','Delvis','kors','Beskrivande text hämtas. PDF och kalender saknar hantering.']
 ],
 nyheter:[
  ['Nyhet','Mycket kul att göra på höstlovet','Publicerad 20 okt 2026','Rubrik, text och datum utvunna (806 tecken)',''],
  ['Nyhet','Förändring i kommunens ledning','Publicerad 19 okt 2026','Rubrik, text och datum utvunna (549 tecken)',''],
  ['Nyhet','Första riskerna – så skyddar vi unga från kriminalitet','Publicerad 16 okt 2026','Rubrik, text och datum utvunna (2 622 tecken)',''],
  ['Evenemang','Författarbesök av lokal författare','Evenemang 21 okt 2026 kl 19–20.30','Utvinningen gav bara publiceringsdatum 13 aug','Evenemangstid saknas']
 ],
 beslut:[['A','Källadapter för kommunens lista och kalender, med publiceringsdatum skilt från evenemangstid'],['B','Unicode-säker matchning som skiljer å, ä och ö'],['C','Fast utvärderingsunderlag med dubbletter, gamla och framtida poster'],['D','Budgetbegränsat liveprov: kostnad per godkänd nyhet och redigeringstid']]
};
function panelLokalnyheter(){
 const u=LOKALNYHETER_UNDERLAG,klass={pagar:'ux-klar',beslut:'ux-beslut',fel:'ux-fel',kors:'ux-kors',ej:'ux-okand'};
 return '<section class="pj-panel" aria-labelledby="pjPanelRubrik"><div class="pj-panel-topp"><div><h3 id="pjPanelRubrik">Produktpanel · lokala nyheter</h3><p class="muted">Underlag från tekniskt prov '+esc(u.datum)+'. Ingen livekoppling ännu: projektet saknar egna tabeller för källor, nyheter och avsnitt.</p></div><span class="pj-chip ux-beslut">Inte live-data</span></div>'
  +'<h4>Avsnittets kedja</h4><ol class="pj-kedja">'+u.steg.map((s,i)=>'<li class="'+klass[s[2]]+'"><span class="pj-nr">Steg '+(i+1)+'</span><b>'+esc(s[0])+'</b><span>'+esc(s[1])+'</span></li>').join('')+'</ol>'
  +'<div class="pj-tva"><div><h4>Källor ('+u.kallor.length+')</h4><ul class="pj-lista">'+u.kallor.map(k=>'<li><div class="pj-rad"><b>'+esc(k[0])+'</b><span class="pj-chip '+klass[k[2]]+'">'+esc(k[1])+'</span></div><p>'+esc(k[3])+'</p></li>').join('')+'</ul></div>'
  +'<div><h4>Nyheter i provet ('+u.nyheter.length+')</h4><ul class="pj-lista">'+u.nyheter.map(n=>'<li><div class="pj-rad"><span class="pj-chip ux-okand">'+esc(n[0])+'</span>'+(n[4]?'<span class="pj-chip ux-beslut">'+esc(n[4])+'</span>':'')+'</div><b>'+esc(n[1])+'</b><p>'+esc(n[2])+' · '+esc(n[3])+'</p></li>').join('')+'</ul></div></div>'
  +'<div class="pj-tva"><div><h4>Manus och ljud</h4><p class="muted">Svenskt manus, röst och Spotify är inte byggda. Kostnad per godkänd nyhet och redigeringstid är okända tills liveprovet (D) körts.</p><div class="pj-knappar"><button type="button" disabled>Generera manus</button><button type="button" disabled>Generera ljud</button><button type="button" disabled>Godkänn och publicera</button></div></div>'
  +'<div><h4>Nästa beslut (inte beställt)</h4><ul class="pj-beslut">'+u.beslut.map(b=>'<li><b>'+esc(b[0])+'</b><span>'+esc(b[1])+'</span></li>').join('')+'</ul></div></div>'
  +'<p class="muted pj-kalla">Källa i repot: <code>'+esc(u.kalla)+'</code></p></section>';
}
function ritaProjektVy(){
 const vy=$('projektVy'),id=aktivtProjekt();if(!vy||!id)return;
 const p=PF.projects.find(x=>x.id===id);
 // Ett läsfel är aldrig "finns inte": utan lyckad läsning visas felet, efter en lyckad läsning
 // visas den senaste datan med en tydlig varning om att den kan vara inaktuell.
 if(!p){delete vy.dataset.ritad;
  vy.innerHTML=pfFel?'<section class="card"><h2>Kunde inte hämta projektet</h2><p class="muted">Läsningen från Zeus misslyckades: '+esc(pfFel)+'. Ett nytt försök görs vid nästa uppdatering.</p></section>'
   :'<section class="card"><h2>'+(projektLast?'Projektet finns inte':'Hämtar projektet…')+'</h2><p class="muted">'+(projektLast?'Projektet kunde inte hittas bland dina projekt. Stäng fliken eller välj ett annat projekt.':'Projektdata läses från Zeus.')+'</p></section>';
  return;}
 const namn=projektNamn(id);$('viewTitle').textContent=namn;$('headerView').textContent=namn;
 const panel=PROJEKT_PANELER.find(x=>x.passar(p));
 const varning=pfFel?'<p class="pj-inaktuell" role="status">Senaste hämtningen misslyckades ('+esc(pfFel)+'). Uppgifterna nedan är från den senaste lyckade hämtningen och kan vara inaktuella.</p>':'';
 // Design v2: läget först (24-projektoversikt.js), sedan produktpanelen och projektdetaljen.
 // Resten (produktpanelen och projektdetaljen) ligger hopfällt under "Mer om projektet"; läget minns per projekt.
 const mer=(panel?panel.rita(p):'')+projectDetailHtml(id,true);
 const html=typeof projektOversiktHtml==='function'?varning+projektOversiktHtml(p)+'<details class="d2p-merbox" data-d2-mer="'+id+'"'+(d2MerOppen.has(id)?' open':'')+'><summary>Mer om projektet</summary>'+mer+'</details>':varning+mer;
 if(vy.dataset.ritad!==html){vy.innerHTML=html;vy.dataset.ritad=html;}
}
const _laddaPortfolj=loadPortfolio;
// Bara en lyckad läsning gör att ett saknat projekt kan visas som borttaget.
loadPortfolio=async function(){const r=await _laddaPortfolj.apply(this,arguments);if(r===true)projektLast=true;ritaProjektFlikar();if(aktivtProjekt())ritaProjektVy();return r;};
document.addEventListener('click',e=>{
 const t=e.target;if(!t?.closest)return;
 const stang=t.closest('[data-projektflik-stang]');if(stang){e.preventDefault();stangProjektFlik(stang.dataset.projektflikStang);return;}
 const meny=t.closest('.pj-flik-meny a');if(meny)meny.closest('details').open=false;
});
window.addEventListener('hashchange',()=>{ritaProjektFlikar();ritaProjektVy();});
ritaProjektFlikar();ritaProjektVy();
// ---------- End projektflikar ----------
