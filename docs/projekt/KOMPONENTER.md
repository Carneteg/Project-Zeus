# Komponentbevakning för aktiva projekt (097)

En utökning av GitHub-bevakningen (075), skild från flödet för nya affärsidéer. Den gäller bara kundprojekten i zeus-produkter, aldrig Zeus egen kod.

## Hur det går till

1. **En gång i veckan** (pg_cron onsdag 12:15 UTC, `zeus_projekt_komponent_dispatch`) får varje aktivt projekt med mandatet `publicera` och en påbörjad sajt ett komponentuppdrag i den vanliga kön.
   - Uppdraget kör den ensamma exekveraren.
   - Budgeten är högst `komponent.uppdrag_budget_sek` (10 kr) och räknas mot projektets byggbudget.
   - Det skapas högst `komponent.per_vecka` (1) uppdrag per vecka, och inget skapas medan projektet har ett annat öppet uppdrag.
2. **Agenten** läser projektets läge och sajt, söker via GitHubs REST-API med `fetch_url` och föreslår högst tre små komponenter med `projekt_komponent_foreslag`. Varje förslag har en bedömning av:
   - funktion och behov;
   - kompatibilitet och licens;
   - underhåll och säkerhet;
   - kostnad och överlapp.
3. **Databasen** (`zeus_komponent_foreslag`):
   - stoppar dubbletter inom 90 dagar och kandidater som ägaren avvisat;
   - blockerar licenser som inte finns i `komponent.licenser`, vilket räknas som osäker licens;
   - blockerar komponenter som är större än `komponent.max_kb`.
4. **Integration sker bara med ägarens komponentmandat** (`zeus_projekt_komponenter(projekt, true)`) och mandatet `publicera`. Utan det sparas blockeraren "saknat mandat", och ingenting hämtas.
5. **Workern hämtar** (`projekt_komponent_hamta`, `komponent.py`):
   - de angivna filerna vid kandidatens låsta commit, till `<slug>/vendor/<namn>-<commit7>/`, tillsammans med licensfilen och `KALLA.md`;
   - licensen från GitHubs API vid samma commit; stämmer den inte med kandidaten blockeras den;
   - OpenSSF Scorecard som underlag, inte som bevis.

   Bara vissa filtyper tillåts, och storleken har ett tak. Inget hämtat körs i workern.
6. **Agenten länkar in komponenten.** Därefter gäller projektets vanliga grindar i en isolerad arbetskopia utan hemligheter:
   - kontroll av nycklar och storlek;
   - besöksräknaren;
   - röktest i Chromium med alla anrop utåt avbrutna;
   - axe-core;
   - oberoende granskning;
   - push.
7. **Utfallet** (`zeus_komponent_resultat`): kandidaten blir antingen integrerad med commit och testresultat, eller blockerad med orsaken.

## Spårbarhet och rollback

`zeus_komponent_status` visar för ägaren:
- källa, commit och licens, både enligt kandidaten och enligt GitHub;
- Scorecard och bedömning;
- status, blockerare, testresultat och integrationens commit.

**Rollback:** `git revert <integrerad_commit>` i zeus-produkter. Ägaren avvisar kandidaten med `zeus_komponent_avvisa`, så att den inte föreslås igen.

## Ägarens beslut

- Komponentmandat per projekt: ja eller nej. Beslutet sparas som historik.
- Avvisa en kandidat.
- Inställningarna `komponent.*`.

## Kostnad och frekvens

- **Modellbudget:** högst 10 kr per projekt och vecka, via Växeln och inom projektets byggbudget.
- **GitHub:** utan nyckel; gränsen är 60 anrop i timmen per dator och 10 sökningar i minuten.
- **Scorecard:** utan nyckel.

Inga nya konton eller kostnader.

## Referenser

- **octokit/octokit.js** (`bc34dea`, MIT): används inte. Python-workern når GitHubs REST-API direkt.
- **ossf/scorecard** (`0fa61d1`, Apache-2.0): bara dess publika API, `api.scorecard.dev`.
