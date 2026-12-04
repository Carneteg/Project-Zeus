# C7 · Ett separat granskaranspråk efter 397

Codex bygger 398 i den reserverade grenen `codex/projektslut-granskarbevis` på #1275 `ea66109b28dd48d4e551bfa6beaa74a652a95704`. En fristående Codex-underagent granskar och Claude är reserv. [Reservation i #143](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7350273209) · [Underlag från 397](https://github.com/Carneteg/Project-Zeus/pull/1257) · [Diagnostik före 398](https://github.com/Carneteg/Project-Zeus/pull/1275)

## Anrop med ett redan taget separat projektuppdrag

Tjänste-RPC:n `zeus_projektslut_granskarbevis_398` tar `p_task`, `p_worker`, `p_claimed_at` och `p_underlag`. Det sista är det beständiga händelse-ID som 397 ger i sitt svar. Förberedelsen kräver ett aktivt projektuppdrag utanför själva byggordern, med giltigt exekverarlås. Den hämtar 394:s avslutade releaseobservation samt 397:s frysta kriterier, Git-underlag och aktuella byggarfamiljer från samma projekt och ärende.

Vid `ready` får arbetaren originalunderlaget, `binding_id` och `request_key`. Samma claim kan läsa om samma bindning efter ett tappat svar. Vid nytt anspråk på samma uppgift får arbetaren en ny logisk begäransnyckel. Förändrat underlag måste hanteras som en ny granskning. En redan sparad 143-granskning ger `review_exists` med gransknings-ID och, vid entydig träff för aktuell claim, anrops-ID. Dessa kan användas för återläsning efter ett tappat transportsvar. 143 har plats för 30 kriterier per omdöme. En tom lista eller fler än 30 distinkta kriterier ger `criteria_out_of_range`.

Nästa arbetaradapter ska läsa källan på 397:s exakta Git-objekt, observera produktens beteende och välja en tillåten granskarfamilj utanför samtliga styrkta byggarfamiljer. Växelns anrop använder `request_key` som `idempotency_key` och `zeus_projektslut_sakgranskning_v1` som `prompt_version`. Efter anropet måste arbetaren behålla Växelns `anrop_id` och ID:t från den versionsbundna 143-sparfunktionen.

För återläsning skickas samma fyra parametrar samt `p_anrop` och `p_granskning`. `review_observed` anger att det avslutade 324-anropet och det separata sparade omdömet gäller samma anspråk, kravversion och release. RPC:n kontrollerar varje fryst kriterium, belägg, blockerlista, verifierade tillägg och normaliserad leverantörsfamilj. Ett tvetydigt loggval ger `review_unconfirmed`. 143 lagrar leverantör och modell. Om ännu ett anrop med samma leverantör och modell har samma eller senare starttid får 398 ingen entydig koppling. PostgreSQL:s transaktionstid kan föregå den faktiska skrivningen. En framtida atomisk bindning av logg-ID vid själva omdömet kan särskilja fler fall. Samtliga svar anger `project_requirements_verified=false`. Slutattest, aktuell extern releaseavläsning och verklig modellgranskning återstår för den ordinarie produktleveransen.

## Isolerat prov och återställning

Kör `sh tests/db/projektslut_verifierare_392.sh "$ZEUS_TEST_DB"` mot projektets kastbara PG16-bas och den tidigare låsta 390-fixturen. Den ordinarie kedjan tar först en verklig 397-kvittens. 398-provet skapar egna normala projektanspråk, använder 324:s bokföring och sparar syntetiska omdömen genom 143. Varje fall återställs. Externa modell- eller produktanrop behövs aldrig i provet.

Återställ i omvänd ordning med 398 före 397. 398:s rollback tar lås och avbryter om ett bundet uppdrag fortfarande kan återupptas. Avslutade bindningars händelser med underlags-ID, digest och release sparas som historik. Den nya RPC:n lämnar `dependency_unavailable` om ett redan installerat 397 tillfälligt tagits bort. Separata merge- och driftgrindar gäller.

## Integration den 4 december

#1275:s uppdaterade revision är integrerad. STATUS bevarar förälderns fullständiga driftmetadata och lägger endast till 398 som ej i drift. 398:s SQL, återställning, beteendeprov och provwrapper behåller exakt tidigare granskade innehåll från `5e4c614f36736a3d6c64fb57daa724b31670fa5a`. De egna reservationsradernas PR-nummer har kompletterats till 1287. 55 riktade Pythonprov och syntaxkontroll av 392/393:s skalskript passerar lokalt. Det är inte en ny full native PostgreSQL-körning: ordinarie full CI och fristående granskning ska slutföras på den nya exakta revisionen före merge. Föreschemats separata återställningsprov krävs fortfarande före eventuell drift. Bas och utkast behålls tills #1275 är verifierat mergad. Ingen produktionsmigration, aktivering eller modellkörning ingår.

## Rättning av integrationsprov för 401

Full CI 47290057043 hittade två globala förbud mot nummer 398 i tests/test_migration_401.py. Felet reproducerades lokalt (2 av 24 prov). 401:s egen reservation anger att den omnumrerades eftersom C7 redan äger 398. Testet kontrollerar nu att projektpulsens gamla STATUS-identitet, gren och SQL-/rollbacknamn inte ligger under 398; C7:s oberoende reservation tillåts. Reservation anmäld i #1243, kommentar 7405027120. Ingen ändring av 401:s SQL, återställning eller driftmetadata. Ny exakt granskning och full CI krävs före merge.
