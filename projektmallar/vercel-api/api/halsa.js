// GET /api/halsa: visar att funktionerna körs. Inga hemligheter, ingen lagring.
export default function handler(req, res) {
  res.setHeader('cache-control', 'no-store');
  res.status(200).json({ ok: true });
}
