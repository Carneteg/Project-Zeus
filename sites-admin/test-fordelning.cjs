// 180: fördelning och mer pengar. Läget och taket visas, okänt visas som okänt, bara den här
// månadens begäran kan beviljas eller sänkas, aldrig över det begärda, och text från boarden
// eller fördelaren tolkas aldrig som HTML.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('const FORDELNING_SCHEMAS=');
const source=html.slice(start,html.indexOf('// ---------- Fördelning och mer pengar DOM ----------',start)).replace(/^let fordelningBusy.*$/m,'var fordelningBusy=false,fordelningGeneration=0,fordelningData=null;');
assert(start>0,'avsnittet finns i den byggda sidan');
const ctx={esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),currentCostMonth:()=>'2026-10'};
vm.createContext(ctx);const SCHEMAS=vm.runInContext(source+';FORDELNING_SCHEMAS',ctx);
assert.strictEqual(JSON.stringify(SCHEMAS['besluta.args'].required),'["p_id","p_beviljat"]','kontraktet är inbäddat');
assert.strictEqual(JSON.stringify(SCHEMAS['sank.args'].required),'["p_id","p_nytt"]','kontraktet är inbäddat');
const J=o=>JSON.parse(JSON.stringify(o));
const ID='7a0c0000-0000-4000-8000-000000000180',P='7a0c0000-0000-4000-8000-0000000000aa';
const vantar={id:ID,manad:'2026-10-01',begart_sek:300,motivering:'Två projekt <script>x</script> behöver mer bygge.',status:'vantar',beviljat_sek:null};

// Läge och tak
const s=ctx.fordelningStatusHtml({manad:'2026-10-01',lage:'skugga',skuggaTill:'2026-11-27',grundtak:1000,
 begaran:[{manad:'2026-10-01',status:'beviljad',beviljat_sek:200},{manad:'2026-09-01',status:'beviljad',beviljat_sek:500},{manad:'2026-10-01',status:'avslagen',beviljat_sek:0}]});
assert(s.includes('Skuggläge till 2026-11-27')&&s.includes('flyttar inga pengar'),'skuggläget visas med datum');
assert(s.includes('1 200 kr')&&s.includes('200 kr beviljat'),'taket är grundtak plus den här månadens beviljade belopp, inte förra månadens');
const okand=ctx.fordelningStatusHtml({manad:'2026-10-01',lage:null,grundtak:NaN,begaran:null});
assert(okand.includes('kunde inte läsas')&&okand.includes('okänt')&&!okand.includes('0 kr'),'okänt läge och tak visas som okänt, aldrig noll');

// Begäran
const b=ctx.fordelningBegaranHtml([vantar],'2026-10-01');
assert(b.includes('data-fd-besluta="'+ID+'"')&&b.includes('max="300"')&&b.includes('value="hela"')&&b.includes('value="belopp"')&&b.includes('value="avsla"'),'en väntande begäran har Bevilja, Bevilja beloppet och Avslå');
assert(!b.includes('<script>')&&b.includes('&lt;script&gt;'),'motiveringen escapas');
assert(!ctx.fordelningBegaranHtml([{...vantar,manad:'2026-09-01'}],'2026-10-01').includes('data-fd-besluta'),'en tidigare månads begäran kan inte beviljas');
const bev=ctx.fordelningBegaranHtml([{...vantar,status:'beviljad',beviljat_sek:200,ursprungligt_beviljat_sek:200}],'2026-10-01');
assert(bev.includes('data-fd-sank="'+ID+'"')&&bev.includes('max="199"')&&!bev.includes('data-fd-besluta'),'ett beviljat belopp kan bara sänkas');
assert(!ctx.fordelningBegaranHtml([{...vantar,status:'avslagen',beviljat_sek:0}],'2026-10-01').includes('data-fd-sank'),'ett avslag kan inte sänkas');
assert(ctx.fordelningBegaranHtml(null,'2026-10-01').includes('okänt'),'läsfel är okänt');
assert(ctx.fordelningBegaranHtml([],'2026-10-01').includes('inte begärt'),'ingen begäran är ett känt tomt läge');

// Argumenten
assert.deepStrictEqual(J(ctx.fordelningArgs('besluta',ID,'hela','5','',300)),{p_id:ID,p_beviljat:300,p_kommentar:null},'Bevilja ger hela det begärda');
assert.deepStrictEqual(J(ctx.fordelningArgs('besluta',ID,'avsla','250',' nej ',300)),{p_id:ID,p_beviljat:0,p_kommentar:'nej'},'Avslå ger 0');
assert.strictEqual(ctx.fordelningArgs('besluta',ID,'belopp','301','',300),null,'aldrig mer än det begärda');
assert.strictEqual(ctx.fordelningArgs('besluta',ID,'belopp','x','',300),null,'ogiltigt belopp');
assert.deepStrictEqual(J(ctx.fordelningArgs('sank',ID,'','50','',200)),{p_id:ID,p_nytt:50,p_kommentar:null},'sänkning');
assert.strictEqual(ctx.fordelningArgs('sank',ID,'','200','',200),null,'en sänkning kan inte höja eller behålla beloppet');

// Förslag och skuggjämförelse
const namn=new Map([[P,'Offert<mallar>']]);
const f={id:'f1',manad:'2026-10-01',version:1,lage:'skugga',summa_sek:150,tak_sek:1000,risk_beslut:'godkand',
 poster:[{project_id:P,belopp_sek:150,motivering:'Verifierad intäkt 99 kr.'}],sammanfattning:'Rad 1\nRad 2'};
const fh=ctx.fordelningForslagHtml([f],[{forslag_id:'f1',beslut:'andrad',motivering:'Mindre till bygge.'}],namn);
assert(fh.includes('Skugga')&&fh.includes('150 kr</strong> av 1 000 kr')&&fh.includes('Riskkontrollen godkände')&&fh.includes('Boarden ändrade: Mindre till bygge.'),'förslaget visar summa, tak, risk och boardens beslut');
assert(fh.includes('Offert&lt;mallar&gt;'),'projektnamnet escapas');
assert(ctx.fordelningForslagHtml([{...f,poster:[]}],[],namn).includes('Inga projekt fick pengar')&&ctx.fordelningForslagHtml([{...f,poster:[]}],[],namn).includes('Boarden har inte beslutat'),'ett tomt förslag utan beslut');
assert(ctx.fordelningForslagHtml(null,[],namn).includes('okänt'),'läsfel är okänt');
const sk=ctx.fordelningSkuggaHtml([f],[{forslag_id:'f1',project_id:P,forbrukat_sek:120,intakt_sek:99,leveranser:2}],namn);
assert(sk.includes('120 kr')&&sk.includes('99 kr')&&sk.includes('<td>2</td>'),'utfallet står bredvid förslaget');
assert(ctx.fordelningSkuggaHtml([f],[],namn).includes('Inget utfall mätt än'),'saknat utfall visas som ej mätt, inte som noll');
assert(ctx.fordelningSkuggaHtml([{...f,poster:[]}],[],namn).includes('Inget att jämföra'),'inget att jämföra');
assert(ctx.fordelningSkuggaHtml([f],null,namn).includes('okänd'),'läsfel är okänt');

// Sidan anropar bara de kontrakterade RPC:erna
assert(html.includes("sb.rpc('zeus_budget_besluta',args)")&&html.includes("sb.rpc('zeus_budget_sank',args)")&&html.includes('id="card-fordelning"'),'rutan och anropen finns i sidan');
console.log('PASS 180: läge och tak, begäran med Bevilja/Avslå/Sänk, förslag med beslut, skuggjämförelse, okänt som okänt');
