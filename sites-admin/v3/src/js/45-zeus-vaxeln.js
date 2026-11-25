// ---------- v3: Zeus · systemet → Växeln och leverantörer ----------
// Nycklar och kopplingar (zeus_key_ui_state, nyckelkontroll, zeus_save_workspace_secret, zeus_nyckel_till_arbetsyta,
// zeus_nyckel_byt_varde) och växelns läge
// (rekommendationer, routning, godkända modeller, statistik, modellås, leverantörer, dagens priser, logg).
// Samma kontrakt och regler som nuvarande sida (01-keys.js). Ett nyckelvärde visas aldrig: fältet töms
// innan anropet väntas in, och bara metadata (namn, sista fyra tecken, status) kommer tillbaka.
const V3_NYCKEL={
 ui:@contract("rpc/zeus_key_ui_state.response.schema.json"),
 spara:@contract("rpc/zeus_save_workspace_secret.args.schema.json"),
 sparat:@contract("rpc/zeus_save_workspace_secret.response.schema.json"),
 // 248: kopiera en modellnyckel till fler arbetsytor (samma Vault-post på serversidan; inget värde i webbläsaren).
 kopiera:@contract("rpc/zeus_nyckel_till_arbetsyta.args.schema.json"),
 kopierat:@contract("rpc/zeus_nyckel_till_arbetsyta.response.schema.json"),
 // 248: Ersätt nyckel byter värdet för hela nyckelgruppen, i alla arbetsytor som delar nyckeln.
 byt:@contract("rpc/zeus_nyckel_byt_varde.args.schema.json"),
 bytt:@contract("rpc/zeus_nyckel_byt_varde.response.schema.json"),
 version:@contract("rpc/zeus_contract_version.response.schema.json"),
 kontroll:@contract("nyckelkontroll/request.schema.json"),
 // Svaret prövas mot sina obligatoriska fält (contracts/nyckelkontroll/response.schema.json); kontraktets
 // beskrivning bäddas inte in eftersom sidan aldrig får nämna serverroller.
 kontrollSvar:{type:'object',required:['contract_version','kontrollerade'],properties:{contract_version:{const:2},kontrollerade:{type:'integer',minimum:0}}}
};
const V3_VAXEL={
 rek:@contract("views/zeus_vaxel_rekommendation.row.schema.json"),
 routing:@contract("views/zeus_routing.row.schema.json"),
 godk:@contract("views/zeus_modell_godkannande.row.schema.json"),
 prov:@contract("views/zeus_provbank_senaste.row.schema.json"),
 stat:@contract("views/zeus_vaxel_statistik.row.schema.json"),
 las:@contract("views/zeus_model_locks.row.schema.json"),
 lev:@contract("views/zeus_providers.row.schema.json"),
 pris:@contract("views/zeus_model_prices_idag.row.schema.json"),
 logg:@contract("views/zeus_vaxel_log.row.schema.json"),
 forstArgs:@contract("rpc/zeus_routing_satt_forst.args.schema.json"),
 forstSvar:@contract("rpc/zeus_routing_satt_forst.response.schema.json"),
 // 201: budget per modell (prognos per byggdel, månadstak, förbrukat och kvar).
 budget:@contract("views/zeus_modell_budget_status.row.schema.json"),
 budgetArgs:@contract("rpc/zeus_modell_budget_satt.args.schema.json"),
 budgetSvar:@contract("rpc/zeus_modell_budget_satt.response.schema.json")
};
let budgetLast=false;   // ett obekräftat svar låser taken tills sidan har laddats om
// Samma listor som 01-keys.js; test-v3-vaxeln kräver att de är lika.
const NYCKEL_LEVERANTORER={"anthropic":"Anthropic (Claude)","openai":"OpenAI (GPT)","gemini_aistudio":"Google Gemini (AI Studio)","gemini_vertex_eu":"Google Gemini (Vertex AI, EU)","moonshot":"Moonshot (Kimi K3)","mistral":"Mistral (EU)","jev":"Jev (TypeSafe AI)","deepseek":"DeepSeek (V4.1 Flash)","xiaomi_mimo":"Xiaomi MiMo (V2.6-Pro)","stripe":"Stripe","github":"GitHub-token","supabase":"Supabase","instantly":"Instantly (utskick)","vercel":"Vercel","other":"Annan hemlighet"};
const NYCKEL_TJANSTER=['github','supabase','vercel','stripe','instantly'];
const NYCKEL_TIPS={github:'Kod, issues och leveranser till Zeus-repot.',supabase:'Databas, Vault och Edge Functions.',vercel:'Publicering och projektkopplingar.',stripe:'Betalningar och verifierade intäkter.',instantly:'Utskick och svarshantering.',deepseek:'Billig arbetare för stora volymer och asynkrona jobb: klassa, sammanfatta, skriva, koda-liten. Utanför EU tillåtet. Kunddata och personuppgifter tillåtna (Tobias 2026-11-06: "inga begränsningar", 241); aldrig nycklar och aldrig las-stor.',xiaomi_mimo:'Komplexa uppgifter och stor kontext: koda-stor och granskning av en annan leverantörs bygge. Utanför EU tillåtet. Kunddata och personuppgifter tillåtna (Tobias 2026-11-06: "inga begränsningar", 241); aldrig nycklar och aldrig las-stor.'};
// 303 (#516): deepinfra, nebius, composio, glasser och qodo är borttagna. Läskontrakten godtar dem fortfarande, eftersom
// raderna finns i drift tills migrationen har körts (och igen efter en rollback); de går inte att välja eller spara.
const NYCKEL_UTGANGNA=['deepinfra','nebius','composio','glasser','qodo'];
const NYCKEL_MODELLER=V3_NYCKEL.ui.properties.providers.items.properties.id.enum.filter(p=>!NYCKEL_UTGANGNA.includes(p));
const NYCKEL_UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
let nyckelLage=null,nyckelUpptagen=false,vaxelData=null;
// Återkoppling vid raden (510): kontrollen får en tidsgräns så att nyckelUpptagen aldrig fastnar, och resultatet
// (status, tid och probens detaljtext) sparas per nyckel-id så att det överlever omritningen av vyn.
const NYCKEL_TIDSGRANS_MS=30000;
const NYCKEL_KONTROLLTEXT={fungerar:'Fungerar',fel_nyckel:'Fel nyckel',saldo_slut:'Saldo slut',okant:'Okänd status'};
const nyckelSvar={};
// Kontroller som pågår, per nyckel-id ('alla' för Kontrollera alla). Omritningen var 20:e sekund (10-rutter.js)
// kan landa mitt i ett anrop; då ritas knappen spärrad med Kontrollerar…, inte som en klickbar knapp som ignoreras.
const nyckelPagar=new Set();
// 248: Kopiera till arbetsyta. Valet (nyckel, arbetsytor, begärans id) ligger utanför vyn så att omritningen inte
// tappar det; samma begärans id används tills kopieringen är bekräftad, så att ett nytt försök inte kopierar två gånger.
let nyckelKopiera=null;
// Detaljtexten är bara information. Allt som liknar ett nyckelvärde (långa teckenföljder, kända nyckelprefix,
// Bearer-huvuden, PEM-block) ersätts innan det visas, och texten kortas.
const rensaDetalj=t=>String(t??'').replace(/-----BEGIN[\s\S]*/g,'[dolt]').replace(/\b(Bearer|Basic)\s+\S+/gi,'$1 [dolt]').replace(/\b(?:sk|pk|rk|ghp|gho|ghs|ghu|xox[a-z])[-_][A-Za-z0-9_-]{6,}/g,'[dolt]').replace(/AIza[\w-]{6,}/g,'[dolt]').replace(/[A-Za-z0-9_\-+/=]{20,}/g,'[dolt]').replace(/\s+/g,' ').trim().slice(0,200);
// Tidsgränsen rensas när anropet svarar, så att ingen timer ligger kvar efter en klar kontroll.
const medTidsgrans=(starta,ms)=>new Promise((klar,nej)=>{const t=setTimeout(()=>nej(new Error('tidsgrans')),ms);const sluta=f=>v=>{clearTimeout(t);f(v);};try{Promise.resolve(starta()).then(sluta(klar),sluta(nej));}catch(e){sluta(nej)(e);}});
function rensaNyckellage(data,wid){
 if(!schemaCheck(V3_NYCKEL.ui,data))throw new Error('Nyckelregistret följer inte kontraktet');
 if(data.workspaces.some(w=>!NYCKEL_UUID.test(w.id))||data.keys.some(k=>!NYCKEL_UUID.test(k.id)||!data.workspaces.some(w=>w.id===k.workspace_id)))throw new Error('Nyckelregistret har oväntade kopplingar');
 const ws=data.workspaces.filter(w=>w.id===wid),namn=new Set(ws.map(w=>w.name));
 // Andra arbetsytor (248): id, namn, tillåtna leverantörer och deras gällande modellnycklar (namn och sista fyra, så att
 // kopieringen kan säga vilken nyckel som gäller efteråt). Inga tjänstehemligheter.
 const andra=data.workspaces.filter(w=>w.id!==wid).map(w=>({id:w.id,name:w.name,allowed_providers:w.allowed_providers,har:[...new Set(data.keys.filter(k=>k.workspace_id===w.id).map(k=>k.provider))],nycklar:data.keys.filter(k=>k.workspace_id===w.id&&NYCKEL_MODELLER.includes(k.provider)&&!k.superseded).map(k=>({id:k.id,provider:k.provider,label:k.label,last4:k.last4,shared_with:k.shared_with||[]}))}));
 return {providers:data.providers,workspaces:ws,andra,keys:data.keys.filter(k=>k.workspace_id===wid),audit:data.audit.filter(a=>namn.has(a.workspace_name))};
}
// Status och Kontrollera gäller bara nycklar som inte är ersatta; för en modellnyckel bara den gällande, den som
// växeln använder (248). En äldre, ersatt nyckel som fungerar får aldrig visa leverantören som fungerande.
function nyckelStatus(lage,p){
 const ejErsatta=lage.keys.filter(k=>k.provider===p&&!k.superseded),g=NYCKEL_MODELLER.includes(p)?gallandeNyckel(lage,p):null;
 const rader=g?[g]:ejErsatta;
 if(!rader.length)return {state:'saknas',text:'Saknas',klass:'hog'};
 if(p==='jev'&&rader.some(k=>k.status==='working'))return {state:'ok',text:'Nyckel verifierad',klass:'projekt'};
 if(rader.some(k=>k.status==='working'))return {state:'ok',text:'Fungerar',klass:'projekt',tid:rader.map(k=>k.checked_at).filter(Boolean).sort().pop()};
 const r=rader.find(k=>k.status&&k.status!=='checking')||rader[0];
 return {state:'problem',id:r.id,status:r.status,text:{invalid:'Fel nyckel',exhausted:'Saldo slut',pending_budget:'Väntar på budget',unknown:'Okänd status',checking:'Kontrolleras'}[r.status]||'Åtgärd krävs',klass:r.status==='invalid'||r.status==='exhausted'?'fel':'hog',tid:r.checked_at};
}
// En nyckel kan sparas innan leverantören är aktiv eller ens registrerad (225): samma regel som
// zeus_save_workspace_secret. Bara en registrerad leverantör som ingen arbetsyta tillåter spärras.
const tillaten=(lage,p)=>{const x=lage.providers.find(y=>y.id===p);return !NYCKEL_MODELLER.includes(p)||!x||lage.workspaces.some(w=>w.allowed_providers.includes(p));};
const nyckelNot=(lage,p)=>{if(!NYCKEL_MODELLER.includes(p))return '';const x=lage.providers.find(y=>y.id===p);if(!x)return ' (aktiveras när migrationen är i drift)';if(!tillaten(lage,p))return ' (inte tillåten)';return x.active?'':' (inaktiv – nyckeln sparas, aktivera i Växeln)';};
// 248: den gällande nyckeln för en leverantör i arbetsytan: aldrig en som är ersatt (superseded), och av flera den
// senast sparade (listan är i sparordning), som växeln läser.
const gallandeNyckel=(lage,p)=>{const r=lage.keys.filter(k=>k.provider===p&&!k.superseded);return r[r.length-1]||null;};
// Vilken nyckel som kopieras: bara den gällande, och aldrig en med Fel nyckel eller Saldo slut (servern stoppar dem också).
const kopieraKalla=(lage,p)=>{if(!NYCKEL_MODELLER.includes(p))return null;const k=gallandeNyckel(lage,p);return k&&!['invalid','exhausted'].includes(k.status)?k:null;};
// Namnen på arbetsytorna som delar nyckeln, den här först.
const nyckelArbetsytor=(lage,k)=>{const alla=[...lage.workspaces,...(lage.andra||[])];return [k.workspace_id,...(k.shared_with||[])].map(id=>alla.find(w=>w.id===id)?.name).filter(Boolean);};
// Målets egen gällande nyckel för leverantören, om den inte redan är den här nyckeln.
const egenNyckel=(w,k)=>(w.nycklar||[]).filter(x=>x.provider===k.provider&&!(k.shared_with||[]).includes(w.id)).pop()||null;
const harDenna=(w,k)=>(k.shared_with||[]).includes(w.id);
const bytText=(lage,k)=>'Ersätt nyckeln för '+(NYCKEL_LEVERANTORER[k.provider]||k.provider)+' ("'+k.label+'", slutar på '+k.last4+')? Det nya värdet gäller i '+nyckelArbetsytor(lage,k).join(', ')+'. Det gamla värdet skrivs över i Vault och används inte längre av någon av dem. Har nyckeln läckt: spärra den också hos leverantören.';
const kopieraMal=(lage,p)=>(lage.andra||[]).filter(w=>w.allowed_providers.includes(p));
function ritaKopiera(lage){
 const k=nyckelKopiera&&lage.keys.find(x=>x.id===nyckelKopiera.id);
 if(!k)return '';
 const mal=kopieraMal(lage,k.provider),namn=NYCKEL_LEVERANTORER[k.provider]||k.provider;
 return '<form id="kopieraForm" class="formular nyckel-sektion" autocomplete="off"><h3>Kopiera '+esc(namn)+' till arbetsyta</h3>'
  +'<p class="dampad">Samma nyckel kopplas till arbetsytorna du väljer. Värdet lämnar aldrig Vault och klistras inte in igen. Nyckeln prövas i varje arbetsyta direkt efteråt. Ersätt nyckel byter sedan värdet i alla arbetsytor som delar den.</p>'
  +'<fieldset class="arbetsytor"><legend>Arbetsyta</legend>'+(lage.andra||[]).map(w=>{const ja=w.allowed_providers.includes(k.provider);
    const har=harDenna(w,k),egen=egenNyckel(w,k),valbar=ja&&!har;
    return '<label><input type="checkbox" value="'+esc(w.id)+'"'+(valbar?(nyckelKopiera.valda.includes(w.id)?' checked':''):' disabled')+'> '+esc(w.name)+(!ja?' · leverantören är inte tillåten':har?' · har redan den här nyckeln':egen?' · har en egen nyckel "'+esc(egen.label)+'" (slutar på '+esc(egen.last4)+')':'')+'</label>';}).join('')+'</fieldset>'
  +((lage.andra||[]).some(w=>w.allowed_providers.includes(k.provider)&&egenNyckel(w,k))?'<label><input type="checkbox" id="kopieraErsatt"'+(nyckelKopiera.ersatt?' checked':'')+'> Ersätt arbetsytans egen nyckel: den kopierade nyckeln gäller där, och den egna inaktiveras</label>':'')
  +'<div class="rad"><button type="submit" class="primar"'+(mal.length?'':' disabled')+'>Kopiera</button><button type="button" data-nyckel-kopiera-stang>Avbryt</button><span class="dampad" role="status" id="kopieraStatus">'+esc(nyckelKopiera.text||'')+'</span></div></form>';
}
// Öppnar rutan för en nyckel som visas och som får kopieras; samma nyckel igen behåller valet och begärans id.
function oppnaKopiera(id){
 const k=NYCKEL_UUID.test(String(id))&&nyckelLage?.keys.find(x=>x.id===id);
 if(!k||kopieraKalla(nyckelLage,k.provider)?.id!==id||!kopieraMal(nyckelLage,k.provider).length)return false;
 if(nyckelKopiera?.id!==id)nyckelKopiera={id,valda:[],req:crypto.randomUUID(),text:''};
 visaKopiera();
 // Rutan ligger längst ned i sektionen: visa den och flytta fokus dit, annars ser det ut som att inget hände.
 const ruta=$('nyckelKopieraRuta');
 if(ruta&&typeof ruta.scrollIntoView==='function')ruta.scrollIntoView({block:'nearest'});
 const forsta=ruta?.querySelector?.('input[type="checkbox"]:not([disabled])');if(forsta&&typeof forsta.focus==='function')forsta.focus();
 return true;
}
function visaKopiera(){const r=$('nyckelKopieraRuta');if(r&&nyckelLage)r.innerHTML=ritaKopiera(nyckelLage);}
async function lasNycklar(){
 const [v,ui,wid]=await Promise.all([sb.rpc('zeus_contract_version'),sb.rpc('zeus_key_ui_state'),zeusWorkspaceId()]);
 if(v.error||!schemaCheck(V3_NYCKEL.version,v.data)||v.data.nycklar!==2||ui.error||!wid)throw new Error('Nyckelregistret kunde inte läsas');
 return rensaNyckellage(ui.data,wid);
}
function ritaNycklar(lage){
 const alla=[...NYCKEL_MODELLER,...NYCKEL_TJANSTER],st=Object.fromEntries(alla.map(p=>[p,nyckelStatus(lage,p)]));
 const n=s=>alla.filter(p=>st[p].state===s).length;
 const rad=p=>{const s=st[p],kontroll=s.id&&['unknown','checking','pending_budget','exhausted','invalid'].includes(s.status),kalla=kopieraKalla(lage,p);
  // Resultatet av en kontroll (status, tid, detaljtext) står kvar vid raden även när vyn ritas om (510).
  const svarText=lage.keys.filter(k=>k.provider===p).map(k=>nyckelSvar[k.id]).find(Boolean)||'';
  const pagar=kontroll&&(nyckelPagar.has(s.id)||nyckelPagar.has('alla'));
  // Namn och syfte till vänster; statusbrickan, tiden och knappen i linje till höger (225).
  return '<div class="nyckel-rad"><span class="nyckel-namn"><b>'+esc(NYCKEL_LEVERANTORER[p]||p)+'</b><span class="dampad">'+esc(NYCKEL_TIPS[p]||'Modellalternativ i växeln.')+'</span></span><span class="nyckel-lage"><span class="chip '+s.klass+'">'+esc(s.text)+'</span>'
   +(s.tid?'<span class="dampad">kontrollerad '+esc(tid(s.tid))+'</span>':'')
   // 248: vilka andra arbetsytor som delar den gällande nyckeln (ett byte gäller dem alla).
   +(()=>{const a=gallandeNyckel(lage,p),n=a?nyckelArbetsytor(lage,a).slice(1):[];return n.length?'<span class="dampad nyckel-delad">Delas med '+esc(n.join(', '))+'</span>':'';})()
   +(kontroll||svarText?'<span class="dampad nyckel-svar" role="status"'+(kontroll?' id="nyckelSvar-'+esc(s.id)+'"':'')+'>'+esc(svarText)+'</span>':'')
      // Saldo slut och Fel nyckel kan kontrolleras igen (t.ex. efter påfyllda krediter) bredvid Ersätt nyckel.
   +(kontroll?'<button type="button" id="nyckelKnapp-'+esc(s.id)+'" data-nyckel-kontroll="'+esc(s.id)+'"'+(pagar?' disabled>Kontrollerar…':'>Kontrollera')+'</button>':'')
   +((!kontroll||['exhausted','invalid'].includes(s.status))&&s.state!=='ok'&&tillaten(lage,p)?'<button type="button" data-nyckel-lagg="'+esc(p)+'">'+(s.state==='saknas'?'Lägg till':'Ersätt nyckel')+'</button>':'')
   // 248: en modellnyckel kan kopieras till en annan arbetsyta som tillåter leverantören.
   +(kalla&&kopieraMal(lage,p).length?'<button type="button" data-nyckel-kopiera="'+esc(kalla.id)+'">Kopiera till arbetsyta</button>':'')+'</span></div>';};
 let h='<section class="kort" id="nycklar"><h2>Nycklar och kopplingar</h2><section class="rutnat"><div class="siffra"><div class="etikett">Fungerar</div><div class="varde">'+n('ok')+'</div></div><div class="siffra"><div class="etikett">Saknas</div><div class="varde">'+n('saknas')+'</div></div><div class="siffra"><div class="etikett">Fel eller okänd status</div><div class="varde">'+n('problem')+'</div></div></section>'
  +'<div class="rad"><button type="button" id="nyckelKnappAlla" data-nyckel-kontroll="alla"'+(nyckelPagar.has('alla')?' disabled>Kontrollerar…':'>Kontrollera alla nycklar')+'</button><span class="dampad" role="status" id="nyckelStatus">'+(nyckelPagar.size?'Kontrollerar…':'Kontrollen frågar leverantörens kostnadsfria modellista. Den visar åtkomst, inte saldo.')+'</span></div>'
  +'<h3>Kärnkopplingar</h3><div class="nyckel-lista">'+['github','supabase'].map(rad).join('')+'</div>'
  +'<h3>Modellalternativ</h3><div class="nyckel-lista">'+NYCKEL_MODELLER.map(rad).join('')+'</div>'
  +'<h3>Övriga tjänster</h3><div class="nyckel-lista">'+NYCKEL_TJANSTER.filter(p=>!['github','supabase'].includes(p)).map(rad).join('')+'</div>'
  +'<div id="nyckelKopieraRuta">'+ritaKopiera(lage)+'</div>';
 const forsta=Object.keys(NYCKEL_LEVERANTORER).find(id=>tillaten(lage,id))||'';
 h+='<details id="nyckelFormular" class="nyckel-sektion"><summary>Lägg till eller byt en nyckel</summary><form id="nyckelForm" class="formular" autocomplete="off">'
  +'<label for="nyckelLev">Leverantör</label><select id="nyckelLev">'+Object.entries(NYCKEL_LEVERANTORER).map(([id,t])=>'<option value="'+id+'"'+(tillaten(lage,id)?'':' disabled')+(id===forsta?' selected':'')+'>'+esc(t)+nyckelNot(lage,id)+'</option>').join('')+'</select>'
  +'<p class="dampad nyckel-syfte" id="nyckelSyfte" role="status">'+esc(nyckelSyfte(forsta))+'</p>'
  +'<p class="dampad" id="nyckelByt" role="status">'+esc(nyckelBytRad(lage,forsta))+'</p>'
  +'<label for="nyckelNamn">Namn på kopplingen</label><input id="nyckelNamn" maxlength="80" required>'
  +'<label for="nyckelVarde">Nyckel (visas aldrig igen; för Vertex AI: servicekontots JSON)</label><textarea id="nyckelVarde" rows="2" spellcheck="false" autocomplete="off" required></textarea>'
  +'<fieldset class="arbetsytor"><legend>Arbetsyta</legend>'+lage.workspaces.map(w=>'<label><input type="checkbox" value="'+esc(w.id)+'" checked> '+esc(w.name)+' · '+esc(w.monthly_budget_sek)+' kr/mån</label>').join('')+'</fieldset>'
  +'<div class="rad"><button type="submit" class="primar">Spara krypterat</button>'+bytAllaKnapp(lage,forsta)+'<span class="dampad" role="status" id="nyckelSpara">Nyckeln sparas i Vault, bara i arbetsytorna du har valt. Bara namn och sista fyra tecknen syns sedan.</span></div></form></details>';
 h+=lage.audit.length?'<details class="nyckel-sektion"><summary>Ändringslogg för nycklar ('+lage.audit.length+')</summary><div class="tabell-rull" tabindex="0" role="region" aria-label="Nyckellogg"><table class="tabell"><thead><tr><th>Vem</th><th>När</th><th>Händelse</th></tr></thead><tbody>'+lage.audit.map(a=>'<tr><td>'+esc(a.actor_label)+'</td><td>'+esc(tid(a.created_at))+'</td><td>'+esc(a.action_label)+'</td></tr>').join('')+'</tbody></table></div></details>':'';
 return h+'</section>';
}
// Syftet med nyckeln visas bredvid fältet där den klistras in (225, docs/specs/MODELLROLLER.md).
const nyckelSyfte=p=>p?(NYCKEL_TIPS[p]||(NYCKEL_MODELLER.includes(p)?'Modellalternativ i växeln.':'Annan hemlighet; används bara där ett uppdrag kräver den.')):'';
// 248 (granskningen av PR #582): Spara krypterat gäller bara arbetsytorna som är valda. En nyckel som delas med andra
// arbetsytor byts i stället med den separata knappen Ersätt i alla arbetsytor, som namnger varje arbetsyta som berörs.
const delarMed=(lage,p)=>{const k=p&&gallandeNyckel(lage,p);return k&&(k.shared_with||[]).length?k:null;};
const nyckelBytRad=(lage,p)=>{const k=delarMed(lage,p);return k?'"'+k.label+'" (slutar på '+k.last4+') delas med '+nyckelArbetsytor(lage,k).slice(1).join(', ')+'. Spara krypterat byter inte en delad nyckel; Ersätt i alla arbetsytor byter värdet i '+nyckelArbetsytor(lage,k).join(', ')+'.':'';};
const bytAllaText=(lage,k)=>'Ersätt i alla arbetsytor: '+nyckelArbetsytor(lage,k).join(', ');
const bytAllaKnapp=(lage,p)=>{const k=delarMed(lage,p);return '<button type="button" id="nyckelBytAlla" data-nyckel-byt-alla'+(k?'>'+esc(bytAllaText(lage,k)):' hidden disabled>Ersätt i alla arbetsytor')+'</button>';};
function visaNyckelSyfte(){const s=$('nyckelSyfte'),v=$('nyckelLev')?.value;if(s)s.textContent=nyckelSyfte(v);const b=$('nyckelByt');if(b&&nyckelLage)b.textContent=nyckelBytRad(nyckelLage,v);
 const k=$('nyckelBytAlla'),d=nyckelLage&&delarMed(nyckelLage,v);if(k){k.hidden=!d;k.disabled=!d;k.textContent=d?bytAllaText(nyckelLage,d):'Ersätt i alla arbetsytor';}}
