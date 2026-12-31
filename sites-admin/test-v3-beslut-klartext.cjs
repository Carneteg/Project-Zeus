// Kommandobryggan v3, Beslutskön: korten i klartext (Tobias 2026-12-08: "det är omöjligt för mig att förstå detta").
// Varje kort ska gå att besluta från på några sekunder: en rubrik som säger vad det gäller, en mening om varför,
// Zeus rekommendation och vad Ja och Nej leder till. Hashar, länkar, ID:n och PR-nummer står bara i Detaljer,
// där originaltexten också står oförändrad. Raderna nedan är verkliga frågor ur G0 (8 dec 2026). Kör den byggda
// sidan i en vm med en låtsasklient, som test-v3-beslut-kort.cjs.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const ctx = { createClient: () => ({ auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: () => ({}), rpc: async () => ({}) }),
  document: { getElementById: () => ({ addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} }, setAttribute() {}, querySelector: () => null, querySelectorAll: () => [] }), addEventListener() {}, hidden: false, title: '', activeElement: null, body: { appendChild() {} }, createElement: () => ({ setAttribute() {}, classList: { add() {} } }) },
  window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: () => true, fetch: async () => ({ ok: false }),
  URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
vm.createContext(ctx);
vm.runInContext(kod + ';this.klar=beslutKlartext;this.vidNej=vidNejText;this.kort=beslutKort;this.detalj=beslutDetaljHtml;this.satt=(id,rad)=>beslutVid.set(id,{ja:rad.vid_ja,nej:rad.vid_nej,detaljer:"",rad});', ctx);

