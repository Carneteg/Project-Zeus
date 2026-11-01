// ---------- v3: Projekt → cellens Styrning: steg, fasgrind, initiativ och milstolpar (195) ----------
// ritaStyrFasgrind(projekt) fyller <section id="styrFasgrind"> i Styrning. Varje källa läses för sig och
// prövas mot sitt kontrakt; en källa som inte kan läsas visas som okänd, aldrig som tom eller OK. Finns
// vyerna inte i databasen än visas "okänt – migration 195 är inte i drift". Steget höjs aldrig härifrån
// utan ägarens ja: "Begär steg upp" lägger en fråga i beslutskön och visas bara när grinden är grön;
// "Höj steget" visas först när frågan är besvarad ja. Varje skrivning gäller en rad som visas, prövas mot
// args-kontraktet, kräver confirm() och räknas klar först när svaret följer response-kontraktet. Ett
// obekräftat svar låser alla skrivningar i cellen tills ägaren har läst om och kontrollerat läget.
const FAS_V3={
 cell:@contract("views/zeus_cell_styrning.row.schema.json"),
 grind:@contract("views/zeus_fasgrind_status.row.schema.json"),
 milstolpar:@contract("views/zeus_milstolpar_status.row.schema.json"),
 initiativ:@contract("views/zeus_initiativ.row.schema.json"),
 bevis:@contract("views/zeus_efterfragebevis.row.schema.json"),
 begarArgs:@contract("rpc/zeus_steg_begar.args.schema.json"),
 begarSvar:@contract("rpc/zeus_steg_begar.response.schema.json"),
 verkstallArgs:@contract("rpc/zeus_steg_verkstall.args.schema.json"),
 verkstallSvar:@contract("rpc/zeus_steg_verkstall.response.schema.json"),
 initiativArgs:@contract("rpc/zeus_initiativ_skapa.args.schema.json"),
 initiativSvar:@contract("rpc/zeus_initiativ_skapa.response.schema.json"),
 milstolpeArgs:@contract("rpc/zeus_milstolpe_skapa.args.schema.json"),
 milstolpeSvar:@contract("rpc/zeus_milstolpe_skapa.response.schema.json"),
 markeraArgs:@contract("rpc/zeus_milstolpe_markera.args.schema.json"),
 markeraSvar:@contract("rpc/zeus_milstolpe_markera.response.schema.json"),
 bevisArgs:@contract("rpc/zeus_efterfragebevis_lagg_till.args.schema.json"),
 bevisSvar:@contract("rpc/zeus_efterfragebevis_lagg_till.response.schema.json"),
 kravArgs:@contract("rpc/zeus_fasgrind_krav_lagg_till.args.schema.json"),
 kravSvar:@contract("rpc/zeus_fasgrind_krav_lagg_till.response.schema.json"),
 uppfyllArgs:@contract("rpc/zeus_fasgrind_krav_uppfyll.args.schema.json"),
 uppfyllSvar:@contract("rpc/zeus_fasgrind_krav_uppfyll.response.schema.json")
};
const FAS_STEGEN=['Idé','Validering','Bygge','Lansering','Intäkt','Skala'];
const FAS_EJ_DRIFT='Okänt – migration 195 är inte i drift';
const FAS_BESLUT={vantar:'Väntar på ditt svar i beslutskön',ja:'Du har sagt ja',nej:'Du sa nej',verkstalld:'Steget är höjt',misslyckad:'Höjningen misslyckades',inaktuell:'Beslutet gäller inte längre'};
const FAS_MILSTOLPE={oppen:['Öppen',''],nadd:['Nådd','projekt'],utlost:['Kill-kriteriet utlöst','fel'],stoppad:['Stoppad','']};
const FAS_BEVISTYP={betalningar:'Betalningar',registreringar:'Registreringar',svar:'Svar från målgruppen'};
const FAS_OBEKRAFTAT='Svaret kunde inte bekräftas. Åtgärden kan ha genomförts. Läs om och kontrollera läget innan du försöker igen; inget skickas om automatiskt.';
let fasData=null,fasProjektId=null,fasUpptagen=false,fasMeddelande='';
const fasOsaker=new Set();
// Vyn eller funktionen finns inte i databasen (PostgREST: okänd relation eller funktion).
function fasSaknas(e){const k=String(e?.code||''),m=String(e?.message||'');return k==='42P01'||k==='42883'||k==='PGRST205'||k==='PGRST202'||/does not exist|schema cache/i.test(m);}
async function fasLasVy(namn,schema,id,bygg=q=>q){
 const {data,error}=await bygg(sb.from(namn).select('*').eq('project_id',id));
 if(error)throw new Error(fasSaknas(error)?FAS_EJ_DRIFT:'Okänt – '+namn+' kunde inte läsas');
 if(!Array.isArray(data)||data.some(r=>!schemaCheck(schema,r)||r.project_id!==id))throw new Error('Okänt – '+namn+' följer inte kontraktet');
 return data;
}
async function fasLas(id){
 const [cell,grind,milstolpar,initiativ,bevis]=await Promise.all([
  las(()=>fasLasVy('zeus_cell_styrning',FAS_V3.cell,id)),
  las(()=>fasLasVy('zeus_fasgrind_status',FAS_V3.grind,id,q=>q.order('till_steg'))),
  las(()=>fasLasVy('zeus_milstolpar_status',FAS_V3.milstolpar,id,q=>q.order('skapad_at'))),
  las(()=>fasLasVy('zeus_initiativ',FAS_V3.initiativ,id,q=>q.order('skapad_at'))),
  las(()=>fasLasVy('zeus_efterfragebevis',FAS_V3.bevis,id,q=>q.order('created_at',{ascending:false}).limit(100)))
 ]);
 if(cell.data&&cell.data.length>1)return {cell:{fel:'Okänt – cellen har mer än en rad'},grind,milstolpar,initiativ,bevis};
 return {cell,grind,milstolpar,initiativ,bevis};
}
const fasNastaKrav=d=>(d.grind.data||[]).filter(r=>r.nasta);
const fasOppenBegaran=c=>c&&(c.begaran_status==='vantar'||c.begaran_status==='ja');
// Knappen visas bara när databasen säger grönt OCH varje obligatoriskt krav för nästa steg är uppfyllt här.
function fasKanBegara(d){
 const c=d.cell.data?.[0];
 if(!c||d.grind.fel||!c.grind_gron||c.status!=='aktiv'||c.steg===null||c.steg>=5||fasOppenBegaran(c)||c.kill_utlosta.length)return false;
 const krav=fasNastaKrav(d).filter(r=>r.obligatorisk);
 return krav.length>0&&krav.length===c.krav_antal&&krav.every(r=>r.uppfylld&&r.till_steg===c.steg+1);
}
const fasKanSkriva=()=>!!fasData&&!fasUpptagen&&!fasOsaker.has(fasProjektId);
const fasDis=()=>fasKanSkriva()?'':' disabled';
function fasKalla(t){const u=safeUrl(t);return u?'<a href="'+esc(u)+'" rel="noopener noreferrer" target="_blank">'+esc(t)+'</a>':esc(t||'');}
function fasStegrad(c){
 const i=c.steg===null?-1:c.steg;
 return '<span class="pf-fas" aria-hidden="true">'+FAS_STEGEN.map((f,n)=>'<i class="'+(i<0?'':n<i?'klar':n===i?'nu':'')+'" title="'+esc(f)+'"></i>').join('')+'</span>';
}
function fasHuvudHtml(c){
 return '<div class="rad fas-huvud">'+fasStegrad(c)+'<b>'+(c.steg===null?'Inget steg':'Steg '+esc(c.steg))+' · '+esc(c.fas)+'</b>'
  +(c.status!=='aktiv'?'<span class="chip hog">Projektet är '+esc(c.status)+'</span>':'')
  +(c.nasta_steg!==null&&c.nasta_steg!==undefined?'<span class="dampad">Nästa: steg '+esc(c.nasta_steg)+' · '+esc(c.nasta_fas||'')+'</span>':'')+'</div>'
  +(c.kill_utlosta.length?'<div class="fas-kill" role="alert"><b>Utlösta kill-kriterier ('+c.kill_utlosta.length+')</b><ul>'+c.kill_utlosta.map(k=>'<li>'+esc(k)+'</li>').join('')+'</ul><p class="dampad">Grinden är stängd tills kill-kriteriet är hanterat: stoppa milstolpen eller pausa projektet.</p></div>':'');
}
function fasGrindHtml(d,c){
 if(d.grind.fel)return '<h3>Grinden</h3><p class="tom" role="alert">'+esc(d.grind.fel)+'. Grindens läge visas inte som grönt.</p>';
 if(c.steg===null)return '<h3>Grinden</h3><p class="dampad">Projektet har inget steg i läget '+esc(c.fas)+'; grinden prövas när det är aktivt igen.</p>';
 if(c.steg>=5)return '<h3>Grinden</h3><p class="dampad">Projektet står på sista steget.</p>';
 const krav=fasNastaKrav(d);
 const rad=r=>'<tr><td>'+(r.uppfylld?'<span class="chip projekt">✓ Uppfyllt</span>':'<span class="chip fel">✕ Saknas</span>')+(r.obligatorisk?'':' <span class="dampad">valfritt</span>')+'</td>'
  +'<td>'+esc(r.rubrik)+(r.typ==='manuellt'&&!r.uppfylld?fasUppfyllHtml(r):'')+'</td><td>'+esc(r.bevis||'–')+'</td><td class="dampad fas-kalla">'+fasKalla(r.kalla)+(r.uppfylld_at?' · '+esc(tid(r.uppfylld_at)):'')+'</td></tr>';
 return '<h3>Grinden till steg '+esc(c.nasta_steg)+' · '+esc(c.krav_uppfyllda)+' av '+esc(c.krav_antal)+' krav uppfyllda</h3>'
  +(krav.length?'<div class="tabell-rull" tabindex="0" role="region" aria-label="Grindens krav"><table class="tabell"><thead><tr><th>Läge</th><th>Krav</th><th>Bevis</th><th>Källa</th></tr></thead><tbody>'+krav.map(rad).join('')+'</tbody></table></div>'
   :'<p class="tom" role="alert">Grinden har inga krav för nästa steg. Utan krav kan steget inte begäras.</p>');
}
function fasUppfyllHtml(r){
 return '<details class="fas-details"><summary>Lägg in bevis</summary><form class="formular" data-fas-form="uppfyll" data-krav="'+esc(r.krav_id)+'">'
  +'<label>Källa (länk eller var beviset finns)<input name="kalla" maxlength="500" required></label><label>Beskrivning<textarea name="text" maxlength="1000"></textarea></label>'
  +'<div class="rad"><button type="submit"'+fasDis()+'>Spara beviset</button></div></form></details>';
}
function fasBegaranHtml(d,c){
 let h='';
 if(c.begaran_id){
  const st=c.begaran_status;
  h+='<div class="rad fas-begaran"><span class="chip '+(st==='ja'||st==='verkstalld'?'projekt':st==='vantar'?'hog':st==='nej'?'':'fel')+'">'+esc(FAS_BESLUT[st]||'Okänt läge')+'</span>'
   +'<span class="dampad">Begäran om steg '+esc(c.begaran_till_steg)+(c.begaran_skapad_at?' · '+esc(tid(c.begaran_skapad_at)):'')+(c.beslut_besvarad_at?' · besvarad '+esc(tid(c.beslut_besvarad_at)):'')+'</span>'
   +(st==='vantar'?'<a href="#beslut">Öppna beslutskön</a>':'')+'</div>';
  if(st==='ja')h+='<div class="rad"><button type="button" class="primar" data-fas-atgard="verkstall" data-begaran="'+esc(c.begaran_id)+'"'+fasDis()+'>Höj steget till '+esc(c.begaran_till_steg)+'</button><span class="dampad">Grinden prövas igen innan steget höjs.</span></div>';
 }
 if(fasKanBegara(d))h+='<div class="rad"><button type="button" class="primar" data-fas-atgard="begar" data-projekt="'+esc(c.project_id)+'"'+fasDis()+'>Begär steg upp</button><span class="dampad">Lägger en fråga i beslutskön. Steget höjs först efter ditt ja.</span></div>';
 else if(!fasOppenBegaran(c)&&c.steg!==null&&c.steg<5)h+='<p class="dampad">Begär steg upp visas när alla obligatoriska krav är uppfyllda'+(c.kill_utlosta.length?' och inga kill-kriterier är utlösta':'')+'.</p>';
 return h;
}
function fasMilstolparHtml(d,c){
 if(d.initiativ.fel||d.milstolpar.fel)return '<h3>Initiativ och milstolpar</h3><p class="tom" role="alert">'+esc(d.initiativ.fel||d.milstolpar.fel)+'. Inget visas som tomt.</p>';
 const ms=d.milstolpar.data,ini=d.initiativ.data;
 const mrad=m=>{const [t,k]=FAS_MILSTOLPE[m.status]||['Okänt','fel'];
  return '<li><div class="rad"><b>'+esc(m.titel)+'</b><span class="chip '+k+'">'+esc(t)+'</span>'+(m.till_steg?'<span class="chip projekt">Krävs för steg '+esc(m.till_steg)+'</span>':'')
   +(m.kill_utlost?'<span class="chip fel">Kill: '+esc(m.kill_orsak||'utlöst')+'</span>':'')+'</div>'
   +'<p><span class="dampad">Mål:</span> '+esc(m.mal)+'</p><p><span class="dampad">Kill-kriterium:</span> '+esc(m.kill_kriterium)+(m.kill_senast?' <span class="dampad">· sista datum '+esc(m.kill_senast)+'</span>':'')+'</p>'
   +(m.bevis_kalla?'<p class="dampad fas-kalla">Bevis: '+esc(m.bevis_text||'')+' · '+fasKalla(m.bevis_kalla)+'</p>':'')
   +(m.status!=='stoppad'?'<details class="fas-details"><summary>Markera milstolpen</summary><form class="formular" data-fas-form="markera" data-milstolpe="'+esc(m.milstolpe_id)+'">'
     +'<label>Läge<select name="status">'+(m.status!=='nadd'?'<option value="nadd">Nådd</option>':'')+(m.status!=='utlost'?'<option value="utlost">Kill-kriteriet utlöst</option>':'')+'<option value="stoppad">Stoppa milstolpen</option></select></label>'
     +'<label>Källa (krävs för nådd och utlöst)<input name="kalla" maxlength="500"></label><label>Beskrivning<textarea name="text" maxlength="1000"></textarea></label>'
     +'<div class="rad"><button type="submit"'+fasDis()+'>Spara</button></div></form></details>':'')+'</li>';};
 let h='<h3>Initiativ och milstolpar</h3>';
 h+=ini.length?ini.map(i=>'<div class="fas-initiativ"><div class="rad"><b>'+esc(i.titel)+'</b><span class="chip'+(i.status==='aktivt'?' projekt':'')+'">'+esc(i.status)+'</span></div>'
   +(i.hypotes?'<p class="dampad">'+esc(i.hypotes)+'</p>':'')
   +'<ul class="utv-lista">'+(ms.filter(m=>m.initiativ_id===i.id).map(mrad).join('')||'<li class="dampad">Inga milstolpar än.</li>')+'</ul></div>').join('')
  :'<p class="dampad">Inga initiativ än. Steg 1 kräver ett aktivt initiativ med en milstolpe.</p>';
 const aktiva=ini.filter(i=>i.status==='aktivt');
 h+='<details class="fas-details"><summary>Nytt initiativ</summary><form class="formular" data-fas-form="initiativ">'
  +'<label>Rubrik<input name="titel" maxlength="200" required></label><label>Hypotes<textarea name="hypotes" maxlength="2000"></textarea></label>'
  +'<div class="rad"><button type="submit"'+fasDis()+'>Lägg till initiativet</button></div></form></details>';
 h+='<details class="fas-details"><summary>Ny milstolpe</summary>'+(aktiva.length?'<form class="formular" data-fas-form="milstolpe">'
  +'<label>Initiativ<select name="initiativ">'+aktiva.map(i=>'<option value="'+esc(i.id)+'">'+esc(i.titel)+'</option>').join('')+'</select></label>'
  +'<label>Rubrik<input name="titel" maxlength="200" required></label><label>Mål (vad som ska vara sant)<textarea name="mal" maxlength="500" required></textarea></label>'
  +'<label>Kill-kriterium (när initiativet ska stoppas)<textarea name="kill" maxlength="500" required></textarea></label>'
  +'<label>Sista datum (valfritt)<input name="senast" type="date"></label>'
  +'<label>Krävs för steg (valfritt)<select name="steg"><option value="">Inget steg</option>'+[1,2,3,4,5].map(n=>'<option value="'+n+'">Steg '+n+' · '+FAS_STEGEN[n]+'</option>').join('')+'</select></label>'
  +'<div class="rad"><button type="submit"'+fasDis()+'>Lägg till milstolpen</button></div></form>':'<p class="dampad">Lägg till ett aktivt initiativ först.</p>')+'</details>';
 return h;
}
function fasBevisHtml(d,c){
 if(d.bevis.fel)return '<h3>Efterfrågebevis</h3><p class="tom" role="alert">'+esc(d.bevis.fel)+'. Inget visas som tomt.</p>';
 const b=d.bevis.data;
 let h='<h3>Efterfrågebevis · '+b.length+'</h3>';
 h+=b.length?'<div class="tabell-rull" tabindex="0" role="region" aria-label="Efterfrågebevis"><table class="tabell"><thead><tr><th>Typ</th><th>Antal</th><th>Källa</th><th>Inlagt</th></tr></thead><tbody>'
   +b.map(x=>'<tr><td>'+esc(FAS_BEVISTYP[x.typ]||x.typ)+(x.beskrivning?'<br><span class="dampad">'+esc(x.beskrivning)+'</span>':'')+'</td><td class="num">'+esc(x.antal)+'</td><td class="fas-kalla">'+fasKalla(x.kalla)+'</td><td class="dampad">'+esc(x.aktor)+' · '+esc(tid(x.created_at))+'</td></tr>').join('')+'</tbody></table></div>'
  :'<p class="dampad">Inga efterfrågebevis inlagda.</p>';
 h+='<details class="fas-details"><summary>Nytt efterfrågebevis</summary><form class="formular" data-fas-form="bevis">'
  +'<label>Typ<select name="typ">'+Object.entries(FAS_BEVISTYP).map(([k,t])=>'<option value="'+k+'">'+t+'</option>').join('')+'</select></label>'
  +'<label>Antal<input name="antal" type="number" min="1" max="100000" step="1" required></label>'
  +'<label>Källa (länk, Stripe-id eller var svaren finns)<input name="kalla" maxlength="500" required></label><label>Beskrivning<textarea name="beskrivning" maxlength="1000"></textarea></label>'
  +'<div class="rad"><button type="submit"'+fasDis()+'>Lägg in beviset</button></div></form></details>';
 h+='<details class="fas-details"><summary>Nytt krav i grinden</summary><form class="formular" data-fas-form="krav">'
  +'<label>Gäller steg<select name="steg">'+[1,2,3,4,5].map(n=>'<option value="'+n+'"'+(n===c.nasta_steg?' selected':'')+'>Steg '+n+' · '+FAS_STEGEN[n]+'</option>').join('')+'</select></label>'
  +'<label>Krav<input name="rubrik" maxlength="200" required></label><label class="rad"><input name="obligatorisk" type="checkbox" checked> Obligatoriskt</label>'
  +'<div class="rad"><button type="submit"'+fasDis()+'>Lägg till kravet</button></div></form></details>';
 return h;
}
function fasRita(){
 const el=document.getElementById('styrFasgrind');if(!el||!fasData)return;
 const d=fasData,c=d.cell.data?.[0];
 let h='<h2>Steg och fasgrind</h2>';
 if(d.cell.fel)h+='<p class="tom" role="alert">'+esc(d.cell.fel)+'. Steget och grinden är okända, inte gröna.</p>';
 else if(!c)h+='<p class="tom" role="alert">Okänt – projektet finns inte i styrningen (avvecklat eller okänt id).</p>';
 else h+=fasHuvudHtml(c)+fasGrindHtml(d,c)+fasBegaranHtml(d,c)+fasMilstolparHtml(d,c)+fasBevisHtml(d,c);
 const osaker=fasOsaker.has(fasProjektId);
 h+='<p role="status" aria-live="polite" class="'+(osaker?'fas-fel':'dampad')+'" id="fasStatus">'+esc(osaker?FAS_OBEKRAFTAT:fasMeddelande)+'</p>'
  +(osaker?'<div class="rad"><button type="button" data-fas-atgard="kontrollerat">Läs om och kontrollera</button></div>':'');
 el.innerHTML=h;
}
async function ritaStyrFasgrind(projekt){
 const id=typeof projekt==='string'?projekt:projekt?.id||projekt?.project_id||null;
 const el=document.getElementById('styrFasgrind');if(!el)return;
 if(!id||!new RegExp('^'+UUID+'$').test(id)){el.innerHTML='<h2>Steg och fasgrind</h2><p class="tom" role="alert">Okänt – inget projekt är valt.</p>';return;}
 if(id!==fasProjektId)fasMeddelande='';
 fasProjektId=id;
 const d=await fasLas(id);
 if(fasProjektId!==id)return;
 fasData=d;fasRita();
}
const fasSparr=e=>String(e?.message||'').includes('zeus_spärr:');
async function fasSkriv({rpc,args,argsSchema,svarSchema,fraga,kontroll,klart}){
 if(!fasKanSkriva()||!schemaCheck(argsSchema,args)){if(fasData&&!fasOsaker.has(fasProjektId)&&!fasUpptagen){fasMeddelande='Uppgifterna följer inte kontraktet. Inget skickades.';fasRita();}return null;}
 if(!confirm(fraga))return null;
 const id=fasProjektId;
 fasUpptagen=true;fasMeddelande='Skickar…';fasRita();
 try{
  const r=await sb.rpc(rpc,args);
  if(fasSparr(r.error)){fasMeddelande=String(r.error.message).replace(/^.*zeus_spärr:\s*/,'');return null;}
  if(r.error&&fasSaknas(r.error)&&!r.data){fasMeddelande=FAS_EJ_DRIFT+'. Inget skickades.';return null;}
  if(r.error||!schemaCheck(svarSchema,r.data)||!kontroll(r.data))throw new Error('obekräftat');
  fasMeddelande=typeof klart==='function'?klart(r.data):klart;toast(fasMeddelande);return r.data;
 }catch{fasOsaker.add(id);fasMeddelande=FAS_OBEKRAFTAT;return null;}
 finally{fasUpptagen=false;if(fasProjektId===id)fasRita();}
}
async function fasEfter(svar){if(svar&&fasProjektId)await ritaStyrFasgrind(fasProjektId);return !!svar;}
const fasCell=()=>fasData?.cell?.data?.[0]||null;
async function fasAtgard(atgard,el){
 const c=fasCell();
 if(atgard==='kontrollerat'){
  const id=fasProjektId;if(!id)return false;
  await ritaStyrFasgrind(id);
  if(fasOsaker.has(id)&&fasData&&!fasData.cell.fel&&confirm('Läget är nu omläst. Har du kontrollerat om den förra åtgärden redan genomfördes? Gör inget nytt försök om den gjorde det.')){fasOsaker.delete(id);fasMeddelande='Kontrollerat. Du kan fortsätta.';fasRita();}
  return true;
 }
 if(!c)return false;
 if(atgard==='begar'){
  if(el?.dataset?.projekt!==c.project_id||!fasKanBegara(fasData))return false;
  const krav=fasNastaKrav(fasData).filter(r=>r.obligatorisk);
  return fasEfter(await fasSkriv({rpc:'zeus_steg_begar',args:{p_project_id:c.project_id},argsSchema:FAS_V3.begarArgs,svarSchema:FAS_V3.begarSvar,
   fraga:'Begär steg upp för '+c.projekt+': steg '+c.steg+' ('+c.fas+') → '+c.nasta_steg+' ('+c.nasta_fas+')?\n\nUppfyllda krav:\n'+krav.map(r=>'✓ '+r.rubrik).join('\n')+'\n\nEn fråga läggs i beslutskön. Steget höjs först efter ditt ja.',
   kontroll:s=>s.project_id===c.project_id&&s.fran_steg===c.steg&&s.till_steg===c.steg+1,klart:'Begäran ligger i beslutskön. Svara ja där, och höj sedan steget här.'}));
 }
 if(atgard==='verkstall'){
  const b=el?.dataset?.begaran;
  if(!b||b!==c.begaran_id||c.begaran_status!=='ja')return false;
  return fasEfter(await fasSkriv({rpc:'zeus_steg_verkstall',args:{p_begaran_id:b},argsSchema:FAS_V3.verkstallArgs,svarSchema:FAS_V3.verkstallSvar,
   fraga:'Höj '+c.projekt+' till steg '+c.begaran_till_steg+' ('+FAS_STEGEN[c.begaran_till_steg]+')?\nDu har sagt ja i beslutskön. Grinden prövas igen; är den inte grön ändras inget.',
   kontroll:s=>s.begaran_id===b&&s.project_id===c.project_id&&(s.status!=='verkstalld'||s.steg===c.begaran_till_steg),
   klart:s=>s.status==='verkstalld'?'Steget är höjt till '+s.steg+' ('+s.fas+').':'Steget höjdes inte: '+s.resultat}));
 }
 return false;
}
const fasFalt=(form,n)=>form?.querySelector?.('[name="'+n+'"]')||null;
const fasVarde=(form,n)=>String(fasFalt(form,n)?.value??'').trim();
const fasTomNull=v=>v===''?null:v;
async function fasFormular(form){
 const c=fasCell();if(!c||!form?.dataset)return false;
 const typ=form.dataset.fasForm;
 if(typ==='initiativ'){
  const args={p_project_id:c.project_id,p_titel:fasVarde(form,'titel'),p_hypotes:fasTomNull(fasVarde(form,'hypotes'))};
  return fasEfter(await fasSkriv({rpc:'zeus_initiativ_skapa',args,argsSchema:FAS_V3.initiativArgs,svarSchema:FAS_V3.initiativSvar,
   fraga:'Lägg till initiativet "'+args.p_titel+'" i '+c.projekt+'?',kontroll:s=>s.project_id===c.project_id&&s.titel===args.p_titel,klart:'Initiativet är tillagt.'}));
 }
 if(typ==='milstolpe'){
  const ini=fasVarde(form,'initiativ'),steg=fasVarde(form,'steg');
  if(!(fasData.initiativ.data||[]).some(i=>i.id===ini&&i.status==='aktivt'))return false;
  const args={p_initiativ_id:ini,p_titel:fasVarde(form,'titel'),p_mal:fasVarde(form,'mal'),p_kill_kriterium:fasVarde(form,'kill'),p_kill_senast:fasTomNull(fasVarde(form,'senast')),p_till_steg:steg===''?null:Number(steg)};
  return fasEfter(await fasSkriv({rpc:'zeus_milstolpe_skapa',args,argsSchema:FAS_V3.milstolpeArgs,svarSchema:FAS_V3.milstolpeSvar,
   fraga:'Lägg till milstolpen "'+args.p_titel+'"?\nMål: '+args.p_mal+'\nKill-kriterium: '+args.p_kill_kriterium+(args.p_kill_senast?'\nSista datum: '+args.p_kill_senast:'')+(args.p_till_steg?'\nKrävs för steg '+args.p_till_steg:''),
   kontroll:s=>s.initiativ_id===ini&&s.project_id===c.project_id,klart:'Milstolpen är tillagd.'}));
 }
 if(typ==='markera'){
  const m=(fasData.milstolpar.data||[]).find(x=>x.milstolpe_id===form.dataset.milstolpe);if(!m)return false;
  const status=fasVarde(form,'status'),args={p_milstolpe_id:m.milstolpe_id,p_status:status,p_kalla:fasTomNull(fasVarde(form,'kalla')),p_text:fasTomNull(fasVarde(form,'text'))};
  if((status==='nadd'||status==='utlost')&&!args.p_kalla){fasMeddelande='Ange källan till beviset.';fasRita();return false;}
  return fasEfter(await fasSkriv({rpc:'zeus_milstolpe_markera',args,argsSchema:FAS_V3.markeraArgs,svarSchema:FAS_V3.markeraSvar,
   fraga:{nadd:'Markera "'+m.titel+'" som nådd?',utlost:'Markera kill-kriteriet för "'+m.titel+'" som utlöst? Grinden stängs tills det är hanterat.',stoppad:'Stoppa milstolpen "'+m.titel+'"? Den räknas inte längre i grinden.'}[status]||'Spara?',
   kontroll:s=>s.id===m.milstolpe_id&&s.status===status,klart:'Milstolpen är uppdaterad.'}));
 }
 if(typ==='bevis'){
  const antal=Number(fasVarde(form,'antal'));
  const args={p_project_id:c.project_id,p_typ:fasVarde(form,'typ'),p_antal:antal,p_kalla:fasVarde(form,'kalla'),p_beskrivning:fasTomNull(fasVarde(form,'beskrivning'))};
  return fasEfter(await fasSkriv({rpc:'zeus_efterfragebevis_lagg_till',args,argsSchema:FAS_V3.bevisArgs,svarSchema:FAS_V3.bevisSvar,
   fraga:'Lägg in efterfrågebevis för '+c.projekt+': '+antal+' '+String(FAS_BEVISTYP[args.p_typ]||args.p_typ).toLowerCase()+'?\nKälla: '+args.p_kalla,
   kontroll:s=>s.project_id===c.project_id&&s.typ===args.p_typ&&s.antal===antal,klart:'Beviset är inlagt.'}));
 }
 if(typ==='krav'){
  const steg=Number(fasVarde(form,'steg')),obl=fasFalt(form,'obligatorisk')?.checked!==false;
  const args={p_project_id:c.project_id,p_till_steg:steg,p_rubrik:fasVarde(form,'rubrik'),p_obligatorisk:obl};
  return fasEfter(await fasSkriv({rpc:'zeus_fasgrind_krav_lagg_till',args,argsSchema:FAS_V3.kravArgs,svarSchema:FAS_V3.kravSvar,
   fraga:'Lägg till kravet "'+args.p_rubrik+'" för steg '+steg+(obl?' (obligatoriskt)':' (valfritt)')+'?',
   kontroll:s=>s.project_id===c.project_id&&s.till_steg===steg,klart:'Kravet är tillagt i grinden.'}));
 }
 if(typ==='uppfyll'){
  const r=fasNastaKrav(fasData).concat(fasData.grind.data||[]).find(x=>x.krav_id===form.dataset.krav&&x.typ==='manuellt'&&!x.uppfylld);if(!r)return false;
  const args={p_krav_id:r.krav_id,p_kalla:fasVarde(form,'kalla'),p_text:fasTomNull(fasVarde(form,'text'))};
  return fasEfter(await fasSkriv({rpc:'zeus_fasgrind_krav_uppfyll',args,argsSchema:FAS_V3.uppfyllArgs,svarSchema:FAS_V3.uppfyllSvar,
   fraga:'Spara beviset för "'+r.rubrik+'"?\nKälla: '+args.p_kalla,kontroll:s=>s.id===r.krav_id&&s.uppfylld===true,klart:'Beviset är sparat.'}));
 }
 return false;
}
document.addEventListener('click',e=>{const t=e.target?.closest?.('[data-fas-atgard]');if(t){e.preventDefault?.();fasAtgard(t.dataset.fasAtgard,t);}});
document.addEventListener('submit',e=>{const f=e.target;if(f?.dataset?.fasForm){e.preventDefault();fasFormular(f);}});
