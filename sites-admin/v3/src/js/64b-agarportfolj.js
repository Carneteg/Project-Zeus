// Ägarens sammanställning på den befintliga sidan Alla projekt.
// null betyder att underlaget inte avgör mandatet.
function apAgarklass(rad,cockpit=new Map(),nu=Date.now()){
 if(rad?.status!=='vantar'||rad.beslutsklass==='teknisk')return false;
 if(!['affar','agaratgard'].includes(rad.beslutsklass))return null;
 if(!String(rad.bunt||'').startsWith('cockpit272:'))return true;
 const m=/^cockpit272:([1-9][0-9]*):([0-9a-f]{40})$/.exec(rad.bunt);
 const c=m&&cockpit.get('pr:'+m[1]);
 if(!c||c.pr!==Number(m[1])||c.head!==m[2]||c.kallor!==true)return null;
 const alder=nu-Date.parse(c.tid);
 if(!Number.isFinite(alder)||alder<0||alder>VANTAR_SYNK_MAX_MS)return null;
 if(['mergad','stangd'].includes(c.lage))return false;
 return c.lage==='oppen'&&typeof c.krav==='boolean'?c.krav:null;
}
function apAgarbeslut(rad,cockpit,nu){
 return apAgarklass(rad,cockpit,nu)===true;
}

async function apLasCockpit(rader){
 const pr=[...new Set(rader.filter(r=>String(r.bunt||'').startsWith('cockpit272:'))
  .map(r=>r.pr_nummer).filter(n=>Number.isSafeInteger(n)&&n>0))];
 if(!pr.length)return new Map();
 const q=await vantarLasTabell('Mergeunderlag',()=>sb.from('zeus_arende')
  .select('signatur,pr:underlag->pr,head:underlag->>head_sha,kallor:underlag->kallor_ok,krav:underlag->agare_kravs,lage:underlag->>pr_lage,tid:underlag->>kontrollerad_at')
  .eq('kalla','cockpit_arbetslage').in('signatur',pr.map(n=>'pr:'+n)).limit(VANTAR_MAX+1),
  r=>typeof r.signatur==='string');
 return new Map((q.data||[]).map(r=>[r.signatur,r]));
}

async function apLasBeslut(pid=null){
 if(pid!==null&&!vantarUUID(pid))return {rader:[],oklassade:[],ko:[],fel:true};
 const avgransa=q=>pid===null?q:q.eq('project_id',pid);
 const [ko,detaljer]=await Promise.all([
  vantarLasTabell('Beslutskön',()=>avgransa(sb.from('zeus_beslutsko').select('*'))
   .order('skapad_at',{ascending:false}).limit(VANTAR_MAX+1),r=>schemaCheck(V3_SCHEMAS.beslutsko,r)),
  vantarLasTabell('Ägarbesluten',()=>avgransa(sb.from('zeus_agarbeslut').select('id,project_id,status,beslutsklass,bunt,pr_nummer'))
   .eq('status','vantar').limit(VANTAR_MAX+1),r=>vantarUUID(r.id)&&r.status==='vantar'
    &&(r.beslutsklass==null||['affar','agaratgard','teknisk'].includes(r.beslutsklass)))
 ]);
 const klass=new Map((detaljer.data||[]).map(r=>[r.id,r]));
 const cockpit=await apLasCockpit(detaljer.data||[]);
 const rader=[],oklassade=[];
 for(const r of ko.data||[]){
  // Projektsidan läser och räknar förslaget själv (prOvLasForslag, 63c); här skulle det räknas två gånger.
  if(pid!==null&&r.kalla==='produktforslag')continue;
  if(r.kalla==='agarbeslut'){
   const a=klass.get(r.id);
   const krav=a&&a.project_id===r.project_id?apAgarklass(a,cockpit):null;
   if(krav===null){oklassade.push(r);continue;}
   if(!krav)continue;
  }
  rader.push(r);
 }
 return {rader:sorteraKo(rader),oklassade,ko:ko.data||[],fel:!!ko.fel||!!detaljer.fel};
}

function apAntal(kanda,ofullstandig){
 if(ofullstandig)return kanda?'Minst '+kanda:'Okänt';
 return String(kanda);
}

function apBeslutsantal(beslut,pid){
 const iProjekt=r=>r.project_id===pid;
 if(!beslut||beslut.fel||beslut.oklassade.some(iProjekt))return null;
 return beslut.rader.filter(iProjekt).length;
}

function apKalltid(varden){
 let senaste=null;
 for(const v of varden){
  const ms=typeof v==='string'?Date.parse(v):NaN;
  if(Number.isFinite(ms)&&(senaste===null||ms>senaste))senaste=ms;
 }
 return senaste===null?null:new Date(senaste).toISOString();
}

