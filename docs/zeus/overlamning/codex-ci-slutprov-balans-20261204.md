# Balansera databaskedjans slutprov

Codex arbetar på `codex/ci-slutprov-balans-20261204` från main `b9a7530aafe4fbe8c92f6a9b91128bf6979c7265`. Reservation: #1243 kommentar7406192841.

Kontrakt47286798826 för #1257 nådde75-minutersgränsen i slut-2.339 tog8min10s och358 tog15min40s. #1275:s slut-3 och slut-4 blev gröna på cirka52 minuter. Flytta339 till slut-3 och358 till slut-4. Alla provblock, SQL, kontroller och tidsgränser bevaras. Förväntad avlastning är cirka24 minuter för slut-2; detta är en uppskattning tills ny CI är klar.

Sex befintliga delningsprov passerar lokalt. De kör skalets egen urvalslogik och kräver varje slutprov exakt en gång, utan luckor eller överlapp. Ingen ny lokal PostgreSQL-körning har gjorts. Fristående granskning och full CI på exakt head återstår före merge. Ingen produktionsåtgärd ingår.

PR: https://github.com/Carneteg/Project-Zeus/pull/1322 . Slutgranskning och obligatorisk CI följs här; tidigare körningar är orsaksbevis, inte gröna prov för denna ändring.
