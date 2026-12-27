// ---------- v3: Styrning → visning ----------
// Varje sektion ritas ur sin egen källa. Formulär ligger i <details>, så att omritningen var 20:e
// sekund väntar medan ägaren skriver. Knappar är avstängda medan ett anrop pågår och efter ett svar
// som inte kunde bekräftas, tills ägaren har läst om läget.
let styrData=null,styrUpptagen=false,styrOsaker=false,styrMeddelande='',styrGen=0;
const styrKan=()=>!!styrData&&!styrUpptagen&&!styrOsaker;
const styrAv=()=>styrKan()?'':' disabled';
const styrOkand=(rubrik,fel,id)=>kortFel(rubrik,fel,id);
function styrKnapp(atgard,text,extra='',klass=''){return '<button type="button"'+(klass?' class="'+klass+'"':'')+' data-styr-atgard="'+atgard+'"'+extra+styrAv()+'>'+esc(text)+'</button>';}

function styrHuvud(d){
 const p=d.projekt.data;
 const status=p?{aktiv:['Aktivt','projekt'],pausad:['Pausat','fel'],dödad:['Avvecklat','']}[p.status]:null;
 let paus='';
 if(p&&['aktiv','pausad'].includes(p.status)){
  const pausa=p.status==='aktiv',klar=d.version.data===true;
  paus='<button type="button" class="'+(pausa?'farlig':'primar')+'" data-styr-atgard="paus" data-pausa="'+pausa+'"'+(klar?styrAv():' disabled')+'>'+(pausa?'Pausa projektet':'Återstarta projektet')+'</button>'
   +(klar?'':'<span class="dampad">Paus och återstart är avstängda tills Zeus kontraktsversion är verifierad.</span>');
 }
 return '<section class="kort styr-huvud"><div class="rad"><h2>'+esc(p?p.name:'Projekt')+'</h2>'+(status?'<span class="chip '+status[1]+'">'+status[0]+'</span>':'')+paus+'</div>'
  +(d.projekt.fel?'<p class="tom" role="alert">'+esc(d.projekt.fel)+'. Projektets läge är okänt.</p>':!p?'<p class="tom" role="alert">Projektet finns inte i portföljen. <a href="#projekt">Öppna Projekt</a></p>':'')
  +(p&&p.status==='aktiv'?'<p class="dampad">Pausa stoppar allt arbete i projektet: bygge, marknadsföring, utskick och annonser. Inget raderas.</p>':'')
  +'<p role="status" aria-live="polite" id="styrStatus" class="'+(styrOsaker?'styr-fel':'dampad')+'">'+esc(styrMeddelande)+'</p>'
  +(styrOsaker?'<div class="rad"><button type="button" data-styr-atgard="kontrollerat">Jag har kontrollerat läget</button><span class="dampad">Uppdatera och kontrollera först om åtgärden redan genomförts. Ingen automatisk omsändning.</span></div>':'')
  +'</section>';
}

// ---- mål (24e/24c) ----
function styrMalHtml(d){
 if(d.mal.fel)return styrOkand('Mål',d.mal.fel,'styrMal');
 const p=d.projekt.data,rad=d.mal.data,m=styrMalText(rad);
 let h='<section class="kort" id="styrMal"><h2>Mål</h2>';
 if(m)h+='<p><b class="'+(m.okand?'styr-okand':'')+'">'+esc(m.tal)+'</b>'+(rad.deadline?' före '+esc(rad.deadline):'')+' <span class="dampad">'+esc(m.kalla)+'</span></p>';
 else if(rad?.mal_text||p?.goal_metric)h+='<p>'+esc(rad?.mal_text||p.goal_metric)+(rad?.deadline?' före '+esc(rad.deadline):'')+' <span class="dampad">Inget mätbart mål satt.</span></p>';
 else h+='<p class="dampad">Inget mål är satt för projektet.</p>';
 if(!rad)return h+'<p class="dampad">Projektet har ingen målrad (avslutade projekt har inget mål att följa).</p></section>';
 const nu=rad.kalla&&STYR_MAL_TYPER[rad.kalla]?rad.kalla:'stripe';
 h+='<details data-styr-details="mal"><summary>'+(m?'Ändra mätbart mål':'Sätt mätbart mål')+'</summary><form class="formular styr-form" data-styr-form="mal">'
  +'<label>Vad målet mäter<select name="kalla">'+Object.entries(STYR_MAL_TYPER).map(([k,t])=>'<option value="'+k+'"'+(k===nu?' selected':'')+'>'+esc(t.text)+'</option>').join('')+'</select></label>'
  +'<label>Mål (tal större än 0)<input name="mal" inputmode="decimal" required value="'+esc(rad.mal??'')+'"></label>'
  +'<div class="rad"><button type="submit" class="primar"'+styrAv()+'>Spara målet</button>'+(m?styrKnapp('malbort','Ta bort det mätbara målet'):'')+'</div>'
  +'<p class="dampad">Fritexten i målet ändras inte. Bara du sätter målet.</p></form></details>';
 return h+'</section>';
}

