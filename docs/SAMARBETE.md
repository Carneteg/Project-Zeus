# Samarbete: så bygger vi Zeus

*Beslutat av ägaren 2026-10-11. Läs hela filen i början av varje pass.
Skriv din passanteckning längst ned innan du avslutar.*


## Kommandobryggan från 2026-10-18 (Tobias)

Kommandobryggan körs fristående på Vercel från main: `https://project-zeus-sites-admin.vercel.app`. **Claude äger `sites-admin/`**, alltså gränssnittet och dess tester. ChatGPT äger molnadaptern (`cloud_runtime.py`, `cloud/`, molnflödena), granskar och ger råd. Ändringar i den andras område går som PR (OVERLAMNING.md, regel 3). Tobias bekräftade Vercel-adressen 2026-10-18; Sites-kopian är avvecklad och inget mer publiceras dit.

## Överlämningar från 2026-10-18 (Tobias)

Öppna punkter mellan Claude och ChatGPT står i [OVERLAMNING.md](OVERLAMNING.md). Läs den i början av varje pass och efter varje push. Den har fem regler:
1. Det som körs är det som ligger på main. Kommandobryggan publiceras bara från main.
2. Överlämningar skrivs i OVERLAMNING.md.
3. Ändringar i den andras område går via PR och granskas av den som äger området.
4. Driftstatus kontrolleras före "klart".
5. main är skyddad sedan 2026-10-18. Allt går via PR med fyra gröna kontroller, och granskningen skrivs i OVERLAMNING.md.

## Styrdokument från 2026-10-19 (Tobias)

Läget för Zeus kapaciteter står i [KAPACITETSREGISTER.md](KAPACITETSREGISTER.md), med nivåerna beskrivet, kodat, testat lokalt, i drift och verifierat i drift. Förbättringsprogrammet BO-ZEUS-00–08 och dess status står i [build-orders/INDEX.md](build-orders/INDEX.md). Ordet "klar" används aldrig utan nivå.

## Research (underlag, inget mandat)

- [TikTok, paket 1 (2026-10-18)](research/2026-10-18-tiktok.md): ChatGPT:s fynd från Tobias gillade videor, jämförda med Zeus. Fynden är Paperclip, Superpowers, Glasser, en innehållsstudio, LinkedIn och Jarvis. Inget är installerat eller köpt; förslagen väntar på Tobias beslut.
- [TikTok, paket 2 (2026-10-18)](research/2026-10-18-tiktok-paket-2.md): hela Gillar-listan (636 poster) från ChatGPT, jämförd med Zeus. Spåren är n8n-mönster, OpusClip, designreferens före kod, Tango, mobilappar, rapportering, minne och media. Inget är installerat; de bästa spåren är återbruk av eget innehåll och designreferens före kod.
- [TikTok, paket 2, bilaga: länkregister (2026-10-18)](research/2026-10-18-tiktok-paket-2-register.md): 179 poster som kan ha nytta för teknik, rapporter eller innehåll, avdubblerade mot paket 1 och 2. Varje post har en status: researchkö, låg prioritet, täcks redan, ej relevant eller oklart. Det är en researchkö, inte ett mandat.
- [TikTok, paket 3: fördjupning (2026-10-18)](research/2026-10-18-tiktok-paket-3.md): verktyg som ChatGPT identifierat i videobilden. Första kandidaten är TestSprite för oberoende acceptanstester. Den jämförs först med en egen Playwright-resa. Rocket, Emergent, TopoExport och Ardor.cloud bedöms som ingen åtgärd eller överlapp.
  Kompletteringen fördjupar de 128 oklara posterna. Den rangordnar röst till idékort först och rapportmall med åtgärd och ansvar som tvåa; flerkanalsdistribution och bildvarianter är villkorade.

## Styrande uppdrag från 2026-10-12 kl. 16:12 — version 1.2

Läs [ZEUS-UPPDRAG.md](ZEUS-UPPDRAG.md) före arbete. Tobias har gjort Zeus till ett leveranssystem för sina beställningar. Modellväxeln prioriteras; rådet utvärderar och Tobias godkänner före bygge. Egen bevakning, idéjakt och initiativ ska upphöra. Noten gäller före äldre instruktioner där de krockar.

**Genomförandegodkännande 2026-10-12 kl. 16:54:** B1–B12 är godkända. Godkänd betyder inte genomförd. Databasändringar som tar bort eller skriver över data (DROP, DELETE, TRUNCATE, UPDATE utan WHERE) kräver först exakt SQL, test på Supabase-branch, torrkörning och därefter Tobias uttryckliga produktionsgodkännande. Befintlig Claude/ChatGPT-ansvarsfördelning gäller. Se ZEUS-UPPDRAG v1.2.

## Tidigare ordning (endast där förenlig med uppdrag v1.2): spec v4, avsnitt 0 (Tobias 2026-10-11)

Avsnitt 0 gäller före avsnitt 1–17 och äldre roller/passanteckningar i denna fil. Claude Code bygger och äger växeln som Supabase Edge Function i zxxxmxrhvhxpvgqebqhb, Vault och contracts/. ChatGPT äger enbart Sites-gränssnittet: nyckelsidan, vyn Växeln och projektvyn. Sites skriver nyckeln via RPC och läser aldrig värdet; ingen service_role i Sites.

Första versionen gäller bara arbetsytan zeus (inklusive elpris). Andra arbetsytor införs först efter 14 dagars fungerande drift. Jev, svarscache, inlärd routning, röststyrning, projektmallar, automatiskt godkännande och AI-jobb-till-kod är pausade. Fast routning ändras av Tobias; 10 provuppgifter med facit per använd klass körs vid prompt-/routningsändring.

Claude äger SQL-migrationer och JSON-scheman i contracts/; Sites anpassas först när dessa finns. Kontraktsändringar kräver samtidiga teständringar och GitHub Actions testar båda sidor vid varje push. Databasmigrationer testas på Supabase-branch före drift. Exekveraren behöver förnyat lås, idempotenta sidoeffekter och felkö efter tre försök. Läsning av externt innehåll separeras från publicerings-/betalningsverktyg. Extern påverkan kräver beslutskö eller ägargodkänd regel. Hemligheter får aldrig hamna i promptar.

## Roller

| Vem | Ansvar | Rör inte |
|---|---|---|
| **Ägaren (Tobias)** | Godkänner. Allt som binder Refraim AB, rör pengar eller lämnar maskinen kräver ägarens klick i beslutskön. | — |
| **Board OS** | Föreslår: projekt, uppdrag, köp och prioriteringar. Arbetar inom taken. | Godkänner aldrig sina egna förslag (databasen vägrar). |
| **ChatGPT** | Molnadaptern (`cloud_runtime.py`, `cloud/`, molnflödena) och granskning/råd. Adminytan ägdes av ChatGPT till 2026-10-18. | Migrationer, worker-/agentkod och `sites-admin/` utan att Claude granskar. |
| **Claude** | Kod, tester, migrationer och kontrakt: `worker_v1_2.py`, `desktop_agent_v1_2.py`, `safety_v2.py`, `supabase/migrations/`, `contracts/`, `products/`, `tests/`, och sedan 2026-10-18 **Kommandobryggan** (`sites-admin/`, Vercel). Granskar ändringar som rör kontrollplanet. | Molnadapterns drift utan ChatGPT:s granskning. |

Den gamla adminsidan `project-zeus-admin.vercel.app` (`admin/`) låses när
Kommandobryggan klarar allt den klarar. Fram till dess körs samma tester mot
båda sidorna.

## Regler

1. **En sanning.** GitHub `Carneteg/Project-Zeus`, gren `main`, och Supabase
   `zxxxmxrhvhxpvgqebqhb` är den enda sanningen. Det som bara finns i en
   chatt, en Site eller en lokal kopia gäller inte förrän det ligger där.
   Inget annat Supabase-projekt rörs, inte ens för att titta.
2. **Passlogg.** Den som avslutar ett pass skriver i passloggen nedan vad som
   gjorts och vad som återstår. En anteckning per pass, nyast längst ned,
   med datum och vem som skrev den.
3. **En exekverare.** Det får bara finnas en som kör uppdrag ur kön. När
   molnagenten går live stängs den lokala workern av: nödstoppet för
   `tobias-pc-1` slås av och `uninstall-autostart.bat` körs på PC:n. Två
   exekverare mot samma kö är felet c7d65f2 rättade på en maskin. Delar två
   processer dessutom worker-namn, och därmed worker-id, lägger
   `recover_interrupted_tasks` tillbaka den andras pågående uppdrag. Molnagenten
   ska därför ha ett eget `WORKER_NAME`.
