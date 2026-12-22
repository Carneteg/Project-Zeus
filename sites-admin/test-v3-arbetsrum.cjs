// Kommandobryggan v3 skiva 5a: Projekt → Arbetsrum (cellen #projekt/<id> och #projekt/<id>/arbetsrum).
// Samma källor och skrivningar som nuvarande sidas 08 (live-styrning och stopp), 12/26 (uppdragslistan med
// tidslinje och Avbryt), 24c/22 (huvud och områdesflikar), 21a (Lägg till i projektet) och 24a/12 (resultat),
// med v3-mönstret: varje källa läses för sig och prövas mot sitt kontrakt, okänt visas som okänt, varje
// skrivning kräver confirm(), gäller bara ett visat uppdrag i projektet, prövas före anropet och räknas klar
// först när svaret bekräftar raden; ett obekräftat svar låser nya försök. Allt filtreras på projektet via
// båda kopplingarna. Zeus egna inställningar och hälsa visas aldrig. Trådarna ritas av en annan del.
// Kör den byggda sidan i en vm med en låtsasklient.
const fs = require('fs'), path = require('path'), assert = require('assert'), vm = require('vm');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
const nbsp = (s) => s.replace(/[  ]/g, ' ');
const kod = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');

const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const T = new Date(Date.now() - 36e5).toISOString(), T2 = new Date(Date.now() - 72e5).toISOString();
const P = U(1), Q = U(2), REQ = U(77);
const [K1, K2, K3, K4, K5, K6, K7] = [U(11), U(12), U(13), U(14), U(15), U(16), U(17)];
const bas = () => ({
  board_projects: [{ id: P, name: 'Alfa <bygge>', status: 'aktiv', phase: 'Bygge', goal_metric: 'Tio köp', created_at: T, next_action: 'Bygg kassan' }, { id: Q, name: 'Beta', status: 'aktiv', created_at: T }],
  zeus_projekt_forlopp: [{ project_id: P, projekt: 'Alfa', budget_bygge_sek: 500, forbrukat_bygge_sek: 120, budget_kvar_sek: 380, uppdrag_kvar_uppskattning: 2, trolig_total_sek: 530, kravversion: 3, url: 'https://alfa.example.se', bygg_status: 'pagar' }],
  zeus_projekt_mal: [{ project_id: P, projekt: 'Alfa', mal_text: 'Tio köp', deadline: '2026-12-31', mal: 10, enhet: 'betalda_kop', kalla: 'stripe', varde: 3, verifierad: true, senaste: null, matt_at: T }],
  zeus_systemkarta_status: [{ project_id: P, projekt: 'Alfa', version: 1, ritad_at: T, karta: { sammanfattning: 'En butik med kassa och blogg.', komponenter: [{ id: 'kassa', namn: 'Kassan', lager: 'betalning', status: 'saknas' }, { id: 'sida', namn: 'Startsidan', lager: 'gransnitt', status: 'finns' }] } }],
  zeus_projekt_tillagg_status: [{ tillagg_id: 1, project_id: P, text: 'Lägg till <nyhetsbrev>', kravversion: 3, status: 'mottagen', mottagen_at: T, vantar_pa: 'budget' },
    { tillagg_id: 2, project_id: P, text: 'Kvitto per mejl', kravversion: 2, status: 'verifierad', mottagen_at: T2, url: 'javascript:alert(1)' }],
  agent_tasks: [
    { id: K1, board_project_id: P, status: 'running', goal: '[BYGG] Bygg kassan\nmed Stripe', cost_sek: 1.5, created_at: T },
    { id: K2, projekt_id: P, status: 'pending', goal: 'Skriv startsidan', created_at: T, projekt_typ: 'bygg' },
    { id: K3, projekt_id: P, status: 'completed', goal: 'Rita systemkartan', result: 'Kartan är <ritad>', cost_sek: 0.4, created_at: T2, completed_at: T, projekt_typ: 'bygg' },
    { id: K4, board_project_id: Q, status: 'running', goal: 'Annat projekt', created_at: T },
    { id: K5, board_project_id: P, status: 'failed', goal: 'Marknadstest', error: 'timeout', created_at: T2, projekt_typ: 'marknad' },
    { id: K6, board_project_id: P, status: 'cancelled', goal: 'Avbrutet uppdrag', created_at: T2 },
    { id: K7, projekt_id: P, status: 'completed', goal: 'Gammal leverans', result: 'äldre', created_at: T2, completed_at: T2 },
  ],
  agent_events: [
    { id: 1, task_id: K1, event_type: 'task_started', data: { goal: 'Bygg kassan' }, created_at: T2 },
    { id: 2, task_id: K1, event_type: 'agent_decision', data: { step: 3, action: 'skriv_fil', args: { sokvag: 'src/<kassa>.js' } }, created_at: T },
    { id: 3, task_id: K3, event_type: 'agent_completed', data: { summary: 'Kartan klar' }, created_at: T },
    { id: 4, task_id: K4, event_type: 'agent_decision', data: { step: 1, action: 'hemligt_annat' }, created_at: T },
  ],
  zeus_moln_korningar: [{ id: U(31), task_id: K3, forsok: 1, status: 'klar', github_run_id: 4242, begard_at: T, startad_at: T, klar_at: T, sekunder: 125, kostnad_sek: 0.24, orsak: null },
    { id: U(32), task_id: K4, forsok: 1, status: 'klar', github_run_id: 9999, begard_at: T }],
  // Byggordrarna (185): del 1 godkänd (uppdrag K7), del 2 underkänd i första försöket (uppdrag K3, som körningen ändå avslutade).
  zeus_byggorder: [{ id: U(81), plan_id: U(80), task_id: K7, status: 'godkand', del_nr: 1, forsok: 0, titel: 'Skelett', uppdaterad_at: T2, project_id: P },
    { id: U(82), plan_id: U(80), task_id: K3, status: 'underkand', del_nr: 2, forsok: 0, titel: 'Kassa <stripe>', uppdaterad_at: T, project_id: P },
    { id: U(83), plan_id: U(84), task_id: K4, status: 'godkand', del_nr: 1, forsok: 0, titel: 'Annat projekts del', uppdaterad_at: T, project_id: Q }],
  zeus_installningar: [{ nyckel: 'nodstopp', varde: false, standard: false, typ: 'bool', beskrivning: 'Zeus nödstopp' }],
  agent_workers: [{ id: U(50), name: 'zeus-cloud', enabled: true }],
  // Projektens läge (308): station, nästa steg, vem och det som väntar på ägaren. Ägs av RPC:n, inte board_projects.
  lage: [lageRad(P), lageRad(Q, { station: 'ide', nasta_steg: 'Idén bedöms innan projektet får ett mandat', varfor: null })],
});
const lageRad = (id, extra = {}) => ({ project_id: id, projekt: 'Alfa', station: 'bygg', lage: 'zeus_arbetar', vem: 'zeus', nasta_steg: 'Bygger del 2 av 3: Kassa', varfor: '1 av 3 delar är klara.', sedan: T, vantar_pa_dig: [], antal_vantar: 0, motsagelser: [], ...extra });
const vantarDig = (rubrik = 'Godkänn byggplanen', kalla = 'agarbeslut', id = U(70)) => ({ kalla, id, rubrik, skapad_at: T });
// Läget när något väntar på ägaren, som 308 ger det (ett väntande beslut går före Zeus eget arbete).
const lageVantar = (poster = [vantarDig()], extra = {}) => lageRad(P, { lage: 'vantar_dig', vem: 'tobias', nasta_steg: 'Svara på: ' + poster[0].rubrik, varfor: 'Stationen: Bygger del 2 av 3: Kassa.', vantar_pa_dig: poster, antal_vantar: poster.length, sedan: poster[0].skapad_at, ...extra });

