// ---------- v3: läsrytm (glesare läsning, Tobias 2026-11-25: "ja glesare läsning") ----------
// 2026-11-25 08:34–10:00 svarade databasen inte: Disk IO-budgeten var slut, och en webbläsare med flera öppna
// flikar läste om och om igen (Cockpit läste ~35 källor var fjärde sekund, övriga vyer var tjugonde).
// All periodisk läsning i sidan går därför genom slingorna här, med fyra regler:
//  1. inget läses medan fliken är dold; när den syns igen läses varje slinga en gång, om dess senaste läsning
//     är äldre än intervallet,
//  2. den öppna vyn läses högst var 30:e sekund (VY_MS), läsningar i bakgrunden högst var 5:e minut (BAKGRUND_MS),
//  3. en slinga startar aldrig en ny läsning medan den förra pågår (samma källa läses inte parallellt),
//  4. ger databasen fel (5xx som 522, 408, 429 eller nätverksfel) eller tar läsningen längre än TIDSGRANS_MS,
//     väntar slingan 60 s, 120 s, 240 s … högst 10 minuter, tills en läsning går igenom.
// Vyerna ritas med samma kod som förut; bara hur ofta de läses ändras. Skrivningar rörs inte.
const LASRYTM={VY_MS:30000,BAKGRUND_MS:300000,FEL_MS:60000,FEL_MAX_MS:600000,TIDSGRANS_MS:20000,TICK_MS:5000};
// Databasens svar räknas där alla sb.from och sb.rpc går ut: PostgREST-klientens fetch. Bara statusen läses.
const LAS_HALSA={fel:0};
(()=>{
 const rest=typeof sb!=='undefined'?sb?.rest:null;
 if(!rest||typeof rest.fetch!=='function')return;
 const f=rest.fetch;
 rest.fetch=async(...a)=>{
  try{const r=await f(...a);if(r&&(r.status>=500||r.status===408||r.status===429))LAS_HALSA.fel++;return r;}
  catch(e){LAS_HALSA.fel++;throw e;}
 };
})();
const LAS_SLINGOR=[];
// kor() returnerar ett löfte för läsningen, eller undefined om den avstår just nu (t.ex. medan ägaren skriver);
// då försöker slingan igen vid nästa tick utan att något räknas som läst.
function lasSlinga(namn,intervallMs,kor){const s={namn,intervall:intervallMs,kor,senast:0,nasta:0,fel:0,pagar:null};LAS_SLINGOR.push(s);return s;}
function lasVantan(s){return s.fel?Math.min(LASRYTM.FEL_MAX_MS,Math.max(LASRYTM.FEL_MS,s.intervall)*2**(s.fel-1)):s.intervall;}
// En läsning som gjorts utanför slingan (vybyte) räknas som slingans senaste.
function lasStampla(s){s.senast=Date.now();s.nasta=s.senast+lasVantan(s);}
function lasSlingaKor(s){
 const t0=Date.now();
 if(s.pagar||t0<s.nasta)return null;
 const fore=LAS_HALSA.fel;
 let p;
 try{p=s.kor();}catch(e){p=Promise.reject(e);}
 if(p===undefined||p===null||p===false)return null;
 s.senast=t0;
 const klar=Promise.resolve(p).then(()=>false,()=>true).then(kastade=>{
  const slut=Date.now();
  s.fel=kastade||LAS_HALSA.fel>fore||slut-t0>LASRYTM.TIDSGRANS_MS?s.fel+1:0;
  s.nasta=slut+lasVantan(s);
  if(s.pagar===klar)s.pagar=null;
 });
 s.pagar=klar;
 return klar;
}
function lasTick(){
 if(typeof document!=='undefined'&&document.hidden)return;
 for(const s of LAS_SLINGOR)lasSlingaKor(s);
}
if(typeof setInterval==='function')setInterval(lasTick,LASRYTM.TICK_MS);
// Fliken syns igen: det som är äldre än sitt intervall (och inte väntar efter fel) läses en gång, direkt.
if(typeof document!=='undefined'&&typeof document.addEventListener==='function')document.addEventListener('visibilitychange',()=>{if(!document.hidden)lasTick();});
