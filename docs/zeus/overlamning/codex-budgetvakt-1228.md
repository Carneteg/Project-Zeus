# Budgetvakt 522

Codex, gren codex/budgetvakt-1228 från 696b6eac. Reserv Claude.
Förslag för att upptäcka utebliven schemakörning vid budgetstopp. Kör tests/db/budgetvakt_522.sql i X7 på PG16. Fristående granskning på exakt huvud krävs. Ingen egen merge eller drift. Separat beslut om ändrad budgetstyrning och versionsbundet drift-ja krävs.

## Avläsning efter eventuell installation

Zeus kontrollerar senaste agent_events av typen budgetvakt_522 vid ordinarie schemakörning.
Vid 75 procent jämförs återstående utrymme med väntande arbete, vid 90 procent lämnas underlag för prioritering till ägaren och vid 100 procent redovisas berörda schema-id i budgetstopp. Globalt stopp gäller budgetstyrda scheman. Oavstämda utgångna reservationer kräver manuell avstämning. Inget belopp frigörs automatiskt.

Tom stopplista visar bara att budgetgrinden är fri för förfallna scheman. Kontrollera efterföljande agent_tasks för samma schedule_id och workspace_id, status, felkö och verifieringshändelser innan återhämtning rapporteras. Ett uteblivet budgetkvitto utreds mot cron.job_run_details och databasens varningar. Ändrade bevakningsmål kräver ny granskning av fingeravtrycken.

Efter synk med 55a7f311 krävs 526 före 522. Prova både utan kampanj och med kampanj före drift. Återställ i omvänd ordning.
