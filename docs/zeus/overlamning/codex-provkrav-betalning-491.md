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
