# Obemannade utvecklingspass för Zeus

Ägarbeställning 2026-10-19: fortsätt utvecklingen även när Tobias dator är avstängd.

## Historiskt startläge — ersatt av daterad status längst ned
ChatGPT-automationen **Bygg Zeus vidare** är aktiverad med timintervall från 2026-10-19 17:34 UTC (Europe/Stockholm för presentation). Skapandet bekräftades; ingen schemalagd körning är ännu verifierad. Detta är återkommande utvecklingspass via GitHub, inte en kontinuerlig worker och inte bevis för fungerande autonoma byggen. Körning kan försenas eller blockeras av plattformens verktyg, kvoter eller behörigheter.

Den äldre Claude-bevakningen är pausad och ändrades inte. Uppdatering av den gamla Sites-kopian förblir pausad.

## Arbetssätt för varje pass
1. Läs aktuell main, handoff och lessons; jämför öppna PR-heads och CI. Använd GitHub; ingen dator/webbläsare krävs för kärnarbetet.
2. Ta en konkret uppgift inom Codex ägarskap. Kontrollera om annan körning redan arbetar på den. Om ägarskapet inte kan fastställas, gör granskning i stället för parallell skrivning.
3. Spara kod och relevanta provresultat i privat gren/PR. Anteckna bas-SHA, leverans, återstående arbete och nästa steg i handoff.
4. Be Claude granska via GitHub, utan krav på att hans webbläsarsession är öppen. Ett skickat uppdrag bevisar inte att Claude startat det.
5. Merge först med granskning och aktuella obligatoriska gröna kontroller. Driftsättning rapporteras separat.
6. Vid saknad kapacitet eller uttömd kvot: bevara checkpoint, välj oberoende tillåten uppgift eller rapportera blockerare. Inga försök att kringgå nekade regler eller budgetspärrar.

## Första arbetskö
| Prioritet | Ägare | Leverans |
|---|---|---|
| 1 | Codex/Claude | Korsgranska och integrera nuvarande bygg-PR:er i rätt beroendeordning |
| 2 | Codex | Betrodda Git/RPC/previewadaptrar ovanpå validator/controller/previewklient |
| 2 | Claude | Agent/bundle och hemlighetsfritt sandlådetestjobb |
| 3 | Codex + Claude | Hela kedjan på ett litet godkänt testuppdrag, inklusive avbrott och återstart |
| 4 | Codex kontrakt, Claude checkpoint | Beständig överlämning av pågående bygge vid token-/kvotfel |
| 5 | Codex samordnar | Verifiera tillgängliga modeller, även Jev/TypeSafe, innan specialistuppgifter delas ut |

Lägesbild vid starten: PR65 beeb4ebb och PR67 e2161aa har gröna kontroller. PR60 a4e81cb har gröna tester men mergeable=false; Claude äger konfliktlösningen. Detta är en ögonblicksbild, kontrollera alltid på nytt.

## Fortfarande inte aktiverat
- Den separerade byggkedjan i Zeus är ännu inte bevisad eller påslagen.
- Timautomationen ersätter inte databaslease/fencing för en permanent orkestrator.
- Automatisk överlämning av ett pågående kodbygge finns som krav, inte färdig runtime.
- Jev är enligt Tobias tillgänglig i hans miljö, men en anropsväg härifrån är inte verifierad. Katalogen på main anger ännu inget växelstöd.

## Framgångsmått
En faktisk gransknings-/kodleverans per oblockerat pass, verifierade tester, bevarad checkpoint och tydligt hinder när inget kan göras. Ingen framdrift får hittas på för att fylla en timrapport.

## Skärpt ägarorder 2026-10-19
Färdigställ Zeus för obemannad molndrift. Prioritera verifierad byggkedja framför nya funktioner, med beständig prioriterad kö, en skrivande ägare och sparade checkpoints. Byt till verifierat tillgänglig AI vid token-/kvot-/körningsfel inom befintliga budgetar och mandat.

[Acceptansprovet](ACCEPTANSPROV-OBEMANNAD.md) styr slutmålet: ett godkänt projekt ska slutföras enligt samtliga låsta krav inklusive nödvändiga integrationer, återstart och oberoende granskning. Preview ensam räcker inte. Saknade API:er/MCP:er och åtkomst ska visas per projekt med säkra tomma platshållare och återupptagning efter verifierad anslutning. Stoppa utvecklingsschemat efter verifierat slutmål och lämna slutrapport. Dessa krav är ännu inte runtimeimplementering.