const RADER = [
{
"fragat_av": "cockpit_atgard",
"bunt": "cockpit272:1436:8d3ef2b473e395c0035eda9c61fdf6fdfc8cbd13",
"pr_nummer": 1436,
"rubrik": "Skyddad merge: #1436 CI-basbild: databaskedjans bas byggs en gång per körning",
"forklaring": "Exakt kodversion: 8d3ef2b473e395c0035eda9c61fdf6fdfc8cbd13\nCI: https://github.com/Carneteg/Project-Zeus/commit/8d3ef2b473e395c0035eda9c61fdf6fdfc8cbd13/checks\nRiskbaserad verifiering:681-v1, riskklass kritisk (ditt ja kan ges före det fullständiga kvalitetsbeviset, 316; mergen godtas först med giltig kvalitet på denna head, också isolerad provning och rollback)\nFrivillig AI-granskning: ej utförd\nÅtgärd: https://github.com/Carneteg/Project-Zeus/pull/1436",
"rekommendation": "Läs underlaget och svara. Merga inte förrän Cockpit visar giltigt kvalitetsbevis (isolerad provning och rollback) för denna head.",
"vid_ja": "Ditt ja sparas för denna head. Mergen väntar på giltigt kvalitetsbevis (isolerad provning och rollback); Cockpit visar när du kan merga. Ingen automatmerge eller produktionsmigration startas.",
"vid_nej": "Ingen merge beställs. Zeus hanterar ditt avslag och bevarar underlaget.",
"projekt": null
},
{
"fragat_av": "cockpit_atgard",
"bunt": "cockpit272:1442:a7220f9034191fe211e562c3cd026838f1a93718",
"pr_nummer": 1442,
"rubrik": "Skyddad merge: #1442 AGARBESLUT: produktförslagets ja ersätter planens ja (433)",
"forklaring": "Exakt kodversion: a7220f9034191fe211e562c3cd026838f1a93718\nCI: https://github.com/Carneteg/Project-Zeus/commit/a7220f9034191fe211e562c3cd026838f1a93718/checks\nRiskbaserad verifiering:681-v1, riskklass lag\nFrivillig AI-granskning: https://github.com/Carneteg/Project-Zeus/pull/1442#pullrequestreview-6244449987\nÅtgärd: https://github.com/Carneteg/Project-Zeus/pull/1442",
"rekommendation": "Läs underlaget och merga själv om du godkänner ändringen.",
"vid_ja": "Ditt ja sparas för denna head. Du utför mergen själv i GitHub. Ingen automatmerge eller produktionsmigration startas.",
"vid_nej": "Ingen merge beställs. Zeus hanterar ditt avslag och bevarar underlaget.",
"projekt": null
},
{
"fragat_av": "zeus",
"bunt": "utredning269:20ff5fa2-426d-45aa-8a11-0e95c9a205b4",
"kategori": "riktning",
"rubrik": "Utredning behöver ditt beslut: QA gav inget giltigt prov på två försök för Framhäv billigaste 3-timmarsblocket i timlistan",
"forklaring": "Ärende 20ff5fa2-426d-45aa-8a11-0e95c9a205b4. 2 misslyckade försök. Utredningen gav inget godkänt resultat inom försöksgränsen.",
"rekommendation": "Prioritera manuell rättning av Codex och nytt testbevis. Ingen automatisk omkörning eller utökad försöksgräns.",
"vid_ja": "Ditt prioriteringsbeslut sparas. Åtgärden behöver sedan genomföras manuellt; inga uppdrag, modellförsök eller budgetändringar startas av svaret.",
"vid_nej": "Ärendet och beroende arbete står kvar stoppade; inga nya modellförsök.",
"projekt": "Elpriskollen"
},
{
"fragat_av": "stoppvakt",
"rubrik": "Zeus har stannat: Del 1: Framhäv billigaste 3-timmarsblocket i timlistan Raderna i dygnets billigaste 3-timmarsblock (billigasteBlock) märks ut synligt i ol.t",
"forklaring": "Rekommendation: Nej – avfärda och be Claude utreda.\nVarför: Felet ligger i uppdraget och försvinner inte av att köra igen. Svara ja bara om orsaken har rättats.\nFel: Bygget stoppades: växeln HTTP 403 : \nKostnad hittills: 3.46 kr.",
"rekommendation": "Nej – avfärda och be Claude utreda",
"vid_ja": "Zeus kör uppdraget igen (som Kör igen i felkön). Tidigare kostnad ligger kvar.",
"vid_nej": "Uppdraget avfärdas (som Avfärda i felkön). En byggorder som hör till det stoppas.",
"projekt": "Elpriskollen"
},
{
"fragat_av": "tidsestimat",
"bunt": "tidsestimat:6d8f06ac-8bd8-49dc-9570-92fe20ff4474",
"rubrik": "Del 1 väntar på ditt ja till tiden: Skript i index.html som hämtar och tolkar data från HaV och SMHI, med prov mot inspelade svar",
"forklaring": "Rekommendation: Ja – godkänn 35 min.\nVarför: anthropic/claude-sonnet-5-5 väntas behöva 35 min. Kostnaden väntas bli 9.70 kr.\nVid ja körs delen med högst 42 min.\nOrder 2edffd4e-f162-4cf5-b549-13d58257cb2d. Kvar av budgeten: 99999999 kr.",
"rekommendation": "Ja – godkänn 35 min",
"vid_ja": "Claude genomför rekommendationen och kör delen igen.",
"vid_nej": "Delen står still; inget körs.",
"projekt": "Dagens vattenstånd och badtemperatur vid tre svenska badplatser"
},
{
"fragat_av": "korningstak",
"rubrik": "Del 2 stoppad vid kostnadstak: v3 nyckelvy: Kontrollera ger synlig återkoppling per rad (#510)",
"forklaring": "Försöket stoppades vid kostnadstaket (5.87 kr) med anthropic/claude-sonnet-5-5. Kostnad 7.13 kr.\nOrder 4a1f3fbb-f99d-4174-8d8a-c5d4f372506d. Kvar av budgeten: 14.5557 kr.",
"rekommendation": "Kör igen: förbedömningen ser försöket och väljer nästa steg i trappan.",
"vid_ja": "Claude genomför rekommendationen och kör delen igen.",
"vid_nej": "Delen står still; inget körs.",
"projekt": "Zeus"
},
{
"fragat_av": "merge_vakt",
"bunt": "merge_vakt:612",
"rubrik": "Merge utanför verkställaren: PR #612",
"forklaring": "Rekommendation: Nej – låt Claude utreda, om du inte själv gjorde eller bad om ändringen.\nVarför: PR #612 mergades till main (7aabcce) av Carneteg utan ett verkställt ja i beslutskön.",
"rekommendation": "Nej – låt Claude utreda, om du inte själv gjorde eller bad om ändringen",
"vid_ja": "Känt och godkänt i efterhand. Inget görs; svaret sparas som kvitto.",
"vid_nej": "Claude utreder vem som gjorde ändringen och vad den påverkar och föreslår återställning i en ny fråga. Inget återställs utan ditt ja.",
"projekt": null
},
{
"fragat_av": "projektpuls",
"bunt": "projektpuls:avst:6896e8f0-cf85-4134-8551-5ffa2c65547d",
"rubrik": "Osäker modellkostnad att stämma av: 0.1805 kr (xiaomi_mimo/mimo-v2.6-pro)",
"forklaring": "Ett modellanrop 2026-11-26 15:07 fick inget säkert kvitto. Vet du det exakta beloppet: select zeus_avstamning_agare_401('6896e8f0-cf85-4134-8551-5ffa2c65547d', <belopp>).",
"rekommendation": "Ja, om du inte har ett exakt belopp från leverantören: reservationen är den övre gränsen.",
"vid_ja": "Hela reservationen bokförs som kostnad, spärren hävs och modellen provas igen med ett kontrollprov.",
"vid_nej": "Ingenting bokförs; du stämmer av med exakt belopp med zeus_avstamning_agare_401 när du vet det.",
"projekt": null
}
];
const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const JARGONG = /[0-9a-f]{8}-[0-9a-f]{4}-|\b[0-9a-f]{40}\b|https?:|\bhead\b|automatmerge|produktionsmigration|Skyddad merge|Utredning behöver|\bQA\b|felkön|anthropic\/|xiaomi_mimo|zeus_[a-z_]+\d*|\(\d{3}\)|#\d{3,}/i;
const klara = RADER.map((a) => ctx.klar({ rubrik: a.rubrik, beskrivning: a.forklaring, projekt: a.projekt }, a));

