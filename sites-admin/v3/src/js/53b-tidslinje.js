// ---------- v3: Projekt → cellens Styrning: tidslinjen och Styr Zeus (209, 210) ----------
// ritaStyrTidslinje(projekt) fyller <section id="styrTidslinje"> i Styrning. Ägaren ser vad Zeus har gjort
// (zeus_projekt_tidslinje: ett steg per rad med observation, bedömning, alternativ, beslut, åtgärd, resultat,
// nästa steg och mandat) och styr det med fyra kontroller: korrigera riktning, överstyr ett beslut, pausa
// efter pågående del / återuppta och återställ kod, plan eller autonomi. Varje källa läses för sig och prövas
// mot sitt kontrakt; en källa som inte kan läsas visas som okänd, aldrig som tom. Varje skrivning prövas mot
// args-kontraktet, kräver confirm() och räknas klar först när svaret följer response-kontraktet och nämner
// samma projekt eller order. Databasens spärr (zeus_spärr) visas som text utan prefix. Ett obekräftat svar
// låser kontrollerna tills ägaren har läst om läget; inget skickas om automatiskt.
//
// Överstyrning: tidslinjen ger inte förbedömningens id för ett försök, bara försökets eget id (kalla_id). Ett
// försök överstyrs därför via sin byggorder (p_kalla byggorder, p_id = orderns uuid), som är samma order som
// ägarens val gäller för (zeus_byggorder_agarval läser valet per order). Ordern är byggordersteget i
// tidslinjen med samma del och rättning som försöket, närmast före försöket.
const TL_V3={
 args:@contract("rpc/zeus_projekt_tidslinje.args.schema.json"),
 rader:@contract("rpc/zeus_projekt_tidslinje.response.schema.json"),
 riktningArgs:@contract("rpc/zeus_riktning_korrigera.args.schema.json"),
 riktningSvar:@contract("rpc/zeus_riktning_korrigera.response.schema.json"),
 overstyrArgs:@contract("rpc/zeus_beslut_overstyr.args.schema.json"),
 overstyrSvar:@contract("rpc/zeus_beslut_overstyr.response.schema.json"),
 pausArgs:@contract("rpc/zeus_projekt_pausa_checkpoint.args.schema.json"),
 pausSvar:@contract("rpc/zeus_projekt_pausa_checkpoint.response.schema.json"),
 aterupptaArgs:@contract("rpc/zeus_projekt_ateruppta.args.schema.json"),
 aterupptaSvar:@contract("rpc/zeus_projekt_ateruppta.response.schema.json"),
 forhandArgs:@contract("rpc/zeus_aterstall_forhandsvisa.args.schema.json"),
 forhandSvar:@contract("rpc/zeus_aterstall_forhandsvisa.response.schema.json"),
 aterstallArgs:@contract("rpc/zeus_aterstall.args.schema.json"),
 aterstallSvar:@contract("rpc/zeus_aterstall.response.schema.json"),
 routing:@contract("views/zeus_routing.row.schema.json")
};
const TL_EJ_DRIFT='Okänt – migration 209 och 210 är inte i drift';
const TL_OBEKRAFTAT='Svaret kunde inte bekräftas. Åtgärden kan ha genomförts. Läs om och kontrollera läget innan du försöker igen; inget skickas om automatiskt.';
const TL_SIDA=30;
const TL_TYP={planversion:'Planversion',byggorder:'Byggorder',forsok:'Försök',agarbeslut:'Ägarbeslut',overstyrning:'Överstyrning'};
const TL_FALT=[['observation','Observation'],['bedomning','Bedömning'],['alternativ','Alternativ'],['beslut','Beslut'],['atgard','Åtgärd'],['resultat','Resultat'],['nasta_steg','Nästa steg'],['mandat','Mandat']];
const TL_STATUS={godkand:['Godkänd','projekt'],underkand:['Underkänd','fel'],fel:['Fel','fel'],stoppad:['Stoppad','fel'],forslag:['Förslag','hog'],ersatt:['Ersatt',''],avslagen:['Avslagen','fel'],sparrad:['Spärrad','fel'],
 planerad:['Planerad',''],byggs:['Byggs','hog'],granskas:['Granskas','hog'],vantar:['Väntar','hog'],ja:['Ja','projekt'],nej:['Nej',''],verkstalld:['Verkställd','projekt'],misslyckad:['Misslyckad','fel'],
 inaktuell:['Inaktuell',''],omklassificerad:['Omklassificerad · ärende',''],galler:['Gäller','projekt'],planering_lagd:['Planering lagd','hog'],aktiv:['Aktiv','projekt'],pausad:['Pausad','fel'],pausar:['Pausas','hog'],begard:['Begärd','hog'],
 pagar:['Pågår','hog'],klar:['Klar','projekt'],avbruten:['Avbruten','']};