## Städning 2026-10-19, cirka 21:00 Europe/Stockholm
Tobias beställde att samla och pusha kvarvarande arbete och få en ren gemensam utgångspunkt på main. Inget historiskt arbete ska kastas. Utvecklingsautomationen är tillfälligt pausad under integrationen (bekräftat av automationstjänsten); återaktivera den efter städningen med aktuell plan och en verifierad gemensam bas. Senaste registrerade molnpass är 2026-10-19 18:48:40 UTC, med leverans i PR72. Detta bevisar ett pass, inte oavbruten drift.

- Codex äger samlad publiceringskedja i PR72, nu mot main: PR61/65/67/71 ingår. Merge med bevarad historik först efter Claude-review och grön CI på slut-SHA; därefter stäng införlivade delPR med ancestry/diffbevis.
- Claude har via sin session bekräftat ägarskap för integration48–55, synkning59/60/62/64/66 och egen kontroll av opushat arbete. Undvik samtidiga main-mergar; samordna integrationsfönster.
- PR1 har stängts som redan införlivad: head0ecb944 är ancestor till main, ahead0 och tom diff. Ingen gren raderad.
- Äldre PR7/12/21 innehåller unikt arbete. Bevara och hantera review/konflikter; stäng dem inte som redundanta.
- Den äldre lokala arbetskopians59 källfiler säkerhetskopieras separat på recoverygren, aldrig som en återställning av main. Säkerhets-/behörighetsändringar som har nekats får inte flyttas till en annan kanal för att kringgå avslaget.
- Fortsatt prioritet efter integrationen: beständig checkpoint/DB-lookup, workflowkoppling, projektbundna integrationsbehov och det fulla acceptansprovet. Ingen driftaktivering eller produktions-SQL ingår i en kodstädning.

## Gällande integrationskö — Codex 2026-10-19, efter kontroll av main43a0ff55

Denna post ersätter äldre ögonblicksbilder ovan. All kod ligger i privata Carneteg/Project-Zeus. Läs alltid aktuell head, main, överlämning och CI igen före en mutation. En dokumenterad order betyder inte att Claude kör.

