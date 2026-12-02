# X6: byggplanens läskvitto

- Gren `codex/x6-planens-repokvitto`. Codex bygger och Claude är reserv.
- Migration 383 sparar läskvittots Git-commit när planeringsuppdragets planförslag skapas. Vid godkännande prövas samma kvitto, uppdrag, projekt, repo och commit.
- Äldre uppdragsgenererade förslag behöver ersättas efter repoläsning. Projekt som saknar ett läsbart repo behöver få åtkomst till sitt repo före godkännande. Redan godkända planer och förslag utan planeringsuppdrag följer sina befintliga vägar.
- PostgreSQL 16 med driftlik bas godkände fyra beteendefall, självtest 2/2, återställning och återinstallation.
- Nästa steg är granskning, obligatorisk CI och hashbundet drift-ja. X2 (370) går före.
- Senast noterad andel byggordrar godkända på första försöket är 9 av 36 den 29 november. [Avläsning](claude-c7-20261129.md)

- Fristående granskning av `837bf24b` blockerar merge. 229 beställer det egna repot efter första plangodkännandet och 250/330 kräver ett läsbart repo före godkännandet. Ett äldre aktivt förslag utan sparad commit ligger också kvar som `forslag` och spärrar timplaneringen. Nästa version behöver täcka båda flödena med verkliga driftlika prov.

- Tobias godkände tidigt privat GitHub-repo efter baslinje. 383 och molnprovisioneringen håller förberedelserepot skilt från Vercels ordinarie kö. Sluggen bokas så att plan-ja senare använder samma repo. Gamla förslag utan kvitto markeras ersatta först när ett nytt uppdrag faktiskt kan läggas genom ordinarie planeringsgrindar. Om GitHub redan har ett omärkt repo på namnet lämnas det orört.
- PostgreSQL 16: läskvitto och avvisning, repo från godkänd målprofil utan Vercel, nytt uppdrag trots gammalt förslag, plan-ja till ordinarie provisionering, källkontroll 327, återställning och återinstallation verifierade lokalt. Ny SQL-version kräver granskning, GitHub CI och drift-ja.

- Fristående granskning av `0e64f786`: en UUID i GitHub-repots privata metadata gör att ett avbrott före projektmarkören kan plockas upp. Repojobbets mallcommit använder GitHubs dokumenterade `[skip ci]` för push; Vercel och byggjobb kan först startas på den ordinarie vägen. Omplaneringen tar låset på den väntande ägarfrågan före planraden. Ny SQL-hash i STATUS gäller för drift-ja.

- 30 november: main intagen efter driften av 371 och 372. Det äldre nattprovet hoppar över 383 som kräver 333:s senare databasschema. Molnprovet simulerar att kön för privata planeringsrepon är tom. Ny granskning och CI återstår på #1187.

- Fristående granskning av e09d24f5: importprovet behövde den uppdaterade hashen för 327:s källgrind, och återställningen kunde tappa ett ofullständigt repokvitto. Båda rättade med PG16-prov. Självtestets resultatkolumn heter nu test enligt driftflödet. SQL- och återställningssummorna är uppdaterade i STATUS.json.

- Deltagranskningen fångade att en blockerad reporeservation kunde stoppa återställningen på obestämd tid. Återställningen tar nu bort de aktiva funktionerna och behåller den privata kvittotabellen bara om en reservation saknar slutkvitto. Ominstallation återanvänder markören. PG16 gav 330:s importprov 5/5 före och efter installation, 383:s självtest 2/2 och grönt återställningsprov med och utan ofullständigt kvitto.

- Main med X7 (#1201) intagen utan konflikt. På en lokal PostgreSQL 16-bas med driftens migrationsordning och 383 passerade alla tre incidentfall (status, åtgärd och återupptagning). 106 riktade Pythonprov kördes, ett hoppades över. SQL-filerna är oförändrade.

- 1 december: tog in `origin/main` på `ead9bf21`. Enda filkonflikten var migrationsregistret. Både 383 och 384 finns kvar med respektive ordningspost. 383:s migration och återställning är byteoförändrade. Riktade Pythonprov: 153 körda, ett överhoppat, inga fel. Efter integration återstår en ny slutgranskning och obligatorisk GitHub CI på slutlig head.

- Slutgranskningen fångade tre fel. En tom lease nekas nu även av databasen efter att ett repoförsök blockerats. Förberedelserepots GitHub-ID följer den ordinarie provisioneringens lease och spärrar byte till ett annat repo med samma namn. En oviss utgång i repokön avslutar den körningens repobatch och markeras i loggen medan den oberoende underlagsinsamlingen fortsätter. Driftprovet för 384 installerar nu 383 efter 384 och prövar båda. Nya SQL-hashar står i STATUS.json.

## Synk den 2 december

Codex integrerar #1187:s `c11f4456` med huvudgren `ebdbda81`. Migrationsregistret bevarar huvudgrenens driftkvitton för 385 och 388 och lägger till X6:s oförändrade 383-post som ej driftsatt. 383:s SQL, återställning och prov samt ägarprotokollet bevaras ordagrant. Ordinarie nya slutprov från huvudgrenen består. En ny exakt granskning och det lokala 383/390-korsprovet följer integrationsrevisionen.

Efter #1262 integrerar Codex `076dff14` i samma X6-gren. Huvudgrenens driftkvitton för 385, 388 och 395 bevaras tillsammans med det tidigare 390-kvittot. Endast 383:s befintliga reservation tillkommer i migrationsregistret. Samma SQL och korsprov gäller.

## Synk efter 386:s driftkvitto

Den 2 december integrerar Codex X6 på `dd73cf5d` med `main ddcbfdc8` enligt den befintliga reservationen. Enda konflikt var migrationsregistret. 386:s installerade version, kvitto och ordning bevaras från main, och 383:s oförändrade post förs vidare bland ännu ej driftsatta migrationer. Ägarprotokollet, 383:s SQL och återställning behåller samma bytes. Huvudgrenens tvåprojektsprov från #1230 följer med i det ordinarie 390-provet. [Samordning](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7338484172)

## Acceptansprov 3 i de ordinarie databasjobben

På `503fd359` försökte `slut-3` installera 383 i en klon av den historiska gemensamma provbasen och föll eftersom 330:s självtest saknades. När både 330 och 363 har skjutits upp kör 390:s befintliga prov den uttryckliga kontrollen utan X6. Den ska behålla `repo_saknas` och `vantar_slutbevis`. `slut-1` kör samma acceptansprov i en separat klon av 367:s driftlika kedja, med 383 återinstallerad efter återställningsprovet och med 377 installerad före provets 390. Där ska B nå `klar` med samma repokvitto och A:s låsta projekt ska förbli isolerat. Ändringen gäller provens körvägar. Fristående granskning och ordinarie CI följer den nya revisionen. [Felrapport och samordning](https://github.com/Carneteg/Project-Zeus/pull/1187#issuecomment-7341676839)