// 1. Inget kort visar hashar, länkar, ID:n, PR-nummer eller kända fackord i rubrik, varför, rekommendation, ja eller nej.
klara.forEach((k, i) => {
  for (const f of ['rubrik', 'varfor', 'rek', 'ja', 'nej']) assert.ok(!JARGONG.test(k[f]), RADER[i].rubrik.slice(0, 40) + ' – ' + f + ': ' + k[f]);
  assert.ok(k.rubrik && k.varfor && k.ja && k.nej, 'rubrik, varför, ja och nej finns: ' + k.rubrik);
  assert.ok(k.typ !== 'allman', 'korttypen känns igen: ' + RADER[i].rubrik.slice(0, 40));
});

// 2. De tre korten från Tobias skärmbild 8 dec, i den form han godkände.
const [k1436, k1442, kqa] = klara;
assert.strictEqual(k1442.rubrik, 'Godkänn ändring i Zeus – regler: produktförslagets ja ersätter planens ja');
assert.match(k1442.varfor, /rör Zeus regler/);
// Granskning #1450: originalet säger att ägaren själv utför mergen och att ingen automatmerge startar.
assert.match(k1442.ja, /Du lägger sedan själv in ändringen/);
assert.match(k1442.ja, /Inget läggs in automatiskt/);
assert.ok(!/^Ja\b/.test(k1442.rek), 'Zeus rekommendation är neutral, som i databasen: ' + k1442.rek);
assert.strictEqual(k1442.nej, 'Ändringen läggs inte in. Underlaget sparas.');
assert.match(k1436.rek, /Lägg inte in den förrän/);
assert.match(k1436.ja, /när du kan lägga in den\. Inget läggs in automatiskt/);
assert.match(k1436.varfor, /hög risk/);
assert.match(k1436.ja, /går att ta tillbaka/);
assert.strictEqual(kqa.rubrik, 'Elpriskollen: ”Framhäv billigaste 3-timmarsblocket i timlistan” blev inte godkänd');
assert.match(kqa.varfor, /två gånger.*Zeus försöker inte igen utan ditt besked/);
assert.match(kqa.ja, /inget startar av sig självt/);
assert.match(kqa.rek, /^Ja/);