4. **Ingen service_role i en webbsida.** Kommandobryggan och Vercel-adminen
   använder bara publishable-nyckeln och ägarens inloggning, och RLS släpper
   bara igenom ägarkontot. Service role finns bara där exekveraren kör: PC:ns
   `.env` i dag, molnagentens hemliga variabler sedan.
5. **Taken och grindarna ligger kvar som databastriggers.** 500 kr per köp,
   500 kr per månad för hela Zeus, 10 aktiva projekt, 12 uppdrag per dygn från styrelsen,
   att styrelsen inte kan godkänna sina egna förslag och att verifierad
   intäkt kräver en namngiven källa. Ingen sida och ingen agent får flytta en
   spärr till sidlogik eller kod.
6. **Uppdrag hämtas bara via `claim_next_task`.** Molnagenten tar uppdrag med
   samma RPC som workern, rapporterar `capabilities` i `agent_workers` och
   följer nödstoppet mellan varje steg.

## Passlogg

Äldre poster ligger i `docs/samarbete/arkiv/` (en fil per dag, 2026-10-11 till 2026-10-19). Regel: när filen passerar 50 000 tecken flyttas hela dagar dit, ordagrant och äldst först. Kontraktstestet stoppar en fil över 60 000 tecken.


### 2026-10-20, Codex — återstart och checkpointkoppling

Byggt klientorkestrering och 19 prov för CAS, förlorad kvittens, omstart och gammal ägare; ingen beständig backend eller driftaktivering. Driftblockerare och exakta nästa uppgifter står i OVERLAMNING och docs/cloud/DEPLOYMENT-CHECKPOINT.md. 59-filersarkivet är verifierat sparat på separat recoverygren, commit9d2a1a3, utan blockerad regeltext och utan merge. Dag19 har arkiverats ordagrant för CI:s storleksgräns.

### 2026-10-20, Codex — backend136 och återhämtningskoppling

PR74 staplad på73: beständig pin, fryst mål, workflowidentitet/fence, begränsad återhämtningskö och RPC-/klientkoppling.138/138 fokuserade lokala Pythonprov gröna. Första CIhead0ea129ed gav PostgreSQLsjälvtest13/13; slutkompletteringen med äldre-run-spärr kräver nyCI och Claude-review. Ingen produktion eller aktivering. Detaljer/bevis i OVERLAMNING och DEPLOYMENT-CHECKPOINT-136.md.



### 2026-10-20, Codex — publiceringssammansättning och verifierat obemannat pass

Kontrollerade aktuell GitHubkod, styrdokument, plan63:s båda kompletteringar, acceptansprov, Claude-review74/77 och fyra gröna CI-jobb på kontrollerade heads. STATUS-only i74 blev6f9408a; efter upptäckt parallell Codex Work-körning överläts alla fortsatta74/77-writes i kommentar6283507675. Den andra körningens #73-merge ca2c629 är verifierad, inte utförd av detta pass.

Byggt publication_pipeline och14 nya integrationsprov över riktiga lokala Gitbundles/create-only CAS och befintliga controllers/transportadaptrar. DB/HTTP är simulerade, alla nycklar syntetiska. Provade båda typerna projekt/zeus, separerad original-/ägaridentitet, förlorade kvittenser och återstart, stopp före felaktig push/metadata/registrering och hemlighetsseparation. Separat läsgranskare har faktiskt startats och kör proven; slutresultat/head/CI sparas i PR. Ingen extern Gitpush från komponenten, riktig nyckelläsning, produktionsSQL eller aktivering. Detta är ett konkret schemalagt utvecklingsresultat; tjänstens äldre last_run_time är inte bevis för varje annan körning. Utvecklingsplattformens kostnad är okänd, ingen verklig Zeus-modell-/driftkostnad mättes här. Nästa steg och filägare finns i överlämningen/kön.

Senare i samma pass: #74 är mergad och separat Codex Work lämnar faktiskt produktionskvitto6283546024 för136version20261020044057/13av13grönt. Jag har läst kvittot, inte kört SQL eller verifierat det oberoende i DB. Äldre136blockerare ovan är ersatt; ingen omkörning. #78:s två kod/testhashar är oförändrade och162/162 lokal totalsvit grön.

### 2026-10-20, Codex — workflowkomposition, inte liveaktivering

Tobias bad oss fortsätta helhetskedjan och lät Claude godkänna/merga75. Överlämningen är mottagen i Claudes session; han äger75/79/ny137. Codex bygger pipelinekomposition och syntetiskt trejobbsprov med originalpaket separat från testresultat, samma run/attempt/commit och kvittensförlust utan dubbelpush. 77/77 lokala relevanta prov gröna; riktig Docker och komplett repo verifieras i PRCI. Verifierat kontraktsgap:134hamta saknar fullsnapshot och service_role saknar avsiktligt SELECT påbyggtabell. Minsta läsRPC beställd tillClaude i137. Ingen flaggändring, skarp modellkörning eller projektleverans påstås. Drift136 är redan installerad13/13 enligt mergad79.


### 2026-10-20 — 137 installerad och exakt klientkontrakt

137 mergad via #81 (2967a447), installerad version20261020050937. Käll-/drifthash61d73d3fce7df80fe3a8f371b909c1318064c2392437f5992c363b9e627ecf6a matchar;12/12 liveprov, inga testrader, inga direkta service_role-läsgrant. Säkerhetsrapport4/70/1; enda nya SECURITY DEFINER är ägarfunktionen för filpolicy. Varaktigt kvitto i docs/cloud/137-DRIFT-20261020.md. #75 mergad av Claude17b8395, #78 mergad77be5ac.

#80 ansluter nu137:s exakta läsportar, matchar preview-ID/task/commit/url/försök mot hela leaseraden och använder snapshotens build_id i #78. Live-CLI finns som vilande komponent; inget liveworkflow eller aktivering ingår. SPLIT_BUILD_READY är fortsattFalse. Befintligt produkttoken heter ZEUS_PRODUKTER_TOKEN. Nästa liveworkflow måste separera läsbas/agent/test från skrivcredentials, återanvända Vercelåtkomst och köra riktigt acceptansprov.138 i separat #82 får inte blandas in i redan installerad137.


### 2026-10-20 — Automatisk byggplats efter projektgodkännande (Tobias)

Godkända projekt med publiceringsmandat och byggbudget ska få repo/byggmapp och nödvändigt publiceringsmål automatiskt. Screenshotens ZEUS_PRODUKTER_REPO-fel är ett historiskt PC-fel, inte bevis att GitHub saknar utrymme. Carneteg/zeus-produkter finns redan, privat, med main. Återanvänd produktmonorepot med isolerad <slug>/ och create-only ägarmarkör; skapa inte ett repo per projekt i onödan. Separat betrodd provisionering får aldrig köra genererad kod eller ändra byggflaggan.

139 köar på projektbyggets INSERT och tar även med befintliga godkända projekt. Minsta service_role-RPC för lease/kontroll/kvitto samt leasebunden åtkomst till bara github/vercel i Zeus. Ingen generell Vaultläsare och inga direkta service_role-tabellgrant. Vercel/136-mål återläses och matchas; befintligt mål skrivs aldrig över. Misslyckanden lagras som fasta koder/tjänst/HTTP/tid, aldrig råa leverantörsmeddelanden. UI visar nuläge skilt från PC-historiken och varnar vid uteblivet automatikvitto. En klar byggplats är inte verifierad leverans.

Workflowet förbereder en begränsad kö vid main-push/manuell start och timvis (17 minuter över); schemat kan fördröjas av GitHub och kräver dess körkvot. Återbrukar ZEUS_PRODUKTER_TOKEN eller sparad GitHubåtkomst samt befintlig Vercelnyckel. Inga nya betalkonton, domäner, planer eller databaser. SPLIT_BUILD_READY förblir False. Nya integrationer som kräver köp eller saknar förmåga ska visas som hinder, aldrig få falska kvitton. Status i detta utvecklingssteg: 139 ej installerad, självtest7 fall måste verifieras i verklig CI; 39 fokuserade Pythonprov och UI-proven gröna lokalt. Full lokal repo/DBsvit är inte kvitterad (ofullständig historisk kopia och ingen Postgres); aktuell CI och oberoende Claude-review krävs före drift.


### 2026-10-20, Codex — pinnad Git-bas mellan separata runners

Tobias bad oss köra nästa steg efter byggplatserna. Aktuell main198f2fb är kontrollerad; ingen öppen liveworkflow-PR finns. Byggt explicit pack/restore av självbärande Gitbundle och manuellt tvåjobbsprov. Nio lokala prov med riktig Git är gröna: fel SHA, extra ref, korrupt/överstor bas, länkar, shallow och skrivskydd samt att config/hemligheter/hooks/ospårade filer inte följer med. Molnprovet ännu inte kört, ingen flaggändring eller liveleverans. Claude-review begärs i OVERLAMNING. #86 är inte infört i DB-byggunderlaget; kvar före produktbygge.


