// ---------- v3: Projekt → cellens Arbetsrum: trådar och samtal (196) ----------
// ritaArbTradar(projekt) fyller <section id="arbTradar"> i Arbetsrum. Varje källa läses för sig och prövas
// mot sitt kontrakt; en källa som inte kan läsas visas som okänd, aldrig som tom. Finns vyerna inte i
// databasen än visas "Okänt – migration 196 är inte i drift". Ägaren skriver i en tråd i ett av fyra lägen:
// Beställ och Planera skapar arbete (ett tillägg i projektets krav, eller ett planeringsuppdrag) och kräver
// confirm(); Fråga och Felsök sparar en fråga och ber Zeus-dialogen svara med cellens kontext och trådens
// historik. Varje skrivning prövas mot args-kontraktet och räknas klar först när svaret följer
// response-kontraktet. Ett obekräftat svar låser skrivningarna i cellen tills ägaren har läst om och
// kontrollerat läget. Kostnaden visas per körning vid varje uppdrag och svar som meddelandet ledde till.
const TRAD_V3={
 status:@contract("views/zeus_trad_status.row.schema.json"),
 meddelande:@contract("views/zeus_trad_meddelanden.row.schema.json"),
 korning:@contract("views/zeus_trad_korningar.row.schema.json"),
 milstolpar:@contract("views/zeus_milstolpar_status.row.schema.json"),
 skapaArgs:@contract("rpc/zeus_trad_skapa.args.schema.json"),
 skapaSvar:@contract("rpc/zeus_trad_skapa.response.schema.json"),
 skickaArgs:@contract("rpc/zeus_trad_skicka.args.schema.json"),
 skickaSvar:@contract("rpc/zeus_trad_skicka.response.schema.json"),
 dialogFraga:@contract("zeus-dialog/request.schema.json"),
 dialogSvar:@contract("zeus-dialog/response.schema.json")
};
const TRAD_EJ_DRIFT='Okänt – migration 196 är inte i drift';
const TRAD_LAGEN={bestall:['Beställ','Zeus bygger det du beställer: ett tillägg i projektets krav som blir ett bygguppdrag.'],
 planera:['Planera','Zeus tar fram ett förslag till byggplan med ditt önskemål. Planen kommer som en fråga i beslutskön.'],
 felsok:['Felsök','Zeus letar efter orsaken med cellens läge och trådens historik. Inget arbete startas.'],
 fraga:['Fråga','Zeus svarar med cellens kontext och trådens historik. Inget arbete startas.']};
const TRAD_STATUS={skickat:['Skickat','projekt'],vantar_svar:['Väntar på svar','hog'],besvarad:['Besvarad',''],svar:['Svar','zeus']};
const TRAD_UPPDRAG={pending:'I kö',claimed:'Tagen',running:'Arbetar',waiting_approval:'Väntar på godkännande',completed:'Klar',failed:'Misslyckades',cancelled:'Avbruten',done_test:'Klar (prov)',
 begard:'Begärd',startad:'Startad',klar:'Klar',misslyckad:'Misslyckades',avbruten:'Avbruten',reserverad:'Pågår',fel:'Fel'};
