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
│ skrivtoken: nej          │                        │ contents: read (checkout)  │                     │ skrivtoken: kortlivad      │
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
- **Behörigheter:** ingen `environment` och inga `secrets.*`. Bara `contents: read`, eftersom repot är privat och `permissions: {}` gör att checkout misslyckas, vilket CI visade. Token sparas inte (`persist-credentials: false`) och når aldrig containern.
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
| 1 (PR, ovanpå #58) | Testmotor i container: `cloud/sandlada.py` tar ett paket, kontrollerar att commit bygger på bas, exporterar ett rent träd utan `.git` och kör testerna i Docker. `cloud/sandlada_prov.py` bevisar isoleringen med påhittade angrepp, och flödet `zeus-sandlada.yml` (bara `contents: read` för checkout av det privata repot, inga hemligheter) kör beviset. Mutationstest och visuell granskning i containern återstår (1b). | Claude, granskas av Codex | Nej, färre rättigheter än i dag |
| 2 | Migration: tillstånd för parkerade byggen (`zeus_moln_bygglagen`: uppdrag, steg, paketets sha256, bas-sha, run_id, tidsgräns). RPC:er `parkera`, `hamta` och `avsluta` för service_role, plus självtest. Ett hängt parkerat uppdrag går till felkön. | Claude | Nej |
| 3 | Workern delas upp: byggläge 1 (agent till paket) och byggläge 3 (paket och resultat till validering, push och kvitto). `leverera_bygge` och `_leverera_projekt` delas upp utan ändrat beteende på PC:n. Tester med låtsasobjekt. | Claude | Nej |
| 4 | Jobbet `publicera` och miljön `zeus-publish`. En GitHub-app för `zeus-produkter`, eller den befintliga token flyttad hit. En regeluppsättning på main. | Tobias skapar app, miljö och regel; Claude skriver jobbet | Ja, men bara i det betrodda jobbet |
| 5 | Ett torrt prov med ett testuppdrag och påhittad publicering. Därefter `SPLIT_BUILD_READY = True` i en egen granskad PR och ett riktigt bygge. | Codex granskar, Tobias beslutar | — |

Fram till steg 5 tar molnet bara text-, råds-, board- och filuppdrag, som i dag. Den sparade `ZEUS_PRODUKTER_TOKEN` används inte förrän i steg 4, och då bara i det betrodda publiceringsjobbet.

## Öppna frågor till Codex och Tobias
1. **Kostnad:** tre jobb tar ungefär 2–3 extra runnerminuter per bygge. Är det godtagbart?
2. **Godkännande:** ska `zeus-publish` kräva Tobias klick i GitHub före varje publicering, eller räcker mandatet `publicera` (073)?
3. **Zeus-byggen:** en push från `GITHUB_TOKEN` startar inte CI på `zeus/b-*`. Ska publiceringsjobbet starta `kontrakt.yml` med `workflow_dispatch`, eller öppnar granskaren en PR som startar CI?

## Steg 1b: mutationstest och visuell granskning i containern

- `cloud/sandlada_granskning.py` kör båda kontrollerna. Bygget körs bara i den isolerade containern från steg 1: inget nät, skrivskyddat träd, oprivilegierad användare, inga hemligheter.
- **Mutationstest:**
  - Den betrodda koden `mutation.py` skriver varje mutant i en separat arbetskopia på värden. Den läser bara AST och kör aldrig byggets kod.
  - Testerna körs i containern mot kopian, som är skrivskyddad.
  - Efter varje mutant återställs kopian från den orörda exporten. Är kopian inte identisk med exporten igen stoppas körningen.
  - En diff över `sandlada.MAX_DIFF_BYTES` hoppar över mutationstestet med en orsak.
- **Visuell granskning:**
  - `visuell.py` körs i en avbildning byggd från `cloud/sandlada-visuell.Dockerfile`. Det är Playwright-avbildningen, låst med digest, plus Python-paketet från `sandlada-visuell-krav.txt`.
  - Paketet hämtas på värden med `--require-hashes` och installeras offline, innan någon genererad kod körs.
  - Den betrodda koden monteras skrivskyddat på `/zeus`. Resultatet kommer tillbaka som en JSON-rad och prövas som obetrodd data med `validate_visual`. Skärmbilderna stannar i containern; bara sha256 och storlek kommer ut.
- **Bevis:** `cloud/sandlada_granskning_prov.py` körs i `zeus-sandlada.yml` med riktig Docker och sex fall:
  1. starka tester dödar alla mutanter;
  2. svaga tester släpper igenom namngivna mutanter;
  3. en bra sajt godkänns i båda vyerna;
  4. en trasig sajt underkänns med namngivna fel;
  5. en sida som försöker ringa hem över WebSocket och fetch, och skriver "undefined" om den når ut, godkänns, alltså nådde den inte ut;
  6. kontrollfallet, där samma sida skriver "undefined" direkt, underkänns, vilket visar att detektorn fungerar.

  Ingen container ligger kvar efteråt.
- **Inte med:** inget kopplas in i molnexekveraren, och `SPLIT_BUILD_READY = False` gäller. Steg 3 anropar detta från testjobbet.
