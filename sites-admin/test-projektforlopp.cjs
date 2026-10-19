// 133: projektdetaljens förlopp visar budget, estimat, vad som är kvar, åtgärdsval och förhandsvisning.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('let forloppBusy=false');
const source=html.slice(start,html.indexOf('function renderProjektForlopp(',start));
const ctx={esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),thinData:{}};
vm.createContext(ctx);vm.runInContext(source,ctx);
const rad={project_id:'p1',projekt:'Poddar',bygg_status:'bygger',url:'https://zeus-poddar.vercel.app',budget_bygge_sek:50,hojningar_sek:20,
 forbrukat_bygge_sek:48,bygg_klara:2,bygg_misslyckade:1,pagaende:0,komponenter_finns:3,komponenter_delvis:1,komponenter_saknas:2,
 kvar:[{namn:'Nyhetsbrev',status:'saknas',atgard:'Koppla in e-post'},{namn:'<img onerror=1>',status:'delvis'}],utanfor_scope:['Nyhetsbrev'],
 scope_instruktion:'Bara sidan',uppdrag_kvar_uppskattning:3,kostnad_per_uppdrag_uppskattning:6,budget_kvar_sek:2,trolig_total_sek:66,
 kraver_atgard:'Den troliga totalen är högre än budgeten.',senaste_fel:null};
let out=ctx.forloppHtml(rad);
assert(out.includes('Kräver åtgärd'),'åtgärden syns');
assert(out.includes('data-forlopp-hoj="p1"')&&out.includes('data-forlopp-scope="p1"'),'båda valen finns');
assert(out.includes('Trolig total'),'estimatet syns');assert(out.includes('ungefär 3 bygguppdrag kvar'));
assert(out.includes('Nyhetsbrev')&&out.includes('Koppla in e-post'),'det som är kvar listas');
assert(!out.includes('<img onerror'),'namn escapas');
assert(out.includes('<iframe')&&out.includes('sandbox="allow-scripts allow-same-origin allow-forms"'),'förhandsvisningen är sandlådad');
console.log('PASS the project shows budget, estimate, what is left, both actions and a sandboxed preview');
out=ctx.forloppHtml({...rad,kraver_atgard:null,url:'javascript:alert(1)',bygg_status:'klar'});
assert(!out.includes('Kräver åtgärd'));assert(!out.includes('<iframe'),'bara https förhandsvisas');assert(out.includes('Bygget är klart.'));
assert(ctx.forloppHtml(undefined).includes('okänt, inte tomt'),'ett läsfel är okänt');
console.log('PASS no action when nothing is needed, only https is previewed, and a read error is unknown');
