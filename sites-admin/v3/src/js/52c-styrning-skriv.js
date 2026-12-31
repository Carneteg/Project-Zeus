// ---------- v3: Styrning → skrivningar ----------
// Varje skrivning gäller projektet och raden som visas, prövas mot args-kontraktet (med
// exclusiveMinimum via utvGiltig), kräver confirm() och räknas klar först när svaret följer
// response-kontraktet och nämner samma projekt, steg eller uppdrag. Databasens spärr (zeus_spärr) visas
// som den är. Ett svar som inte kan bekräftas låser alla nya försök i vyn tills ägaren har läst om läget;
// inget skickas om automatiskt.
const STYR_OBEKRAFTAT='Svaret kunde inte bekräftas. Åtgärden kan ha genomförts. Uppdatera och kontrollera läget före ett nytt försök. Automatisk omsändning är avstängd.';
const styrSparr=e=>String(e?.message||'').includes('zeus_spärr:');
const styrSparrText=e=>String(e?.message||'').split('zeus_spärr:').slice(1).join('zeus_spärr:').trim().slice(0,300)||'Åtgärden nekades.';
const styrFalt=(form,n)=>form.querySelector?.('[name="'+n+'"]');
const styrVarde=(form,n)=>String(styrFalt(form,n)?.value??'').trim();
const styrTalVarde=v=>v===''?NaN:Number(String(v).replace(/\s/g,'').replace(',','.'));
function styrMeddela(t){styrMeddelande=t;const s=$('styrStatus');if(s)s.textContent=t;}
// Bara det projekt som visas kan ändras, och bara när vyn inte är låst.
const styrVisat=()=>styrKan()&&styrData.projekt.data&&styrData.projekt.data.id===styrData.pid?styrData.pid:null;
// Visas Styrning för projektet fortfarande? Byter ägaren projekt eller vy medan ett anrop pågår ska svaret varken
// läsa om det gamla projektet i den nya vyn eller skriva i dess statusrad (samma mönster som blVisas i 59f).
const styrVisasFor=pid=>(!aktuellRutt||aktuellRutt.id==='projekt/styrning')&&(!valtProjekt||valtProjekt===pid);
const styrSteg=id=>styrData?.steg?.data?.find(s=>s.steg_id===id)||null;
// Ett anrop utan bekräftelsefråga. Returnerar {data} när svaret är bekräftat, {sparr} vid databasens spärr.
// Kastar när svaret inte kan bekräftas.
async function styrAnrop(rpc,args,svar,nekad){
 const r=await sb.rpc(rpc,args);
 if(styrSparr(r.error))return {sparr:styrSparrText(r.error)};
 if(r.error&&nekad){const t=nekad(r.error);if(t)return {sparr:t};}
 if(r.error||!svar(r.data))throw new Error('obekräftat');
 return {data:r.data};
}
async function styrSkriv({rpc,args,argsSchema,svarSchema,kontroll,fraga,klart,nekad}){
 const pid=styrVisat();
 if(!pid||!utvGiltig(argsSchema,args)||args.p_projekt!==undefined&&args.p_projekt!==pid)return false;
 if(!confirm(fraga))return false;
 styrUpptagen=true;styrMeddela('Skickar…');
 let ok=false;
 // Svaret gäller alltid projektet pid. Visas ett annat projekt eller en annan vy när det kommer, går beskedet
 // bara som en toast; den vyn ritas om med sina egna data. Ett obekräftat svar låser ändå alla vyer.
 const besked=(t,ocksaToast)=>{if(styrVisasFor(pid)){styrMeddela(t);if(ocksaToast)toast(t);}else toast(t);};
 try{
  const r=await styrAnrop(rpc,args,d=>schemaCheck(svarSchema,d)&&kontroll(d),nekad);
  if(r.sparr){besked(r.sparr,false);return false;}
  besked(typeof klart==='function'?klart(r.data):klart,true);ok=true;return true;
 }catch{styrOsaker=true;besked(STYR_OBEKRAFTAT,false);if(!styrVisasFor(pid))styrMeddelande=STYR_OBEKRAFTAT;return false;}
 finally{
  styrUpptagen=false;
  if(styrVisasFor(pid)){if(ok)await vyStyrning(pid);else await styrRita();}
  else if(styrData&&styrVisasFor(styrData.pid))await styrRita();
 }
}

