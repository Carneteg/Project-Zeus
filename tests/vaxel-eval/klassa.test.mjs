/** Frysta evals för Växeln-klassen klassa (klass A). Bara fixturer — inget nät. */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertKlassA, loadCases, scoreAll } from './score.mjs';

const here = dirname(fileURLToPath(import.meta.url));

test('10 klass A-fall för klassa utan att facit syns i prompten', () => {
  const cases = loadCases();
  assert.equal(cases.klass, 'klassa');
  assert.equal(cases.eval_klass, 'A');
  assert.equal(cases.fall.length, 10);
  for (const f of cases.fall) {
    assert.ok(cases.etiketter.includes(f.forvantat), f.id);
  }
  assert.deepEqual(assertKlassA(cases), []);
});

test('två modellfamiljer får resultat och kostnad från inspelade svar', () => {
  const { resultat } = scoreAll(['anthropic', 'deepseek']);
  assert.equal(resultat.length, 2);
  const by = Object.fromEntries(resultat.map((r) => [r.familj, r]));
  assert.equal(by.anthropic.ratt, 10);
  assert.equal(by.deepseek.ratt, 9);
  assert.ok(by.anthropic.kostnad_kr > by.deepseek.kostnad_kr, 'anthropic ska kosta mer per samma tokens');
  for (const r of resultat) {
    assert.equal(r.n, 10);
    assert.ok(r.kostnad_kr > 0);
    assert.equal(r.per.length, 10);
  }
  // Skriv en kort rapportartefakt lokalt (gitignored via /tmp-mönster: bara i cwd under test).
  const rapport = {
    kedjesteg: 'M3',
    klass: 'klassa',
    eval_klass: 'A',
    resultat: resultat.map(({ familj, modell, ratt, n, andel, kostnad_kr }) => ({
      familj, modell, ratt, n, andel, kostnad_kr,
    })),
  };
  writeFileSync(join(here, 'last-report.json'), `${JSON.stringify(rapport, null, 2)}\n`);
  assert.ok(rapport.resultat.every((r) => typeof r.kostnad_kr === 'number'));
});
