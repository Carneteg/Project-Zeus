// ---------- v3: Utseende (Inställningar) ----------
// Tobias 2026-11-02: "gör så att jag kan växla mellan båda themes vitt och mörkblått ... under inställningar".
// Tre val: ljust (standard sedan 2026-12-13, Tobias kort "Ja, båda": varmt ljust läge även när datorn är mörk),
// mörkt (mörkblått) eller följ systemet. Valet sätter data-theme på
// <html>, som 00-tokens.css översätter till color-scheme, så att alla light-dark()-tokens följer med.
// Valet är en bekvämlighet per tittare och sparas bara i den här webbläsaren (localStorage); går lagringen
// inte att läsa eller skriva gäller systemets tema. Skriptet i <head> (layout.html) läser samma nyckel innan
// sidan ritas, så att sidan inte blinkar i fel tema.
const TEMA_NYCKEL='zeus.tema';
const TEMAN=[['ljus','Ljust (standard)'],['mork','Mörkt (mörkblått)'],['system','Följ systemet']];
function temaLas(){try{const t=localStorage.getItem(TEMA_NYCKEL);return t==='mork'||t==='system'?t:'ljus';}catch(e){return 'ljus';}}
function temaSatt(t){
 const r=document.documentElement;
 if(t==='mork')r.dataset.theme='dark';else if(t==='system')delete r.dataset.theme;else{t='ljus';r.dataset.theme='light';}
 try{if(t==='ljus')localStorage.removeItem(TEMA_NYCKEL);else localStorage.setItem(TEMA_NYCKEL,t);}catch(e){}
 temaKnappRita();
 return t;
}
function temaKort(){
 const v=temaLas();
 return '<section class="kort tema-kort" aria-labelledby="temaRubrik"><h2 id="temaRubrik">Utseende</h2>'
  +'<p class="dampad">Ljust är standard. Du kan välja mörkt (mörkblått) eller låta datorn bestämma. Valet sparas i den här webbläsaren.</p>'
  +'<div class="tema-val" role="radiogroup" aria-labelledby="temaRubrik">'
  +TEMAN.map(([k,t])=>'<label class="tema-alt"><input type="radio" name="tema" value="'+k+'"'+(k===v?' checked':'')+'> <span>'+esc(t)+'</span></label>').join('')
  +'</div></section>';
}
document.addEventListener('change',e=>{
 const i=e.target;
 if(i&&i.name==='tema'&&i.type==='radio'&&i.checked){const t=temaSatt(i.value);toast(t==='ljus'?'Ljust tema':t==='mork'?'Mörkt tema':'Temat följer systemet');}
});

// Samma sparade temaval går också att ändra direkt från sidofältet.
function temaArMorkt(){
 const tema=temaLas();
 return tema==='mork'||(tema==='system'&&typeof matchMedia==='function'&&matchMedia('(prefers-color-scheme: dark)').matches);
}
function temaKnappRita(){
 const etikett=document.getElementById?.('temaVaxlaText');
 if(etikett)etikett.textContent=temaArMorkt()?'Ljust tema':'Mörkt tema';
}
document.addEventListener('click',e=>{
 if(!e.target?.closest?.('#temaVaxla'))return;
 const t=temaSatt(temaArMorkt()?'ljus':'mork');
 toast(t==='ljus'?'Ljust tema':'Mörkt tema');
});
if(typeof matchMedia==='function')matchMedia('(prefers-color-scheme: dark)').addEventListener?.('change',temaKnappRita);
temaKnappRita();
