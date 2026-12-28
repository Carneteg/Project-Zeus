// Skriven av Zeus. Läser ett JSON-objekt ur en förfrågan. Kastar ett fel med status 400 eller 413.
const fel = (status, text) => Object.assign(new Error(text), { status });

export async function lasKropp(req, maxByte = 10_000) {
  let varde;
  try { varde = req.body; } catch { throw fel(400, 'Förfrågan är inte giltig JSON'); }
  if (varde === undefined && typeof req[Symbol.asyncIterator] === 'function') {
    const delar = [];
    let langd = 0;
    for await (const del of req) {
      langd += Buffer.byteLength(del);
      if (langd > maxByte) throw fel(413, 'Förfrågan är för stor');
      delar.push(Buffer.from(del));
    }
    varde = Buffer.concat(delar);
  }
  if (Buffer.isBuffer(varde)) varde = varde.toString('utf8');
  // Vercel kan redan ha tolkat kroppen; gränsen gäller ändå.
  const text = typeof varde === 'string' ? varde : JSON.stringify(varde ?? null);
  if (Buffer.byteLength(text) > maxByte) throw fel(413, 'Förfrågan är för stor');
  if (typeof varde === 'string') {
    try { varde = JSON.parse(varde); } catch { throw fel(400, 'Förfrågan är inte giltig JSON'); }
  }
  if (!varde || typeof varde !== 'object' || Array.isArray(varde)) throw fel(400, 'Förfrågan ska vara ett JSON-objekt');
  return varde;
}