// ---- förlopp, budget och scope (19) ----
function styrInfraHtml(d){
 if(d.infra.fel)return '<p class="styr-not" role="status"><b>Byggplatsens status kunde inte hämtas.</b> Det är okänt om GitHub och Vercel är redo.</p>';
 const r=d.infra.data;
 if(!r)return '<p class="styr-not" role="status"><b>Byggplats saknas i förberedelsekön.</b> Ett godkänt projekt med publiceringsmandat ska automatiskt få en byggplats.</p>';
 const titel={vantar:'Byggplatsen väntar på automatisk förberedelse',forbereder:'Förbereder GitHub och Vercel',klar:'Byggplatsen är förberedd',blockerad:'Byggplatsen är blockerad'}[r.status]||'Byggplatsens status är okänd';
 const repo=r.repo==='Carneteg/zeus-produkter'?'<a href="'+esc('https://github.com/Carneteg/zeus-produkter/tree/main/'+encodeURIComponent(r.slug))+'" target="_blank" rel="noopener noreferrer">GitHub · '+esc(r.slug)+'/</a>':esc(r.repo||'Repo saknas');
 const stale=styrInfraStale(r);
 return '<div class="styr-ruta'+(r.status==='klar'?'':' varn')+'" role="'+(r.status==='blockerad'||stale?'alert':'status')+'"><b>'+esc(titel)+'.</b> '+repo+(r.vercel_project?' · Vercel: '+esc(r.vercel_project):' · Vercel förbereds')
  +(r.status==='blockerad'?'<br><b>'+esc(r.service||'Systemet')+':</b> '+esc(r.hinder||'Kontrollen behöver göras om.')+(r.http_status?' (HTTP '+esc(r.http_status)+')':''):'')
  +(r.status==='klar'?'<br><span class="dampad">Repo, isolerad byggmapp och Vercel-mål är kontrollerade. Detta är inte ett färdigt bygge.</span>':'<br><span class="dampad">Förberedelsen körs automatiskt på nästa schemalagda kontroll.'+(r.retry_at?' Tidigaste nya försök: '+esc(tid(r.retry_at))+'.':'')+'</span>')
  +(stale?'<br><b>Automatiken verkar ha stannat.</b> Ingen aktuell kontroll har kvitterats.':'')+'</div>';
}
function styrForloppHtml(d){
 if(d.forlopp.fel)return styrOkand('Förlopp och budget',d.forlopp.fel+'; förloppet är okänt, inte tomt','styrForlopp');
 const r=d.forlopp.data;
 if(!r)return '<section class="kort" id="styrForlopp"><h2>Förlopp och budget</h2>'+styrInfraHtml(d)+'<p class="dampad">Inget förlopp ännu.</p></section>';
 const egenCell=d.projekt?.data?.slug==='project-zeus';
 const spent=Number(r.forbrukat_bygge_sek||0),budget=Number(r.budget_bygge_sek||0),pct=budget>0?Math.min(100,Math.round(spent/budget*100)):0;
 const l=styrByggLage(r);
 const utanfor=r.utanfor_scope||[],kvar=(r.kvar||[]).filter(k=>k&&typeof k.namn==='string'&&k.namn&&!utanfor.includes(k.namn));
 let h='<section class="kort" id="styrForlopp"><h2>Förlopp och budget</h2>'+styrInfraHtml(d)
  +(l?'<div class="styr-ruta fel" role="alert"><b>Bygget misslyckades.</b> '+esc(l.orsak)+'<br><span class="dampad">Ingen körning pågår, och det misslyckade uppdraget startas inte om av sig självt. Se Fastnade uppdrag nedan.</span></div>':'')
  +(r.kraver_atgard?'<div class="styr-ruta varn" role="alert"><b>Kräver åtgärd:</b> '+esc(r.kraver_atgard)+' Höj budgeten eller minska scope nedan, annars pausas bygget.'+(r.senaste_fel?'<br><span class="dampad">Senaste fel: '+esc(r.senaste_fel)+'</span>':'')+'</div>':'')
  +'<p>Byggt: '+esc(r.bygg_klara??0)+' klara, '+esc(r.bygg_misslyckade??0)+' misslyckade'+(Number(r.pagaende)>0?', '+esc(r.pagaende)+' pågår':'')+'. Systemkartan: '+esc(r.komponenter_finns??0)+' finns, '+esc(r.komponenter_delvis??0)+' delvis, '+esc(r.komponenter_saknas??0)+' saknas.</p>'
  +(egenCell?'<p>Zeus egen cell delar det gemensamma månadstaket. <a href="#ekonomi">Se aktuellt tak och förbrukning</a>.</p>':'<p>Förbrukat <span class="num">'+kr(spent)+'</span> av <span class="num">'+kr(budget)+'</span>'+(Number(r.hojningar_sek)>0?' (varav höjningar '+kr(r.hojningar_sek)+')':'')+' · kvar <span class="num">'+kr(r.budget_kvar_sek)+'</span></p>'
  +'<div class="stapel projekt" role="meter" aria-label="Förbrukad byggbudget" aria-valuemin="0" aria-valuemax="100" aria-valuenow="'+pct+'"><span style="width:'+pct+'%"></span></div>')
  +'<p>'+(r.bygg_status==='klar'?'Bygget är klart.':'Trolig total: <b class="num">'+kr(r.trolig_total_sek)+'</b> (ungefär '+esc(r.uppdrag_kvar_uppskattning)+' bygguppdrag kvar à '+kr(r.kostnad_per_uppdrag_uppskattning)+'). Uppskattning från systemkartan och snittkostnaden hittills.')+'</p>'
  +(safeUrl(r.url)&&/^https:/.test(r.url)?'<p><a href="'+esc(safeUrl(r.url))+'" target="_blank" rel="noopener noreferrer">Öppna publicerad adress</a></p>':'<p class="dampad">Ingen publicerad adress ännu.</p>');
 if(!egenCell)h+='<details data-styr-details="hoj"'+(r.kraver_atgard?' open':'')+'><summary>Höj byggbudgeten</summary><form class="formular styr-form" data-styr-form="hoj" data-styr-projekt="'+esc(r.project_id)+'">'
  +'<p class="dampad">Läggs till som ett eget beslut; mandatet ändras inte. Högst 5 000 kr åt gången.</p>'
  +'<label>Belopp (kr)<input name="belopp" type="number" min="1" max="5000" step="1" inputmode="numeric" required></label>'
  +'<label>Varför<input name="motivering" maxlength="500" required placeholder="Till exempel: bygg klart betalningen"></label>'
  +'<div class="rad"><button type="submit" class="primar"'+styrAv()+'>Höj budgeten</button></div></form></details>';
 h+='<details data-styr-details="scope"><summary>Minska scope</summary><form class="formular styr-form" data-styr-form="scope">'
  +'<p class="dampad">Bocka för det som inte ska byggas nu. Agenten läser ditt scope vid nästa uppdrag, och estimatet räknar inte med det.</p>'
  +(kvar.length||utanfor.length?'<div class="arbetsytor">'+kvar.map(k=>'<label><input type="checkbox" name="scope" value="'+esc(k.namn)+'"> <span><b>'+esc(k.namn)+'</b> <span class="chip '+(k.status==='saknas'?'fel':'hog')+'">'+(k.status==='saknas'?'saknas':'delvis')+'</span>'+(k.atgard?' <span class="dampad">'+esc(k.atgard)+'</span>':'')+'</span></label>').join('')
   +utanfor.map(n=>'<label><input type="checkbox" name="scope" value="'+esc(n)+'" checked> <span><b>'+esc(n)+'</b> <span class="dampad">utanför scope nu</span></span></label>').join('')+'</div>'
   :'<p class="dampad">Systemkartan har inget som saknas eller är delvis klart.</p>')
  +'<label>Instruktion till agenten<textarea name="instruktion" maxlength="1000" rows="2">'+esc(r.scope_instruktion||'')+'</textarea></label>'
  +'<div class="rad"><button type="submit" class="primar"'+styrAv()+'>Spara scope</button></div></form></details>';
 return h+'</section>';
}

