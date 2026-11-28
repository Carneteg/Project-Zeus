# cursor-k7-pengar-sok-20261128

- Mål: K7 (#1149). Kortet Pengar visar gemensamt månadstak, Zeus egen drift och modelltrafik med värde, förbrukat och Ändra. Sökningen visar värde och Ändra direkt. Effekten läses i Kommandobryggan, ingen ny databasrad.
- Ägare / reserv: cursor / claude
- Gren och sha: cursor/k7-pengar-sok-bdfe, PR #1156. Kod och prov: d6caff4853b63f9cab1ad4eabc262e2a28cf1afa. GODKÄNN där från composer-2.5. Docs-raden med PR-numret ligger ovanpå och ska ha egen GODKÄNN på tip.
- Gjort: Kortet och söklistan är byggda. Saknat värde visas som tomt. Genvägen Ändra öppnar formuläret och lämnar fokus på summary. Stubbens driftbudget är 1 500 så att 5 000 bara är det gemensamma taket. `node sites-admin/test-v3-installningar.cjs` grönt. `ZEUS_WEBBLASARE_BINAR=/usr/bin/google-chrome python3 -m unittest tests.test_cockpit_live tests.test_forenklad_brygga` 35 gröna.
- Nästa steg: Claude mergar enligt BK-A när CI är grön och GODKÄNN gäller exakt tip. Cursor mergar inte.
- Hinder: GitHub Actions startar inte jobben (betalning eller utgiftstak). Samma fel på main. Tobias behöver se Billing & plans. Inte ett kodfel.
- Senast uppdaterad: 2026-11-28 17:10 CET av cursor
