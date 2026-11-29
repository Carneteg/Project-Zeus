# RES: en fil per ny reservationsrad (Claude, 2026-11-29)

- **Ordet:** Tobias 2026-11-29: "ja, bygg delningen av RESERVATIONER.json".
- **Gren:** `claude/reservationer-per-fil`. Uppdragsraden är själv den första radfilen:
  `docs/zeus/reservationer/uppdrag/claude-reservationer-per-fil-20261129.json`.

## Orsaken

`docs/zeus/RESERVATIONER.json` har listorna `migrationer` och `uppdrag`, och varje PR lade till en rad sist i en av
dem. Två PR:er som båda lägger till en rad sist i samma lista krockar alltid, så varje merge gav konflikt i alla
öppna PR:er, och efter lösningen kördes hela CI-kedjan om (cirka en timme). K8 tog bort den andra krocken (i den
byggda sidan). Den här PR:en tar bort den första.

## Vad som ändrades

| Fil | Ändring |
|---|---|
| `docs/zeus/reservationer/` (ny) | En fil per ny rad: `uppdrag/<id>.json` och `migrationer/<nummer>.json`, med radobjektet som innehåll. Filnamnet ska vara exakt radens id respektive nummer. |
| `scripts/reservationer.py` | `ladda()` ger den sammanslagna vyn (huvudfilens rader först, sedan katalogens: migrationer i nummerordning, uppdrag i namnordning). `ladda_med_fel()` ger också källfelen: fel filnamn, filer som inte är JSON-objekt, okända filer och samma id eller nummer i båda källorna. `--prova` fäller dem. `reservationer_i_rev()` läser basens sammanslagna vy via git (`ls-tree -r` och ett enda `cat-file --batch`), så en borttagen radfil räknas som en borttagen rad och ägar- och statusreglerna gäller oförändrat. PR-provet skriver ut en `VARNING:` (inget fel) för en ny rad i huvudfilens listor. `nasta_nummer()` räknar katalogen, eftersom den får den sammanslagna vyn. |
| `docs/zeus/RESERVATIONER.json` | Bara en ny regel (efter regeln om nästa lediga nummer): nya rader skrivs som egen fil. Inga rader flyttade. |
| `sites-admin/build.mjs` | `reservationerPublic()` (bara med `--reservationer`) slår ihop `uppdrag/*.json` efter huvudfilens rader, med samma fält och sanering. Den incheckade sidan har fortfarande `OF_RESERV=null`. Saknas katalogen är vyn huvudfilen. |
| `scripts/kodhandelser.py` | Lokalt (main) läses huvudfilen plus katalogen (`las_reservationer`). Vid en sha läses huvudfilen som förut, katalogens lista (ett anrop) och bara de radfiler som inte finns på main, högst `MAX_RADFILER` = 5. Totalt högst 7 anrop i stället för 1. |
| `tests/test_reservationer.py` | Ny klass `EnFilPerRad` (sammanslagning, dubblett mellan källorna, filnamn som inte är id eller nummer, okända och trasiga filer, nästa nummer räknar katalogen, PR- och filproven på en radfils rad, varningen). Tre nya git-prov i ett tillfälligt repo: basens vy läser radfilerna, en borttagen radfil fälls som borttagen rad (och struken av fel part fälls), och en ny rad i huvudfilen ger varning men inget fel. Ett prov på dagens katalog. |
| `tests/test_kodhandelser.py`, `tests/test_reservationer_vid_deploy.py`, `tests/test_ci_databas_behovs.py` | Katalogens rader läses lokalt och vid en sha med begränsat antal anrop; radfilerna når deploybygget sanerade och efter huvudfilens rader; sökvägarna i katalogen är ett känt område som inte startar databaskedjan. |

`scripts/ci_databas_behovs.py` behövde ingen ändring: `docs/*` är redan ett känt område, och inget i `tests/db`
läser reservationsfilen.

## Rättat efter fristående granskning av #1170 (head 4fb3c877)

1. **Symlänkar (MEDEL).** `_filer_i_katalog` följer inga länkar (`os.walk(followlinks=False)`): en länkad fil, en
   länkad underkatalog och en länkad `reservationer/` är källfel. `_radfiler_i_rev` läser bara mode 100644/100755;
   länkar (120000) och undermoduler (160000, `commit`) hoppas över i basen. En radfil i basen som inte är en rad
   (trasig JSON, ogiltigt namn) gör inte längre basen oläsbar, så en sådan bas låser inte PR-provet med
   "grund klon": en PR som tar bort länken blir grön (prövat i ett tillfälligt git-repo, även med undermodul).