const TL_ETIKETT={version:'Version',delar:'Delar',delplan:'Delplan',nr:'Nr',titel:'Titel',uppskattad_sek:'Uppskattat',motivering:'Motivering',total_sek:'Totalt',tidigare_version:'Tidigare version',
 vid_nej:'Vid nej',vid_ja:'Vid ja',vid_godkant:'Vid godkänt',vid_underkant:'Vid underkänt',vid_fel:'Vid fel',status:'Status',beslutad_at:'Beslutad',av:'Av',roll:'Roll',sha256:'Kontrollsumma',
 foreslagen_av_uppdrag:'Föreslagen av uppdrag',utfall:'Utfall',klara_delar:'Klara delar',kostnad_sek:'Kostnad',avvikelse:'Avvikelse mot prognos',tester:'Tester',minuter:'Minuter',regel:'Regel',
 faktiskt:'Det som hände sedan',typ:'Typ',rubrik:'Rubrik',tid:'Tid',budget_bygge_sek:'Byggbudget',budget_kvar_sek:'Budget kvar',autonomi:'Autonominivå',autonomi_last:'Nivån är låst',
 handlingar:'Handlingar',avser:'Avser',del_nr:'Del',mal:'Mål',klart_nar:'Klart när',sokvagar:'Sökvägar',rattning:'Rättning',foregaende:'Föregående order',valmotivering:'Varför modellen valdes',
 klass:'Klass',forbedomningar:'Förbedömningar',bygg:'Byggare',granskare:'Granskare',vald_at:'Vald',godkand_min:'Godkänd tid (min)',modell:'Modell',leverantor:'Leverantör',pr_nummer:'PR',
 head_sha:'Head',verifierad_sha:'Verifierad version',korningar:'Molnkörningar',utlatande:'Utlåtande',forsok:'Försök',prognos_sek:'Prognos',prognos_min:'Prognos (min)',handelser:'Händelser',
 detalj:'Detalj',order_budget_sek:'Orderns budget',order_kvar_sek:'Kvar på ordern',order_kvar_vid_beslut_sek:'Kvar på ordern vid beslutet',tak:'Tak',sek:'Kronor',min:'Minuter',steg:'Steg',
 tidigare_forsok:'Tidigare försök',senaste_felsignatur:'Senaste felsignatur',risk:'Risk',forbedomd:'Förbedömd',svarighet:'Svårighet',min_niva:'Lägsta nivå',trappsteg:'Trappsteg',
 risk_tid:'Tidsrisk',tokens_in:'Tokens in',tokens_out:'Tokens ut',dela:'Dela upp',forbedomd_at:'Förbedömd',kostnad_per_niva:'Kostnad per nivå',delningsforslag:'Delningsförslag',
 orsak:'Orsak',val:'Val',niva:'Nivå',per_godkand_sek:'Per godkänt',kvar_sek:'Kvar',verktyg:'Verktyg',felsignatur:'Felsignatur',sammanfattning:'Sammanfattning',kriterier:'Kriterier',
 uppfyllda:'Uppfyllda',totalt:'Totalt',betyg:'Betyg',forklaring:'Förklaring',fragat_av:'Frågat av',prioritet:'Prioritet',rekommendation:'Rekommendation',alternativ:'Alternativ',
 besvarad_at:'Besvarad',kommentar:'Kommentar',forfaller_at:'Förfaller',verkstalld_at:'Verkställd',migration:'Migration',byggplan_id:'Byggplan',resultat:'Resultat',grona:'Gröna',roda:'Röda',
 ci_url:'CI',lage:'Läge',kontroll:'Kontroll',kalla:'Källa',kalla_id:'Käll-id',order_id:'Order',fran:'Från',till:'Till',ersatt_av:'Ersatt av',skapad_av:'Gjord av',kvitto:'Kvitto',
 instruktion:'Instruktion',uppdrag:'Uppdrag',plan:'Plan',plan_id:'Plan',fas:'Fas',via:'Via',pagaende:'Pågående',ordrar:'Ordrar',paus:'Paus',nasta_order:'Nästa order',
 galler_fran:'Gäller från',forbedomning_id:'Förbedömning',agarval_fore:'Ditt tidigare val',sa_gors:'Så görs det',mal_sha:'Mål',repo:'Repo',uppgiftstyp:'Uppgiftstyp',sjalvandring:'Självändring',
 zeus_andrade:'Zeus ändrade',ny_version:'Ny version',fran_plan_id:'Från plan',fran_version:'Från version',senast_verifierad:'Senast verifierad',godkand_at:'Godkänd',last:'Låst',
 angrad:'Ångrad',niva_nu:'Nivå nu',aterstallning_id:'Återställning',gren:'Gren',agarbeslut:'Ägarbeslut',skapad_at:'Skapad'};
const TL_SAMMAN=['val','leverantor','modell','godkand_min','dela','lage','status','fas','version','delar','total_sek','niva','zeus_andrade','instruktion','del_nr','titel','typ'];
const TL_ATER_TYP={kod:'Koden',plan:'Planen',autonomi:'Autonominivån'};
const TL_ATER_HJALP={kod:'Återställ projektets kod till en verifierad version av en godkänd del.',plan:'Gör en ersatt planversion till ett nytt förslag.',autonomi:'Ångra Zeus senaste ändring av autonominivån för bygg.'};
let tlData=null,tlProjektId=null,tlUpptagen=false,tlMeddelande='',tlAntal=TL_SIDA,tlAter=null;
const tlOsaker=new Set(),tlOppna=new Set();
const tlKanSkriva=()=>!!tlData&&!tlUpptagen&&!tlOsaker.has(tlProjektId);
const tlDis=()=>tlKanSkriva()?'':' disabled';
const tlLangd=v=>[...String(v??'')].length;
const tlTextOk=v=>tlLangd(v)>=10&&tlLangd(v)<=2000;
const tlSparrText=e=>{const t=String(e?.message||'').split('zeus_spärr:').slice(1).join('zeus_spärr:').trim().slice(0,300)||'Åtgärden nekades.';return t.charAt(0).toUpperCase()+t.slice(1);};
const tlNyckel=s=>s.typ+':'+s.kalla_id;

// ---- läsning ----
async function tlLasRader(id){
 const args={p_projekt:id};
 if(!schemaCheck(TL_V3.args,args))throw new Error('Okänt – projektets id följer inte kontraktet');
 const {data,error}=await sb.rpc('zeus_projekt_tidslinje',args);
 if(error)throw new Error(fasSaknas(error)?TL_EJ_DRIFT:fasSparr(error)?'Okänt – '+tlSparrText(error):'Okänt – tidslinjen kunde inte läsas');
 if(!schemaCheck(TL_V3.rader,data))throw new Error('Okänt – tidslinjen följer inte kontraktet');
 return data;
}
const tlArPaus=(r,id)=>!!r&&r.project_id===id&&['pausar','pausad','aktiv'].includes(r.lage)&&typeof r.fas_fore==='string'&&typeof r.begard_at==='string'
 &&(r.pausad_at==null||typeof r.pausad_at==='string')&&(r.upptagen_at==null||typeof r.upptagen_at==='string');
