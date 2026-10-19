# BO-ZEUS-08: Förbättringsloop och portföljdrift

**Status:** EJ STARTAD. Se [INDEX](INDEX.md).

## Mål

Förbättra vinnare, stoppa förlorare och minimera Tobias tid över flera affärer.

## Omfattning

1. Ett kretslopp: mål och budget → experiment → beteende → köp och leverans → resultat → nästa förslag.
2. Bara förhandsgodkända små ändringar inom mandatet sker utan Tobias. Budgethöjning, ny kanal, nytt avtal eller väsentlig affärsändring går till honom.
3. Projektresultat med direkta kostnader för AI, verktyg, annonser, återbetalningar och manuell tid. Kostnader som inte ingår redovisas tydligt.
4. En portföljbrief varje vecka med en samlad beslutskö.
5. Projekten prioriteras efter verifierat resultat, risk, ägartid och nästa billiga test.
6. Kapacitets- och resursgränser för flera parallella projekt.

## Beroenden

BO-ZEUS-06, och minst ett mätbart resultat från BO-ZEUS-07.

## Data- och API-kontrakt

Det här är ett förslag:
- **`zeus_projektresultat`** (vy): kostnader från växeln, verktyg, annonser, återbetalningar och manuell tid (BO-ZEUS-01).
- **`zeus_portfoljforslag`:** fortsätt, ändra, pausa eller stoppa, med belägg.
- **`zeus_malbild_status`** (vy): programmålen nedan.

Befintligt som återanvänds:
- utfall, lärdomar och förslag (103, 105);
- beslutsunderlaget i skuggläge;
- veckorapporterna (063, 081);
- tidsloggen (040).

## Säkerhetsgrindar

- Skuggläget (105) lyfts bara per regel och efter Tobias beslut.
- Regler som får tillämpas automatiskt listas i `zeus_mandatregler` (093).
- Låsen per projekt och resursgränserna förhindrar överbokning.

## Tester

- Förslaget följer beläggen: förlust leder till pausa eller stoppa.
- Regler utanför mandatet går till beslutskön.
- Projektresultatet stämmer mot kostnadsliggaren.

## Exitkriterier

- Minst tre olika affärer kan följas separat.
- Zeus föreslår fortsätt, ändra, pausa eller stoppa, med belägg.
- Rutinuppdrag hanteras automatiskt eller genom synliga, manuellt godkända steg.
- Tobias kan hantera portföljen i en samlad veckogenomgång.
- Det finns mätning för målet om högst 5 ägartimmar per vecka och högst ett oförutsett tekniskt ingripande per projekt och månad.

## Rollback

Sätt tillbaka reglerna i skuggläge. Portföljförslagen blir då bara information.

## Ägaråtgärder

- Godkänna vilka små ändringar som är förhandsgodkända.
- Hålla veckogenomgången.
- Besluta om fortsätt, pausa eller stoppa.

## Demonstrationsscenario

Söndagens portföljbrief visar tre affärer med resultat, ägartid och ett förslag per affär. Tobias beslutar allt i en enda genomgång.

## Leveranskvitto

Briefen, besluten i `zeus_beslutslogg` och veckans mätning av ägartid och ingripanden.

## Programmål (inte en releasegate)

- Minst tre verkliga affärer i drift.
- Automatiska steg körs utan lokal dator.
- Minst 90 % av rutinuppdragen är automatiska eller har en medvetet godkänd manuell väg med mätt tid.
- Minst 99 % korrekta produktleveranser efter köp.
- Alla kostnader är kopplade till ett projekt.
- Verifierad lönsamhetsrapport och verifierad återställning per affärsmall.
- Tobias lägger högst 5 timmar i veckan totalt.

## Nuläge (2026-10-19)

Ej startad. Delar finns i skuggläge eller som rapporter: 103, 105, 063 och 081. Exekveringen är seriell (042, 095).

**Blockerare:** BO-ZEUS-06 och BO-ZEUS-07.
