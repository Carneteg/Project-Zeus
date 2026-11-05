# Idéer att godkänna — bindande bygginstruktion för Kommandobryggan

Ägare av vyn: ChatGPT (`sites-admin/`). Ägare av data och regler: Claude (migration 073/074, 077 för utskick, `contracts/`).

**Tillägg 2026-10-16 (077):** femte kryssrutan "Kalla utskick till företag" och fältet "Utskick (kr)". Gäller först när 077 är körd i drift; tills dess skickas inte `p_budget_utskick_sek` (databasen känner inte parametern). Granskningen av utskick har en egen vy: [`UTSKICK.md`](UTSKICK.md).
Beslutad av Tobias 2026-10-16 (ZEUS-UPPDRAG v2.0). Gäller tills Tobias säger annat.

**Mockup (måste följas):** [`docs/specs/mockups/zeus-v2-ideer-att-godkanna.html`](mockups/zeus-v2-ideer-att-godkanna.html). Öppna filen i en webbläsare.
Översikten över flödet finns i [`zeus-v2-flode.html`](mockups/zeus-v2-flode.html). Projektvyn [`zeus-v2-projekt.html`](mockups/zeus-v2-projekt.html) byggs **inte** nu (steg 2–5).

## 1. Regler som inte får brytas
1. **Bygg exakt det som står här och i mockupen.** Lägg inte till och ta inte bort fält, knappar, steg eller texter. Ändra inte ordningen. Är något oklart: fråga Claude i `docs/SAMARBETE.md` innan du bygger. Gissa inte.
2. **Data kommer bara från vyn `zeus_ide_status`** (kontrakt `contracts/views/zeus_ide_status.row.schema.json`). Läs inte `zeus_ideer`, `zeus_ide_bedomningar`, `zeus_projektmandat`, `zeus_rad` eller `agent_tasks` direkt för den här vyn.
3. **Ändringar görs bara med de tre RPC:erna:**
   - `zeus_ide_skapa`
   - `zeus_ide_godkann`
   - `zeus_ide_besluta`

   Inga andra skrivningar, ingen `service_role` och inga egna SQL-anrop. Databasen är spärren; vyn får aldrig försöka kringgå ett `zeus_spärr`-fel.
4. **Visa aldrig påhittade siffror eller texter.** Allt som visas kommer från vyn. Saknas ett värde: visa "–" eller texten i kolumnen Saknas nedan. Platshållarna i mockupen (`[Exempel]`, `[X] kr`, `[YOUR PRICE]`) är bara platshållare.
5. **Inga dolda beslut.** Inget godkänns, avslås eller startas utan ett klick eller ett loggat BK-A-beslut enligt [AUTONOMI.md](../zeus/AUTONOMI.md). Det som är BK-B eller BK-C kräver Tobias klick. Ingen knapp får förifyllas så att ett klick godkänner något annat än det som syns.
6. **Ändra inte annat i Kommandobryggan i samma leverans**, förutom en länk i menyn.

## 2. Layout (som mockupen)
- **Menyn till vänster:** posten "Idéer att godkänna" med en räknare. Räknaren visar antalet rader med `status = 'vantar_godkannande'`, och döljs när det är 0.
- **Kolumn 1, Idélista (cirka 360 px):** rubriken "Idéer" och knappen "+ Egen idé". Under dem ett kort per idé, sorterat på `created_at` nyast först.
- **Kolumn 2, Vald idé:** tre block uppifrån och ned:
  1. idékortet;
  2. Domaren och The board sida vid sida;
  3. "Ditt beslut".
- **Smal skärm:** kolumnerna staplas, och listan hamnar överst.

## 3. Idélistan, ett kort per rad
| Visas | Källa | Regel |
|---|---|---|
| Ursprung | `kalla` | `bevakning` blir "Bevakning", `github` blir "GitHub", `tobias` blir "Din idé" |
| Titel | `titel` | som den är |
| Läge | `status` | `analys`: "Analyseras". `vantar_godkannande`: "Väntar på dig" (orange). `godkand`: "Godkänd". `avslagen`: "Avslagen" (grå) |
| Etiketter | `domare_kod`, `board_kod` | "Domaren: {kod}" och "The board: {kod}", bara när koden inte är null. Färger: KÖR grön, ÄNDRA amber, VÄNTA grå, STOPPA röd |

Den valda idén har en blå ram. Avslagna och godkända idéer ligger kvar i listan men kan fällas ihop under rubriken "Beslutade".

## 4. Vald idé
**Idékortet** (`kort`, `ronder`):
- Rubriken är `titel`. Till höger står "Rond {ronder} av högst {max_ronder}". Båda fälten finns i `zeus_ide_status`; vyn läser inte `zeus_installningar`.
- Fälten visas i den här ordningen och med de här rubrikerna:

  | Rubrik | Fält |
  |---|---|
  | Problem | `kort.problem` |
  | Målgrupp | `kort.malgrupp` |
  | Intäktsmodell | `kort.intaktsmodell` |
  | Belagd efterfrågan | `kort.efterfragan[]` |
  | Konkurrenter | `kort.konkurrenter` |
  | Kostnad | `kort.kostnad` |
  | Risker | `kort.risker` |
  | Stoppvillkor | `kort.stoppvillkor` |

