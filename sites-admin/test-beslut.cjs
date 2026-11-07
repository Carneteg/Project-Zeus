// 183: beslutskön. Bara en väntande fråga har Ja och Nej, text från Claude tolkas aldrig som HTML,
// okänt visas som okänt och svaret följer kontraktet.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(__dirname+'/index.html','utf8');
const start=html.indexOf('const BESLUT_SCHEMAS=');
assert(start>0,'avsnittet finns i den byggda sidan');
const source=html.slice(start,html.indexOf('async function loadBeslut',start)).replace(/^let beslutBusy.*$/m,'var beslutBusy=false,beslutGeneration=0,beslutRader=null,beslutLaddar=false;');
const ctx={esc:s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])),
 uxChip:(l,t)=>'<span class="ux-chip ux-'+l+'">'+t+'</span>'};
vm.createContext(ctx);const SCHEMAS=vm.runInContext(source+';BESLUT_SCHEMAS',ctx);
assert.strictEqual(JSON.stringify(SCHEMAS['svara.args'].required),'["p_id","p_svar"]','kontraktet är inbäddat');
const ID='7a0c0000-0000-4000-8000-000000000183',NU=Date.parse('2026-10-30T20:00:00Z');
const fraga={id:ID,typ:'merge_pr',rubrik:'Merga #351 <b>nu</b>',forklaring:'Beslutskön <script>x</script> i Kommandobryggan.',
 vid_ja:'PR:en mergas när CI är grön.',vid_nej:'PR:en lämnas öppen.',kostnad_sek:null,pr_nummer:351,migration:null,
 lank:'https://github.com/Carneteg/Project-Zeus/pull/351',fragat_av:'claude',status:'vantar',kommentar:null,resultat:null,
 skapad_at:'2026-10-30T19:50:00Z',besvarad_at:null,verkstalld_at:null};

const v=ctx.beslutHtml([fraga],NU);
assert(v.includes('data-beslut-form="'+ID+'"')&&v.includes('value="ja"')&&v.includes('value="nej"'),'en väntande fråga har Ja och Nej');
assert(!v.includes('<script>')&&v.includes('&lt;script&gt;')&&v.includes('&lt;b&gt;nu&lt;/b&gt;'),'rubrik och förklaring escapas');
assert(v.includes('Om du säger ja')&&v.includes('PR:en mergas när CI är grön.')&&v.includes('Visa detaljer (#351)'),'vad ja och nej leder till, och detaljerna');
const ja=ctx.beslutHtml([{...fraga,status:'ja',besvarad_at:'2026-10-30T19:55:00Z',kommentar:'Kör'}],NU);
assert(!ja.includes('data-beslut-form')&&ja.includes('Verkställs')&&ja.includes('Kör'),'ett ja har inga knappar och visar att det verkställs');
const klar=ctx.beslutHtml([{...fraga,status:'verkstalld',besvarad_at:'2026-10-30T19:55:00Z',verkstalld_at:'2026-10-30T19:58:00Z',resultat:'PR #351 mergad som 0db4d2c.'}],NU);
assert(klar.includes('Inga frågor väntar på dig')&&klar.includes('Senaste besluten (1)')&&klar.includes('mergad som 0db4d2c'),'det verkställda ligger under senaste besluten');
const gammal=ctx.beslutHtml([{...fraga,status:'nej',besvarad_at:'2026-10-01T10:00:00Z'}],NU);
assert(!gammal.includes('Senaste besluten'),'avslutat äldre än sju dygn visas inte');
assert(ctx.beslutHtml(null,NU).includes('kunde inte läsas'),'läsfel är okänt, aldrig en tom kö');
assert(!ctx.beslutHtml([{...fraga,lank:'https://evil.example/x'}],NU).includes('evil.example'),'bara länkar till repot');
assert.deepStrictEqual(JSON.parse(JSON.stringify(ctx.beslutArgs(ID,'ja','  Kör  '))),{p_id:ID,p_svar:'ja',p_kommentar:'Kör'},'kommentaren trimmas');
assert.strictEqual(ctx.beslutArgs(ID,'nej','').p_kommentar,null,'tom kommentar är null');
assert(html.includes("sb.rpc('zeus_agarbeslut_svara',args)")&&html.includes("sb.from('zeus_agarbeslut')"),'sidan anropar bara det kontrakterade');
console.log('PASS 183: beslutskön med Ja/Nej, escaping, okänt som okänt, kontrakterade anrop');

const fulltext=Array.from({length:9},(_,i)=>`${i+1}. Fråga ${i+1}: `+'x'.repeat(700)+` ${i+1}: bekräfta`).join('\n')+'<script>unsafe</script>';
const full=ctx.beslutHtml([{...fraga,detaljer:fulltext}],NU);
for(let i=1;i<=9;i++)assert(full.includes(`${i}: bekräfta`),'alla nio bekräftelser syns');
assert(full.includes('&lt;script&gt;unsafe&lt;/script&gt;')&&!full.includes('<script>unsafe</script>'),'fulltext HTML-escapas');
