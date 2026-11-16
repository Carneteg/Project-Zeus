# Växelns betal- och adapterkedja, kandidat 311

## 16 november: omnumrerad till 324 och nativeprovad (Claude)

Kandidaten heter nu migration 324 (`supabase/migrations/324_vaxel_betaladapter.sql`,
`supabase/rollback/324_vaxel_betaladapter.sql`, `tests/db/payment_adapter_324.*`).
Avsnitten nedan beskriver samma ändring under namnet 311. Nativeprov, sha256 och
advisors står i STATUS.json (posten 324) och i LAGE.

## 15 november: 310:s merge bevarad i ny 311-integration

Under Codex integrationsarbete mergades #799 i en annan process som
main `b4be9326` från granskade e3d37870. 310 är mergad, inte påstått
nativeprovad eller installerad. 311-integrationen tar nu in även denna
main. STATUS bevarar alla main-poster och lägger endast till311 som
väntande; DRIFT_JA och 310:s filer bevaras exakt från main.

selftest.sh sammanfogades utan konflikt. Dess exakta 311-ändringslista
mot b4be är identisk med e574:s ändringslista mot f277; 310:s hela block
finns kvar. SQL311, rollback och Växelns runtime/beteendeprov är
byteidentiska med e574. Ny CI krävs på den nya headen. Den kortlivade
157a62e2 gällde föregående main1bd och har inga återanvända CI-kvitton.
Shellsyntax och23 riktade metadata-tester passerar lokalt; inga nya
runtime-/nativeprov påstås. M1 lämnas exakt73a56d54 för Opus oberoende
slutgranskning. Ingen merge av809, drift, ny provgren eller reservation.

## 15 november: main f2774113 integrerad efter Claudes slutläsning

Konflikten efter 427ab1c9 är löst med aktuell main som grund. STATUS
bevarar samtliga main-kvitton och lägger enbart till 311 som ej i drift.
DRIFT_JA bevaras byteidentisk med main; #833:s förslag tas inte in här. Självtestskriptet
är en riktig trevägssammanfogning; dess tillägg mot main är exakt samma
tillägg som 311 hade mot sin gamla bas. Shellsyntax är grön. Ingen
runtime-, SQL-, rollback- eller beteendeprovsfil ändras i integrationen.

SQL SHA256 8a253d440a1a2538a43c41458e0d2b99a05aec26be17ee4ec4f313fc721d0048
och rollback 4b38e2c214dd03824d056001a96801a8b8ec76cb7a370a4858b0e07f4ab1ca17
är oförändrade. Claudes utlåtande 6893094446 gäller 427:s kod. Den nya
integrationen kräver egen CI och läskvitto; inga gamla kontroller flyttas
automatiskt till den nya headen. Nativeprovet har inte körts. Ingen
provgren, kostnadsreservation, produktion eller aktivering har startats.

Tobias beställde 14 november att kontrollera och täta betal-/adapterkedjan.
Codex bygger i befintliga #809 från main `582badd64fd9d806a733be0e1d6ae4553abff542`.
Detta är intern verifiering och en ännu inte införd kandidat.

## Problem och ändring

Tidigare gick logg-INSERT direkt till tabellen. V5:s separata betalsteg var
inte inkopplat; samma loggnyckel återanvändes vid fallback, och ett kostnadsfritt
överhopp saknade hantering i V5-guarden. Ett HTTP-lyckat PATCH kunde dessutom
träffa noll rader utan att Växeln upptäckte det.

`zeus_vaxel_reservera_311` reserverar nu V5-betalsteget och skapar loggraden i
en enda transaktion. Befintliga budget-, behörighets-, governance- och
återhämtningsguards körs fortfarande. Om logg-INSERT nekas rullas även
betalsteget tillbaka. För vanliga anrop bevaras befintlig logg-idempotensnyckel,
inklusive research och connection-probe.

En privat ledger binder arbetsyta, logisk requestnyckel, innehållshash,
global försöksordinal, HTTP-identitet och loggrad. Samma försök ger `duplicate=true` utan ny
transportauktorisering. Förändrat innehåll och luckor i ordningen nekas.
Nästa försök får bara reserveras efter ett bekräftat avslutat fel för 0 kr.
Känd debitering, lyckad leverans och osäker kostnad stoppar fortsatt försök.
Gemensamt budgetlås tas före pilotlåset, som vid ordinarie logg-INSERT.

V5 får en hashad, separat loggnyckel per försök, kräver anroparens stabila
idempotensnyckel och följer befintliga pilot-/pristak. V5 använder enbart
Växelns redan befintliga enforce-väg med färskt live-/prisbevis. Shadow och
legacy stoppar före betalreservation och transport utan att förbruka ett steg. Ett transport-/usagefel markerar pilotens anrop som osäkert med
beloppet kvar; befintlig V5-guard stänger då hela kedjan för nya betalsteg.
Kostnadsfria överhopp förbrukar inga betalsteg och får inte innehålla kostnad,
tokens, cacheförbrukning eller sökningar.

