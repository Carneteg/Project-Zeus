// ---------- v3: Projekt → Portfölj → Importera projekt ----------
// Ägaren importerar ett befintligt GitHub-repo som projektcell med zeus_projekt_importera (237), med
// ägarens egen inloggning (aldrig med serverns nyckel). Två färdiga val, Mingle och Aurefold, har namn, repo och
// skyddade sökvägar ur docs/projekt/import/ (bäddas in av build.mjs, inget hämtas när sidan körs), och ett formulär för ett annat
// repo med fälten i args-kontraktet. Sidan är en statisk fil som kan hämtas utan inloggning, så inget annat om
// projektens innehåll (baslinje, mandat, läs-först) bäddas in: Zeus läser repot och skriver baslinjen själv, och frågan kommer efter analysen. Argumenten prövas mot kontraktet före anropet, och anropet kräver
// confirm() med vad som händer: Zeus läser repot (bara läsning), skriver en baslinjerapport och lägger EN
// fråga (Proceed/Adjust) i beslutskön; inget byggs före svaret. Svaret räknas bara när det följer
// svarskontraktet och gäller samma repo. Importen är idempotent på repot: ny=false, eller ett repo som redan
// importerats i den här sessionen, visas som "Redan importerat" (det andra klicket skickar inget).
// Formuläret ligger i <details>, så att 20-sekundersomritningen väntar medan det är öppet.
// Args-kontraktets properties bäddas in (inte toppnivåns beskrivning, som nämner serverrollen och inte hör hemma i sidan).
const PIM_V3={args:{type:'object',additionalProperties:false,required:['p'],properties:@contract("rpc/zeus_projekt_importera.args.schema.json#properties")},svar:@contract("rpc/zeus_projekt_importera.response.schema.json")};
// De förberedda valen bär bara namn, repo och skyddade sökvägar ur filerna (build.mjs PROJEKTIMPORT_FALT; sökvägarna
// är ett skydd för plan- och ordervakterna och följer därför med); resten är generiskt och
// lika för båda (Tobias 2026-11-07: inget om projektens innehåll i den publika sidan). Zeus väljer vad som läses och
// föreslår mandatet i baslinjen efter importen. Fas och budget är serverns standard för ägaren (Bygge, 500 kr).
const PIM_GENERISKT={mandat:'Projektcell importerad av ägaren. Mandat enligt docs/zeus/AUTONOMI.md; inga handlingar som når andra människor förrän ägaren svarat Proceed på baslinjen.',
 motivering:'Importerad av ägaren från Kommandobryggan.',las_forst:['README.md'],fas:'Bygge',budget_sek:500};
const PIM_FORBEREDDA={mingle:{etikett:'Mingle',data:{...@projektimport("mingle"),...PIM_GENERISKT}},
 aurefold:{etikett:'Aurefold',data:{...@projektimport("aurefold"),...PIM_GENERISKT}}};
const PIM_P=PIM_V3.args.properties.p;
const PIM_FALT={namn:'Namn',repo:'Repo',mandat:'Mandat',motivering:'Motivering',las_forst:'Läs först',fas:'Fas',budget_sek:'Budget',djup:'Läsdjup',skyddade_sokvagar:'Skyddade sökvägar',bkb_kategorier:'BK-B-kategorier',publicering_vid_merge:'Publicering vid merge',baslinje:'Baslinjen'};
const PIM_TIPS={namn:'3–200 tecken',repo:'ägare/namn',mandat:'10–2 000 tecken',motivering:'10–2 000 tecken',las_forst:'1–12 sökvägar, en per rad',budget_sek:'över 0 och högst 2 500 kr',skyddade_sokvagar:'högst 40 sökvägar, en per rad',bkb_kategorier:'minst en'};
const PIM_BKB=PIM_P.properties.bkb_kategorier.items.enum;
// Servern lägger alltid till de här fyra (AUTONOMI.md: allt som rör riktiga användare är BK-B första gången).
const PIM_BKB_ALLTID=['publicering','meddelanden','betalning','personuppgifter'];
const PIM_BKB_START=['publicering','appbutik','meddelanden','betalning','personuppgifter','kontakt'];
let pimVal='mingle',pimOppen=false,pimUpptagen=false,pimMeddelande=null;
const pimKlara={},pimUtkast={namn:'',repo:'',mandat:'',motivering:'',las_forst:'',fas:'Bygge',budget_sek:'500',djup:'standard',skyddade_sokvagar:'',publicering_vid_merge:true,bkb:PIM_BKB_START.slice()};

