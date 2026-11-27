# cursor-projektmall-vantelista-20261125

- Mål: K5 stödsida väntelista med samtycke, avregistrering och besöksräknare (låtsad adress). Databasen kopplas av Claude K5.
- Ägare / reserv: cursor / claude
- Gren: `cursor/projektmall-vantelista-ac0d`, PR #1077. Exact binder till aktuellt PR-head.
- Gjort: Rematch main `83881a90` (#1076). Formulär `method="post"` + `action="https://example.invalid/zeus-vantelista"`. `npm test` 14/14. `v3/index.html` ombyggd efter RESERVATIONER-lage.
- Nästa steg: Mergad #1077. Databas/RLS (Claude K5) och publiceringsja kvar.
- Hinder: Riktig mottagare/avregistrering (claude-k5-vantelista) och Tobias drift-ja för RLS. Publicering kräver eget ja.
- Senast uppdaterad: 2026-11-27 av cursor