Växeln kräver ett fullständigt, nytt reservationskvitto för rätt request,
ordinal, arbetsyta, task, klass, modell och routingsteg. Avräkning använder
`return=representation` och kräver exakt rätt loggrad och sparade fält.
Noll rader, fel rad, förlorad kvittens och dubbletter stoppar utan fallback.

## Prov och gränser

- 197 nätverksisolerade HTTP-/bokförings-/urvals-/återhämtningsprov passerar.
  De nya kedjeproven har även körts mot föregående main för regression.
- 115 kontraktsprov passerar.
- Deno 2.5.6 typkontrollerar Växeln utan fel. Hela Deno-sviten kunde inte
  laddas lokalt eftersom JSR-manifestet för `@std/assert` inte gick att hämta;
  detta är inte ett godkänt Deno-svitkvitto.
- En kastbar Postgres16-kopia byggdes från repots migrationsreplay med
  Supabase-stubbar. Samtliga senare uppskjutna 276/279–281/285/287/294–295/
  297/299/302/303 applicerades också före slutproven.
- 23 rollbackbundna beteende-/säkerhetsfall passerar, inklusive riktig
  V5-rådsstart, avvisad logg efter betalreservation, fallback och okänd kostnad.
- Två samtidiga PostgreSQL-sessioner med samma identitet ger exakt en ny
  reservation, en dubblett och en ledgerpost.
- Rollback återställer gamla V5-guarden, tar bort serverns EXECUTE på nya
  porten, tar bort självtestet och bevarar ledgern. Två återinstallationer, samma beteendeprov och
  de sex produktionssäkra gränssjälvtesten passerar därefter.

De 23 beteendefallen och samtidighets-/rollbackproven ligger i ordinarie
databas-CI via `tests/db/payment_adapter_311.sh`. Inga provideranrop gjordes.
En tom Supabase-provgren skapades och togs bort; den fastnade vid historisk
migration 217. Ingen kandidatinstallation eller pilot aktiverades där. Två nya
grenförsök fick utgången verktygsbekräftelse; grenlistan visar endast main.
Rekonstruktion med recovery683 och testberoenden är uttryckligen godkänd av
Tobias inom 50 kr. Den är ännu inte utförd. Tidigare grenens faktiska kostnad
är okänd; verktygets aktuella offert är 0,01344 USD/timme.
Lokala prov ersätter inte native Supabase-/PostgREST-prov eller slut-CI.
Chatt-/CI-kostnad är okänd; inga nya betalda modellprov startades.

Anrop utan explicit idempotensnyckel får en requestnyckel per HTTP-anrop.
De skyddas mot dubbla försök inom anropet, men kan inte identifieras som
samma avsikt efter en helt ny HTTP-begäran. V5 kräver därför explicit nyckel.
Detta skärper 036:s klientkontrakt: ett nytt HTTP-försök med samma nyckel
kräver att alla tidigare försök för nyckeln avslutats som `fel` för exakt
0 kr och att request-hashen är oförändrad. Ett lyckat anrop, även för 0 kr,
ett fel med kostnad, osäker kostnad eller ändrad request ger 409 `redan_kort`.
Exempel är ett ogiltigt typat beslut eller en governance-eskalering som
bokförts som `fel` med kostnad, och en omkörning som ändrar prompten under
samma nyckel. Då behövs avstämning; återanvänd inte nyckeln för att framtvinga
ett nytt betalsteg. Befintliga försöksgränser inom ett HTTP-anrop består.

## Införande, risk och återställning

Ändringen rör betal- och guardkod och behandlas som kritisk/C-listad.
Kandidatens gamla V5-funktionskropp har jämförts med native kataloghash
`87e2d840ca810d9bced1619ba977db94`. Migrationen stannar på okänd föreversion.
Rollback har motsvarande versionsvakt och raderar ingen historik.

Migration 311 måste införas genom ordinarie driftflöde före nya Växeln.
Vid saknad RPC stoppar nya Växeln; den faller aldrig tillbaka till direkt
betal-INSERT. Migration ensam aktiverar inget och gamla Växeln får inte
användas som bevis på att den nya adapterkedjan är införd.
Tobias har godkänt slutverifiering och införande. Claude granskade
`7ee95a75b69b3fc3c74fdac6611e4941bc8a4112` (review 5904308654) och krävde
rättning före godkännande. Nuvarande rättning skiljer HTTP-försök från logiska
uppdrag: ny HTTP efter bekräftat nollkostnadsfel tillåts, lyckad/osäker replay
ger 409. Versionsvakter kör före all DDL och avvisar okänd framtida RPC även
med vanlig psql utan transaktionsflagga. Båda mutationsproven passerar.
STATUS anger beroendena 167/170/247/273 och förväntad advisors-delta.

