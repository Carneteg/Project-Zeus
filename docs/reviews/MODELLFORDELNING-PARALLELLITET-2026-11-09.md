# Modellfördelning och parallellitet — genomförandekandidat 2026-11-09

Ägarens direkta P1-beslut i denna session är uppdraget. Det ersätter generell leverantörsförtur;
#681:s riskbaserade kvalitet och befintliga säkerhets-/införandegrindar består.
Återbruk: #688:s verifierade routing-/köanalys, #675:s installerade återhämtningsväg273,
#649:s rollrättning (samlad i #695), #659:s driftkedja och #681:s kvalitetsbeslut.
Ursprungsbas: `f6165a59886bbd29c674cf8e792c247d0623a400`. Slutkandidaten sammanförs normalt med main `72c7a5a` (#695); båda dokumentationsspåren bevaras.

**Detta är byggd testkod, inte slutacceptans, merge, installation eller livebevis.**
Inga betalda modellanrop, produktionsskrivningar eller nya projekt görs av detta ändringspaket.
Migration 278–281 står under `ej_i_drift`; inget DRIFT_JA skapas.

## Utfört och avgränsning

| Milstolpe | Kandidat | Återstående bevis |
| --- | --- | --- |
| M1 Routing | Växelns fria val jämför verifierad rollförmåga, historiska omdömen, förväntad kostnad och aktuell belastning. Listordning ger ingen poäng.279 rättar befintliga DB-väljare. Urval och uteslutningar sparas i befintliga `agent_events`. | Slutlig CI och installerad källparitet; alla relevanta valvägar måste omfattas av slutgranskningen. |
| M2 Kapacitet | Samma arbetsyta, modell och roll kräver ett lyckat, kostnadsavstämt anrop med utdatatoken yngre än24 timmar. Verktygsöversättning och befintliga åtkomstgrindar prövas separat. | Nya relevanta förmågeprov för modeller/roller som saknar färska kvitton; registrering eller nyckelstatus räcker inte. |
| M3 Parallellitet | Kanonisk278 från #698 återanvänder befintlig byggkö vid blockerad kontrollkörning. Framåträttning281 ger dessutom byggen en tur efter kontrollplansarbete. 280 tar bort den gamla preferensen att ett projekt inte får använda samma API-leverantör parallellt. Befintliga 4 globala/2 per projekt, resurslås och budgetgrindar består. | Verkliga samtidiga projektbyggen. Kontrollplanets exklusivitet kvarstår av konkret tekniskt skäl: gemensam worker/claim/arbetsstatus och globala Actions-grupper är inte bevisat isolerade. |
| M4 Återhämtning |273:s säkra avslag, operationsspärr, checkpoints, kostnads-/uppdragsidentitet och begränsade försök återanvänds;279 ändrar reservkandidaters jämförelse. Osäker effekt får inte bli nytt betalt försök. | Liveprov på den nya källversionen. Befintliga eller simulerade reservprov är inte detta bevis. |
| M5 Cockpit | Befintlig ägarvy visar register, faktisk färsk aktivitet/uppdrag/projekt, sparat modellval, köade tilldelningar, utfall, kostnad och skilda blockerare. Utsnitt och okända läsningar märks. | Inloggad användarresa mot publicerad version, datakällornas aktualitet och full historik. |
| M6 End-to-end | Provkrav och kvittokrav nedan. | **Inte utfört.** Tre överlappande registrerade intervall eller gröna jobb ersätter inte tre verkliga samtidiga modelluppdrag. |

## Jämförelse och evidens

Växeln använder högst100 senaste slutliga anrop per modell, arbetsyta och roll som kvalitetsutsnitt.
Endast uttryckligt `godkand=true/false` är kvalitetsomdömen; `status=klar` är transport-/förmågebevis.
En gemensam Beta(1,1)-prior ger `(godkända+1)/(godkända+underkända+2)` och behandlar okänd kvalitet lika
för alla leverantörer. Förväntad kostnad är den aktuella förfrågans uppskattade reservation dividerad
med denna sannolikhet, inte faktisk debitering eller garanterad leveranskostnad. DB-väljarna använder
befintlig orderprognos och verifierad godkänd orderhistorik. Likvärdiga jämförelser avgörs av lägre
kostnad, sedan lägre belastning; neutralt uppdragsbundet utslag avgör full likhet. Varken tidigare
leverantör, listplacering eller ett gammalt rollnamn är merit.

Belastning läses separat från historikutsnittet; avkortat eller misslyckat belastningsunderlag räknas
inte som ledig kapacitet. Ursprungligt förmågekvitto och dess tid följer urvalet: en ny urvalshändelse
förlänger inte kvittots giltighet. Saknad möjlighet att spara motivering stoppar före reservation.

Ägarens explicita arbetsytelås, utrednings-/orderlås, klassen `las-stor` med Vertex EU och researchens
specifika serververktygsadapter är fortsatt behörighets-/kompatibilitetsvillkor. De får inte utökas
till generell leverantörsprioritering. En modell som bara registrerats blir aldrig anropbar av denna kod.
Förmågekvitton måste dessutom tillhöra aktuell nyckelversion, med bevarad mikrosekundprecision.279:s serverbundna nyckelläsning får inte läsa en utbytt nyckel med ett äldre kvitto. Syntetiska testkvitton är rollback-fixturer, inte livekvitton eller underlag för produktionsval.

## Skrivskyddad produktionssnapshot

Läst2026-11-09 **16:14:13 UTC / 17:14:13 svensk tid**, utan reservation eller modellanrop:

- `budget.manadstak_totalt_sek` är5 000 kr; separat `vaxel.manadstak_sek` är2 000 kr. Inget höjs.
- `bygge.max_parallel_globalt=4`, `bygge.max_parallel_per_project=2`, återhämtning och molnbygge på.
- Inga pending/running-uppdrag eller planerade byggordrar i snapshoten.
-94 routingrader över arbetsytorna Zeus/projekt lästes. Bara Zeus/skriva hade färska24 timmar-kvitton:
  Anthropic Sonnet `2026-11-09 14:15:40.973065UTC` och Mistral Small `2026-11-09 13:51:00.09984UTC`.
  Detta visar inte projektspecifik byggförmåga, nya modellmandat eller framtida åtkomst.
- Modellmånadens summerade reserverade/bokförda belopp i lästa statusar var900,9471kr.
  Det är inte ett nytt budgetgodkännande eller bevis att alla äldre kostnader är avstämda.

#688:s historiska tre överlappande DB-intervall hade olika jobbutfall och är inte M6.
#675:s tidigare deploy-/rollbackbevis gäller273, inte nya 278–281.

## Obligatoriska kontrollfall

- `selection_test.ts` och `tests/vaxel-selection.test.mjs`: permutation av ordning, kostnad/belastning,
  inkompatibla verktyg, otillgänglig anslutning, för gammalt/felaktigt rollkvitto, okänd kostnad,
  oläsligt underlag och auditfel före transport.
- `tests/db/scheduler_fallthrough_281.sql`: blockerad kontrollplanskö, rättvis byggtur, bibehållna
  globala säkerhetsstopp, oförändrad claim-/budget-/resursväg och mutationer av ursprungsfelet.
- `tests/db/modellval_279.sql`: databasens neutrala urval och kandidatskäl.
- `tests/db/budget_5000_parallel.sh`: verkliga samtidiga transaktioner mot klonad isolerad testdatabas,
 4999kr redan reserverat, två1kr-reservationer, exakt en tillåts och totalen blir exakt5 000 kr. Gemensamt
  reservationslås prövas; inga externa debiteringar eller leverantörsanrop görs.
- Befintliga SQL-/runtime-/bokföringsprov för filkonflikter, fencing, idempotens, okänd transport,
  återstart och reservationer kvarstår. `kontrakt.yml` kör nya prov i obligatoriska jobb.

### Lokal och isolerad verifiering

- Exakt 279 SHA256: `4ff63e5f090eeee009a666ec324d3ccdebcb746a636088461cf95042a6d46fca`.
- Exakt 280 SHA256: `e50d15e0f8e345e3b3d30e7fb5f3183660331bc7ccb0f2114bf25026a4405aec`.
- Slutlig279 och280 samt ett tidigare separat verifieringspass klarade: riktig nattstartare, **163 sviter / 1290 av 1290 gröna** efter slutlig 280.
- 18 routing-/nyckelversionsfall, 22 checkpoint-/avstämningsfall och 16 provider-/resurs-/kapacitetsfall gröna.
- Gatewayns HTTP-/logikprov: **162 av 162 gröna**; separat Deno-typkontroll och 6 routingenhetstester gröna.
- Checkpointklient och befintligt byggflöde: **110 av 110 gröna**. UI: 21 modellfall, 32 anslutningsfall och 38 Cockpitfall gröna; byggd sida kontrollerad.
- Verkliga samtidiga transaktioner mot exakt 5000 kr: godkänt. Inga testkvitton kvar efter SQL-rollback.
- Den första kandidaten före slutliga nyckel-/checkpointfixar klarade också 8 verkliga SQL-kontrollfall i återanvänd Supabase-gren och återställde samtliga funktions-/ACL-definitioner exakt (`fe41d2027ae6103957162802fdb216c5`). Det beviset gäller **inte** de senare blobbarna ovan.
- Försöket att omköra slutlig 279 i samma testgren fick verktygssvaret **confirmation expired efter två minuter**. Det är inget körnings- eller slutgodkännande. Slutlig kandidat verifierades senare i samma gren efter uttryckligt QA-godkännande; se slutkvittot nedan. Ingen ny testgren/kostnad skapades.

Dessa är interna samma-leverantörsprov och isolerade testfall. De är inte liveleveranser från flera leverantörer, och uppfyller inte M6.

Misslyckade obligatoriska kontrollfall blockerar införande. Lokala gröna resultat räcker inte för
produktionspåståenden. Full Deno-svit kräver `jsr.io`; miljön nekar destinationen, medan lokal
typkontroll och den nya fristående routingsviten kan köras med officiellt låst Deno2.5.6.

## Införande, återställning och M6

Kvalitetsrisk: kritisk enligt681-v1; separat mandatklass: BK-C. Workflowkod, nyckelhantering och SQL ingår. Schema-/körvägar påverkar betalt urval. För skarp förändring krävs slutlig versionsbunden
CI, relevanta isolerade SQL-/rollbackprov, avstämda blockerare och befintligt införandebeslut.
Det generella AI-ACK-kravet återinförs inte; denna sessions granskningar är interna samma-leverantörsprov.

Worker från den nya main-versionen måste finnas före279:s checkpointväg; inga äldre byggjobb får fortsätta över införandet. Därefter kommer SQL i ordning278–281 och först sedan ny Edge-version som kräver det bundna nyckel-RPC:t. UI måste byggas/publiceras från samma godkända main. Kontrollera faktisk version och noll oförenliga pågående jobb, inte bara att filerna är mergade.

Före införande måste förmågekvittobristen hanteras via befintlig begränsad provväg. Att installera
en striktare väljare gör inte tidigare overifierade byggmodeller körbara. Ingen gammal2/2-incident
nollställs eller startas om. Nya externa chattadaptrar och en ny orkestreringsmotor ingår inte.

Återställ till exakt tidigare Edge-källversion och UI-version om kandidaten dras tillbaka; bevara
kostnads-/uppdrags-/urvalshistorik. DB-funktionerna återställs med granskad framåtriktad migration från
sparade definitioner före 278–281. Körande arbete får först stanna/avstämmas säkert; radera aldrig
reservationer eller anta nollkostnad. Transaktionellt rollbackprov ersätter inte driftåterställning.

M6 ska använda tre uttryckligt identifierade oberoende uppdrag genom den befintliga byggkön,
minst två faktiskt verifierade leverantörer, disjunkta resurser och oförändrade4/2-gränser. Spara
uppdrag/attempt/run/leverantör/modell/checkpoint, faktiska överlappande modellaktiviteter, varje separat
resultat och bokförd/reserverad/osäker kostnad. Kräv inga duplicerade externa effekter, inga osäkra
betalda omförsök och samstämmig ägarvy. Bekräfta verkligt slutresultat och avräkning innan M6 kvitteras.


## Återupptagning och kvarvarande beslut

Sparad förbedömning binds till order, task och SHA256 av uppdragets omfattning. Byte av modell/status gör inte checkpointen gammal; ändrad omfattning gör det. En aktiv claim krävs vid återanvändning och avslutade/avbrutna uppdrag kan inte återupplivas. Saknad eller felaktig kvittens stoppar genom befintlig, workerbunden felväg, inte med ett nytt betalt bedömningsförsök.

Osäker debitering behåller historiken och väntar utan körplats. Befintligt omval får väcka först efter fullständig ändlig avstämning, färskt kompatibelt modellval och fri claim/run. Direkta eller blandade kostnadsvägar skrivs inte om som om de bara vore gatewaykostnader. Ett känt checkpointkrav på modellnivå gäller också vid omval, dispatch och start.

Ingen produktion är godkänd av denna rapport. Efter slutlig isolerad Supabase-verifiering och grön exakt-head-CI återstår ordinarie införandebeslut, nyckel-/rollprover inom befintliga tak samt M6:s tre riktiga samtidiga uppdrag. Historiska incidenters försöksräknare nollställs inte.

### CI- och Supabase-fynd under slutgranskning

Första CI-körningen hittade två föråldrade testselektorer (nyckel-RPC och flera kort i webbläsaren), samt ett befintligt HTTP-resurshanteringsfel som Python 3.14 upptäcker. Nyckelprovet omfattar den bundna RPC:n och mutationer av spärrordningen. Modellfördelningen använder egna mf-card/mf-state-klasser så att anslutningstesterna behåller sina ursprungliga väljare. HTTPError stängs uttryckligen så att dess privata reason inte läcker via ResourceWarning. Sex verkliga Chromium-anslutningsprov och 52 driftrapportprov är gröna lokalt; ny CI krävs.

Supabase-provet upptäckte att managed postgres saknar UPDATE på vault.secrets, vilket FOR SHARE kräver. Kandidaten använder nu endast metadata-tabellens befintliga SHARE NOWAIT-fence och den befintliga auditerade läsaren. Modellnyckelrotationerna i 034/248 skriver Vault och metadata i samma transaktion; fencen hindrar rotationens commit och MVCC ger den bundna äldre nyckeln under läsningen. Inga Vault-behörigheter utökas. Direkt Vault-mutation utanför dessa stödda RPC:er ingår inte i rotationskontraktet. Slutprovet blockerades först av automatisk säkerhetsgranskning: Vault-testhemlighet samt omfattande schema-/datamutationer bedömdes överskrida visad auktorisering och inte vara säkert reversibla. Inget kringgående eller produktionsförsök görs. Föregående felprov lämnade funktioner/ACL med exakt samma fingerprint fe41d2027ae6103957162802fdb216c5 och health lints[]; det är återställningsbevis, inte godkänt slutprov. Ägaren godkände därefter uttryckligen endast detta QA-test i sessionen. Ingen produktion eller betald modellprovning ingick.

Main6489c01 (#698) integreras normalt. Dess kanoniska278 bevaras byteexakt och kandidatens ytterligare köbeteende flyttas fram till281. Båda testvägarna måste passera på integrationsversionen. En extern kodgranskningsanmärkning om saknad re-import är inte reproducerbar: filen importerar redan re och checkpointfallen passerar; inget extra ACK påstås.

### Slutlig QA på sammanslagen kandidat2c4b22e

Efter ägarens uttryckliga QA-godkännande kördes274/275/276 samt kanonisk278 och kandidaterna279–281 i befintlig testgren xzsdvsithlicemrptfzh, inom en yttertransaktion.18routing-,22checkpoint- och16parallellitetsfall passerade. Varje testfil hade egen SAVEPOINT och ROLLBACK TO för att bevara dess ordinarie isolering. Ett tidigare gemensamt prov utan denna isolering lät en negativ provideravstängning läcka mellan testfiler; det var ett fel i provharnessen och krävde ingen runtimeändring.

Efter ytter-ROLLBACK:0kvarvarande selftest279-bound-hemligheter,1oförändrad äldre Vault-rad,0nyckelmetadata,0aktiva uppdrag och0aktiva cronjobb. Separat återläsning gav exakt ursprungligt funktions-/ACL-fingerprint fe41d2027ae6103957162802fdb216c5. Health-advisor lints[] både före och efter. Det är isolerat kompatibilitets-/återställningsbevis; inga liveförmåge- eller M6-kvitton.

Lokalt slutligt integrationsprov: full SQL-replay från tom databas genom281 och hela historiska svansen exit0; kanoniska köprov7/7 utan skips och samtidighetsprov11/11. Python1135OK/14befintliga eller opt-in-skips. CI på2c4b22e har grön Python/worker, Edge inklusive Växeln125/125Deno, klient/webbläsare, riskkontroll och cloud preflight; SQL-jobbets slutstatus verifieras separat. CI-fyndet i exakta5000kr-provet var en fixturavrundning: direktuppdragens budget har2decimaler, historiken4. Ett tänkt startsaldo4999 blev4999.0045, och båda1kr-reservationerna nekades korrekt av den oförändrade grinden. Fixturen fyller nu hela ören genom den verkliga direktuppdragsreservationen och återstående bråkdel av öret genom Växel-loggens verkliga reservationsgrind med aktiv tillåten modell och aktuellt styrkontrakt. Exakt4999 före tävlingen och exakt5000 efteråt krävs. Hela099→146→5000-sekvensen reproducerade felet före rättningen och passerade efteråt på samma historik. Ingen produktionsfunktion, delbudget eller säkerhetsgrind ändrades.

Slutlig lokal nattestaggregering på sammanslagen SQL:163sviter,1290/1290 godkända. Ny exakt-head-CI efter den isolerade fixturrättningen krävs och redovisas i PR-kvittot.

## Slutlig risk- och ägarprövning efter ägarens ”kör”

Prövningen är intern Codex-verifiering, inte oberoende AI-ACK eller ägarens merge-/driftbeslut. CI på035df25 avslutades grön4/4 i42674032308/försök2. Därefter hade main gått till22bf93e (#700); den sammanfördes normalt på featurebranchen som759399a. PR-diffen behåller samma279/280/281-SQL-blobbar och samma Edge-/checkpointkod. Den sammanslagna versionen måste få nya egna gröna kontroller före merge.18 riktade checkpoint-, ägardokument- och baslinjerapportprov passerade lokalt efter integrationen.

**Kvalitetsrisk kritisk, mandat BK-C.** scripts/kvalitet.py klassar skyddade filer och SQL kritiskt. docs/zeus/AUTONOMI.md anger att .github/workflows/ och hantering av hemligheter/nycklar ligger i C-listan. Tidigare etikett hög i denna rapport är därför korrigerad. Gröna kvalitetsjobb ändrar inte mandatklassen; deras generiska CI-producent lämnar isolering och rollback falska tills separat betrodd källa verifierat dem. QA-kvittot ovan gäller faktiskt provade SQL-blobbar och får inte beskrivas som ett komplett skarpt worker→Edge→DB→leverans-prov.

**Fynd4516011368:** Geminis påstående att re saknar import är inte reproducerbart. cloud/forbedomning.py importerar re pårad15 och samtliga8 verkligt anropande checkpointklientprov passerar. Anmärkningen avfärdas genom intern kod-/provverifiering, inte genom ett påhittat återtaget AI-fynd. Historisk kommentar bevaras.

**Produktionsberedskap är villkorad.** Skrivskyddad återläsning2026-11-09T18:49:41Z gav0aktiva/pending/claimed uppdrag och ingen installerad bound-reader-RPC. Färska kostnadsavstämda rollanrop finns bara för Zeus/skriva (Anthropic, Mistral och Vertex); inga projektspecifika bygg-/klassa-kvitton påvisades. Den striktare väljaren ska därför väntas stoppa overifierade roller tills de bevisats via befintlig begränsad provväg. Inga gamla incidenters försök återställs.

**Rekommendation:** ta den slutliga, återkontrollerade integrationsversionen till ett uttryckligt versionsbundet BK-C-beslut om merge. Denna riskprövning och ägarens ”kör” efter frågan om riskprövning bokförs inte som separat godkännande av merge,278–281 i produktion, nyckeländring eller betalda M6-prov. Produktion prövas därefter med worker-version och avslutade gamla jobb före279, SQL278–281 före den nya Edge-versionen, återställningsdefinitioner från faktiskt installerad baslinje och relevant efterkontroll. M6 och slutacceptans förblir öppna.
