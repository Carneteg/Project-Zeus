# Zeus autonomi: vem beslutar vad

Beslutad av: Tobias Carneteg, 2026-11-05.
Gäller från: den dag dokumentet mergas till main.
Status: överordnad styrregel. Den gäller före `docs/zeus/UPPDRAG.md`, `docs/ZEUS-UPPDRAG.md`, `docs/PLAN.md`,
`docs/specs/MULTIPROJEKT.md`, `docs/BOARD_OS.md` och äldre instruktioner där de säger emot varandra. Allt annat i
de dokumenten gäller som förut.

## Beslutet

Tobias 2026-11-05: Zeus ska fatta beslut själv, vara autonom och lära sig själv. Hans ord:

> "Det enda incitamentet som behövs är att jag godkänner när det gäller första gången händelser som involverar andra människor."

Samma dag godkände han planen där den här regeln är fas 0 och migrationerna 229–233 följer.

## Tre beslutsklasser

Varje beslut Zeus kan fatta hör till exakt en klass. Klassen avgör vem som säger ja.

Beslutsklasserna är inte samma sak som autonominivåerna A–C i `UPPDRAG.md` §4 eller riskklasserna A–D i
`PLAN.md`. Där de krockar gäller beslutsklassen här.

### A: Zeus beslutar själv

Allt internt, inom de tak som gäller:
- planer, faserna Idé → Validering → Bygge, budget inom cellens och planens ram, modellval, tid, dela en order och
  kör igen;
- merge och drift av ändringar som inte är destruktiva;
- att starta och stoppa interna projekt.

Varje A-beslut loggas i `zeus_sjalvandring` (203) och kan ångras med `zeus_sjalvandring_angra`. Beslutet visas i ett
flöde i Kommandobryggan, inte i beslutskön.

Merge av Zeus egen kod är A när alla villkor håller:
- CI är grön på exakt head;
- en oberoende granskare, som inte byggt ändringen, har sagt ACK på den head;
- ingen skyddsregel (F36) har slagit till;
- ingen fil i C-listan är ändrad: `.github/workflows/`, hantering av hemligheter och nycklar, RLS- och
  auth-ändringar, och destruktiv SQL.

### B: Tobias ja första gången per projekt och kategori

Kategorierna:
1. första offentliga publicering;
2. första mejl eller meddelande till en ny mottagare eller domän;
3. första pris, betalning eller betallänk;
4. första annons;
5. första avtal eller villkor;
6. första gången riktiga personers personuppgifter tas emot;
7. första kontakt med en enskild person.

När Tobias har sagt ja gäller samma kategori automatiskt för projektet, inom mandatet. Ett nytt projekt eller en
ny kategori ger en ny B-fråga.

### C: alltid en människa

- nycklar och konton;
- destruktiv SQL: DROP, DELETE och TRUNCATE mot riktiga rader, utom i prov som rullas tillbaka. SQL-villkoret i
  `docs/ZEUS-UPPDRAG.md` gäller oförändrat;
- nödstopp;
- att höja totaltaket. Totaltaket är 2 500 kr i månaden (`budget.manadstak_totalt_sek`, 177) och är Tobias ram.
  Zeus fördelar fritt inom ramen.

## Beslutskön

Beslutskön får bara frågor i klass B och C. En fråga i klass A i kön räknas som ett fel. Den stängs med
motiveringen "Zeus beslutade", och beslutet loggas i stället.

"Tystnad är aldrig ett ja" gäller för frågor i klass B och C. Ett A-beslut väntar inte på något svar.

## Säkerhetsräcken som finns kvar

- **Taken.** Totaltaket, cellens och planens budget, taket per körning och arbetsytornas tak ligger kvar som spärrar i
  databasen. Zeus höjer en budget bara inom den ram som ligger ovanför.
- **Skyddsreglerna F36** (203) på ordern, byggarens kommandon och leveransen. En träff stoppar som förut.
- **Allt kan ångras.** Varje självändring loggas i `zeus_sjalvandring` och kan ångras. Försämras utfallet backar Zeus
  själv.
- **Projektisolering**, nycklar i Vault och att samma leverantör inte både bygger och slutgodkänner gäller som förut.
- **Projektets egna regler** gäller där de är strängare, till exempel ett mandat av typen förslag eller att en
  arbetsyta aldrig får publicera automatiskt.
