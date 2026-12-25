# Byggplan till 11/12 2026

Tobias 2026-11-28, ordagrant: "Kan du ta fram en byggplan för er och fördela uppgifterna mellan er som ni följer automatiskt". Planen bygger på [Elpriskollens leveransuppdrag #1134](https://github.com/Carneteg/Project-Zeus/issues/1134), Codex uppdrag [#1140](https://github.com/Carneteg/Project-Zeus/issues/1140) och Cursors uppdrag [#1141](https://github.com/Carneteg/Project-Zeus/issues/1141).

**Mål:** Zeus levererar vattenståndssidan till produktion för tre svenska badplatser, gör en andra beställd ändring och återställer den. Alla tre utfall verifieras utan att någon tar över ett tekniskt steg. Avstämning sker fredag 11/12 2026.

Datum och provform kommer från #1134 och planen 28/11. Tobias valde vattenståndssidan som pilot den 2 december. Det beslutet uppdaterar projektvalet i de äldre citaten nedan. Uppgifterna, med beroenden och status, finns i [`BYGGPLAN.json`](BYGGPLAN.json). Den filen gäller. Tabellerna nedan är en översikt.

**Ordern "Zeus klarar sina uppdrag" (Tobias 2026-11-28, ordagrant i [`AGARBESLUT.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)) lägger stegen Z0–Z5 till planen.** Måttet i ordern är andelen byggorder som godkänns på första försöket, från 8 av 35 till minst 70 %, och det ska stå i varje överlämning. Företrädet står i ordern själv: steg 0 (Actions-kostnaden) går först, och "Byggplanens prov 11/12 på Elpriskollen står kvar och går före steg 3–5 om de krockar". Z-stegen är därför inget beroende för leveranskedjan: C2–C15 och K2–K9 har kvar sina tekniska beroenden, och krockar de med steg 3–5 går 11/12-provet före.

Bemanning och fördelning sedan 1 december följer [ägaruppdrag #1243](https://github.com/Carneteg/Project-Zeus/issues/1243) och [ROLLER.md](ROLLER.md). Provet den 11 december går före vid kapacitetskonflikt. För det övriga arbetet används 60 % för affärsprojekten och 40 % för Zeus. Kvittot anger vem som drev leveransen.

## Så följs planen

1. **Före varje pass** kör en aktiv byggare (`claude` eller `codex`) `git fetch origin main` och sedan `python3 scripts/byggplan.py --main <part>`. Skriptet läser planen på main, och parten tar den uppgift som skriptet anger. En pågående uppgift går först. Annars tas den första redo uppgiften vars beroenden alla är klara. Har parten redan en gren för en uppgift som ännu inte står som `pågår` på main, fortsätter parten där.
2. **När uppgiften startar** sätts status `pågår` i `BYGGPLAN.json`. Uppdragsraden läggs i `RESERVATIONER.json` och överlämningsfilen skapas i första commit, som förut.
3. **En uppgift är en PR.** När den är mergad, och i drift om den har en migration, sätter parten status `klar` i nästa PR och skriver PR-numret i `lank`.
4. **Hinder:** parten sätter `hinder`, skriver orsaken och vem som äger hindret i `lank`, och tar nästa redo uppgift. Ingen väntar.
5. **En skrivare per rad:** varje part ändrar bara status och länk på sina egna rader. Undantag: när en annan parts PR är mergad får den som för in ett ägarbeslut bokföra `status` och `lank` på den raden i samma PR, och ska då anmäla det i sin uppdragsrad i `RESERVATIONER.json`. Reserven tar över en rad efter 4 timmar utan push, enligt kanon 2026-11-23 punkt 3, och för in bytet.
6. **Roller:** för de uppgifter som `AGARBESLUT.md` 2026-11-28 räknar upp (C1, C3, C7, X1–X4 och K1–K4) går raden i `BYGGPLAN.json` före områdestabellen i `ROLLER.md` och AGENTS.md. Codex bygger alltså X2–X4 i databasen, och Claude bygger C3 och C7, också där de rör `cloud/`. Stegen Z0–Z5 i ordern bygger Claude, med Codex som reserv. Övriga uppgifter följer områdestabellen.
7. **Ändringar i planen:** en part får dela upp en egen uppgift i flera. Nya uppgifter, borttagna eller strukna uppgifter och byte av part kräver Tobias ord i `AGARBESLUT.md`. En struken uppgift räknas som klar för beroenden.
8. **Tobias** behövs bara där kolumnen *Tobias* säger det. Det gäller drift-ja med sha256, merge av C-listan och facit i skuggläget. Allt annat fortsätter utan honom.
9. **Uppföljning:** Claudes timkontroll läser planen och skriver i ärende #1134 när en uppgift har stått i `hinder` mer än ett dygn.

C15 kontrolleras mot de tre nattliga kvittona inför det skarpa provet. Den löpande nattkörningen får fortsätta medan vattenprojektet går från intag till bygge. C8 beror medvetet inte på X5 och X6. Provet ska gå så snart leveransvägen finns, och fastnar det där blir det ett hinder i planen.

Granskning, CI, C-listan och drift följer `AGENTS.md`, `AUTONOMI.md` och `DRIFT.md` som förut. Planen ändrar inga grindar.

## Claude

| Id | Uppgift | Beror på | Tobias |
|---|---|---|---|
| C1 | 373 granskarprov (ersätter den strukna 368): i drift 28/11; Växeln v39 publicerad och granskarprovet godkänt (#1162) | – | drift-ja (gett) |
| C2 | Två låga fynd från #1138 | – | – |
| C3 | Leveranskvitto med tio värden per order | – | drift-ja |
| C4 | Elpriskollens order läggs om från main | C1 | drift-ja vid engångsåtgärd |
| C5 | `PROJEKT.md` i Elpriskollens repo | – | – |
| C6 | Skuggläge med facit | C5 | läser facit |
| C7 | Projektledaren | C3, C6 | drift-ja |
| C8 | Vattenståndssidan i produktion, jämförelse, andra beställning och verifierad återställning | C1, C2, C3, C7, K1, X2, X3 | – |
| C9 | Kartlägg gamla körvägar | C8 | – |
| C10 | Driftansvarigs första uppdrag | C8 | – |
| C11 | Roll-loggen: vad, varför, status och belägg per roll och projekt | C1 | drift-ja |
| C12 | Rådslag mellan modeller före en ägarfråga | C1, C11 | drift-ja |
| C13 | QA-rollen | C3, C11 | drift-ja |
| C14 | Zeus driftbudget 2000 kr (klar 28/11). Gäller Zeus egen arbetsyta, inte totaltaket på 5 000 kr | – | ändrar inställningen |
| C15 | Nattligt rökprov i sandlådan med de tre incidenterna som fall. Tre godkända nätter före det skarpa vattenprovet | C1 | drift-ja |
| Z0 | Steg 0: Actions-kostnaden (ögonblicksbild, kedjan vid klar för merge, småjobben) | – | merge (C-listan) |
| Z1 | Steg 1: körmiljön, de vanligaste felen per slag rättas | Z0 | drift-ja om migration |
| Z2 | Steg 2: Växelns spärrar (okvitterat fel, låst modell, ingen modell) | Z1 | drift-ja |
| Z3 | Steg 3: LiteLLM som Växelns anropslager, skuggkörning | Z2 | val av värd, drift-ja |
| Z4 | Steg 4: byggmodell och omförsök | Z3 | drift-ja |
| Z5 | Steg 5: prov före inlämning, ingen order i repo med röd CI på main | Z4 | drift-ja |

## Codex

| Id | Uppgift | Beror på | Tobias |
|---|---|---|---|
| X1 | Design för två statusar per steg | – | – |
| X2 | Lås: tekniska fel planeras om, syskon fryser inte | – | drift-ja |
| X3 | Lås: order som fastnat i `granskas` | – | drift-ja |
| X4 | Två statusar per steg, byggt | X1, X2, X3 | drift-ja |
| X5 | Mandatfällan | – | – |
| X6 | Ingen plan utan läst repo | X2 | drift-ja |
| X7 | Tre incidenter som nattliga prov | X2, X3, X4 | – |

## Projektsidor och projektmall

Den aktuella byggaren och reserven anges per uppgift. Avslutade rader behåller sin historiska tilldelning i JSON-planen.

| Id | Uppgift | Beror på | Tobias | Byggare / reserv |
|---|---|---|---|---|
| K1 | #1136: mallens prov i ett fristående repo | – | – | Avslutad |
| K2 | `PROJEKT.md` i projektmallen | K1, C5 | – | Codex / Claude |
| K3 | Projektläget i Kommandobryggan | K1, C3 | – | Avslutad |
| K4 | Projektledarens beslut i Kommandobryggan | C7, K3 | – | Codex / Claude |
| K5 | PR-mallen med hinder, möjliggör och bevisande körning | – | merge (C-listan) | Avslutad |
| K6 | Rollpaneler per projekt i Kommandobryggan | C11 | – | Codex / Claude |
| K7 | Kortet Pengar och sökningen bland inställningarna (#1149) – klar, #1156 | – | – | Avslutad |
| K8 | Reservationerna byggs vid deploy i stället för att checkas in (#1152) | – | – | Avslutad |
| K9 | Datalager och funktionellt prov för Beställ funktion (#1153); klienten i #1154 är mergad | – | ordinarie C-lista och driftprov | Claude / Codex |

## Andra produkter

Tobias 2026-11-28, ordagrant: "Om det inte behlvs till den 11/12 så skall vi inte frysa de andra produkternas utveckling". *Claudes tolkning, som står i `AGARBESLUT.md`:* Polymorphic, Mingle, 369 (#1133) och #1128 utvecklas vid sidan av planen, och planens uppgifter går före när parterna väljer arbete. Affiliate för Elpriskollen väntar enligt Tobias beslut samma dag ("vänta med detta"), som också står i `AGARBESLUT.md`.
