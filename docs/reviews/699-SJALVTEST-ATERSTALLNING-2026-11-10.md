# #699: provad självtestväg och framåtriktat återställningspaket

Datum: 10 november 2026. Byggare och intern verifierare: Codex 1.
Uppdrag: ägarens direkta chatorder samt #143/6759058328 punkt 6.
Skrivscope: #143/6759191393 och #143/6759260121. Befintlig #699-ägare
behåller runtime-SQL; detta arbete ligger i befintlig #701.

## Vad som rättas

Den befintliga installeraren hittade självtester enbart genom CREATE FUNCTION
i migrationsfilen. Kanonisk 278 och framåträttningen 281 definierar inga sådana
tester. Installeraren stoppade därför båda trots deras separata prov.

`scripts/driftpaket/699.json` binder exakt SQL SHA256, beroenden, separat
testfils SHA256, funktionsnamn och förväntat antal fall. Installeraren visar
bindningen i planen, jämför den mellan jobben och tar med hashvärden i kvittot.
278 kräver 12/12 och 281 kräver 14/14. Saknade fall är fel, inte ett mindre N/N.
279/280 behåller alla sina befintliga självtester. Ordningen är uttryckligen
**278→279→280→281** och redan installerade nummer får inte appliceras igen.

Testfilen körs i den befintliga transaktionsvaktade torrkörningen och i ett
rollback-only efterprov. Den ingår **aldrig** i apply-texten eller den lagrade
migrationsposten. Testfunktioner, temporära beroendeattrapper och provdata
rullas tillbaka. Den verkliga schedulerfunktionen anropas; attrapperna begränsar
dess omgivning och stänger av extern dispatch. Detta ersätter inte de tidigare
11 verkliga samtidighetsfallen, säker bygggrind, budgetrace eller M6.

Ingen historisk migration, STATUS, DRIFT_JA, workflow eller produktionsinställning
är ändrad. Ingen ny kö, granskare, modellrutt eller attesttjänst införs.

