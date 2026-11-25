# cursor-projektmall-vantelista-20261125

- Mål: Stödsida med väntelista (e-post, samtycke, avregistrering) och befintlig besöksräknare i projektmallen, utan nycklar; låtsad adress tills Claude K5 kopplar databasen.
- Ägare / reserv: cursor / claude
- Gren och sha: cursor/projektmall-vantelista-ac0d @ 04782d25, PR öppnas
- Gjort: index.html sektion #stod; zeus-vantelista.js (text/plain, credentials omit); mall.test.js för formulär/samtycke/inga hemligheter; npm test 9/9 grönt
- Nästa steg: Exact GODKÄNN på tip + grön CI; Claude mergar; riktig data-url när claude-k5-vantelista är i drift
- Hinder: inga för mallen; riktig endpoint väntar på Claude K5 + Tobias drift-ja (RLS)
- Senast uppdaterad: 2026-11-25 11:30 CET av cursor
