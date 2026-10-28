// ---------- Flikar och minimering ----------
// Tobias 2026-10-20: arbeta med flikar och kunna fälla ihop kort och tabeller. Bara visning:
// läget sparas i webbläsaren (localStorage) och inget skickas till Zeus.
const FLIK_NYCKEL='zeus_flikar_v1',FALL_NYCKEL='zeus_minimerat_v1',TABELL_NYCKEL='zeus_dolda_tabeller_v1';
function flikLas(k,std){try{const v=JSON.parse(localStorage.getItem(k)||'null');return Array.isArray(v)?v:std;}catch{return std;}}
function flikSpara(k,v){try{localStorage.setItem(k,JSON.stringify(v));}catch{}}
// Projektvyn har egna flikar (22-projektflikar.js) och blandas aldrig in bland Zeus vyer.
const ZEUS_VYER=Object.keys(VIEW_LABELS).filter(v=>v!=='projekt');
let oppnaFlikar=[...new Set(flikLas(FLIK_NYCKEL,['overview']).map(v=>GAMLA_VYER[v]||v))].filter(v=>ZEUS_VYER.includes(v));
const minimerade=new Set(flikLas(FALL_NYCKEL,[])),doldaTabeller=new Set(flikLas(TABELL_NYCKEL,[]));
function flikAktiv(){return resolveView(location.hash).view;}
function ritaFlikar(){
 const bar=$('vyFlikar');if(!bar)return;
 const aktiv=flikAktiv();
 if(ZEUS_VYER.includes(aktiv)&&!oppnaFlikar.includes(aktiv)){oppnaFlikar.push(aktiv);flikSpara(FLIK_NYCKEL,oppnaFlikar);}
 const ensam=oppnaFlikar.length<2,stangda=ZEUS_VYER.filter(v=>!oppnaFlikar.includes(v));
 bar.innerHTML=oppnaFlikar.map(v=>'<div class="vy-flik'+(v===aktiv?' aktiv':'')+'"><a href="#'+v+'"'+(v===aktiv?' aria-current="page"':'')+'>'+esc(VIEW_LABELS[v])+'</a>'+(ensam?'':'<button type="button" class="vy-flik-stang" data-flik-stang="'+v+'" aria-label="Stäng fliken '+esc(VIEW_LABELS[v])+'">×</button>')+'</div>').join('')
  +(stangda.length?'<details class="vy-flik-meny"><summary aria-label="Öppna en vy i ny flik" title="Öppna en vy">+</summary><div>'+stangda.map(v=>'<a href="#'+v+'">'+esc(VIEW_LABELS[v])+'</a>').join('')+'</div></details>':'');
 const a=bar.querySelector('.aktiv');if(a&&bar.scrollWidth>bar.clientWidth)bar.scrollLeft=Math.max(0,a.offsetLeft-(bar.clientWidth-a.offsetWidth)/2);
 flikFlyter();
}
// Tona ut högerkanten bara när det finns fler flikar att rulla fram till.
function flikFlyter(){const bar=$('vyFlikar');if(bar?.classList)bar.classList.toggle('flyter',bar.scrollLeft+bar.clientWidth<bar.scrollWidth-1);}
$('vyFlikar')?.addEventListener?.('scroll',flikFlyter,{passive:true});
function stangFlik(v){
 const i=oppnaFlikar.indexOf(v);if(i<0||oppnaFlikar.length<2)return;
 oppnaFlikar.splice(i,1);flikSpara(FLIK_NYCKEL,oppnaFlikar);
 if(v===flikAktiv())location.hash='#'+oppnaFlikar[Math.min(i,oppnaFlikar.length-1)];
 ritaFlikar(); // hashen är redan ny; rita direkt i stället för att vänta på hashchange
}
// Nyckel per kort: id om det finns, annars vy + rubrik, så att läget överlever omritningar.
function kortRubrik(c){return c.querySelector(':scope > h2, :scope > h3, :scope > .row > h2, :scope > .row > h3, :scope > div > h2');}
function kortNyckel(c){const vy=c.closest('[data-view]')?.dataset.view||'';return c.id?'#'+c.id:vy+':'+String(kortRubrik(c)?.textContent||'').trim().slice(0,60);}
function sattMinimerad(c,on,spara=true){
 const b=c.querySelector(':scope > .fall-knapp'),namn=String(kortRubrik(c)?.textContent||'kortet').trim();
 c.classList.toggle('minimerad',on);
 if(b){b.setAttribute('aria-expanded',on?'false':'true');b.setAttribute('aria-label',(on?'Visa ':'Minimera ')+namn);b.title=on?'Visa':'Minimera';}
 if(spara){const k=kortNyckel(c);if(on)minimerade.add(k);else minimerade.delete(k);flikSpara(FALL_NYCKEL,[...minimerade]);}
}
function sattTabell(t,dold){
 t.classList.toggle('tabell-dold',dold);const b=t.previousElementSibling?.querySelector('button');
 if(b){b.textContent=dold?'Visa tabell':'Dölj tabell';b.setAttribute('aria-expanded',dold?'false':'true');}
}
function tabellNyckel(t){const c=t.closest('.card,[data-view]');const alla=c?[...c.querySelectorAll('.table-scroll')]:[t];return (c?kortNyckel(c):'')+'#'+alla.indexOf(t);}
function flikSkanna(){
 const app=$('app');if(!app?.querySelectorAll)return;
 app.querySelectorAll('[data-view]').forEach(vy=>{
  if(!vy.querySelector(':scope > .vy-verktyg')&&vy.querySelector('.card:not(details)')){
   const v=document.createElement('div');v.className='vy-verktyg';
   v.innerHTML='<button type="button" data-fall-alla="1">Minimera alla</button><button type="button" data-fall-alla="0">Visa alla</button>';
   vy.prepend(v);
  }
 });
 app.querySelectorAll('.card:not(details)').forEach(c=>{
  if(c.querySelector(':scope > .fall-knapp')||!kortRubrik(c)||c.closest('dialog'))return;
  c.classList.add('fallbar');
  const b=document.createElement('button');b.type='button';b.className='fall-knapp';b.innerHTML='<span aria-hidden="true">▾</span>';
  c.prepend(b);sattMinimerad(c,minimerade.has(kortNyckel(c)),false);
 });
 app.querySelectorAll('.table-scroll').forEach(t=>{
  if(t.previousElementSibling?.classList.contains('tabell-rad'))return;
  const rad=document.createElement('div');rad.className='tabell-rad';
  const n=t.querySelectorAll('tbody tr').length;
  rad.innerHTML='<span>Tabell · '+n+(n===1?' rad':' rader')+'</span><button type="button" aria-expanded="true">Dölj tabell</button>';
  t.before(rad);sattTabell(t,doldaTabeller.has(tabellNyckel(t)));
 });
}
document.addEventListener('click',e=>{
 const t=e.target;if(!t?.closest)return;
 const stang=t.closest('[data-flik-stang]');if(stang){e.preventDefault();stangFlik(stang.dataset.flikStang);return;}
 const meny=t.closest('.vy-flik-meny a');if(meny)meny.closest('details').open=false;
 const fall=t.closest('.fall-knapp');if(fall){const c=fall.parentElement;sattMinimerad(c,!c.classList.contains('minimerad'));return;}
 const alla=t.closest('[data-fall-alla]');if(alla){const vy=alla.closest('[data-view]');vy?.querySelectorAll('.fallbar').forEach(c=>sattMinimerad(c,alla.dataset.fallAlla==='1'));return;}
 const tb=t.closest('.tabell-rad button');if(tb){const tab=tb.parentElement.nextElementSibling;if(!tab?.classList.contains('table-scroll'))return;const dold=!tab.classList.contains('tabell-dold');sattTabell(tab,dold);const k=tabellNyckel(tab);if(dold)doldaTabeller.add(k);else doldaTabeller.delete(k);flikSpara(TABELL_NYCKEL,[...doldaTabeller]);}
});
window.addEventListener('hashchange',()=>{ritaFlikar();flikSkanna();});
// Tabeller ritas om när live-data kommer; nya tabeller får sin rad utan att läget går förlorat.
if(typeof MutationObserver==='function'&&$('app')?.nodeType===1){
 let vantar=false;
 new MutationObserver(()=>{if(vantar)return;vantar=true;setTimeout(()=>{vantar=false;flikSkanna();},50);}).observe($('app'),{childList:true,subtree:true});
}
ritaFlikar();flikSkanna();
// ---------- End flikar och minimering ----------
