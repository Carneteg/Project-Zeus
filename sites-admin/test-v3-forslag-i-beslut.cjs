// Kommandobryggan v3, Beslut: ett produktförslag som väntar visas som ett kort i kön och besvaras där (Tobias
// 2026-12-22). Bara projekt som är igång, aldrig två gånger när databasens kö redan har förslaget, och ett läsfel sägs.
// Godkänn visas inte när databasen skulle neka. Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const html = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const F1 = U(1), F2 = U(2), P1 = U(11), P2 = U(12);
const forslag = (o = {}) => ({ id: F1, project_id: P1, version: 2, status: 'forslag', vad: 'En sida om badvatten <b>', for_vem: 'Badgäster', krav: [{ text: 'Tre platser visas', matt: 'Räkna' }],
  kostnad_sek: 40, tid_dagar: 2, alternativ: [{ text: 'a' }], antaganden: [{ text: 'b' }], farskhet: 'Uppdateras varje dag', skapad_at: '2026-12-22T08:00:00Z', ...o });

function setup({ tabeller = {}, fel = {}, svar, rpcFel = null, ja = true, grind = null } = {}) {
  const el = {}, lyss = {}, anrop = [], fragor = [];
  const data = { zeus_beslutsko: [], zeus_produktforslag: [forslag()], zeus_produktforslag_fraga: [],
    board_projects: [{ id: P1, name: 'Badkollen: hela namnet', status: 'aktiv', phase: 'Validering' }, { id: P2, name: 'Gammalt', status: 'dödad', phase: 'Avvecklat' }], ...tabeller };
  const fran = (t) => { const q = {}; for (const m of ['select', 'eq', 'neq', 'is', 'in', 'or', 'order', 'limit', 'gte', 'lt', 'like', 'not']) q[m] = () => q;
    q.then = (a, b) => Promise.resolve(fel[t] ? { data: null, error: fel[t] } : { data: data[t] || [], error: null }).then(a, b); return q; };
  const nod = () => ({ innerHTML: '', textContent: '', addEventListener() {}, classList: { add() {}, remove() {}, toggle() {} }, setAttribute() {}, querySelector: () => null, querySelectorAll: () => [] });
  const ctx = { createClient: () => ({ auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) }, from: fran,
      rpc: async (n, a) => { if (n === 'zeus_produktforslag_svara') { anrop.push(a); await grind; return rpcFel ? { data: null, error: rpcFel } : { data: svar, error: null }; } return { data: null, error: { message: 'saknas' } }; } }),
    document: { getElementById: (id) => el[id] || (el[id] = nod()), addEventListener: (k, f) => (lyss[k] = lyss[k] || []).push(f), hidden: false, title: '', activeElement: null, body: { appendChild() {} }, createElement: nod },
    window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, clearTimeout() {}, confirm: (t) => { fragor.push(t); return ja; }, fetch: async () => ({ ok: false }),
    URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vy=vyBeslut;this.rutt=r=>{aktuellRutt=r;};this.svara=fibSvara;this.rader=()=>beslutRader;this.gissa=vantarKoAtgard;this.hinder=pfoGodkannHinder;', ctx);
  ctx.rutt({ id: 'beslut' });
  // Korten på sidan: beskedet och knapparna uppdateras på plats, så vyn får inte ritas om.
  const st = { textContent: '' }, kn = { disabled: false }; let ritat = 0, inne = '';
  ctx.document.getElementById('vy').querySelectorAll = (q) => (q.includes('data-fib-status') ? [st] : q.includes('data-fib-svar') ? [kn] : []);
  Object.defineProperty(el.vy, 'innerHTML', { get: () => inne, set: (v) => { inne = v; ritat++; } });
  return { ctx, el, anrop, fragor, lyss, st, kn, ritat: () => ritat, h: () => inne };
}
const status = {}, form = (id, text) => { status.textContent = ''; return { dataset: { fibForslag: id }, querySelector: (s) => s === 'textarea' ? { value: text } : status, querySelectorAll: () => [] }; };

