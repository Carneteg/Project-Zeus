> **Arkiv, gäller inte.** Ordagrann kopia av `docs/OVERLAMNING.md` före förkortningen 2026-12-29. Bara relativa länkar är omskrivna. Gällande regler: [AGENTS.md](../../../../AGENTS.md).

# Överlämningar: öppna punkter

## 2026-11-14: #725/#799, Claude har tagit över; nytt nativeprov återstår

Tobias 2026-11-14: Claude tar över 310 från Codex. Claudes slutläsning av
6b1525a9 gav rättningar (tidig epok, ett nytt fall, anroparens tidsgränser),
så slutversionen har nya bytes: SQL sha256 `302938f2…fdb93c`, rollback
`ba9e0d8f…b49d`. Den är provad lokalt på Postgres 16 (hela
`tests/db/selftest.sh`, självtest 13/13 med 94 kontroller, återställning och
omkörning) och har grön CI på dc0c9f1f, inklusive databasjobbet.

Historiskt: Codex nativeprov (12/12, 89 kontroller, sen-epokmutation 2/12,
ominstallation/ACL, explicit rollback) gäller `6b1525a9` med SQL
`2e37395a…f690` och rollback `a462831d…31ac`, inte slutversionen; se
[revision-2](../../../reviews/725-textlage-2026-11-13/revision-2/README.md).

Kvar före drift: nytt nativeprov på `302938f2…fdb93c` (Tobias ja till
provet 2026-11-14), därefter nytt hashbundet Tobias-ja och ordinarie
driftflöde. Äldre ACK och äldre SQL-ja gäller inte den nya SQL-versionen.

**Ägarbeslut 2026-11-09, #681:** [Riskbaserad kvalitetsmodell](../../KVALITET.md) ersätter alla generella krav på oberoende AI-ACK i detta dokument och äldre rutiner. AI-granskning är frivillig; intern verifiering redovisas som intern. Exakt kodversion, relevanta tester, blockerande säkerhetsfynd och befintliga säkerhets-, mandat-, budget- och ägargrindar består. Historiska pass nedan bevaras som historik. Kritisk kvalitetsrisk kräver isolerat prov, återställning och uttryckligt ägarbeslut.

Det här är öppna punkter som någon måste göra något åt. Det är ingen logg: en
punkt tas bort när den är klar. Allt som är avslutat ligger i
`docs/overlamningar/arkiv/`, och historiken finns i git.

**Aktuellt ansvar (från 2026-11-17):** Claude Code samordnar, bygger, mergar och driftsätter; Codex bygger och
granskar. Gällande ordning står i [`AGENTS.md`](../../../../AGENTS.md), avsnittet "Gällande ordning från 2026-11-17", och i
[`zeus/ROLLER.md`](../../ROLLER.md). Resten av det här stycket är historik:
Codex samordnar och bygger permanent enligt Tobias beslut 2026-11-07 16:38.
Codex fördelar avgränsade uppdrag, verifierar mottagning och följer upp resultat. En skrivägare per fil
gäller; modeller räknas inte aktiva genom enbart en skickad order. Claude gör endast beställda
läsgranskningar utan stående bygg-, merge- eller driftuppdrag. Kvalitet följer #681 ovan.
Äldre daterade rollbeslut och tabeller är historiska underlag, inte nya uppdrag eller behörigheter.

**`README.md` läses först och uppdateras i samma PR** när ändringen påverkar vad
som körs, vad som finns eller hur man startar det (Tobias 2026-10-30).

## Regler (Tobias 2026-10-18, rolljusterade 2026-10-30 och 2026-11-04)

1. **Det som körs är det som ligger på main.**
   - Kommandobryggan publiceras bara från main, av Vercel
     (`https://project-zeus-sites-admin.vercel.app`), aldrig från en gren eller
     en öppen PR.
   - Workern kör main.
   - Migrationer i drift står i `supabase/migrations/STATUS.json`.
2. **Överlämningar skrivs här**, inte bara i chatten: vem, vad, och vad den
   andra ska göra.
3. **En punkt som rör någon annans arbete skrivs här eller på PR:en**, och
   svaret antecknas innan PR:en slås ihop. Byggaren i en byggorder äger de
   filer ordern rör — en skrivare per fil. Koordinatorn granskar och skriver
   inte i den utsedda skrivarens filer parallellt. Codex samordnar ägarskapet för
   `docs/plan/KOORDINERING-2026-11-04.md` och den här filen.
