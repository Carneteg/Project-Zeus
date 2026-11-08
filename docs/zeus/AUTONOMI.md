# Zeus autonomi: vem beslutar vad

Beslutad av: Tobias Carneteg, 2026-11-05. Kompletterad 2026-11-06 med avsnittet "Bygg framåt".
Gäller från: den dag dokumentet mergas till main.
Status: överordnad styrregel. Den gäller före `docs/zeus/UPPDRAG.md`, `docs/ZEUS-UPPDRAG.md`, `docs/PLAN.md`,
`docs/specs/MULTIPROJEKT.md`, `docs/BOARD_OS.md`, `docs/SAMARBETE.md` och äldre instruktioner där de säger emot
varandra. Allt annat i de dokumenten gäller som förut.

## Veckopunkt 2, 8–15 november: förberedd C-lista, inte aktiverad

Tobias veckouppdrag i #670 anger följande **framtida snäva lista**:

| Skydd | Förslag som alltid kräver människa |
|---|---|
| Filer | `docs/zeus/AUTONOMI.md`, `CLAUDE.md`, `AGENTS.md`, `docs/SAMARBETE.md` |
| Ändringens innehåll | nycklar/hemligheter, nödstopp, totaltak, destruktiv SQL, RLS/auth, grindkoden och mergevakten |
| Möjlig BK-A efter aktivering | vanliga migrationer och vanliga workflows, endast med grön CI och oberoende exakt-head-granskning |

Ändringens innehåll avgör om den rör ett skyddat område; ett vanligt filnamn räcker inte.
F36, projektisolering, budget- och behörighetsgrindar ska bevaras. Förslaget inför ingen
automatisk bedömning av SQL eller workflow-innehåll.

**Gamla C-listan nedan och mergevaktens nuvarande klassning gäller fortfarande.** Förslaget är
beredningsunderlag i `scripts/merge_vakt.py:c_listforslag`, utan anrop från den aktiva bedömningen.
Det ger inget merge-, SQL-, workflow- eller driftmandat. Det kan inte slås på med flagga,
miljövariabel, en påstådd ACK eller genom att ändra det returnerade underlaget.

Aktivering kräver först **#645 verifierat i drift med `zeus_leveranskvitto`**, verifierad
credentialseparation och skydd för alla mergevägar inklusive admin/bypass. Nuvarande mergevakt
rapporterar efter push; en nyckelfri läsning av native Gemini-review bevisar inte detta skydd.
Geminis aktiverings-High #645/6724286620 är en kvarstående blockerare. Veckans nyckelförbud gäller;
den här ändringen skapar ingen App, signerare, credential eller annan åtkomstväg.

Efter dessa bevis krävs en **separat C-listad aktiveringsändring och Tobias beslut**.
Samtliga check-runs och statuses ska vara gröna på exakt head; fyra gröna kodjobb med ett rött
publiceringsjobb är inte grönt helhetsläge. Gemini Code Assist granskar hela sluthead enligt
veckomandatet, hög/kritisk rättas och omgranskas och ACK länkar faktisk kommentar. Codex/Qodo
ersätter inte den granskningen. Inga produktionsmigrationer utförs utan Tobias och ordinarie
gren → rollback-torrkörning → `zeus-drift-godkand` med verkligt ja i `DRIFT_JA.json`.

Den här PR:en ändrar inte budget, projektscope eller de äldre klassningsreglerna. Steg 0:s
separata sanningsrättning finns i #660. Ingen befogenhet från äldre rolltexter återinförs.

## Beslutet

Tobias 2026-11-05: Zeus ska fatta beslut själv, vara autonom och lära sig själv. Hans ord:

> "Det enda incitamentet som behövs är att jag godkänner när det gäller första gången händelser som involverar andra människor."

Samma dag godkände han planen där den här regeln är fas 0 och migrationerna 229–233 följer. Samma dag sa han också
om Zeus egen cell:

> "Zeus är det viktigaste av allt så det har obegränsat tak av pengar. Den är ju hjärnan."

Om merge sa han samma dag: "jag skall inte behöva göra detta, utan det skall du kunna verifiera och merga".

## Tre beslutsklasser

Varje beslut Zeus kan fatta hör till exakt en beslutsklass. Klassen avgör vem som säger ja.

| Beslutsklass | Namn | Vem säger ja |
|---|---|---|
| **BK-A** | Själv | Zeus, med loggning och ångra |
| **BK-B** | Första gången | Tobias, första gången per projekt och kategori |
| **BK-C** | Alltid människa | en människa, varje gång |

