// ---------- v3: skalet likt PandaOS (Tobias 2026-12-19 "gör det", steg 5; mockup v7) ----------
// Tre delar, inga nya läsningar:
//  1. Ikonraden längst till vänster: Zeus-märket och områdena som ikoner (samma adresser som menyn), tema och
//     inställningar. Syns från 1001 px; på smalare skärm finns samma val i menyn som förut.
//  2. Brödsmulan överst i innehållet: Zeus › område › projekt › vy, där varje led utom det sista är en länk.
//  3. Växeln mellan Zeus-nivån (hela portföljen) och projektnivån (det senast öppnade projektet).
// Projektets namn kommer ur samma modell som sidomenyn (prRailModell). Okänt namn sägs som "Projekt", aldrig gissat.
const SKAL_IKON={
 idag:'<path d="M3 11l9-7 9 7v9a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z"/>',
 cockpit:'<circle cx="12" cy="12" r="3"/><circle cx="12" cy="12" r="8"/>',
 beslut:'<path d="M4 4h16v12H8l-4 4z"/>',
 portfolj:'<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/>',
 agenter:'<circle cx="12" cy="8" r="4"/><path d="M4 21c1-4 4-6 8-6s7 2 8 6"/>',
 ekonomi:'<path d="M4 19V5M4 19h16M8 15l4-4 3 3 5-6"/>',
 teknik:'<path d="M14.7 6.3a4 4 0 0 0-5.4 5.4L3 18l3 3 6.3-6.3a4 4 0 0 0 5.4-5.4l-2.6 2.6-2.4-.6-.6-2.4z"/>',
 tema:'<path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z"/>',
 installningar:'<circle cx="12" cy="12" r="3"/><path d="M19 12a7 7 0 0 0-.1-1l2-1.6-2-3.4-2.4 1a7 7 0 0 0-1.7-1L14.5 3h-5l-.4 2.6a7 7 0 0 0-1.7 1l-2.4-1-2 3.4 2 1.6a7 7 0 0 0 0 2l-2 1.6 2 3.4 2.4-1a7 7 0 0 0 1.7 1l.4 2.4h5l.4-2.6a7 7 0 0 0 1.7-1l2.4 1 2-3.4-2-1.6c.1-.3.1-.7.1-1z"/>'
};
const skalSvg=n=>'<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'+SKAL_IKON[n]+'</svg>';
// Områdets namn i brödsmulan och ikonraden. Nyckeln är menyOmrade(rutt) (10-rutter.js), utom Zeus live och Beslut.
const SKAL_OMRADE={idag:['Idag','#idag'],cockpit:['Zeus live','#cockpit'],beslut:['Beslut','#beslut'],portfolj:['Projekt','#portfolj'],
 agenter:['Agenter','#agenter'],ekonomi:['Ekonomi','#ekonomi'],teknik:['Teknik','#teknik']};
