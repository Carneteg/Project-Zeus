# Överlämning för #1631

Byggare: Codex. Filerna är reserverade för detta uppdrag.
Beroende: 482 tillhör Claude och är inte i drift.

Denna version lägger till en strikt producent i cloud/qa_matning.py och kopplar
den till det befintliga webbläsarprovet. Bara krav med suffixet
[QA fakta.webbprov.qa_kN operator värde] där N motsvarar K-numret mäts.
HTTP-status, synlig text, HTML-titel och HTML-beskrivning stöds för startsidan.
Mätningen använder den redan hämtade kroppen och skapar inte nya nätanrop.
Okända krav får qa_orsak_kN utan påhittat värde.

Tester i cloud/test_qa_matning.py täcker typning, falskt utfall, skriptfilter,
felaktigt K-nummer och JSON-fixtur. tests/db/qa_producent_1631.sh provar
godkänt kvitto och ett borttaget K mot 482 när en kastbar PG16-databas finns.
Lokalt i denna miljö saknas psql, därför är DB-provet markerat SKIP och ska köras
i den ordinarie CI-kedjan. Ingen migration, drift eller ändring av 482 ingår.
