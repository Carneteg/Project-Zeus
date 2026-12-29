> **Arkiv, gäller inte.** Ordagrann kopia av `docs/zeus/AUTONOMI.md` före förkortningen 2026-12-29. Bara relativa länkar är omskrivna. Gällande regler: [AGENTS.md](../../../../AGENTS.md).

# Zeus autonomi: vem beslutar vad

**Historik 2026-11-09, #681:** [Riskbaserad kvalitetsmodell](../../KVALITET.md) ersatte då tidigare generella AI-ACK-krav. Läs [gällande kanon och den senare granskningsordningen](../../../../AGENTS.md) för aktuellt krav på exakt version, fristående granskning där den krävs och obligatorisk CI. Intern verifiering är inte ett fristående ACK. Detta historiska beslut upphäver inte dagens grindar.

Beslutad av: Tobias Carneteg, 2026-11-05. Kompletterad 2026-11-06 med avsnittet "Bygg framåt".
Gäller från: den dag dokumentet mergas till main.
Status: överordnad styrregel. Den gäller före `docs/zeus/UPPDRAG.md`, `docs/ZEUS-UPPDRAG.md`, `docs/PLAN.md`,
`docs/specs/MULTIPROJEKT.md`, `docs/BOARD_OS.md`, `docs/SAMARBETE.md` och äldre instruktioner där de säger emot
varandra. Allt annat i de dokumenten gäller som förut. Gällande senare ägarbeslut går före äldre text i just den fråga de ändrar, till exempel [kanon den 1 december om tekniska hinder, merge och drift](../../../../AGENTS.md#kanon-2026-12-01-tekniska-blockers-löser-zeus-affärsbeslut-tar-tobias). [Rollkartan](../../ROLLKARTA.md) fastställer vem som beställer; den ger inte nya rättigheter eller ändrar grindarna här.

## Ändring 2026-12-07: stående drift-ja för tekniska migrationer

Beslutad av: Tobias Carneteg, 2026-12-07 18.42 CET, i projektets tidslinje. På förslaget att (1) den tidigare
Claude-sessionen gör klart 425, 426 och städningen av gamla kort ensam, och (2) ett stående drift-ja ersätter det
summabundna ja:t per migration för tekniska migrationer utanför C-listan, svarade han ordagrant:

> "gör steg 1 och 2"

Bakgrunden samma kväll, ordagrant: "Människan går extremt fnattigt och tar 100 steg för att gå ett steg framåt".

### Vad som gäller

1. **Stående ja.** En migration som inte rör något på C-listan nedan, och som inte är destruktiv SQL, får installeras i
   drift utan ett nytt ja från Tobias per migration. Tobias ja ovan är drift-ja:t.
2. **Grindarna står kvar.** Innan migrationen förs in i `supabase/migrations/DRIFT_JA.json` ska allt detta gälla:
   - fristående GODKÄNN på exakt head av en granskare som inte byggt ändringen;
   - grön obligatorisk CI på den headen;
   - grön G0-simulering: databaskedjan och migrationens beteendeprov på en driftlik bas;
   - PR:en är mergad till main.
3. **Fortfarande summabundet.** Posten i `DRIFT_JA.json` binds som förut till `sql_sha256` och `rollback_sha256` för
   exakt den mergade filen. Citatet är Tobias ord ovan, och `kalla` hänvisar till det här avsnittet, PR:en, headen
   och granskningen. Ändras SQL efter merge krävs en ny post med ny summa, men inte ett nytt ja från Tobias.
4. **Undantag som kräver Tobias summabundna ja, som förut:** en migration som rör något på C-listan (budget- och
   takspärrar, skyddet mot loopar, larmet om takten, nödstoppet, F36, ägarspärrarna, RLS och auth, larmen i 217,
   `zeus_ddl_vakt`, `zeus_merge_vakt` m.fl.), destruktiv SQL, nycklar och konton, och pengar. Vid tvekan gäller
   undantaget.
5. **Driftflödet är oförändrat.** `zeus-drift-godkand` kontrollerar som förut att numret står i `DRIFT_JA.json`,
   torrkör, installerar och kontrollerar md5, självtester, DDL-vakten och advisors. Stannar flödet stannar
   installationen, och en rättning går samma väg igen.
6. **Aldrig 03.00–03.45** svensk tid, och aldrig parallellt med en annan installation.

Den här ändringen ändrar ingen kod. Den gäller från den dag den mergas till main.

## Ändring 2026-11-25: Zeus beslutar själv det som går att ångra

Beslutad av: Tobias Carneteg, 2026-11-25 cirka 20:10 CET, i ett frågeformulär. På frågan "Hur mycket får Zeus
besluta själv?" svarade han ordagrant:

> "Allt som går att ångra inklusive radering av data och första publicering"

Svaret är en del av [planen Zeus ända till ända, version 2](https://github.com/Carneteg/Zeus-private/blob/main/docs/plan/ZEUS-ANDA-TILL-ANDA-V2-2026-11-25.md), och
Tobias ord står i [AGARBESLUT.md](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md). Det här avsnittet gäller före de äldre styckena nedan där de säger
emot varandra. De stycken som ändras är markerade med "Ändrat 2026-11-25" och en hänvisning hit.

### Vad "går att ångra" betyder

Ett beslut går att ångra när läget före beslutet kan återställas helt, utan att någon data går förlorad och utan att
något redan har nått andra människor eller kostat pengar som inte kommer tillbaka. Två förtydliganden:
- Publicering enligt punkt 1–2 ingår, trots att den når andra människor. Tobias tog uttryckligen med den första
  publiceringen, och en publicering kan dras tillbaka.
- Kostnad som ryms i budgeten räknas inte som pengar som inte kommer tillbaka. Det som avses är pengar utöver
  budgeten och betalningar till eller från andra.

Punkt 5 nedan, Zeus egna ändringar, följer samma definition: en egen migration eller en publicering av Växeln ingår
bara när det tidigare läget kan återställas helt.

### Vad Zeus får besluta själv

Mandatet är bara det som räknas upp i punkterna 1–5. Zeus, och den assistent som driftsätter åt Zeus enligt
[ROLLER.md](../../ROLLER.md), får utan Tobias ja i det enskilda ärendet:
1. merga och publicera i projektens egna repon, även i importerade repon (till exempel Mingle och Polymorphic);
2. göra den första publiceringen av ett projekt;
3. driftsätta en migration som har en återställning som CI har provat, även när driftflödets klassare inte
   godkänner migrationen som lågrisk. En migration som tar bort eller skriver över data, framåt eller när den
   återställs, räknas bara in om den följer punkt 4. Annars är den BK-C som förut;
4. radera data på de villkor som står under "Radering" nedan;
5. göra ändringar i Zeus själv som går att ångra: driftsätta Zeus egna migrationer på samma villkor som i punkt 3,
   och publicera Växeln när den föregående versionen finns kvar att återställa till.

*Claudes läsning, som Tobias kan ändra (han mergar själv den här ändringen): Tobias valde bland alternativ där det
första löd "Zeus mergar och driftsätter själv i projektens egna repon och allt i Zeus som går att återställa", och
svarade "Allt som går att ångra inklusive radering av data och första publicering". Mandatet gäller därför både
projektens repon och data och Zeus egna ändringar som går att ångra (punkt 5).* Merge av Zeus egen kod i det här repot
följer fortfarande "Merge som BK-A" och C-listan nedan; filerna på C-listan mergar Tobias som förut.

### Vad som går före punkterna 1–5

Listan "Kvar hos Tobias" nedan, BK-B kategori 2–8 och C-listan går alltid före punkterna 1–5. Två exempel:
- En första publicering som innehåller personuppgifter, betalning eller utskick kräver fortfarande Tobias ja för de
  delarna (BK-B kategori 2, 3 och 6). Zeus får publicera resten.
- En egen migration i Zeus som ändrar budget, nödstopp, skyddet mot loopar eller larmet om takten omfattas inte av
  punkt 5, varken vid merge eller vid drift.

### Radering

*Claudes tolkning, som Tobias kan ändra: att radering kräver en säkerhetskopia först är Claudes läsning av "går att
ångra inklusive radering av data". En radering utan säkerhetskopia går inte att ångra och omfattas därför inte av
mandatet, utan är fortfarande BK-C.*

Zeus får radera data bara när:
- en säkerhetskopia av just det som raderas har tagits först, och återläsningen från kopian är provad;
- det står i loggen var kopian sparas, utanför det som raderas, och hur länge. *Claudes förslag, som Tobias kan
  ändra: kopian sparas i 30 dagar;*
- det som raderas är data i ett projekt eller i Zeus, inte ett helt projekt, ett helt repo eller ett helt konto hos
  en leverantör.

Personuppgifter omfattas inte. En radering som någon har begärt enligt dataskyddsförordningen ska inte ligga kvar i
en kopia, och den hanteras av Tobias. All radering av personuppgifter beslutar Tobias.

### Villkor som alltid gäller

Varje beslut enligt det här avsnittet kräver att:
- en fristående granskare har godkänt exakt den version som mergas, publiceras eller driftsätts. Granskaren kommer
  från en annan modellfamilj än byggaren, eller är en fristående underagent enligt kanon i
  [AGENTS.md](../../../../AGENTS.md);
- den obligatoriska CI:n är grön på samma version. Ett repo som saknar CI uppfyller inte villkoret;
- beslutet loggas så att det går att ångra: i `zeus_sjalvandring` där en verkställare finns, annars med vad, varför
  och hur det ångras på PR:en eller i driftkvittot;
- kostnaden ryms i projektets budget och i Zeus tak. I drift är det gemensamma månadstaket 5 000 kr
  (`budget.manadstak_totalt_sek`). Pilotgränsen på 2 500 kr i månaden för Zeus modellkostnad gäller när den är införd;
  den är ännu inte införd, och den är inte samma sak som ramen på 2 500 kr för Codex-ordrarna #603 och #610 längre ned.

Saknas ett villkor gäller den äldre klassen för beslutet.

### Kvar hos Tobias, oförändrat

- pengar utöver budgeten;
- konton, nycklar och hemligheter;
- avtal och juridik;
- riktningen för portföljen;
- radering av personuppgifter. Den låg redan hos Tobias (destruktiv SQL är BK-C) och står kvar där; det är ingen ny
  regel, bara ett förtydligande av att mandatet ovan inte omfattar den;
- ändringar av mandatet självt, av budgettaken, nödstoppet, skyddet mot loopar och larmet om takten;
- den här filen, `docs/zeus/AUTONOMI.md`, som står kvar på C-listan.

### Vad som ändras i de äldre styckena

Ändras, när respektive mekanism är mergad (se "När mandatet börjar gälla"):
- **BK-B, kategori 1** (första offentliga publicering): Zeus beslutar själv om den första publiceringen, med
  villkoren ovan.
- **BK-A, "merge och drift av ändringar som inte är destruktiva"**: utvidgas med merge och publicering i projektens
  egna repon, även importerade, och med drift av en migration med provad återställning som inte tar bort eller
  skriver över data.
- **BK-C, destruktiv SQL**, och samma punkt i **C-listan**: radering av data på villkoren under "Radering" blir Zeus
  eget beslut. Annan destruktiv SQL står kvar som BK-C.
- **Säkerhetsräckena, "Vid tvekan"**: Zeus beslutar själv om den första publiceringen, trots att den rör andra
  människor.
- **Beslutskön** och **Övergången**: drift-ja och destruktiv SQL kräver inte längre Tobias i de fall som avsnittet
  ovan räknar upp.
- I tabellen "Dagens grindar och vart de går": raderna "Första publicering" och "Destruktiv SQL (SQL-villkoret)".

Står kvar: BK-B kategori 2–8 (första mejl eller meddelande, första betalning från kund, första annons, första
avtal, personuppgifter, kontakt med en enskild person och större riktningsändring), BK-C i övrigt (nycklar och
konton, pengar som lämnar Tobias konto, skyddet mot loopar och larmet om takten, juridik, nödstoppet, totaltaket och
merge av C-listan) och C-listan i övrigt. Tobias citat 2026-11-05 under "Beslutet" står kvar som historik.

### När mandatet börjar gälla

Den här ändringen ändrar ingen kod. Mekanismerna byggs i egna PR:er enligt planen:
- drift-ja per klass i driftflödet (planens åtgärd 1.2, `scripts/zeus_drift_godkand.py` och `docs/zeus/DRIFT.md`);
- automerge i importerade repon (planens fas 3, `cloud/projektpr.py`);
- publicering efter merge (planens fas 3, molnets leveranssteg);
- publicering av Växeln med den föregående versionen sparad och återställningen provad. Tills den mekanismen finns
  och den här ändringen är mergad kräver publicering av Växeln Tobias besked;
- radering med säkerhetskopia först (planens åtgärd 1.6, egen PR). Tills den är mergad är radering BK-C.

Mandatet börjar gälla för varje mekanism när den PR:en är mergad till main. Tills dess gäller de äldre styckena för
just det beslutet.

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
- merge och drift av ändringar som inte är destruktiva, med villkoren nedan. **Ändrat 2026-11-25:** dit hör också merge
  och publicering i projektens egna repon, även importerade, och drift av en migration med provad återställning som inte tar bort eller skriver över data (när mekanismen är mergad, se "När mandatet börjar gälla" i avsnittet "Ändring 2026-11-25: Zeus beslutar själv det som går att ångra" överst);
- SQL i drift som inte är destruktiv, och flaggor och inställningar, utom de som hör till BK-C (totaltaket,
  nödstoppet, skyddsreglerna F36, ägarspärrarna, skyddet mot loopar (eskaleringstrappan, `bygge.zeus_samma_fel_max`)
  och larmet om takten (`zeus.takt_larm_sek_per_timme`));
- Vercel-byggen av Zeus egna sidor (`admin/`, `sites-admin/`);
- att starta och stoppa interna projekt.

Varje BK-A-beslut loggas i `zeus_sjalvandring` (203) och kan ångras med `zeus_sjalvandring_angra`. Beslutet visas i
ett flöde i Kommandobryggan, inte i beslutskön.

**Merge som BK-A.** Bemanningen och vem som mergar följer kanon 2026-12-01 och 2026-12-16 i [AGENTS.md](../../../../AGENTS.md). Villkoren är:
- obligatorisk CI är grön på exakt head;
- en fristående underagent från byggarens leverantör har kommenterat GODKÄNN på exakt head, med modell och leverantör;
- ingen skyddsregel (F36) har slagit till;
- ingen fil i C-listan är ändrad.

Zeus egen verkställare följer sitt separata mandat för självbyggen, inklusive kravet på granskare från en annan leverantör.

För BK-C och C-listan krävs samma granskning på exakt head och Tobias mergebeslut, utom där kanon 2026-12-01 punkt 4–5 och kanon 2026-12-16 i [AGENTS.md](../../../../AGENTS.md) säger något annat. Den extra Gemini-granskningen är pausad. Se [ROLLER.md](../../ROLLER.md) för planering, arbetsfördelning och ansvar för överlämning till drift.

**C-listan.** En ändring i något av följande mergas aldrig som BK-A, utan är BK-C:
- `.github/workflows/` (undantag från 2026-11-16, Tobias: "workflows ingår också" – Claude mergar dem som BK-A, utom de workflows som är grindar för Claudes eget mandat och ändringar i hanteringen av hemligheter, som förblir BK-C; listan står i SAMARBETE.md);
- `docs/zeus/AUTONOMI.md`, `CLAUDE.md`, `.claude/`, `.cursor/` och `docs/SAMARBETE.md`;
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
- destruktiv SQL. **Ändrat 2026-11-25:** radering av data på villkoren under "Radering" är inte längre BK-C
  (när mekanismen är mergad, se "När mandatet börjar gälla" i avsnittet "Ändring 2026-11-25: Zeus beslutar själv det som går att ångra" överst). Tills dess är radering BK-C.

`zeus.takt_larm_sek_per_timme` finns från migration 252; `bygge.zeus_samma_fel_max` är en planerad inställning (235).
Tills den finns gäller samma sak för de spärrar som finns i dag:
- skyddet mot loopar: `zeus_eskalera` (061), `attempts` i `contracts/zeus/governance.v1.json` (högst två försök,
  två leverantörsanrop per begäran och två kvalitetsrevisioner, sedan eskalering), eskaleringstrappan i
  förbedömningen (203: samma fel två gånger på olika nivåer stoppar) och tids- och stegtaket per försök.
Taket per körning i kronor (`zeus_forsok_tak`, 203/205/207/245) och `bygge.order_max_sek` (212) stoppar inte längre
sedan 252: försöket har inget kostnadstak, och `bygge.order_max_sek` avgör bara om en order körs ensam i projektet.

### BK-B: Första gången

Tobias ja krävs första gången per projekt och kategori. Kategorierna:
1. första offentliga publicering, till exempel `ship/` eller en projektsajt. **Ändrat 2026-11-25:** Zeus beslutar själv
   om den första publiceringen (när mekanismen är mergad, se "När mandatet börjar gälla" i avsnittet "Ändring 2026-11-25: Zeus beslutar själv det som går att ångra" överst). Delar som hör till kategori 2–8 kräver fortfarande Tobias ja;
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
  värdet och kan ångras. Undantaget för inställningar gäller inte inställningarna i BK-C. **Ändrat 2026-11-25:** också
  radering av data på villkoren under "Radering" är undantagen (när mekanismen är mergad, se "När mandatet börjar gälla" i avsnittet "Ändring 2026-11-25: Zeus beslutar själv det som går att ångra" överst). Tills dess är radering BK-C;
- pengar som lämnar Tobias konto: utbetalningar, återbetalningar, överföringar och bokföring;
- att ändra eller stänga av skyddet mot loopar (eskaleringstrappan, `bygge.zeus_samma_fel_max`) eller larmet om takten (`zeus.takt_larm_sek_per_timme`), och att återinföra ett tak per order, plan eller körning (borttagna i 252);
- juridik utöver avtal och villkor;
- nödstopp;
- att ändra totaltaket (5 000 kr i månaden sedan Tobias beslut 2026-11-08, `budget.manadstak_totalt_sek`, 177 och 255), det enda penningtaket. Det är Tobias ram,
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
   - BK-C: grön obligatorisk CI, full granskning av varje ändrad rad mot krav och risk och mänskligt godkännande av exakt den version som mergas.
     Claude och Codex använder en fristående underagent från byggarens leverantör enligt [gällande kanon](../../../../AGENTS.md).
     För Zeus självbyggen gäller det separata kravet på granskare från en annan leverantör.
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
5 000 kr (Tobias beslut 2026-11-08, ändringslogg b81712af), tills Tobias beslutar annat.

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
- totaltaket, 5 000 kr i månaden (`budget.manadstak_totalt_sek`, Tobias beslut 2026-11-08), det enda penningtaket, för all förbrukning och även
  för Zeus egen cell. Molnets kostnad (avslutade körningar i månaden, och begärda eller startade körningar med sitt
  värsta fall) räknas in i totalen (`zeus_budget_global_total`), så varje grind som prövar taket räknar den. Om Zeus
  egen cell ska stå utanför totaltaket (beslutet 2026-11-05) avgör Tobias;
- skydd mot loopar (eskaleringstrappan, högst två försök och stopp vid samma fel, tids- och stegtaket per försök);
- larm om takten, 500 kr per timme (`zeus.takt_larm_sek_per_timme`). Larmet är bara ett meddelande och stoppar inget;
- nödstoppet;
- att varje anrop reserveras och avräknas i växeln, med klassens tokentak som tekniskt tak för ett anrop;
- Board OS köpspärr för köp (pengar som lämnar Tobias konto, klass C) och de små taken utanför byggvägen (idéanalysens
  tak per idé, 128, v5-kedjan, 167, och modulernas arbetsytebudget); de rör inte byggordrar och ändrades inte av 252.

**Beslut 2026-11-08 (Tobias): totaltaket är 5 000 kr i månaden**, återläst i databasen och ändringslogg `b81712af-0762-407b-b286-8a02f3dfb0c2` (ersätter 255:s 10 000-beslut från 2026-11-07). Inom det har
Codex-ordrarna #603 och #610 tillsammans en egen ram på högst 2 500 kr, och den första piloten, i projektet
Polymorphic, högst cirka 300 kr. Att höja totaltaket är fortfarande klass C.

Zeus egen cell går aldrig till marknaden: den har inga faser efter Bygge och visas som självbygge, inte som projekt
(Tobias 2026-11-05).

## Beslutskön

Beslutskön får bara frågor i BK-B och BK-C. En BK-A-fråga i kön räknas som ett fel. Den stängs med motiveringen
"Zeus beslutade", och beslutet loggas i stället.

"Tystnad är aldrig ett ja" gäller för frågor i BK-B och BK-C. Ett BK-A-beslut väntar inte på något svar. Inte heller annat arbete väntar på ett svar från Tobias (2026-11-19): det som inte kräver hans beslut fortsätter enligt planen, och hans beslut krävs fortfarande för drift-ja, C-listans merge, pengar och mandat. **Ändrat 2026-11-25:** drift-ja
krävs inte för en migration med en återställning som CI har provat och som inte tar bort eller skriver över data
(när mekanismen är mergad, se "När mandatet börjar gälla" i avsnittet "Ändring 2026-11-25: Zeus beslutar själv det som går att ångra" överst).

## Säkerhetsräcken som finns kvar

- **Taken.** Totaltaket är det enda penningtaket och ligger som spärr i databasen (252, i drift sedan 2026-11-07).
  Skyddet mot loopar, larmet om takten och nödstoppet finns kvar för alla (se ovan).
- **Skyddsreglerna F36** (203) på ordern, byggarens kommandon och leveransen. En träff stoppar som förut.
- **Allt kan ångras.** Varje självändring loggas i `zeus_sjalvandring` och kan ångras. Försämras utfallet backar Zeus
  själv.
- **Projektisolering**, nycklar i Vault och, för Zeus självbyggen, att samma leverantör inte både bygger och slutgodkänner gäller som förut.
- **Projektets egna regler** gäller där de är strängare, till exempel ett mandat av typen förslag eller att en
  arbetsyta aldrig får publicera automatiskt.
- **Vid tvekan** väljs den strängare klassen. Det som rör andra människor, pengar som lämnar Tobias konto eller
  rättigheter är aldrig BK-A. **Ändrat 2026-11-25:** Zeus beslutar själv om den första publiceringen av ett projekt,
  trots att den rör andra människor (när mekanismen är mergad, se "När mandatet börjar gälla" i avsnittet "Ändring 2026-11-25: Zeus beslutar själv det som går att ångra" överst).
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
| Första publicering | 081, 143 | BK-A när mekanismen är mergad (ändrat 2026-11-25, se överst); delar i BK-B 2–8 kräver Tobias | 233 (planerad) och publiceringen efter merge i planen 2026-11-25, fas 3 |
| Första pris, betallänk eller betalning från kund | 083, 089 | BK-B | 233 (planerad) |
| Första annons | – | BK-B | 233 (planerad) |
| Första avtal, villkor, personuppgifter eller kontakt med en enskild person | – | BK-B | 233 (planerad) |
| Nycklar och konton (nyckelsidan, Vault) | 034 | BK-C | ingen ändring |
| Destruktiv SQL (SQL-villkoret) | ZEUS-UPPDRAG | BK-C; radering på villkoren under "Radering" blir BK-A när mekanismen är mergad (ändrat 2026-11-25, se överst) | planens åtgärd 1.6, egen PR för radering med säkerhetskopia |
| Utbetalningar, överföringar och bokföring | 083, PLAN (Bokföringsunderlag) | BK-C | ingen ändring |
| Nödstopp | – | BK-C | ingen ändring |
| Totaltaket för projekten (`budget.manadstak_totalt_sek`) | 146, 177, 255 | BK-C | ingen ändring |
| Merge av filer i C-listan | – | BK-C | ingen ändring |

Migration 059 ändras inte i fas 0. Fas 0 ändrar bara dokument. Triggrarna i 059 ändras i en migration i fas 1, som
ännu inte har något nummer.

## Övergången

- Dokumentet gäller från merge.
- Kod som fortfarande frågar ägaren i BK-A-fall ändras i migrationerna 229–233 och 235, och i planens fas 1–3.
- Före pausen den 22 november fick Claude verkställa BK-A-frågor utan Tobias klick, även merge. Claude loggade
  varje sådant beslut med vad, varför och hur det ångras: i `zeus_sjalvandring` där en verkställare finns, annars i
  passposten i `docs/SAMARBETE.md` och på PR:en. Frågan i beslutskön stängs med motiveringen "Zeus beslutade".
- Under övergången gäller BK-B och BK-C fullt ut. En fråga som rör en fil i C-listan, destruktiv SQL, nycklar,
  konton, pengar ut från Tobias konto, nödstoppet eller totaltaket verkställs aldrig utan en människa. **Ändrat
  2026-11-25:** radering av data på villkoren under "Radering" verkställs av Zeus först när mekanismen är mergad (planens
  åtgärd 1.6, se "När mandatet börjar gälla" i avsnittet "Ändring 2026-11-25: Zeus beslutar själv det som går att
  ångra" överst). Tills dess är radering BK-C och verkställs aldrig utan en människa.
