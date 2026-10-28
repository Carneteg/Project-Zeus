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
var projektMalCache={},projektMalLaddar=new Set(),projektMalSparar=new Set(),projektMalMeddelande={pid:null,text:''};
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
  // En ändring i taget per projekt: annars kan ett långsamt anrop bli klart efter ett senare och skriva över det.
  if(projektMalSparar.has(pid)){projektMalMeddelande={pid,text:'Målet sparas, vänta tills det är klart.'};projektRitaOmBevaraFokus();return;}
  const nu=projektMalLas(pid)?.rad;
  // Två mätbara källor: betalda köp via Stripe eller besök via besöksräknaren. Finns ett mål kan det
  // också tas bort (0); då anropas funktionen med p_mal null och fritexten finns kvar.
  const harMal=nu?.mal!=null;
  const val=prompt('Vad ska målet mäta? Skriv 1 för betalda köp (Stripe) eller 2 för besök (besöksräknaren, 30 dagar).'+(harMal?' Skriv 0 för att ta bort det mätbara målet.':''),nu?.kalla==='besok'?'2':'1');
  if(val==null||!val.trim())return;
  let args;
  if(harMal&&val.trim()==='0'){
    if(!confirm('Ta bort det mätbara målet? Fritexten i målet finns kvar.'))return;
    args={p_projekt:pid,p_mal:null,p_enhet:null,p_kalla:null};
  }else{
    const typ=PROJEKT_MAL_TYPER[val.trim()];
    if(!typ){projektMalMeddelande={pid,text:harMal?'Skriv 0, 1 eller 2.':'Skriv 1 eller 2.'};projektRitaOmBevaraFokus();return;}
    const svar=prompt(typ.fraga,harMal&&nu.kalla===typ.kalla?String(nu.mal):'');
    if(svar==null||!svar.trim())return;
    args={p_projekt:pid,p_mal:Number(svar.trim().replace(/\s/g,'').replace(',','.')),p_enhet:typ.enhet,p_kalla:typ.kalla};
    if(args.p_mal==null||!schemaCheck(RPC_SCHEMAS['zeus_projektmal_satt.args.schema'],args)){projektMalMeddelande={pid,text:'Ange ett tal större än 0.'};projektRitaOmBevaraFokus();return;}
  }
  if(!schemaCheck(RPC_SCHEMAS['zeus_projektmal_satt.args.schema'],args)){projektMalMeddelande={pid,text:'Målet sparades inte: ogiltiga uppgifter.'};projektRitaOmBevaraFokus();return;}
  projektMalSparar.add(pid);
  try{
    const r=await sb.rpc('zeus_projektmal_satt',{p_projekt:args.p_projekt,p_mal:args.p_mal,p_enhet:args.p_enhet,p_kalla:args.p_kalla});
    if(r.error)throw r.error;
    projektMalMeddelande={pid,text:args.p_mal==null?'Det mätbara målet är borttaget.':'Målet är sparat.'};
  }catch(e){projektMalMeddelande={pid,text:'Målet sparades inte: '+String(e?.message||'okänt fel').replace(/^.*zeus_spärr:\s*/,'').slice(0,200)};}
  finally{projektMalSparar.delete(pid);}
  delete projektMalCache[pid];projektRitaOmBevaraFokus();
}
document.addEventListener('click',e=>{
  const b=e.target?.closest?.('[data-pj-mal]');if(!b)return;
  projektMalSatt(b.dataset.pjMal);
});
// ---------- End projektets mätbara mål ----------
