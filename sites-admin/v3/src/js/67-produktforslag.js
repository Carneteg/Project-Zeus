// ---------- v3: Projekt → Produktförslag (cell, 431) ----------
// Idékö 45 (Tobias 2026-12-08): före byggplanen föreslår Zeus hur produkten ser ut och fungerar, och ägaren svarar
// Godkänn, Ändra eller Nej. Utformningen följer skissen (https://claude.ai/artifact/NnMRvLhxj3ypvXYsdAt3oj, PandaOS-stil):
// till vänster samtalet med Zeus (förslaget, Zeus frågor och beslutskortet), till höger förhandsvisningen med flikarna
// Förslaget (med skillnaden mot förra versionen), Mockup, Beslut och Vem gör vad. Källor: tabellerna
// zeus_produktforslag, zeus_produktforslag_fraga och zeus_agarnotis samt förslagsstopp i zeus_arende (bara ägaren läser, RLS) och inställningen
// produktforslag.aktiv. Ägarens tre vägar är RPC:er som databasen prövar (zeus_agarens_session). En källa som inte kan
// läsas visas som okänd, aldrig som tom; före 431 i drift säger vyn att fasen inte är installerad.
// Förslagspanelen (450, FORSLAGSPANEL.md steg 3): under fliken Förslaget en rad om panelens fynd för versionen och
// fynden under Detaljer, ur zeus_forslagspanel_fynd_450 (bara ägaren läser). Skuggläge: pm och EM ser inte fynden.
// Före 450 i drift visas ingen rad; ett läsfel sägs som okänt. 540: är panelen påslagen före ägaren står väntan i samtalet
// och projektledarens svar per fynd i raden, ur zeus_forslagspanel_vantan_540 (saknas före 540 i drift: som förut).
const PFO_V3={
 svaraArgs:@contract("rpc/zeus_produktforslag_svara.args.schema.json"),
 svaraSvar:@contract("rpc/zeus_produktforslag_svara.response.schema.json"),
 fragaArgs:@contract("rpc/zeus_produktforslag_fraga_svara.args.schema.json"),
 fragaSvar:@contract("rpc/zeus_produktforslag_fraga_svara.response.schema.json"),
 lastArgs:@contract("rpc/zeus_agarnotis_last.args.schema.json")
};
const PFO_STATUS={forslag:['Väntar på ditt svar','du'],andring:['Du bad om ändring','varning'],godkand:['Godkänt','projekt'],avslagen:['Nej','fel'],ersatt:['Ersatt','']};
const PFO_ROLL={pm:'Projektledare',em:'Engineering manager',designer:'Designer'};
const PFO_FLIKAR=[['forslaget','Förslaget'],['mockup','Mockup'],['beslut','Beslut'],['team','Vem gör vad']];
const PFO_ALLVAR={stopp:['Stopp','fel'],viktig:['Viktigt','varning'],rad:['Råd','']};
const PFO_TYP={otydligt_krav:'otydligt krav',krav_gar_inte_att_prova:'kravet går inte att pröva',byggbarhet:'byggbarhet',saknad_uppgift:'uppgift saknas',
 motsagelse:'motsägelse',intaktsantagande:'intäktsantagande',omfattning:'omfattning',juridik_data:'juridik eller data'};
const PFO_UUID_RE=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
let pfoGen=0,pfoData=null,pfoFlik='forslaget',pfoMeddelande='',pfoMeddelandePid=null,pfoUpptagen=false;
// Text som ägaren har börjat skriva, per textruta. Vyn ritas om (flikbyte, omläsning, svar), så utkasten sparas här och
// läggs tillbaka efter varje ritning; ett utkast tas bort först när just det svaret har sparats.
const pfoUtkast=new Map();
const pfoSattMeddelande=(pid,text)=>{pfoMeddelande=text;pfoMeddelandePid=pid;};
const pfoHttps=u=>typeof u==='string'&&/^https:\/\/\S{4,}$/i.test(u)&&u.length<=400?u:'';
const pfoLista=v=>Array.isArray(v)?v:[];
const pfoText=e=>e&&typeof e==='object'?(e.text??e.yta??e.roll??''):String(e??'');
// Saknad tabell (431 inte i drift) skiljs från ett läsfel: PostgREST svarar 42P01 eller PGRST205.
const pfoSaknas=err=>!!err&&(err.code==='42P01'||err.code==='PGRST205'||/does not exist|schema cache/i.test(String(err.message||'')));