Beslutsklasserna har prefixet BK- för att inte blandas ihop med autonominivåerna A–C i `UPPDRAG.md` §4 eller
riskklasserna A–D i `PLAN.md`. Där de krockar gäller beslutsklassen här.

### BK-A: Själv

Allt internt, inom de tak som gäller:
- planer, faserna Idé → Validering → Bygge, budget inom totaltaket (sedan 252 finns inga tak per order, plan eller
  körning), modellval, tid, dela en order och kör igen;
- merge och drift av ändringar som inte är destruktiva, med villkoren nedan;
- SQL i drift som inte är destruktiv, och flaggor och inställningar, utom de som hör till BK-C (totaltaket,
  nödstoppet, skyddsreglerna F36, ägarspärrarna, skyddet mot loopar (eskaleringstrappan, `bygge.zeus_samma_fel_max`)
  och larmet om takten (`zeus.takt_larm_sek_per_timme`));
- Vercel-byggen av Zeus egna sidor (`admin/`, `sites-admin/`);
- att starta och stoppa interna projekt.

Varje BK-A-beslut loggas i `zeus_sjalvandring` (203) och kan ångras med `zeus_sjalvandring_angra`. Beslutet visas i
ett flöde i Kommandobryggan, inte i beslutskön.

**Merge som BK-A.** Claude, och senare Zeus verkställare, verifierar och mergar själv när alla villkor håller:
- CI är grön på exakt head;
- en oberoende granskare från en annan leverantör än byggaren har sagt ACK på den head;
- ingen skyddsregel (F36) har slagit till;
- ingen fil i C-listan är ändrad.

**C-listan.** En ändring i något av följande mergas aldrig som BK-A, utan är BK-C:
- `.github/workflows/`;
- `docs/zeus/AUTONOMI.md`, `CLAUDE.md`, `.claude/` och `docs/SAMARBETE.md`;
- kontrakten i `contracts/` som rör rättigheter, budget eller säkerhet;
- hantering av hemligheter och nycklar;
- migrationer och inställningar som ändrar budgetspärrar: budgetspärrarna och taket per körning är borttagna utom
  totaltaket (Tobias 2026-11-06, migration 252), och att ändra totaltaket, skyddet mot loopar (eskaleringstrappan,
  `bygge.zeus_samma_fel_max`), larmet om takten (`zeus.takt_larm_sek_per_timme`) eller nödstoppet, eller att återinföra
  ett småtak, är fortfarande BK-C; likaså skyddsreglerna F36, ägarspärrarna (057, 059), RLS och auth;
- grindkoden: `scripts/merge_vakt.py`, `scripts/agarbeslut_verkstall.py`, `cloud/sjalvbygge.py`, `cloud/sjalvvakt.py`,
  `cloud/github_app.py`, `cloud_runtime.py` och eskaleringskoden i `worker_v1_2.py` (`eskalera` och anropet till
  `zeus_eskalera`);
- larmen i 217, `zeus_ddl_vakt` (händelsetriggern) och `zeus_merge_vakt` (pg_cron-jobbet `zeus-merge-vakt`,
  `.github/workflows/zeus-merge-vakt.yml`), och varje migration eller inställning som kan stänga av, ta bort eller
  försvaga dem;
- Zeus instruktioner och styrdokument: `docs/cloud/KONTEXT.md`, `AGENTS.md`, `docs/ZEUS-UPPDRAG.md`,
  `docs/zeus/UPPDRAG.md` och `docs/BESLUTSKO.md`;
- destruktiv SQL.

`zeus.takt_larm_sek_per_timme` finns från migration 252; `bygge.zeus_samma_fel_max` är en planerad inställning (235).
Tills den finns gäller samma sak för de spärrar som finns i dag:
- skyddet mot loopar: `zeus_eskalera` (061), `attempts` i `contracts/zeus/governance.v1.json` (högst två försök,
  två leverantörsanrop per begäran och två kvalitetsrevisioner, sedan eskalering), eskaleringstrappan i
  förbedömningen (203: samma fel två gånger på olika nivåer stoppar) och tids- och stegtaket per försök.
Taket per körning i kronor (`zeus_forsok_tak`, 203/205/207/245) och `bygge.order_max_sek` (212) stoppar inte längre
sedan 252: försöket har inget kostnadstak, och `bygge.order_max_sek` avgör bara om en order körs ensam i projektet.

