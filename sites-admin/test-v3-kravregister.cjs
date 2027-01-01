// node sites-admin/test-v3-kravregister.cjs. Endast lokala läsningar.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const las = fil => fs.readFileSync(path.join(__dirname, 'v3/src/js', fil), 'utf8');
const {lasRegister, html, r2} = vm.runInNewContext([
  las('09b-kravregister.js'), las('09c-kravunderlag.js'),
  '({lasRegister: kbKravregister, html: kbKravregisterHtml, r2: kbKravR2})'
].join('\n'));
let antal = 0;
function lika(a, b) { assert.deepEqual(a, b); antal++; }

lika(r2.version, 'R2');
lika(r2.faststallande, null);
const fore = JSON.stringify(r2);
const v = lasRegister(r2);
lika(v.rader.length, 67);
lika({...v.antal}, {verifierat:0, delprov:35, aterstar:24, okant:5, undantag:2, separat:1});
lika(v.tackning, null);
lika(new Set(v.rader.map(r => r.detalj)).size, 67);
lika(html(r2).includes('Täckning: okänd'), true);
lika(html(r2).includes('#z046'), true);
lika(html(r2), html(structuredClone(r2)));
lika(JSON.stringify(r2), fore);
lika(v.rader.filter(r => r.status === 'okant').map(r => r.id).join(','), 'Z011,Z018,Z034,Z054,Z058');
lika(v.rader.filter(r => r.status === 'undantag').map(r => r.id).join(','), 'Z012,Z047');
lika(v.rader.every(r => r.detalj.endsWith('/ZEUS-R2.md#'+r.id.toLowerCase())), true);
lika(v.rader.filter(r => r.status === 'undantag').every(r => !!r.belagg), true);
for (const rad of r2.rader) {
  assert.ok(Object.keys(rad).every(k => ['id','revision','status','beslut'].includes(k)));
}

// Fiktiv fryst kontrollmängd, aldrig en produktversion.
const dokument = 'a'.repeat(40);
const beslut = 'https://github.com/Carneteg/Zeus-private/issues/123#issuecomment-456';
const kvitto = {id:'Z001', revision:1, register:'R99', dokument, oberoende:true,
  lank:'https://github.com/Carneteg/Project-Zeus/actions/runs/123/job/456'};
const data = {version:'R99', dokument,
  faststallande:{version:'R99', dokument, beslut, nycklar:['Z001@1','Z002@1','Z003@1:undantag']},
  rader:[{id:'Z001', revision:1, status:'verifierat', kvitto},
    {id:'Z002', revision:1, status:'aterstar'},
    {id:'Z003', revision:1, status:'undantag', beslut}]};
function fall(mutera) {
  const d = structuredClone(data);
  mutera(d);
  return d;
}
lika(lasRegister(data).tackning, '1 av 2');
lika(html(data).includes(kvitto.lank), true);
lika(lasRegister(fall(d => d.rader.reverse())).tackning, '1 av 2');
lika(lasRegister(fall(d => d.rader[1].status = 'delprov')).tackning, '1 av 2');
for (const mutera of [
  d => d.faststallande = null, d => d.faststallande.version = 'R1',
  d => d.faststallande.dokument = 'b'.repeat(40), d => d.faststallande.beslut = null,
  d => d.faststallande.nycklar[0] = 'Z002@1', d => d.faststallande.nycklar[0] = 'Z004@1',
  d => d.rader.pop(), d => d.rader[1].revision++, d => d.rader[1].status = 'okant',
  d => d.rader[1].status = 'aktiv', d => d.rader[2].status = 'aterstar',
  d => d.rader[2].beslut = '', d => d.rader[0].kvitto = null,
  d => d.rader.push({id:'Z004',revision:1,status:'aterstar'})
]) lika(lasRegister(fall(mutera)).tackning, null);
for (const fel of [{id:'Z002'}, {revision:2}, {oberoende:false}, {register:'R1'},
  {dokument:'c'.repeat(40)}, {lank:'javascript:void(0)'}, {lank:beslut+'">'},
  {lank:'https://github.com/Carneteg/Zeus-private/blob/main/test.md'}]) {
  const d = fall(d => Object.assign(d.rader[0].kvitto, fel));
  lika(lasRegister(d).antal.verifierat, 0);
  lika(lasRegister(d).tackning, null);
}
for (const d of [null, {}, fall(d => d.rader.push(d.rader[0])),
  fall(d => d.rader[0].id = '<svg>'), fall(d => d.rader[0].revision = 0),
  fall(d => d.version = 'R0'), fall(d => d.dokument = 'main')]) {
  lika(lasRegister(d), null);
  assert.match(html(d), /kunde inte läsas/);
}
lika(html(fall(d => d.rader = [])).includes('Inga registrerade krav'), true);
const separat = fall(d => {
  d.rader.push({id:'Z046', revision:2, status:'separat', beslut});
  d.faststallande.nycklar.push('Z046@2:separat');
});
lika(lasRegister(separat).tackning, '1 av 2');
lika(lasRegister(separat).antal.separat, 1);
lika(lasRegister(r2).rader.find(r => r.id === 'Z046').revision, 2);
lika(lasRegister(r2).rader.find(r => r.id === 'Z047').status, 'undantag');
lika(html(r2).includes('Separat mål'), true);
separat.faststallande.nycklar.pop();
lika(lasRegister(separat).tackning, null);
separat.rader.at(-1).beslut = null;
lika(lasRegister(separat), null);
separat.rader.at(-1).status = 'aterstar';
const felklassad = structuredClone(r2);
felklassad.rader.find(r => r.id === 'Z046').status = 'aterstar';
lika(lasRegister(felklassad), null);
console.log(antal, 'registerkontroller godkända');
