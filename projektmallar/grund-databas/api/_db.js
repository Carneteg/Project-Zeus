// Skriven av Zeus. Alla funktioner i api/ når databasen härifrån, aldrig med en egen anslutning.
import pg from 'pg';
import { anslutning } from './_anslutning.js';

let pool;
function hamtaPool() {
  if (!pool) {
    pool = new pg.Pool({ ...anslutning(), max: 3, idleTimeoutMillis: 5000 });
    // Utan lyssnare avslutar en bruten vilande anslutning hela funktionen.
    pool.on('error', (e) => console.error('databas:', e.code || 'anslutningen bröts'));
  }
  return pool;
}

// Raderna från en fråga. Värden skickas alltid som parametrar: fraga('select * from a where id = $1', [id]).
export async function fraga(sql, varden = []) {
  return (await hamtaPool().query(sql, varden)).rows;
}

// Kör arbete(fraga) i en transaktion. Kastar arbete rullas allt tillbaka.
export async function transaktion(arbete) {
  const klient = await hamtaPool().connect();
  let trasig;
  try {
    await klient.query('begin');
    const svar = await arbete(async (sql, varden = []) => (await klient.query(sql, varden)).rows);
    await klient.query('commit');
    return svar;
  } catch (e) {
    await klient.query('rollback').catch((fel) => { trasig = fel; });
    throw e;
  } finally {
    klient.release(trasig);
  }
}

export async function stang() {
  await pool?.end();
  pool = undefined;
}
