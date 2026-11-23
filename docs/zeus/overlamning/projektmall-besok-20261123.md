# projektmall-besok-20261123

- Mål: Projektmallen skickar sidvisning till Zeus `besok` (G4), så nya projekt har mätning från första sidan.
- Ägare / reserv: cursor / claude
- Gren och sha: cursor/projektmall-besok-26e9 @ 7708b4c8, PR #1030
- Gjort: `zeus-besok.js` + script-tagg i `projektmall/index.html`; prov i `projektmall/tests/mall.test.js` (sendBeacon text/plain, ingen cookie/lagring, MALL_MAX via `cloud.provision`).
- Nästa steg: fristående Cursor-granskning på exakt head; CI grön; merge efter GODKÄNN.
- Hinder: inga
- Senast uppdaterad: 2026-11-23 19:05 CET av cursor
