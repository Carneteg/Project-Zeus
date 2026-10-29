// ---------- Projektets paus (slice 5) ----------
// Pausa och Återstarta i projektets sidhuvud, kopplade till samma RPC som projektinställningarna
// (zeus_projekt_pausa via projectPause i 02-thin-ui.js). Ett destruktivt val bekräftas i en modal;
// Escape och Avbryt stänger den utan att något händer. Nödstoppet för hela Zeus ligger i sidhuvudet.
function projektPausText(pausa){
 return pausa
  ?{rubrik:'Pausa projektet?',text:'Allt arbete i projektet stoppas: bygge, marknadsföring, utskick och annonser. Inget raderas, och du kan återstarta projektet när du vill.',knapp:'Pausa projektet'}
  :{rubrik:'Återstarta projektet?',text:'Projektet får ta emot nya uppdrag igen, inom sitt mandat och sin budget.',knapp:'Återstarta projektet'};
}
function projektPausKnapp(p){
 if(!p||!['aktiv','pausad'].includes(p.status))return '';
 const pausa=p.status==='aktiv';
 return '<button type="button" class="'+(pausa?'danger':'')+'" data-pj-paus="'+esc(p.id)+'" data-pj-pausa="'+pausa+'">'+(pausa?'Pausa':'Återstarta')+'</button>';
}
// ---------- Projektets paus DOM ----------
let projektPausDialog=null;
function projektPausOppna(id,pausa){
 if(!projektPausDialog){
  projektPausDialog=document.createElement('dialog');projektPausDialog.className='modal pj-paus-dialog';projektPausDialog.setAttribute('aria-labelledby','pjPausRubrik');
  projektPausDialog.innerHTML='<form method="dialog"><h2 id="pjPausRubrik"></h2><p id="pjPausText"></p><div class="row row-slut"><button value="avbryt" type="submit">Avbryt</button><button value="ja" type="submit" id="pjPausJa"></button></div></form>';
  document.body.append(projektPausDialog);
 }
 const t=projektPausText(pausa);
 $('pjPausRubrik').textContent=t.rubrik;$('pjPausText').textContent=t.text;
 const ja=$('pjPausJa');ja.textContent=t.knapp;ja.className=pausa?'danger':'primary';
 projektPausDialog.returnValue='';
 projektPausDialog.onclose=()=>{if(projektPausDialog.returnValue==='ja'&&typeof projectPause==='function')projectPause(id,pausa,true).then(()=>{if(typeof loadPortfolio==='function')loadPortfolio();});};
 projektPausDialog.showModal();
 $('pjPausJa')?.parentElement?.querySelector('button[value=avbryt]')?.focus();
}
document.addEventListener('click',e=>{
 const b=e.target?.closest?.('[data-pj-paus]');if(!b)return;
 projektPausOppna(b.dataset.pjPaus,b.dataset.pjPausa==='true');
});
const _pausOversikt=projektOversiktHtml;
projektOversiktHtml=function(project){
 const html=_pausOversikt(project),k=projektPausKnapp(project);
 return k?html.replace('<div class="d2p-knappar">','<div class="d2p-knappar">'+k):html;
};
// ---------- End projektets paus ----------
