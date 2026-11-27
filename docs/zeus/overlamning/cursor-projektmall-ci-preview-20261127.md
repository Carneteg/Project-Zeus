# cursor-projektmall-ci-preview-20261127

- Mål: Mallens CI/`npm test` gröna (Elpriskollen som prov); dokumentera obligatoriska mergekontroller; Vercel Preview får visas men aldrig blockera (#1134 Cursor-skiva).
- Ägare / reserv: cursor / claude
- Gren och sha: `cursor/projektmall-ci-preview-709f` @ (PR-tip; Exact binder till head)
- Gjort:
  - README + AGENTS: obligatorisk check = `test`/`npm test`; Preview aldrig krav
  - `tests/mergekrav.js` + proven i `mall.test.js` (inkl. negativt exempel)
  - ci.yml-kommentar: Preview får aldrig bli required check
  - AGARBESLUT: Tobias 19:00/20:30 CET; reservation + v3-ombyggnad
- Nästa steg: Exact GODKÄNN på tip + grön CI; Claude mergar. Cursor mergar inte.
- Hinder: Inga. #1128 orörd.
- Senast uppdaterad: 2026-11-27 20:30 CET av cursor
