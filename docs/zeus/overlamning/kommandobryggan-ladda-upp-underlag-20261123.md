# kommandobryggan-ladda-upp-underlag-20261123

- Mål: När ett projekt saknar underlag för baslinjen syns knappen "Ladda upp underlag" som leder till Under huven → Projektfiler.
- Ägare / reserv: cursor / claude
- Gren och sha: cursor/ladda-upp-underlag-26e9 @ (pågående), ingen PR ännu
- Gjort: CTA i `59f-baslinje.js` när `blKalla==='ingen'`; scroll/fokus till `#uhFiler` i `59b-projekt-underhuven.js`; prov `test-v3-ladda-upp-underlag.cjs` via `test-v3-beslut-kort.cjs`.
- Nästa steg: `node sites-admin/build.mjs`, lokala klienttester, fristående granskning, PR.
- Hinder: inga (sites-admin är C-lista — Claude mergar efter GODKÄNN+CI)
- Senast uppdaterad: 2026-11-23 19:40 CET av cursor