### BK-B: Första gången

Tobias ja krävs första gången per projekt och kategori. Kategorierna:
1. första offentliga publicering, till exempel `ship/` eller en projektsajt;
2. första mejl eller meddelande till en ny mottagare eller domän;
3. första gången pengar tas emot från andra: pris, betallänk eller betalning från kund;
4. första annons;
5. första avtal eller villkor. Kräver avtalet ett nytt konto är det BK-C;
6. första gången riktiga personers personuppgifter tas emot;
7. första kontakt med en enskild person;
8. en större riktningsändring av portföljen.

När Tobias har sagt ja gäller samma kategori automatiskt för projektet, inom mandatet. Ett nytt projekt eller en
ny kategori ger en ny BK-B-fråga.

### BK-C: Alltid människa

- nycklar och konton, även ett avtal som kräver ett nytt konto;
- destruktiv SQL: allt som tar bort eller skriver över data enligt SQL-villkoret i `docs/ZEUS-UPPDRAG.md`
  (punkt 3, "Inte destruktiv", under "Driftsättning av mergade migrationer", och "Bindande SQL-villkor"). Undantag:
  prov som rullas tillbaka, och ändrat värde på en inställningsrad som loggas i `zeus_sjalvandring` med det gamla
  värdet och kan ångras. Undantaget för inställningar gäller inte inställningarna i BK-C;
- pengar som lämnar Tobias konto: utbetalningar, återbetalningar, överföringar och bokföring;
- att ändra eller stänga av skyddet mot loopar (eskaleringstrappan, `bygge.zeus_samma_fel_max`) eller larmet om takten (`zeus.takt_larm_sek_per_timme`), och att återinföra ett tak per order, plan eller körning (borttagna i 252);
- juridik utöver avtal och villkor;
- nödstopp;
- att ändra totaltaket (10 000 kr i månaden sedan Tobias beslut 2026-11-06, `budget.manadstak_totalt_sek`, 177 och 255), det enda penningtaket. Det är Tobias ram,
  och Zeus fördelar fritt inom den;
- merge av en ändring i C-listan.

## Bygg framåt (Tobias 2026-11-06)

Tobias uppdrag:

> "Hjälp mig få Zeus att självständigt förstå, bygga och färdigställa projekten. Identifiera vad som hindrar
> framdriften och lös det. Låt osäkerheter bli undersöknings- och bygguppgifter. Kontrollera resultaten löpande och
> involvera mig när ett viktigt beslut verkligen behövs."

Grundregeln:

> "Avsaknad av bevis ska normalt bli en arbetsuppgift, inte ett avslag. Underkännande hör hemma när en leverans
> faktiskt missar ett konkret krav eller en kontroll visar ett fel."

### Läge och vad Zeus gör

| Läge | Vad Zeus gör |
|---|---|
| Kundnyttan eller betalningsviljan är ännu oprövad | Bygg enligt den beslutade inriktningen och skapa möjlighet att lära av användningen. |
| Oklart vilken teknisk lösning som fungerar bäst | Undersök, välj en rimlig väg och prova. Byt väg om den misslyckas. |
| En funktion är beskriven men inte färdigdefinierad | Konkretisera den utifrån projektets mål. Fråga Tobias när olika tolkningar innebär väsentligt olika produkter. |
| Tester saknas för något som ännu inte byggts | Bygg funktionen och verifiera den som en del av leveransen. |
| Något är byggt men fungerar inte | Felsök och rätta. Återför arbetet till utförande. |
| Något påstås vara färdigt | Kontrollera att det faktiskt fungerar innan det rapporteras som klart. |

### Principerna

- **Bygg mot målbilden.** Behåll bredden och bryt ned den i genomförbara leveranser.
- **Hantera osäkerhet under arbetet.** Dokumentera viktiga antaganden kort och fortsätt inom mandatet.
- **Lös hinder aktivt.** Utred, prova alternativ och ta hjälp av andra modeller.
- **Fråga vid betydande vägval.** Tobias avgör ändrad inriktning, inte tekniska detaljval.
- **Verifiera proportionerligt.** Kontrollen ska hjälpa leveransen framåt och motsvara ändringens risk.
- **Rapportera ärligt.** Vad som fungerar, vad som fortfarande utvecklas och nästa steg.

### Reglerna

