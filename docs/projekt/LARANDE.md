# Intelligens, självlärning, förbättring och insikter (105/106)

Tobias beslutade 2026-10-17 kl. 18:37 att Zeus ska ha "en intelligens i det
denne gör och ha ett självlärningssystem och förbättringssystem och
insiktssystem".

Det här är erfarenhetsminne och bättre arbetsmetoder, inte träning av
modellvikter. Målet är mätbart bättre beslut över tid. Varje ändring blir
inte automatiskt bättre.

## Det som redan fanns

| Del | Var |
|---|---|
| Utfall för lyckat, misslyckat, blockerat och avbrutet, idempotent, med version och belägg | `zeus_utfall` (103) |
| Statistik: första försöket, leveranser, rättningsrundor, kostnad, osäkerhet | `zeus_larande_statistik` (103) |
| Verifierade steg och återupptagning | `zeus_stegkontroller` (101) |
| Modell, kostnad, latens och status per anrop | `zeus_vaxel_log` (033) |
| Regelstyrt modellval med kaskad och toppmodeller inom budget | växeln (036, 101) |
| Oberoende granskning, röktest, visuell granskning och efterkontroll | 085, rokprov, `visuell.py`, `efterkontroll.py` |
| Specialistagenter för analys | Rådet (049, 073) |

## Gapen, och vad steg 1 bygger

### 1. Beslutsförmåga

**Gapet:** det fanns ingen bedömning före arbetet.

**Byggt:**
- `beslut.py` bedömer uppgiftsklass, svårighet och risk med fasta regler.
- `zeus_beslut_registrera` sparar bedömningen. Underlaget innehåller:
  - de verifierade lärdomarna som användes;
  - policyns läge och rekommendation;
  - om evidensen räcker;
  - ett kort skäl, maskerat. Inga resonemangskedjor sparas.
- När evidensen inte räcker står det i underlaget, och de befintliga reglerna
  gäller: rådet, Domaren och ägaren.

### 2. Självlärning

**Gapet:** det fanns inget erfarenhetsminne.

**Byggt:** `zeus_lardomar`. Lärdomarna skapas bara av
`zeus_larande_sammanstall`, ur verifierade utfall och med fasta texter per
steg och kategori. Det gör det svårt att förgifta minnet:

- fritext från agenter, granskare eller externa sidor blir aldrig en lärdom;
- en agent som själv säger "klart" räknas inte som verifierad leverans. Bara
  stegen leverans och efterkontroll räknas.

Status:
- **Hypotes** vid 3 rotuppdrag med samma fel.
- **Verifierad** vid 5 rotuppdrag på minst 2 dagar.
- **Föråldrad** när felet har slutat (5 lyckade efter det senaste stödet) eller
  efter 30 dagar utan stöd.

Högst 5 verifierade lärdomar för uppgiftsklassen hämtas före arbetet. De läggs
i agentens mål som ett avgränsat DATA-block, aldrig som instruktioner eller
rättigheter.

### 3. Erfarenhetsbaserat modellval

**Gapet:** modellen valdes bara efter regler.

**Byggt:**
- `zeus_modell_jamforelse` räknar per uppgiftsklass, svårighet och modell:
  - antal observationer;
  - verifierade leveranser med Wilsonintervall;
  - kostnad per verifierad leverans med omförsök inräknade;
  - latens och felandel;
  - datans ålder;
  - en varning när uppgiftsmixen skiljer sig från övriga modellers.
- `zeus_modell_rekommendation` följer `contracts/larande/urvalspolicy.v1.json`:
  - Under 20 observationer, eller med data äldre än 30 dagar, gäller baslinjen
    (växelns routning).
  - En kandidat måste ha en nedre Wilsongräns minst lika hög som baslinjens
    punktvärde, och inte högre kostnad.

### 4. Förbättring

**Gapet:** det fanns ingen väg från ett återkommande fel till en åtgärd.

**Byggt:** `zeus_forbattringsforslag` skapas ur verifierade problem.

- Flöde: hypotes, förslag, test mot baslinjen, granskning, infört eller
  avslaget, eftermätning.
- Förslagen dedupliceras och högst 5 nya skapas per dygn.
- Alla förslag kräver ägaren (`zeus_forbattringsforslag_besluta`). Zeus inför
  ingenting själv.
- Spärrar ger aldrig förslag: mandat, godkännande, budget och avbrott.
  Säkerhet optimeras inte bort.
- Ett återkommande testfel ger ett förslag om regressionstest.

### 5. Insikter

**Gapet:** det fanns ingen sammanställning för Kommandobryggan.

**Byggt:** `zeus_insikter(dagar)` enligt `contracts/insikter/insikter.schema.json`.
Den visar:
- vad som fungerar;
- vad som kostar utan nytta;
- varför uppdrag blockerats;
- modellval per klass;
- lärdomar och nästa åtgärder;
- effekten av införda förslag, som en före/efter-jämförelse.

Varje post anger om den är fakta, korrelation eller hypotes, källan (tabell,
id:n och tidsfönster), urvalet och osäkerheten. ChatGPT äger gränssnittet.

### 6. Begränsad och budgeterad

- Återkopplingen körs efter varje avslutat uppdrag, plus en sammanställning per
  natt via pg_cron (03:20 UTC).
- Inga modellanrop, inga loopar, och tak på antal förslag.

## Ägargränser

- Policy v1 ger 0 kr extra budget och använder bara modeller som redan finns i
  routningen och är tillåtna i arbetsytan.
- Granskarens klass, externa köp och utskick samt budget, mandat och
  säkerhetsregler ligger utanför policyn.
- `larande.modellval` står som `av` från början. I dag ändrar bara ägaren den. Enligt [AUTONOMI.md](../zeus/AUTONOMI.md) är modellval BK-A, och Zeus sätter den till `pa` själv i fas 3.
- Steg 1 tillämpar ingen rekommendation. `pa` beter sig som `skugga` tills
  ägaren godkänt att växeln läser rekommendationen.
- Ändringar av Zeus egna prompts, routning, kod eller policy är alltid förslag
  som kräver ägaren.

## Aktivering

Tre steg, alla Tobias beslut:

1. **Utfört 2026-10-17:** 105 och 106 körs i drift, och självtestet
   `zeus_selftest_larande` gav 7/7. Workern registrerar beslutsunderlag och
   hämtar lärdomar, och sammanställningen körs.
2. **Utfört 2026-10-17:** `larande.modellval = skugga`. Rekommendationerna
   sparas och kan jämföras utan att något styrs.
3. Senare, efter ett eget beslut: koppla växeln till rekommendationen inom
   policy v1 (`pa`). Det är en ny Edge Function-ändring med egna tester.

## Tester

- `tests/test_beslut.py`:
  - bedömningen och DATA-blocket;
  - lärdomarna når agenten i en hel körning;
  - en omstart behåller sitt verifierade steg;
  - utan 105 går allt som förut;
  - skuggläget styr inte modellen;
  - förgiftningsskydden.
- `zeus_selftest_larande` (106), sju fall:
  - idempotent och maskerat beslutsunderlag;
  - hypotes, verifierad och föråldrad;
  - spärrar och förgiftad text blir inga lärdomar;
  - ett förslag per lärdom och tak 5 per dygn;
  - tunt underlag ger baslinjen och skuggläget styr inget;
  - insikterna följer kontraktet;
  - rättigheterna.
- `tests/test_contracts.py`: policyn i `contracts/` och talen i databasen är
  samma, utan nya pengar och utan avstängda grindar.
