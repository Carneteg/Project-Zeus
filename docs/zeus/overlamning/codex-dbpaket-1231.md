# Budgetvakt, provbudget och utfall

Codex, reserv Claude. Gren codex/dbpaket-1231 från ca52b4e0. Ordning och avgränsning i #1243.
Källorna #1848, #1863 och #1866 har var sin commit. #1868 ingår redan i basen. Schemaändring för 530 hanteras separat i #1904.

- 522 följer efter 526 och behåller kampanjvillkoret. Separat beslut om global bevakning krävs före drift. 528 ändrar bara självtestets förväntade värde. 529 kontrollerar senaste rådet för en idé. Endast observation, ingen omstart.
- Varje migration får ett eget versionsbundet prov för driftflödets återställda transaktioner. Inget driftbeslut följer med. Den kastbara databasen prövar också dessa kontroller, återställningen och ett avstängt schema.
- Gemensamt lokalprov av förberedelse, migrationsordning, 522, driftflöde, 510, 518 och 534 gav 121 godkända Pythonprov. Kontroll av skalens syntax är klar. Läsprov på verkliga förebilder gav väntad efterbild för 522 och 528. Läsfrågan i 529 gav inga ofullständiga rader och kontroll 341 läste schemat som 15 minuter.
- Gemensam databaskedja, G0-simulering, oberoende granskning, versionsbundna beslut, återställningsprov och driftkontroll återstår. Använd aktuell summa från väntelistan även för 529. Ingen egen merge eller drift. Källgrenarna lämnas orörda.
- Uppdaterat av Codex den 31 december 2026. Godkända byggorder på första försöket var 83 av 129 med forsok=0.
- Efter granskning av 13d07957 kräver 529 även 376 och dess underlag. Bara en senare rond ersätter ett saknat beslut. Läsprov med fyra syntetiska fall gav larm för samtidiga råd och aktuell rond utan beslut, inga larm vid aktuellt beslut eller ersatt råd. X7 prövar de fyra fallen och kampanj med ledig respektive stoppad budget efter 522. X7 återstår.
- Reservbyte: Claude synkar, låter granska och mergar från 2027-01-01 10:35 CET. Grenen har stått orörd sedan 2026-12-31 07:27. SQL:en är Codex och oförändrad.
