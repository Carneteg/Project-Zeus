// Tobias 2026-11-12: presentation efter två bifogade HTML-skisser.
// Skissernas siffror, leverantörer och på/av-val är inte driftdata eller mandat.
// Återanvänd befintliga kontraktsprövade läsningar och bekräftade skrivflöden.
function fkBelopp(v){return v!==null&&v!==undefined&&v!==''&&Number.isFinite(Number(v))?kr(Number(v)):'Okänt';}
function fkMerLankar(){
 return '<nav class="fk-mer" aria-label="Fler verktyg"><span>Mer</span><a href="#idag">Idag</a><a href="#bygguppdrag">Beställningar</a><button type="button" class="fk-lankknapp" data-ck-nod="kp">Händelselogg</button><a href="#arkiv">Arkiv</a><a href="#zeus/utveckling">Utveckling av Zeus</a><a href="#zeus/sa-funkar">Så funkar Zeus</a></nav>';
}
// Projektradens läge (Qodo på #815): arkiverat först, sedan en giltig rad i projektens läge (308), annars okänt.
// Behöver dig bara enligt lageBehoverDig. Pulsen är separat information (fkPulsText), aldrig läget.
function fkProjektLage(q){
 const r=q.lageRad;
 if(q.arkiv)return 'Avvecklat';
 if(!lageKant(r))return r===null?'Saknas i läget':'Läget okänt';
 return lageBehoverDig(r)?'Behöver dig':lageLageText(r);
}
function fkPulsText(q){return q.arkiv?'':q.lage==='arbetar'?'Puls: arbetar':q.lage==='tyst'?'Puls: ingen färsk arbetssignal':'';}
// 420: taken heter det de är, ur källan (zeus_agarlage): totaltaket (budget.manadstak_totalt_sek) och Zeus egen drift
// (zeus_workspaces.monthly_budget_sek). Okänt är "okänt", aldrig 0.
function fkTakText(d){
 const t=alTak(d?.agarlage??null);
 return t.totaltak.etikett+' '+alBelopp(t.totaltak.tak)+' · '+t.zeus.etikett+' '+alBelopp(t.zeus.tak);
}
function fkHemSammanfattning(d){
 const total=d.celler.find(c=>c.niva==='totalt'),m=ckProjektModell(d),hem=d.hem;
 const stopp=hem?.nodstopp;
 const stopptext=stopp&&!stopp.fel?(stopp.data.varde?'Nödstopp på':'Nödstopp av'):'Nödstopp: okänt';
 const scheman=hem?.scheman;
 const schematext=scheman&&!scheman.fel?scheman.data.filter(s=>s.enabled).length+' aktiva scheman':'Okänt';
 const matt=(namn,varde,not)=>'<a href="#ekonomi" class="fk-matt"><span>'+namn+'</span><strong>'+esc(fkBelopp(varde))+'</strong><small>'+esc(not)+'</small></a>';
 const projekt=m.vanliga.map(q=>'<a class="fk-projektrad" href="#projekt/'+esc(q.p.project_id)+'/arbetsrum"><span class="fk-projektikon" aria-hidden="true">▦</span><span><b>'+esc(q.p.namn)+'</b><small>'+esc([q.arkiv?'Avvecklat':lageKant(q.lageRad)?lageStationText(q.lageRad):'Station okänd',fkPulsText(q)].filter(Boolean).join(' · '))+'</small></span><span class="fk-projektlage">'+esc(fkProjektLage(q))+'</span><span aria-hidden="true">→</span></a>').join('');
 return '<div class="fk-bestall" data-ck-k="bestall">'+(hem?ritaHemBestall(hem,true):'<section class="kort"><h2>Vad ska Zeus leverera?</h2><p class="dampad" role="alert">Beställningens underlag kunde inte läsas. <a href="#zeus-nu">Öppna beställningar</a></p></section>')+'</div>'
  +'<div class="fk-matt-rad" data-ck-k="ekonomi">'+matt('Kostnad denna månad',alTak(d?.agarlage??null).totaltak.forbrukat,fkTakText(d))
  +matt('Verifierad intäkt',total?.intakt_verifierad_sek,'Sedan start')+matt('Netto',total?.netto_sek,'Sedan start')+'</div>'
  +'<section class="kort fk-projekt" data-ck-k="projektlista"><div class="fk-kortrubrik"><h2>Projekt</h2><a href="#projekt">Alla projekt →</a></div>'+(projekt||'<p class="dampad">Inga aktuella projekt i det lästa underlaget.</p>')+'</section>'
  +'<section class="kort fk-system" data-ck-k="system"><h2>System</h2><a class="fk-systemrad" href="#zeus"><span>Körstatus och nödstopp</span><span>'+esc(stopptext)+' →</span></a>'
  +'<a class="fk-systemrad" href="#zeus"><span>Fastnade uppdrag</span><span>'+esc(alText(ckFelkoN(d),'okänt antal'))+' i felkön →</span></a>'
  +'<a class="fk-systemrad" href="#zeus"><span>Scheman</span><span>'+esc(schematext)+' →</span></a>'
  +'<a class="fk-systemrad" href="#zeus"><span>Mandat och automerge</span><span>Visa aktuellt läge →</span></a>'
  +'<p class="fk-fotnot">Aktiverat schema är inte bevis på en genomförd körning.</p></section>';
}
// Spara lokala utkast över både patchning och helomritning av kartan. Inga värden skrivs till DB här.
function fkFormTa(vy){
 const form=vy.querySelector?.('#hemBestallForm');
 const detaljer=[...(vy.querySelectorAll?.('details')||[])].map(d=>({nyckel:d.id||d.querySelector?.('summary')?.textContent,open:d.open}));
 return {detaljer,oppet:!!(form?.querySelector?.('details')||form?.closest?.('details'))?.open,falt:[...(form?.querySelectorAll?.('input,textarea')||[])].map(f=>({id:f.id,namn:f.name,varde:f.value,checked:f.checked,typ:f.type,fokus:document.activeElement===f,start:f.selectionStart,end:f.selectionEnd}))};
}
function fkFormSatt(vy,t){
 if(!t)return;
 for(const d of vy.querySelectorAll?.('details')||[]){const gammal=t.detaljer.find(g=>g.nyckel===(d.id||d.querySelector?.('summary')?.textContent));if(gammal)d.open=gammal.open;}
 const form=vy.querySelector?.('#hemBestallForm');if(!form)return;
 const details=form.querySelector?.('details')||form.closest?.('details');if(details)details.open=t.oppet;
 for(const f of form.querySelectorAll?.('input,textarea')||[]){const gammal=t.falt.find(g=>f.id?g.id===f.id:g.namn===f.name&&g.varde===f.value);if(!gammal)continue;if(f.type==='checkbox')f.checked=gammal.checked;else f.value=gammal.varde;if(gammal.fokus){f.focus();if(['text','textarea'].includes(f.type))f.setSelectionRange?.(gammal.start,gammal.end);}}
}
function fkInstVarde(d,id){
 const i=INST_REGISTER.find(i=>i.id===id),r=i&&instRader(i,d);
 return r?.length===1?r[0].varde:undefined;
}
let fkInstSokOrd='';
function fkForbrukatText(v,minst){
 const n=Number(v);
 if(v===null||v===undefined||v===''||!Number.isFinite(n))return 'Förbrukat denna månad: okänt';
 return (minst?'Förbrukat minst denna månad: ':'Förbrukat denna månad: ')+fkBelopp(n);
}
function fkDriftBudget(d){
 const i=INST_REGISTER.find(x=>x.id==='arbetsyta.budget'),r=i&&instRader(i,d);
 return r?.length===1?r[0].monthly_budget_sek:undefined;
}
function fkInstallningar(d){
 const budget=fkInstVarde(d,'budget.manadstak_totalt_sek'),risk=fkInstVarde(d,'automerge.max_risk'),drift=fkDriftBudget(d),modell=fkInstVarde(d,'vaxel.manadstak_sek');
 const celler=d.pengar?.celler||[],tot=celler.find(c=>c.niva==='totalt'),zeusCell=celler.find(c=>c.niva==='zeus');
 const providers=d.tabeller.zeus_providers,leverantorer=providers&&!providers.fel?providers.data:null;
 const rad=(titel,text,atgard)=>'<div class="fk-inst-rad"><span>'+titel+'</span><span>'+text+'</span>'+atgard+'</div>';
 const val=(id,text='Ändra')=>'<button type="button" class="fk-lankknapp" data-fk-installning="'+id+'">'+text+'</button>';
 const pengar=(titel,belopp,forbrukat,kalla,id)=>'<div class="fk-inst-rad" data-fk-tak="'+esc(id)+'"><span>'+titel+'</span><span><b>'+esc(fkBelopp(belopp))+'</b><small title="'+esc(kalla)+'">'+esc(forbrukat)+'</small></span>'+val(id)+'</div>';
 return '<div class="fk-installningar">'+(!d.klar?'<p class="fk-lasfel" role="alert">Redigering är avstängd tills anslutningen och Zeus arbetsyta har verifierats. Tillgängliga värden visas nedan.</p>':'')+'<section class="kort" id="fkPengar"><h2>Pengar</h2>'
  +pengar('Gemensamt månadstak',budget,fkForbrukatText(d.pengar?.cellFel?null:tot?.forbrukat_manad_sek),'Källa: zeus_cell_ekonomi, hela månaden mot det gemensamma taket','budget.manadstak_totalt_sek')
  +pengar('Zeus egen drift',drift,fkForbrukatText(d.pengar?.cellFel?null:zeusCell?.forbrukat_manad_sek),'Källa: zeus_cell_ekonomi, kostnader i Zeus arbetsyta utan projekt','arbetsyta.budget')
  +pengar('Modelltrafik genom Växeln',modell,fkForbrukatText(d.pengar?.vaxelFel?null:d.pengar?.vaxel,!!d.pengar?.vaxelMinst),'Källa: zeus_vaxel_log denna månad, status reserverad, klar, fel och osäker','vaxel.manadstak_sek')
  +'<p class="dampad">Ordning: det gemensamma månadstaket slår först och är det enda taket som stoppar utgifter. Zeus egen drift och modelltrafiken genom Växeln ligger under det och stoppar inte. Projektens budgetar finns i <a href="#projekt">Projekt\u00a0→</a></p></section>'
  +'<section class="kort"><h2>Vad Zeus får göra själv</h2>'
  +rad('Mandat och automerge','<span class="dampad">Styrs av ditt giltiga mandat</span>','<a href="#zeus">Visa läge →</a>')
  +rad('Riskgräns för automerge','<b>'+esc(Object.hasOwn(AUTOMERGE_RISK,risk)?AUTOMERGE_RISK[risk]:'Okänt')+'</b>',val('automerge.max_risk'))
  +'<p class="dampad">Riskgränsen visar inte om automerge är på. <a href="#projekt">Mandat för varje projekt →</a></p></section>'
  +'<section class="kort"><h2>AI-leverantörer</h2>'+rad('Tillgängliga för modellval',leverantorer?'<b>'+leverantorer.filter(p=>p.aktiv).length+' av '+leverantorer.length+' på</b>':'<span class="dampad">Okänt</span>','<a href="#zeus/vaxeln">Hantera →</a>')
  +'<p class="dampad">Nycklar, modeller och kostnadsgränser finns hos varje leverantör. Anslutning ger inget merge- eller driftmandat.</p></section>'
  +temaKort()
  +'<section class="kort"><h2>Notiser</h2>'+pcNotisHtml()+'</section>'
  +'<details class="fk-avancerat" id="fkAvancerat"><summary><strong>Avancerat</strong><span>'+INST_REGISTER.length+' inställningar och ändringslogg</span><span aria-hidden="true">⌄</span></summary>'
  +'<div class="fk-sokfalt"><label for="fkInstSok">Sök inställningar</label><input type="search" id="fkInstSok" value="'+esc(fkInstSokOrd)+'" placeholder="Sök namn, område eller beskrivning…"><p class="dampad" id="fkInstAntal" role="status"></p><div id="fkBestTraffar"></div></div>'
  +ritaInstRegister(d)+'</details><p class="fk-fotnot">Alla ändringar bekräftas innan de sparas. <button type="button" class="fk-lankknapp" data-fk-logg>Öppna ändringsloggen →</button></p></div>';
}
const FK_VAXEL_STATUS=['reserverad','klar','fel','osaker'],FK_VAXEL_MAX=5000;
async function fkLasPengar(){
 const ut={celler:[],cellFel:null,vaxel:null,vaxelMinst:false,vaxelFel:null};
 try{ut.celler=await lasVy('zeus_cell_ekonomi',V3_SCHEMAS.cell,q=>q);}
 catch(e){ut.cellFel=e?.message||'Ekonomin kunde inte läsas';}
 const start=ut.celler.find(c=>c.niva==='totalt')?.manad_start;
 if(!start){ut.vaxelFel=ut.cellFel||'Månadens start saknas';return ut;}
 try{
  const {data,error}=await sb.from('zeus_vaxel_log').select('kostnad_sek,status').gte('created_at',start).in('status',FK_VAXEL_STATUS).limit(FK_VAXEL_MAX);
  if(error||!Array.isArray(data))ut.vaxelFel='Modelltrafiken kunde inte läsas';
  else{let s=0;for(const r of data){const n=Number(r?.kostnad_sek);if(Number.isFinite(n))s+=n;}ut.vaxel=s;ut.vaxelMinst=data.length>=FK_VAXEL_MAX;}
 }catch(e){ut.vaxelFel=e?.message||'Modelltrafiken kunde inte läsas';}
 return ut;
}
// K9 (#1153): sökningen hittar också funktionsbeställningarna (64, fbSokTraffar) med länk till Beslut.
function fkInstFiltrera(varde){
 fkInstSokOrd=String(varde||'');const sok=fkInstSokOrd.trim().toLocaleLowerCase('sv'),vy=$('vy');let antal=0;
 if(!vy)return;
 for(const rad of vy.querySelectorAll?.('[data-inst]')||[]){rad.hidden=!String(rad.textContent).toLocaleLowerCase('sv').includes(sok);if(!rad.hidden)antal++;}
 for(const grupp of vy.querySelectorAll?.('.inst-omrade')||[])grupp.hidden=![...grupp.querySelectorAll('[data-inst]')].some(r=>!r.hidden);
 const fb=typeof fbSokTraffar==='function'&&sok?fbSokTraffar(sok).length:0;
 const text=$('fkInstAntal');if(text)text.textContent=antal+' inställningar'+(fb?' och '+fb+(fb===1?' funktionsbeställning':' funktionsbeställningar'):'')+' matchar';
 const traffar=$('fkBestTraffar');if(traffar&&typeof fbInstTraffHtml==='function')traffar.innerHTML=fbInstTraffHtml(fkInstSokOrd);
}
document.addEventListener('input',e=>{if(e.target?.id==='fkInstSok')fkInstFiltrera(e.target.value);});
document.addEventListener('keydown',e=>{if(e.key==='Enter'&&e.target?.id==='hemBestallTitel'&&aktuellRutt?.id==='cockpit'){
 const details=$('hemBestallForm')?.querySelector?.('details');if(details&&!details.open){e.preventDefault();details.open=true;$('hemBestallFraga')?.focus?.();}
}});
// Ändra öppnar formuläret direkt: yttre posten och, när det bara finns en rad, den inre utfällningen.
function fkOppnaInstallning(id,rensaSok){
 const avancerat=$('fkAvancerat'),vy=$('vy');if(!avancerat||!vy)return;
 avancerat.open=true;
 if(rensaSok){const sok=$('fkInstSok');if(sok){sok.value='';fkInstFiltrera('');}}
 const mal=id?[...vy.querySelectorAll('[data-inst]')].find(r=>r.dataset.inst===id):$('instLogg');
 if(!mal)return;
 if(id){
  mal.open=true;
  const inre=[...mal.querySelectorAll('details.inst-rad')].filter(x=>x.querySelector('form'));
  if(inre.length===1)inre[0].open=true;
 }
 mal.scrollIntoView?.({block:'start',behavior:'instant'});
 const fokus=mal.querySelector?.('summary,h2');
 if(fokus){if(fokus.tagName==='H2')fokus.setAttribute('tabindex','-1');fokus.focus();}
}
document.addEventListener('click',e=>{
 const andra=e.target?.closest?.('[data-inst-andra]');
 if(andra){e.preventDefault();e.stopPropagation();fkOppnaInstallning(andra.getAttribute('data-inst-andra'),false);return;}
 const knapp=e.target?.closest?.('[data-fk-installning],[data-fk-logg]');if(!knapp)return;
 fkOppnaInstallning(knapp.getAttribute('data-fk-installning'),true);
});
