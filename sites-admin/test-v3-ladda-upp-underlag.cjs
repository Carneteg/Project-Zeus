// CTA "Ladda upp underlag" när baslinjen saknar underlag (59f-baslinje.js).
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('assert');
const root=path.join(__dirname,'v3/src/js');
const src=fs.readFileSync(path.join(root,'59f-baslinje.js'),'utf8');
for(const n of ['blLaddaUppHtml','blGaTillProjektfiler','data-bl-ladda-upp','Ladda upp underlag','uhFiler']){
 if(!src.includes(n))throw new Error('59f saknar '+n);
}
const uh=fs.readFileSync(path.join(root,'59b-projekt-underhuven.js'),'utf8');
if(!uh.includes('zeus-bl-ladda-upp')||!uh.includes('uhFiler'))throw new Error('underhuven saknar scroll-till-Projektfiler');

// Kör blKalla/blSparrad/blLaddaUppHtml/blHtml med stubbar (ingen DOM/nät).
const start=src.indexOf('const BL_AKTIVA=');
const end=src.indexOf('document.addEventListener');
assert(start>=0&&end>start,'markörer i 59f');
const ctx={
 esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
 tid:()=>'nu',
 PF_UUID:/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i,
 aktuellRutt:null,valtProjekt:null,uhData:null,blMeddelanden:new Map(),blUpptagna:new Set(),
 location:{hash:''},sessionStorage:{_m:{},setItem(k,v){this._m[k]=String(v);},getItem(k){return this._m[k]??null;},removeItem(k){delete this._m[k];}},
};
vm.createContext(ctx);
vm.runInContext(src.slice(start,end)+';this.blKalla=blKalla;this.blSparrad=blSparrad;this.blLaddaUppHtml=blLaddaUppHtml;this.blHtml=blHtml;this.blGaTillProjektfiler=blGaTillProjektfiler;',ctx);

const pid='11111111-1111-4111-8111-111111111111';
const bas={ko:{fel:false,data:{project_id:pid,behovs:false,pagaende_omgang:null,omgang:0,djup:'standard',hinder:null}},
 analys:{fel:false,data:null},uppdrag:{fel:false,data:false},
 infra:{fel:false,data:{project_id:pid,repo:'Carneteg/zeus-produkter',slug:'x',status:'klar',importerad:false,sjalv:false}},
 fil:{fel:false,data:false}};
assert.equal(ctx.blKalla(bas),'ingen');
assert.match(ctx.blSparrad(bas),/inget att läsa/i);
const html=ctx.blHtml({baslinje:bas,pid});
assert.match(html,/data-bl-ladda-upp="11111111-1111-4111-8111-111111111111"/);
assert.match(html,/>Ladda upp underlag</);
assert.match(html,/Under huven → Projektfiler/);
assert.match(html,/href="#projekt\/11111111-1111-4111-8111-111111111111\/underhuven"/);

const medFil={...bas,fil:{fel:false,data:true}};
assert.equal(ctx.blKalla(medFil),'fil');
assert.equal(ctx.blHtml({baslinje:medFil,pid}).includes('Ladda upp underlag'),false,'knapp bara när underlag saknas');

ctx.aktuellRutt={id:'hem'};
assert.equal(ctx.blGaTillProjektfiler(pid),true);
assert.equal(ctx.location.hash,'#projekt/'+pid+'/underhuven');
assert.equal(ctx.sessionStorage.getItem('zeus-bl-ladda-upp'),pid);
console.log('PASS v3 ladda-upp-underlag: CTA vid saknat underlag, länk till Under huven → Projektfiler');
