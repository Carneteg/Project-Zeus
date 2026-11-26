# codex-1096-rokprov

- Mål: Rökprovet ska gå förbi PR till merge med grön CI och ett giltigt utlåtande på samma version.
- Ägare / reserv: Codex / Cursor.
- Gren: `codex/1096-rokprov`, PR #1104.
- Driftfynd: 23–26 november nådde rökprovet PR #1–#4 utan granskare och avslutades på sluttid. Migration 273:s kandidatgrind kräver att SHA redan finns på ordern. Försöksloggen sätter SHA först vid avslut.
- Gjort: Molnet skickar PR och SHA redan vid inlämning, utesluter byggarens familjer och kontrollerar Växelns faktiska svar. En kortad eller binär diff och ett ogiltigt granskningssvar blir granskningshinder.
- Claude: Lägg och driftsätt överlagringen `zeus_byggorder_inlamnad(p_order uuid, p_kostnad_sek numeric, p_pr integer, p_head text)`. Behåll gamla signaturen. Bind PR och SHA atomiskt när en aktiv order går från byggs till granskas, med befintliga lås och behörigheter.
- Claude: Lägg `zeus_byggorder_granskningshinder(p_order uuid, p_head text, p_motivering text)` för molnet. Kontrollera orderns läge och exakta inlämnade SHA. För ett tekniskt hinder ska RPC:n registrera ett deduplicerat ärende på order och SHA utan att registrera ett underkänt bygge eller köa en betald rättning.
- Nästa steg: Prova RPC:erna ihop med molnet innan PR #1104 görs redo. Verifiera nattens steg i `zeus_rokprov` efter merge.
