# cursor-k7-pengar-sok-20261128

- Mål: K7 (#1149). Kortet Pengar visar gemensamt månadstak, Zeus egen drift och modelltrafik med värde, förbrukat och Ändra. Sökningen visar värde och Ändra direkt. Effekten läses i Kommandobryggan, ingen ny databasrad.
- Ägare / reserv: cursor / claude
- Gren och sha: cursor/k7-pengar-sok-bdfe @ 950201f50b2ae2c68149558cbe8170ea0d3ce00c, PR ingen ännu
- Gjort: Kortet och söklistan är byggda. `node sites-admin/test-v3-installningar.cjs` grönt. `python3 -m unittest tests.test_contracts tests.test_reservationer tests.test_byggplan` grönt.
- Nästa steg: Fristående granskning på exakt head, sedan Claude mergar enligt BK-A när CI är grön. Cursor mergar inte.
- Hinder: inga
- Senast uppdaterad: 2026-11-28 17:10 CET av cursor
