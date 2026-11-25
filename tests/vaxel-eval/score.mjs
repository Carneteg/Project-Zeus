/** Rättning och kostnad för frysta klassa-evals (klass A). Ingen nätverk. */
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));

/** kr per miljon tokens — speglar MODELLROLLER.md ungefärligt för jämförelse. */
export const PRIS = {
  anthropic: { in: 33.0, ut: 165.0 },
  deepseek: { in: 3.3, ut: 13.2 },
};

export function loadCases() {
  return JSON.parse(readFileSync(join(here, 'cases.json'), 'utf8'));
}

export function loadFixture(familj) {
  return JSON.parse(readFileSync(join(here, 'fixtures', `${familj}.json`), 'utf8'));
}

export function normalisera(svar) {
  return String(svar ?? '')
    .trim()
    .toLowerCase()
    .replace(/^["'`]+|["'`]+$/g, '')
    .replace(/[.!]+$/g, '')
    .split(/\s+/)[0];
}

export function kostnadKr(familj, usage) {
  const p = PRIS[familj];
  if (!p) throw new Error(`okänd familj ${familj}`);
  const inn = Number(usage?.input_tokens ?? 0);
  const ut = Number(usage?.output_tokens ?? 0);
  return (inn * p.in + ut * p.ut) / 1_000_000;
}

/** Klass A: förväntad etikett får inte förekomma i prompttexten. */
export function assertKlassA(cases) {
  const fel = [];
  for (const f of cases.fall) {
    const p = f.prompt.toLowerCase();
    if (p.includes(f.forvantat.toLowerCase())) {
      fel.push(`${f.id}: prompten innehåller etiketten ${f.forvantat}`);
    }
    for (const e of cases.etiketter) {
      if (e === f.forvantat) continue;
      // Tillåt andra etiketter i prompten bara om de inte är facit — men
      // klass A förbjuder att facit syns. Övriga etiketter får finnas.
    }
  }
  return fel;
}

export function scoreFamilj(cases, fixture) {
  const per = [];
  let ratt = 0;
  let kostnad = 0;
  for (const f of cases.fall) {
    const rad = fixture.svar?.[f.id];
    if (!rad) {
      per.push({ id: f.id, ok: false, skäl: 'saknar fixtur' });
      continue;
    }
    const got = normalisera(rad.text);
    const ok = got === f.forvantat.toLowerCase();
    if (ok) ratt += 1;
    const k = kostnadKr(fixture.familj, rad.usage);
    kostnad += k;
    per.push({ id: f.id, ok, forvantat: f.forvantat, fick: got, kostnad_kr: Number(k.toFixed(6)) });
  }
  return {
    familj: fixture.familj,
    modell: fixture.modell,
    n: cases.fall.length,
    ratt,
    andel: ratt / cases.fall.length,
    kostnad_kr: Number(kostnad.toFixed(6)),
    per,
  };
}

export function scoreAll(familjer = ['anthropic', 'deepseek']) {
  const cases = loadCases();
  const klassA = assertKlassA(cases);
  const resultat = familjer.map((f) => scoreFamilj(cases, loadFixture(f)));
  return { cases, klassA, resultat };
}