4. **Före "klart" kontrolleras driftstatus**: `zeus_driftstatus()`, workerns
   faktiska commit och migrationerna. Kör workern inte main är leveransen inte
   klar.
5. **Allt går till main via PR.** main är skyddad: PR krävs, grenen ska vara
   uppdaterad och fyra kontroller ska vara gröna (Kommandobryggans
   klienttester; Kontrakt, Sites, databas och worker; Migrationer och
   självtester; Växeln). Administratörer kan inte kringgå skyddet, och force
   push och radering är avstängda. GitHub kräver inget godkännande, så
   kvalitetsbeviset enligt #681 skrivs här eller på PR:en.

## Öppna punkter just nu

| Punkt | Läge |
|---|---|
| Fördelaren (180, #337–#342) | i drift i skuggläge till 2026-11-27; scheman: fördelning och boardens beslut den 1:a, utfall måndagar. Ger 0 kr tills ett projekt är öppet |
| Uppföljning av #450 (212), P2 från Claudes granskning 2026-11-03 | Inget blockerar en säker pilot. Kontrollerat mot main 2026-11-13: (1) `cloud/projektbygge.py:159` tillåter fortfarande ändringar i den gemensamma `docs/zeus/BYGGJOURNAL.md`, som ligger utanför sökvägslåsen, så parallella PR:er kan krocka där; (2) `cloud/forbedomning.py:75` läser den gemensamma journalen, inte orderns egen; (3) en byggkörning som redan pågår får köra klart efter ett stopp, så ägarens fråga bör säga det; (4) 212:s självtester för stopp, pilotbudget och molnbudget jämför bara funktionstext eller är sanna per definition, och inget beteendeprov visar att ett planerat syskon inte startar efter ett stopp; (5) schemajobbet `zeus-parallelbygge-fyll` skriver en `moln_begaran_nekad`-rad i minuten vid till exempel `nodstopp` eller `manadstak`. Ägare: Codex (byggare) |
| Städning som tar bort innehåll | kräver ägarens ja per post; listan står i `README.md` |
| PR #434 (projektmottagning) | Godkänd av koordinatorn 2026-11-04 (docs-only); väntar på ägarmerge |
| Koordinering 2026-11-04 (denna PR) | Ägarbeslut om rollbyte + arbetspaket WP-1..WP-6 + aktiveringspaket i `docs/plan/KOORDINERING-2026-11-04.md`. Ägaren: merga, slå på `sjalvbygge.pa`, aktivera Zeus-cellen (B1), kontrollera växelns nycklar per leverantör |
| WP-1 (BO-ZEUS-03→04, molnexekvering) | Startar när aktiveringspaketet är gjort; orderspec och fas A-belägg i koordineringsdokumentet |
| Migration 237 (projektimport och baslinje) | Draft-PR #560 från `claude/237-projektimport`. Innehåller `cloud/github_app.py` (C-listan): merge kräver Tobias. Efter merge och drift importeras Mingle och Aurefold med `docs/projekt/import/mingle.import.json` och `aurefold.import.json`. Importen kräver ägarens riktiga session (`zeus_agarens_session()`, PostgREST som i Kommandobryggan; falska claims i direkt SQL nekas), eller en migration med driftmarkören `zeus.drift_ja` utan claims (en orsak på 10–200 tecken, som loggas ordagrant), och då börjar projektet i fasen Validering (Bygge sätts bara av ägaren, 057/230). Importen loggar vägen, `application_name` och `session_user`. Rapporterna blir version 1 och en fråga var i beslutskön; Tobias svarar Proceed eller Adjust där, aldrig via SQL. Platstaket blir 8 med 237 (Tobias 2026-11-05). Polymorphics godkända plan och ordrar körs vidare; nästa plan kräver Proceed. Byggordrar i ett importerat repo körs inte förrän byggvägen får en egen importväg (240): molnets urval (`zeus_moln_nasta_bygge`) och återställningen av kod (`zeus_aterstall_kontroll`) tar aldrig en rad med `importerad`, och därför kan även ett importerat repo i `projekt.github_org` aldrig byggas. Importen tar bara repon vars ägare är Carneteg eller `projekt.github_org` (`zeus_projekt_import_repo_giltigt`; 186:s `zeus_projekt_repo_giltigt` oförändrad); provisioneringen nekar fork, arkiverat repo och fel ägare. Läsdjup `standard`/`djup` (`zeus_projekt_underlag_djup`, importens `djup`; Polymorphic sätts till djup). Ett läshinder (t.ex. 404 när appen Zeus byggare inte är installerad på repot; Polymorphic-planen f96c2350 2026-11-06 fick 404 för att `fetch_url` läser utan inloggning) ger orsak i klartext och en fråga i beslutskön (`projekt_las_hinder`). Baslinjen kräver `admin_sida` och `klass` A/B per gapsteg (B gatar inget i 237; det kommer med canvas PR 2). Kunddataspärren för DeepSeek/MiMo är borttagen ur 237 så att 241 inte återkallas. Spärren "läs hela rapporten före Proceed" finns bara i Kommandobryggan (`41-beslut.js`, `svaraBeslut`/`beslutRapportLast`); databasen godtar Ja utan läskvitto. Det är ett medvetet godtaget klientskydd (Qodo #560, High): bara ägaren kan svara, så en förbigång är ägarens eget RPC-anrop. Ett läshinder som ägaren sagt Nej till frågas inte igen medan samma hinder står kvar. Öppet: är appen installerad på Carneteg/Mingle och Carneteg/Aurefold, och kostnaden för en djup analys (cirka 150k tokens). 240 ska ta bort spärren i 237:s kopior, och innan dess måste BK-B-kategorierna och `publicering_vid_merge` spärras i databasen. 237 bygger på 230 (ad0a749): baslinjen ligger i 230:s `zeus_nasta_plan_hinder`, och `zeus_byggplan_planera` och `zeus_byggplan_planeringsmal` ändras inte |

## Historiska beslut 2026-11-04 (roller ersatta enligt ovan)

- **Rollbyte till Kimi som koordinator** (se rubriken ovan). Ersätter
  2026-10-30-beslutet om Claude som enda byggare; övriga delar av
  2026-10-30-ordningen (Codex/ChatGPT tar inga pass) står kvar.
- **WP-0, rensning av öppna PR:ar:** #309 stängd (passerad — 191 i drift
  täcker samma search_path-fix), #324 stängd (passerad — 197–212 byggde
  molnbygget; fas A-beläggen bevarade i WP-1), #299 stängd (codex-draft;
  ämnet täcks av 203/197 i drift), #434 godkänd för merge.