async function pfoLas(pid){
 const tab=async(q,namn)=>{const {data,error}=await q;if(error)return pfoSaknas(error)?{saknas:true}:{fel:namn+' kunde inte läsas'};return Array.isArray(data)?{data}:{fel:namn+' kunde inte läsas'};};
 const [forslag,fragor,notiser,stopp,sparr,panel,vantan]=await Promise.all([
  tab(sb.from('zeus_produktforslag').select('*').eq('project_id',pid).order('version',{ascending:false}).limit(20),'Förslagen'),
  tab(sb.from('zeus_produktforslag_fraga').select('*').eq('project_id',pid).order('skapad_at',{ascending:true}).limit(100),'Frågorna'),
  tab(sb.from('zeus_agarnotis').select('*').eq('project_id',pid).is('last_at',null).order('skapad_at',{ascending:false}).limit(20),'Notiserna'),
  tab(sb.from('zeus_arende').select('project_id,kalla,status,rubrik,senast_sedd_at').eq('project_id',pid)
   .eq('kalla','produktforslag').in('status',['oppen','pagar']).order('senast_sedd_at',{ascending:false}).limit(2),'Förslagsstoppen'),
  tab(sb.from('zeus_installningar').select('nyckel,varde').eq('nyckel','produktforslag.aktiv').limit(1),'Spärren'),
  tab(sb.from('zeus_forslagspanel_fynd_450').select('*').eq('project_id',pid).order('skapad_at',{ascending:false}).limit(100),'Panelens fynd'),
  tab(sb.from('zeus_forslagspanel_vantan_540').select('*').eq('project_id',pid).order('startad_at',{ascending:false}).limit(20),'Panelens läge')
 ]);
 const produkt=typeof prOvLasProdukt==='function'?await prOvLasProdukt(pid):null;
 const aktiv=sparr.data?(sparr.data[0]?sparr.data[0].varde===true:null):null;
 return {pid,produktUrl:produkt?.publicerad?produkt.url:null,produktOkand:produkt?.fel===true,forslag,fragor,notiser,stopp,aktiv,panel,vantan,saknas:!!(forslag.saknas||fragor.saknas)};
}

// ---- vänster: samtalet ----
function pfoZeusRad(inre,klass=''){return '<div class="pfo-rad pfo-zeus '+klass+'"><span class="pfo-avatar" aria-hidden="true">Z</span><div class="pfo-bubbla">'+inre+'</div></div>';}
function pfoFragaHtml(q){
 const besvarad=typeof q.svar==='string';
 let h='<p class="pfo-etikett">Zeus fråga'+(q.amne?' · '+esc(q.amne):'')+'</p><p><b>'+esc(q.fraga)+'</b></p>'
  +(q.varfor?'<p class="dampad">Varför: '+esc(q.varfor)+'</p>':'');
 if(besvarad)h+='<p class="pfo-svar">Ditt svar: '+esc(q.svar)+' <span class="dampad">· '+esc(tid(q.svarad_at))+(q.avsikt_nyckel?' · sparat som projektets avsikt':'')+'</span></p>';
 else h+='<form class="pfo-form" data-pfo-form="fraga" data-pfo-fraga="'+esc(q.id)+'"><label class="karta-dold" for="pfoSvar-'+esc(q.id)+'">Ditt svar</label>'
  +'<textarea id="pfoSvar-'+esc(q.id)+'" rows="2" maxlength="1000" required placeholder="Svara med egna ord"></textarea>'
  +'<button class="knapp" type="submit"'+(pfoUpptagen?' disabled':'')+'>Svara</button></form>';
 return pfoZeusRad(h,besvarad?'':'pfo-vantar');
}
// En knapp som databasen skulle neka visas inte; i stället står skälet (Tobias 2026-12-22). Tomt när Godkänn går.
// Underlaget: samma fält som zeus_forslagskrav_466 kräver; förslag som skrevs före det saknar dem och kan inte godkännas.
// Namnkontrollen (466/485) prövas inte här: den är inte aktiv. Slås den på nekar databasen, och dess text visas.
function pfoGodkannHinder(f,obesvarade){
 if(obesvarade>0)return 'Svara på '+obesvarade+(obesvarade===1?' fråga':' frågor')+' från Zeus innan du kan godkänna.';
 const tomt=v=>v!==undefined&&!pfoLista(v).length;
 if(tomt(f.alternativ)||tomt(f.antaganden)||(f.farskhet!==undefined&&String(f.farskhet??'').trim().length<10))
  return 'Förslaget saknar underlag som numera krävs, så det går inte att godkänna. Välj Ändra och skriv "lägg till underlag", så gör Zeus en ny version.';
 return '';
}
// 466: frågorna plan466_N stoppar planeringen tills de är besvarade, och då väntar också en ny version.
const pfoAndraVantar=n=>n>0?' Zeus kan vänta med den nya versionen tills du har svarat på '+(n===1?'frågan':'frågorna')+' i projektet.':'';
// Vad som gäller när förslaget inte går att svara på, i stället för knapparna.
// Medan 527 är i drift svarar ägaren på varje plan; utan 527 kan 433 godkänna en plan som följer förslaget. Ett tillägg (143) läses av
// nästa planering, och då går planen till ägaren.
const PFO_LAST={godkand:'Förslaget är godkänt och låst, så det går inte att ändra här. Kommer en byggplan till dig på Idag: svara Nej och skriv vad som ska ändras. Annars skriver du det under Lägg till i projektet i Arbetsrum, så kommer det med i nästa plan.',
 andring:'Zeus har fått din ändring och skriver en ny version. Den kommer till dig på Idag.',
 avslagen:'Du har sagt nej. Zeus lägger inget nytt förslag för projektet.',
 ersatt:'Den här versionen är ersatt och går inte att svara på.'};