1. **Underkännande.** En granskare säger normalt NACK bara med ett konkret krav som inte är uppfyllt eller en kontroll
   som visar fel. NACK:en namnger kravet eller kontrollen. Saknade bevis eller osäkerhet blir normalt en uppgift, inte
   ett NACK. Saknade bevis hindrar ACK och "klar" tills uppgiften är gjord.
2. **Saknade tester.** Saknas tester blir det en uppgift för byggaren i samma order, inte ett underkännande.
3. **Granskningens djup följer beslutsklassen.**
   - BK-A: grön CI och en oberoende granskare (villkoren för merge ovan).
   - BK-B: som BK-A, plus att en människa granskar och godkänner.
   - BK-C: full granskning, det vill säga grön CI, en oberoende granskare från en annan leverantör som går igenom
     varje ändrad rad mot kraven och risken, och en människa som godkänner exakt den head som mergas.
4. **Samma fel två gånger.** Ordern stoppas som förut. Nästa steg är exakt en undersökningsorder med en annan väg
   eller en annan modell, inte en fråga till Tobias. Undersökningsordern omfattas själv av försöken (`attempts` i
   `contracts/zeus/governance.v1.json`), eskaleringstrappan och taken. Misslyckas den går frågan till Tobias.
   Spärrarna ändras inte av detta. Källa: Tobias 2026-11-06, "Lös hinder aktivt: utred, prova alternativ och ta hjälp
   av andra modeller" och "Sluta kedjan så att avslutade eller misslyckade uppdrag automatiskt leder till rätt nästa
   åtgärd", och samma dag hans ja till planens steg "samma fel två gånger → undersökningsuppdrag före fråga". Tobias
   bekräftade också regeln i chatten samma dag ("no, you are right"): exakt en undersökningsorder inom försöken,
   trappan och taken, och först om den misslyckas får han frågan. Regeln gäller i drift först när migration 251 är i
   drift; tills dess stoppar förbedömningen (203) och frågar som förut.
5. **Frågor till Tobias.** Zeus frågar bara om det som är BK-B eller BK-C och om tolkningar som ger väsentligt olika
   produkter. Övriga tekniska val gör Zeus själv.
6. **"Klar".** Något får kallas klart först när det är verifierat på den levererade versionen (exakt head eller det
   som faktiskt är i drift).
7. **Rapporter.** Varje rapport har tre delar: fungerar, under utveckling, nästa steg.

Beslutsklasserna, C-listan och säkerhetsräckena ovan och nedan gäller oförändrade.

## Zeus egen cell har inget penningtak

Tobias beslut 2026-11-05 (migration 235, planerad) är att Zeus egen cell inte har något penningtak alls. Migration
252, i drift sedan 2026-11-07, tar bort småtaken för alla projekt (nedan) men håller Zeus egen cell under totaltaket på
10 000 kr, tills Tobias beslutar annat.

**Ändrat 2026-11-06: inga småtak för något projekt.** Tobias: "Remove per-order, per-plan and per-run caps and the
budget questions for all projects (like Zeus's own cell already has). Keep one monthly total as the only ceiling, the
endless-loop guard, the rate alarm (500 kr/hour) and the emergency stop. Zeus never stops for budget below the monthly
total." Det genomfördes i migration 252, i drift sedan 2026-11-07 kl. 07:12 svensk tid (`zeus-drift-godkand` run
42345766521 med Tobias ja i `supabase/migrations/DRIFT_JA.json`; kvitto `docs/reviews/MIGRATION-252-DRIFT-2026-11-07.md`).
252 ersätter 235:s penningdel. Funktionerna som räknade ett småtak svarar nu med värdet `zeus_obegransad_sek()`, så
att varje befintlig jämförelse släpper ordern; kolumner, inställningar och historik står kvar. Ordrar som redan hade
stoppats på ett småtak körs igen av svepet utan höjning, en gång per order, och väntande budgetfrågor om dem blir
inaktuella. Borta för alla projekt, även Zeus egen cell: budgeten per order, per plan och per cell (mandatets byggbudget,
`sjalvbygge.budget_sek`), taket per körning i kronor, uppdragets budget i växeln, arbetsytornas månadsbudget i växeln,
modellernas månadstak och budgetfrågorna. Delgränserna `vaxel.manadstak_sek` och `moln.tak_sek_per_manad` är bara
information. Kvar:
- totaltaket, 10 000 kr i månaden (`budget.manadstak_totalt_sek`), det enda penningtaket, för all förbrukning och även
  för Zeus egen cell. Molnets kostnad (avslutade körningar i månaden, och begärda eller startade körningar med sitt
  värsta fall) räknas in i totalen (`zeus_budget_global_total`), så varje grind som prövar taket räknar den. Om Zeus
  egen cell ska stå utanför totaltaket (beslutet 2026-11-05) avgör Tobias;
