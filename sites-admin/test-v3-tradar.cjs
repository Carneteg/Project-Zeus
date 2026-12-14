// Kommandobryggan v3 skiva 5: cellens Arbetsrum → trådar och samtal (migration 196).
// ritaArbTradar(projekt) fyller <section id="arbTradar">. Provet kör den byggda sidan i en vm med en låtsasklient
// som spelar databasen och Zeus-dialogen: ägaren beställer i chatten (med bekräftelse), ser uppdraget arbeta
// och kostnaden per körning, och frågar Zeus med cellens id och trådens id. Okända källor (även när migrationen
// inte är i drift) visas som okända, aldrig som tomma; varje skrivning prövas mot kontrakten och ett obekräftat
// svar låser skrivningarna tills ägaren har läst om.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/ /g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const P = U(50), ANNAN = U(51), TR = U(60), TR2 = U(61), MS = U(70), TASK = U(80);
const T = new Date(Date.now() - 36e5).toISOString();

const trad = (o = {}) => ({ trad_id: TR, project_id: P, titel: 'Lansering <b>', status: 'oppen', skapad_at: T, meddelanden: 2, vantar_svar: 0, uppdrag: 1, pagaende: 1, kostnad_sek: 1.17, senaste_at: T, ...o });
const medd = (o = {}) => ({ meddelande_id: U(100), trad_id: TR, project_id: P, roll: 'agaren', lage: 'bestall', text: 'Kontaktformulär <script>x</script>', svar_till: null, status: 'skickat',
  milstolpe_id: null, milstolpe: null, byggorder_id: null, byggorder: null, byggorder_status: null, tillagg_id: 7, tillagg_status: 'byggs', task_id: null, trace_id: null, skapad_at: T, ...o });
const korn = (o = {}) => ({ meddelande_id: U(100), trad_id: TR, project_id: P, kalla: 'uppdrag', via: 'tillagg', korning_id: TASK, task_id: TASK, status: 'running', kostnad_sek: 0.75,
  i_budget: true, modell: 'anthropic/claude-haiku-5-5', anrop: 2, startad_at: T, klar_at: null, ...o });
const bas = () => ({
  zeus_trad_status: [trad(), trad({ trad_id: TR2, titel: 'Felsökning', meddelanden: 0, uppdrag: 0, pagaende: 0, kostnad_sek: 0 })],
  zeus_trad_meddelanden: [
    medd(),
    medd({ meddelande_id: U(101), lage: 'fraga', text: 'Vad saknas innan lansering?', status: 'besvarad', tillagg_id: null, tillagg_status: null, milstolpe_id: MS, milstolpe: 'Fem intervjuer' }),
    medd({ meddelande_id: U(102), roll: 'zeus', lage: 'fraga', text: 'En landningssida <i>', svar_till: U(101), status: 'svar', tillagg_id: null, tillagg_status: null, trace_id: 'dialog-x-196' }),
  ],
  zeus_trad_korningar: [
    korn(),
    korn({ kalla: 'moln', korning_id: U(81), status: 'startad', kostnad_sek: 0.12, i_budget: false, modell: null, anrop: 0 }),
    korn({ meddelande_id: U(102), kalla: 'dialog', via: 'svar', korning_id: 'dialog-x-196', task_id: null, status: 'klar', kostnad_sek: 0.42, anrop: 1 }),
  ],
  zeus_milstolpar_status: [{
    milstolpe_id: MS, initiativ_id: U(71), initiativ: 'Prova betalviljan', initiativ_status: 'aktivt', project_id: P, titel: 'Fem intervjuer',
    mal: 'Fem kunder bekräftar priset', kill_kriterium: 'Färre än två vill betala', kill_senast: null, till_steg: null, status: 'oppen',
    kill_utlost: false, kill_orsak: null, bevis_kalla: null, bevis_text: null, markerad_at: null, skapad_at: T,
  }],
});

