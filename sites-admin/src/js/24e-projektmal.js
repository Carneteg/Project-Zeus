// ---------- Projektets mätbara mål ----------
// Tobias 2026-10-27: ett mätbart mål i projektets sidhuvud, med Stripe som första källa (migration 171).
// Läser vyn zeus_projekt_mal och sätter målet med zeus_projektmal_satt (bara ägaren). Sidhuvudet (24c)
// ritar texten med projektMalText och läser bara; skrivningen ligger här.
RPC_SCHEMAS['zeus_projektmal_satt.args.schema']=@contract("rpc/zeus_projektmal_satt.args.schema.json");
const PROJEKT_MAL_SCHEMA=@contract("views/zeus_projekt_mal.row.schema.json");
const PROJEKT_MAL_TYPER={
  '1':{enhet:'betalda_kop',kalla:'stripe',fraga:'Hur många betalda köp via Stripe är målet för projektet?'},
  '2':{enhet:'besokare',kalla:'besok',fraga:'Hur många besök på 30 dagar är målet för projektet?'}};
// var, inte const/let: sidhuvudet kan ritas medan skriptet laddas, innan den här modulen har körts.
var projektMalCache={},projektMalLaddar=new Set(),projektMalMeddelande={pid:null,text:''};
// Målet läses per projekt och sparas en minut. Saknas vyn (171 inte i drift) eller svaret inte följer
// kontraktet visar sidhuvudet bara fritexten, utan något tal.
function projektMalLas(pid){
  if(!projektMalCache)return null;
  const c=projektMalCache[pid];
  if(c&&Date.now()-c.at<60000)return c;
  if(!projektMalLaddar.has(pid)&&typeof sb!=='undefined'&&sb){
    projektMalLaddar.add(pid);
    (async()=>{
      try{
        const r=await sb.from('zeus_projekt_mal').select('*').eq('project_id',pid).limit(1);
        if(r.error||!Array.isArray(r.data)||r.data.some(x=>!schemaCheck(PROJEKT_MAL_SCHEMA,x)))throw Error('mal');
        projektMalCache[pid]={at:Date.now(),rad:r.data[0]||null};
      }catch{projektMalCache[pid]={at:Date.now(),fel:true};}
      finally{projektMalLaddar.delete(pid);if(typeof aktivtProjekt==='function'&&aktivtProjekt()===pid)projektRitaOmBevaraFokus();}
    })();
  }
  return c||null;
}
async function projektMalSatt(pid){
  const nu=projektMalLas(pid)?.rad;
  // Två mätbara källor: betalda köp via Stripe eller besök via besöksräknaren.
  const val=prompt('Vad ska målet mäta? Skriv 1 för betalda köp (Stripe) eller 2 för besök (besöksräknaren, 30 dagar).',nu?.kalla==='besok'?'2':'1');
  if(val==null||!val.trim())return;
  const typ=PROJEKT_MAL_TYPER[val.trim()];
  if(!typ){projektMalMeddelande={pid,text:'Skriv 1 eller 2.'};projektRitaOmBevaraFokus();return;}
  const svar=prompt(typ.fraga,nu?.mal!=null&&nu.kalla===typ.kalla?String(nu.mal):'');
  if(svar==null||!svar.trim())return;
  const args={p_projekt:pid,p_mal:Number(svar.trim().replace(/\s/g,'').replace(',','.')),p_enhet:typ.enhet,p_kalla:typ.kalla};
  if(!schemaCheck(RPC_SCHEMAS['zeus_projektmal_satt.args.schema'],args)){projektMalMeddelande={pid,text:'Ange ett tal större än 0.'};projektRitaOmBevaraFokus();return;}
  try{
    const r=await sb.rpc('zeus_projektmal_satt',{p_projekt:args.p_projekt,p_mal:args.p_mal,p_enhet:args.p_enhet,p_kalla:args.p_kalla});
    if(r.error)throw r.error;
    projektMalMeddelande={pid,text:'Målet är sparat.'};
  }catch(e){projektMalMeddelande={pid,text:'Målet sparades inte: '+String(e?.message||'okänt fel').replace(/^.*zeus_spärr:\s*/,'').slice(0,200)};}
  delete projektMalCache[pid];projektRitaOmBevaraFokus();
}
document.addEventListener('click',e=>{
  const b=e.target?.closest?.('[data-pj-mal]');if(!b)return;
  projektMalSatt(b.dataset.pjMal);
});
// ---------- End projektets mätbara mål ----------
