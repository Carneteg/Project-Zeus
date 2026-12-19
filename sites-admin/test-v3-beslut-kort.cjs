// Kommandobryggan v3, Beslutskön: kortet går att läsa på några sekunder (Tobias 2026-11-07: "för mycket information").
// Ett långt utlåtande från Styrelsen blir en etikett med rekommendationen (KÖR, ÄNDRA, VÄNTA, STOPPA) och en
// sammanfattning på högst cirka 220 tecken, avbruten vid ett ord med "…". En kort text visas som förut, och en text
// utan domsord får ingen etikett. Hela texten finns i Detaljer. Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const LANG = 'VÄNTA (WAIT). Idén har en tydlig köpare men inget belägg för betalvilja ännu, och kanalen är oprövad. '
  + 'Rådet vill se ett litet test först.\nRådets röster: Strategi VÄNTA, Ekonomi VÄNTA, Teknik KÖR, Risk VÄNTA.\n'
  + 'Signaler: tre konkurrenter, ingen tydlig nisch.\nBudget: bygge 0 kr, verktyg 200 kr, annonser 500 kr.\n'
  + 'Stoppvillkor: inga köp efter 30 dagar.\nTest 1: landningssida. Test 2: förköp. Test 3: intervjuer.\n'
  + 'Licens: MIT.\nEffort: M — en vecka\nTeknisk svårighet: Låg — statisk sida\nAffärspotential: Osäker — belägg saknas';

const ctx = { createClient: () => ({ auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: () => ({}), rpc: async () => ({}) }),
  document: { getElementById: () => ({ addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} }, setAttribute() {}, querySelector: () => null, querySelectorAll: () => [] }), addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {} }, createElement: () => ({ setAttribute() {}, classList: { add() {} } }) },
  window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: () => true, fetch: async () => ({ ok: false }),
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
vm.createContext(ctx);
vm.runInContext(kod + ';this.samman=beslutSammanfattning;this.kort=beslutKort;this.detalj=beslutDetaljHtml;', ctx);

// 1. Långt utlåtande från Styrelsen: etikett + högst ~220 tecken, inget av resten på kortet.
const s = ctx.samman(LANG);
assert.strictEqual(s.dom, 'VÄNTA', 'domsordet läses');
assert.strictEqual(s.kortad, true);
assert.ok(s.kort.length <= 221, 'sammanfattningen är högst 220 tecken plus …: ' + s.kort.length);
assert.ok(s.kort.startsWith('Idén har en tydlig köpare'), 'sammanfattningen börjar efter domsordet: ' + s.kort);
assert.ok(!/WAIT|Rådets röster|Stoppvillkor|Licens|Effort/.test(s.kort), 'resten av utlåtandet står inte på kortet');
const rad = { kalla: 'ide', id: U(1), niva: 'projekt', project_id: null, projekt: 'Mallbutik', rubrik: 'Mallbutik för frisörer', beskrivning: LANG, prioritet: 'normal', forfaller_at: null, belopp_sek: 500, skapad_at: '2026-11-07T10:00:00+00:00' };
const k = ctx.kort(rad);
assert.ok(k.includes('<span class="chip dom hog" title="Rekommendation">VÄNTA</span>'), 'etiketten visas');
assert.ok(!k.includes('Rådets röster') && !k.includes('Stoppvillkor') && !k.includes('Affärspotential'), 'kortet har bara sammanfattningen');
assert.ok(k.includes('Belopp:') && k.includes('data-beslut-detalj') && k.includes('href="#ideer/' + U(1) + '" data-ide-oppna="' + U(1) + '"') && !k.includes('href="#ideer"'), 'belopp, Detaljer och länken finns kvar; länken pekar på idén');
const d = ctx.detalj(rad);
for (const t of ['VÄNTA (WAIT).', 'Rådets röster', 'Stoppvillkor', 'Licens: MIT', 'Affärspotential: Osäker']) assert.ok(d.includes(t), 'Detaljer har hela texten: ' + t);
assert.ok(d.includes('beslut-fulltext'), 'hela texten behåller radbrytningarna');

