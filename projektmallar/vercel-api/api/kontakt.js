// POST /api/kontakt: skickar meddelandet vidare till KONTAKT_WEBHOOK_URL (miljövariabel i Vercel, aldrig i repot).
// Utan riktig mottagare svarar funktionen 503 och sidan visar inget formulär.
const MAX_BYTE = 8192;
const FALT = new Set(['email', 'meddelande', 'webbplats']); // webbplats: honungsfälla, fylls bara av robotar

export function mottagare(env = process.env) {
  const u = String(env.KONTAKT_WEBHOOK_URL || '');
  const m = /^https:\/\/([a-z0-9-]+\.[a-z0-9.-]+)(?::\d+)?(?:[/?#]|$)/i.exec(u);
  const ok = m && !/^[\d.]+$/.test(m[1])
    && !/(^|\.)(invalid|test|example|localhost|local|internal)$|(^|\.)example\.(com|net|org)$/i.test(m[1]);
  return ok ? u : null;
}

function kropp(req) {
  try {
    const text = typeof req.body === 'string' ? req.body : JSON.stringify(req.body ?? {});
    if (Buffer.byteLength(text) > MAX_BYTE) return 'stor';
    const b = JSON.parse(text);
    return b && typeof b === 'object' && !Array.isArray(b) ? b : {};
  } catch {
    return {};
  }
}

export default async function handler(req, res) {
  if (req.method !== 'POST') return res.status(405).json({ fel: 'Bara POST.' });
  const url = mottagare();
  if (!url) return res.status(503).json({ fel: 'Kontaktformuläret är inte konfigurerat.' });
  const b = kropp(req);
  if (b === 'stor') return res.status(413).json({ fel: 'Meddelandet är för stort.' });
  if (Object.keys(b).some((k) => !FALT.has(k))) return res.status(400).json({ fel: 'Okända fält.' });
  if (b.webbplats) return res.status(202).json({ ok: true }); // honungsfällan: svara som vanligt, skicka inget
  const email = String(b.email || '').trim();
  const meddelande = String(b.meddelande || '').trim();
  if (!meddelande) return res.status(400).json({ fel: 'Meddelande krävs.' });
  if (email.length > 254 || meddelande.length > 4000 || email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    return res.status(400).json({ fel: 'Ange en giltig e-postadress och högst 4000 tecken.' });
  }
  try {
    const r = await fetch(url, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ typ: 'kontakt', ...(email ? {email} : {}), meddelande }),
    });
    if (r.ok) return res.status(202).json({ ok: true });
  } catch {}
  return res.status(502).json({ fel: 'Mottagaren svarade inte. Försök igen.' });
}