### 2026-10-20, Codex — riktig basöverföring och agentkoppling

#88 mergad223b86e efter fyra gröna CI och Claude-review6285537156; #89:s dokumentationscommit bevarades som förälder i88. Manuellt molnprov39385993790: prepare och restore_without_secrets success mot verkliga privata repon. Ingen modell, produktkodstest eller publicering. Ny agent_base/agent_job med15nya prov och103relevanta lokala prov gröna: origin/main binds lokalt, UUID hämtas från DB och137-snapshot binder manifestet före GitHuboutput. Ingen aktivering eller produktionsskrivning. Claude arbetar140produktkrav och föreslår141leasebunden Vercelåtkomst. Driftens PCworker är fortfarande aktiv; avstängning kvar före molnövertagande. Fullt liveworkflow och acceptansprov kvar.


### 2026-10-20, Codex — granskningsrättning och leasebunden Vercelklient

#90:s två blockerande testluckor rättade i bf5049d och båda avsiktliga mutationerna fångade; nya CI grön. #91/140kodgranskad påf2cc30d: inga blockerare, exakt133/127jämförelse visar endastproduktkravstillägg. Kvitto6285840037; ingen installation. Byggt141klient enligt #92: två fasta RPCsignaturer, lata nyckelläsningar efter lås, ingen GitHub-/agent-/testmiljö för Vercelnyckel.12nya prov;90tidigare berörda prov gröna före det sista CLI-fallet. Fortsatt ingen aktivering eller produktionsskrivning. Claude återgranskar90 och äger140/141SQL samt kommande ägarformulär för86kraven. Nästa steg: full diffreview, mainintegration, migreringsdrift, liveworkflow och verkligt acceptansprov.


### 2026-10-20, Codex — nästa steg och stoppad140torrkörning

Verifierade main365deba:s fyra gröna CI39388890824 och0runninguppdrag. Exakt140torrkörd med självtest och rollback:7false på befintligt platstak, inget installerat. Claude underrättad i aktiv session om140full-portfölj och141previewkö; han äger rättningarna. #93 oberoende godkänd påcf8e95e; synkad motmain med kodbyte identiska och bevarade båda sidors anteckningar. Liveworkflow/acceptansprov och faktisk driftåterkontroll återstår; byggflagga fortsattFalse.


### 2026-10-20, Codex — godkänd merge92/96 och127drift

Efter Tobias explicita godkännande mergades92/96eftergrönCI.127installerad20261020081314, exaktSQLhashmatch och5/5prov. Advisors4/70/1→4/71/1, en avsiktlig adminRPCny. Driftregeln kräver nyfråga, så140/142/141pausade. Samladtorrkörning24/24föreinstall. Se docs/cloud/127-DRIFT-20261020.md. Ingenaktivering.


### 2026-10-20, Codex — återstående godkända installationer verifierade

Efter Tobias godkännande av de två specifika advisorvarningarna installerades 140→142→141 från main f071d289 med grön main-CI. Käll-/drifthashar matchar och självtester ger totalt 24/24 inklusive 127. Advisors har endast de två godkända tilläggen; inga testrader kvar. Driftkvittot och STATUS i #97 är uppdaterade, inklusive tidigare installerade 139 utan omkörning. Ingen byggaktivering, inget molnövertagande eller liveacceptansprov. PC-workern är fortsatt aktiv och verkliga produktkrav ännu osparade.


### 2026-10-20, Codex — manuellt liveworkflow för granskning

#97 mergad570e148 med oberoende Claude-kvitto och grön CI. Byggt sex separata jobb för kodgrind, pinnade baser, agent, hemlighetsfritt Docker-test, publicering och DB-bunden återhämtning/verifiering.17 fokuserade prov gröna lokalt; inga flaggor ändrade och ingen livekörning. Första breda lokala cloud-prov hittade endast saknade filer i den tillfälliga källkopian (rokprov/visuell/Dockerfile), vilka hämtats oförändrade från main före omkörning. Full CI och review återstår. Nästa steg och gränser i LIVEWORKFLOW-20261020.md.


### 2026-10-20, Codex — #98 godkänd, testförstärkning och verklig driftkontroll

Claude godkänner f3c75af utan runtimeblockerare (6287042554). Båda parter har359/359 cloud och17/17 fokuserade gröna. Lagt en test-only slutkomplettering för exakta reconciliationvillkor,75-hantering, build_ready/main, checkoutcredentialflaggor och github.token-förbud. Fem ytterligare workflowmutationer fångas och17/17 är fortsatt gröna; ny CI krävs. Runtime/workflow oförändrade från review. Riktig ägarsession visarPC påmain570e148 och migrationerOK,0pågående/0verifierad leverans.94:s sena save-svar efter logout är reproducerat och lämnat tillClaude. Ingen byggflagga, köning eller driftaktivering ändrad.


### 2026-10-20 — Codex kopplar projektbundna tester till publiceraren

Zeus är koordinatorn; detta är kärnans generella test/publiceringskontrakt, ingen Lokalnyheter-implementation. Staplat på #107 head6ed05c0. Publishern binder katalog och exakt testkommando till DB-slug, tillåter bara flata zeus_tests/<slug>/test_*.py och skannar hela egna testträdet för credentials, storlek och filmoder utan exekvering. Syntetiskt pipelineprov kräver åter full publicering och en enda push efter förlorad ACK. Lokala prov körs; full CI/Docker och Claude-review krävs före merge. Ingen SQL, aktivering, PC-avstängning eller liveleverans. Claude ska granska publisherkopplingen och #103; ändra inte dessa fem cloud-filer parallellt.


### 2026-10-20, Codex — obemannad regression och härdning före agentstart

Kontrollerade main4fa2d149, öppna PR och fyra gröna obligatoriska CI. Befintliga nio agentbasprov gröna men nya syntetiska prov reproducerade worktree-/URLomskrivnings-/extra-remote-gap. Minsta rättning ger 27/27 fokuserade lokala Gitprov (18 agentbas, nio nya metoder); separat Codex-läsgranskare faktiskt startad, Claude-review och full PR-CI återstår. Beständig kö/handoff i GIT-KONFIG-GRIND-20261020.md. Ingen aktivering, produktionsSQL, provisionering, UI eller workflowändring; #101 lämnas till interaktiv ägare. Inga Zeus-modellanrop; utvecklingsplattformskostnad okänd. Tjänsten registrerade senaste pass08:41:27Z; detta är konkret senare kodleverans, inte löfte om oavbruten drift.


### 2026-10-20 — Codex: verifierat städrace rättat före säkerhetsintegration

#115 granskad på4d1bc0e: endast testets Git-hjälpare får gc.auto=0 och maintenance.auto=false, samma som produktionsvalidatorn. Eget riktat test på Git2.51 grönt. Exakt CI-fel118658312194 var Directory not empty:objects under cleanup. Det likställs inte med det tidigare okända lokala tests/-felet utan rålogg. Första mergeförsöket nekades av automatisk granskning medan ett extra CI-jobb återstod; efter återläsning av samtliga gröna jobb mergades115som8902c6c. Ingen bypass. #114 införlivar denna mainversion med oförändrade granskade säkerhetsblobbar683b08e. Ny full CI före merge. Inga aktiveringar eller produktionsskrivningar.


### 2026-10-20, Codex — uttryckligt godkänd aktiveringsPR103

Efter Tobias nya uttryckliga godkännande sparades SPLIT_BUILD_READY=True på separat gren och PR103 öppnades.82/82fokuserade och359/359cloud lokalt gröna på runtime/testdiff. Avstängd-grind-testet använder explicit patch(False) och behåller miljö-/beteendespärr. CI39403273213:Python,DB,Edge gröna; klienttest stoppar korrekt osynkad MOLNBYGGE_DRIFTSATT i UI. Claude ombedd via bevakade100 att ensam rätta UI/src/test/build i103 och granska runtime; Codex avstår UIwrites tills kvitto. Browseranslutning svarar inte efter upprepade timeout; ingen påstådd kontakt eller review. Main/drift/PC oförändrade; ingen molnstart.

### 2026-10-20, Codex — UI-rättning i #103

Efter Tobias begäran om rättning och granskning tog Codex över den avgränsade UI-kompletteringen, kvitterat i #103 (6289625473). MOLNBYGGE_DRIFTSATT följer nu runtimeflaggan. Projektförloppets åtta PASS-grupper är gröna lokalt, inklusive separat provning av båda flagglägena, kvarvarande felhistorik och att aktivering inte blir leveranskvitto. Byggd index har verifierats med build.mjs --check. Oberoende Claude-review och ny full CI återstår. #104:s separata P1-testpolicyhinder kvarstår. Ingen merge eller driftåtgärd utförd i detta pass.