// 3. Tekniken finns under Detaljer: PR-nummer, kodversion, testlänk, granskning, ärende.
const d = (k) => Object.fromEntries(k.detaljer.map((x) => [x.l, x.v]));
assert.strictEqual(d(k1442)['PR-nummer'], '#1442');
assert.strictEqual(d(k1442)['Kodversion'], 'a7220f9034191fe211e562c3cd026838f1a93718');
assert.match(d(k1442)['Testresultat'], /\/checks$/);
assert.match(d(k1442)['Granskning'], /pullrequestreview/);
assert.strictEqual(d(kqa)['Ärende'], '20ff5fa2-426d-45aa-8a11-0e95c9a205b4');

// 4. Kortet visar klartexten och rekommendationen; lådan Detaljer visar tekniken och originaltexten oförändrad.
const rad = { kalla: 'agarbeslut', id: U(1), niva: 'zeus', project_id: null, projekt: null, rubrik: RADER[1].rubrik, beskrivning: RADER[1].forklaring, prioritet: 'normal', forfaller_at: null, belopp_sek: null, skapad_at: '2026-12-08T16:16:00+00:00' };
ctx.satt(U(1), RADER[1]);
const h = ctx.kort(rad);
assert.ok(h.includes('<h2>Godkänn ändring i Zeus – regler: produktförslagets ja ersätter planens ja</h2>'), 'rubriken i klartext');
assert.ok(h.includes('<b>Zeus rekommenderar:</b>') && h.includes('<b>Ja betyder:</b> Ditt ja sparas. Du lägger sedan själv in'), 'rekommendation och ja i klartext');
assert.ok(!/a7220f90|https:|Skyddad merge/.test(h), 'kortet har ingen hash, länk eller gammal rubrik');
const lada = ctx.detalj(rad);
assert.ok(lada.includes('Teknisk information') && lada.includes('a7220f9034191fe211e562c3cd026838f1a93718'), 'kodversionen står i Detaljer');
assert.ok(lada.includes('href="https://github.com/Carneteg/Project-Zeus/pull/1442"'), 'länken till ändringen står i Detaljer');
assert.ok(lada.includes('Frågan i originaltext') && lada.includes('Skyddad merge: #1442 AGARBESLUT'), 'originaltexten står oförändrad i Detaljer');
assert.ok(lada.includes('<b>Rekommendation:</b> Läs underlaget och merga själv om du godkänner ändringen.'), 'originalets rekommendation står i Detaljer');

// 5. En okänd korttyp: ID:n och länkar städas bort, men frågan finns kvar; en tom översättning faller tillbaka på originalet.
const okand = ctx.klar({ rubrik: 'Ny sorts fråga om ' + U(9), beskrivning: 'Se https://example.com/x för order ' + U(9) + '.' }, { rubrik: 'Ny sorts fråga om ' + U(9), vid_ja: 'Mergen görs.', vid_nej: 'Inget.' });
assert.strictEqual(okand.typ, 'allman');
assert.ok(!okand.rubrik.includes(U(9)) && okand.rubrik.startsWith('Ny sorts fråga'), okand.rubrik);
assert.strictEqual(okand.ja, 'Mergen görs.', 'texten städas men ändras inte i övrigt');
assert.strictEqual(ctx.klar({ rubrik: U(3) }, null).rubrik, U(3), 'en rubrik som bara är ett ID visas hellre än tomt');
// Granskning #1450: 335:s utredningsfråga (kategori konto, samma bunt) behåller sin egen åtgärd och sitt eget ja.
const k335 = ctx.klar({ rubrik: 'Utredningen kan inte välja modell: Del 2 i Zeus', beskrivning: 'Ärende ' + U(5) + '. Krediterna är slut.', projekt: null },
  { bunt: 'utredning269:' + U(5), kategori: 'konto', rubrik: 'Utredningen kan inte välja modell: Del 2 i Zeus', forklaring: 'Ärende ' + U(5) + '. Krediterna är slut.',
    rekommendation: 'Fyll på krediterna hos leverantören, eller pausa leverantören. Ett ja ändrar ingenting av sig självt.',
    vid_ja: 'Ditt beslut sparas. Provet, påfyllningen eller pausen görs i Kommandobryggan eller hos leverantören; inga uppdrag, modellanrop eller budgetändringar startas av svaret.', vid_nej: 'Ärendet står kvar.' });