// ---- fastnade uppdrag och uppdragens budget (24 Kör bygget igen, 05 höj budget) ----
function styrFastnadeHtml(d){
 const lista=styrFastnade(d);
 if(!lista)return styrOkand('Fastnade uppdrag',d.uppdrag.fel||d.felko.fel,'styrFastnade');
 const saknarRepo=!d.forlopp.fel&&!d.infra.fel&&styrSaknarRepo(d.forlopp.data,d.infra.data);
 const bud=new Map((d.ubudget.data||[]).map(b=>[b.task_id,b]));
 let h='<section class="kort" id="styrFastnade"><h2>Fastnade uppdrag · '+lista.length+'</h2>'
  +(d.uppdrag.data.partiell?'<p class="styr-not" role="status">Projektet har fler än '+STYR_UPPDRAG_MAX+' uppdrag; äldre fastnade uppdrag kan ligga utanför urvalet.</p>':'')
  +(saknarRepo?'<p class="styr-not" role="alert">Kör igen är avstängt: bygget föll på att produkt-repot saknas. Ange produkt-repo under <a href="#zeus/installningar">Zeus · Inställningar</a> först.</p>':'');
 if(!lista.length)return h+'<p class="dampad">Inga av projektets uppdrag har fastnat.</p></section>';
 h+=lista.map(({f,t})=>{
  const budgetStopp=styrBudgetStopp(t,f),b=bud.get(t.id),nu=Number(t.budget_sek);
  let atgard;
  if(budgetStopp)atgard='<details data-styr-details="ubudget-'+esc(t.id)+'"><summary>Höj uppdragets budget och kör igen</summary><form class="formular styr-form" data-styr-form="ubudget" data-styr-task="'+esc(t.id)+'">'
   +'<p class="dampad">Uppdraget stoppades av sin egen budget ('+(Number.isFinite(nu)?kr(nu):'okänd')+'). Det som redan förbrukats räknas in. Högst '+STYR_UPPDRAG_BUDGET_MAX+' kr.</p>'
   +'<label>Ny budget (kr)<input name="budget" type="number" min="0.01" max="'+STYR_UPPDRAG_BUDGET_MAX+'" step="0.01" inputmode="decimal" required></label>'
   +'<div class="rad"><button type="submit" class="primar"'+(saknarRepo?' disabled':styrAv())+'>Höj budgeten och kör igen</button></div></form></details>';
  else atgard='<div class="rad">'+(saknarRepo?'<button type="button" disabled>Kör igen</button>':styrKnapp('korigen','Kör igen',' data-task="'+esc(t.id)+'"','primar'))+'</div>';
  return '<article class="styr-post" data-styr-fastnat="'+esc(t.id)+'"><b>'+esc(uppdragTitel(t.goal||f.mal))+'</b>'
   +'<p>'+esc(stoppText(styrFel(t,f)))+' '+(budgetStopp?'Höj budgeten för att köra igen.':korIgenText(f.felko_orsak,styrFel(t,f)))+'</p>'+atgard
   +'<details data-styr-details="fastnat-'+esc(t.id)+'"><summary>Detaljer</summary><p class="dampad">'+esc(f.forsok)+' försök · kostnad '+kr(f.cost_sek)+' · budget '+(b?kr(b.budget_sek)+', förbrukat '+kr(b.forbrukat_sek):Number.isFinite(nu)?kr(nu):'okänd')+' · fastnade '+esc(tid(f.felko_at))+' · arbetsyta '+esc(f.arbetsyta||'okänd')+'. Tidigare kostnad ligger kvar vid Kör igen.</p>'
   +'<p class="utv-text"><span class="dampad">Orsak:</span> '+esc(f.felko_orsak)+(t.error||f.senaste_fel?'\n<span class="dampad">Fel:</span> '+esc(t.error||f.senaste_fel):'')+'</p>'
   +'<p class="utv-text"><span class="dampad">Instruktion:</span> '+esc(t.goal||f.mal||'–')+'</p></details></article>';
 }).join('');
 return h+'</section>';
}
function styrUppdragBudgetHtml(d){
 if(d.ubudget.fel)return styrOkand('Uppdragens budget',d.ubudget.fel,'styrUbudget');
 const t=new Map((d.uppdrag.data?.rader||[]).map(x=>[x.id,x]));
 const rader=d.ubudget.data.filter(b=>t.has(b.task_id));
 return '<section class="kort" id="styrUbudget"><h2>Uppdragens budget</h2><p class="dampad">Budget mot förbrukning för projektets pågående och fastnade uppdrag. Växeln nekar anrop över ett uppdrags budget; bara du höjer den.</p>'
  +(rader.length?tabell('Uppdragens budget',['Uppdrag','Status','Budget','Förbrukat','Reserverat','Kvar'],rader.map(b=>[esc(uppdragTitel(t.get(b.task_id).goal)),esc(b.status),'<span class="num">'+kr(b.budget_sek)+'</span>','<span class="num">'+kr(b.forbrukat_sek)+'</span>','<span class="num">'+kr(b.reserverat_sek)+'</span>','<span class="num">'+kr(b.kvar_sek)+'</span>']))
   :'<p class="dampad">Inga pågående eller fastnade uppdrag i projektet.</p>')+'</section>';
}