// ---- paus och återstart (24f, 02 projectPause) ----
async function styrPaus(pausa){
 const p=styrData?.projekt?.data;
 if(!p||styrData.version.data!==true||p.status!==(pausa?'aktiv':'pausad'))return false;
 return styrSkriv({rpc:'zeus_projekt_pausa',args:{p_projekt:p.id,p_pausa:pausa},argsSchema:STYR_V3.pausArgs,svarSchema:STYR_V3.pausSvar,
  kontroll:d=>d.project_id===p.id&&d.status===(pausa?'pausad':'aktiv'),
  fraga:pausa?'Pausa '+p.name+'?\nAllt arbete i projektet stoppas: bygge, marknadsföring, utskick och annonser. Inget raderas, och du kan återstarta projektet när du vill.'
   :'Återstarta '+p.name+'?\nProjektet får ta emot nya uppdrag igen, inom sitt mandat och sin budget.',
  klart:pausa?'Projektet är pausat.':'Projektet är återstartat.'});
}
// ---- mål (24e) ----
async function styrMal(form,taBort=false){
 const pid=styrVisat(),rad=styrData?.mal?.data;
 if(!pid||!rad)return false;
 let args;
 if(taBort){if(rad.mal==null)return false;args={p_projekt:pid,p_mal:null,p_enhet:null,p_kalla:null};}
 else{
  const typ=STYR_MAL_TYPER[styrVarde(form,'kalla')];
  args={p_projekt:pid,p_mal:styrTalVarde(styrVarde(form,'mal')),p_enhet:typ?.enhet,p_kalla:styrVarde(form,'kalla')};
  if(!typ||!Number.isFinite(args.p_mal)||!utvGiltig(STYR_V3.malArgs,args)){styrMeddela('Ange ett tal större än 0 och högst 100 000 000.');return false;}
 }
 return styrSkriv({rpc:'zeus_projektmal_satt',args,argsSchema:STYR_V3.malArgs,svarSchema:STYR_MAL_SVAR,
  kontroll:d=>d.project_id===pid&&(d.mal===null?args.p_mal===null:Number(d.mal)===args.p_mal)&&d.enhet===args.p_enhet&&d.kalla===args.p_kalla,
  fraga:taBort?'Ta bort det mätbara målet? Fritexten i målet finns kvar.':'Sätt målet till '+args.p_mal.toLocaleString('sv-SE')+' '+(args.p_kalla==='besok'?'besök på 30 dagar':'betalda köp via Stripe')+'?',
  klart:taBort?'Det mätbara målet är borttaget.':'Målet är sparat.'});
}
// ---- höj byggbudget och scope (19) ----
async function styrHoj(form){
 const pid=styrVisat(),r=styrData?.forlopp?.data;
 if(!pid||!r)return false;
 // Formuläret bär projektet det ritades för. Byter ägaren projekt medan vyn laddas kan ett gammalt
 // formulär synas; en höjning får bara gälla just det projektet som visas.
 if(form.dataset?.styrProjekt!==pid){styrMeddela('Formuläret hör till ett annat projekt. Ladda om sidan och försök igen.');return false;}
 const args={p_projekt:pid,p_belopp_sek:styrTalVarde(styrVarde(form,'belopp')),p_motivering:styrVarde(form,'motivering')};
 if(!Number.isFinite(args.p_belopp_sek)||!utvGiltig(STYR_V3.hojArgs,args)){styrMeddela('Ange 1–5000 kr och skriv varför (minst 3 tecken).');return false;}
 const ny=Number(r.budget_bygge_sek||0)+args.p_belopp_sek;
 return styrSkriv({rpc:'zeus_projekt_hoj_budget',args,argsSchema:STYR_V3.hojArgs,svarSchema:STYR_V3.hojSvar,kontroll:d=>d.project_id===pid,
  fraga:'Höj byggbudgeten med '+kr(args.p_belopp_sek)+'?\nNy byggbudget blir '+kr(ny)+'. Mandatet ändras inte.\nVarför: '+args.p_motivering,
  klart:d=>'Byggbudgeten är nu '+kr(d.budget_bygge_sek)+'.'});
}
async function styrScope(form){
 const pid=styrVisat();
 if(!pid||!styrData.forlopp.data)return false;
 const utanfor=[...(form.querySelectorAll?.('[name="scope"]:checked')||[])].map(c=>c.value).filter(Boolean),instr=styrVarde(form,'instruktion');
 const args={p_projekt:pid,p_utanfor_scope:utanfor,p_instruktion:instr||null};
 if(!utvGiltig(STYR_V3.scopeArgs,args)){styrMeddela('Scopet är för långt: högst 40 komponenter och 1 000 tecken instruktion.');return false;}
 return styrSkriv({rpc:'zeus_projekt_satt_scope',args,argsSchema:STYR_V3.scopeArgs,svarSchema:STYR_V3.scopeSvar,kontroll:d=>d.project_id===pid,
  fraga:'Spara scopet?\n'+(utanfor.length?'Utanför bygget nu: '+utanfor.join(', '):'Allt i systemkartan ingår.')+(instr?'\nInstruktion: '+instr:''),
  klart:'Scopet är sparat. Agenten följer det från nästa uppdrag.'});
}
// ---- produktkrav (21) ----
async function styrKrav(form){
 const pid=styrVisat();if(!pid)return false;
 const args={p_projekt:pid,p_bestallda:styrRader(styrFalt(form,'bestallda')?.value),p_acceptans:styrRader(styrFalt(form,'acceptans')?.value),p_forslag:styrRader(styrFalt(form,'forslag')?.value),p_kalla:styrVarde(form,'kalla')};
 if(!utvGiltig(STYR_V3.kravArgs,args)){styrMeddela('Ange 1–30 beställda krav och högst 30 acceptanspunkter och förslag, 10–1000 tecken per rad och utan dubbletter. Källan är agaren eller github:ägare/repo#nummer.');return false;}
 return styrSkriv({rpc:'zeus_projekt_satt_produktkrav',args,argsSchema:STYR_V3.kravArgs,svarSchema:STYR_V3.kravSvar,kontroll:d=>d.project_id===pid,
  fraga:'Spara '+args.p_bestallda.length+' beställda krav, '+args.p_acceptans.length+' acceptanspunkter och '+args.p_forslag.length+' förslag för projektet? Mandatets låsta kriterier ändras inte.',
  klart:d=>d.ny?'Produktkraven är sparade som version '+d.version+'. De följer med från nästa bygguppdrag.':'Inget ändrades: samma krav finns redan som version '+d.version+'.'});
}
// ---- mandattillägg (334, K3) ----
// Ägarens knapp: nya handlingar för det visade projektet. Minst en handling krävs, bara de fyra som tillägget tar,
// i fast ordning och utan dubbletter. Databasen nekar utan basmandat och nekar annonser utan annonsbudget; spärren
// visas som den är. Svaret räknas bara när det nämner samma projekt och samma handlingar; därefter läses vyn om.
async function styrTillagg(form){
 const pid=styrVisat(),r=styrData?.drift?.data;
 if(!pid||!r||r.project_id!==pid||!styrData?.tillagg||styrData.tillagg.fel||!Array.isArray(styrData.tillagg.data)||styrData.tillagg.data.length>=STYR_TILLAGG_MAX)return false;
 // Formuläret bär projektet det ritades för. Byter ägaren projekt medan vyn laddas kan ett gammalt formulär synas;
 // ett tillägg kan inte tas bort, så det skickas bara för just det projektet.
 if(form.dataset?.styrProjekt!==pid){styrMeddela('Formuläret hör till ett annat projekt. Ladda om sidan och försök igen.');return false;}
 const valda=[...(form.querySelectorAll?.('[name="mandat"]:checked')||[])].map(c=>String(c.value));
 if(valda.some(v=>!STYR_TILLAGG_HANDLINGAR.includes(v))){styrMeddela('Bara publicera, organiskt, annonser och sälja kan läggas till.');return false;}
 const mandat=STYR_TILLAGG_HANDLINGAR.filter(h=>valda.includes(h));
 if(!mandat.length){styrMeddela('Välj minst en handling.');return false;}
 const kommentar=styrVarde(form,'kommentar');
 const args={p_projekt:pid,p_mandat:mandat,p_kommentar:kommentar||null};
 if(!utvGiltig(STYR_V3.tillaggArgs,args)){styrMeddela('Kommentaren får vara högst 2 000 tecken.');return false;}
 const namn=mandat.map(h=>STYR_MANDAT[h]).join(', ');
 return styrSkriv({rpc:'zeus_projektmandat_tillagg_lagg',args,argsSchema:STYR_V3.tillaggArgs,svarSchema:STYR_V3.tillaggSvar,
  kontroll:d=>d.project_id===pid&&d.mandat.length===mandat.length&&d.mandat.every((h,i)=>h===mandat[i]),
  fraga:'Ge '+(styrData.projekt.data.name||'projektet')+' mandat att: '+namn+'?\nTillägget sparas som ett eget beslut och kan inte ändras eller tas bort. Basmandatet och budgeten ändras inte.'+(kommentar?'\nKommentar: '+kommentar:''),
  klart:'Mandatet är tillagt: '+namn+'.'});
}
// ---- mål och mätkontrakt (466, K1) ----
// Ägarens knapp: sparar intäktsmodell, mått, mål och de sju mätpunkterna för det visade projektet med
// zeus_matmal_466. Inget skickas utan bekräftelse. Funktionen svarar inget (void), så bara ett svar utan fel och
// utan data räknas. Databasens nej börjar med "466:" och visas som det är, utan att låsa vyn.
const STYR_MATMAL_SVAR={type:'null'};
const styrMatmalNekad=e=>{const d=String(e?.message||'').split('466:');const t=d.slice(1).join('466:').trim().slice(0,300);return d.length>1&&t?'Databasen nekade: '+t:null;};
async function styrMatmal(form){
 const pid=styrVisat();
 if(!pid)return false;
 if(form.dataset?.styrProjekt!==pid){styrMeddela('Formuläret hör till ett annat projekt. Ladda om sidan och försök igen.');return false;}
 const kontrakt=Object.fromEntries(STYR_MATMAL_PUNKTER.map(([k])=>[k,styrVarde(form,'k_'+k)]));
 const args={p_projekt:pid,p_modell:styrVarde(form,'modell'),p_matt:styrVarde(form,'matt'),p_mal:styrVarde(form,'mal'),p_kontrakt:kontrakt};
 if(!utvGiltig(STYR_V3.matmalArgs,args)){
  const tom=STYR_MATMAL_PUNKTER.filter(([k])=>!kontrakt[k]).map(([,n])=>n);
  styrMeddela(!Object.hasOwn(STYR_MATMAL_MODELL,args.p_modell)?'Välj hur projektet tar betalt.'
   :!args.p_matt||!args.p_mal?'Fyll i både vad som mäts och målet (högst 200 tecken).'
   :tom.length?'Fyll i alla mätpunkter. Tomma: '+tom.join(', ')+'.':'Mått och mål får vara högst 200 tecken och varje mätpunkt högst 300.');
  return false;
 }
 const namn=styrData.projekt.data.name||'projektet';
 return styrSkriv({rpc:'zeus_matmal_466',args,argsSchema:STYR_V3.matmalArgs,svarSchema:STYR_MATMAL_SVAR,kontroll:()=>true,nekad:styrMatmalNekad,
  fraga:'Spara mål och mätkontrakt för '+namn+'?\nHur projektet tar betalt: '+STYR_MATMAL_MODELL[args.p_modell]+'\nVad som mäts: '+args.p_matt+'\nMålet: '+args.p_mal+'\nDet som redan är sparat skrivs över. Inga spärrar eller budgetar ändras.',
  klart:'Mål och mätkontrakt är sparade för '+namn+'.'});
}
// ---- fastnade uppdrag: Kör igen och höj uppdragets budget (24, 05) ----
function styrFastnat(id){
 const lista=styrData?styrFastnade(styrData):null;
 const x=lista?.find(y=>y.t.id===id)||null;
 if(!x||styrData.forlopp.fel||styrData.infra.fel||styrSaknarRepo(styrData.forlopp.data,styrData.infra.data))return null;
 return x;
}
async function styrKorIgen(id){
 const x=styrFastnat(id);
 if(!x||styrBudgetStopp(x.t,x.f))return false;
 return styrSkriv({rpc:'zeus_felko_atgard',args:{p_task_id:id,p_atgard:'kor_igen'},argsSchema:DRIFT_V3.felkoArgs,svarSchema:DRIFT_V3.felkoSvar,kontroll:d=>d==='kor_igen',
  fraga:'Kör igen: '+uppdragTitel(x.t.goal||x.f.mal)+'?\nUppdraget startas om och kan kosta pengar inom sin budget. Kontrollera först om förra försöket hann göra något.',
  klart:'Uppdraget är köat igen. Köragenten följer budget och mandat.'});
}
async function styrUppdragBudget(form){
 const id=form.dataset.styrTask,x=styrFastnat(id),pid=styrVisat();
 if(!x||!pid||!styrBudgetStopp(x.t,x.f))return false;
 const nu=Number(x.t.budget_sek),ny=styrTalVarde(styrVarde(form,'budget')),args={p_task_id:id,p_atgard:'kor_igen'};
 if(!Number.isFinite(ny)||ny<=0||ny>STYR_UPPDRAG_BUDGET_MAX||Math.abs(ny*100-Math.round(ny*100))>1e-6||Number.isFinite(nu)&&!(ny>nu)){styrMeddela('Ange en ny budget som är högre än '+(Number.isFinite(nu)?kr(nu):'nuvarande')+' och högst '+STYR_UPPDRAG_BUDGET_MAX+' kr, med högst två decimaler.');return false;}
 if(!schemaCheck(DRIFT_V3.felkoArgs,args))return false;
 if(!confirm('Höj budgeten för uppdraget från '+(Number.isFinite(nu)?kr(nu):'okänd')+' till '+kr(ny)+' och kör igen?\n'+uppdragTitel(x.t.goal||x.f.mal)+'\nDet som redan förbrukats räknas in; omförsöket kan kosta upp till mellanskillnaden. Bara det här uppdraget påverkas.'))return false;
 styrUpptagen=true;styrMeddela('Höjer uppdragets budget…');
 let ok=false;
 try{
  const hb=await sb.from('agent_tasks').update({budget_sek:ny}).eq('id',id).eq('status','failed').select('id,budget_sek');
  if(styrSparr(hb.error)){styrMeddela('Budgeten nekades: '+styrSparrText(hb.error));return false;}
  if(hb.error||!Array.isArray(hb.data)||hb.data.length!==1||hb.data[0].id!==id||Number(hb.data[0].budget_sek)!==ny)throw new Error('obekräftat');
  const r=await styrAnrop('zeus_felko_atgard',args,d=>schemaCheck(DRIFT_V3.felkoSvar,d)&&d==='kor_igen');
  if(r.sparr){styrMeddela('Budgeten är höjd till '+kr(ny)+', men Kör igen nekades: '+r.sparr);return false;}
  styrMeddela('Budgeten är höjd till '+kr(ny)+' och uppdraget är köat igen.');toast(styrMeddelande);ok=true;return true;
 }catch{styrOsaker=true;styrMeddela(STYR_OBEKRAFTAT);return false;}
 finally{styrUpptagen=false;if(ok)await vyStyrning(pid);else await styrRita();}
}
// ---- leveranssteg (17) ----
function styrBeslutKontroll(args){return d=>d.steg_id===args.p_steg&&d.lage===args.p_lage&&d.version>args.p_version;}
async function styrStegSkriv(form){
 const typ=form.dataset.styrForm,s=styrSteg(form.dataset.styrSteg);
 if(!s||!styrVisat()||s.project_id!==styrData.pid||String(s.version)!==String(form.dataset.version))return false;
 const v=n=>styrVarde(form,n);
 if(typ==='besluta'||typ==='anta'){
  const anta=typ==='anta',lage=anta?s.lage:v('lage');
  if(anta?!(s.agarbeslutat&&(Object.keys(s.forslag_detaljer||{}).length||(s.forslag_vantar_pa||[]).length)):lage===s.lage||!Object.hasOwn(STYR_LAGE,lage)||s.status==='klar'||s.status==='kvitterad')return false;
  const args={p_steg:s.steg_id,p_lage:lage,p_motivering:v('motivering'),p_version:s.version};
  if(anta)args.p_anta_forslag=true;
  if(!utvGiltig(STYR_V3.beslutaArgs,args)){styrMeddela('Skriv varför med 10–1000 tecken.');return false;}
  return styrSkriv({rpc:'zeus_leveranssteg_besluta',args,argsSchema:STYR_V3.beslutaArgs,svarSchema:STYR_V3.beslutaSvar,kontroll:styrBeslutKontroll(args),
   fraga:anta?'Anta Zeus nya förslag för '+s.titel+'?\nVarför: '+args.p_motivering:'Byt läge för '+s.titel+' till '+STYR_LAGE[lage]+'?\nVarför: '+args.p_motivering,
   klart:d=>anta?'Zeus förslag är antaget (version '+d.version+').':'Steget är nu '+STYR_LAGE[lage].toLocaleLowerCase('sv-SE')+' (version '+d.version+').'});
 }
 if(typ==='komplettera'){
  if(s.status==='klar')return false;
  const args={p_steg:s.steg_id,p_lage:'manuellt_godkant',p_motivering:v('motivering'),p_version:s.version,
   p_detaljer:{ansvarig:v('ansvarig'),instruktion:styrRader(styrFalt(form,'instruktion')?.value),uppskattad_min:styrTalVarde(v('uppskattad_min')),aterkommande:v('aterkommande'),verifiering:v('verifiering')}};
  if(!utvGiltig(STYR_V3.beslutaArgs,args)){styrMeddela('Fyll i ansvarig, instruktion (3–300 tecken per rad), tid 1–1440 min, verifiering och varför (10–1000 tecken).');return false;}
  return styrSkriv({rpc:'zeus_leveranssteg_besluta',args,argsSchema:STYR_V3.beslutaArgs,svarSchema:STYR_V3.beslutaSvar,kontroll:styrBeslutKontroll(args),
   fraga:'Godkänn manuellt arbete för '+s.titel+'?\nAnsvarig: '+args.p_detaljer.ansvarig+'\nCirka '+args.p_detaljer.uppskattad_min+' min '+STYR_ATER[args.p_detaljer.aterkommande]+'\nVarför: '+args.p_motivering,
   klart:d=>'Det manuella arbetet är godkänt med ditt underlag (version '+d.version+').'});
 }
 if(typ==='kvittera'){
  if(!(s.lage==='manuellt_godkant'&&s.redo&&s.status==='oppen'))return false;
  const args={p_steg:s.steg_id,p_faktisk_min:styrTalVarde(v('min')),p_resultat:v('resultat'),p_bevis:v('bevis')||null};
  if(!utvGiltig(STYR_V3.kvitteraArgs,args)){styrMeddela('Ange minuter som heltal 1–1440 och ett resultat på 3–1000 tecken.');return false;}
  return styrSkriv({rpc:'zeus_leveranssteg_kvittera',args,argsSchema:STYR_V3.kvitteraArgs,svarSchema:STYR_V3.kvitteraSvar,kontroll:d=>d.steg_id===s.steg_id,
   fraga:'Kvittera '+s.titel+' som utfört?\n'+args.p_faktisk_min+' min · '+args.p_resultat,klart:'Kvitterat. Tiden räknas som ägartid; steget blir klart när det verifieras.'});
 }
 if(typ==='verifiera'){
  if(!(s.status==='kvitterad'||s.lage==='automatiskt'&&s.status!=='klar'&&s.uppdrag_id&&s.uppdrag_status==='completed'))return false;
  const ok=v('ok')==='1',args={p_steg:s.steg_id,p_ok:ok,p_hur:v('hur')};
  if(!utvGiltig(STYR_V3.verifieraArgs,args)){styrMeddela('Skriv hur du kontrollerade med 3–300 tecken.');return false;}
  return styrSkriv({rpc:'zeus_leveranssteg_verifiera',args,argsSchema:STYR_V3.verifieraArgs,svarSchema:STYR_V3.verifieraSvar,kontroll:d=>d.steg_id===s.steg_id&&d.status===(ok?'klar':'oppen'),
   fraga:(ok?'Verifiera att '+s.titel+' är utfört?':'Underkänn '+s.titel+'? Steget öppnas igen.')+'\n'+args.p_hur,
   klart:d=>ok?'Steget är klart'+(d.avblockerade.length?'; '+d.avblockerade.length+' steg kan nu utföras.':'.'):'Underkänt. Steget är öppet igen.'});
 }
 if(typ==='koppla'){
  const task=v('task'),u=styrData.uppdrag.data?.rader.find(t=>t.id===task&&t.projekt_id===styrData.pid&&!STYR_MISSLYCKAD.includes(t.status));
  if(!u||s.lage!=='automatiskt'||s.status==='klar'||s.uppdrag_id&&!STYR_MISSLYCKAD.includes(s.uppdrag_status))return false;
  const args={p_steg:s.steg_id,p_task:task};
  return styrSkriv({rpc:'zeus_leveranssteg_koppla_uppdrag',args,argsSchema:STYR_V3.kopplaArgs,svarSchema:STYR_V3.kopplaSvar,kontroll:d=>d.steg_id===s.steg_id&&d.task_id===task,
   fraga:'Koppla uppdraget '+(u.goal||task)+' till '+s.titel+'?',klart:'Uppdraget är kopplat. Steget kan verifieras när uppdraget är slutfört.'});
 }
 return false;
}
async function styrPeriod(id,period){
 const s=styrSteg(id);
 if(!s||s.status!=='klar'||s.aterkommande==='engang'||s.lage==='blockerat'||period!==s.period+1)return false;
 const args={p_steg:id,p_period:period};
 return styrSkriv({rpc:'zeus_leveranssteg_ny_period',args,argsSchema:STYR_V3.periodArgs,svarSchema:STYR_V3.periodSvar,kontroll:d=>d.steg_id===id&&d.period===period,
  fraga:'Öppna period '+period+' av '+s.titel+'? Tidigare kvitton står kvar.',klart:d=>d.ny?'Period '+d.period+' är öppen.':'Period '+d.period+' var redan öppen.'});
}
// Ett eller alla förslag med en bekräftelse. Varje steg prövas mot sin version; ett steg som ändrats
// under tiden nekas av databasen och hoppas över. Ett obekräftat svar stoppar resten och låser vyn.
// Knappen bär projektet den ritades för, samma projektvakt som mandattillägg och budgethöjning.
async function styrGodkannForslag(id,knappsProjekt){
 const pid=styrVisat();if(!pid)return false;
 if(knappsProjekt!==pid){styrMeddela('Knappen hör till ett annat projekt. Ladda om sidan och försök igen.');return false;}
 const val=(styrData.steg.data||[]).filter(styrHarForslag).filter(s=>!id||s.steg_id===id);
 if(!val.length)return false;
 const lista=val.map(s=>({s,args:{p_steg:s.steg_id,p_lage:s.foreslaget_lage,p_motivering:styrAutoMotivering(s.foreslaget_lage),p_version:s.version}}));
 if(lista.some(x=>!utvGiltig(STYR_V3.beslutaArgs,x.args)))return false;
 if(!confirm('Godkänn Zeus förslag?\n\n'+val.map(s=>'• '+s.titel+': '+(STYR_LAGE[s.foreslaget_lage]||s.foreslaget_lage)).join('\n')+'\n\nAutomatiska steg startar; manuella steg blir dina med Zeus instruktion.'))return false;
 styrUpptagen=true;styrMeddela('Godkänner…');
 let n=0;const fel=[];
 try{
  for(const {s,args} of lista){
   const r=await styrAnrop('zeus_leveranssteg_besluta',args,d=>schemaCheck(STYR_V3.beslutaSvar,d)&&styrBeslutKontroll(args)(d));
   if(r.sparr)fel.push(s.titel+': '+r.sparr);else n++;
  }
  styrMeddela((n?n+' steg godkända enligt Zeus förslag.':'Inget steg godkändes.')+(fel.length?' Inte godkända: '+fel.join('; ')+'.':''));toast(styrMeddelande);
 }catch{styrOsaker=true;styrMeddela((n?n+' steg godkändes. ':'')+STYR_OBEKRAFTAT);}
 finally{styrUpptagen=false;if(!styrOsaker)await vyStyrning(pid);else await styrRita();}
 return !styrOsaker&&n>0;
}
// Låset släpps först när läget är omläst och ägaren intygar att den tidigare åtgärden är kontrollerad.
async function styrKontrollerat(){
 if(!styrOsaker||!styrData)return;
 await vyStyrning(styrData.pid);
 if(confirm('Läget är nu omläst. Har du kontrollerat om den tidigare åtgärden redan genomförts? Gör inget nytt försök om läget fortfarande är oklart.')){styrOsaker=false;styrMeddela('');await styrRita();}
}

