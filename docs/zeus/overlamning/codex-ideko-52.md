# codex-ideko-52

- Mål för #1540 är att planering och omplanering bara läser egna byggutfall.
- Codex, reserv Claude. Gren codex/ideko-52 från 7fb9ce50, reservation f17b0d52.
- 456 ersätter det globala urvalet, stänger direkta API-anrop och följer 425/427. Självtesterna prövar även kapade mål.
- Lokalt PG16-prov på två projekt och tio sviter. Återställningen behåller skyddet. Eventuella 383 och 447 måste gå först. Med 383 saknar 367:s fall 6 läskvitto även före 456.
- Självtestet använder 327:s källkontroll. Installationen och 425 kontrollerar även exakta kontrollsummor.
- Integrerat main 0151b8e1 med separata prov för 455 och 456.
- Nästa steg är fristående granskning och CI. Supabase visar endast main. Separat grenprov och torrkörning återstår före eventuell drift. Inga senare steg aktiverade.
- Uppdaterad 2026-12-13 av Codex.
- 2026-12-22: Codex fortsätter M1 under befintlig reservation; Claude är reserv, ingen aktiv Claude-PR för #1540 hittades. Läsprov i drift visar att 456 saknas och att 5 av 11 källor ändrats (461 och 496). Kandidaten utökar exakt källvakt och bevarar 496:s interna rollbackkedja före/efter 456. Ingen driftskrivning gjord. Nya kontrollsummor beräknade från faktiska funktionsdefinitioner; SQL-körning i CI och separat grenprov samt oberoende granskning återstår. Inga senare M-steg startade. Se #1540.

- Granskningsrunda 1 på 7f5e26cd: GPT-6.2/OpenAI, GODKÄNN EFTER RÄTTNING. Fynden åtgärdas i följande head: per-test jämförelse, dokumenterad driftordning, båda rollbackordningar och ägar-/RLS-/ACL-spärr för 496:s källtabell. 4/4 syntetiska jämförelseprov och skal/Python-syntax lokalt. SQL och omgranskning återstår.