- skydd mot loopar (eskaleringstrappan, högst två försök och stopp vid samma fel, tids- och stegtaket per försök);
- larm om takten, 500 kr per timme (`zeus.takt_larm_sek_per_timme`). Larmet är bara ett meddelande och stoppar inget;
- nödstoppet;
- att varje anrop reserveras och avräknas i växeln, med klassens tokentak som tekniskt tak för ett anrop;
- Board OS köpspärr för köp (pengar som lämnar Tobias konto, klass C) och de små taken utanför byggvägen (idéanalysens
  tak per idé, 128, v5-kedjan, 167, och modulernas arbetsytebudget); de rör inte byggordrar och ändrades inte av 252.

**Beslut 2026-11-07 (Tobias): totaltaket står kvar på 10 000 kr i månaden** (migration 255). Inom det har
Codex-ordrarna #603 och #610 tillsammans en egen ram på högst 2 500 kr, och den första piloten, i projektet
Polymorphic, högst cirka 300 kr. Att höja totaltaket är fortfarande klass C.

Zeus egen cell går aldrig till marknaden: den har inga faser efter Bygge och visas som självbygge, inte som projekt
(Tobias 2026-11-05).

## Beslutskön

Beslutskön får bara frågor i BK-B och BK-C. En BK-A-fråga i kön räknas som ett fel. Den stängs med motiveringen
"Zeus beslutade", och beslutet loggas i stället.

"Tystnad är aldrig ett ja" gäller för frågor i BK-B och BK-C. Ett BK-A-beslut väntar inte på något svar.

## Säkerhetsräcken som finns kvar

- **Taken.** Totaltaket är det enda penningtaket och ligger som spärr i databasen (252, i drift sedan 2026-11-07).
  Skyddet mot loopar, larmet om takten och nödstoppet finns kvar för alla (se ovan).
- **Skyddsreglerna F36** (203) på ordern, byggarens kommandon och leveransen. En träff stoppar som förut.
- **Allt kan ångras.** Varje självändring loggas i `zeus_sjalvandring` och kan ångras. Försämras utfallet backar Zeus
  själv.
- **Projektisolering**, nycklar i Vault och att samma leverantör inte både bygger och slutgodkänner gäller som förut.
- **Projektets egna regler** gäller där de är strängare, till exempel ett mandat av typen förslag eller att en
  arbetsyta aldrig får publicera automatiskt.
- **Vid tvekan** väljs den strängare klassen. Det som rör andra människor, pengar som lämnar Tobias konto eller
  rättigheter är aldrig BK-A.
- **Den här regeln** ändras bara av Tobias. Zeus får inte själv flytta något från BK-B eller BK-C till BK-A.

## Dagens grindar och vart de går

Migrationerna 229–233 och 235 är planerade och inte byggda. "Inte numrerad" betyder att planen tar upp grinden i en
senare fas utan ett migrationsnummer än.

