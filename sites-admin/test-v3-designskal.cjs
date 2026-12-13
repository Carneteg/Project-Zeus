// Public interface regression for the approved cockpit design. All data reads are
// empty test responses; controls must never turn presentation into a live action.
const fs = require('fs'), path = require('path'), vm = require('vm'), assert = require('assert');
const read = p => fs.readFileSync(path.join(__dirname, p), 'utf8');
const html = read('v3/index.html');
// Check the effective palette, including the last-loaded shell overrides.
const shellCss = read('v3/src/css/06-designskal.css') + '\n' + read('v3/src/css/07-forenklad.css');
for (const file of ['06-designskal.css','07-forenklad.css']) assert(html.includes(read('v3/src/css/'+file).trim()), 'the tested build contains '+file);
assert(html.indexOf('id="v3-designskal"') > html.indexOf('id="v3-cockpit-arbete"'), 'shell CSS wins the intended cascade');
const palette = { light: {}, dark: {} };
function color(value) {
  if (value.startsWith('#')) {
    let hex = value.slice(1); if (hex.length === 3) hex = [...hex].map(c => c + c).join('');
    return [0, 2, 4].map(i => parseInt(hex.slice(i, i + 2), 16)).concat(1);
  }
  const parts = value.match(/[\d.]+/g); return parts ? parts.map(Number) : null;
}
const paletteText = read('v3/src/css/00-tokens.css') + shellCss;
for (const m of paletteText.matchAll(/--([a-z0-9-]+):\s*light-dark\(\s*(#[0-9a-f]{3,6}|rgba\([^)]*\)|transparent)\s*,\s*(#[0-9a-f]{3,6}|rgba\([^)]*\)|transparent)\s*\)/gi)) {
  for (const [theme, value] of [['light', m[2]], ['dark', m[3]]]) {
    const c = color(value); if (c) palette[theme][m[1]] = c;
  }
}
const luminance = color => color.map(v => v / 255).map(v => v <= .03928 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4)
  .reduce((sum, v, i) => sum + v * [.2126, .7152, .0722][i], 0);
const pairs = [['text','bg'], ['text','yta'], ['text','yta-2'], ['dampad','bg'], ['dampad','yta'], ['dampad','yta-2'],
  ['text','glas'], ['dampad','glas'], ['text','glas-2'], ['dampad','glas-2'], ['lank','yta'], ['du','yta'],
  ['zeus','yta'], ['moln','yta'], ['projekt','yta'], ['varning','yta'], ['fel','yta'], ['ok','yta']];
for (const [theme, colors] of Object.entries(palette)) {
  const solid = key => { const c = colors[key], base = colors.bg; assert(c, 'missing palette token ' + key);
    return c.slice(0, 3).map((v, i) => v * c[3] + base[i] * (1 - c[3])); };
  for (const [fg, bg] of pairs) {
    const [a,b] = [luminance(solid(fg)), luminance(solid(bg))].sort((a,b) => b-a);
    const ratio = (a + .05) / (b + .05);
    assert(ratio >= 4.5, `${theme} ${fg}/${bg}: ${ratio.toFixed(2)} contrast, requires 4.5`);
  }
}
const code = html.slice(html.indexOf('<script type="module">') + 22, html.lastIndexOf('</script>'))
  .replace(/^import \{ createClient \} from .*$/m, '');
const elements = new Map(), selectors = new Map(), selectorLists = new Map(), listeners = {}, rpcCalls = [], storage = new Map();
function element(id) {
  if (!elements.has(id)) elements.set(id, {
    id, innerHTML: '', textContent: '', hidden: false, value: '', dataset: {}, style: {}, isConnected: true,
    addEventListener() {}, focus() { document.activeElement = this; }, querySelector: selector => selectors.get(selector) || null, querySelectorAll: selector => selectorLists.get(selector) || [],
    getAttribute(k) { return this[k] ?? null; }, hasAttribute(k) { return Object.hasOwn(this, k); }, closest: () => null, matches: () => false, getClientRects: () => [{}],
    classList: { add() {}, remove() {}, toggle() {}, contains: () => false },
    setAttribute(k, v) { this[k] = String(v); }, removeAttribute(k) { delete this[k]; },
  });
  return elements.get(id);
}
const query = new Proxy({}, { get(_, k) {
  if (k === 'then') return (ok, fail) => Promise.resolve({ data: [], error: null }).then(ok, fail);
  return () => query;
} });
const zeusIdentityQuery = new Proxy({}, { get(_, k) {
  if (k === 'then') return (ok, fail) => Promise.resolve({ data: [{id:'00000000-0000-4000-8000-000000000099',slug:'project-zeus'}], error: null }).then(ok, fail);
  return () => zeusIdentityQuery;
} });
const sb = {
  auth: { getSession: async () => ({ data: { session: null } }), onAuthStateChange() {}, signOut: async () => ({}) },
  from: table => table === 'board_projects' ? zeusIdentityQuery : query,
  rpc: async (name, args) => { rpcCalls.push([name, args]); return { data: [], error: null }; },
};
const document = {
  documentElement: element('html'), getElementById: element, hidden: false, activeElement: null,
  addEventListener(type, fn) { (listeners[type] ||= []).push(fn); },
};
const ctx = {
  createClient: () => sb, document,
  window: { addEventListener() {}, matchMedia: () => ({ matches: false, addEventListener() {} }) },
  matchMedia: () => ({ matches: false, addEventListener() {} }),
  localStorage: { getItem: k => storage.get(k) ?? null, setItem: (k, v) => storage.set(k, String(v)), removeItem: k => storage.delete(k) },
  location: { hash: '#cockpit', href: 'https://zeus.test/v3/', reload() {} },
  setInterval() {}, setTimeout() {}, clearTimeout() {}, fetch: async () => ({ ok: false }),
  URL, Intl, Date, console, confirm: () => false,
};
vm.createContext(ctx);
vm.runInContext(code + `
this.api={routes:RUTTER,renderMenu:ritaMeny,parse:tolkaHash,href:ruttHref,
 renderCockpit:vyCockpit,themeSet:temaSatt,themeRead:temaLas, overview:ckOverview,snapshot:()=>ckData,live:ckLive,openDrawer:ckOppnaLada,openModal:ckOppnaModal,
 selectProject:id=>{valtProjekt=id;},zoom:()=>ckZoom,filterSettings:fkInstFiltrera,
 areaTabs:typeof OF_FLIKAR!=='undefined'?OF_FLIKAR:[],
 projektTeknik:async id=>{const fore=aktuellRutt;aktuellRutt=RUTT['projekt/teknik'];await vyProjektTeknik(id);const h=$('vy').innerHTML;aktuellRutt=fore;return h;}};`, ctx);
function click(selector, attrs = {}) {
  const target = { closest: s => s === selector ? { getAttribute: k => attrs[k] ?? null } : null, matches: () => false };
  for (const listener of listeners.click || []) listener({ target, preventDefault() {}, stopPropagation() {} });
}
function keydown(key, shiftKey = false) {
  let prevented = false;
  for (const listener of listeners.keydown || []) listener({ key, shiftKey, target: document.activeElement,
    preventDefault() { prevented = true; }, stopPropagation() {} });
  return prevented;
}
function links(markup) { return [...markup.matchAll(/href="(#[^"]+)"/g)].map(m => m[1]); }

(async () => {
  const { api } = ctx;
  const project = '00000000-0000-4000-8000-000000000009';
  // Every preserved route is reachable from the new contextual navigation, and
  // deep links still resolve to that same route/project identity.
  const reachable = new Set(links(html.slice(0, html.indexOf('<script type="module">'))));
  for (const route of api.routes) {
    api.selectProject(project);
    api.renderMenu(route);
    for (const node of elements.values()) for (const href of links(node.innerHTML)) reachable.add(href);
    const href = api.href(route, project);
    const parsed = api.parse(href);
    assert.equal(parsed.rutt.id, route.id, 'deep link: ' + route.id);
    if (route.cell) assert.equal(parsed.projekt, project, 'project identity survives');
  }
  // Områdesflikarna (Tobias 2026-11-24) är den synliga navigen till nya områdesrutter.
  for (const f of api.areaTabs || []) reachable.add(f.hash);
  // Fas 2+3: ett projekts tekniska vyer listas på projektets Teknik-sida (fliken Teknik).
  const teknikSida = await api.projektTeknik(project);
  for (const href of links(teknikSida)) reachable.add(href);
  element('vy').innerHTML = '';
  for (const route of api.routes) assert(reachable.has(api.href(route, project)), 'visible route entry: ' + route.id);
  assert.equal(api.parse('#unknown-route').rutt.id, 'hem');
  // Lugn startsida (Tobias 2026-12-13): tre primärval, Idag, Projekt och Zeus (#teknik); Ekonomi ligger under Zeus. Zeus förra startsida (#cockpit),
  // Väntar på dig och Inställningar nås i Idags och Teknikens undermenyer.
  api.renderMenu(api.routes.find(r => r.id === 'idag'));
  const menu = element('meny').innerHTML;
  const primary = menu.slice(menu.indexOf('class="meny-primar"'));
  assert.deepEqual(links(primary), ['#idag', '#portfolj', '#teknik'], 'three primary choices');
  assert(reachable.has('#ekonomi'), 'economy remains reachable under Zeus');
  assert(reachable.has('#zeus') && reachable.has('#cockpit') && reachable.has('#vantar'), 'system entry remains reachable in its contextual navigation');
  assert.equal(element('sekunderMeny').hidden, true, 'Idag is free from secondary navigation');
  api.renderMenu(api.routes.find(r => r.id === 'portfolj'));
  assert.equal(element('sekunderMeny').hidden, false, 'project tools appear in their context');
  assert(links(element('sekunderMeny').innerHTML).includes('#ideer'), 'ideas remain reachable');
  api.renderMenu(api.routes.find(r => r.id === 'zeus'));
  assert(links(element('sekunderMeny').innerHTML).includes('#zeus/installningar'), 'settings remain reachable');

  // Themes preserve explicit choice; light is the default (2026-12-13) and returning to it clears the choice.
  assert.equal(api.themeRead(), 'ljus', 'light is the default');
  api.themeSet('mork');
  assert.equal(document.documentElement.dataset.theme, 'dark');
  assert.equal(storage.get('zeus.tema'), 'mork');
  api.themeSet('system');
  assert.equal(document.documentElement.dataset.theme, undefined);
  assert.equal(storage.get('zeus.tema'), 'system');
  api.themeSet('ljus');
  assert.equal(document.documentElement.dataset.theme, 'light');
  assert.equal(api.themeRead(), 'ljus');
  assert.equal(storage.has('zeus.tema'), false);
  click('#temaVaxla');
  assert.equal(document.documentElement.dataset.theme, 'dark', 'sidebar theme control switches to dark');
  assert.equal(element('temaVaxlaText').textContent, 'Ljust tema', 'theme control names its next action');
  click('#temaVaxla');
  assert.equal(document.documentElement.dataset.theme, 'light', 'sidebar theme control switches back');
  assert.equal(element('temaVaxlaText').textContent, 'Mörkt tema');

  await api.renderCockpit();
  const previousHem = vm.runInContext('hemData',ctx);
  vm.runInContext('this.originalHemBas=lasHemBas;lasHemBas=async()=>{throw new Error("read failed")}',ctx);
  await api.renderCockpit();
  assert.strictEqual(vm.runInContext('hemData',ctx), previousHem, 'failed optional read must not erase the last verified order data');
  assert.strictEqual(api.snapshot().hem, null, 'the failed current source remains unknown in the displayed snapshot');
  vm.runInContext('lasHemBas=this.originalHemBas',ctx);
  let rendered = element('vy').innerHTML;
  assert(rendered.includes('ck-map-panel'), 'map has one containing panel');
  assert(rendered.indexOf('ck-map-panel') < rendered.indexOf('ck-tools'), 'toolbar belongs inside panel');
  assert(rendered.indexOf('ck-tools') < rendered.indexOf('ck-karta'), 'toolbar precedes map');
  assert(rendered.indexOf('ck-karta') < rendered.indexOf('ck-legend'), 'legend follows map');
  assert(!/Mockup ·|Simulerad signal|Designstudie|Prova ett läge/.test(rendered), 'no demonstration data or controls');
  for (const action of ['in', 'ut', 'reset']) assert(rendered.includes('data-ck-zoom="' + action + '"'), 'zoom control: ' + action);
  // A fresh main read must not hide stale optional sources behind a green age.
  const fresh = { ...api.snapshot(), gamla: {}, arbetsbild: { tasks: [], activeCount: 0, confirmedActiveCount: 0, unknownCount: 0, unavailable: [], partial: false } };
  assert(!api.overview(fresh).includes('ck-source-warning'), 'fully fresh sources show freshness');
  for (const source of ['leverantorer', 'infra', 'vaxelManad', 'korningar', 'agentAktivitet']) {
    const stale = { ...fresh, gamla: { [source]: Date.now() - 60_000 } };
    assert(api.overview(stale).includes('ck-source-warning'), source + ': stale fallback visible in overview');
    assert(api.overview({ ...fresh, [source]: null }).includes('ck-source-warning'), source + ': unavailable source visible in overview');
  }
  // 420: antalet är källans (zeus_agarlage), aldrig beslutsobjekten i sidan eller åtgärdslistans eget tal; okänd källa är "?".
  const alerts = api.overview({ ...fresh, beslut: [{id:'decision'}, {id:'alarm-1'}, {id:'alarm-2'}], larm: new Set(['alarm-1', 'alarm-2']) });
  assert(alerts.includes('? behöver ditt beslut') && !alerts.includes('behöver min åtgärd'), 'utan källan är antalet okänt, aldrig sidans egen räkning');
  const medKalla = api.overview({ ...fresh, agarlage: require('./fixtur-agarlage.cjs')({ vantar: 4 }), beslut: [{id:'decision'}] });
  assert(medKalla.includes('4 behöver ditt beslut'), 'antalet följer källan, inte beslutsobjekten');
  assert(alerts.includes('2 larm'), 'alarms remain visible in the main overview');
  assert.equal(links(alerts).filter(href => href === '#beslut').length, 1, 'larm har kvar länken till beslutskön');
  assert.equal(links(alerts).filter(href => href === '#vantar').length, 1, 'antalet leder till Väntar på dig');
  assert.equal(links(alerts).filter(href => href === '#cockpit').length, 1, 'åtgärdslistan går fortfarande att nå');
  const onlyAlerts = api.overview({ ...fresh, beslut: [{id:'alarm-1'}], larm: new Set(['alarm-1']) });
  assert(onlyAlerts.includes('1 larm'), 'alarm-only queue is never silently empty');
  assert(rendered.includes('--ck-width:100%') && rendered.includes('--ck-min-width:620px'), 'base zoom emits supported CSS lengths');
  for (const action of ['in', 'ut', 'reset']) selectors.set('[data-ck-zoom="' + action + '"]', element('zoom-' + action));
  const before = rpcCalls.length;
  assert.equal(api.zoom(), 100);
  for (let i = 0; i < 12; i++) click('[data-ck-zoom]', { 'data-ck-zoom': 'in' });
  assert.equal(api.zoom(), 140, 'zoom upper bound');
  assert.equal(document.activeElement, element('zoom-in'), 'zoom redraw restores keyboard focus');
  await api.renderCockpit();
  assert.equal(api.zoom(), 140, 'live refresh preserves zoom');
  assert(element('vy').innerHTML.includes('--ck-width:140%') && element('vy').innerHTML.includes('--ck-min-width:868px'), 'zoom updates actual CSS lengths without typed multiplication');
  for (let i = 0; i < 12; i++) click('[data-ck-zoom]', { 'data-ck-zoom': 'ut' });
  assert.equal(api.zoom(), 80, 'zoom lower bound');
  click('[data-ck-zoom]', { 'data-ck-zoom': 'reset' });
  assert.equal(api.zoom(), 100, 'zoom reset');
  assert.equal(document.activeElement, element('zoom-reset'), 'zoom reset preserves keyboard position');
  selectors.set('[data-ck-rorelse]', element('motion-control'));
  click('[data-ck-rorelse]');
  assert.equal(document.activeElement, element('motion-control'), 'motion redraw restores keyboard focus');
  const opener = element('drawer-opener'); opener['data-ck-nod'] = 'all';
  selectors.set('[data-ck-nod="all"]', opener);
  const first = element('dialog-first'), last = element('dialog-last');
  const dialog = { querySelector: () => first, querySelectorAll: () => [first, last], contains: el => el === first || el === last };
  selectors.set('#ckLada.oppna', dialog);
  opener.focus(); api.openDrawer('all');
  assert.equal(document.activeElement, first, 'opening drawer moves focus inside');
  assert.equal(keydown('Tab', true), true, 'Shift+Tab at first prevents focus escape');
  assert.equal(document.activeElement, last, 'Shift+Tab wraps to last');
  assert.equal(keydown('Tab'), true, 'Tab at last prevents focus escape');
  assert.equal(document.activeElement, first, 'Tab wraps to first');
  keydown('Escape');
  assert.equal(api.live.lada, null, 'Escape closes drawer');
  assert.equal(document.activeElement, opener, 'Escape restores originating node focus');
  const modalSelector = '[data-ck-modal="riktning"][data-pid="' + project + '"]';
  const modalOpener = element('modal-opener'), hiddenDuplicate = element('hidden-modal-duplicate');
  hiddenDuplicate.getClientRects = () => [];
  selectors.set(modalSelector, hiddenDuplicate);
  selectorLists.set(modalSelector, [hiddenDuplicate, modalOpener]);
  selectors.set('.ck-modal', dialog);
  modalOpener.focus(); api.openModal('riktning', project);
  assert.equal(document.activeElement, first, 'opening direction modal moves focus inside');
  keydown('Escape');
  assert.equal(api.live.modal, null, 'Escape closes modal');
  assert.equal(document.activeElement, modalOpener, 'connected origin wins over earlier duplicates');

  // A visible map node and card can represent the same provider. A mouse click
  // does not necessarily focus its target, so use the forwarded event target.
  const providerId = 'lev:anthropic', nodeSelector = '[data-ck-nod="' + providerId + '"]';
  const mapNode = element('provider-map'), oldCard = element('provider-card-old'), newCard = element('provider-card-new');
  for (const card of [oldCard, newCard]) {
    card['data-ck-nod'] = providerId; card['data-ck-k'] = 'kort:' + providerId;
    card.matches = selector => selector === nodeSelector;
    card.closest = selector => selector === '[data-ck-nod]' || selector === '[data-ck-k],.ck-beslut-kort[data-ck-r]' ? card : null;
  }
  selectors.set(nodeSelector, mapNode);
  selectorLists.set(nodeSelector, [mapNode, newCard]);
  selectors.set('[data-ck-k="kort:' + providerId + '"]', newCard);
  element('unrelated-focused-control').focus();
  for (const listener of listeners.click || []) listener({ target: oldCard, preventDefault() {}, stopPropagation() {} });
  oldCard.isConnected = false; // actual redraw replaced the clicked card
  keydown('Escape');
  assert.equal(document.activeElement, newCard, 'redrawn provider card wins over same-id visible map node');

  // Two decisions for one project have identical action attributes. Restore
  // within the initiating decision row, even after the whole row was replaced.
  const decisionKey = 'decision-1', oldDecision = element('old-decision'), newDecision = element('new-decision');
  oldDecision['data-ck-r'] = newDecision['data-ck-r'] = decisionKey;
  const decisionButton = element('old-decision-button'), replacement = element('new-decision-button');
  decisionButton.closest = selector => selector === '[data-ck-k],.ck-beslut-kort[data-ck-r]' ? oldDecision : null;
  newDecision.querySelectorAll = selector => selector === modalSelector ? [hiddenDuplicate, replacement] : [];
  selectors.set('.ck-beslut-kort[data-ck-r="' + decisionKey + '"]', newDecision);
  selectorLists.set(modalSelector, [modalOpener, hiddenDuplicate, replacement]);
  api.openModal('riktning', project, decisionButton);
  decisionButton.isConnected = false;
  api.openModal('auktoritet', project, first); // nested switch retains original origin
  keydown('Escape');
  assert.equal(document.activeElement, replacement, 'nested modal restores same redrawn decision row');

  // An action inside the drawer must not return to an identical background
  // decision action. If that action disappears, stay in the visible drawer.
  const drawerTrigger = element('drawer-modal-opener');
  dialog['data-ck-k'] = 'lada';
  dialog.hasAttribute = key => key === 'data-ck-k';
  dialog.getAttribute = key => dialog[key] ?? null;
  drawerTrigger.closest = selector => selector === '[data-ck-k],.ck-beslut-kort[data-ck-r]' ? dialog : null;
  let drawerTargets = [hiddenDuplicate, drawerTrigger];
  dialog.querySelectorAll = selector => selector === modalSelector ? drawerTargets : [first, last];
  selectors.set('[data-ck-k="lada"]', dialog);
  selectors.set('[data-ck-flik][aria-selected="true"]', element('selected-map-tab'));
  opener.focus(); api.openDrawer('all');
  drawerTrigger.focus(); api.openModal('riktning', project);
  drawerTrigger.isConnected = false;
  const drawerReplacement = element('drawer-replacement');
  drawerTargets = [hiddenDuplicate, drawerReplacement];
  keydown('Escape');
  assert.equal(document.activeElement, drawerReplacement, 'modal restores action in originating drawer');
  drawerTrigger.isConnected = true;
  api.openModal('riktning', project, drawerTrigger);
  drawerTrigger.isConnected = false; drawerTargets = [];
  keydown('Escape');
  assert.equal(document.activeElement, first, 'missing drawer action falls back to the visible drawer');
  drawerTrigger.isConnected = true; drawerTrigger.disabled = false;
  drawerTargets = [hiddenDuplicate, drawerTrigger];
  api.openModal('riktning', project, drawerTrigger);
  drawerTrigger.disabled = true; // source refresh revoked this action while modal was open
  keydown('Escape');
  assert.equal(document.activeElement, first, 'disabled connected opener is skipped in favor of the visible drawer');
  keydown('Escape');
  assert.equal(api.live.lada, null);
  assert.equal(document.activeElement, opener);

  // A removed origin outside a drawer must not leave focus inside a now-hidden
  // modal. The current map tab is the last safe visible destination.
  api.openModal('riktning', project, decisionButton);
  newDecision.querySelectorAll = () => [];
  keydown('Escape');
  assert.equal(document.activeElement, element('selected-map-tab'), 'missing origin falls back to current map tab');
  assert(rpcCalls.slice(before).every(([name]) => ['zeus_projekt_puls', 'zeus_projektens_lage', 'zeus_agarlage'].includes(name)), 'zoom performs no write RPC');
  // Gemini 4555799255/4555799290: a detached view must not throw from a delegated event.
  const lookup = document.getElementById;
  document.getElementById = id => id === 'vy' ? null : lookup(id);
  assert.doesNotThrow(() => api.filterSettings('budget'), 'search tolerates an unmounted view');
  assert.doesNotThrow(() => click('[data-fk-installning],[data-fk-logg]', {'data-fk-installning':'budget.manadstak_totalt_sek'}), 'settings shortcut tolerates an unmounted view');
  document.getElementById = lookup;
  console.log('test-v3-designskal: ok (routes, theme, contrast, sources, panel, zoom, focus, no write effects)');
})().catch(error => { console.error(error); process.exitCode = 1; });