function pfoBeslutHtml(f,obesvarade){
 if(f.status!=='forslag')return PFO_LAST[f.status]?pfoZeusRad('<p class="dampad" role="status" data-pfo-last-lage>'+esc(PFO_LAST[f.status]+(f.status==='andring'?pfoAndraVantar(obesvarade):''))+'</p>'):'';
 const hinder=pfoGodkannHinder(f,obesvarade);
 return pfoZeusRad('<p class="pfo-etikett">Ditt beslut · version '+esc(String(f.version))+'</p>'
  +(hinder?'<p role="status" class="dampad">'+esc(hinder+(obesvarade>0?' Väljer du Ändra:'+pfoAndraVantar(obesvarade):''))+'</p>':'')
  +'<form class="pfo-form" data-pfo-form="beslut" data-pfo-forslag="'+esc(f.id)+'" data-pfo-version="'+esc(String(f.version))+'">'
  +'<label for="pfoKommentar-'+esc(f.id)+'">Vad ska ändras? (krävs för Ändra)</label><textarea id="pfoKommentar-'+esc(f.id)+'" rows="2" maxlength="1000"></textarea>'
  +'<div class="pfo-knappar">'+(hinder?'':'<button class="knapp primar" type="submit" data-pfo-svar="godkann"'+(pfoUpptagen?' disabled':'')+'>Godkänn</button>')
  +'<button class="knapp" type="submit" data-pfo-svar="andra"'+(pfoUpptagen?' disabled':'')+'>Ändra</button>'
  +'<button class="knapp fara" type="submit" data-pfo-svar="nej"'+(pfoUpptagen?' disabled':'')+'>Nej</button></div></form>','pfo-vantar');
}
// 540: raden om panelen som hör till versionen, antingen den som lästes eller den som projektledaren skrev som svar.
const pfoVantan=(f,vantan)=>f?pfoLista(vantan?.data).find(v=>v&&(v.resultat_forslag_id===f.id||v.forslag_id===f.id))||null:null;
const pfoPanelLaser=v=>!!v&&v.lage!=='klar'&&Date.now()<Date.parse(v.senast_at)+15*60000;
function pfoVantanHtml(f,vantan){
 if(f.status!=='forslag')return '';
 if(vantan?.fel)return '<p class="dampad" role="alert">Panelens läge kunde inte läsas.</p>';
 const v=pfoVantan(f,vantan);
 return pfoPanelLaser(v)?'<p role="status" data-pfo-panel-laser>Andra modeller läser förslaget och projektledaren svarar på det de hittar. Förslaget kommer till dig på Idag senast '
  +esc(tid(v.senast_at))+'. Du kan svara redan nu, men då används inte deras svar.</p>':'';
}
function pfoSamtalHtml(d){
 const lista=d.forslag.data,fr=d.fragor.data||[];
 const f=lista[0];
 let h='<section class="kort pfo-samtal" aria-labelledby="pfoSamtalRubrik"><h2 id="pfoSamtalRubrik">Samtal med Zeus</h2>';
 if(pfoMeddelande&&pfoMeddelandePid===d.pid)h+='<p class="pfo-meddelande" role="status">'+esc(pfoMeddelande)+'</p>';
 if(!f){
  h+=pfoZeusRad('<p>Inget produktförslag än. När projektet har gått igenom idé och styrelse lägger Zeus ett förslag här, före byggplanen.</p>');
  return h+fr.map(pfoFragaHtml).join('')+'</section>';
 }
 const [st]=PFO_STATUS[f.status]||['Okänd status'];
 h+=pfoZeusRad('<p class="pfo-etikett">Produktförslag version '+esc(String(f.version))+' · '+esc(st)+' · '+esc(tid(f.skapad_at))+'</p>'
  +'<p><b>'+esc(f.vad)+'</b></p><p class="dampad">För: '+esc(f.for_vem)+'</p>'
  +(f.andringar&&f.andringar.fran_version?'<p class="dampad">Ändrat sedan version '+esc(String(f.andringar.fran_version))+': se fliken Förslaget.</p>':'')+pfoVantanHtml(f,d.vantan));
 h+=fr.map(pfoFragaHtml).join('');
 if(f.agarens_svar)h+='<div class="pfo-rad pfo-du"><div class="pfo-bubbla">Du: '+esc({godkann:'Godkänn',andra:'Ändra',nej:'Nej'}[f.agarens_svar]||f.agarens_svar)
  +(f.agarens_kommentar?' · '+esc(f.agarens_kommentar):'')+' <span class="dampad">· '+esc(tid(f.besvarad_at))+'</span></div></div>';
 h+=pfoBeslutHtml(f,fr.filter(q=>typeof q.svar!=='string').length);
 return h+'</section>';
}