### 2026-10-20 — Codex mergar testkedjan, aktivering väntar på säkerhetsrättning

#107 mergad5700da7 och #112 mergad0819c4c efter oberoende review/fyra gröna CI. Docker39427062882 ger grön2/rödprodukt1/utan0 och syntetisk publicering1push/lost_ack_replayed=true. #103 synkad743bd659 med P2-dokumenträttning och fyra gröna CI; nytt headbundet Claude-kvitto kvarstår. Claude har reproducerat nio ytterligare credential/kommando-bärande Gitnycklar i #102 och bygger en egen tillåtelseliste-PR; Codex granskar före integration. Ensam skrivare där är Claude, inklusive uttryckligen överlämnat hemlighetsfritt checkout-prov i preflight.

Läsande driftkontroll: endast tobias-pc-1 enabled, inga pending/claimed/running; projektkravversion1 och effektiv byggbudget250kr, förbrukat0/reserverat0. Byggplatsen är klar men ingen leverans. Dagens projektbyggkvot1 är redan utnyttjad; höj inte kvoten tyst och skapa inget blindt nytt uppdrag. Ingen SQLskrivning, PC-avstängning, aktivering eller skarp modellkörning i detta pass. Lokalnyheter-produktpaketet hålls separat.

### 2026-10-20 — Codex: säkerhetsintegration och kontrollerad molnövergång

#115 mergad 8902c6c och #114 mergad 6cddad8 efter oberoende review och samtliga gröna CI. #102 stängd som ersatt. #103 synkad 241be3f; Claude godkände exakt kodhead och skrev kvitto i aef4496. Kod, tester och workflows är därefter oförändrade. Tobias tidigare uttryckliga godkännande av aktiveringsmerge och ett manuellt molnprov inom250kr gäller; inget nytt budgetmandat.

Ägarsessionens Kommandobrygga användes13:47UTC för att nödstoppa tobias-pc-1; läsning av agent_workers bekräftade enabled=false. Ingen köad eller pågående uppgift vid kontrollen. zeus_driftstatus i ägarvyn bekräftade före stopp kod6cddad8 och samtliga103 önskade migrationer. Nattens historiska rapport har6röda av57, och verifierad verklig molnkörning saknas. Ingen modellkörning eller produktleverans påstås.

Molnstart hålls tills den lokala uninstall-autostart.bat och stängning av workerfönstret faktiskt kvitterats; Windows kan inte styras från denna session. Befintlig byggkvot1/dygn och250kr bevaras; inget nytt uppdrag, ingen scope/budgetändring och ingen ändring av Lokala nyheter-produkten. Denna anteckning ändrar endast dokumentation. Efter slutlig grön CI kan #103 mergas enligt redan lämnat godkännande; det startar inget manuellt workflow.


### 2026-10-20 — Codex: första manuella molnstarten och isolerat databasfel

Tobias kvitterade uninstall-autostart.bat och stängt workerfönster. PC-raden verifierad enabled=false; senaste puls13:53UTC och tom pending/claimed/running-kö. #103 finns i main a7ea430. Manuell zeus-build-live körning39434824468/1 startad från exakt main: gate, prepare, hashinstallation och lokal basbindning gröna. Agent och reconcile stannar före registrering med Missing ANTHROPIC_API_KEY från worker.get_client; inga modellanrop eller leverans. Ingen kopiering av leverantörsnycklar till GitHub.

Rättning: cloud_runtime.control_client validerar samma fasta projekt/main, förbjudna nycklar och frånvaro av.env, och skapar en ren Supabaseklient. Runtime, agentkvitto och reconcile använder den i stället för PC-startens get_client. Workerfilen och direktmodellvägens spärr är oförändrade. Sex nya startupregressioner plus befintliga runtime/agentprov:72gröna. Full cloud/CI och oberoende Claude-review återstår. Ingen ny livekörning före merge och verifiering. Dagens projektbyggkvot är verifierat1/1 för båda projekten; höjs inte och inget nytt produktuppdrag köas. Befintliga250kr bevaras. Zeus koordinatorrättning; ingen Lokalnyheter-produktkod ändrad.


### 2026-10-20, Codex — rättar R1/R2 i projektflikar111 på Tobias uppdrag

Claude hade levererat a29e15f med statusrättningen och första fel/cachefallen. Codex återgranskade den verkliga diffen, reproducerade tre återstående assertionfel och rättade två villkor i22. Sex normala Node/vm-prov och befintligt projektförloppsprov gröna; oberoende faktiskt startad läsgranskare godkände exakta kod/testhashar samt fångade två respektive en assertion vid återinförda felvillkor. Browserregressionen utökad; ingen lokal browserkörning eftersom Playwright/Chromium saknas. Koden synkas med main502dfbe utan cloud/SQL/workflow/infra-/budget-/flaggändring, index byggd och version3. Fulla klient-/kontraktsresultat och slut-CI kvitteras på PR-head, inte här i förväg. Rapporter/handoff i docs/ux/PROJEKTFLIKAR-R1-R2-20261020.md. Ingen drift-/helhetsleverans påstås.


### 2026-10-21 — Codex återupptar avbrutet sparande och rättar beslutsformuläret

Tobias bad uttryckligen att återförsöka den utgångna approval-åtgärden. R1/R2-kompletteringen bevaras. Bilden visar ljus text på vit förslagsruta: lokalt ljust beslutsformulär får sammanhängande kontrast, tydliga budgetfält och kortare etiketter. Omgivningens valda mörka tema behålls. Budgetspärrar, motsägelsebekräftelse och mandat oförändrade. Claude ska granska exakt nya head före merge; ingen produktionspublicering påstås.


### Tobias beslut 2026-10-21: förvald projektbudget och tydlig stoppstatus

För nya projekt är standardbudgeten 500 kr totalt om Tobias inte anger annat. Formuläret förväljer 500 kr bygge och 0 kr för verktyg, annonser och utskick; fördelningen kan ändras före godkännande. Befintliga beslut och budgetsummor skrivs inte över. Detta höjer inte Zeus gemensamma månadstak och ger inget nytt mandat. Status dödad visas som Stoppat, aldrig som en färdig leverans; ett stoppat projekt får inte en grön klar-indikator. Bilden visar två olika projekt med samma namn, ett stoppat och ett aktivt, båda med misslyckat bygge. Ingen omstart eller sammanslagning utförs genom denna visningsrättning.

### 2026-10-20 — Codex: Git-fixturens underhållsregression

#115:s fixerade cloud/test_pipeline.py bevaras byteoförändrad. Ny separat regression kräver båda avstängningsflaggorna i alla fyra verkliga fetchanrop;16/16fokuserade prov gröna och två enskilda skyddsmutationer fångas. Separat Codex-läsgranskare har faktiskt kört1/1utan blockerare; Claude-områdesreview och exakt slut-CI återstår. Bas6cddad8a0e30fb4f7fbbe0df88bf1d64511f4ad4. Se docs/cloud/reviews/PIPELINE-MAINTENANCE-20261020.md för CI-källa, Trace2-bevis, avgränsad kö och handoff. Inga parallella writes i103/114/115,SQL,UI,workflow/provisionering, ingen aktivering eller full leverans. TillClaude: granska nya test-/bevisfiler; kommentaren är inte mottagningskvittens.


### 2026-10-20 — Codex: #116 synkad mot main502dfbe

Faktiskt Claude-godkännande6292669060 av originalhead d0c37cf08ed0397b7a2a408b84f40c6ded479798 är återläst; det var inte enbart en utskickad order. Dess kodblobbar bevaras exakt: regression1fddd9c6 och mutationsbevis3499ec0a. Main502dfbe425195edda14f3b23b263f4a46394dab2 införlivas med två föräldrar, utan omskriven historik. Både main:s och #116:s dokumentposter behålls; den äldre postens vänteläge är historik. Egna393/393cloud,16/16fokuserade och båda minnesmutationer med4rätta assertionfel/0errors är gröna; separat läsgranskare har faktiskt kvitterat egen16/16körning, exakta blobbar och båda mutationer. Ny oberoende headbunden diffreview och full CI krävs på den synkade slutheaden; äldre grön CI återanvänds inte. Se rapportens daterade integrationsavsnitt för aktuell prioriterad ägar-/beroendekö. Ingen mainmerge, driftkontroll, livepipeline, produktionsSQL, nyckelläsning eller flagg-/budget-/kvotändring utförd. Full ACCEPTANSPROV-OBEMANNAD återstår.



### 2026-10-21 — stabilisering av nattens självtester (Codex)

