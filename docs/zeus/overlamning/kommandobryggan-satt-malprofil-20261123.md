# kommandobryggan-satt-malprofil-20261123

- Mål: Ägaren kan sätta målprofil via formulär i v3 som anropar `zeus_malprofil_satt` (format via `zeus_framtid_kontroll`). Sparningen bekräftas både när svaret är ett jsonb-objekt och när det är en lista med en rad.
- Ägare / reserv: cursor / claude
- Gren och sha: cursor/satt-malprofil-26e9, tip `b49eaeac58dd366666db4cccaba92ac85fb95b68`, PR #1036.
- Gjort: formulär + RPC; `blMalprofilRad` läser objekt eller första raden i en lista; prov för båda formerna. Rematch 2026-11-25: vanlig merge av `origin/main` (`65fcbd83`, efter #1030/#1031/#1034). Konflikter lösta i `test-v3-beslut-kort.cjs`, `59f-baslinje.js` och ombyggd `v3/index.html` — både målprofil och ladda-upp-underlag behållna. RESERVATIONER byte-identisk med main (103 uppdrags-id). Tip-freeze efter denna push.
- Nästa steg: fristående Exact GODKÄNN på tip `b49eaeac…`; grön obligatorisk CI; Claude mergar (C-lista sites-admin; Tobias "1034, 1036 du mergar"). Cursor mergar inte.
- Hinder: inga i koden. Live-HTTP mot Supabase gick inte (egress). Returtypen i drift är `returns jsonb` i migration 237.
- Senast uppdaterad: 2026-11-25 av cursor
