// GET /api/konfig: Supabase-adressen och den PUBLIKA nyckeln från process.env. Bara en JWT med rollen anon
// eller en publishable-nyckel lämnas ut, aldrig en hemlig.
export function konfig(env = process.env) {
  const url = String(env.SUPABASE_URL || '').replace(/\/+$/, '');
  const nyckel = String(env.SUPABASE_ANON_KEY || '');
  if (!/^https:\/\/[a-z0-9-]+\.[a-z0-9.-]+$/i.test(url) || !publik(nyckel)) return null;
  return { supabaseUrl: url, supabaseAnonKey: nyckel };
}

export function publik(nyckel) {
  if (nyckel.startsWith('sb_publishable_')) return true;
  const delar = nyckel.split('.');
  if (delar.length !== 3) return false;
  try {
    return JSON.parse(Buffer.from(delar[1], 'base64url').toString('utf8')).role === 'anon';
  } catch {
    return false;
  }
}

export default function handler(req, res) {
  res.setHeader('cache-control', 'no-store');
  const k = konfig();
  if (!k) return res.status(503).json({ fel: 'Supabase är inte konfigurerat.' });
  return res.status(200).json(k);
}
