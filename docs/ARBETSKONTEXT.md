# Arbetskontext för Zeus-arbetet

Kort, beständigt underlag för den som börjar ett pass. Den ersätter inga regler: bindande regler står i de dokument som länkas nedan. Senast uppdaterad 2026-10-20 av Claude, på uppdrag av Tobias via ChatGPT. Läget i avsnitt 2 är en ögonblicksbild. Kontrollera alltid aktuella heads på GitHub innan du agerar.

## 1. Läsordning

1. `CLAUDE.md`: projektregler, ägarbeslut och de fem överlämningsreglerna.
2. `docs/OVERLAMNING.md`: öppna punkter till dig, längst ned finns de senaste.
3. `docs/LESSONS.md`: bindande arbetsregler och projektminne. Läs hela filen före varje uppgift (`improvement-loop`).
4. Detta dokument: mål, blockerare, filkarta, verktyg och verifiering.
5. `docs/SAMARBETE.md`: roller och passlogg. Skriv din passpost där innan du avslutar.
6. Vid behov: `docs/ZEUS-UPPDRAG.md` (styrande mandat), `docs/cloud/MOLNBYGGE.md` (separerad byggkedja), `docs/cloud/ACCEPTANSPROV-OBEMANNAD.md` (vad som räknas som leverans) och `supabase/migrations/STATUS.json` (vad som är i drift).

## 2. Mål och läge

**Mål** (`docs/ZEUS-UPPDRAG.md` v2.0): från godkänd idé till byggd, publicerad och såld produkt, inom mandat och budget som Tobias har godkänt. Den närmaste milstolpen är ett första riktigt obemannat projektbygge enligt `docs/cloud/ACCEPTANSPROV-OBEMANNAD.md`. En förhandsvisning ensam är ingen leverans.

**Läget 2026-10-20, kontrollerat mot GitHub i detta pass:**

| Sak | Head | Status | Nästa steg |
|---|---|---|---|
| main | `4fa2d14` | #94 (ägarformulär för produktkrav) mergad | — |
| #100: passlogg för #94, endast docs | `984887a` | CI grön, utkast | Codex slutgranskning och merge |
| #103: `SPLIT_BUILD_READY=True` och UI-texten | `b88579f` | CI grön; Codex har rättat UI-konstanten | Oberoende granskning av exakt head. Aktivering kräver att PC-workern stängs av och att kraven nedan är lösta |
| #104: reproduktion av testpolicygapet | `15b1c8c` | CI grön, bara docs och ett reproduktionsskript | Kontraktsbeslut, se avsnitt 4 |
| #102: Git-konfiguration | — | Enligt #104:s arbetskö väntar den på Claudes områdesgranskning; inte kontrollerat i detta pass | Granska |

