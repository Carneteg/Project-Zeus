// POST /api/kontakt: skickar meddelandet vidare till KONTAKT_WEBHOOK_URL (miljövariabel i Vercel, aldrig i repot).
// Utan riktig mottagare svarar funktionen 503 och sidan visar inget formulär.
export function mottagare(env = process.env) {
  const u = String(env.KONTAKT_WEBHOOK_URL || '');
  const m = /^https:\/\/([a-z0-9-]+\.[a-z0-9.-]+)(?::\d+)?(?:[/?#]|$)/i.exec(u);
  return m && !/(^|\.)(invalid|test|example|localhost|local)$|(^|\.)example\.(com|net|org)$/i.test(m[1]) ? u : null;
}

function kropp(req) {
  if (req.body && typeof req.body === 'object') return req.body;
  try { return JSON.parse(String(req.body || '{}')); } catch { return {}; }
}

export default async function handler(req, res) {
  if (req.method !== 'POST') return res.status(405).json({ fel: 'Bara POST.' });
  const url = mottagare();
  if (!url) return res.status(503).json({ fel: 'Kontaktformuläret är inte konfigurerat.' });
  const b = kropp(req);
  const email = String(b.email || '').trim();
  const meddelande = String(b.meddelande || '').trim().slice(0, 4000);
  if (!email || !meddelande) return res.status(400).json({ fel: 'E-post och meddelande krävs.' });
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    return res.status(400).json({ fel: 'Ange en giltig e-postadress.' });
  }
  try {
    const r = await fetch(url, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ typ: 'kontakt', email, meddelande }),
    });
    if (r.ok) return res.status(202).json({ ok: true });
  } catch {}
  return res.status(502).json({ fel: 'Mottagaren svarade inte. Försök igen.' });
}