assert.strictEqual(k335.rek, 'Fyll på krediterna hos leverantören, eller pausa leverantören. Ett ja ändrar ingenting av sig självt.');
assert.match(k335.ja, /gör du i Kommandobryggan eller hos leverantören/);
assert.ok(!/rätta det för hand|Zeus har fastnat/.test(k335.rek + k335.ja + k335.rubrik), 'ingen standardtext för riktning');
// 6. Överlämningsvakten (476), Tobias 2026-12-19 om korten "Överlämning behöver ditt beslut": "det här säger mig inget alls".
// Databasens kort säger bara "Ärende <id>"; PR, titel, skrivare och datum läses ur ärendet (verkliga rader ur G0, 18 dec).
const O476 = (ref, extra) => ({ typ: 'ovrigt', fragat_av: 'zeus', kategori: 'riktning', bunt: 'overlamning476:' + ref, rubrik: 'Överlämning behöver ditt beslut',
  forklaring: 'Ärende ' + ref, rekommendation: 'Prioritera manuell uppföljning.', vid_ja: 'Följ upp manuellt.', vid_nej: 'Arbetet väntar.', ...extra });
const k1582 = ctx.klar({ rubrik: 'Överlämning behöver ditt beslut', beskrivning: 'Ärende ' + U(7) },
  O476(U(7), { _overlamning: { pr: 1582, titel: 'Neka betalningsaktivering när projekt, konto och miljö inte är styrkta', rubrik: 'Följ upp PR utan rörelse',
    gren: 'codex/stripe-aktiveringssparr-20261214', skrivare: 'codex', senast: '2026-12-16T06:30:12+00:00' } }));
assert.strictEqual(k1582.typ, 'overlamning');
assert.strictEqual(k1582.rubrik, 'Codex ändring står still: ”Neka betalningsaktivering när projekt, konto och miljö inte är styrkta”');
assert.match(k1582.varfor, /^Codex har lämnat över arbetet för kontroll, och det har inte rört sig sedan den 16 dec\./);
assert.match(k1582.rek, /länken finns under Detaljer/);
assert.match(k1582.rek, /Svaret här startar ingenting/);
// Granskningsfälla (41a): ja får inte lova mer än databasens "Följ upp manuellt." – inget startar.
assert.match(k1582.ja, /Inget startar av sig självt/);
assert.strictEqual(d(k1582)['PR-nummer'], '#1582');
assert.strictEqual(d(k1582)['Ändringen på GitHub'], 'https://github.com/Carneteg/project-zeus/pull/1582');
assert.strictEqual(d(k1582)['Gren'], 'codex/stripe-aktiveringssparr-20261214');
assert.strictEqual(d(k1582)['Ärende'], U(7));
const k1584 = ctx.klar({ rubrik: 'Överlämning behöver ditt beslut' }, O476(U(8), { _overlamning: { pr: 1584, titel: '458 · Pröva kundproblem och aktivering i produktförslag', skrivare: 'codex', senast: '2026-12-14T15:55:28+00:00' } }));
assert.strictEqual(k1584.rubrik, 'Codex ändring står still: ”Pröva kundproblem och aktivering i produktförslag”');
// Kunde ärendet inte läsas blir kortet ändå begripligt, och OM-varianten säger att kvittensen saknas.
const utan = ctx.klar({ rubrik: 'OM har inte kvitterat överlämningen' }, O476(U(9), { rubrik: 'OM har inte kvitterat överlämningen' }));
assert.strictEqual(utan.rubrik, 'En agents överlämning står still: ett arbete');
assert.match(utan.varfor, /driftansvarig har inte bekräftat/);
assert.ok(!/länken/.test(utan.rek), 'ingen länk utlovas när PR saknas: ' + utan.rek);
for (const k of [k1582, k1584, utan]) for (const f of ['rubrik', 'varfor', 'rek', 'ja', 'nej']) assert.ok(!JARGONG.test(k[f]), f + ': ' + k[f]);
// 497 (#1720): databasens kort säger själv vad ett ja startar, och visas som det är.
const N497 = { bunt: 'utredning269:' + U(11), kategori: 'nyckel', rubrik: 'En nyckel behövs: Zeus har stannat', risk: 'Ärendet och det som väntar på det står still. Resten av Zeus arbetar vidare.',
  forklaring: 'Zeus kan inte arbeta vidare eftersom en nyckel till en AI-leverantör saknas eller nekas.', rekommendation: 'Ja – öppna Nycklar, rätta eller lägg till nyckeln och svara sedan ja.',
  vid_ja: 'Zeus lägger ärendet hos Claude, som kontrollerar kopplingen och kör om det som stod still.', vid_nej: 'Zeus lägger ärendet hos Claude, som löser det utan din åtgärd eller stänger det. Du får inte frågan igen.' };
