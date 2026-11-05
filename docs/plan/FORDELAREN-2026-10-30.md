# Fördelaren: AI som föreslår kostnadsfördelningen (design, 2026-10-30)

**Status:** godkänd av Tobias 2026-10-30. Migration 180 är i drift (skuggläge till 2026-11-27). Leverans 3 finns i workern; den körs först när ett `[FORDELNING]`-uppdrag läggs, vilket kräver Tobias ja.

## Tobias beslut 2026-10-30

1. Boardens månadstak är 1 000 kr (`boardos.manadstak_sek`, logg nr 10316).
2. Boarden bestämmer inte vart pengarna går. Den **godkänner, avslår eller ändrar** en rekommendation.
3. Rekommendationen tas fram av en AI-agent, **fördelaren**. Den utgår först från skillen för sex agenter (forskare, nyhetsanalytiker, strateg, kodare, riskansvarig, chef) och lär sig av utfallen tills den kan ta över mer.
4. Fördelaren frågar en **erbjudandestrateg** (egen agent) om ett projekts erbjudande är värt pengar.
5. Boarden kan begära mer pengar med motivering. Tobias godkänner och kan ge en mindre summa när han vill. **Ett beviljat belopp gäller bara den månaden.**
6. **Skuggläge i 4 veckor:** förslagen sparas men flyttar inga pengar.
7. **Handel:** Zeus handlar inte på marknader om inte ett projekt för det har godkänts. Då handlar Zeus först efter godkännande. Mäklare och kassa beslutas i det projektet, och samma tak gäller som för övrigt.
8. Codex är inte längre part. Claude äger DB, granskning och Kommandobryggan.

## Flöde

```
Fördelaren (månadsvis och vid behov)
  1 Underlag      Zeus egna data: kostnad, intäkt, utfall per projekt (103, 105, 171)
  2 Omvärld       idébevakningen och signaler, med källa och datum
  3 Strateg       fördelningsförslag med villkor och stoppregler
  4 Erbjudande    erbjudandestrategen bedömer varje projekt som får pengar
  5 Riskkontroll  veto: tak, bevisgräns, saknat underlag, påhittade siffror
  6 Chef          en rekommendation till boarden (kan inte köra över vetot)
        ↓
Boarden: godkänn / avslå / ändra (inom taket)
        ↓
Över taket → begäran till Tobias (motivering) → beviljat ≤ begärt, gäller månaden
```

Alla steg använder samma överlämningsblock som skillen: källfakta, analys, saknad information, risker och nästa steg. Varje siffra ska gå att spåra till en rad i Zeus data. Saknas en uppgift står det SAKNAS.

## Erbjudandestrategen

Den är en egen agent och får ett neutralt namn; den utger sig inte för att vara en verklig person. För varje projekt bedömer den:
- vilket resultat köparen vill ha;
- sannolikheten att det fungerar;
- tid till resultat;
- insats och uppoffring;
- risk och vem som bär den;
- pris mot upplevt värde.

Varje punkt får Stark, Oklar eller Svag och en mening med motivering. Den hittar inte på resultat, siffror eller garantier, och varje antagande märks ANTAGANDE. Utlåtandet blir en del av fördelarens underlag.

## Datamodell (migration 180, förslag)

| Tabell | Innehåll |
| --- | --- |
| `zeus_fordelning_forslag` | månad, version, läge (`skugga` eller `skarp`), poster per projekt (belopp, motivering, villkor), riskkontrollens beslut, chefens sammanfattning och sha. |
| `zeus_fordelning_beslut` | boardens beslut (`godkand`, `avslagen`, `andrad`), ändrade poster och motivering. |
| `zeus_budgetbegaran` | begärt belopp, motivering, status (`vantar`, `beviljad`, `avslagen`, `sankt`), beviljat belopp ≤ begärt, månad, beslutad av och när. |
| `zeus_fordelning_utfall` | per förslag och projekt: förbrukat, intäkt och leveranser efter månaden. Det är detta fördelaren lär sig av. |

**Inställningar:**
- `fordelning.lage` (`av`, `skugga` eller `skarp`). Standard är `skugga`, och bara Tobias ändrar den i dag. Enligt [AUTONOMI.md](../zeus/AUTONOMI.md) blir `fordelning.lage` BK-A i fas 3, och då sätter Zeus det skarpa läget själv inom totaltaket.
- `fordelning.skugga_till`: datum. Före det datumet blir läget aldrig `skarp`.

**Tak:**
- Månadens effektiva tak är `boardos.manadstak_sek` plus summan av beviljade belopp den månaden.
- Det läses av en ny funktion `zeus_boardos_manadstak_effektivt()`, som ersätter läsningen av `boardos.manadstak_sek` i spärrarna (044 och 051).
- När en ny månad börjar faller beviljade belopp bort av sig själva, eftersom summan räknas per månad.

**Rättigheter:**
- Boardens och fördelarens funktioner körs av molnexekveraren (`service_role`).
- `zeus_budget_besluta(id, beviljat_sek, kommentar)` och `zeus_budget_sank(id, nytt_belopp)` kräver ägaren.
- Ingen funktion kan höja beviljat över begärt eller sänka under det som redan har förbrukats.

