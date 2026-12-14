import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const las = fil => readFileSync(new URL('../' + fil, import.meta.url), 'utf8');
function kontroll(html, namn) {
  assert.doesNotMatch(html, /\{\{|\.invalid\b/i);
  for (const monster of [/<title>([^<]+)/, /<h1[^>]*>([^<]+)/, /data-avsandare>([^<]+)/,
    ...['description','og:title','og:image','og:description','og:url','icon','canonical']
      .map(k => new RegExp('"' + k + '" (?:content|href)="([^"]+)'))]) {
    const varde = html.match(monster)?.[1]?.trim();
    assert.ok(varde && varde !== namn, String(monster));
  }
}
test('färdig sida har avsändare, värdelöfte och metadata', () => {
  const namn = JSON.parse(las('package.json')).name;
  for (const fil of ['index','om','kontakt','integritet']) {
    let html = las(fil + '.html');
    // Bara mallkällan får provas med fixtur. I ett skapat repo krävs ägarens värde.
    if (namn.startsWith('{')) html = html.replaceAll(namn, 'prov').replace(/\{\{avsandare\}\}/g, 'Testutgivare');
    kontroll(html, namn);
    assert.throws(() => kontroll(html.replace(/data-avsandare>[^<]+/, 'data-avsandare>'), namn));
    assert.throws(() => kontroll(html.replace(/<title>[^<]+/, '<title> '), namn));
  }
});