// ---- argument och prövning ----
const pimRader=s=>String(s??'').split(/\r?\n/).map(x=>x.trim()).filter(Boolean);
// Formulärets råvärden (strängar, en kryssruta och en lista) -> p. Tomma valfria fält skickas inte.
function pimFranFormular(r){
 const t=k=>String(r[k]??'').trim(),p={namn:t('namn'),repo:t('repo'),mandat:t('mandat'),motivering:t('motivering'),las_forst:pimRader(r.las_forst)};
 if(t('fas'))p.fas=t('fas');
 if(t('budget_sek'))p.budget_sek=Number(t('budget_sek').replace(/\s/g,'').replace(',','.'));
 if(t('djup'))p.djup=t('djup');
 const skydd=pimRader(r.skyddade_sokvagar);if(skydd.length)p.skyddade_sokvagar=skydd;
 p.bkb_kategorier=PIM_BKB.filter(k=>(r.bkb||[]).includes(k));
 p.publicering_vid_merge=r.publicering_vid_merge!==false;
 return p;
}
// Fälten som inte följer args-kontraktet. schemaCheck (05-schema.js) prövar typ, längd, mönster, antal och
// okända nycklar; exclusiveMinimum och gapstegens if/then (typ agare kräver klass B) prövas här.
function pimFel(p){
 if(!p||typeof p!=='object'||Array.isArray(p))return ['p'];
 const fel=new Set(PIM_P.required.filter(k=>!Object.hasOwn(p,k)));
 for(const [k,v] of Object.entries(p))if(!PIM_P.properties[k]||!schemaCheck(PIM_P.properties[k],v))fel.add(k);
 if(Object.hasOwn(p,'budget_sek')&&!(Number(p.budget_sek)>0))fel.add('budget_sek');
 const gap=p.baslinje?.gap;
 if(Array.isArray(gap)&&gap.some(g=>g&&g.typ==='agare'&&g.klass!=='B'))fel.add('baslinje');
 if(!fel.size&&!schemaCheck(PIM_V3.args,{p}))fel.add('p');
 return [...fel];
}
const pimFelText=fel=>fel.map(k=>(PIM_FALT[k]||k)+(PIM_TIPS[k]?' ('+PIM_TIPS[k]+')':'')).join(', ');
function pimArgs(val,r){
 if(Object.hasOwn(PIM_FORBEREDDA,val))return {p:JSON.parse(JSON.stringify(PIM_FORBEREDDA[val].data))};
 return {p:pimFranFormular(r||pimUtkast)};
}
// Databasens spärr i läsbar svenska: utan prefix och utan migrationsnummer inom parentes.
function pimSparrText(msg){
 let t=String(msg||'').replace(/^[\s\S]*?zeus_spärr:\s*/,'').replace(/\s*\(\d{3}(?:,\s*\d{3})*\)/g,'').trim();
 let m;
 if(/^bara ägaren/i.test(t))t='Bara ägaren kan importera ett repo. Logga in med ägarkontot';
 else if((m=/^repots ägare (\S+) är varken/i.exec(t)))t='Repot ägs av '+m[1]+'. Bara repon som ägs av Carneteg eller projektorganisationen kan importeras';
 else if(/^repot hör redan till ett annat projekt/i.test(t))t='Repot hör redan till ett annat projekt i Zeus';
 t=t.slice(0,300).replace(/[.\s]+$/,'');
 return t?t.charAt(0).toUpperCase()+t.slice(1)+'.':'Importen nekades.';
}
const pimArSparr=e=>/zeus_spärr:/.test(String(e?.message||''));