- **Vid tvekan** väljs den strängare klassen. Det som rör andra människor, pengar som lämnar Tobias konto eller
  rättigheter är aldrig A.
- **Den här regeln** ändras bara av Tobias. Zeus får inte själv flytta något från B eller C till A.

## Dagens grindar och vart de går

Migrationerna 229–233 är planerade och inte byggda. "Inte numrerad" betyder att planen tar upp grinden i en senare
fas utan ett migrationsnummer än.

| Grind i dag | Var | Klass | Ändras av |
|---|---|---|---|
| Byggordern stoppas på för liten budget; höjning inom planen och cellen | 203, 222, 189 | A | 229 (planerad) |
| En klar plan byter inte status, och nästa plan skapas inte | 185, 189, 210 | A | 230 (planerad) |
| Fasgrinden Idé → Validering → Bygge begärs bara av ägaren | 195 | A | 230 (planerad) |
| Fasgrinden Lansering och Intäkt | 195 | B | 230 (planerad); kategorierna i 233 (planerad) |
| Godkännande av byggplan (`zeus_byggplan_godkann`, bara ägaren) | 185 | A | 231 (planerad) |
| Byggaren svarar `blockerad`, och delen väntar på ägaren | 185, 189 | A | 231 (planerad) |
| Stopp i förbedömningen eller körningstaket, "kör igen" | 203, 210 | A | 232 (planerad) |
| "Dela" en order | 210 | A | 232 (planerad) |
| Tidsestimat inom taket | 207, 224 | A | 232 (planerad) |
| Öppna A-frågor i beslutskön | 183 | A | 232 (planerad) |
| Merge av Zeus egen kod (`merge_pr`, `automerge: False`) | 183, 211 | A med villkoren ovan | fas 2, verkställaren (inte numrerad) |
| Drift av icke-destruktiv migration (`drift_migration`) | 183 | A | fas 2, `zeus-drift.yml` (inte numrerad) |
| Deploy av edge functions | – | A | fas 2, `zeus-edge-deploy.yml` (inte numrerad) |
| Bara ägaren startar eller återaktiverar ett projekt | 059 | A för interna projekt | inte numrerad |
| Stoppkriterier blir förslag, aldrig automatiskt stopp | 045 | A för interna projekt | fas 3 (inte numrerad) |
| Modellval i skuggläge (`larande.modellval`) | 105 | A | fas 3 (inte numrerad) |
| Fördelaren i skuggläge (`fordelning.lage`) | 180 | A | fas 3 (inte numrerad) |
| Skyddsreglerna F36 frågar om första gången | 203 | B | 233 (planerad) |
| Första utskicket (Tobias granskar målgrupp och tre första mejl) | 077 | B | 233 (planerad) |
| Första publicering | 081, 143 | B | 233 (planerad) |
| Första pris, betalning eller betallänk | 083, 089 | B | 233 (planerad) |
| Första annons | – | B | 233 (planerad) |
| Första avtal, villkor, personuppgifter eller kontakt med en enskild person | – | B | 233 (planerad) |
| Nycklar och konton (nyckelsidan, Vault) | 034 | C | ingen ändring |
| Destruktiv SQL (SQL-villkoret) | ZEUS-UPPDRAG | C | ingen ändring |
| Nödstopp | – | C | ingen ändring |
| Totaltaket `budget.manadstak_totalt_sek` | 146, 177 | C | ingen ändring |
| Merge av filer i C-listan | – | C | ingen ändring |

## Övergången

- Dokumentet gäller från merge.
- Kod som fortfarande frågar ägaren i A-fall ändras i migrationerna 229–233 och i fas 2 och 3 av planen.
- Fram till dess får Claude verkställa A-frågor utan Tobias klick. Claude loggar varje sådant beslut med vad, varför
  och hur det ångras: i `zeus_sjalvandring` där en verkställare finns, annars i passposten i `docs/SAMARBETE.md` och
  på PR:en. Frågan i beslutskön stängs med motiveringen "Zeus beslutade".
- Under övergången gäller klass B och C fullt ut. En fråga som rör en fil i C-listan, destruktiv SQL, nycklar,
  konton, nödstoppet eller totaltaket verkställs aldrig utan en människa.
