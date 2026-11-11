// ---------- v3: Zeus just nu → Ja och Nej på frågor som väntar ----------
// Tobias 2026-11-05: "lägg till ja/nej-knappar på korten". Text under Säg till Claude svarar inte på frågan,
// så kortet för ett ägarbeslut som väntar (kalla agarbeslut i zeus_beslutsko, alltså status vantar; 192) får
// förklaringen kort i raden under Väntar på dig. Raden öppnar panelen; där står Ja betyder, Nej betyder och
// beloppet, och först där finns knapparna Ja och Nej, så att ingen svarar utan att se vad svaret betyder.
// Andra kort (larm i audit, felkön, roadmapen, andra köer) får inga knappar.
// Svaret går som i Beslutskön (svaraBeslut i 41-beslut.js): zeus_agarbeslut_svara med p_id, p_svar och
// p_kommentar null, prövat mot kontraktet; knapparna är avstängda medan det sparas, ett fel visas och knapparna
// släpps, och ett sparat svar läser om vyn (bara om ägaren fortfarande står i Zeus just nu) så att kortet
// försvinner. Ett anrop som kastar låser frågan (okänt om svaret sparades), som Ja till alla larm.
// Knapparna visas bara när frågans rad i zeus_agarbeslut faktiskt lästes, med status vantar och med vid_ja och
// vid_nej. Kunde raden inte läsas (lasAgarbeslutRader ger då en tom lista) visas inga knappar, bara en länk till
// Beslutskön, så att ingen svarar utan att se vad svaret betyder.
// 237 (Qodo #560, fynd 3): en baslinje (bunt baslinje) besvaras bara i Beslutskön, där hela rapporten med citaten
// visas innan Proceed släpps; här står bara länken dit.
let kartaSvarVid=new Map();   // id -> {ja,nej,status} ur zeus_agarbeslut; saknas raden är svaren olästa
const kartaSvarLage={};       // id -> {upptagen:'ja'|'nej'|'', last, klar, text}
// Läser bara; kartaSvarSatt gör ögonblicksbilden gällande när vyKarta vet att omläsningen fortfarande är den senaste.
async function kartaSvarLas(ko){
 const ids=ko&&!ko.fel&&Array.isArray(ko.data)?ko.data.filter(r=>r.kalla==='agarbeslut').map(r=>r.id):[];
 const rader=await lasAgarbeslutRader(ids),text=v=>typeof v==='string'?v.trim():'';
 return {ko,ids,vid:new Map(rader.map(a=>[a.id,{ja:text(a.vid_ja),nej:text(a.vid_nej),status:a.status,bunt:a.bunt}]))};
}
function kartaSvarSatt(b){
 kartaSvarVid=b.vid;
 // Kunde kön inte läsas vet vi inget nytt, och beskeden står kvar. Ett sparat eller låst svar står kvar tills
 // kortet är borta ur kön; ett felbesked glöms också när frågan inte längre väntar.
 if(!b.ko||b.ko.fel)return;
 for(const [id,s] of Object.entries(kartaSvarLage)){
  if(s.upptagen)continue;
  const borta=!b.ids.includes(id),status=b.vid.get(id)?.status;
  if(borta||(!s.klar&&!s.last&&status&&status!=='vantar'))delete kartaSvarLage[id];
 }
}
// 'ok' när frågan kan besvaras här, 'olast' när den väntar i kön men svaren inte kunde läsas, 'baslinje' för en
// baslinje (svaras i Beslutskön efter hela rapporten), annars null.
function kartaSvarStatus(o){
 const id=o&&o.svar;if(!id||!UUID_RE.test(id))return null;
 const v=kartaSvarVid.get(id);
 if(!v)return 'olast';
 if(v.status!=='vantar')return null;
 if(v.bunt==='baslinje')return 'baslinje';
 return v.ja&&v.nej?'ok':'olast';
}
// Frågans id om den kan besvaras här, annars null.
function kartaSvarId(o){return kartaSvarStatus(o)==='ok'?o.svar:null;}
// Raden (panel=false): förklaringen kort och att svaret ges i panelen, inga knappar (raden är själv knappen).
// Panelen: Ja betyder, Nej betyder och beloppet ovanför Ja och Nej, som i Beslutskön.
function kartaSvarHtml(o,panel){
 const lage=kartaSvarStatus(o);if(!lage)return '';
 const id=o.svar,s=kartaSvarLage[id]||{},vid=kartaSvarVid.get(id)||{},av=s.upptagen||s.last||s.klar?' disabled':'';
 const kort=String(o.text||'').trim();
 if(!panel)return '<span class="karta-svar dampad" data-karta-svar-rad="'+esc(id)+'">'+(kort?esc(kort.length>140?kort.slice(0,140)+'…':kort)+' ':'')
  +'<b>'+(lage==='ok'?'Öppna för att svara Ja eller Nej.':lage==='baslinje'?'Läs hela rapporten och svara i Beslutskön.':'Svara i Beslutskön.')+'</b>'+(s.text?' '+esc(s.text):'')+'</span>';
 if(lage==='baslinje')return '<div class="karta-svar" data-karta-svar-baslinje="'+esc(id)+'"><p role="status">Läs hela rapporten med filcitaten innan du svarar. Den visas i Beslutskön, där du svarar Proceed eller Adjust.</p><div class="rad"><a class="knapp-lank" href="#beslut">Öppna beslutskön →</a></div></div>';
 if(lage==='olast')return '<div class="karta-svar" data-karta-svar-olast="'+esc(id)+'"><p role="status">Svaren kunde inte läsas – svara i Beslutskön.</p><div class="rad"><a class="knapp-lank" href="#beslut">Öppna beslutskön →</a></div></div>';
 const belopp=(kartaData?.ko?.data||[]).find(r=>r.id===id)?.belopp_sek;
 const knapp=(v,t)=>'<button type="button"'+(v==='ja'?' class="primar"':'')+' data-karta-ja="'+v+'"'+av+'>'+(s.upptagen===v?'Sparar…':t)+'</button>';
 return '<div class="karta-svar" data-karta-svar="'+esc(id)+'">'
  +'<p class="vid-ja"><b>Ja betyder:</b> '+esc(vid.ja)+'</p><p class="vid-nej"><b>Nej betyder:</b> '+esc(vid.nej)+'</p>'
  +(belopp!=null&&belopp!==''?'<p class="dampad">Belopp: <span class="num">'+kr(belopp)+'</span></p>':'')
  +'<div class="rad">'+knapp('ja','Ja')+knapp('nej','Nej')+'</div>'
  +'<p class="dampad" role="status">'+esc(s.text||'')+'</p></div>';
}
function kartaSvarHint(o){return kartaSvarStatus(o)?'<p class="dampad karta-svar-hint">Texten här svarar inte på frågan – använd Ja eller Nej.</p>':'';}
function kartaSvarRita(id){
 kartaRitaPanel();
 const o=Object.values(kartaKort).find(x=>x.svar===id);
 $('vy')?.querySelectorAll?.('[data-karta-svar-rad="'+id+'"]').forEach(el=>{el.outerHTML=o?kartaSvarHtml(o,false):'';});
}
async function kartaSvara(id,svar){
 const s=kartaSvarLage[id]||(kartaSvarLage[id]={});
 if(s.upptagen||s.last||s.klar||!Object.values(kartaKort).some(o=>kartaSvarId(o)===id))return;
 const args={p_id:id,p_svar:svar,p_kommentar:null};
 if(!schemaCheck(V3_SCHEMAS.svara,args)){s.text='Svaret följer inte kontraktet och skickades inte.';kartaSvarRita(id);return;}
 s.upptagen=svar;s.text='Sparar…';kartaSvarRita(id);
 let error;
 try{({error}=await sb.rpc('zeus_agarbeslut_svara',args));}
 catch{s.upptagen='';s.last=true;s.text='Okänt om svaret sparades (svaret kom inte fram). Uppdatera sidan och kontrollera beslutskön innan du svarar igen.';kartaSvarRita(id);return;}
 s.upptagen='';
 if(error){s.text='Svaret sparades inte: '+String(error.message||'').replace(/^zeus_spärr:\s*/,'');kartaSvarRita(id);return;}
 s.klar=true;s.text=svar==='ja'?'Ja sparat. Zeus verkställer.':'Nej sparat.';kartaSvarRita(id);
 toast(s.text);
 if(aktuellRutt?.id==='karta')await vyKarta();
}
document.addEventListener('click',e=>{
 const b=e.target?.closest?.('[data-karta-ja]');if(!b)return;
 const box=b.closest('[data-karta-svar]');if(box)kartaSvara(box.dataset.kartaSvar,b.dataset.kartaJa);
});