const k497 = ctx.klar({ rubrik: N497.rubrik, projekt: 'Elpriskollen' }, N497);
assert.strictEqual(k497.rubrik, 'Elpriskollen: En nyckel behövs: Zeus har stannat');
assert.match(k497.varfor, /saknas eller nekas\. Ärendet och det som väntar/);
assert.strictEqual(k497.ja, N497.vid_ja);
const k497o = ctx.klar({ rubrik: 'x' }, O476(U(12), { rubrik: 'Tre granskningar utan godkännande: PR #1705', forklaring: 'Tre granskningsrundor har gått utan godkännande av PR #1705. Skälen står i https://github.com/Carneteg/Project-Zeus/pull/1705',
  risk: 'Bara den här ändringen står still. Inget i drift påverkas.', rekommendation: 'Ja – en sista runda. Säg nej om ändringen inte längre behövs.',
  vid_ja: 'Zeus lägger arbetet hos Claude, som rättar det som underkändes och begär en sista granskning.', vid_nej: 'Zeus lägger arbetet hos Claude, som stänger ändringen och skriver varför.',
  _overlamning: { pr: 1705, titel: 'Backa en ändring', skrivare: 'claude' } }));
assert.strictEqual(k497o.rubrik, 'Tre granskningar utan godkännande: ”Backa en ändring”');
assert.match(k497o.ja, /en sista granskning/);
const k497m = ctx.klar({ rubrik: 'x' }, O476(U(13), { rubrik: 'Lägg in en godkänd ändring: PR #1706', forklaring: 'PR #1706 är granskad.', rekommendation: 'Ja – lägg in ändringen på GitHub och svara sedan ja.',
  vid_ja: 'Zeus lägger arbetet hos Claude, som kontrollerar att ändringen är inlagd och stänger ärendet.', vid_nej: 'Zeus lägger arbetet hos Claude, som stänger ändringen och skriver varför.', _overlamning: { pr: 1706, titel: 'Drift-ja för 494' } }));