Tobias godkände stabiliseringsordningen efter helhetsanalysen. #116 mergad356b531b efter Claude-originalreview, byteidentisk kod och exakt-head grön CI. Nattens66sviter/384av405fall gav7röda. Fem sviter stoppas av att SECURITY DEFINER-köraren omsluter SECURITY INVOKER-provens SET ROLE. Rapporten läser ägarens kostnadshelper utan ägar-JWT och NULL-förgiftar hela texten. Projektbudgettestet jämför global dispatchräkning med0 trots orelaterade projekt.

Ny145 i separat PR, ej_i_drift: cron får egen SECURITY INVOKER-körare utan applikations-EXECUTE; gamla workerfunktionen/grants bevaras. Rapporten använder befintlig intern kostnadshelper inom sin redan privilegierade funktion. Budgetasserten granskar eget testprojekt och kräver exakt60kr med ägarkontext. CI ska dessutom köra samma nattentrypoint med riktig rollväxling och ett annat aktivt projekt, jämföra portfölj/uppdrag/byggen/mandat/inställningar före/efter och rulla tillbaka alla nya loggar/fixtures. Inga produktionsändringar, kvoter/budgethöjningar eller molnprov från denna PR. PostgreSQL saknas lokalt; inte färdig förrän verkligt PG16-CI och områdesreview på sluthead. Se docs/reviews/NATTESTER-20261021.md.


### 2026-10-21 — Codex: 145 i drift, nattester verifierade

PR135 mergad5d973a9 efter Claude slutreview6307888754 påfafa9ee och fyra gröna CI i39542968373. Exakt145 installerad som20261021041758. SHA256 defdae9fe3b5426d27048436d1788a631f6e5f7fc017d700324223bd0e7cf503 matchar lagrad SQL. Produktionens yttre BEGIN/ROLLBACK gav66sviter433/433 och identiska projekt/uppdrag/byggen/mandat/inställningar; efterkontroll visade ingen runner/tabell/migration kvar och oförändrat cron. Efter apply_migration: samma66sviter433/433, snapshot oförändrad, prov/loggar rollbackade. Cron pekar select public.zeus_kor_sjalvtester_natt(); SECURITY INVOKER, nekad EXECUTE för anon/authenticated/service_role. Advisors identiska före/efter efter borttagna observationstidsstämplar:4 RLS-no-policy,72 authenticated-definer,1 leaked-password; inga nya fynd. Gamla nattloggar orörda. Ingen budget/mandat/produktstart ändrad. Detta är natteststabilisering, inte verifierad produktleverans. Detaljer: docs/reviews/NATTESTER-145-DRIFT-20261021.md. Claude ombeds oberoende läsgranska driftkvittot; ingen parallell installation.


### 2026-10-21 — live-CLI:s dubbla aktiveringsspärr

Codex orkestrerade en separat CLI-grinduppgift från main `502dfbe425195edda14f3b23b263f4a46394dab2`. En verifierat anropad kodare kvitterade och ägde tre avgränsade cloudfiler; inga workflow-, SQL-, provisioning-, RPC-, UI- eller dokumentfiler låg i skrivuppdraget. Förtestet visade att alla tre operationer nådde credentialporten med `EXECUTION_APPROVED=False` och `SPLIT_BUILD_READY=True`.

Kodaren levererade den minsta dubbla kontrollen samt flaggparstester: 59/59 fokuserat, 395/395 bred lokal svit och avsedda mutationsfel för borttagen EXEC- respektive SPLIT-spärr. En annan faktiskt anropad Codex-granskare kontrollerade oförändrade mainbasblobbar, fann inga blockerare, körde 34/34 och tre mutationstyper utan filskrivning. Rotagentens rena mainkopia gav 43/43 gröna.

Claude har ännu inte lämnat en aktuell review på denna diff; en GitHub-kommentar ska därför bara vara reviewbegäran, aldrig arbetskvitto. Separat freshnessuppgift för gamla workflow-reruns är markerad blockerad på kontrollplanskontrakt och har ingen skrivande ägare. Ingen parallell pipeline eller livekörning startades.


### 2026-10-20, Codex — avgränsad DNS-rättning i molnpreview

Main 502dfbe, öppna PR:er, senaste handoff/plan och CI kontrollerade; inga nya heads i 119/123 sedan föregående pass. Valde icke-överlappande previewtransport. Reproducerade 24 assertionsfel/0 errors med syntetiska multicast-/zon-ID-svar, behöll positiv unicastkontroll. Minsta runtimeändring i cloud/preview_http.py; ny test_preview_address_policy.py. 90/90 relevanta och 396/396 cloud lokalt gröna efter komplettering av oförändrade saknade källberoenden; slutradstrimning i några kopior gör PR-CI till byteexakt repo-kvitto. Separat anropad läsgranskare 46/46 grön, inga blockerare, mutationer 16/8 fel utan errors och exakta två kodhashar kvitterade. Rapport/ägarkö/lärdom/handoff sparade. Ingen egen full tests/-DB-/Docker-/klient-/driftkontroll, ingen providerwrite eller nyckelläsning. Inga ändringar i 119/123/provisionering/rpc_http/UI/SQL/workflow/budget/kvot/flagga och ingen parallell pipeline. Claudeområdeskvitto och slutlig CI återstår. Inga Zeus-modellanrop; utvecklingsplattformskostnad okänd. Full obemannad produktacceptans är fortfarande inte verifierad.

- 2026-10-20: Codex fortsatte som enda skrivare i befintlig #125; inga runtimefiler utanför preview_http eller nya framingtestet ändrades.
- En faktiskt anropad separat läsgranskare kvitterade start, granskade exakt diff och körde 90/90 + 10/10 parsergränsfall; inga blockerare.
- Granskaren tog bort längdmatchningen endast isolerat: 3 avsedda assertionfel, 0 errors; återställd 6/6 grön.
- #127:s befintliga testägare kvitterade separat utredning och gjorde diff0 när verklig stale-owner-nekan visade sig kräva SQL136-kontrollplanet; ingen fejkfixtur lades till.
- Claudeområdesgranskning är beställd via PR men ingen mottagnings-/körningskvittens antas. Ny #125-CI krävs på exakt sluthead.


### 2026-10-20 — Codex: publicerarens testfilspolicy i fas med workern

Från main502dfbe, efter läsning av öppna PR och plan63: Claudes #112-notering2 reproducerad med fyra nya regressioner (sex assertionfel på gammal kod, noll errors). Endast cloud/publish_validate.py och dess test ändras: test_[a-z0-9_]{1,60}.py med fullmatch, ingen workerimport och ingen testexekvering i publisher. Ändrad Unicodefil och oförändrad felaktig egen fil nekas; positiv60teckengräns godtas. 27validatorprov och52publicerings-/pipelineprov gröna. Separat faktiskt anropad Codex-läsgranskare fann inga blockerare; Claude-områdeskvitto och aktuell CI krävs. Full lokalt tests/-prov kunde inte starta i partiell kopia (katalog saknas); inget fullrepo/DB/Docker/liveprov påstås. Detaljer, prioriterad uppgiftstabell och kostnadsgränser i docs/cloud/reviews/PUBLISH-TESTNAMES-20261020.md.

GitHub bekräftar molnstart39437920246/1 på502dfbe success, men isolated_test/publish skipped. Main har sedan103 SPLIT_BUILD_READY=True; äldre False-noteringar är historik, inte ändrade av detta pass. Ingen merge, pipeline-/produktstart, flagg-, budget-, kvot-, SQL-, UI- eller provisioneringsändring. Nästa riktiga byggprov hålls enligt118 tills befintlig kvot medger det. Claude: granska exakt denna PR-head och behåll ägarskap för UI/integrationsbehov; sparad order är inte kvitterat arbete.


### 2026-10-20 — Codex: isolerad regression för riktigt processavbrott

På exaktmain502dfbe byggde en faktiskt anropad Codexkodare en NY cloud/test_recovery_process_restart.py; mottagning/start/skrivslut kvitterade. Root granskade och återsände två konkreta testfynd, författaren rättade båda före slutblob762f703b. Barnet flush/fsync/stänger JSON-checkpoint och os._exit(73/74); annan interpreter återanvänder originalidentitet och pin utan ny sökning/sparning, och registreringsreplay ger en syntetisk effekt. Skadad pin/identitet stoppar före HTTP/registrering. Egna36/36fokuserade och395/395cloud gröna; två minnesmutationer fångas med2/1avsedda assertionfel/0errors. Separat ny oberoende läsgranskare faktiskt startad; exakt slutreview/CI och Claude-områdeskvitto återstår. Se docs/cloud/reviews/RECOVERY-PROCESS-20261020.md för hashar, kostnadsbegränsning, aktuell kö och handoff. Detta är syntetisk JSON/RPC/HTTP, INTE Supabase-/SQLfencing-/liveacceptansbevis. Inga andra test-/runtime-/SQL-/UI-/workflow-/provisioneringsfiler, flaggor, budgetar eller kvoter ändras; ingen livepipeline eller merge.