- **Migration 213 utredd:** numret hoppades över — det finns ingen
  `213_*.sql` i repot och 213 står inte i driftordning (212 → 214). Ingen
  migration saknas i drift; punkten är stängd.
- **Raderna om migration 212 och uppgiftsundantaget 2026-11-03 är borttagna**
  ur punkttabellen: 212 är mergad och i drift sedan 2026-11-03
  (`zeus_selftest_parallelbygge` 8/8, kvitto i `docs/reviews/`,
  STATUS.json `i_drift`). Historiken finns i git.

## Beslut 2026-10-30

- **Kains okända kostnader är avstämda** (Tobias: "ta förslagen"). Avstämningen gjordes med `zeus_uppdrag_reservation_avstam` som ägaren:
  - `69b3bab6`: 0 kr, eftersom provet stoppades före modellanropet. Uppdraget är avfärdat ur felkön.
  - `7f1a466a`: 1 kr.
  - `f7cf491d`: 10 kr.

  Inga reservationer med okänd kostnad finns kvar, och felkön är tom.
- **Budgetvaktens Kain-undantag från 154 byggs inte** (Tobias: "stryk Kain-villkoret"). Kain pensionerades 2026-10-27 och lägger inga nya uppdrag. Fyndet i `docs/reviews/MIGRATION-178-DRIFT-20261030.md` är därmed stängt. Kommer Kain tillbaka tas det upp på nytt.
- PR #308, #311, #331 och #334 är mergade och har tagits bort ur tabellen ovan.

## Historik

Allt före 2026-10-30 ligger ordagrant i
`docs/overlamningar/arkiv/2026-10-30.md`. Nya avslutade punkter flyttas dit i
samma PR som de stängs.

### 2026-11-03 — Claude: oberoende läsgranskning av #450 (migration 212)

Beställd av Tobias som ren läsgranskning; Claude ändrade, committade, pushade,
kommenterade och mergade ingenting under granskningen. Codex var byggare.
Antecknad i efterhand 2026-11-13 på Tobias begäran. #450 squash-mergades som
`3b0764c` och har varit i drift sedan 2026-11-03 (`STATUS.json`). Filerna
`212_parallelbygge_budget.sql`, `cloud/projektpr.py`, `cloud/projektbygge.py`
och `tests/test_parallelbygge_212_contract.py` är identiska mellan den
godkända headen `9f56650` och merge-commiten.

