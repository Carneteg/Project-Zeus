# Rättning av planverifieringen i #1185

- Codex bygger. Claude är reserv och ansvarar för ärenden som migrationen öppnar. Tobias granskar PR:en.
- Grenen är `codex/1185-planverifiering`. Rättningen använder tre verifieringsförsök i samma planeringsuppdrag genom Växeln. Den befintliga budgetkontrollen gäller varje anrop.
- Migration 382 öppnar ett ärende i samma transaktion som den underkända planeringen avslutas. Verifierarens skäl hämtas från uppdragets händelselogg.
- Riktade Python- och databasprov prövar rättad plan, uttömt försökstak och budgetstopp. Återställningen återger uppdragsvakten före 382.
- Efter grön CI och Tobias granskning mergar Codex. Tobias drift-ja binds till SQL-filens SHA-256. Installera 382 före nästa planeringskörning och kör sedan om prov 1.6 från början.
- Andel byggorder godkända på första försöket enligt senast noterade avläsning var 9 av 36 den 29 november. [Avläsning](claude-c7-20261129.md)

## OMPLANERA och det avslutande JSON-blocket

Den 8 december nekade migration 250 en omplanering som workern hade slutfört. Svaret avslutade sitt JSON-block med en enda backtick. Under #1185 granskar workerns korrektionsloop nu originaltexten i `finish_task.summary` för ett ordinarie `[OMPLANERA <plan-id>]` med planregelkontroll. Den använder 250:s skiftlägeskänsliga blockuttag och kontrollerar att objektet innehåller listan `delar` med 1–20 poster. En kort motivering får föregå blocket. Modellen får ett konkret formatfel och kan lämna ett nytt svar inom samma uppdrags befintliga försök och budget.

Byggregel 7 får just det JSON-objekt som 250 tar ut. En inledande skiss märkt med versaler kan därför varken dölja ett otillåtet krav eller underkänna en rättad plan. Slutverifieraren och databastriggern får hela originalsvaret.

De syntetiska workerproven följer ett rättat svar genom regel 7 och den ordinarie slutverifieringen, samt ett envist formatfel till 382:s befintliga felklass. Vid godkänt format får databasen fortfarande avgöra om planen är godkänd, om rätt delar väntar och om källor och kostnad håller. Kodändringen har ingen egen order- eller beslutsskrivning. Codex lämnar kod och lokala prov till fristående granskning. Claude följer ordinarie införande och Zeus nästa verkliga omplaneringsutfall. [Samordning i #143](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7500883980)

Vid granskningen av #1422 återskapades ett anrop av `finish_task` där `summary` saknades. BYGGPLAN och OMPLANERA ber nu om planförslaget som text när fältet saknas eller har fel typ. Arbetarproven går genom `run_task` och prövar ett rättat svar på samma uppdrag, tre felaktiga svar till 382:s felklass och budgetstopp vid nästa anrop. [Granskningsfynd](https://github.com/Carneteg/Project-Zeus/pull/1422#discussion_r4834280905)
