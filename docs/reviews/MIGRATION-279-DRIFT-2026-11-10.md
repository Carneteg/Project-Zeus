# Migration 279 i drift — 2026-11-10

Installerad i Supabase-projekt `zxxxmxrhvhxpvgqebqhb` som `20261110162450 / 279_objektivt_modellval`.
Källa main `305bcce3aaabd12916ce7c9fe4cf8fa400f34373` (#718), efter fyra gröna
Kontraktjobb 42849542806 och risk 42849542670 på `48b6872`.

| Kontroll | Faktiskt utfall |
| --- | --- |
| Godkänd källfil SHA256 | `89b958e4e51bb6ca9485e0bb7164c2f16a1243c1696c5c8b96acc01ef16043c5` |
| Lagrad körtext md5 | `8dab6fedbe845e1443785d917581270f`, exakt en statement |
| Körtext SHA256 | `18467fa8861df2ab41b3c5fd224962a014b3bbc88ac7f4c37dbad35ca090fdf0` |
| Torrkörning med transaktionsvakt och rollback | 82/82: 226: 36/36, 244: 7/7, 228: 9/9, 241: 7/7, 227: 23/23 |
| Efterprov med rollback | 82/82: 226: 36/36, 244: 7/7, 228: 9/9, 241: 7/7, 227: 23/23 |
| Security-advisors före/efter | 20/0/157/1, oförändrat; inga övriga security-lints |
| Performance/health efter hela passet | Oförändrat mot baslinjen, inga nya fynd |
| DDL-logg | 32/32 med egen markör; 0 andra |
| Funktionsdefinitioner/ägare/ACL/index | Matchar exakt paketets förväntade efterläge |

Alla självtestrader, även tomma failed_rows, finns i
[maskinkvittot](MIGRATION-279-280-DRIFT-2026-11-10.json).
Inget testfall eller testnamn togs bort. 279:s torrkörning gjordes före det
första automatiska avslaget; före återupptaget apply kontrollerades oförändrad
katalog, exakta källhashar och färska driftvillkor. 280:s torrkörning återapplicerade
exakt kandidat med DDL-gräns 60 s och återställde bevisat 279-läget före apply.

## Ägarbeslut, minutgräns och lås

Tobias uttryckliga förtydligande:

> sJa till vanlig CREATE INDEX i det pausade fönstret, för de redan angivna hashvärdena för 279 och 280. Kontrollera först antal rader i zeus_vaxel_log och att installationen har en låstidsgräns. Avbryt om bygget beräknas ta mer än en minut.

Före indexprovet: exakt 3 805 rader och 1 458 176 bytes i zeus_vaxel_log.
Båda exakta index byggdes på samma produktionsdata i en rollbacktransaktion:
rollbevis 27,464 ms, aktiv_modell 2,939 ms, totalt 30,513 ms. Hård gemensam
statement_timeout 60 s och lock_timeout 1 s i mätningen; unik avsiktlig exception
bevisade rollback och full katalogvakt bekräftade oförändrat före-läge.
Beräknad indexbyggtid var klart under 1 minut, så ägarens avbrottsvillkor utlöstes inte.
Detta är mätt tid i rollbackprovet, inte ett separat tidsmått för slutlig apply.

Apply har lock_timeout 1 s och skärpt statement_timeout 60 s per SQL-sats,
före den oförändrade godkända filen. Självtesten behåller 90 s.
Vanlig CREATE INDEX kan blockera skrivningar under bygget; den är uttryckligen
godkänd för detta pausade fönster. Ingen CONCURRENTLY-/autocommit-väg infördes.
Extra tidsgräns/kommentar i körprefixet ingår i ovanstående lagrade checksummor;
källfilens godkända SHA256 ändrades inte.

## Driftväg och aktuellt läge

Dokumenterad direkt Supabase MCP enligt SAMARBETE.md och 273–276:s driftkvitto.
Ingen Actions-installation eller ny GitHub-miljökontroll påstås. Codex var ensam
deklarerad operatör. Markör:
`279 Tobias ja i supabase/migrations/DRIFT_JA.json, Codex direkt Supabase MCP #143/#718, main 305bcce3aaabd12916ce7c9fe4cf8fa400f34373, 2026-11-10`.

Före varje apply: molnet false, nödstopp false, budget 5 000, inga andra aktiva
arbetare, inga begard/startad molnbyggen, inga faktiskt claimade/körande uppdrag
eller samtidiga DDL. Underhållsgrinden höll aktivering spärrad i varje transaktion.
Slutkontroll 16:35:49 UTC: molnet fortfarande av, budget 5 000, 0 aktiva körningar,
0 claimade uppdrag, 3 805 loggrader och båda index indisvalid/indisready.
Inga historiska incidenter eller Polymorphic/M6 återstartades. 281 installerades inte.

253:s vakt registrerade 32 egna markerade DDL-rader som incidentärenden eftersom
giltigt ja i drift_migration-kön saknades. Detta bevaras som dokumenterat känt
brus; inget ägarsvar skrivs retroaktivt och ingen historik rensas.
Befintliga rådgivningar: [privat RLS utan direktpolicy](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy)
och [authenticated SECURITY DEFINER](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable).

Nativeprovgrenen är redan borttagen; ingen ny skapades i återupptaget pass.
Aktuell KARTA står korrekt kvar på 283, högsta installerade migrationsnummer.
Intern verifiering enligt #681; ingen oberoende ACK eller betald modellprob påstås.