| Head | CI på exakt SHA | Utfall |
|---|---|---|
| `7bd9003` | 6/6 gröna | **BLOCKERAD**, 4 × P1 |
| `f0eae15` | 6/6 gröna | **BLOCKERAD**, 1 × P1 (rättning 2 bara halvt gjord) |
| `9f56650` | 6/6 gröna, inklusive preflight och de fyra Kontrakt-jobben | **GODKÄND**, 0 × P0, 0 × P1 |

P1-fynd och hur de rättades:

1. **Molnets månadstak och `starter_uteblir` hoppades över vid parallella byggen.**
   172:s `zeus_moln_hinder` returnerar `korning_pagar` före de kontrollerna.
   Rättat med `zeus_moln_bygghinder`: kontrollplanet är fortfarande ensamt, och
   månadstaket reserverar värsta fall för varje aktiv byggkörning plus den nya.
2. **En stoppad del stoppade inte hela planen**, i strid med 185:361. Rättat i
   två steg: `zeus_byggorder_nasta` skapar ingen ny order (`f0eae15`), och
   `zeus_moln_nasta_bygge` startar varken planerade syskon eller rättningsförsök
   ur en plan med en stoppad order (`9f56650`).
3. **Pilottaket 250 kr gällde planens uppskattning, inte förbrukningen.**
   Rättat: `zeus_byggplan_kvar` räknar från den effektiva budgeten för Zeus egen
   cell (250 kr tills den första piloten har verifierad SHA, därefter 500 kr).
4. **Parallella projekt-PR:er krockade på `ORDER.md` i roten.** Rättat:
   orderkvittot ligger i `docs/zeus/orders/<order_id>.md` och journalen i
   `docs/zeus/builds/<order_id>.md`.

P2-fynd vid godkännandet står som öppen punkt i tabellen ovan.

### 2026-11-08 — direktuppdrag: DB-läskvitto

Tobias godkände ägar-/maskinvägen för kontrollkvitton. Codex ensam skrivägare på `codex/scoped-drift-readback`, bas main577ebd7; den tidigare valideringsgrenen bevaras. Migration267, fast kvitto-RPC, OIDC-mäklare för ett bundet GitHub-main-workflow, klientskript och UI för båda Kommandobryggorna har byggts. Inga befintliga ägarspärrar eller tabellrättigheter ändras. Maskinidentiteten får bara en begränsad HTTP-läsrätt; mäklarens befintliga servernyckel stannar internt. Ingen kostnad för modell-API, ingen nyckel/produktion/aktivering. Oberoende review, Supabase-gren och ordinarie C-listad leveransgrind återstår. Spec: `docs/specs/DRIFT-LASKVITTO.md`. GitHub-identiteten Carneteg och commit-identitet tobias.carneteg@gmail.com har verifierats mot bekräftat OWNER-medlemskap i Vercel-teamet via anslutna verktyg före eventuell commit/push.

### 2026-11-08 — ägarens produktionsbeslut för #653

Tobias: ”jag överskrider granskningen, sätt i produktion”. Separat granskning är
uttryckligen undantagen för denna leverans; ingen oberoende ACK påstås. #653
mergad som 3ed2b459 efter fyra gröna CI-jobb. Codex ensam installerare. Drift-ja
267 och en fast aktiveringsväg för miljö/flagga förbereds på codex/readback-production-267.
Ingen ny nyckel, identiteterna stannar i befintliga skyddade CI-miljöer.
Supabase-testgren test-267-readback-release (ctpxnbukfwuvicvzbkdr) skapad med
leverantörens kostnadsbekräftelse; den ska tas bort efter provet. Dess historiska
replay stannade före 218 på en äldre vydefinition; testbasen återställs isolerat.
Produktionens 267 och aktiveringsflagga är ännu inte ändrade vid denna anteckning.

### 2026-11-08 — rättelse av aktiveringens credentialscope