// ---- höger: förhandsvisningen ----
function pfoSkillnadHtml(a){
 if(!a||!a.fran_version)return '';
 const rad=(tecken,klass,x)=>'<li class="'+klass+'"><span aria-hidden="true">'+tecken+'</span> '+esc(x.text)+' <span class="dampad">('+esc(x.falt)+')</span></li>';
 const till=pfoLista(a.lagt_till),bort=pfoLista(a.borttaget),andr=pfoLista(a.andrat);
 if(!till.length&&!bort.length&&!andr.length)return '<p class="dampad">Ingen skillnad mot version '+esc(String(a.fran_version))+'.</p>';
 return '<div class="pfo-skillnad"><h3>Ändrat sedan version '+esc(String(a.fran_version))+'</h3><ul>'
  +till.map(x=>rad('+','pfo-plus',x)).join('')+bort.map(x=>rad('−','pfo-minus',x)).join('')
  +andr.map(x=>'<li class="pfo-andrat"><span aria-hidden="true">~</span> '+esc(String(x))+' ändrat</li>').join('')+'</ul></div>';
}
const PFO_PM={andrat:'Åtgärdat',avvisat:'Avvisat',fraga_agaren:'Fråga till dig'};
// 540: vad som hände med panelens läsning, i en mening.
function pfoPanelUtfall(v,fynd){
 const n=k=>fynd.filter(x=>x.pm_utfall===k).length,lasta='Panelen läste version '+v.version;
 if(v.lage!=='klar')return pfoPanelLaser(v)?lasta+' och projektledaren har inte svarat än.':lasta+', men svaret har dröjt för länge.';
 if(v.utfall==='pm_svarade')return lasta+'. Projektledaren svarade: '+n('andrat')+(n('andrat')===1?' åtgärdat, ':' åtgärdade, ')+n('avvisat')+(n('avvisat')===1?' avvisat, ':' avvisade, ')+n('fraga_agaren')+(n('fraga_agaren')===1?' fråga till dig.':' frågor till dig.')+(v.orsak?' '+v.orsak:'');
 return ({inga_fynd:lasta+' och hittade inget som hindrar bygget.',pm_svarade_inte:'Projektledaren gav inget giltigt svar på panelens fynd, så förslaget är oförändrat.',
  besvarad:'Förslaget fick svar innan panelen och projektledaren var klara.'})[v.utfall]||'Panelen blev inte klar, så förslaget är oförändrat.';
}
function pfoPanelHtml(f,panel,vantan){
 if(!f||!panel||panel.saknas)return '';
 if(panel.fel||vantan?.fel)return '<h3>Förslagspanelen</h3><p class="dampad" role="alert">Panelens fynd kunde inte läsas. Läget är okänt, inte tomt.</p>';
 const v=pfoVantan(f,vantan),last=v?v.forslag_id:f.id,version=v?v.version:f.version;
 const fynd=pfoLista(panel.data).filter(x=>x&&x.forslag_id===last)
  .sort((a,b)=>(['stopp','viktig','rad'].indexOf(a.allvar)-['stopp','viktig','rad'].indexOf(b.allvar))||String(a.provider).localeCompare(String(b.provider))||(a.nr-b.nr));
 if(v&&v.lage==='panel'&&pfoPanelLaser(v))return '<h3>Förslagspanelen</h3><p class="dampad">Panelen läser version '+esc(String(version))+'.</p>';
 const utfall=v?'<p class="pfo-panel" data-pfo-panel-utfall>'+esc(pfoPanelUtfall(v,fynd))+'</p>':'';
 const skugga=!v&&fynd.some(x=>x.skugga!==false)?' Skuggläge: projektledaren och EM har inte sett fynden.':'';
 if(!fynd.length)return '<h3>Förslagspanelen</h3>'+(utfall||'<p class="dampad">Inga fynd från panelen för version '+esc(String(version))+' än.</p>');
 const n=k=>fynd.filter(x=>x.allvar===k).length,modeller=new Set(fynd.map(x=>x.provider)).size;
 const delar=[['stopp','stopp','stopp'],['viktig','viktigt','viktiga'],['rad','råd','råd']].filter(([k])=>n(k)).map(([k,en,fler])=>n(k)+' '+(n(k)===1?en:fler));
 return '<h3>Förslagspanelen</h3>'+utfall+'<p class="pfo-panel">'+esc(String(modeller))+(modeller===1?' modell':' modeller')+' gav '+esc(String(fynd.length))
  +' fynd för version '+esc(String(version))+': '+esc(delar.join(', '))+'.'+'<span class="dampad">'+esc(skugga)+'</span></p>'
  +'<details class="pfo-panel-detaljer"><summary>Detaljer</summary><ul>'+fynd.map(x=>{const [a,kl]=PFO_ALLVAR[x.allvar]||[x.allvar,''];
   return '<li><span class="pfo-allvar '+kl+'">'+esc(a)+'</span> '+esc(x.fraga)
    +(x.pm_utfall?'<br><b>'+esc(PFO_PM[x.pm_utfall]||x.pm_utfall)+':</b> '+esc(x.pm_skal||''):'')
    +'<br><span class="dampad">'+esc(PFO_TYP[x.typ]||x.typ)+' · avsnitt '+esc(x.avsnitt)
    +' · ”'+esc(x.citat)+'” · '+esc(x.provider)+'</span></li>';}).join('')+'</ul></details>';
}
// 485: antaganden och alternativ med källa, eller tydligt märkta som overifierade (pm har ingen webbsökning).
function pfoUnderlagHtml(f){
 const rad=x=>{const u=pfoHttps(x?.kalla);
  return '<li>'+esc(pfoText(x?.text??x))+(x?.skillnad?'<span class="dampad"> · skillnad: '+esc(x.skillnad)+'</span>':'')
   +(u?' <a href="'+esc(u)+'" target="_blank" rel="noopener noreferrer">källa</a>'+(x?.datum?'<span class="dampad"> '+esc(x.datum)+'</span>':'')
     :' <strong class="pfo-overifierad">overifierat</strong>')+'</li>';};
 const ant=pfoLista(f.antaganden),alt=pfoLista(f.alternativ);
 if(!ant.length&&!alt.length)return '';
 return (ant.length?'<h3>Antaganden</h3><ul class="pfo-underlag">'+ant.map(rad).join('')+'</ul>':'')
  +(alt.length?'<h3>Alternativ</h3><ul class="pfo-underlag">'+alt.map(rad).join('')+'</ul>':'')
  +(f.farskhet?'<p class="dampad">Färskhet: '+esc(f.farskhet)+'</p>':'');
}
function pfoForslagetHtml(f,panel,vantan){
 if(!f)return '<p class="tom">Inget förslag än.</p>';
 const kostnad=f.kostnad_sek!==null&&f.kostnad_sek!==undefined?kr(f.kostnad_sek):'–';
 return pfoSkillnadHtml(f.andringar)
  +'<h3>Vad</h3><p>'+esc(f.vad)+'</p><h3>För vem</h3><p>'+esc(f.for_vem)+'</p>'
  +'<h3>Funktioner</h3><ol>'+pfoLista(f.funktioner).map(x=>'<li>'+esc(pfoText(x))+'</li>').join('')+'</ol>'
  +'<h3>Ingår inte</h3>'+(pfoLista(f.ingar_inte).length?'<ul>'+pfoLista(f.ingar_inte).map(x=>'<li>'+esc(pfoText(x))+'</li>').join('')+'</ul>':'<p class="dampad">Inget angivet.</p>')
  +'<h3>Klart och lönsamt när</h3><ol class="pfo-krav">'+pfoLista(f.krav).map(k=>'<li>'+esc(k?.text||'')+'<span class="dampad"> · mäts: '+esc(k?.matt||'–')+'</span></li>').join('')+'</ol>'
  +pfoUnderlagHtml(f)
  +'<p class="dampad">Kostnad: '+esc(kostnad)+' · tid: '+esc(f.tid_dagar!==null&&f.tid_dagar!==undefined?f.tid_dagar+' dagar':'–')+'</p>'
  +pfoPanelHtml(f,panel,vantan);
}
// Finns produkten redan ska fliken visa den, inte säga att det saknas en mockup (Tobias 2026-12-22, Kommunradar).
function pfoMockupHtml(f,url,okand){
 const ytor=pfoLista(f?.ytor);
 if(!ytor.length)return '<p class="tom">Inga ytor eller mockups i förslaget än. Designern lägger en mockup per yta.</p>';
 return '<ul class="pfo-ytor">'+ytor.map(y=>{const u=pfoHttps(y?.mockup);
  return '<li><b>'+esc(y?.yta||'Yta')+'</b> '+(u?'<a href="'+esc(u)+'" target="_blank" rel="noopener noreferrer">Öppna mockupen →</a>':url&&/^\s*(hemsida|webbplats|startsida|sajt)/i.test(String(y?.yta||''))?'<a href="'+esc(url)+'" target="_blank" rel="noopener noreferrer">Finns redan: öppna sidan →</a>'
   :'<span class="dampad">'+(url?'Zeus har ingen mockup och ingen adress. Finns den redan, skriv adressen i samtalet.':okand?'ingen mockup i förslaget. Produktens adress kunde inte läsas, så sidan kan finnas ändå.':'ingen mockup än')+'</span>')+'</li>';}).join('')
  +'</ul><p class="dampad">Kommentera direkt i mockupen; ändringar ber du om i samtalet.</p>';
}
function pfoBeslutListaHtml(d){
 const fr=(d.fragor.data||[]).filter(q=>typeof q.svar==='string');
 const svar=(d.forslag.data||[]).filter(f=>f.agarens_svar);
 if(!fr.length&&!svar.length)return '<p class="tom">Inga sparade beslut i fasen än. Dina svar sparas här, så att Zeus inte frågar igen.</p>';
 return '<ul class="pfo-beslut">'+fr.map(q=>'<li><b>'+esc(q.amne)+'</b>: '+esc(q.svar)+' <span class="dampad">· '+esc(tid(q.svarad_at))+'</span></li>').join('')
  +svar.map(f=>'<li><b>Version '+esc(String(f.version))+'</b>: '+esc({godkann:'Godkänd',andra:'Ändring begärd',nej:'Nej'}[f.agarens_svar]||f.agarens_svar)
   +(f.agarens_kommentar?' · '+esc(f.agarens_kommentar):'')+' <span class="dampad">· '+esc(tid(f.besvarad_at))+'</span></li>').join('')+'</ul>';
}
function pfoTeamHtml(f){
 const t=pfoLista(f?.team);
 return '<p class="dampad">Zeus anropar teamet direkt eller via projektledaren och EM.</p>'
  +(t.length?'<ul class="pfo-team">'+t.map(r=>'<li><b>'+esc(PFO_ROLL[r?.roll]||r?.roll||'Roll')+'</b>: '+esc(r?.rad||'')+'</li>').join('')+'</ul>':'<p class="tom">Inga rader från teamet än.</p>');
}
function pfoForhandHtml(d){
 const f=d.forslag.data?.[0];
 const inre={forslaget:()=>pfoForslagetHtml(f,d.panel,d.vantan),mockup:()=>pfoMockupHtml(f,d.produktUrl,d.produktOkand),beslut:()=>pfoBeslutListaHtml(d),team:()=>pfoTeamHtml(f)}[pfoFlik]||(()=>pfoForslagetHtml(f,d.panel,d.vantan));
 return '<section class="kort pfo-forhand" aria-label="Förhandsvisning"><div class="pfo-flikar" role="tablist">'
  +PFO_FLIKAR.map(([id,namn])=>'<button type="button" role="tab" class="pfo-flik" data-pfo-flik="'+id+'" aria-selected="'+(pfoFlik===id)+'">'+esc(namn)+'</button>').join('')
  +'</div><div class="pfo-flikinnehall" role="tabpanel">'+inre()+'</div></section>';
}
function pfoStoppHtml(d){
 if(!d.stopp.data)return '<p class="dampad" role="alert">Det gick inte att läsa projektets förslagsstopp.</p>';
 const rader=d.stopp.data.filter(r=>r.project_id===d.pid&&r.kalla==='produktforslag'&&['oppen','pagar'].includes(r.status));
 if(!rader.length)return '';
 return '<section class="kort" role="status"><h2>Rapporterade förslagsstopp</h2>'
  +rader.map(r=>'<p>'+esc(r.rubrik)+' <span class="dampad">· Senast rapporterat '+esc(tid(r.senast_sedd_at))+'</span></p>').join('')
  +'<p>Zeus ansvarar för uppföljningen.</p></section>';
}
function pfoNotiserHtml(d){
 const n=d.notiser.data||[];
 if(d.notiser.fel)return '<p class="dampad" role="alert">Notiserna kunde inte läsas. Läget är okänt, inte tomt.</p>';
 if(!n.length)return '';
 return '<section class="kort pfo-notiser" aria-label="Notiser"><div class="rad"><h2><span aria-hidden="true">🔔</span> '+esc(String(n.length))+(n.length===1?' ny notis':' nya notiser')+'</h2>'
  +'<button type="button" class="knapp" data-pfo-last="alla"'+(pfoUpptagen?' disabled':'')+'>Markera lästa</button></div><ul>'
  +n.map(x=>'<li>'+esc(x.text)+' <span class="dampad">· '+esc(tid(x.skapad_at))+'</span></li>').join('')+'</ul></section>';
}
function pfoHtml(d){
 if(d.saknas)return '<div class="tom">Produktförslagsfasen är inte installerad än (migration 431). När den är i drift visas Zeus förslag, frågor och dina beslut här.</div>';
 for(const k of ['forslag','fragor'])if(d[k].fel)return '<div class="tom" role="alert">'+esc(d[k].fel)+'. Läget är okänt, inte tomt. Uppdatera och försök igen.</div>';
 const sparr=d.aktiv===false&&!d.forslag.data.length?'<p class="dampad" role="status">Produktförslagsfasen är av (inställningen produktforslag.aktiv). Zeus lägger inga förslag förrän den slås på.</p>':
  d.aktiv===null?'<p class="dampad" role="status">Spärrens läge (produktforslag.aktiv) är okänt.</p>':'';
 return sparr+pfoStoppHtml(d)+pfoNotiserHtml(d)+'<div class="pfo-yta">'+pfoSamtalHtml(d)+pfoForhandHtml(d)+'</div>';
}
function pfoAdress(){
 return typeof location==='undefined'?null:FORSLAG_HASH.exec(location.hash.slice(1));
}
async function vyProduktforslag(projekt){
 const vy=$('vy');
 if(!(typeof projekt==='string'&&PFO_UUID_RE.test(projekt))){vy.innerHTML='<div class="tom">Välj ett projekt under <a href="#projekt">Projekt</a>.</div>';return;}
 const gen=++pfoGen,d=await pfoLas(projekt);
 if(gen!==pfoGen||!pfoVisasFor(projekt))return;
 const adress=pfoAdress();
 if(adress?.[1]===projekt&&!d.forslag.fel&&!d.saknas&&d.forslag.data?.[0]?.id!==adress[2]){
  pfoData=null;
  vy.innerHTML='<p class="tom">Det här förslaget är inte längre aktuellt. <a href="#projekt/'+projekt+'/forslag">Visa aktuellt förslag</a>.</p>';
  return;
 }
 pfoData=d;
 pfoVisa(vy,d);
}
function pfoVisa(vy,d){
 vy.innerHTML=pfoHtml(d);
 for(const [id,text] of pfoUtkast){const t=typeof vy.querySelector==='function'?vy.querySelector('#'+id):null;if(t)t.value=text;}
}
// Visas Produktförslag för projektet fortfarande? Byter ägaren projekt eller vy medan ett anrop eller en läsning pågår
// ritas inte det gamla projektets förslag (samma mönster som styrVisasFor i 52c och blVisas i 59f).
const pfoVisasFor=pid=>(!aktuellRutt||aktuellRutt.id==='projekt/forslag')&&(!valtProjekt||valtProjekt===pid);
const pfoRita=()=>{if(pfoData&&pfoVisasFor(pfoData.pid))pfoVisa($('vy'),pfoData);};

