# Leveransramverk: mätetal, prov och rapport

Version 0.1, 2026-12-01. Ägarens beslut, ordagrant: "ja till kortad verison". Det gäller en kortad version av förslaget "ZEUS — gemensamt ramverk för projektstyrning, AI-leverans och affärsutveckling" (granskad bas main `d33e820c`).

Det här dokumentet är en mätpunkt, inte en regelbok. Det ändrar inga ägarbeslut, mandat, grindar, budgettak eller läsordning. Vid skillnad gäller `docs/zeus/AGARBESLUT.md`, `AGENTS.md`, `docs/zeus/KVALITET.md`, `docs/zeus/DRIFT.md`, `docs/zeus/AUTONOMI.md` och `docs/zeus/BYGGPLAN.json` (till 11 december) före det här dokumentet. Inbördes ordning mellan dem anges här inte; den står i `AGENTS.md`.

Reglerna för samordning, granskning, merge och drift står där och skrivs inte om här.

## 1. Vad som mäts

Zeus mål är att leda affärsprojekt till verifierade resultat. Programmering är ett medel. Antalet commits, PR:er, migrationer eller modellanrop är inget framgångsmått.

Varje mätetal ska räknas fram ur en källa, inte fyllas i för hand. Saknas en källa visas mätetalet som **okänt**, aldrig som noll eller grönt.

| Mätetal | Definition | Mål | Källa |
|---|---|---|---|
| Första försöket | Byggorder godkända på första försöket, delat med byggorder i samma urval (urval och nämnare anges vid varje avläsning) | minst 70 % | `zeus_byggorder`, `agent_tasks` |
| Tekniska frågor till ägaren | Ägarkort eller ägarfrågor om något som enligt kanon 2026-12-01 är tekniskt | 0 | `zeus_agarbeslut` (ägarens beslutskö, 183) |
| Otillåtna affärsbeslut | Åtgärder utanför gällande mandat eller ägarreserverat beslut | 0 | `zeus_projektmandat`, beslutsloggen |
| Kravuppfyllelse | Verifierade krav på aktuell release, delat med tillämpliga beslutade krav | 100 % för att kalla en leverans klar | `zeus_projekt_leveranskvitton` (376, 387) |
| Projektisolering | Fall där ett projekts fel eller väntan stoppar oberoende arbete i ett annat | 0 | acceptansprov 3 nedan |
| Tid till nästa åtgärd | Från tekniskt hinder till registrerad ansvarig och nästa steg | högst 1 h för styrstopp (beslut 30/11) | `zeus_arende`, `zeus_stegstatus_372` |
| Kostnad per godkänt resultat | Faktisk modell-, bygg- och driftkostnad inklusive omförsök, delat med godkända resultat | följs som trend | Växelns logg, molnkörningar; okänd kostnad redovisas separat |
| Autonoma leveranser | Verifierade resultat utan teknisk handpåläggning | följs som trend | leveranskvitton och ingreppsloggen i ärende #1134 |
| Projekt med verifierat nästa resultat | Aktiva projekt som under perioden nått ett verifierat beslutat resultat, och antalet aktiva projekt | primärt portföljmått, följs som trend | `board_projects`, `zeus_projekt_leveranskvitton` |
| Ledtid och väntetid | Från beslutad order till verifierat resultat; teknisk tid, kö, externt beroende och ägarväntan var för sig | median och spridning följs | `zeus_byggorder`, `agent_events` |
| Drift och återställning | Verifierade återställningar, incidenter och fel som nått drift per period | följs; befintliga driftgrindar gäller | `zeus_arende`, driftkvitton i `docs/reviews/` |
| Modellbidrag | Godkända resultat, första försöket, kostnad och omtag per modell, roll och uppgiftstyp, med urvalsstorlek | underlag för modellval, ingen fristående rankning | Växelns logg, `zeus_rollhandelse` |
| Affärsresultat | Projektets eget mål: besök, konvertering, intäkt, support | enligt projektets mandat | `zeus_projekt_besok` (provbesök hålls isär från kundbesök), `board_revenue` |

