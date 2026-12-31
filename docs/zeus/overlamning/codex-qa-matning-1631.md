# Överlämning för #1631

Byggare: Codex. Filerna är reserverade för detta uppdrag.
Beroende: 482 tillhör Claude och är inte i drift.

Denna version lägger till en strikt producent i cloud/qa_matning.py och kopplar
den till det befintliga webbläsarprovet. Bara krav med suffixet
[QA fakta.webbprov.qa_kN operator värde] där N motsvarar K-numret mäts.
HTTP-status, synlig text, HTML-titel och HTML-beskrivning stöds för startsidan.
Mätningen använder den redan hämtade kroppen och skapar inte nya nätanrop. De fasta qa_kN-fälten är booleska och kan därför bevaras av 400:s befintliga webbprovfilter. Numeriska standardvärden som HTTP-status ligger kvar i 400:s befintliga fasta faktafält och används direkt av QA. Ett saknat eller osäkert K får qa_orsak_kN, som kopieras till 400:s befintliga markörfält utan fabricerat värde. Om markörfältet är fullt stoppas provet synligt i stället för att tappa orsaker.

Tester i cloud/test_qa_matning.py täcker typning, falskt utfall, skriptfilter,
felaktigt K-nummer och JSON-fixtur. tests/db/qa_producent_1631.sh provar
godkänt kvitto och ett borttaget K mot 482 när en kastbar PG16-databas finns.
Lokalt i denna miljö saknas psql, därför är DB-provet markerat SKIP och ska köras
i den ordinarie CI-kedjan. Ingen migration, drift eller ändring av 482 ingår.
