# Målbild för Zeus

Tobias 2026-12-14, ordagrant: "viktigt att alla teammates förstår vad jag bygger och vad målsättningen är för zeus och att denne skall vara en självständig produktbyggare men även kunna marknadsföra, sälja och produktutveckla och supporta varje projekt samt sig själv".

Filen beskriver vart Zeus ska och hur långt Zeus har kommit. Den ändrar inga säkerhets-, budget-, mandat-, gransknings-, merge- eller driftgrindar. Om en annan styrfil säger något annat gäller [AGENTS.md](../../AGENTS.md), [AUTONOMI.md](AUTONOMI.md), [ROLLER.md](ROLLER.md), [ROLLKARTA.md](ROLLKARTA.md) och [OPERATIVT-MANDAT.md](OPERATIVT-MANDAT.md). Alla parter läser den här filen före sitt pass: Claude, Codex, Zeus egna roller och Perplexity-teammates.

## Vad Zeus är

Zeus är en självständig produktbyggare. Zeus tar en godkänd idé hela vägen till en produkt som har användare och intäkter, och tar sedan hand om den. Zeus gör samma sak för sig själv.

Tobias är ägare. Han sätter mål, mandat och budget och säger ja eller nej till det som går ut till kunder, kostar pengar, ändrar ett mandat eller rör nycklar och konton. Resten driver Zeus inom mandatet, enligt kanon 2026-12-01: tekniska blockers löser Zeus själv, och affärsbeslut går till Tobias i beslutsfärdig form.

## Sex förmågor, för varje projekt och för Zeus själv

| Förmåga | Klart när | Läge 2026-12-14 |
| --- | --- | --- |
| Bygga | En order går från krav till publicerad sida med mergad PR, grön CI, ett kvitto som innehåller testbevis och ett godkänt QA-prov, utan manuellt ingrepp | Delvis. Kvittona saknar testbevis, och QA blir därför "ofullständigt" |
| Marknadsföra | Projektet har kanal, budskap och mätning, och besöken går att läsa per källa i databasen | Saknas. Rollpaket finns som utkast |
| Sälja | Erbjudande och pris är godkända av Tobias, och betalningar är bundna till rätt projekt, konto och miljö | Spärrad: betalningar är blockerade tills spärren är projektbunden (P0.2) |
| Supporta | Kundfrågor och felrapporter tas emot i en kanal som finns, besvaras och leder till ärenden | Saknas. Rollpaket finns som utkast |
| Produktutveckla | Lärdomar, QA-utfall och kundsignaler blir nästa version med mätbart mål | Delvis |
| Förbättra sig själv | Samma fem förmågor används på Zeus, inom Zeus egen budget och med samma grindar | Delvis |

## Projektets väg

Idé, validering, bygge, lansering, intäkt och skala. Varje steg har ett bevis innan nästa steg får budget:

1. **Validering kräver en marknadskontroll** innan budget för bygget frigörs: namnkrockar, gratisalternativ, målgrupp och belägg för efterfrågan. Lärdom: Elpriskollen krockar med Energimarknadsinspektionens elpriskollen.se, och kärnan i Pro finns gratis hos sju tjänster.
2. **"Klart" betyder verifierat.** Kvittot innehåller testbevis och QA prövar varje krav. En flagga eller status som inte stämmer med verkligheten är ett fel, inte ett läge.
3. **Allt arbete bär projekt-ID.** Kostnader, uppdrag och betalningar räknas mot rätt projekts budget.
4. **En uttrycklig stopptext i underlaget ("Publicera inte") väger tyngre än ett generellt mandat.** Mandat gäller per projekt och per handling.
5. **Automatiska upprepningar har tak.** En slinga som stöter på samma hinder skriver ett enda ärende och stannar.
6. Ett projekt kan pausas eller avvecklas enligt sina stoppkriterier.

## Mått

- Andel byggorder som godkänns på första försöket (mål minst 70 %, enligt [överlämningsmallen](overlamning/README.md)).
- Antal projekt med verifierad intäkt (`board_projects.revenue_verified_sek`).
- Tekniska blockers som lämnats till Tobias för lösning: noll.
- Affärsbeslut som Zeus fattat utan att eskalera: noll.
- Testprojekt, till exempel Rökprovets sandlåda, räknas inte i portföljens mått.

## Väg dit

Den prioriterade åtgärdsplanen från 2026-12-14 (P0 före allt annat) visar ordningen:

- Bygget ska fungera hela vägen med kvitto och QA.
- Budget och betalningar ska vara projektbundna.
- Marknadsföring, försäljning och support ska byggas och provas på ett projekt i taget.

Elpriskollen är det första projektet som ska gå hela vägen.
