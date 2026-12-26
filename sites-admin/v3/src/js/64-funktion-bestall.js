// ---------- v3: Beställ funktion (K9 / #1153) ----------
// Ägaren beställer en Zeus-funktion från Beslutskön. Formuläret anropar
// zeus_funktion_bestall; listan läser zeus_funktion_bestallning. Texten i vad
// och varfor visas ordagrant (esc), aldrig omskriven. Saknat värde → "Inget just nu".
// Datalagret byggs av Claude (migration); klienten är klar mot kontrakten.
// Utkast (fbUtkast) behålls över omritning så filter/vyBeslut inte raderar inmatning.
// Sökningen är inställningssökningen (#1149, fkInstFiltrera): den visar matchande
// beställningar med länk till raden här i Beslut. Beslut har ingen egen sökning.
// "Saknas i drift" visas bara för koderna som betyder att relationen eller funktionen
// saknas (FB_SAKNAS_KODER); allt annat får en neutral text (LESSONS #1144).
const FB_ARGS=@contract("rpc/zeus_funktion_bestall.args.schema.json");
const FB_SVAR=@contract("rpc/zeus_funktion_bestall.response.schema.json");
const FB_RAD=@contract("views/zeus_funktion_bestallning.row.schema.json");
const FB_PRIO={hog:'Hög',normal:'Normal',lag:'Låg'};
const FB_LAGE={inkommen:'Inkommen',byggplan:'I byggplanen',pagar:'Pågår',levererad:'Levererad'};
const FB_TOM='Inget just nu';
const FB_OBEKRAFTAT='Beställningen kunde inte bekräftas. Listan har lästs om: se efter om raden finns innan du försöker igen.';
const FB_SAKNAS='Datalagret för funktionsbeställningar saknas i drift. Claude bygger migrationen (#1153).';
const FB_LASFEL='Beställningarna kunde inte läsas.';
const FB_SKICKFEL='Beställningen kunde inte skickas.';
const FB_SAKNAS_KODER=['PGRST202','PGRST205','42P01','42883'];
let fbRader=[],fbFel=null,fbFormOppet=false,fbUpptagen=false,fbMeddelande='',fbSenasteHtml='',fbFokusId='';
let fbUtkast={vad:'',varfor:'',prioritet:'normal'};

function fbText(v){return typeof v==='string'&&v.trim()?v:FB_TOM;}
function fbLangd(s){return [...String(s||'')].length;}
function fbTrim(s){return String(s||'').trim();}
function fbNollstallUtkast(){fbUtkast={vad:'',varfor:'',prioritet:'normal'};}
function fbSaknas(e){return FB_SAKNAS_KODER.includes(String(e?.code||''));}

function fbLageHtml(r){
 const etikett=FB_LAGE[r.lage]||fbText(r.lage);
 if(r.lage==='byggplan'){
  const id=fbText(r.byggplan_uppgift);
  return esc(etikett)+(id!==FB_TOM?' · '+esc(id):' · '+esc(FB_TOM));
 }
 if(r.lage==='pagar'){
  const url=typeof r.pr_url==='string'?r.pr_url.trim():'';
  if(/^https:\/\/github\.com\/Carneteg\/Project-Zeus\/pull\/\d+$/i.test(url))
   return esc(etikett)+' · <a href="'+esc(url)+'" rel="noopener noreferrer">Öppna PR</a>';
  return esc(etikett)+' · '+esc(FB_TOM);
 }
 return esc(etikett);
}

function fbSokText(r){
 return ['Beställ funktion',r.vad,r.varfor,FB_PRIO[r.prioritet]||'',FB_LAGE[r.lage]||r.lage||''].join(' ');
}

