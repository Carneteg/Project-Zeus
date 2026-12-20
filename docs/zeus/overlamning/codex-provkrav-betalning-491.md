# codex-provkrav-betalning-491

- Mål: kvittot ska skilja betalningsvilja och betalningskostnader från krav på fungerande betalning.
- Ägare / reserv: Codex / Claude.
- Gren och sha: codex/provkrav-betalning-491, migration i 6fcfa8c051189acdfa47ca93d094fb20c9cd82d0. Slut-sha i PR.
- Gjort: 491 efter 445 med återställning, självtest och beteendeprov. Isolerad uppspelning av order, webbresultat och kvitto: endast publiceringsgrinden kvar. Med två godkända publiceringsprov i simuleringen blev kvittot klart.
- Nästa steg: fristående granskning och CI. Efter separat driftbeslut och installation: kör ordinarie kvittoprov igen, skriv inte om gamla kvitton.
- Hinder: oförändrade brister i publiceringspaketet måste åtgärdas separat. Tre lokala K1-prov saknade Chromium-binär.
- Senast uppdaterad: 2026-12-20 16:17 CET av Codex. Äldre isoleringsprov följer samma uppdelning som 445.
- Andel byggorder godkända på första försöket: 62 av 90 (2026-12-20).
