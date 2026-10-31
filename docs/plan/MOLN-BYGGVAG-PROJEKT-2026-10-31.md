# Plan: Zeus bygger projekt i molnet (2026-10-31)

**Beställt av:** Tobias 2026-10-31. Han valde: "Zeus får en egen byggväg i molnet. Det är den riktiga lösningen för alla framtida projekt."
**Första mål:** ett godkänt projekt med ett eget repo, den privata prototypen av Polymorphic AI Engine, ska byggas av Zeus i molnet från uppdrag till granskad gren och förhandsvisning. Ingen dator ska behövas och ingen människa ska skriva koden.
**Status:** plan. Dokumentet startar ingenting och ändrar ingen budget, inget mandat och ingen flagga. Varje steg nedan kräver ett eget ja.
**Bygger på:** [UTVECKLING-MOLNBYGGE-2026-10-19](UTVECKLING-MOLNBYGGE-2026-10-19.md) och testplanen i #324 (fas B).

## 1. Läget i dag (kontrollerat 2026-10-31)

Nästan hela kedjan finns redan och är i drift. Det som saknas är kopplingen mellan **projektuppdrag** och **byggflödet**.

| Länk | Var | Läge |
|---|---|---|
| Mandatet skapar projektbygge och första bygguppdraget | `081_projektbygge.sql:193-215`, `143` | i drift, men **bara om mandatet har `publicera`** |
| Nytt bygguppdrag varje dygn (högst 1, 25 kr) | `081` (cron 07:15), `projekt.uppdrag_budget_sek` = 25 | i drift |
| Repomapp och Vercel-projekt | `139`, `cloud/provision.py`, `zeus-project-infrastructure.yml` (varje timme) | i drift |
| Produktrepot | `Carneteg/zeus-produkter` (privat, finns), inställningen `projekt.repo` | finns |
| Nycklar i Vault (bara namn) | `zeus_github_dispatch`, Vercel- och GitHub-nyckel för `zeus` | finns |
| Molnet väljer nästa uppdrag | `174_moln_kor_igen.sql:28` | **bara arbetsytan `zeus`** |
| Agenten skriver kod via växeln och parkerar bygget | `worker_v1_2.py`, `cloud_runtime.py:585`, `molnbygge.py`, `134` | kod finns, i drift |
| Isolerat testjobb, push till `zeus/p-*`, kvitto, preview | `zeus-build-live.yml`, `publish_flow.py`, `live_pipeline.py`, `134` | kod finns, **bara via V5-piloten** |
| `exekverare.molnet`, `exekverare.via_vaxel`, `granskning.projekt` | `zeus_installningar` | alla `true` |

## 2. Det som saknas

1. **Urvalet tar bara `zeus`.** `zeus_moln_nasta_uppdrag` (174) väljer aldrig ett uppdrag i arbetsytan `projekt`. Den dispatchar dessutom bara `zeus-cloud-run.yml`, som saknar byggvariablerna.
2. **Byggflödet är låst till V5-piloten.** `zeus-build-live.yml` kräver en V5-markör och binder bara uppdrag med `source='bygge'` och skillen `zeus-digital-product-storefront` (167). Ett projektuppdrag (`source='projekt'`) kan aldrig nå det, och inget i databasen startar flödet.
3. **Förmågan "bygge"** registreras bara när `ZEUS_BYGGE_UT` finns i körningen (`cloud_runtime.py:360`). Det finns den aldrig i `zeus-cloud-run.yml`, så urvalet tror att molnet inte kan bygga.
4. **Runnerns kostnad räknas inte** för byggkörningar (ingen rad i `zeus_moln_korningar`), så de syns inte mot månadstaket `moln.tak_sek_per_manad` på 100 kr.
5. **Ett privat projekt kan inte byggas.** Bygguppdrag skapas bara om mandatet har `publicera`. Polymorphic har tomt mandat, eftersom Tobias beslutade att prototypen är privat.
6. **Alla projekt delar ett repo.** I dag får varje projekt en mapp i `Carneteg/zeus-produkter`: 139 (inställningen `projekt.repo`), `cloud/provision.py:17` och `cloud/git_remote.py:23`. Tobias bestämde 2026-10-31: "zeus måste kunna bygga projekt repos som inte blandas ihop med zeus". **Varje projekt ska ha ett eget privat repo** som varken delas med Zeus kod (`Project-Zeus`) eller med andra projekt.

