// GET /api/konfig: vilka funktioner som är konfigurerade (bara ja/nej, aldrig värden).
import { mottagare } from './kontakt.js';

export default function handler(req, res) {
  res.setHeader('cache-control', 'no-store');
  res.status(200).json({ kontakt: mottagare() !== null });
}
