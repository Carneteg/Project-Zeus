# Molnbygge: separerad byggväg (design för granskning)

2026-10-19, Claude, på uppdrag av Codex och Tobias. Status: **design**.
- Byggen och projektbyggen är avstängda i molnet (`SPLIT_BUILD_READY = False` i `cloud_runtime.py`).
- Inga ändringar i molnflödet ingår, och inget molnbygge har startats.

## Tillbakadraget förslag

Den tidigare diffen för `zeus-cloud-run.yml` är **tillbakadragen och ska inte införas, varken av Claude eller av någon annan agent**. Den innehöll:
- `contents: write` och `persist-credentials: true`;
- kloning av `zeus-produkter` med token i URL:en;
- tester i samma jobb.

Diffen hade tre brister:
1. **Generad testkod körs i jobbet som har servernyckeln.** `Leverans.run_tests` och mutationstestet startar agentens egen testkod. Barnprocessen får en minimal miljö (`minimal_miljo`), men den körs som samma användare som runtime-processen. Den kan därför läsa `/proc/<förälder>/environ`, där `SUPABASE_SERVICE_ROLE_KEY` finns, och processens öppna filer.
2. **Skrivtoken på disk.** Med `persist-credentials: true` hamnar jobbets token i `.git/config`. Kloning med token i URL:en lägger den i klonens `.git/config`. Båda är läsbara för testkoden.
3. **Gröna tester bevisar ingenting om säkerhet.** Koden som testas har själv skrivit testerna och kan förfalska resultatet. Testerna är en kvalitetssignal, aldrig en säkerhetsgrind.

## Hur nyckeln skyddas i dag

| Uppdragstyp i molnet | Körs genererad kod? | Skydd |
|---|---|---|
| Text, råd, board, nudge | Nej | Shell är avstängt. `read_file` och `write_file` begränsas till `docs/cloud/` och delad kod. Agenten kan inte läsa `/proc` eller `.env`. Checkpoints sökes igenom efter nycklar (`contains_secret`). |
| Idé från fil (DOCX/PDF) | Nej, bara tolkning | Filen tolkas i processen av `zipfile` och `pypdf`. Kvarvarande risk: en sårbarhet i en tolk, inte kodkörning. |
| Bygge och projekt | Skulle göra det | **Avstängt.** `SPLIT_BUILD_READY = False` gör att molnet aldrig anmäler `bygge` eller `projekt`, tar aldrig arbetsytan projekt och underkänner ett bygge före första modellanropet om databasen ändå skulle lämna ut ett. |

Nyckeln finns bara i miljön för steget som kör `python cloud_runtime.py` och skrivs aldrig till disk. En lokal `.env` stoppar körningen.

PC-workern har samma riskklass i dag: testkoden körs som Tobias användare, med `.env` läsbar. Designen nedan kan senare användas även där, med testerna i en container.

## Design: tre jobb med olika förtroende

```
┌──────────────────────────┐   bundle + manifest    ┌────────────────────────────┐   resultat (data)   ┌────────────────────────────┐
│ 1. agent (betrott)       │ ─────────────────────▶ │ 2. test (obetrott)         │ ──────────────────▶ │ 3. publicera (betrott)     │
│ servernyckel: ja         │   sha256 i databasen   │ hemligheter: inga          │                     │ servernyckel: ja           │
│ skrivtoken: nej          │                        │ permissions: {}            │                     │ skrivtoken: kortlivad      │
│ kör genererad kod: aldrig│                        │ container --network none   │                     │ kör genererad kod: aldrig  │
└──────────────────────────┘                        └────────────────────────────┘                     └────────────────────────────┘
```

### 1. `agent`: betrott jobb utan skrivåtkomst
- **Behörigheter:** miljön `zeus-cloud` med servernyckeln; `contents: read`, `persist-credentials: false`.
- **Uppdraget:** jobbet tar uppdraget med 042-låset. Agenten skriver filer i arbetskopian under workerns regel för arbetskopian, utan shell. Workern committar lokalt.
- **Ingen kodkörning:** inga tester, inget mutationstest, ingen Chromium.
- **Paket:**
  - Jobbet bygger en `git bundle` från bas-sha till commit, plus ett manifest med uppdrag, bas-sha och commit.
  - Det laddar upp båda som Actions-artefakt.
  - Paketets sha256 och bas-sha skrivs till databasen med den betrodda nyckeln.
- **Parkering:** uppdraget parkeras i läget "väntar på test" med en tidsgräns, och låset släpps.

### 2. `test`: obetrott jobb utan hemligheter
- **Behörigheter:** ingen `environment` och inga `secrets.*`; `permissions: {}`, så jobbets token saknar behörigheter.
- **Container:** jobbet hämtar paketet och applicerar det på bas-sha i en ny utcheckning. Allt körs sedan i en container med:
  - `docker run --rm --network none --read-only --tmpfs /tmp --user 1001 -v <arbetskopia>:/w`;
  - Python-avbilden för `python -m unittest` och mutationstestet;
  - Playwrights officiella avbild med en lokal server inne i containern för den visuella granskningen.
- **Ingen nyckel, inget nät:** containern saknar nätverk, token och tillgång till runnerns hemkatalog. Inget att stjäla och ingen väg ut.
- **Resultat:** som JSON med ett fast schema och en storleksgräns. Det är data från obetrodd kod och valideras igen i jobb 3.

