# Nattkedjans isolering – kandidat 15 november 2026

Veckopunkt 4, direkt beställt av Tobias: ”då kör vi på din rekommendation”.
Byggare och intern verifierare: Codex. Detta är ett onumrerat granskningspaket,
inte en installerad migration, slutgranskning eller ett införande-ja.
Skrivclaim: [#143/6892024513](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6892024513).

## 16 november: Claude tar över, numrerad som migration 322

Tobias 2026-11-16: Codex är ur loopen och Claude tar ansvar från början till slut
("Ta över allt"). Codex gren `codex/nightly-isolation-20261115` (head `5e93b40c`)
är orörd; arbetet fortsätter på `claude/nattfix-isolering` med main `26132a0d`
inmergad (N10). Avsnitten nedan om 16 november ersätter det som står om PR-kö,
onumrerat paket och Codex som ägare längre ned; resten är historik.

**Införandeväg.** Runnern, inställningstestet och bytet av cronjobbet är
produktions-SQL. De är numrerade som `supabase/migrations/322_natt_isolering.sql`
(byte-lika med `runner.sql`, `settings.sql` och `cutover.sql` utan deras
inledande kommentarer, provat i `tests/test_migration_322.py`), med
återställningen `supabase/rollback/322_natt_isolering.sql` (`rollback.sql` och
`settings-rollback.sql` och därefter schemat bort). 322 körs bara genom det vanliga
driftflödet (`zeus-drift-godkand.yml`) efter Tobias hashbundna ja i `DRIFT_JA.json`.
Paketets SQL-filer ska inte köras för sig.

**Rättningar efter Claudes granskning av 5e93b40c:**
- **N8.** Acceptansprovet avbryter efter 205 av 206 steg, före 226:s sena
  inventeringssteg och före `finish`. Passkontrollen ska då ligga i Sites 200-fönster.
  Mutanten X5 (inget `legacy_guard` efter ett ordinarie svitsteg) körs i samma prov och
  ska ge 0 kontroller i fönstret; den fångas nu.
- **N9.** `legacy_guard` ger inte en passkontroll grönt när samma Stockholmsdag redan
  har en röd passkontroll (`same_day_red_pass`). Ett godkänt omkörningspass efter ett
  misslyckat visar därför rött även i Sites, som i `zeus_driftstatus`,
  `zeus_drift_dygn` och `zeus_audit`. Passets egen bedömning och cron-utfallet är
  oförändrade. Provat med en mutant utan villkoret.
- **Bytet utan pg_cron.** `cutover.sql` och `rollback.sql` hoppar över jobbsteget när
  `cron.job` saknas och pg_cron inte är installerat (testkedjan). Med pg_cron installerat
  och utan jobbtabell stoppar de.

**CI och Gemini på #844 (16 november):**
- Publiceringsgrinden (`wall_check.py`, "api key shape") stoppade på inställningstestets
  syntetiska nyckelvärde (`sk-selftest-…`) i `settings.sql`, `settings-rollback.sql` och
  322:s återställning. Grinden undantar bara `supabase/migrations/`. Inställningstestet
  finns därför bara i migration 322; paketets `settings.sql` och `settings-rollback.sql`
  är borttagna (Codex versioner finns kvar på hans gren, 5e93b40c). Återställningen
  återskapar kroppen före 322 ur den installerade med fyra exakta textbyten och kontrollerar
  md5 före (`aaaca1c1…` eller `c0c1…`, ägare, ACL, inställningar) och efter (`aaaca1c1…`).
- Sessionsmarkören: `start()` nekar fortfarande en andra start medan sessionens pass är
  ofärdigt (`nightly_session_already_started`); advisory-låset är sessionsbundet och
  återinträdande, så markören är spärren inom en session. En återanvänd anslutning vars pass
  är avslutat får starta ett nytt pass. pg_cron i libpq-läget öppnar en ny anslutning per
  körning; fallet gäller en pooler eller en manuell session. Provat med två pass i samma
  meddelande, en andra start mitt i ett pass och två mutanter.
- Återställningen utan installationskvitto: stoppar med
  `nightly_rollback_installation_receipt_missing` när jobbet kör zeus_natt (det ursprungliga
  kommandot är då okänt); fortsätter bara när inget finns att återställa (inget kvitto, inget
  jobb kör zeus_natt, zeus-sjalvtester har det gamla kommandot). Provat i
  `tests/db/nightly_isolation_probe.py`.

**Fristående granskning av 057cb642 (16 november):**
- P1-1: i Supabase är postgres inte superuser och har bara SELECT på `cron.job`
  (`postgres=r*/supabase_admin`, RLS `username = current_user`); läst med select.
  `select ... for update` i bytet och återställningen hade gett `permission denied`.
  Radlåset är borttaget; ett transaktionslås (`pg_advisory_xact_lock`) håller isär byte
  och återställning, och kontrollerna före och efter står kvar. Själva ändringen görs med
  `cron.alter_job`, som postgres får köra (EXECUTE, i drift sedan 294) och som pg_cron
  begränsar till jobbets ägare. Provat i `tests/db/nightly_isolation_probe.py` som roll
  utan superuser med bara SELECT (radlåset nekas, bytet och återställningen går), och med
  native pg_cron 1.6 som en sådan roll med pg_monitor och pg_read_all_data som i Supabase
  (postgres läser `cron.use_background_workers` via pg_monitor).
- P3-3: ett andra `finish()` i samma session räknar inte om ett avslutat pass; provat
  med en mutant.
- P3-1: återställningen lägger en avslutande passkontroll (`nightly_runner_rolled_back`)
  efter den sista, så att zeus_audit och Sites inte visar den sista röda för alltid.
  Ingen rad raderas eller skrivs över; tidigare röda kontroller står kvar.

**N2, varför prognosvägen syns vid 120 s (läst med select i drift 16 november).**
Nattens gamla kommando kör alla sviter i en sats, och postgres-rollens
`statement_timeout` är 2 min. Den 10 november tog hela natten 44,8 s (run 40885);
från 11 november faller varje natt efter exakt 120,0 s. Mellan de två nätterna
installerades bland annat 279 (`objektivt_modellval`, 2026-11-10 16:24), som gör
`zeus_granskare_kandidater` och `zeus_modell_ranking` till en del av många sviter.
Mätt läsande i drift: `zeus_bygg_tokenunderlag` 4,5 ms (3 988 rader i
`zeus_vaxel_log`), `zeus_modell_prognos_sek` för alla 28 modeller 90 ms,
`zeus_granskare_kandidater()` 0,67 s per anrop. Ingen enskild funktion är
patologisk; stacken visar prognosvägen för att det är där natten tillbringar mest
tid när satsens 120 s tar slut. Grundorsaken är summan i en enda sats, och den
åtgärdas av 322 (120 s per svit). En optimering av prognosvägen (till exempel att
`zeus_modell_prognos_sek` läser tokenunderlaget en gång i stället för två) ändrar
körvägen för modellval och kostnadsprognos och görs inte här; den bör bli ett eget
ärende om sviternas körtid i drift visar att det behövs.

**Prov 16 november (Claude, PG16.15, egna kluster i /dev/shm):**
- `tests/test_nightly_isolation.py` 3/3 OK (runner och 15+ mutanter, acceptans med
  N8- och N9-mutanterna fångade, H1 mot de riktiga legacyläsarna).
- `tests/db/selftest.sh`, hela kedjan med 322 sist: 322 10/10, inställningstestet
  19/19, ett riktigt underhållspass i ett libpq-meddelande (187/187 kvitton),
  spärren mot en andra körning, återställningen och en ny körning.
- Ett fullt ordinarie pass över kedjans alla riktiga sviter med 299, 319 och 322
  installerade: 80 s, 185/185 körda, 184 gröna, längsta svit 6,3 s, 0 timeouter. Den
  röda är `zeus_selftest_budget_2500`, som är röd i kedjans kopia redan före 319
  (fixturens budget 500 kr), alltså inte ett fel i 322. 226 inventerad, inte körd.
- Native pg_cron 1.6 på PG16 i libpq-läget (`cron.use_background_workers=off`):
  322:s runner, policyer, byte och självtest i en transaktion; bytet ändrar bara
  kommandot. En svit med `pg_sleep(130)` fick `timeout` efter 120,0 s, nästa svit
  kördes, passet blev `failed` och cron-körningen `failed` med `nightly_not_passed`.
  Utan den sviten: cron `succeeded`, passet `passed`, grön passkontroll. Återställningen
  gav tillbaka det gamla kommandot med samma jobbmetadata. Granskarverktyg utanför repot.
- `scripts/isolerat_prov.py --migration 322`: `failed` med `farlig_sql:dynamisk_sql`
  och `kraver_supabase_gren: true` (ytorna cron, RLS/policy). Runnern anropar sviterna
  med `execute format(...)`, vilket är själva meningen; beviset kräver en Supabase-gren.
- `real_suite_probe.py` är bunden till en äldre main (`full-suite-base.json`) och är
  historisk; fullpasset ovan ersätter den för den här versionen.

## H2 efter intern slutkontroll, 15 november

[Det reproducerade midnattsfelet på347e28ae](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6899528181)
visade att flera klockavläsningar kunde flytta föregående dags röda
passkontroll till nästa dag. Föregående dygns loggrader kunde då bli falskt gröna.
`legacy_guard` läser nu klockan en gång per anrop och använder samma
tidsvärde för insättning, datumjämförelser och uppdatering. Föregående
dagars kontrollrader behåller sina datum.

`midnight_probe.py` ingår i det befintliga acceptans-/CI-provet. Det
kör fyra scenarier på den verkliga kopierade guardfunktionen med en
lokal styrd klocka: samma dag, omslag mellan tidigare separata avläsningar,
första anropet efter midnatt samt två anrop på var sin sida av midnatt.
En mutation återinför separata avläsningar och måste åter ge det felaktiga
utfallet innan den räknas fångad. SQL-/fixturfel räknas inte som fångat fel.
Ingen av dessa tidsfixturer installeras i kandidaten eller produktionen.

Aktuell verifiering finns under `current_h2` i `verification.json`.
S1:s tidigare bevis och fullpassen behåller sina gamla källhashar.
Detta är Codex intern verifiering. Claudes omläsning av den nya headen,
S2:s faktiska GitHub-kod-CI, nativeprov och införandegrindarna återstår.

## S1 efter Opus slutläsning, 15 november

[Claudes/Opus oberoende utlåtande på73a56d54](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6899122884)
godkänner H1/M1/M2 i sak men spärrar på S1 och S2. S1 är reproducerat
mot den granskade runnern:206 katalogposter, misslyckat pass, men Sites
200 senaste rader innehåller varken röd rad eller passkontroll.

Rättningen uppdaterar dagens kontrollrads `kord_at` vid varje
`legacy_guard`-anrop. Kontroller på tidigare Stockholmsdagar behåller sin
dag. Samma röda kontroll följer därför sviterna även när katalogen växer;
Sites och dess200-radersgräns ändras inte. Ett nytt beteendeprov använder
206 katalogposter och kontrollerar misslyckat pass, avbrott efter alla
rader före finish, dygnsgräns och komplett godkänt pass. Den tidiga
svitraden ligger faktiskt utanför fönstret i samtliga scenarier.
Provet körs via den befintliga CI-ingångens acceptansprov.

Aktuell verifiering och bevarad föreversion står i `verification.json`.
Äldre fullpass nedan gäller sina angivna källhashar. De är inte nykörda
fullpass på S1-rättningen. S2 kvarstår: ingen PR eller GitHub-kod-CI
finns för nattgrenen. Kön har sju ordinarie PR:er, över taket tre;
ingen extra PR eller stängning av annans arbete görs. Claude behöver
läsa den nya exakta headen. Nativepg_cron, hashbundet införande-ja,
installation och efterprov återstår. N1–N7 i utlåtandet är öppet
redovisade begränsningar; paus visas fortfarande rött i legacykonsumenterna.

## M1 infört efter Tobias acceptansbeslut

Tobias godkände M1 i [#143/6897439544](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6897439544)
och beställde ”inför och verifiera kriteriet”. Bygget fortsätter i samma
nattgren, nu med main `add7fecd` byteidentiskt integrerad. Dess DRIFT_JA
för 316/317 och tre ändrade befintliga tester kommer från main, inte från
detta nattuppdrag. Ingen installation följer av integrationen.

[Acceptanskriterium, profiler, kvittobindning och begränsningar](ACCEPTANCE.md).
Ordinarieprofilen kör vanliga sviter och299 i samma pass;226 bevaras som
inventerad, inte körd. Separat planerat underhåll kör226 med dess riktiga
assertioner och privata journal. Det skapar inga legacy-nattloggar.

En komplett godkänd ordinarieprofil under molnpaus redovisas **Pausad**,
aktivering **ej verifierad**, aldrig grön/stabil. Blandade eller verkliga
fel, saknade kvitton, avbrott och ändrad kod/konfiguration ger inte grönt.
Ingen tidigare failed-natt har omklassats. Inga modelljobb, flaggor,
nycklar, scheman eller rättigheter aktiveras av M1-beslutet.

**Ny faktisk verifiering efter M1:** PG16/PG17.6 vardera 134 acceptanskontroller,
45 runnerkontroller och 20/20 fångade mutationer. H1 mot riktiga legacy-vyer:
18 kontroller på PG16. Befintlig unittest-CI-ingång: 3/3 lokalt godkända.
Fullpass 16:32–16:42UTC på bas add7: 186 katalogposter,185 körda i nattprofilen,
184 ordinarie sviter passerar, 1444/1446 assertioner inklusive 299:s 0/2 under paus.
226 provas separat 36/36. Nattstatus Pausad, aktivering ej verifierad;
inget grönt stabilt dygn. Nattkommandot tog 484,0 s, maxsvit 46,5 s,
0 timeouter. Ägarstate och runtimeparitet är bevarade; samtliga egna
provcontainrar borttagna. Detta är lokal intern verifiering, inte native
pg_cron, faktisk sluthead-GHA eller oberoende Claude-ACK.

Efter fullprovet tillkom main `ce5e1586` (#836), enbart 316:s driftkvitto
och STATUS. Dessa två filer är införda byteidentiskt. Samtliga 289 indata
till fullprovet är verifierat identiska mellan den provade basen add7 och
ce5e; ingen runtime- eller provkod ändrades i denna metadata-integration.
Fullpasset ovan behåller sin faktiska bas add7 och sina ursprungliga tider.
23 riktade status-/migrationsprov passerar efter kvittointegrationen.

De följande avsnitten är daterade **före-M1-kvitton**, bevarade som historik.
De gäller sina angivna kodversioner och ska inte användas som slutbevis för
M1-rättningen. Senaste verifiering redovisas i `verification.json`.

## Historik: fortsättning på Tobias ”kör 1”, M2 och då aktuell main

Den befintliga grenen integrerar nu main `f2774113`. Alla main-filer utom
nattpaketets egna läges-/idékönsnoteringar är byteidentiska med den basen;
316:s kod, 318:s driftkvitto, STATUS, DRIFT_JA och befintliga CI-filer bevaras.
Inga produktionsmigrationer eller scheman ändras av denna integration.

M2:s riktade prov fångar nu saknad källhash, ACL och ägare **före** ett
svitanrop, en sen katalogändring, ofärdigt pass, röd/NULL/tom assertion,
ändrad ägarpaus, utebliven fixture-rollback, fel cronläge, tom katalog,
API-rollens EXECUTE och byte under pågående cronjobb. Varje av de 15
försvagningarna har först en grön kontrollkörning med originalet och sedan
ett beteendeprov som faller på mutanten. Ett SQL-/fixturfel räknas inte som
en fångad mutation. PostgreSQL 16 och 17.6: **45 kontroller och 15/15
mutationer** passerar i nätlösa engångscontainrar.

H1:s före-/efterprov passerar också med 17 kontroller på PostgreSQL 16.
Den historiska föreversionens SHA256 är
`ba8cbda0471d67d9c7ba25e2ce58fc1f476c4160d53a829c00cb8374c271c633`.

`tests/test_nightly_isolation.py` upptäcks av den befintliga Python-CI:n.
Den kör de riktiga runner-/mutationsproven och H1:s A/B-prov mot de riktiga
legacy-konsumenterna på PostgreSQL 16. Saknad Docker, felaktig SQL eller
överlevande mutation ger fel, inte skip. De två CI-ingångsproven passerar
lokalt. Föreversionen är en separat historisk fixtur med verifierad SHA256;
provet kräver inte att en shallow CI-klon har den gamla Git-commiten.
GitHub Actions på den kommande slutheaden är ännu **inte** verifierad.
Inga workflow-filer eller Claudes aktiva `selftest.sh` har rättats här.

Fullpasset är bundet till 289 filhashar från aktuell main och en ny
SELECT-läst produktionskatalog från 15 november 15:03 UTC: 184 sviter.
Main har också 316:s och 317:s nya sviter samt 316:s ersättning av självtest 272.
Förkontrollen stoppade först på denna skillnad. Manifestet redovisar nu
exakt det kända före-/efterparet för 272, med oförändrade ägare, ACL och
metadata; varje annan avvikelse stoppar fortfarande provet. Inga
funktioner byts tillbaka för att dölja main-versionens ändringar.

**Senaste fullpasset 15:27–15:37 UTC på basf277, efter 317:s merge:**
186/186 riktiga sviter kvitterade, 185 passerar, 1 480/1 482 assertioner,
0 timeouter. Passkommandot tog 543,4 sekunder; långsammaste svit 51,0
sekunder. 317:s nya21 fall och 316:s25 passerar i nattloopen. Endast
299 är `blocked_context`0/2 under ägarpausen; hela passet förblir
`failed` och kommandot ger fel. Ägarstate och runtimefunktioner är
oförändrade, och provcontainern är borttagen. Inga kriterier har lättats.
Detta ersätter inte nedanstående 185-passkvitto, som gäller sin äldre bas.

**Första fullpasset 15:07–15:16 UTC på bas94b9:** samtliga
185 riktiga sviter körda och kvitterade, 184 passerar, 1 459/1 461
assertioner, inga timeouter. Passkommandot tog 530,1 sekunder; långsammaste
svit 49,2 sekunder. Vanliga gruppen: 183 sviter, 1 423/1 423. Underhåll
226: 36/36. Molnaktivering 299: 0/2, `blocked_context`, eftersom ägarens
paus bevaras. Kommandot avslutar med fel och helhetspasset är `failed`.
Testharneskets förväntningar passerar; detta är **inte en grön natt**.
Ägarinställningar, projekt, uppdrag, order och worker-rader är oförändrade;
rankning, prognos och modellval har samma källhashar före/efter. Egen
provcontainer är borttagen. Inga syntetiska prov ger ett produktionskvitto.

På bas94b9 körde den vanliga Python-upptäckten 1 586 tester, OK med 16 överhoppade
(de två nya nattproven kördes). Molnadapterns 953 regressioner är gröna.
Preflight startade ingen exekverare. Dessa är lokala kontroller, inte
GitHub Actions på slutheaden. Efter 317-integrationen passerar ytterligare
13 riktade Pythonprov, inklusive nattens båda PG16-prov, på basf277.
Det fulla verifieringskvittot och de äldre
versionernas uttryckligt historiska resultat finns i `verification.json`.

## Rättning efter Claudes granskning den 15 november

Claude hittade H1: de befintliga konsumenterna `zeus_driftstatus`,
`zeus_drift_dygn` och `zeus_audit` kunde visa en avbruten delkörning som
grön. Det är reproducerat med den gamla kandidaten b92369e3: 60 av 184
syntetiska gröna sviter gav grönt i alla tre riktiga konsumenterna.

Runnern sparar nu en uttrycklig **passkontroll** i `zeus_selftest_logg` vid
start, i samma transaktion som passjournalen. Den är röd tills hela passet
är avslutat och godkänt. Sviterna behåller sina egna resultat och antal.
Passkontrollen är inte en extra körd svit; legacy-vyernas råa loggräkning
innehåller därför en kontroll utöver sviternas rader. `zeus_natt.result`
innehåller fortfarande bara de faktiskt körda sviterna. Ett pass över
midnatt får en kontroll på varje berörd Stockholmsdag; äldre rader flyttas
inte mellan dagar. API-rollerna får inga nya rättigheter.

Nytt nätlöst PG17.6-prov med de riktiga legacy-definitionerna och
syntetiska sviter: delpass 60/184, avbrott efter alla 184 före finish,
watchdog och en simulerad dygnsgräns förblir röda. Ett komplett godkänt
pass blir grönt. Provets 17 kontroller och 40 runnerregressioner passerar.
Den första stora lokala migrationsfixturen överskred OS-gränsen för ett
kommandoargument; den använder nu stdin. Passkommandon skickas fortsatt
som ett enda simple-query-meddelande. Fixturfelet är bevarat i bevisytan.

M1:s klassningsfel är också rättat: en svit blir `blocked_context` bara
när samtliga fel är kända kontextfel. Ett blandat eller okänt verkligt fel
stannar som `failed`. Detta gör inte blockerade tester gröna. Vid detta historiska kvitto var frågan om
godkänd operativ natt kontra underhåll/aktiveringsprov fortfarande öppen.
Den ersätts nu av det uttryckliga M1-beslutet ovan; övriga ägargrindar består.

De två äldre fullpassen och deras tider längre ned gäller b92369e3,
**inte den nya runnern**. Det nya fullpasset ovan gäller 185 sviter på
aktuell integrationsbas och redovisas separat.
M2:s lokala CI-ingång och 15 riktade mutationer är nu verifierade enligt
avsnittet ovan. Faktisk sluthead-CI, ny motpartsgranskning, native pg_cron,
numrering och införandebeslut återstår. Ingen PR eller installation har
gjorts för denna rättning.

## Felet och den ändrade körvägen

Cronjobb 3 kör i dag `select public.zeus_kor_sjalvtester_natt()`.
Run 68269 den 15 november avbröts efter 120 sekunder. Alla sviter delar
den satsens tidsgräns och transaktion; timeout rullar tillbaka loggarna.
Den senaste sparade hela produktionsnatten var fortfarande 10 november vid
den läsningen. En definition i katalogen bevisar inget genomfört test.

`runner.sql` använder samma anslutning men flera toppnivåsatser i crons
SQL-kommando. Varje svit anropas i en egen BEGIN/COMMIT, med 120 sekunder
per sats. Sviteffekter rullas alltid tillbaka i ett inre undantagsblock;
resultatet skrivs därefter och committas före nästa svit. `query_canceled`
hanteras uttryckligen. Misslyckade assertioner, tomma sviter, undantag och
timeout får aldrig ge grönt. Den sista satsen ger cron ett fel om passet
inte är helt godkänt, efter att resultaten har sparats.

Det finns en passbudget på 30 minuter. Ingen ny svit startas när dess
hela 120-sekundersbudget inte ryms. Ett watchdog-stopp lämnar återstående
sviter okörda och passet rött. Detta är en spärr före nästa svit, inte en
extern process som kan döda en förlorad anslutning. Varje SQL-sats har sin
timer och låsväntan begränsas till 5 sekunder. Ett avbrutet backendpass
förblir ofärdigt och markeras `interrupted` när nästa låsta pass startar;
tidigare resultat bevaras. Ett ofärdigt pass är aldrig en färdig leverans.

Katalogen inventeras vid varje start. OID, funktionsdefinition, ägare och
ACL binds till passet och kontrolleras före anrop och vid avslut. Det fasta
cronkommandot innehåller 512 stegplatser; över 512 sviter stoppar starten
uttryckligen. Inga sviter kapas tyst. Argumentkrävande hjälpfunktioner körs
inte. Samtidiga starter nekas med ett sessionslås.

Produktionsläsningen visade PG17.6 och `cron.use_background_workers=off`.
Kandidaten kräver denna libpq-väg; bakgrundsarbetarläge nekas. Lokal
verifiering använder ett enda simple-query-meddelande, precis som denna
anslutningsväg, inte en klient som skickar varje rad separat.

## Underhåll och inställningsloggen

Runnern skriver aldrig molnflaggan, aktiverar ingen worker och återställer
inte ett äldre ägarvärde över en senare ändring.

- 226:s befintliga spärr för paus, noll aktiva körningar och lås bevaras.
  Ett uteblivet underhållsfönster ger `blocked_context`, inte 36 gröna fall.
- 299 kör sina två riktiga läsassertioner mot faktiskt molnläge. Under
  ägarens paus blir resultatet 0/2 och `blocked_context`. Ett separat
  aktiveringsprov görs först när ägaren faktiskt har aktiverat molnet genom
  befintlig väg. Ingen grön helhetsnatt påstås under denna paus.
- `settings.sql` rättar bara de två valen av testets inställningsloggrad:
  transaktion, exakt inställningsnyckel, UPDATE och ett sekvensmärke taget
  före testets egen ändring. Äldre loggrader, även för samma nyckel, kan
  inte väljas. Alla 19 testnamn och assertioner bevaras. Föreversion,
  ägare, ACL och funktionsmetadata kontrolleras; rollback finns separat.

Rankning, tokenberäkning, budgetar, runtimegrindar och 226/299:s
testdefinitioner ändras inte. Prestandaförslagen från felsökningen ligger
kvar som separata diagnostiska förslag och används inte i denna kandidat.

## Filer och återställning

| Fil | Syfte |
|---|---|
| `runner.sql` | Privat schema, pass/resultat och invokerfunktioner, utan API-grants |
| `settings.sql` | Versionsvaktad framåträttning av loggradens identitet |
| `settings-rollback.sql` | Återger den exakta gamla testkroppen och bevarar metadata |
| `cutover.sql` | Byter bara kommandot på ett verifierat befintligt cronjobb |
| `rollback.sql` | Återger bara vårt eget exakta cronkommando; sparar historiken |
| `real_suite_probe.py` | Återskapar main och kör alla riktiga lokala sviter |
| `legacy_pass_probe.py` | H1 före/efter mot riktiga legacy-konsumenter, med 184 syntetiska sviter |
| `mutation_probe.py` | 15 beteendeprov med var sin originalkontroll och försvagad spärr |
| `historical-runner.fixture.txt` | Hashbunden historisk föreversion för H1, enbart testdata |
| `full-suite-base.json` | Exakta main-filhashar och enda tillåtna versionsskillnaden mot native |
| `current-native-catalog.json` | Färsk SELECT-katalog med 184 definitioner, inte körningsbevis |
| `native-test-fixture.json` | Fyra tidigare lästa katalogskillnader, endast lokal rekonstruktion |
| `volume-fixture.sql` | 3 988 syntetiska loggrader genom ordinarie loggvakter |
| `native-catalog.json` | Daterade funktionshashar och metadata, inga produktionsrader |

Återställningsordning: verifiera att cronjobbet inte kör, återställ dess
kommando med `rollback.sql`, återställ testet med `settings-rollback.sql`.
Okänd/ändrad jobbrad nekas. Jobbets id, schema, aktivering och köridentitet
bevaras vid både byte och återställning. Inga andra jobb ändras. Det privata
schemats bevis och gamla `zeus_selftest_logg` raderas inte.
Den bevarade gamla nattfunktionens body-MD5 måste fortfarande vara
`73347d9a394fb224628ca28965f41eab` vid både byte och återställning;
en senare ändrad funktion aktiveras aldrig genom en blind rollback.

## Reproduktion och bevisgräns

Aktuell källbas: `f2774113d3ef1b76424b460da73210ed8b0586da`, bunden i
`full-suite-base.json`. Den äldre källbasen för b923:s historiska fullpass
var `b64299ad807924105243b492969b6fe8cb251ea6`. Dockerbild:
`postgres:17.6-alpine`, observerad digest
`sha256:ef257d85f76e48da1c64832459b59fcaba1a4dac97bf5d7450c77753542eee94`.
Alla provcontainrar använder `--network none`, inga portar eller nycklar.

```sh
python3 -m unittest tests.test_nightly_isolation -v
python3 tests/db/nightly_isolation_probe.py
python3 docs/reviews/nightly-isolation-2026-11-15/real_suite_probe.py
```

Första kommandot provar timeout/fortsättning, rollback av sviteffekter,
committade delresultat efter ett yttre fel, watchdog, samtidighet,
katalog-/ACL-byte, stängda API-roller och cronbyte/rollback. Andra kommandot
återskapar migrationsbasen med samma Supabase-stubbar som CI. PostgreSQL:s
JIT är av; CI:s fsync-/synchronous_commit-/full_page_writes-inställningar
är av. Det är inte produktionshårdvara eller full Supabase-paritet.
3 988 matchar loggantalet, inte datans verkliga fördelning. Lokalt finns
0 uppdrag, 0 byggordrar och 1 projekt, mot tidigare native 539/27/4.

Den äldre katalogen hade 183 sviter. Main har därefter fått 318:s nya
svit: helhetsprovet ska köra alla 184. Inga tidigare sviter tas bort.
Körningsresultat och hashar sammanställs efter avslutat prov i
`verification.json`; enbart grön regressionsharness är ingen grön natt.

Första fullprovet slutfördes 15 november 09:17 UTC (10:17 svensk tid):
alla 184 sviter fick separata sparade kvitton på 487,768 sekunder, utan
timeout. Längsta sviten var 226 på 48,137 sekunder. 183/184 sviter och
1434/1436 fall var gröna. Utfallet är avsiktligt **inte** en grön helhetsnatt:

| Grupp | Faktiskt lokalt resultat |
|---|---|
| Övriga 182 sviter | 1398/1398 fall |
| Underhåll 226 | 36/36, verifierad pausad och stilla lokal miljö |
| Aktivering 299 | 0/2, `blocked_context`, molnet fortsatt av |

De två felande aktiveringsassertionerna kördes; de togs inte bort eller
gjordes gröna för att få en bättre totalsiffra. Ett operativt pass med molnet
på kan i stället blockeras av 226:s underhållsspärr. Dessa två kontexter
kan inte ge ett samtidigt produktionskvitto; deras verkliga separata prov
ska framgå i rapporteringen. Kandidaten bevarar detta hinder och lämnar
hela passet rött när någon kontext saknas.

Inställningstestets före/efterprov var rött på den gamla källan och 19/19
med kandidaten trots tidigare loggrader för både en annan och samma nyckel.
Idempotens och exakt rollback passerade. Produktionsläsning 09:18 UTC
visade fortfarande gamla nattfunktionen, cronjobb 3, run 68269 `failed`,
183 definitioner och senaste helhetsloggen 10 november. Inget införande
eller lyckad produktionsnatt följer av det lokala resultatet.

Det fristående paketprovet från en ren rekonstruktion slutfördes 09:30 UTC:
527,230 sekunder, samma 184 körda och sparade resultat, inga timeouter och
samma enda kontexthinder. Samtliga 35 regressionskontroller är gröna.

## Återstår före drift

PR-taket hindrar en ny PR. Grenen bevaras med kandidat och prov; Codex
äger köpost och fortsatt beredning. Detta paket ändrar inga scheman i drift.

När det finns plats: verifiera aktuell main/katalog, paketera en numrerad
framåtmigration och dess verkliga drift-efterprov, integrera provet i CI,
och låt Claude kvalitetsgranska exakt slutversion. Native Supabase/pg_cron
måste provas med faktisk körningslogg, avbrott och rollback. Inget avbrutet
Supabase-kostnadsförsök återstartas genom paketet. Cron-/driftändringen
kräver ett konkret hashbundet ägarbeslut och befintligt driftflöde, först
efter dessa bevis. Kontrollera en faktisk ny natt efter införandet och
redovisa underhålls- och aktiveringsresultat separat.

Slutläsning 09:32 UTC: produktionen har nu 184 definitioner efter ett annat
arbetsspårs 318-införande. Cronjobb 3 och nattfunktionens gamla hash är
oförändrade; natt 68269 är fortsatt failed och senaste helhetslogg är 10 november.
Main 91fde006 ändrar DRIFT_JA och två testfiler mot den provade basen;
runnern, inställningstestets föreversion och övrig runtime-SQL är oförändrade.
Öppna PR: sju vanliga samt två automatiska kvitton 794/830, fortfarande
över taket. Detta kandidatpaket har ingen PR eller fyra kodjobb i CI;
Vercel Preview Comments på första publicerade versionen är inget sådant CI-bevis.
