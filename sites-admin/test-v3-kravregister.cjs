// node sites-admin/test-v3-kravregister.cjs. Endast lokala läsningar.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const las = fil => fs.readFileSync(path.join(__dirname, 'v3/src/js', fil), 'utf8');
const {lasRegister, html, r1} = vm.runInNewContext([
  las('09b-kravregister.js'), las('09c-kravunderlag.js'),
  '({lasRegister: kbKravregister, html: kbKravregisterHtml, r1: kbKravR1})'
].join('\n'));
let antal = 0;
function lika(a, b) { assert.deepEqual(a, b); antal++; }

const fore = JSON.stringify(r1);
const v = lasRegister(r1);
lika(v.rader.length, 58);
lika({...v.antal}, {verifierat:0, delprov:4, aterstar:11, okant:41, undantag:2});
lika(v.tackning, null);
lika(new Set(v.rader.map(r => r.detalj)).size, 58);
lika(html(r1).includes('Täckning: okänd'), true);
lika(html(r1).includes('#z046'), true);
lika(html(r1), html(structuredClone(r1)));
lika(JSON.stringify(r1), fore);
for (const rad of r1.rader) {
  assert.ok(Object.keys(rad).every(k => ['id','revision','status','beslut'].includes(k)));
}

// Fiktiv fryst kontrollmängd, aldrig en produktversion.
const dokument = 'a'.repeat(40);
const beslut = 'https://github.com/Carneteg/Zeus-private/issues/123#issuecomment-456';
const kvitto = {id:'Z001', revision:1, register:'R2', dokument, oberoende:true,
  lank:'https://github.com/Carneteg/Project-Zeus/actions/runs/123/job/456'};
const data = {version:'R2', dokument,
  faststallande:{version:'R2', dokument, beslut, nycklar:['Z001@1','Z002@1','Z003@1:undantag']},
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
console.log(antal, 'registerkontroller godkända');
