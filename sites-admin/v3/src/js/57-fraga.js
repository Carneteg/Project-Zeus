// ---------- v3: Global → Fråga Zeus (zeus-dialog) ----------
// Ägaren frågar med text eller röst. Servern hämtar bara vald kontext (RLS) och svarar via Växeln;
// inga verktyg och inga sidoeffekter utom kostnaden för svaret. Frågan prövas mot request-kontraktet
// innan den skickas och svaret visas först när det följer response-kontraktet.
const FRAGA_V3={fraga:@contract("zeus-dialog/request.schema.json"),svar:@contract("zeus-dialog/response.schema.json")};
const FRAGA_KONTEXTER={zeus:'Zeus läge',projects:'Projekten',costs:'Kostnader',drift:'Drift'};
const fragaLage={text:'',kontexter:['zeus','projects','costs','drift'],upptagen:false,meddelande:'',svar:null,historik:[]};
function fragaRita(){
 const vy=$('vy');if(!vy)return;
 const l=fragaLage;
 let h='<section class="kort"><form id="fragaForm" data-fraga-form>'
  +'<label for="fragaText"><b>Din fråga</b></label>'
  +'<textarea id="fragaText" name="text" rows="4" maxlength="4000" placeholder="Till exempel: Ska Del 5 köras nu?"'+(l.upptagen?' disabled':'')+'>'+esc(l.text)+'</textarea>'
  +'<fieldset style="border:0;padding:0;margin:10px 0"><legend class="dampad">Zeus får läsa</legend>'
  +Object.entries(FRAGA_KONTEXTER).map(([k,t])=>'<label style="margin-right:14px"><input type="checkbox" name="kontext" value="'+k+'"'+(l.kontexter.includes(k)?' checked':'')+(l.upptagen?' disabled':'')+'> '+esc(t)+'</label>').join('')
  +'</fieldset><div class="rad" style="display:flex;gap:8px;flex-wrap:wrap">'
  +'<button type="submit"'+(l.upptagen?' disabled':'')+'>'+(l.upptagen?'Zeus svarar…':'Fråga Zeus')+'</button>'
  +'<button type="button" data-fraga-rost'+(l.upptagen?' disabled':'')+'>Tala in</button></div>'
  +(l.meddelande?'<p class="dampad" role="status">'+esc(l.meddelande)+'</p>':'')
  +'<p class="dampad">Under 1 kr per svar. Inget arbete startas.</p></form></section>';
 for(const s of l.historik){
  h+='<section class="kort"><p class="dampad"><b>Du:</b> '+esc(s.fraga)+'</p><div style="white-space:pre-wrap">'+esc(s.answer)+'</div>'
   +'<p class="dampad">'+esc(s.provider+' / '+s.model)+' · '+kr(s.cost_sek)
   +(s.missing_contexts.length?' · saknas: '+esc(s.missing_contexts.map(k=>FRAGA_KONTEXTER[k]||k).join(', ')):'')
   +(s.hoppade.length?' · reservmodell':'')+'</p></section>';
 }
 vy.innerHTML=h;
}
async function vyFraga(){fragaRita();}
// Ställer frågan och lägger svaret i historiken. Delas av Fråga Zeus och Zeus (63e-zeus.js). Kastar när något inte stämmer.
async function fragaStall(text,kontexter){
 const body={contract_version:1,question:text,contexts:kontexter,idempotency_key:'fraga-'+crypto.randomUUID()};
 if(!schemaCheck(FRAGA_V3.fraga,body))throw new Error('frågan ska vara 10–4 000 tecken, och inget skickades');
 const {data,error}=await sb.functions.invoke('zeus-dialog',{body});
 if(error){let m='';try{m=(await error.context?.json?.())?.message||'';}catch{}throw new Error(m||'Zeus-dialogen svarade inte');}
 if(!schemaCheck(FRAGA_V3.svar,data))throw new Error('Svaret följer inte kontraktet');
 const rad={fraga:text,...data};
 fragaLage.historik=[rad,...fragaLage.historik].slice(0,10);
 return rad;
}
async function fragaSkicka(form){
 const l=fragaLage;if(l.upptagen)return;
 l.text=String(form.querySelector?.('[name="text"]')?.value??l.text).trim();
 l.kontexter=[...(form.querySelectorAll?.('[name="kontext"]:checked')||[])].map(x=>x.value);
 if(l.text.length<10){l.meddelande='Skriv minst 10 tecken.';fragaRita();return;}
 if(!l.kontexter.length){l.meddelande='Välj minst en.';fragaRita();return;}
 l.upptagen=true;l.meddelande='Zeus svarar…';fragaRita();
 try{
  await fragaStall(l.text,l.kontexter);
  l.text='';l.meddelande='';
 }catch(e){l.meddelande='Zeus kunde inte svara: '+String(e?.message||'okänt fel').slice(0,300)+'.';}
 finally{l.upptagen=false;if(!aktuellRutt||aktuellRutt.id==='fraga')fragaRita();}
}
function fragaRost(){
 const SR=window.SpeechRecognition||window.webkitSpeechRecognition;
 const l=fragaLage;l.text=String($('fragaText')?.value??l.text);
 if(!SR){l.meddelande='Röst stöds inte här. Skriv frågan.';fragaRita();return;}
 const r=new SR();r.lang='sv-SE';r.interimResults=false;
 l.meddelande='Lyssnar…';fragaRita();
 r.onresult=e=>{l.text=String(e.results?.[0]?.[0]?.transcript||'').trim();l.meddelande='Läs igenom och tryck Fråga Zeus.';fragaRita();};
 r.onerror=()=>{l.meddelande='Rösten gick inte att tolka.';fragaRita();};
 r.start();
}
document.addEventListener('submit',e=>{const f=e.target?.closest?.('[data-fraga-form]');if(!f)return;e.preventDefault();fragaSkicka(f);});
document.addEventListener('click',e=>{if(e.target?.closest?.('[data-fraga-rost]'))fragaRost();});
