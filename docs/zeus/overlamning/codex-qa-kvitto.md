# codex-qa-kvitto

G-Q Mätvärden i QA-kvitto (#1625), klass C. Kodgranskaren granskar och mergar. Separat sha256-bundet drift-ja krävs. Återställ med supabase/rollback/482_qa_matning.sql.

Codex bygger, Claude är reserv. Isolerad SQL-prövning och oberoende granskning före merge.

## QA-mall

Varje klart_nar-rad kan sluta med en gräns som hör till ordern, exempelvis
`Bredd på mobil [QA bredd <= 360]`. Sökvägen räknas från kvitto.webblasarprov.
Tal stöder =, <, >, <= och >=. Booleska värden stöder =.
Ett uppmätt krav anges som `{"id":"K5","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.bredd","varde":360}`.
Om källan eller gränsen saknas används exempelvis
`{"id":"K5","utfall":"kan_ej_provas","belagg":"kvitto.webblasarprov","orsak":"Bredd mättes inte vid 360 px"}`.
Varje K1–K5 krävs även för korta ordrar. Ytterligare krav i 415 måste också redovisas.
Befintliga fritextkrav utan maskinläsbar gräns kan bara få ett motiverat mätbortfall.
Panelens qa_coverage visar delbelägg och vad som återstår. Arkivrapporten ligger kvar orörd.

## Före drift

Driftsätt inte 482 förrän [#1631](https://github.com/Carneteg/Project-Zeus/issues/1631)
har en plan. Ärendet omfattar ordermallens QA-suffix och webbläsarprovets mätvärden för K1–K5.
Utan dem kan verkliga leveranser bara redovisa mätbortfall med orsak.