// En mening längre än taket kapas vid ett ord med "…".
const enMening = 'KÖR (hög): ' + 'mycket '.repeat(60) + 'slut.';
const e = ctx.samman(enMening);
assert.strictEqual(e.dom, 'KÖR');
assert.ok(e.kort.endsWith('…') && e.kort.length <= 221 && /mycket…$/.test(e.kort), 'kapad vid ordgräns: ' + e.kort.slice(-20));
// Två korta meningar tas med när de ryms; förkortningar bryter inte meningen.
const tva = ctx.samman('STOPPA. Marknaden är t.ex. redan mättad. Ingen kanal finns. ' + 'Mer text här. '.repeat(30));
assert.strictEqual(tva.dom, 'STOPPA');
assert.strictEqual(tva.kort, 'Marknaden är t.ex. redan mättad. Ingen kanal finns.');
assert.ok(ctx.kort({ ...rad, beskrivning: 'STOPPA. Kort.' }).includes('chip dom fel'), 'STOPPA är röd');
assert.ok(ctx.kort({ ...rad, beskrivning: 'KÖR. Kort.' }).includes('chip dom dom-kor'), 'KÖR har egen färg');
assert.strictEqual(ctx.samman('**ÄNDRA (CHANGE)** — gör den mindre.').dom, 'ÄNDRA', 'markdown runt domsordet');

// 2. Kort text visas som förut.
const kort = 'Inget har hänt på 6 timmar. Planera nästa steg eller ge auktoritet.';
const ks = ctx.samman(kort);
assert.deepStrictEqual({ ...ks }, { dom: '', kort, kortad: false });
const kk = ctx.kort({ ...rad, kalla: 'agarbeslut', beskrivning: kort });
assert.ok(kk.includes('<p class="beslut-samman">' + kort + '</p>'), 'kort text oförändrad');

// 3. Text utan domsord: ingen etikett, men lång text kortas ändå.
const utan = 'Körningen av jobbet stannade. ' + 'Detaljer om felet följer här. '.repeat(20);
const u = ctx.samman(utan);
assert.strictEqual(u.dom, '', 'Kör… i en vanlig mening är inget domsord');
assert.strictEqual(u.kort, 'Körningen av jobbet stannade. Detaljer om felet följer här.');
assert.ok(!ctx.kort({ ...rad, beskrivning: utan }).includes('chip dom'), 'ingen etikett');
assert.strictEqual(ctx.samman('KÖRNING klar.').dom, '', 'ett längre ord är inget domsord');
assert.strictEqual(ctx.kort({ ...rad, beskrivning: null }).includes('beslut-samman'), false, 'ingen text, inget stycke');

// Kort utan egen Detaljer-knapp (godkännanden) får en när texten är förkortad.
const g = ctx.kort({ ...rad, kalla: 'godkannande', beskrivning: LANG });
assert.ok(g.includes('data-lev-godk="approved"') && g.includes('data-beslut-detalj'), 'godkännandet får Detaljer när texten är förkortad');
assert.ok(!ctx.kort({ ...rad, kalla: 'godkannande', beskrivning: kort }).includes('data-beslut-detalj'), 'kort text ger ingen extra knapp');
// Qodo #616 (2): en kort text där domsordet följs av en parentes räknas som förkortad, eftersom parentesen
// bara står i Detaljer. Kort utan egen Detaljer-knapp får då en.
const kval = 'KÖR (endast intern test). Bygg en enkel sida.';
const kq = ctx.samman(kval);
assert.strictEqual(kq.dom, 'KÖR');
assert.strictEqual(kq.kort, 'Bygg en enkel sida.');
assert.strictEqual(kq.kortad, true, 'parentesen efter domsordet syns bara i Detaljer');
for (const kalla of ['godkannande', 'bestallning', 'eskalering']) {
  const h = ctx.kort({ ...rad, kalla, beskrivning: kval });
  assert.ok(h.includes('data-beslut-detalj'), kalla + ': Detaljer finns när parentesen är borttagen');
}
assert.ok(ctx.detalj({ ...rad, beskrivning: kval }).includes('KÖR (endast intern test).'), 'Detaljer har parentesen');