2. **Filnamn (LÅG).** `RADFILNAMN` i `reservationer.py` är samma mönster som `RADFIL` i `kodhandelser.py`
   (`^[A-Za-z0-9._-]{1,200}\.json$`, provet jämför dem): `a b.json` och `åtgärd.json` är källfel. Alla 164 id i
   huvudfilen matchar. `kodhandelser.py` läser inte heller länkar lokalt.
3. **Kapningen (LÅG).** `hamta_reservationer` skriver `VARNING:` när fler än `MAX_RADFILER` nya radfiler finns.
4. **`slut < 0`** prövas före utsnittet i `cat-file --batch`-läsningen.
5. **`build.mjs`.** En radfil som inte är giltig JSON, inte är ett objekt eller är en länk stoppar deploybygget med
   filens namn. `--check` läser fortfarande inte katalogen (prövat).
6. **Provet på dagens katalog** låser inte längre ett visst id: varje radfil ska finnas i vyn och inte i huvudfilen.

## Hur en part gör nu

1. Nytt uppdrag: skriv `docs/zeus/reservationer/uppdrag/<id>.json` med samma fält som en uppdragsrad.
2. Nytt migrationsnummer: `python3 scripts/reservationer.py` ger nästa lediga (katalogen räknas), skriv
   `docs/zeus/reservationer/migrationer/<nummer>.json`.
3. Ändra läget på en egen ny rad: ändra i radfilen. Befintliga rader i huvudfilen uppdateras där som förut.
4. Prova: `python3 scripts/reservationer.py --prova` och `python3 -m unittest tests.test_reservationer`.

Två PR:er med var sin ny radfil rör olika filer och krockar inte. Krock kan fortfarande ske när två PR:er ändrar
samma befintliga rad i huvudfilen, vilket är sällsynt.

## Avvikelse från designen

- **`sites-admin/vercel.json` `ignoreCommand` är oförändrad.** `cloud/test_vercel_forhandsvisning.py` låser hela
  strängen, och `cloud/` står på C-listan. Att ändra bara `vercel.json` hade gjort `cloud`-proven i CI röda. Följden
  tills uppföljningen är gjord: en PR som bara lägger till en radfil bygger inte om förhandsvisningen av
  Kommandobryggan, så Roadmap-fliken visar den nya raden först vid nästa bygge (nästa ändring i `sites-admin/`,
  `contracts/` eller huvudfilen). Inget annat påverkas.
- **Kodhändelserna läser bara grenens nya radfiler**, inte ändrade radfiler som redan finns på main. Grenens egen rad
  är en ny fil, och main:s rad går ändå före (`med_grenens_rad`), så det ändrar inget i praktiken.

## Uppföljning (C-listan, egna PR:er)

1. `sites-admin/vercel.json` och `cloud/test_vercel_forhandsvisning.py` tillsammans: lägg till
   `../docs/zeus/reservationer` efter `../docs/zeus/RESERVATIONER.json` i `ignoreCommand`. Kräver ägarens undantag
   för `cloud/` (som i K8) eller att Codex gör det.
2. `AGENTS.md` och PR-mallen (`.github/pull_request_template.md`) bör säga att nya rader skrivs som egen fil.
   Regeln står redan i huvudfilens `regler`, som varje pass läser först.

## Bevis

- `python3 scripts/reservationer.py` ger 374; `--prova` godkänd.
- `tests.test_reservationer` (1 överhoppat: PR-provet utan `GITHUB_HEAD_REF`) tillsammans med
  `tests.test_kodhandelser tests.test_ci_databas_behovs tests.test_reservationer_vid_deploy tests.test_vercel_ignore`:
  161 OK efter rättningen (158 före).
- `tests.test_migration_3*`: 491 prov, bara den kända `test_migration_363.test_vaxeln_och_molnet_rors_inte` röd.
- `node sites-admin/build.mjs --check` grön. Klientproven i `kontrakt.yml` (64 `node sites-admin/...` plus
  Jev, nyckelkontrollen, Växeln, uppdragsformatet och portföljvyn) gröna.
- Hela `python3 -m unittest discover -s tests`: 2628 prov, bara de fyra kända röda (tre `test_nightly_isolation`
  utan docker och `test_migration_363`). `python3 -m unittest discover -s cloud`: 1060 OK.
- Ingen migration, ingen skrivning i databasen, inget i C-listan ändrat.
