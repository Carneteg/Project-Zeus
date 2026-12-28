// Skriven av Zeus. Körs av Vercel vid varje bygge (npm run build):
// 1. i produktion körs nya filer i db/migrationer/ en gång var, i nummerordning, var och en i en egen transaktion
// 2. sidans filer kopieras till public/, så att SQL, skript och paketlista aldrig ligger på webben.
import { createHash } from 'node:crypto';
import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

export const MIGRATIONER = 'db/migrationer';
const LAS = 727274;
const INTE_PUBLIKT = new Set(['api', 'db', 'docs', 'node_modules', 'public', 'tests', 'package.json', 'package-lock.json',
  'vercel.json', 'ZEUS-PROJECT.json']);

export function migrationer(rot = '.') {
  const mapp = join(rot, MIGRATIONER);
  return existsSync(mapp) ? readdirSync(mapp).filter((f) => f.endsWith('.sql')).sort() : [];
}

export async function migrera(klient, rot = '.', logga = console.log) {
  await klient.query('create table if not exists public.zeus_migrationer (fil text primary key, sha256 text not null, '
    + 'kord timestamptz not null default now())');
  await klient.query('alter table public.zeus_migrationer enable row level security');
  for (const fil of migrationer(rot)) {
    const sql = readFileSync(join(rot, MIGRATIONER, fil), 'utf8');
    const sha = createHash('sha256').update(sql).digest('hex');
    await klient.query('begin');
    try {
      // Låset gäller transaktionen, så att två byggen samtidigt aldrig kör samma fil.
      await klient.query('select pg_advisory_xact_lock($1)', [LAS]);
      const { rows } = await klient.query('select sha256 from public.zeus_migrationer where fil = $1', [fil]);
      if (rows[0] && rows[0].sha256 !== sha) throw new Error('filen är redan körd men har ändrats; lägg ändringen i en ny fil');
      if (!rows[0]) {
        await klient.query(sql);
        await klient.query('insert into public.zeus_migrationer (fil, sha256) values ($1, $2)', [fil, sha]);
      }
      await klient.query('commit');
      logga(`databas: ${fil} ${rows[0] ? 'var redan körd' : 'körd'}`);
    } catch (e) {
      await klient.query('rollback').catch(() => {});
      throw new Error(`databas: ${fil} stoppade: ${e.message}`);
    }
  }
}

export function publicera(rot = '.') {
  const ut = join(rot, 'public');
  rmSync(ut, { recursive: true, force: true });
  mkdirSync(ut);
  for (const namn of readdirSync(rot)) {
    if (namn.startsWith('.') || namn.endsWith('.md') || INTE_PUBLIKT.has(namn)) continue;
    cpSync(join(rot, namn), join(ut, namn), { recursive: true });
  }
}

async function bygg() {
  if (process.env.VERCEL_ENV !== 'production') {
    console.log('databas: inget körs utanför produktion');
  } else {
    const { anslutning, DatabasSaknas } = await import('../api/_anslutning.js');
    let val;
    try { val = anslutning(process.env, ['POSTGRES_URL_NON_POOLING', 'POSTGRES_URL']); } catch (e) {
      if (!(e instanceof DatabasSaknas)) throw e;
      // Sidan ska kunna publiceras innan databasen är kopplad. Funktionerna svarar då med status 503.
      console.warn(`VARNING: ${e.message}. Inga migrationer kördes.`);
    }
    if (val) {
      const { default: pg } = await import('pg');
      const klient = new pg.Client(val);
      await klient.connect();
      try { await migrera(klient); } finally { await klient.end(); }
    }
  }
  publicera();
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  bygg().catch((e) => {
    // Adressen till databasen innehåller lösenordet och får aldrig hamna i loggen.
    console.error(/postgres(ql)?:\/\//i.test(e.message) ? 'databas: felet innehåller adressen och visas inte' : e.message);
    process.exit(1);
  });
}
