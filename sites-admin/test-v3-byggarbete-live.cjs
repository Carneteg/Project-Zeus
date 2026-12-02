// Pröva den byggda v3-sidans läsare och HTML med samma Supabase-svar som vid normal användning.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const page = fs.readFileSync(path.join(__dirname, 'v3/index.html'), 'utf8');
const script = page.split('<script type="module">')[1].split('</script>')[0]
  .replace(/^import \{ createClient \} from .*$/m, '')
  .replace(/\bstarta\(\);\s*$/, '');
const tables = {
  pagar: 'zeus_pagar_nu', arbete: 'zeus_arbetslage', handelser: 'zeus_kodhandelser',
  projekt: 'zeus_projektens_lage', roadmap: 'zeus_roadmap',
};
const sourceTime = '2026-12-02T06:14:00.000Z';
const readTime = '2026-12-02T09:29:00.000Z';
const projectId = '00000000-0000-4000-8000-000000000072';
const xss = '<img src=x onerror=alert(7)>';
const panels = {
  pagar: 'byggarbete-pr', arbete: 'byggarbete-pr', handelser: 'byggarbete-handelser',
  projekt: 'byggarbete-projekt', roadmap: 'byggarbete-plan',
};
const rowText = {
  pagar: 'Prova strandkartan', arbete: 'Arbetsläget', handelser: 'Provaktör',
  projekt: 'Kontrollera vattennivån', roadmap: 'Prova ny mätplats',
};
function panel(html, key) {
  const id = panels[key];
  const tag = key === 'roadmap' ? 'details' : 'section';
  const match = html.match(new RegExp('<' + tag + ' [^>]*id="' + id + '"[^>]*>([\\s\\S]*?)</' + tag + '>'));
  assert.ok(match, id + ' ska visas');
  return match[1];
}
function fixture() {
  return {
    zeus_pagar_nu: [{typ: 'pr', agent: 'codex', nummer: 72, rubrik: 'Prova strandkartan',
      uppdaterad_at: sourceTime, kalla_at: sourceTime}],
    zeus_arbetslage: [{nyckel: 'pr:72', typ: 'pr', lage: 'pagar', sak: 'Bygg strandkartan',
      ansvarig: 'codex', ordning: 1, kalla: 'github', synkad_at: '2026-12-02T07:27:00.000Z',
      pr: 72, pr_lage: 'oppen', ci: 'gron', andrad_at: sourceTime}],
    zeus_kodhandelser: [{id: 9, github_id: 'push:9', tid: sourceTime, repo: 'Carneteg/Project-Zeus',
      pr: 72, handelse: 'pushad', aktor: 'Provaktör', aktor_part: 'cursor', via_app: null,
      gren: 'codex/strandkarta', gren_part: 'codex', gren_kalla: 'prefix', gren_reserv: null,
      head_sha: null, larm: ['annan_parts_gren'], mottagen_at: sourceTime}],
    zeus_projektens_lage: [{project_id: projectId, projekt: 'Strandkartan', station: 'bygg',
      lage: 'zeus_arbetar', vem: 'zeus', nasta_steg: 'Kontrollera vattennivån', varfor: null,
      sedan: sourceTime, vantar_pa_dig: [], antal_vantar: 0, motsagelser: []}],
    zeus_roadmap: [{niva: 'zeus', kolumn: 'planerat', rubrik: 'Prova ny mätplats',
      ordning: 1, kalla: 'post', tid: sourceTime}],
  };
}

