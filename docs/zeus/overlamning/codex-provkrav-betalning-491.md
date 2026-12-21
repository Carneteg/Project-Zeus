# codex-provkrav-betalning-491

- Mål: kvittot ska skilja betalningsvilja och betalningskostnader från krav på fungerande betalning.
- Ägare / reserv: Codex / Claude.
- Gren och sha: codex/provkrav-betalning-491, migration 491. Slut-sha i PR.
- Gjort: 491 efter 445 med återställning, självtest och beteendeprov. Isolerad uppspelning av order, webbresultat och kvitto: endast publiceringsgrinden kvar. Med två godkända publiceringsprov i simuleringen blev kvittot klart.
- Rättning 2026-12-21: ekonomiska ord i genitiv undantas också; genitiv med separat betalningssignal stoppar. MD5-kontrollen behålls för exakt känd 445 i drift. Självtest 7/7 förväntat; nytt beteendeprov och ny full CI krävs.
- Nästa steg: fristående granskning och CI. Efter separat driftbeslut och installation: kör ordinarie kvittoprov igen, skriv inte om gamla kvitton.
- Hinder: oförändrade brister i publiceringspaketet måste åtgärdas separat. Tre lokala K1-prov saknade Chromium-binär.
- Senast uppdaterad: 2026-12-21 av Codex. Äldre isoleringsprov följer samma uppdelning som 445.
- Andel byggorder godkända på första försöket: 62 av 90 (2026-12-20).

## Korrektiv återställning 2026-12-21

- #1695 mergades som 4a3866f2 mot ett annat träd än det som full CI 50719805547 prövade. AGENTS.md kanon 2026-12-16 punkt 5 kräver revert-PR.
- 491 ej installerad i drift (funktionens md5 e4684e975dcee2511af4a8e9027466c7); ingen DRIFT_JA-post. Numret markeras struken enligt reservationsregeln och återanvänds aldrig.
- Skrivskyddat PostgreSQL 17.6-miniprov med 24 syntetiska kombinationer: 491-regeln 24/24, äldre 12/24. Återspelning av Pants sparade webbläsarprov: äldre betalningskrav underkänt; projekterat sida/priser godkänt, saknade priser fortsatt underkänt. Båda publiceringsproven fortsatt underkända. Detta är inte ett driftkvitto.
- Nästa steg: nytt migrationsnummer och ny CI/granskning, därefter separat driftprövning. Gamla kvitton ändras inte.
