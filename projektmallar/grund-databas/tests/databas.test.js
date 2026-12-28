// Skriven av Zeus. Prövar databasgrunden och varje fil i db/migrationer/. Kräver varken nät eller installerade paket.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { anslutning, DatabasSaknas } from '../api/_anslutning.js';
import { lasKropp } from '../api/_kropp.js';
import { migrationer, MIGRATIONER } from '../db/bygg.js';

const rot = fileURLToPath(new URL('..', import.meta.url));
const filer = migrationer(rot);
const utanKommentarer = (sql) => sql.replace(/--.*$/gm, '').replace(/\/\*[\s\S]*?\*\//g, '');
const sql = filer.map((f) => utanKommentarer(readFileSync(`${rot}/${MIGRATIONER}/${f}`, 'utf8')));
const namn = (s) => s.replace(/"/g, '').replace(/^public\./i, '').toLowerCase();

/** Tabellerna som saknar radskydd när satserna har körts i ordning. */
function utanRadskydd(allt) {
  const skydd = new Map();
  for (const sats of allt.split(';')) {
    const bort = /^\s*drop\s+table\s+(?:if\s+exists\s+)?([\s\S]+)/i.exec(sats);
    if (bort) for (const t of bort[1].split(',')) skydd.delete(namn(t.trim().split(/\s/)[0]));
    const ny = /create\s+(?:unlogged\s+)?table\s+(?:if\s+not\s+exists\s+)?([\w."]+)/i.exec(sats);
    if (ny && !skydd.has(namn(ny[1]))) skydd.set(namn(ny[1]), false);
    const andrad = /alter\s+table\s+(?:if\s+exists\s+)?(?:only\s+)?([\w."]+)\s+([\s\S]+)/i.exec(sats);
    if (!andrad) continue;
    const [tabell, vad] = [namn(andrad[1]), andrad[2]];
    const lage = /(?:^|,)\s*(enable|disable)\s+row\s+level\s+security/i.exec(vad);
    if (lage) skydd.set(tabell, lage[1].toLowerCase() === 'enable');
    const nytt = /^rename\s+to\s+([\w."]+)/i.exec(vad);
    if (nytt) {
      skydd.set(namn(nytt[1]), skydd.get(tabell) ?? true);
      skydd.delete(tabell);
    }
  }
  return [...skydd].filter(([, pa]) => !pa).map(([t]) => t);
}

test('migrationerna är numrerade 001, 002 … utan luckor och dubbletter', () => {
  filer.forEach((f, i) => assert.match(f, new RegExp(`^${String(i + 1).padStart(3, '0')}_[a-z0-9_-]+\\.sql$`)));
});

test('varje tabell har radskydd (enable row level security)', () => {
  const saknar = utanRadskydd(sql.join('\n;'));
  assert.equal(saknar.length, 0, `${saknar.join(', ')} saknar radskydd`);
});

test('ingen migration styr transaktionen själv', () => {
  // Zeus kör varje fil i en transaktion. Ett eget commit skulle lämna halva filen kvar vid ett fel.
  sql.forEach((s, i) => assert.doesNotMatch(s.replace(/\$(\w*)\$[\s\S]*?\$\1\$/g, ''),
    /(^|;)\s*(begin|commit|rollback|start\s+transaction)\s*(;|$)/i, filer[i]));
});

test('anslutningen kontrollerar projekt och certifikat', () => {
  const ref = 'abcdefghijklmnopqrst';
  const env = (adress) => ({ POSTGRES_URL: adress, SUPABASE_PROJECT_REF: ref });
  for (const ratt of [`postgres://postgres:x@db.${ref}.supabase.co:5432/postgres?sslmode=disable`,
    `postgres://postgres.${ref}:x@aws-0-eu-north-1.pooler.supabase.com:6543/postgres`]) {
    const v = anslutning(env(ratt));
    assert.equal(v.ssl.rejectUnauthorized, true);
    assert.match(v.ssl.ca, /BEGIN CERTIFICATE/);
    assert.doesNotMatch(v.connectionString, /sslmode/);
  }
  for (const fel of [`postgres://postgres:x@db.${ref}x.supabase.co/postgres`, `postgres://postgres:x@${ref}.exempel.se/postgres`,
    `postgres://postgres.${ref}x:x@aws-0-eu-north-1.pooler.supabase.com/postgres`,
    `postgres://${ref}:x@aws-0-eu-north-1.pooler.supabase.com/postgres`]) {
    assert.throws(() => anslutning(env(fel)), /annat projekt/);
  }
  // Utan SUPABASE_PROJECT_REF finns inget att jämföra med; certifikatet kontrolleras ändå.
  assert.equal(anslutning({ POSTGRES_URL: 'postgres://a:x@db.exempel.se/b' }).ssl.rejectUnauthorized, true);
  assert.throws(() => anslutning({}), DatabasSaknas);
});

test('kroppen till en funktion ska vara ett litet JSON-objekt', async () => {
  assert.deepEqual(await lasKropp({ body: { a: 1 } }), { a: 1 });
  assert.deepEqual(await lasKropp({ body: '{"a":1}' }), { a: 1 });
  for (const body of [[1], 'x', null, '', 5]) await assert.rejects(lasKropp({ body }), { status: 400 });
  await assert.rejects(lasKropp({ body: { a: 'x'.repeat(20_000) } }), { status: 413 });
  async function* strom() { yield '{"a"'; yield ':2}'; }
  assert.deepEqual(await lasKropp(strom()), { a: 2 });
});
