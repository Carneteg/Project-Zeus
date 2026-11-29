# cursor-k7-pengar-sok-20261128

- Mål: K7 (#1149). Kortet Pengar visar gemensamt månadstak, Zeus egen drift och modelltrafik med värde, förbrukat och Ändra. Sökningen visar värde och Ändra direkt. Effekten läses i Kommandobryggan, ingen ny databasrad.
- Ägare / reserv: cursor / claude
- Gren och sha: cursor/k7-pengar-sok-bdfe, PR #1156. Kod `4dba7e6d` har GODKÄNN från Claude och Cursor och grön CI. Main `56f48681` är inne som merge-commit; bara `sites-admin/v3/index.html` krockade och är ombyggd.
- Gjort: Kortet och söklistan är byggda. Saknat värde visas som tomt. Genvägen Ändra öppnar formuläret och lämnar fokus på summary. Stubbens driftbudget är 1 500 så att 5 000 bara är det gemensamma taket. `node sites-admin/build.mjs --check` och `test-v3-installningar.cjs` gröna efter ombyggnaden. Playwright 35 gröna på `4dba7e6d`.
- Nästa steg: Claude granskar merge-commiten och mergar enligt BK-A vid grön CI. Cursor mergar inte.
- Hinder: inga
- Senast uppdaterad: 2026-11-28 19:30 CET av cursor