// ---- byggplan och byggordrar (185) ----
function styrForstaForsokHtml(ordrar){
 const rubrik='<h3>Första byggförsöket</h3>';
 if(!ordrar.length)return rubrik+'<p>Okänt. Projektet har inga byggorder ännu.</p>';
 const delar=new Set(),forsok=new Set(),forsta=new Set();
 const utfall={godkand:0,underkand:0,stoppad:0,pagaende:0};
 for(const order of ordrar){
  const del=order.plan_id+'/'+order.del_nr;
  const nyckel=del+'/'+order.forsok;
  if(order.forsok<0||forsok.has(nyckel))return rubrik+'<p>Okänt. Orderhistoriken är inkonsekvent.</p>';
  delar.add(del);
  forsok.add(nyckel);
  if(order.forsok!==0)continue;
  forsta.add(del);
  if(['godkand','underkand','stoppad'].includes(order.status))utfall[order.status]++;
  else utfall.pagaende++;
 }
 if(forsta.size!==delar.size)return rubrik+'<p>Okänt. Första försöket saknas för en eller flera plandelar.</p>';
 const avslutade=forsta.size-utfall.pagaende;
 const andel=avslutade ? Math.round(100*utfall.godkand/ordrar.length)+' %' : 'Okänt tills ett första försök har avslutats';
 return rubrik+'<p><b>'+andel+'</b> · Godkända direkt: '+utfall.godkand+' av '+ordrar.length+' orderförsök.</p>'
  +'<p class="dampad">Plandelarnas första försök: godkända '+utfall.godkand+', underkända '+utfall.underkand+', stoppade '+utfall.stoppad+', pågående '+utfall.pagaende+'. Omförsök: '+(ordrar.length-forsta.size)+'.</p>'
  +'<p class="dampad">Källa: projektets byggordrar i alla planversioner. Andelen räknas på alla orderförsök, inklusive omförsök och pågående order.</p>';
}
function styrPlanSparrKandidat(d){
 const p=d?.projekt?.data;
 if(d?.version?.data!==true||d?.plan?.fel||p?.id!==d?.pid||p?.status!=='aktiv')return null;
 const planer=d.plan?.data?.planer?.filter(x=>x.status==='godkand')||[];
 return planer.length===1&&styrUuid(planer[0].id)?planer[0]:null;
}
function styrPlanSparrHtml(d){
 const p=styrPlanSparrKandidat(d);
 if(!p)return '';
 return '<details class="plan-mer"><summary>Spärra godkänd byggplan</summary>'
  +'<form class="formular styr-form" data-styr-form="plansparr" data-styr-projekt="'+esc(d.pid)+'" data-styr-plan="'+esc(p.id)+'" data-version="'+esc(p.version)+'">'
  +'<p>Version '+esc(p.version)+' · '+kr(p.total_sek)+'. Inga nya delar startar från den här planen. Pågående delar avbryts inte. Projektet förblir aktivt.</p>'
  +'<label>Varför spärras planen? <input name="orsak" minlength="3" maxlength="500" required></label>'
  +'<button type="submit" class="farlig"'+styrAv()+'>Spärra planen</button></form></details>';
}
// Den plan som gäller ritas alltid först (52d); ett förslag visas efter den, så att det inte läses som planen.
function styrPlanHtml(d){
 if(d.plan.fel)return styrOkand('Byggplan',d.plan.fel+'; planen är okänd, inte tom','styrPlan');
 const {planer,ordrar,kvar_sek}=d.plan.data,forslag=planer.find(p=>p.status==='forslag'),galler=planer.find(p=>p.status==='godkand');
 const visad=galler||forslag||planer[0],topp='<section class="kort" id="styrPlan"><h2>Byggplan</h2>';
 const historik=styrForstaForsokHtml(ordrar)+'<h3>Byggordrar · '+ordrar.length+'</h3>'+(ordrar.length?tabell('Byggordrar',['Del','Order','Status','Budget','Kostnad','Utfall'],[...ordrar].reverse().map(o=>{const [t,k]=STYR_ORDER_STATUS[o.status];return [esc(o.del_nr)+(o.forsok?' · rättning '+esc(o.forsok):''),esc(o.titel),'<span class="chip '+k+'">'+esc(t)+'</span>','<span class="num">'+kr(o.budget_sek)+'</span>','<span class="num">'+kr(o.kostnad_sek)+'</span>',esc(o.utfall||'–')];}))
  :'<p class="dampad">Inga ordrar ännu. Den första ordern ges när planen är godkänd.</p>');
 const mer=h=>'<details class="plan-mer" id="planHistorik"><summary>Kostnad, alla försök och Zeus motivering</summary><p>Kvar av byggbudgeten: <span class="num">'+kr(kvar_sek)+'</span>.</p>'+h+historik+'</details>'+styrPlanSparrHtml(d)+'</section>';
 if(!visad)return topp+'<p class="dampad">Ingen byggplan ännu. Zeus föreslår en plan när projektet planeras.</p>'+mer('');
 const lista=styrFastnade(d),delar=planDelar(visad,ordrar,lista&&new Map(lista.map(x=>[x.t.id,x])));
 const saknarRepo=!d.forlopp.fel&&!d.infra.fel&&styrSaknarRepo(d.forlopp.data,d.infra.data);
 // Samma Kör igen som under Fastnade uppdrag. Behöver uppdraget mer budget eller ett repo först sköts det där.
 const atgard=x=>!x.fast?'':saknarRepo||styrBudgetStopp(x.fast.t,x.fast.f)?'<p>Åtgärda det under Fastnade uppdrag på den här sidan.</p>':'<div class="rad">'+styrKnapp('korigen','Kör igen',' data-task="'+esc(x.fast.t.id)+'"','primar')+'</div>';
 const [st,klass]=visad===galler?['Gäller nu','projekt']:STYR_PLAN_STATUS[visad.status];
 let h=topp+'<div class="rad"><b>Plan '+esc(visad.version)+'</b><span class="chip '+klass+'">'+esc(st)+'</span></div>'
  +'<p class="plan-stor">'+(visad===forslag?planAntal(delar.length,'ny del','nya delar')+', '+kr(visad.total_sek):planKlara(delar)+' av '+planAntal(delar.length,'del klar','delar klara'))+'</p>'+planStapel(delar)+planVag(visad,delar,atgard);
 // Efter ett Ja som väntar (370, 400) är planen kvar som förslag fast frågan är besvarad.
 const svara='<p>Svara Ja eller Nej på <a href="#idag">Idag</a>. Finns frågan inte där kan du redan ha svarat Ja, och då väntar bytet.</p>';
 if(forslag&&forslag!==visad){
  const f=planFoljd(visad,delar,forslag);
  h+='<div class="plan-forslag"><div class="rad"><h3>Byt plan?</h3></div>'+planJamforHtml(visad,delar,forslag)
   +'<p><b>Ja:</b> '+esc(f.ja)+'</p><p><b>Nej:</b> '+esc(f.nej)+'</p>'+svara
   +'<details class="plan-mer" id="planNya-'+esc(forslag.id)+'"><summary>Visa delarna i plan '+esc(forslag.version)+'</summary>'+planVag(forslag,planDelar(forslag,ordrar))+'</details>'
   +'<details class="plan-mer" id="planVarfor-'+esc(forslag.id)+'"><summary>Varför Zeus föreslår det</summary><p>'+esc(forslag.motivering)+'</p></details></div>';
 }else if(forslag)h+=svara;
 const aldre=planer.filter(p=>p!==visad&&p!==forslag);
 return h+mer('<h3>Zeus motivering till plan '+esc(visad.version)+'</h3><p>'+esc(visad.motivering)+'</p>'
  +(aldre.length?'<details id="planAldre"><summary>Tidigare versioner ('+aldre.length+')</summary><ul>'+aldre.map(p=>'<li>Version '+esc(p.version)+' · '+esc(STYR_PLAN_STATUS[p.status][0])+' · '+kr(p.total_sek)+'</li>').join('')+'</ul></details>':''));
}