function setup(data, { confirmSvar = true, felTabell = null, rpcSvar = {}, insertSvar = null, updateSvar = null } = {}) {
  const noder = new Map(), anrop = [], fragor = [], fragorDb = [], skrivningar = [];
  const nod = (id) => { if (!noder.has(id)) noder.set(id, { id, innerHTML: '', textContent: '', hidden: false, value: '', dataset: {}, addEventListener() {}, focus() {}, querySelector: () => null, querySelectorAll: () => [], classList: { add() {}, remove() {}, toggle() {} } }); return noder.get(id); };
  const fraga = (tabell) => {
    const q = { filter: [], limit: null, upd: null, ins: null, kol: null };
    const k = {
      select(c) { if (q.kol === null) q.kol = c; return k; }, order() { return k; }, limit(n) { q.limit = n; return k; },
      eq(c, v) { q.filter.push(['eq', c, v]); return k; }, in(c, v) { q.filter.push(['in', c, v]); return k; }, or(s) { q.filter.push(['or', s]); return k; },
      update(v) { q.upd = v; return k; }, insert(v) { q.ins = v; return k; },
      then(f, r) {
        fragorDb.push([tabell, q]);
        if (tabell === felTabell) return Promise.resolve({ data: null, error: { message: 'nej' } }).then(f, r);
        if (q.ins) { skrivningar.push([tabell, 'insert', q.ins]); return Promise.resolve(insertSvar || { data: [{ id: U(60), ...q.ins }], error: null }).then(f, r); }
        const passar = (x) => q.filter.every(([op, c, v]) => op === 'in' ? v.includes(x[c]) : op === 'eq' ? x[c] === v
          : c.split(',').some((del) => { const m = /^(\w+)\.eq\.(.*)$/.exec(del); return m && x[m[1]] === m[2]; }));
        let rader = (data[tabell] || []).filter(passar);
        if (q.upd) { skrivningar.push([tabell, 'update', q.upd, q.filter]); if (updateSvar) return Promise.resolve(updateSvar).then(f, r); rader = rader.map((x) => Object.assign(x, q.upd)).map((x) => ({ id: x.id, status: x.status })); }
        if (q.limit) rader = rader.slice(0, q.limit);
        // Bara de valda kolumnerna lämnas ut, som PostgREST gör.
        if (q.kol && q.kol !== '*' && !q.upd) { const kol = q.kol.split(','); rader = rader.map((x) => Object.fromEntries(Object.entries(x).filter(([c]) => kol.includes(c)))); }
        return Promise.resolve({ data: rader, error: null }).then(f, r);
      },
    };
    return k;
  };
  const sb = {
    auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
    from: fraga,
    rpc: async (n, a) => {
      anrop.push([n, a]);
      if (Object.hasOwn(rpcSvar, n)) { const s = rpcSvar[n]; return typeof s === 'function' ? s(a) : s; }
      if (n === 'zeus_projektens_lage') return data.lage ? { data: data.lage, error: null } : { data: null, error: { code: 'PGRST202', message: 'Could not find the function public.zeus_projektens_lage' } };
      if (n === 'zeus_projekt_lagg_till') return { data: { tillagg_id: 3, project_id: a.p_projekt, request_id: a.p_request_id, kravversion: a.p_bas_version + 1, bas_version: a.p_bas_version, status: 'mottagen', ny: true }, error: null };
      return { data: null, error: { message: 'okänt anrop' } };
    },
  };
  const lyssnare = {};
  const ctx = { createClient: () => sb, document: { getElementById: nod, addEventListener(t, f) { (lyssnare[t] ||= []).push(f); }, hidden: false, title: '', activeElement: null }, window: { addEventListener() {} }, location: { hash: '', href: 'https://kb.test/v3/' }, setInterval() {}, setTimeout() {}, confirm: (t) => { fragor.push(t); return confirmSvar; }, fetch: async () => ({ ok: false }), crypto: { randomUUID: () => REQ }, URL, Intl, Date, Math, Number, String, JSON, Promise, Object, Array, Set, Map, RegExp, Infinity, console };
  vm.createContext(ctx);
  vm.runInContext(kod + ';this.vy=vyArbetsrum;this.BYGGDA=BYGGDA;this.form=arbFormular;this.atgard=arbAtgard;this.flik=arbValjFlik;this.lage=()=>({osaker:arbOsaker,upptagen:arbUpptagen,meddelande:arbMeddelande});', ctx);
  return { ctx, nod, anrop, fragor, fragorDb, skrivningar, lyssnare, h: () => nbsp(nod('vy').innerHTML) };
}
const form = (typ, falt = {}, data = {}) => ({ dataset: { arbForm: typ, ...data }, querySelector: (q) => { const m = /\[name="(\w+)"\]/.exec(q); return m && Object.hasOwn(falt, m[1]) ? { value: falt[m[1]] } : null; } });
const knapp = (atgard, data = {}) => ({ disabled: false, dataset: { arbAtgard: atgard, ...data } });
// Skrivande RPC:er; läsningen av projektens läge (308) räknas inte.
const skriv = (s) => s.anrop.filter(([n]) => n !== 'zeus_projektens_lage');
const sektion = (h, id) => { const i = h.indexOf('id="' + id + '"'); assert(i >= 0, 'sektionen ' + id); return h.slice(i, h.indexOf('</section>', i)); };