const TRAD_PAGAR=new Set(['pending','claimed','running','waiting_approval','begard','startad','reserverad']);
const TRAD_TILLAGG={mottagen:'Mottagen',inplanerad:'Inplanerad',byggs:'Byggs',verifierad:'Verifierad',hinder:'Hinder',ersatt:'Ersatt'};
const TRAD_KALLA={uppdrag:'Uppdrag',moln:'Molnkörning',dialog:'Zeus svar'};
const TRAD_OBEKRAFTAT='Svaret kunde inte bekräftas. Åtgärden kan ha genomförts. Läs om och kontrollera läget innan du försöker igen; inget skickas om automatiskt.';
let tradData=null,tradProjektId=null,tradSlug=null,tradVald=null,tradUpptagen=false,tradMeddelande='',tradSvar=null;
const tradOsaker=new Set();
function tradSaknas(e){const k=String(e?.code||''),m=String(e?.message||'');return k==='42P01'||k==='42883'||k==='PGRST205'||k==='PGRST202'||/does not exist|schema cache/i.test(m);}
async function tradLasVy(namn,schema,id,bygg=q=>q){
 const {data,error}=await bygg(sb.from(namn).select('*').eq('project_id',id));
 if(error)throw new Error(tradSaknas(error)?TRAD_EJ_DRIFT:'Okänt – '+namn+' kunde inte läsas');
 if(!Array.isArray(data)||data.some(r=>!schemaCheck(schema,r)||r.project_id!==id))throw new Error('Okänt – '+namn+' följer inte kontraktet');
 return data;
}
async function tradLas(id){
 const [tradar,meddelanden,korningar,milstolpar]=await Promise.all([
  las(()=>tradLasVy('zeus_trad_status',TRAD_V3.status,id,q=>q.order('skapad_at'))),
  las(()=>tradLasVy('zeus_trad_meddelanden',TRAD_V3.meddelande,id,q=>q.order('skapad_at').limit(500))),
  las(()=>tradLasVy('zeus_trad_korningar',TRAD_V3.korning,id,q=>q.limit(1000))),
  las(()=>tradLasVy('zeus_milstolpar_status',TRAD_V3.milstolpar,id,q=>q.order('skapad_at')))
 ]);
 return {tradar,meddelanden,korningar,milstolpar};
}
const tradKanSkriva=()=>!!tradData&&!tradData.tradar.fel&&!tradUpptagen&&!tradOsaker.has(tradProjektId);
const tradDis=()=>tradKanSkriva()?'':' disabled';
const tradValdRad=()=>(tradData?.tradar?.data||[]).find(t=>t.trad_id===tradVald)||null;
function tradKr(v){return v===null||v===undefined?'okänd kostnad':kr(v);}
function tradFlikar(d){
 const t=d.tradar.data;
 if(!t.length)return '<p class="dampad">Inga trådar än. Öppna en tråd för det du vill få gjort i cellen.</p>';
 return '<div class="rad trad-flikar" role="tablist" aria-label="Trådar">'+t.map(x=>'<button type="button" role="tab" class="trad-flik'+(x.trad_id===tradVald?' vald':'')+'" aria-selected="'+(x.trad_id===tradVald)+'" data-trad-atgard="valj" data-trad="'+esc(x.trad_id)+'">'
  +esc(x.titel)+(x.vantar_svar?' <span class="chip hog">'+esc(x.vantar_svar)+' väntar</span>':'')+(x.pagaende?' <span class="chip projekt">'+esc(x.pagaende)+' arbetar</span>':'')
  +(x.status==='arkiverad'?' <span class="chip">arkiverad</span>':'')+'</button>').join('')+'</div>';
}
function tradKorningarHtml(rader){
 if(!rader.length)return '';
 return '<ul class="trad-korningar">'+rader.map(k=>'<li><span class="chip'+(TRAD_PAGAR.has(k.status)?' projekt':k.status==='failed'||k.status==='misslyckad'||k.status==='fel'?' fel':'')+'">'+esc(TRAD_UPPDRAG[k.status]||k.status||'Okänt läge')+'</span> '
  +esc(TRAD_KALLA[k.kalla]||k.kalla)+(k.via==='byggorder'?' (byggordern)':'')+' · <b>'+esc(tradKr(k.kostnad_sek))+'</b>'+(k.i_budget?'':' <span class="dampad">GitHub-minuter, utanför budgeten</span>')
  +(k.modell?' <span class="dampad">· '+esc(k.modell)+(k.anrop?' · '+esc(k.anrop)+' anrop':'')+'</span>':'')
  +(k.startad_at?' <span class="dampad">· '+esc(tid(k.startad_at))+(k.klar_at?' – '+esc(tid(k.klar_at)):'')+'</span>':'')+'</li>').join('')+'</ul>';
}
function tradMeddelandeHtml(m,d){
 const [st,stk]=TRAD_STATUS[m.status]||['Okänt','fel'];
 const korn=d.korningar.data?d.korningar.data.filter(k=>k.meddelande_id===m.meddelande_id):null;
 const kan=tradKanSkriva()&&tradValdRad()?.status==='oppen';
 return '<li class="trad-medd '+(m.roll==='zeus'?'zeus':'agaren')+'"><div class="rad"><b>'+(m.roll==='zeus'?'Zeus':'Du')+'</b><span class="chip">'+esc(TRAD_LAGEN[m.lage]?.[0]||m.lage)+'</span><span class="chip '+stk+'">'+esc(st)+'</span><span class="dampad">'+esc(tid(m.skapad_at))+'</span></div>'
  +'<p class="trad-text">'+esc(m.text)+'</p>'
  +(m.milstolpe_id?'<p class="dampad">Milstolpe: '+esc(m.milstolpe||'okänd')+'</p>':'')
  +(m.byggorder_id?'<p class="dampad">Byggorder: '+esc(m.byggorder||'okänd')+(m.byggorder_status?' · '+esc(m.byggorder_status):'')+'</p>':'')
  +(m.tillagg_id!==null&&m.tillagg_id!==undefined?'<p class="dampad">Tillägg #'+esc(m.tillagg_id)+' i projektets krav · '+esc(TRAD_TILLAGG[m.tillagg_status]||m.tillagg_status||'okänt läge')+'</p>':'')
  +(korn===null?'<p class="tom">Körningarna och kostnaden är okända.</p>':tradKorningarHtml(korn))
  +(m.status==='vantar_svar'&&kan?'<div class="rad"><button type="button" data-trad-atgard="fraga-igen" data-meddelande="'+esc(m.meddelande_id)+'"'+tradDis()+'>Be Zeus svara</button></div>':'')+'</li>';
}
function tradSkrivHtml(d,t){
 if(t.status!=='oppen')return '<p class="dampad">Tråden är arkiverad.</p>';
 const ms=(d.milstolpar.data||[]).filter(m=>m.status!=='stoppad');
 return '<details class="trad-details"><summary>Skriv i tråden</summary><form class="formular" data-trad-form="skicka" data-trad="'+esc(t.trad_id)+'">'
  +'<fieldset class="trad-lagen"><legend>Läge</legend>'+Object.entries(TRAD_LAGEN).map(([k,[n,f]],i)=>'<label><input type="radio" name="lage" value="'+k+'"'+(i===3?' checked':'')+'><span><b>'+n+'</b> <span class="dampad">'+f+'</span></span></label>').join('')+'</fieldset>'
  +'<label>Meddelande<textarea name="text" maxlength="4000" required></textarea></label>'
  +(d.milstolpar.fel?'<p class="dampad">Milstolparna kunde inte läsas; meddelandet skickas utan länk.</p>'
   :ms.length?'<label>Länka till en milstolpe (valfritt)<select name="milstolpe"><option value="">Ingen</option>'+ms.map(m=>'<option value="'+esc(m.milstolpe_id)+'">'+esc(m.titel)+'</option>').join('')+'</select></label>':'')
  +'<div class="rad"><button type="submit" class="primar"'+tradDis()+'>Skicka</button><span class="dampad">Beställ och Planera skapar arbete och frågar först.</span></div></form></details>';
}
function tradSvarHtml(){
 if(!tradSvar||tradSvar.trad!==tradVald)return '';
 const s=tradSvar;
 if(s.fel)return '<div class="trad-svar fel" role="alert"><b>Zeus kunde inte svara</b><p>'+esc(s.fel)+'</p></div>';
 return '<div class="trad-svar" role="status"><div class="rad"><b>Zeus svar</b><span class="dampad">'+esc(s.model)+' · '+esc(kr(s.cost_sek))+'</span></div><p class="trad-text">'+esc(s.answer)+'</p>'
  +(s.missing_contexts.length?'<p class="dampad">Saknad kontext: '+esc(s.missing_contexts.join(', '))+'</p>':'')
  +(s.trad_svar_id?'':'<p class="trad-fel">Svaret kunde inte sparas i tråden. Läs om tråden; frågan står kvar som obesvarad.</p>')+'</div>';
}
function tradRita(){
 const el=document.getElementById('arbTradar');if(!el||!tradData)return;
 const d=tradData;
 let h='<h2>Trådar</h2>';
 if(d.tradar.fel)h+='<p class="tom" role="alert">'+esc(d.tradar.fel)+'. Trådarna är okända, inte tomma.</p>';
 else{
  // Från start: tråden med senast aktivitet (vid lika den senast öppnade).
  if(!tradValdRad())tradVald=d.tradar.data.reduce((b,t)=>!b||Date.parse(t.senaste_at||t.skapad_at)>=Date.parse(b.senaste_at||b.skapad_at)?t:b,null)?.trad_id||null;
  h+=tradFlikar(d);
  const t=tradValdRad();
  if(t){
   h+='<div class="trad-yta"><div class="rad trad-huvud"><h3>'+esc(t.titel)+'</h3><span class="dampad">'+esc(t.meddelanden)+' meddelanden · '+esc(t.uppdrag)+' uppdrag · '+esc(kr(t.kostnad_sek))+' i budgeten</span><button type="button" data-trad-atgard="las-om">Läs om</button></div>';
   if(d.meddelanden.fel)h+='<p class="tom" role="alert">'+esc(d.meddelanden.fel)+'. Meddelandena visas inte som tomma.</p>';
   else{const ms=d.meddelanden.data.filter(m=>m.trad_id===t.trad_id);
    h+=ms.length?'<ol class="trad-lista">'+ms.map(m=>tradMeddelandeHtml(m,d)).join('')+'</ol>':'<p class="dampad">Inga meddelanden än.</p>';}
   if(d.korningar.fel)h+='<p class="tom" role="alert">'+esc(d.korningar.fel)+'. Kostnaden per körning är okänd.</p>';
   h+=tradSvarHtml()+tradSkrivHtml(d,t)+'</div>';
  }
  h+='<details class="trad-details"><summary>Ny tråd</summary><form class="formular" data-trad-form="ny"><label>Rubrik<input name="titel" maxlength="200" required></label>'
   +'<div class="rad"><button type="submit"'+tradDis()+'>Öppna tråden</button></div></form></details>';
 }
 const osaker=tradOsaker.has(tradProjektId);
 h+='<p role="status" aria-live="polite" class="'+(osaker?'trad-fel':'dampad')+'" id="tradStatus">'+esc(osaker?TRAD_OBEKRAFTAT:tradMeddelande)+'</p>'
  +(osaker?'<div class="rad"><button type="button" data-trad-atgard="kontrollerat">Läs om och kontrollera</button></div>':'');
 el.innerHTML=h;
}
async function ritaArbTradar(projekt){
 const id=typeof projekt==='string'?projekt:projekt?.id||projekt?.project_id||null;
 const el=document.getElementById('arbTradar');if(!el)return;
 if(!id||!new RegExp('^'+UUID+'$').test(id)){el.innerHTML='<h2>Trådar</h2><p class="tom" role="alert">Okänt – inget projekt är valt.</p>';return;}
 if(id!==tradProjektId){tradMeddelande='';tradVald=null;tradSvar=null;tradSlug=null;}
 // Projektets slug (om den visade vyn ger den) begränsar dialogens projektkontext till cellen.
 const slug=typeof projekt==='object'?projekt?.slug:null;
 if(typeof slug==='string'&&/^[a-z0-9][a-z0-9-]{1,39}$/.test(slug))tradSlug=slug;
 tradProjektId=id;
 const d=await tradLas(id);
 if(tradProjektId!==id)return;
 tradData=d;tradRita();
}
const tradSparr=e=>/zeus_(spärr|konflikt):/.test(String(e?.message||''));
async function tradSkriv({rpc,args,argsSchema,svarSchema,fraga,kontroll,klart}){
 if(!tradKanSkriva()||!schemaCheck(argsSchema,args)){if(tradData&&!tradOsaker.has(tradProjektId)&&!tradUpptagen){tradMeddelande='Uppgifterna följer inte kontraktet. Inget skickades.';tradRita();}return null;}
 if(fraga&&!confirm(fraga))return null;
 const id=tradProjektId;
 tradUpptagen=true;tradMeddelande='Skickar…';tradRita();
 try{
  const r=await sb.rpc(rpc,args);
  if(tradSparr(r.error)){tradMeddelande=String(r.error.message).replace(/^.*zeus_(spärr|konflikt):\s*/,'');return null;}
  if(r.error&&tradSaknas(r.error)&&!r.data){tradMeddelande=TRAD_EJ_DRIFT+'. Inget skickades.';return null;}
  if(r.error||!schemaCheck(svarSchema,r.data)||!kontroll(r.data))throw new Error('obekräftat');
  tradMeddelande=typeof klart==='function'?klart(r.data):klart;return r.data;
 }catch{tradOsaker.add(id);tradMeddelande=TRAD_OBEKRAFTAT;return null;}
 finally{tradUpptagen=false;if(tradProjektId===id)tradRita();}
}
// Zeus-dialogen svarar på en fråga i tråden. Inget arbete skapas; svaret läggs in i tråden av servern.
async function tradDialog(t,text,meddelandeId,nyckel){
 const id=tradProjektId;
 const body={contract_version:1,question:text,contexts:['projects'],...(tradSlug?{project_slug:tradSlug}:{}),idempotency_key:nyckel,project_id:id,trad_id:t.trad_id};
 if(!schemaCheck(TRAD_V3.dialogFraga,body)){tradSvar={trad:t.trad_id,fel:'Frågan följer inte dialogens kontrakt (10–4 000 tecken). Inget skickades.'};return;}
 tradUpptagen=true;tradMeddelande='Zeus svarar…';tradRita();
 try{
  const {data,error}=await sb.functions.invoke('zeus-dialog',{body});
  if(error){let m='';try{m=(await error.context?.json?.())?.message||'';}catch{}throw new Error(m||'Zeus-dialogen svarade inte');}
  if(!schemaCheck(TRAD_V3.dialogSvar,data))throw new Error('svaret följer inte kontraktet');
  tradSvar={trad:t.trad_id,meddelande:meddelandeId,...data,trad_svar_id:data.trad_svar_id??null};
  tradMeddelande=data.trad_svar_id?'Zeus har svarat.':'Zeus svarade, men svaret sparades inte i tråden.';
 }catch(e){tradSvar={trad:t.trad_id,fel:String(e?.message||'okänt fel').slice(0,300)+'. Frågan står kvar som obesvarad; läs om tråden.'};tradMeddelande='';}
 finally{tradUpptagen=false;if(tradProjektId===id)await ritaArbTradar(id);}
}
const tradFalt=(form,n)=>form?.querySelector?.('[name="'+n+'"]')||null;
const tradVarde=(form,n)=>String(tradFalt(form,n)?.value??'').trim();
function tradValtLage(form){const v=form?.querySelector?.('[name="lage"]:checked')?.value??tradVarde(form,'lage');return Object.hasOwn(TRAD_LAGEN,v)?v:'';}
async function tradFormular(form){
 if(!tradData||!form?.dataset)return false;
 const typ=form.dataset.tradForm;
 if(typ==='ny'){
  const args={p_project_id:tradProjektId,p_titel:tradVarde(form,'titel')};
  const svar=await tradSkriv({rpc:'zeus_trad_skapa',args,argsSchema:TRAD_V3.skapaArgs,svarSchema:TRAD_V3.skapaSvar,fraga:'Öppna tråden "'+args.p_titel+'" i cellen?',
   kontroll:s=>s.project_id===args.p_project_id&&s.titel===args.p_titel,klart:'Tråden är öppnad.'});
  if(svar){tradVald=svar.trad_id;await ritaArbTradar(tradProjektId);}
  return !!svar;
 }
 if(typ==='skicka'){
  const t=tradValdRad();
  if(!t||form.dataset.trad!==t.trad_id||t.status!=='oppen')return false;
  const lage=tradValtLage(form),text=tradVarde(form,'text'),ms=tradVarde(form,'milstolpe');
  if(!lage){tradMeddelande='Välj ett läge.';tradRita();return false;}
  if(ms&&!(tradData.milstolpar.data||[]).some(m=>m.milstolpe_id===ms))return false;
  if((lage==='fraga'||lage==='felsok')&&[...text].length<10){tradMeddelande='En fråga till Zeus ska vara minst 10 tecken.';tradRita();return false;}
  if(lage==='bestall'&&([...text].length<10||[...text].length>1000)){tradMeddelande='En beställning ska vara 10–1 000 tecken.';tradRita();return false;}
  const args={p_trad_id:t.trad_id,p_lage:lage,p_text:text,p_request_id:crypto.randomUUID(),p_milstolpe_id:ms||null,p_byggorder_id:null};
  const fraga=lage==='bestall'?'Beställ i '+t.titel+'?\n\n"'+text+'"\n\nDet blir ett tillägg i projektets krav, och Zeus bygger det som ett uppdrag inom projektets budget och kvot. Det kostar pengar.'
   :lage==='planera'?'Be Zeus planera i '+t.titel+'?\n\n"'+text+'"\n\nEtt planeringsuppdrag startas (kostar pengar). Planförslaget kommer som en fråga i beslutskön; inget byggs förrän du säger ja.':null;
  const svar=await tradSkriv({rpc:'zeus_trad_skicka',args,argsSchema:TRAD_V3.skickaArgs,svarSchema:TRAD_V3.skickaSvar,fraga,
   kontroll:s=>s.trad_id===t.trad_id&&s.project_id===tradProjektId&&s.lage===lage&&s.ny===true
    &&(lage==='bestall'?s.tillagg_id!==null&&s.status==='skickat':lage==='planera'?s.tillagg_id===null&&s.status==='skickat':s.status==='vantar_svar'),
   klart:lage==='bestall'?'Beställningen är mottagen. Uppdraget och kostnaden syns här när Zeus börjar.':lage==='planera'?s=>s.task_id===null
    ?'Meddelandet är sparat. Planeringsuppdraget lades inte. Kontrollera produktförslaget och projektets spärrar.'
    :'Planeringen har startat. Förslaget kommer i beslutskön.':'Frågan är sparad.'});
  if(!svar)return false;
  if(lage==='fraga'||lage==='felsok')await tradDialog(t,text,svar.meddelande_id,'trad.'+svar.meddelande_id);
  else await ritaArbTradar(tradProjektId);
  return true;
 }
 return false;
}
async function tradAtgard(atgard,el){
 if(atgard==='kontrollerat'){
  const id=tradProjektId;if(!id)return false;
  await ritaArbTradar(id);
  if(tradOsaker.has(id)&&tradData&&!tradData.tradar.fel&&confirm('Tråden är nu omläst. Har du kontrollerat om den förra åtgärden redan genomfördes? Gör inget nytt försök om den gjorde det.')){tradOsaker.delete(id);tradMeddelande='Kontrollerat. Du kan fortsätta.';tradRita();}
  return true;
 }
 if(atgard==='las-om'){if(tradProjektId)await ritaArbTradar(tradProjektId);return true;}
 if(atgard==='valj'){
  const v=el?.dataset?.trad;if(!(tradData?.tradar?.data||[]).some(t=>t.trad_id===v))return false;
  if(v!==tradVald){tradVald=v;tradSvar=null;tradMeddelande='';}tradRita();return true;
 }
 if(atgard==='fraga-igen'){
  const t=tradValdRad(),m=(tradData?.meddelanden?.data||[]).find(x=>x.meddelande_id===el?.dataset?.meddelande);
  if(!t||!m||m.trad_id!==t.trad_id||m.status!=='vantar_svar'||!tradKanSkriva())return false;
  if(!confirm('Be Zeus svara på frågan igen?\n\n"'+m.text+'"\n\nEtt nytt modellanrop görs (kostar pengar).'))return false;
  await tradDialog(t,m.text,m.meddelande_id,'trad.'+m.meddelande_id+'.'+crypto.randomUUID().slice(0,8));
  return true;
 }
 return false;
}
document.addEventListener('click',e=>{const t=e.target?.closest?.('[data-trad-atgard]');if(t){e.preventDefault?.();tradAtgard(t.dataset.tradAtgard,t);}});
document.addEventListener('submit',e=>{const f=e.target;if(f?.dataset?.tradForm){e.preventDefault();tradFormular(f);}});
