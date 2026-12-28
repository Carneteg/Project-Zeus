// ---------- v3: byggplanen som bild ----------
// Tobias 2026-12-27: "vi ser visuellt vad zeus planerar istället för en lång lång text". Planen ritas som delar i ordning
// (klar, pågår, står still, återstår). Föreslår Zeus en ny plan visas den bredvid den som gäller, med vad Ja och Nej gör,
// på Styrning (52b) och på beslutskortet på Idag (66a). Bara visning: inget sparas eller skickas härifrån.
// fastnade: Map task_id → raden ur styrFastnade, eller null när felkön inte är läst. Då påstås inget om stillestånd.
const PLAN_LAGE={klar:'Klar',nu:'Byggs nu',fel:'Står still',kvar:'Återstår'};
// Zeus titlar är ofta "Kort namn: allt som ingår". Hela titeln står i den utfällda delen.
function planKortTitel(t){
 let s=String(t||'').replace(/^Del \d+:\s*/,'').trim();
 const i=s.indexOf(':');
 if(i>=8)s=s.slice(0,i);
 if(s.length<=52)return s;
 const j=s.slice(0,52).lastIndexOf(' ');
 return s.slice(0,j>25?j:52).replace(/[\s,;:.–-]+$/,'')+'…';
}
function planDelar(plan,ordrar,fastnade=null){
 return plan.delar.map(del=>{
  const egna=ordrar.filter(o=>o.plan_id===plan.id&&o.del_nr===del.nr).sort((a,b)=>a.forsok-b.forsok),o=egna.at(-1);
  const x={del,ordrar:egna,order:o,lage:'kvar',text:PLAN_LAGE.kvar,fast:null};
  const satt=(lage,text=PLAN_LAGE[lage])=>Object.assign(x,{lage,text});
  if(plan.status==='klar'||o?.status==='godkand')return satt('klar');
  // En spärrad plan (418) startar inga nya delar, så en planerad order där är inte på tur.
  if(!o||plan.status==='sparrad'&&o.status==='planerad')return x;
  if(o.status==='underkand'||o.status==='stoppad')return satt('fel',o.status==='underkand'?'Underkänd':'Stoppad');
  x.fast=fastnade?.get(o.task_id)||null;
  if(x.fast)return satt('fel');
  if(!fastnade)return satt('nu','Läget okänt');
  return satt('nu',o.status==='granskas'?'Granskas nu':o.status==='byggs'?PLAN_LAGE.nu:'På tur');
 });
}
const planKlara=delar=>delar.filter(x=>x.lage==='klar').length;
const planAntal=(n,en,flera)=>n+' '+(n===1?en:flera);
function planStapel(delar){
 const t=planKlara(delar)+' av '+planAntal(delar.length,'del klar','delar klara');
 return '<div class="plan-stapel" role="img" aria-label="'+t+'">'+delar.map(x=>'<i class="'+x.lage+'"></i>').join('')+'</div>';
}
function planOrsak(x){
 const u=String(x.order?.utfall||'');
 if(x.fast)return stoppText(styrFel(x.fast.t,x.fast.f));
 if(/^Granskaren:/.test(u))return 'Granskaren hittade fel i det som byggdes.';
 if(/^Provaren:/.test(u))return 'Provaren hittade fel i den färdiga produkten.';
 return u?stoppText(u):'Orsaken är okänd.';
}
// atgard(x) ger knappen för en del som står still, eller tom text.
function planVag(plan,delar,atgard=()=>''){
 return '<ol class="plan-vag">'+delar.map(x=>{
  const n=x.ordrar.length,kostnad=x.ordrar.reduce((s,o)=>s+Number(o.kostnad_sek||0),0),kort=planKortTitel(x.del.titel);
  return '<li class="'+x.lage+'"><span class="plan-nr" aria-hidden="true">'+(x.lage==='klar'?'✓':esc(x.del.nr))+'</span>'
   +'<details id="planDel-'+esc(plan.id)+'-'+esc(x.del.nr)+'"'+(x.lage==='nu'||x.lage==='fel'?' open':'')+'><summary><span>'+esc(kort)+'</span>'
   +(x.lage==='nu'||x.lage==='fel'?'<span class="chip '+(x.lage==='nu'?'moln':'fel')+'">'+esc(x.text)+'</span>':'<span class="plan-dold">'+esc(x.text)+'</span>')+'</summary>'
   +(x.lage==='fel'?'<p>'+esc(planOrsak(x))+'</p>'+atgard(x):'')
   +(kort!==x.del.titel?'<p><b>'+esc(x.del.titel)+'</b></p>':'')+'<p>'+esc(x.del.mal)+'</p>'
   +'<p class="dampad">'+(n?planAntal(n,'försök','försök')+' · kostnad <span class="num">'+kr(kostnad)+'</span> · ':'')+'beräknat <span class="num">'+kr(x.del.uppskattad_sek)+'</span></p>'
   +'<details id="planKrav-'+esc(plan.id)+'-'+esc(x.del.nr)+'"><summary>Klart när</summary><ul>'+x.del.klart_nar.map(k=>'<li>'+esc(k)+'</li>').join('')+'</ul><p class="dampad"><code>'+x.del.sokvagar.map(esc).join('</code> <code>')+'</code></p></details></details></li>';
 }).join('')+'</ol>';
}
// Vad svaret gör, efter zeus_byggplan_godkann_intern: Ja ersätter den gamla planen och stoppar det som inte är klart. Bytet
// väntar när en del byggs vid en omplanering (370) och när budgeten inte räcker (400); planläget visar inget av det i förväg.
// Nej avslår bara förslaget. Kostnaden är Zeus beräkning, inte ett tak: omförsök kan kosta mer.
function planFoljd(gammal,delar,ny){
 const kvar=delar.filter(x=>x.lage!=='klar'),n=ny.delar.length;
 const rest=!kvar.length?'':kvar.length===1?', även del '+kvar[0].del.nr+' som inte är klar':', även de '+kvar.length+' delar som inte är klara';
 return {ja:'Ersätter plan '+gammal.version+rest+'. Zeus bygger sedan '+planAntal(n,'ny del','nya delar')+', beräknat till '+kr(ny.total_sek)+'. Bytet kan få vänta på en del som byggs eller på mer budget.',
  nej:'Avslår förslaget. Plan '+gammal.version+' gäller fortfarande'+(kvar.length?', med '+planAntal(kvar.length,'del','delar')+' kvar':'')+'. '+PLAN_NEJ_KOMMENTAR};
}
function planRuta(plan,delar,ny){
 return '<div class="plan-ruta '+(ny?'ny':'galler')+'"><span class="chip '+(ny?'du':'projekt')+'">'+(ny?'Förslag':'Gäller nu')+'</span><strong>Plan '+esc(plan.version)+'</strong>'
  +planStapel(delar)+'<span class="dampad">'+(ny?planAntal(delar.length,'ny del','nya delar')+', <span class="num">'+kr(plan.total_sek)+'</span>':planKlara(delar)+' av '+planAntal(delar.length,'klar','klara'))+'</span></div>';
}
const planNamnlista=plan=>'<ol class="plan-namn">'+plan.delar.map(x=>'<li>'+esc(planKortTitel(x.titel))+'</li>').join('')+'</ol>';
// Den plan som gäller och förslaget bredvid varandra. Gäller ingen plan visas bara förslaget.
function planJamforHtml(gammal,delar,ny){
 const nya=planRuta(ny,planDelar(ny,[]),true);
 return '<div class="plan-byt'+(gammal?'':' ensam')+'">'+(gammal?planRuta(gammal,delar,false)+'<span class="plan-pil" aria-hidden="true">→</span>':'')+nya+'</div>';
}
// Beslutskortet på Idag. lage är zeus_byggplan_lage för projektet. null när frågan inte gäller ett öppet förslag eller läget
// inte är läst; kortet visas då som förut, utan bild.
function planBeslut(lage,planId){
 const ny=lage?.planer?.find(p=>p.id===planId&&p.status==='forslag');
 if(!ny)return null;
 const gammal=lage.planer.find(p=>p.status==='godkand')||null,delar=gammal?planDelar(gammal,lage.ordrar):[];
 return {bild:planJamforHtml(gammal,delar,ny)+'<details class="plan-mer" id="planNya-'+esc(ny.id)+'"><summary>Visa delarna i plan '+esc(ny.version)+'</summary>'+planNamnlista(ny)+'</details>',
  foljd:gammal?planFoljd(gammal,delar,ny):null};
}
// Läser planläget för de frågor i kön som gäller en byggplan. Ett projekt som inte går att läsa saknas i svaret.
async function planLasBeslut(vid){
 const pids=[...new Set([...vid.values()].filter(v=>v.byggplan&&UUID_RE.test(v.rad?.project_id||'')).map(v=>v.rad.project_id))];
 const svar=await Promise.all(pids.map(async pid=>{
  try{const {data,error}=await sb.rpc('zeus_byggplan_lage',{p_projekt:pid});return !error&&styrArPlanLage(data)?[pid,data]:null;}catch{return null;}
 }));
 return new Map(svar.filter(Boolean));
}
