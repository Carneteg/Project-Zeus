// Kör den riktiga rapportvyn med ett kort startunderlag; inga RPC eller nätanrop.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const src=fs.readFileSync(__dirname+'/v3/src/js/41-beslut.js','utf8');
const startIdx=src.indexOf('const BASLINJE_FALT='),endIdx=src.indexOf('// Läser rapporten för frågan');
assert(startIdx>=0&&endIdx>startIdx,'rapportkodens start-/slutmarkör måste finnas i rätt ordning');
const code=src.slice(startIdx,endIdx);
const ctx={esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))};
vm.createContext(ctx);vm.runInContext(code,ctx);
const a={version:1,rapport:{format:'kort_v1',projektets_namn:'Prov <script>x</script>',
 nulage:{finns:[{text:'Testsvit finns',kallor:[{sokvag:'README.md',citat:'Ett faktiskt källcitat'}]}]},
 action_plan:[{nr:1,text:'Dokumentera testutfallet'}],oppna_fragor:['Vem är kunden?']},
 framtid:{malkund:'Okänt – kompletteras',intaktsmodell:{vem_betalar:'Okänt',for_vad:'Okänt',pris_ungefar:'Okänt'},intakt_3m_sek:null,intakt_12m_sek:null},
 gap:[{nr:1,steg:'Verifiera tester',vantar_pa:[]}],intakt_db:{revenue_verified_sek:0}};
const h=ctx.baslinjeRapportHtml(a);
assert.equal((h.match(/<h3>/g)||[]).length,5,'fem tydliga avsnitt');
for(const s of ['Vad är byggt?','Vad ska byggas härnäst?','Vem är kunden?','Hur tjänar projektet pengar?','Vad behöver kompletteras?'])assert(h.includes(s));
assert(h.includes('Ej fastställt')&&!h.includes('3 månader 0 kr'),'okänt mål är aldrig noll');
assert(!h.includes('<script>')&&h.includes('&lt;script&gt;'),'projekttext escapas');
assert(h.indexOf('Ett faktiskt källcitat')>h.indexOf('<details>'),'källorna finns under detaljer');
assert(h.includes('om projektet behöver Proceed')&&!h.includes('startsteg kan fortsätta')&&h.includes('inget godkännande'),'ingen falsk arbets-/ägarstatus');
const old=ctx.baslinjeRapportHtml({...a,rapport:{format:'markdown',text:'Äldre rapport med egna källor'}});
assert(old.includes('Äldre rapport med egna källor'),'äldre rapporter läsbara');
console.log('PASS 332: kort startunderlag, fem avsnitt, okända mål, källor, escaping och äldre rapporter');

const unknownCost=ctx.baslinjeKostnadHtml({budget_sek:50,modell_sek:null,actions_sek:null,summa_sek:null,uppdrag_bokford_sek:null});
assert(unknownCost.includes('Ej bokfört')&&!unknownCost.includes('modell 0.00 kr'),'saknad kostnad är inte noll');
const bookedCost=ctx.baslinjeKostnadHtml({budget_sek:50,modell_sek:8,actions_sek:0.2,summa_sek:8.2,uppdrag_bokford_sek:null});
assert(bookedCost.includes('8.20 kr')&&bookedCost.includes('50.00 kr'),'bokförd summa och budget visas separat');
