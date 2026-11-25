// ---------- v3: Ekonomi → kostnader per månad, typ och projekt ----------
// Samma uppgift som nuvarande sidas 04 (exakt kostnadsbok per månad), men ur zeus_kostnadsposter (192):
// exakt de poster som månadstaket räknar, med projektet satt från posten, uppdraget eller byggordern.
// Alla sidor läses och varje rad prövas mot kontraktet. Kan någon sida inte läsas eller bryter en rad
// kontraktet visas ingen delsumma som total; läget är då okänt. GitHub-minuter visas för sig och räknas
// inte mot taket. Summorna räknas i tiotusendels kronor så att de blir exakta.
const EK_V3={post:@contract("views/zeus_kostnadsposter.row.schema.json")};
const EK_KALLA={ai:'AI-anrop',modul:'Modulanrop',uppdrag:'Äldre uppdragskostnad',kop:'Köp',pilot:'Pilotkörning',github:'GitHub-minuter'};
const EK_SIDA=1000,EK_SIDOR_MAX=50;
const ekNuManad=()=>new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit'}).format(new Date());
let ekManad=null;
// Månadens gränser i Stockholmstid som UTC-tider (samma beräkning som 04 costMonthBounds).
function ekGranser(manad){
 if(!/^\d{4}-(0[1-9]|1[0-2])$/.test(manad)||Number(manad.slice(0,4))<2000)throw new Error('Ogiltig månad');
 const [ar,m]=manad.split('-').map(Number);
 const start=(y,n)=>{
  const mal=Date.UTC(y,n-1,1);let gissning=mal;
  for(let i=0;i<3;i++){
   const d=Object.fromEntries(new Intl.DateTimeFormat('en-GB',{timeZone:'Europe/Stockholm',year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit',hourCycle:'h23'}).formatToParts(new Date(gissning)).filter(p=>p.type!=='literal').map(p=>[p.type,Number(p.value)]));
   gissning+=mal-Date.UTC(d.year,d.month-1,d.day,d.hour,d.minute,d.second);
  }
  return new Date(gissning).toISOString();
 };
 return {start:start(ar,m),slut:start(m===12?ar+1:ar,m===12?1:m+1)};
}
function ekEnheter(v){const n=Number(v);if(!Number.isFinite(n))throw new Error('Ogiltigt belopp');return BigInt(Math.round(n*10000));}
const ekKr=u=>kr(Number(u)/10000);
async function ekLasPoster(g){
 const rader=[];
 for(let off=0,sida=0;;sida++){
  if(sida>=EK_SIDOR_MAX)throw new Error('Kostnadsposterna är för många för att visas säkert');
  const {data,error,count}=await sb.from('zeus_kostnadsposter').select('*',{count:'exact'}).gte('tid',g.start).lt('tid',g.slut).order('tid',{ascending:false}).order('post_id').range(off,off+EK_SIDA-1);
  if(error||!Array.isArray(data)||!Number.isInteger(count)||count<0)throw new Error('Kostnadsposterna kunde inte läsas');
  if(data.some(r=>!schemaCheck(EK_V3.post,r)))throw new Error('En kostnadspost följer inte kontraktet');
  rader.push(...data);off+=data.length;
  if(off>=count)return rader;
  if(!data.length)throw new Error('Kostnadsposterna kunde inte läsas fullständigt');
 }
}
// Ren funktion: summor per typ och per projekt. Poster utan projekt hör till Zeus och gemensamt.
function ekSummera(poster){
 const typ=new Map(),projekt=new Map();let budget=0n,github=0n;
 for(const p of poster){
  const u=ekEnheter(p.belopp_sek);
  if(!p.i_budget){github+=u;typ.set(p.kalla,(typ.get(p.kalla)||0n)+u);continue;}
  budget+=u;typ.set(p.kalla,(typ.get(p.kalla)||0n)+u);
  const k=p.project_id||'';const x=projekt.get(k)||{summa:0n,antal:0};x.summa+=u;x.antal++;projekt.set(k,x);
 }
 return {budget,github,typ,projekt,antal:poster.length};
}
async function ekKostnaderHtml(){
 const manad=ekManad||ekNuManad();
 let h='<section class="kort" id="ekKostnader"><div class="rad"><h2>Kostnader per månad</h2><label class="dampad">Månad <input type="month" data-ek-manad value="'+esc(manad)+'" max="'+esc(ekNuManad())+'"></label></div>';
 try{
  const [poster,namn]=await Promise.all([ekLasPoster(ekGranser(manad)),
   lasTabell(sb.from('board_projects').select('id,name').limit(500),'Projektnamnen').then(d=>new Map(d.filter(p=>typeof p.id==='string'&&typeof p.name==='string').map(p=>[p.id,p.name]))).catch(()=>new Map())]);
  const s=ekSummera(poster);
  h+='<p>Räknas mot taket: <b class="num">'+ekKr(s.budget)+'</b> · GitHub-minuter för sig: <span class="num">'+ekKr(s.github)+'</span> · '+s.antal+' poster</p>';
  h+='<h3>Per typ</h3><div class="tabell-rull" tabindex="0" role="region" aria-label="Kostnad per typ"><table class="tabell"><thead><tr><th>Typ</th><th class="num">Belopp</th></tr></thead><tbody>'
   +Object.keys(EK_KALLA).map(k=>'<tr><td>'+esc(EK_KALLA[k])+(k==='github'?' <span class="dampad">(räknas inte mot taket)</span>':'')+'</td><td class="num">'+ekKr(s.typ.get(k)||0n)+'</td></tr>').join('')+'</tbody></table></div>';
  const rader=[...s.projekt].sort((a,b)=>(a[0]===''?1:0)-(b[0]===''?1:0)||(b[1].summa>a[1].summa?1:b[1].summa<a[1].summa?-1:0));
  h+='<h3>Per projekt</h3>'+(rader.length?'<div class="tabell-rull" tabindex="0" role="region" aria-label="Kostnad per projekt"><table class="tabell"><thead><tr><th>Projekt</th><th class="num">Poster</th><th class="num">Belopp</th></tr></thead><tbody>'
   +rader.map(([pid,x])=>'<tr><td>'+(pid?'<span class="chip projekt">Projekt</span> '+esc(String(namn.get(pid)||'Okänt projekt').split(':')[0]):'<span class="chip zeus">Zeus</span> Zeus och gemensamt')+'</td><td class="num">'+x.antal+'</td><td class="num">'+ekKr(x.summa)+'</td></tr>').join('')
   +'</tbody></table></div>':'<p class="dampad">Inga kostnader registrerade för '+esc(manad)+'.</p>');
 }catch(e){h+='<p class="tom" role="alert">'+esc(e.message||'Kostnaderna kunde inte läsas')+'. Totalen är okänd; ingen delsumma visas.</p>';}
 return h+'</section>';
}
document.addEventListener('change',e=>{
 const m=e.target?.closest?.('[data-ek-manad]');if(!m)return;
 const v=String(m.value||'');if(!/^\d{4}-(0[1-9]|1[0-2])$/.test(v))return;
 ekManad=v;Promise.resolve(vyEkonomi()).then(()=>{if(typeof ofAterlaggOmrade==='function')return ofAterlaggOmrade('ekonomi');});
});
