# K8: nattjobbets tidsbudget — granskningsunderlag

Veckopunkt 4. Förslag och provbevis, **ingen aktiv migration eller införandeorder**.
Codex är byggare; Claude Code är motpart för granskning enligt ROLLER.

## Fortsättning i samma PR

[Ny införandekandidat och härdade provverktyg](v2/README.md) finns nu separat.
Historiska SQL-/körningsbevis nedan är oförändrade och ska läsas som daterade.
Ingen installation följer av den nya kandidaten.

## Problemet och förslaget

Nattjobb 3 kör hela `zeus_kor_sjalvtester_natt()` i ett SELECT med global
`statement_timeout=120s`. Nätterna 11–13 november avbröts efter 120 sekunder
utan sparade svitkvitton. Körning 57223 den 13 november är det senaste
återlästa felet. En tidigare oförändrad lokal SQL-CI-kedja på main `d272f70c`
gav 1347/1347 gröna nattintegrationsfall men tog 130,620 sekunder. Det är
mekanismunderlag, inte en grön driftnatt.

`forward.sql` föreslår endast denna nya kommandotext i befintligt jobb 3:

```sql
set statement_timeout = '300s'; select public.zeus_kor_sjalvtester_natt()
```

Id 3, schema 02:15, active, databas/användare och andra jobb behålls.
Global statement_timeout ändras inte. 300 sekunder är en föreslagen begränsad
marginal, inte en bevisad optimal produktionsgräns. Inga testfall ändras.
Både framåt och återställning kontrollerar kommandots föreversion, schema,
active, databas och användare, tar radlås på just jobb 3 och är idempotenta.
Okänd kommandotext skrivs aldrig över. `rollback.sql` återställer exakt den
ursprungliga kommandotexten och därmed den ärvda globala tidsgränsen.

## Faktiskt lokalt pg_cron-prov

Se `probe-report.json` för alla 23 och körningskvitton. **23/23
kontroller samt parallellprovet passerade.** Schemaläggaren körde en syntetisk
funktion med samma namn i en tom kastbar databas, utan Zeus-data:

| Kommando/prov | Faktiskt utfall |
|---|---|
| Ursprungligt kommando, 130 s prov | Avbrutet efter 120,000308 s; skrivningar återställda |
| Föreslaget kommando, 130 s prov | Lyckades efter 130,057755 s; funktionen såg gränsen 5min |
| Föreslaget kommando, 310 s prov | Avbrutet efter 300,002853 s; skrivningar återställda |
| Återställt kommando, kort prov | Lyckades; funktionen såg ärvda gränsen 2min |

Framåt/återställning var idempotenta, globalgränsen förblev 2min och
övriga jobbmetadata bevarades. Okänd kommandotext och ändrat schema, active,
databas eller användare avvisades utan kvarstående ändring.
Ett separat lokalt jobb startade 0,006456 sekunder efter sin avsedda minut,
med gränsen 2min medan jobb 3 fortfarande körde. Hjälpjobbets metadata
återställdes exakt; se `parallel-report.json`.

Fixturjobb 1/2 var från början avstängda. Jobb 1 aktiverades tillfälligt för
parallellprovet och återställdes sedan. Fixturjobb 3 fick dagliga nästa-minut-tider
för provet; förslagets metadata kontrollerades med ursprungliga 02:15.
Klustret, socket, lokala cron-fixturer och nedladdade verktyg/källor är borttagna.
`cleanup.json` redovisar städningen. Produktionens jobb och ChatGPT-automationer
har inte ändrats.

## Miljö och reproduktion

Server: PostgreSQL 17.6/en_US.UTF-8, pg_cron-källtagg `v1.6.4`,
`use_background_workers=off` och enbart Unix-socket. Headers, klient och libpq
kom från Debian 17.11. Upstreamtaggens SQL-extensionversion är 1.6 medan
Supabase rapporterar 1.6.4. `build-environment.json` och `dependencies.json`
anger versioner/hashar. Detta bevisar inte identisk Supabase-paketering,
full data-/beroende-/prestandaparitet eller tre gröna molnnätter.

`probe.py` och `parallel-probe.py` är de arkiverade provskripten med fasta
lokala sökvägar, inte installerade verktyg eller automatiska CI-/driftkörningar.
För en separat lokal reproduktion: hämta de hashbundna paketen i manifestet,
packa servern under `/workspace/zeus-k8-cron-probe/postgres` och Debianpaketen
med `dpkg-deb -x` under dess `packages`. Bygg pg_cron-taggen med det extraherade
PG_CONFIG, `with_llvm=no` och delad system-libpq, och kopiera dess so/control/SQL
bara till den lokala serverdistributionen. Lägg dessa två SQL-filer som
`/workspace/zeus-redesign-evidence/k8-job3-{forward,rollback}-review-only.sql`.
Kör därefter provskriptet; parallellprovet körs under dess 300-sekundersprov.
Använd en tom lokal katalog. Skripten vägrar skriva över ett befintligt kluster.
De låser sin anslutning till den lokala socketen och verifierar data_directory.
De får aldrig köras med produktionsanslutning. Reproduktionsanvisningen är
manuell; inget nytt schema eller någon installation initieras av denna PR.

Den tidigare profilens sex gemensamma källskillnader är förklarade i
`source-order.json`: 271:s 261-kropp beror på om 269 finns (saknas i drift),
303 ändrar två provkroppar, två kroppar skiljer bara i radslut och en i en
kommentar. Inget fel i 271-installationen påvisades; ingen återinstallation
föreslås.

## Införandegrindar och ansvar

Befintlig statisk driftklassare ger både forward/rollback **BK-C** eftersom
de använder cron/cron.alter_job. Kvalitetsrisken för en framtida driftändring
är preliminärt hög. Underlaget ligger utanför `supabase/migrations/` och
ändrar inte STATUS, DRIFT_JA, grindkod, behörigheter, budget eller workflows.

Före införande krävs en separat exakt versionsbunden migrationskandidat,
relevanta isolerade Supabase-/rollbackprov, faktisk Claude-motpartsläsning,
grön CI och giltigt Tobias-ja i DRIFT_JA samt ordinarie driftflöde.
Det avbrutna Supabase-kostnadssteget återstartas inte av detta underlag.
Förslagstexten är varken granskning, merge eller införandetillstånd.

Codex äger beredningen och K8:s kvarvarande acceptans: tre gröna nätter med
molnet på. Chatt-/CI-/granskningskostnad är okänd; inga modellprov eller
reservationer startades. Proven är intern Codex-verifiering, inte oberoende ACK.