Geminis befintliga GitHub-granskning hittade dessutom Oxford-kommafelet
[#701/4521218918](https://github.com/Carneteg/Project-Zeus/pull/701#discussion_r4521218918):
`Requires 278, 279, and 280` tappade sista beroendet. Två negativa regressioner
(and/och, även radbrutet) reproducerade felet och passerar efter rättningen.
Detta är intern verifiering av botfyndet, inte ett påstått återtaget fynd eller ACK.
Självtest-/återställnings-SQL och deras hashvärden ändras inte av parserrättningen.

## Återställningspaketet

`scripts/drift_aterstallning.py` läser katalogsnapshotar och genererar SQL utan
databasanslutning eller apply-funktion. Färdiga filer och deras SHA256 finns i
`scripts/driftpaket/699-recovery.json` och `recovery_278.sql`–`recovery_281.sql`.
De är granskningsbara kandidater, inte numrerade eller godkända driftmigrationer.

Baslinjen lästes skrivskyddat från produktion `zxxxmxrhvhxpvgqebqhb`.
Inventeringen omfattar 39 funktionsnamn: 29 befintliga och 10 saknade; båda
279-indexen saknades. Sex dynamiskt omskrivna fixture-/självtestfunktioner ingår
nu, vilka saknades i den tidigare inventeringen av CREATE-definitioner.
Två ytterligare claim-funktioner är konservativt medtagna som lästa referenser.
Inga hemlighetsvärden läses. Snapshotfilens SHA256 är
`ac7b17ee95961fbba8077155eeee0531663a5f0bca4ebf4606c9f50728f91da6`.

Varje steg sparar **full pg_get_functiondef, originalägare och rå ACL**, inklusive
grantee/grantor/grant option, samt relevanta index. Källkontroll stoppar om
förväntat efter-läge har förändrats. Återställningen återger före-definitionerna,
återställer ändrade ägare/behörigheter och tar bara bort nytillkomna funktioner
och index med RESTRICT. Externa beroenden stoppar hela transaktionen; inget
DROP CASCADE eller pg_catalog-ingrepp används. Slutkontrollen jämför samtliga
originaldefinitioner/ägare/ACL/index. Ingen task-, kostnads-, reservations- eller
migrationshistorik raderas.

Stegvisa återställningar är **281→280→279→278**. Att återställa bara 280 bevarar
279:s mellanläge. Att återställa bara 281 återger 278:s scheduler; full
återställning återger originalet före 278, vars MD5 är
`d02b233dee41ee93128b7b678a7ce83f`. Att köra 278 igen är inte full rollback.
NULL-ACL som måste skrivas om eller ändrat befintligt index stoppas uttryckligen
för separat beroendeprövning. Den faktiska baslinjen har inga NULL-ACL i scopet.

Efter-lägena i produktionspaketet är härledda genom isolerad replay av exakt
kandidat på de verkliga före-definitionerna. **Ingen produktion har installerats**
för att skapa dem. En färsk baslinje och gällande runtimeversioner måste kontrolleras
före framtida verkställighet; annan baslinje kräver omgenerering och nytt prov.

## Faktiska prov

### Nätisolerad Postgres

Existerande behållare `zeus-m4a-278`, NetworkMode=none, PostgreSQL 16.
Provkoden skapar en egen databas, rekonstruerar produktionsdefinitioner/ACL,
installerar de fyra frysta SQL-filerna och återställer dem i omvänd ordning.

- 278: 12/12 i rollback-torrkörning och efterprov.
- 281: 14/14 i rollback-torrkörning och efterprov.
- Alla sju befintliga självtestfunktioner från 279/280 körda och godkända.
- Negativprov: gammal return-null-blockering, budgetlås före byggväg,
  förkortad testsvit, borttagen idle-tur, ändrad käll-ACL och okänt externt
  beroende stoppas. Idle-mutanten kan träffa verklig unikhetsvakt innan
  räkneverk returneras; det räknas som avvisad mutation, aldrig grönt N/N.
- Varje återställningssteg återger exakt sitt före-läge. Hela public-schemats
  funktionsmetadata före/efter jämförs också för att upptäcka missat scope.
- Inga kvarvarande testfunktioner. 107 riktade offline-installerar-/paketprov
  godkända. Full lokal Pythonkontroll: 1161 testmetoder, OK med 15 uttryckliga
  skips (inklusive opt-in-databasprovet som körts separat ovan).
  Exakt-head-CI krävs dessutom efter publicering.

Reproducerbar kommandoväg, med lokalt tillgängliga exakta kandidatfiler och
en behörigt läst katalogsnapshot (inga URL:er eller nycklar accepteras):

```sh
ZEUS_699_CONTAINER=zeus-m4a-278 \
ZEUS_699_SQL_DIR=/path/to/frozen-sql \
ZEUS_699_BASELINE=/path/to/catalog-before.json \
python3 -m unittest tests.test_drift_package_699_postgres -v
```

SQL_DIR innehåller 278.sql–281.sql med SHA256 från driftpaketet. Snapshotfrågan
genereras av `python3 scripts/drift_aterstallning.py snapshot-sql <exakta SQL-filer>`.
`restore-sql before.json after.json` genererar återställningsfilen.
Originaldefinitioner ska lagras i projektets behöriga privata arbetsyta.

### Verklig managed Supabase-provgren

Gren `codex-recovery-273-validation`, ref `xzsdvsithlicemrptfzh`, parent
`zxxxmxrhvhxpvgqebqhb`, is_default=false, with_data=false, ACTIVE_HEALTHY.
Den äldre kontrollplansetiketten MIGRATIONS_FAILED ändrades inte.
Före provet kl. **05:57:11 svensk tid**: 0 aktiva tasks/körningar/byggorder/cron.
Health lints=[] före och efter.

En enda transaktion med statement_timeout, lock_timeout och transaktions-ID-vakt
körde exakt kandidat, 278/281:s verkliga 12/12 respektive 14/14, alla sju befintliga
279/280-självtester, käll-/mellanlägeskontroller och samtliga fyra återställningar.
Separata savepoints isolerade varje testsvit. Hela transaktionen avslutades med
avsiktlig P0001:

`zeus699_managed_selftest_recovery_ok_20261110`

Providerloggen har en matchande post **06:04:41.628 svensk tid**. Direkt API-svar
har just denna slutmarkör och `inline_code_block line 8 at RAISE`; verktygets
isError=true är här den avsiktliga rollback-signalen, inte ett ignorerat SQL-fel.
Loggfrågans separata severity/context-fält var tomma och används inte som extra
bevis. Query SHA256:
`ca41b2349d61cfd6df1a04a7f36a0fd98150986367bf14800a67d0c4a4f381cf`.

Efterläsning **06:05:04.193528 svensk tid**: exakt samma 29 fullständiga
definitioner/ägare/ACL som före, båda nya index frånvarande, 0 testfunktioner,
0 testtasks, 0 aktiva tasks/körningar/cron. Vault har 1 rad; inga värden lästes
eller påstås ha jämförts. Security Advisor efter provet: 19 RLS-INFO och
145 authenticated-definer-WARN; ingen före-snapshot av security togs här och
ingen oförändrad security-delta påstås. [RLS-lint](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy),
[definer-lint](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable).

## Införande, risk och ägarprövning

**Kritisk kvalitetsrisk, BK-C:** privilegierad installerare, återställning av
behörigheter och framtida SQL-produktion. Intern Codex-verifiering är inte en
oberoende AI-ACK. Automatiska kritiska bevisflaggor har inte ändrats till true.

Före merge krävs slutlig exakt-head-CI och tillämpligt uttryckligt ägarbeslut.
Detta paket kräver ingen UI-/Edge-publicering. #699 har däremot befintlig
main-publicering och workerpåverkan som dess eget beslut måste omfatta.
Före drift: färsk originalbaslinje, giltiga beslut/DRIFT_JA per migration,
verifierad paus/dränering och kompatibel worker. Kör endast befintligt
driftworkflow med strikt 278→279→280→281 och stopp vid första fel/okända utfall.
Ny Edge som kräver bound-reader får inte publiceras före verifierad DB-installation.
Edge/UI/worker-versionpar och deras återställningar prövas separat; detta paket
bevisar SQL-återställningen, inte redan genomförd runtime-rollback.

Vid framtida behov av återställning reserveras då ett ledigt giltigt
framåtmigrationsnummer för det relevanta granskade paketet och kompatibel
självtestväg. Filerna här får inte köras som direkt-SQL-genväg runt workflowet.
Vid timeout läses verklig installerad version/text innan något körs om.
Pågående claims, leases, checkpoints, historik och ekonomisk avstämning bevaras.
M6:s tre verkliga parallella AI-uppdrag är fortsatt separat och obevisat.

Byggt/testat: ja enligt ovan. Mergat/driftsatt: nej. Betalda modellprov: inga.
Kostnad för chatt/CI/plattform är okänd; inget nytt betalt modelluppdrag eller
ny budgetreservation skapades. Den befintliga testgrenen lämnas kvar åt dess
ägare, ingen ny gren skapades eller annans resurs raderades.