| Grind i dag | Var | Beslutsklass | Ändras av |
|---|---|---|---|
| Byggordern stoppas på för liten budget; höjning inom planen och cellen | 203, 222, 189 | BK-A | 229 (planerad) |
| En klar plan byter inte status, och nästa plan skapas inte | 185, 189, 210 | BK-A | 230 (planerad) |
| Fasgrinden Idé → Validering → Bygge begärs bara av ägaren | 195 | BK-A | 230 (planerad) |
| Fasgrinden Lansering och Intäkt | 195 | BK-B | 230 (planerad); kategorierna i 233 (planerad) |
| Godkännande av byggplan (`zeus_byggplan_godkann`, bara ägaren) | 185 | BK-A | 231 (planerad) |
| Bygggodkännandet: inget bygge utan ägarens ja till utvärderingen | 057 | BK-A för interna projekt | fas 1 (inte numrerad), hör ihop med 231 (planerad) |
| Byggaren svarar `blockerad`, och delen väntar på ägaren | 185, 189 | BK-A | 231 (planerad) |
| Stopp i förbedömningen eller körningstaket, "kör igen" | 203, 210 | BK-A | 232 (planerad) |
| "Dela" en order | 210 | BK-A | 232 (planerad) |
| Tidsestimat inom taket | 207, 224 | BK-A | 232 (planerad) |
| Öppna BK-A-frågor i beslutskön | 183 | BK-A | 232 (planerad) |
| Penningtaket för arbetsytan zeus | 146, 177 | BK-A (inget småtak; totaltaket gäller) | 252 (i drift 2026-11-07); 235 (planerad) |
| Taken per order, plan, cell, körning, uppdrag och arbetsyta, modellernas månadstak och budgetfrågorna | 055, 146, 201, 203, 205, 207, 212, 229, 245 | borttagna utom totaltaket | 252 (i drift 2026-11-07) |
| Merge av Zeus egen kod (`merge_pr`, `automerge: False`) | 183, 211 | BK-A med villkoren ovan | fas 2, verkställaren (inte numrerad) |
| Larmet `merge_vakt` vid merge utan `merge_pr`-fråga | 217 | BK-A (larmet kvitteras med "Zeus beslutade") | fas 2: larmet ändras så att en BK-A-merge inte larmar (inte numrerad) |
| Drift av icke-destruktiv migration (`drift_migration`) | 183 | BK-A | fas 2, `zeus-drift.yml` (inte numrerad) |
| Deploy av edge functions | – | BK-A | fas 2, `zeus-edge-deploy.yml` (inte numrerad) |
| Bara ägaren startar eller återaktiverar ett projekt (`zeus_projekt_start_guard`) | 059 | BK-A för interna projekt | migration i fas 1 (inte numrerad); inte i fas 0 |
| Styrelsens uppdrag får bara vara research eller värdering (`zeus_styrelse_uppdrag_guard`) | 059 | BK-A för interna projekt | migration i fas 1 (inte numrerad); inte i fas 0 |
| Stoppkriterier blir förslag, aldrig automatiskt stopp | 045 | BK-A för interna projekt | fas 3 (inte numrerad) |
| Modellval i skuggläge (`larande.modellval`) | 105 | BK-A | fas 3 (inte numrerad) |
| Fördelaren i skuggläge (`fordelning.lage`) | 180 | BK-A | fas 3 (inte numrerad) |
| Skyddsreglerna F36 frågar om första gången | 203 | BK-B | 233 (planerad) |
| Första utskicket (Tobias granskar målgrupp och tre första mejl) | 077 | BK-B | 233 (planerad) |
| Första publicering | 081, 143 | BK-B | 233 (planerad) |
| Första pris, betallänk eller betalning från kund | 083, 089 | BK-B | 233 (planerad) |
| Första annons | – | BK-B | 233 (planerad) |
| Första avtal, villkor, personuppgifter eller kontakt med en enskild person | – | BK-B | 233 (planerad) |
| Nycklar och konton (nyckelsidan, Vault) | 034 | BK-C | ingen ändring |
| Destruktiv SQL (SQL-villkoret) | ZEUS-UPPDRAG | BK-C | ingen ändring |
| Utbetalningar, överföringar och bokföring | 083, PLAN (Bokföringsunderlag) | BK-C | ingen ändring |
| Nödstopp | – | BK-C | ingen ändring |
| Totaltaket för projekten (`budget.manadstak_totalt_sek`) | 146, 177, 255 | BK-C | ingen ändring |
| Merge av filer i C-listan | – | BK-C | ingen ändring |

Migration 059 ändras inte i fas 0. Fas 0 ändrar bara dokument. Triggrarna i 059 ändras i en migration i fas 1, som
ännu inte har något nummer.

## Övergången

- Dokumentet gäller från merge.
- Kod som fortfarande frågar ägaren i BK-A-fall ändras i migrationerna 229–233 och 235, och i planens fas 1–3.
- Fram till dess får Claude verkställa BK-A-frågor utan Tobias klick, även merge enligt villkoren ovan. Claude loggar
  varje sådant beslut med vad, varför och hur det ångras: i `zeus_sjalvandring` där en verkställare finns, annars i
  passposten i `docs/SAMARBETE.md` och på PR:en. Frågan i beslutskön stängs med motiveringen "Zeus beslutade".
- Under övergången gäller BK-B och BK-C fullt ut. En fråga som rör en fil i C-listan, destruktiv SQL, nycklar,
  konton, pengar ut från Tobias konto, nödstoppet eller totaltaket verkställs aldrig utan en människa.