async function tlLasPaus(id){
 const {data,error}=await sb.from('zeus_projekt_paus').select('*').eq('project_id',id).limit(1);
 if(error)throw new Error(fasSaknas(error)?TL_EJ_DRIFT:'Okänt – pausläget kunde inte läsas');
 if(!Array.isArray(data)||data.length>1||!data.every(r=>tlArPaus(r,id)))throw new Error('Okänt – pausläget har oväntad form');
 return data[0]||null;
}
// Modellerna Zeus bygger med: routningens kodklasser (samma lista som Växeln visar).
async function tlLasModeller(){
 const {data,error}=await sb.from('zeus_routing').select('*').order('klass').order('ordning');
 if(error||!Array.isArray(data)||data.some(r=>!schemaCheck(TL_V3.routing,r)))throw new Error('Modellistan kunde inte läsas');
 const koda=data.filter(r=>/^koda-/.test(r.klass)),rader=koda.length?koda:data,sett=new Set();
 return rader.filter(r=>{const k=r.provider+'|'+r.model;if(sett.has(k))return false;sett.add(k);return true;}).map(r=>({leverantor:r.provider,modell:r.model}));
}
async function ritaStyrTidslinje(projekt){
 const id=typeof projekt==='string'?projekt:projekt?.id||projekt?.project_id||null;
 const el=document.getElementById('styrTidslinje');if(!el)return;
 if(!id||!new RegExp('^'+UUID+'$').test(id)){el.innerHTML='<h2>Tidslinje och styrning</h2><p class="tom" role="alert">Okänt – inget projekt är valt.</p>';return;}
 if(id!==tlProjektId){tlMeddelande='';tlAntal=TL_SIDA;tlAter=null;tlOppna.clear();}
 tlProjektId=id;
 const [rader,paus,modeller]=await Promise.all([las(()=>tlLasRader(id)),las(()=>tlLasPaus(id)),las(()=>tlLasModeller())]);
 if(tlProjektId!==id)return;
 tlData={rader,paus,modeller};tlRita();
}