(async () => {
  let s = setup(bas());
  assert.equal(typeof s.ctx.BYGGDA['projekt/arbetsrum'], 'function', 'vyn är registrerad');
  assert(read('v3/src/js/10-rutter.js').includes("'projekt/arbetsrum':(projekt)=>vyArbetsrum(projekt||valtProjekt)"), 'cellens projekt kommer som argument');
  await s.ctx.vy(null);
  assert(s.h().includes('href="#portfolj"') && !s.anrop.length && !s.fragorDb.length, 'utan valt projekt: en länk till Portföljen och inga läsningar');

  // Trådarna ritas efter vyn när funktionen finns, och vyn fungerar utan den.
  await s.ctx.vy(P);
  let h = s.h();
  assert(h.includes('<section id="arbTradar"></section>'), 'en tom sektion för trådarna');
  let tradar = null;
  s.ctx.ritaArbTradar = async (p) => { tradar = p; throw new Error('trådarna föll'); };
  await s.ctx.vy(P);
  assert.equal(tradar, P, 'trådarna ritas efter vyn när funktionen finns');
  h = s.h();
  assert(h.includes('Alfa &lt;bygge&gt;') && !h.includes('Alfa <bygge>'), 'projektets namn escapas');
  assert(h.indexOf('arb-vanster') < h.indexOf('arb-mitten') && h.indexOf('arb-mitten') < h.indexOf('arb-hoger'), 'tredelat: vänster, mitten, höger');
  for (const id of ['arbHuvud', 'arbOmraden', 'arbLaggTill', 'arbLive', 'arbHandelser', 'arbUpNext', 'arbUppdrag', 'arbForhand', 'arbLeverans', 'arbLoggar']) sektion(h, id);

  // Läsningar: bara projektets rader.
  const tasks = s.fragorDb.find(([t]) => t === 'agent_tasks');
  assert.equal(tasks[1].filter[0][1], 'board_project_id.eq.' + P + ',projekt_id.eq.' + P, 'uppdragen läses via båda kopplingarna');
  for (const t of ['zeus_projekt_forlopp', 'zeus_projekt_mal', 'zeus_systemkarta_status', 'zeus_projekt_tillagg_status'])
    assert(s.fragorDb.find(([x]) => x === t)[1].filter.some((f) => f[0] === 'eq' && f[1] === 'project_id' && f[2] === P), t + ' läses bara för projektet');
  const ev = s.fragorDb.filter(([t]) => t === 'agent_events');
  assert(ev.length && ev.every(([, q]) => q.filter.every((f) => f[0] === 'in' && f[2].every((id) => [K1, K2, K3, K5, K6, K7].includes(id)))), 'händelser läses bara för projektets uppdrag');
  const moln = s.fragorDb.find(([t]) => t === 'zeus_moln_korningar');
  assert(moln[1].filter[0][0] === 'in' && !moln[1].filter[0][2].includes(K4) && moln[1].kol !== '*', 'molnkörningar läses för projektets uppdrag med kontraktets kolumner');
  assert(!s.fragorDb.some(([t]) => ['zeus_installningar', 'agent_workers', 'zeus_driftstatus'].includes(t)), 'Zeus inställningar och köragenter läses aldrig');

  // Huvudet.
  const hv = sektion(h, 'arbHuvud');
  assert(hv.includes('Station 4 av 5 · Bygg') && hv.includes('Bygger del 2 av 3: Kassa') && hv.includes('Varför: 1 av 3 delar är klara.') && hv.includes('<dt>Vem</dt><dd>Zeus</dd>') && !hv.includes('3 av 6'), 'huvud: station, nästa steg, vem och varför ur läget (308), inte fasen');
  assert(hv.includes('380 kr') && hv.includes('href="#projekt/' + P + '/styrning"') && hv.includes('Zeus arbetar nu med:') && hv.includes('Bygg kassan'), 'huvud: steg, budget kvar, länk till Styrning och vad Zeus gör');
  assert(!hv.includes('[BYGG]'), 'markörer tas bort ur titeln');
  // Skärmbilden: avslaget/stoppat uppdrag, ingen kö, men planen väntar på ägaren.
  {
    const d = bas(); d.lage[0] = lageVantar();
    d.agent_tasks = d.agent_tasks.filter(t => t.id === K6);
    const t = setup(d); await t.ctx.vy(P); const head = sektion(t.h(), 'arbHuvud');
    assert(head.includes('Väntar på dig') && head.includes('href="#beslut"'), 'ägarbeslut visas även när inget uppdrag körs');
    assert(!head.includes('Inget körs eller väntar') && !head.includes('arb-nu-pagar'), 'ägarsvar presenteras inte som grön tomgång');
    assert(sektion(t.h(), 'arbUppdrag').includes('bara avbrutna eller avslagna uppdrag') && !sektion(t.h(), 'arbUppdrag').includes('har inga uppdrag ännu'), 'tidigare avbrutna uppdrag blir inte falskt tom historik');
    assert.equal(t.skrivningar.length, 0, 'statusrättningen återstartar inget');
    d.lage[0] = lageRad(P); d.zeus_byggorder = [];
    const stopped = setup(d); await stopped.ctx.vy(P);
    assert(sektion(stopped.h(), 'arbHuvud').includes('Senaste uppdraget avbröts'), 'avbrutet uppdrag visas skilt från tom kö');
    d.agent_tasks[0].status = 'waiting_approval';
    // Uppföljning till #815: raden följer läget. Läget säger att Zeus arbetar (du behövs inte): ingen godkännanderad.
    const wait0 = setup(d); await wait0.ctx.vy(P);
    assert(!sektion(wait0.h(), 'arbHuvud').includes('Väntar på ditt godkännande'), 'läget säger att du inte behövs: inget om ditt godkännande');
    d.lage[0] = lageVantar();
    const wait = setup(d); await wait.ctx.vy(P);
    assert(sektion(wait.h(), 'arbHuvud').includes('Väntar på ditt godkännande'), 'uppdrag som väntar på godkännande är inte tomgång när läget säger att det väntar på dig');
  }
  // Qodo 6712568581: ett känt ägarbeslut får inte dölja okänd uppdragsaktivitet.
  for (const partiell of [false, true]) {
    const d = bas(); d.lage[0] = lageVantar();
    if (partiell) d.agent_tasks = Array.from({length: 500}, (_, i) => ({id: U(1000+i), board_project_id: P, status: 'cancelled', goal: 'Tidigare uppdrag', created_at: T}));
    const t = setup(d, partiell ? {} : {felTabell: 'agent_tasks'}); await t.ctx.vy(P);
    const head = sektion(t.h(), 'arbHuvud');
    assert(head.includes('Väntar på dig') && head.includes('href="#beslut"'), 'den kända ägaråtgärden finns kvar');
    assert(head.includes('Okänt vad Zeus arbetar med') && head.includes(partiell ? 'fler än 500' : 'kunde inte läsas'), 'ägarväntan behåller förklaringen om okänd aktivitet');
  }
  {
    const d = bas();
    d.agent_events = [
      {id: 91, task_id: K1, event_type: 'vaxel_reservation_slappt', data: {kostnad_sek: 3.77}, created_at: T},
      {id: 92, task_id: K1, event_type: 'felko_avfarda', data: {}, created_at: T},
      {id: 93, task_id: K1, event_type: 'framtida_teknisk_handelse', data: {text: '<img src=x>'}, created_at: T},
    ];
    const t = setup(d); await t.ctx.vy(P); const events = sektion(t.h(), 'arbHandelser');
    assert(events.includes('Osäker kostnad registrerad') && events.includes('Uppdraget avfärdades'), 'händelser har begripliga namn');
    assert(!events.includes('vaxel_reservation_slappt') && !events.includes('felko_avfarda') && !events.includes('framtida_teknisk_handelse'), 'internkoder är inte händelserubriker');
    await t.ctx.atgard(knapp('tidslinje', {task: K1}));
    assert(t.h().includes('står kvar som osäker kostnad') && !t.h().includes('<img src=x>'), 'reservationen blir inte pengar tillbaka och händelsetext escapas');
  }
  {
    // 327: repot kunde inte läsas syns som varning med orsaken i klartext, både från databasen och från workern.
    const d = bas();
    d.agent_events = [
      {id: 94, task_id: K1, event_type: 'byggplan_utan_repo', data: {project_id: P, orsak: 'zeus_egen_cell', repo: 'Carneteg/Project-Zeus', migration: '327'}, created_at: T},
      {id: 95, task_id: K1, event_type: 'repo_lasning_ej_bunden', data: {orsak: 'repo_lasfel', felklass: 'natverk', dolda: ['repo_lista', 'repo_las']}, created_at: T},
      {id: 96, task_id: K1, event_type: 'byggplan_utan_repo', data: {orsak: 'ny_orsak_<x>'}, created_at: T},
    ];
    const t = setup(d); await t.ctx.vy(P); const events = sektion(t.h(), 'arbHandelser');
    assert(events.includes('Repot kunde inte läsas: Zeus egen kod läses inte av planeringen'), 'byggplan_utan_repo har en egen etikett med orsaken');
    assert(events.includes('Repot kunde inte läsas: läsningen misslyckades'), 'repo_lasning_ej_bunden har en egen etikett med orsaken');
    assert(events.includes('Repot kunde inte läsas: ny_orsak_&lt;x&gt;'), 'en okänd orsak visas som den står, escapad');
    assert.equal((events.match(/<li class="varning">/g) || []).length, 3, 'raderna visas som varning');
    assert(!events.includes('Händelse registrerad'), 'inte som en generisk händelse');
    await t.ctx.atgard(knapp('tidslinje', {task: K1}));
    assert(t.h().includes('Repo: Carneteg/Project-Zeus.') && t.h().includes('repo_lista och repo_las doldes') && t.h().includes('Felklass: natverk.'), 'tidslinjen förklarar varningen');
  }
  // Områdesflikar: Plan först.
  let om = sektion(h, 'arbOmraden');
  assert(om.includes('role="tablist"') && om.includes('data-arb-flik="plan" aria-selected="true"') && om.includes('3 / 10 betalda köp') && om.includes('Nästa steg:'), 'Plan: mål och nästa steg');
  await s.ctx.flik('produkt'); h = s.h(); om = sektion(h, 'arbOmraden');
  assert(om.includes('data-arb-flik="produkt" aria-selected="true"') && om.includes('Kassan') && om.includes('Startsidan') && om.includes('Lägg till &lt;nyhetsbrev&gt;') && om.includes('Skriv startsidan'), 'Bygge: systemkarta, tillägg och pågående uppdrag');
  assert(!om.includes('Rita systemkartan'), 'ett klart uppdrag ersätter inte systemkartans byggda delar');
  // Cockpit A: fem skilda fakta. En komponent som saknas är planerad, aldrig pågående.
  const bana = (k) => { const i = om.indexOf('data-arb-kolumn="' + k + '"'); assert(i >= 0, 'filen ' + k); return om.slice(i, om.indexOf('</div>', i)); };
  for (const k of ['planerat', 'pagar', 'byggt', 'testat', 'driftsatt']) bana(k);
  assert(bana('planerat').includes('Kassan') && bana('planerat').includes('Saknas') && !bana('pagar').includes('Kassan'), 'saknas visas som planerat, inte pågår');
  assert(bana('planerat').includes('Lägg till &lt;nyhetsbrev&gt;') && bana('planerat').includes('Skriv startsidan'), 'mottaget tillägg och köat uppdrag är planerade');
  assert(bana('byggt').includes('Startsidan') && bana('testat').includes('Del 1: Skelett') && bana('testat').includes('Kvitto per mejl'), 'byggt ur kartan, testat ur godkänd order och verifierat tillägg');
  assert(!om.includes('Annat projekts del') && !bana('byggt').includes('Kassa') && !bana('testat').includes('Kassa'), 'den underkända delen är varken byggd eller testad');
  assert(om.includes('1 del är underkänd') && om.includes('Kassa &lt;stripe&gt;'), 'underkända delar sägs för sig');
  assert(bana('driftsatt').includes('Inget driftsatt ännu'), 'bygget pågår: inget driftsatt fast adressen finns');
  await s.ctx.flik('marknad'); om = sektion(s.h(), 'arbOmraden');
  assert(om.includes('har fastnat') && !om.includes('Annat projekt'), 'Marknad: det fastnade uppdraget räknas för sig');
  // Talen i flikarna har etiketter (Tobias 2026-11-03: "Bygge 5 · 16 · 0" var obegripligt).
  const flikText = (k) => { const m = new RegExp('data-arb-flik="' + k + '"[^>]*>[^<]*? <small>([^<]*)</small>').exec(om); return m && m[1]; };
  assert(/^\d+ planerade? · \d+ pågår · \d+ byggda? · \d+ testade? · \d+ driftsatta?$/.test(flikText('produkt')), 'Bygge-fliken: ' + flikText('produkt'));
  assert(/^\d+ planerade? · \d+ pågår · \d+ klara?$/.test(flikText('marknad')), 'Marknad-fliken har etiketter: ' + flikText('marknad'));
  assert(!/<small>\d+ · \d+ · \d+<\/small>/.test(om), 'inga tal utan etiketter');
  await s.ctx.flik('plan');

  // Väntar på dig ur läget (308): exakt beslutskön och ägarens ärenden, med länk till var man svarar.
  {
    const d = bas(); d.lage[0] = lageVantar([vantarDig(), vantarDig('Ärende: repot kan inte läsas', 'arende', U(71))]);
    // board_projects säger något annat (gammal fas, ingen väntar-flagga, ett annat nästa steg): läget gäller.
    d.board_projects[0].waiting_on_owner = false;
    const t = setup(d); await t.ctx.vy(P); const pl = sektion(t.h(), 'arbOmraden');
    assert(/data-arb-flik="plan"[^>]*>Plan <small>2 väntar på dig<\/small>/.test(pl), 'Plan-fliken räknar det som väntar ur läget');
    assert(pl.includes('Väntar på dig · 2') && pl.includes('Godkänn byggplanen') && pl.includes('href="#beslut">Svara i beslutskön →') && pl.includes('href="#cockpit">Öppna åtgärdslistan →'), 'rutan listar beslutet och ärendet med var man svarar');
    assert(/<b>Nästa steg:<\/b> Svara på: Godkänn byggplanen/.test(pl) && !pl.includes('Bygg kassan'), 'nästa steg ur läget, inte board_projects.next_action');
    assert(pl.includes('Station: <b>Station 4 av 5 · Bygg</b>') && !pl.includes('Fas: <b>Bygge'), 'Plan visar stationen, inte fasen');
    const head = sektion(t.h(), 'arbHuvud');
    assert(head.includes('<dt>Vem</dt><dd>Du <span class="chip hog">Behöver dig</span></dd>') && head.includes('Projektet har också något som väntar på dig.'), 'huvudet: du agerar, och det som väntar sägs bredvid körningen');
    const d2 = bas(); d2.lage[0] = lageVantar([vantarDig(), vantarDig('Ärende', 'arende', U(71))]); d2.agent_tasks = [];
    const t2 = setup(d2); await t2.ctx.vy(P); const head2 = sektion(t2.h(), 'arbHuvud');
    assert(head2.includes('Väntar på dig.</b> Godkänn byggplanen') && head2.includes('(och 1 till)') && head2.includes('href="#beslut">Svara i beslutskön →'), 'utan körning: det som väntar först i huvudet');
    // Motsägelserna står som röda rader, en per post.
    const m = bas(); m.lage[0] = lageRad(P, { motsagelser: ['Fasen är Bygge, men projektet har ingen godkänd byggplan.', 'Projektet är markerat som väntande på dig, men inget beslut väntar.'] });
    const tm = setup(m); await tm.ctx.vy(P); const hm = sektion(tm.h(), 'arbHuvud');
    assert.equal((hm.match(/class="styr-fel lage-motsagelse" role="alert">Motsägelse i data: /g) || []).length, 2, 'en röd rad per motsägelse');
    assert(hm.includes('Motsägelse i data: Fasen är Bygge, men projektet har ingen godkänd byggplan.'), 'motsägelsens text');
    assert(sektion(tm.h(), 'arbOmraden').includes('Motsägelse i data: Projektet är markerat som väntande'), 'motsägelserna syns också i Plan');
    // Okänt läge (308 inte i drift): okänt, aldrig noll och aldrig "inget väntar".
    const o = bas(); delete o.lage; o.board_projects[0].waiting_on_owner = true;
    const to = setup(o); await to.ctx.vy(P); const ho = to.h();
    assert(sektion(ho, 'arbHuvud').includes('Läget är okänt (308 är inte i drift eller kunde inte läsas)') && sektion(ho, 'arbHuvud').includes('<dt>Station</dt><dd><b class="styr-okand">okänd</b>'), 'okänt läge sägs i huvudet');
    assert(sektion(ho, 'arbOmraden').includes('Läget är okänt (308') && /Plan <small>läget okänt<\/small>/.test(sektion(ho, 'arbOmraden')), 'Plan och fliken säger att läget är okänt');
    assert(!/Inget[^<]*väntar på dig/.test(ho) && !ho.includes('Väntar på dig · 0') && !ho.includes('0 väntar på dig'), 'okänt läge är aldrig noll eller "inget väntar"');
    assert(!ho.includes('Väntar på dig.'), 'board_projects.waiting_on_owner är inte längre källan');
    // Ett svar som bryter kontraktet är också okänt.
    const f = bas(); f.lage[0].station = 'bygge';
    const tf = setup(f); await tf.ctx.vy(P);
    assert(sektion(tf.h(), 'arbHuvud').includes('Läget är okänt (308'), 'ett svar utanför kontraktet visas aldrig');
  }

  // Live-styrning, agenthändelser, Up next och uppdragen.
  const lv = sektion(h, 'arbLive');
  assert(lv.includes('data-arb-live="' + K1 + '"') && !lv.includes(K4) && lv.includes('Steg 3') && lv.includes('src/&lt;kassa&gt;.js') && lv.includes('data-arb-form="styr" data-arb-task="' + K1 + '"') && lv.includes('data-arb-atgard="avbryt" data-task="' + K1 + '"'), 'live: projektets körning med steg, styrning och stopp');
  const hn = sektion(h, 'arbHandelser');
  assert(hn.includes('Agentens delsteg avslutades') && !hn.includes('hemligt_annat'), 'agenthändelser bara för projektet; delsteg är inte färdig leverans');
  const up = sektion(h, 'arbUpNext');
  assert(up.includes('Up next · 1') && up.includes('Skriv startsidan') && up.includes('data-task="' + K2 + '"'), 'Up next: projektets köade uppdrag');
  const ul = sektion(h, 'arbUppdrag');
  assert(ul.includes('Uppdrag · 5') && !ul.includes('Avbrutet uppdrag') && !ul.includes('Annat projekt') && ul.includes('Kartan är &lt;ritad&gt;') && ul.includes('Fastnade. Felet: timeout'), 'uppdragslistan utan avbrutna och andra projekt');
  assert(!ul.includes('data-arb-atgard="avbryt" data-task="' + K3 + '"'), 'ett klart uppdrag kan inte avbrytas');
  // Resultatpanelen.
  assert(sektion(h, 'arbForhand').includes('href="https://alfa.example.se"'), 'förhandsvisning som länk till publicerad adress');
  const lev = sektion(h, 'arbLeverans');
  assert(lev.includes('Del 1: Skelett') && lev.includes('Godkänd i granskningen') && lev.includes('Kvitto per mejl') && !lev.includes('javascript:'), 'senaste leverans: den godkända ordern och det verifierade tillägget, utan osäker länk');
  // Cockpit A: en underkänd körning visas aldrig som leverans eller som Klart.
  assert(!/Kassa[^<]*<\/b> <span class="chip projekt">Godkänd/.test(lev) && lev.includes('Senaste avslutade körning: Rita systemkartan') && lev.includes('Leverans underkänd'), 'den senast avslutade körningen är underkänd: den står som körning, med utfallet');
  assert(!h.includes('>Klart<'), 'ingen körning heter Klart');
  assert(sektion(h, 'arbUppdrag').includes('Körning klar') && /data-arb-uppdrag="[^"]+K?/.test(h) && sektion(h, 'arbUppdrag').includes('Leverans underkänd'), 'uppdragslistan skiljer körning och leverans');
  {
    // Bara underkända ordrar: ingen leverans alls, fast uppdragen är completed.
    const d = bas(); d.zeus_byggorder = d.zeus_byggorder.filter((o) => o.status === 'underkand'); d.zeus_projekt_tillagg_status = d.zeus_projekt_tillagg_status.filter((x) => x.status !== 'verifierad');
    const t = setup(d); await t.ctx.vy(P); const l2 = sektion(t.h(), 'arbLeverans');
    assert(l2.includes('Ingen leverans är godkänd ännu') && !l2.includes('Godkänd i granskningen'), 'underkänd körning är aldrig en leverans');
    const t2 = setup(bas(), { felTabell: 'zeus_byggorder' }); await t2.ctx.vy(P);
    assert(sektion(t2.h(), 'arbLeverans').includes('role="alert"') && sektion(t2.h(), 'arbLeverans').includes('okänt'), 'oläsbara byggordrar: leveransen är okänd');
  }
  const lg = sektion(h, 'arbLoggar');
  assert(lg.includes('actions/runs/4242') && !lg.includes('9999') && lg.includes('3 min'), 'körloggar för projektets uppdrag');
  assert(!h.includes('Nödstopp') && !h.includes('Köragent') && !h.includes('nodstopp'), 'ingen Zeus-hälsa i projektcellen');

  // ---- tidslinjen ----
  assert.equal(await s.ctx.atgard(knapp('tidslinje', { task: K1 })), true);
  h = s.h();
  const tl = s.fragorDb.filter(([t]) => t === 'agent_events').pop();
  assert(tl[1].filter.length === 1 && tl[1].filter[0][0] === 'eq' && tl[1].filter[0][2] === K1, 'tidslinjen läses för det valda uppdraget');
  assert(sektion(h, 'arbUppdrag').includes('arb-tidslinje') && sektion(h, 'arbUppdrag').includes('Startade uppdraget') && sektion(h, 'arbUppdrag').includes('Dölj tidslinjen'), 'tidslinjen visas under uppdraget');
  assert.equal(await s.ctx.atgard(knapp('tidslinje', { task: K4 })), false, 'ett annat projekts tidslinje visas aldrig');
  await s.ctx.atgard(knapp('tidslinje', { task: K1 }));
  assert(!s.h().includes('arb-tidslinje'), 'tidslinjen kan döljas');

  // ---- styrning (agent_nudges) ----
  assert.equal(await s.ctx.form(form('styr', { text: 'ok' }, { arbTask: K1 })), false, 'för kort styrning skickas inte');
  assert.equal(await s.ctx.form(form('styr', { text: 'Gör kassan först' }, { arbTask: K4 })), false, 'ett annat projekts körning styrs inte');
  assert.equal(await s.ctx.form(form('styr', { text: 'Gör kassan först' }, { arbTask: K2 })), false, 'ett köat uppdrag styrs inte');
  assert.equal(s.skrivningar.length, 0);
  assert.equal(await s.ctx.form(form('styr', { text: '  Gör kassan först  ' }, { arbTask: K1 })), true);
  assert.deepEqual(s.skrivningar.pop(), ['agent_nudges', 'insert', { task_id: K1, text: 'Gör kassan först' }], 'styrningen skrivs för körningen');
  assert(s.fragor.pop().includes('Gör kassan först'), 'styrningen bekräftades');

  // ---- avbryt och stopp ----
  assert.equal(await s.ctx.atgard(knapp('avbryt', { task: K3 })), false, 'ett klart uppdrag avbryts inte');
  assert.equal(await s.ctx.atgard(knapp('avbryt', { task: K4 })), false, 'ett annat projekts uppdrag avbryts inte');
  assert.equal(s.skrivningar.length, 0);
  assert.equal(await s.ctx.atgard(knapp('avbryt', { task: K2 })), true);
  const avb = s.skrivningar.pop();
  assert(avb[0] === 'agent_tasks' && avb[1] === 'update' && avb[2].status === 'cancelled' && typeof avb[2].completed_at === 'string', 'avbryt sätter cancelled som nuvarande sida');
  assert(avb[3].some((f) => f[0] === 'eq' && f[1] === 'id' && f[2] === K2) && avb[3].some((f) => f[0] === 'in' && f[1] === 'status' && f[2].includes('pending') && !f[2].includes('completed')), 'bara det uppdraget och bara i ett avbrytbart läge');
  assert(s.fragor.pop().includes('Avbryt uppdraget?'), 'avbrottet bekräftades');
  s = setup(bas()); await s.ctx.vy(P);
  assert.equal(await s.ctx.atgard(knapp('avbryt', { task: K1 })), true);
  assert(s.fragor.pop().includes('Stoppa körningen?'), 'en pågående körning stoppas med egen fråga');
  s = setup(bas(), { confirmSvar: false }); await s.ctx.vy(P);
  assert.equal(await s.ctx.atgard(knapp('avbryt', { task: K1 })), false); assert.equal(s.skrivningar.length, 0, 'nej i bekräftelsen stoppar skrivningen');

  // Obekräftat svar låser vyn.
  s = setup(bas(), { updateSvar: { data: [], error: null } }); await s.ctx.vy(P);
  assert.equal(await s.ctx.atgard(knapp('avbryt', { task: K1 })), false, 'ingen bekräftad rad räknas inte');
  assert(s.ctx.lage().osaker && s.h().includes('kunde inte bekräftas') && s.h().includes('data-arb-atgard="kontrollerat"'), 'osäkert läge visas');
  assert(s.h().includes('data-arb-atgard="avbryt" data-task="' + K1 + '" disabled'), 'knapparna är avstängda');
  assert.equal(await s.ctx.form(form('styr', { text: 'Gör kassan först' }, { arbTask: K1 })), false);
  assert.equal(s.skrivningar.length, 1, 'ingen ny skrivning medan läget är oklart');
  await s.ctx.atgard(knapp('kontrollerat'));
  assert(!s.ctx.lage().osaker, 'låset släpps efter omläsning och ägarens intygande');
  s = setup(bas(), { insertSvar: { data: [{ id: U(60), task_id: K4, text: 'Gör kassan först' }], error: null } }); await s.ctx.vy(P);
  assert.equal(await s.ctx.form(form('styr', { text: 'Gör kassan först' }, { arbTask: K1 })), false);
  assert(s.ctx.lage().osaker, 'svar för fel uppdrag låser vyn');
  // Databasens spärr visas och låser inte.
  s = setup(bas(), { insertSvar: { data: null, error: { message: 'x zeus_spärr: körningen är redan klar' } } }); await s.ctx.vy(P);
  assert.equal(await s.ctx.form(form('styr', { text: 'Gör kassan först' }, { arbTask: K1 })), false);
  assert(!s.ctx.lage().osaker && s.ctx.lage().meddelande.includes('körningen är redan klar'), 'spärren visas som den är');

  // ---- Lägg till i projektet ----
  s = setup(bas()); await s.ctx.vy(P);
  assert(sektion(s.h(), 'arbLaggTill').includes('Utgår från kravversion 3') && sektion(s.h(), 'arbLaggTill').includes('Budgeten räcker inte'), 'tillägget utgår från förloppets kravversion');
  assert.equal(await s.ctx.form(form('lagg', { text: 'kort' })), false, 'för kort tillägg skickas inte');
  assert.equal(skriv(s).length, 0);
  assert.equal(await s.ctx.form(form('lagg', { text: 'Lägg till en sida för sponsorer' })), true);
  assert.deepEqual(skriv(s).pop(), ['zeus_projekt_lagg_till', { p_projekt: P, p_text: 'Lägg till en sida för sponsorer', p_request_id: REQ, p_bas_version: 3 }], 'tillägget med kontrollerade argument');
  assert(s.fragor.pop().includes('efter version 3'), 'tillägget bekräftades');
  s = setup(bas(), { rpcSvar: { zeus_projekt_lagg_till: (a) => ({ data: { tillagg_id: 3, project_id: P, request_id: U(78), kravversion: 4, bas_version: 3, status: 'mottagen', ny: true }, error: null }) } }); await s.ctx.vy(P);
  assert.equal(await s.ctx.form(form('lagg', { text: 'Lägg till en sida för sponsorer' })), false);
  assert(s.ctx.lage().osaker, 'svar med annat request_id låser vyn');
  s = setup(bas(), { rpcSvar: { zeus_projekt_lagg_till: { data: null, error: { message: 'zeus_konflikt: kraven har ändrats' } } } }); await s.ctx.vy(P);
  assert.equal(await s.ctx.form(form('lagg', { text: 'Lägg till en sida för sponsorer' })), false);
  assert(!s.ctx.lage().osaker && s.ctx.lage().meddelande.includes('kraven har ändrats') && s.h().includes('Lägg till en sida för sponsorer'), 'konflikten visas och utkastet finns kvar');
  const medPlan = bas(); medPlan.zeus_byggplaner = [{ id: U(90), project_id: P, status: 'godkand' }];
  s = setup(medPlan); await s.ctx.vy(P);
  assert(sektion(s.h(), 'arbLaggTill').includes('när nästa plan skrivs') && sektion(s.h(), 'arbLaggTill').includes('data-arb-form'), 'med byggplan sägs när tillägget kommer med');
  const avslutat = bas(); avslutat.board_projects = avslutat.board_projects.map((p) => (p.id === P ? { ...p, status: 'dödad' } : p));
  s = setup(avslutat); await s.ctx.vy(P);
  assert(sektion(s.h(), 'arbLaggTill').includes('avslutat') && !sektion(s.h(), 'arbLaggTill').includes('data-arb-form'), 'avslutat projekt: rutan dold, med skälet');
  const utanForlopp = bas(); utanForlopp.zeus_projekt_forlopp = [];
  s = setup(utanForlopp); await s.ctx.vy(P);
  assert(sektion(s.h(), 'arbLaggTill').includes('inget godkänt mandat') && !sektion(s.h(), 'arbLaggTill').includes('data-arb-form'), 'utan mandat är rutan dold, med skälet');
  assert(await s.ctx.form(form('lagg', { text: 'Lägg till en sida för sponsorer' })) === false && !skriv(s).length, 'och inget skickas');

  // ---- okänt är okänt ----
  s = setup(bas(), { felTabell: 'agent_tasks' }); await s.ctx.vy(P); h = s.h();
  for (const id of ['arbLive', 'arbHandelser', 'arbUpNext', 'arbUppdrag']) assert(sektion(h, id).includes('role="alert"'), id + ' är okänd när uppdragen inte kan läsas');
  assert(sektion(h, 'arbHuvud').includes('Okänt vad Zeus arbetar med') && !sektion(h, 'arbUpNext').includes('Inget väntar'), 'okända uppdrag visas aldrig som tomma');
  s = setup(bas(), { felTabell: 'agent_events' }); await s.ctx.vy(P); h = s.h();
  assert(sektion(h, 'arbHandelser').includes('role="alert"') && sektion(h, 'arbLive').includes('steg kunde inte läsas'), 'oläsbara händelser är okända');
  s = setup({ ...bas(), agent_events: [{ id: 1, task_id: K1, event_type: 'x', data: null, created_at: T }] }); await s.ctx.vy(P);
  assert(sektion(s.h(), 'arbHandelser').includes('role="alert"'), 'en händelse med oväntad form visas aldrig');
  s = setup({ ...bas(), zeus_moln_korningar: [{ id: U(31), task_id: K3, forsok: 1, status: 'okand', begard_at: T }] }); await s.ctx.vy(P);
  assert(sektion(s.h(), 'arbLoggar').includes('role="alert"'), 'en molnkörning som bryter kontraktet visas aldrig');
  s = setup(bas(), { felTabell: 'zeus_projekt_forlopp' }); await s.ctx.vy(P); h = s.h();
  assert(sektion(h, 'arbHuvud').includes('okänd') && sektion(h, 'arbForhand').includes('role="alert"') && !sektion(h, 'arbLaggTill').includes('data-arb-form'), 'oläsbart förlopp: budget och adress okända, inget tillägg');
  s = setup(bas(), { felTabell: 'zeus_systemkarta_status' }); await s.ctx.vy(P); await s.ctx.flik('produkt');
  assert(sektion(s.h(), 'arbOmraden').includes('Systemkartan kunde inte läsas') && sektion(s.h(), 'arbOmraden').includes('minst 1'), 'oläsbar systemkarta ger okända tal');
  assert(!sektion(s.h(), 'arbOmraden').includes('ingen systemkarta ännu'), 'en oläsbar karta sägs aldrig saknas');
  { const d = bas(); d.zeus_systemkarta_status = []; s = setup(d); await s.ctx.vy(P); await s.ctx.flik('produkt');
    assert(sektion(s.h(), 'arbOmraden').includes('ingen systemkarta ännu') && !sektion(s.h(), 'arbOmraden').includes('kunde inte läsas'), 'utan karta sägs det, utan felnot'); }
  s = setup(bas(), { felTabell: 'zeus_byggorder' }); await s.ctx.vy(P); await s.ctx.flik('produkt');
  assert(sektion(s.h(), 'arbOmraden').includes('Byggordrarna kunde inte läsas') && !sektion(s.h(), 'arbOmraden').includes('ingen systemkarta ännu'), 'oläsbara byggordrar sägs, kartan finns');
  s = setup(bas(), { felTabell: 'board_projects' }); await s.ctx.vy(P);
  assert(s.h().includes('Projektets läge är okänt') && !s.h().includes('data-arb-form') && !s.h().includes('arbTradar'), 'okänt projekt visar inga åtgärder');
  s = setup(bas()); await s.ctx.vy(U(99));
  assert(s.h().includes('finns inte i portföljen') && !s.h().includes('data-arb-form'), 'ett projekt som inte finns får inga åtgärder');

  // ---- byggstartens hinder och kartans godkännande (481) ----
  const KARTA = U(90);
  const hinder = (extra = {}) => ({ project_id: P, projekt: 'Alfa', karta_id: KARTA, karta: false, baslinje: true, matpunkt: true, matkontrakt: false, redan_i_drift: false, ansvarig: 'agaren', nasta_steg: 'Färdigställ och godkänn senaste systemkartan', ...extra });
  s = setup(bas()); await s.ctx.vy(P);
  assert(!s.h().includes('data-arb-start') && s.fragorDb.find(([t]) => t === 'zeus_projektstarthinder_481')[1].filter.some((f) => f[0] === 'eq' && f[1] === 'project_id' && f[2] === P), 'utan hinder: ingen ruta, läst bara för projektet');
  s = setup({ ...bas(), zeus_projektstarthinder_481: [hinder()] }); await s.ctx.vy(P); h = s.h();
  assert(h.includes('Bygget får inte starta än') && h.includes('Färdigställ och godkänn senaste systemkartan') && h.includes('2 delar: 1 finns, 0 delvis, 1 saknas'), 'hindret och kartans sammanfattning visas');
  assert(h.includes('data-arb-atgard="godkann-karta" data-karta="' + KARTA + '"'), 'knappen gäller den visade kartan');
  assert.equal(await s.ctx.atgard(knapp('godkann-karta', { karta: U(91) })), false, 'en annan karta än den visade godkänns aldrig');
  assert(!s.skrivningar.length, 'inget skrivet för en annan karta');
  s = setup({ ...bas(), zeus_projektstarthinder_481: [hinder()] }, { insertSvar: { data: [{ karta_id: KARTA, status: 'godkand' }], error: null } }); await s.ctx.vy(P);
  assert.equal(await s.ctx.atgard(knapp('godkann-karta', { karta: KARTA })), true, 'den visade kartan godkänns');
  assert.deepEqual(s.skrivningar.pop(), ['zeus_kartbeslut_481', 'insert', { karta_id: KARTA }], 'bara kartans id skrivs');
  assert(s.fragor.some((f) => f.startsWith('Godkänn systemkartan?')), 'godkännandet kräver bekräftelse');
  s = setup({ ...bas(), zeus_projektstarthinder_481: [hinder()] }, { confirmSvar: false }); await s.ctx.vy(P);
  assert.equal(await s.ctx.atgard(knapp('godkann-karta', { karta: KARTA })), false, 'nej i bekräftelsen skriver inget');
  assert(!s.skrivningar.length, 'inget skrivet utan bekräftelse');
  s = setup({ ...bas(), zeus_projektstarthinder_481: [hinder()] }, { insertSvar: { data: null, error: { message: 'new row violates row-level security policy' } } }); await s.ctx.vy(P);
  assert.equal(await s.ctx.atgard(knapp('godkann-karta', { karta: KARTA })), false, 'en nekad kvittering räknas inte som klar');
  assert(s.ctx.lage().meddelande.includes('nekades') && !s.ctx.lage().osaker, 'nekad: sägs, låser inte');
  s = setup({ ...bas(), zeus_projektstarthinder_481: [hinder()] }, { insertSvar: { data: [{ karta_id: KARTA }], error: null } }); await s.ctx.vy(P);
  assert.equal(await s.ctx.atgard(knapp('godkann-karta', { karta: KARTA })), false, 'ett svar utan status är obekräftat');
  assert(s.ctx.lage().osaker, 'obekräftat svar låser nya försök');
  { const d = { ...bas(), zeus_projektstarthinder_481: [hinder()] }; d.zeus_systemkarta_status = []; s = setup(d); await s.ctx.vy(P);
    assert(s.h().includes('Systemkartan är inte klar ännu') && !s.h().includes('data-arb-atgard="godkann-karta"'), 'utan ritad karta: ingen knapp'); }
  s = setup({ ...bas(), zeus_projektstarthinder_481: [hinder({ karta: true, baslinje: false, nasta_steg: 'Granska och godkänn baslinjen' })] }); await s.ctx.vy(P);
  assert(s.h().includes('Granska och godkänn baslinjen') && !s.h().includes('data-arb-atgard="godkann-karta"'), 'godkänd karta: hindret visas utan knapp');
  s = setup(bas(), { felTabell: 'zeus_projektstarthinder_481' }); await s.ctx.vy(P);
  assert(s.h().includes('Byggstartens hinder kunde inte läsas') && !s.h().includes('data-arb-atgard="godkann-karta"'), 'oläsbart hinder är okänt, utan knapp');

  // ---- källan ----
  const src = ['54a-arbetsrum.js', '54b-arbetsrum-vy.js', '54c-arbetsrum-skriv.js'].map((f) => read('v3/src/js/' + f)).join('');
  assert.equal([...src.matchAll(/\.update\(/g)].length, 1, 'den enda direkta uppdateringen är Avbryt');
  assert(/sb\.from\('agent_tasks'\)\.update\(\{status:'cancelled',completed_at:new Date\(\)\.toISOString\(\)\}\)\.eq\('id',id\)\.in\('status',ARB_AVBRYTBAR\)/.test(src), 'Avbryt med samma värden som nuvarande sida och bara i ett avbrytbart läge');
  assert.equal([...src.matchAll(/\.insert\(/g)].length, 2, 'de enda inläggningarna är styrningen och kartans godkännande');
  assert(/sb\.from\('zeus_kartbeslut_481'\)\.insert\(\{karta_id:id\}\)/.test(src), 'kartans godkännande lägger bara karta_id (481)');
  assert(/sb\.from\('agent_nudges'\)\.insert\(\{task_id:id,text\}\)/.test(src), 'styrningen som nuvarande sida');
  assert(!/\.delete\(|\.upsert\(/.test(src), 'inga andra tabellskrivningar');
  assert.deepEqual([...new Set([...src.matchAll(/sb\.rpc\('([a-z_]+)'/g)].map((m) => m[1]))], ['zeus_projekt_lagg_till'], 'samma RPC som nuvarande sida');
  assert(!/zeus_driftstatus|agent_workers|zeus_installningar|nodstopp'/.test(src), 'projektnivån läser aldrig Zeus hälsa eller inställningar');
  assert(!/service_role|SERVICE_ROLE|sb_secret_/.test(src), 'inga hemliga nycklar');
  const paritet = JSON.parse(read('v3/PARITET.json')).rader;
  for (const id of ['uppdrag.live-styrning', 'uppdrag.lista', 'uppdrag.avbryt', 'projekt.huvud', 'projekt.omradesflikar', 'projekt.lagg-till'])
    assert.equal(paritet.find((r) => r.id === id).status, 'byggd', id + ' är byggd');
  console.log('test-v3-arbetsrum: ok');
})().catch((e) => { console.error(e); process.exit(1); });
