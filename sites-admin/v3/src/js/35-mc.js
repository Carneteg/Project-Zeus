// ---------- v3: Mission Control, delade delar (O9, #496) ----------
// Count-up och detaljlådan används av flera vyer (Hem, Beslutskö, Ekonomi, Portfölj och Cockpit).
// De ligger här en gång, och uttrycket ligger i 04-mission-control.css. Inget här simulerar data: count-up
// räknar bara från förra visade värdet (eller 0 första gången) till det värde som lästes.

// prefers-reduced-motion: utan rörelse sätts värdet direkt och inget animeras.
function mcRorelse(){try{return !(typeof matchMedia==='function'&&matchMedia('(prefers-reduced-motion: reduce)').matches);}catch{return true;}}
function mcFormat(v,fmt){const n=Number(v)||0;return fmt==='kr'?kr(n):fmt==='krHel'?krHel(n):String(Math.round(n));}
// Räknar el från fran till till på 600 ms (ease-out cubic), samma kurva som cockpitmockupen.
function mcRakna(el,fran,till,fmt,rorelse=mcRorelse()){
 if(!rorelse||fran===till||typeof requestAnimationFrame!=='function'){el.textContent=mcFormat(till,fmt);return;}
 const start=performance.now(),dur=600;
 const steg=t=>{const p=Math.min(1,(t-start)/dur),e=1-Math.pow(1-p,3);el.textContent=mcFormat(fran+(till-fran)*e,fmt);if(p<1)requestAnimationFrame(steg);else el.textContent=mcFormat(till,fmt);};
 requestAnimationFrame(steg);
}
// Ett tal som ska räknas upp. Nyckeln håller isär talen så att varje tal räknar från sitt eget förra värde.
function mcTalHtml(nyckel,v,fmt){const n=Number(v);const ok=Number.isFinite(n);
 return '<span data-mc-tal="'+esc(nyckel)+'" data-mc-varde="'+(ok?esc(String(n)):'')+'" data-mc-fmt="'+esc(fmt||'int')+'">'+esc(ok?mcFormat(n,fmt):'–')+'</span>';}
const mcSedda=new Map();
function mcRaknaUpp(rot){
 if(!rot?.querySelectorAll)return;
 for(const el of rot.querySelectorAll('[data-mc-tal]')){
  const k=el.getAttribute('data-mc-tal'),raw=el.getAttribute('data-mc-varde');
  if(raw===''||raw===null)continue;
  const till=Number(raw),fran=mcSedda.has(k)?mcSedda.get(k):0;
  mcSedda.set(k,till);
  if(Number.isFinite(till)&&fran!==till)mcRakna(el,fran,till,el.getAttribute('data-mc-fmt'));
 }
}
// Ett mätkort (mockupens .mat): etikett, värde med count-up, underrad och stapel. andel 0–100 eller null.
function mcMat({nyckel,etikett,varde,fmt,under,andel,farg,klass}){
 const a=andel==null||!Number.isFinite(Number(andel))?null:Math.max(0,Math.min(100,Math.round(Number(andel))));
 return '<div class="mat'+(klass?' '+esc(klass):'')+'"><div class="etikett">'+esc(etikett)+'</div><div class="varde'+(farg?' '+esc(farg):'')+'">'+mcTalHtml(nyckel,varde,fmt)+'</div>'
  +(under?'<div class="und">'+esc(under)+'</div>':'')
  +(a==null?'':'<div class="stapel" role="img" aria-label="'+a+' procent"><i class="'+(farg?esc(farg):'')+'" style="width:'+a+'%"></i></div>')+'</div>';
}

// ---- Detaljlådan (samma mönster och klasser som cockpitens låda) ----
// En låda per sida: #mcLada med #mcBakgrund. Innehållet byggs av vyn med esc() på all data.
function mcLadaSkal(){
 return '<div class="cockpit-bakgrund mc-bakgrund" id="mcBakgrund" data-mc-stang></div>'
  +'<aside class="cockpit-lada mc-lada" id="mcLada" aria-label="Detaljer" aria-hidden="true"><div class="lh"><div><h3 id="mcLadaTitel"></h3><div class="roll" id="mcLadaSub"></div></div>'
  +'<button type="button" class="stang" data-mc-stang aria-label="Stäng detaljer">✕</button></div><div class="kropp" id="mcLadaKropp"></div></aside>';
}
function mcOppnaLada(titel,sub,html){
 const l=$('mcLada'),b=$('mcBakgrund');if(!l||!b)return false;
 $('mcLadaTitel').textContent=titel;$('mcLadaSub').textContent=sub||'';$('mcLadaKropp').innerHTML=html;
 l.classList.add('oppna');b.classList.add('oppna');l.setAttribute('aria-hidden','false');l.setAttribute('role','dialog');l.setAttribute('aria-modal','true');
 l.querySelector?.('[data-mc-stang]')?.focus?.();
 return true;
}
function mcStangLada(){
 const l=$('mcLada'),b=$('mcBakgrund');if(!l)return;
 l.classList.remove('oppna');b?.classList.remove('oppna');l.setAttribute('aria-hidden','true');l.removeAttribute('role');l.removeAttribute('aria-modal');
}
let mcLyssnar=false;
if(!mcLyssnar){
 mcLyssnar=true;
 document.addEventListener('click',e=>{if(e.target?.closest?.('[data-mc-stang]'))mcStangLada();});
 document.addEventListener('keydown',e=>{if(e.key==='Escape'&&$('mcLada')?.classList?.contains?.('oppna'))mcStangLada();});
}