// ---- visning ----
const tlEtikett=k=>TL_ETIKETT[k]||(String(k).charAt(0).toUpperCase()+String(k).slice(1)).replace(/_/g,' ');
// Ett enkelt värde som text (utan HTML); escapas av den som ritar.
function tlText(k,v){
 if(v===null||v===undefined||v==='')return '–';
 if(typeof v==='boolean')return v?'Ja':'Nej';
 if(k==='pr_nummer')return '#'+v;
 if(typeof v==='number')return /_sek$/.test(k)?kr(v):v.toLocaleString('sv-SE');
 const s=String(v);
 if((/_at$/.test(k)||k==='tid')&&!Number.isNaN(Date.parse(s)))return tid(s);
 if(['status','utfall','lage'].includes(k)&&TL_STATUS[s])return TL_STATUS[s][0];
 if(/sha$/.test(k)&&/^[0-9a-f]{40}$/.test(s))return s.slice(0,12);
 return s;
}
function tlVarde(k,v,d=0){
 if(v===null||v===undefined||v==='')return '<span class="dampad">–</span>';
 if(Array.isArray(v)){
  if(!v.length)return '<span class="dampad">–</span>';
  if(v.every(x=>x===null||typeof x!=='object'))return esc(v.slice(0,50).map(x=>tlText(k,x)).join(', '));
  if(d>=3)return esc(JSON.stringify(v).slice(0,300));
  return '<ol class="tl-lista">'+v.slice(0,20).map(x=>'<li>'+tlVarde(k,x,d+1)+'</li>').join('')+'</ol>'+(v.length>20?'<span class="dampad">och '+(v.length-20)+' till</span>':'');
 }
 if(typeof v==='object'){
  if(!Object.keys(v).length)return '<span class="dampad">–</span>';
  return d>=3?esc(JSON.stringify(v).slice(0,300)):tlDl(v,d+1);
 }
 if(k==='ci_url'){const u=safeUrl(v);if(u)return '<a href="'+esc(u)+'" rel="noopener noreferrer" target="_blank">'+esc(v)+'</a>';}
 const t=tlText(k,v);
 return /sha$/.test(k)&&/^[0-9a-f]{40}$/.test(String(v))?'<code title="'+esc(v)+'">'+esc(t)+'</code>':esc(t);
}
function tlDl(o,d=0){
 return '<dl class="tl-dl">'+Object.entries(o).map(([k,v])=>'<div><dt>'+esc(tlEtikett(k))+'</dt><dd>'+tlVarde(k,v,d)+'</dd></div>').join('')+'</dl>';
}
// Kort sammanfattning av ett från- eller till-objekt, som text.
function tlSammanfatta(o){
 if(!o||typeof o!=='object'||Array.isArray(o))return '–';
 const delar=[],ta=k=>{const v=o[k];if(v===null||v===undefined||v===''||typeof v==='object'||k==='sa_gors')return;delar.push(tlEtikett(k)+': '+tlText(k,v));};
 for(const k of TL_SAMMAN){if(delar.length>=4)break;if(Object.hasOwn(o,k)&&!((k==='leverantor'||k==='modell')&&o.val))ta(k);}
 for(const k of Object.keys(o)){if(delar.length>=4)break;if(!TL_SAMMAN.includes(k))ta(k);}
 return delar.join(' · ')||'–';
}
function tlUtfall(s){
 const u=s.resultat?.utfall,[t,k]=TL_STATUS[u]||[u,''];
 const kost=typeof s.resultat?.kostnad_sek==='number'?'<span class="dampad">'+esc(kr(s.resultat.kostnad_sek))+'</span>':'';
 return (u?'<span class="chip '+k+'">'+esc(t)+'</span>':'')+kost;
}
// Ordern som en överstyrning gäller: byggordern själv, eller försökets byggorder (samma del och rättning,
// närmast före försöket).
function tlOrderMal(x){
 if(!x||x.typ!=='byggorder'||!new RegExp('^'+UUID+'$').test(x.kalla_id))return null;
 return {kalla:'byggorder',id:x.kalla_id,rubrik:x.rubrik,status:x.beslut?.status??null,bygg:x.beslut?.bygg??null,godkand_min:x.beslut?.godkand_min??null};
}
function tlMal(s){
 if(s.typ==='byggorder')return tlOrderMal(s);
 if(s.typ!=='forsok')return null;
 const o=s.observation||{},t=Date.parse(s.tid);
 if(o.del_nr==null)return null;
 const kand=(tlData?.rader?.data||[]).filter(x=>x.typ==='byggorder'&&x.observation?.del_nr===o.del_nr&&(x.observation?.rattning??0)===(o.rattning??0)&&!(Date.parse(x.tid)>t))
  .sort((a,b)=>(Date.parse(b.tid)-Date.parse(a.tid))||(b.steg_nr-a.steg_nr));
 return tlOrderMal(kand[0]);
}
function tlOverstyrHtml(s){
 const m=tlMal(s);
 if(!m)return '<p class="dampad">Ordern för försöket finns inte i tidslinjen, så försöket kan inte överstyras här. Överstyr byggordern i stället.</p>';
 if(m.status==='godkand')return '<p class="dampad">Delen är godkänd; det finns inget nästa försök att styra.</p>';
 const mod=tlData.modeller.data||[];
 return '<details class="fas-details"><summary>Överstyr Zeus beslut</summary><form class="formular styr-form" data-tl-form="overstyr" data-nyckel="'+esc(tlNyckel(s))+'">'
  +'<p class="dampad">Gäller '+esc(m.rubrik)+(m.bygg?' · byggs nu med '+esc(m.bygg):'')+'. Nästa försök på delen följer ditt val; det Zeus redan gjort ändras inte.</p>'
  +'<label>Modell<select name="modellval"><option value="">Behåll Zeus val</option>'+mod.map(x=>'<option value="'+esc(x.leverantor+'|'+x.modell)+'">'+esc(x.leverantor+' / '+x.modell)+'</option>').join('')+'<option value="annan">Annan modell (skriv nedan)</option></select></label>'
  +(tlData.modeller.fel?'<p class="dampad">Modellistan kunde inte läsas; skriv leverantör och modell.</p>':'')
  +'<label>Leverantör (vid annan modell)<input name="leverantor" maxlength="40"></label><label>Modell-id (vid annan modell)<input name="modell" maxlength="100"></label>'
  +'<label>Godkänd tid i minuter (1–180, tomt = behåll)<input name="godkand_min" type="number" min="1" max="180" step="1" inputmode="numeric"></label>'
  +'<label>Dela upp delen<select name="dela"><option value="">Behåll Zeus val</option><option value="ja">Ja, dela upp</option><option value="nej">Nej, bygg i ett</option></select></label>'
  +'<label>Orsak (10–2 000 tecken)<textarea name="orsak" maxlength="2000" required></textarea></label>'
  +'<div class="rad"><button type="submit" class="primar"'+tlDis()+'>Överstyr</button></div></form></details>';
}
// Tre korta punkter per steg (Tobias 2026-11-03: "korta ner det betydligt och bara ge mig 3 key take aways"):
// vad som hände, varför, och vad som händer nu. Hela underlaget (de åtta fälten) ligger kvar bakom en detalj.
const tlKort=(v,n=160)=>{const s=String(v??'').replace(/\s+/g,' ').trim();return [...s].length>n?[...s].slice(0,n-1).join('')+'…':s;};
function tlAvv(a){const p=a&&typeof a==='object'?a.procent:null;return typeof p==='number'?(p>0?'+':'')+p.toLocaleString('sv-SE')+' % mot prognos':'';}
function tlTre(s){
 const o=s.observation||{},b=s.bedomning||{},be=s.beslut||{},r=s.resultat||{},n=s.nasta_steg||{};
 const st=v=>TL_STATUS[v]?.[0]||v||'okänt';
 const kost=[typeof r.kostnad_sek==='number'?kr(r.kostnad_sek):'',typeof r.minuter==='number'?r.minuter.toLocaleString('sv-SE')+' min':'',tlAvv(r.avvikelse?.kostnad??r.avvikelse)].filter(Boolean).join(', ');
 let hande='',varfor='';
 if(s.typ==='forsok'){
  hande=st(r.utfall)+(r.felsignatur?' ('+r.felsignatur+')':'')+(kost?' · '+kost:'')+(r.sammanfattning?'. '+r.sammanfattning:'');
  varfor=(be.val?'Zeus valde '+be.val+(be.niva!=null?' (nivå '+be.niva+')':''):'Zeus valde byggare')+(b.motivering?': '+b.motivering:be.orsak?': '+be.orsak:'');
 }else if(s.typ==='byggorder'){
  hande=st(be.status||r.utfall)+(kost?' · '+kost:'');
  varfor=(be.bygg?'Byggs med '+be.bygg+(be.granskare?', granskas av '+be.granskare:''):'Ingen byggare vald än')+(b.valmotivering?'. '+b.valmotivering:'');
 }else if(s.typ==='planversion'){
  hande='Version '+(o.version??'?')+' med '+(o.delar??'?')+' delar'+(typeof b.total_sek==='number'?' för '+kr(b.total_sek):'')+' · '+st(be.status);
  varfor=b.motivering||'Zeus föreslog planen.';
 }else if(s.typ==='agarbeslut'){
  hande='Ditt svar: '+st(be.status)+(be.kommentar?' – '+be.kommentar:'');
  varfor=b.rekommendation?'Zeus rekommenderade: '+b.rekommendation:(o.forklaring||'Zeus frågade dig.');
 }else{
  hande='Du ändrade '+tlSammanfatta(be.fran)+' → '+tlSammanfatta(be.till);
  varfor=be.orsak||b.orsak||'–';
 }
 return [['Hände',hande],['Varför',varfor],['Nu',n.regel||'–']].map(([k,v])=>[k,tlKort(v)||'–']);
}
function tlDetaljHtml(s){
 let h='<div class="tl-detalj"><ul class="tl-tre">'+tlTre(s).map(([k,v])=>'<li><b>'+k+':</b> '+esc(v)+'</li>').join('')+'</ul>';
 if(s.typ==='forsok'||s.typ==='byggorder')h+=tlOverstyrHtml(s);
 // Tobias 2026-11-03: en fråga som väntar besvaras i Beslutskön, inte här; säg vad ja och nej betyder och länka dit.
 if(s.typ==='agarbeslut'&&s.beslut?.status==='vantar'){
  const alt=s.alternativ||{};
  h+='<div class="tl-svara">'+(alt.vid_ja?'<p><b>Ja betyder:</b> '+esc(tlKort(alt.vid_ja,200))+'</p>':'')+(alt.vid_nej?'<p><b>Nej betyder:</b> '+esc(tlKort(vidNejText(alt.vid_nej),200))+'</p>':'')
   +'<p><a href="#beslut">Svara i beslutskön →</a></p></div>';
 }
 return h+'<details class="fas-details tl-allt"><summary>Visa hela underlaget</summary><div class="tl-falten">'+TL_FALT.map(([k,t])=>'<section class="tl-falt"><h4>'+t+'</h4>'+tlVarde(k,s[k],0)+'</section>').join('')
  +'<details class="fas-details tl-ra"><summary>Visa rådata</summary><pre>'+esc(JSON.stringify(s,null,2))+'</pre></details></div></details></div>';
}
function tlStegHtml(s){
 const k=tlNyckel(s),oppen=tlOppna.has(k);
 let h='<li class="tl-steg" data-tl-typ="'+esc(s.typ)+'"><div class="rad tl-kort"><span class="dampad tl-tid">'+esc(tid(s.tid))+'</span><span class="tl-typ">'+esc(TL_TYP[s.typ]||s.typ)+'</span>'
  +'<b class="tl-rubrik">'+esc(s.rubrik)+'</b>'+tlUtfall(s)
  +'<button type="button" class="tl-visa" data-tl-atgard="visa" data-nyckel="'+esc(k)+'" aria-expanded="'+oppen+'">'+(oppen?'Dölj':'Visa detaljer')+'</button></div>';
 if(s.typ==='overstyrning'){
  const b=s.beslut||{};
  h+='<p class="tl-frantill"><span class="dampad">Från</span> '+esc(tlSammanfatta(b.fran))+' → <span class="dampad">Till</span> '+esc(tlSammanfatta(b.till))+'</p>'
   +'<p class="tl-orsak"><span class="dampad">Orsak:</span> '+esc(b.orsak||s.bedomning?.orsak||'–')+'</p>';
 }
 return h+(oppen?tlDetaljHtml(s):'')+'</li>';
}
function tlPausHtml(){
 const p=tlData.paus;
 if(p.fel)return '<div class="tl-kontroll"><h3>Paus</h3><p class="tom" role="alert">'+esc(p.fel)+'. Pausläget visas inte som aktivt.</p></div>';
 const r=p.data,lage=r?.lage||'aktiv';
 const chip={aktiv:['Zeus arbetar','projekt'],pausar:['Pausas när pågående del är klar','hog'],pausad:['Pausat','fel']}[lage];
 const nar=lage==='pausar'?' · begärd '+tid(r.begard_at):lage==='pausad'&&r.pausad_at?' · sedan '+tid(r.pausad_at):'';
 const pausa=lage==='aktiv';
 return '<div class="tl-kontroll"><h3>Paus</h3><div class="rad"><span class="chip '+chip[1]+'">'+chip[0]+'</span><span class="dampad">'+esc(nar.replace(/^ · /,''))+'</span></div>'
  +'<p class="dampad">'+(pausa?'Pågående del får bli klar. Sedan startar inga nya delar eller molnkörningar förrän du återupptar.':lage==='pausar'?'Inga nya delar startar. Projektet blir pausat när det som pågår är klart.':'Inget arbete pågår. Projektet fortsätter där det var när du återupptar.')+'</p>'
  +'<details class="fas-details"><summary>'+(pausa?'Pausa efter denna del':'Återuppta')+'</summary><form class="formular styr-form" data-tl-form="'+(pausa?'pausa':'ateruppta')+'">'
  +'<label>Orsak (valfri, 10–2 000 tecken)<textarea name="orsak" maxlength="2000"></textarea></label>'
  +'<div class="rad"><button type="submit" class="'+(pausa?'farlig':'primar')+'"'+tlDis()+'>'+(pausa?'Pausa efter pågående del':'Återuppta projektet')+'</button></div></form></details></div>';
}
function tlKandidatText(typ,k){
 if(typ==='kod')return 'Del '+(k.del_nr??'?')+': '+(k.titel||'')+(k.pr_nummer?' (PR #'+k.pr_nummer+')':'')+' · '+String(k.verifierad_sha).slice(0,7)+(k.godkand_at?' · '+tid(k.godkand_at):'');
 if(typ==='plan')return 'Version '+(k.version??'?')+' · '+(k.delar??'?')+' delar · '+kr(k.total_sek);
 return (k.fran??'?')+' → '+(k.till??'?')+(k.skapad_at?' · '+tid(k.skapad_at):'')+(k.motivering?' · '+k.motivering:'');
}
const tlKandidatVarde=(typ,k)=>typ==='kod'&&/^[0-9a-f]{40}$/.test(String(k?.verifierad_sha))?k.verifierad_sha:typ==='plan'&&new RegExp('^'+UUID+'$').test(String(k?.plan_id))?k.plan_id:null;
function tlAterHtml(){
 const a=tlAter,typ=a?.typ||'kod',svar=a?.svar||null;
 const kand=svar&&Array.isArray(svar.kandidater)?svar.kandidater.filter(k=>k&&typeof k==='object'):[];
 let h='<div class="tl-kontroll tl-bred"><h3>Återställ</h3><p class="dampad">Välj vad som ska återställas och förhandsvisa. Inget ändras förrän du bekräftar med en orsak.</p>'
  +'<form class="formular styr-form" data-tl-form="forhandsvisa"><label>Vad<select name="typ">'+Object.entries(TL_ATER_TYP).map(([k,t])=>'<option value="'+k+'"'+(k===typ?' selected':'')+'>'+t+'</option>').join('')+'</select></label>';
 if(svar&&typ!=='autonomi'){
  const val=kand.map(k=>[tlKandidatVarde(typ,k),tlKandidatText(typ,k)]).filter(([v])=>v);
  h+=val.length?'<label>Mål<select name="mal"><option value="">Välj mål</option>'+val.map(([v,t])=>'<option value="'+esc(v)+'"'+(v===a.mal?' selected':'')+'>'+esc(t)+'</option>').join('')+'</select></label>'
   :'<p class="dampad">'+(typ==='kod'?'Inga verifierade versioner av godkända delar finns.':'Inga ersatta planversioner finns.')+'</p>';
 }
 h+='<p class="dampad">'+esc(TL_ATER_HJALP[typ])+'</p><div class="rad"><button type="submit"'+tlDis()+'>Förhandsvisa</button></div></form>';
 if(a?.fel)h+='<p class="tom" role="alert">'+esc(a.fel)+'</p>';
 if(svar){
  const valj=typ!=='autonomi'&&!a.mal;
  h+='<div class="styr-ruta'+(svar.giltig?'':' varn')+'" data-tl-forhandsvisning>'
   +(valj?'<p>Välj ett mål ur listan och förhandsvisa igen.</p>':svar.giltig?'<p><b>Det här händer om du bekräftar</b></p>':'<p role="alert"><b>Går inte att återställa:</b> '+esc(svar.hinder||'okänt hinder')+'</p>')
   +(!valj?'<div class="tl-frantill-rad"><div><h4>Nu</h4>'+tlVarde('fran',svar.fran,1)+'</div><div><h4>Efter</h4>'+tlVarde('till',svar.till&&typeof svar.till==='object'?Object.fromEntries(Object.entries(svar.till).filter(([k])=>k!=='sa_gors')):svar.till,1)+'</div></div>'
     +(svar.till?.sa_gors?'<p><span class="dampad">Så görs det:</span> '+esc(svar.till.sa_gors)+'</p>':''):'')
   +(typ==='autonomi'&&kand.length?'<p class="dampad">Zeus ändringar av nivån:</p><ul>'+kand.slice(0,20).map(k=>'<li>'+esc(tlKandidatText(typ,k))+'</li>').join('')+'</ul>':'')
   +'</div>';
  const kan=svar.giltig===true&&!valj&&tlKanSkriva();
  h+='<form class="formular styr-form" data-tl-form="aterstall"><label>Orsak (10–2 000 tecken)<textarea name="orsak" maxlength="2000" required></textarea></label>'
   +'<div class="rad"><button type="submit" class="farlig" data-tl-bekrafta'+(kan?'':' disabled')+'>Återställ '+esc(TL_ATER_TYP[typ].toLowerCase())+'</button>'+(svar.giltig===true?'':'<span class="dampad">Avstängd: '+esc(svar.hinder||'förhandsvisningen är inte giltig')+'</span>')+'</div></form>';
 }
 return h+'</div>';
}
function tlStyrHtml(){
 return '<div class="tl-styr"><h3>Styr Zeus</h3>'
  +'<div class="tl-kontroll"><h3>Korrigera riktning</h3><p class="dampad">Säg vad Zeus ska göra annorlunda. Zeus föreslår en ny planversion som hamnar i beslutskön; inget byggs på den förrän du har sagt ja.</p>'
  +'<details class="fas-details"><summary>Korrigera riktning</summary><form class="formular styr-form" data-tl-form="riktning">'
  +'<label>Instruktion till Zeus (10–2 000 tecken)<textarea name="instruktion" maxlength="2000" required></textarea></label>'
  +'<div class="rad"><button type="submit" class="primar"'+tlDis()+'>Skicka riktningen</button></div></form></details></div>'
  +'<div class="tl-kontroll"><h3>Överstyr ett beslut</h3><p class="dampad">Fäll ut ett försök eller en byggorder i tidslinjen nedan och välj Överstyr Zeus beslut.</p></div>'
  +tlPausHtml()+tlAterHtml()+'</div>';
}
function tlListaHtml(){
 const r=tlData.rader;
 if(r.fel)return '<h3>Tidslinje</h3><p class="tom" role="alert">'+esc(r.fel)+'. Inget visas som tomt.</p>';
 const rader=[...r.data].sort((a,b)=>b.steg_nr-a.steg_nr);
 if(!rader.length)return '<h3>Tidslinje</h3><p class="dampad">Zeus har inte tagit några steg i projektet än.</p>';
 const visas=rader.slice(0,tlAntal);
 return '<h3>Tidslinje · '+rader.length+' steg, senaste överst</h3><ol class="tl-lista-steg">'+visas.map(tlStegHtml).join('')+'</ol>'
  +(rader.length>visas.length?'<div class="rad"><button type="button" data-tl-atgard="fler">Visa fler ('+(rader.length-visas.length)+' till)</button></div>':'');
}
function tlRita(){
 const el=document.getElementById('styrTidslinje');if(!el||!tlData)return;
 const osaker=tlOsaker.has(tlProjektId);
 el.innerHTML='<h2>Tidslinje och styrning</h2><p class="dampad">Vad Zeus har gjort i projektet, steg för steg, och hur du styr det.</p>'
  +'<p role="status" aria-live="polite" class="'+(osaker?'fas-fel':'dampad')+'" id="tlStatus">'+esc(osaker?TL_OBEKRAFTAT:tlMeddelande)+'</p>'
  +(osaker?'<div class="rad"><button type="button" data-tl-atgard="kontrollerat">Läs om och kontrollera</button></div>':'')
  +tlStyrHtml()+tlListaHtml();
}

