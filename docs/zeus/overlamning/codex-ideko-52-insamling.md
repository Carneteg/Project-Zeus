# Idékö 52 efter M3 • #1540 • 518

Egen gren från 8703b85. Pant går först. Se avstämningen i [#1540](https://github.com/Carneteg/Project-Zeus/issues/1540#issuecomment-8115203816).
Vänta med delade filer och databaskedja tills turen är bekräftad.

518 reagerar på nya försök i samma transaktion som loggningen. Bara 510
klassar, kontrollerar källan och skriver. Ingen historisk import.
Ändrad klass, identitet, utfall eller testmarkering återkallar stödet.
Försöket flyttas inte till ny klass. En ny röst kräver ett nytt försök.
Vid insamlingsfel sparas ingen feltext. Ett missat belägg återförs inte
automatiskt. Om återkallelse misslyckas finns 510:s läskontroll kvar
så länge källan avviker. Transaktionsavbrott och externa avbrott gäller
fortfarande hela försöket.

## Kvar efter avstämning

1. Synka aktuell main och jämför med 514 och 517. Lägg 518 efter 516 i
   G0, X7 och avslutande incidentprov. Undanta den från tidigare pass i
   selftest och legacy. Kör befintliga 510- och 516-prov före installation
   av 518 eftersom de själva registrerar belägg.
2. Installera 518 i transaktion, kör tests/db/insamling_518.sql, återställ
   518, prova 516 igen och ominstallera 518. Återställ i omvänd ordning.
   Kontrollera att 510:s rader bevaras. Kör ordinarie kedja och granskning
   på exakt slutversion. Det syntetiska provet ersätter inte autonomt A/B.
3. Claude tar ett gemensamt isolerat grenprov och drift efter merge och
   Tobias nya ja för exakta filer. Ingen driftbeställning här.
