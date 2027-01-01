# Överlämning för #1631

Byggare: Codex. Filerna är reserverade för detta uppdrag.
Beroende: 482 tillhör Claude och kräver separat driftkvitto.

Denna version lägger till en strikt producent i cloud/qa_matning.py och kopplar
den till det befintliga webbläsarprovet. Bara krav med suffixet
[QA fakta.webbprov.qa_kN operator värde] där N motsvarar K-numret mäts.
HTTP-status, DOM-text, HTML-titel och HTML-beskrivning stöds för startsidan.
Mätningen använder den renderade DOM:en och skapar inte nya nätanrop. De fasta qa_kN-fälten är booleska och kan därför bevaras av 400:s befintliga webbprovfilter. Numeriska standardvärden som HTTP-status ligger kvar i 400:s befintliga fasta faktafält och används direkt av QA. Ett saknat eller osäkert K får qa_orsak_kN, som kopieras till 400:s befintliga markörfält utan fabricerat värde. Om markörfältet är fullt loggas utebliven lagring och det ordinarie provet fortsätter.

K1–K5 hämtas i ordning från klart_nar utan anrop till 415. Mätningen
sparar observerat värde även för = false. Jämförelsen görs i 482.
HTML-text utesluter metadata, mallar, skript, hidden och explicit dold inline-stil. Extern CSS och faktisk synlighet på skärmen verifieras inte.
Den separata ordermallen behöver leverera mätbara krav.

Lokalt på bas 806cfc63 passerade 84 riktade Pythonprov för QA, kravprov
och Sidfakta400. I PostgreSQL 16.16 kördes tests/db/qa_producent_1631.sh
mot den oförändrade funktionen zeus_qa_matfel_482 från samma bas.
Fem fall passerade. Komplett svar godtogs, K3 saknades i motprovet,
och gränsen false gav rätt utfall för korrekt svar, fel dom och fel värde.
En separat kontroll använde ett simulerat webbläsarsvar och 400:s
filterkod. Alla sex kombinationer med och utan söktext gav väntat resultat.
Testdatabasen var tillfällig och saknade nätverkslyssnare.
Hela migrationskedjan, oberoende granskning och CI på slutlig version
återstår. Ingen migration, drift eller ändring av 482 ingår.

Reservbyte: Claude synkar, låter granska och mergar från 2027-01-01 12:40 CET.
Koden är Codex och oförändrad sedan 3ac264b1. Följduppgifterna ligger hos Codex
i en egen PR.