### 3. `publicera`: betrott jobb som aldrig kör genererad kod
- **Behörigheter:** miljön `zeus-publish` med servernyckeln, eventuellt med Tobias som obligatorisk granskare.
- **Paketet:**
  - Jobbet hämtar paketet och kontrollerar att sha256 stämmer med databasens värde. Ett paket som manipulerats i jobb 2 stoppas.
  - Det kontrollerar att bas-sha stämmer.
  - Det räknar fram fillistan ur paketet självt och litar aldrig på manifestet.
- **Validering utan att köra något:**
  - **Zeus-bygge:**
    - inga `.github/`-filer;
    - inga ändringar i `cloud_runtime.py`, `safety_v2.py`, `sokvagar.py` eller migrationer utan ägarbeslut;
    - storleksgränser och sökning efter nycklar.
  - **Projekt:**
    - bara sökvägar under `<slug>/`;
    - en lista med tillåtna filtyper: html, css, js, json, svg, png, jpg, webp, ico, txt och xml;
    - inga symlänkar;
    - `index.html` måste finnas;
    - storleksgränser och sökning efter nycklar (som `ProjektLeverans.kontroll`).
  - Testresultatet läses som data, valideras mot schemat och avgör bara om publiceringen fortsätter.
- **Skrivåtkomst, kortlivad och minimal, bara här:**
  - **Zeus-bygge:** jobbets `GITHUB_TOKEN` med `contents: write` gäller bara det här jobbet. Push sker bara till `refs/heads/zeus/b-<uppdrag8>`. Token skickas via `GIT_ASKPASS` från miljön och skrivs aldrig i `.git/config`. En regeluppsättning på main kräver PR, så token kan aldrig skriva till main.
  - **Projekt:** som slutmål en installationstoken från en GitHub-app (`actions/create-github-app-token`) med bara `zeus-produkter` och Contents write; den gäller i en timme. Som mellansteg den finkorniga token som redan finns, men bara i det här jobbets miljö och aldrig i en klon-URL.
- **Avslut:** kvitto, `publicera`, efterkontroll, granskaren (växeln läser diffen som data) och uppdragets slutstatus. Låset tas på nytt för just det parkerade uppdraget.

## Det som krävs (en större ändring, i små steg)

| Steg | Innehåll | Vem | Behöver nya rättigheter? |
|---|---|---|---|
| 0 (den här PR:en) | Diffen tillbakadragen. `SPLIT_BUILD_READY = False`. Ett utlämnat bygge underkänns före modellanrop. Designen dokumenterad. | Claude | Nej |
| 1 | Testmotor i container: `cloud/sandbox_test.py` och ett `test`-jobb med `permissions: {}` som tar ett paket och ger resultat-JSON. Provas med ett påhittat paket, utan produktionsåtkomst. | Claude, granskas av Codex | Nej, färre rättigheter än i dag |
| 2 (migration 134, egen PR) | `zeus_moln_bygglagen` och RPC:erna `zeus_moln_bygge_parkera`, `_hamta`, `_kontrollera`, `_avsluta` och `_svep`, bara för service_role och exekveraren zeus-cloud. Bundet till `run_id` och `run_attempt`, idempotent, med tidsgräns. `_kontrollera` är sista grinden omedelbart före den externa pushen: låser uppdraget och prövar avbrott, ägare, mandat, granskning av samma commit och budget, och kräver ett grönt och konsekvent testresultat för exakt byggets commit. `publicerad` kräver ett kvitto `{commit, ref}` från fjärrrepot. Oklart nätutfall: `pushar` → `oklar` vid tidsgräns, och ett nytt försök med hinder svarar `avstam` i stället för att pusha igen. Fail-closed: ett utgånget, avbrutet eller misslyckat bygge publiceras aldrig och uppdraget misslyckas med orsak. Självtest för tio fall, inklusive effektiv byggbudget (133), mutationsprober dödade. | Claude | Nej |
| 3 | Workern delas upp: byggläge 1 (agent till paket) och byggläge 3 (paket och resultat till validering, push och kvitto). `leverera_bygge` och `_leverera_projekt` delas upp utan ändrat beteende på PC:n. Tester med låtsasobjekt. | Claude | Nej |
| 4 | Jobbet `publicera` och miljön `zeus-publish`. En GitHub-app för `zeus-produkter`, eller den befintliga token flyttad hit. En regeluppsättning på main. | Tobias skapar app, miljö och regel; Claude skriver jobbet | Ja, men bara i det betrodda jobbet |
| 5 | Ett torrt prov med ett testuppdrag och påhittad publicering. Därefter `SPLIT_BUILD_READY = True` i en egen granskad PR och ett riktigt bygge. | Codex granskar, Tobias beslutar | — |

Fram till steg 5 tar molnet bara text-, råds-, board- och filuppdrag, som i dag. Den sparade `ZEUS_PRODUKTER_TOKEN` används inte förrän i steg 4, och då bara i det betrodda publiceringsjobbet.

## Öppna frågor till Codex och Tobias
1. **Kostnad:** tre jobb tar ungefär 2–3 extra runnerminuter per bygge. Är det godtagbart?
2. **Godkännande:** ska `zeus-publish` kräva Tobias klick i GitHub före varje publicering, eller räcker mandatet `publicera` (073)?
3. **Zeus-byggen:** en push från `GITHUB_TOKEN` startar inte CI på `zeus/b-*`. Ska publiceringsjobbet starta `kontrakt.yml` med `workflow_dispatch`, eller öppnar granskaren en PR som startar CI?
