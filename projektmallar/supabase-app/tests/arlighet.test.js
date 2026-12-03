// Lika i alla Zeus projektmallar: formulärärlighet, prov-markörer och inga nycklar.
import { test } from 'node:test';
import { deepEqual as eq, ok } from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { formularFel as ff, granskaMall, latsadAdress, mallfiler, textFel } from './arlighet.js';

test('mallen är ärlig: inga låtsade mottagare, alla markörer deklarerade, inga nycklar', () => {
  eq(granskaMall(mallfiler(join(dirname(fileURLToPath(import.meta.url)), '..'))), []);
});

test('rött: låtsade mottagare, platser som ser kopplade ut, nycklar och odeklarerade markörer', () => {
  const host = ['example', 'invalid'].join('.');
  ok(ff(`<form method="post" action="https://${host}/k">`).length);
  ok(ff(`<div id="k-plats" data-url="https://${host}/k" data-zeus-prov="k">`).length);
  ok(ff('<form method="post">')[0].includes('action saknas'));
  ok(textFel(`fetch("https://${host}/x")`, 'a.js').length);
  for (const v of ['http://riktig.se/x', 'https://localhost/x', 'https://x.test/a', 'https://example.com/a', 'javascript:x']) ok(latsadAdress(v), v);
  eq(ff('<div id="k-plats" data-url="" data-zeus-prov="k">'), ['index.html: #k-plats har markör k men ingen mottagare']);
  eq(ff('<div id="k-plats" data-url="https://f.riktig.se/k">'), ['index.html: #k-plats har mottagare men saknar data-zeus-prov']);
  ok(textFel(`"${['eyJhbGciOiJIUzI1NiJ9', 'eyJyb2xlIjoiYW5vbiJ9', 'x'].join('.')}"`, 'a.js').length);
  ok(textFel('process.env.SUPABASE_SERVICE_ROLE_KEY', 'api/a.js').length);
  const bas = { '.zeus/mall.json': '{"mall":"x","version":1,"prov":{"sida":"alltid"}}', 'index.html': '<main data-zeus-prov="sida">' };
  eq(granskaMall(bas), []);
  for (const [extra, ord] of [[{ '.env': 'A=1' }, 'miljöfiler'], [{ '.env.example': 'A=x' }, 'inga värden'],
    [{ 'a.js': 'f.dataset.zeusProv = "okand";' }, 'okand'], [{ 'index.html': '<main>' }, 'sida']]) {
    ok(granskaMall({ ...bas, ...extra }).some((f) => f.includes(ord)), ord);
  }
});

test('grönt: tom plats, riktig mottagare med markör, /api/-väg och bortkommenterat', () => {
  for (const h of ['<div id="k-plats" data-url=""></div>', '<div id="k-plats" data-url="https://f.riktig.se/k" data-zeus-prov="k">',
    '<form method="post" action="/api/kontakt">', '<!-- <form action="https://x.invalid/"> -->']) eq(ff(h), [], h);
});