#654 mergad som b6d74e2b efter fyra gröna CI-jobb, men Codex missade Qodos
kommentar 6718871048 före mergen. Verkligt fynd: ZEUS_PRODUKTER_TOKEN får inte
administrera Project-Zeus. Configure-jobbet och miljöskrivningarna tas bort;
ägaren är ombedd att skapa en tom main-only zeus-readback-miljö. Ingen ny bred
nyckel begärs. Aktiveringens tester kräver nu varje jobs exakta main/repo-grind,
utcheckning av github.sha och persist-credentials:false, med mutationsprov.
Ogiltig tillförd Bearer provas också; osäkert/felaktigt aktiveringsförsök begär
flaggan av en gång. Verkligt giltigt OIDC-kvitto krävs fortfarande efteråt.

drift-lasare v1 publicerad men av: fem nedladdningsbara runtimefiler matchar
main byte för byte; deno.lock skickades men returneras inte av käll-API:t.
Unauthenticated POST gav 503/not_enabled. 267 är ännu inte i produktion.
Testgrenens 218 reparerad isolerat; 219–228 återlagda, inga aktiva cron-jobb.
229:s separata verktygsbekräftelse löpte ut; uttrycklig bekräftelse på fortsatt
återställning av testgrenen är begärd i chatten. Inga ägarclaims förfalskas.

Qodo #655/6719101033: orsaken till ett aktiveringsfel behålls som fast säker
kategori tillsammans med avaktiveringens utfall. Den tomma miljön kräver ett
färskt, kodbundet ägarkvitto i DRIFT_JA.json före varje flaggskrivning. Kvittot
är pending, ingen bekräftelse eller noll secrets är påhittad. Detta använder
ägarens redan begärda manuella miljörevision, ingen bred API-nyckel.

Qodos efterföljande synpunkt om självdeklarerat ägarnamn hanteras med GitHubs
autentiserade aktör: jobbet och skriptet kräver Carneteg/83163288 samt Carneteg
som triggering_actor. Det faktiska tidigare dispatchförsöket hade exakt den
identiteten. JSON-kvittot är revisionsdata inom tilliten till main, ingen
kryptografisk ägaridentitet. Skydd mot en angripare som redan kan ändra releasekod
och komma åt CI-nycklar hör till den separata signerade releasegrinden, inte detta
läskvitto. Flaggan är fortsatt av; väntande ägarsvar är inte godkännanden.

### 2026-11-08 08:30 UTC — båda ägarsvaren bekräftade

Tobias svarade ”Ja, återställ och testa grenen” för 229–266 och prov av 267 i
test-267-readback-release (ctpxnbukfwuvicvzbkdr). Han bekräftade också ”Miljön
är skapad med endast main och utan secrets”. Miljörevisionen är nu registrerad
med faktisk tid, noll secrets och läsworkflowets hash i DRIFT_JA.json. Inget
godkännande är längre väntande för dessa två steg; Codex fortsätter test, 267,
aktivering och giltigt OIDC-kvitto. Ingen separat review-ACK påstås.

Ett fast, separat ägarbundet testjobb provar faktisk PostgREST mot ctpx-grenen.
Det verifierar förälder/isolering, håller barnets befintliga API-nycklar inne i
CI-processen och avvisar en nyckel med fel projektref. Reservation till faktisk
slutbokföring samt anon/annan arbetsyta/extra SQL-parameter/UUID-array provas.
Ingen produktionsskrivning, inget modellanrop och ingen SQL-ägarimpersonering.


### 2026-11-08 09:57 UTC — DB-läskvitto verifierat i produktion

267 installerad med ordinarie driver 42468051485: version 20261108093926,
md5 c2669b9ca959bbdf1319c7256bd1ddb1, rollback-torrkörning och drift 6/6,
advisors 15/0/155/1. Testgrenens sex riktiga HTTP-prov passerade i 42467983884;
grenen ctpxnbukfwuvicvzbkdr är borttagen och efterkontrollen listar bara main.

#658/main 97b0ecd rättade GitHubs dokumenterade immutable-ID-subject utan att
sänka övriga identitetsgrindar; fyra gröna jobb på 190e60c i 42468530582 och
Qodo 6719979144 utan fynd före merge. Faktisk Edge-version 4 publicerad,
bundle d83fb29997238fba7c42e8e8336ee57c3b276cff273d31cd15db4a3664b8b4c3.
Fem källfiler matchar main, lockfil skickad men inte återläsbar från käll-API:t.

Giltig OIDC-läsning 42469358023 på main 97b0ecd passerade. ZIP-/JSON-hash och
stängt schema verifierade. Separat DB-läsning matchar taskstatus, fyra anrop,
två modellförsök, GitHub-run-id och 0,0896 kr bokfört, 0 reserverat/osäkert,
settled=true. Efterdeploy-proven utan/med ogiltig identitet ger 401. Direkt
SQL/MCP med falsk service_role-claim nekas fortsatt. Inga nya modelluppdrag.