// ---- leveranssteg (17) ----
function styrStegForm(typ,s,innehall,knapp){return '<form class="formular styr-form" data-styr-form="'+typ+'" data-styr-steg="'+esc(s.steg_id)+'" data-version="'+esc(s.version)+'">'+innehall+'<div class="rad"><button type="submit"'+styrAv()+'>'+esc(knapp)+'</button></div></form>';}
const styrMotivering='<label>Varför (10–1000 tecken)<input name="motivering" minlength="10" maxlength="1000" required></label>';
function styrStegAtgarder(s,titel,uppdrag){
 const ut=[];
 if(s.status==='klar'){
  if(s.aterkommande!=='engang'&&s.lage!=='blockerat')ut.push(styrKnapp('period','Öppna period '+(s.period+1),' data-steg="'+esc(s.steg_id)+'" data-period="'+esc(s.period+1)+'"'));
  return ut.length?'<div class="rad">'+ut.join('')+'</div>':'';
 }
 const verifiera=styrStegForm('verifiera',s,'<label>Utfall<select name="ok"><option value="1">Verifiera: steget är utfört</option><option value="0">Underkänn: steget öppnas igen</option></select></label><label>Hur du kontrollerade (3–300 tecken)<input name="hur" minlength="3" maxlength="300" required></label>','Spara verifieringen');
 if(s.status==='kvitterad')return '<details data-styr-details="ver-'+esc(s.steg_id)+'"><summary>Verifiera eller underkänn</summary>'+verifiera+'</details>';
 let h='';
 if(styrHarForslag(s))h+='<div class="rad">'+styrKnapp('godkann','Godkänn Zeus förslag: '+(STYR_LAGE[s.foreslaget_lage]||s.foreslaget_lage),' data-steg="'+esc(s.steg_id)+'" data-styr-projekt="'+esc(s.project_id)+'"','primar')+'</div>';
 // Zeus nya förslag för ett steg du redan beslutat (gäller först när du antar det).
 const f=s.forslag_detaljer||{},dep=s.forslag_vantar_pa||[];
 if(s.agarbeslutat&&(Object.keys(f).length||dep.length))h+='<div class="styr-ruta"><b>Zeus nya förslag</b> <span class="dampad">(gäller först när du antar det)</span><ul>'
  +Object.entries(f).map(([k,v])=>'<li>'+esc(STYR_FALT[k]||k)+': '+esc(Array.isArray(v)?v.join(' · '):k==='aterkommande'?STYR_ATER[v]||v:typeof v==='object'?JSON.stringify(v):v)+'</li>').join('')
  +(dep.length?'<li>Ska också vänta på: '+esc(dep.map(id=>titel[id]||'ett annat steg').join(', '))+'</li>':'')+'</ul>'
  +'<details data-styr-details="anta-'+esc(s.steg_id)+'"><summary>Anta Zeus förslag</summary>'+styrStegForm('anta',s,styrMotivering,'Anta förslaget')+'</details></div>';
 if(s.lage==='automatiskt'){
  if(s.uppdrag_id){
   h+='<p class="dampad">Periodens uppdrag: '+esc(s.uppdrag_status||'okänt')+'</p>';
   if(s.uppdrag_status==='completed')h+='<details data-styr-details="ver-'+esc(s.steg_id)+'"><summary>Verifiera eller underkänn</summary>'+verifiera+'</details>';
  }
  if(!s.uppdrag_id||STYR_MISSLYCKAD.includes(s.uppdrag_status)){
   const val=(uppdrag||[]).filter(u=>!STYR_MISSLYCKAD.includes(u.status));
   h+=val.length?'<details data-styr-details="koppla-'+esc(s.steg_id)+'"><summary>Koppla ett projektuppdrag</summary>'+styrStegForm('koppla',s,'<label>Projektuppdrag<select name="task">'+val.map(u=>'<option value="'+esc(u.id)+'">'+esc((u.projekt_typ||'uppdrag')+' · '+u.status+' · '+tid(u.created_at))+'</option>').join('')+'</select></label>','Koppla uppdraget')+'</details>'
    :uppdrag?'<p class="dampad">Inget projektuppdrag att koppla ännu. Projektuppdrag skapas av databasen inom mandatet.</p>':'<p class="dampad">Projektets uppdrag kunde inte läsas; inget kan kopplas just nu.</p>';
  }
 }
 if(s.lage==='manuellt_godkant'&&s.redo)h+='<details data-styr-details="kv-'+esc(s.steg_id)+'"><summary>Kvittera utfört</summary>'+styrStegForm('kvittera',s,'<label>Minuter (1–1440)<input name="min" type="number" min="1" max="1440" step="1" required></label><label>Resultat (3–1000 tecken)<input name="resultat" minlength="3" maxlength="1000" required></label><label>Bevis, till exempel en länk eller ett id (valfritt)<input name="bevis" maxlength="500"></label>','Kvittera')+'</details>';
 const andra=Object.keys(STYR_LAGE).filter(l=>l!==s.lage);
 h+='<details data-styr-details="lage-'+esc(s.steg_id)+'"><summary>Ändra läge själv</summary>'+styrStegForm('besluta',s,'<label>Nytt läge<select name="lage">'+andra.map(l=>'<option value="'+l+'">'+esc(STYR_LAGE[l])+'</option>').join('')+'</select></label>'+styrMotivering
  +'<p class="dampad">Manuellt arbete kräver ansvarig, instruktion, tid och verifiering; saknas något, använd Komplettera.</p>','Byt läge')+'</details>';
 const opt=Object.entries(STYR_ATER).map(([k,v])=>'<option value="'+k+'"'+(s.aterkommande===k?' selected':'')+'>'+esc(v)+'</option>').join('');
 h+='<details data-styr-details="komp-'+esc(s.steg_id)+'"><summary>'+(s.lage==='manuellt_godkant'?'Ändra det manuella arbetet':'Komplettera och godkänn manuellt arbete')+'</summary>'+styrStegForm('komplettera',s,
  '<label>Ansvarig<input name="ansvarig" maxlength="80" required value="'+esc(s.ansvarig||'Tobias')+'"></label>'
  +'<label>Instruktion, en punkt per rad<textarea name="instruktion" rows="3" required>'+esc((s.instruktion||[]).join('\n'))+'</textarea></label>'
  +'<label>Uppskattad tid (min)<input name="uppskattad_min" type="number" min="1" max="1440" required value="'+esc(s.uppskattad_min??'')+'"></label>'
  +'<label>Hur ofta<select name="aterkommande">'+opt+'</select></label>'
  +'<label>Hur det verifieras<input name="verifiering" maxlength="300" required value="'+esc(s.verifiering||'')+'"></label>'+styrMotivering,'Spara och godkänn manuellt arbete')+'</details>';
 return h;
}
function styrStegHtml(d){
 if(d.steg.fel)return styrOkand('Leveranssteg',d.steg.fel+'; stegen är okända, inte tomma','styrSteg');
 const steg=d.steg.data,utf=d.utf.data||null,mtid=d.mtid.data||null;
 let h='<section class="kort" id="styrSteg"><h2>Leveranssteg</h2>';
 if(!steg.length)return h+'<p class="dampad">Inga leveranssteg ännu. Zeus föreslår steg när projektet planeras.</p></section>';
 const A=styrAndelar(steg,utf),titel=Object.fromEntries(steg.map(s=>[s.steg_id,s.titel]));
 const uppdrag=d.uppdrag.fel?null:d.uppdrag.data.rader.filter(t=>t.projekt_id===d.pid).slice(0,20);
 h+='<div class="rad"><span class="chip projekt">'+A.automatiskt+' av '+A.total+' automatiskt</span><span class="chip hog">'+A.manuellt_godkant+' manuellt godkänt</span><span class="chip fel">'+A.blockerat+' blockerat</span></div>'
  +'<p class="dampad">'+(d.utf.fel?'Utförandeläget kunde inte läsas. ':'')+(A.sjalvstandig?'Alla steg är automatiska.':'Projektet är inte självständigt så länge något steg är manuellt eller blockerat.')+' Zeus föreslår; bara du byter läge.</p>';
 const forslag=steg.filter(styrHarForslag);
 if(forslag.length)h+='<div class="styr-ruta varn"><b>'+forslag.length+' steg väntar på ditt godkännande.</b> Zeus förslag står vid varje steg.<div class="rad">'+styrKnapp('godkann-alla','Godkänn Zeus förslag för alla '+forslag.length+' steg',' data-styr-projekt="'+esc(d.pid)+'"','primar')+'</div></div>';
 if(d.mtid.fel)h+='<p class="dampad">Den manuella tiden kunde inte läsas och är okänd.</p>';
 else if(mtid)h+='<p>Manuellt arbete: '+esc(Number(mtid.aterkommande_min_manad||0).toLocaleString('sv-SE'))+' min i månaden återkommande · '+esc(mtid.faktisk_min_30d||0)+' min kvitterat senaste 30 dagarna · '+esc(mtid.faktisk_min_totalt||0)+' min totalt.</p>';
 h+='<ol class="styr-steg">'+steg.map(s=>{
  const vantar=(s.vantar_pa||[]).map(id=>titel[id]||'ett annat steg'),lk=s.lage==='automatiskt'?'projekt':s.lage==='blockerat'?'fel':'hog';
  return '<li data-styr-steg-rad="'+esc(s.steg_id)+'"><div class="rad"><b>'+esc(s.titel)+'</b><span class="chip '+lk+'">'+esc(STYR_LAGE[s.lage]||s.lage)+'</span><span class="dampad">'+esc(STYR_STEG_STATUS[s.status]||s.status)+(s.aterkommande!=='engang'?' · period '+esc(s.period):'')+' · version '+esc(s.version)+'</span></div>'
   +(!s.agarbeslutat&&s.foreslaget_lage&&s.foreslaget_lage!==s.lage?'<p class="dampad">Zeus föreslår: '+esc(STYR_LAGE[s.foreslaget_lage])+(s.forslag_motivering?' – '+esc(s.forslag_motivering):'')+'</p>':'')
   +(s.lage==='blockerat'&&s.konsekvens_blockerad?'<p class="dampad">Om det förblir blockerat: '+esc(s.konsekvens_blockerad)+'</p>':'')
   +(vantar.length&&!s.redo?'<p class="dampad">Väntar på: '+esc(vantar.join(', '))+'</p>':'')
   +(s.instruktion?.length?'<details><summary>Instruktion'+(s.uppskattad_min?' · cirka '+esc(s.uppskattad_min)+' min '+esc(STYR_ATER[s.aterkommande]||''):'')+'</summary><ol>'+s.instruktion.map(x=>'<li>'+esc(x)+'</li>').join('')+'</ol>'+(s.verifiering?'<p class="dampad">Verifieras: '+esc(s.verifiering)+'</p>':'')+'</details>':'')
   +styrStegAtgarder(s,titel,uppdrag)+'</li>';
 }).join('')+'</ol>';
 return h+'</section>';
}