function setup(data, { confirmSvar = true, felTabell = null, felKod = null, ignoreraFilter = false, rpcSvar = {}, rpcFel = {}, dialog = null } = {}) {
  const noder = new Map(), anrop = [], fragor = [], dialoger = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', className: '', disabled: false, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  nod('arbTradar');
  const fraga = (tabell) => {
    const filter = [];
    const k = {
      select() { return k; }, order() { return k; }, limit() { return k; },
      eq(c, v) { filter.push([c, v]); return k; },
      then(f, r) {
        if (tabell === felTabell) return Promise.resolve({ data: null, error: { code: felKod || 'XX000', message: felKod === 'PGRST205' ? "Could not find the table 'public." + tabell + "' in the schema cache" : 'nej' } }).then(f, r);
        const rader = (data[tabell] || []).filter((x) => ignoreraFilter || filter.every(([c, v]) => x[c] === v));
        return Promise.resolve({ data: JSON.parse(JSON.stringify(rader)), error: null }).then(f, r);
      },
    };
    return k;
  };
  let nr = 200;
  // Låtsasdatabasen: Beställ ger ett tillägg, Planera ett uppdrag, Fråga en väntande fråga.
  const db = {
    zeus_trad_skapa: (a) => { const id = U(nr++); data.zeus_trad_status.push(trad({ trad_id: id, project_id: a.p_project_id, titel: a.p_titel, meddelanden: 0, uppdrag: 0, pagaende: 0, kostnad_sek: 0 })); return { trad_id: id, project_id: a.p_project_id, titel: a.p_titel, status: 'oppen' }; },
    zeus_trad_skicka: (a) => {
      const id = U(nr++), fr = a.p_lage === 'fraga' || a.p_lage === 'felsok';
      const tillagg = a.p_lage === 'bestall' ? 8 : null, task = a.p_lage === 'planera' ? U(nr++) : null;
      data.zeus_trad_meddelanden.push(medd({ meddelande_id: id, trad_id: a.p_trad_id, lage: a.p_lage, text: a.p_text, status: fr ? 'vantar_svar' : 'skickat', tillagg_id: tillagg, tillagg_status: tillagg ? 'mottagen' : null, task_id: task, milstolpe_id: a.p_milstolpe_id }));
      return { meddelande_id: id, trad_id: a.p_trad_id, project_id: P, lage: a.p_lage, status: fr ? 'vantar_svar' : 'skickat', tillagg_id: tillagg, task_id: task, ny: true };
    },
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    rpc: async (n, a) => {
      anrop.push([n, a]);
      if (Object.hasOwn(rpcFel, n)) return { data: null, error: rpcFel[n] };
      if (Object.hasOwn(rpcSvar, n)) return { data: rpcSvar[n], error: null };
      if (!db[n]) return { data: null, error: null };
      return { data: db[n](a), error: null };
    },
    functions: {
      invoke: async (n, { body }) => {
        dialoger.push([n, body]);
        if (dialog) return dialog(body);
        // Zeus-dialogen: svaret läggs in i tråden av servern.
        const q = data.zeus_trad_meddelanden.filter((m) => m.trad_id === body.trad_id && m.status === 'vantar_svar').pop();
        const id = U(nr++);
        if (q) { q.status = 'besvarad'; data.zeus_trad_meddelanden.push(medd({ meddelande_id: id, trad_id: body.trad_id, roll: 'zeus', lage: q.lage, text: 'Det saknas ett pris.', svar_till: q.meddelande_id, status: 'svar', tillagg_id: null, tillagg_status: null, trace_id: 'dialog-ny' })); }
        return { data: { contract_version: 1, answer: 'Det saknas ett pris <b>.', provider: 'anthropic', model: 'claude-haiku-5-5', cost_sek: 0.31, contexts: body.contexts, missing_contexts: [], hoppade: [], trace_id: 'dialog-ny', trad_svar_id: q ? id : null }, error: null };
      },
    },
  };
  const ctx = { createClient: () => sb, crypto: { randomUUID: () => U(nr++) }, document: { getElementById: nod, addEventListener() {}, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }), URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.rita=ritaArbTradar;this.atgard=tradAtgard;this.formular=tradFormular;', ctx);
  const rpc = (n) => anrop.filter((a) => a[0] === n).map((a) => a[1]);
  return { ctx, nod, anrop, fragor, dialoger, rpc, data, h: () => nbsp(nod('arbTradar').innerHTML) };
}
const knapp = (dataset) => ({ dataset });
const form = (typ, dataset, varden) => ({ dataset: { tradForm: typ, ...dataset }, querySelector: (sel) => {
  if (sel === '[name="lage"]:checked') return Object.hasOwn(varden, 'lage') ? { value: varden.lage } : null;
  const m = /name="(\w+)"/.exec(sel); if (!m || !Object.hasOwn(varden, m[1])) return null; return { value: varden[m[1]] }; } });