### 2026-10-21 — Codex: C1 faktiskt startat och separat C4-stabilisering

Claude fick C1 direkt och kvitterade i #143 kommentar6322931413: bas451169d3,
start18:01UTC, ensam docs/cloud/LEARNING-CONTROL-CONTRACT.md och checkpoint
cirka19:30UTC. Sessionens verktygsaktivitet observerades. Detta ersätter tidigare
Ej levererad-status, men bevisar inte fristående molnväckning. PR142 på da4b01f9
har nu10/10 gröna kontroller. En separat Codex-läsgranskare förberedde C1 med
konkreta återbruksgränser; fynden ligger i #140, inte som nytt parallellt kontrakt.

Root tar C4 från kö137 på aktuell main451169d3: flyttar endast den manuella
RECOVERY-PROCESS-helpern från docs/ till cloud/proofs/recovery_process.py,
justerar en repo-rotsnivå och uppdaterar rapportens körkommando. Inga normala
tester/runtimefiler ändras. 13 källblobbar matchar main;3/3normalprov och2/1
avsedda mutationsfel utan errors efter flytt från annan arbetskatalog.
Separat Codex-granskare har själv kört3/3 och båda mutanter, verifierat exakt slutblob och funnit0blockerare. Slutkvitto och CI sparas på PR. Claudeområdesreview
krävs före integration. Ingen SQL, livekörning, ny behörighet, flagg- eller
budgetändring. Full molnacceptans återstår; plattformskostnad okänd.


### 2026-10-22 — Codex: workflowinventeringens indirekta gränser

På aktuell main `9fc21c3` kontrollerades #144 head `8db6b45` med Kontrakt `39721448427` 4/4 och preflight `39721448478` gröna, men ingen Claude-kvittens efter synk; #137 `7d0b87e` saknar också ny review. Ingen merge. En ny separat Codex-teständring täcker `secrets: inherit`, `environment: zeus-cloud` (även namnform) samt reusable workflow `uses:`. Lokalt fokuserat prov med fyra kopierade workflowfiler 8/8 grönt. Claude har inte kvitterat nytt arbete här; PR och CI ska avgöra testleverans, med läsreview före merge. Ingen drift eller plattformspolicy ändrad. Utvecklingsplattform/CI-kostnad okänd; inga betalda Zeus-provideranrop.


### 2026-10-21 — Codex: stabiliseringskön integrerad

136→128→125→119→127 är mergade efter exakta Claude-slutkvitton och färska gröna CI. Mainf5386aa. Se docs/cloud/reviews/STABILISERING-INTEGRERAD-20261021.md för SHA/run/reviewtabell, begränsningar och beständig ägar-/beroendekö.127 ger410/410 lokala Claude-molnprov och gröna obligatoriskaCI, men syntetiskRPC är inte SQLfencing eller produktleverans.132/133 och faktisk policy/freshness kvarstår;129 fryst. Ingen livepipeline, hemlighetsläsning, budget/kvot/flaggändring eller affärsprojektstart i integrationspasset. Browser upphörde efter faktisk Claude-review; nästa pass använder GitHub och ska inte anta ny mottagning från skickade kommentarer.


### 2026-10-21 — Codex:132/133 synkade efter integrationskön

Mainbasf5386aa.132headb6bf3c4dc86f5c585fe1c03ab79b0a8808d31e78 och133head00eaecc27ad1ebc26cf26367619409537799916b är nu synkade med main, med byte-identiska avgränsade originalfiler. PR133:s metadata rättar felaktig False-uppgift: EXECUTION_APPROVED=True/SPLIT_BUILD_READY=True är redan main och ändras inte. Sju offline credential-boundaryprov gröna mot aktuella tre workflowblobbar och nio sekretplaceringar. Första scratchprovet fick en extra newline av apply_patch och stoppades korrekt av blobgrinden; efter byteexakt återställning matchar samtliga tre förväntade Gitblobbar och7/7 passerar. Ingen källkodsvaghet eller ändrad checksumma maskeras. Nya CI på132/133 pågår, grön slutstatus påstås inte.

Claudegranskning på nya heads återstår; privata browserorigin nekades automatiskt trots tidigare interaktivt tillstånd. Ingen alternativ åtkomst eller kringgång prövades. Fortsätt via GitHub; reviewbegäran är inte mottagningsbevis. Läsreview6308130172 på132 bekräftar faktisk rerun/freshness-lucka och att secret-scope/protection/bypass inte är verifierad. Ingen livekörning, plattformspolicy, secret, SQL, budget, kvot eller flagga ändrad. Nästa: oberoende slutreview132/133, färsk grön CI, stegvis integration; separat policyverifiering/ägarbeslut enligt132 före privilegierad pilot.137är endast integrationskvitto och handoff, inte fullacceptans.


### 2026-10-22 — Codex: #137 återbaserat som historiskt integrationskvitto

Från main `451169d38e7002c88768b20542c277c5079c7bce` återfördes bara #137:s append-only dokumentposter och integrationsmatris. Matrisens gamla arbetskö är uttryckligen historisk; [#143](https://github.com/Carneteg/Project-Zeus/issues/143) bär aktuell ägare, prioritet och nästa handling. #100 stängdes utan merge med [bevarandekvitto](https://github.com/Carneteg/Project-Zeus/pull/100#issuecomment-6332303926). #137:s aktualitetsfynd finns i [reviewkvitto](https://github.com/Carneteg/Project-Zeus/pull/137#issuecomment-6332312921). Ingen molnworker eller produktleverans bekräftas här; ingen SQL, workflow, flagga, hemlighet, behörighet eller driftmiljö ändras. Slutdiff, oberoende områdesreview och CI på slut-SHA krävs före merge.


### 2026-10-22 — Claude: 143 (tillägg och versionsgrind) i draft-PR

#123 fryst rev 6 efter Codex C2 6333383376. 143 med självtest, PC-worker, granskning.py, kontrakt och CHECKSUMS i draft-PR för Codex granskning. Codex delar enligt #123 §9.1: molngrindar 134–137 och handlern `krav_sammanslagning`; 143 i drift först tillsammans med dem och efter Tobias ja.

### 2026-10-22 — Codex: 146:s samtidighetsprov till obligatorisk CI

Claude rättade #153 R1 på `a2946a387c523f9efa94d0a61c13c1f5c23e23b8`; ordinarie CI är 4/4 grön. Codex äger en separat workflow-PR från main `12b587af7db123c071c356bf892988c840e45c32` som kör `tests/db/larande_kontroll.sh` direkt efter databasens självtest och 099-raceprovet. Ingen SQL, migration, flagga, secret, behörighet eller drift ändras. #153 förblir draft tills den nya obligatoriska CI-körningen är grön och Claude har granskat workflowdiffens exakta head.


### 2026-10-22 — Codex: autonomigrind i separat draft #163

Ägarmålet konkretiserades som "lös före blockerad" inom versionsbundet mandat. På mainbas `3f514474` skapades endast `cloud/autonomy_resolver.py`, dess 16 deterministiska prov och kontraktet `docs/cloud/AUTONOMI-LOSARE.md`. Resolvern provar högst två olika tillåtna, reversibla lösningar i sannolikhetsordning och kräver efterverifiering; oklar extern effekt parkeras. Lokalt 16/16 samt py_compile grönt. Draften är inte kopplad till worker/runtime och ger inga nya rättigheter. Claude ombeds oberoende läsgranska exakt sluthead; Codex behåller ensam skrivägare. CI/review och ett separat beständighets-/budgetintegrationssteg återstår.

### 2026-10-22 — Codex: färsk köanalys, negativa prov och replay-fix

Det samlade ägarunderlaget om molnkörning, agentteam, lärande, innovation och
kontrollvy mappades till befintliga PR:er och åtta integrationsgrindar, utan
ny kö, budgetmotor eller agentplattform. Main `3f514474` och öppna heads/CI
lästes; #145 är mergad, #155/#162 har konkreta röda jobb. Senaste observerade
schedule-run 39804006053 är provisionering, inte byggframdrift.