Uppföljningen visas i Kommandobryggans befintliga projektläge (`zeus_projektens_lage()`). Ingen separat statusfil och ingen manuell omrapportering. Ett mätetal som saknar källa blir en egen uppgift i byggplanen, med det projekt det hindrar angivet.

Körstatus (vad som hände) och acceptansstatus (om resultatet godtas) hålls isär, som i 372 och 376. Ett projekt är klart när den beslutade kravversionen är verifierad på rätt release. Att alla delorder är klara räcker inte.

## 2. Acceptansprov: när Zeus leder projekt

Proven följer redan beslutade uppdrag i `BYGGPLAN.json`. De skapar ingen ny plan.

1. **G0, en ny idé från en mening.** Vattenstånd och badtemperatur. Kedjan går från idékort, mandat och baslinje till läst repo, plan, byggorder, granskning, merge, publicering och ett klart leveranskvitto, med noll tekniska ingrepp. Simuleringen (`scripts/zeus_g0_simulering.py`) är inte en skarp leverans.
2. **Vattenståndssidan, C7/C8, avstämning 11 december.** Leverera dagens vattenstånd och badtemperatur vid tre svenska badplatser via den ordinarie kedjan. Verifiera plats, mätvärde, enhet, observationstid och hur saknad uppgift visas. Verifiera därefter en andra skild beställning i produktion och återställ den till första releasens funktion. Varje utfall ska ha ett kvitto med rätt projekt, order, kravversion, release och användarprov. Särredovisa tekniska ingrepp. C15 fortsätter varje natt i sandlådan.
3. **Två samtidiga projekt.** Ett tekniskt hinder i projekt A och en affärsfråga i ett delspår. Projekt B fortsätter inom sitt mandat. Ingen data, kostnad eller behörighet korsar gränsen. Efter en omstart görs varje steg en gång.
4. **Affärsdrift efter leverans.** Zeus väljer nästa verksamhetsresultat inom mandatet, märker antaganden och mäter utfallet. Bara den affärsfråga som verkligen kräver ägaren hamnar i beslutskön, med 2–4 alternativ och en rekommendation.

En förmåga räknas som godkänd först när provet har verifierad effekt. Grön CI, en migration i drift eller en klar planuppgift räcker inte. Exempel: 377 i drift betyder att projektledarens skuggläge finns, inte att projektledaren verkställer.

## 3. Rapportmall

Mallen fylls i i befintlig PR, överlämning eller kvitto och är ingen ny fil.

```text
Projekt / kedjesteg / kravversion:
Uppdrag, byggorder, reservation, ansvarig och reserv:
Part / modell / leverantör / roll (eller okänd):
Vad blev möjligt för projektet:
Körstatus / acceptansstatus:
Belägg: repo, bas-SHA, PR, exakt head, CI, granskning, release eller DB-kvitto:
Risk, mandat, budget, återställning, blockerare:
Kostnad: faktisk | reserverad | uppskattad | okänd
Nästa åtgärd / ansvarig / uppföljning:
Ägaråtgärd: ingen, eller exakt affärsbeslut med källa och konsekvens
Klart / Inte klart: <vad – vem – vad ägaren ska göra>
```

## 4. Läge vid antagandet (1 december)

Det här är en ögonblicksbild, inte en livevy.

- G0 står vid idéintaget. 385 och 386 är mergade men inte i drift (`supabase/migrations/STATUS.json`), och 388 (#1213) är under CI.
- I byggplanen är 13 av 37 uppgifter klara (`BYGGPLAN.json`). På första försöket godkändes 14 av alla 42 byggorder (läsavstämningen 1 december 06.14 CET i `docs/zeus/overlamning/codex-g0-simulering.md`).
- Öppna rättningar som proven väntar på är #1187 (planen binds till läst repo, X6), #1210 (387, funktionskrav utan pris), #1213 (388), #1214 (390, projektledaren verkställer) och #1218 (Elpriskollens krav).