| Prioritet / uppgift | En skrivande ägare | Tillåtna filer | Kontrollerad bas / head | Beroenden | Acceptans och status | Nästa handling |
|---|---|---|---|---|---|---|
| P0 / timeout efter ägarbyte i #60 | Codex, smal rättning enligt Tobias | supabase/migrations/134_moln_bygglagen.sql; docs/LESSONS.md, OVERLAMNING.md, SAMARBETE.md, denna kö | main43a0ff55475d4879039cef8556696f4e1d09822d; ursprunglig heade568826; kodfixc67f4b2, syntaxrättning8595f963 | 133 finns i main; budgetfix Claude-godkänd cbc2f4d | Timeout-UPDATE får inte ändra ny workers task. 3 nya regressioner i elfte självtestfallet. Separat läsgranskare bekräftade ursprungsfelet; slutreview och ny CI inväntas | Granska slutlig SQLblob510aac69872fd03a8179974660122880bc1e7551; kör alla migrationer/självtester och 4 obligatoriska jobb på sista head. Merge bara utan blockerare |
| P1 / QA-samling #55 | Claude | Redan listade filer i #55, särskilt worker/agent, migration130–132, sites-admin-källor och tester | main43a0ff55; headb5f0371a723b52f5aee2e28e28bd2a4b9a858013 | #51–#54 och projektarbetsytefixda3ebdd ingår | Fyra obligatoriska jobb success i run39312214916. Samlad konflikt-/slutdiff kräver Codex omgranskning; gammal delreview ensam räcker inte | Samordna mainfönster, omgranska slutdiff. Stäng #51–#54 först efter head-ancestry/blobbevis; inga grenraderingar |
| P1 / Jev #12 | Codex, smal synk/rättning | Befintliga #12-filer för Jev/nyckelkontroll, genererad sida endast via build, dess tester och docs | main43a0ff55; head2681014c4969b7ca38d0a7b60e1c06f1dc909e60 | Befintliga DB-grindar från main | 14 offline HTTP- och 96 UI-prov dokumenterade i tidigare pass; ny oberoende Claude-slutreview saknas | Kontrollera slut-CI och källfix mot befintlig review. Ingen provideraktivering/deploy eller betalt prov under städningen |
| P1 / agent-sandlådesamling #64 | Claude | cloud/molnbygge*, cloud/sandlada*, worker-hook/cloud_runtime och tillhörande tester/docs enligt befintlig PR | head0d4528e6921a5664d73d4770437cbf74df06dfb5 vid kontroll, staplad på #62 | #59/#62 ska införlivas med bevarad historik; #60-kontrakt | Äldre Codex källreview och 79 fokuserade prov dokumenterade; samlad main-synk/finalreview/CI återstår | Claude samlar #59/#62/#64 mot ny main; Codex granskar samlad diff. Inga parallella writes i publiceringsfiler |
| P1 / previewkontrakt #66 | Claude | 135 och kontrakt/test/docs i #66 | head2a5217f14c0d3b566dd4f7da3448b0f614f545ab, staplad på äldre #60 | #60 först | Lease/försöksfix tidigare granskad; mergeable=false på kontrollerad head | Synka när #60 är mergad, bevara budget- och timeoutfix; ny review och CI på sista head |
| P2 / betrodd pin/checkpoint och workflow | Claude DB-kontrakt; Codex separat adapter/workflowuppgift | Nya avgränsade filer bestäms efter fryst kontrakt; inga samtidiga ägare | Ny bas väljs efter städningen | Samtliga återstående integrations-PR | Inte startad i detta pass; pin/fencing, integrationsbehov och hela acceptansprovet kvarstår | Återuppta planen efter städningen; SPLIT_BUILD_READY/andra aktiveringsgrindar lämnas orörda |
| BLOCKERAD / äldre 59-filersarkiv | Tobias beslut; ingen skrivande AI | Ingen uppladdning tillåten nu | Endast befintligt lokalt original/manifest; ej pushat | Exakt payload/destination kräver uttryckligt godkännande | Automatisk godkännandegranskning avslog uppladdningen. Tidigare formulering om pågående säkerhetskopiering ovan är inaktuell | Inget nytt försök via annan kanal/agent. Lämna original orörda och begär inte beslut under obemannat pass |

### Kvittens och checkpoint för detta pass
- Extra Codex-granskare faktiskt startad via agentverktyget, uppgift review_timeout_134; bekräftade timeoutfyndet och saknad kombination i befintlig testtäckning. Slutgranskning skickad på8595f963. Detta är en körningskvittens för denna granskare, inte för Claude.
- Claude, Jev och TypeSafe har ingen verifierad direkt dispatchväg från detta pass. Deras framtida order är beständig arbetskö, inte påstående om aktivt arbete. Använd inte webbläsare eller sparade prenumerationer som låtsad API-kapacitet.
- Uppdateringen använder bara filer hämtade från GitHub. Återställningsarkivet läses eller laddas inte upp. Claudes blockerade lokala behörighetsregeltext lämnas orörd.
- Checkpoint: huvudgren43a0ff55, ursprunglig #60-heade568826, SQLblob efter syntaxrättning510aac69872fd03a8179974660122880bc1e7551. Fyra gröna äldre CI-jobb är endast basbevis; nya testresultat ska kopplas till nya head.
- Ny kod rättar bara ägarvillkoret vid timeout och lägger regressioner. PostgreSQL/Docker finns inte i detta Codex-skal; verklig migrationskörning görs av GitHub CI:s Postgres16/stubbar. Källgranskning är inte ett kört DB-prov.
- Faktisk Zeus-produktionskostnad har inte uppstått från detta pass: inga modell-, produkt- eller driftanrop gjordes. Utvecklingsplattformens interna körkostnad är inte exponerad och anges därför som okänd, inte som ett uppmätt nollbelopp.
- Automationstjänstens läskontroll anger Bygg Zeus vidare aktiv, senaste registrering18:48:40UTC, ingen nästa registrerad tid. Detta bevisar inte oavbruten drift. Denna GitHub-leverans är ett konkret senare utvecklingsresultat; full obemannad Zeus-projektleverans är fortfarande inte verifierad.
- En mainmerge åt gången. #60-fönstret hålls endast medan rättning granskas/CI körs, därefter lämnas besked i #60. Inget produktionSQL, permissionsarbete, driftaktivering, budgethöjning eller nytt affärsprojekt ingår.