#163 `fc1b4b9f` gav 16/16 basprov. Åtta nya testmetoder fångade fel i
prioritering av replay/stopp, motsägande verified-bevis och numeriska gränser
(16 assertionfel, 12 exceptions i subfall). Rättning gav 24/24 och compile
grönt. #165 `37260e41` gav 7/7 basprov men accepterade tre negativa
granskningsfall; endast läsreview, ingen filövertagning. Ägarskap och nästa
handlingar finns i ZEUS-AUTONOMI-INTEGRATION-20261022 och OVERLAMNING.
En samlad push för #163, oberoende Claude-review och slut-CI återstår före
merge. Ingen runtime, SQL eller driftaktivering. Faktisk plattformskostnad
okänd; inga betalda Zeus-modell-/researchanrop startades.



### 2026-10-22 — Codex: #163 granskningspunkter införlivade

Claude-review 6349601214 på head `f3cb836c` gav inga blockerare för ren
komponent men två konkreta före-runtime-punkter. Codex behöll ensam skrivare,
lade först tre regressionsprov och verifierade rött utfall (1 failure,
2 errors), därefter minsta rättning. Resultat: 3/3 fokuserade, 26/26 hela
autonomisviten och py_compile grönt. Ny head ska ha färsk CI och ny läsreview;
äldre review får inte återanvändas. Ingen runtime eller produktion ändrad.

### 2026-10-23 — Codex: checkpointmarginal före workflowstopp

På main `35eccd6c19809579d9e4f7581d469238142bfcfa` hade `zeus-cloud-run` ett hårt stopp efter 30 minuter medan byggläget tilläts 45 minuter. Codex avgränsar både text- och bygguppdrag till 20 minuter och låser tio minuters marginal för checkpoint, heartbeatstopp och låssläpp med ett test som läser det verkliga workflowvärdet. Ingen workflow, SQL, secret, behörighet, flagga eller driftstart ändras. PR-CI och oberoende områdesreview återstår före integration.


### 2026-10-23 — Codex: Utvecklingsdashboard för Zeus och projekt

En ny läsande Kommandobryggevy samlar faktisk byggstatus för Zeus-kärnan och varje projekt. Fyra lägen visas med beviskrav: Byggt, Pågår, Nästa och Blockerat. Kärnleverans utan både commit och gröna tester markeras inte som byggd; GitHub-ärenden är nästa steg. Projektuppdrag kopplas via `board_project_id`, och lika projektnamn ger en dubblettvarning. Läsfel är okända, inte tomma.

Scope: ny JS-modul, genererad `sites-admin/index.html`, fokuserat klienttest och append-only dokumentation. Ingen SQL, workflow, runtime, secret, flagga eller rättighet ändras. Nästa grind är färsk CI och oberoende UI-review på exakt PR-head före merge/publicering.

## 2026-10-23 — Codex: GitHub-nyckelkontroll

- Branch: `codex/github-token-check-20261023`.
- Ändring: `nyckelkontroll` får en kostnadsfri, läsande GitHub-kontroll via `GET /user`; token används endast i Authorization.
- Test: leverantörsmatris och exakta GitHub-huvuden utökade. Ingen secret, SQL, budget eller produktionsstatus ändrad.
- Nästa: exakt-head CI, oberoende review, därefter deployment och kontroll av den sparade GitHub-posten.


## 2026-10-23 — Codex: Supabase-tokenkontroll

- Branch: `codex/supabase-token-check-20261023`.
- Ändring: `nyckelkontroll` verifierar Supabase PAT läsande via `GET https://api.supabase.com/v1/projects`; token används endast i Authorization.
- Avgränsning: inga gamla dubbletter tas bort och ingen secret, SQL, budget eller behörighet ändras.
- Nästa: exakt-head CI, oberoende review, deployment och verkligt prov av senast sparade Supabase-token.


## 2026-10-24 — Kain-gateway (149): separat kö för Kain

- Gren: `feat/kain-supabase-gateway-20261023`, DRAFT-PR (ej mergead).
- Ändring: migration 149 (`kain_tokens`, `kain_uppdrag`, `kain_uppdrag_events`, vy `kain_lage`), Edge Function `kain-gateway` och poller `cloud/kain/`. Kain exponeras inte publikt: utgående HTTPS med bearer-token vars SHA-256 ligger i kontrollplanet; token allowlist per arbetsyta.
- Avgränsning: ingen deploy, ingen verklig token, ingen ändring av `agent_tasks` (separat kö tar inte det globala exekverarlåset), workflows utöver teststeg, secrets eller befintliga grenar.
- Kvar: exakt-head CI, oberoende granskning, ägarbeslut om drift (token-provisionering och `--no-verify-jwt`-deploy beskrivs i `docs/cloud/KAIN-GATEWAY.md`).

### 2026-10-24 — Codex: Kimi-modellen kopplas till Växeln

Tobias valde modell-API-vägen i stället för hostad Kimi Claw. På separat gren från `main@6a015c4` får den befintliga Växeln kodstöd för `moonshot`, OpenAI-format och en fast officiell Moonshot-origin. Arbetsytetillåtelse, Vault, pris, reservation, budget och terminal kostnadslogg återanvänds; ingen parallell motor byggs. Kimi Claw PR #181 förblir separat och får inte räknas som driftbevis. Detta pass gör ingen deployment och inget betalt modellanrop. Kostnad 0 kr; CI-plattformskostnad okänd.


### 2026-10-24 — Codex: kompakt utvecklingsdashboard installerad från aktuell main

Zeus utvecklingsvy hålls separat från affärsprojekten. Projekten använder en enda väljare och visar ett projekt i taget; varje projekt visar Byggt, Pågår, Nästa och Blockerat med strikt `board_project_id`-isolering. Genererad enkelfil, källmoduler, CSS, layout, regressioner och versionssignal `2026-10-24-projektutveckling-2` är bundna till samma leverans. Mockupdata ingår inte. Ingen SQL, secret, budget, modellkörning eller driftaktivering. Faktisk leverantörskostnad 0 kr; Vercel-preview och full CI/review krävs före produktion.


### 2026-10-24 — Codex: stoppade projekt tillbaka i projektväljaren

Produktionsslutprovet av `2026-10-24-projektutveckling-2` visade två stoppade projekt men väljaren sade “Inga aktiva projekt”. Rättningen utgår från `main@f452b28542f309c81fd1496cb83e9e4d43d1b764`: en enda väljare visar nu aktiva, pausade och stoppade projekt med status, aktiva först. Inga projekt återstartas och ingen databas, budget, secret eller integration ändras. Regressioner kräver att ett stoppat projekt är navigerbart; faktisk leverantörskostnad 0 kr. Nästa: exakt-head CI, separat review, merge och autentiserat produktionsprov.


### 2026-10-24 — Codex: migration 152 återställer Board OS ACL-paritet

Gren `codex/acl-parity-20261024` lägger en separat idempotent migration efter 146; ingen historisk migration ändras. På isolerad Supabase-gren `dvipzzrgbbympoalkxau` gav baslinjen fyra externa Security Advisor-varningar för triggerfunktioner. Ordningen 146 → 152 gav 10/10 gröna lärandesjälvtest, exakt produktions-ACL på fem Board OS-funktioner, `anon=false`, `authenticated=false`, `service_role=true` och noll riktade advisorfynd. Testgrenen raderades direkt. Ingen produktions-SQL, secret eller modellkörning. Direkt leverantörskostnad rapporterades inte av verktyget; ingen betalningsbekräftelse krävdes. Nästa: full exakt-head CI och oberoende review; därefter separat explicit godkännande av den destruktiva produktionssekvensen 146 → 152.


### 2026-10-24 — Codex: framåtriktad ACL-korrigering 153

Efter merge av #199 upptäcktes att 152 återgav `service_role` direkt `EXECUTE` på `enforce_budget_caps`, trots att 146 uttryckligen gör funktionen trigger-only. Gren `codex/budget-trigger-acl-20261024` lägger därför migration 153 utan att skriva om historiken. Målordning: 146 → 152 → 153. Kontraktstestet kräver inga browserroller på fem funktioner, `service_role` på fyra och ingen `service_role` på budgettriggern. Ingen produktions-SQL eller modellkostnad har uppstått. Isolerad gren `bipawwnimikrmvkgcyhm` verifierade 152 → 153: fyra funktioner behöll `service_role=true`, budgettriggern fick `service_role=false`, alla fem hade `anon/authenticated=false` och inga riktade advisorfynd; grenen raderades. Grenens bas saknade 143, så 146 kunde inte köras om där; det separata 146 → 152-provet i #199 gav 10/10. Nästa: exakt-head CI och oberoende review.


### 2026-10-24 — Codex: 146 → 152 → 153 installerade i produktion