function environment() {
  const rows = fixture();
  const timers = new Map();
  let unavailable = null;
  let held;
  let now = Date.parse(readTime);
  class Clock extends Date {
    constructor(...args) { super(...(args.length ? args : [now])); }
    static now() { return now; }
  }
  function response(table) {
    assert(Object.hasOwn(rows, table), 'oväntad datakälla: ' + table);
    return table === unavailable ? {data: null, error: {message: 'Källan är nere'}}
      : {data: structuredClone(rows[table]), error: null};
  }
  function queryFor(table) {
    let signal;
    const query = {
      select() { return query; }, eq() { return query; }, limit() { return query; }, order() { return query; },
      abortSignal(value) { signal = value; return query; },
      then(resolve, reject) {
        const snapshot = response(table);
        if (held?.table === table && !held.release) {
          held.signal = signal;
          held.release = () => resolve(snapshot); // Simulera en transport som svarar trots avbrottet.
          return;
        }
        return Promise.resolve(snapshot).then(resolve, reject);
      },
    };
    return query;
  }
  const sb = {
    auth: {onAuthStateChange() {}},
    from: queryFor,
    rpc(name) {
      assert.equal(name, 'zeus_projektens_lage', 'endast läs-RPC:n får användas');
      return queryFor(name);
    },
  };
  const ctx = vm.createContext({
    createClient: () => sb, Date: Clock, URL, Intl, console, AbortController,
    setTimeout(fn, delay) { const id = Symbol(); timers.set(id, {fn, at: now + delay}); return id; },
    clearTimeout(id) { timers.delete(id); },
    document: {addEventListener() {}, getElementById() { return {addEventListener() {}}; }},
    window: {addEventListener() {}}, location: {href: 'https://kb.example/v3/', hash: ''},
  });
  vm.runInContext(script + '\nthis.read=byggarbeteLas;this.render=data=>byggarbeteHtml(data)+ofArbetsplan(data);'
    + 'this.readProjects=lasProjektLage;this.project=lageRad;', ctx);
  return {
    rows, read: ctx.read, render: ctx.render, readProjects: ctx.readProjects, project: ctx.project,
    fail(table) { unavailable = table; },
    hold(table) { held = {table}; return held; },
    advance(ms) {
      now += ms;
      for (const [id, timer] of timers) if (timer.at <= now) { timers.delete(id); timer.fn(); }
    },
  };
}

async function timeoutAndRecovery(key) {
  const env = environment();
  const table = tables[key];
  const held = env.hold(table);
  const turn = () => new Promise(resolve => setImmediate(resolve));
  let partial;
  const initialRead = env.read().then(data => { partial = data; });
  await turn();
  assert.equal(typeof held.release, 'function');
  env.advance(19999);
  await turn();
  assert.equal(partial, undefined, 'den långsamma källan får sin svarstid');
  env.advance(1);
  await turn();
  assert.ok(partial, 'en hängande källa får inte hålla kvar hela vyn');
  await initialRead;
  assert.equal(held.signal?.aborted, true, 'även transporten får avbrottssignalen');
  assert.equal(partial[key], null);
  assert.match(panel(env.render(partial), key), /role="alert"/);
  for (const other of Object.keys(tables).filter(k => k !== key)) assert.equal(partial[other]?.length, 1);

  const field = key === 'roadmap' ? 'rubrik' : 'nasta_steg';
  env.rows[table][0][field] = 'Bekräftad efter timeout';
  const recovered = await env.read();
  assert.ok(panel(env.render(recovered), key).includes('Bekräftad efter timeout'));
  if (key === 'projekt') await env.readProjects();
  held.release();
  await turn();
  assert.equal(partial[key], null, 'det sena svaret ändrar inte den utlupna läsningen');
  assert.ok(panel(env.render(recovered), key).includes('Bekräftad efter timeout'));
  if (key === 'projekt') assert.equal(env.project(projectId).nasta_steg, 'Bekräftad efter timeout');
}

async function olderWorkStatus() {
  const env = environment();
  const workRow = env.rows.zeus_arbetslage[0];
  const openRow = env.rows.zeus_pagar_nu[0];
  const cases = [
    {sync: '09:00:00.000', changed: '09:05:00.000', reported: '09:19:00.000', status: 'utkast'},
    {sync: '06:28:59.999', changed: '06:04:00.000', reported: '06:15:00.000', status: 'mergad'},
    {sync: '09:10:00.000', changed: '09:05:00.000', reported: '09:19:00.000', status: 'stangd'},
  ];
  const stamp = clock => '2026-12-02T' + clock + 'Z';
  for (const sample of cases) {
    workRow.pr_lage = sample.status;
    workRow.synkad_at = stamp(sample.sync);
    workRow.andrad_at = stamp(sample.sync);
    openRow.uppdaterad_at = stamp(sample.changed);
    openRow.kalla_at = stamp(sample.reported);
    const data = await env.read();
    assert.equal(data.arbete[0].pr_lage, sample.status);
    const pr = panel(env.render(data), 'pagar');
    assert.ok(pr.includes('Prova strandkartan'));
    assert.match(pr, /Äldre arbetsläge/i);
    assert.ok(pr.includes('datetime="' + stamp(sample.sync) + '"'), 'källans synktid ska fortfarande visas');
    assert.doesNotMatch(pr, /stängd|mergad|sammanslagen|· utkast/i, 'äldre arbetsstatus ska inte motsäga aktuell öppen PR');
  }
  workRow.synkad_at = openRow.kalla_at;
  const conflict = panel(env.render(await env.read()), 'pagar');
  assert.match(conflict, /Motstridiga PR-statusar/i);
  workRow.synkad_at = stamp('09:22:00.000');
  const fresh = panel(env.render(await env.read()), 'pagar');
  assert.match(fresh, /Arbetsläget[\s\S]*?stängd/i, 'en färskare stängning får sin egen daterade status');
  assert.doesNotMatch(fresh, /Äldre arbetsläge/i);
  assert.ok(fresh.includes('datetime="2026-12-02T09:19:00.000Z"'), 'PR-rapporten har källans rapporttid');
  assert.ok(fresh.includes('datetime="2026-12-02T09:22:00.000Z"'), 'arbetsläget har sin egen synktid');
  assert.match(fresh, /10\s*(min|minuter)\b[^<]*före avläsningen/i, 'PR-rapportens ålder är relativ till läsningen');
}