// ---- visning ----
// Direkt efter importen är repot bara köat för verifiering och läsning, som kan stoppas av ett hinder.
const PIM_VANTAR='Väntar på att repot verifieras och läses; Zeus skriver sedan baslinjen. Följ läget och eventuella hinder på projektet.';
const pimFragaFinns=s=>!!s&&s.ny===true&&/ligger som fråga i beslutskön/i.test(String(s.nasta_steg||''));
function pimStatusHtml(){
 const m=pimMeddelande;
 if(!m)return '';
 if(m.typ==='svar'){
  const s=m.svar,href=PF_UUID.test(String(s.project_id))?'#projekt/'+String(s.project_id).toLowerCase():'#projekt';
  // Frågan finns i beslutskön bara när en baslinje skickades med (237:s nasta_steg säger det); annars kommer den
  // efter Zeus analys av repot.
  const fraga=pimFragaFinns(s);
  return '<p class="pim-ok"><b>'+(s.ny?'Importerat.':'Redan importerat.')+'</b> '+(!s.ny?'Inget ändrades.':fraga?'Svara Proceed eller Adjust på Idag.':'Zeus läser repot och skriver baslinjen; frågan kommer på Idag när analysen är klar.')+'</p>'
   +'<dl class="pim-svar"><dt>Projekt-id</dt><dd><code>'+esc(s.project_id)+'</code></dd><dt>Nytt projekt</dt><dd>'+(s.ny?'ja (ny=true)':'nej (ny=false)')+'</dd>'
   +'<dt>Status</dt><dd>'+esc(s.ny?(s.fas||'–')+' · '+(fraga?'frågan väntar på Idag':PIM_VANTAR):'redan importerat')+'</dd>'
   +(s.ny&&s.nasta_steg?'<dt>Nästa steg</dt><dd>'+esc(String(s.nasta_steg).slice(0,300))+'</dd>':'')+'</dl>'
   +'<p><a href="'+href+'">Öppna projektet</a>'+(fraga?' · <a href="#idag">Idag</a>':'')+'</p>';
 }
 return '<p class="pim-'+(m.typ==='fel'?'fel" role="alert"':'info"')+'>'+esc(m.text)+'</p>';
}
function pimMeddela(m){
 pimMeddelande=m;
 const s=$('pimStatus');if(s)s.innerHTML=pimStatusHtml();
 const k=$('pimKnapp');if(k)k.disabled=pimUpptagen;
}
function pimFaltHtml(){
 const u=pimUtkast,txt=(n,typ,extra)=>'<label for="pim-'+n+'">'+esc(PIM_FALT[n])+(PIM_TIPS[n]?' <span class="dampad">'+esc(PIM_TIPS[n])+'</span>':'')+'</label>'
  +(typ==='area'?'<textarea id="pim-'+n+'" name="'+n+'" rows="3"'+extra+'>'+esc(u[n])+'</textarea>':'<input id="pim-'+n+'" name="'+n+'" type="'+typ+'" value="'+esc(u[n])+'"'+extra+'>');
 const val=(n,lista)=>'<label for="pim-'+n+'">'+esc(PIM_FALT[n])+'</label><select id="pim-'+n+'" name="'+n+'">'+lista.map(([v,t])=>'<option value="'+v+'"'+(u[n]===v?' selected':'')+'>'+esc(t)+'</option>').join('')+'</select>';
 return txt('namn','text',' required minlength="3" maxlength="200" autocomplete="off"')
  +txt('repo','text',' required placeholder="Carneteg/repo" autocomplete="off" spellcheck="false"')
  +txt('mandat','area',' required minlength="10" maxlength="2000"')
  +txt('motivering','area',' required minlength="10" maxlength="2000"')
  +txt('las_forst','area',' required placeholder="README.md" spellcheck="false"')
  +'<div class="pim-par">'+'<div>'+val('fas',[['Bygge','Bygge'],['Validering','Validering']])+'</div>'
  +'<div>'+txt('budget_sek','number',' required min="1" max="2500" step="any" inputmode="decimal"')+'</div>'
  +'<div>'+val('djup',[['standard','Standard'],['djup','Djup (alla textfiler)']])+'</div></div>'
  +'<details class="pim-fler"><summary>Fler val</summary>'
  +txt('skyddade_sokvagar','area',' spellcheck="false"')
  +'<fieldset class="ide-falt"><legend>'+esc(PIM_FALT.bkb_kategorier)+' <span class="dampad">första gången frågar Zeus dig</span></legend>'
  +PIM_BKB.map(k=>{const alltid=PIM_BKB_ALLTID.includes(k);return '<label class="ide-kryss"><input type="checkbox" name="bkb" value="'+k+'"'+(alltid||u.bkb.includes(k)?' checked':'')+(alltid?' disabled':'')+'> '+esc(k)+(alltid?' <span class="dampad">alltid</span>':'')+'</label>';}).join('')+'</fieldset>'
  +'<label class="ide-kryss"><input type="checkbox" name="publicering_vid_merge"'+(u.publicering_vid_merge?' checked':'')+'> Standardgrenen publiceras vid merge</label>'
  +'</details>';
}
function pimHtml(){
 const oppen=pimOppen;
 const radio=(v,titel,under)=>'<label class="ide-kryss"><input type="radio" name="pimVal" value="'+v+'"'+(pimVal===v?' checked':'')+'> <b>'+esc(titel)+'</b>'+(under?' <span class="dampad">'+esc(under)+'</span>':'')+'</label>';
 const forb=Object.entries(PIM_FORBEREDDA).map(([k,f])=>radio(k,f.etikett,f.data.repo+(pimKlara[f.data.repo.toLowerCase()]?' · redan importerat':' · förifyllt'))).join('');
 return '<details class="kort pim" id="pimKort"'+(oppen?' open':'')+'><summary>Importera projekt</summary>'
  +'<form class="formular" data-pim-form novalidate aria-describedby="pimStatus">'
  +'<fieldset class="ide-falt"><legend>Vilket repo?</legend>'+forb+radio('annat','Annat repo','fyll i nedan')+'</fieldset>'
  +'<div id="pimAnnat" class="pim-annat"'+(pimVal==='annat'?'':' hidden')+'>'+pimFaltHtml()+'</div>'
  +'<div class="rad"><button type="submit" class="primar" id="pimKnapp"'+(pimUpptagen?' disabled':'')+'>Importera</button>'
  +'<span class="dampad">Zeus läser bara. Inget byggs före ditt svar.</span></div>'
  +'<div id="pimStatus" role="status" aria-live="polite">'+pimStatusHtml()+'</div>'
  +'</form></details>';
}