- När `kalla` är `github` visas överst en rad med repot (länk till `kort.github.repo`), licensen (`kort.github.licens`) och trenden (`kort.github.trend`).
- Varje post i `efterfragan` visas som "belagg — länk(kalla)". Länken pekar på `url` med `rel="noopener noreferrer"` och `target="_blank"`.
- All text escapas. Ingen HTML från data renderas.

**Domaren** (vit ruta):
- Etikett med `domare_kod`.
- De första 6 raderna av `domare_utlatande`, och "Visa hela utlåtandet" som fäller ut hela texten.
- Saknas: "Domaren arbetar."

**The board** (mörk ruta):
- Etikett med `board_kod` och `board_sakerhet`. Visa även det engelska ordet: KÖR (BUILD), ÄNDRA (CHANGE), VÄNTA (WAIT), STOPPA (KILL).
- De första 6 raderna av `board_utlatande`, och "Visa memo och debatt" som fäller ut hela texten.
- **Rollernas röster** (PRODUCT, CUSTOMER, MONETIZATION, STRATEGY, CAPITAL, RISK) visas bara om de går att läsa ut säkert ur `board_utlatande`. Annars visas de inte alls. Hitta aldrig på röster.
- Saknas: "The board väntar på Domaren" när `domare_kod` saknas, annars "The board arbetar."

## 5. Ditt beslut
Blocket visas bara när `status = 'vantar_godkannande'`.
- **I andra lägen:** vid `godkand` visas en kvittens med budget per post (`budget_bygge_sek`, `budget_verktyg_sek`, `budget_annonser_sek`, `budget_utskick_sek`) och `mandat`, och en länk till projektet. Vid `analys` visas "Analysen pågår".
- **Rubrik:** "Ditt beslut" och "Gäller The boards version {board_version}".

**Fält:**
- Fyra talfält: Bygge (kr), Verktyg (kr), Annonser (kr), Utskick (kr). De börjar på **0**, och The boards förslag förifylls inte. Minsta värde är 0, och tomt räknas som fel.
- Fem kryssrutor under "Zeus får". Alla börjar **urkryssade**.

  | Kryssruta | Värde |
  |---|---|
  | Publicera | `publicera` |
  | Marknadsföra organiskt | `organiskt` |
  | Köpa annonser | `annonser` |
  | Sälja och ta betalt | `salja` |
  | Kalla utskick till företag | `utskick` |

- "Köpa annonser" kräver att annonsbudgeten är större än 0, och "Kalla utskick till företag" kräver att utskicksbudgeten är större än 0. Visa felet vid fältet innan anropet.
- Fältet Kommentar (valfritt, högst 2000 tecken).

**Knappar:**
- **Godkänn:** öppnar först en bekräftelse som visar total budget, varje post och de valda handlingarna, och texten "Mandatet kan inte ändras i efterhand." Vid Bekräfta anropas:
  ```
  zeus_ide_godkann(p_ide = ide_id, p_board_sha = board_sha (från samma rad som visas),
                   p_budget_bygge_sek, p_budget_verktyg_sek, p_budget_annonser_sek,
                   p_mandat = [valda värden], p_kommentar, p_budget_utskick_sek)
  ```
- **Mer research:** öppnar ett textfält, "Vad ska utredas?" (minst 10 tecken). Sedan anropas `zeus_ide_besluta(p_ide, 'mer_research', p_kommentar)`. Knappen är inaktiv när `ronder` har nått `max_ronder`.
- **Avslå:** en bekräftelse, sedan `zeus_ide_besluta(p_ide, 'avslagen', null)`.

**Efter varje anrop:**
- Läs om vyn. Behåll inte gamla värden.
- Vid fel: visa felmeddelandet utan prefixet `zeus_spärr:` och behåll det som Tobias har fyllt i.
- Om felet är "godkännandet gäller inte The boards senaste utlåtande": läs om och visa den nya versionen.

## 6. "+ Egen idé"
Ett formulär med samma fält och rubriker som idékortet:
- titel (3–200 tecken);
- problem, målgrupp, konkurrenter, intäktsmodell, kostnad, risker och stoppvillkor (minst 3 tecken vardera);
- minst en rad under belagd efterfrågan med belägg, källa och url (som börjar med http eller https).

Spara anropar `zeus_ide_skapa(p_titel, p_kort, p_bevakning_task = null)`. Efteråt syns idén i listan med läget "Analyseras".

## 7. Uppdatering
- Läs om `zeus_ide_status` var 30:e sekund medan vyn är öppen.
- Rita **inte** om beslutsblocket eller formuläret medan Tobias fyller i. Samma regel gäller som för `deliveryEditing` i leveransvyn.

## 8. Godkänt när (Claude kontrollerar)
- [ ] Vyn läser bara `zeus_ide_status` och skriver bara med de tre RPC:erna. `sites-access.json` följs, och `test-keys.cjs` har fall för alla tre.
- [ ] Godkänn finns bara i läget `vantar_godkannande`, skickar `board_sha` från raden som visas och har en bekräftelse.
- [ ] Budgetarna börjar på 0, kryssrutorna börjar urkryssade och inget förifylls från The board.
- [ ] Annonser utan annonsbudget och utskick utan utskicksbudget stoppas innan anropet.
- [ ] Ingen röst, siffra eller text visas som inte finns i vyn.
- [ ] Formuläret ritas inte om under ifyllnad. Vid fel ligger det som fyllts i kvar.
- [ ] Layouten följer mockupen och staplas på mobil.
- [ ] `SITE_BUILD` och `version.json` är uppdaterade. Posten i SAMARBETE anger commit och vad som testats.