// ---- ägarens svar ----
async function pfoRpc(namn,args,argsSchema,svarSchema){
 if(!schemaCheck(argsSchema,args))return {fel:'Svaret följer inte kontraktet och skickades inte.'};
 const {data,error}=await sb.rpc(namn,args);
 if(error)return {fel:String(error.message||'Databasen nekade svaret.').replace(/^zeus_spärr:\s*/,'')};
 if(svarSchema&&!schemaCheck(svarSchema,data))return {fel:'Svaret sparades kanske, men databasens kvitto följer inte kontraktet. Uppdatera och kontrollera.'};
 return {data};
}
async function pfoSkicka(form,knapp){
 if(pfoUpptagen||!pfoData||!pfoVisasFor(pfoData.pid))return;
 const typ=form.dataset.pfoForm,pid=pfoData.pid,ruta=form.querySelector('textarea'),text=String(ruta?.value||'').trim();
 let anrop;
 if(typ==='fraga'){
  const id=form.dataset.pfoFraga;
  if(!PFO_UUID_RE.test(id||'')||!(pfoData.fragor.data||[]).some(q=>q.id===id&&typeof q.svar!=='string'))return;
  if(!text){pfoSattMeddelande(pid,'Skriv ett svar först.');pfoRita();return;}
  anrop=async()=>{const res=await pfoRpc('zeus_produktforslag_fraga_svara',{p_fraga:id,p_svar:text.slice(0,1000)},PFO_V3.fragaArgs,PFO_V3.fragaSvar);
   return [res,res.fel||'Svaret är sparat'+(res.data?.avsikt_id?' och blev projektets avsikt.':'.')];};
 }else if(typ==='beslut'){
  const adress=pfoAdress();
  if(adress&&(adress[1]!==pid||adress[2]!==form.dataset.pfoForslag))return;
  const id=form.dataset.pfoForslag,svar=knapp?.dataset?.pfoSvar,f=pfoData.forslag.data?.[0];
  if(!f||f.id!==id||String(f.version)!==form.dataset.pfoVersion||f.status!=='forslag'||!['godkann','andra','nej'].includes(svar))return;
  const hinder=svar==='godkann'?pfoGodkannHinder(f,(pfoData.fragor.data||[]).filter(q=>typeof q.svar!=='string').length):'';
  if(hinder){pfoSattMeddelande(pid,hinder);pfoRita();return;}
  if(svar==='andra'&&text.length<3){pfoSattMeddelande(pid,'Skriv vad som ska ändras (minst 3 tecken).');pfoRita();return;}
  const fraga={godkann:'Godkänna produktförslag version '+f.version+'?',andra:'Be Zeus ändra förslaget?',nej:'Säga nej till produktförslag version '+f.version+'?'}[svar];
  if(!confirm(fraga))return;
  anrop=async()=>{const res=await pfoRpc('zeus_produktforslag_svara',{p_forslag:id,p_svar:svar,p_kommentar:text?text.slice(0,1000):null},PFO_V3.svaraArgs,PFO_V3.svaraSvar);
   return [res,res.fel||({godkand:'Förslaget är godkänt.',andring:'Zeus har fått din ändring.',avslagen:'Du sa nej till förslaget.'}[res.data.status])];};
 }else return;
 pfoUpptagen=true;pfoRita();
 try{
  const [res,text2]=await anrop();
  pfoSattMeddelande(pid,text2);
  if(!res.fel&&ruta?.id)pfoUtkast.delete(ruta.id);
 }catch{pfoSattMeddelande(pid,'Svaret kunde inte skickas. Försök igen.');}
 finally{pfoUpptagen=false;}
 if(pfoVisasFor(pid))await vyProduktforslag(pid);else pfoRita();
}
// Markerar bara de notiser som visas i det här projektet, en i taget (null skulle markera alla projekts notiser).
async function pfoLast(){
 if(pfoUpptagen||!pfoData||!pfoVisasFor(pfoData.pid))return;
 const pid=pfoData.pid,ids=(pfoData.notiser.data||[]).map(n=>n.id).filter(id=>PFO_UUID_RE.test(id||''));
 if(!ids.length)return;
 pfoUpptagen=true;pfoRita();
 try{
  for(const id of ids){const res=await pfoRpc('zeus_agarnotis_last',{p_notis:id},PFO_V3.lastArgs,null);if(res.fel){pfoSattMeddelande(pid,res.fel);break;}}
 }finally{pfoUpptagen=false;}
 if(pfoVisasFor(pid))await vyProduktforslag(pid);else pfoRita();
}
let pfoKnapp=null;
document.addEventListener('click',e=>{
 const b=e.target?.closest?.('[data-pfo-svar]');pfoKnapp=b||null;
 const fl=e.target?.closest?.('[data-pfo-flik]');
 if(fl){pfoFlik=PFO_FLIKAR.some(([id])=>id===fl.dataset.pfoFlik)?fl.dataset.pfoFlik:'forslaget';pfoRita();return;}
 const l=e.target?.closest?.('[data-pfo-last]');if(l&&!l.disabled)pfoLast();
});
document.addEventListener('input',e=>{
 const t=e.target;if(!t||typeof t.id!=='string'||!/^pfo(Svar|Kommentar)-[0-9a-f-]{36}$/.test(t.id))return;
 if(t.value)pfoUtkast.set(t.id,t.value);else pfoUtkast.delete(t.id);
});
document.addEventListener('submit',e=>{
 const f=e.target?.closest?.('[data-pfo-form]');if(!f)return;
 e.preventDefault();
 if(!aktuellRutt||aktuellRutt.id!=='projekt/forslag')return;
 pfoSkicka(f,e.submitter||pfoKnapp);
});