// Qodo #616 (1): styrelseärendets kort (41b-styrelse.js byter raden mot svarsknapparna) behåller Detaljer, så att ett
// långt ärende går att läsa i sin helhet.
const st = { ...rad, kalla: 'styrelse', id: U(9), beskrivning: LANG, svar: 'board_requests' };
const sk = ctx.kort(st);
assert.ok(sk.includes('data-bst-svar="godkänd"') && sk.includes('data-bst-svar="avslagen"') && sk.includes('data-bst-svar="frågad"'), 'styrelsens svarsknappar');
assert.ok(sk.includes('data-beslut-detalj'), 'styrelseärendet har Detaljer');
assert.ok(sk.includes('chip dom hog') && !sk.includes('Rådets röster'), 'styrelseärendet visar bara sammanfattningen');
assert.ok(!sk.includes('Svara i nuvarande sida'), 'länken till gamla sidan är utbytt');
assert.ok(/data-beslut-detalj>Detaljer →<\/button><span class="dampad" role="status"><\/span><\/div><\/div><\/article>$/.test(sk), 'kortet är välformat');
const sd = ctx.detalj(st);
for (const t of ['Rådets röster', 'Stoppvillkor', 'Affärspotential: Osäker']) assert.ok(sd.includes(t), 'Detaljer för styrelseärendet har hela texten: ' + t);
console.log('test-v3-beslut-kort: ok');

const allQuestions=Array.from({length:9},(_,i)=>`${i+1}. Fråga: `+'x'.repeat(700)+` ${i+1}: bekräfta`).join('\n')+'<script>unsafe</script>';
vm.runInContext(`beslutVid.set('${U(999)}',{ja:'Spara',nej:'Avstå',detaljer:${JSON.stringify(allQuestions)}})`,ctx);
const fullCard=ctx.kort({...rad,id:U(999),kalla:'agarbeslut'});
for(let i=1;i<=9;i++)assert(fullCard.includes(`${i}: bekräfta`),'alla nio fullständiga frågor syns i v3');
assert(!fullCard.includes('<script>unsafe</script>')&&fullCard.includes('&lt;script&gt;unsafe&lt;/script&gt;'),'även v3 escaper fulltext');

// 327 L-a: byggplanens fråga säger i Detaljer att bara rubriken och början är databasens; andra frågor säger det inte.
const bp={...rad,id:U(998),kalla:'agarbeslut',rubrik:'Godkänn byggplanen för Prov (version 1) – repot lästes inte',
  beskrivning:'OBS: repot lästes inte (orsak: repo_saknas) – …\n\nZeus föreslår 2 delar för totalt 100 kr. Motivering: OBS: repot lästes'};
vm.runInContext(`beslutVid.set('${U(998)}',{ja:'Godkänn',nej:'Avslå',detaljer:'',byggplan:true})`,ctx);
const bpd=ctx.detalj(bp);
assert(bpd.includes('data-byggplan-kalla')&&bpd.includes('Bara rubriken och början kommer från databasen'),'byggplanens fråga förklarar vad som är databasens text');
assert(!ctx.detalj({...rad,id:U(997),kalla:'agarbeslut'}).includes('data-byggplan-kalla'),'andra frågor får ingen sådan rad');

// 332 ingår i samma obligatoriska klientkontroll.
require('./test-kort-baslinje-332.cjs');
require('./test-v3-satt-malprofil.cjs');
// CTA när baslinjen saknar underlag (Under huven → Projektfiler).
require('./test-v3-ladda-upp-underlag.cjs');

// Klartexten på korten (Tobias 2026-12-08) prövas i en egen fil som körs härifrån, så att Kontrakt inte behöver ändras.
require('./test-v3-beslut-klartext.cjs');
// Inkorgen (Tobias 2026-12-19, steg 3) prövas på samma sätt i en egen fil.
require('./test-v3-beslut-inkorg.cjs');