// ---- produktkrav (21) ----
function styrKravHtml(d){
 if(d.krav.fel)return styrOkand('Produktkrav',d.krav.fel+'; kraven är okända, inte tomma','styrKrav');
 const r=d.krav.data,lista=a=>a&&a.length?'<ul>'+a.map(x=>'<li>'+esc(x)+'</li>').join('')+'</ul>':'<p class="dampad">Inga.</p>';
 return '<section class="kort" id="styrKrav"><h2>Produktkrav</h2><p class="dampad">Beställda krav och acceptans följer med bygget och granskas. Förslag byggs inte utan ett nytt beslut från dig. Mandatets låsta acceptanskriterier ändras inte här.</p>'
  +(r?'<p class="dampad">Version '+esc(r.version)+' · källa '+esc(r.kalla)+' · sparad '+esc(tid(r.created_at))+'</p><h3>Beställda krav</h3>'+lista(r.bestallda)+'<h3>Acceptans</h3>'+lista(r.acceptans)+'<h3>Förslag, inte beslutade</h3>'+lista(r.forslag)
   :'<p class="dampad">Inga produktkrav sparade. Bygget följer idékortet, mandatet och de låsta acceptanskriterierna.</p>')
  +'<details data-styr-details="krav"><summary>'+(r?'Spara en ny version':'Lägg till produktkrav')+'</summary><form class="formular styr-form" data-styr-form="krav">'
  +'<label>Beställda krav, ett per rad<textarea name="bestallda" rows="5">'+esc((r?.bestallda||[]).join('\n'))+'</textarea></label>'
  +'<label>Acceptans, en punkt per rad<textarea name="acceptans" rows="4">'+esc((r?.acceptans||[]).join('\n'))+'</textarea></label>'
  +'<label>Förslag som inte är beslutade, ett per rad<textarea name="forslag" rows="3">'+esc((r?.forslag||[]).join('\n'))+'</textarea></label>'
  +'<label>Källa<input name="kalla" maxlength="120" value="'+esc(r?.kalla||'agaren')+'" placeholder="agaren eller github:Carneteg/Project-Zeus#86"></label>'
  +'<div class="rad"><button type="submit" class="primar"'+styrAv()+'>Spara produktkrav</button></div></form></details></section>';
}