**Blockerare för en första riktig produktleverans:**
1. **Testpolicygapet (#104, P1):** en produktändring från ett testlöst produktrepo kan i dag inte både få gröna tester och godkännas av publiceringspolicyn. Se avsnitt 4.
2. **Ägarens produktkrav:** min uppgift om två ifyllda, osparade flikar kommer från passloggen kring 09:00 (#100) och är tidsatt historik. Enligt senare ägarkontext i Codex granskning 6290070302 är version 1 sparad för 250 kr-projektet, och flaggändringen är uttryckligen godkänd. Det är inte omkontrollerat mot DB i detta pass och är ingen ny begäran om samma beslut.
3. **En exekverare:** PC-workern `tobias-pc-1` är aktiv och måste stängas av innan molnet bygger (`CLAUDE.md`, "One executor only").
4. **Aktiveringen (#103):** granskning, grön CI och Tobias beslut.

## 3. Beslut och förslag

**Bindande (läs källan, kopiera inte):**
- Mandat, budget och SQL-villkor: `docs/ZEUS-UPPDRAG.md` och CLAUDE.md, avsnittet "Governing document".
- Filägarskap och PR-krav: `docs/OVERLAMNING.md` regel 3 och 5. Claude äger `worker_v1_2.py`, `supabase/`, `contracts/`, `tests/` och `sites-admin/`. ChatGPT/Codex äger `cloud_runtime.py`, `cloud/` och molnflödena.
- Separerad byggkedja: agenten kör aldrig tester, och testerna körs bara i en hemlighetsfri container. Gröna tester är en kvalitetssignal, aldrig en säkerhetsgrind (`docs/cloud/MOLNBYGGE.md`, punkt 3).
- Publicering av projekt får bara ändra statiska filer under projektets slug (`cloud/publish_validate.py`, `EXTENSIONS`).

**Obeslutat (förslag, inget av detta är infört):**
- Kontraktet för projektbundna tester i avsnitt 4.3.
- Rättningsgren och filfördelning i avsnitt 7.

## 4. Testpolicygapet (#104): utredning

### 4.1 Hur kedjan ser ut i dag (kod på main `4fa2d14`)

- **Agentens instruktion:** för ett projekt säger `worker_v1_2.py` (`PROJEKT_RAD`, rad 362) "Skriv bara i projektets mapp ... en statisk sajt". Testrader ges bara till Zeus-byggen (`BYGG_TESTRAD`, rad 357, används på rad 2880). Agenten blir alltså aldrig ombedd att skriva tester för ett projekt.
- **Agentens skriv- och commitscope** (`projekt.py`): `build_policy` (rad 90–112) tillåter `write_file` bara under `<slug>/`, och `commit` (rad 154–163) gör `git add -A -- <slug>` och avbryter om något utanför mappen är staged. En testfil någon annanstans blir alltså aldrig skriven eller committad. Codex visade det med ett riktigt Git-prov (granskning 6290070302).
- **PC-vägen och molnvägen skiljer sig:**
  - På PC:n kontrolleras projekt med `projekt.py`, `ProjektLeverans.kontroll()`, plus röktest och visuell granskning, utan unittest-krav.
  - Molnvägen kräver gröna unittest för alla typer: `cloud/sandlada.py:36`, `TEST_COMMAND = python -m unittest discover -v -s tests`.
  - `leverans.py:34` (rotkatalogen) har samma kommando för Zeus-byggen på PC:n.
- **Sandlådan:**
  - `cloud/molnbygge_test.py:59-60` exporterar commiten och kör `sandlada.run_tests` i Docker.
  - Containern startas med `--network none`, `--read-only`, ett skrivskyddat träd i `/w`, `--user 65534`, `--cap-drop ALL` och `no-new-privileges` (`cloud/sandlada.py:227-247`).
  - Grönt kräver minst ett test som faktiskt kördes (`cloud/sandlada.py:330`).
- **Mutationstestet** muterar bara Python-filer utanför testerna (`mutation.py`, docstring och `ar_testfil`).
  - För en ren statisk produkt blir det noll mutanter med `ok: True` och anmärkningen "inga ändrade rader i Python-kod utanför testerna" (`mutation.py:162, 175`). `cloud/pipeline.py:84` godtar det.
  - Mutationstestet bevisar alltså ingenting om en statisk produkt. Bara projektets egna tester och den visuella granskningen kan fånga ett fel i produkten.
- **Publiceringspolicyn** för projekt (`cloud/publish_validate.py:220-222`): varje ändrad fil måste ligga under `<slug>/` och ha en statisk filändelse. En `.py` eller något under `tests/` nekas.
- **Testkvittot** (`cloud/publish_validate.py:151-168`) kontrollerar commit, att resultatet är grönt och att antalen är konsekventa. Det kontrollerar inte vilken testkatalog som kördes (`kommando` är fri text upp till 500 tecken).
- **Beviset** `cloud/pipeline_proof.py:36-45` lägger rottestet i bascommiten före produktändringen och bevisar därför ett annat startläge än ett riktigt testlöst produktrepo.

### 4.2 Körbara belägg

- **#104:s reproduktion** (`docs/cloud/reviews/PRODUCT-TEST-POLICY-20261020.py` på #104): fyra fall, exit 0 vid omkörning i detta pass på `15b1c8c`. Utfallen:
  - inga tester: rött, men skulle tillåtas;
  - test i `demo/tests/`: hittas inte och nekas;
  - test i rotens `tests/`: grönt men nekas;
  - förseedat rottest: grönt och tillåtet.

  De fyra källfilerna är byteidentiska med main.
- **Discover-provet** (`docs/cloud/reviews/PRODUCT-TEST-DISCOVERY-20261020.py`, nytt i denna PR): tio fall, alla som förväntat på Python 3.11.17, 3.12.3 och 3.13.16. Slugen innehåller bindestreck.

| Fall | Utfall | Slutsats |
|---|---|---|
| A `-s tests/<slug>`, utan `__init__.py` | 1 test, grönt | Fungerar. Startkatalogen blir toppkatalog och modulen importeras som `test_sida`; bindestreck i slugen spelar ingen roll. Arbetskatalogen är reporoten, så `Path("<slug>/index.html")` fungerar |
| B `-s tests/<slug> -t .`, utan `__init__.py` | `ImportError: Start directory is not importable` | Med `-t .` krävs riktiga paket |
| C som B, med `__init__.py` i `tests/` och `tests/<slug>/` | 1 test, grönt | Bindestreck i paketnamnet hindrar inte importen |
| D dagens `-s tests`, test i undermapp utan `__init__.py` | 0 tester; kod 5 på 3.12+, 0 på 3.11 | Dagens kommando hittar inte projekttester i en undermapp |
| E dagens `-s tests`, med `__init__.py` | 1 test | Hittar dem, men kör då alla projekts tester |
| F noll tester | 0 tester; kod 5 på 3.12+ | Rött i sandlådan ("inget test kördes") |
| G felande test | 1 test, misslyckat | Rött |
| H katalogen saknas | ImportError | Rött, inga körda tester |
| I bara grannprojektets tester finns | ImportError | `-s tests/<slug>` ser inte `tests/annat-projekt` |

Fall J visar att den föreslagna roten `-s zeus_tests/<slug>` beter sig som fall A; tabellen ovan gäller alltså oförändrad för den roten. Fall A–I matades också genom `sandlada.run_tests` med injicerad transport. A, C och E gav grönt, de övriga sex rött. Parsern stänger alltså säkert. Docker kördes inte: daemonen saknas i den här miljön. Containerbeteendet med `python:3.12-slim` är därför bara verifierat indirekt, med Python 3.12.3 på värden. CI-flödet `zeus-sandlada.yml` kör Docker.

### 4.3 Kontraktsförslag (obeslutat)

**Varför inte `tests/<slug>/`:** `tests` är en giltig produktslug: `projekt.py` `SLUG` tillåter 3–30 tecken av a–z, 0–9 och bindestreck, med bokstav eller siffra först och sist, och SQL 081 `zeus_projekt_slug` bildar slugs av `[a-z0-9-]`. Ett projekt med slug `tests` skulle äga roten för alla andra projekts tester (Codex granskning 6290070302, R2). Förslaget använder därför `zeus_tests/`. Understrecket kan aldrig ingå i en slug, varken från SQL 081, `projekt.py` eller `cloud/publish_validate.py:147`. Ingen befintlig slug behöver flyttas och ingen SQL ändras.


1. **Plats:** projektbundna tester i `zeus_tests/<slug>/test_*.py` i produktrepots rot, bredvid projektmappen och inte i den. Vercel publicerar projektmappen, så testerna når aldrig den publicerade sajten.
2. **Kommando:** i sandlådan `python -m unittest discover -v -s zeus_tests/<slug>` utan `-t` (fall A).
   - Inga `__init__.py` krävs.
   - Testerna läser produktens filer relativt reporoten.
   - Väljs `-t .` i stället krävs `__init__.py` i båda katalogerna (fall B och C).
   - Slugen tas från DB, och publiceraren jämför den med kvittot. Manifestets slug är obetrodd i testjobbet (`cloud/molnbygge_test.py` läser `m['projekt_slug']`).
3. **Kvitto:** testresultatet får ett nytt fält för testkatalogen, till exempel `katalog: "zeus_tests/<slug>"`. Publiceraren kräver att det är lika med `zeus_tests/<DB-slug>`, att minst ett test faktiskt kördes, och att `zeus_tests/<slug>/` i exakt commit innehåller minst en `test_*.py`.
4. **Publiceringspolicy**, bara för projekt:
   - `<slug>/**` med statiska filändelser som i dag;
   - plus `zeus_tests/<slug>/test_*.py`, som vanliga filer (100644): inga symlänkar och inga körbara filer;
   - med kreditmönsterskanning och storleksgränser.
   - Ingen annan `.py` tillåts. En ändring i grannprojektets `zeus_tests/<annat>/` eller i rotens `tests/` eller ett annat projekts mapp nekas.
5. **Agentens scope** (`projekt.py`): `build_policy` och `commit` utökas till exakt två rötter, `<slug>/` och `zeus_tests/<slug>/`, och inget annat. Samma två rötter måste följa med i `huvud()`, diffen till granskaren och återupptagningen efter avbrott, annars tappas testerna. Det räcker alltså inte att ändra instruktion, testkommando och publiceringspolicy.
6. **Agentens instruktion:** projektuppdraget ber om minst ett test i `zeus_tests/<slug>/` som prövar ett krav från produktkraven (140). Agenten kör det inte själv; separerad kedja.
7. **Mutationsersättning för statiska produkter:** beviset ska visa att ett avsiktligt fel i produktfilen gör samma kedja röd. Dagens mutationstest gör det inte för HTML, se 4.1.

**Fall som rättningen ska täcka med prov:**

| Fall | Förväntat |
|---|---|
| Noll upptäckta tester | Rött i sandlådan, nekas vid publicering |
| Felande test | Rött |
| Fel slug (kvittots katalog eller manifestet skiljer sig från DB) | Nekas |
| Ändring i grannprojektets tester eller i rotens `tests/` eller ett annat projekts mapp | Nekas |
| Path traversal och symlänk i `zeus_tests/<slug>/` | Sandlådans export nekar länkar utanför trädet (`cloud/sandlada.py`, `tar.extract(filter='data')`). Publiceraren nekar allt utom 100644 i sin scope, och scopen måste utökas till `zeus_tests/<slug>/` |
| Saknat eller inaktuellt kvitto, commit-mismatch | Nekas (`cloud/publish_validate.py:157`, `cloud/pipeline.py:77`) |
| Avsiktligt fel i produktfilen | Projektets test faller, kedjan blir röd |

**Nytt bevis:** börja från ett produktrepo utan tester eller förseedade filer. Låt agentens paket innehålla både produktändringen och `zeus_tests/<slug>/test_*.py`. Kör sandlådan i Docker och publiceringsvalideringen. Visa både den gröna vägen och att den röda vägen (fel i produkten) stoppas. Testfilerna körs bara i det hemlighetsfria testjobbet, aldrig i agent- eller publiceringsjobbet.

## 5. Filkarta: från beställning till UI

| Steg | Fil | Ägare |
|---|---|---|
| Beställning, mandat, budget | `supabase/migrations/061_*`, `073_*`, `140_projekt_produktkrav.sql` | Claude |
| Kö och claim, en exekverare | `worker_v1_2.py` (PC), `cloud_runtime.py` (`run_once`, `other_executor_active`) | Claude / Codex |
| Agentens instruktion | `worker_v1_2.py` (`PROJEKT_RAD`, `BYGG_TESTRAD`) | Claude |
| Pinnade baser och agentjobb | `cloud/base_transfer.py`, `cloud/agent_base.py`, `cloud/agent_job.py`, `cloud/molnbygge.py` (parkering) | Codex |
| Sandlåda och testkvitto | `cloud/test_job.py`, `cloud/pipeline_test.py`, `cloud/molnbygge_test.py`, `cloud/sandlada.py`, `leverans.py` (parser) | Codex; testmotorn byggd av Claude |
| Kvalitet | `cloud/sandlada_granskning.py`, `mutation.py`, `visuell.py` | Claude |
| Publiceringsvalidering | `cloud/pipeline.py`, `cloud/publish_validate.py`, `cloud/publish_flow.py`, `cloud/publication_pipeline.py`, `cloud/live_pipeline.py` | Codex |
| DB-grindar | `134_moln_bygglagen`, `135/137` (preview), `136` (checkpoint), `141` (Vercelnyckel) | Claude |
| Workflow | `.github/workflows/zeus-build-live.yml` (manuell start; sex jobb), `zeus-sandlada.yml` (Docker-prov) | Codex |
| Återhämtning | `cloud/reconcile_job.py` | Codex |
| UI | `sites-admin/src/js/19-projektforlopp.js` (`MOLNBYGGE_DRIFTSATT`), `21-produktkrav.js` | Claude |

## 6. Skills, verktyg och verifiering

### 6.1 Det som faktiskt finns

**I repot** (`.claude/skills/`; i den här sessionen läses de som filer, de är inte inlästa som skills):

| Skill | När | Hur resultatet verifieras |
|---|---|---|
| `improvement-loop` | Varje uppgift (CLAUDE.md) | LESSONS lästa före och uppdaterade efter, med commit |
| `felsokning` | Före varje rättning av rött | Reproducerat fel, samma kontroll grön, hela kedjan grön |
| `contract-ui-review` | Sites-klient mot kontrakt | `tests.test_contracts` och Sites-tester gröna |
| `api-katalog` | Ny extern tjänst | Högst tre kandidater, officiell dokumentation, kostnadstak |

**I Claude Code-miljön:**

| Skill | När | Verifiering |
|---|---|---|
| `code-review` | Granskning av en PR eller diff | Fynd mot exakt head, med fil och rad |
| `security-review` | Ändringar i grindar, hemligheter, workflow | Fynd kopplade till faktisk kod |
| `run` | Starta appen och se en ändring | Faktisk körning, inte bara enhetstest |
| `session-start-hook` | Om molnsessioner ska kunna köra testerna direkt | Hook körd och kontrollerad |

**Det som inte finns:** ingen särskild skill för Python/unittest, testisolering eller kontraktstester. Rekommendation: använd `felsokning` plus kommandona nedan. Inget har installerats.

**Verktyg i denna miljö, kontrollerat 2026-10-20:**
- Python 3.11, 3.12 och 3.13; Node 22; Deno 2.9.
- Postgres 16-binärer för `tests/db/selftest.sh`.
- Chromium för Playwright i `/opt/pw-browsers`.
- Docker-CLI, men ingen daemon. Containerprov körs därför bara i CI.
- GitHub-, Supabase- och Vercel-anslutningar, där Supabase används läsande.

### 6.2 Verifieringskommandon

Kör från reporoten. Använd `PYTHONDONTWRITEBYTECODE=1` eller `python -B` överallt.

| Vad | Kommando |
|---|---|
| Kontrakt och dokumentgränser | `python3 -m unittest tests.test_contracts -v` |
| Repots Python-tester (CI) | `python3 -m unittest discover -s tests` |
| Molnadaptern | `python3 -m unittest discover -s cloud` |
| Sandlåda och kvalitet (värd) | `python3 -m unittest cloud.test_sandlada cloud.test_sandlada_granskning -v` |
| Sandlådans isolering (kräver Docker) | `python cloud/sandlada_prov.py` och `python cloud/sandlada_granskning_prov.py` |
| Migrationer och självtester | `PGHOST=... PGPORT=... PGUSER=postgres sh tests/db/selftest.sh` |
| Kommandobryggan | `node sites-admin/build.mjs --check` och `for f in sites-admin/test-*.cjs; do node "$f" \|\| exit 1; done`. `node a.cjs b.cjs` kör bara den första filen; CI listar filerna en och en i `kontrakt.yml` |
| Riktig webbläsarresa | `python3 -m unittest tests.test_resa_ide -v` (Playwright) |
| #104-gapet | `PYTHONPATH=. python3 -B docs/cloud/reviews/PRODUCT-TEST-POLICY-20261020.py` (på #104) |
| Discover-beteende | `python3.12 -B docs/cloud/reviews/PRODUCT-TEST-DISCOVERY-20261020.py` |

### 6.3 Verifieringsdisciplin

- **Bevisa att en grind gör nytta:** ta bort den i en ren tillfällig kopia, till exempel `git worktree add` eller en `tempfile`-kopia, aldrig i din arbetskopia. Kör med `PYTHONDONTWRITEBYTECODE=1` och radera `__pycache__` före varje körning. Testet ska falla på rätt assertion, så läs felet, inte bara exitkoden. Gammal bytekod gav falska utfall i detta projekt.
- **Redovisa separat:** upptäckta, körda, godkända, överhoppade och väntade fel. "Inga fel" är inte detsamma som "testet kördes". Sandlådan kräver minst ett faktiskt kört test (fall F ovan).
- **Klienttester är inte en webbläsarresa:** gröna Node- och vm-tester av Kommandobryggan bevisar inte en riktig resa. Ange vilken som kördes.
- **Efter timeout vid skrivning:** läs status först, till exempel med en läsande fråga, GitHub-läsning eller `git ls-remote`. Skicka aldrig om i blindo (LESSONS, #94).
- **Nekad åtgärd:** försök inte samma sak via en annan väg. Beskriv vad som behövs och låt ägaren bestämma.

## 7. Beroenden och nästa leverans

1. **Nu:** Codex och Claude enas om kontraktet i 4.3, eller ett alternativ, och om filfördelningen. Ingen överlappande runtimeändring görs innan dess.
2. **Claudes del efter beslut, i en egen gren:**
   - `projekt.py` (skriv- och commitscope, `huvud()`, diff och återupptagning för båda rötterna);
   - `cloud/sandlada.py` och `leverans.py` (kommando med slug);
   - `cloud/molnbygge_test.py` och `cloud/sandlada_granskning.py` (samma kommando, kvittofält);
   - `worker_v1_2.py` (`PROJEKT_RAD`) och `cloud/pipeline_proof.py` (testlös start);
   - deras tester.

   `cloud/` är Codex område, så det sker med Codex godkännande enligt regel 3.
3. **Codex del:** `cloud/publish_validate.py` (scope och kvitto) och kopplingen i `cloud/pipeline.py` och workflowet.
4. **Sedan:** nytt bevis enligt 4.3, fyra gröna CI på exakt head, oberoende granskning och först därefter aktiveringen #103.

## 8. Källregister

| Påstående | Källa | Version eller datum |
|---|---|---|
| Testfiler måste vara moduler eller paket som går att importera från toppkatalogen; `-t` är som standard lika med startkatalogen; mönstret `test*.py` | [Python unittest, Test Discovery](https://docs.python.org/3.12/library/unittest.html#test-discovery) | Python 3.12.15-dokumentationen, läst 2026-10-20 |
| Sedan 3.11 krävs riktiga paket med `__init__.py` för start- och testkataloger när de importeras som paket | Samma sida, "Changed in version 3.11" | som ovan |
| Exit 5 när inget test körs (3.12+) | Reproducerat lokalt: fall D och F på 3.12.3 och 3.13.16, kod 0 på 3.11.17. Den officiella not-texten hittades inte i läst dokumentation | Ej verifierat i dokumentationen |
| `--read-only`, `--tmpfs`, `--user`, `--cap-drop`, `no-new-privileges` | [docker container run](https://docs.docker.com/reference/cli/docker/container/run/) | Odaterad sida, läst 2026-10-20. `--network none` och skrivskyddad bind-mount beskrivs inte på den sidan; de är verifierade via `cloud/sandlada_prov.py` i CI |
| Miljöhemligheter är bara tillgängliga för jobb som använder miljön, efter skyddsregler | [GitHub, Managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) | Odaterad, läst 2026-10-20 |
| Hemligheter skickas inte till workflows från forkar; kan inte användas direkt i `if:` | [GitHub, Using secrets](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets) | Odaterad, läst 2026-10-20 |
| Artefakter från upload-artifact v4 är oföränderliga; `overwrite` raderar och laddar upp på nytt | [actions/upload-artifact README](https://github.com/actions/upload-artifact) | Läst 2026-10-20 |
| Kedjans nuvarande beteende | Repo-kod på `4fa2d14` med filrader enligt 4.1, samt proven i 4.2 | 2026-10-20 |