async function styrPlanSparra(form){
 const pid=styrVisat();
 if(!pid||!styrVisasFor(pid)||form.dataset.styrProjekt!==pid)return false;
 const p=styrPlanSparrKandidat(styrData);
 if(!p||form.dataset.styrPlan!==p.id||form.dataset.version!==String(p.version)){
  styrMeddela('Byggplanen har ändrats. Läs om läget innan du spärrar en plan.');
  return false;
 }
 const args={p_plan:p.id,p_orsak:styrVarde(form,'orsak')};
 if(!utvGiltig(STYR_V3.planSparrArgs,args)){styrMeddela('Ange en orsak med 3–500 tecken. Inget skickades.');return false;}
 return styrSkriv({rpc:'zeus_byggplan_sparra',args,argsSchema:STYR_V3.planSparrArgs,svarSchema:STYR_V3.planSparrSvar,
  kontroll:r=>r.project_id===pid&&r.plan_id===p.id&&r.status==='sparrad',
  fraga:'Spärra byggplan version '+p.version+' för '+styrData.projekt.data.name+'?\nProjektet förblir aktivt. Ingen ny del startar från planen. Pågående byggen eller granskningar avbryts inte.',
  klart:r=>'Byggplan version '+p.version+' är spärrad. Projektet pausades inte.'+(r.ordrar_pagar?' Pågående delar avbröts inte.':'')});
}
async function styrFormular(form){
 const typ=form.dataset.styrForm;
 if(typ==='mal')return styrMal(form);
 if(typ==='hoj')return styrHoj(form);
 if(typ==='scope')return styrScope(form);
 if(typ==='krav')return styrKrav(form);
 if(typ==='tillagg')return styrTillagg(form);
 if(typ==='matmal')return styrMatmal(form);
 if(typ==='ubudget')return styrUppdragBudget(form);
 if(typ==='plansparr')return styrPlanSparra(form);
 if(['besluta','anta','komplettera','kvittera','verifiera','koppla'].includes(typ))return styrStegSkriv(form);
 return false;
}
async function styrAtgard(t){
 const d=t.dataset;
 if(d.styrAtgard==='kontrollerat')return styrKontrollerat();
 if(!styrKan())return false;
 if(d.styrAtgard==='paus')return styrPaus(d.pausa==='true');
 if(d.styrAtgard==='malbort')return styrMal(null,true);
 if(d.styrAtgard==='korigen')return styrKorIgen(d.task);
 if(d.styrAtgard==='period')return styrPeriod(d.steg,Number(d.period));
 if(d.styrAtgard==='godkann')return styrGodkannForslag(d.steg,d.styrProjekt);
 if(d.styrAtgard==='godkann-alla')return styrGodkannForslag(null,d.styrProjekt);
 return false;
}
document.addEventListener('submit',e=>{const f=e.target?.closest?.('[data-styr-form]');if(!f)return;e.preventDefault();if(styrKan())styrFormular(f);});
document.addEventListener('click',e=>{const t=e.target?.closest?.('[data-styr-atgard]');if(!t||t.disabled)return;styrAtgard(t);});