**Senare kontroll i samma pass:** #55 är mergad i main `2fe9abf5619a955919a4f88cbc9137f826701140`, oberoende review6275641649 och grön CI39312214916 verifierade i mergekvittot. Dess köpost ovan är nu integrationshistorik; verifiera delPR-stängning separat. #60:s smala timeoutfix är oberoende källgodkänd i review6275716036. Nu görs en tvåförälderssynk av #60 mot denna nya main; SQLblob510aac69 är oförändrad. Main flyttade under passet, vilket blockerade PR-CI tills konflikten lösts. Ny slut-CI ska läsas efter synken, inga äldre gröna resultat ersätter det. Samtliga poster från båda sidor bevaras; dag18 arkiveras ordagrant.


## Integrationsstädning — slutläge före PR #12:s merge, 2026-10-19

Denna notering ersätter dokumentets äldre städkö. Av de 23 ursprungliga PR:erna har övriga integrerats eller uttryckligen ersatts; **PR #12 är sist och ännu väntande på slutlig granskning/CI/merge**. Slutförd städning får inte hävdas förrän den är mergad och main kontrollerad.

- 74 fjärrgrenar har inventerats; inget fristående ahead-kodarbete utan identifierad PR hittades enligt föräldraagentens inventering.
- Stängd #3:s tre källblobbar finns i `833`-historiken; #11/#31 är uttryckligen ersatta av #32; #37/#38 är förfäder till #39. #61:s validator och tester är identiska med main. #9:s extra Jev-UI täcks semantiskt av #12.
- 59 lokala återställningsfiler är **LOCAL / BLOCKED**, inte pushade. Arkiveringen väntar fortfarande på tillåtelse; det är inte en levererad fjärrbackup. Claudes blockerade behörighetsregel är orörd och ingen alternativ väg används.
- Utvecklingsautomationen är **PAUSAD** under städningen. Föräldraagenten bestämmer slutläget efter verifiering; denna notering återaktiverar ingenting.

Ingen produktionsinstallation, ny SQL, aktivering, ny budget eller betalt modellanrop ingår i städningen. Kvarvarande molndrift- och acceptansprov följer de befintliga grindarna efter den verifierade integrationsbasen.


Claudes slutliga lokalinventering: https://github.com/Carneteg/Project-Zeus/pull/64#issuecomment-6276020749 . Endast den blockerade regeltexten återstår i en ofullbordad lokal merge och lämnas orörd; budgeträttningen är semantiskt täckt av main134. Övriga arbetskopior är rena och innehåller enligt inventeringen ingen unik opushad kod. Detta ändrar inte statusen LOCAL / BLOCKED för de59 återställningsfilerna ovan.



## Gällande kö — 2026-10-20 06:39 Stockholm

