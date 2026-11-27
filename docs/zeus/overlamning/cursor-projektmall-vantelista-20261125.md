# cursor-projektmall-vantelista-20261125

- Mål: K5 stödsida väntelista med samtycke, avregistrering och besöksräknare (låtsad adress). Databasen kopplas av Claude K5.
- Ägare / reserv: cursor / claude
- Gren och sha: `cursor/projektmall-vantelista-ac0d`, PR #1077, tip `10edb7c8b33fef0b6e7edacc6b871997124cfff3`.
- Gjort: Rematch main `23856ea2` (#1122). Konflikt i `sites-admin/v3/index.html` löst till main, sedan ombyggd efter RESERVATIONER-lage så `build.mjs --check` är grön. `npm test` 13/13; contracts/reservationer unittest OK.
- Nästa steg: Exact GODKÄNN + grön CI → `klar-for-merge`. Mergas efter #1076.
- Hinder: Riktig mottagare/avregistrering (claude-k5-vantelista) och Tobias drift-ja för RLS. Publicering kräver eget ja.
- Senast uppdaterad: 2026-11-27 cirka 07:00 CET av cursor
