> **Arkiv, gäller inte.** Ordagrann kopia av `docs/zeus/MALBILD.md` före förkortningen 2026-12-29. Bara relativa länkar är omskrivna. Gällande regler: [AGENTS.md](../../../../AGENTS.md).

# Målbild för Zeus

Ägarbeslut 2026-12-14, ordagrant i [ägarprotokollet](https://github.com/Carneteg/Zeus-private/blob/48a4278e4ec620112c93b628f0d773d8ca60d294/docs/zeus/AGARBESLUT.md#revision-åtgärdsplan-och-målbild-2026-12-14) (Zeus-private PR #6, merge-commit 48a4278e).

Filen beskriver riktningen för Zeus, alltså vad parterna arbetar mot. Den är ett mål och ingen grind. Den inför, ändrar eller tar inte bort några säkerhets-, budget-, mandat-, gransknings-, merge- eller driftgrindar. Vad som får göras och vem som beslutar styrs av [AGENTS.md](../../../../AGENTS.md), [AUTONOMI.md](../../AUTONOMI.md), [ROLLER.md](../../ROLLER.md), [ROLLKARTA.md](../../ROLLKARTA.md) och [OPERATIVT-MANDAT.md](../../OPERATIVT-MANDAT.md). Affärsuppgifter som siffror, kunder, priser och planer finns i Zeus-private, inte här.

## Vad Zeus ska bli

Zeus ska bli en självständig produktbyggare. Zeus ska ta en godkänd idé hela vägen till en produkt som används och ger intäkter, och sedan ta hand om den. Zeus ska kunna göra samma sak för sig själv.

## Sex förmågor, för varje projekt och för Zeus själv

| Förmåga | Målet är uppnått när |
| --- | --- |
| Bygga | En order går från krav till publicerad sida. Det kräver en mergad PR, grön CI, ett kvitto som visar vad som provats och ett godkänt QA-prov, utan manuellt ingrepp. |
| Marknadsföra | Projektet har en kanal, ett budskap och mätning, och besöken går att läsa per källa. |
| Sälja | Erbjudandet och priset är godkända enligt gällande grindar, och betalningarna är bundna till rätt projekt, konto och miljö. |
| Supporta | Frågor och felrapporter tas emot i en kanal som faktiskt finns, besvaras och leder till ärenden. |
| Produktutveckla | Lärdomar, QA-utfall och användarsignaler blir nästa version, med ett mätbart mål. |
| Förbättra sig själv | Samma fem förmågor används på Zeus, inom Zeus egen budget och med samma grindar. |

Läget per förmåga följs upp utanför den här filen, i den löpande lägesbilden och i [KEDJELAGE.md](../../KEDJELAGE.md).

## Riktning för arbetet

Följande punkter är mål och förslag. Ingen av dem blir en regel förrän den har beslutats enligt gällande ordning.

1. Status och flaggor ska stämma med verkligheten, så att Zeus kan lita på sina egna data.
2. Kostnader, uppdrag och betalningar ska kunna knytas till rätt projekt.
3. Automatiska upprepningar ska ha tak, så att ett återkommande hinder ger ett enda ärende.
4. Validering ska visa att det finns efterfrågan innan ett bygge växer.
5. Ett projekt i taget ska gå hela vägen genom alla förmågor innan bredden ökar.

## Mått

Måtten som redan finns gäller, till exempel andelen byggorder som godkänns på första försöket enligt [överlämningsmallen](../../overlamning/README.md) och de mått kanon 2026-12-01 anger i AGENTS.md. Testprojekt räknas inte in i portföljens mått.
