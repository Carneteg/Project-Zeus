// Byggarbete: återanvänd Kommandobryggans ägarläsningar och deras kontrakt.
// En lyckad tom läsning är []; en nekad eller ogiltig läsning är null.
const BYGGARBETE_SYNK_MAX=200; // 147: högst 200 rader i GitHub-synkens ögonblicksbild.

async function byggarbeteLasKalla(las){
 const kontroll=typeof AbortController==='function'?new AbortController():null;
 let timer;
 try{
  const grans=new Promise(klar=>{
   timer=setTimeout(()=>{klar(null);kontroll?.abort();},LASRYTM.TIDSGRANS_MS);
  });
  const rader=await Promise.race([grans,Promise.resolve().then(()=>las(kontroll?.signal))]);
  return Array.isArray(rader)&&rader.every(Boolean)?rader:null;
 }catch{return null;}
 finally{clearTimeout(timer);}
}

async function byggarbeteLas(){
 const [pagar,arbete,handelser,projekt,roadmap]=await Promise.all([
  byggarbeteLasKalla(signal=>lasVy('zeus_pagar_nu',HEM_PAGAR_SCHEMA,q=>q.order('uppdaterad_at',{ascending:false}),signal)),
  byggarbeteLasKalla(signal=>lasVy('zeus_arbetslage',VANTAR_ARBETE_SCHEMA,q=>q.eq('kalla','github').order('ordning').limit(BYGGARBETE_SYNK_MAX+1),signal)),
  byggarbeteLasKalla(signal=>lasVy('zeus_kodhandelser',KH_V3.rad,q=>q.order('tid',{ascending:false}).order('id',{ascending:false}).limit(12),signal)),
  // Den avgränsade projektläsningen uppdaterar inte andra vyers gemensamma projektläge.
  byggarbeteLasKalla(async signal=>{
   const karta=await lasProjektLageKalla(signal);
   return karta===null?null:[...karta.values()];
  }),
  byggarbeteLasKalla(lasRoadmap)
 ]);
 return {
  pagar,
  arbete:arbete?.length>BYGGARBETE_SYNK_MAX?null:arbete,
  handelser,
  projekt,
  roadmap,
  lastAt:new Date().toISOString()
 };
}