function fbKort(r){
 const prio=FB_PRIO[r.prioritet]||fbText(r.prioritet);
 return '<article class="beslut niva-zeus" data-fb-rad="'+esc(r.id)+'">'
  +'<div class="huvud"><span class="chip zeus">Zeus · systemet</span>'
  +'<span class="chip">Beställ funktion</span>'
  +(r.prioritet==='hog'?'<span class="chip hog">Prioritet hög</span>':'<span class="chip">Prioritet '+esc(prio)+'</span>')
  +'<span class="nar">'+esc(tid(r.skapad_at)||FB_TOM)+'</span></div>'
  +'<div class="kropp"><h2>'+esc(fbText(r.vad))+'</h2>'
  +'<p><b>Varför:</b> '+esc(fbText(r.varfor))+'</p>'
  +'<p class="dampad"><b>Läge:</b> '+fbLageHtml(r)+'</p>'
  +'</div></article>';
}

function fbFormHtml(){
 if(!fbFormOppet)return '';
 const dis=fbUpptagen?' disabled':'';
 const p=fbUtkast.prioritet||'normal';
 return '<form class="formular" id="fbForm" data-fb-form>'
  +'<label for="fbVad">Vad <span class="dampad">(obligatoriskt, högst 200 tecken)</span></label>'
  +'<input id="fbVad" name="vad" type="text" maxlength="200" required autocomplete="off" value="'+esc(fbUtkast.vad||'')+'"'+dis+'>'
  +'<label for="fbVarfor">Varför <span class="dampad">(obligatoriskt, högst 200 tecken)</span></label>'
  +'<textarea id="fbVarfor" name="varfor" maxlength="200" rows="3" required'+dis+'>'+esc(fbUtkast.varfor||'')+'</textarea>'
  +'<label for="fbPrio">Prioritet</label>'
  +'<select id="fbPrio" name="prioritet"'+dis+'>'
  +'<option value="normal"'+(p==='normal'?' selected':'')+'>Normal</option>'
  +'<option value="hog"'+(p==='hog'?' selected':'')+'>Hög</option>'
  +'<option value="lag"'+(p==='lag'?' selected':'')+'>Låg</option>'
  +'</select>'
  +'<div class="rad"><button type="submit" class="primar"'+dis+'>Skicka beställning</button>'
  +'<button type="button" data-fb-avbryt'+dis+'>Avbryt</button>'
  +'<span class="dampad" role="status" id="fbStatus"></span></div></form>';
}

function fbListaHtml(){
 if(fbFel)return '<p role="alert">'+esc(fbFel)+'</p>';
 if(!fbRader.length)return '<p class="dampad">Inga funktionsbeställningar ännu.</p>';
 return '<div class="beslut-lista" aria-label="Funktionsbeställningar">'+fbRader.map(fbKort).join('')+'</div>';
}

// Träffar i inställningssökningen (#1149). Tom sökning visar inget; läsfel visas neutralt.
function fbSokTraffar(sok){
 const s=String(sok||'').trim().toLocaleLowerCase('sv');
 if(!s)return [];
 return fbRader.filter(r=>fbSokText(r).toLocaleLowerCase('sv').includes(s));
}
function fbInstTraffHtml(sok){
 if(!String(sok||'').trim())return '';
 if(fbFel)return '<p class="dampad" role="alert">Beställ funktion: '+esc(fbFel)+'</p>';
 const t=fbSokTraffar(sok);
 if(!t.length)return '';
 return '<section class="fk-bestall-traffar" aria-label="Funktionsbeställningar som matchar"><h3>Funktionsbeställningar · '+t.length+'</h3><ul>'
  +t.map(r=>'<li><a href="#bygguppdrag" data-fb-ga="'+esc(r.id)+'">'+esc(fbText(r.vad))+'</a> <span class="dampad">· '+esc(FB_LAGE[r.lage]||fbText(r.lage))+' · Öppna under Bygguppdrag →</span></li>').join('')
  +'</ul></section>';
}

function fbSektionHtml(){
 return '<section class="kort" id="fbSektion" aria-label="Beställ funktion">'
  +'<h2>Beställ funktion</h2>'
  +'<p class="dampad">Beställ en ny Zeus-funktion. Raden sparas här och följs till levererad. Texten sparas ordagrant.</p>'
  +'<div class="rad">'+(fbFormOppet?'':'<button type="button" class="primar" data-fb-oppna'+(fbUpptagen?' disabled':'')+'>Beställ funktion</button>')+'</div>'
  +fbFormHtml()
  +(fbMeddelande?'<p role="status">'+esc(fbMeddelande)+'</p>':'')
  +'<p class="dampad">Sök bland beställningarna i <a href="#zeus/installningar">sökningen under Inställningar</a>.</p>'
  +fbListaHtml()
  +'</section>';
}

