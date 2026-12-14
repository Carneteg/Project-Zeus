// ---------- v3: Öppna produkten ----------
// Tobias 2026-12-14 ("Kommandobryggan skall få en knapp som öppnar varje projekts produkt", mockupen godkänd 12:35):
// varje projekt får en knapp som öppnar projektets produkt så att han kan pröva den själv.
// Adressen läses ur zeus_projekt_drift.url (samma rad som Drift visar). Bara https-adresser öppnas. Sidan får aldrig
// några nycklar eller lösenord: inloggningen i produkten sker i produkten själv. Ett läge som produkten inte har
// (admin eller testkund) visas som "finns inte än", aldrig som en knapp som låtsas fungera.
let produktUrler=null,produktLasning=null,produktFelTid=0;
// Efter en misslyckad läsning väntar sidan en minut innan den läser igen, så att varje omritning inte gör ett nytt anrop.
const PRODUKT_VANTA_MS=60000;
function produktSakerUrl(u){
 if(typeof u!=='string'||!u.trim())return null;
 try{const x=new URL(u.trim());return x.protocol==='https:'&&!x.username&&!x.password?x.href:null;}catch{return null;}
}
async function produktLas(){
 if(produktUrler)return produktUrler;
 if(!produktLasning&&produktFelTid&&Date.now()-produktFelTid<PRODUKT_VANTA_MS)return null;
 produktLasning??=(async()=>{
  try{
   const rader=await lasVy('zeus_projekt_drift',STYR_V3.drift,q=>q.limit(200));
   produktUrler=new Map(rader.map(r=>[r.project_id,{url:produktSakerUrl(r.url),namn:String(r.projekt||'').split(':')[0]}]));
   produktFelTid=0;
  }catch{produktUrler=null;produktFelTid=Date.now();}
  finally{produktLasning=null;}
  return produktUrler;
 })();
 return produktLasning;
}
// Platshållaren ritas direkt i vyn; produktFyll fyller den när adresserna är lästa.
function produktPlatsHtml(pid){return '<span class="produkt-plats" data-produkt-plats="'+esc(pid)+'"></span>';}
async function produktFyll(){
 const platser=[...document.querySelectorAll('[data-produkt-plats]')];
 if(!platser.length)return;
 const m=await produktLas();
 for(const el of platser){
  if(!el.isConnected)continue;
  const pid=el.dataset.produktPlats,rad=m?.get(pid);
  el.innerHTML=rad?.url
   ?'<button type="button" class="produkt-knapp" data-produkt-oppna="'+esc(pid)+'">Öppna produkten <span aria-hidden="true">↗</span></button>'
   // Ingen produkt än bara när projektets rad är läst och saknar adress; saknas raden är adressen okänd.
   :'<span class="produkt-knapp" role="note" aria-disabled="true">'+(rad?'Ingen produkt än':'Produktens adress okänd')+'</span>';
 }
}
function produktDialog(pid){
 const rad=produktUrler?.get(pid);
 if(!rad?.url)return;
 let d=document.getElementById('produktDialog');
 if(!d){d=document.createElement('dialog');d.id='produktDialog';d.className='produkt-dialog';d.setAttribute('aria-labelledby','produktRubrik');document.body.appendChild(d);}
 const host=new URL(rad.url).host;
 d.innerHTML='<button type="button" class="produkt-stang" data-produkt-stang>Stäng</button>'
  +'<h2 id="produktRubrik">Öppna '+esc(rad.namn||'produkten')+'</h2>'
  +'<p class="dampad">'+esc(host)+'</p>'
  +'<div class="produkt-val">'
  +'<a href="'+esc(rad.url)+'" target="_blank" rel="noopener noreferrer" autofocus><b>Som besökare ↗</b><small>Produkten som den ser ut för en kund just nu.</small></a>'
  +'<div role="note"><b>Som admin</b><small>Produkten har ingen adminingång registrerad än. Zeus behöver bygga den i produkten innan knappen kan öppna den.</small></div>'
  +'<div role="note"><b>Som testkund</b><small>Testläge (testkort, inga riktiga köp) är inte registrerat för produkten än.</small></div>'
  +'</div><p class="dampad" style="font-size:12px">Inga lösenord eller nycklar visas i Kommandobryggan. Du loggar in i produkten själv.</p>';
 d.showModal?.();
 d.querySelector?.('[autofocus]')?.focus?.();
}
// Klick på dialogens egen ram (padding) räknas inte som bakgrund; bara punkter utanför rutan.
function produktUtanfor(d,e){
 const r=d.getBoundingClientRect?.();
 return !r||e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom;
}
document.addEventListener('click',e=>{
 const oppna=e.target.closest?.('[data-produkt-oppna]');
 if(oppna){e.preventDefault();produktDialog(oppna.dataset.produktOppna);return;}
 const d=document.getElementById('produktDialog');
 // Stäng på Stäng-knappen och på klick på bakgrunden (klicket landar då på själva dialogen, utanför innehållet).
 if(e.target.closest?.('[data-produkt-stang]')||(d&&e.target===d&&produktUtanfor(d,e)))d?.close();
});