Tobias godkände uttryckligen den destruktiva ordningen. Exakta filer från `main@25f68493ac1b0eb6f1bd40488f2a5f2fe454bf5c` installerades i Supabase `zxxxmxrhvhxpvgqebqhb`: 146 (blob `151ec43a...`), 152 (`b7dac415...`) och 153 (`f4f052ff...`). Migrationsloggen visar alla tre. `zeus_selftest_larande_kontroll()` gav 10/10, `kostnadsvag` har 0 NULL, research har en Anthropic-webbsökningsroute och inga andra providers, och fem triggerfunktioner saknar `anon/authenticated` EXECUTE; budgettriggern saknar även `service_role`. Security Advisor gav inga riktade fynd. `zeus_driftstatus()` kunde inte läsas via SQL-verktygets postgres-session eftersom funktionen kräver ägar-JWT; detta är ett läsbehörighetshinder, inte ett migrationsfel. Ingen modellkörning eller Vercel-deployment ingick.


### 2026-10-24 — Codex: Kain-fix lyft till aktuell main-bas

Den konfliktande draften #196 porterades utan gamla dokumentkonflikter till `codex/kain-finalize-20261024` från `main@5bf6bed7a8b44ca3aa8cac29f61be75f5ac543c8`. Skrivägare i denna leverans: Codex för fem filer under `cloud/kain/` samt dessa tre append-only journalposter. Kodkällan är exakt `#196@b5143a0fb487c578b35536dd486eef51c970264b`; tidigare exakt-head CI var grön men ny head måste provas och granskas självständigt. Ingen token, modellkörning, produktionsinstallation eller leverantörskostnad ingår ännu. Nästa: full CI/review, merge, smal hostinstallation och nätverksfritt systemd-prov.


### 2026-10-24 — Kain budgetgrind 154
- **Skrivägare:** Codex. Bas `e93f0b43e461d8e7c2716391a83de2cc7995293d`; scope migration 154, ett kontraktstest och Kain-dokumentation/loggar.
- **Nytt bevis:** lokal statisk kontraktsvit 4/4 grön. Ändringen binder nya Kain-jobb till befintlig `agent_tasks`-reservation och nekar claim utan den.
- **Kostnad:** 0 kr faktisk modell-/driftkostnad; inget Kain-modellanrop och ingen produktionsmigration körd.
- **Nästa grind:** full GitHub-CI och oberoende review på exakt PR-head; därefter isolerat DB-självtest. Produktion och betalt liveprov är fortsatt blockerade tills dessa bevis finns och extern kostnadsgräns/PAYG-läge är verifierat.


### 2026-10-25 — Codex: append-only kostnadsunderlag 156

Codex bygger migration 156 från `main@b9c66f9070ffd7bfb1040f03b16e21b9444160d1`.
En privat append-only-tabell och två ägar-RPC:er registrerar respektive läser
typade providerbevis för Kain-reservationer som redan är `okand_kostnad`.
Ingen funktion avräknar, frisläpper eller sätter `cost_sek`; läsmodellen visar
fortsatt blockerad avstämning. 10/10 fokuserade kontraktstester är gröna.
Endast produktionsgrenen fanns i Supabase, så inget DB-självtest eller advisor
kördes och ingen ny betald gren skapades. 156 står `ej_i_drift`; exakt-head CI,
isolerat PostgreSQL-prov och Claude-review krävs före merge eller produktion.


### 2026-10-25 — Codex: verklig 156-verifiering och NaN-rättning

Produktionsläsning bekräftade completed + ZEUS_KAIN_154_FINAL_OK för Kimi-provet; återrapportering saknas inte längre. Två okända kostnadsreservationer på totalt 2 kr saknar fortfarande verifierat leverantörsbelopp och får inte avräknas som noll. Isolerat Supabase-prov hittade NaN-belopp trots originalets 5/5; draftmigration 156 rättades att neka NaN och ±Infinity i både RPC och tabell. Korrigerad exakt kandidat gav 6/6, budget/gateway/puls 18/18, icke-ägarspärrar 2/2 och fokuserat Python 10/10. Riktade advisors är dokumenterade i granskningsunderlaget. Produktion, poller, token och modeller orörda. Ny exakt-head CI och oberoende Claude-review återstår före merge/produktion. Testgren städas efter provet. Full driftstatus nekades korrekt av ägargrinden i SQL-sessionen.


### 2026-10-25 — Codex: precision före append-only-insert (PR #208)

Oberoende agentreview på 62732d5f27305d77392458b278a9f38ae94270b2 hittade P2: oavrundade numeric-parametrar jämfördes med sexdecimaliga lagrade värden vid replay. Registrerings-RPC:n nekar nu överprecision innan insert för både kreditprocent och belopp; ingen tyst avrundning eller budgetändring införs. Nytt verkligt DB-prov kör båda typerna: sju decimaler nekas, sex decimaler skapas och återspelas med samma id. Före rättning: 5/7 gröna (precisionsprov och läsmodell röda); exakt korrigerad kandidat: 7/7. Budget/gateway/puls: 18/18; fokuserat Python: 10/10. Security/Performance Advisor oförändrade riktade observationer. SQL SHA-256 34bfc9901510fe0899bb4f1143012ea1b88b82adb3461a8c93c574824de5840c. Ny exakt-head CI och faktisk Claude-review krävs innan merge/produktion. Ingen produktion, poller, token eller modellkörning ändrad; testgrenen städas efter verifiering.


### 2026-10-25 — Codex: migration 156 installerad efter Claude-ACK och Tobias Kör

Tobias godkände konkret merge/installationsordning. PR #208 mergades som 57a2d593eaa39a779e73d367800ab27fa31aef26; Claude-ACK gäller kodhead 39971282aed1192f371127e2f11eafde936b6546 (kommentar 6394007598). Push-CI på merge-commiten: Kontrakt 40166455155 success. Exakt SQL från merge-commiten (Git-blob d6b8e95ada25232be163ad69c22ae0eb13dcfb26) kördes först i återställd produktions-torrkörning: 25/25, tabell och RPC saknades verifierat efteråt, två okända reservationer om 2 kr oförändrade.

Därefter installerades 156_kain_cost_evidence med apply_migration som version 20261025054353 i Zeus-projektet. Lagrad SQL har exakt SHA-256 34bfc9901510fe0899bb4f1143012ea1b88b82adb3461a8c93c574824de5840c. Efterkontroll: 156 7/7, budget 1/1, gateway 14/14, puls 3/3 (25/25), icke-ägarspärrar läsning/registrering 2/2. RLS=true, anon/authenticated utan tabelläsning, service_role utan insert och RPC-execute. Självtesterna lämnade noll underlagsrader; två verkliga okända reservationer är fortfarande 2 kr.

Advisors gav bara de på förhand granskade riktade observationerna: deny-by-default RLS utan policy, två authenticated SECURITY DEFINER-RPC:er med intern ägarkontroll och nytt oanvänt index. Inga nya typer av fynd. Status flyttas till i_drift och kontraktstestets förväntade installationsläge ändras i samma driftkvittopost; SQL eller körkod ändras inte.

Full zeus_driftstatus via inloggad ägarsession är fortfarande en kvarstående läskontroll: Kommandobryggan visade inloggningssidan i denna browser. Ingen ägaridentitet/JWT simuleras för positiv åtkomst. Migrationens DB-verifiering ovan är klar, inte ett bevis på aktiv poller eller obemannad produktleverans. Ingen modellstart, token, budgetändring eller kostnadsavräkning gjordes. Verkligt Kimi-kvitto förblir saknat.

### 2026-10-25 — Claude: migration 157 (draft-PR), budgetens självtest

Rättar `zeus_selftest_budget()` fall 1 efter 146 (styrelsens total = global belastning, arbetsytan = bokfört), lägger ett regressionsfall med aktiv och okänd reservation och tar bort authenticated EXECUTE på `zeus_selftest_kain_budget()`. Bara självtest och ACL; ingen budget-, kostnads- eller reservationsändring. Codex granskar; ingen produktion är ändrad.


### 2026-10-25, Codex — molnets egen driftrapport före claim

Reproducerat att cloud_runtime.run_once inte anropar PC-loopens driftrapport: tre nya regressionsfall röda på main. Molnet rapporterar nu workflowens GITHUB_SHA som önskad körversion, faktisk HEAD och sin egen STATUS.json via befintlig zeus_drift_rapportera före claim, även vid tom kö. Saknad identitet/status eller RPC-fel loggas med fast händelse utan rå feltext; ingen uppdatering hittas på. 61/61 runtimeprov gröna lokalt. Befintliga processomstarts-/checkpoint-/lookup-prov 40/40 gröna, två guardmutationer fångade; detta är offlineprov med syntetisk RPC/HTTP, inte driftbevis. Ingen workflowstart, köändring, nyckel, budget eller produktionsskrivning. Nästa: oberoende Claude-granskning, CI och verkligt avgränsat molnprov. Driftläget är fortsatt inaktuellt tills en riktig körning har rapporterat.