`zeus_byggpaket` (0 rader) och PC-workern är **inga** hinder. Byggpaket hör till lärandet (146), och molnet kräver tvärtom att PC-workern är avstängd.

## 3. Stegen

Varje steg är en egen PR med gröna prov. Varje merge och varje drift kräver Tobias ja i beslutskön.

### Steg 1. Migration 185: bygge utan publicering
- Ett mandat med byggbudget över 0 ger projektbygge och bygguppdrag **även utan `publicera`**.
- `publicera` avgör bara om något får gå till produktion eller en publik adress. Utan `publicera` stannar bygget vid en gren i `zeus-produkter` och en skyddad förhandsvisning.
- Befintliga mandat ändras inte. Polymorphic får sitt första bygguppdrag först när Tobias säger ja till steg 4.
- Självtest: privat bygge ger uppdrag; utan byggbudget ges inget uppdrag; utan `publicera` nekas publicering.
- Storlek: liten (~80 rader SQL plus självtest).

### Steg 1b. Ett eget repo per projekt (migration 187 och provisioneringen)
- **Tobias valde en GitHub App (2026-10-31).** Repona läggs i en **egen GitHub-organisation**, `<org>` (Tobias väljer namnet, till exempel `zeus-projekt`). Appen installeras bara där. Den kan därför varken se eller skriva till `Carneteg/Project-Zeus` eller till Tobias andra repon. Det är också det sätt som GitHub stöder för att en app ska skapa repon: `POST /orgs/{org}/repos` med behörigheten Administration.
- Varje projekt får repot `<org>/<slug>`. Det är privat och har en egen `main`. Det har ingen koppling till `Project-Zeus` eller till andra projekt.
- `zeus_projekt_infra.repo` sätts per projekt och kontrolleras mot mönstret `^<org>/[a-z0-9-]{1,60}$`, där organisationen ligger i inställningen `projekt.github_org`. Allt annat nekas, även `Project-Zeus` och `zeus-produkter`.
- Molnet tar fram en kortlivad nyckel från appen i varje körning. Den gäller i högst en timme. Byggjobbet får en nyckel som bara gäller projektets eget repo och bara Contents. Endast provisioneringen får behörigheten Administration för att skapa repot.
- `cloud/provision.py` skapar repot om det saknas (privat, `auto_init`), kopplar ett eget Vercel-projekt till just det repot och skriver tillbaka repo-id. `cloud/git_remote.py` och byggflödet tar repot från projektets infrarad i stället för en fast adress. Pushen går fortfarande bara till `zeus/p-*`, aldrig till `main`.
- Det delade `zeus-produkter` står kvar orört för V5-piloten. Nya projekt använder det aldrig.
- Prov: två projekt får två repon. Ett bygge kan inte pusha till ett annat projekts repo. Ett repo utanför mönstret nekas. Om repot försvinner blockeras projektet med en tydlig orsak.
- Storlek: medel (~60 rader SQL, ~120 rader Python, plus prov).

### Steg 2. Migration 186: molnet väljer och startar projektbyggen
- Ny `zeus_moln_nasta_bygge()`. Den väljer det äldsta `projekt`-uppdraget med `projekt_id` som är inom projektets byggbudget och inte har en pågående körning.
- Dispatchen går till det nya flödet `zeus-project-build.yml` och tar med körningens id. `zeus_moln_start` och `zeus_moln_klar` återanvänds, så runnerns kostnad räknas mot månadstaket.
- Det befintliga urvalet för `zeus` ändras inte.
- Självtest: ett projektuppdrag väljs; ett zeus-uppdrag väljs inte här; budget slut ger inget val; nödstopp ger inget val; ett nytt försök kräver ett nytt dygn eller "Kör igen".
- Storlek: medel (~150 rader SQL plus självtest).