async function main() {
  const env = environment();
  const first = await env.read();
  for (const key of Object.keys(tables)) assert.equal(first[key]?.length, 1, key + ' har en kontraktsgiltig rad');
  assert.equal(first.lastAt, readTime);

  for (const [key, table] of Object.entries(tables)) {
    env.fail(table);
    const partial = await env.read();
    assert.equal(partial[key], null, key + ' förblir okänd när just den källan fallerar');
    const failedHtml = env.render(partial);
    assert.match(panel(failedHtml, key), /role="alert"/, key + ' har synlig felstatus');
    for (const other of Object.keys(tables).filter(k => k !== key)) {
      assert.deepEqual(partial[other], first[other], other + ' bevaras oberoende av ' + key);
      if (panels[other] !== panels[key]) assert.ok(panel(failedHtml, other).includes(rowText[other]));
    }
    env.fail(null);
    const recovered = await env.read();
    assert.deepEqual(recovered[key], first[key], key + ' kan läsas igen efter felet');
    const recoveredPanel = panel(env.render(recovered), key);
    assert.doesNotMatch(recoveredPanel, /role="alert"/);
    assert.ok(recoveredPanel.includes(rowText[key]), key + ' visar återhämtat innehåll');
    const initialRows = env.rows[table];
    env.rows[table] = [];
    const empty = await env.read();
    assert.equal(empty[key].length, 0);
    assert.doesNotMatch(panel(env.render(empty), key), /role="alert"/, 'tomt svar är en lyckad läsning');
    env.rows[table] = initialRows;
  }

  const firstHtml = env.render(first);
  const eventHtml = panel(firstHtml, 'handelser');
  assert.equal(first.handelser[0].gren_part, 'codex');
  assert.match(eventHtml, /Utförd av Provaktör[^<]*Cursor/, 'aktören behåller sin part på en annan parts gren');
  assert.ok(eventHtml.includes('codex/strandkarta'));
  assert.match(eventHtml, /datetime="2026-12-02T06:14:00.000Z"[^>]*>[^<]*07:14/, 'källans svenska händelsetid');
  assert.match(firstHtml, /Vyn avläst <time datetime="2026-12-02T09:29:00.000Z"[^>]*>[^<]*10:29/);

  env.rows.zeus_pagar_nu[0].rubrik = 'Ny läsning av stranden ' + xss;
  env.rows.zeus_kodhandelser[0].aktor = xss;
  env.rows.zeus_projektens_lage[0].nasta_steg = xss;
  env.advance(60000);
  const second = await env.read();
  assert.equal(second.lastAt, '2026-12-02T09:30:00.000Z');
  assert.equal(second.handelser[0].tid, sourceTime, 'omläsning föryngrar inte kodhändelsen');
  const secondHtml = env.render(second);
  assert.doesNotMatch(secondHtml, /<img\b/i);
  for (const key of ['pagar', 'handelser', 'projekt']) {
    assert.ok(panel(secondHtml, key).includes('&lt;img src=x onerror=alert(7)&gt;'), key + ' skyddar källtexten');
  }
  assert.match(secondHtml, /Ny läsning av stranden/);
  assert.doesNotMatch(secondHtml, /Prova strandkartan/);
  assert.match(firstHtml, /Prova strandkartan/, 'tidigare avläsning behåller sitt eget innehåll');
  assert.match(secondHtml, /Vyn avläst <time[^>]*>[^<]*10:30/);
  assert.match(panel(secondHtml, 'handelser'), /07:14/);
  await timeoutAndRecovery('roadmap');
  await timeoutAndRecovery('projekt');
  await olderWorkStatus();
}

main().then(() => console.log('Byggarbete: läsning och rendering godkända.')).catch(error => {
  console.error(error);
  process.exitCode = 1;
});
