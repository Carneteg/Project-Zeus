# codex-qa-kvitto

G-Q Mätvärden i QA-kvitto (#1625), klass C. Fristående granskning, Tobias ja till merge. Separat sha256-bundet drift-ja krävs. Återställ med supabase/rollback/482_qa_matning.sql.

Codex byggde. Claude fortsätter som reserv sedan 2026-12-26 (Tobias ja). Isolerad SQL-prövning och oberoende granskning före merge.

## QA-mall

Varje klart_nar-rad kan sluta med en gräns som hör till ordern, exempelvis
`Bredd på mobil [QA bredd <= 360]`. Sökvägen räknas från kvitto.webblasarprov.
Tal stöder =, <, >, <= och >=. Booleska värden stöder =.
Ett uppmätt krav anges som `{"id":"K5","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.bredd","varde":360}`.
Om källan eller gränsen saknas används exempelvis
`{"id":"K5","utfall":"kan_ej_provas","belagg":"kvitto.webblasarprov","orsak":"Bredd mättes inte vid 360 px"}`.
Alla krav i ordern måste redovisas, varken fler eller färre. En order med två krav prövas mot K1 och K2.
Tidigare fylldes korta ordrar ut till fem krav. De tomma kraven gick bara att redovisa som mätbortfall, så en order
med färre än fem krav kunde aldrig bli godkänd. Rättat 2026-12-26 av Claude som reserv, efter Tobias val "Rätta först".
Befintliga fritextkrav utan maskinläsbar gräns kan bara få ett motiverat mätbortfall.
Panelens qa_coverage visar delbelägg och vad som återstår. Arkivrapporten ligger kvar orörd.

## Före drift

Driftsätt inte 482 förrän [#1631](https://github.com/Carneteg/Project-Zeus/issues/1631)
har en plan. Ärendet omfattar ordermallens QA-suffix och webbläsarprovets mätvärden för orderns krav.
Utan dem kan verkliga leveranser bara redovisa mätbortfall med orsak.
Tobias Ja i Kommandobryggan 2026-12-26 gällde den tidigare versionen och följer inte med till den här. En ny fråga
ställs först när mätvärdena finns.
