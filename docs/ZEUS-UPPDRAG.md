# Zeus — styrande uppdrag
Version: 2.1
Beslutad av: Tobias Carneteg
Gäller från: 2026-10-16, Europe/Stockholm
Status: läs [gällande AGENTS-kanon](../AGENTS.md), [AUTONOMI](zeus/AUTONOMI.md) och det operativa uppdraget nedan först. v1.3 och tidigare införandeordningar bevaras för spårbarhet, inte för att ge separata budget-, behörighets- eller driftmandat. För installation gäller den aktuella [driftprocessen](zeus/DRIFT.md), inte historiska instruktioner.
Källa: Tobias förtydligande i Claude-chatten 2026-10-16.

**Autonomi från 2026-11-05:** [zeus/AUTONOMI.md](zeus/AUTONOMI.md) gäller före allt i detta dokument där de krockar. Zeus beslutar själv om interna saker inom taken (BK-A). Tobias ja krävs första gången per projekt och kategori när något involverar andra människor (BK-B), och nycklar, konton, destruktiv SQL, nödstopp och höjning av totaltaket kräver alltid en människa (BK-C). Där texten nedan kräver Tobias klick för ett BK-A-beslut gäller AUTONOMI.md.

## Operativ portföljledning från 2026-12-04

Zeus leder ordinarie affärsprojekt som operativ vd: från idé och bedömning, genom produktutveckling, marknad, försäljning, drift och support till nästa verifierade produktförbättring. Varje projektcell har en projekt-vd (projektledare i kod och äldre text) som beställer och samordnar utförandet i sitt P/T-team. Projekt-vd löser lokala hinder inom mandat och rapporterar övriga tekniska hinder till Zeus på samma uppdrag. Zeus avropar behöriga LLM:er via Växeln där omdöme behövs och äger problemlösningen och uppföljningen; tekniska stopp eskaleras inte automatiskt till Claude, Codex eller Tobias. Läs [Zeus operativa mandat](zeus/OPERATIVT-MANDAT.md) och [införande #1334](https://github.com/Carneteg/Project-Zeus/issues/1334). Ägarreserverade beslut och befintliga grindar gäller som förut.

## v2.1 — Sanningskällor, kostnadsosäkerhet och arbetsmandat

Beslutad av: Tobias Carneteg  
Gäller från: 2026-10-26, Europe/Stockholm  
Status: Detta avsnitt ersätter äldre text där reglerna krockar. Historiska ögonblicksbilder är inte körinstruktioner.

### Normativ regel och faktisk drift är olika saker

- `main` beskriver avsedd, granskad version. Produktionens verifierade databas- och deploybevis beskriver vad som faktiskt kör.
- En start kräver att dessa två stämmer med varandra. Vid oklarhet eller driftavvikelse stoppas den berörda kedjan; inget antas vara installerat bara för att det står i ett dokument.
- `supabase/migrations/STATUS.json` är en del av redovisningen men får inte ensam vara bevis för drift. Ett driftkvitto ska innehålla main-commit, migrationsliggare, edge-funktionens versions-/bundle-id och verifieringstid.
- Daterade statusavsnitt flyttas till en genererad driftstatus eller ändringslogg. Styrdokumentet ska i första hand innehålla långlivade regler.

### Fail-closed kostnadsredovisning och modellväxling

Alla kostnadsbärande tokenfält, inklusive cacheläsning och cacheskrivning, måste vara icke-negativa safe integers. För OpenAI-format får cached tokens inte överstiga prompt tokens.

| Tillstånd | Obligatorisk åtgärd |
|---|---|
| Avvisat före leverantörsanrop | Får nollavräknas och falla vidare först när nollavräkningen är varaktigt sparad. |
| Leverantör kan ha påbörjat arbete, timeout eller tvetydigt svar | Behåll reservationen, stoppa och gör ingen fallback. |
| Bokföring eller metadatauppdatering misslyckas efter leverantörsanrop | Behåll reservationen, returnera fel och gör ingen fallback. Databasfelet får inte döljas som framgång eller nollkostnad. |
| Explicit leverantörssvar som bevisar att inget debiterbart arbete utförts | Fallback får ske först efter lyckad nollavräkning och endast när leverantörens kontrakt stödjer slutsatsen. |
| Lokal eller global budgetspärr | Stoppa hela kedjan; välj inte en annan modell. |
| `stop_reason=max_tokens` | Markera ofullständig leverans, stoppa automatisk fortsättning och kräv riktad uppföljning. |

Okänd kostnad är aldrig noll. Ett omförsök eller modellbyte får aldrig ske om det kan skapa dubbeldebitering.

### Ägarskap och oberoende granskning

Ägarskap knyts till filområde, kapabilitet och ändringens risk — inte till ett permanent agentnamn. Den som skriver en säkerhets-, budget-, databas- eller exekveringsändring får inte ensam slutgranska den. En oberoende granskare ska kontrollera exakt commit och redovisa blockerande respektive icke-blockerande fynd.

### Stående arbetsmandat

Följande får genomföras utan en ny fråga: läsning, felsökning, tester utan externa sidoeffekter, arbete på separat branch, draft-PR, dokumentation och reversibla kodändringar inom ett redan beställt uppdrag. Mergade icke-destruktiva migrationer följer det särskilda driftsättningsvillkoret nedan.

Följande förblir hårda ägargrindar: destruktiva produktionsändringar, höjning av projektens totaltak, nya konton och hemligheter, pengar som lämnar Tobias konto och filer i C-listan (BK-C), samt första avtal och första externa kommunikation per projekt och kategori (BK-B). Merge till `main` av icke-destruktiva ändringar och budget inom cellens och planens ram är BK-A enligt [zeus/AUTONOMI.md](zeus/AUTONOMI.md) (ändrat 2026-11-05).

### Kommandobryggans statuskontrakt

Gränssnittet ska visa projektstatus, körbarhet och senaste körningsresultat separat. Om agenten är offline, repo saknas eller preflight fallerar ska omkörning vara blockerad och primär åtgärd leda till rotorsaken. Kostnad visas som 0 endast när det finns bevis för att inget debiterbart leverantörsanrop skedde; annars visas reserverad eller okänd kostnad.

---

## v2.0 — Målet: från idé till försäljning

### Målet
Tobias beslut den 1 december 2026 sätter självständig projektstyrning och verifierad leverans i centrum. Zeus håller reda på vad som återstår per projekt, hanterar tekniska hinder inom mandatet och återupptar arbetet efter avbrott. Varje leverans bedöms mot projektets godkända krav. [Ägarbeslut](zeus/AGARBESLUT.md#portföljens-mål-2026-12-01)

Zeus hämtar och tar emot idéer som Tobias godkänner. När en idé är godkänd sköter Zeus allt: produktbygge, marknadsföring och försäljning.

Ändrat 2026-12-01 (Tobias: "uppdatera och ändra till att zeus skall lösa blockers av teknisk grund själv men affärsbeslut som skall eskaleras till mig"): tekniska blockers löser Zeus själv och lämnar aldrig till Tobias; affärsbeslut (mål, målgrupp, prioritering, väsentlig omfattning, pris, budget, kostnader, externa åtaganden) eskaleras beslutsfärdiga med alternativ, konsekvenser och rekommendation. Se kanon 2026-12-01 i [AGENTS.md](../AGENTS.md).

### Flödet
1. **Idéer:** Zeus bevakar själv varje vecka (schemat Idébevakning, måndag) och lägger 3–5 idékort. Tobias kan också lägga en idé själv. Dessutom går Zeus varje dag igenom GitHubs mest populära och snabbast växande projekt och lägger upp till 3 med hög affärspotential (schemat GitHub-bevakning, 075). Licensen står i kortet och vägs av skills och The board. Ett idékort har problem, målgrupp, efterfrågan (belägg med källor när de finns; krävs inte för ägarens egna underlag (idéunderlag), ägarbeslut 2026-11-24 och 2026-11-28), konkurrenter, intäktsmodell, kostnad, risker och stoppvillkor. För ägarens egna underlag (idéunderlag) fyller Zeus i saknade affärsfält som märkta antaganden. Ändrat 2026-12-01: belagd efterfrågan krävs inte längre för ägarens egna underlag (idéunderlag), och Zeus märker sina utkast som antaganden (migration 385, [zeus/AGARBESLUT.md](zeus/AGARBESLUT.md)).
2. **Analys, alltid:** varje idé analyseras av rådets skills (alla aktiva skills), sedan Domaren och sist The board. Det gäller alla idéer, även Tobias egna. The board körs som ett eget steg i Zeus med The boards instruktioner (skill the-board). Rekommendationerna är aldrig ett godkännande.
3. **Tobias beslutar:** godkänn, avslå eller mer research. Ett godkännande gäller The boards senaste utlåtande och anger budget per post (bygge, verktyg, annonser, utskick) och mandat. Mer pengar eller nya handlingar kräver ett nytt godkännande. Ändrat 2026-11-05: Zeus beslutar om interna idéer och projektstarter själv inom totaltaket (BK-A), och Tobias ja krävs första gången projektet involverar andra människor (BK-B, [zeus/AUTONOMI.md](zeus/AUTONOMI.md)).
4. **Efter godkännandet** får Zeus utan att fråga igen, inom mandatet och budgeten:
   - bygga produkten och publicera sajt och produkt;
   - marknadsföra organiskt (sidor för sökmotorer, inlägg och nyhetsbrev till folk som själva har anmält sig);
   - köpa annonser inom annonsbudgeten;
   - sälja och ta betalt, och svara kunder;
   - kalla utskick till företag inom utskicksbudgeten (efter Tobias granskning av första omgången).
5. **Uppföljning:** varje projekt får en veckorapport mot budget och stoppvillkor. Zeus stoppar själv ett internt projekt som inte når sitt mål och loggar beslutet (BK-A, ändrat 2026-11-05).

### Historik: driftsättning av mergade migrationer (2026-10-19)

> Historiskt förfarande. Följ aktuell [driftprocess](zeus/DRIFT.md), [AGENTS-kanon](../AGENTS.md) och [AUTONOMI](zeus/AUTONOMI.md). Listan nedan återger den dåvarande ordningen och ska inte användas som instruktion för direktskrivning i produktion.

Då gällde följande villkor för Claude och ChatGPT/Codex:
1. **Mergad:** migrationen är mergad till main, av Tobias eller av Zeus enligt BK-A i [zeus/AUTONOMI.md](zeus/AUTONOMI.md) (ändrat 2026-11-05). Den som installerar använder exakt filen från merge-commiten och jämför den med den granskade versionen.
2. **Grön CI:** alla kontroller är gröna på den commit som mergades.
3. **Inte destruktiv:** migrationen tar inte bort eller skriver över befintlig data. DROP, DELETE eller TRUNCATE mot riktiga rader, UPDATE av befintliga rader, ALTER … DROP och omdöpning av kolumner eller tabeller räknas som destruktivt. Sådana migrationer följer SQL-villkoret: visad SQL, torrkörning och Tobias uttryckliga ja. Följande räknas inte som destruktivt:
   - ord som DELETE inuti funktionskroppar eller triggerspärrar, som inte körs vid installationen;
   - nya objekt;
   - `create or replace` av funktioner och vyer;
   - nya rättigheter som stänger åtkomst;
   - ändrat värde på en inställningsrad som loggas i `zeus_sjalvandring` med det gamla värdet och kan ångras (2026-11-05, [zeus/AUTONOMI.md](zeus/AUTONOMI.md)). Det gäller inte inställningarna i BK-C.
4. **Torrkörning först:** torrkörningen görs i produktion, i ett yttre block som rullas tillbaka. Den ska ge gröna självtester, och efteråt kontrolleras att inget blev kvar.
5. **Kontroll efteråt:** installationen görs med `apply_migration`. Därefter kontrolleras att den lagrade SQL-texten har samma sha256 som filen, självtesterna körs och säkerhetsrapporten läses.
6. **Bara en installerar:** Claude och Codex installerar aldrig samtidigt. Den som börjar skriver det i chatten först.
7. **Redovisning:** utfallet rapporteras direkt efteråt, och `STATUS.json` uppdateras i en PR.

**Stoppa och fråga Tobias** om något av följande händer:
- ett självtest fallerar;
- säkerhetsrapporten får en ny typ av fynd, eller en ny inloggat anropbar funktion utan ägarvakt;
- den lagrade SQL-texten skiljer sig från filen;
- migrationen kräver något utanför villkoren, till exempel budget, mandat, molnaktivering, nya konton eller hemligheter.

Ändringar av mandat, totaltaket och molnaktivering gör Tobias som förut. Merge till main och budget inom cellens och planens ram följer beslutsklasserna i [zeus/AUTONOMI.md](zeus/AUTONOMI.md). SQL-villkoret gäller oförändrat för allt som tar bort eller skriver över data.

### Gränser som ligger kvar
- Bara Tobias höjer totaltaket (BK-C). Inom totaltaket fördelar Zeus budget och startar interna projekt själv (BK-A, [zeus/AUTONOMI.md](zeus/AUTONOMI.md), ändrat 2026-11-05).
- Konton och domäner skapar Tobias själv, en gång per tjänst (BK-C). Zeus får nycklarna via nyckelsidan. Avtal och villkor följer BK-B: Tobias ja första gången per projekt, och kräver avtalet ett nytt konto är det BK-C ([zeus/AUTONOMI.md](zeus/AUTONOMI.md)).
- Zeus utger sig aldrig för att vara en annan person eller ett annat företag och skriver inga påhittade omdömen.
- **Kalla utskick (Tobias beslut 2026-10-16, migration 077):** Zeus får skicka uppsökande mejl när projektets mandat innehåller `utskick` och har en utskicksbudget. Reglerna ligger som spärrar i databasen:
  - bara juridiska personer och deras jobbadresser, aldrig privatpersoner eller enskilda firmor;
  - varje mejl har avsändarens namn, företag och postadress, och en avregistrering som gäller direkt;
  - en gemensam spärrlista som aldrig töms, ett dagstak per kampanj (start 10, högst 50) och budgeten i mandatet;
  - Tobias granskar målgruppen och de tre första mejlen en gång per projekt; därefter sköts utskicken automatiskt inom mandatet;
  - utskick går från en separat utskicksdomän, aldrig från Tobias huvuddomän, och via en leverantör vars villkor tillåter B2B-utskick;
  - laglig grund är berättigat intresse (B2B); mottagare som inte svarar avidentifieras efter 6 månader, och den rensningen godkänns av Tobias enligt SQL-villkoret.
- Intäkter tillhör Tobias. Zeus flyttar aldrig pengar från kontot. Utbetalningar och återbetalningar går via Tobias (BK-C).
- Ändringar i Zeus egen kod mergar Zeus enligt villkoren för BK-A i [zeus/AUTONOMI.md](zeus/AUTONOMI.md). Ändringar i Zeus regler och i AUTONOMI.md kräver Tobias klick. Produktens egen kod publicerar Zeus inom mandatet; första offentliga publiceringen är BK-B.
> **Historik om budget:** De tidigare beloppen och cellundantaget i migrationerna 177/235 ger inget aktuellt spenderingsmandat. Läs gällande projektmandat, budgetspärrar och [AUTONOMI](zeus/AUTONOMI.md). Ägarens tidigare beslut återges nedan för spårbarhet.

<details>
<summary>Historiska belopp och cellregler från migration 177/235</summary>

- **Zeus egen cell har inget penningtak** (Tobias 2026-11-05: "Zeus är det viktigaste av allt så det har obegränsat tak av pengar. Den är ju hjärnan."). Det genomförs i migration 235. Kvar för Zeus finns skydd mot loopar, larm om takten (500 kr per timme, bara ett meddelande) och nödstoppet. Tills 235 är i drift ligger spärren för arbetsytan zeus kvar.
- **Projektens tak:** totaltaket 2 500 kr i månaden (Tobias 2026-10-29, migration 177) och de andra penningtaken gäller projekten. Uppdelningen zeus 1 500 kr och projekt 1 000 kr från 177 ersätts av 235. Där texten nedan anger 500 kr i månaden gäller detta.

</details>
- Nödstopp, budgettak som databastriggers, SQL-villkoret och hemligheter i Vault gäller som förut.

### Vad som ändras i v1.3
- A1 (Zeus bygger bara det Tobias beställer) och A4 (inga egna starter) ersätts av flödet ovan. Från 2026-11-05 startar Zeus interna projekt själv efter analysen (BK-A, [zeus/AUTONOMI.md](zeus/AUTONOMI.md)).
- B2: bevakningen är påslagen igen som veckobevakning av idéer. Självständig sökning efter nya skills är fortfarande pausad.
- A5 och B9: budgeten per projekt är inte längre begränsad till Zeus 500 kr. Den sätts av Tobias vid godkännandet.

### Genomförande
- **Steg 1 (migration 073/074, worker och kontrakt):** idéer, analys med skills, Domaren och The board, godkännande med budget och mandat, och veckobevakningen. Kommandobryggans vy "Idéer att godkänna" byggs av ChatGPT mot kontrakten `zeus_ide_status`, `zeus_ide_skapa`, `zeus_ide_godkann` och `zeus_ide_besluta`.
- **Steg 2–5 och uppföljningen (migration 081–084, Tobias beslut 2026-10-17):** koden är byggd. Projekten byggs i ett gemensamt repo (zeus-produkter, en mapp per projekt) och publiceras på Vercel under underdomäner. Projektens kostnader ligger utanför Zeus tak på 500 kr; byggbudgeten är taket per projekt. Kontona och stegen för Tobias: `docs/projekt/INSTALLATION.md`. Vyn: `docs/specs/PROJEKTVY.md`.
- Ursprunglig plan, steg för steg när Tobias har skapat respektive konto:
  - 2: bygge och publicering (Vercel/Shopify och domän);
  - 3: försäljning (Stripe och supportadress);
  - 4: organisk marknadsföring (konton i sociala medier och e-posttjänst);
  - 5: annonser (annonskonto med kontotak);
  - 6: kalla utskick (migration 077/078 och granskningen nu; dataleverantör och utskicksleverantör när Tobias har skapat kontona). Spec: `docs/specs/UTSKICK.md`.

---

# Historik: uppdrag v1.3

Version: 1.3
Beslutad av: Tobias Carneteg
Gäller från: 2026-10-12 kl. 16:12, Europe/Stockholm
Status: B1–B12 är godkända av Tobias 2026-10-12 kl. 16:54 Europe/Stockholm, med SQL-villkoret nedan. Godkänd betyder inte genomförd.
Källa: Tobias uttryckliga instruktion i ChatGPT, 2026-10-12. v1.3: Tobias förtydligande i Claude-chatten samma dag (avsnitt F).

## Företräde och genomförandevillkor
Detta uppdrag ersätter tidigare uppdrag, mål, passanteckningar och instruktioner där de krockar. Det gäller även äldre beskrivningar i PLAN, ROADMAP, BOARD_OS, specar, CLAUDE och LESSONS. Historiken behålls som historik.
Tobias har godkänt B1–B12 inklusive kravet på skills, granskningsronder och The boards slutbedömning före hans bygggodkännande. Befintlig ansvarsfördelning med Claude och krav på test/granskning gäller fortsatt. Godkännandet är inte ett undantag från följande SQL-villkor.
Modellväxeln är en kärnfunktion och prioriteras i den föreslagna omställningen. Befintliga säkerhets- och godkännanderegler gäller fortsatt.


### Bindande SQL-villkor — ägarbeslut 2026-10-12 kl. 16:54

Databasändringar som tar bort eller skriver över data (DROP, DELETE, TRUNCATE, UPDATE utan WHERE) får aldrig köras direkt mot produktion. Visa först exakt SQL, testa på en Supabase-branch och gör en torrkörning, och be sedan Tobias om uttryckligt produktionsgodkännande. B1–B12-godkännandet ersätter inte det godkännandet. Även ett riktat kommando med WHERE ska prövas mot villkoret om det skriver över befintliga data; WHERE är inte i sig ett undantag. Ett ändrat värde på en inställningsrad som loggas i `zeus_sjalvandring` med det gamla värdet och kan ångras räknas inte som att skriva över data (2026-11-05), utom för inställningarna i BK-C enligt [zeus/AUTONOMI.md](zeus/AUTONOMI.md). Testresultat och torrkörning ska redovisa berörda rader/objekt, historik som bevaras och hur återställning görs. Ändras SQL efter granskningen krävs ny kontroll. Ingen sådan ny produktionsändring har körts efter detta beslut.

## A. Tobias nya riktning
1. Uppdrag: Zeus är ett leveranssystem. Zeus bygger de lösningar Tobias beställer – sömlöst, automatiskt och med AI – från beställning till färdig leverans.
2. Modellval: Tobias kopplar in olika AI-modeller via API-nycklar. För varje uppgift väljer Zeus det mest prisvärda alternativet som ändå löser uppgiften effektivt. Kostnad, kvalitet och tid vägs ihop. Modellväxeln blir därmed en kärnfunktion och ska prioriteras.
3. Förslagsgranskning: Innan något byggs utvärderar Zeus Tobias förslag med sina skills (rådet): genomförbarhet, kostnad, intäktspotential och risker, med en rekommendation – kör, justera eller stoppa. Inget byggs innan Tobias har godkänt utvärderingen. (Ersatt 2026-11-05: interna byggen är BK-A i [zeus/AUTONOMI.md](zeus/AUTONOMI.md).)
4. Idéer som förslag, inga egna starter (ändrad i v1.3, avsnitt F; ersatt 2026-11-05 av [zeus/AUTONOMI.md](zeus/AUTONOMI.md), där Zeus startar och stoppar interna projekt själv): Zeus får föreslå idéer och utreda dem själv, inom Zeus budget. Zeus får aldrig själv starta ett projekt eller ett bygge, och självständig sökning efter nya skills är fortfarande pausad. Allt som ska byggas går via rådets utvärdering och Tobias godkännande. Fokus är att leverera till Tobias.
5. Mål och budget: Systemet ska sömlöst generera intäkter till Tobias. Vissa uppdrag får en egen budget som Tobias sätter; Zeus håller sig inom den och redovisar förbrukning mot resultat. Befintliga godkännanderegler gäller fortsatt: pengar utöver budget, avtal, konton, publicering och externa meddelanden går via Tobias.

### Tillämpning för Claude och ChatGPT
- Rådet lämnar en rekommendation; det är aldrig ett bygggodkännande. En rekommendation kör får inte starta byggaren.
- Ett godkännande ska höra till den konkreta, versionerade utvärderingen och dess omfattning/budget. Ändrad omfattning eller budget kräver ny prövning.
- Research som behövs för en beställd utvärdering eller leverans ska vara knuten till den beställningen och dess mandat/budget. Egen idéutredning (v1.3) är tillåten inom Zeus 500 kr-tak och ger ingen rätt att starta projekt, bygga, tilldela budget eller agera externt.
- Intäktspotential är ett antagande tills den är belagd. Målet att skapa intäkter är inte ett löfte om en viss vinst; faktisk intäkt och faktisk kostnad ska redovisas separat.
- En budget är inte en generell fullmakt för avtal, konton, publicering eller externa meddelanden. Befintliga ägargrindar ska behållas.
- Inga nya skills ska sökas upp självständigt. Använd ägarens valda, granskade skills.
- Projektspecifika regler och isolering gäller fortsatt där de inte krockar med detta uppdrag.


## Särskilda ägarbeslut och förtydligande — 2026-10-12

### Beslutsacceleratorn avslutas
Projektet Beslutsaccelerator — beslutsunderlag + övertygelsepaket startades av styrelsen på eget initiativ och passar inte leveransuppdraget. Det ska avslutas, tas bort från aktiva projekt och frigöra sin plats. Projektraden, uppdragen och kostnadshistoriken ska bevaras för redovisningen. Beslutet föregick det samlade B1–B12-godkännandet.

### Budget för hela Zeus
500 kr per månad är det samlade taket för hela Zeus, inklusive utvärdering, granskningsronder, modellkostnader, omförsök och köp. Projekt- och uppdragsbudgetar sätts uttryckligen av Tobias, är rörliga och har standard 0 kr. Vissa projekt får ingen budget alls. Summan av tilldelade projektbudgetar får aldrig överstiga 500 kr. En arbetsytebudget är inte automatiskt en projektbudget eller ett bygggodkännande. Ingen agent får tilldela pengar på eget initiativ. Alla aktiva visningar och regler som fortfarande anger 2 000 kr som Zeus månadstak ska rättas. Historisk redovisning bevaras. B9 är nu godkänd, med SQL-villkoret och befintlig backendgranskning.

### Beställningsrutan ska leda till utvärdering före bygge
Tobias pekar på rutan ”Vad ska Zeus göra?” och knappen ”Skicka till Zeus”. Den får inte gå direkt till bygge. Det önskade flödet är:
1. Registrera förslaget som underlag för utvärdering, utan byggstart.
2. Låt relevanta, granskade skills utvärdera genomförbarhet, kostnad, intäktspotential och risker.
3. Genomför granskningsronder med dokumenterad kritik, revidering och kvarstående frågor. Ronderna ska ha en budget och ett stoppvillkor; inget oändligt AI-arbete.
4. När slutversionen av förslaget/utvärderingen är klar, lämna just det versionerade underlaget till The board för en sista assessment och rekommendation: kör, justera eller stoppa.
5. Presentera slutversionen och The boards bedömning för Tobias. Bygge får starta först när Tobias uttryckligen godkänt den versionen, omfattningen och budgeten. Justering återgår till granskning; stopp innebär ingen byggstart.

The board är Tobias separata Claude-projekt och ska hållas åtskilt från Zeus Board OS. Ingen automatisk överföring av hela Zeus-repot eller blandad historik införs. Överlämningen gäller det slutliga förslagsunderlaget enligt Tobias instruktion; extern integration, konton eller meddelanden kräver hans godkännande. The boards rekommendation ersätter aldrig Tobias godkännande. Det tekniska flödet och UI-ändringen är godkända inom B7/B10; de är ännu inte implementerade.

## B. Godkänd ändringslista — genomförs under SQL-villkoret
Underlaget är senaste main d7b2cce samt läskontrollen av Zeus drift kl. 16:05 den 12 oktober. Under dokumentationspasset tillkom Claudes post om att 049/050 är i drift; den bevaras och är inte en ändring utförd i detta pass. Driftstatus är en ögonblicksbild, inte en ny inställning. Listan togs fram som förslag och är nu godkänd. Kolumnen Nuvarande läge är den ursprungliga ögonblicksbilden; den betyder inte att varje åtgärd redan är utförd.

| ID | Område | Nuvarande läge | Föreslagen åtgärd efter godkännande | Klart när |
|---|---|---|---|---|
| B1 | Styrelsecykel och självstart | Måndag 09:00 är aktivt schema. Board OS kan skapa projekt och dela ut egen research. | Pausa den gamla styrelsecykeln och stoppa självstart/egen uppdragsgenerering även i dispatcher och verktygsmandat. Behåll historiken. | Inga projekt eller uppdrag startar utan koppling till Tobias beställning och tillämpligt godkännande. Ersatt 2026-11-05: interna starter är BK-A i [zeus/AUTONOMI.md](zeus/AUTONOMI.md). |
| B2 | Bevakning och egna skills | Gamla Market Scout-, morgonbrief-, retro-, marknadssyntes- och knowledge-lint-scheman finns men var avstängda vid kontrollen. | Behåll dem avstängda; ta bort självständig skill-sökning. v1.3: idéförslag och egen utredning av idéer är tillåtna inom Zeus budget, men leder aldrig själva till projekt- eller byggstart. | Inget schema eller agentverktyg återaktiverar egen bevakning eller skill-jakt. |
| B3 | Elprisuppdraget i felkön | Affiliate-/prisresearch misslyckades med Playwright Sync/async-felet. En rad i felkön. | Kör inte om uppdraget. v1.3, Tobias beslut: det blir ett idéförslag som rådet kan utvärdera när Tobias startar det. | Inget gammalt autonomt researchuppdrag körs om av misstag. |
| B4 | Befintliga projekt och publiceringsflöden | Elprisjämförelse och Beslutsaccelerator är aktiva i validering. Elpris har ett tidigare begränsat publiceringsmandat. | Inventera ursprung och mandat. Parkera egna initiativ tills Tobias beställer dem. Bevara material; radera inte. Stäm av elprisets automatiska publicering mot uttryckligen godkänt mandat. v1.3, Tobias beslut: den dagliga elprispubliceringen behålls som tidigare godkänd och utvidgas inte. | Varje fortsatt projekt/flöde har spårbar beställning och tydligt mandat; inga gamla mandat utvidgas. |
| B5 | Veckomemo | Söndag 19:00 är aktivt, med gammalt portfölj-/styrelsefokus. | Skriv om till leveransrapport: beställningar, leveranser, blockerare, budgetutfall och resultat. Pausa det gamla memot tills den nya omfattningen är godkänd. | Rapporten följer leveranssystemet och skapar inga nya initiativ. |
| B6 | Modellväxeln — kärnfunktion, högsta byggprioritet | Zeus-budgeten var 500 kr/mån. Växeln var inte driftsatt och hade 0 loggade anrop; workern använder sin äldre modellväg. | Slutför och driftsätt växeln efter godkänd plan. Alla betalda modellsteg går via samma budgetkontroll och loggning. Välj modell utifrån kvalitet, faktisk kostnad och tid, med provuppgifter och tydliga fallbackregler. | Ett godkänt testuppdrag går genom växeln; uppmätta tokens/kostnad/tid och kvalitet loggas; budgetöverskridande och saknad budget stoppas. |
| B7 | Rådet och bygggodkännande | Rådets kontrakt, skills och workerstöd finns. Enligt senaste SAMARBETE är 049/050 nu i drift; inga råd har startats. Kommandobryggans rådsvy och den nya bygggodkännandespärren återstår. Manuell start är beslutad. | Anpassa rådet till granskning av beställningar. Redovisa genomförbarhet, kostnad, intäktspotential och risker. Inför ägarens uttryckliga godkännande av utvärderingen före bygge, med spärr i backend. Mappa befintligt VÄNTA till komplettering utan byggstart. | Kör, justera eller stoppa visas; inget bygge kan starta enbart på rådets rekommendation. |
| B8 | Beställning till leverans | Uppdragskö, worker, rapporter, lås, omförsök och felkö finns; en sammanhållen beställningsprocess saknas. | Bygg spårbar process: beställning → utvärdering → inväntar godkännande → bygge → tester → leverans → uppföljning. Koppla krav, artefakter, tester och leveranskvitto till samma beställning. | Tobias kan följa en godkänd beställning hela vägen till en granskbar, verifierad leverans. |
| B9 | Budget per uppdrag | Arbetsytebudget och övergripande tak finns; per beställning behövs sammanhållen budgetkontroll. | Lägg till beställnings-/uppdragsbudget, kostnadsreservation, faktisk förbrukning och kostnad även för omförsök. Behåll överordnade tak och ägargrindar. | Systemet stoppar före överskridande och visar budget mot leverans/resultat. Saknad budget får inte ersättas med fri kostnad. |
| B10 | Kommandobryggan | Fem vyer finns, men delar visar gamla affärsprojekt, styrelseverktyg och portföljgrindar. | Behåll de fem vyerna men rikta dem mot beställningar och leveranser. Inför Skicka för utvärdering, Godkänn utvärdering, Ändra och Stoppa. Visa rådets utlåtande, krav, budget, nästa steg och leveransfiler. Dölj fristående idétratt/egen projektstart. | UI:t visar skillnaden mellan rekommendation, bygggodkännande och separat godkännande av extern åtgärd. |
| B11 | Styrdokument och gamla mål/grindar | PLAN, ROADMAP, BOARD_OS och äldre instruktioner utgår delvis från autonom portfölj och intäktstrappa. | Efter godkännande uppdateras dessa mot uppdragsnoten. Gamla ekonomiska mål får inte utlösa egna projektstarter. Definiera leveransmått och budgetutfall; historik behålls. | Ingen aktiv instruktion ger Zeus rätt till egna initiativ i strid med uppdraget. |
| B12 | Teknisk drift och genomförandefel | En PC-worker är online. Molnexekveraren är inte aktiv. Nattliga självtester finns; 039 återstår. | Behåll tekniska kontroller, nödstopp, nyckelskydd och ensam exekverare. Rätta Playwright-felet och verifiera leveransverktygen efter godkänd plan. Molndrift och 039 planeras separat; aktivera inget i detta pass. | Tilldelade uppdrag kan köras tillförlitligt; två exekverare kan inte ta samma kö och fel ger tydliga besked. |

### Föreslagen ordning efter godkännande
1. Stoppa gammal autonom uppdragsgenerering och hantera redan skapade initiativ (B1–B5).
2. Prioritera modellväxeln och budgetkontrollen tillsammans med rådets godkännandespärr (B6, B7, B9).
3. Koppla ihop den verifierbara leveransprocessen, UI:t och styrdokumenten (B8, B10, B11).
4. Genomför nödvändiga tillförlitlighetsfixar utan att tappa befintliga driftspärrar (B12).

## C. Genomfört i det ursprungliga dokumentationspasset (v1.0)
- Den nya riktningen har skrivits som denna uppdragsnot och länkats överst i SAMARBETE.
- Ändringslistan har tagits fram för Tobias godkännande.
- Bara dokumentation har ändrats. Inga scheman, driftinställningar, budgetar, API-nycklar, uppdrag, migrationer eller publiceringar har ändrats eller körts.
- Scheman som fortfarande är aktiva är INTE tekniskt pausade av denna not. De föreslagna pausningarna kräver Tobias godkännande enligt B.

## D. Status efter de särskilda besluten (v1.1)
- Beslutsacceleratorn är markerad dödad/Avvecklat i drift, med stängningsdatum och stoppad försäljning. Ingen projektrad eller kostnad har raderats.
- Driftinställningen boardos.manadstak_sek är ändrad från 2 000 till 500 kr.
- Befintliga arbetsytebudgetar summerar till 500 kr. Projektbudgetar och en atomisk databasspärr för summan är ännu inte implementerade; Claude behöver granska backendändringen enligt SAMARBETE. Detta är en kvarstående lucka, inte en genomförd spärr.
- Granskningsronder och The boards slutbedömning är dokumenterade krav. De är ännu inte införda i beställningsrutan.

## E. Genomförandestatus och exakt tidigare SQL (v1.2)

- Veckomemo och styrelsecykel är avstängda (enabled=false), verifierat 2026-10-12. Inga pending/claimed/running/waiting_approval-uppdrag finns från dem. Historik och schemadefinitioner finns kvar.
- B1:s stopp i dispatcher/agentmandat och B5:s nya leveransrapport är fortfarande utvecklingsarbete. Schemapausen gör inte hela B1/B5 färdiga.
- B6–B10:s nya backendflöde, atomisk budgetfördelning och UI-kontrakt är inte i drift. Claude ansvarar för backend/kontrakt; ChatGPT ansvarar för UI efter granskade kontrakt. Ingen rekommendation eller denna omställningsplan får fungera som bygggodkännande för Tobias framtida beställningar.
- Följande riktade UPDATE kördes när Beslutsacceleratorn avslutades, före det nya SQL-villkoret. Kommandot ändrade bara den utpekade aktiva projektraden; ingen rad raderades:

```sql
update board_projects set status='dödad', phase='Avvecklat', phase_since=now(), closed_at=coalesce(closed_at,now()), sales_paused=true, pause_reason='Ägarbeslut 2026-10-12: styrelseinitierat projekt passar inte Zeus leveransuppdrag.', next_action='Avslutat av Tobias. Ingen fortsatt aktivitet; kostnadshistorik bevaras.', waiting_on_owner=false where id='81284d89-6393-4caa-99ec-d2c3fe520b57' and status='aktiv' returning id,status,phase,closed_at;
```

## G. Genomfört 2026-10-13/14 (Claude)
- B2: verifierat 2026-10-14. Alla tio gamla scheman är avstängda, och bara ägaren kan ändra ett schema (038; självtestet går varje natt). Inget agentverktyg söker skills eller bevakar marknaden; `propose_skill` och `record_signal` fälls gratis. Ett test låser detta (`tests/test_uppdrag_b2_b11.py`).
- B4: verifierat 2026-10-14. Det enda projektet som finns kvar är Beslutsaccelerator (dödad/Avvecklat). Elpris och dess publicering är borttagna, och det finns inga aktiva uppdrag eller publiceringsflöden. Inga gamla mandat finns kvar att utvidga.
- B11: agentens egen instruktion säger nu leveransuppdraget i stället för "a board that builds businesses". Verktygstexterna uppmanar inte längre till projektstart, och styrelsens mall för bygge är borttagen. README, OPERATIONS, BOARD_OS, ROADMAP och PLAN har en ruta om att de är underordnade uppdraget. Taket i OPERATIONS är rättat till 500 kr. PLAN har nu leveransmått, och intäktstrappan får inte utlösa starter.
- B12: Playwright-felet rättat. Webbläsarverktygen körs i en egen tråd utan asyncio-loop, och ett webbläsarfel blir ett svar till agenten i stället för ett fällt uppdrag. Detaljer i SAMARBETE.

## F. Tobias förtydligande i Claude-chatten — 2026-10-12, efter v1.2

Tobias svar på Claudes frågor om B1–B12. Där de krockar med tidigare text i detta dokument gäller dessa.

1. **Idéer (A4, B1–B2):** Zeus ska kunna föreslå idéer och utreda dem själv (Tobias val: "Föreslå och utreda själv"). Det ersätter förbudet mot egen idéjakt och research i v1.0–v1.2.
   - Fortfarande gäller: Zeus startar aldrig själv ett projekt eller ett bygge; allt som byggs kräver rådets utvärdering och Tobias uttryckliga godkännande av den versionen och budgeten. (Historik: ersatt 2026-11-05 av [zeus/AUTONOMI.md](zeus/AUTONOMI.md), där interna starter är BK-A.)
   - Utredningen räknas mot Zeus samlade tak på 500 kr i månaden; ingen agent tilldelar projektbudget.
   - Självständig sökning efter nya skills är fortfarande pausad.
   - Schemapausen för veckomemo och styrelsecykel (avsnitt E) står kvar tills Tobias bestämmer annat.
2. **Elprisuppdraget i felkön (B3):** körs inte om; det blir ett idéförslag som rådet kan utvärdera när Tobias startar det.
3. **Elprisets dagliga publicering (B4):** behålls som tidigare godkänd och utvidgas inte.
4. **Modellväxeln (B6):** 500 kr i månaden gäller som tak, i linje med avsnittet om Zeus samlade budget. En Anthropic-nyckel för zeus finns redan i Vault.
5. **Tidskänsliga scheman:** Tobias bad ChatGPT hantera dem; enligt avsnitt E är veckomemo och styrelsecykel avstängda.

För B1 betyder det tekniskt: spärren i dispatcher och verktygsmandat stoppar egen projektstart och byggstart, men inte idéförslag (idétratten) och idéutredning inom budget.


### Tobias beslut 2026-10-21: förvald projektbudget och tydlig stoppstatus

För nya projekt är standardbudgeten 500 kr totalt om Tobias inte anger annat. Formuläret förväljer 500 kr bygge och 0 kr för verktyg, annonser och utskick; fördelningen kan ändras före godkännande. Befintliga beslut och budgetsummor skrivs inte över. Detta höjer inte Zeus gemensamma månadstak och ger inget nytt mandat. Status dödad visas som Stoppat, aldrig som en färdig leverans; ett stoppat projekt får inte en grön klar-indikator. Bilden visar två olika projekt med samma namn, ett stoppat och ett aktivt, båda med misslyckat bygge. Ingen omstart eller sammanslagning utförs genom denna visningsrättning.
