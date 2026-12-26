# Idékö 52 M3 (#1540)

Codex bygger på codex/ideko-52-m3-516 från c248d7a1, synkad med 5761d656 efter #1746 och #1820. Claude har grenprov och drift efter separat beslut. G0 och X7 kör 504 direkt efter 506. I X7 provas 516 efter 515. Ingen merge eller drift i detta uppdrag.

516 läser 510 vid zeus_nasta_plan_lagg. Relevans innebär en aktiv källa för samma klass i projektets senaste plan. 510 kräver två projekt. Bara fasta råd når målet och bara regelkoder tillkommer i planeringshändelsen. Hela tillägget uteblir om det inte ryms inom 8 000 tecken. Inget belägg samlas in här.

Prov på lokal PG16 med X7:s migrationsordning och Supabase-stubbar
- Installera 516 i transaktion, kör tests/db/planeringsrad_516.sql, återställ i transaktion och installera igen. Samma schema efter återställning. Dubbelinstallation stoppad.
- Tre syntetiska projekt. Jämför hela agent_tasks.goal och koder i agent_events före och efter registrering, ändrad projektklass, ny plan, för långt mål och återkallelse. Testerna återställer alla uppdrag.
- 456, 510, 409, 439, 489 och 516 gav tillsammans 30/30.

#1540 kommentar 8046897215 är fortfarande ett slutprov. A kräver att modellen själv härleder G0-ordningen. B kräver verifierad framgång och versionsbunden återställning. 510 saknar sådana klasser. Godkända och stoppade försök gav inga falska belägg. Ingen modellkörning, autonom effekt, produktionsmätning eller extern Supabase-kontroll har utförts. M4/M5 ingår inte.
