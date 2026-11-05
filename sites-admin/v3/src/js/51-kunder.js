// ---------- v3: Projekt → Kunder ----------
// Utskick per projekt (zeus_utskick_status) och svar att hantera (zeus_utskick_svar_oppna).
// Samma källor, kontrakt och regler som nuvarande sida (13-outreach.js, test-outreach.cjs):
// avsändare (zeus_utskick_avsandare), granskning av första omgången (zeus_utskick_granska),
// paus och återupptag (zeus_utskick_pausa) och Hanterat (zeus_utskick_svar_hanterad).
// Utskick når riktiga människor. Därför: varje källa läses för sig och prövas mot sitt kontrakt;
// skrivningar öppnas bara när Zeus kontraktsversion är verifierad (som thinReady); varje skrivning
// kräver confirm(), gäller bara den kampanj eller det svar som visas, prövas mot args-kontraktet och
// räknas klar först när svaret följer response-kontraktet och nämner samma kampanj/svar. Ett oklart
// svar spärrar nya försök tills läget har lästs om. Utskickens tekniska inställningar finns under
// Zeus · Inställningar (47) och visas inte här.
const KUND_KONTRAKT={
 rad:@contract("views/zeus_utskick_status.row.schema.json"),
 avsandareArgs:@contract("rpc/zeus_utskick_avsandare.args.schema.json"),
 avsandareSvar:@contract("rpc/zeus_utskick_avsandare.response.schema.json"),
 granskaArgs:@contract("rpc/zeus_utskick_granska.args.schema.json"),
 granskaSvar:@contract("rpc/zeus_utskick_granska.response.schema.json"),
 pausaArgs:@contract("rpc/zeus_utskick_pausa.args.schema.json"),
 pausaSvar:@contract("rpc/zeus_utskick_pausa.response.schema.json"),
 svarRad:@contract("views/zeus_utskick_svar_oppna.row.schema.json"),
 hanteradArgs:@contract("rpc/zeus_utskick_svar_hanterad.args.schema.json"),
 hanteradSvar:@contract("rpc/zeus_utskick_svar_hanterad.response.schema.json")
};
// Samma texter som OUTREACH_STATUS i nuvarande sida; test-v3-kunder kräver att de är lika.
const KUND_STATUS={utkast:'Zeus skriver förslag',vantar_granskning:'Väntar på din granskning',aktiv:'Aktiv',pausad:'Pausad',avslutad:'Avslutad'};
const KUND_CHIP={utkast:'',vantar_granskning:'hog',aktiv:'projekt',pausad:'fel',avslutad:''};
const KUND_MEJL=['Första mejlet','Uppföljning efter 3 dagar','Uppföljning efter 7 dagar'];
let kundData=null,kundVald=null,kundUpptagen=false,kundOsaker=false,kundMeddelande='',kundSvarMeddelande='';
const kundSvarUpptagen=new Set(),kundSvarOsaker=new Set();
// Sidvis läsning om 500 rader, som nuvarande sida; en rad som inte följer kontraktet underkänner hela källan.
async function kundLasSidor(fraga,schema,namn){
 const rader=[];
 for(let start=0;;start+=500){
  const {data,error}=await fraga(start);
  if(error||!Array.isArray(data))throw new Error(namn+' kunde inte läsas');
  if(data.some(r=>!schemaCheck(schema,r)))throw new Error(namn+': en rad följer inte kontraktet');
  rader.push(...data);if(data.length<500)break;
 }
 return rader;
}
async function lasKunder(){
 const [version,kampanjer,svar]=await Promise.all([
  las(async()=>{const {data,error}=await sb.rpc('zeus_contract_version');return !error&&schemaCheck(V3_NYCKEL.version,data)&&['nycklar','arbetsytor','vaxel','installningar'].every(k=>data[k]===2);}),
  las(()=>kundLasSidor(s=>sb.from('zeus_utskick_status').select('*').order('created_at',{ascending:false}).order('kampanj_id').range(s,s+499),KUND_KONTRAKT.rad,'Kampanjerna')),
  las(()=>kundLasSidor(s=>sb.from('zeus_utskick_svar_oppna').select('*').order('created_at',{ascending:false}).order('svar_id').range(s,s+499),KUND_KONTRAKT.svarRad,'Svaren'))
 ]);
 return {klar:version.data===true,kampanjer,svar};
}
const kundKampanj=id=>kundData?.kampanjer?.data?.find(r=>r.kampanj_id===id)||null;
function kundAvsandare(r){
 const a=r.avsandare;
 if(a)return esc(a.namn)+' · '+esc(a.foretag)+'<br>'+esc(a.adress)+'<br><code>'+esc(a.doman)+'</code>';
 if(r.status==='avslutad')return '<span class="dampad">Ingen avsändare registrerad.</span>';
 const av=kundData.klar&&!kundUpptagen&&!kundOsaker?'':' disabled';
 return '<p class="dampad">Ingen avsändare ännu. Den krävs innan utskicket kan godkännas.</p><details data-kund-details="avsandare"><summary>Ange avsändare</summary>'
  +'<form class="formular kund-form" data-kund-form="avsandare" data-kund-id="'+esc(r.kampanj_id)+'">'
  +'<label>Namn<input name="namn" required minlength="2" maxlength="200" autocomplete="off"></label>'
  +'<label>Företag<input name="foretag" required minlength="2" maxlength="200" autocomplete="off"></label>'
  +'<label>Postadress<input name="adress" required minlength="8" maxlength="300" autocomplete="off"></label>'
  +'<label>Utskicksdomän<input name="doman" required autocomplete="off" placeholder="kontakt.exempel.se"></label>'
  +'<small class="dampad">En separat domän, aldrig huvuddomänen. Namn, företag och postadress står i varje mejl.</small>'
  +'<div class="rad"><button type="submit" class="primar"'+av+'>Spara avsändare</button></div></form></details>';
}
function kundDetalj(r){
 const av=kundData.klar&&!kundUpptagen&&!kundOsaker?'':' disabled',id=esc(r.kampanj_id);
 let h='<section class="kort kund-detalj" aria-label="Vald kampanj"><div class="rad kund-huvud"><h2>'+esc(r.projekt)+'</h2><span class="chip projekt">Projekt</span>'
  +'<span class="chip '+KUND_CHIP[r.status]+'">'+esc(KUND_STATUS[r.status])+'</span><a class="kund-lank" href="#projekt/'+esc(r.project_id)+'">Öppna projektet</a></div>'
  +'<div class="kund-info"><div><h3>Målgrupp</h3><p>'+esc(r.malgrupp?.beskrivning||'–')+'</p><p class="dampad">Land: SE</p></div><div><h3>Avsändare</h3>'+kundAvsandare(r)+'</div></div>'
  +'<div class="kund-tal"><div><span class="dampad">Budget</span><b class="num">'+esc(kr(r.budget_utskick_sek))+'</b></div><div><span class="dampad">Förbrukat</span><b class="num">'+esc(kr(r.forbrukat_sek))+'</b></div>'
  +'<div><span class="dampad">Dagstak</span><b class="num">'+esc(r.dagstak)+' mejl</b></div><div><span class="dampad">Mottagare</span><b class="num">'+esc(r.mottagare)+'</b></div>'
  +'<div><span class="dampad">Skickade</span><b class="num">'+esc(r.skickade)+'</b></div><div><span class="dampad">Svar</span><b class="num">'+esc(r.svar)+'</b></div><div><span class="dampad">Avregistrerade</span><b class="num">'+esc(r.avregistrerade)+'</b></div></div>'
  +'<h3>De tre mejlen</h3><p class="dampad">Platshållarna {{namn}}, {{foretag}} och {{avregistrera}} visas som de står och fylls i per mottagare.</p><div class="kund-mejl">'
  +KUND_MEJL.map((t,i)=>'<div><h4>'+t+'</h4><p class="kund-amne">'+esc(r.utkast?.[i]?.amne||'–')+'</p><pre>'+esc(r.utkast?.[i]?.text||'–')+'</pre></div>').join('')+'</div>';
 if(r.status==='vantar_granskning')h+='<div class="kund-beslut"><h3>Granska första omgången</h3><p>Efter godkännandet skickar Zeus automatiskt inom budget och dagstak. Du kan pausa när som helst.</p>'
  +(r.avsandare?'':'<p class="chip hog">Ange avsändaren innan du godkänner.</p>')
  +'<div class="rad"><button type="button" class="primar" data-kund-atgard="godkann" data-kund-id="'+id+'"'+(r.avsandare?av:' disabled data-kund-last')+'>Godkänn utskick</button></div>'
  +'<details data-kund-details="andring"><summary>Be om ändringar</summary><form class="formular kund-form" data-kund-form="andring" data-kund-id="'+id+'">'
  +'<label>Vad ska ändras? (minst 10 tecken)<textarea name="kommentar" required minlength="10" maxlength="2000"></textarea></label>'
  +'<div class="rad"><button type="submit"'+av+'>Be om ändringar</button></div></form></details></div>';
 if(r.status==='aktiv')h+='<div class="kund-beslut"><h3>Godkänt</h3><p class="dampad">'+esc(tid(r.granskad_at)||'–')+'</p>'+(r.granskning_kommentar?'<p>'+esc(r.granskning_kommentar)+'</p>':'')
  +'<div class="rad"><button type="button" class="farlig" data-kund-atgard="pausa" data-kund-id="'+id+'"'+av+'>Pausa utskick</button><span class="dampad">Inget nytt köas eller skickas efter pausen.</span></div></div>';
 if(r.status==='pausad')h+='<div class="kund-beslut"><h3>Pausad</h3><div class="rad"><button type="button" data-kund-atgard="ateruppta" data-kund-id="'+id+'"'+av+'>Återuppta</button><span class="dampad">Zeus börjar skicka igen inom budget och dagstak.</span></div></div>';
 return h+'<p class="dampad kund-status" role="status" id="kundStatus">'+esc(kundMeddelande)+'</p></section>';
}
function kundSvarKort(d){
 if(d.svar.fel)return kortFel('Svar att hantera',d.svar.fel,'kundSvar');
 const rader=d.svar.data;
 return '<section class="kort" id="kundSvar"><h2>Svar att hantera · '+rader.length+'</h2><p class="dampad">Du svarar själv i Instantly. Zeus svarar aldrig automatiskt. Texten kommer från mottagaren och visas som den är.</p>'
  +(rader.length?'<div class="kund-svarlista">'+rader.map(r=>{const url=safeUrl(r.unibox_url),av=!d.klar||kundSvarUpptagen.has(r.svar_id)||kundSvarOsaker.has(r.svar_id);
   return '<article class="kund-svar"><div class="rad"><b>'+esc(r.projekt)+' · '+esc(r.foretag)+'</b><span class="chip projekt">Projekt</span><span class="dampad">'+esc(tid(r.created_at))+'</span></div>'
    +'<div class="dampad kund-epost">'+esc(r.epost)+'</div><p class="kund-utdrag">'+esc(r.utdrag)+'</p><div class="rad">'
    +(url&&url.startsWith('https://')?'<a href="'+esc(url)+'" target="_blank" rel="noopener noreferrer">Öppna tråden</a>':'')
    +'<button type="button" data-kund-svar="'+esc(r.svar_id)+'"'+(av?' disabled':'')+'>Hanterat</button></div></article>';}).join('')+'</div>':'<p class="dampad">Inga öppna svar.</p>')
  +'<p class="dampad" role="status" id="kundSvarStatus">'+esc(kundSvarMeddelande)+'</p></section>';
}
function ritaKunder(){
 const d=kundData;if(!d)return;
 const k=d.kampanjer,s=d.svar;
 const vantar=k.fel||s.fel?null:k.data.filter(r=>r.status==='vantar_granskning').length+s.data.length;
 let h='<section class="kort kund-oversikt"><div class="rad"><h2>Väntar på dig</h2><span class="chip '+(vantar===null?'hog':vantar?'hog':'projekt')+'">'+(vantar===null?'Okänt':vantar+(vantar===1?' sak':' saker'))+'</span>'
  +'<button type="button" data-kund-uppdatera>Uppdatera</button></div>'
  +'<p class="dampad">Kampanjer att granska och svar att hantera. '+(d.klar?'Varje ändring kräver din bekräftelse.':'<b>Skrivningar är avstängda:</b> Zeus kontraktsversion kunde inte verifieras. Läget visas men kan inte ändras.')+'</p>'
  +'<p class="dampad">Tekniska inställningar för utskick (kostnad per mejl, avsändarkonton och SCB-adress) finns under <a href="#zeus/installningar">Inställningar</a>.</p></section>';
 if(k.fel)h+=kortFel('Utskick',k.fel,'kundKampanjer');
 else{
  const rader=k.data;
  if(!rader.some(r=>r.kampanj_id===kundVald))kundVald=rader[0]?.kampanj_id||null;
  h+='<div class="kund-yta"><section class="kort kund-listkort" id="kundKampanjer"><h2>Utskick · '+rader.length+'</h2>'
   +(rader.length?'<div class="kund-lista">'+rader.map(r=>'<button type="button" class="kund-kampanj" data-kund-kampanj="'+esc(r.kampanj_id)+'" aria-pressed="'+(r.kampanj_id===kundVald)+'"><b>'+esc(r.projekt)+'</b>'
    +'<span class="chip '+KUND_CHIP[r.status]+'">'+esc(KUND_STATUS[r.status])+'</span><small class="dampad">'+esc(r.skickade)+' skickade · '+esc(r.svar)+' svar · '+esc(r.avregistrerade)+' avregistrerade</small></button>').join('')+'</div>'
    :'<p class="dampad">Inga kampanjer registrerade. En kampanj skapas när ett projekt har utskick i sitt mandat.</p>')+'</section>'
   +(kundKampanj(kundVald)?kundDetalj(kundKampanj(kundVald)):'')+'</div>';
 }
 $('vy').innerHTML=h+kundSvarKort(d);
}
async function vyKunder(){
 const aktuell=vyLasning('kunder');if(!aktuell())return;
 const oppna=[...($('vy').querySelectorAll?.('details[open][data-kund-details]')||[])].map(x=>x.dataset.kundDetails);
 const d=await lasKunder();
  if(!aktuell())return;
 kundData=d;
 // En lyckad omläsning visar det verkliga läget; först då får ett oklart försök göras om.
 if(!d.kampanjer.fel&&!kundUpptagen)kundOsaker=false;
 if(!d.svar.fel)for(const id of [...kundSvarOsaker])if(!kundSvarUpptagen.has(id))kundSvarOsaker.delete(id);
 ritaKunder();
 for(const n of oppna){const x=$('vy').querySelector?.('details[data-kund-details="'+n+'"]');if(x)x.open=true;}
}
function kundKnappar(pa){for(const b of $('vy').querySelectorAll?.('#kundKampanjer button,.kund-detalj button')||[])b.disabled=!pa||b.hasAttribute('data-kund-last');}
function kundVisa(t){kundMeddelande=t;const s=$('kundStatus');if(s)s.textContent=t;}
// ---------- skrivningar: bara efter bekräftelse och bara för den visade kampanjen ----------
async function kundSkriv(namn,args){
 const d=kundData;
 if(!d||kundUpptagen)return false;
 if(!d.klar){kundVisa('Skrivningar är avstängda: Zeus-anslutningen kunde inte verifieras.');return false;}
 if(kundOsaker){kundVisa('Oklart om förra ändringen sparades. Uppdatera status innan du försöker igen.');return false;}
 const r=kundKampanj(args.p_kampanj);
 if(!r||r.kampanj_id!==kundVald)return false;
 if(namn==='granska'&&(r.status!=='vantar_granskning'||args.p_ok&&!r.avsandare))return false;
 if(namn==='pausa'&&r.status!==(args.p_pausa?'aktiv':'pausad'))return false;
 if(namn==='avsandare'&&(r.avsandare||r.status==='avslutad'))return false;
 if(namn==='granska'&&!args.p_ok&&String(args.p_kommentar||'').length<10){kundVisa('Beskriv ändringen med minst 10 tecken.');return false;}
 if(!schemaCheck(KUND_KONTRAKT[namn+'Args'],args)){kundVisa(namn==='avsandare'?'Kontrollera fälten. Domänen skrivs med små bokstäver, till exempel kontakt.exempel.se.':'Kontrollera formulärets värden.');return false;}
 const a=r.avsandare;
 const fraga=namn==='avsandare'?'Spara avsändaren för '+r.projekt+'?\nNamn: '+args.p_namn+'\nFöretag: '+args.p_foretag+'\nPostadress: '+args.p_adress+'\nUtskicksdomän: '+args.p_doman+'\nNamn, företag och postadress står i varje mejl.'
  :namn==='granska'&&args.p_ok?'Godkänn utskick för '+r.projekt+'?\nMålgrupp: '+(r.malgrupp?.beskrivning||'–')+'\nAvsändare: '+a.namn+', '+a.foretag+', '+a.adress+', '+a.doman+'\nBudget: '+(r.budget_utskick_sek??'–')+' kr\nDagstak: '+r.dagstak+' mejl\nMottagare: '+r.mottagare+'\nZeus börjar skicka riktiga mejl automatiskt.'
  :namn==='granska'?'Skicka tillbaka förslaget för '+r.projekt+' med din kommentar? Zeus föreslår igen och inget skickas.'
  :args.p_pausa?'Pausa utskick för '+r.projekt+'? Inget nytt köas eller skickas.':'Återuppta utskick för '+r.projekt+'? Zeus börjar skicka riktiga mejl igen inom budget och dagstak.';
 if(!confirm(fraga))return false;
 kundUpptagen=true;kundKnappar(false);kundVisa('Skickar…');
 let klart=false;
 try{
  const svar=await (namn==='avsandare'?sb.rpc("zeus_utskick_avsandare",{p_kampanj:args.p_kampanj,p_namn:args.p_namn,p_foretag:args.p_foretag,p_adress:args.p_adress,p_doman:args.p_doman})
   :namn==='granska'?sb.rpc("zeus_utskick_granska",{p_kampanj:args.p_kampanj,p_ok:args.p_ok,p_kommentar:args.p_kommentar})
   :sb.rpc("zeus_utskick_pausa",{p_kampanj:args.p_kampanj,p_pausa:args.p_pausa}));
  if(svar.error){
   const m=String(svar.error.message||'');
   if(m.includes('zeus_spärr:')){kundVisa(m.split('zeus_spärr:').slice(1).join('zeus_spärr:').trim());return false;}
   throw new Error('oklart');
  }
  const v=svar.data;
  if(!schemaCheck(KUND_KONTRAKT[namn+'Svar'],v)||v.kampanj_id!==args.p_kampanj||namn==='granska'&&v.status!==(args.p_ok?'aktiv':'utkast')||namn==='pausa'&&v.status!==(args.p_pausa?'pausad':'aktiv'))throw new Error('oklart');
  klart=true;
 }catch{kundOsaker=true;kundVisa('Oklart om ändringen sparades. Uppdatera status innan du försöker igen.');return false;}
 finally{kundUpptagen=false;if(!klart&&!kundOsaker)kundKnappar(true);}
 kundMeddelande='Ändringen är bekräftad.';
 toast(namn==='avsandare'?'Avsändaren är sparad.':namn==='granska'?(args.p_ok?'Utskicket är godkänt.':'Förslaget är skickat tillbaka.'):args.p_pausa?'Utskicket är pausat.':'Utskicket är återupptaget.');
 for(const x of $('vy').querySelectorAll?.('details[open][data-kund-details]')||[])x.open=false;
 await vyKunder();return true;
}
async function kundHanterat(id){
 const d=kundData,s=$('kundSvarStatus'),meddela=t=>{kundSvarMeddelande=t;if(s)s.textContent=t;};
 const r=d?.svar?.data?.find(x=>x.svar_id===id);
 if(!d||!r||kundSvarUpptagen.has(id))return false;
 if(!d.klar){meddela('Skrivningar är avstängda: Zeus-anslutningen kunde inte verifieras.');return false;}
 if(kundSvarOsaker.has(id)){meddela('Oklart om förra försöket sparades. Uppdatera svaren innan du försöker igen.');return false;}
 const args={p_svar:id};if(!schemaCheck(KUND_KONTRAKT.hanteradArgs,args))return false;
 if(!confirm('Markera svaret från '+r.foretag+' ('+r.epost+') som hanterat? Det försvinner ur listan. Svara själv i Instantly först.'))return false;
 kundSvarUpptagen.add(id);const knapp=$('vy').querySelector?.('[data-kund-svar="'+id+'"]');if(knapp)knapp.disabled=true;meddela('Sparar…');
 try{
  const svar=await sb.rpc("zeus_utskick_svar_hanterad",{p_svar:args.p_svar});
  if(svar.error){
   const m=String(svar.error.message||'');
   if(m.includes('zeus_spärr:')){meddela(m.split('zeus_spärr:').slice(1).join('zeus_spärr:').trim());if(knapp)knapp.disabled=false;return false;}
   throw new Error('oklart');
  }
  if(!schemaCheck(KUND_KONTRAKT.hanteradSvar,svar.data)||svar.data.svar_id!==id)throw new Error('oklart');
 }catch{kundSvarOsaker.add(id);meddela('Oklart om ändringen sparades. Uppdatera svaren före ett nytt försök.');return false;}
 finally{kundSvarUpptagen.delete(id);}
 kundSvarMeddelande='Svaret är markerat som hanterat.';
 await vyKunder();return true;
}
function kundOsparat(){return [...($('vy').querySelectorAll?.('.kund-detalj details[open] input,.kund-detalj details[open] textarea')||[])].some(x=>String(x.value||'').trim());}
document.addEventListener('click',e=>{
 const t=e.target.closest?.('[data-kund-kampanj],[data-kund-atgard],[data-kund-svar],[data-kund-uppdatera]');if(!t||t.disabled)return;
 if(t.dataset.kundKampanj){
  if(kundUpptagen||t.dataset.kundKampanj===kundVald||!kundKampanj(t.dataset.kundKampanj))return;
  if(kundOsparat()&&!confirm('Byt kampanj och kasta osparad text?'))return;
  kundVald=t.dataset.kundKampanj;kundMeddelande='';ritaKunder();
 }else if(t.dataset.kundAtgard){
  const id=t.dataset.kundId;
  if(t.dataset.kundAtgard==='godkann')kundSkriv('granska',{p_kampanj:id,p_ok:true,p_kommentar:null});
  else if(t.dataset.kundAtgard==='pausa')kundSkriv('pausa',{p_kampanj:id,p_pausa:true});
  else if(t.dataset.kundAtgard==='ateruppta')kundSkriv('pausa',{p_kampanj:id,p_pausa:false});
 }else if(t.dataset.kundSvar)kundHanterat(t.dataset.kundSvar);
 else if(Object.hasOwn(t.dataset,'kundUppdatera')){
  if(kundUpptagen)return;
  if(kundOsparat()&&!confirm('Uppdatera och kasta osparad text?'))return;
  kundMeddelande='';kundSvarMeddelande='';vyKunder();
 }
});
document.addEventListener('submit',e=>{
 const f=e.target?.closest?.('form[data-kund-form]');if(!f)return;
 e.preventDefault();
 const val=n=>String(f.elements.namedItem(n)?.value||'').trim(),id=f.dataset.kundId;
 if(f.dataset.kundForm==='avsandare')kundSkriv('avsandare',{p_kampanj:id,p_namn:val('namn'),p_foretag:val('foretag'),p_adress:val('adress'),p_doman:val('doman')});
 else if(f.dataset.kundForm==='andring')kundSkriv('granska',{p_kampanj:id,p_ok:false,p_kommentar:val('kommentar')});
});