assert.match(k497m.rubrik, /^Lägg in en godkänd ändring: ”/);
assert.ok(!/underkän|sagt nej/.test(k497m.rubrik + k497m.varfor));
for (const k of [k497, k497o, k497m]) for (const f of ['rubrik', 'varfor', 'rek', 'ja', 'nej']) assert.ok(k[f] && !JARGONG.test(k[f]), f + ': ' + k[f]);
// 6b. Byggplanens fråga lovar inget nytt försök efter ett nej utan kommentar (Tobias 2026-12-23). Texten i databasen
// (senast 333) läses ur migrationen, så att provet faller om satsen ändras där utan att sidan följer med.
const sql333 = fs.readFileSync(path.join(__dirname, '../supabase/migrations/333_l_stadning.sql'), 'utf8');
const NEJ_PLAN = /'(Planen avslås\. Med en kommentar[^']*7 dagar\.)'/.exec(sql333)[1];
const nejPlan = ctx.vidNej(NEJ_PLAN);
assert.ok(!/7 dagar/.test(nejPlan) && nejPlan.length <= 200, nejPlan);
assert.match(nejPlan, /^Planen avslås\. Skriv i kommentaren vad som ska ändras.*Utan kommentar är det inte säkert att det kommer någon ny plan\.$/);
assert.strictEqual(ctx.vidNej('Inget sparas. Zeus frågar igen tidigast om 7 dagar.'), 'Inget sparas. Zeus frågar igen tidigast om 7 dagar.', 'andra kort rörs inte');
assert.strictEqual(ctx.vidNej(null), null);
// 7. ktLasOverlamning läser ärendet och PR-titeln med ägarens klient och hänger dem på kortets rad.
(async () => {
  const tabeller = { zeus_arende: [{ id: U(7), rubrik: 'Följ upp PR utan rörelse', pr_nummer: 1582, gren_476: 'codex/x', skrivare_476: 'codex', senast_sedd_at: '2026-12-16T06:30:12+00:00' }],
    zeus_agent_pr: [{ pr_nummer: 1582, titel: 'Neka betalningsaktivering' }] };
  const fragor = [];
  const ctx2 = { ...ctx, createClient: () => ({ ...ctx.createClient(), from: (t) => ({ select: (k) => ({ in: async (kol, v) => { fragor.push(t + ':' + kol); return { data: tabeller[t].filter((r) => v.includes(r[kol])), error: null }; } }) }) }) };
  vm.createContext(ctx2);
  vm.runInContext(kod + ';this.las=ktLasOverlamning;', ctx2);
  const rader = [O476(U(7), { id: U(1) }), { id: U(2), bunt: 'utredning269:' + U(3) }];
  await ctx2.las(rader);
  assert.deepStrictEqual(fragor, ['zeus_arende:id', 'zeus_agent_pr:pr_nummer']);
  assert.strictEqual(rader[0]._overlamning.titel, 'Neka betalningsaktivering');
  assert.strictEqual(rader[0]._overlamning.pr, 1582);
  assert.strictEqual(rader[1]._overlamning, undefined, 'andra kort rörs inte');
  // Felvägen: ett fel eller undantag från klienten lämnar raden orörd.
  for (const fel of [async () => ({ data: null, error: { message: 'nej' } }), async () => { throw new Error('nät'); }]) {
    const ctx3 = { ...ctx, createClient: () => ({ ...ctx.createClient(), from: () => ({ select: () => ({ in: fel }) }) }) };
    vm.createContext(ctx3); vm.runInContext(kod + ';this.las=ktLasOverlamning;', ctx3);
    const r = [O476(U(7), { id: U(1) })]; await ctx3.las(r);
    assert.strictEqual(r[0]._overlamning, undefined);
  }
  // Samma text i den rad som Beslutskön, Idag och Kartan läser.
  const ctx4 = { ...ctx, createClient: () => ({ ...ctx.createClient(), from: () => ({ select: () => ({ in: async () => ({ data: [{ id: U(1), vid_nej: NEJ_PLAN }], error: null }) }) }) }) };
  vm.createContext(ctx4); vm.runInContext(kod + ';this.las=lasAgarbeslutRader;', ctx4);
  assert.strictEqual((await ctx4.las([U(1)]))[0].vid_nej, nejPlan);
  // Ytor som läser raden själva går genom samma funktion.
  for (const f of ['41c-vantar.js', '53b-tidslinje.js', '65-agarvy.js']) assert.match(fs.readFileSync(path.join(__dirname, 'v3/src/js', f), 'utf8'), /vidNejText\(/, f);
  console.log('test-v3-beslut-klartext: ok');
})().catch((e) => { console.error(e); process.exit(1); });