(async () => {
  // Kortet: projektet, vad, för vem, krav, kostnad och de tre svaren.
  let s = setup(); await s.ctx.vy(); let h = s.h();
  for (const t of ['Badkollen: Ska Zeus bygga så här?', 'Produktförslag</span>', 'En sida om badvatten &lt;b&gt;', 'Badgäster', 'Tre platser visas', '2 dagar', 'Belopp:', 'data-fib-svar="godkann"', 'data-fib-svar="andra"', 'data-fib-svar="nej"', '#projekt/' + P1 + '/forslag', 'Alla · 1', 'Projekt · 1', 'Zeus · 0']) assert(h.includes(t), 'kortet har: ' + t);
  assert(!h.includes('undefined') && !h.includes('kunde inte läsas, så det kan finnas'), 'inget läsfel');

  // Databasens kö har redan förslaget (efter vyändringen): ett kort, inte två.
  const koRad = { kalla: 'produktforslag', id: F1, niva: 'projekt', project_id: P1, projekt: 'Badkollen', rubrik: 'Produktförslag version 2', beskrivning: 'En sida', prioritet: 'normal', forfaller_at: null, belopp_sek: 40, skapad_at: '2026-12-22T08:00:00+00:00', svar: 'zeus_produktforslag_svara' };
  s = setup({ tabeller: { zeus_beslutsko: [koRad] } }); await s.ctx.vy();
  assert.equal(s.ctx.rader().length, 1); assert.equal((s.h().match(/data-fib-form/g) || []).length, 1);
  assert.equal(s.ctx.gissa(koRad, null).lankar[0].url, '#idag');

  // Avvecklat projekt: förslaget väntar inte på ägaren.
  s = setup({ tabeller: { zeus_produktforslag: [forslag({ project_id: P2 })] } }); await s.ctx.vy();
  assert.equal(s.ctx.rader().length, 0); assert(s.h().includes('väntar på dig'));

  // 540: medan panelen läser väntar förslaget inte på ägaren; när tiden gått ut gör det det, också om svepet står still.
  const vantan = (min) => [{ forslag_id: F1, lage: 'pm', senast_at: new Date(Date.now() + min * 60000).toISOString() }];
  s = setup({ tabeller: { zeus_forslagspanel_vantan_540: vantan(10) } }); await s.ctx.vy(); assert.equal(s.ctx.rader().length, 0);
  s = setup({ tabeller: { zeus_forslagspanel_vantan_540: vantan(-16) } }); await s.ctx.vy(); assert.equal(s.ctx.rader().length, 1);
  s = setup({ fel: { zeus_forslagspanel_vantan_540: { code: '42P01', message: 'x' } } }); await s.ctx.vy(); assert.equal(s.ctx.rader().length, 1);
  s = setup({ fel: { zeus_forslagspanel_vantan_540: { message: 'nej' } } }); await s.ctx.vy(); assert(s.h().includes('Produktförslagen kunde inte läsas'));

  // Läsfel sägs; saknas tabellen (431 inte i drift) sägs inget. En lista som når taket är inte fullständig.
  for (const t of ['zeus_produktforslag', 'zeus_produktforslag_fraga', 'board_projects']) { s = setup({ fel: { [t]: { message: 'nej' } } }); await s.ctx.vy(); assert(s.h().includes('Produktförslagen kunde inte läsas'), t); }
  s = setup({ fel: { zeus_produktforslag: { code: '42P01', message: 'x' } } }); await s.ctx.vy(); assert(!s.h().includes('Produktförslagen kunde inte läsas'));
  s = setup({ tabeller: { zeus_produktforslag: Array.from({ length: 100 }, (_, i) => forslag({ id: U(100 + i) })) } }); await s.ctx.vy(); assert(s.h().includes('Produktförslagen kunde inte läsas'));
  // Kön har raden men förslaget gick inte att läsa: en länk i stället för knappar.
  s = setup({ tabeller: { zeus_beslutsko: [koRad] }, fel: { zeus_produktforslag: { message: 'nej' } } }); await s.ctx.vy();
  assert(s.h().includes('Läs och svara') && !s.h().includes('data-fib-svar'));

  // Godkänn är dold med skälet när databasen skulle neka; Ändra och Nej finns kvar, och ett inskickat Godkänn stoppas.
  for (const [o, skal] of [[{ zeus_produktforslag_fraga: [{ id: U(5), project_id: P1, svar: null }] }, 'Svara på 1 fråga'], [{ zeus_produktforslag: [forslag({ alternativ: null })] }, 'saknar underlag'], [{ zeus_produktforslag: [forslag({ farskhet: 'kort' })] }, 'saknar underlag']]) {
    s = setup({ tabeller: o }); await s.ctx.vy();
    assert(s.h().includes(skal) && !s.h().includes('data-fib-svar="godkann"') && s.h().includes('data-fib-svar="andra"'), skal);
    assert.equal(await s.ctx.svara(form(F1, ''), 'godkann'), false); assert.equal(s.anrop.length, 0);
  }

  assert.match(s.h(), /data-fib-svar="andra"/);
  // Svaren går till databasen med exakt förslag. Ändra kräver text, nekad bekräftelse skickar inget.
  s = setup({ svar: { forslag_id: F1, version: 2, status: 'godkand' } }); await s.ctx.vy();
  assert.equal(await s.ctx.svara(form(F1, ''), 'godkann'), true);
  assert.deepEqual(JSON.parse(JSON.stringify(s.anrop)), [{ p_forslag: F1, p_svar: 'godkann', p_kommentar: null }]); assert(s.fragor[0].includes('Badkollen'));
  s = setup({ svar: { forslag_id: F1, version: 2, status: 'andring' } }); await s.ctx.vy();
  assert.equal(await s.ctx.svara(form(F1, 'ab'), 'andra'), false); assert.equal(s.anrop.length, 0); assert(s.st.textContent.includes('minst 3 tecken')); assert.equal(s.ritat(), 1, 'andra kort rörs inte');
  assert.equal(await s.ctx.svara(form(F1, ' Lägg till karta '), 'andra'), true); assert.equal(s.anrop[0].p_kommentar, 'Lägg till karta');
  assert.equal(await s.ctx.svara(form(F2, ''), 'nej'), false); assert.equal(await s.ctx.svara(form(F1, ''), 'radera'), false);
  s = setup({ ja: false }); await s.ctx.vy(); assert.equal(await s.ctx.svara(form(F1, ''), 'nej'), false); assert.equal(s.anrop.length, 0);
  // Databasens nej står kvar på kortet också när vyn ritas om medan svaret pågår, och knapparna går att använda igen.
  let slapp; s = setup({ grind: new Promise((k) => { slapp = k; }), rpcFel: { message: 'zeus_spärr: förslaget är redan <b>besvarat' } }); await s.ctx.vy();
  const vantar = s.ctx.svara(form(F1, ''), 'nej'); assert(s.st.textContent === 'Sparar…' && s.kn.disabled && s.ritat() === 1);
  await s.ctx.vy(); assert(s.h().includes('Sparar…') && /data-fib-svar="nej" disabled/.test(s.h())); slapp(); assert.equal(await vantar, false);
  assert(s.st.textContent.includes('förslaget är redan') && !s.kn.disabled && s.ritat() === 2); await s.ctx.vy();
  assert(s.h().includes('förslaget är redan &lt;b&gt;besvarat') && !/data-fib-svar="nej" disabled/.test(s.h())); await s.ctx.vy(); assert(s.h().includes('förslaget är redan'));
  assert.equal(await s.ctx.svara(form(F1, ''), 'nej'), false); assert.equal(s.anrop.length, 2);
  // En obesvarad fråga syns också utan förslag, och då står det inte att inget väntar. Avvecklade projekt räknas inte.
  s = setup({ tabeller: { zeus_produktforslag: [], zeus_produktforslag_fraga: [{ id: U(5), project_id: P1, svar: null }, { id: U(6), project_id: P2, svar: null }] } }); await s.ctx.vy();
  assert(s.h().includes('Zeus har en fråga till dig') && !s.h().includes('class="tom">Inget') && !s.h().includes('Gammalt'));
  // Ja och Nej väger lika på alla kortsorter, och den neutrala regeln rör inte stopp- och huvudknappar.
  assert(html.includes('.beslut .rad button:where(:not(.ja,.nej,.farlig,.primar))'));
  for (const k of ['class="nej" data-svar="nej"', 'class="nej" data-fib-svar="nej"', 'class="nej" data-lev-godk="rejected"', 'class="nej" value="avsla"', "v==='avslagen'?' class=\"nej\"'"]) assert(kod.includes(k), k);
  // Ett tryck på knappen når svaret.
  s = setup({ svar: { forslag_id: F1, version: 2, status: 'avslagen' } }); await s.ctx.vy();
  const f = form(F1, ''), knapp = { disabled: false, dataset: { fibSvar: 'nej' }, closest: () => f };
  for (const l of s.lyss.click) l({ target: { closest: (q) => q === '[data-fib-svar]' ? knapp : null }, preventDefault() {} });
  await new Promise(setImmediate); assert.equal(s.anrop.length, 1);
  console.log('forslag-i-beslut: ok');
})().catch((e) => { console.error(e); process.exit(1); });
