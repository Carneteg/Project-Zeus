// Kommandobryggan v3: designen följer "Zeus just nu" (Tobias 2026-11-02). Provet kräver
//  - att varje färgpar som används för text når WCAG AA (4,5:1) i både ljust och mörkt tema,
//    mätt direkt ur tokenkällan css/00-tokens.css;
//  - de fyra färgerna du, Zeus, molnet och projekten, och typsnitten för rubrik, text och siffror;
//  - att det som väntar på ägaren (beslutskön, bannern, menyns antal, ditt ja i ärendets väg) bär du-färgen;
//  - att den byggda sidan laddar typsnitten och har tokenkällan oförändrad.
const fs = require('fs'), path = require('path'), assert = require('assert');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const tokens = read('v3/src/css/00-tokens.css');
const shell = read('v3/src/css/06-designskal.css');
const skin = read('v3/src/css/04-mission-control.css');
const css = read('v3/src/css/01-base.css') + read('v3/src/css/02-komponenter.css') + skin;
const html = read('v3/index.html');

// Mission Control (O8): glasytor är genomskinliga i mörkt tema (rgba). En sådan yta mäts som den syns,
// alltså sammanvägd med sidans bakgrund --bg. transparent (glow i ljust tema) är ingen textyta och mäts inte.
const tema = { ljus: {}, mork: {} }, alfa = { ljus: {}, mork: {} };
const farg = (v) => {
  v = v.trim();
  let m = /^#([0-9a-f]{6})$/i.exec(v);
  if (m) return [0, 2, 4].map(i => parseInt(m[1].slice(i, i + 2), 16)).concat(1);
  m = /^rgba\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*([\d.]+)\s*\)$/i.exec(v);
  return m ? [+m[1], +m[2], +m[3], +m[4]] : null;
};
const hex = (c) => '#' + c.slice(0, 3).map(x => Math.round(x).toString(16).padStart(2, '0')).join('');
for (const m of tokens.matchAll(/--([a-z0-9-]+):\s*light-dark\(\s*(#[0-9a-f]{6}|rgba\([^)]*\)|transparent)\s*,\s*(#[0-9a-f]{6}|rgba\([^)]*\)|transparent)\s*\)/gi)) {
  for (const [t, v] of [['ljus', m[2]], ['mork', m[3]]]) { const c = farg(v); if (c) { alfa[t][m[1]] = c; } }
}
for (const t of ['ljus', 'mork']) {
  const bg = alfa[t].bg;
  assert(bg && bg[3] === 1, '--bg är solid i temat ' + t);
  for (const [k, c] of Object.entries(alfa[t])) tema[t][k] = hex(c[3] === 1 ? c : c.slice(0, 3).map((x, i) => x * c[3] + bg[i] * (1 - c[3])));
}
function lum(h) {
  const c = [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255).map(v => v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
  return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
}
function kontrast(a, b) { const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p); return (x + 0.05) / (y + 0.05); }

for (const f of ['bg', 'yta', 'yta-2', 'kant', 'text', 'dampad', 'du', 'du-bg', 'zeus', 'zeus-bg', 'moln', 'moln-bg', 'projekt', 'projekt-bg'])
  assert(tema.ljus[f] && tema.mork[f], 'token --' + f + ' finns i båda temana');

// [förgrund, bakgrund]: text på ytor, färgad text på sin egen bakgrund och ytans färg på en fylld etikett.
const par = [['text', 'bg'], ['text', 'yta'], ['text', 'yta-2'], ['dampad', 'bg'], ['dampad', 'yta'], ['lank', 'yta'],
  ['du', 'yta'], ['du', 'bg'], ['du', 'du-bg'], ['yta', 'du'],
  ['zeus', 'yta'], ['zeus', 'zeus-bg'], ['yta', 'zeus'],
  ['moln', 'yta'], ['moln', 'moln-bg'],
  ['projekt', 'yta'], ['projekt', 'projekt-bg'],
  ['varning', 'yta'], ['varning', 'varning-bg'], ['fel', 'yta'], ['fel', 'fel-bg'], ['text', 'du-bg'], ['text', 'fel-bg'],
  // Mission Control (O8): text på glasytorna, i beslutskortets du-ton, på ja-knapparnas toner och ytans
  // färg på de fyllda knapparna (hover, valt filter, primärknapp, live-taggen).
  ['text', 'glas'], ['text', 'glas-2'], ['dampad', 'glas'], ['dampad', 'glas-2'],
  ['du', 'glas'], ['zeus', 'glas'], ['moln', 'glas'], ['projekt', 'glas'], ['fel', 'glas'], ['ok', 'glas'], ['varning', 'glas'], ['lank', 'glas'],
  ['text', 'du-ton'], ['dampad', 'du-ton'], ['du', 'du-ton'], ['projekt', 'projekt-ton'], ['zeus', 'zeus-ton'],
  ['yta', 'projekt'], ['yta', 'moln'], ['yta', 'lank'], ['yta', 'ok'], ['yta', 'fel'], ['text', 'lada-bg'], ['dampad', 'lada-bg']];
for (const f of ['glas', 'glas-2', 'glas-kant', 'glas-kant-2', 'du-ton', 'du-kant', 'projekt-ton', 'zeus-ton', 'lada-bg', 'glow-du', 'glow-zeus', 'glow-moln', 'glow-projekt'])
  assert(new RegExp('--' + f + ':\\s*light-dark\\(').test(tokens), 'token --' + f + ' finns i båda temana');
for (const [t, namn] of Object.entries(tema)) for (const [fg, bg] of par) {
  const k = kontrast(namn[fg], namn[bg]);
  assert(k >= 4.5, `kontrast ${t}: --${fg} på --${bg} är ${k.toFixed(2)}, kravet är 4,5`);
}

assert(/--font:\s*"DM Sans"/.test(shell) && /--display:\s*"Manrope"/.test(shell) && /--mono:\s*"JetBrains Mono"/.test(tokens), 'typsnitten');
assert(/h1,h2,h3\{font-family:var\(--display\)/.test(css), 'rubrikerna i display-typsnittet');
assert(html.includes('https://fonts.googleapis.com/css2?family=DM+Sans') && html.includes('Manrope') && html.includes('JetBrains+Mono'), 'sidan laddar typsnitten');
assert(html.includes(tokens.trim().split('\n').slice(-3).join('\n')), 'den byggda sidan har tokenkällan');

// Det som väntar på ägaren bär du-färgen.
for (const [sel, krav] of [['.beslut{', 'border-left:4px solid var(--du)'], ['.banner{', 'var(--du-bg)'], ['.meny .antal{', 'background:var(--du)'],
  ['.karta-vag li.ja{', 'var(--du)'], ['.karta-vaning.du .karta-etikett{', 'var(--du)'], ['.karta-vaning.moln .karta-etikett{', 'var(--moln)'], ['.karta-del.moln{', 'var(--moln)'], ['.karta-lage .kort.vantar{', 'var(--du)']]) {
  const i = css.indexOf(sel);
  assert(i >= 0, 'regeln ' + sel + ' finns');
  assert(css.slice(i, css.indexOf('}', i)).includes(krav), sel + ' ska ha ' + krav);
}
// Skinnet (O8): laddas efter komponenterna, och cockpitens stil ligger i skinnet (inget dubbelt underhåll).
{
  const i02 = html.indexOf('id="v3-komponenter"'), i04 = html.indexOf('id="v3-mc"');
  assert(i02 > 0 && i04 > i02, 'skinnet 04-mission-control laddas efter 02-komponenter');
  assert(!html.includes('id="v3-cockpit"') && !fs.existsSync(path.join(__dirname, 'v3/src/css/03-cockpit.css')), 'ingen separat cockpit-stil kvar');
  const rm = skin.slice(skin.lastIndexOf('@media (prefers-reduced-motion:reduce)'));
  assert(rm.includes('*:not(#ckSkal.ck-motion-optin,#ckSkal.ck-motion-optin *)') && rm.includes('animation:none!important;transition:none!important'), 'reduced-motion gäller överallt utom cockpitens uttryckliga på-val');
  assert(!/color:#fff\b|color:white\b/i.test(skin), 'skinnet har ingen vit text på färgade ytor');
  // 01/02 har vit text på primär-, farlig- och ja-knappen; skinnet ersätter den med ytans färg eller tonad bakgrund.
  for (const sel of ['button.primar,summary.primar{color:var(--yta)}', 'button.farlig{background:var(--fel-bg);border-color:var(--fel);color:var(--fel)}', '.beslut .ja,.beslut.niva-zeus .ja{background:var(--projekt-ton)'])
    assert(skin.includes(sel), 'skinnet rättar vit text: ' + sel);
  assert(/\.beslut\{[^}]*animation:mcAndning/.test(skin) && /@keyframes mcAndning\{[^@]*var\(--glow-du\)/.test(skin), 'det som väntar andas i du-färgen (F2)');
  assert(/\.beslut \.vid-ja\{border-left-color:var\(--ok\)\}/.test(skin) && /\.beslut \.vid-nej\{border-left-color:var\(--fel\)\}/.test(skin), 'vid_ja och vid_nej har ok- och fel-linjer (F2)');
  assert(/:root\[data-theme="dark"\]\{--blur:14px/.test(tokens) && /--blur: 0px/.test(tokens), 'blur bara i mörkt tema; ljust tema är platt');
  for (const sel of ['.kort,.siffra,.projektkort{', '.meny{', '.topp{']) assert(skin.includes(sel) && skin.slice(skin.indexOf(sel), skin.indexOf('}', skin.indexOf(sel))).includes('blur('), sel + ' är glas');
}
// Färgad text på en fylld etikett använder ytans färg, inte vitt (vitt syns inte på ljus orange i mörkt tema).
assert(!/\.meny \.antal\{[^}]*color:#fff/.test(css), 'menyns antal har inte vit text');
// Märkena i korten ärver inte kortets dämpade textfärg (.karta-del span).
assert(css.includes('.karta-del .karta-ny,.karta-ny{') && css.includes('.karta-del .karta-till-claude,.karta-till-claude{'), 'märkena har egen färg i korten');
// Temaväxlaren under Inställningar: ljust (standard), mörkt (mörkblått) eller följ systemet.
assert(/:root\[data-theme="light"\]\{color-scheme:light\}/.test(tokens) && /:root\[data-theme="dark"\]\{color-scheme:dark\}/.test(tokens), 'data-theme styr color-scheme');
const huvud = html.slice(0, html.indexOf('</head>'));
assert(huvud.includes("localStorage.getItem('zeus.tema')") && huvud.indexOf('zeus.tema') < huvud.indexOf('id="v3-tokens"'), 'temat sätts i <head> innan sidan ritas');
assert(/dataset\.theme='light';try\{/.test(huvud), 'ljust sätts före lagringen läses, så även blockerad lagring ger ljust');
assert(html.includes('$(\'vy\').innerHTML=ritaInstallningar(instData);') && html.includes('+temaKort()'), 'Utseende finns i de grupperade inställningarna från 12 november');
{
  const vm = require('vm');
  const lagrat = {}; let fel = false;
  const rot = { dataset: {} }, toaster = [], lyssnare = {};
  const ls = { getItem: k => { if (fel) throw new Error('blockerad'); return k in lagrat ? lagrat[k] : null; },
    setItem: (k, v) => { if (fel) throw new Error('blockerad'); lagrat[k] = String(v); }, removeItem: k => { if (fel) throw new Error('blockerad'); delete lagrat[k]; } };
  const ctx = { localStorage: ls, document: { documentElement: rot, addEventListener: (t, f) => { lyssnare[t] = f; } }, toast: t => toaster.push(t),
    esc: x => String(x).replace(/[&<>"']/g, c => '&#' + c.charCodeAt(0) + ';') };
  vm.createContext(ctx);
  vm.runInContext(read('v3/src/js/47a-tema.js') + ';this.las=temaLas;this.satt=temaSatt;this.kort=temaKort;', ctx);
  assert.equal(ctx.las(), 'ljus', 'standard är ljust (Tobias 2026-12-13)');
  assert(/value="ljus" checked/.test(ctx.kort()) && /Ljust \(standard\)/.test(ctx.kort()) && /Mörkt \(mörkblått\)/.test(ctx.kort()) && /Följ systemet/.test(ctx.kort()), 'tre val, ljust valt');
  lyssnare.change({ target: { name: 'tema', type: 'radio', checked: true, value: 'mork' } });
  assert(rot.dataset.theme === 'dark' && lagrat['zeus.tema'] === 'mork' && ctx.las() === 'mork' && toaster.pop() === 'Mörkt tema', 'mörkt sätts och sparas');
  assert(/value="mork" checked/.test(ctx.kort()), 'kortet visar det sparade valet');
  ctx.satt('system');
  assert(!('theme' in rot.dataset) && lagrat['zeus.tema'] === 'system' && ctx.las() === 'system', 'systemet sparas uttryckligen');
  ctx.satt('ljus');
  assert(rot.dataset.theme === 'light' && !('zeus.tema' in lagrat), 'ljust är standard och tar bort valet');
  assert.equal(ctx.satt('<script>'), 'ljus', 'okänt värde ger ljust');
  lagrat['zeus.tema'] = 'rosa';
  assert.equal(ctx.las(), 'ljus', 'okänt sparat värde ger ljust');
  fel = true;
  assert.equal(ctx.las(), 'ljus', 'blockerad lagring ger ljust');
  assert.equal(ctx.satt('mork'), 'mork', 'temat byts även när lagringen är blockerad');
  assert.equal(rot.dataset.theme, 'dark');
}
console.log('test-v3-design: ok');

require('./test-v3-designskal.cjs');