Tobias undantag från separat granskning dokumenteras som undantag; ingen
oberoende ACK. Inloggad ägarvy har inte liveprovats i denna session. Den faktiska
maskinkedjan och begränsningarna står i DB-LASKVITTO-DRIFT-2026-11-08.md;
fullständigt SQL-kvitto finns i MIGRATION-267-DRIFT-2026-11-08.md. Kvitto-PR #657
samlar verifierat läge, STATUS och byggd karta och mergas först efter grön CI.

### 2026-11-13 — Claude: fristående granskning av #227 (projektfiler, migration 162), efterhandsanteckning

Granskningen gjordes 2026-10-25 på Tobias uppdrag, men utlåtandet skrevs då bara i chatten. Rättningarna står i arkivet
(`docs/overlamningar/arkiv/2026-10-30.md`, "rättning av PR227"); här står granskarens eget utlåtande. #227 mergades
samma dag på exakt den granskade headen `055a185`, och 162 är `i_drift` enligt STATUS.json.

- **Granskning 1, head `080689e`:** inget ACK. H1, M1, M2 och L1–L3 från den tidigare granskningen var stängda. RLS,
  Storage-policyer (privat bucket, ingen UPDATE-policy, `upsert:false`), SHA-256-kontrollen i workern, `zeus://`-referenser,
  identisk digestbunden kontext till byggare och granskare, låsordning, tvåfasig radering och worker-paritet gav inga fynd.
  Ett nytt fynd: **MEDIUM-1**. Projektkontexten laddades i `run_task` före `avstam_projektleverans` (143, C2 #148 R4). Ett
  kontextfel, till exempel ett tillfälligt Storage-fel, kunde därför sätta ett parkerat uppdrag med en redan gjord push
  till `failed` utan avstämning.
- **Granskning 2, head `055a185`:** **ACK.** `projekt_push_vantar` läser leveransläget före kontexten. Väntar en push läses
  ingen kontext, och avstämningen sker utan modellkörning, push eller publicering. Hittar avstämningen ändå ingen push
  stoppas uppdraget innan någon modell körs. Ett nytt projektuppdrag utan push läser kontexten som förut. Det nya testet i
  `tests/test_aterupptagning.py` föll mot workern från `080689e` (mutationsprov). Alla fyra CI-kontrollerna var gröna på
  `055a185`, och lokalt gick `tests/` (606) och `cloud/` (518) igenom.
- **Kvarstående LOW, öppen på main 2026-11-13:** misslyckas RPC-anropet i `projekt_push_vantar` räknas det som "ingen push".
  Misslyckas sedan även kontextladdningen i samma körning blir ett uppdrag med väntande push `failed` utan avstämning.
  Det kräver två samtidiga fel. Rättningen vore att stoppa och låta uppdraget tas om när läget inte går att läsa. Ingen
  har beställt den.

Detta är en ren dokumentanteckning: ingen kod, ingen SQL och ingen modellkostnad.

### Historisk rollbeskrivning 2026-11-04–05

Följande tidigare inledning bevaras som historik. Den ger inget stående uppdrag och ersätts av aktuellt ansvar ovan.

**Rollerna ändrades 2026-11-04 och 2026-11-05 (Tobias).** Claude är
koordinator och granskare sedan 2026-11-05 (ersätter Kimi, som var det från
2026-11-04; grenprefixet `koordinator/` står kvar och visas i Kommandobryggan
som Claude (koordinator)): planerar, delar upp arbetet i isolerade paket,
granskar exakt head före merge och ger utlåtandet. Byggandet görs av modeller
via Zeus egen växel (anthropic, gemini_vertex_eu, moonshot, mistral; deepseek och
xiaomi_mimo när 225 är i drift, docs/specs/MODELLROLLER.md) genom
byggorderflödet (185/188/190/211/212). Ägarbeslutet 2026-10-30 om Claude som
enda byggare är ersatt. Att Codex och ChatGPT inte tar bygg- eller
granskningspass gäller fortsatt; Codex kan efter explicit ägar-ja per
tillfälle användas som migrationsoperatör (som vid 216). Arbetsordningen står
i `docs/plan/KOORDINERING-2026-11-04.md`.
