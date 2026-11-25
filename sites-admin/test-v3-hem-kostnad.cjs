const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const kontext = vm.createContext({
  esc: text => text.replaceAll('<', '&lt;'),
  ekEnheter: belopp => BigInt(Math.round(Number(belopp) * 10000)),
  ekKr: belopp => String(Number(belopp) / 10000),
});
vm.runInContext(fs.readFileSync(path.join(__dirname, 'v3/src/js/40b-hem-kostnad.js'), 'utf8'), kontext);

const celler = [{ niva: 'projekt', project_id: 'p1', namn: '<Mingle: Projekt' }];
const poster = [
  { project_id: 'p1', kalla: 'ai', belopp_sek: '0.1001' },
  { project_id: 'p1', kalla: 'ai', belopp_sek: '0.2002' },
  { project_id: 'p1', kalla: 'github', belopp_sek: '0.4' },
  { project_id: 'p1', kalla: 'kop', belopp_sek: '9' },
  { project_id: null, kalla: 'ai', belopp_sek: '10' },
];
const html = kontext.hemProjektkostnadHtml(poster, celler);
assert.match(html, /&lt;Mingle<\/td><td class="num">0\.3003<\/td><td class="num">0\.4<\/td><td class="num">0\.7003/);
assert.match(kontext.hemProjektkostnadHtml(null, celler), /kunde inte läsas/);
assert.match(kontext.hemProjektkostnadHtml([], celler), /Inga modell- eller molnkostnader/);
