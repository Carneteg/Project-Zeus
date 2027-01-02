// ---------- v3: Idéer → Zeus frågar ut en ny idé ----------
// Ägaren skriver idén rakt av. Zeus frågar en sak i taget (zeus-dialog med intervju), ägaren svarar, godtar förslaget
// eller säger "vet inte", och till sist visas en sammanfattning som ägaren kan rätta. Inget arbete startas förrän
// ägaren själv skickar den, genom samma uppladdning som Ny idé redan använder (ideUppSkicka, 110).
// Samtalet ligger bara i webbläsarflikens minne, så att en omladdning inte kostar ägaren svaren.
const INT_NYCKEL='zeus-ide-intervju',INT_MAX=8,INT_VET_INTE='Vet inte. Zeus får föreslå och märka det som ett antagande.';
const INT_NOT='Ägaren har svarat på Zeus frågor. Fältet problem ska vara hela stycket under rubriken Problem, kopierat ordagrant med alla rader: mål, vad som inte ingår och klart när. Korta inte och ändra inget. Det som står under Antaganden är inte bekräftat av ägaren.';
const intTomt=()=>({steg:'ide',ide:'',svar:[],nu:null,utkast:'',text:'',titel:'',andrad:false,fel:''});
let intUpptagen=false,intNr=0,intLage=intLas();
function intLas(){
 const tomt=intTomt();
 try{
  const x=JSON.parse(sessionStorage.getItem(INT_NYCKEL)||'null');
  if(!x||!['ide','fraga','klar'].includes(x.steg)||['ide','utkast','text','titel'].some(k=>typeof x[k]!=='string')||!Array.isArray(x.svar)
   ||x.svar.length>INT_MAX||x.svar.some(s=>typeof s?.fraga!=='string'||typeof s?.svar!=='string')||x.steg==='fraga'&&typeof x.nu?.fraga!=='string')return tomt;
  return {...tomt,steg:x.steg,ide:x.ide,svar:x.svar,nu:x.nu,utkast:x.utkast,text:x.text,titel:x.titel,andrad:x.andrad===true};
 }catch{return tomt;}
}
function intSpara(){try{if(intLage.ide||intLage.svar.length)sessionStorage.setItem(INT_NYCKEL,JSON.stringify(intLage));else sessionStorage.removeItem(INT_NYCKEL);}catch{}}
// Bara intervjun ritas om, så att text i sidans andra formulär står kvar.
function intRita(){
 intSpara();if(aktuellRutt&&aktuellRutt.id!=='ideer')return;
 const ruta=$('vy').querySelector?.('.ide-intervju');
 if(ruta){const d=ruta.querySelector('details[data-ide-oppen="int-svar"]');if(d)ideOppna[d.open?'add':'delete']('int-svar');ruta.outerHTML=intHtml();}else ideRita();
 $('intFalt')?.focus?.();
}
// Analysen får bara lägga ägarens egna ord i idékortets problem om de är ett ordagrant citat ur ETT stycke (workerns
// _underlag_problem_belagt). Därför står mål, gränser och klart när som rader i samma stycke som problemet. En tom rad
// eller en rad som börjar med "Ord:" delar stycket; intStycke tar bort båda, också efter ägarens egna ändringar.
const intStycke=t=>t.split('\n').map(x=>x.trim()).filter(Boolean).map((x,n)=>n?(x.startsWith('- ')?x:'- '+x):x.replace(/^(- )?problem *: */i,'')).join('\n');
const intLagat=t=>t.replace(/\r\n/g,'\n').replace(/\n## Målgrupp/.test(t)?/^## Problem[ \t]*\n([\s\S]*?)(?=\n## Målgrupp)/m:/^## Problem[ \t]*\n([\s\S]*?)(?=\n## |$(?![\s\S]))/m,(_,x)=>'## Problem\n\n'+intStycke(x)+'\n');
function intText(s,ide,svar){
 const enrad=x=>x.replace(/\s+/g,' ').trim(),rader=(r,tom)=>r.length?r.map(x=>'- '+x).join('\n'):tom;
 return ['# '+s.titel,'## Problem\n\n'+intStycke([enrad(s.problem),'Mål: '+enrad(s.mal),...s.ingar_inte.map(x=>'Ingår inte: '+enrad(x)),
  ...s.klart_nar.map((x,n)=>'Klart när '+(n+1)+': '+enrad(x))].join('\n')),'## Målgrupp\n'+s.malgrupp,'## Intäktsmodell\n'+s.intaktsmodell,'## Stoppvillkor\n'+s.stoppvillkor,
  '## Antaganden (inte bekräftade av ägaren)\n'+rader(s.antaganden,'- Inga.'),
  '## Ägarens egna ord\n'+ide.trim()+(svar.length?'\n\n'+svar.map(x=>'Fråga: '+x.fraga+'\nSvar: '+x.svar).join('\n\n'):'')].join('\n\n')+'\n';
}
// Ställer nästa fråga eller hämtar sammanfattningen. Misslyckas anropet står allt ägaren skrivit kvar.
async function intNasta(svar,avsluta=false){
 if(intUpptagen)return false;
 const l=intLage,body={contract_version:1,question:l.ide.trim(),contexts:[],idempotency_key:'intervju-'+crypto.randomUUID(),intervju:{svar,avsluta}};
 if(!schemaCheck(FRAGA_V3.fraga,body)){l.fel='Idén ska vara 10–4 000 tecken och varje svar högst 1 000.';intRita();return false;}
 const nr=++intNr;intUpptagen=true;l.fel='';intRita();
 try{
  const {data,error}=await sb.functions.invoke('zeus-dialog',{body});
  if(nr!==intNr)return false;
  if(error){let m='';try{m=(await error.context?.json?.())?.message||'';}catch{}throw new Error(m||'Zeus svarade inte');}
  const r=data?.intervju;
  if(!schemaCheck(FRAGA_V3.svar,data)||!r||(r.klar?!r.sammanfattning:!r.fraga))throw new Error('Svaret följer inte kontraktet');
  if(r.klar)intLage={...l,steg:'klar',svar,nu:null,utkast:'',andrad:false,fel:'',titel:r.sammanfattning.titel,text:intText(r.sammanfattning,l.ide,svar)};
  else intLage={...l,steg:'fraga',svar,nu:{fraga:r.fraga,varfor:r.varfor,forslag:r.forslag},utkast:'',andrad:false,fel:''};
  return true;
 }catch(e){if(nr===intNr)l.fel='Zeus kunde inte fortsätta: '+String(e?.message||'okänt fel').slice(0,300)+'. Det du skrivit står kvar. Försök igen.';return false;}
 finally{if(nr===intNr){intUpptagen=false;intRita();}}
}
function intBorja(){if(intLage.ide.trim().length<10){intLage.fel='Skriv minst 10 tecken om idén.';intRita();return false;}return intNasta([]);}
function intSvara(text){
 const l=intLage,t=String(text||'').trim();if(l.steg!=='fraga'||intUpptagen)return false;
 if(!t){l.fel='Skriv ett svar, godta förslaget eller välj Vet inte.';intRita();return false;}
 return intNasta([...l.svar,{fraga:l.nu.fraga,svar:t}]);
}
// Ångra: den senaste besvarade frågan visas igen med svaret ifyllt. Inget nytt anrop görs.
function intTillbaka(){
 const l=intLage,s=l.svar.at(-1);if(intUpptagen||!s)return false;
 if(l.andrad&&!confirm(l.steg==='klar'?'Gå tillbaka till frågan? Dina ändringar i sammanfattningen försvinner.':'Gå tillbaka? Det du skrivit på den här frågan försvinner.'))return false;
 intLage={...l,steg:'fraga',svar:l.svar.slice(0,-1),nu:{fraga:s.fraga,varfor:null,forslag:null},utkast:s.svar,text:'',titel:'',andrad:true,fel:''};intRita();return true;
}
function intBorjaOm(){if(!confirm('Kasta idén och svaren och börja om?'))return false;intNr++;intUpptagen=false;intLage=intTomt();intRita();return true;}
async function intSkicka(){
 const l=intLage,t=intLagat(l.text).trim();if(l.steg!=='klar'||intUpptagen||ideUppUpptagen||ideUppOsaker)return false;
 if(t.length<20){l.fel='Sammanfattningen är tom.';intRita();return false;}
 const namn=(l.titel.normalize('NFD').replace(/[\u0300-\u036f]/g,'').replace(/[^A-Za-z0-9]+/g,'_').replace(/^_+|_+$/g,'').slice(0,60)||'ide')+'.md';
 // En avbruten bekräftelse skriver inget meddelande. Ett äldre får då inte se ut som svaret på det här försöket.
 const forra=ideUppMeddelande;ideUppMeddelande='';l.fel='';
 const ok=await ideUppSkicka(new Blob([t+'\n'],{type:IDE_UPP_TYPER.md}),namn,INT_NOT,'Skicka idén till analys?\nZeus läser sammanfattningen, skapar ett idékort och låter expertgranskningar, Domaren och Styrelsen bedöma den. Det är debiterade modellanrop. Inget byggs innan du har godkänt idén.');
 if(ok){intLage=intTomt();intSpara();await vyIdeer();}
 else{l.fel=ideUppMeddelande;ideUppMeddelande=ideUppMeddelande||forra;if(l.fel){intSpara();ideRita();}else intRita();}
 return ok;
}
function intHtml(){
 const l=intLage,dis=intUpptagen?' disabled':'',fel=l.fel?'<p class="ide-fel" role="alert">'+esc(l.fel)+'</p>':'',om='<button type="button" data-int="om">Börja om</button>';
 const tidigare=l.svar.length?'<details data-ide-oppen="int-svar"'+ideOppen('int-svar')+'><summary>Dina svar ('+l.svar.length+')</summary><ol class="ide-lista-punkt">'+l.svar.map(s=>'<li><strong>'+esc(s.fraga)+'</strong><br>'+esc(s.svar)+'</li>').join('')+'</ol></details>':'';
 let h='<section class="ide-intervju" aria-label="Berätta om idén"><h3>Berätta om idén</h3>';
 if(l.steg==='ide')h+='<p class="dampad">Skriv som du tänker. Zeus frågar en sak i taget tills idén är tydlig, högst '+INT_MAX+' frågor, och sammanfattar sedan. Varje fråga kostar under 1 kr. Inget startas förrän du skickar idén.</p>'
  +'<form class="formular" data-int-form="ide"><label>Din idé<textarea id="intFalt" data-int-falt="ide" rows="5" maxlength="4000"'+dis+'>'+esc(l.ide)+'</textarea></label>'+fel
  +'<div class="rad"><button type="submit" class="primar"'+dis+'>'+(intUpptagen?'Zeus läser…':'Låt Zeus fråga')+'</button></div></form>';
 else if(l.steg==='fraga')h+='<form class="formular" data-int-form="svar"><p class="dampad">Fråga '+(l.svar.length+1)+' av högst '+INT_MAX+'</p><label for="intFalt"><strong>'+esc(l.nu.fraga)+'</strong></label>'
  +(l.nu.varfor?'<p class="dampad">'+esc(l.nu.varfor)+'</p>':'')+(l.nu.forslag?'<p>Zeus förslag: '+esc(l.nu.forslag)+'</p>':'')
  +'<textarea id="intFalt" data-int-falt="utkast" rows="3" maxlength="1000"'+dis+'>'+esc(l.utkast)+'</textarea>'+fel
  +'<div class="rad"><button type="submit" class="primar"'+dis+'>'+(intUpptagen?'Zeus tänker…':'Svara')+'</button>'+(l.nu.forslag?'<button type="button" data-int="forslag"'+dis+'>Använd förslaget</button>':'')+'<button type="button" data-int="vetinte"'+dis+'>Vet inte</button></div>'
  +'<div class="rad">'+(l.svar.length?'<button type="button" data-int="tillbaka"'+dis+'>Ändra förra svaret</button>':'')+'<button type="button" data-int="avsluta"'+dis+'>Sammanfatta nu</button>'+om+'</div></form>'+tidigare;
 else h+='<form class="formular" data-int-form="skicka"><p>Läs igenom och rätta det som är fel. Det här är vad Zeus arbetar efter.</p><label>Sammanfattning<textarea id="intFalt" data-int-falt="text" rows="18">'+esc(l.text)+'</textarea></label>'+fel
  +'<div class="rad"><button type="submit" class="primar"'+(ideUppUpptagen||ideUppOsaker||!ideRaderna()?' disabled':'')+'>'+(ideUppUpptagen?'Skickar…':'Skicka till analys')+'</button>'+(l.svar.length?'<button type="button" data-int="tillbaka">Ändra förra svaret</button>':'')+om+'</div></form>';
 return h+'</section>';
}
function intAtgard(a){
 if(a==='om')return intBorjaOm();
 if(a==='tillbaka')return intTillbaka();
 if(a==='forslag')return intSvara(intLage.nu?.forslag);
 if(a==='vetinte')return intSvara(INT_VET_INTE);
 // Ett påbörjat svar följer med; annars sammanfattas det som redan är besvarat.
 if(a==='avsluta'&&intLage.steg==='fraga'){const t=intLage.utkast.trim();return intNasta(t?[...intLage.svar,{fraga:intLage.nu.fraga,svar:t}]:intLage.svar,true);}
 return false;
}
function intFormular(typ){return typ==='ide'?intBorja():typ==='svar'?intSvara(intLage.utkast):typ==='skicka'?intSkicka():false;}
document.addEventListener('input',e=>{const k=e.target?.dataset?.intFalt;if(['ide','utkast','text'].includes(k)){intLage[k]=e.target.value;if(k!=='ide')intLage.andrad=true;intSpara();}});
document.addEventListener('submit',e=>{const f=e.target?.closest?.('[data-int-form]');if(!f)return;e.preventDefault();intFormular(f.dataset.intForm);});
document.addEventListener('click',e=>{const t=e.target?.closest?.('[data-int]');if(t)intAtgard(t.dataset.int);});
