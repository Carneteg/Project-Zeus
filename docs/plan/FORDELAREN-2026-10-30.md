# Fördelaren: AI som föreslår kostnadsfördelningen (design, 2026-10-30)

**Status:** design för Tobias granskning. Inget är byggt eller installerat.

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
- `fordelning.lage` (`av`, `skugga` eller `skarp`). Standard är `skugga`, och bara Tobias ändrar den.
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

1. Detta dokument (PR, bara text).
2. Migration 180 (tabeller, funktioner, inställningar och självtest), kontrakt och CHECKSUMS.
3. Agentprompter för fördelaren och erbjudandestrategen, och workerns steg i skuggläge.
4. Rutor i Kommandobryggan.
5. Drift av 180 med Tobias ja. Skuggperioden startar samma dag.

## Utanför

Handel, mäklarkopplingar och handelskassa ingår inte. De byggs bara inom ett projekt som Tobias har godkänt för handel.
