# kommandobryggan-satt-malprofil-20261123

- Mål: Ägaren kan sätta målprofil via formulär i v3 som anropar `zeus_malprofil_satt` (format via `zeus_framtid_kontroll`). Sparningen bekräftas både när svaret är ett jsonb-objekt och när det är en lista med en rad.
- Ägare / reserv: cursor / claude
- Gren och sha: cursor/satt-malprofil-26e9, tip efter L-a/L-b (se senaste commit), PR #1036. main `5a5693b1` är anfader.
- Gjort: formulär + RPC; M1 (prov anropar `blMalprofilSpara`). L-a: strök orelaterad 343-lärdom. L-b: provet laddar `esc` ur `sites-admin/src/js/00-start.js`.
- Nästa steg: Exact GODKÄNN på L-tippen; grön CI; Claude mergar. Cursor mergar inte.
- Hinder: inga i koden.
- Senast uppdaterad: 2026-11-26 av cursor
