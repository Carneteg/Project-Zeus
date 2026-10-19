# BO-ZEUS-07: Två verifierade distributionsmotorer

**Status:** EJ STARTAD. Se [INDEX](INDEX.md).

## Mål

Zeus ska kunna skapa efterfrågan och mäta den.

## Omfattning

Välj de två kanaler som ger bäst förhållande mellan kostnad, genomförbarhet och målgrupp för första affärsmallen. Minst en av dem ska kunna köras utan dagligt arbete från Tobias.

Preliminärt förslag:
- **SEO och innehåll:** finns delvis i 081.
- **Godkända kalla B2B-utskick via Instantly:** finns i 077 och 079. Den första granskningen är MANUELLT GODKÄND.

Annonser väljs inte förrän köpet hos plattformarna finns.

Per kanal:
1. Målgrupp, erbjudande, innehåll, publicering eller utskick, budget och stoppvillkor.
2. Attribution till besök, intresse, köp och leverans.
3. Samtycke och avregistrering, eller befintliga B2B-regler där de gäller.
4. Den första granskningen kan vara MANUELLT GODKÄND.

## Beroenden

BO-ZEUS-06.

## Data- och API-kontrakt

Det här är ett förslag:
- **`zeus_kanaler`:** projekt, typ, status och om kanalen är automatiserad, vilket kräver en verifierad integration.
- **`zeus_experiment`:** kanal, mål, budget, period, stoppvillkor och utfall.

Attributionen bygger på besök och köpklick (091) och på order (BO-ZEUS-06).

## Säkerhetsgrindar

- Mandatet ska tillåta kanalen (`organiskt` eller `utskick`).
- Budgettaket gäller per kanal.
- Utskick följer reglerna i 077: spärrlista, granskning och avregistrering.
- En kanal utan fungerande extern integration visas aldrig som automatiserad.
- En annonsbokning (083) räknas inte som ett genomfört plattformsköp.

## Tester

- Attributionskedjan fungerar med testdata.
- Stoppvillkoret stoppar experimentet.
- En kanal utan integration visas som manuell eller blockerad.

## Exitkriterier

- Ett avgränsat experiment per kanal genomförs inom mandatet.
- Kostnad och resultat kan jämföras.
- En kanal utan fungerande extern integration visas inte som automatiserad.
- Annonstabellen och budgetbokningen likställs inte med ett genomfört plattformsköp.

## Rollback

Pausa kanalen. Experimentet avslutas med det utfall det har fått, och inget raderas.

## Ägaråtgärder

- Välja de två kanalerna.
- Godkänna budget och mandat per kanal.
- Göra den första manuella granskningen.

## Demonstrationsscenario

Två veckors experiment i varje kanal för PDF-guiden. Kommandobryggan visar kostnad, besök, köpklick och köp per kanal sida vid sida.

## Leveranskvitto

Experimentraderna med utfall, attributionsrapporten och granskningskvittot för den manuella granskningen.

## Nuläge (2026-10-19)

Delvis finns:
- marknadsuppdrag varje vecka (081);
- utskick med svar och avregistrering (077, 079);
- annonsbokning utan köp (083).

Ingen attribution till köp och inga experimentobjekt.

**Blockerare:** BO-ZEUS-06.