// ---- mandat (02, zeus_projekt_drift), mandattillägg (334) och projektinställningar (läsvy) ----
function styrMandatHtml(d){
 if(d.drift.fel)return styrOkand('Mandat och budget per post',d.drift.fel+'; mandatet är okänt','styrMandat');
 const r=d.drift.data;
 if(!r)return '<section class="kort" id="styrMandat"><h2>Mandat och budget per post</h2><p class="dampad">Projektet har inget godkänt mandat i drift ännu. Mandat och budget sätts när du godkänner idén.</p></section>';
 const post=(namn,anvant,budget,ord)=>'<div><span>'+esc(namn)+'</span><b class="num">'+(anvant===undefined?kr(budget):kr(anvant)+' '+ord+' '+kr(budget))+'</b></div>';
 const tillagg=d.tillagg?.fel?null:d.tillagg?.data||null;
 const utanBas=tillagg===null?'Basmandatet har inga handlingar. Mandattilläggen är okända.':tillagg.length?'Basmandatet har inga handlingar. Handlingarna kommer från mandattilläggen nedan.':'Inget mandat registrerat: Zeus får inga externa handlingar.';
 return '<section class="kort" id="styrMandat"><h2>Mandat och budget per post</h2><p class="dampad">Basmandatet låstes när du godkände idén och ändras aldrig. Fler handlingar läggs till som mandattillägg nedan. Byggbudgeten höjs under Förlopp och budget.</p>'
  +'<div class="rad">'+(r.mandat.length?r.mandat.map(m=>'<span class="chip projekt">'+esc(STYR_MANDAT[m]||m)+'</span>').join(''):'<span class="dampad">'+esc(utanBas)+'</span>')+'</div>'
  +'<div class="kund-tal styr-poster">'+post('Bygge',r.forbrukat_bygge_sek??0,r.budget_bygge_sek,'av')+post('Utskick',r.forbrukat_utskick_sek,r.budget_utskick_sek,'av')+post('Annonser bokade',r.bokat_annonser_sek,r.budget_annonser_sek,'av')+post('Verktyg',undefined,r.budget_verktyg_sek)+'</div>'
  +'<h3>Stoppvillkor</h3><p>'+esc(r.stoppvillkor||'Inget stoppvillkor registrerat.')+'</p></section>';
}
// Ägarens knapp för nya handlingar (334, K3). Basmandatet och budgeten ändras aldrig. En handling som redan finns
// visas som given, annonser förklaras (kräver annonsbudget i basmandatet) och inget är förvalt. Okänt basmandat
// eller okända tillägg ger ingen knapp.
function styrTillaggHtml(d){
 if(d.drift.fel)return styrOkand('Mandattillägg',d.drift.fel+'; basmandatet är okänt, så inget tillägg kan läggas här','styrTillagg');
 if(!d.tillagg||d.tillagg.fel)return styrOkand('Mandattillägg',(d.tillagg?.fel||'tilläggen lästes inte')+'; tilläggen är okända, inte tomma','styrTillagg');
 const r=d.drift.data,rader=d.tillagg.data,p=d.projekt.data;
 let h='<section class="kort" id="styrTillagg"><h2>Mandattillägg</h2>';
 if(!r)return h+'<p class="dampad">Projektet har inget basmandat i drift. Ett tillägg kräver basmandatet, så databasen nekar det tills det finns.</p></section>';
 const givna=styrGivnaHandlingar(r,rader);
 // Kontraktet kräver listor, men ett oväntat svar ska ge okänt läge och ingen knapp, inte ett fel i vyn.
 if(!givna)return styrOkand('Mandattillägg','basmandatet eller tilläggen kom inte som listor; handlingarna är okända','styrTillagg');
 // Läsningen tar de senaste STYR_TILLAGG_MAX tilläggen. Når den gränsen kan äldre tillägg saknas, och då kan
 // handlingarna inte räknas: ingen knapp, så att inget redan givet visas som nytt.
 if(rader.length>=STYR_TILLAGG_MAX)return styrOkand('Mandattillägg','projektet har minst '+STYR_TILLAGG_MAX+' tillägg och alla kan inte läsas här; handlingarna är okända','styrTillagg');
 h+='<p class="dampad">Ett tillägg ger projektet fler handlingar som ett eget beslut. Det kan inte ändras eller tas bort, och basmandatet och budgeten ändras inte. Mandatkontrollen i databasen läser tillägget direkt; budget, nödstopp och övriga grindar gäller som förut.</p>'
  +'<p>Gällande handlingar: '+(givna.size?[...givna.keys()].map(m=>'<span class="chip projekt">'+esc(STYR_MANDAT[m]||m)+'</span>').join(' '):'<span class="dampad">inga. Zeus får inga externa handlingar i projektet.</span>')+'</p>'
  +(p&&p.status!=='aktiv'?'<p class="styr-not" role="status">Projektet är inte aktivt. Ett tillägg sparas, men mandatkontrollen ger inga handlingar förrän projektet är återstartat.</p>':'')
  +(rader.length?'<h3>Tillägg · '+rader.length+'</h3><ul class="styr-tillagg">'+rader.map(t=>'<li><b>'+esc(t.mandat.map(m=>STYR_MANDAT[m]||m).join(', '))+'</b> <span class="dampad">'+esc(tid(t.godkand_at))+(t.kommentar?' · '+esc(t.kommentar):'')+'</span></li>').join('')+'</ul>'
   :'<p class="dampad">Inga tillägg ännu.</p>');
 const ab=r.budget_annonser_sek==null?null:Number(r.budget_annonser_sek),utanAnnonsbudget=ab!==null&&!(ab>0);
 const valbara=STYR_TILLAGG_HANDLINGAR.filter(m=>!givna.has(m)&&!(m==='annonser'&&utanAnnonsbudget));
 const kryss=STYR_TILLAGG_HANDLINGAR.map(m=>{
  const namn='<b>'+esc(STYR_MANDAT[m])+'</b>';
  if(givna.has(m))return '<label><input type="checkbox" disabled> <span>'+namn+' <span class="chip projekt">redan givet</span> <span class="dampad">'+esc(givna.get(m))+'</span></span></label>';
  if(m==='annonser'){
   const text='Kräver annonsbudget i basmandatet. '+(ab===null?'Annonsbudgeten är okänd; databasen prövar den när du lägger till.':utanAnnonsbudget?'Basmandatets annonsbudget är 0 kr, så databasen nekar annonser.':'Basmandatets annonsbudget är '+kr(ab)+'.');
   return '<label><input type="checkbox" name="mandat" value="annonser"'+(utanAnnonsbudget?' disabled':'')+'> <span>'+namn+' <span class="dampad">'+esc(text)+'</span></span></label>';
  }
  return '<label><input type="checkbox" name="mandat" value="'+m+'"> <span>'+namn+'</span></label>';
 }).join('');
 if(!valbara.length)return h+'<div class="arbetsytor" role="group" aria-label="Handlingar">'+kryss+'</div><p class="dampad">Inga fler handlingar kan läggas till.</p></section>';
 return h+'<details data-styr-details="tillagg"><summary>Lägg till mandat</summary><form class="formular styr-form" data-styr-form="tillagg" data-styr-projekt="'+esc(r.project_id)+'">'
  +'<p class="dampad">Kryssa i det Zeus ska få göra i projektet. Inget är förvalt, och du får bekräfta innan något sparas.</p>'
  +'<div class="arbetsytor" role="group" aria-label="Handlingar att lägga till">'+kryss+'</div>'
  +'<label>Kommentar (valfri, högst 2 000 tecken)<textarea name="kommentar" maxlength="2000" rows="2"></textarea></label>'
  +'<div class="rad"><button type="submit" class="primar"'+styrAv()+'>Lägg till mandat</button></div></form></details></section>';
}
// Mål och mätkontrakt (466, K1). Sites läser inte projektmandatet direkt, så sparade värden visas inte här;
// rutan visar förslag som ägaren kan ändra. Ett okänt projekt ger ingen knapp.
function styrMatmalHtml(d){
 const p=d.projekt.data;
 if(!p||!styrUuid(p.id))return '';
 const klass=typeof p.projektklass==='string'?p.projektklass:null;
 const intakt=klass==='intakt';
 const modell=intakt?'abonnemang':'prov_saljs_ej';
 const val=Object.entries(STYR_MATMAL_MODELL).map(([k,t])=>'<option value="'+k+'"'+(k===modell?' selected':'')+'>'+esc(t)+'</option>').join('');
 const klassText=klass===null?'Projektets klass är okänd. Databasen prövar modellen när du sparar.'
  :intakt?'Projektet är ett intäktsprojekt. Välj hur det tar betalt; "Prov, säljs inte" nekas.'
  :'Projektet är inte ett intäktsprojekt ännu, så bara "Prov, säljs inte" godtas. Sälja kräver att projektet först blir intäktsprojekt.';
 return '<section class="kort" id="styrMatmal"><h2>Mål och mätkontrakt</h2>'
  +'<p class="dampad">Zeus får sälja först när projektet har en intäktsmodell, ett mått, ett mål och ett mätkontrakt. Fälten nedan är förslag. Läs och ändra, och spara bara om du håller med. Det som redan är sparat visas inte här; att spara skriver över det.</p>'
  +'<p class="styr-not" role="status">'+esc(klassText)+'</p>'
  +'<details data-styr-details="matmal"><summary>Fyll i mål och mätkontrakt</summary><form class="formular styr-form" data-styr-form="matmal" data-styr-projekt="'+esc(p.id)+'">'
  +'<label>Hur projektet tar betalt<select name="modell">'+val+'</select></label>'
  +'<label>Vad som mäts (högst 200 tecken)<input name="matt" maxlength="200" value="'+esc(STYR_MATMAL_FORSLAG.matt)+'"></label>'
  +'<label>Målet (högst 200 tecken)<input name="mal" maxlength="200" value="'+esc(STYR_MATMAL_FORSLAG.mal)+'"></label>'
  +'<h3>Mätkontrakt</h3>'
  +STYR_MATMAL_PUNKTER.map(([k,namn,fraga,forslag])=>'<label>'+esc(namn)+' <span class="dampad">'+esc(fraga)+'</span><textarea name="k_'+k+'" maxlength="300" rows="2">'+esc(forslag)+'</textarea></label>').join('')
  +'<div class="rad"><button type="submit" class="primar"'+styrAv()+'>Spara mål och mätkontrakt</button></div></form></details></section>';
}
function styrInstHtml(d){
 if(d.inst.fel)return styrOkand('Projektinställningar',d.inst.fel,'styrInst');
 return '<section class="kort" id="styrInst"><details><summary>Projektinställningar ('+d.inst.data.length+')</summary><p class="dampad">Granskning, bygge och projektuppdrag. De gäller alla projekt och visas här bara; de ändras och loggas under <a href="#zeus/installningar">Zeus · Inställningar</a>.</p>'
  +(d.inst.data.length?tabell('Projektinställningar',['Inställning','Värde','Standard','Vad den gör'],d.inst.data.map(r=>['<code>'+esc(r.nyckel)+'</code>','<b>'+esc(styrInstVarde(r))+'</b>',esc(styrInstVarde({...r,varde:r.standard})),esc(r.beskrivning)])):'<p class="dampad">Inga projektinställningar hittades.</p>')
  +'</details></section>';
}