function fbPaBeslut(){
 return typeof aktuellRutt==='undefined'||!aktuellRutt||['beslut','bygguppdrag'].includes(aktuellRutt.id);
}
// Rita bara i en faktiskt målad Beslut-vy (filter/#beslutStatus), aldrig över felRuta eller annan rutt.
// Tål klientprov utan insertAdjacentHTML/querySelector (kontrakt.yml).
function fbRitaSektion(){
 if(!fbPaBeslut())return;
 const vy=$('vy');
 if(!vy||typeof vy.querySelector!=='function')return;
 const old=vy.querySelector('#fbSektion');
 if(!old&&!vy.querySelector('[data-filter],#beslutStatus,.beslut-lista,#larmAlla'))return;
 const html=fbSektionHtml();
 if(html===fbSenasteHtml&&old)return;
 if(old){
  try{old.outerHTML=html;fbSenasteHtml=html;return;}catch{/* mock utan outerHTML */}
 }
 if(typeof vy.insertAdjacentHTML==='function'){vy.insertAdjacentHTML('beforeend',html);fbSenasteHtml=html;return;}
 if(typeof vy.innerHTML==='string'){vy.innerHTML+=html;fbSenasteHtml=html;}
}
// Länken från sökträffen: visa just den raden i Beslut. Körs efter att rutten flyttat fokus
// till innehållet (10-rutter.js), annars tar ruttens fokus över.
function fbVisaFokus(id){
 const vy=$('vy');
 if(!id||!fbPaBeslut()||typeof vy?.querySelectorAll!=='function')return;
 const mal=[...vy.querySelectorAll('[data-fb-rad]')].find(x=>x.getAttribute('data-fb-rad')===id);
 if(!mal)return;
 mal.setAttribute('tabindex','-1');
 mal.scrollIntoView?.({block:'center'});
 mal.focus?.({preventScroll:true});
}

async function fbLas(){
 fbFel=null;
 try{
  const data=await lasVy('zeus_funktion_bestallning',FB_RAD,q=>q.order('skapad_at',{ascending:false}).limit(100));
  fbRader=data;
 }catch(e){
  const m=String(e?.message||e||'');
  if(/följer inte kontraktet/.test(m))fbFel='En rad följer inte kontraktet. Inga beställningar visas.';
  else if(fbSaknas(e))fbFel=FB_SAKNAS;
  else fbFel=FB_LASFEL;
  fbRader=[];
 }
}

function fbArgsFranForm(form){
 const fd=new FormData(form);
 const vad=fbTrim(fd.get('vad')),varfor=fbTrim(fd.get('varfor')),prioritet=String(fd.get('prioritet')||'');
 return {p_vad:vad,p_varfor:varfor,p_prioritet:prioritet};
}

function fbLasUtkastFranForm(form){
 if(!form)return;
 fbUtkast={
  vad:String(form.querySelector?.('[name="vad"]')?.value??fbUtkast.vad??''),
  varfor:String(form.querySelector?.('[name="varfor"]')?.value??fbUtkast.varfor??''),
  prioritet:String(form.querySelector?.('[name="prioritet"]')?.value??fbUtkast.prioritet??'normal')
 };
}

