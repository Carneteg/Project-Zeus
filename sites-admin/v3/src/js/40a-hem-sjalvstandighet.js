// ---------- v3: Hem · självständighet ----------
// Tobias 2026-11-25: "ja enig, kör på detta" (punkt 4, migration 364): ett dagligt mått på självständighet överst på Hem.
// Kortet läser vyn zeus_sjalvstandighet_dygn (de 14 senaste dygnen i svensk tid) med ägarens session och visar dygnets
// siffror: uppdrag skapade, klara, fallerade och avbrutna av arbetsfördelaren, andel fel, tomma byggplatsminuter, ägarbeslut mot Zeus egna beslut och
// kostnad. Läsningen går bara genom bakgrundsslingan (09-lasrytm.js: högst var 5:e minut, bara medan Hem är öppen och
// fliken syns), aldrig vid omritning av Hem, så att Disk IO-budgeten inte belastas mer än en läsning per fem minuter.
// Varje rad prövas mot kontraktet; en rad som inte följer det visas inte.
const HEM_SJALV_SCHEMA=@contract("views/zeus_sjalvstandighet_dygn.row.schema.json");
let hemSjalv={data:null,fel:null};
function hemSjalvProcent(v){return v===null||v===undefined?'–':Math.round(100*Number(v))+' %';}
// Ett okänt tal (null) visas som –, aldrig som 0 (mcMat skulle räkna null som 0).
function hemSjalvMat(o){
 return o.varde===null?'<div class="mat"><div class="etikett">'+esc(o.etikett)+'</div><div class="varde'+(o.farg?' '+esc(o.farg):'')+'" data-mc-tal="'+esc(o.nyckel)+'" data-mc-varde="">–</div><div class="und">'+esc(o.under)+'</div></div>':mcMat(o);
}
function hemSjalvKort(){
 const s=hemSjalv;
 if(s.fel&&!s.data)return '<section class="kort" id="hemSjalv" aria-label="Självständighet i dag"><h2>Självständighet i dag</h2><p>Måttet kunde inte läsas just nu. Det läses igen inom fem minuter.</p></section>';
 if(!s.data)return '<section class="kort" id="hemSjalv" aria-label="Självständighet i dag"><h2>Självständighet i dag</h2><p class="dampad">Måttet läses…</p></section>';
 const rader=[...s.data].sort((a,b)=>a.dag<b.dag?1:a.dag>b.dag?-1:0);
 const d=rader[0];
 if(!d)return '<section class="kort" id="hemSjalv" aria-label="Självständighet i dag"><h2>Självständighet i dag</h2><p>Inga dygn att visa.</p></section>';
 const g=rader[1]||null;
 const jmf=(nyckel)=>g?' · i går '+(nyckel.startsWith('andel')?hemSjalvProcent(g[nyckel]):nyckel.startsWith('kostnad')?kr(g[nyckel]):String(g[nyckel])):'';
 const fel14=rader.reduce((a,r)=>a+r.fallerade,0),klara14=rader.reduce((a,r)=>a+r.klara,0);
 return '<section class="kort" id="hemSjalv" aria-label="Självständighet i dag"><h2>Självständighet i dag <span class="dampad">'+esc(d.dag)+'</span></h2>'
  +'<div class="matrad">'
  +mcMat({nyckel:'hem-sjalv-skapade',etikett:'Uppdrag skapade',varde:d.skapade,fmt:'int',under:'klara '+d.klara+' · fallerade '+d.fallerade+(d.avbrutna?' · avbrutna '+d.avbrutna:'')+jmf('skapade'),farg:'du'})
  +hemSjalvMat({nyckel:'hem-sjalv-fel',etikett:'Andel fel',varde:d.andel_fel===null?null:Math.round(100*d.andel_fel),fmt:'int',under:(d.andel_fel===null?'inga avslutade uppdrag ännu':'procent av avslutade (fallerade och avbrutna)')+jmf('andel_fel'),andel:d.andel_fel===null?null:100*d.andel_fel,farg:'du'})
  +mcMat({nyckel:'hem-sjalv-tomma',etikett:'Tomma platsminuter',varde:d.tomma_platsminuter,fmt:'int',under:'av '+d.platser+' byggplatser'+jmf('tomma_platsminuter'),farg:'zeus'})
  +mcMat({nyckel:'hem-sjalv-beslut',etikett:'Zeus egna beslut',varde:d.zeus_beslut,fmt:'int',under:'ägarbeslut '+d.agarbeslut+' · Zeus andel '+hemSjalvProcent(d.andel_zeus_beslut)+jmf('andel_zeus_beslut'),farg:'zeus'})
  +mcMat({nyckel:'hem-sjalv-kostnad',etikett:'Kostnad i dag',varde:d.kostnad_sek,fmt:'kr',under:'modeller '+kr(d.kostnad_modeller_sek)+' · moln '+kr(d.kostnad_moln_sek)+jmf('kostnad_sek'),farg:'du'})
  +'</div><p class="dampad">14 dygn: '+klara14+' klara, '+fel14+' fallerade. Tomma platsminuter räknas mot dagens tak; den vanliga molnplatsen ingår inte (zeus_sjalvstandighet_dygn, migration 364).</p></section>';
}
function hemSjalvRita(){const n=$('hemSjalv');if(n)n.outerHTML=hemSjalvKort();}
function lasSjalvstandighet(){
 return lasVy('zeus_sjalvstandighet_dygn',HEM_SJALV_SCHEMA,q=>q.order('dag',{ascending:false}).limit(14))
  .then(data=>{hemSjalv={data,fel:null};hemSjalvRita();},e=>{hemSjalv={data:hemSjalv.data,fel:String(e?.message||e)};hemSjalvRita();throw e;});
}
// Bakgrundsslingan: bara när Hem är den öppna vyn och sidan är inloggad (annars avstår slingan utan att något räknas).
lasSlinga('sjalvstandighet',LASRYTM.BAKGRUND_MS,()=>typeof aktuellRutt!=='undefined'&&aktuellRutt&&['hem','bygguppdrag'].includes(aktuellRutt.id)&&!$('app')?.hidden?lasSjalvstandighet():undefined);