(async () => {
  assert(!/service_role|SERVICE_ROLE|sb_secret_/.test(html), 'inga serverroller i sidan');
  assert(html.includes('async function ritaArbTradar('), 'funktionen finns i den byggda sidan');

  // Trådarna, meddelandena, länkarna och kostnaden per körning; text escapas.
  let s = setup(bas());
  await s.ctx.rita(P);
  let h = s.h();
  assert(h.includes('role="tablist"') && h.includes('Lansering &lt;b&gt;') && h.includes('Felsökning'), 'trådflikarna visas');
  assert(h.includes('aria-selected="true" data-trad-atgard="valj" data-trad="' + TR2 + '"'), 'den senaste tråden är vald från start');
  await s.ctx.atgard('valj', knapp({ trad: TR }));
  h = s.h();
  assert(h.includes('aria-selected="true" data-trad-atgard="valj" data-trad="' + TR + '"'), 'en flik väljs');
  assert(h.includes('Kontaktformulär &lt;script&gt;') && h.includes('En landningssida &lt;i&gt;') && !h.includes('<script>x'), 'text escapas');
  assert(h.includes('Tillägg #7 i projektets krav · Byggs') && h.includes('Milstolpe: Fem intervjuer'), 'länkarna visas');
  assert(h.includes('Arbetar</span> Uppdrag · <b>0,75 kr</b>') && h.includes('anthropic/claude-haiku-5-5 · 2 anrop'), 'uppdraget och kostnaden per körning visas');
  assert(h.includes('Molnkörning · <b>0,12 kr</b> <span class="dampad">GitHub-minuter, utanför budgeten'), 'molnkörningen visas utanför budgeten');
  assert(h.includes('Zeus svar · <b>0,42 kr</b>'), 'dialogens kostnad visas vid svaret');
  assert(h.includes('2 meddelanden · 1 uppdrag · 1,17 kr i budgeten'), 'trådens summa visas');
  assert(/<details class="trad-details"><summary>Skriv i tråden<\/summary><form/.test(h) && h.includes('value="bestall"') && h.includes('value="planera"') && h.includes('value="felsok"') && h.includes('value="fraga" checked'), 'skrivfältet med fyra lägen ligger i details');
  assert(h.includes('<option value="' + MS + '">Fem intervjuer</option>'), 'milstolpen kan länkas');

  // Projektet som objekt; okänt id gör inget.
  s = setup(bas()); await s.ctx.rita({ id: P }); assert(s.h().includes('Felsökning'), 'projektet som objekt');
  s = setup(bas()); await s.ctx.rita('inte-ett-id'); assert(s.h().includes('Okänt – inget projekt är valt') && s.anrop.length === 0, 'okänt id');

  // Migrationen inte i drift och okända källor: okänt, aldrig tomt.
  s = setup(bas(), { felTabell: 'zeus_trad_status', felKod: 'PGRST205' }); await s.ctx.rita(P); h = s.h();
  assert(h.includes('Okänt – migration 196 är inte i drift') && h.includes('okända, inte tomma') && !h.includes('Inga trådar än') && !h.includes('Ny tråd'), 'trådarna okända när 196 inte är i drift');
  for (const kod of ['42P01', '42883', 'PGRST202']) {
    s = setup(bas(), { felTabell: 'zeus_trad_status', felKod: kod }); await s.ctx.rita(P);
    assert(s.h().includes('Okänt – migration 196 är inte i drift'), 'felkoden ' + kod + ' betyder ej i drift');
  }
  s = setup(bas(), { felTabell: 'zeus_trad_meddelanden' }); await s.ctx.rita(P); h = s.h();
  assert(h.includes('Okänt – zeus_trad_meddelanden kunde inte läsas') && !h.includes('Inga meddelanden än'), 'okända meddelanden är inte tomma');
  s = setup(bas(), { felTabell: 'zeus_trad_korningar', felKod: '42P01' }); await s.ctx.atgard('valj', knapp({ trad: TR })); await s.ctx.rita(P); await s.ctx.atgard('valj', knapp({ trad: TR })); h = s.h();
  assert(h.includes('Körningarna och kostnaden är okända') && h.includes('Kostnaden per körning är okänd') && !h.includes('0,75 kr</b>'), 'okänd kostnad visas aldrig som 0');
  let d = bas(); d.zeus_trad_korningar[0].kostnad_sek = null;
  s = setup(d); await s.ctx.rita(P); await s.ctx.atgard('valj', knapp({ trad: TR }));
  assert(s.h().includes('Uppdrag · <b>okänd kostnad</b>'), 'en körning utan känd kostnad är okänd, inte 0');
  d = bas(); d.zeus_trad_status[0].kostnad_sek = 'gratis';
  s = setup(d); await s.ctx.rita(P);
  assert(s.h().includes('zeus_trad_status följer inte kontraktet'), 'en rad som bryter kontraktet gör källan okänd');
  d = bas(); d.zeus_trad_meddelanden.push(medd({ meddelande_id: U(109), project_id: ANNAN, text: 'Annan cell' }));
  s = setup(d, { ignoreraFilter: true }); await s.ctx.rita(P);
  assert(s.h().includes('zeus_trad_meddelanden följer inte kontraktet') && !s.h().includes('Annan cell'), 'en tråd från ett annat projekt visas aldrig');
  d = bas(); d.zeus_trad_status = []; d.zeus_trad_meddelanden = []; d.zeus_trad_korningar = [];
  s = setup(d); await s.ctx.rita(P);
  assert(s.h().includes('Inga trådar än') && s.h().includes('Ny tråd'), 'en tom cell är tom');

  // Beställ: confirm (nej skickar inget), kontrakterade argument, och tillägget syns efteråt.
  s = setup(bas(), { confirmSvar: false }); await s.ctx.rita(P); await s.ctx.atgard('valj', knapp({ trad: TR }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'bestall', text: 'Bokningskalender på startsidan', milstolpe: '' }));
  assert(s.fragor.length === 1 && s.rpc('zeus_trad_skicka').length === 0, 'nej i bekräftelsen skickar ingen beställning');
  s = setup(bas()); await s.ctx.rita(P); await s.ctx.atgard('valj', knapp({ trad: TR }));
  await s.ctx.formular(form('skicka', { trad: TR2 }, { lage: 'bestall', text: 'Bokningskalender på startsidan', milstolpe: '' }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'bestall', text: 'För kort', milstolpe: '' }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'bygg', text: 'Bokningskalender på startsidan', milstolpe: '' }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'bestall', text: 'Bokningskalender på startsidan', milstolpe: U(99) }));
  assert.equal(s.anrop.length, 0, 'ogiltiga meddelanden och andra trådar skickas aldrig');
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'bestall', text: 'Bokningskalender på startsidan', milstolpe: MS }));
  const best = s.rpc('zeus_trad_skicka')[0];
  assert.deepEqual(Object.keys(best).sort(), ['p_byggorder_id', 'p_lage', 'p_milstolpe_id', 'p_request_id', 'p_text', 'p_trad_id']);
  assert(best.p_trad_id === TR && best.p_lage === 'bestall' && best.p_milstolpe_id === MS && best.p_byggorder_id === null && /^[0-9a-f-]{36}$/.test(best.p_request_id), 'beställningen med kontrakterade argument');
  assert(s.fragor[0].includes('Bokningskalender på startsidan') && s.fragor[0].includes('Det kostar pengar'), 'bekräftelsen säger vad som skapas');
  assert.equal(s.dialoger.length, 0, 'en beställning frågar inte dialogen');
  h = s.h();
  assert(h.includes('Beställningen är mottagen') && h.includes('Tillägg #8 i projektets krav · Mottagen'), 'beställningen syns i tråden');

  // Planera: confirm och uppdraget.
  s = setup(bas()); await s.ctx.rita(P); await s.ctx.atgard('valj', knapp({ trad: TR }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'planera', text: 'Börja med bokningsflödet', milstolpe: '' }));
  assert(s.fragor.length === 1 && s.fragor[0].includes('beslutskön') && s.rpc('zeus_trad_skicka')[0].p_lage === 'planera' && s.h().includes('Planeringen har startat'), 'planeringen bekräftas och startar');

  // 448: ett kvitterat meddelande utan uppdrag får inte lova planstart eller låsa skrivning.
  s = setup(bas(), { rpcSvar: { zeus_trad_skicka: { meddelande_id: U(150), trad_id: TR, project_id: P, lage: 'planera', status: 'skickat', tillagg_id: null, task_id: null, ny: true } } });
  await s.ctx.rita(P); await s.ctx.atgard('valj', knapp({ trad: TR }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'planera', text: 'Bygg sidan', milstolpe: '' }));
  assert(s.h().includes('Planeringsuppdraget lades inte') && !s.h().includes('Planeringen har startat') && !s.h().includes('Svaret kunde inte bekräftas'));

  // Fråga: ingen confirm, frågan sparas och dialogen anropas med cellen och tråden; svaret och kostnaden visas.
  s = setup(bas()); await s.ctx.rita({ id: P, slug: 'bokning' }); await s.ctx.atgard('valj', knapp({ trad: TR }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'fraga', text: 'Kort?', milstolpe: '' }));
  assert(s.anrop.length === 0 && s.h().includes('minst 10 tecken'), 'för kort fråga skickas inte');
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'fraga', text: 'Vad saknas för att lansera?', milstolpe: '' }));
  assert.equal(s.fragor.length, 0, 'en fråga skapar inget arbete och kräver ingen bekräftelse');
  assert.equal(s.dialoger.length, 1);
  const [fn, body] = s.dialoger[0];
  const fraga = s.rpc('zeus_trad_skicka')[0];
  assert(fn === 'zeus-dialog' && body.project_id === P && body.trad_id === TR && body.question === 'Vad saknas för att lansera?' && body.contract_version === 1, 'dialogen får cellen och tråden');
  assert(body.project_slug === 'bokning' && body.contexts.join() === 'projects' && body.idempotency_key.startsWith('trad.'), 'dialogens kontext begränsas till cellen');
  assert(!Object.keys(body).some((k) => k === 'model' || k === 'tools'), 'sidan väljer ingen modell');
  h = s.h();
  assert(h.includes('Det saknas ett pris &lt;b&gt;.') && h.includes('claude-haiku-5-5 · 0,31 kr') && h.includes('Zeus har svarat.'), 'svaret och dess kostnad visas');
  assert(h.includes('Det saknas ett pris.') && fraga.p_lage === 'fraga', 'svaret ligger i tråden');

  // Dialogen svarar men kunde inte spara, eller svarar fel: frågan står kvar och kan ställas igen (med bekräftelse).
  s = setup(bas(), { dialog: () => ({ data: { contract_version: 1, answer: 'Svar', provider: 'x', model: 'y', cost_sek: 0.1, contexts: ['projects'], missing_contexts: [], hoppade: [], trace_id: 't', trad_svar_id: null }, error: null }) });
  await s.ctx.rita(P); await s.ctx.atgard('valj', knapp({ trad: TR }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'felsok', text: 'Varför stannade bygget igår?', milstolpe: '' }));
  h = s.h();
  assert(h.includes('Svaret kunde inte sparas i tråden') && h.includes('Väntar på svar') && h.includes('data-trad-atgard="fraga-igen"'), 'ett osparat svar sägs ut');
  const vantar = s.data.zeus_trad_meddelanden.find((m) => m.status === 'vantar_svar');
  await s.ctx.atgard('fraga-igen', knapp({ meddelande: vantar.meddelande_id }));
  assert(s.fragor.length === 1 && s.dialoger.length === 2 && s.dialoger[1][1].idempotency_key !== s.dialoger[0][1].idempotency_key, 'att fråga igen bekräftas och får en ny nyckel');
  s = setup(bas(), { dialog: () => ({ data: { answer: 'utan kontrakt' }, error: null }) });
  await s.ctx.rita(P); await s.ctx.atgard('valj', knapp({ trad: TR }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'fraga', text: 'Vad är läget i cellen nu?', milstolpe: '' }));
  assert(s.h().includes('Zeus kunde inte svara') && s.h().includes('följer inte kontraktet') && !s.h().includes('Svaret kunde inte bekräftas'), 'ett felaktigt dialogsvar visas inte och låser inte');

  // Spärr och saknad funktion: meddelandet visas, inget låses.
  s = setup(bas(), { rpcFel: { zeus_trad_skicka: { message: 'zeus_spärr: projektet har inget godkänt mandat' } } });
  await s.ctx.rita(P); await s.ctx.atgard('valj', knapp({ trad: TR }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'bestall', text: 'Bokningskalender på startsidan', milstolpe: '' }));
  assert(s.h().includes('projektet har inget godkänt mandat') && !s.h().includes(' disabled>Skicka'), 'spärren visas utan lås');
  s = setup(bas(), { rpcFel: { zeus_trad_skicka: { code: 'PGRST202', message: 'Could not find the function public.zeus_trad_skicka in the schema cache' } } });
  await s.ctx.rita(P); await s.ctx.atgard('valj', knapp({ trad: TR }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'fraga', text: 'Vad saknas för att lansera?', milstolpe: '' }));
  assert(s.h().includes('Okänt – migration 196 är inte i drift. Inget skickades.') && s.dialoger.length === 0, 'saknad funktion visas som ej i drift');

  // Obekräftat svar låser skrivningarna tills ägaren läst om och kontrollerat.
  s = setup(bas(), { rpcSvar: { zeus_trad_skicka: { ok: true } } });
  await s.ctx.rita(P); await s.ctx.atgard('valj', knapp({ trad: TR }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'bestall', text: 'Bokningskalender på startsidan', milstolpe: '' }));
  h = s.h();
  assert(h.includes('Svaret kunde inte bekräftas') && h.includes('data-trad-atgard="kontrollerat"') && h.includes(' disabled>Skicka'), 'osäkert läge visas och låser');
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'bestall', text: 'Bokningskalender på startsidan', milstolpe: '' }));
  await s.ctx.formular(form('ny', {}, { titel: 'Ny tråd här' }));
  assert.equal(s.anrop.length, 1, 'inget mer skickas medan läget är osäkert');
  await s.ctx.rita(P);
  assert(s.h().includes('Svaret kunde inte bekräftas'), 'en vanlig omritning släpper inte låset');
  await s.ctx.atgard('kontrollerat', knapp({}));
  assert(!s.h().includes('Svaret kunde inte bekräftas') && s.h().includes('Kontrollerat'), 'omläst och kontrollerat släpper låset');
  // Ett svar som säger att arbete skapades men saknar tillägget räknas inte som bekräftat.
  s = setup(bas(), { rpcSvar: { zeus_trad_skicka: { meddelande_id: U(150), trad_id: TR, project_id: P, lage: 'bestall', status: 'skickat', tillagg_id: null, task_id: null, ny: true } } });
  await s.ctx.rita(P); await s.ctx.atgard('valj', knapp({ trad: TR }));
  await s.ctx.formular(form('skicka', { trad: TR }, { lage: 'bestall', text: 'Bokningskalender på startsidan', milstolpe: '' }));
  assert(s.h().includes('Svaret kunde inte bekräftas'), 'en beställning utan tillägg är obekräftad');

  // Ny tråd: bekräftas, kontrakterade argument, och den nya tråden väljs.
  s = setup(bas()); await s.ctx.rita(P);
  await s.ctx.formular(form('ny', {}, { titel: 'X' }));
  assert.equal(s.anrop.length, 0, 'för kort rubrik skickas inte');
  await s.ctx.formular(form('ny', {}, { titel: 'Prissättning' }));
  assert.deepEqual(s.rpc('zeus_trad_skapa'), [{ p_project_id: P, p_titel: 'Prissättning' }]);
  assert(s.fragor[0].includes('Prissättning') && s.h().includes('aria-selected="true" data-trad-atgard="valj" data-trad="' + s.data.zeus_trad_status[2].trad_id + '"'), 'den nya tråden väljs');

  // Arbetsflödet: testet körs i CI bland v3-testerna.
  assert(/node sites-admin\/test-v3-fasgrind\.cjs\n\s+node sites-admin\/test-v3-tradar\.cjs/.test(fs.readFileSync(path.join(__dirname, '..', '.github', 'workflows', 'kontrakt.yml'), 'utf8')), 'testet körs i kontrakt.yml');
  console.log('test-v3-tradar: ok');
})().catch((e) => { console.error(e); process.exit(1); });
