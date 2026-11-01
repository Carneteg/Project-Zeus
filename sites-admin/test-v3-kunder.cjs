// Kommandobryggan v3 skiva 3c: Projekt → Kunder (utskick, avsändare, granskning, paus och svar).
// Samma regler som test-outreach.cjs: bara de två kontrakterade vyerna läses, utkast och svar escapas,
// knapparna följer kampanjens läge, varje skrivning kräver confirm(), gäller bara den visade raden,
// skickar exakt de kontrakterade argumenten och räknas klar först när svaret följer kontraktet.
// Ett oklart svar spärrar nya försök. Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const kalla = read('v3/src/js/51-kunder.js');

// Samma statustexter som nuvarande sida.
const varde = (src, namn) => vm.runInNewContext('(' + src.match(new RegExp('const ' + namn + '\\s*=\\s*(\\{[^\\n]*?\\});'))[1] + ')');
assert.deepEqual(varde(kalla, 'KUND_STATUS'), varde(read('src/js/13-outreach.js'), 'OUTREACH_STATUS'), 'statustexterna är desamma');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = '2026-11-01T15:00:00+00:00';
const avs = { namn: 'Tobias', foretag: 'Refraim AB', adress: 'En riktig postadress', doman: 'kontakt.example.se' };
const bas = { kampanj_id: U(1), project_id: U(9), projekt: 'Test AB', projekt_status: 'aktiv', status: 'vantar_granskning', dagstak: 10, forbrukat_sek: 0, budget_utskick_sek: 100, mottagare: 2, skickade: 0, svar: 0, avregistrerade: 0, created_at: T,
  malgrupp: { beskrivning: 'Byggföretag <b>' }, utkast: [{ amne: '<img onerror=bad>', text: 'Hej {{namn}} på {{foretag}} {{avregistrera}}' }, { amne: 'Två', text: 'b' }, { amne: 'Tre', text: 'c' }], avsandare: avs };
const svarRad = { svar_id: U(5), kampanj_id: U(1), projekt: 'Test AB', foretag: 'Kund AB', epost: 'info@example.se', utdrag: '<script>bad</script>', created_at: T, unibox_url: 'https://app.instantly.ai/unibox/123' };

function setup({ kampanjer = [structuredClone(bas)], svar = [structuredClone(svarRad)], version = { nycklar: 2, arbetsytor: 2, vaxel: 2, installningar: 2 }, rpc, lasFel = {}, bekrafta = () => true } = {}) {
  const noder = new Map(), anrop = [], lasningar = [], fragor = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', disabled: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const data = { zeus_utskick_status: kampanjer, zeus_utskick_svar_oppna: svar };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: (t) => {
      const q = { select: () => q, order: () => q, eq: () => q, limit: () => q,
        range: (a, b) => { lasningar.push([t, a, b]); return Promise.resolve(lasFel[t] ? { data: null, error: { message: 'saknas' } } : { data: (data[t] || []).slice(a, b + 1), error: null }); },
        then: (f, r) => Promise.resolve({ data: [], error: null }).then(f, r) };
      return q;
    },
    rpc: (n, a) => {
      if (n === 'zeus_contract_version') return Promise.resolve({ data: version, error: null });
      anrop.push([n, JSON.parse(JSON.stringify(a))]);
      return Promise.resolve(rpc ? rpc(n, a) : { data: null, error: { message: 'okänt' } });
    },
  };
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' },
    setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return bekrafta(t); }, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vyKunder=vyKunder;this.kundSkriv=kundSkriv;this.kundHanterat=kundHanterat;this.ritaKunder=ritaKunder;this.KUND_KONTRAKT=KUND_KONTRAKT;this.kundLage=()=>({kundVald,kundOsaker,kundUpptagen,kundSvarOsaker:[...kundSvarOsaker]});this.valj=(id)=>{kundVald=id;};', ctx);
  return { ctx, nod, anrop, lasningar, fragor, vy: () => nod('vy').innerHTML.replace(/ /g, ' ') };
}

