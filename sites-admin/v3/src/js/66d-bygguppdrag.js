// ---------- v3: Bygguppdrag och Hela planen ----------
// Tobias 2026-12-24, punkt 4 och 5: listan över bygguppdrag hör till Bygge och granskning och hela planen till Planer.
// Här står också det som bara fanns på de gömda sidorna: beställningarnas förlopp och åtgärder (Hem och Beslut),
// funktionsbeställningarna (Beslut, 64), det som byggs i projekten (Byggkarta) och Säg till Codex (Zeus just nu).
// Läsningar, spärrar och skrivningar är de gamla vyernas egna; den här filen ritar dem bara på en ny plats.
const BYG_CODEX={rubrik:'Allmänt',text:'',exempel:'Kör det här först nästa pass.',projekt:null};
function bygCodexInnehall(){
 const fel=kartaInstr.fel,av=kartaLast||kartaSkickar||fel?' disabled':'',rader=kartaInstr.data||[];
 const oppna=rader.filter(i=>['ny','pagar'].includes(i.status)),klara=rader.filter(i=>!['ny','pagar'].includes(i.status)).slice(0,5);
 return '<p class="dampad">Texten sparas i samordnarens kö. När den blir läst är inte känt.</p>'
  +(fel?'<p role="alert">Instruktionerna kunde inte läsas, så fältet är avstängt.</p>':'')
  +'<form data-byg-codex><label for="kartaText">Instruktion till Codex</label><textarea id="kartaText" rows="3" maxlength="4000" placeholder="Till exempel: '+esc(BYG_CODEX.exempel)+'"'+av+'>'+esc(kartaUtkast.allmant||'')+'</textarea>'
  +'<div class="rad"><button type="button" class="primar" data-karta-skicka'+av+'>'+(kartaSkickar?'Skickar…':'Skicka till Codex')+'</button><span class="dampad" role="status">'+esc(kartaMeddelande)+'</span></div></form>'
  +(oppna.length||klara.length?'<ul class="karta-lista">'+oppna.concat(klara).map(i=>{const [t,k]=KARTA_STATUS[i.status];
    return '<li class="karta-rad"><span class="chip '+k+'">'+esc(t)+'</span><b>'+esc(i.text.slice(0,200))+'</b><span class="dampad">'+(i.svar?'Svar: '+esc(i.svar.slice(0,240)):'Skickad '+esc(tid(i.skapad_at)))+'</span></li>';}).join('')+'</ul>':fel?'':'<p class="dampad">Inga instruktioner ännu.</p>');
}
// Samma skrivning som i Zeus just nu (kartaSkicka, 56) med ett enda kort: Allmänt.
function bygCodexRita(){
 kartaKort={allmant:BYG_CODEX};kartaOppen='allmant';
 const y=$('bygCodexYta');if(y)y.innerHTML=bygCodexInnehall();
}
async function vyBygguppdrag(){
 const nr=sekvNy('bygguppdrag');
 fbLasUtkastFranForm($('fbForm'));
 const [data,lev,karta,instr]=await Promise.all([byggarbeteLas(),lasLevData(),lasByggkarta(),
  kartaLas(()=>lasVy('zeus_claude_instruktioner',KARTA_V3.instr,q=>q.order('skapad_at',{ascending:false}).limit(200))),fbLas()]);
 if(!sekvAktuell('bygguppdrag',nr)||aktuellRutt?.id!=='bygguppdrag')return;
 levData=lev;kartaInstr=instr.fel?{data:[],fel:instr.fel}:instr;kartaKort={allmant:BYG_CODEX};kartaOppen='allmant';
 const ruta=(id,namn,inne)=>'<details class="kort" id="'+id+'"><summary>'+esc(namn)+'</summary>'+inne+'</details>';
 fbSenasteHtml='';
 $('vy').innerHTML='<p role="status" id="beslutStatus"></p>'+ritaForlopp(lev)+ritaLevBestallningar()+fbSektionHtml()+byggarbeteHtml(data)+ofReservationerHtml()
  +ruta('bygKarta','Det som byggs i projekten',ritaByggkarta(karta))+ruta('bygCodex','Säg till Codex','<div id="bygCodexYta">'+bygCodexInnehall()+'</div>')+hemSjalvKort();
 const id=fbFokusId;fbFokusId='';
 if(id)setTimeout(()=>fbVisaFokus(id),0);
}
async function vyPlaner(){
 const nr=sekvNy('planer'),[roadmap,projekt]=await Promise.all([byggarbeteLasKalla(lasRoadmap),
  byggarbeteLasKalla(async signal=>{const k=await lasProjektLageKalla(signal);return k===null?null:[...k.values()];})]);
 if(!sekvAktuell('planer',nr)||aktuellRutt?.id!=='planer')return;
 $('vy').innerHTML='<section class="kort" id="helaPlanen">'+ofPlanHtml({roadmap,projekt})+'</section>';
}
document.addEventListener('submit',e=>{if(e.target?.closest?.('[data-byg-codex]'))e.preventDefault();});