// inifran: anropet görs inuti ett sparande eller byte som redan håller nyckelUpptagen (granskningen av PR #582); då
// prövas inte låset och det släpps inte heller här, utan av det omgivande anropets finally.
async function kontrolleraNycklar(id,inifran=false){
 const status=$('nyckelStatus');
 if((nyckelUpptagen&&!inifran)||!nyckelLage)return false;
 if(id!==null&&(!NYCKEL_UUID.test(id)||!nyckelLage.keys.some(k=>k.id===id)))return false;
 const body={contract_version:2};if(id!==null)body.secret_id=id;
 if(!schemaCheck(V3_NYCKEL.kontroll,body))return false;
 // Knappen vid raden är spärrad och visar Kontrollerar… under anropet. Den slås upp på nytt efteråt: vyn kan ha ritats om.
 // Kontrollera alla spärrar också radernas knappar, eftersom de klicken ignoreras under tiden.
 const knapp=(k,upptagen,alla)=>{if(k){k.disabled=upptagen;k.textContent=upptagen?'Kontrollerar…':alla?'Kontrollera alla nycklar':'Kontrollera';}};
 const knappLage=upptagen=>{knapp($(id===null?'nyckelKnappAlla':'nyckelKnapp-'+id),upptagen,id===null);if(id===null)for(const k of nyckelLage.keys)knapp($('nyckelKnapp-'+k.id),upptagen,false);};
 const visa=(rad,text)=>{if(rad===null)return;nyckelSvar[rad]=text;const r=$('nyckelSvar-'+rad);if(r)r.textContent=text;};
 // Det gamla resultatet vid raden töms när en ny kontroll startar, både i minnet och på sidan.
 const tom=rad=>{delete nyckelSvar[rad];const r=$('nyckelSvar-'+rad);if(r)r.textContent='';};
 const lage=nyckelLage,pagarId=id===null?'alla':id;
 if(!inifran)nyckelUpptagen=true;nyckelPagar.add(pagarId);
 if(id!==null)tom(id);else for(const k of lage.keys)tom(k.id);
 knappLage(true);if(status)status.textContent='Kontrollerar…';
 try{
  // Tidsgränsen gör att ett anrop som aldrig svarar ändå släpper nyckelUpptagen (finally nedan).
  const {data,error}=await medTidsgrans(()=>sb.functions.invoke('nyckelkontroll',{body}),NYCKEL_TIDSGRANS_MS);
  if(error||!schemaCheck(V3_NYCKEL.kontrollSvar,data))throw new Error();
  const nu=tid(new Date().toISOString()),resultat=Array.isArray(data.resultat)?data.resultat:[];
  const text=r=>(r&&NYCKEL_KONTROLLTEXT[r.status]||'Kontroll klar')+(nu?' · '+nu:'')+(r&&typeof r.detalj==='string'&&r.detalj.trim()?' · '+rensaDetalj(r.detalj):'');
  for(const r of resultat)if(r&&typeof r.secret_id==='string'&&nyckelLage.keys.some(k=>k.id===r.secret_id))visa(r.secret_id,text(r));
  if(id!==null&&!nyckelSvar[id])visa(id,text(null));
  if(status)status.textContent=id!==null?nyckelSvar[id]:'Kontroll klar: '+data.kontrollerade+' nycklar.';
  toast('Kontroll klar: '+data.kontrollerade+' nycklar.');return true;
 }catch(e){
  const t=e&&e.message==='tidsgrans'?'Kontrollen svarade inte inom '+NYCKEL_TIDSGRANS_MS/1000+' sekunder. Försök igen; ingen nyckel sparas på nytt.':'Kontrollen kunde inte bekräftas. Försök igen; ingen nyckel sparas på nytt.';
  visa(id,t);if(status)status.textContent=t;return false;
 }
 finally{if(!inifran)nyckelUpptagen=false;nyckelPagar.delete(pagarId);knappLage(false);}
}
// Två separata åtgärder (granskningen av PR #582):
//  * 'arbetsyta' (Spara krypterat): zeus_save_workspace_secret, bara i de valda arbetsytorna. En nyckel för
//    leverantören som delas med en arbetsyta utanför valet stoppas här, före anropet (servern stoppar den också).
//  * 'alla' (Ersätt i alla arbetsytor): zeus_nyckel_byt_varde för den gällande delade nyckeln, i hela nyckelgruppen.
//    Bekräftelsen namnger varje arbetsyta som berörs, och arbetsytan där nyckeln visas ska vara vald.
// Båda prövar valet av arbetsytor först: inget valt, eller en arbetsyta som inte visas, ger ett fel och inget anrop.
async function sparaNyckel(atgard='arbetsyta'){
 const meddela=t=>{const s=$('nyckelSpara');if(s)s.textContent=t;};
 if(nyckelUpptagen||!nyckelLage)return;
 const falt=$('nyckelVarde'),lev=$('nyckelLev').value,namn=$('nyckelNamn').value.trim();
 const ws=[...($('nyckelForm').querySelectorAll('fieldset input:checked')||[])].map(x=>x.value);
 if(!ws.length||ws.some(id=>!nyckelLage.workspaces.some(w=>w.id===id))){meddela('Välj minst en arbetsyta. Inget sparades.');return;}
 const alla=atgard==='alla',byt=alla?delarMed(nyckelLage,lev):null;
 if(alla&&!byt){meddela('Nyckeln för leverantören delas inte med någon annan arbetsyta. Använd Spara krypterat. Inget byttes.');return;}
 if(alla&&!ws.includes(byt.workspace_id)){meddela('Välj arbetsytan där nyckeln finns för att ersätta den i alla arbetsytor. Inget byttes.');return;}
 // Spara krypterat byter aldrig en delad nyckel: den andra arbetsytan skulle annars behålla det gamla värdet.
 const delad=alla?[]:nyckelLage.keys.filter(k=>k.provider===lev&&ws.includes(k.workspace_id)&&(k.shared_with||[]).some(id=>!ws.includes(id)));
 if(delad.length){meddela('Nyckeln för '+(NYCKEL_LEVERANTORER[lev]||lev)+' delas med '+[...new Set(delad.flatMap(k=>nyckelArbetsytor(nyckelLage,k).slice(1)))].sort().join(', ')+'. Använd Ersätt i alla arbetsytor, så får alla som delar den det nya värdet. Inget sparades.');return;}
 let varde=String(falt.value||'').trim();
 const args=byt?{p_secret_id:byt.id,p_label:namn,p_secret_value:varde,p_request_id:crypto.randomUUID()}:{p_provider:lev,p_label:namn,p_workspace_ids:ws,p_secret_value:varde,p_request_id:crypto.randomUUID()};
 if(!tillaten(nyckelLage,lev)||!schemaCheck(byt?V3_NYCKEL.byt:V3_NYCKEL.spara,args)){meddela('Välj en tillåten leverantör, ett namn och en arbetsyta. Nyckeln ska vara 8–8000 tecken.');return;}
 if(lev==='gemini_vertex_eu'){try{const j=JSON.parse(varde);if(j.type!=='service_account'||['project_id','client_email','private_key','private_key_id'].some(k=>typeof j[k]!=='string'||!j[k]))throw new Error();}catch{meddela('Servicekontots JSON måste ha type=service_account, project_id, client_email, private_key och private_key_id.');return;}}
 if(byt&&!confirm(bytText(nyckelLage,byt))){meddela('Inget byttes.');return;}
 nyckelUpptagen=true;falt.value='';meddela(byt?'Byter krypterat…':'Sparar krypterat…');
 try{
  // supabase-js bygger anropet lat och läser argumenten först vid await: skicka en egen kopia, töm sedan bara de lokala.
  const vantar=byt?sb.rpc('zeus_nyckel_byt_varde',{p_secret_id:args.p_secret_id,p_label:args.p_label,p_secret_value:args.p_secret_value,p_request_id:args.p_request_id})
   :sb.rpc('zeus_save_workspace_secret',{p_provider:args.p_provider,p_label:args.p_label,p_workspace_ids:args.p_workspace_ids,p_secret_value:args.p_secret_value,p_request_id:args.p_request_id});
  varde='';args.p_secret_value='';
  const {data,error}=await vantar;
  if(error||!schemaCheck(byt?V3_NYCKEL.bytt:V3_NYCKEL.sparat,data)||(byt&&!data.keys.some(x=>x.id===byt.id)))throw new Error();
  // Låset hålls tills kontrollerna och omritningen är klara (granskningen av PR #582) och släpps bara i finally.
  if(byt){
   // Varje rad i gruppen kontrolleras för sig, i alla arbetsytor som fick det nya värdet.
   for(const x of data.keys.filter(x=>x.check)){try{await medTidsgrans(()=>sb.functions.invoke('nyckelkontroll',{body:{contract_version:2,secret_id:x.id}}),NYCKEL_TIDSGRANS_MS);}catch{}}
   toast('Nyckeln är ersatt i '+data.keys.length+(data.keys.length===1?' arbetsyta.':' arbetsytor.'));
  }else{await kontrolleraNycklar(null,true);toast('Nyckeln är sparad.');}
  await vyZeusVaxeln();
 }catch{meddela((byt?'Bytet':'Sparandet')+' kunde inte bekräftas. Uppdatera sidan och kontrollera listan innan du försöker igen.');}
 finally{varde='';args.p_secret_value='';nyckelUpptagen=false;}
}
// 248: Kopiera till arbetsyta. Bara nyckelns id och arbetsytornas id skickas; servern kopplar samma Vault-post.
// Varje ny rad kontrolleras sedan för sig (ägaren väljer nyckel i nyckelkontrollen).
async function kopieraNyckel(){
 const meddela=t=>{if(nyckelKopiera)nyckelKopiera.text=t;const s=$('kopieraStatus');if(s)s.textContent=t;};
 if(nyckelUpptagen||!nyckelLage||!nyckelKopiera)return false;
 const k=nyckelLage.keys.find(x=>x.id===nyckelKopiera.id);
 const ws=[...($('kopieraForm')?.querySelectorAll('fieldset input:checked')||[])].map(x=>x.value);
 const mal=k?kopieraMal(nyckelLage,k.provider):[];
 const ersatt=!!$('kopieraErsatt')?.checked;
 const args={p_secret_id:nyckelKopiera.id,p_workspace_ids:ws,p_request_id:nyckelKopiera.req,p_ersatt:ersatt};
 if(!k||kopieraKalla(nyckelLage,k.provider)?.id!==k.id||!ws.length||ws.some(id=>!mal.some(w=>w.id===id))||ws.some(id=>harDenna(mal.find(w=>w.id===id),k))||!schemaCheck(V3_NYCKEL.kopiera,args)){meddela('Välj minst en arbetsyta som tillåter leverantören och inte redan har nyckeln.');return false;}
 const namn=ws.map(id=>mal.find(w=>w.id===id).name);
 // 248: en arbetsyta med en egen nyckel för leverantören får den kopierade bara med Ersätt, och texten säger vilken som gäller.
 const egna=ws.map(id=>mal.find(w=>w.id===id)).map(w=>[w,egenNyckel(w,k)]).filter(x=>x[1]);
 if(egna.length&&!ersatt){meddela(egna.map(x=>x[0].name).join(', ')+' har en egen nyckel för leverantören. Kryssa i Ersätt för att låta den kopierade gälla där, eller avmarkera arbetsytan.');return false;}
 nyckelKopiera.ersatt=ersatt;
 if(!confirm('Kopiera nyckeln för '+(NYCKEL_LEVERANTORER[k.provider]||k.provider)+' ("'+k.label+'") till '+namn.join(', ')+'? Samma nyckel används då där.'
  +egna.map(([w,e])=>' I '+w.name+' inaktiveras den egna nyckeln "'+e.label+'" (slutar på '+e.last4+'), och den kopierade gäller.').join('')
  +' Ersätt nyckel byter sedan värdet i alla arbetsytor som delar den.'))return false;
 // Ett nytt försök med samma val har samma begärans id; ett ändrat val (arbetsytor eller Ersätt) är en ny begäran.
 const val=JSON.stringify([[...ws].sort(),ersatt]);
 if(nyckelKopiera.forsok&&nyckelKopiera.forsok!==val){nyckelKopiera.req=crypto.randomUUID();args.p_request_id=nyckelKopiera.req;}
 nyckelKopiera.forsok=val;nyckelKopiera.valda=ws;nyckelUpptagen=true;meddela('Kopierar…');
 try{
  const {data,error}=await sb.rpc('zeus_nyckel_till_arbetsyta',{p_secret_id:args.p_secret_id,p_workspace_ids:args.p_workspace_ids,p_request_id:args.p_request_id,p_ersatt:args.p_ersatt});
  if(error||!schemaCheck(V3_NYCKEL.kopierat,data)||data.keys.some(x=>!ws.includes(x.workspace_id))||ws.some(id=>!data.keys.some(x=>x.workspace_id===id)))throw new Error();
  // Kopieringen är bekräftad: rutan stängs nedan, och en ny kopiering får ett nytt begärans id.
  let ok=0;const att=data.keys.filter(x=>x.check);
  for(const x of att){
   meddela('Kopierad. Kontrollerar '+(ok+1)+' av '+att.length+'…');
   try{const svar=await medTidsgrans(()=>sb.functions.invoke('nyckelkontroll',{body:{contract_version:2,secret_id:x.id}}),NYCKEL_TIDSGRANS_MS);if(!svar.error&&schemaCheck(V3_NYCKEL.kontrollSvar,svar.data))ok++;}catch{}
  }
  const text='Kopierad till '+namn.join(', ')+'.'+(data.replaced?' '+data.replaced+(data.replaced===1?' egen nyckel inaktiverades.':' egna nycklar inaktiverades.'):'')+(att.length?(ok===att.length?' Kontrollen är klar.':' Kontrollen kunde inte bekräftas för alla; den görs igen vid nästa kontroll.'):'');
  nyckelKopiera=null;toast(text);await vyZeusVaxeln();return true;
 }catch{meddela('Kopieringen kunde inte bekräftas. Försök igen; samma begäran kopierar aldrig två gånger.');return false;}
 finally{nyckelUpptagen=false;}
}
// ---------- växeln ----------
async function lasVaxeln(){
 const wid=await zeusWorkspaceId();
 const del=(namn,schema,bygg)=>las(()=>lasVy(namn,schema,bygg));
 const [rek,routing,godk,stat,lasRader,lev,pris,logg,budget,prov]=await Promise.all([
  del('zeus_vaxel_rekommendation',V3_VAXEL.rek,q=>q),
  del('zeus_routing',V3_VAXEL.routing,q=>q.order('klass').order('ordning')),
  del('zeus_modell_godkannande',V3_VAXEL.godk,q=>q.order('klass')),
  del('zeus_vaxel_statistik',V3_VAXEL.stat,q=>q.eq('workspace_id',wid)),
  del('zeus_model_locks',V3_VAXEL.las,q=>q.eq('workspace_id',wid)),
  del('zeus_providers',V3_VAXEL.lev,q=>q.order('id')),
  del('zeus_model_prices_idag',V3_VAXEL.pris,q=>q.order('provider')),
  del('zeus_vaxel_log',V3_VAXEL.logg,q=>q.eq('workspace_id',wid).order('created_at',{ascending:false}).limit(50)),
  del('zeus_modell_budget_status',V3_VAXEL.budget,q=>q.order('provider').order('model')),
  del('zeus_provbank_senaste',V3_VAXEL.prov,q=>q.order('klass').order('provider').order('model').limit(200))
 ]);
 return {rek,routing,godk,stat,las:lasRader,lev,pris,logg,budget,prov};
}
const tabell=(etikett,huvud,rader)=>'<div class="tabell-rull" tabindex="0" role="region" aria-label="'+esc(etikett)+'"><table class="tabell"><thead><tr>'+huvud.map(x=>'<th>'+esc(x)+'</th>').join('')+'</tr></thead><tbody>'+rader.map(r=>'<tr>'+r.map(c=>'<td>'+c+'</td>').join('')+'</tr>').join('')+'</tbody></table></div>';
function delkort(rubrik,del,rita,tomText){
 if(del.fel)return '<h3>'+esc(rubrik)+'</h3><p class="tom" role="alert">'+esc(del.fel)+'.</p>';
 return '<h3>'+esc(rubrik)+'</h3>'+(del.data.length?rita(del.data):'<p class="dampad">'+esc(tomText)+'</p>');
}
function ritaVaxeln(d){
 let h='<section class="kort" id="vaxeln"><h2>Växeln</h2><p class="dampad">Modellval per uppgiftsklass: verifierad förmåga och kvalitet, därefter förväntad kostnad per godkänt resultat och aktuell belastning. Listordning ger ingen leverantör förtur. Ändringar i routning, modellås, leverantörer och priser görs under <a href="#zeus/installningar">Inställningar</a> och loggas där.</p>';
 h+=delkort('Rekommendationer',d.rek,r=>tabell('Rekommendationer',['Klass','Nu först','Rekommenderad','Kr per godkänt svar','Underlag',''],r.map(x=>[esc(x.klass),esc(x.nuvarande_provider+' / '+x.nuvarande_model),esc(x.rekommenderad_provider+' / '+x.rekommenderad_model),kr(x.rekommenderad_kostnad_per_godkant_sek),esc(x.underlag_godkanda)+' godkända','<button type="button" data-forst="'+esc(JSON.stringify([x.klass,x.rekommenderad_provider,x.rekommenderad_model]))+'">Sätt först</button>'])),'Ingen billigare godkänd modell än.');
 h+=delkort('Budget per modell',d.budget,r=>'<p class="dampad">Prognosen är vad en byggdel väntas kosta med modellen (tokenåtgång från tidigare byggen gånger dagens pris, med mellanlagring och 25 % marginal). Zeus väljer bara en modell vars prognos ryms i orderns återstående budget och i modellens månadstak; ryms ingen får du en fråga i beslutskön.</p>'
   +tabell('Budget per modell',['Modell','Prognos liten del','Prognos stor del','Tak per månad','Förbrukat i månaden','Kvar'],r.map(x=>[esc(x.provider+' / '+x.model),x.prognos_liten_sek==null?'–':kr(x.prognos_liten_sek),x.prognos_stor_sek==null?'–':kr(x.prognos_stor_sek),x.tak_sek_manad==null?'Inget tak':kr(x.tak_sek_manad),kr(x.forbrukat_manad_sek),x.kvar_manad_sek==null?'–':'<span class="chip '+(x.kvar_manad_sek<=0?'fel':'projekt')+'">'+kr(x.kvar_manad_sek)+'</span>']))
   +'<form id="budgetForm" class="formular" autocomplete="off"><label for="budgetModell">Modell</label><select id="budgetModell">'+r.map(x=>'<option value="'+esc(JSON.stringify([x.provider,x.model]))+'">'+esc(x.provider+' / '+x.model)+'</option>').join('')+'</select>'
   +'<label for="budgetTak">Tak per månad i kr (tomt = inget tak)</label><input id="budgetTak" type="number" min="1" max="1000000" step="1" inputmode="numeric">'
   +'<div class="rad"><button type="submit" class="primar"'+(budgetLast?' disabled':'')+'>Spara tak</button><span class="dampad" role="status" id="budgetStatus">'+(budgetLast?'Förra ändringen kunde inte bekräftas. Ladda om sidan och kontrollera taket.':'Ändringen loggas.')+'</span></div></form>','Inga modeller med pris i kodklasserna.');
 h+=delkort('Routning',d.routing,r=>tabell('Routning',['Klass','Ordning','Modell','Verktyg'],r.map(x=>[esc(x.klass),esc(x.ordning),esc(x.provider+' / '+x.model),esc((Array.isArray(x.verktyg)?x.verktyg:[]).join(', ')||'–')])),'Ingen routning.');
 h+=delkort('Godkända modeller per klass',d.godk,r=>tabell('Godkända modeller',['Klass','Modell','Prov','Läge'],r.map(x=>[esc(x.klass),esc(x.provider+' / '+x.model),esc(x.klarade+' av '+x.totalt),'<span class="chip '+(x.godkand?'projekt':'fel')+'">'+(x.godkand?'Godkänd':'Inte godkänd')+'</span>'])),'Inga provuppgifter i denna källa. Ett nytt modellval kräver verifierad relevant förmåga och anropbarhet; listordning räcker inte.');
 // 293: provbänken. Bara visning; raden styr inte modellvalet. Ett anrop som föll är varken godkänt eller underkänt.
 h+=delkort('Provbänken: kodning per modell',d.prov,r=>tabell('Provbänken',['Klass','Modell','Klarade','Läge','Kostnad','Prövad'],r.map(x=>[esc(x.klass),esc(x.provider+' / '+x.model),esc(x.godkanda+' av '+x.uppgifter),'<span class="chip '+(x.klarar?'projekt':x.fel?'':'fel')+'">'+(x.klarar?'Klarar proven':x.fel?'Inte prövad fullt ut ('+esc(x.fel)+' anrop föll)':'Klarar inte proven')+'</span>',kr(x.kostnad_sek),esc(String(x.provad_at).slice(0,10))])),'Ingen provkörning än. Resultatet visas här och styr inte modellvalet.');
 h+=delkort('Statistik',d.stat,r=>tabell('Statistik',['Klass','Modell','Anrop','Godkända','Underkända','Kostnad'],r.map(x=>[esc(x.klass),esc(x.provider+' / '+x.model),esc(x.anrop),esc(x.godkanda),esc(x.underkanda),kr(x.kostnad_sek)])),'Inga anrop än.');
 h+=delkort('Modellås',d.las,r=>tabell('Modellås',['Modell','Klass','Orsak','Gäller till'],r.map(x=>[esc(x.provider+' / '+x.model),esc(x.klass||'Alla klasser'),esc(x.orsak),esc(tid(x.giltig_till))])),'Inga modellås.');
 h+=delkort('Leverantörer',d.lev,r=>tabell('Leverantörer',['Leverantör','Region','Personuppgifter (bara information, 228)','Läge'],r.map(x=>[esc(x.namn),esc(x.region),x.personuppgifter_ok?'Tillåtna':'Nej (styr inget)','<span class="chip '+(x.aktiv?'projekt':'')+'">'+(x.aktiv?'Aktiv':'Avstängd')+'</span>'])),'Inga leverantörer.');
 h+=delkort('Dagens priser',d.pris,r=>tabell('Priser',['Modell','Nivå','In kr/Mtok','Ut kr/Mtok','Läge'],r.map(x=>[esc(x.provider+' / '+x.model),esc(x.tier),kr(x.sek_per_mtok_in),kr(x.sek_per_mtok_out),x.aktiv?'Aktiv':'Av'])),'Inga priser.');
 h+=delkort('Senaste anropen',d.logg,r=>tabell('Växelns logg',['När','Klass','Modell','Steg','Läge','Kostnad'],r.map(x=>[esc(tid(x.created_at)),esc(x.klass),esc(x.provider+' / '+x.model),esc(x.steg),esc(x.status)+(x.fel?'<br><span class="dampad">'+esc(x.fel)+'</span>':''),kr(x.kostnad_sek)])),'Inga anrop loggade.');
 return h+'<p class="dampad" role="status" id="vaxelStatus"></p></section>';
}
async function sattForst(klass,provider,model){
 const args={p_klass:klass,p_provider:provider,p_model:model},s=$('vaxelStatus');
 if(!vaxelData?.rek?.data?.some(x=>x.klass===klass&&x.rekommenderad_provider===provider&&x.rekommenderad_model===model)||!schemaCheck(V3_VAXEL.forstArgs,args)){if(s)s.textContent='Rekommendationen följer inte kontraktet. Inget ändrades.';return;}
 if(!confirm('Pröva '+provider+' / '+model+' först i klassen '+klass+'? Ändringen loggas och kan ångras under Inställningar.'))return;
 const {data,error}=await sb.rpc('zeus_routing_satt_forst',args);
 if(error||!schemaCheck(V3_VAXEL.forstSvar,data)){if(s)s.textContent='Ändringen kunde inte bekräftas. Uppdatera sidan och kontrollera routningen.';return;}
 toast('Routningen är ändrad för '+klass+'.');await vyZeusVaxeln();
}
async function sattModellTak(){
 const s=$('budgetStatus'),meddela=t=>{if(s)s.textContent=t;};
 if(budgetLast)return;
 let lev,mod;
 try{[lev,mod]=JSON.parse($('budgetModell').value);}catch{meddela('Välj en modell i listan.');return;}
 const rad=vaxelData?.budget?.data?.find(x=>x.provider===lev&&x.model===mod);
 const text=String($('budgetTak').value||'').trim(),tak=text===''?null:Number(text);
 const args={p_provider:lev,p_model:mod,p_tak_sek_manad:tak};
 if(!rad||(tak!==null&&!Number.isFinite(tak))||!schemaCheck(V3_VAXEL.budgetArgs,args)){meddela('Taket ska vara 1–1 000 000 kr i månaden, eller tomt för inget tak.');return;}
 if(!confirm(tak===null?'Ta bort månadstaket för '+lev+' / '+mod+'?':'Sätt månadstaket för '+lev+' / '+mod+' till '+tak+' kr? Zeus väljer då inte modellen när en byggdel inte ryms i taket.'))return;
 budgetLast=true;meddela('Sparar…');
 const {data,error}=await sb.rpc('zeus_modell_budget_satt',args);
 if(error||!schemaCheck(V3_VAXEL.budgetSvar,data)||data.leverantor!==lev||data.modell!==mod||data.tak_sek_manad!==tak){meddela('Ändringen kunde inte bekräftas. Ladda om sidan och kontrollera taket.');return;}
 budgetLast=false;toast(tak===null?'Taket är borttaget.':'Taket är sparat.');await vyZeusVaxeln();
}
async function vyZeusVaxeln(){
 const [nycklar,vaxel]=await Promise.all([las(lasNycklar),lasVaxeln()]);
 nyckelLage=nycklar.data||null;vaxelData=vaxel;
 $('vy').innerHTML=(nycklar.fel?kortFel('Nycklar och kopplingar',nycklar.fel+'; inga nycklar kan sparas härifrån just nu','nycklar'):ritaNycklar(nyckelLage))+ritaVaxeln(vaxel);
 // M2: återlägg områdesflikar efter nyckel-/växel-omritning.
 if(typeof ofAterlaggOmrade==='function')await ofAterlaggOmrade('zeus/vaxeln');
}
document.addEventListener('click',e=>{
 const k=e.target.closest?.('[data-nyckel-kontroll]');if(k){kontrolleraNycklar(k.dataset.nyckelKontroll==='alla'?null:k.dataset.nyckelKontroll).then(ok=>{if(ok)vyZeusVaxeln();});return;}
 const c=e.target.closest?.('[data-nyckel-kopiera]');if(c){oppnaKopiera(c.dataset.nyckelKopiera);return;}
 if(e.target.closest?.('[data-nyckel-kopiera-stang]')){nyckelKopiera=null;visaKopiera();return;}
 if(e.target.closest?.('[data-nyckel-byt-alla]')){sparaNyckel('alla');return;}
 const l=e.target.closest?.('[data-nyckel-lagg]');if(l){const f=$('nyckelFormular');if(f)f.open=true;const s=$('nyckelLev');if(s)s.value=l.dataset.nyckelLagg;visaNyckelSyfte();$('nyckelNamn')?.focus();return;}
 const f=e.target.closest?.('[data-forst]');if(f){try{const [a,b,c]=JSON.parse(f.dataset.forst);sattForst(a,b,c);}catch{}}
});
document.addEventListener('change',e=>{if(e.target?.id==='nyckelLev')visaNyckelSyfte();
 // Valda arbetsytor sparas så att omritningen behåller dem (248).
 if(nyckelKopiera&&e.target?.closest?.('#kopieraForm')){nyckelKopiera.valda=[...($('kopieraForm')?.querySelectorAll('fieldset input:checked')||[])].map(x=>x.value);nyckelKopiera.ersatt=!!$('kopieraErsatt')?.checked;}});
document.addEventListener('submit',e=>{if(e.target?.id==='nyckelForm'){e.preventDefault();sparaNyckel();}if(e.target?.id==='kopieraForm'){e.preventDefault();kopieraNyckel();}if(e.target?.id==='budgetForm'){e.preventDefault();sattModellTak();}});
