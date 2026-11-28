# codex-1096-rokprov

- Mål: Rökprovet ska gå förbi PR till merge med grön CI och ett giltigt utlåtande på samma version.
- Ägare / reserv: Codex / Cursor.
- Gren: `codex/1096-rokprov`, PR #1104.
- Driftfynd: 23–26 november nådde rökprovet PR #1–#4 utan granskare och avslutades på sluttid. Migration 273:s kandidatgrind kräver att SHA redan finns på ordern. Försöksloggen sätter SHA först vid avslut.
- Gjort: Molnet skickar PR och SHA redan vid inlämning, utesluter byggarens familjer och kontrollerar Växelns faktiska svar. En kortad eller binär diff och ett ogiltigt granskningssvar blir granskningshinder.
- Databasberoende: Migration 365 driftsattes 2026-11-27 kl. 06:26 CET. Driftkvittot redovisar åtta godkända databassjälvtest. Båda RPC-signaturerna i molnet motsvarar 365.
- Uppdaterad mot `main` `23856ea2`. Kommandobryggans HTML har byggts om från de sammanslagna källorna.
- Nästa steg: Verifiera molnets anrop ihop med RPC:erna, granska exakt PR-head och följ nattens steg i `zeus_rokprov` efter merge.
- Fristående granskning av mergecommitten hittade att ett misslyckat uppslag av granskarfamiljer gick till generellt körfel. Nu registreras samma tekniska granskningshinder även när uppslaget misslyckas. Ett regressionstest täcker timeout.
- Integrationsprov mot lokal PostgreSQL 16 med migration 365 och Supabase-stubbar: molnet skrev PR och SHA som service_role, och mergeanropet i GitHub-dubbeln bar samma SHA. Simulerad timeout stoppade ordern, behöll PR och SHA, skapade ett tekniskt ärende och gav inget mergeanrop. 365:s databassjälvtest gav 8/8.
- Efter att #1111 mergades: tog in main `5cb1d8d4` med en merge och byggde om Kommandobryggan från de sammanslagna källorna.

- Nattprovet 2026-11-28 nådde PR #6 på `9ac1f95798b4329181a07fd757e980033cab69b2` och avslutades med tekniskt hinder enligt 365. Ordern saknar verifierad SHA och både förhandskvitto och publicerad adress saknas.
- Växeln hoppade över tre kandidater som policy. Anthropic byggde PR:n. MiMo och OpenAI saknade båda godkännande för granskningsrollen och tidigare debiterat, lyckat granskningskvitto. Nästa steg för Claude och Cursor är att få en behörig oberoende granskarfamilj i `granska` genom befintliga kontrollvägar. Molnet särskiljer nu 409 `ingen_modell` i stopporsaken utan att släppa igenom merge.