// ---- skrivningar ----
// Ett meddelande utan omritning, så att det ägaren har skrivit i formuläret står kvar.
function tlMeddela(t){tlMeddelande=t;const el=document.getElementById('tlStatus');if(el)el.textContent=t;else tlRita();return null;}
async function tlSkriv({rpc,args,argsSchema,svarSchema,fraga,kontroll,klart,efter}){
 if(!tlKanSkriva())return null;
 if(!schemaCheck(argsSchema,args))return tlMeddela('Uppgifterna följer inte kontraktet. Inget skickades.');
 if(!confirm(fraga))return null;
 const id=tlProjektId;
 tlUpptagen=true;tlMeddelande='Skickar…';tlRita();
 let ok=null;
 try{
  const r=await sb.rpc(rpc,args);
  if(fasSparr(r.error)){tlMeddelande=tlSparrText(r.error);return null;}
  if(r.error&&fasSaknas(r.error)&&!r.data){tlMeddelande=TL_EJ_DRIFT+'. Inget skickades.';return null;}
  if(r.error||!schemaCheck(svarSchema,r.data)||!kontroll(r.data))throw new Error('obekräftat');
  tlMeddelande=typeof klart==='function'?klart(r.data):klart;toast(tlMeddelande);ok=r.data;
  if(efter)efter(r.data);
  return r.data;
 }catch{tlOsaker.add(id);tlMeddelande=TL_OBEKRAFTAT;return null;}
 finally{tlUpptagen=false;if(tlProjektId===id){if(ok)await ritaStyrTidslinje(id);else tlRita();}}
}
const tlFalt=(form,n)=>form?.querySelector?.('[name="'+n+'"]')||null;
const tlVardeI=(form,n)=>String(tlFalt(form,n)?.value??'').trim();
async function tlRiktning(form){
 const id=tlProjektId,instr=tlVardeI(form,'instruktion');
 if(!tlTextOk(instr))return tlMeddela('Instruktionen måste vara 10–2 000 tecken. Inget skickades.');
 return tlSkriv({rpc:'zeus_riktning_korrigera',args:{p_projekt:id,p_instruktion:instr},argsSchema:TL_V3.riktningArgs,svarSchema:TL_V3.riktningSvar,
  fraga:'Korrigera riktningen för projektet?\n\n'+instr+'\n\nZeus föreslår en ny planversion som hamnar i beslutskön. Den godkända planen gäller tills du har sagt ja; inget byggs på den nya riktningen före det.',
  kontroll:d=>d.project_id===id&&d.status==='planering_lagd',
  klart:'Riktningen är skickad. Ett nytt planförslag kommer i beslutskön; inget byggs förrän du har sagt ja.'});
}
async function tlPausa(form,pausa){
 const id=tlProjektId,p=tlData?.paus;
 if(!p||p.fel)return tlMeddela('Pausläget är okänt. Läs om innan du pausar eller återupptar.');
 const lage=p.data?.lage||'aktiv';
 if(pausa!==(lage==='aktiv'))return tlMeddela('Pausläget har ändrats. Läs om och försök igen.');
 const orsak=tlVardeI(form,'orsak');
 if(orsak&&!tlTextOk(orsak))return tlMeddela('Orsaken måste vara 10–2 000 tecken, eller tom. Inget skickades.');
 const args={p_projekt:id};if(orsak)args.p_orsak=orsak;
 if(pausa)return tlSkriv({rpc:'zeus_projekt_pausa_checkpoint',args,argsSchema:TL_V3.pausArgs,svarSchema:TL_V3.pausSvar,
  fraga:'Pausa projektet efter pågående del?\n\nDet som pågår får bli klart. Sedan startar inga nya delar eller molnkörningar förrän du återupptar.'+(orsak?'\n\nOrsak: '+orsak:''),
  kontroll:d=>d.project_id===id&&['pausar','pausad'].includes(d.lage),
  klart:d=>d.lage==='pausad'?'Projektet är pausat. Inget pågick, så pausen gäller direkt.':'Projektet pausas när pågående del är klar. Inga nya delar startar.'});
 return tlSkriv({rpc:'zeus_projekt_ateruppta',args,argsSchema:TL_V3.aterupptaArgs,svarSchema:TL_V3.aterupptaSvar,
  fraga:'Återuppta projektet?\n\nZeus fortsätter med nästa del i den godkända planen.'+(orsak?'\n\nOrsak: '+orsak:''),
  kontroll:d=>d.project_id===id&&d.lage==='aktiv',
  klart:d=>'Projektet arbetar igen.'+(d.nasta_order?' Nästa del har fått sin order.':'')});
}
async function tlOverstyr(form){
 const s=(tlData?.rader?.data||[]).find(x=>tlNyckel(x)===form?.dataset?.nyckel&&(x.typ==='forsok'||x.typ==='byggorder'));
 const m=s&&tlMal(s);
 if(!m)return tlMeddela('Steget kan inte överstyras här. Inget skickades.');
 if(m.status==='godkand')return tlMeddela('Delen är redan godkänd; det finns inget nästa försök att styra.');
 const nytt={},val=tlVardeI(form,'modellval');
 if(val==='annan'){
  const l=tlVardeI(form,'leverantor'),mo=tlVardeI(form,'modell');
  if(!l||!mo)return tlMeddela('Ange både leverantör och modell-id för en annan modell.');
  nytt.leverantor=l;nytt.modell=mo;
 }else if(val){
  const x=(tlData.modeller.data||[]).find(y=>y.leverantor+'|'+y.modell===val);
  if(!x)return tlMeddela('Modellen finns inte i listan. Läs om och välj igen.');
  nytt.leverantor=x.leverantor;nytt.modell=x.modell;
 }
 const min=tlVardeI(form,'godkand_min');
 if(min!==''){const n=Number(min.replace(',','.'));if(!Number.isFinite(n)||n<1||n>180)return tlMeddela('Godkänd tid måste vara 1–180 minuter.');nytt.godkand_min=n;}
 const dela=tlVardeI(form,'dela');
 if(dela==='ja')nytt.dela=true;else if(dela==='nej')nytt.dela=false;
 if(!Object.keys(nytt).length)return tlMeddela('Välj minst en ändring: modell, godkänd tid eller dela upp.');
 const orsak=tlVardeI(form,'orsak');
 if(!tlTextOk(orsak))return tlMeddela('Orsaken måste vara 10–2 000 tecken. Inget skickades.');
 const rader=[nytt.modell?'Modell: '+nytt.leverantor+' / '+nytt.modell:'',nytt.godkand_min!==undefined?'Godkänd tid: '+nytt.godkand_min+' min':'',nytt.dela!==undefined?'Dela upp: '+(nytt.dela?'ja':'nej'):''].filter(Boolean);
 return tlSkriv({rpc:'zeus_beslut_overstyr',args:{p_kalla:m.kalla,p_id:m.id,p_nytt:nytt,p_orsak:orsak},argsSchema:TL_V3.overstyrArgs,svarSchema:TL_V3.overstyrSvar,
  fraga:'Överstyr Zeus beslut för '+m.rubrik+'?\n\nDitt val:\n'+rader.join('\n')+'\n\nOrsak: '+orsak+'\n\nNästa förbedömning och nästa försök på delen följer ditt val. Det Zeus redan gjort ändras inte.',
  kontroll:d=>d.order_id===m.id,
  klart:d=>'Överstyrningen gäller från nästa försök på delen.'+(d.ersatter?' Den ersätter ditt tidigare val.':'')});
}
async function tlForhandsvisa(form){
 if(!tlKanSkriva())return null;
 const id=tlProjektId,typ=tlVardeI(form,'typ');
 if(!Object.hasOwn(TL_ATER_TYP,typ))return tlMeddela('Välj kod, plan eller autonomi.');
 const mal=typ==='autonomi'||tlAter?.typ!==typ?null:tlVardeI(form,'mal')||null;
 const args={p_projekt:id,p_typ:typ,p_mal:mal};
 if(!schemaCheck(TL_V3.forhandArgs,args))return tlMeddela('Uppgifterna följer inte kontraktet. Inget skickades.');
 tlUpptagen=true;tlMeddelande='Förhandsvisar…';tlRita();
 try{
  const r=await sb.rpc('zeus_aterstall_forhandsvisa',args);
  if(tlProjektId!==id)return null;
  if(fasSparr(r.error))tlAter={typ,mal,fel:tlSparrText(r.error)};
  else if(r.error)tlAter={typ,mal,fel:fasSaknas(r.error)?TL_EJ_DRIFT+'.':'Förhandsvisningen kunde inte läsas. Återställ är avstängd.'};
  else if(!schemaCheck(TL_V3.forhandSvar,r.data)||r.data.typ!==typ)tlAter={typ,mal,fel:'Okänt – förhandsvisningen följer inte kontraktet. Återställ är avstängd.'};
  else tlAter={typ,mal,svar:r.data};
  tlMeddelande='';
  return tlAter;
 }catch{tlAter={typ,mal,fel:'Förhandsvisningen kunde inte läsas. Återställ är avstängd.'};return null;}
 finally{tlUpptagen=false;if(tlProjektId===id)tlRita();}
}
async function tlAterstall(form){
 const id=tlProjektId,a=tlAter;
 if(!a?.svar||a.svar.giltig!==true||(a.typ!=='autonomi'&&!a.mal))return tlMeddela('Förhandsvisa en giltig återställning först.');
 const orsak=tlVardeI(form,'orsak');
 if(!tlTextOk(orsak))return tlMeddela('Orsaken måste vara 10–2 000 tecken. Inget skickades.');
 const typ=a.typ,till=a.svar.till||{};
 return tlSkriv({rpc:'zeus_aterstall',args:{p_projekt:id,p_typ:typ,p_mal:a.mal,p_orsak:orsak},argsSchema:TL_V3.aterstallArgs,svarSchema:TL_V3.aterstallSvar,
  fraga:'Återställ '+TL_ATER_TYP[typ].toLowerCase()+'?\n\nNu: '+tlSammanfatta(a.svar.fran)+'\nEfter: '+tlSammanfatta(till)+(till.sa_gors?'\n\n'+till.sa_gors:'')+'\n\nOrsak: '+orsak,
  kontroll:d=>d.typ===typ&&(typ!=='kod'||d.mal_sha===undefined||d.mal_sha===a.mal),
  klart:d=>d.status==='begard'?'Återställningen är begärd. Molnet öppnar en PR'+(d.gren?' från grenen '+d.gren:'')+'; kvittot syns i tidslinjen.'
   :d.status==='forslag'?'Planen är ett nytt förslag'+(d.version?' (version '+d.version+')':'')+' i beslutskön. Inget byggs förrän du har sagt ja.'
   :'Autonominivån är återställd'+(d.niva_nu?' (nu '+d.niva_nu+')':'')+'.',
  efter:()=>{tlAter=null;}});
}
async function tlFormular(form){
 if(!tlData||!form?.dataset)return null;
 const typ=form.dataset.tlForm;
 if(typ==='riktning')return tlRiktning(form);
 if(typ==='pausa')return tlPausa(form,true);
 if(typ==='ateruppta')return tlPausa(form,false);
 if(typ==='overstyr')return tlOverstyr(form);
 if(typ==='forhandsvisa')return tlForhandsvisa(form);
 if(typ==='aterstall')return tlAterstall(form);
 return null;
}
async function tlAtgard(atgard,el){
 if(!tlData)return false;
 if(atgard==='visa'){const k=el?.dataset?.nyckel;if(!k)return false;if(tlOppna.has(k))tlOppna.delete(k);else tlOppna.add(k);tlRita();return true;}
 if(atgard==='fler'){tlAntal+=TL_SIDA;tlRita();return true;}
 if(atgard==='kontrollerat'){
  const id=tlProjektId;if(!id)return false;
  await ritaStyrTidslinje(id);
  if(tlOsaker.has(id)&&tlData&&!tlData.rader.fel&&confirm('Läget är nu omläst. Har du kontrollerat om den förra åtgärden redan genomfördes? Gör inget nytt försök om den gjorde det.')){tlOsaker.delete(id);tlMeddelande='Kontrollerat. Du kan fortsätta.';tlRita();}
  return true;
 }
 return false;
}
document.addEventListener('click',e=>{const t=e.target?.closest?.('[data-tl-atgard]');if(t){e.preventDefault?.();tlAtgard(t.dataset.tlAtgard,t);}});
document.addEventListener('submit',e=>{const f=e.target;if(f?.dataset?.tlForm){e.preventDefault();tlFormular(f);}});