Slut-CI och Claudes läsning av rättat head återstår. Native isolerat prov
blockeras för närvarande av Supabase-verktygets utgångna grenbekräftelse.
Ordinarie workflow-dispatch saknas i anslutna verktyg; gh API svarar Forbidden
och browserverktyg saknas. Ingen direkt produktions-SQL används som ersättning.
Inget DRIFT_JA har förts in. Codex äger fortsatt uppföljning. Runnerns externa slutavräkning är ett separat arbete och ingår inte
i denna provideradapter.

## Claudes slutläsning och rättningar efter 3f3df358

Review 5905515035 godkänner efter rättning av STATUS-mönstret och dessa
dokumentationsuppgifter. Båda är rättade; README anger 197 HTTP-prov.
Ett 23:e beteendefall prövar `klar` för 0 kr med ny HTTP-identitet och samma
nyckel. Det låser statusvillkoret även när kostnadsvillkoret inte kan göra det.
Produktionsmigrationen ändras inte: SHA-256
`8a253d440a1a2538a43c41458e0d2b99a05aec26be17ee4ec4f313fc721d0048`.
Det nya provet och statusvillkorets mutation verifieras före slutkvittot.


## Integrationskontroll 15 november

Tobias beställde fortsatt arbete på #809. Main `4c92e3c8` är integrerad
utan rebase. STATUS bevarar mains samtliga poster, inklusive driftkvittona
för 313/314; enda tillägget mot mains data är 311 som ej i drift med sin
körordning. SQL och rollback är byteidentiska med tidigare #809-head:

- SQL: `8a253d440a1a2538a43c41458e0d2b99a05aec26be17ee4ec4f313fc721d0048`.
- Rollback: `4b38e2c214dd03824d056001a96801a8b8ec76cb7a370a4858b0e07f4ab1ca17`.

Intern verifiering på integrationens träd:

- 197/197 HTTP-, bokförings-, återhämtnings- och urvalsprov.
- Hela lokala Python-sviten: 1 554 tester, OK med 16 miljöberoende skips (226,941 s).
- 115/115 kontraktsprov; Sites-byggkontrollen och shellsyntax gröna.
- Deno 2.5.6 typkontrollerar Växelns index. Hela Deno-testsviten stoppas
  före provstart av hämtningen av JSR:s assert-manifest; inget nytt grönt
  Deno-svitkvitto påstås.
- Egen nätlös PostgreSQL 17.6 med syntetiska data och Supabase-stubbar:
  23 beteendefall, tvåsessionsprovet, rollback, två återinstallationer,
  6/6 gränssjälvtest och okänd-källa-proven passerar. Mutationen som tar
  bort statusvillkoret fångas av lyckad replay för 0 kr. Första försöket
  stoppade på en omonterad temporärkatalog i provharnessen; rättad montering
  gav dessa resultat. Ingen applikationskod eller assertion ändrades för det.
  Provet är inte full selftest.sh eller native Supabase/PostgREST-paritet.
  Den egna containern och dess testdata är borttagna.
- Produktion lästes endast: V5-guardens body-MD5 är fortfarande
  `87e2d840ca810d9bced1619ba977db94`, postgres/security-definer/search_path
  public. 311/315 saknas i ledgern och molnflaggan är false vid läsningen
  15 november 07:45 UTC. Inga driftfunktioner anropades.

Faktisk motpartsläsning av nya hela sluthead och dess CI måste kvitteras
separat. Nativeprovet återstår; inget avbrutet kostnadsförsök har återstartats.
Ingen ny DRIFT_JA-post, merge, modellkörning eller Växelpublicering är gjord.
Kostnaden för chatt/CI och tidigare Supabase-försök är fortsatt okänd.


### CI-starten efter kontobeskedet

På `5ef35760` fick GitHub-körningarna 43691555198, 43691557487 och
43691558853 `startup_failure` innan något jobb startade. Samma fel fanns
på main och andra PR-versioner före denna push. Tobias återgav Annotations:
kontobetalning eller spenderingsgräns stoppade jobben, och meddelade sedan
att budgeten är ordnad. API-försöket att återstarta 43691555198 nekades med
403, "This workflow run cannot be retried". Ingen arbetsflödesfil eller
kontogräns ändras här. Denna dokumentationsuppdatering får en egen version
vars faktiska CI måste följas; tidigare lokala kodprov gäller oförändrade
SQL-/runtimefiler men är inte ett grönt CI-kvitto på den nya versionen.
