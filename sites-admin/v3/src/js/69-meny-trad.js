// ---------- v3: sidomenyn som träd (arbetsyta, steg 2) ----------
// Tobias 2026-12-14 12:35 "bra, kör på!" på mockupen (https://claude.ai/artifact/8GCYY2BQMUpYgGXito67HR): en sidomeny
// som visar Zeus-nivån (hela portföljen) och projektnivån i samma träd. Den ersätter den separata projektkolumnen
// (#1091), som döljs i 12-arbetsyta.css men finns kvar i koden. De fyra valen (Idag, Projekt, Ekonomi, Teknik) står
// kvar under Zeus, så varje adress nås som förut (IDAG_NAS i 66-idag.js). Projektlistan är samma modell som
// kolumnen (prRailModell ur beslutskön och projektens läge); antal och steg ändras inte här.
// Samma ord som prBadgeHtml i 63-projektsidor.js: 0 sägs inte, okänt sägs som okänt.
const menyTradAntalText=n=>n===0?'':', '+(n===null||n===undefined?'Antal okänt':(n===1?'1 beslut väntar':n+' beslut väntar'));
function menyTradProjektHtml(m,aktiv,pid){
 if(!m)return '<p class="meny-trad-tom" role="status">Läser projekten…</p>';
 if(m.fel&&!(m.projekt&&m.projekt.length))return '<p class="meny-trad-tom" role="alert">Projekten kunde inte läsas.</p>';
 if(!m.projekt.length)return '<p class="meny-trad-tom">Inga aktiva projekt ännu.</p>';
 const projektNiva=!!(aktiv&&(aktiv.cell||aktiv.id==='projektsida'));
 return m.projekt.map(p=>{
  const oppen=projektNiva&&pid===p.id;
  const cur=(id,pg)=>aktiv&&aktiv.id===id?' aria-current="'+(pg?'page':'true')+'"':'';
  const tek=oppen&&aktiv.cell&&aktiv.id!=='projekt/forslag';
  return '<div class="meny-trad-projekt'+(oppen?' oppen':'')+'" style="--pr-farg:'+esc(p.farg)+'">'
   // Raden bär hela namnet och antalet för skärmläsare (texten kortas med ellips; okänt antal sägs som okänt).
   // aria-current sätts bara på Översikt, inte dessutom på raden (granskningen av #1580 och #1581).
   +'<a class="meny-trad-rad" href="#projektsida/'+esc(p.id)+'" aria-label="'+esc(String(p.name||'Projekt')+(p.steg?', '+p.steg:'')+menyTradAntalText(p.antal))+'" title="'+esc(String(p.name||''))+'">'
   +'<span class="meny-trad-prick" aria-hidden="true"></span><span class="meny-trad-text"><strong>'+esc(String(p.name).split(':')[0])+'</strong>'
   +'<span>'+esc(p.steg)+'</span></span>'+prBadgeHtml(p.antal)+'</a>'
   +(oppen?'<div class="meny-trad-under">'
    +'<a href="#projektsida/'+esc(p.id)+'"'+cur('projektsida',true)+'>Översikt</a>'
    +'<a href="#projekt/'+esc(p.id)+'/teknik"'+(tek?' aria-current="'+(aktiv.id==='projekt/teknik'?'page':'true')+'"':'')+'>Teknik</a>'
    +'<a href="#projekt/'+esc(p.id)+'/forslag"'+cur('projekt/forslag',true)+'>Produktförslag</a>'
    +produktPlatsHtml(p.id)+'</div>':'')
   +'</div>';
 }).join('');
}
function menyTradRita(aktiv=aktuellRutt){
 const el=typeof $==='function'?$('menyProjekt'):null;
 if(!el)return;
 el.innerHTML=menyTradProjektHtml(typeof prRailModell==='undefined'?null:prRailModell,aktiv,valtProjekt);
 if(el.querySelector?.('[data-produkt-plats]'))produktFyll();
}