### Steg 3. Flödet `zeus-project-build.yml`
- Det byggs till största delen som en kopia av `zeus-build-live.yml`. Grind och bindning sker med `zeus_moln_start(körning)` i stället för V5-markören. Ett sista jobb anropar `zeus_moln_klar`.
- Jobben hålls isär som i dag: **agent** (växeln skriver koden, har nycklar, kör aldrig koden) → **isolerat test** (ingen nyckel, inget nät) → **publicering** (push endast till `zeus/p-<slug>-<run>`, aldrig main) → **avstämning** (kvitto och preview).
- Inga omkörningar av workflowet (`run_attempt=1`), och bara en exekverare åt gången.
- Prov: secret boundary-proven, workflowproven och dispatchproven utökas.
- Storlek: medel (~300 rader YAML, mest kopierat, plus prov).

### Steg 4. Tobias del (ingen kod)
1. **Skapa en GitHub-organisation**, gratisplanen räcker, till exempel `zeus-projekt`. Den ska bara innehålla projektens repon.
2. **Skapa GitHub-appen** "Zeus byggare" under organisationen. Inställningar:
   - Behörigheter: **Administration: Read and write** (skapa repon), **Contents: Read and write** (pusha grenar) och **Metadata: Read**. Inget annat.
   - Webhook: av.
   - Installation: bara på den nya organisationen, "All repositories".
   - Claude skriver en steg-för-steg-guide i samband med PR:en för steg 1b.
3. **Lägg in appens nycklar** i GitHub-miljön `zeus-cloud` i Project-Zeus: `ZEUS_BYGGARE_APP_ID` som variabel och `ZEUS_BYGGARE_APP_KEY` (den privata nyckeln) som hemlighet. Bara namnen står här, och Claude ser aldrig värdena.
4. **Installera Vercels GitHub-app** på den nya organisationen, så att förhandsvisningar fungerar.
5. Se till att nyckeln `zeus_github_dispatch` får starta det nya flödet (Actions: write).
6. Säg ja till Polymorphics byggbeställning. Den skrivs om som en kravtext för projektets bygguppdrag: schema för DNA-grafen, renderare, kontrollerade JSON-ändringar och mätning, utan SurrealDB och utan publicering.

### Steg 5. Första riktiga bygget
- Kedjan körs en gång: uppdrag → molnet väljer det → agenten skriver koden → isolerat test → gren i `zeus-produkter` → kvitto → skyddad förhandsvisning.
- Tak: 25 kr per uppdrag och dygn och högst 500 kr totalt för projektet. Runnern räknas mot 100 kr i månaden.
- Fallerar en länk stannar kedjan med en tydlig orsak i felkön. Den rättas i en egen PR och körs inte om utan "Kör igen".
- Kvittot för hela kedjan läggs i `docs/reviews/`. Därefter visas prototypen för Tobias, och stegen för kontakt och intervjuer kan öppnas igen.

## 4. Skydd som står kvar

- **Budget:** byggbudgeten per projekt, 25 kr per uppdrag, 1 uppdrag per dygn, 100 kr per månad för runnern, det globala taket på 2 500 kr och nödstoppet.
- **Växeln och granskningen:** styrkontraktet (163), och all modelltrafik går via växeln (`exekverare.via_vaxel`). Granskningen ska godkänna exakt den commit som publiceras (`granskning.projekt`).
- **Nycklar:** genererad kod körs aldrig i ett jobb som har en nyckel. Ingen `service_role` finns i någon webbsida. Pushen är create-only till `zeus/p-*`.
- **Inget utåt:** ingen publik adress och ingen domän utan `publicera`. Ingen kontaktas.

## 5. Ordning och tid

| Steg | Vem | Ja som krävs | Ungefärlig tid |
|---|---|---|---|
| 1. Migration 185 | Claude | merge + drift | ½ dag |
| 1b. Eget repo per projekt (GitHub App i egen organisation) | Claude | merge + drift | 1 dag |
| 2. Migration 186 | Claude | merge + drift | 1 dag |
| 3. Flödet | Claude | merge | 1 dag |
| 4. Organisation, app, nycklar och beställning | Tobias | — | 20–30 min |
| 5. Första bygget | Zeus | start | 1–3 dygn (1 uppdrag per dygn) |

Totalt några dagar. Steg 1 och 2 kan granskas parallellt, men de driftsätts i ordning.

## 6. Inte med i den här planen

- Publik lansering, domän, betalning och marknadsföring.
- Fler uppdrag per dygn eller högre tak. Det beslutas efter första bygget, med mätdata.
- V5-pilotens flöde. Det står kvar orört.
