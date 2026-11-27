# cursor-projektmall-vantelista-20261125

- Mål: K5 stödsida väntelista med samtycke, avregistrering och besöksräknare (låtsad adress). Databasen kopplas av Claude K5.
- Ägare / reserv: cursor / claude
- Gren och sha: `cursor/projektmall-vantelista-ac0d`, PR #1077, tip `b079cde3f9cb3b723aae952a0dddb930245ac9a8`.
- Gjort: Rematch main `23856ea2` (#1122), merge (ingen rebase). Konflikt i `sites-admin/v3/index.html` löst till main (projektmall-PR). `npm test` i projektmall/ 13/13 grönt. Exact granskar tippen.
- Nästa steg: Exact GODKÄNN + grön CI → etikett `klar-for-merge`. Mergas direkt efter #1076 (Tobias/Claude: "1076 du mergar", sedan #1077).
- Hinder: Riktig mottagare och avregistrering saknas (claude-k5-vantelista-20261125, Tobias drift-ja för RLS). Publicering kräver eget ja.
- Senast uppdaterad: 2026-11-27 07:00 CET av cursor