(async () => {
  // Läsning: bara de två kontrakterade vyerna, utkast och målgrupp escapas, platshållarna står kvar.
  let s = setup();
  await s.ctx.vyKunder();
  let h = s.vy();
  assert.deepEqual([...new Set(s.lasningar.map((x) => x[0]))].sort(), ['zeus_utskick_status', 'zeus_utskick_svar_oppna']);
  assert(h.includes('&lt;img onerror=bad&gt;') && !h.includes('<img') && h.includes('Byggföretag &lt;b&gt;'), 'utkast och målgrupp escapas');
  assert(h.includes('{{avregistrera}}') && h.includes('{{namn}}'), 'platshållarna visas som de står');
  assert(h.includes('Väntar på din granskning') && h.includes('chip projekt'), 'projektnivå och status');
  assert(h.includes('href="#zeus/installningar"') && !h.includes('data-inst'), 'inställningarna länkas, dupliceras inte');
  assert(h.includes('href="#projekt/' + U(9) + '"'), 'länk till projektet');
  assert(h.includes('2 saker'), 'en kampanj att granska och ett svar räknas');
  console.log('PASS läser bara utskicksvyerna, escapar och länkar till Inställningar');

  // Knapparna följer läget; avsändare krävs före godkännande.
  for (const status of ['utkast', 'vantar_granskning', 'aktiv', 'pausad', 'avslutad']) {
    s = setup({ kampanjer: [{ ...bas, status }] }); await s.ctx.vyKunder(); h = s.vy();
    assert.equal(h.includes('data-kund-atgard="godkann"'), status === 'vantar_granskning', status);
    assert.equal(h.includes('data-kund-form="andring"'), status === 'vantar_granskning', status);
    assert.equal(h.includes('data-kund-atgard="pausa"'), status === 'aktiv', status);
    assert.equal(h.includes('data-kund-atgard="ateruppta"'), status === 'pausad', status);
    assert(!h.includes('data-kund-form="avsandare"'), 'avsändare redan satt');
  }
  s = setup({ kampanjer: [{ ...bas, avsandare: null }] }); await s.ctx.vyKunder(); h = s.vy();
  assert(/data-kund-atgard="godkann" data-kund-id="[^"]+" disabled data-kund-last/.test(h) && h.includes('data-kund-form="avsandare"'), 'godkänn låst utan avsändare');
  assert(/<details data-kund-details="avsandare">/.test(h), 'avsändarformuläret ligger i details');
  s = setup({ kampanjer: [{ ...bas, status: 'avslutad', avsandare: null }] }); await s.ctx.vyKunder();
  assert(!s.vy().includes('data-kund-form="avsandare"'), 'ingen avsändare för avslutad kampanj');
  console.log('PASS knapparna följer kampanjens läge och avsändaren krävs');

  // Exakta RPC:er och argument, efter bekräftelse, och omläsning efter bekräftat svar.
  const fall = [
    ['avsandare', { p_kampanj: U(1), p_namn: 'Tobias', p_foretag: 'Refraim AB', p_adress: 'Postadress 123', p_doman: 'kontakt.example.se' }, { kampanj_id: U(1), avsandare: 'satt' }, { avsandare: null }],
    ['granska', { p_kampanj: U(1), p_ok: true, p_kommentar: null }, { kampanj_id: U(1), status: 'aktiv' }, {}],
    ['granska', { p_kampanj: U(1), p_ok: false, p_kommentar: 'Ändra beskrivningen' }, { kampanj_id: U(1), status: 'utkast' }, {}],
    ['pausa', { p_kampanj: U(1), p_pausa: true }, { kampanj_id: U(1), status: 'pausad' }, { status: 'aktiv' }],
    ['pausa', { p_kampanj: U(1), p_pausa: false }, { kampanj_id: U(1), status: 'aktiv' }, { status: 'pausad' }],
  ];
  for (const [namn, args, svar, rad] of fall) {
    s = setup({ kampanjer: [{ ...bas, ...rad }], rpc: async () => ({ data: svar, error: null }) });
    await s.ctx.vyKunder(); const fore = s.lasningar.length;
    assert.equal(await s.ctx.kundSkriv(namn, args), true, namn);
    assert.deepEqual(s.anrop, [['zeus_utskick_' + namn, args]], namn + ': exakt anrop');
    assert.equal(s.fragor.length, 1, namn + ': bekräftelse'); assert(s.lasningar.length > fore, namn + ': läser om');
    if (namn === 'granska' && args.p_ok) assert(['Refraim AB', 'Dagstak: 10 mejl', 'Budget: 100 kr', 'Mottagare: 2', 'kontakt.example.se'].every((t) => s.fragor[0].includes(t)), 'godkännandet visar avsändare, budget och dagstak');
    // Nekad bekräftelse: inget anrop.
    s = setup({ kampanjer: [{ ...bas, ...rad }], rpc: async () => ({ data: svar, error: null }), bekrafta: () => false });
    await s.ctx.vyKunder(); assert.equal(await s.ctx.kundSkriv(namn, args), false); assert.equal(s.anrop.length, 0, namn + ': inget utan bekräftelse');
  }
  console.log('PASS exakta RPC:er för avsändare, granskning, paus och återupptag, bara efter bekräftelse');

  // Bara den visade raden och rätt läge.
  const andra = { ...bas, kampanj_id: U(2), project_id: U(8), projekt: 'Andra AB', status: 'aktiv' };
  s = setup({ kampanjer: [structuredClone(bas), andra], rpc: async () => ({ data: { kampanj_id: U(2), status: 'pausad' }, error: null }) });
  await s.ctx.vyKunder();
  assert.equal(s.ctx.kundLage().kundVald, U(1));
  assert.equal(await s.ctx.kundSkriv('pausa', { p_kampanj: U(2), p_pausa: true }), false, 'inte visad');
  assert.equal(await s.ctx.kundSkriv('pausa', { p_kampanj: U(3), p_pausa: true }), false, 'okänd kampanj');
  assert.equal(await s.ctx.kundSkriv('pausa', { p_kampanj: U(1), p_pausa: true }), false, 'fel läge');
  assert.equal(await s.ctx.kundSkriv('granska', { p_kampanj: U(1), p_ok: true, p_kommentar: null, extra: 1 }), false, 'okänt argument');
  assert.equal(await s.ctx.kundSkriv('granska', { p_kampanj: U(1), p_ok: false, p_kommentar: 'kort' }), false, 'kommentaren minst 10 tecken');
  assert.equal(s.anrop.length, 0); assert.equal(s.fragor.length, 0, 'ingen fråga för ogiltiga skrivningar');
  s.ctx.valj(U(2));
  assert.equal(await s.ctx.kundSkriv('pausa', { p_kampanj: U(2), p_pausa: true }), true, 'visad efter val');
  assert.deepEqual(s.anrop, [['zeus_utskick_pausa', { p_kampanj: U(2), p_pausa: true }]]);
  s = setup({ kampanjer: [{ ...bas, avsandare: null }] }); await s.ctx.vyKunder();
  assert.equal(await s.ctx.kundSkriv('avsandare', { p_kampanj: U(1), p_namn: 'Tobias', p_foretag: 'Refraim AB', p_adress: 'Postadress 123', p_doman: 'Kontakt.Example.se' }), false);
  assert(s.nod('kundStatus').textContent.includes('små bokstäver'), 'domänen prövas mot kontraktet');
  assert.equal(await s.ctx.kundSkriv('granska', { p_kampanj: U(1), p_ok: true, p_kommentar: null }), false, 'godkänn kräver avsändare');
  assert.equal(s.anrop.length, 0);
  console.log('PASS skrivningar gäller bara den visade kampanjen i rätt läge med kontrakterade argument');

  // Oklart svar spärrar nya försök; affärsfel visas och spärrar inte.
  s = setup({ kampanjer: [{ ...bas, status: 'aktiv' }], rpc: async () => ({ data: { wrong: true }, error: null }) });
  await s.ctx.vyKunder();
  assert.equal(await s.ctx.kundSkriv('pausa', { p_kampanj: U(1), p_pausa: true }), false);
  assert.equal(await s.ctx.kundSkriv('pausa', { p_kampanj: U(1), p_pausa: true }), false);
  assert.equal(s.anrop.length, 1); assert(s.ctx.kundLage().kundOsaker); assert(s.nod('kundStatus').textContent.includes('Oklart'));
  for (const fel of [{ data: { kampanj_id: U(2), status: 'pausad' }, error: null }, { data: { kampanj_id: U(1), status: 'aktiv' }, error: null }, { data: null, error: { message: 'nätverk' } }]) {
    s = setup({ kampanjer: [{ ...bas, status: 'aktiv' }], rpc: async () => fel }); await s.ctx.vyKunder();
    assert.equal(await s.ctx.kundSkriv('pausa', { p_kampanj: U(1), p_pausa: true }), false); assert(s.ctx.kundLage().kundOsaker, 'fel kampanj, fel läge eller nätverksfel är oklart');
  }
  s = setup({ kampanjer: [{ ...bas, status: 'aktiv' }], rpc: async () => ({ data: null, error: { message: 'zeus_spärr: budget saknas' } }) });
  await s.ctx.vyKunder();
  assert.equal(await s.ctx.kundSkriv('pausa', { p_kampanj: U(1), p_pausa: true }), false);
  assert.equal(s.nod('kundStatus').textContent, 'budget saknas'); assert(!s.ctx.kundLage().kundOsaker && !s.ctx.kundLage().kundUpptagen);
  // Pågående skrivning: ett andra klick skickar inget.
  let slapp; s = setup({ kampanjer: [{ ...bas, status: 'aktiv' }], rpc: () => new Promise((r) => { slapp = r; }) }); await s.ctx.vyKunder();
  const forsta = s.ctx.kundSkriv('pausa', { p_kampanj: U(1), p_pausa: true });
  assert.equal(await s.ctx.kundSkriv('pausa', { p_kampanj: U(1), p_pausa: true }), false);
  slapp({ data: { kampanj_id: U(1), status: 'pausad' }, error: null }); assert.equal(await forsta, true); assert.equal(s.anrop.length, 1);
  console.log('PASS oklara svar spärrar nya försök, affärsfel visas och dubbelklick skickar inget');

  // Okänd kontraktsversion: läget visas men ingen skrivning går ut.
  s = setup({ version: { nycklar: 1, arbetsytor: 2, vaxel: 2, installningar: 2 }, rpc: async () => ({ data: { kampanj_id: U(1), status: 'aktiv' }, error: null }) });
  await s.ctx.vyKunder(); h = s.vy();
  assert(h.includes('Skrivningar är avstängda') && /data-kund-atgard="godkann"[^>]*disabled/.test(h) && /data-kund-svar="[^"]+" disabled/.test(h));
  assert.equal(await s.ctx.kundSkriv('granska', { p_kampanj: U(1), p_ok: true, p_kommentar: null }), false);
  assert.equal(await s.ctx.kundHanterat(U(5)), false); assert.equal(s.anrop.length, 0);
  console.log('PASS overifierad anslutning stänger alla skrivningar');

  // Okänd källa visas som okänd, aldrig som tom; en rad utanför kontraktet underkänner källan.
  s = setup({ lasFel: { zeus_utskick_status: true, zeus_utskick_svar_oppna: true } }); await s.ctx.vyKunder(); h = s.vy();
  assert(h.includes('Kampanjerna kunde inte läsas') && h.includes('Svaren kunde inte läsas') && h.includes('Okänt'));
  assert(!h.includes('Inga kampanjer') && !h.includes('Inga öppna svar') && !h.includes('data-kund-'.concat('atgard')));
  s = setup({ kampanjer: [{ ...bas, dagstak: 0 }], svar: [{ ...svarRad, unibox_url: 'javascript:alert(1)' }] }); await s.ctx.vyKunder(); h = s.vy();
  assert(h.includes('Kampanjerna: en rad följer inte kontraktet') && h.includes('Svaren: en rad följer inte kontraktet') && !h.includes('javascript:'));
  s = setup({ kampanjer: [], svar: [] }); await s.ctx.vyKunder(); h = s.vy();
  assert(h.includes('Inga kampanjer registrerade') && h.includes('Inga öppna svar') && h.includes('0 saker'));
  // Sidvis läsning om 500 rader.
  const manga = Array.from({ length: 501 }, (_, i) => ({ ...bas, kampanj_id: U(1000 + i) }));
  s = setup({ kampanjer: manga }); await s.ctx.vyKunder();
  assert.deepEqual(s.lasningar.filter((x) => x[0] === 'zeus_utskick_status').map((x) => x[1]), [0, 500]); assert(s.vy().includes('Utskick · 501'));
  console.log('PASS okända källor visas som okända och läsningen sker sidvis');

  // Svar: escapas, säker länk, Hanterat en gång efter bekräftelse, oklart spärrar.
  s = setup({ rpc: async () => ({ data: { svar_id: U(5), status: 'hanterad' }, error: null }) }); await s.ctx.vyKunder(); h = s.vy();
  assert(h.includes('&lt;script&gt;bad&lt;/script&gt;') && !h.includes('<script>'));
  assert(h.includes('href="https://app.instantly.ai/unibox/123" target="_blank" rel="noopener noreferrer"'));
  const fore = s.lasningar.length;
  assert.equal(await s.ctx.kundHanterat(U(6)), false, 'svar som inte visas');
  assert.equal(await s.ctx.kundHanterat(U(5)), true);
  assert.deepEqual(s.anrop, [['zeus_utskick_svar_hanterad', { p_svar: U(5) }]]); assert.equal(s.fragor.length, 1); assert(s.lasningar.length > fore);
  s = setup({ bekrafta: () => false }); await s.ctx.vyKunder(); assert.equal(await s.ctx.kundHanterat(U(5)), false); assert.equal(s.anrop.length, 0);
  s = setup({ rpc: () => new Promise((r) => { slapp = r; }) }); await s.ctx.vyKunder();
  const p = s.ctx.kundHanterat(U(5)); assert.equal(await s.ctx.kundHanterat(U(5)), false);
  slapp({ data: { svar_id: U(5), status: 'hanterad' }, error: null }); assert.equal(await p, true); assert.equal(s.anrop.length, 1);
  s = setup({ rpc: async () => ({ data: { svar_id: U(5), status: 'fel' }, error: null }) }); await s.ctx.vyKunder();
  await s.ctx.kundHanterat(U(5)); await s.ctx.kundHanterat(U(5));
  assert.equal(s.anrop.length, 1); assert(s.nod('kundSvarStatus').textContent.includes('Oklart')); assert.deepEqual(s.ctx.kundLage().kundSvarOsaker, [U(5)]);
  s = setup({ rpc: async () => ({ data: null, error: { message: 'zeus_spärr: redan hanterat' } }) }); await s.ctx.vyKunder();
  await s.ctx.kundHanterat(U(5)); assert.equal(s.nod('kundSvarStatus').textContent, 'redan hanterat'); assert.deepEqual(s.ctx.kundLage().kundSvarOsaker, []);
  console.log('PASS svar escapas, länkas säkert och markeras hanterade en gång efter bekräftelse');

  // Inbäddade scheman är kontraktsfilerna; RPC-anropen står bokstavligt för kontraktsskannern.
  const filer = { rad: 'views/zeus_utskick_status.row', svarRad: 'views/zeus_utskick_svar_oppna.row', hanteradArgs: 'rpc/zeus_utskick_svar_hanterad.args', hanteradSvar: 'rpc/zeus_utskick_svar_hanterad.response' };
  for (const n of ['avsandare', 'granska', 'pausa']) { filer[n + 'Args'] = 'rpc/zeus_utskick_' + n + '.args'; filer[n + 'Svar'] = 'rpc/zeus_utskick_' + n + '.response'; }
  const k = JSON.parse(JSON.stringify(s.ctx.KUND_KONTRAKT));
  assert.deepEqual(Object.keys(k).sort(), Object.keys(filer).sort());
  for (const [n, f] of Object.entries(filer)) assert.deepEqual(k[n], JSON.parse(read('../contracts/' + f + '.schema.json')), n);
  const access = JSON.parse(read('../contracts/sites-access.json'));
  assert.equal([...kalla.matchAll(/sb\.rpc\("([a-z0-9_]+)",\{([^}]*)\}\)/g)].length, 4, 'fyra skrivande anrop');
  for (const [, namn, argstr] of kalla.matchAll(/sb\.rpc\("([a-z0-9_]+)",\{([^}]*)\}\)/g)) {
    const schema = JSON.parse(read('../contracts/' + access.rpc[namn])), skickat = new Set([...argstr.matchAll(/(p_[a-z0-9_]+):/g)].map((m) => m[1]));
    assert.deepEqual([...skickat].sort(), Object.keys(schema.properties).sort(), namn + ': exakt kontrakterade argument');
  }
  for (const n of ['avsandare', 'granska', 'pausa', 'svar_hanterad']) assert(kalla.includes('sb.rpc("zeus_utskick_' + n + '",{'), n);
  assert(!/sb\.rpc\([^"']/.test(kalla), 'inga RPC-namn i variabler');
  assert(!/\.from\('(?!zeus_utskick_status'|zeus_utskick_svar_oppna')/.test(kalla), 'inga andra tabeller');
  console.log('PASS scheman är kanoniska och anropen syns för kontraktsskannern');
  console.log('test-v3-kunder: ok');
})().catch((e) => { console.error(e); process.exitCode = 1; });