function apPortfoljHtml(projekt,lage,kvitton,beslut,intakt,lastAt){
 const lista=projekt||[];
 const namn=new Map(lista.map(p=>[p.id,p.name]));
 const lagen=lista.map(p=>lageRad(p.id,lage));
 const okantLage=!projekt||lagen.some(r=>!lageKant(r));
 const arbete=lagen.filter(r=>lageKant(r)&&r.lage==='zeus_arbetar');
 const hinder=lagen.filter(r=>lageKant(r)&&r.lage==='blockerad');
 const kvittoRader=lista.map(p=>kvitton.get(p.id));
 const belagda=kvittoRader.filter(v=>v&&!v.fel&&v.rad).map(v=>v.rad)
  .sort((a,b)=>Date.parse(b.klar_at)-Date.parse(a.klar_at));
 const okantKvitto=!projekt||kvittoRader.some(v=>!v||v.fel);
 const intakter=intakt?.data;
 const poster=Object.entries(intakter?.summa||{}).filter(([pid])=>namn.has(pid));
 const belopp=projekt&&intakter?poster.reduce((summa,[,v])=>summa+v,0):null;
 const ekonomi=belopp===null||intakter.partiell?'Okänt':kr(belopp);
 const harIntakt=poster.length>0&&belopp!==null&&!intakter.partiell;
 const antal=apAntal(beslut.rader.length,beslut.fel||beslut.oklassade.length>0);
 const projectLink=(pid,etikett)=>'<a href="#projektsida/'+esc(pid)+'">'+esc(etikett)+'</a>';
 const senaste=apKalltid([...lista.map(p=>p.updated_at),...lagen.map(r=>r?.sedan),
  ...belagda.map(r=>r.klar_at),...beslut.rader.map(r=>r.skapad_at)]);
 const panel=(rubrik,inne)=>'<section class="kort"><h3>'+rubrik+'</h3>'+inne+'</section>';
 const beslutsrad=r=>{
  const url=r.kalla==='agarbeslut'&&vantarUUID(r.project_id)&&namn.has(r.project_id)
    ?'#projektsida/'+r.project_id+'/beslut/'+r.id:vantarKoAtgard(r,null).lankar[0]?.url;
  return '<li><a href="'+esc(url||'#beslut')+'">'+esc(r.rubrik)+'</a></li>';
 };
 const aktiva=arbete.slice(0,3).map(r=>'<li>'+projectLink(r.project_id,namn.get(r.project_id))+
  ' · '+esc(r.nasta_steg||'Nästa resultat okänt')+'</li>').join('');
 const ekonomitext='<dl>'+prLageRad('Verifierad intäkt i projekten',ekonomi)
  +prLageRad('Kundupplevelse','Okänt · mätning av kundupplevelsen saknas i portföljunderlaget.')
  +prLageRad('Projekt med registrerat hinder',apAntal(hinder.length,okantLage))
  +prLageRad('Projekt i byggstationen',apAntal(lagen.filter(r=>lageKant(r)&&r.station==='bygg').length,okantLage))+'</dl>';
 const nytta=harIntakt?'Verifierad intäkt i portföljen: '+ekonomi+'.':'Affärsnyttan är okänd.';
 return '<section data-agarportfolj aria-label="Ägarens överblick"><h2>Ägarens överblick</h2>'
  +'<p class="dampad">Senast hämtat <time datetime="'+esc(lastAt)+'">'+esc(tid(lastAt))+'</time>'
  +' · Senaste kända källhändelse '+(senaste?'<time datetime="'+esc(senaste)+'">'+esc(tid(senaste))+'</time>':'okänd')+'</p>'
  +'<div class="pr-alla-rutnat">'
  +panel('Vad behöver jag besluta?','<p><strong>'+esc(antal)+'</strong> ägarbeslut i kön</p>'
   +(beslut.rader.length?'<ul>'+beslut.rader.slice(0,3).map(beslutsrad).join('')+'</ul>':'')
   +(beslut.fel||beslut.oklassade.length?'<p class="dampad">Underlag saknas för att avgöra hela kön.</p>':'')
   +(beslut.rader.length>3?'<a href="#vantar">Visa hela kön</a>':''))
  +panel('Vad arbetar Zeus med?','<p><strong>'+esc(apAntal(arbete.length,okantLage))+'</strong> projekt med pågående arbete</p>'
   +(aktiva?'<ul>'+aktiva+'</ul>':''))
  +panel('Vad har Zeus levererat?','<p><strong>'+esc(apAntal(belagda.length,okantKvitto))+'</strong> projekt med verifierad leverans</p>'
   +(belagda.length?'<p>'+projectLink(belagda[0].project_id,namn.get(belagda[0].project_id))+' · '+esc(prVerifieratText({rad:belagda[0]}))+'</p>':'')
   +'<p>'+esc(nytta)+'</p>')
  +panel('Hur går verksamheten?',ekonomitext)+'</div></section>';
}
