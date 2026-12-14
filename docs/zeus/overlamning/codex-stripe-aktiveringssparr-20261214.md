# Säkerhetsförslag för ny aktivering

Gren codex/stripe-aktiveringssparr-20261214 från 2ca78679. Exakt granskningsversion anges i PR. Områdesansvarig Claude för fortsatt granskning efter #1546.

Målet är att neka innan någon anslutningsuppgift hämtas eller någon extern åtgärd sker. Det befintliga serveranropet 089 prövar uppdrag och försäljningsmandat. Det lämnar inget uttryckligt aktiveringsbeslut. Den befintliga gemensamma vägen saknar verifierad bindning. Om förslaget senare införs nekas därför **alla nya betallänkar** genom denna funktion, även i testläge. Ingen klient- eller konfigurationsflagga öppnar den.

Befintliga länkar, webhook, bokföring och installation lämnas orörda. Detta är inte bevis på isolering. En framtida separat lösning måste binda ett aktuellt ägarbeslut till samma projekt, konto, miljö och faktisk anslutning samt kontrollera paus, webhook och redovisning. Ingen sådan väg införs här.

Kontrollera endast programtext, typkontroll och ren jämförelse av påhittad metadata. Ingen körning av endpoint, inga nyckelvärden eller betalningsprov. Ingen egen merge, driftsättning eller aktivering. Återställ inte genom att återöppna en obunden väg. Vid fel behåll spärren och begär nytt granskat beslut.
