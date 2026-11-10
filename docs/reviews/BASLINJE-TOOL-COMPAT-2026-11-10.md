# Baslinjens verktygsval efter verifierad leverantörsavvisning

Direktuppdrag: Tobias vill få hela Polymorphics rapportkedja att fungera. Bas main 9861aade, där #704:s diagnostik är införd. Codex bygger och verifierar internt; ingen oberoende granskning påstås.

## Verifierat läge

Polymorphics omgång 4 innehåller fem fullständiga källdokument, återmonterade från åtta oförkortade delar med exakta originalhashar. Alla neutraliserade delar finns i taskens mål. Detta bevisar tillgängligt underlag, inte modelläsning eller sparad rapport.

Ett avgränsat försök med samma task 263a65b7-2cc4-4780-b130-29166f2c9321 och oförändrad budget 10 kr kördes efter verifierad runtimeparitet för Växeln24. Ordinarie molnkörning 42764193388 gav HTTP400 invalid_request_error [request_cause=tool_choice_invalid]. Molnkostnad 0,08 kr. Tasken stoppades efter diagnosen, utan återställning av försökstal eller kringgång av grindar. Leverantörens råa feltext sparas inte; exakt underorsak inom verktygsvalet påstås inte.

## Ändring och risk

Baslinjer använder samma auto-val med disable_parallel_tool_use som vanliga uppdrag, men erbjuder fortfarande endast finish_task och behåller kort rapportinstruktion. Namngivet tvångsval tas bort. Därmed väljer modellen själv om den anropar rapportverktyget. Text eller tomt svar utan verktyg stoppas efter ett anrop, utan automatisk upprepning och utan att klassas som rapport. Finish_task går genom befintlig slutverifiering; max_tokens stoppar före tolkning som tidigare.

Kvalitetsrisk hög: ändringen påverkar modellbegäran och hantering av baslinjesvar. Den ändrar inga C-listade filer, eskaleringsgränser, tillåtna försök, budgetar, ägargrindar, nycklar eller databasfunktioner. Inga nya rättigheter införs. Ett svar utan rapportverktyg får en striktare stoppväg; övriga uppdrags återförsök berörs inte. Den automatiska riskklassningen och obligatorisk CI ska kontrolleras på sluthead före merge. Om de kräver högre risk gäller den högre klassen.

## Prov och återställning

Tre regressionsutfall var röda före rättningen: namngivet tvångsval samt automatisk upprepning av tomt respektive vanligt textsvar. Efter rättning passerar fem riktade testmetoder inklusive verifierad finish_task-väg, max_tokens-stopp och oförändrade vanliga uppdrag. Sammanlagt 18 riktade säkerhets-/cache-/rapportprov passerar. Full Python- och cloudsvit samt sluthead-CI redovisas på PR:en. Ett enskilt fristående säkerhetsprov saknade lokala skrivbordsberoenden; den ordinarie teststubben och fullsviten används i stället.

Återställning är en separat revert av denna avgränsade patch genom ordinarie kodflöde. Ingen SQL/data behöver återställas. Isolerad källarkivkörning och omvänd patch verifieras separat mot exakt head.

## Kvar till fungerande kedja

Efter grön kodleverans krävs ett kontrollerat verkligt försök: accepterad begäran, komplett finish_task, godkänd slutverifiering, sparad zeus_projektanalys och svarbar Proceed/Adjust-fråga för samma omgång. Därefter krävs separat ägarbeslut innan projektets nästa byggsteg. Ingen syntetisk rapport eller ägaracceptans skapas. Migration270 saknas fortfarande vid kontrollen; den installeras inte av denna kodändring och dess ordinarie driftflöde gäller.

Automatisk granskning på första head fann att ett vanligt modellsvar förlorades vid stoppet. Rättat: högst12 000 tecken bevaras i den misslyckade körningens sammanfattning, tydligt märkt inte godkänd rapport. Inga extra kopior i stdout/historik behövs eftersom körningen avslutas direkt. Nytt negativt prov verifierar bevarande, gräns och fortsatt stopp. Sex riktade testmetoder på sluthead.