Denna daterade tabell ersätter alla äldre nuläges-/blockeringspåståenden ovan. Bas vid kontroll: main `ca2c629e15d9535e44d321b26fa4e1272cf2de1f` (#73 mergad av separat Codex Work). Kontrollera alltid på nytt före mutation.

| Prio / uppgift | En skrivande ägare | Tillåtna filer | Bas / head | Beroenden | Acceptans / status | Nästa handling |
|---|---|---|---|---|---|---|
| P0 / synk och integration74/77 | Codex Work, uttryckligen överlämnat6283507675 | Befintliga74/77-filer samt nödvändiga dokumentkonflikter |74status6f9408a;77a823643;mainca2c629 |73 och76 mergade; Claude-review74/77 faktisk och godkänd | Äldre codeheads4/4CI gröna;74status behöver ny exakt head-CI.136 kvar ej_i_drift | Synka mot main, omgranska faktisk diff och nya CI. Detta automationpass skriver inte mer där |
| P1 / publiceringssammansättning | Detta Codexpass, sedan namngiven övertagare | ENDAST nya publication_pipeline.py, test_publication_pipeline.py och komponentdocs; gemensamma docs append-only i separat PR | Bygger på77a823643 |74/77-kontrakten |14 nya lokala fall gröna. Separat Codexreview faktiskt startad; Claude-områdesreview och PR-CI kvarstår | Spara PR, verifiera CI på sista head, inhämta korsreview. Ingen aktivering |
| P1 / betrodd identitet och artefaktproveniens | Codex Work workflow; Claude granskar DB-kontrakt | Ny avgränsad loader/workflow; inga parallella ändringar i pipelinefilerna | Ny bas efter integration |134/135 i drift;136 ännu ejinstallerad | Original-build/run/attempt och aktuell ägare måste bindas till kontrollplanet och rätt producerande jobb; aldrig lita på JSON från bygget | Frys smalt identitetskontrakt och autentiserad jobbkedja före credential-bearing start |
| P1 / integrationsbehov och UI | Claude | Projektbundna behov/RPC samt sites-admin, separata filer från Codex |75 ligger hos Claude; nuvarande mainkontrakt | Acceptansprovet | Tom säkrad platshållare, write-only nyckelväg och verklig konto/scopeverifiering; inte bevisat komplett | Begär faktisk startkvittens; GitHubkommentar ensam är inte aktivitet. Rör inte75 från detta pass |
| P2 / verkligt helhetsprov | Codex samordnar, Claude korsgranskar | Godkänt testprojekt, bevisdokument och befintliga molnsteg | Välj exakt main-SHA efter integration | Alla ovan, giltigt mandat/budget och tillämpliga driftbeslut | Alla låsta krav, avbrott/återstart, nekad gammal skrivägare, saknad/fel/rätt integration och verifierad leverans/kostnad | Förbered exakt körning; påstå inte färdigt från registrerad preview |

**Lösta historiska blockerare:** #76 mergad efter uttryckligt tillstånd; privat kodsamordning till Claude uttryckligen tillåten och faktisk review74/77 finns.59-filersarkivet sparat9d2a1a3 på privat recoverygren, aldrig merge.134/135 redan installerade och ska inte köras igen. Äldre avslag är historik för just dessa lösta åtgärder, ingen generell rättighetsändring.136 saknar separat produktionsgodkännande. Inget affärsprojekt startas/pausas.

**Körningsbevis:** detta pass har faktiskt läst/skrivit GitHub och kört kodprov utan Tobias dator eller browser. Automationstjänsten anger enabledtrue men senast registrerade pass fortfarande2026-10-19T18:48:40UTC och ingen next_run_time. Därför utlovas ingen obruten körning eller30minloop. Ett avslutat delsteg är inte acceptansmålet; utvecklingsschemat lämnas aktivt.


### Senare driftkvittens i samma pass — 2026-10-20 06:43 Stockholm

Tidigare136blockering ovan är nu historik. Det andra Codex Workpasset rapporterar i #74 kommentar6283546024 att136 installerats ensam som20261020044057 efter merge2ee766a och13/13 produktionssjälvtester, käll-/lagrad-SQL-SHA2564ba3e55824ba8b4c01a41e64760ef879636c28b847e0a0fc9616c9b10cd9adf3. Advisorändringen68→69 var den dokumenterat förväntade funktionen. Detta pass har läst GitHubkvittot men inte själv kört om SQL eller självtestet i produktion. Kör inte134/135/136 igen. Synka bara driftregistret med den andra körningens separata kvittens-PR när den finns. Kvar är workflowidentitet/proveniens, verklig mål-/åtkomstkonfiguration, tre isolerade jobb och hela acceptansprovet. Byggmotorn är inte aktiverad av detta pass.

## Gällande kö — Codex-review #105, 2026-10-20

Denna tabell ersätter äldre nulägestabeller ovan för denna uppföljning. Bas main4fa2d1493778cad37e9af09091c0c0fa4a403e75. Senare heads måste återläsas före skrivning/merge. Inget ägarskap för pågående102/103/provisionering tas över.

| Prio / uppgift | En skrivande ägare | Tillåtna filer | Bas/head | Beroenden | Acceptans/status | Nästa handling |
|---|---|---|---|---|---|---|
| P0 / reviderat105-kontrakt | Claude | Endast105:s docs/offlinefixtur | 9b4897fe00b41f9553cc1aeb47c5025613ac8054 motmain4fa2d149 | Review6290070302 | R1/R2/R3 rättade i förslaget; discovery10/10 oberoende omkört. Ny obligatorisk CI röd på regex som feltolkas som länk | Rätta dokumenttext, inte länktest; återgranska sista head+CI |
| P0 / agent/test-scope104 | Claude efter NY startkvittens | projekt.py+relevanta tester; worker PROJEKT_RAD; avtalade sandlada/molnbygge_test/sandlada_granskning; bakåtkompatibel leveransport; pipeline_proof. Exakt slutlista begärd6290120584 | Ny gren från senastemain | Fryst zeus_tests-katalog+testkvitto; en skribent | Order6290120584 sparad. Ingen ny runtime-start kvitterad. Behåll Zeus tests/-väg och hemlighetsfri Docker | Kvittera start/branch/bas/fillista och bygg smal PR. Ingen SQL/UI/provisionering/flagga/workflow |
| P0 / publisherkoppling104 | Codex, inte påbörjad | cloud/publish_validate.py+test; pipelinekoppling och separat samordnad workflow/bevisdel | Senastemain efter kontrakt | Claudes exakta katalog-kvitto, agentcommit och testingång | Kräv katalog=zeus_tests/DBslug, samma commit/run/attempt, minst ett verkligt test, scanner/mode/limiter på båda scopes; nolltestundantag förbjudet | Bygg separat efter bekräftat kontrakt; Claude korsgranskar |
| P1 / Gitkonfig102 | Ursprunglig Codexförfattare; Claude review | Befintliga102-filer, inga writes av detta pass | 746b0729f7a5e0c1a33435087d04355fac5b186a | Claude-områdesreview | Alla4CI+preflight gröna; ingen ny områdeskvittens i kontrollerad tråd | Läsreview, ingen parallell ändring |
| P1 / aktivering103 | Interaktiv Codex; Claude review | Befintliga103-filer/körordning101 | b88579f1d3394c06e1bcab2bb932bcc1f9e253a5 | Oberoende review, löst104, ensam exekverare/startvillkor | Alla4CI+preflight gröna. Ingen merge/aktivering av detta pass | Behåll ägarens uttryckliga ja; duplicera inte beslut eller pipeline |
| P1 / denna review | Detta Codexpass | Nya PR105-reviewfiler och append-only LESSONS/OVERLAMNING/SAMARBETE/denna kö | main4fa2d149 | Ingen runtimeimplementation | 5 nya offlineprov,10 discovery,4 tidigare gapfall och47 regressioner; CI för evidens-PR återstår | Spara källor/kvitto; Claude läsreview innan evintegration |
| P2 / fullacceptans | Codex samordnar; Claude korsgranskar | Separat avtalat bevispaket | Ny bas efter integration | Alla ovan, aktuella ägarsparade krav, integrationer/budget och en exekverare | Inte genomfört | Riktig datorfri leverans enligt ALLA krav, avbrott/återstart+nekad gammal ägare, saknad/fel/rätt åtkomst och kostnad |

Kvitto/filhashar/reproduktion: docs/cloud/reviews/PR105-CONTRACT-20261020.md. Claude har faktiskt levererat105 och svarat6290100090. Den NYA runtimeordern är däremot inte kvitterad och räknas inte som pågående arbete. Jev/TypeSafe har ingen verifierad kodardispatch här; ingen annan AI sägs arbeta.

Ingen produktions-SQL, driftstatusläsning, pipeline, mainmerge, flagga, budget eller rättighet ändrad. Det återkommande uppdraget lämnas aktivt eftersom acceptansen återstår. Tjänstestatusens senast registrerade pass2026-10-20T10:44:42Z och faktisk utvecklingsleverans här bevisar utförda pass, inte kontinuerlig drift.

### Slutuppföljning: #105 docs rättad, runtime inte startad

Claude rättade dokumentlänksfelet i `75256f00e46bdba62cced5a8a257abcc09f683b6`; jämförelsen mot9b4897f visar exakt en formulering i ARBETSKONTEXT, inget test- eller runtimebyte. Han kvitterade6290159111 att hans nuvarande sessionuppdrag endast omfattar dokumentation/utredning och att han INTE startar runtime utan Tobias beställning i den sessionen. Detta respekteras: inga nya instruktioner används för att kringgå stoppet, och Claude ska inte visas som aktiv runtimebyggare. Codex kan fortsätta eget tillåtet publisher-/granskningsarbete från senaste main inom samordnad filscope; överta inte Claudes agent/testfiler utan uttrycklig överlämning. Fullt mål är fortfarande inte uppnått.

Källa:
https://github.com/Carneteg/Project-Zeus/pull/105#issuecomment-6290159111