function skalOmrade(r){
 if(!r)return 'idag';
 if(r.id==='cockpit')return 'cockpit';
 if(r.id==='beslut')return 'beslut';
 return menyOmrade(r);
}
const skalProjekt=pid=>(typeof prRailModell!=='undefined'&&prRailModell?.projekt?.find?.(x=>x.id===pid))||null;
function skalProjektNamn(pid){
 const p=skalProjekt(pid);
 return p&&typeof p.name==='string'&&p.name.trim()?p.name.split(':')[0].trim():null;
}
const skalProjektNiva=r=>!!(r&&(r.cell||r.id==='projektsida'));
function skalIkonradHtml(aktiv){
 const omr=skalOmrade(aktiv);
 const knapp=(id,namn)=>'<a class="ikonrad-val" href="'+SKAL_OMRADE[id][1]+'" aria-label="'+esc(namn)+'" title="'+esc(namn)+'"'
  +(omr===id?' aria-current="'+(aktiv&&aktiv.id===id?'page':'true')+'"':'')+'>'+skalSvg(id)+'</a>';
 return '<a class="ikonrad-marke" href="#idag" aria-label="Zeus, hela portföljen" title="Zeus, hela portföljen">Z</a>'
  +knapp('idag','Idag')+knapp('cockpit','Zeus live')+knapp('beslut','Beslut')+knapp('portfolj','Projekt')
  +knapp('agenter','Agenter')+knapp('ekonomi','Ekonomi')+knapp('teknik','Teknik')
  +'<span class="ikonrad-linje" aria-hidden="true"></span>'
  // Temat byts av samma knapp som i sidfoten (47a-tema.js), så valet sparas på ett ställe.
  +'<button type="button" class="ikonrad-val" data-skal-tema aria-label="Byt mellan ljust och mörkt" title="Byt mellan ljust och mörkt">'+skalSvg('tema')+'</button>'
  +'<a class="ikonrad-val" href="#zeus/installningar" aria-label="Inställningar" title="Inställningar"'
  +(aktiv&&aktiv.id==='zeus/installningar'?' aria-current="page"':'')+'>'+skalSvg('installningar')+'</a>';
}
// Leden: [text, href|null]. Sista ledet är sidan du står på och är ingen länk.
function skalSmulor(aktiv,pid){
 const led=[['Zeus','#idag']];
 if(!aktiv)return led;
 if(skalProjektNiva(aktiv)&&pid){
  led.push(['Projekt','#portfolj']);
  led.push([skalProjektNamn(pid)||'Projekt','#projektsida/'+pid]);
  led.push([aktiv.id==='projektsida'?'Översikt':aktiv.etikett,null]);
  return led;
 }
 const omr=skalOmrade(aktiv),[namn,href]=SKAL_OMRADE[omr]||['Zeus','#idag'];
 // Områdets egen sida heter som i menyn (Zeus live-sidans etikett är bara "Zeus").
 if(href==='#'+aktiv.id)led.push([namn,null]);
 else led.push([namn,href],[aktiv.etikett,null]);
 return led;
}
function skalSmulorHtml(aktiv,pid){
 const led=skalSmulor(aktiv,pid);
 return '<ol>'+led.map(([t,h],i)=>'<li>'+(i?'<span class="smulor-pil" aria-hidden="true">›</span>':'')
  +(h&&i<led.length-1?'<a href="'+esc(h)+'">'+esc(t)+'</a>':'<span aria-current="page">'+esc(t)+'</span>')+'</li>').join('')+'</ol>';
}
// Växeln: Zeus-nivån eller projektnivån. Utan öppnat projekt leder Projekt till listan över alla projekt.
function skalVaxelHtml(aktiv,pid){
 const projekt=skalProjektNiva(aktiv);
 const namn=pid?skalProjektNamn(pid):null;
 return '<div class="skal-vaxel" role="group" aria-label="Nivå">'
  +'<a href="#idag"'+(projekt?'':' aria-current="true"')+'>Zeus</a>'
  +'<a href="'+(pid?'#projektsida/'+esc(pid):'#portfolj')+'"'+(projekt?' aria-current="true"':'')+'>'
  +(namn?'<span class="skal-vaxel-prick" aria-hidden="true"'+(skalProjekt(pid)?.farg?' style="--pr-farg:'+esc(skalProjekt(pid).farg)+'"':'')+'></span>'+esc(namn):'Projekt')+'</a></div>';
}
let skalRadKopplad=false;
function skalRita(aktiv=aktuellRutt){
 const rad=typeof $==='function'?$('ikonrad'):null;
 if(rad){
  rad.innerHTML=skalIkonradHtml(aktiv);
  // Lyssnaren sitter på ikonraden (inte på document) och kopplas en gång.
  if(!skalRadKopplad&&typeof rad.addEventListener==='function'){
   skalRadKopplad=true;
   rad.addEventListener('click',e=>{
    if(!e.target?.closest?.('[data-skal-tema]'))return;
    e.preventDefault();
    document.getElementById?.('temaVaxla')?.click?.();
   });
  }
 }
 const sm=typeof $==='function'?$('smulor'):null;
 if(sm)sm.innerHTML=skalSmulorHtml(aktiv,valtProjekt)+skalVaxelHtml(aktiv,valtProjekt);
}
// Vissa prov laddar bara en del av filerna; då finns inte menyn att haka på.
if(typeof ritaMeny==='function'){
 const _skalRitaMeny=ritaMeny;
 ritaMeny=function(aktiv){_skalRitaMeny(aktiv);skalRita(aktiv);};
}
// Projektnamnen kommer efter menyn (prRailRita → menyTradRita): rita om brödsmulan och växeln då.
if(typeof menyTradRita==='function'){
 const _skalMenyTrad=menyTradRita;
 menyTradRita=function(aktiv=aktuellRutt){_skalMenyTrad(aktiv);skalRita(aktiv);};
}
