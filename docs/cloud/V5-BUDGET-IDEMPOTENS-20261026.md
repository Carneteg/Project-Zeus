# V5: budget och idempotens i kontrollplanet

Migration 166 är ett granskningsbart, ej installerat DB-kontrakt för nästa
molnpilot. Ingen migration är installerad, inget workflow har dispatchats och
ingen produktion har ändrats av denna PR.

## Det databasen tvingar

- En pilotmarkör kan bindas till exakt en beställning och ett råd. Skapandet
  tar ett transaktionslås och replay godtas bara med samma titel, frågehash och
  exakt expertskill `zeus-digital-product-storefront`.
- Rådets två ordinarie start-RPC:er tar samma arbetsyta/dag-lås före count +
  insert. Det stänger count-then-insert-racet utan att ändra direkta SQL-
  fixtures i självtesterna.
- Kedjan reserverar konservativt exakt 39,80 SEK under samma globala lås som
  det befintliga 500-kronorstaket. Delramarna är 20,00 för expert + domare,
  11,00 för bygget och 7,80 för runnern; 1,00 SEK blir marginal.
- Varje pilotbundet modellsteg måste ha en unik DB-reservation, dagens aktiva
  modellpris och ett kostnadstak före insert i `zeus_vaxel_log`. Reservationen
  konsumeras atomiskt av exakt den loggraden.
- Dispatch får en enda CAS-reservation. Bara anropet som får `ny=true` får
  lämna databasen. Körningen binds en gång och endast med `run_attempt=1`.
  Pilotens rad i `zeus_moln_bygglagen` måste matcha samma run/attempt.
- Okänd kostnad behåller hela 39,80-reservationen. Den kan inte bokas som noll
  eller frisläppas genom den kända slutvägen. Känd runnerkostnad förs in i
  `zeus_manad_kostnad`, så den globala 500-kronorsgrinden behåller kostnaden
  när kedjereservationen väl frisläpps.

Den globala reservationen ligger avsiktligt kvar i sin helhet medan piloten är
aktiv. Samtidiga växelreservationer kan därför räknas dubbelt mot 500-kronors-
taket. Det är konservativt och kan stoppa tidigare, men kan aldrig öppna ett
budgethål. En framtida generell nettning kräver ett separat kontrakt med
atomisk överföring mellan kedjereservation och växellogg.

## Runnerprisets konservativa proveniens

Planeringsvärdet är Linux standardrunner 0,006 USD per minut, omräknat med
13 SEK/USD: 0,078 SEK/minut. Sex jobb får tillsammans högst 94 timeoutminuter;
med faktureringsavrundning per jobb används 100 minuter. Reservationen blir
100 × 0,078 = 7,80 SEK. Dispatchporten kräver en HTTPS-källa, en SHA-256 av
det verifierade prisunderlaget, högst sex timmar gammal kontroll och att det
beräknade taket ryms inom 7,80 SEK.

Officiell prisreferens:
https://docs.github.com/en/billing/reference/actions-minute-multipliers

## Kvar i adaptern — obligatoriskt fail-closed

GitHub-dispatch kan inte bevisas eller stoppas av Postgres ensam. Före drift
måste den betrodda adaptern därför göra allt nedan, och stoppa vid saknad eller
oklar kvittens:

1. Läs DB-reservationen precis före effekten. Ingen dispatcher får anropas när
   `ny=false`; det är replay/statusläsning, inte tillstånd till en ny dispatch.
2. Skriv avsikten före GitHub-anropet, bind endast den mottagna run-ID:n och
   behandla lost ACK som okänd effekt utan retry.
3. Workflowet måste själv neka `run_attempt != 1` innan credentials, checkout
   eller andra effekter. Databasen nekar dessutom alla v5-kvitton från rerun.
4. Verifiera officiellt modell-/runnerpris utanför databasen och spara bara
   hash, källa och tid i porten. DB:n kan verifiera färskhet och aritmetik men
   kan inte avgöra om en extern webbsida är sann.
5. Anropa betalstegsreservationen före varje modellförsök. Utan reservation,
   färskt pris, rätt task/provider/model och tillräckligt tak ska inget betalt
   anrop göras.
6. Vid timeout eller annan okänd kostnad: avsluta med `okand_kostnad`, aldrig
   med 0 SEK. Ingen manuell Re-run är tillåten.

Migrationen skapar ingen generell dispatchmotor och ändrar inte workflows,
`cloud_runtime.py`, publisher, worker eller agent. Dessa adaptervillkor måste
vara implementerade och oberoende granskade innan 166 kan installeras eller
en v5-pilot kan startas.
