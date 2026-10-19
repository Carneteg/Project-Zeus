# Tre arbetssätt från DS Factory-videon (101)

Tobias godkände 2026-10-17 att tre arbetssätt från ChatGPT:s analys av en
video om DS Factory tas in i Zeus befintliga arkitektur. Det är observationer
från bild och skärmtext. Ingen kod från DS Factory finns i Zeus (repo och licens
var inte tillgängliga), och videons kostnad och tid gäller inte Zeus. Det finns
fortfarande en exekverare, en kö och samma budgetreservation i databasen.

## 1. Återupptagning per verifierat steg

- `zeus_stegkontroller` (migration 101) sparar ett steg som har verifierats:
  - `agent`: agentens arbete, committat lokalt;
  - `tester`: gröna tester för en commit;
  - `visuell`: den visuella granskningen av en commit.
- Varje steg är bundet till uppdraget, workerns git-commit (kodversionen) och
  en hash av stegets indata. Allt som inte stämmer körs om.
- Databasen lämnar bara ut ett steg när alla dessa villkor gäller:
  - uppdraget är claimat av en exekverare;
  - nödstoppet är av;
  - mandatet är giltigt, det vill säga ett giltigt bygggodkännande eller ett
    aktivt projekt med mandat.
- Workern kontrollerar avbrott (nödstopp, lås, ägaren) före push och publicering.
- Commits dateras som sin förälder, så samma innehåll ger samma sha vid en
  omstart.
- Externa sidoeffekter görs en gång, även efter en omstart:
  - **Push:** nyckel per commit, eller per uppdrag för ett projekt (`zeus_sidoeffekter`, 042).
  - **Betallänk:** en per uppdrag, även om agenten körs om med andra argument.
  - **Publicering:** databasen prövar mandat och granskning igen. Ett Vercel-projekt
    som redan finns för samma mapp och repo tas över i stället för att skapas igen.
  - **Kvitto:** samma uppdrag och commit ger samma kvitto, utan ny rättning
    eller eskalering.
  - **Granskning:** en sparad granskning av samma commit köps inte igen.
- Bevis: `tests/test_aterupptagning.py` (riktiga git-repon) och
  `zeus_selftest_stegkontroller` (102).

## 2. Modellbyte efter misslyckade försök

- Workern skickar `underkannanden` till växeln. Värdet räknas av
  `zeus_uppdrag_underkannanden`:
  - för ett bygge: rättningskedjans längd;
  - för ett projekt: antalet underkända granskningar i rad.
- Växeln börjar ett steg längre ned i klassens lista per underkännande. Vid
  ägarens tröskel `kaskad.underkannanden_fore_topp` (1–5) går den till
  toppmodellerna.
- Klassens egna modeller tar anropet om ingen toppmodell kan användas, till
  exempel när den inte är tillåten i arbetsytan, saknar nyckel eller pris,
  inte svarar, eller när budgeten inte räcker för den.
- Budgetspärren för klassens egna modeller är slutgiltig. Den går till ägaren
  som `budget_slut`.
- Granskaren trappas aldrig upp. Kravet på annan leverantör gäller som förut.
- Antalet försök har tak (`bygge.max_rattningar`, `projekt.max_underkanda`), och
  testkraven sänks aldrig.

## 3. Visuell granskning

`visuell.py` körs efter röktestet och före granskningen. Den använder samma
lokala server och samma Chromium, och blockerar alla anrop utåt. Varje sida
laddas på desktop (1280x800) och mobil (390x844, pekskärm).

**Fel, som stoppar publiceringen:**
- viewport saknas för mobilen;
- en sida är bredare än skärmen;
- en bild laddas inte;
- köpknappen till Stripe syns inte i en vy;
- en sida är tom;
- startsidan är tom utan JavaScript (laddningsläget);
- mallrester syns (tomt läge);
- det finns ett lösenordsfält (rolläget: inloggade roller ingår inte i ett projekts mandat).

**Varningar:**
- ingen synlig rubrik;
- små tryckytor eller liten text på mobilen;
- en laddningsindikator syns kvar;
- platshållartext;
- fält som samlar in persondata;
- 404.html saknas eller länkar inte hem (felläget).

**Skärmbilder:** de fem första sidorna i båda vyerna sparas i
`zeus-granskningar/<slug>/<commit12>/`, utanför arbetskopian. Resultatet, med
filnamn, sha256 och storlek, sparas som steget `visuell`. Ägaren ser det i
vyn `zeus_visuell_status`.

**Granskaren:** får resultatet och varningarna som data i det anrop via växeln
som redan görs. Det kostar inget extra modellanrop. Det är de deterministiska
kontrollerna som stoppar publiceringen.

Bevis: `tests/test_visuell.py` kör en fungerande sajt och fyra avsiktligt
trasiga sajter i Chromium.