// Fälten som inte följer kontraktet märks för skärmläsare och syns med felfärg.
function pimMarkera(fel){
 for(const k of Object.keys(PIM_TIPS)){const e=k==='bkb_kategorier'?null:$('pim-'+k);if(fel.includes(k))e?.setAttribute?.('aria-invalid','true');else e?.removeAttribute?.('aria-invalid');}
}
// ---- importen ----
function pimFraga(p){
 return 'Importera '+p.namn+' ('+p.repo+')?\n\n'
  +'Zeus läser repot, bara läsning, och skriver en baslinjerapport. '
  +'Sedan läggs EN fråga på Idag: Proceed eller Adjust.\n\nInget byggs förrän du har svarat.';
}
async function pimImportera(val,r){
 if(pimUpptagen)return false;
 const forberedd=Object.hasOwn(PIM_FORBEREDDA,val),args=pimArgs(val,r),fel=pimFel(args.p);
 if(fel.length){
  if(!forberedd)pimMarkera(fel);
  pimMeddela({typ:'fel',text:forberedd?'Det förberedda underlaget för '+PIM_FORBEREDDA[val].etikett+' följer inte kontraktet ('+pimFelText(fel)+'). Inget skickades.':'Rätta: '+pimFelText(fel)+'. Inget skickades.'});
  return false;
 }
 if(!forberedd)pimMarkera([]);
 const nyckel=args.p.repo.toLowerCase();
 // Det andra klicket: repot är redan importerat i den här sessionen. Samma svar som databasen ger (ny=false).
 if(pimKlara[nyckel]){pimMeddela({typ:'svar',svar:{...pimKlara[nyckel],ny:false}});return 'redan';}
 if(!confirm(pimFraga(args.p))){pimMeddela({typ:'info',text:'Inget importerades.'});return false;}
 pimUpptagen=true;pimMeddela({typ:'info',text:'Importerar '+args.p.repo+'…'});
 let svar=null;
 try{
  let res;
  try{res=await sb.rpc('zeus_projekt_importera',args);}catch(e){res={error:e};}
  const e=res?.error;
  if(e){
   const t=String(e.message||'');
   if(pimArSparr(e))pimMeddela({typ:'fel',text:'Importen nekades: '+pimSparrText(t)+' Inget importerades.'});
   else if(e.code==='42501'||/permission denied/i.test(t))pimMeddela({typ:'fel',text:'Importen nekades: bara ägaren kan importera. Inget importerades.'});
   else if(e.code==='PGRST202'||/could not find the function/i.test(t))pimMeddela({typ:'fel',text:'Importen finns inte i databasen än (migration 237). Inget importerades.'});
   else pimMeddela({typ:'fel',text:'Svaret kunde inte bekräftas. Importen kan ha gjorts. Ett nytt försök är säkert: samma repo ger samma projekt.'});
   return false;
  }
  const s=res?.data;
  if(!schemaCheck(PIM_V3.svar,s)||String(s.repo).toLowerCase()!==nyckel){
   pimMeddela({typ:'fel',text:'Svaret kunde inte bekräftas. Importen kan ha gjorts. Ett nytt försök är säkert: samma repo ger samma projekt.'});
   return false;
  }
  svar=s;pimKlara[nyckel]=s;
 }finally{pimUpptagen=false;const k=$('pimKnapp');if(k)k.disabled=false;}
 pimMeddela({typ:'svar',svar});
 toast(svar.ny?'Projektet är importerat.':'Repot var redan importerat.');
 // Det nya projektet syns i listan; formuläret och svaret står kvar öppna.
 if(svar.ny&&aktuellRutt?.id==='portfolj'){
  await vyPortfolj();
  // M2: återlägg områdesflikar efter portföljomritning.
  if(typeof ofAterlaggOmrade==='function')await ofAterlaggOmrade('portfolj');
 }else if(svar.ny&&aktuellRutt?.id==='under-huven')await vyUnderHuven(aktuellDetalj);
 return svar.ny?'ny':'redan';
}
// DOM -> råvärden för formuläret.
function pimLasFormular(form){
 const v=n=>String(form.querySelector?.('[name="'+n+'"]')?.value??'');
 const r={};
 for(const n of ['namn','repo','mandat','motivering','las_forst','fas','budget_sek','djup','skyddade_sokvagar'])r[n]=v(n);
 r.bkb=[...(form.querySelectorAll?.('input[name="bkb"]')||[])].filter(i=>i.checked).map(i=>i.value);
 r.publicering_vid_merge=!!form.querySelector?.('input[name="publicering_vid_merge"]')?.checked;
 return r;
}
document.addEventListener('submit',e=>{
 const f=e.target?.closest?.('[data-pim-form]');if(!f)return;
 e.preventDefault();
 const r=pimLasFormular(f);
 if(pimVal==='annat')Object.assign(pimUtkast,r);
 pimImportera(pimVal,r);
});
document.addEventListener('change',e=>{
 const t=e.target;if(!t?.closest?.('[data-pim-form]'))return;
 if(t.name==='pimVal'){pimVal=t.value;const a=$('pimAnnat');if(a)a.hidden=pimVal!=='annat';pimMeddela(null);return;}
 if(t.name==='bkb')pimUtkast.bkb=[...new Set([...pimUtkast.bkb.filter(k=>k!==t.value),...(t.checked?[t.value]:[])])];
 else if(t.name==='publicering_vid_merge')pimUtkast.publicering_vid_merge=!!t.checked;
 else if(Object.hasOwn(pimUtkast,t.name))pimUtkast[t.name]=String(t.value??'');
});
// Ägarens eget öppna/stänga av kortet sparas och används när kortet ritas om. toggle bubblar inte, så den fångas.
document.addEventListener('toggle',e=>{if(e.target?.id==='pimKort')pimOppen=!!e.target.open;},true);
// Utkastet följer med när vyn ritas om.
document.addEventListener('input',e=>{
 const t=e.target;if(!t?.closest?.('[data-pim-form]')||!Object.hasOwn(pimUtkast,t.name)||['bkb','publicering_vid_merge'].includes(t.name))return;
 pimUtkast[t.name]=String(t.value??'');
});
