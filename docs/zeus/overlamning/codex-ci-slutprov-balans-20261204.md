# Balansera databaskedjans slutprov

Codex arbetar på `codex/ci-slutprov-balans-20261204` från main `b9a7530aafe4fbe8c92f6a9b91128bf6979c7265`. Reservation: #1243 kommentar7406192841.

Kontrakt47286798826 för #1257 nådde75-minutersgränsen i slut-2.339 tog8min10s och358 tog15min40s. #1275:s slut-3 och slut-4 blev gröna på cirka52 minuter. Flytta339 till slut-3 och358 till slut-4. Alla provblock, SQL, kontroller och tidsgränser bevaras. Förväntad avlastning är cirka24 minuter för slut-2; detta är en uppskattning tills ny CI är klar.

Sex befintliga delningsprov passerar lokalt. De kör skalets egen urvalslogik och kräver varje slutprov exakt en gång, utan luckor eller överlapp. Ingen ny lokal PostgreSQL-körning har gjorts. Fristående granskning och full CI på exakt head återstår före merge. Ingen produktionsåtgärd ingår.

PR: https://github.com/Carneteg/Project-Zeus/pull/1322 . Slutgranskning och obligatorisk CI följs här; tidigare körningar är orsaksbevis, inte gröna prov för denna ändring.

## Dokumentationsprov efter full CI

Fulla Pythonjobbet144929577104 hittade två äldre dokumentationstester som krävde en exakt prefix- eller suffixordning i slut-3-tabellen.375:s och403:s kontroller kräver nu att rätt nummer finns som egen post i rätt rad; andra prov före eller efter tillåts. Båda gamla felen reproducerades.30 riktade prov passerar och negativa mutationer där375 respektive403 saknas fälls fortfarande. Skrivområdet anmäldes i #1243 kommentar7406533991. Ingen SQL, migration, provlogik eller obligatorisk kontroll ändras. Ny fristående granskning och full CI krävs på slutrevisionen.
