// Kommandobryggan v3: designen följer "Zeus just nu" (Tobias 2026-11-02). Provet kräver
//  - att varje färgpar som används för text når WCAG AA (4,5:1) i både ljust och mörkt tema,
//    mätt direkt ur tokenkällan css/00-tokens.css;
//  - de fyra färgerna du, Zeus, molnet och projekten, och typsnitten för rubrik, text och siffror;
//  - att det som väntar på ägaren (beslutskön, bannern, menyns antal, ditt ja i ärendets väg) bär du-färgen;
//  - att den byggda sidan laddar typsnitten och har tokenkällan oförändrad.
const fs = require('fs'), path = require('path'), assert = require('assert');
const read = (p) => fs.readFileSync(path.join(__dirname, p), 'utf8');
const tokens = read('v3/src/css/00-tokens.css');
const css = read('v3/src/css/01-base.css') + read('v3/src/css/02-komponenter.css');
const html = read('v3/index.html');

const tema = { ljus: {}, mork: {} };
for (const m of tokens.matchAll(/--([a-z0-9-]+):\s*light-dark\((#[0-9a-f]{6}),\s*(#[0-9a-f]{6})\)/gi)) {
  tema.ljus[m[1]] = m[2]; tema.mork[m[1]] = m[3];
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
  ['varning', 'yta'], ['varning', 'varning-bg'], ['fel', 'yta'], ['fel', 'fel-bg'], ['text', 'du-bg'], ['text', 'fel-bg']];
for (const [t, namn] of Object.entries(tema)) for (const [fg, bg] of par) {
  const k = kontrast(namn[fg], namn[bg]);
  assert(k >= 4.5, `kontrast ${t}: --${fg} på --${bg} är ${k.toFixed(2)}, kravet är 4,5`);
}

assert(/--font:\s*"Source Sans 3"/.test(tokens) && /--display:\s*"Bricolage Grotesque"/.test(tokens) && /--mono:\s*"JetBrains Mono"/.test(tokens), 'typsnitten');
assert(/h1,h2,h3\{font-family:var\(--display\)/.test(css), 'rubrikerna i Bricolage Grotesque');
assert(html.includes('https://fonts.googleapis.com/css2?family=Bricolage+Grotesque') && html.includes('Source+Sans+3') && html.includes('JetBrains+Mono'), 'sidan laddar typsnitten');
assert(html.includes(tokens.trim().split('\n').slice(-3).join('\n')), 'den byggda sidan har tokenkällan');

// Det som väntar på ägaren bär du-färgen.
for (const [sel, krav] of [['.beslut{', 'border-left:4px solid var(--du)'], ['.banner{', 'var(--du-bg)'], ['.meny .antal{', 'background:var(--du)'],
  ['.karta-vag li.ja{', 'var(--du)'], ['.karta-vaning.du .karta-etikett{', 'var(--du)'], ['.karta-vaning.moln .karta-etikett{', 'var(--moln)'], ['.karta-del.moln{', 'var(--moln)'], ['.karta-lage .kort.vantar{', 'var(--du)']]) {
  const i = css.indexOf(sel);
  assert(i >= 0, 'regeln ' + sel + ' finns');
  assert(css.slice(i, css.indexOf('}', i)).includes(krav), sel + ' ska ha ' + krav);
}
// Färgad text på en fylld etikett använder ytans färg, inte vitt (vitt syns inte på ljus orange i mörkt tema).
assert(!/\.meny \.antal\{[^}]*color:#fff/.test(css), 'menyns antal har inte vit text');
// Märkena i korten ärver inte kortets dämpade textfärg (.karta-del span).
assert(css.includes('.karta-del .karta-ny,.karta-ny{') && css.includes('.karta-del .karta-till-claude,.karta-till-claude{'), 'märkena har egen färg i korten');
// Temaväxlaren under Inställningar: följ systemet, ljust (vitt) eller mörkt (mörkblått).
assert(/:root\[data-theme="light"\]\{color-scheme:light\}/.test(tokens) && /:root\[data-theme="dark"\]\{color-scheme:dark\}/.test(tokens), 'data-theme styr color-scheme');
const huvud = html.slice(0, html.indexOf('</head>'));
assert(huvud.includes("localStorage.getItem('zeus.tema')") && huvud.indexOf('zeus.tema') < huvud.indexOf('id="v3-tokens"'), 'temat sätts i <head> innan sidan ritas');
assert(html.includes('$(\'vy\').innerHTML=temaKort()+ritaInstallningar(instData);'), 'Inställningar visar Utseende först');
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
  assert.equal(ctx.las(), 'system', 'standard är att följa systemet');
  assert(/value="system" checked/.test(ctx.kort()) && /Ljust \(vitt\)/.test(ctx.kort()) && /Mörkt \(mörkblått\)/.test(ctx.kort()), 'tre val, systemet valt');
  lyssnare.change({ target: { name: 'tema', type: 'radio', checked: true, value: 'mork' } });
  assert(rot.dataset.theme === 'dark' && lagrat['zeus.tema'] === 'mork' && ctx.las() === 'mork' && toaster.pop() === 'Mörkt tema', 'mörkt sätts och sparas');
  assert(/value="mork" checked/.test(ctx.kort()), 'kortet visar det sparade valet');
  ctx.satt('ljus');
  assert(rot.dataset.theme === 'light' && lagrat['zeus.tema'] === 'ljus', 'ljust sätts och sparas');
  ctx.satt('system');
  assert(!('theme' in rot.dataset) && !('zeus.tema' in lagrat), 'systemet tar bort valet');
  assert.equal(ctx.satt('<script>'), 'system', 'okänt värde ger systemet');
  lagrat['zeus.tema'] = 'rosa';
  assert.equal(ctx.las(), 'system', 'okänt sparat värde ger systemet');
  fel = true;
  assert.equal(ctx.las(), 'system', 'blockerad lagring ger systemet');
  assert.equal(ctx.satt('mork'), 'mork', 'temat byts även när lagringen är blockerad');
  assert.equal(rot.dataset.theme, 'dark');
}
console.log('test-v3-design: ok');
