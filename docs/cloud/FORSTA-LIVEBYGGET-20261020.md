# Första manuella molnbygget: körordning och bevis
Datum: 2026-10-20. Status: förberett; inget aktiverings- eller leveranskvitto.
Kompletterar LIVEWORKFLOW-20261020.md och ACCEPTANSPROV-OBEMANNAD.md.

## Senaste observation
Driftvyn 11:20 Stockholm visar tobias-pc-1 aktiv på 4fa2d1493778cad37e9af09091c0c0fa4a403e75, önskad/faktisk commit lika, migrationer OK, inga verifierade körningar och inga publicerade poddprojekt.
Nattens 6/57 röda avser 04:15, inte ett aktuellt omprov. De får inte beskrivas som aktuellt gröna eller aktuellt reproducerade.
Båda projektvyerna visade efter Uppdatera projekt fortfarande "Inga produktkrav sparade". Ägarens chattbekräftelse är inte ett databaskvitto.
Browserverktyget hittar native confirm men accept() fastnar i Emulation.setFocusEmulationEnabled. Ingen ägaridentitet förfalskas och inga krav seedas via service_role.

## Förbered utan aktivering
1. Läs aktuell main och överlämningen; verifiera fyra obligatoriska kontroller på exakt head.
2. Bekräfta verklig produktkravversion via ägarens UI, efter omladdad läsning. Dokumentera version/källa/projekt; bara formulärtext räcker inte.
3. Välj en godkänd uppgift och dokumentera task/projekt, låsta kriterier, mandat, effektiv återstående byggbudget och rätt GitHubslug/Vercelmål. Uppskattad total får inte automatiskt höja budget eller minska scope.
4. Kontrollera kön och beroenden. Workflowet tar nästa tillåtna uppgift, inte ett godtyckligt projekt-ID från operatören; bevisa att rätt uppgift kommer väljas innan betalt prov.
5. Kontrollera befintlig skyddad miljö och åtkomst utan att läsa ut nycklar. Befintliga sparade nycklar ska återbrukas.
6. Förbered separat granskad aktiverings-PR med exakt kodändring nedan; ingen miljövariabel ersätter kodgrinden.

## Exakt kommande aktiveringsdiff
I cloud_runtime.py, endast efter oberoende review och grön CI:
~~~diff
-SPLIT_BUILD_READY = False
+SPLIT_BUILD_READY = True
~~~
EXECUTION_APPROVED är redan True på observerad main. Ingen ändring av budget, mandat, filpolicy eller testisolering ingår.
Denna dokumentations-PR ändrar inte flaggan.

## Övertagande och ett prov
1. Innan merge/start: inga pågående uppdrag; stoppa tobias-pc-1 via dess ägarstyrda nödstopp och avinstallera lokal autostart enligt projektregeln. Bekräfta att den inte kan hämta uppdrag. Starta inte två exekverare.
2. Merga enbart granskad aktiveringsändring enligt ägarens mandat; kontrollera main-CI.
3. Starta en ny manuell körning av zeus-build-live.yml på main. Ingen schemaläggning, ingen Re-run som nytt agentförsök.
4. Dokumentera run/attempt och resultaten för gate, prepare, agent, isolated_test, publish och reconcile. Kontrollera att vald task och båda bas-SHA matchar kvittot.
5. Verifiera riktig Gitref/commit, autentiserad Vercelbindning, HTTP-resultat och kontrollplanets beständiga kvitto. Preview är en delmilstolpe; full kravuppfyllelse måste visas separat.
6. Kör därefter avbrott/återupptagning, gammal fence, budget/kvot och saknad integration enligt ACCEPTANSPROV-OBEMANNAD. Simulerade prov märks som sådana.

## Stoppa och återställ
Vid okänt utfall: läs checkpoint/fjärrstatus, gör ingen blind ompush eller ny köning.
Stoppa nya molnclaims vid säkerhets-/identitets-/budgetfel. Återställ kodflaggan genom granskad PR och behåll körningshistorik.
Återaktivera aldrig PC-workern förrän molnkörningen är avslutad och leases/claims är avstämda. Ingen återställning får ge två exekverare.
Rapportera blockerare med exakt tjänst, felkod och nästa handling, aldrig hemligheter.

## Bevismall
| Fält | Värde |
|---|---|
| Main och granskare | Ej kvitterat |
| Kravversion och projekt-ID | Ej kvitterat |
| Task/godkännande/budget | Ej kvitterat |
| PC stoppad/autostart borttagen | Ej kvitterat |
| Run/attempt och baser | Ej kört |
| Agent/Docker/oberoende granskning | Ej kört |
| Git/Vercel/URL/checkpoint | Ej kört |
| Kostnad och återstående krav | Ej kört |
