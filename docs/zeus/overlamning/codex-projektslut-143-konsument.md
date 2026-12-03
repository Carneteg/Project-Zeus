# C7 · Sparning och frysning av en separat produktgranskning

402 gäller en separat granskningsuppgift om den release som 394 redan har observerat i projektet. Vid ett positivt omdöme använder ordinarie 143-sparning 398 för att återläsa anspråk, Växelns 324-anrop, tidigare order, byggarfamiljer, låsta krav och fullständig release-SHA. Ett avvisat godkännande återställer hela sparningen. Granskaren kan spara ett negativt omdöme. Vid första frysning gör 402 samma kontroll även för äldre sparade granskningar.

Arbetaren förbereder 398-bindningen före modellbeställningen. Efter tappat transportsvar kan den återläsa omdömet och dess entydiga anrops-ID genom 398. Om avbrottet skedde före sparning återfår samma claim sin tidigare begäransnyckel. En ny claim kräver ett eget 324-anrop. 143 kan återläsa en befintlig frysning utan att skriva. Därför stoppar installationen när den hittar en äldre, redan frusen och ännu omtagbar C7-granskning. Rollback avbryts så länge en 398-bunden uppgift fortfarande kan återupptas.

Kör `sh tests/db/projektslut_verifierare_392.sh "$ZEUS_TEST_DB"` mot den kastbara PG16-basen. Före 402 provades de två äldre negativa fallen även på #1287 med `ZEUS_C7_KRAV_KONSUMENT=1`. Båda godkändes då. De återanvänds i slutprovet tillsammans med riktig 324- och V5-bokföring, syntetiska modellsvar, 143-sparning och första frysning med omtag. Provbasens leveransläge kan jämföras före och efter.

Den ordinarie arbetarens läsning av koden och produktens beteende samt ett verkligt oberoende modellomdöme återstår. Full 143 kräver också faktisk publicering på samma SHA, verifierad efterkontroll och rätt leveranskvittens. 402 lämnar `project_requirements_verified=false`. [Huvudreservation](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7376639521)
