# K8 fortsättning 13 november — införandekandidat och provverktyg

Tobias beställde fortsatt K8-arbete i Codex. Samma PR #778 och byggägare används.
De historiska bevisen i katalogen ovan är oförändrade. Detta är nya, separat
identifierade prov; tidigare körningsresultat tillskrivs inte ändrade verktyg.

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
