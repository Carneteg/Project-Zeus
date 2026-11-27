# cursor-projektmall-vantelista-20261125

- Mål: K5 stödsida väntelista med samtycke, avregistrering och besöksräknare (låtsad adress). Databasen kopplas av Claude K5.
- Ägare / reserv: cursor / claude
- Gren och sha: `cursor/projektmall-vantelista-ac0d`, PR #1077, tip `2d84cd69728c42c8412017680302fe2f8c79ded5`.
- Gjort: Rematch main `5cb1d8d4` (#1111). Formulär har `method="post"` och `action="https://example.invalid/zeus-vantelista"`. `npm test` 14/14. `v3/index.html` ombyggd efter RESERVATIONER-lage.
- Nästa steg: Exact GODKÄNN + grön CI → `klar-for-merge`. Mergas efter #1076.
- Hinder: Riktig mottagare/avregistrering (claude-k5-vantelista) och Tobias drift-ja för RLS. Publicering kräver eget ja.
- Senast uppdaterad: 2026-11-27 av cursor