## Lärande

**Steg 1, skuggläge i 4 veckor**
- Förslagen sparas med läget `skugga`, och boarden beslutar som i dag.
- Efter varje vecka fyller `zeus_fordelning_utfall` på med vad som faktiskt hände.

**Steg 2, mätning**
- Fördelarens förslag jämförs med boardens faktiska fördelning: intäkt per satsad krona och leveranser per krona, med osäkerhet.
- Resultatet visas i Kommandobryggan.

**Steg 3, mer ansvar**
- Fördelaren får styra skarpt först när två villkor är uppfyllda: skuggperioden är slut, och förslagen har mätbart slagit den fasta regeln i minst N veckor (N föreslås till 3).
- Tobias slår om `fordelning.lage`. Riskvetot, boardens beslut och taket finns kvar.

Det är ingen modellträning. Fördelaren lär sig av sina egna utfall genom att de läggs in i underlaget. Nya fasta regler träder i kraft först när Tobias har godkänt dem, på samma sätt som `zeus_forbattringsforslag` i 105.

## Kommandobryggan

- **Fördelning:** månadens förslag, med poster, riskkontroll, erbjudandeutlåtanden och boardens beslut.
- **Begäran om mer pengar:** knapparna Bevilja, Bevilja annat belopp och Avslå, samt Sänk för en redan beviljad begäran.
- **Skuggjämförelse:** förslag mot utfall, vecka för vecka.

## Leveranser i ordning

1. Detta dokument (#337, klar).
2. Migration 180 (tabeller, funktioner, inställningar och självtest), kontrakt och CHECKSUMS (#338, klar).
3. Agentprompter för fördelaren och erbjudandestrategen, och workerns steg i skuggläge (se nedan).
4. Rutor i Kommandobryggan.
5. Drift av 180 med Tobias ja (#339, klar 2026-10-30). Skuggperioden startade samma dag.

## Leverans 3: agenterna och workerns steg

- **Prompterna** finns i `contracts/fordelning/agenter/`: `fordelaren.json` (sex roller med riskveto) och `erbjudandestrategen.json` (sex punkter med Stark, Oklar eller Svag). Workern vägrar en text vars kontrollsumma inte stämmer.
- **Ett `[FORDELNING]`-uppdrag** gör så här:
  1. Workern läser läget (`zeus_fordelning_lage`) och taket (`zeus_boardos_tal`). Är fördelaren avstängd, eller går något inte att läsa, misslyckas uppdraget utan modellanrop.
  2. Den läser öppna projekt (`board_projects`), godkända och bokförda inköp per månad (`board_ledger`), verifierade intäkter per månad (`board_revenue`) och de senaste förslagen, boardbesluten och utfallen.
  3. Agenten får båda texterna och underlaget som data efter målet, och bara ett verktyg: `fordelning_spara`.
  4. Databasen prövar taket, projekten och formen. I skuggläge flyttar förslaget inga pengar.
- **Erbjudandestrategen** körs som steg 4 i samma uppdrag, inte som ett eget modellanrop. Ett eget anrop kan läggas till senare om utfallen visar att det behövs.
- **Start:** inget schema är skapat. Ett uppdrag med målet `[TEXTLÄGE] [FORDELNING] Föreslå månadens fördelning.` läggs först när Tobias säger ja. Ett skriv-uppdrag kostar några kronor och räknas mot taket som vanligt.
- Rutorna i Kommandobryggan finns i vyn Pengar (#341).

## Boardens beslut och utfallsmätning

- **`[FORDELNING-BESLUT]`:**
  - Workern väljer det senaste förslaget som saknar boardens beslut. Finns inget sådant misslyckas uppdraget utan modellanrop.
  - Boarden (`contracts/fordelning/agenter/boarden.json`) får förslaget och underlaget som data, och två verktyg som båda är bundna till förslaget:
    - `fordelning_besluta`: godkand, andrad (hela den nya listan, inom taket) eller avslagen;
    - `budget_begar`: en begäran om mer pengar till Tobias, med motivering.
  - Riskvetot och taket prövas i databasen.
- **`[FORDELNING-UTFALL]`** körs helt i kod och anropar ingen modell.
  - Mätningen gäller den här och förra kalendermånadens förslag (UTC).
  - Den mäter varje projekt i förslaget och varje öppet projekt utanför det:
    - förbrukat: AI-anrop från projektets uppdrag plus godkända och bokförda inköp;
    - verifierad intäkt;
    - antal avslutade uppdrag.
  - Raderna sparas med `zeus_fordelning_utfall_spara`. En ny mätning skriver över den förra.
  - Mätningen läser de senaste 2 000 uppdragen och 5 000 modellanropen. Det räcker för en månad i dag.
- **Schema:** inget är skapat. Förslaget är fördelning den 1:a, beslut samma dag och utfall varje måndag, men det kräver Tobias ja.

## Utanför

Handel, mäklarkopplingar och handelskassa ingår inte. De byggs bara inom ett projekt som Tobias har godkänt för handel.
