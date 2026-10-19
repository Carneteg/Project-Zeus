// 123: systemkartan ritas som SVG utan externa bibliotek. Text ur kartan tolkas
// aldrig som HTML, saknade delar listas med åtgärd och kopplingar till okända
// komponenter ritas inte.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('const SYSTEMKARTA_LAGER=');
const source=html.slice(start,html.indexOf('async function loadSystemkarta(',start)).replace(/^let systemkartaBusy.*$/m,'var systemkartaBusy=false;');
const ctx={esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))};
vm.createContext(ctx);vm.runInContext(source,ctx);
const karta={sammanfattning:'En sida med betalning; nyhetsbrev saknas.',komponenter:[
 {id:'sida',namn:'Landningssida <script>',lager:'gransnitt',status:'finns',kalla:'plattform.publicering'},
 {id:'betalning',namn:'Stripe Checkout',lager:'betalning',status:'delvis',atgard:'Skapa produkt i Stripe'},
 {id:'brev',namn:'Nyhetsbrev',lager:'distribution',status:'saknas',atgard:'Koppla in Resend',behov:'Återkommande kunder'}],
 kanter:[{fran:'sida',till:'betalning',text:'köp'},{fran:'sida',till:'okand'}]};
const L=ctx.systemkartaLayout(karta);
assert.strictEqual(JSON.stringify(L.used.map(x=>x[0])),JSON.stringify(['gransnitt','betalning','distribution']),'bara använda lager, i fast ordning');
assert.strictEqual(L.edges.length,1,'kopplingen till en okänd komponent ritas inte');
assert(L.pos.sida.x<L.pos.betalning.x&&L.pos.betalning.x<L.pos.brev.x);
const out=ctx.systemkartaHtml({project_id:'7a0c0000-0000-4000-8000-000000000123',version:2,karta,ritad_at:'2026-10-19T05:00:00Z',uppdrag_status:'completed'});
assert(out.includes('<svg class="systemkarta-svg"'));
assert(!out.includes('<script>'),'kartans text tolkas aldrig som HTML');
assert(out.includes('1 finns')&&out.includes('1 delvis')&&out.includes('1 saknas'));
assert(out.includes('Koppla in Resend')&&out.includes('Skapa produkt i Stripe'),'det som saknas listas med åtgärd');
assert(out.includes('stoppar inte bygget'));
assert(out.includes('data-systemkarta-rita='),'Rita om finns när inget uppdrag pågår');
const vantar=ctx.systemkartaHtml({project_id:'p',karta:null,uppdrag_status:'running'});
assert(vantar.includes('ritar systemkartan just nu')&&!vantar.includes('data-systemkarta-rita'),'ingen dubbelkörning medan kartan ritas');
assert(ctx.systemkartaHtml(null).includes('kunde inte hämtas'),'okänt visas som okänt');
console.log('PASS system map drawn as escaped SVG, gaps listed with actions, unknown edges skipped and no duplicate runs');
// Utförandeläge: andelar per läge; manuellt är ett förslag och projektet är inte självständigt.
{
 const k2={sammanfattning:'Sida med betalning och utskick.',komponenter:[
  {id:'a',namn:'Sida',lager:'gransnitt',status:'finns',kalla:'x',utforande:'automatiskt'},
  {id:'b',namn:'Stripe-konto',lager:'betalning',status:'finns',kalla:'y',utforande:'manuellt',manuellt_varfor:'Ägaren skapar kontot en gång <b>'},
  {id:'c',namn:'Brev',lager:'distribution',status:'saknas',atgard:'Koppla in',utforande:'blockerat'}]};
 const A=ctx.systemkartaAndelar(k2);
 assert.strictEqual(JSON.stringify([A.automatiskt,A.manuellt,A.blockerat,A.sjalvstandig]),JSON.stringify([1,1,1,false]));
 const h=ctx.systemkartaHtml({project_id:'p',karta:k2,version:1,ritad_at:'2026-10-19T00:00:00Z',uppdrag_status:'completed'});
 assert(h.includes('1 av 3 automatiskt')&&h.includes('inte självständigt')&&h.includes('Föreslaget manuellt arbete'));
 assert(!h.includes('<b>'),'motiveringen escapas');
 console.log('PASS utförandeläge: andelar, manuellt som förslag, aldrig självständigt med manuella eller blockerade delar');
}
// 127: en idé som väntar på beslut har en egen karta. Den har en egen knapp, säger vad
// som saknas före beslutet och stoppar aldrig godkännandet.
{
 const id='7a0c0000-0000-4000-8000-000000000127';
 const h=ctx.systemkartaHtml({ide_id:id,ide:'Idé',ide_status:'vantar_godkannande',karta,version:1,ritad_at:'2026-10-19T00:00:00Z',uppdrag_status:'completed'});
 assert(h.includes('data-systemkarta-rita-ide="'+id+'"')&&!h.includes('data-systemkarta-rita="'),'idéns karta ritas om med idéns knapp');
 assert(h.includes('Före beslutet: 2 delar saknas eller finns bara delvis')&&h.includes('Du kan godkänna ändå'),'det som saknas sägs före beslutet');
 assert(h.includes('stoppar inte godkännandet')&&!h.includes('stoppar inte bygget'));
 const p=ctx.systemkartaHtml({project_id:'p',karta,version:1,ritad_at:'2026-10-19T00:00:00Z',uppdrag_status:'completed'});
 assert(!p.includes('Före beslutet')&&p.includes('stoppar inte bygget'),'projektets karta är som förut');
 const pend=ctx.systemkartaHtml({ide_id:id,karta:null,uppdrag_status:'pending'});
 assert(pend.includes('ritar systemkartan just nu')&&!pend.includes('<button'),'pågående kartuppdrag visas utan knapp');
 const fel=ctx.systemkartaHtml({ide_id:id,karta:null,uppdrag_status:'failed'});
 assert(fel.includes('misslyckades')&&fel.includes('data-systemkarta-rita-ide="'+id+'"'),'ett misslyckat uppdrag kan ritas om');
 console.log('PASS 127: systemkartan före beslut har egen knapp, säger vad som saknas och stoppar inte godkännandet');
}