async function fbSkicka(form){
 if(fbUpptagen)return false;
 const status=$('fbStatus');
 fbLasUtkastFranForm(form);
 const args=fbArgsFranForm(form);
 if(fbLangd(args.p_vad)<1||fbLangd(args.p_vad)>200||fbLangd(args.p_varfor)<1||fbLangd(args.p_varfor)>200){
  if(status)status.textContent='Vad och varför krävs, högst 200 tecken vardera.';
  return false;
 }
 if(!schemaCheck(FB_ARGS,args)){
  if(status)status.textContent='Beställningen följer inte kontraktet.';
  return false;
 }
 if(!confirm('Beställ funktionen?\n\nVad: '+args.p_vad+'\nVarför: '+args.p_varfor+'\nPrioritet: '+(FB_PRIO[args.p_prioritet]||args.p_prioritet)))return false;
 fbUpptagen=true;fbSenasteHtml='';fbRitaSektion();
 try{
  let data,error;
  try{({data,error}=await sb.rpc('zeus_funktion_bestall',args));}
  // Nätfel eller svar utanför kontraktet: raden kan ha kommit fram. Töm utkastet (ingen
  // dubbelbeställning) och läs om listan så ägaren ser om raden finns.
  catch{fbMeddelande=FB_OBEKRAFTAT;fbFormOppet=false;fbNollstallUtkast();await fbLas();return false;}
  if(error){
   const msg=String(error.message||'');
   // zeus_spärr: är databasens egen orsakstext till ägaren; övriga fel visas neutralt.
   fbMeddelande=fbSaknas(error)?FB_SAKNAS:/^zeus_spärr:\s*/.test(msg)?'Beställningen sparades inte: '+msg.replace(/^zeus_spärr:\s*/,''):FB_SKICKFEL;
   return false;
  }
  if(!schemaCheck(FB_SVAR,data)){fbMeddelande=FB_OBEKRAFTAT;fbFormOppet=false;fbNollstallUtkast();await fbLas();return false;}
  toast('Beställningen är sparad.');
  fbFormOppet=false;fbNollstallUtkast();fbMeddelande='Beställningen är inkommen.';
  await fbLas();
  return true;
 }finally{fbUpptagen=false;fbSenasteHtml='';if(fbPaBeslut())fbRitaSektion();}
}

// Krok: ritaBeslut och vyBeslut utan att ändra 41-beslut.js skrivägare mer än nödvändigt.
(function fbKrok(){
 const origRita=typeof ritaBeslut==='function'?ritaBeslut:null;
 const origVy=typeof vyBeslut==='function'?vyBeslut:null;
 if(origRita){
  ritaBeslut=function(){
   fbLasUtkastFranForm($('fbForm'));
   fbSenasteHtml='';
   origRita();
   fbRitaSektion();
  };
 }
 if(origVy){
  vyBeslut=async function(){
   fbLasUtkastFranForm($('fbForm'));
   const las=fbLas();
   await origVy();
   await las.catch(()=>{});
   // origVy anropar redan ritaBeslut (som målar sektionen). Uppdatera listan bara kvar på Beslut.
   if(!fbPaBeslut())return;
   fbSenasteHtml='';
   fbRitaSektion();
   const id=fbFokusId;fbFokusId='';
   if(id)setTimeout(()=>fbVisaFokus(id),0);
  };
 }
})();

document.addEventListener('click',e=>{
 const ga=e.target?.closest?.('[data-fb-ga]');
 if(ga){fbFokusId=String(ga.getAttribute('data-fb-ga')||'');return;}
 if(e.target?.closest?.('[data-fb-oppna]')){
  if(fbFormOppet||fbUpptagen)return;
  fbFormOppet=true;fbMeddelande='';fbNollstallUtkast();fbSenasteHtml='';fbRitaSektion();
  const i=$('fbVad');if(i)i.focus();return;
 }
 if(e.target?.closest?.('[data-fb-avbryt]')){
  if(fbUpptagen)return;
  fbFormOppet=false;fbNollstallUtkast();fbSenasteHtml='';fbRitaSektion();return;
 }
});
document.addEventListener('submit',e=>{
 const form=e.target?.closest?.('[data-fb-form]');
 if(!form)return;
 e.preventDefault();
 fbSkicka(form);
});
document.addEventListener('input',e=>{
 const t=e.target;
 if(t?.closest?.('[data-fb-form]'))fbLasUtkastFranForm(t.closest('[data-fb-form]'));
});
document.addEventListener('change',e=>{
 const t=e.target;
 if(t?.closest?.('[data-fb-form]'))fbLasUtkastFranForm(t.closest('[data-fb-form]'));
});