function ritaStyrning(d){
 const h=styrHuvud(d);
 if(d.projekt.fel||!d.projekt.data)return h;
 return h+styrMalHtml(d)+'<section id="styrFasgrind"></section><section class="kort" id="styrTidslinje"></section>'+styrForloppHtml(d)+styrFastnadeHtml(d)+styrUppdragBudgetHtml(d)+styrPlanHtml(d)+styrStegHtml(d)+styrKravHtml(d)+styrMandatHtml(d)+styrTillaggHtml(d)+styrMatmalHtml(d)+styrInstHtml(d);
}
// Fasgrinden och tidslinjen byggs av andra delar (53, 53b); sektionerna ritas av dem när funktionerna finns.
async function styrRita(){
 if(!styrData)return;
 $('vy').innerHTML='<div data-styr-vy>'+ritaStyrning(styrData)+'</div>';
 if(typeof ritaStyrFasgrind==='function'&&styrData.projekt.data){try{await ritaStyrFasgrind(styrData.pid);}catch{}}
 // Tidslinjen och Styr Zeus (209, 210) ritas av 53b när funktionen finns.
 if(typeof ritaStyrTidslinje==='function'&&styrData?.projekt?.data){try{await ritaStyrTidslinje(styrData.pid);}catch{}}
}
async function vyStyrning(projekt){
 const vy=$('vy');
 if(!styrUuid(projekt)){styrData=null;vy.innerHTML='<div class="tom">Välj ett projekt under <a href="#projekt">Projekt</a> för att se dess styrning.</div>';return;}
 const gen=++styrGen;
 // Ett obekräftat svar låser vyn även för andra projekt tills ägaren har kontrollerat läget.
 if(styrData&&styrData.pid!==projekt&&!styrOsaker)styrMeddelande='';
 const d=await lasStyrning(projekt);
 // Ett sent svar för ett annat projekt eller en annan vy ritas aldrig.
 if(gen!==styrGen||aktuellRutt&&aktuellRutt.id!=='projekt/styrning')return;
 styrData=d;await styrRita();
}
