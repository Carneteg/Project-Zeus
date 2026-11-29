# K8: uppdragsraderna ur den incheckade sidan (Claude, 2026-11-29)

- **Ordet:** Tobias 2026-11-29: "K8, du kan ta den då Cursor är limiterad till nästa vecka." Engångsundantag
  i `sites-admin/`, som annars är Cursors område. Reserv kvar hos Cursor.
- **Gren och PR:** `claude/k8-reservationer-vid-deploy`. Uppdragsrad i `docs/zeus/RESERVATIONER.json`:
  `k8-reservationer-ur-byggd-sida-20261129`.

## Orsaken, belagd

`sites-admin/build.mjs` bäddade in hela `docs/zeus/RESERVATIONER.json` i den incheckade
`sites-admin/v3/index.html` som en enda rad på 105 829 tecken (108 006 byte). Varje part som tar ett uppdrag skriver i
reservationsfilen, så varannan PR krockade **två** gånger: en gång i källan, där konflikten går att lösa rad
för rad, och en gång i den genererade sidan, där den bara går att bygga om. Konflikten slog till fyra gånger
på ett dygn 28/11 (#1147, #1148, #1156 och Cursors rematch-rader i den här katalogen).

## Vad som ändrades

| Fil | Ändring |
|---|---|
| `sites-admin/build.mjs` | `@reservationer()` blir `null` som standard. Nya flaggan `--reservationer` bäddar in raderna; `--check` bygger alltid utan dem och är därför oberoende av reservationsfilen. `--check --reservationer` avslutas med 2. |
| `sites-admin/vercel.json` | `buildCommand: node build.mjs --reservationer --ut dist`, `outputDirectory: "dist"`. `ignoreCommand` bygger nu också om när bara `../docs/zeus/RESERVATIONER.json` ändrats, eftersom filen ligger utanför `sites-admin/`. |
| `sites-admin/v3/index.html` | Byggd om: raden är `const OF_RESERV=null;`. |
| `tests/test_reservationer_vid_deploy.py` | Nytt. Håller tre saker: den incheckade sidan bär inget uppdrags-id, `--check` är oberoende av reservationsfilen, och deploybygget är både komplett och sanerat. |

Sidan behövde ingen ändring: `62-omradesflikar.js` läser redan `Array.isArray(OF_RESERV?.uppdrag) ? … : []`,
så Roadmap-fliken visar tom lista när datan saknas (lokalt och i proven) och raderna i drift.

Deployen skrivs i en egen katalog (`--ut dist`, ignorerad i `sites-admin/.gitignore` — inte i repots, eftersom en ändring av en okänd rotfil kör hela databaskedjan i CI enligt regel 5 i `scripts/ci_databas_behovs.py`, medan `sites-admin/` är ett känt område). Med `outputDirectory: "."` hade Vercel
kopierat hela mappen, och då hade `vercel.json` och `README.md` börjat publiceras — den nollkonfigurerade
statiska deployen hoppade över dem. `dist` har exakt den filyta som serverades före K8: 216 filer mot 218 i
`sites-admin/`, och skillnaden är just de två. Saneringen går nu också ned i listor och objekt, eftersom
`kedjesteg` är det enda fält som `scripts/reservationer.py` inte typkräver som sträng.

Saneringen är oförändrad och prövas nu även i deploybygget: skyddade sökvägar ur importfilerna blir `[fil]`
och nyckelformer blir `[env]`.

## Bevis

- `node sites-admin/build.mjs --check` grön efter att en ny uppdragsrad lagts till i reservationsfilen –
  det är hela poängen med K8.
- Klientproven i `kontrakt.yml` (62 kommandon) gröna, `node --test sites-admin/test-kontrollkvitto.cjs` 10/10.
- `tests.test_reservationer_vid_deploy` 17/17, `tests.test_vercel_ignore` 10/10,
  `tests.test_vaxel_publicera` 63/63, `tests.test_reservationer` 65 OK, `cloud` 1060 OK.
- Förhandsvisningen i Vercel (`claude/*` har förhandsvisning kvar för Kommandobryggan). Deployen av
  `--ut dist` är `dpl_F2KGpKyxqM9TjUcW5L3RjBWM9zHw`, READY: byggloggen visar att `ignoreCommand` byggde
  om, `dist/v3/index.html byggd (1654742 tecken)` mot 1 548 057 incheckat, hela bygget 303 ms. Den
  hämtade sidan gav 200 med uppdragsraderna och noll nyckelformer, och `/vercel.json` och `/README.md`
  ger 404 som före K8 medan allt annat som serverades ger 200.
- `--ut` tar bara `dist`. Raden efter namnkontrollen är `rmSync` med `force`, och med vilket ettledat
  namn som helst raderade `--ut src` hela `sites-admin/src/` utan varning (granskningens N1).
- `tests.test_vaxel_publicera` täcker nu också de två vägarna efter en lyckad 201 som kunde skriva över
  kvittot: ett undantag som inte är OSError, och ett ensamt surrogat i svaret.

## Två noteringar ur fjärde granskningsrundan av #1162, tagna här

1. `sammanfatta()` skrev till `GITHUB_STEP_SUMMARY` utan skydd. Ett skrivfel efter en lyckad publicering
   fångades av det breda `except` i `publicera()`, som då skrev ett nytt kvitto med `utfall: okant` över det
   kvitto som redan beskrev driften. Nu kan skrivningen inte fälla steget.
2. Kvittovaktens meddelande bar `kontroller.fel`, och felen bär värden ur svaret. Ny `tryggt()` tar bort
   kontrolltecken, bryter `::` (annars kan ett svar skriva en workflow-kommandorad i loggen) och skriver av
   `|` så att tabellen håller. Den används på alla värden ur svaret i sammanfattningen och i stoppmeddelandet.

## Till Cursor

Ändra bara källfilerna under `v3/src` och bygg om med `node sites-admin/build.mjs` (utan flagga). Kör
**aldrig** `--reservationer` före en commit: då hamnar uppdragsraderna i sidan igen, och `--check` faller.
