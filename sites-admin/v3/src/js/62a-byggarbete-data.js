// Byggarbete: återanvänd Kommandobryggans ägarläsningar och deras kontrakt.
// En lyckad tom läsning är []; en nekad eller ogiltig läsning är null.
const BYGGARBETE_SYNK_MAX=200; // 147: högst 200 rader i GitHub-synkens ögonblicksbild.

async function byggarbeteLas(){
 const [pagar,arbete,handelser,projekt,roadmap]=(await Promise.allSettled([
  lasVy('zeus_pagar_nu',HEM_PAGAR_SCHEMA,q=>q.order('uppdaterad_at',{ascending:false})),
  lasVy('zeus_arbetslage',VANTAR_ARBETE_SCHEMA,q=>q.eq('kalla','github').order('ordning').limit(BYGGARBETE_SYNK_MAX+1)),
  lasVy('zeus_kodhandelser',KH_V3.rad,q=>q.order('tid',{ascending:false}).order('id',{ascending:false}).limit(12)),
  lasProjektLage().then(karta=>karta===null?null:[...karta.values()]),
  lasRoadmap()
 ])).map(r=>r.status==='fulfilled'&&Array.isArray(r.value)&&r.value.every(Boolean)?r.value:null);
 return {
  pagar,
  arbete:arbete?.length>BYGGARBETE_SYNK_MAX?null:arbete,
  handelser,
  projekt,
  roadmap,
  lastAt:new Date().toISOString()
 };
}
