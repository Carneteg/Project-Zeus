# K8 fortsättning 13 november — införandekandidat och provverktyg

Tobias beställde fortsatt K8-arbete i Codex. Samma PR #778 och byggägare används.
De historiska bevisen i katalogen ovan är oförändrade. Detta är nya, separat
identifierade prov; tidigare körningsresultat tillskrivs inte ändrade verktyg.

## Rättningar efter Claudes granskning

Installationen, återställningen och acceptansprovet kontrollerar både
`cron.job` och rätt signatur för `cron.alter_job` före användning. Utan dessa
hoppar jobbändringen över. Acceptansprovet ger då ett uttryckligt överhoppat
fall med `ok=true`; det gör inget påstående om ett fungerande nattjobb.
En befintlig men ändrad provkropp avvisas fortfarande före någon ändring.

Alla ACL-poster utom funktionens ägare återkallas, inklusive PUBLIC,
godtyckliga roller och vidaredelegerade rättigheter. Detta tar också bort
standardrätter när funktionen skapas och gamla rätter vid omkörning.
Postgres inbyggda ägar-/superuserbefogenheter ändras inte.

`review-fixes-report.json` redovisar **36/36 nya lokala databasprov** med
PostgreSQL 17.6 och pg_cron v1.6.4 (SQL-extensionversion 1.6), inklusive
repots faktiska `tests/db/supabase_stubs.sql`, helt saknat cron-schema,
cron-tabell utan alter_job, nya standardgrants, extra roll med medlemskap
och vidaredelegerad grant, käll-/metadataavvisning, omkörning och rollback.
`review-fixes-sources.json` binder körningen till källornas SHA-256.
`review-before-report.json` och `review-before.txt` visar att samma nya prov
faller på kandidat 401fba14 med `relation "cron.job" does not exist`.
Alla kluster städades. En första lokal start misslyckades på statiskt länkad
libpq; klustret städades och pg_cron länkades om mot systemets delade libpq.
Det felet räknas inte som ett godkänt prov.

`scheduler-proof/` innehåller nu den tidigare saknade rapporten med
**31/31 schemaläggarkontroller**, primärlogg och parallellrapport, samt dess
ursprungliga sammanfattning med käll- och rapporthashar. Det är det daterade
beviset från 83df24c/401fba14, inte en ny körning av den ändrade kandidaten.
Den faktiska jobbmutationen är oförändrad enligt bindningsprovet;
de nya skydden och ACL-rättningen verifieras separat ovan. Äldre
candidate-report.json i detta arkiv avser 26/26 på den gamla kandidaten.

`../native-observation.json` innehåller också en ny SELECT-avläsning
2026-11-13 06:21:51 UTC: `cron.use_background_workers=off`, global gräns
`2min`, ursprungligt jobbkommando och natt57223 fortfarande failed.
Ingen driftändring gjordes. Mekanismen för det nuvarande libpq-läget är
belagd; en ny Supabase-provgren har inte skapats.

K8 ändrar ingen aktiv migration, runtime eller workflow. Däremot körs
`tests/test_k8_probe_cleanup.py` i befintlig CI via unittest-discovery.
Kandidatprovet ovan körs manuellt; vanlig grön migrations-CI bevisar inte
att den onumrerade kandidaten har körts.

## Konkret införandekandidat

`../candidate/install.sql` innehåller jobbändringen och ett nytt, läsande
acceptansprov `zeus_selftest_k8_nattbudget()` (fyra fall). API-roller saknar
EXECUTE; funktionen är SECURITY INVOKER med fast search_path. Det befintliga
nattprovet startas inte av acceptansprovet. Ett oväntat befintligt acceptansprov
avvisas med kroppshash/ägarkontroll före någon ändring.
`../candidate/rollback.sql` återställer kommandot och tar bort bara det nya provet;
samma källkontroll gäller före återställning. Andra jobb och global tidsgräns rörs
inte. Jobbkommandots DO-logik är samma som i det verkliga schemaläggarprovet.

Kandidaten har **inget reserverat migrationsnummer** och ligger inte i aktiva
`supabase/migrations/`. Den får inte installeras som lös SQL. Nästa införandesteg
är numrering enligt repots ordning och paketet i ordinarie driftflöde, efter
nödvändiga förprov och godkännanden. STATUS/DRIFT_JA, policy och driftgrindar har
inte ändrats. Statiska klassaren ger fortfarande BK-C; se classification.json.

## Faktiska nya prov

- candidate-report.json: 26/26 lokala pg_cron-kontroller, med exakt SQL-hash,
  fyra läsande acceptansfall, negativa metadata-/källprov, API-nekanden,
  idempotens, torrkörning och exakt rollback/ny installation. Klustret städat.
- cleanup-tests.txt: sju felinjektionsprov och ett bindningsprov, utan DB/nätverk. Ursprungligt fel
  bevaras vid saknad PG_VERSION, stopp-timeout, kvarvarande pid, borttagningsfel,
  DB-fel under städning och avvikande hjälpjobbmetadata. Bindningsprovet kräver att kandidatens faktiska
  jobbändring är byteidentisk med den som körs av det långa schemaläggarprovet.
- init-failure-report.json: faktisk injicerad init-förlust före PG_VERSION;
  ursprungsfelet sparat och lokal data/socket borttagna.

Den nya körbara versionen finns i tests/db/k8/; dess README anger reproduktion.
Två misslyckade uppställningar i denna session föregick schemaläggarprovet:
först låg pg_cron.so i lib i stället för lib/postgresql; därefter använde
sessionen CET men cron UTC. Den första gav ett sparat startfel och städades.
Den andra avbröts kontrollerat och städades, utan något godkänt körningsbevis.
Rättad provmiljö använder UTC för både session och scheduler. Ingen av dessa
uppställningsavvikelser tillskrivs Zeus eller används som grönt nattkvitto.

## Återstående grindar

Ingen Supabase-provgren finns vid den nya läsningen. Tidigare avbrutet
Supabase-kostnadssteg har inte återstartats. Nativt isolerings-/rollbackprov,
faktisk Claude-granskning på ny slutversion, versionsbundet Tobias-ja och det
ordinarie driftflödet återstår. Inga ägar-, budget- eller schemabehörigheter
antas av detta underlag. Tre gröna schemalagda molnnätter behövs fortfarande
för K8-acceptans; lokala/manuella prov räknas inte som sådana nätter.

Intern verifiering: Codex. Ingen oberoende slutgranskning eller drift genomförd.
Inga nya modellprov eller kostnadsreservationer; chatt/CI-kostnad okänd.
