# Logg över lärdomar

Daterade lärdomar från arbetet med Zeus, ordagrant flyttade från `LESSONS.md` 2026-12-29. Loggen är erfarenhet, inte regler. De bindande reglerna står i [LESSONS.md](LESSONS.md). Avsnitt nedan som är märkta "binding" är sammanfattade där, och vid skillnad gäller den korta filen. Undantag: avsnittet "Elprisjämförelse" gäller fortfarande för just det projektet. Ägarbeslut som återges i loggen gäller tills de ersätts. Saknas en regel märkt "binding" i den korta filen gäller den fortfarande; rapportera luckan. Sök här på filnamn, migrationsnummer eller verktyg. Skriv nya lärdomar sist, med datum. Radera aldrig, märk som ersatt i stället.

---

2026-11-18, Polymorphic P1 (Tobias ja ideko25): Schema Registry + JSON Schema under docs/projekt/polymorphic/src/schema/; strukturvalidering före SemanticCompiler. Nästa P2 auth. Ersatt 2026-11-20: meningen om att RESERVATIONER.byggare bara är claude|codex gäller inte längre (se lektionsraden samma datum).

# Lessons ledger

Accumulated project memory. Read in full before starting any task (see `.claude/skills/improvement-loop/`). Append new lessons at the end of the matching section, dated. Never delete — mark superseded entries instead.

*Städning 2026-12-12:* lärdomarna ovanför rubriken och direkt under det här stycket lades till överst av misstag. De bindande avsnitten börjar vid "## Working rules (binding)". Nya lärdomar läggs i slutet av matchande avsnitt eller sist i filen.

2026-11-30, 384 (Claude): `scripts/isolerat_prov.bas_ordning(repo, N)` för N > 382 lägger 382 före 363/364 (som står i
SELFTEST_UPPSKJUTNA), men i drift kördes 382 efter 364, och 364:s källkontroll stoppar då på uppdragsvakten. En driftlik
bas efter 382 kör 382 sist (tests/db/styrstopp_384.sh). I ett prov där en funktion skriver och samma sats läser
resultatet (`f() = 1 and (select ...)`) ser underfrågan satsens ögonblicksbild: dela upp i två satser. zeus_arende.kalla
tillåter bara `^[a-z_-]{2,40}$`, alltså inga siffror. En markör som ska avgöra "efter installationen" skrivs med
clock_timestamp(), annars är den lika med transaktionens now() och skiljer inte före från efter i ett prov.

2026-11-28, K9 Beställ funktion (#1153, Cursor): ingen ägar-RPC finns för
funktionsbeställning (`zeus_agarbeslut_skapa*` är service_role). Bygg klient +
kontrakt (`zeus_funktion_bestall`, `zeus_funktion_bestallning`); skapa inte
migration — dokumentera fälten i överlämningen så Claude landar datalagret.
Text i vad/varför visas med `esc`, aldrig omskriven; saknat värde = "Inget just nu".
Formulärutkast i JS-state (`fbUtkast`) så omritning av Beslutskön inte raderar
inmatning; dölj öppna-knappen när formuläret syns; disable fält under sparning.
Krok på `ritaBeslut`/`vyBeslut` får inte anta `insertAdjacentHTML` (klientprov i
vm saknar det) och får bara måla när rutten är `beslut` och beslutsvyn faktiskt
ritats (`[data-filter]`/`#beslutStatus`), annars kraschar `test-v3-beslut-larm`
m.fl. i `kontrakt.yml`.

2026-11-28, Kommandobryggan #1144 (Claude GODKÄNN EFTER RÄTTNING): UI-etiketter får
bara säga det datan bär. `puls.senaste[0]` / händelseloggen = "Senaste händelse",
inte "verifierat resultat". "När Zeus agerar igen" visar bara `lage` + `sedan`
(eller "Okänt") — inga hårdkodade intervall ("var 10:e minut") eller gissade scheman.
Preliminär plan: bara status `forslag`/`godkand` med `repo_orsak`; mänsklig orsakstext,
inte rå kod; visa en gång (inte både hinder och banner). Alla projekt: fråga plan per
projekt, inte global `limit(200)`. sites-admin Vercel-bygge är BK-A (AUTONOMI.md),
inte C-lista — Claude mergar efter GODKÄNN.

2026-11-28, Kommandobryggan #1141 (Cursor): projektläget läses ur
`zeus_projektens_lage` + `zeus_projekt_puls` + `zeus_byggplaner.repo_orsak`.
`zeus_nasta_plan_hinder` är revoked för authenticated (237) — lägg inte klientanrop
utan grant-migration. Plan med `repo_orsak` visas som preliminär. Reservera plats för
projektledarens beslut innan Claudes migration finns.

2026-11-28, BYGGPLAN K5 / «ingen väntar»: när Cursor-uppdrag väntar
CI/merge (#1136, #1144) ta nästa redo BYGGPLAN-rad utan beroenden (K5
PR-mall), reservera egen `cursor/`-gren och rör inte andras öppna PR:er.
`.github/pull_request_template.md` är C-lista — Cursor öppnar PR, Tobias
mergar. BYGGPLAN.json-status uppdateras när #1142 är på main.

2026-11-28, projektmall #1134 (Cursor, Claude-block): `projektmall/tests/` kopieras
in i varje zeus-projekt-cell — inga prov får kräva `cloud.provision` eller
Project-Zeus som cwd. Zeus-prov (MALL_MAX, provisionerad `npm test`) hör hemma i
`tests/test_projektmall.py`. Malltester måste tåla att `{{slug}}` redan är insatt.

2026-11-27, projektmall #1134 (Cursor): mergekrav i zeus-projekt-celler är bara
CI-jobbet `test` → `npm test`. `Vercel Preview` får dokumenteras som synlig men
får aldrig vara klart-när- eller mergekrav i mallen; lägg negativa proven i
`projektmall/tests/`. Ändring i `RESERVATIONER.json` kräver ombyggnad av
`sites-admin/v3/index.html` (`node sites-admin/build.mjs`) annars faller
`tests.test_contracts`.


2026-11-26, protokoll #1095 (Claude GODKÄNN EFTER RÄTTNING på c3608147): ett
"hashbundet" ja utan SQL-fil är inte drift-ja. RLS-väntelistan får ingen
`DRIFT_JA.json`-post förrän Tobias har sett filens sha256 och själv bekräftat
den; byggaren binder inte hashen. 356 låg redan i `DRIFT_JA.json` och i drift
(#1102) — för inte in den igen. CODEOWNERS "Godkänt" är inte ett stående
merge-ja. Skriv citatets källa (datum, tid, kanal) i raden. Saknar meddelandet
klockslag: ange den verifierade tidsgränsen, hitta inte på en tid.

2026-11-25, Tobias ja i Cursor-chatten (drift 351/354/356/359/360 + RLS-väntelista,
#891 aktivering, CODEOWNERS): för in orden i `AGARBESLUT.md` med sha256-tabell;
Cursor skriver inte `DRIFT_JA.json` själv (Claude/Codex + driftflöde). #891 "Ja"
aktiverar §7 punkt 1–2, inte blanka nycklar. Ersatt 2026-11-26 för RLS-bindning,
356 och CODEOWNERS (se raden ovan).

2026-11-21, Växeln Responses (Cursor, steg 3a): OpenAI gpt-6.1-sol/astra/terra
med verktyg går via /v1/responses (toOpenAIResponses), inte Chat Completions.
OPENAI_CHAT_VERKTYG och zeus_utredning_verktygskompatibel (266) hålls synkade och
listar bara gpt-6-luna tills Claude landar en uppföljningsmigration; annars faller
tests/test_utredning_tool_parity_266.py. Ranking/hälsa "för få familjer" blir
grön först efter den migrationen + färskt kvitto. store=false på Responses kräver
include reasoning.encrypted_content och opakt block openai_responses_item i
content så reasoning rundturas; incomplete/max_output_tokens ger stop_reason
max_tokens även om function_call finns (projektbygge hoppar verktyg vid
max_tokens); failed/cancelled → fel/502, aldrig klar/200. Efterhandsgranskning
#991: failed-vägen får inte bokföra 0 kr vid ogiltig usage (kasta usage_missing);
openai_responses_item bara assistant+reasoning; flödesprov med fetch-mock krävs.
supabase/functions/ är C-lista — Cursor mergar inte den PR:en.


2026-11-21, PR-tak upphävt (Tobias): "Tar bort regeln att du max får ha 3 PR".
Högst-3-taket per projekt gäller inte längre. Fortsätt öppna parallella
Polymorphic-PR:er under CI-väntan. C-listade styrfiler som speglar beslutet
(`AGENTS.md`, `ROLLER.md`, `AGARBESLUT.md`, …) mergas av Tobias/Claude — Cursor
öppnar PR men mergar dem inte. Supersedes 2026-11-20 Polymorphic-PR-tak-raden
vad gäller taket; sammanslagningsmönstret för fas-PR:er kan fortfarande användas.

2026-11-20, Polymorphic-PR-tak (historik; taket upphävt 2026-11-21): slå ihop
fas-PR:er med `git merge --no-ff` in i den gren som ska leva kvar när man vill
hålla en integrationsgren. Ingen rebase och ingen force-push. Har
integrationsgrenen redan samma blobbar, lös krocken med `-X ours` så att senare
kod blir kvar och den andra grenen ändå blir förälder. Låt en enda uppdragsrad
peka på den sammanslagna `cursor/`-grenen med `byggare: cursor`. Meningen från
2026-11-18 om att byggare bara är claude|codex är ersatt: provet kräver byggare
cursor på en cursor/-gren (Tobias 2026-11-19).

2026-11-18, Polymorphic — Zeus äger (Tobias): Zeus bygger Polymorphic och skall
läsa/följa `docs/projekt/polymorphic/` varje gång (CLAUDE.md, dna-schema v2.0.0,
masterfiler, DNA P1–P3). Separat projektrepo är leveransmål; styrningen ligger i
Zeus. MVP byggs **inte** i Hercules. Full produktstart väntar IDEKO 25-ja.

2026-11-18, Polymorphic kanonfiler (Tobias): masterfiler + DNA-baslinje under
`docs/projekt/polymorphic/`. Läs och följ varje gång; kravet står i mappens README
och i rot-README. Styrdokument är inte bygorder utan Tobias ja (IDEKO 25).

2026-11-18, projektisolering (Tobias): Mingle och Polymorphic (och senare
projekt) utvecklas separat. Ett projekts baslinje-, bygg- eller publiceringshinder
får inte pausa det andra. "Första projekt: Mingle" betyder beviskedja, inte
seriell grind. För in beslutet i `docs/zeus/AGARBESLUT.md` och spegla det i
`KEDJELAGE.md` och planens rättelserad; vänta inte på kodspärr — kopplingen satt
i dokumenten. Zeus äger framdriften per projekt.

2026-11-18, Cursor bygger 334 under Tobias ja: ett snävt bygg-ja ("bygg 334 så du
har mitt godkännande") ger rätt att skriva på den redan reserverade grenen
(`claude/mandat-tillagg-334`), inte att öppna fler än tre agent-PR:er, inte
drift-ja och ingen stående merge-roll. Pusha grenen tidigt utan PR när taket är
nått; bokför ja:t i `AGARBESLUT.md` i samma leverans. md5(pg_get_functiondef) för
en SQL-funktion mäts på samma PG-major som CI (här 16) innan källkontrollen låses.
Senare samma dag: Tobias "mergar och driftar dem" för #894/#895 — snävt merge-
och drift-ja för just de PR:erna (334 sha256 i DRIFT_JA).

2026-11-16, övertagande av 311 (Claude, #809): en kandidat som väntat medan main
fått högre migrationsnummer måste numreras om före merge; drift-grinden nekar ett
nummer som inte är högre än föräldrens högsta. Byt alla namn konsekvent och räkna
om källkontrollens md5 (kroppen innehåller namnen). En ny Supabase-gren ger
API-rollerna bara Dxtm på tabeller: läs driftens ACL med select och återskapa den
innan PostgREST-prov, annars blir provet ett falskt rött "permission denied".

2026-11-16, isolerat prov E1 (Claude, #834): klassa SQL-literalers effektiva
värde efter PostgreSQLs lexikala sammanfogning (strängar med radbrytning emellan
är en literal); tokenvis granskning av första delen räcker inte. Lita aldrig
bara på en spärrlista för superuser-SQL: kör PR:ens SQL som en roll utan
superuser (som i Supabase: postgres utan superuser, skapad före övriga roller så
att ACL-ordningen blir densamma) och visa med ett test att den faller även när
klassningen kringgås.
Källa: PR 834 (comment 6908801426), head 47cc3df0.
2026-11-15, isolerat prov E1 (Claude, #834): kalla inte superuser-SQL isolerad
förrän varje exekveringskontext är granskad. Det gäller första satsen i DO-block
och funktionskroppar, DECLARE-, IF-, LOOP- och EXCEPTION-block och nästlade
kodsträngar (EXECUTE-literaler, kroppar i vanliga strängar), rekursivt och med en
djupgräns som nekar. Leta efter farliga mönster i hela tokenflödet, inte bara på
satspositioner. Normalisera aldrig bort rader inne i SQL-literaler eller
dollar-kroppar i ett rollbackbevis: en ändrad '--'-rad eller tomrad i en
funktionskropp är en ändring. Källa: PR 834 (comment 6899764619), head 230491ef.

2026-11-14, GitHub-avräkning315 (Codex): ett runtime-finally är före GitHubs
post-actions och är inget slutkostnadskvitto. Håll utfall, reservation och
slutkostnad åtskilda; behåll obokförda reservationer även efter terminalt utfall
och månadsskifte. Prisbrist är NULL, aldrig noll. Avrunda varje jobb separat.
Läs hela jobblistan och körningen igen; versionsbind pris- och avslutsunderlaget.
Ta globala budgetlåset före körningsrader även i avslut och timeout-svep.
Låt rollback vägra efter trafik om gammal budgetkod annars tappar reservationer.

2026-11-14, Claude-granskning av 311 (Codex): bind separat HTTP-identitet
och global försöksordinal till den logiska nyckeln. Annars blockerar lokal
ordinal 1 ett tillåtet nytt HTTP-försök efter nollkostnadsfel. Kör versionsvakt
före första DDL; prova okänd framtida funktionskropp med vanlig psql -f.
Rollback ska även ta bort installationens eget självtest.

2026-11-14, betaladapter311 (Codex): reservera pilotens betalsteg och infoga
loggraden i samma transaktion; en separat lyckad RPC är ingen garanti för att
logg-INSERT gick igenom. Bind requesthash och försöksordinal i en privat ledger
och låt en dubblett aldrig ge transportmandat igen. Kräv RETURNING även vid
avräkning: HTTP200 med noll rader är inget kostnadskvitto. Prova två riktiga
sessioner, misslyckad INSERT efter reservation och rollback med historiken kvar.

2026-11-14, Växelns reservationskvitto (Codex): HTTP200/201 från INSERT är
inte tillräckligt transportmandat. Kräv exakt en återlämnad rad med ett
användbart ID. Pröva saknat ID, fel typ, tomt ID, URL-tecken och flera rader
mot den verkliga HTTP-handlern: samtliga nådde leverantören före rättningen.
Stoppa utan fallback eller frisläppning när kvittot är okänt; skrivningen kan
redan ha gått igenom. Håll äldre V5-pilotkrav skilda från dagens vanliga väg.

2026-11-13, granskning av parallellitet (Claude, #450): när ett ensamhetsvillkor
lyfts för en ny sorts körning, läs hela den gamla grindfunktionen. 172:s
zeus_moln_hinder returnerar korning_pagar före månadstaket, så att nollställa
just den orsaken hoppade över budgetkontrollen. Ett stopp måste också spärras
både där ordrar skapas och där körningar väljs. Källa: #450, heads 7bd9003 och
f0eae15.
2026-11-11, nummerkrock K3 (Claude): ett migreringsnummer är inte säkrat förrän
filen är pushad. Reservationen i #143 räckte inte: PR 556 tog 286 medan K3 låg
lokalt. Pusha grenen tidigt, även utan PR när taket på tre är nått, och
kontrollera main och öppna grenar precis före push (git ls-tree på
supabase/migrations). Källa: #143 (comment 6798777447).
2026-11-11, annan skrivare på byggarens gren (Claude): lägger granskaren en
integrationscommit på grenen, kontrollera nyttolasten själv. Räkna om SHA-256
ur PR:ens filinnehåll och jämför fil för fil med den granskade versionen; lita
inte på kvittots egna ord. Källa: PR 730, commit 85cd522.
2026-11-11, gemensamma filer: en synk mot main kan tappa en annans rad utan
krock i sak. #733 ersatte README-raden om 284 med raden om 285. Sök efter varje
nummer som fanns före, efter varje sammanfogning av README och STATUS.json.
Källa: git diff 58465e7 7a52886 -- README.md.
2026-11-11, kön före molnstart: fallna utredningsuppdrag med passerad
omförsökstid körs inte om. Molnets urval tar bara väntande uppdrag (210,
zeus_moln_nasta_uppdrag), och 261:s tillfälliga svep hoppar över
utredningsuppdrag. Läs kön på status pending. Källa: läsning i drift
2026-11-11 15:31 UTC.
2026-11-11, molnet och installationer: installationerna 277, 268 och 284
gjordes med molnet av. Slå inte på molnet mitt i en installationsetapp. Fråga
köägaren i #143 och sätt en sista tid, så att pausen inte blir stående (B01).
Källa: docs/reviews/MIGRATION-284-DRIFT-2026-11-11.md i #732.
2026-11-11, ägarens klick (Claude): ett verktygsanrop som kräver ägarens
godkännande hänger när ägaren är borta, och turen avbryts. Samla läsningarna
mot drift i en fråga och kör dem när ägaren just har svarat. Källa: sessionen
11 november, tre avbrutna turer.
2026-11-11, kravbild (ägarbeslut): ägaren väljer assistent (Claude Code eller
Codex) för bygge i Zeus. Zeus väljer modell bland alla leverantörer, både när den
bygger sig själv och ett projekt. Föreslå aldrig att Zeus ska välja assistent.
Källa: Tobias ord i #143 (comment 6794442866), docs/zeus/ROLLER.md.
2026-11-11, K3/287 (Claude): läs hela kedjan innan ett steg lovas. Planen antog
att ett kontrollprov kunde ge varje väg ett kvitto; 273 nekar par med osäkra
anrop, och bara ägaren får stämma av dem. Fråga rankningen efter hindret, men
kontrollera också det som rankningen inte visar (claim i 273). En självtest kan
inte lägga loggrader bakåt i tiden (033 sätter tiden): ge funktionen en klocka
som parameter, som 273 gör, och prova riktiga tidsgränser i tests/db med
session_replication_role. En fråga ser inte det som en funktion i samma sats
har skrivit: anropa först, kontrollera i nästa sats. Källa: 287,
docs/reviews/STARTVAG-KVITTON-287-2026-11-11.md.
2026-11-11, osäkra anrop: ett anrop med status osaker avslutas bara av ägaren
(zeus_vaxel_avstam) och saknar knapp. Visa exakt sats, kör torrkörning som
avbryter sig själv, och kontrollera det som ska ändras mot exakt belopp. Källa:
#143 (comment 6794486336).

2026-11-11, K1/284 efter Codex granskning (Claude): en städning som avbryter
arbete får inte avgöra på en läsning som gjordes före låset. Lås raden, pröva
villkoret på den låsta raden och använd hjälparens svar; PERFORM kastar svaret.
Avbryt bara det som inte har börjat, och lämna det som har slutat till ordinarie
flöde. En enda UPDATE med NOT EXISTS mot en annan tabell prövar efter en
låsväntan bara om målraden, inte den andra tabellen: ta radlåset först och läs
färskt under det. Vänta inte på andras lås i en migrering (SKIP LOCKED) och
redovisa det som blev kvar. Prova med två sessioner och med en försvagad kopia
av koden som ska ge rött. Källa: Codex på #730 (comment 6792379138), 284.
2026-11-11, lokal databaskedja: provdatabasens namn ska matcha
^zeus_selftest(_|$) (271:s incidentprov vägrar annars). Använd
ZEUS_TEST_DB=zeus_selftest_<namn> för en egen kopia. Ändra inte
tests/db/selftest.sh medan den körs: skalet läser filen efter hand, och en
ändring mitt i en körning gör resten av körningen opålitlig. Kör kedjan från en
fryst kopia av supabase/ och tests/.

2026-11-11, K1/284 (Claude): sök omdefinitioner utan hänsyn till skiftläge och
schema (CREATE OR REPLACE FUNCTION public.x). 269 skriver om samma funktion som
261, och en sökning på gemener missade det. När en ännu inte installerad
migrering skriver om samma funktion: sätt in tillägget i den installerade
definitionen i stället för att kopiera hela kroppen, stoppa på okänd text, och
låt självtestet falla om tillägget försvinner. Källa: 284 och
docs/reviews/LARM-UTREDS-INTE-284-2026-11-11.md.
2026-11-11, kvalitetsverktyget: scripts/kvalitet.py klassar varje PR som rör en
.sql eller supabase/migrations/DRIFT_JA.json som kritisk. Räkna med ägarens
uttryckliga beslut redan när PR:en planeras. Källa: #727.

2026-11-11, stillestånd (Claude, granskning och åtgärdsplan): en avstängning utan
orsak, sluttid och ägare blir ett tyst stillestånd; molnet stod av över ett dygn
utan larm. Kräv alla tre och visa läget där ägaren ser det. En ändring i två
delar (databas och Växel) är inte klar förrän båda är i drift. Driftsätt aldrig
en Växel med nytt urval innan kvittona finns och utan brytare: då når inget anrop
en leverantör och inget prov kan låsa upp det. Källa: docs/granskning/ZEUS_GRANSKNING.md
(B01–B04) och docs/granskning/ZEUS_ATGARDSPLAN.md.
2026-11-11, roller: docs/zeus/ROLLER.md är enda rollbeskrivningen. En modell som
har fått titta på ett uppdrag är inte bemannad. Läs bemanningen där innan en PR
öppnas, och följ inte äldre rolltexter i andra dokument. Källa: ägarbeslut
2026-11-11; #726.
2026-11-11, underlag: leta i stängda PR:er innan ett styrande dokument förklaras
saknat; planen från 26 oktober låg i #248. Låt en fristående planerare pröva en
plans ordning mot koden innan den läggs fram; den fann tre fel i utkastet.
2026-11-11, självtester: ett nattest som förutsätter driftens läge slår fel när
läget ändras. "mingles nyckel lästes för aurefold" förutsätter att Aurefold
saknar egen nyckel (038:1340–1358), och 226 vägrar köra med molnet på
(279:1301–1313). Avgör om testet eller skyddet är fel innan något rättas.

2026-11-10, projektimport 282: bind fixturrättningar till den installerade
delegatens källhash, inte bara en historisk migrationsfil. Prova positivt exakt
utrymme separat från tak-/summanekningar och mutera runtimegrinden så att en
dynamisk provbudget inte maskerar säkerhetsfel. Bevara wrapper/ACL, alla gamla
testnamn och en provad återställning. Källa: #143/6759058328 och #670/6758994584.
2026-11-10, audit 283: lägg rapportörsstyrda auditnamn i ett fast namespace
innan de förenas med inbyggda kontroller. Råfältet kalla är rapportörens text,
inte bevis på inbyggt ursprung. Bevara lagrad historik och behörigheter;
reproducera 6-av-5 och prova alla fem namn mot externkollisioner. Ändra inte
antalet till minst fem och dölj inga rader med DISTINCT. Källa: #143/6759058328.

2026-11-10, Polymorphic: djup läsning i namnordning kan nå 600k före docs/.
Prioritera dokumentation inom befintliga gränser och blockera ofullständiga
dokument. Kontrollera de faktiska frysta utdragen innan en analys räknas som
underlagskomplett; README-länkar och en ny repo-SHA räcker inte.

2026-11-09, baslinjer/ägarunderlag: skilj en saknad rapport från ett väntande ägarsvar.
Bevara hela ägarfilen i överlappande, transportanpassade delar; kontrollera krav i
slutet, Unicode och för stora dokument. Styr rapportuppdrag till dess sparverktyg
så att ett långt textsvar inte kostar ett extra försök. En Drive-länk eller lokal
kopia är inte ett fryst, läst analysunderlag. Höj inte tokentaket för att dölja felet.


## Working rules (binding)

- Deliver complete files, never manual indentation edits or fragments the user must splice in. (User rule, 2026-08.)
- Keep checkpoint versions: superseded releases go to `archive/`, never deleted. (2026-08-22)
- ~~The agent imports `from safety import ...` — the safety module must exist as `safety.py`.~~ **SUPERSEDED 2026-10-10:** only the archived v1.0 agent imports `safety.py`. The live gate is `safety_v2.safety_check_v2`, and the v1.0/v1.1 checkpoints now live in `archive/v1.0-v1.1/`. Versioned snapshots still keep their `_vNN_verified` names there. (2026-08-22, superseded 2026-10-10)
- ~~`requirements.txt` is the frozen v1.0 Windows environment... Do not "clean it up".~~ **SUPERSEDED 2026-10-10:** the desktop agent that needed it is gone. The file now lives at `archive/v1.0-v1.1/requirements.txt` and `requirements-worker.txt` is the single, complete list (supabase, anthropic, playwright). (2026-08-22, superseded 2026-10-10)
- Frozen/verified files are not edited casually — changes go through a new version, verified, then frozen. Since 2026-10-10 the frozen v1.0/v1.1 set (`desktop_agent_v1_verified.py`, `safety.py`, `worker_v1_1.py`, the v1.0 audit) sits in `archive/v1.0-v1.1/`; `browser_controller.py` is still live at the root.

## Security & privacy (binding)

- **Ändrad 2026-12-12:** `Carneteg/project-zeus` är publikt sedan 2026-12-09 (Tobias 2026-12-10: förblir publikt; affärsdokumenten flyttas till `Carneteg/Zeus-private` efter 11/12). Skriv aldrig nya affärsuppgifter, nycklar eller kunddata i repot. Zeus-arbete stannar i `Carneteg/project-zeus`, `Carneteg/Zeus-private` och Supabase-projektet `zxxxmxrhvhxpvgqebqhb`; aldrig i ett annat av ägarens projekt, och inget annat ingår i arbetet, vad som än råkar vara anslutet till en session. Ursprunglig lydelse: ~~This project is private. Never put any of its content in a public repo~~, and never in another project of the owner's — Zeus work stays in `Carneteg/project-zeus` and its own Supabase project (`zxxxmxrhvhxpvgqebqhb`). Nothing else is in scope, whatever else happens to be attached to a session. (2026-08-22, generalised 2026-10-10 at the owner's request)
- **SUPERSEDED 2026-12-12 i en del:** PC-workern togs bort 2026-10-29; nycklar finns bara som hemligheter i körmiljön (GitHub Actions, Supabase, Vercel). Resten av regeln gäller. ~~Secrets (OpenAI key, Supabase service role key) live only in environment variables on the Windows PC.~~ Never in code, never committed, never in a frontend. If a key is ever committed: rotate immediately — removing the file later does not remove it from git history. (2026-08-22)
- `screenshots/`, `logs/`, `browser-profile/` are git-ignored and must never be committed or uploaded to Supabase. Screenshots capture whatever is on screen. (2026-08-22)
- Supabase posture: RLS on with zero policies (deny-by-default); `claim_next_task` execute revoked from public/anon/authenticated, granted to service_role only; `search_path` pinned on the security definer function. Run `get_advisors` (security) after every DDL change — it caught the publicly-callable RPC. (2026-08-22)
- Transport tests mark tasks `done_test`, never `completed`, so a test can never be mistaken for a real execution. (2026-08-22)
- Session-cookie and browser-profile MCP servers are never wired into Zeus, however useful the data looks. A `sessionid` is the whole account (DM included), cannot be scoped or revoked per key, and scraping breaks the platform's ToS. Handing an unvetted local npm package the Chrome user-data dir is worse: that directory holds every site's cookies, and `npm install` runs postinstall scripts from the whole dependency tree — reading the repo's own code does not cover that. Rejected concretely 2026-08-27: `instagram-server-next-mcp` (48 stars, single dev, Chrome-profile scraping). Zeus's MCP client only dials owner-registered hosted https servers, so such a server is unreachable by design — keep it that way. Want the data? Use the official API behind an owner-added least-scope key (`instagram_lookup`, built the same day), or do it by hand. (2026-08-27)
- **"The board" ≠ Board OS (binding, 2026-10-11).** "The board" is a separate project in the owner's Claude chat that also holds unrelated material; Board OS is Zeus's database-governed board. The owner asked to connect The board to Zeus, then made clear the two are different and must not be mixed. I first proposed syncing this repo's docs into The board via GitHub — wrong: that would have put Zeus content into a project holding other things, exactly what the private-project rule forbids. Settled design: a manual one-way lock. Owner-picked, Zeus-relevant memos go The board → `docs/styrelsemote/` marked "Källa: The board (ägarens underlag)"; they are input, never a Board OS decision, and authorize nothing. Nothing goes Zeus → The board automatically. Before proposing any link between two of the owner's projects, ask what else lives in each. (2026-10-11)

## Environment constraints (learned the hard way)
- 2026-12-13 (#1530, b45ae8fe, kommentar 7676664107). Pröva 447 direkt efter 427 på dess isolerade bas. Kör även de självtester vars kontrollsummor ändras.

- The Claude GitHub App cannot create repositories (403). The user creates the repo on github.com (private, empty — no README init); Claude then connects it via add_repo and pushes. (2026-08-22)
- A new Supabase project in this org costs 10 USD/month — always confirm cost with the user before creating one. Dedicated project chosen deliberately: the service role key on the PC can then only reach agent data. Project: `desktop-agent`, ref `zxxxmxrhvhxpvgqebqhb`, eu-north-1. (2026-08-22)
- Remote Claude sessions are ephemeral containers: `~/.claude` and any uncommitted file is lost when the container is reclaimed. Anything worth keeping must be committed and pushed. This repo is the only durable memory. (2026-08-22)

## Roadmap decisions (binding until user changes them)

- v1.1 = transport only: `worker_v1_1.py` (now `archive/v1.0-v1.1/`) does not import the agent; kill switch proven before anything else. (2026-08-22)
- v1.2 = first time remote input touches the machine: wire `run_agent(goal)` to claimed tasks TOGETHER WITH the semantic (target-aware) safety gate and async approvals — never before. The RED approval path being unreachable by tool name is the single most important gap. (2026-08-22)
- Approvals must become async via `agent_approvals`/`waiting_approval` — a console `input()` would hang an unattended worker. (2026-08-22)

## Board OS (binding, 2026-09-16)

- The doctrine is now "lär fritt, agera gatat UTÅT": internal moves (start/pause/kill a project, dispatch work, log a decision) belong to the board; anything that leaves the machine, binds the owner, or spends money is his click. Full charter: `docs/BOARD_OS.md`. (2026-09-16)
- Caps live in DATABASE TRIGGERS, never in app logic: the worker holds the service_role key and bypasses RLS, so a Python-side cap is a suggestion. 10 active projects, 500 kr per purchase, 500 kr per month for all Zeus (owner decision 2026-10-12; formerly 2 000; *superseded 2026-11-08: the total cap is 5 000 kr per month, see AUTONOMI.md*), 12 board dispatches per day. `supabase/migrations/` is in AGENT_CORE_MARKERS so the agent cannot edit the files holding them. (2026-09-16)
- An unanswered request is never an approval, and the board cannot answer for the owner: the trigger refuses `godkänd`/`avslagen` when the caller is service_role. (2026-09-16)
- Revenue is VERIFIERAD only with a named real source (payment, payout, bank export) — a check constraint, not a prompt instruction. Assumed revenue is shown separately and never summed in. (2026-09-16)
- The board never writes its own goals: it picks a type (research/värdering/utkast/bygge/test) and the worker composes the goal with the hard lines baked in. A self-dispatching loop on a poisoned premise is the main new risk; the daily cap bounds it. (2026-09-16)
- Run `get_advisors` after every DDL change — it caught SECURITY DEFINER trigger functions exposed as REST endpoints to `anon` right after 025/026 (fixed in 027). (2026-09-16)

- The revenue ladder (2026-09-16) steers the board: verified net profit per calendar month, a step held for a whole month to count, two consecutive months below to drop one. It unlocks PROPOSALS, never authority. Slots start at 3 and open one per project earning its first verified krona, ceiling 10. Verified end to end with stub data including the downgrade. (2026-09-16)

- Stripe is multi-account by design (2026-09-16): the registry stores the NAME of the env var holding a restricted read key, never a key, and a check constraint rejects anything resembling one. Zeus never enumerates Stripe accounts, so an unregistered account — such as the owner's pre-existing unrelated one — is unreachable rather than merely off-limits. The board never creates an account; that is a "stöd" item for the owner. (2026-09-16)
- Schedules requiring new worker code declare a capability; the dispatcher skips them WITHOUT stamping last_run_on while no worker advertises it, so they fire by themselves after a restart instead of failing mid-run. (2026-09-16)
- A worker that has been offline for weeks has a queue waiting for it: 7 stale tasks (a morning brief 18 days old, a superseded retro, two scout runs with August digests) would all have fired on restart and billed against the monthly ceiling for reports about a period that had passed. Check the queue before telling the owner to restart. (2026-09-16)

- The owner's other Stripe account (`acct_1TxqHMJXN4oqaVby`, Buymeacoffee) is on a denylist enforced by a trigger, with no admin write policy: it cannot be registered, nor slipped in by updating an existing row. Only `acct_1UGN2QJ3BfCmFQCa` (Refraim AB) may be used. (2026-09-16)
- The restricted key is verified by proving it CANNOT write, not only that it can read — but that write test runs in sandbox only: a successful write in live would create a real product, which the owner has forbidden. Safety checks must not themselves break a rule. (2026-09-16)

- A loader that fails silently costs a debugging round: `load_dotenv` returned quietly when `.env` was missing, so a misnamed `.env.txt` (Notepad's default on Windows) looked identical to a perfect load. It now prints the path it tried and the variable NAMES it loaded — never a value — and `get_client` names exactly which rows are missing. Startup diagnostics must distinguish "not found" from "found but incomplete". (2026-09-16)

## Renodlingen (binding, 2026-10-10)

- The project is exactly this: **agents create a business, follow the budget, maximise profit.** Anything that does not serve it was removed on the owner's instruction — desktop control and screenshots, the scout and its source registry, memory, the skills channel, the MCP client, YouTube/Instagram lookups, email notifications, nine admin templates and six admin cards. Agent 34 -> 19 tools, 2801 -> 1488 lines; worker 1614 -> 1103; admin 2058 -> 1431. Before adding anything back, say which of the three it serves. (2026-10-10)
- The desktop hands were removed AFTER flagging that the owner had insisted on them three weeks earlier; he confirmed. Never silently reverse a standing instruction because a newer one implies it — name the conflict and let him decide. (2026-10-10)
- A deleted feature can still fire: schedules live in the database. `worker_v1_2.py` therefore fails any task carrying a retired placeholder or naming a removed tool, for free, before the model is called. Removing code is only half of removing a feature. (2026-10-10)
- Cutting code by text anchors broke three things my own grep did not see: a handler for a deleted element (`$("qAsk").onclick`) that would have thrown at page load and killed the whole admin, a card whose `<div>` had no `id` (Rapporter) swallowed by a neighbouring cut, and `MONTH_START` which the economy maths needed. Lesson: after structural deletion, verify that every `$("id")` resolves and run the render tests — a parse check is not enough. (2026-10-10)

- **Supabase scope (binding, 2026-10-10).** The owner's account holds several projects unrelated to Zeus and one connector reaches all of them, distinguished only by an id. Every Supabase call for Zeus names project `zxxxmxrhvhxpvgqebqhb` and no other project is in scope — not to read, not to "just look". The worker refuses any other `SUPABASE_URL` (`ZEUS_SUPABASE_REF`), and `tests/test_project_isolation.py` fails if any other project reference appears anywhere in the repo, without naming one. Do not copy another project's name or id into Zeus documents: that would import outside context, which is its own kind of mix-up. (2026-10-10)
- **A Supabase tool that hangs is not necessarily a database that hangs.** On 2026-10-10 DELETE and DROP TABLE timed out through the tool on every attempt, over many tries, while INSERT, UPDATE and ALTER TABLE ... SET SCHEMA worked. Proof it was the tool: during the hang `pg_stat_activity` showed no active backend and `pg_locks` no ungranted lock, `statement_timeout` never fired, and deleting a fresh unreferenced row by primary key hung identically. I wrongly suspected a foreign key first (22 tasks did point at the schedules) and added `ON DELETE SET NULL` for it — a harmless fix, but not the cause. Method that found it: run the stuck statement and monitor the database IN PARALLEL, with the monitor built so it sleeps inside the query before it looks. Workaround: MOVE tables to an unexposed schema instead of dropping them, and DISABLE rows instead of deleting them. (2026-10-10)
- **Check that a capability exists before offering it.** I offered "pause the project, reversible" for two paid-plan Supabase projects; pause is free-tier only, and the only way around it was a plan downgrade that would have hit every other project in the account. Nothing was changed, but the owner chose an option that did not exist. Verify the precondition first, then offer. (2026-10-10)

## Samarbete och adminyta (binding, 2026-10-11)

- *Ersatt 2026-10-18: Kommandobryggan körs på Vercel, `project-zeus-sites-admin.vercel.app`, och Sites-kopian är avvecklad.* Ägarens beslut 2026-10-11: Kommandobryggan i ChatGPT Sites (`zeus-kommandobryggan.superisle32.chatgpt.site`, källa i `sites-admin/`) är adminytan och platsen för beslut. Den ersätter `project-zeus-admin.vercel.app` i den rollen. Vercel-adminen (`admin/`) låses när Kommandobryggan klarar allt den klarar; fram till dess testas båda sidorna.
- *Ersatt av kanon 2026-12-01 i AGENTS.md: Claude och Codex bygger, ChatGPT samordnar strategiskt.* ChatGPT och Claude bygger Zeus tillsammans: ChatGPT sköter adminytan och molnagenten, Claude sköter kod, tester och migrationer, Board OS föreslår och ägaren godkänner. Rollerna och passloggen finns i `docs/SAMARBETE.md`, som läses i början av varje pass och fylls i innan passet avslutas.
- Den enda sanningen är GitHub `main` och Supabase `zxxxmxrhvhxpvgqebqhb`. Det som bara finns i en chatt, en Site eller en lokal kopia gäller inte förrän det ligger där.
- En exekverare: när molnagenten går live stängs den lokala workern av (nödstopp + `uninstall-autostart.bat`). Två exekverare mot samma kö är just felet c7d65f2 rättade på en maskin; samma worker-id på två ställen skulle dessutom få `recover_interrupted_tasks` att lägga tillbaka den andras pågående uppdrag.
- Ingen service_role i en webbsida. Taken och grindarna ligger kvar som databastriggers, aldrig som sidlogik.
- Kontroll 2026-10-11: ingen kod förutsätter Vercel-adminen. Workern och agenten länkar inte till någon adminadress (mejlnotiserna togs bort i renodlingen), inloggningslänken använder sidans egen adress (`window.location.href`) och Kommandobryggan använder lösenordsinloggning. Det som pekade på Vercel var dokumentation (OPERATIONS.md) och Supabase Auth-inställningen Site URL/Redirect URL, som ska flyttas till Kommandobryggan när Vercel-adminen låses. Luckan som fanns: admintesterna körde bara mot `admin/index.html`; nu körs de mot båda sidorna.

## Elprisjämförelse (binding, 2026-10-11)

- Ägarbeslut 2026-10-11: publiceringsmandat bara för elprissajten. Den dagliga uppdateringen publiceras utan att fråga ägaren; ändringar i kod, mallar, granskningsregler och projektregler kräver hans klick. Den automatiska publiceringen (`.github/workflows/elpris-publicera.yml`) får bara skriva `products/elprisjamforelse/published/` och vägrar committa något annat.
- Refraim AB används inte i det här projektet, varken för konton, avtal eller på sajten. `products/elprisjamforelse/tests/test_regler.py` stoppar namnet i källkod och byggda sidor; bara regeltexten i produktens README får nämna det.
- Ingen domän och ingen affiliate tills nytt beslut. Sajten går på Vercels gratisadress. Målet "första provisionskronan" i portföljen gäller inte förrän en ny intäktsmodell är beslutad (beslutsloggen 2026-10-11).
- Molnbyggare går på UTC: datumet för "i dag" måste räknas i Europe/Stockholm (`run.stockholm_today`), annars visar nattbygget gårdagen.
- Vercel-kopplingen i Claude-sessionen ser teamet men varken listar, läser eller skapar projekt (list = 0, get = 404, create = 403). Vercel-projekt skapas därför av ägaren i Vercels gränssnitt.
- AI-texten är avstängd i den automatiska publiceringen tills nyckeln ligger i GitHub-hemligheterna och kostnaden räknas in i budgetliggaren. API-kostnad utanför liggaren skulle kringgå det samlade 500 kr-taket (*ersatt 2026-11-08: totaltaket är 5 000 kr i månaden*).

## Honesty rule (binding)

- Do NOT default to "great idea!". Be the verifier: name the real downside, the ToS/ban risk, the security blast radius, and the cheaper/safer alternative BEFORE building. The user explicitly asked for this (2026-08-22) after noticing over-agreeableness. Agreeing to a risky ask without flagging it is a failure, not helpfulness.
- "No limitations" is the ask to push back on hardest: unrestricted access + remote/goal input = the maximum prompt-injection blast radius. Grow capability incrementally behind the approval/allowlist gates; that is what makes unattended running safe, not friction.
- Social-platform automation (e.g. Instagram) violates most platforms' ToS and automated actions risk account bans/shutdown. Research + strategy + drafting are safe; automated posting/following/liking is not. Always say this plainly.

## New lessons
- 2026-12-13 (#1529, 26fb75f6, kommentar 7676663934). Kör 448 efter 433 i samma slutprov. Kontrollera även att 433:s beteende består och att återställningen ger samma schema.
- Renodlingen (1c2ab23) tog bort blocket som satte run_model/run_effort i run_task men lämnade användningarna kvar. NameError i except-grenen dödade workern vid varje uppdrag; inget test körde run_task. Nu: modellen sätts för alla körningar, huvudloopen fångar fel per uppdrag, RunTaskEndToEnd-testet kör run_task med stubbad agent, och recover_interrupted_tasks lägger tillbaka ett avbrutet uppdrag en gång. Kör pyflakes på worker/agent/safety efter varje större borttagning. (2026-10-11)

- SECURITY HOLE found in first live run_shell task (2026-08-22): the agent
  bypassed the run_shell approval gate by opening a PowerShell window and
  TYPING the command via type_text + Enter. That means "gated terminal" was
  an illusion — arbitrary execution with no approval. FIX: safety_v2 now
  BLOCKS type_text into any terminal/console window (TERMINAL_WINDOW_MARKERS:
  powershell, cmd, kommandotolk, windows terminal, bash, wsl, the worker's
  own console, ...); SYSTEM_INSTRUCTIONS force run_shell for all commands.
  Unit-tested. Lesson: gating a tool isn't enough if another tool (typing)
  can reach the same capability — close every path to the capability, not
  just the named one.

- run_shell added 2026-08-22 (user chose "allowlist" tier): safe_v2 classifies shell — allowlist prefix + no metacharacters => GREEN (runs directly); secrets/protection markers => BLOCKED (never, even with approval); everything else => RED (owner approves in admin). Allowlist configurable via SHELL_ALLOWLIST env var. Unit-tested 11/11. The user CLI (admin_cli.py/zeus.bat) was removed — user confirmed the admin page is their only interface. (2026-08-22)

(Append here, dated. Move into a section above when a pattern is clear.)

- The project is named **Project Zeus** (user decision, 2026-08-22; formerly DesktopAgent). GitHub repo: `Carneteg/Project-Zeus` (private then; *public since 2026-12-09*). Frozen v1.0 files keep their internal DesktopAgent naming — never rename verified files in place.
- Always verify a target repo is empty AND private before pushing — the name `Project-Zeus` briefly pointed at the old public Pulskoll repo during setup. (2026-08-22)
- v1.1 transport verified end-to-end 2026-08-22: heartbeat, claim→done_test in seconds, kill switch blocks claiming while disabled and resumes cleanly.
- v1.2 built 2026-08-22: `safety_v2.py` (semantic gate), `desktop_agent_v1_2.py` (goal-as-data, injected approval_handler + abort_check), `worker_v1_2.py` (live execution, kill switch checked between every step, async approvals via agent_approvals/waiting_approval). Semantic gate unit-tested (10/10 classifications; RED honors approve/deny). This is a NEW file set — the v1.0 frozen files are untouched.
- The v1.2 worker needs the FULL requirements.txt (it imports the agent → mss/pyautogui/pywinauto/openai), not just requirements-worker.txt. (2026-08-22)
- agent_tasks/agent_events have no ON DELETE CASCADE — delete events before tasks when cleaning up. (2026-08-22)
- Admin frontend must use anon key + RLS policies for authenticated users; service-role key never goes in a frontend. (2026-08-22)
- Admin built 2026-08-22: `admin/index.html` (magic-link auth, kill switch, approval queue, task enqueue/cancel). RLS policies (migrations 005-006) gate all four tables to `is_admin()` = the owner's email; worker (service role) bypasses RLS, anon gets nothing. Deployed to Vercel project `project-zeus-admin` (team tobiascarneteg-5898s-projects).
- Publishable key `sb_publishable_N0Whk7UaDZUhO21G96k8yg_PADS2-SX` is safe to embed in the frontend — RLS enforces access, not key secrecy. Only the service-role key is sensitive. (2026-08-22)
- The Vercel MCP deploy token can CREATE deployments but not read them back (list_deployments 403, get_deployment 404). Verify deploy status from the user's browser / Vercel dashboard, not via the MCP read tools. (2026-08-22)
- Supabase magic-link auth requires the deployed URL added under Auth → URL Configuration (Site URL + Redirect URLs), or the login link won't return to the app. User must do this in the dashboard. (2026-08-22)
- Admin page: added password login (signInWithPassword) alongside magic link — more reliable than email delivery for a single admin. Password input needed adding to the CSS input selector. (2026-08-22)
- Owner strongly prefers NOT using PowerShell/cmd. Do all GitHub/Supabase/Vercel changes directly via integrations; minimize local steps. The ONE irreducible local step is starting the worker (it must run on the Windows PC it controls). Added .env loader (no dependency) + setup-once.bat + start-worker.bat so the owner never types env vars or commands — double-click only. See OPERATIONS.md. (2026-08-22)
- A goal enqueued in agent_tasks addressed to Claude (a build request), not a desktop action, is not for the worker — the worker only controls the Windows desktop. Interpret intent: handle it directly, cancel the task with a note. (2026-08-22)
- Vercel MCP deploy token: could create the FIRST deployment but a later redeploy returned 403 "no permission to create a Production Deployment". Prefer connecting the GitHub repo to Vercel for git-push auto-deploy instead of relying on the MCP deploy token. (2026-08-22)
- .env pitfall: the real key was never saved — .env still held the placeholder `paste-...here` (length 32). Cause: Notepad "Save As" can write .env.txt, leaving .env untouched. Fix: open the existing .env and Ctrl+S (not Save As); the worker now prints a safe diagnostic (project ref, key type, length, first6/last4) so a placeholder/wrong/truncated key is obvious. (2026-08-22)
- FIRST live run found a real safety gap (2026-08-22): on this PC `notepad.exe` launches Notepad++ which had `.env` and `API Key.txt` open in tabs; the agent focused and typed test text into `API Key.txt` (unsaved). The v1 source-protection list did NOT include secret-file names. The independent verifier CORRECTLY refused to accept completion ("typing into an existing .env / API Key.txt document") — the verification layer worked and prevented a false success. Nothing was saved to disk.
  Fix applied: safety_v2 now BLOCKS type_text/browser_fill when the active window matches SENSITIVE_DOCUMENT_MARKERS (.env, api key, secret, token, .pem, private key, ...) or PROTECTED_SOURCE_MARKERS; credential markers extended to api key/secret/token; the agent's type_text mirrors the same lists (imported from safety_v2 so they never drift); SYSTEM_INSTRUCTIONS now forbid typing into any existing named document (only new/blank). Gate unit-tested. (2026-08-22)
- Lesson for testing on a real desktop: the agent types into whatever window is focused. Before a live typing test, close sensitive tabs in the editor, or the run will (now safely) refuse. Consider adding a real-blank-Notepad launch path rather than relying on notepad.exe (remapped to Notepad++ here). (2026-08-22)
- SECOND live run: safety fix + new-blank-doc instruction worked (agent avoided the .env tab, typed into a blank tab). But the document showed "Hello frn Project Zeus" — pyautogui.write() DROPS non-ASCII (å/ä/ö). Status bar confirmed 22 chars vs 23. The verifier correctly kept rejecting "omits the å in från", the agent flailed retyping (same bug each time) and hit MAX_STEPS -> failed. Root cause = the typing engine, not the logic. (2026-08-22)
- FIX: type_text now inserts text via the clipboard (pyperclip.copy + Ctrl+V), restoring the previous clipboard after. Non-ASCII is now exact. For non-ASCII text we NEVER fall back to pyautogui.write (it would silently drop å/ä/ö and look successful). browser_fill was already fine (Playwright handles Unicode). (2026-08-22)
- The verifier's exact-text strictness is a feature, not a bug: it caught a real one-character defect (missing å) that a lax check would have passed. Keep it strict. (2026-08-22)
- Windows console QuickEdit gotcha: clicking INSIDE the worker's cmd window pauses the process (heartbeat goes stale, tasks stop being claimed) until a key is pressed — looks like a crash but it's frozen. Symptom seen repeatedly: worker "alive" then stale within ~1 min, task stuck pending, no claimed/running row. Immediate unfreeze: click the title bar and press Esc/Enter. Durable fix added: worker calls disable_quickedit() at startup (ctypes SetConsoleMode). (2026-08-22)
- Running old code after a push: the worker runs whatever was on disk when it STARTED. update.bat pulls to disk but a still-running worker keeps old code in memory — must fully close the worker window and start-worker.bat again. Confirm the running version by a code-visible signal (e.g. the "via clipboard" suffix in the type_text result). Also watch for MULTIPLE worker windows from repeated launches; close all but one. (2026-08-22)
- Admin deployed + git-connected 2026-08-22: Vercel project `project-zeus-admin` connected to Carneteg/Project-Zeus (Root Directory `admin`), live at https://project-zeus-admin.vercel.app, auto-deploys on push. Gotcha: Root Directory must be set BEFORE the first deploy or the base URL 404s and the page sits under /admin/ — fixed by setting Root Directory=admin then Redeploy. Password login works with no Supabase URL config (signInWithPassword needs no redirect). (2026-08-22)
- Fully hands-off local setup: install-autostart.bat drops a launcher in the Windows Startup folder so the worker starts minimized at every login; the user then only uses the admin web page. (2026-08-22)
- ✅ v1.2 PROVEN END-TO-END 2026-08-22 14:14 UTC: task 2d9fa0cc "Öppna ett nytt tomt dokument i Anteckningar och skriv exakt: Hello från Project Zeus" reached `completed`. type_text used clipboard ("via clipboard"), the document contained exactly "Hello från Project Zeus" (23 tecken, å intact), and the independent verifier accepted with UIA + status-bar evidence. Full remote loop works: admin/SQL enqueue → atomic claim → live desktop control → semantic safety gate → independent verification → status write. The agent still spends extra steps re-verifying (opened a couple of tabs) but converges; acceptable. (2026-08-22)
- Verifier loop burns API budget on non-state-changing tasks (2026-08-23): a read-only probe ("look at the screen and answer 3 questions") could NEVER pass the strict verifier — it demands recorded tool-result evidence for a "state" that a report doesn't change — so it looped to MAX_STEPS, spending a gpt-5.4 vision call + a verifier call every step. Same failure had already killed a background-server task ("Maximum 32 steps reached"). TWO fixes in desktop_agent_v1_2.py: (A) MAX_VERIFY_ATTEMPTS=3 — after 3 rejected finish_task attempts the run returns status `verification_failed` with the agent summary + feedback instead of looping; (B) the verifier now treats OBSERVATION-ONLY goals (look/read/inspect/report/answer, with no create/type/save/send/buy/install/delete) as complete when the summary directly answers the goal, keeping the strict bar only for state-changing goals. Requires the owner to pull (update.bat) + restart the worker for it to take effect. (2026-08-23)
- run_shell wedges the worker when it launches a detached background process (2026-08-23): `subprocess.run(capture_output=True, timeout=...)` can hang forever because the detached grandchild keeps the captured stdout pipe open, so the timeout never fires. Background servers must be started without capturing output, or not through run_shell at all. (Original note, from a project outside Zeus: `archive/andra-projekt/spelprojekt-2026-08.md`.)
- A tool enum without the needed value makes the agent pick the nearest allowed one (2026-08-23): press_key had no F5, so "press F5" became Enter and the step looped. A tool must offer what the task needs, or refuse clearly; never let the model approximate an action. (Same archive.)

- 2026-10-11: Owner requested a private Zeus administration Site and automatic updates. Sites is an authorized Zeus deployment surface; mirror its static source under sites-admin/. It controls the existing Zeus worker, not the current ChatGPT session. Keep owner RLS, approval gates and Supabase scope unchanged. Never copy .env. See docs/SITES_ADMIN.md.
- 2026-10-11: Worker update checks must run only between tasks while enabled, pin origin to Carneteg/Project-Zeus and branch main, reject dirty/diverged trees and dependency changes, validate Python syntax, then fast-forward and replace the process. Never git checkout/reset away local work. Initial activation requires one restart of the pre-update worker. Ten mocked tests cover these boundaries; Windows restart not live-verified.
- 2026-10-11: Auth refresh events must clear prior polling timers. Defer boot outside onAuthStateChange to avoid SDK auth-lock deadlocks. Hide the app on logout, check is_admin before rendering, and disable submit while an insert is in flight. DOM-ID, parse and mocked lifecycle tests cover the private Sites UI; browser QA was unavailable.
- 2026-10-11, ChatGPT: Sites deployment URL is https://zeus-kommandobrygga.superisle32.chatgpt.site (without a final n). Existing documentation spells it differently; use the exact Sites-returned URL in Supabase Auth redirect allowlists. Magic link was hidden in the page; expose it and use shouldCreateUser=false. Owner account is confirmed, email auth enabled. Browser end-to-end sign-in and Auth redirect configuration remain unverified until dashboard access.
- 2026-10-11, ChatGPT: Current claim_next_task has no worker.enabled/single-executor check. GitHub workflow concurrency does not exclude the Windows worker. Claude must enforce the owner-decided single executor atomically in the database before cloud takeover; do not substitute client-side budget caps. Draft cloud review PR #1 is not live.
- 2026-10-11, ChatGPT: Uploaded multiworkspace spec is recorded in docs/MULTIPROJEKT_SPEC.md. Do not assume listed model names are public API IDs or subscription agents have programmatic quota/dispatch APIs. Verify provider contracts and pricing before enabling routing. Missing workspace_id, missing budget and failed budget reservation must fail closed via the reviewed database/router contract.

- 2026-10-11, ChatGPT: Kommandobryggans v2-fält får bara skriva när zeus_contract_version annonserar v2. Testa exakta scheman, workspace-filter, oklar kvittens, versionskonflikt och logout före privat publicering. Registry-status sites=byggd kräver samtidig checksummeändring. Ett modellås med max 90 i backend strider mot Tobias 30-dagarsregel; klientvalidering ersätter aldrig databasspärren. Bygguppdrag med status ny är köade, inte skapade GitHub-ärenden.

- 2026-10-11, ChatGPT: Idéresearch ska skilja verifierade efterfrågesignaler/priser från antagna kundantal och vinst. Redovisa moms, avgifter, gemensamma kostnader, ägartid och nollförsäljningsrisk; scenarier är aldrig verifierad intäkt. För Zeus-portföljen är docs/ideer/chatgpt-2026-10.md endast beslutsunderlag: inga tester/byggen är godkända, och större portföljkostnad kräver ägarbeslut inom databasens budget-/arbetsyteregler. Kontrollera återförsäljningsvillkor: UptimeRobot får inte användas som ompaketerad egen monitoringtjänst utan särskilt avtal.
- 2026-10-12, Claude: the worker's auto-update decoded `git show` with the Windows code page (cp1252), and `ast.parse` then failed on an emoji in a changed file (`tests/test_board_os.py`). The update was blocked with `validation_or_git_failed`, and the PC kept running old code without anyone noticing. Now the worker decodes git output as UTF-8, `tests/test_auto_update.py` checks it, and `RepoFilesDecode` keeps every tracked .py file cp1252-decodable, because older workers in the field still validate new code that way. After every worker push, check that `agent_workers.version` changed and look for `code_update_blocked` in `agent_events`; never assume the update went out.
- 2026-10-12, Claude: the Supabase connection (MCP) timed out on `apply_migration` three times for 047. Nothing was applied, and nothing was left running. The cause was the self-test in the same file: it contained a real `delete from` (rolled back, but still a delete). The connection asks for a confirmation that never arrives, the same pattern as 039. Fix: the schema goes in one migration and the self-test in its own (047 and 048), and the self-test checks the owner's delete right with `has_table_privilege` plus `pg_policies` instead of deleting a row. After a timeout, always check `supabase_migrations.schema_migrations` and the objects before retrying.


- 2026-10-12, ChatGPT: Vid rebase av nyckelkontrollen, bevara main:s nya leverantörslogik och återlägg bara transportändringen. Synka inbäddade scheman exakt från contracts; testa Mistral både tillåten och förbjuden i arbetsytan och bas_url mot serverns värdmönster. Grön CI ska gälla PR:ns sista commit; review-only innebär ingen merge, publicering eller återstart av synkningen.

- 2026-10-12, ChatGPT: Molnadaptern ska stoppas före registrering tills ny granskning är godkänd. Förnya låset med 042, gör förlorat lås beständigt under uppdraget, stoppa hjärtslagstråden före release i finally och hantera checkpointfel separat från uppdragets terminalstatus. Låt en kort, projektisolerad brief ersätta blandad historik; begränsa checkpointstorlek per uppdrag och hoppa över konflikter per fil med ägarhändelse.

- 2026-10-12, ChatGPT: Felköåtgärder använder zeus_felko_atgard, inte direkt task-update. Lås båda åtgärderna per uppdrag under anropet och efter oklar kvittens; uppdatera verifierad felkö före nytt försök. Filtrera arbetsyta i frågan och renderingen. Kontrakt v2 betyder inte att 039 är i drift: Ångra måste ha en separat migrationsspärr i både knapp och anropsväg.

- 2026-10-12, ChatGPT: Bekräfta publicering med Sites terminalstatus och exakt version/källcommit, inte en tidigare passloggs antagande. Separera publiceringskvittot från inloggad UI-verifiering. Vid publicering av en exakt godkänd källa ska en upptäckt avvikelse i SITE_BUILD dokumenteras för separat fix, inte ändras tyst.

- 2026-10-12, ChatGPT: Vid UI-förenkling, bevara DOM-ID:n och data-setting-fält bakom Avancerat så befintliga ägarspärrar fortsätter gälla. Testa hela JavaScript-modulens syntax samt navigationens gamla ankarlänkar. Visa saknade driftvärden som okända; en tidslogg med osäker kvittens får inte skickas om automatiskt. SITE_BUILD och version.json måste alltid följa samma release.

- 2026-10-12, Tobias/ChatGPT: docs/ZEUS-UPPDRAG.md v1.0 ersätter äldre, motstridiga uppdrag: Zeus levererar ägarens beställningar, väljer prisvärda modeller och kräver godkänd rådsutvärdering före bygge. Egen idéjakt, bevakning och självstart ska upphöra. Ändringslistan B1–B12 väntar på Tobias godkännande; ingen ändring i drift, scheman eller migrationer görs före det. En dokumentationscommit är inte tillstånd att genomföra listan.

- 2026-10-12, Tobias/ChatGPT: ZEUS-UPPDRAG v1.1 godkänner särskilt avslut av Beslutsacceleratorn med historik kvar och 500 kr/mån för hela Zeus (*ersatt 2026-11-08: totaltaket är 5 000 kr i månaden*). Projektbudget standard 0, summa högst 500. B1–B12 väntar separat. Förslagsrutan ska utvärdera med skills och ronder, sedan The boards slutbedömning och Tobias bygggodkännande; extern The board är inte Board OS. En klientkontroll ersätter aldrig atomisk summaspärr i databasen.

- 2026-10-12 kl. 16:54, Tobias/ChatGPT: ZEUS-UPPDRAG v1.2 supersedes earlier B1–B12 freezes: all twelve are approved, but not completed. For any production SQL that removes/overwrites data (DROP, DELETE, TRUNCATE, UPDATE without WHERE), first show the exact SQL, test on a Supabase branch, perform/report a dry run, THEN obtain explicit owner production approval. A WHERE clause is not a blanket exception for overwriting data. Do not confuse the B approval with that final SQL approval. Keep Claude backend/contract ownership and version-bound owner building approval. Weekly memo and board-cycle schedules are disabled and verified; dispatcher/mandate restrictions remain to implement.

- 2026-10-12, Claude: Tobias förtydligade uppdraget (v1.3): Zeus får föreslå och själv utreda idéer inom 500 kr-taket (*ersatt 2026-11-08: totaltaket är 5 000 kr i månaden*), men aldrig själv starta projekt eller bygge. Läs alltid senaste ZEUS-UPPDRAG.md innan B-arbete; ChatGPT och Claude får ägarens svar i olika chattar, så stäm av versionen och skriv in svaret i uppdraget samma pass.

- 2026-10-12, ChatGPT: Skills ska visas från hela zeus_rad_katalog med metadata och tillgänglighet, inte ersättas av knappen Styrelsemöte. Visa Domaren efter expertskills och separat The board sist. Extern The board är inte Domaren/Board OS; markera ej ansluten överlämning ärligt och starta inget genom en läsvy. Bevara senaste ZEUS-UPPDRAG v1.3 vid samtidiga Claude-ändringar.

- 2026-10-12, ChatGPT: Översiktens Senaste resultat ska visa kort projekttitel, svensk status och max två rader sammanfattning; fulla agentinstruktioner/fel ligger i inbyggda detaljer. Bevara öppna detaljer vid polling och all fulltext utan dataskrivning. En screenshot måste styra vilket UI-avsnitt som förenklas.

- 2026-10-12, ChatGPT: Översiktens framdrift följer beställning, utvärdering, godkännande, leverans och budget. Använd faktisk zeus_rad_status och samlad Zeus-budget; saknade beställnings-/godkännande-/leveranskontrakt ska stå ännu inte anslutna. Ett avslutat råd eller completed i agentkön är inte automatiskt bygggodkännande/verifierad leverans. Gamla ekonomiska grindar får inte visa framdrift eller tolka utebliven tidslogg som uppnått mål.

- 2026-10-12, ChatGPT: När en staplad PR:s bas har införlivats manuellt i main, slå ihop aktuell main med två föräldrar och rikta PR:en mot main. Behåll båda sidors passanteckningar, räkna om checksumman från den sammanslagna registerfilens exakta byte och kontrollera CI på slutcommitten. GitHub kan visa en manuellt införlivad PR som öppen; commit-historiken och PR-statusen måste därför jämföras.

- 2026-10-13, ChatGPT: Förslag ska skapa råd via zeus_rad_starta med ägarens valda, aktiva expertskills; inte vanliga exekveringsuppdrag. Visa alla skillnamn kompakt, full beskrivning i details och extern The board sist. Oklar kvittens från en icke-idempotent RPC låser omförsök tills ägaren granskat rådlistan; sena svar efter logout ignoreras. Ett lyckat svar får inte göras oklart av misslyckad statusläsning.
- 2026-10-13, ChatGPT: Synlig-vy-polling får läsa driftmetadata utan att återskapa inställningsformulär, tappa drafts eller skillval. Visa kontaktstatus ärligt för separat cachade inställningar. Dialoger behöver semantik, Tab-fälla, Escape och fokusåterställning. DOM-ID-kontrollen får inte räkna data-task-id som id. Behåll senaste ägarundantaget för Zeus-utveckling, men aktivera inte nya byggknappar före backendmigrationsspärrarna.

- 2026-10-13, ChatGPT: Exakt kostnadsredovisning följer zeus_manad_kostnad, inte summering av både routerlogg och task.cost_sek. ANY växelrad för task_id utesluter taskens aggregat, även hoppad rad/annan månad. Visa reserverat och godkända köp separat från förbrukat, räkna betalda fel och bevara avslutade projekts kostnader. Äldre loggar saknar modell och har två decimaler; gissa inte mer precision.
- 2026-10-13, ChatGPT: Använd fasta 1/10 000-kr-enheter för belopp, Stockholm/DST-gränser för månaden, full paginering med exact count och faktiskt returnerad sidlängd. En nekad/ofullständig källa ger okänd total. Stäm av aktuell budgetbelastning mot board_budget_status och visa avvikelse; systemlogg är inte verifierad bankbetalning. Logoutsvar och föråldrade månadsläsningar ska ignoreras.
- 2026-10-18, Claude: **GitHub-repon som Tobias nämner är verktyg för Zeus, inte affärsidéer, om han inte säger annat.** Den dagliga GitHub-bevakningen (075) gjorde affärsidéer av åtta repon som Tobias ville installera och använda i Zeus; sex idékort fick avslås. Fråga alltid vilket flöde som avses (verktyg för Zeus, komponent i ett kundprojekt eller affärsidé) innan en bevakning eller ett flöde byggs. Verktyg bedöms skriftligt (licens, säkerhet, överlapp med växeln/exekveraren, kostnad) och installeras bara efter Tobias klick. Se `docs/verktyg/GITHUB-VERKTYG-BEDOMNING.md`.

## 2026-10-18: överlämningar, beroenden och citattecken

- **Ett nytt beroende stoppar datorns självuppdatering.** En rad i
  `requirements-worker.txt` ger `code_update_blocked: dependencies_changed`.
  Workern står då kvar på gammal kod tills Tobias kör `update.bat`. pypdf
  (9f81266) gjorde att två riktiga idéunderlag misslyckades. Säg det i samma
  meddelande som pushen, och kontrollera `zeus_driftstatus()` innan du säger
  "klart".
- **Kommandobryggan kan visa kod som inte finns på main.** Sites
  publicerades från en öppen PR (#9) med en workerändring som väntade på
  granskning i SAMARBETE. Överlämningar står nu i `docs/OVERLAMNING.md`, och
  publicering sker bara från main.
- **Kontraktstestet såg bara dubbla citattecken.** `sb.rpc('…')` och
  `.from('…')` kontrollerades aldrig. Skärpningen hittade `zeus_driftstatus`,
  som saknades i `sites-access.json`. Testa båda citattyperna och konstanter.
- **Självtester får inte bero på driftens läge.** Tak som testet sätter
  (`ide.github_per_dag`, `ide.underlag_per_dygn`) räknar också riktiga rader.
  Sätt taket till det riktiga antalet plus testets behov inom det block som
  rullas tillbaka (112, 113).
- **Workerns git-miljö måste klara sig utan global identitet.** CI-maskinen
  och molnexekveraren har ingen `user.name`/`user.email`. `projekt.push` körde
  `git rebase` utan identitet, och CI var rött (4130576) medan allt var grönt
  lokalt, där det finns en global konfiguration. `leverans.Leverans.env` har
  nu `GIT_AUTHOR_*` och `GIT_COMMITTER_*`, och `tests/test_projekt.py` körs
  med tom global git-konfiguration. Kontrollera CI-körningen efter varje
  push; lokalt grönt räcker inte.
- **Inbäddade kopior av kontrakt glider isär.** Kommandobryggan bar egna
  kopior av JSON-scheman. När kontraktet fick leverantören `vercel` (081)
  nekade sidan en Vercel-nyckel som backenden tog emot. Ingen såg det,
  eftersom klienttestet som jämför kopiorna hade varit rött sedan PR #8 av
  helt andra skäl (inaktuella attrapper). Ett rött test som ingen äger döljer
  nya fel. Synka kopiorna ur `contracts/` vid varje kontraktsändring, och på
  sikt genereras de vid bygget.
- **Kommandobryggan byggs från `sites-admin/src/`** (2026-10-18). Redigera
  `src/` och kör `node sites-admin/build.mjs`; CI nekar en `index.html` som
  inte är byggd. Uppdelningen gjordes med byte-identisk utdata som bevis på
  att ingenting ändrades i drift. Det är rätt sätt att flytta stora filer.


- 2026-10-19, Codex: I ett produktmonorepo ska publiceringens fil-, byte- och lägeskontroller omfatta hela den egna produkten, inte dess grannar. Diffkontrollen ska fortfarande omfatta hela repot för att stoppa sidoprojektsändringar. Dimensionera också Git-metadatans bytegräns efter maximal filräkning och sökvägslängd. Prova med riktiga bundles, befintliga länkar och tjänstenycklar; publika nycklar är kontrollfall. Credentialskanning är bara en heuristik.


- 2026-10-19, Codex: En publiceringscontroller ska föra vidare samma frysta paket som validerades. Nät-/RPC-exceptions kan bära hemligheter och ska ersättas av fasta felmeddelanden. Oklart push- eller kvittoutfall kräver fjärravstämning och idempotent DB-kvitto, inte blind ompush eller gissat misslyckande. Pushkvitto är inte verifierad preview eller completed. Bevisa detta med riktiga Git-bundles och simulerade transportfel före live-adaptrar.


- 2026-10-19, Codex: Pending är inte ett fullständigt återhämtningsflöde. En avstämd saknad ref efter pushar måste kunna nå en ny DB-grind; oklar måste kunna nå slutstatus och frigöra det aktiva indexet. Transportosäkerhet ska däremot aldrig förväxlas med bekräftat saknad ref. Klassificera SQL-spärr separat från transportfel i betrodd adapter.

- 2026-10-19, Codex: Preview-infrastrukturfel (saknad betrodd lookup/deploymentbindning eller API-åtkomst) får inte förbruka produktens omförsök. Håll en lease åt gången och ge alla transportadaptrar ändliga timeouter. Verifiera kanonisk deploymentadress mot autentiserade metadata; sidan får aldrig skapa sitt eget commitbevis. Separera Vercel-token från produktens GET. DNS måste tidsbegränsas och IP-pinnas fram till TLS-anslutningen för att undvika omuppslag efter SSRF-kontroll.

- 2026-10-19, Codex: Kontrollera när en återförsöksräknare faktiskt ökar. I 135 sker det vid lease, så uteblivet resultat betyder inte ett kostnadsfritt försök. Dokumentera gap mellan publicerad och registrerad och gör deploymentbindningen beständig innan workflowaktivering. En RPC-adapter ska ha fast projektorigin, explicit funktions-/argumentlista och inga automatiska retries vid oklart mutationsutfall; använd DB:s idempotens och sanitiserade spärrfel.


- 2026-10-19, Codex: Vercels deploymentlista är kandidatsökning, inte slutbevis. Begränsa och fullfölj pagineringen, neka tvetydighet och kontrollera v13:s repo-ID, gren, commit, projekt, rootDirectory och previewtarget. Returnera aldrig rå ägarmetadata; den kan innehålla miljövärden. Spara en oföränderlig deploymentbindning atomiskt i kontrollplanet före registrering och återanvänd den vid oklar kvittens; en återstart får inte välja en ny adress.

- 2026-10-19, Codex: Obemannade utvecklingspass ska utgå från beständigt GitHub-läge, inte en öppen webbläsare. Skilj aktiverat schema från verifierad körning och från driftsatt byggkedja. Spara återstående arbete och faktisk teststatus innan varje pass slutar.

- 2026-10-19, Codex/Tobias: Obemannat projekt är färdigt först när alla låsta krav och obligatoriska integrationer verifierats; preview ensam räcker inte. Skapa saknade API/MCP/OAuth-behov idempotent som projektbundna metadata med tom säker platshållare, aldrig falska Vault-nycklar. Återanvänd sparad åtkomst, skilj sparad från verifierad och återuppta rätt checkpoint efter lösning. Blockera bara beroende steg, men aldrig slutkvittera med saknad obligatorisk integration.

- 2026-10-19, Codex: Vid integrationsstädning jämför äldre PR-head mot main innan stängning; en manuellt införlivad eller staplad PR kan vara öppen trots ahead0. Bevara unik gammal arbetskod på separat recoverygren, inte ovanpå aktuell runtime. Samla en redan staplad komponentkedja i topp-PR med bevarad historik och omgranska samlad diff; ny main-synk kräver nya CI-resultat. Arkivera hela dagar ordagrant vid SAMARBETE-gränsen i stället för att höja testgränsen.



- 2026-10-19, ChatGPT: Lagra externa källreferenser som låsta URL/SHA/licensmetadata, inte som gitlinks i Zeus. Molnbyggkedjans sandlåda granskar hela committrädet och nekar undermoduler före extraktion; även en dokumentationsreferens som undermodul skulle stoppa framtida självbyggen. Bevara tidigare kopplingar i referensregistret och Git-historiken, och försvaga inte exportkontrollen för att få in referenser.

- 2026-10-19, ChatGPT: Läs projektets effektiva byggbudget med `zeus_projekt_bygg_budget` även i sista molnpubliceringsgrinden. Mandatet är oföränderligt och saknar ägarens senare godkända höjningar; jämförelse direkt mot mandatets budget blockerar giltiga byggen. Pröva höjd budget med både förbrukning under och över det nya taket.

- 2026-10-19, Codex: Kombinera timeout och ägarbyte i samma regression. En timeouthelper som bara prövar status='running' kan skriva över en efterträdares uppgift även om hamta/kontrollera annars har ägarkontroll. Begränsa själva UPDATE med det parkerade byggets publicerar_worker (eller oägt), och jämför hela uppgiftsraden efter hamta, kontrollera och svep. Behåll positiva timeoutfall för ursprunglig/oägd körning.

- 2026-10-20, Codex: Efter CAS av deploymentpin ska den auktoritativa vinnaren alltid återläsas, också vid lyckat svar. Vid förlorad kvittens gör en enda läsning, aldrig blind omskrivning. Validera samma ursprungliga build/task/run/attempt och fencingversion före observation; pinna om inte efter processomstart. Porttester med simulerad DB är inte verifierad beständig backend.

- 2026-10-20, Codex: Ett stabilt worker-id är inte en processidentitet. Bind deploymentleasen även till aktuell workflow-run/attempt, skild från originalbyggets identitet; öka fence vid utgång/övertagande och neka äldre workflowidentiteter att återta låset. Testa den gamla körningen efter att även efterträdarens lease gått ut, och bevisa samtidigt att en giltig ny fence fortfarande fungerar.


- 2026-10-20, Codex: När publicering och checkpointregistrering kopplas ihop ska båda kontrollplanens poster bindas till samma original-build/task/run/attempt och samma commit/ref innan deploymentmetadata hämtas. Registrering är inte verifierad leverans. Förlorad push- eller DB-kvittens ska bevisas över hela sammansättningen med riktig lokal Git och separerade, syntetiska transportnycklar.

- 2026-10-20, Codex: Koppla aldrig publicering till manifestets påstådda typ/slug/filpolicy. 134hamta ger paketidentitet men ingen komplett publiceringssnapshot, och byggtabellens service_role-SELECT är avsiktligt återkallad. Använd minsta granskade snapshot-/binding-RPC, inte tabellgrant. Bind kvalitetsgranskningen till samma commit; ett trejobbsprov med simulerad DB/Vercel måste alltid märkas synthetic/live_delivery:false och får inte räknas som skarp projektleverans.

- 2026-10-20, Codex: run_visual använder bara visual_image_tag och bygger inte avbilden. Varje ny separat testrunner måste köra betrodd build_visual_image före någon genererad kod; annars ger Docker125 och publiceringen ska fortsatt stoppas. Bevara röd kvalitetsgrind och kör om hela trejobbsprovet efter rättning.


### 2026-10-20 — 137 installerad och exakt klientkontrakt

137 mergad via #81 (2967a447), installerad version20261020050937. Käll-/drifthash61d73d3fce7df80fe3a8f371b909c1318064c2392437f5992c363b9e627ecf6a matchar;12/12 liveprov, inga testrader, inga direkta service_role-läsgrant. Säkerhetsrapport4/70/1; enda nya SECURITY DEFINER är ägarfunktionen för filpolicy. Varaktigt kvitto i docs/cloud/137-DRIFT-20261020.md. #75 mergad av Claude17b8395, #78 mergad77be5ac.

#80 ansluter nu137:s exakta läsportar, matchar preview-ID/task/commit/url/försök mot hela leaseraden och använder snapshotens build_id i #78. Live-CLI finns som vilande komponent; inget liveworkflow eller aktivering ingår. SPLIT_BUILD_READY är fortsattFalse. Befintligt produkttoken heter ZEUS_PRODUKTER_TOKEN. Nästa liveworkflow måste separera läsbas/agent/test från skrivcredentials, återanvända Vercelåtkomst och köra riktigt acceptansprov.138 i separat #82 får inte blandas in i redan installerad137.


### 2026-10-20 — Automatisk byggplats efter projektgodkännande (Tobias)

Godkända projekt med publiceringsmandat och byggbudget ska få repo/byggmapp och nödvändigt publiceringsmål automatiskt. Screenshotens ZEUS_PRODUKTER_REPO-fel är ett historiskt PC-fel, inte bevis att GitHub saknar utrymme. Carneteg/zeus-produkter finns redan, privat, med main. Återanvänd produktmonorepot med isolerad <slug>/ och create-only ägarmarkör; skapa inte ett repo per projekt i onödan. Separat betrodd provisionering får aldrig köra genererad kod eller ändra byggflaggan.

139 köar på projektbyggets INSERT och tar även med befintliga godkända projekt. Minsta service_role-RPC för lease/kontroll/kvitto samt leasebunden åtkomst till bara github/vercel i Zeus. Ingen generell Vaultläsare och inga direkta service_role-tabellgrant. Vercel/136-mål återläses och matchas; befintligt mål skrivs aldrig över. Misslyckanden lagras som fasta koder/tjänst/HTTP/tid, aldrig råa leverantörsmeddelanden. UI visar nuläge skilt från PC-historiken och varnar vid uteblivet automatikvitto. En klar byggplats är inte verifierad leverans.

Workflowet förbereder en begränsad kö vid main-push/manuell start och timvis (17 minuter över); schemat kan fördröjas av GitHub och kräver dess körkvot. Återbrukar ZEUS_PRODUKTER_TOKEN eller sparad GitHubåtkomst samt befintlig Vercelnyckel. Inga nya betalkonton, domäner, planer eller databaser. SPLIT_BUILD_READY förblir False. Nya integrationer som kräver köp eller saknar förmåga ska visas som hinder, aldrig få falska kvitton. Status i detta utvecklingssteg: 139 ej installerad, självtest7 fall måste verifieras i verklig CI; 39 fokuserade Pythonprov och UI-proven gröna lokalt. Full lokal repo/DBsvit är inte kvitterad (ofullständig historisk kopia och ingen Postgres); aktuell CI och oberoende Claude-review krävs före drift.

- 2026-10-20, Codex: Överför en självbärande Gitbundle med pinnad main-SHA mellan betrodd förberedelse och agent/test/publicering, aldrig hela .git-katalogen. Konfiguration, sparade authheaders, hooks och ospårade filer får inte följa med. Avvisa shallow, länkar, extra annonserade refs, fel bas och överstor överföring. Ett separat runnerprov av basen är fortfarande inte ett komplett produktbygge.

- 2026-10-20, Codex: Workerns prepare() hämtar origin/main även efter att basen överförts. Bind origin till den verifierade lokala bundlen före agenten; ge inte agentprocessen en nät-/skrivnyckel för den hämtningen. Hämta workeridentiteten från kontrollplanet och verifiera parkerad snapshot innan den går till nästa jobb. Ett grönt verkligt basöverföringsprov är inte verifierat agent→test→publiceringsflöde.

- 2026-10-20, Codex: Ett stängt-grind-test behöver i övrigt en fullt giltig körkonfiguration och assert_not_called på de skyddade sidoeffekterna; annars kan det bli grönt av ett senare konfigurationsfel. Mutera själva grinden för att bevisa testet. Läs Vercelåtkomst lat efter136fence/135previewlease och på nytt före varje lookup/observer; kopiera inte en redan sparad Vaultnyckel till GitHub för att koppla molnjobben.

- 2026-10-20, Codex: Ett grönt tomdatabasprov bevisar inte ett produktionssjälvtest. Kör med full befintlig portfölj och befolkad previewkö; isolera fixturer inom rollback och bevisa oförändrade riktiga rader. Vid röd exakt produktionstorrkörning, installera inte och ändra inte verkliga tak/projekt för att få grönt.

- 2026-10-20, Codex: Kontrollera att en ersatt läsfunktion inte förutsätter en äldre ej installerad migration.140:s systemkarteunderlag kräver127; tom CI installerar alla och döljer driftgapet. Dokumentera även avsiktliga nya advisorvarningar före ägarens samlade installationsbeslut; regeln säger stopp vid varje nytt fynd.

- 2026-10-20, Codex: Bind även testjobbet till prepare-jobbets SHA, inte bara agenten; publiceraren ska själv hämta originalpaketet. Återhämtning måste kunna köras utan ett nytt byggpaket och hämta workeridentiteten från DB efter aktiveringsgrinden. Neka sparade Git-authheaders/includes/credential helpers före agentstart, inte bara förlita dig på checkout-flaggor.

- 2026-10-20, Codex/Claude (#94): En JSON-signatur måste skilja okänt från känt tomt (`undefined` och `null` blir båda `null`). Prova övergångar och fördröjda sparanrop genom de verkliga render- och sparfunktionerna: bind svaret till session, generation och projekt, och radera aldrig ett utkast som ändrats medan anropet pågick. Rena HTML-hjälparprov kan vara gröna medan användarens utkast försvinner.


### 2026-10-20 — Codex kopplar projektbundna tester till publiceraren

Zeus är koordinatorn; detta är kärnans generella test/publiceringskontrakt, ingen Lokalnyheter-implementation. Staplat på #107 head6ed05c0. Publishern binder katalog och exakt testkommando till DB-slug, tillåter bara flata zeus_tests/<slug>/test_*.py och skannar hela egna testträdet för credentials, storlek och filmoder utan exekvering. Syntetiskt pipelineprov kräver åter full publicering och en enda push efter förlorad ACK. Lokala prov körs; full CI/Docker och Claude-review krävs före merge. Ingen SQL, aktivering, PC-avstängning eller liveleverans. Claude ska granska publisherkopplingen och #103; ändra inte dessa fem cloud-filer parallellt.


- 2026-10-20, Codex: `git config --local` omfattar inte `config.worktree`; neka den separata filen/extensionen före agentbindning. Granska alla remote-URL:er och neka `url.*.insteadOf/pushInsteadOf`, inte bara `remote.*.pushurl`. Isolera regressionsfall så att en föregående skapad destination inte maskerar nästa bypass. Se cloud/test_agent_base.py och docs/cloud/GIT-KONFIG-GRIND-20261020.md.

- 2026-10-20, Codex: Aktivering av SPLIT_BUILD_READY kräver också synk av UI:s MOLNBYGGE_DRIFTSATT och provning av båda lägena. Kör full CI; cloud-sviten ensam upptäcker inte statisk klienttext. Aktiveringsflagga betyder möjlig körning, aldrig verifierad leverans.

- 2026-10-20, Codex: Testa aktiveringsrelaterad UI i två separata scope med samma verkliga renderfunktioner. Behåll runtime/UI-matchasserten och kräv att aktiverat läge fortfarande visar saknad publicerad adress och tidigare fel, utan att påstå färdig leverans.


- 2026-10-20, Codex: Kör molnstarten med verkliga entrypoints utan leverantörsnycklar. worker.get_client är PC-startkod med obligatorisk ANTHROPIC_API_KEY och får inte användas för molnets databasanslutning, agentkvitto eller reconcile. En ren kontrollplansklient ska bevara projekt/main/.env/nyckelgrindarna; modellen använder alltjämt växeln och Vault. Importprov och attrappad run_once upptäckte inte startfelet i39434824468.


- 2026-10-20, Codex (#111-rättning): Ett tidigare lyckat tomt svar gör inte nästa läsfel till bevis på att projektet fortfarande saknas. Prova tom→fel→tom samt data→fel→återhämtning i den aktiva vyn. Kräv uttrycklig true-kvittens från loadern; undefined betyder inte framgång. Koppla nya fristående regressioner till det befintliga obligatoriska CI-kommandot.


### Tobias beslut 2026-10-21: förvald projektbudget och tydlig stoppstatus

För nya projekt är standardbudgeten 500 kr totalt om Tobias inte anger annat. Formuläret förväljer 500 kr bygge och 0 kr för verktyg, annonser och utskick; fördelningen kan ändras före godkännande. Befintliga beslut och budgetsummor skrivs inte över. Detta höjer inte Zeus gemensamma månadstak och ger inget nytt mandat. Status dödad visas som Stoppat, aldrig som en färdig leverans; ett stoppat projekt får inte en grön klar-indikator. Bilden visar två olika projekt med samma namn, ett stoppat och ett aktivt, båda med misslyckat bygge. Ingen omstart eller sammanslagning utförs genom denna visningsrättning.


2026-10-21 Codex, uppföljning111: CI39540062301 har gröna kontrakt/Python/moln/DB/Edge/Node men ett gammalt browser-antagande om tom budget. Exakt assertion väntade på knapp utan maxbelopp; nya godkända standarden visar500kr. Browserprovet kontrollerar nu500+0+0+0, manuellt250kr och att omritning bevarar ägarens inmatning. Inga produktionsändringar eller schemaändringar. Claude ska granska sammanlagd111 inkl kontrast/default/stoppstatus på slut-SHA. Direktchatten134 saknar ännu backend och får inte presenteras som klar.

- 2026-10-20, Codex: Ett flakigt Git-fixturfel kan uppstå först vid TemporaryDirectory.cleanup trots att alla assertions passerat. Bevara det röda jobbets SHA/logg, observera verkliga child_start och lås gc.auto=0 samt maintenance.auto=false på varje fetch. Prova varje flaggas borttagning separat. Om en annan ägare redan mergat fixen, kasta inte bort den med en parallell helpervariant; lägg bara fristående regression ovanpå aktuell main.


- 2026-10-20, Codex: Kontrollera faktiska reviewkommentarer innan ett integrationshinder upprepas. Ett redan lämnat godkännande kan missas i passloggen. Vid main-synk: bevara båda föräldrarna och alla append-only-poster, verifiera granskade kodblobbar byte för byte och kräv ny oberoende diffreview samt CI på den nya headen.



### 2026-10-21 — stabilisering av nattens självtester (Codex)

Tobias godkände stabiliseringsordningen efter helhetsanalysen. #116 mergad356b531b efter Claude-originalreview, byteidentisk kod och exakt-head grön CI. Nattens66sviter/384av405fall gav7röda. Fem sviter stoppas av att SECURITY DEFINER-köraren omsluter SECURITY INVOKER-provens SET ROLE. Rapporten läser ägarens kostnadshelper utan ägar-JWT och NULL-förgiftar hela texten. Projektbudgettestet jämför global dispatchräkning med0 trots orelaterade projekt.

Ny145 i separat PR, ej_i_drift: cron får egen SECURITY INVOKER-körare utan applikations-EXECUTE; gamla workerfunktionen/grants bevaras. Rapporten använder befintlig intern kostnadshelper inom sin redan privilegierade funktion. Budgetasserten granskar eget testprojekt och kräver exakt60kr med ägarkontext. CI ska dessutom köra samma nattentrypoint med riktig rollväxling och ett annat aktivt projekt, jämföra portfölj/uppdrag/byggen/mandat/inställningar före/efter och rulla tillbaka alla nya loggar/fixtures. Inga produktionsändringar, kvoter/budgethöjningar eller molnprov från denna PR. PostgreSQL saknas lokalt; inte färdig förrän verkligt PG16-CI och områdesreview på sluthead. Se docs/reviews/NATTESTER-20261021.md.


- 2026-10-21, Codex: En workflowgrind räcker inte som skydd för credentialbärande direktentrypoints. Varje live-CLI ska själv kräva både ägargodkännandet `EXECUTION_APPROVED` och den tekniska beredskapen `SPLIT_BUILD_READY` innan worker/service-role eller leverantörsportar läses.

- 2026-10-21, Codex: Negativa aktiveringsprov ska täcka varje blockerande flaggpar gånger varje liveoperation, använda giltig övrig konfiguration och spionera på både inställningsläsningar och transporter. Komplettera med ett positivt båda-sanna-prov så en alltid-stängd implementation inte passerar.

- 2026-10-21, Codex: GitHub Actions-rerun använder den ursprungliga körningens `GITHUB_SHA` och `GITHUB_REF`. En senare kodrättning på main återkallar därför inte äldre workflowdefinitioner; hållbar återkallelse/freshness måste ligga i betrodd kontrollplan eller plattform och provas separat.


- 2026-10-20, Codex: ipaddress.is_global betyder inte global unicast: multicast kan vara global enligt Python. DNS-grinden ska även neka is_multicast och zon-ID innan IP-pinnad TLS skapas. Prova båda IP-familjerna, blandade svar i båda ordningar, ofarliga positiva kontroller och att ingen TLS-klient skapas. Se docs/cloud/reviews/PREVIEW-UNICAST-20261020.md; endast syntetiska DNS-svar användes.

- `http.client.HTTPResponse.read1()` kan ge `b''` trots kvarvarande positiv `response.length`; EOF är därför inte bevis på komplett Content-Length.
- Efter en begränsad läsning måste angivet Content-Length matcha exakt antal lästa byte. Svar utan längdfält och korrekt chunked ska fortfarande stödjas.
- Framingregressioner bör använda verklig stdlib-parser över wire-bytes och dessutom kontrollera slutlig `p_ok`; en mockad chunklista missar parserns restlängd.

- 2026-10-20, Codex: Håll publicerarens testfilnamn i fas med workerns PROJEKT_TESTFIL via paritetsprov som läser enbart AST-literal, utan workerimport. Prova både ändrad och oförändrad felaktig egen testfil i riktiga Gitbundles, positiv60teckengräns och minnesmutation av gamla regeln. Försvar på djupet är inte bevis på ett tidigare livekringgående eller full produktleverans.


- 2026-10-20, Codex: Prova återstart även med os._exit efter checkpointens flush/fsync/close och en ny interpreter med tom explicit miljö. Samma process kan dölja minnesberoenden. Injicera en verklig syntetisk föräldrakanarie i stället för en vakuös frånvaroassert. Rikta återstartsmutanten enbart mot resume-fasen så en engångsfixture inte maskerar den avsedda grinden. JSON/RPC-attrapper bevisar aldrig Supabasebeständighet, SQLfencing eller liveacceptans.


- 2026-10-21, Codex: Lägg manuella körbara skyddsbevis utanför agentens generella docs/-skrivprefix. Vid ren filflytt: verifiera oförändrad kod efter normalisering av exakt sökvägsankare, kör både normala prov och avsedda mutanter från annan arbetskatalog; nya filnamnet får inte råka kopplas till automatisk testexekvering. Verifiera mottagning via utförarens eget bas-/scope-/startkvitto och faktisk aktivitet; en tidigare misslyckad sändning får ersättas av färskt bevis men aldrig av antagande.


- 2026-10-22, Codex: Inventera även indirekta GitHub Actions-gränser (`secrets: inherit`, `environment: zeus-cloud` och reusable workflow `uses:`), annars kan nya filer passera ett test som bara söker `${{ secrets.* }}`. Klassificeringen är konservativ och ersätter inte YAML-policygranskning eller revokering per operation.


- 2026-10-21, Codex: En integrationscommit ska bygga trädet från senaste målbas och lägga på PR:ens avgränsade ändringar; att enbart sätta main som andra parent för in inte automatiskt mainfilerna. Verifiera slutdiff och kodblobbar oberoende. För strikt uppdaterad bas behöver nästa steg även den faktiska mergecommiten i ancestry, inte bara samma filinnehåll. Vänta på CI för exakt sluthead och spara färska slutresultat när ett äldre reviewkvitto säger att CI pågår.


- 2026-10-22, Codex: En historisk integrationsmatris får inte fungera som aktiv kö efter att basen flyttat. Märk ögonblicksbilden och länka till den beständiga samordningskön; bevara gamla commit-/CI-kvitton utan att förvandla dem till nuvarande driftstatus.


- 2026-10-22, Claude: När en reserverad lägre migration (143) skrivs efter en högre som redan ligger i drift (145) skiljer sig CI:s nummerordning från driften. Om båda definierar om samma objekt vinner fel version i CI. Märk migrationen med `-- körs efter: NNN` så att testkörningen följer driftordningen, i stället för att ändra den redan körda filen.
- 2026-10-22, Codex: Ett databas-självtest eller författarens lokala körning bevisar inte en låsegenskap mellan samtidiga sessioner. Koppla det separata raceprovet till obligatorisk exakt-head-CI innan migrationen får mergas eller installeras.


- 2026-10-22, Codex: Autonomi ska mätas som verifierad problemlösning före blockerad, inte som frånvaro av gränser. Rangordna endast registrerade lösningar, prova högst två olika reversibla alternativ, skilj uttömda försök från saknad katalog/förutsättning, kräv en separat efterregel och parkera oklar extern effekt utan blind retry. Lag/förbud, säkerhet, secrets, behörighet, köp, global budget och irreversibel produktion är kontrollplansstopp som en modell aldrig får omtolka.

- 2026-10-22, Codex: Testa kombinationen tidigare lyckat försök + aktuell
  revokering/stopp, inte bara vardera separat. I #163 passerade 16 basprov
  medan replay gav resolved före stoppgrinden. Aktuella stopp och okända
  effekter ska dominera historiska kvitton. Verified kräver sammanhängande
  lyckat/känd-effekt/bevis, och kontroller av Decimal.is_finite ska ske före
  jämförelse och callback. Infinity är inte en obegränsad godkänd budget.
  Åtta nya metoder fångade originalet; 24/24 efter rättning. Det ersätter
  inte serverbunden attemptidentitet, atomisk reservation eller intentjournal.
- 2026-10-22, Codex: Skilj beroendefel i CI från produktfel och gissningar.
  #155 föll på saknad larande_kontroll.sh efter gröna DB-prov; #162 föll på
  bortfallen lägessammanfattning i browserprovet efter ny orsaksvisning.
  Ange exakt jobb/head/assertion och nästa åtgärd; ta inte bort provet eller
  markera grönt från Vercel. En svartlista med fem externa capabilitynamn
  bevisar inte simulation/shadow-isolering för okända namn (#165).



- 2026-10-22, Codex: Callback-undantag är en egen återstartsgräns. Ett
  undantag från en exekverare kan ha inträffat efter extern effekt och måste
  därför skapa exakt ett försök med okänd effekt och parkering; rå feltext ska
  inte bli beständigt bevis. Ett verifieringsundantag efter ett känt
  exekveringsresultat är känt men overifierat, inte en ny osynlig körning.
  Kandidatmetadata med osäker effekt är däremot ingen utförd effekt och ska
  blockeras med avvisningsorsak, inte skickas till avstämning. Tre fokuserade
  röda prov fångade samtliga skillnader; 26/26 efter rättning. Beständig
  intentjournal och atomisk DB-reservation krävs fortfarande före runtime.
- Bind every in-process deadline to the hosting workflow's hard timeout with a tested cleanup margin. A longer runtime deadline is ineffective because GitHub can terminate the process before checkpoint, heartbeat shutdown and lock release. (2026-10-23)


- 2026-10-23, Codex: En utvecklingsdashboard måste skilja arbetsorder från leverans. Ett skapat GitHub-ärende är “nästa”, inte “byggt”; en kärnleverans kräver commit och gröna tester. Läsfel visas som okända och tidigare lyckad portföljdata behålls. Zeus-kärnan och affärsprojekten ska ligga i separata sektioner, och lika projektnamn ska varnas före nytt bygge.

- 2026-10-23, Claude: En vy som läses om på timer får inte skriva om sin DOM när datan är oförändrad. Arkivet skrev om alla listor var femte sekund, vilket fällde ihop öppna poster för ägaren och gjorde Playwright-provet för tabellraden timingkänsligt (rött i CI, grönt lokalt). Rita bara om när den genererade HTML:en ändrats, och lås versionsprov till att två signaler följs åt i stället för till ett hårdkodat värde.

- GitHub-nycklar får inte markeras fungerande bara för att de är sparade. Kontrollera dem serverbundet med läsande `GET /user`, fast GitHub API-version och token endast i Authorization; exponera aldrig token eller providersvar. (2026-10-23)

- 2026-10-23, Codex: En Supabase-koppling ska verifiera en personlig åtkomsttoken mot Management API, inte en publik projekt- eller service_role-nyckel. Använd endast läsande `GET /v1/projects`, skicka token bara i Authorization och spara aldrig projektsvaret.

### 2026-10-24 — Kimi-modell-API genom Växeln

Skilj alltid hostad Kimi Claw från Moonshots modell-API. Modell-API:t ska gå genom den befintliga Växeln och dess reservation/loggning; bygg ingen parallell kostnads- eller exekveringsväg. Pinna tokenbärande Moonshot-anrop till den officiella HTTPS-origin och låt aldrig en databasinställning styra om bearer-token. Påstå inte aktiv Kimi-drift förrän en mergad och deployad main-version har gett en terminal loggrad med provider, modell, tokens och faktisk kostnad.


### 2026-10-24 — Codex: kompakt utvecklingsdashboard installerad från aktuell main

Zeus utvecklingsvy hålls separat från affärsprojekten. Projekten använder en enda väljare och visar ett projekt i taget; varje projekt visar Byggt, Pågår, Nästa och Blockerat med strikt `board_project_id`-isolering. Genererad enkelfil, källmoduler, CSS, layout, regressioner och versionssignal `2026-10-24-projektutveckling-2` är bundna till samma leverans. Mockupdata ingår inte. Ingen SQL, secret, budget, modellkörning eller driftaktivering. Faktisk leverantörskostnad 0 kr; Vercel-preview och full CI/review krävs före produktion.


### 2026-10-24 — Projektstatus får inte göra projekt osynliga

En kompakt projektväljare ska hålla alla registrerade projekt läsbara även när de är pausade eller stoppade. Status styr handlingar och märkning, inte om ägaren kan öppna dashboarden. Sortera aktiva först, statusmärk varje alternativ och prova stoppat projekt i både Node- och Chromium-regression; återstarta eller ändra aldrig projektdata för att göra ett läsprov möjligt.


### 2026-10-24 — Supabase-grenar måste provas mot explicit ACL-paritet

En ny Supabase-gren kan återspela en äldre migrationshistorik där driftens senare eller manuellt återställda funktions-ACL saknas. Grön produktion är därför inte bevis för en säker färsk installation. Kör Security Advisor på den rena grenen, jämför känsliga `SECURITY DEFINER`-funktioners `proacl` mot drift och lägg rättningen i en ny idempotent migration. Prova sedan den blockerade migrationen följd av ACL-migrationen i filordning; kontrollera både självtest och att `anon`/`authenticated` saknar `EXECUTE`.


### 2026-10-24 — ACL-paritet får inte försvaga ett senare kontrakt

När en paritetsmigration följer efter en funktionsändring ska mål-ACL:n tas från det nya funktionskontraktet, inte från produktionen före ändringen. Migration 146 gjorde `enforce_budget_caps` trigger-only och revokerade även `service_role`; därför måste en framåtriktad korrigering efter 152 återställa just det striktare läget. Regressionen ska modellera hela ordningen, inte varje ACL-fil isolerat.


### 2026-10-24 — Lång produktionsmigration kräver längre verktygsfönster

När Supabase `apply_migration` tar längre än det normala 30-sekundersfönstret kan körningen lämna ett ogiltigt request-state utan att SQL har installerats. Kontrollera då migrationsloggen och ett unikt schemaobjekt innan återförsök. Kör exakt samma låsta fil med ett längre initialt verktygsfönster; gör aldrig ett blint återförsök när utfallet är okänt. Efteråt krävs migrationslogg, självtest, ACL-kontroll och Security Advisor.


### 2026-10-24 — Värdskrivning ska öppnas smalt och provas utan nät

När en agent fungerar i interaktiv shell men faller med EROFS under systemd ska rättningen ligga i tjänstens sandbox, inte i agentkoden. Behåll `ProtectHome=read-only` och öppna endast den profilkatalog som agenten faktiskt behöver med `ReadWritePaths`. Innan token eller betald modelltrafik återaktiveras ska samma enhet klara ett nätverksfritt skriv–läs–radera-prov; ett shellprov utanför enheten är inte driftbevis.


## 2026-10-24 — Separat exekveringskö får inte betyda separat budgetväg
- Ett jobb som kan utlösa en modell- eller verktygskostnad måste bindas till den befintliga centrala reservationen **före claim**. Efterhandsfält som `cost_sek` är redovisning, inte en kostnadsgrind.
- Återanvänd `agent_tasks.kostnadsvag='direkt'` och `zeus_uppdrag_reservation`; bygg inte en andra budgetmotor för en ny agentadapter.
- Historiska obundna köposter kan lämnas läsbara, men nya claims ska filtrera fail-closed på både task-bindning och levande reservation.

## 2026-10-25 — Poller-retry måste följa leverantörsgränsen

- Ett claim är säkert att återköra bara så länge pollern kan bevisa att runnern inte har startats. Efter `Popen`-gränsen kan timeout, exitfel, ogiltigt resultat eller förlorad lease dölja en verklig kostnad.
- Persistenta faser (`claimed`, `run_authorized`, `runner_starting`, `provider_boundary`, `result_ready`) gör omstartsbeslut explicita. Endast de två första får frigöras automatiskt.
- `cost_sek`, även exakt 0, är inte ett kostnadskvitto. Utan verifierat providerbelopp ska central reservation avslutas som `okand_kostnad`, aldrig som noll.
- Om terminalrapportering efter leverantörsgränsen inte kan bekräftas ska pollern behålla state/evidens och stanna med en icke-omstartande exitkod för manuell avstämning.



### 2026-10-25 — Central agentpuls får inte bli en andra exekverings- eller budgetväg

Kain-instansers liveness skrivs i samma databastransaktion som befintligt claim/heartbeat och läses via en separat ägar-RPC. Dashboarden får aldrig läsa tokenidentitet eller tabellen direkt. Online-status är färsk puls, inte bevis på lyckad modellkörning; redundans kräver minst två färska instanser. Okänd kostnad hämtas från den centrala reservationen och visas aldrig som noll. UI:t återanvänder den befintliga refreshrundan och ritar inte om oförändrad status.


### 2026-10-25 — Kostnadsbevis är inte samma sak som avräkning

Ett leverantörskvitto, en kreditprocent eller ett supportsvar får registreras
som append-only-bevis men får inte i samma väg skriva `cost_sek`, avräkna eller
frisläppa reservationen. Underlag och bokföringsbeslut är två olika steg. Rått
providerinnehåll lagras inte i databasen: behåll en icke-hemlig referens och en
SHA-256, validera typade beloppsfält och låt `okand_kostnad` ligga kvar tills en
separat granskad avstämningsregel finns. (2026-10-25)


### 2026-10-25 — Vänta på grenreplay och pröva icke-finita numeric-värden

En Supabase-gren i CREATING_PROJECT kan visa bara en del av migrationshistoriken; saknade tabeller är då inte bevis på en gammal slutbas. Vänta på färdig replay före basinstallation. PostgreSQL numeric behandlar NaN som större än ändliga tal, så belopp >= 0 räcker inte. Neka NaN och ±Infinity vid RPC-gränsen och i tabellvillkor; bevisa med negativa DB-prov. 156-provet fångade NaN trots fem gröna normalfall.


### 2026-10-25 — Validera numeric-precision före append-only-lagring

RPC-parametrar av typen numeric kan bära fler decimaler än numeric(p,6)-kolumner. Om insert avrundar men replay jämför originalparametern faller identiska återförsök som konflikter. Neka överprecision före första skrivning eller använd samma uttryckliga kanonisering för lagring och replay. Bevisa båda typerna (kredit och belopp) med röda/gröna DB-prov, inte bara heltal eller 0,01.


### 2026-10-25 — Driftkvitto skiljer DB-installation från inloggad driftstatus

Efter verifierad installation flyttas migrationsnumret och kontraktstestets avsiktliga driftförväntan tillsammans i en separat PR. Behåll SQL-blobben oförändrad. Ett grönt återställt självtest och identisk lagrad SQL bevisar DB-installationen; det ersätter inte positiv ägarautentisering för zeus_driftstatus eller ett prov på faktisk agentdrift.

### 2026-10-25 — Ett självtest ska jämföra samma begrepp som funktionen det prövar

När en visningsfunktion byter definition (146: `board_budget_status` gick från bokförd kostnad till global belastning med reservationer) måste alla självtester som jämför mot den följa med. Ett tomt CI-läge döljer felet, eftersom bokfört och belastning då är lika. Lägg därför alltid en fixtur som gör begreppen olika (här en aktiv och en okänd reservation) och visa att den gamla jämförelsen blir röd.


### 2026-10-25 — molnadaptern passerar inte PC-loopens driftkontroll

När cloud_runtime anropar run_once direkt körs varken worker.main:s första drift_rapport eller auto-update-kontrollen. Rapportera därför molnets verifierade checkout och STATUS från den betrodda molnvägen före claim, även utan jobb. GITHUB_SHA är workflowens valda main-version, inte en färsk nätkontroll av senaste main. Skriv aldrig en manuell färsk puls eller rapport för att få driftvyn grön. Omstartsprov med syntetiska RPC/HTTP ger inte bevis för verklig leverantörs- eller produktionsdrift.


### 2026-10-25 — budgettest ska skilja belastning från bokförd kostnad

Efter146 inkluderar board_budget_status aktiva och okända centrala reservationer, medan zeus_manad_kostnad visar bokfört. En tom CI-bas dolde gamla jämförelsefelet.157 provar båda reservationstillstånden utan att sänka belastningen. Produktionskvitto:6/6 och ny499/499-logg; historiska röda loggar bevaras. Slå inte ut en ekonomisk reservation för att få ett test grönt. En enstaka grön omkörning av en omritnings-timeout gör inte UI-resan bevisat stabil.


### 2026-10-25 — Manuellt molnprov måste välja uppdrag atomiskt

Ett manuellt workflow-input räcker inte om databasen fortfarande claimar äldsta kvalificerade köpost. Mål-ID måste ingå i samma låsta SELECT ... FOR UPDATE som claimen, och en miss får aldrig falla tillbaka till FIFO. För kostnadstak ska modellbudgeten och summan av alla jobbtimeoutar räknas tillsammans före start.

Kostnadstak för flerjobbiga workflows måste räkna med faktureringsavrundning per jobb, inte bara summan av timeout-minutes. Ej installerade migrationsvillkor ska bindas explicit i driftordningen när en ny parallell claim speglar den nuvarande produktionsversionen.


## 2026-10-25 – Projektfiler måste vara modellneutrala

Projektunderlag får inte läsas olika beroende på vald modell. Workern ska frysa filer och byggreferens före Växeln, märka filinnehåll som data och stoppa före modellanrop vid saknad fil, extraktionsfel eller överskriden gräns. Privata Storage-objekt tas bort med Storage API, aldrig med SQL mot `storage.objects`.

## 2026-10-26 — Samordning och modellrouting är ett beständigt kontrakt

- Dela oberoende deluppgifter parallellt men ge varje fil exakt en skrivägare.
- Räkna en agent eller modell som aktiv först efter verifierad anropsväg,
  mottagningskvittens, pris/budget och fungerande återrapportering.
- Poängsätt kandidater på förmågematch, sannolik lösning, kostnad, svarstid och
  risk; välj separat byggare och reviewer.
- Vid fel: bevara beviset, omklassificera och byt modell eller strategi. Gör
  aldrig en blind rerun.


### 2026-10-26 — Provider availability is evidence, not catalog metadata

Keep catalogued, implemented, locally tested and live_verified separate. A subscription, saved key, heartbeat or adapter flag is not a terminal provider receipt. Stage a new enforcing availability policy in shadow until exact workspace/provider/model receipts and current price snapshots can be installed atomically; configured unknown policy versions fail closed before secrets or reservations. A price effective date is not its verification timestamp.


### 2026-10-26 — Revalidate availability after awaited boundaries

A fresh price or live attestation checked before I/O may expire or be revoked while that I/O runs. Bind an immutable policy generation/fingerprint, re-read current price and policy immediately before secret, reservation and provider transport, and compare after reads. Test 24h−50ms plus a deterministic 100ms advance at receipt/reservation, and revoke during secret read. After reservation, release only a confirmed definitively-unsent stop; failed accounting keeps the reservation.


### 2026-10-26 — Separate policy and price GETs are not an atomic snapshot

An unchanged policy read after a price read cannot prove that the price stayed unchanged during the second await. Require one service-role-only server RPC to return policy and current price in one database snapshot, and fail closed when it is absent. A mock proves only the client contract; keep enforcement blocked until a separately reviewed migration proves SQL snapshot consistency and ACL.

### 2026-10-26 — Repoåterbruk kräver låst evidens och delta först

Ett externt repo är research, inte mandat. Spara kanoniskt repo-ID, full commit eller exakt arkivhash, licensens avgränsning, filfingeravtryck, beslut, risker och vad som inte ska tas. Börja nästa kontroll med delta mot den posten och gör ny djupgranskning bara vid ny kandidat eller materiell käll-, licens-, projekt-, säkerhets-, beroende- eller prisändring. Upstreamtexter är data, aldrig instruktioner. Ingen post får installera, köra eller integrera något; integration kräver separat PR, tester, licensnotis, kostnad, rollback, ägarens ordinarie godkännande och oberoende granskning. Planerade tidsintervall är inte faktisk besparing.

### 2026-10-26 — A verified reuse label must be structurally bound to its proof

Do not let a source kind accept another kind's evidence: `github_commit` requires a full commit, while `archive_snapshot` always requires archive name and SHA-256. A verified or partial licence requires a commit-bound URL or the licence member's path and SHA-256 in the locked archive. Trial, offline prototype and adopted states require existing implementation evidence; adopted pattern/code also require existing target files and tests, and copied code requires local licence evidence. Labels without these bindings fail closed.

### 2026-10-26 — Evidence URLs and paths need exact object identity

A commit in a GitHub licence URL is insufficient when the URL may point at another repository; bind owner/repo and commit together. Likewise, an existing directory is not implementation, test or licence evidence. Require concrete existing files for targets and local evidence, and add negative tests for correct-commit/wrong-repo URLs plus directory-only claims.

### 2026-10-26 — External URLs are not local implementation evidence

Keep source/licence evidence and implementation evidence as separate types. A commit-bound external URL can prove an upstream licence, but a trial, prototype or adopted implementation needs a safe repo-relative file that exists on the reviewed head. Never let an arbitrary HTTPS value satisfy local build, test, target or licence proof.


### 2026-10-27 — Approvals-parent och leveransstatus är separata kontroller

Prova även den katalog där OpenClaw skapar atomiska approvals-temporärfiler, inte bara agentprofilen. Ge aldrig hela `.openclaw` skrivrättighet för att få provet grönt. En förkontroll ska bara röra create-only slumpfiler och stoppa före claim; `ExecCondition` med exit 2 undviker omstartsflapp som `ExecStartPre` inte skyddas mot av RestartPreventExitStatus. Ett modellsvar eller runnerns completed är inte uppdragsacceptans; granska den verkliga hostrunnern och kräv betrodd separat verifiering. Behåll okänd kostnad och historik, ingen blind rerun. Oberoende review hittade att vanlig rename kunde skriva över en konkurrerande provmålfil; använd atomisk no-replace och pröva kollisionen.


### 2026-10-27 — Läs den faktiska hostadaptern före generisk statusfix

Pollerns exit0-kontroll är inte samma sak som leveransacceptans: i detta fall producerade hostrunnern completed från textsvar. Versionsbind den observerade adaptern och stäng den grenen utan textsvartlista eller modellens egen verified-flagga. Failed-resultatets råa text vidarebefordras inte av nuvarande poller och dess lokala state städas efter kvittering; påstå inte beständig rapportlagring. En approvalsbärande fil är inte en ofarlig cache även om en leverantör skriver den som runtime-state. Reproducera smalt med samma systemd-sandbox och lämna arbetet blockerat om enda kända åtgärden skulle öppna egen säkerhetspolicy.


### 2026-10-27 — Flyttbar state är inte en separat approvals-gräns

En leverantörsvariabel som flyttar hela statekatalogen löser inte kravet på en
snäv skrivväg för exec-approvals. Granska den faktiskt installerade versionens
skrivmönster och senaste stödda format var för sig. Om policy, credentials,
sessioner och runtime-state delar förälder eller databas ska tjänsten förbli
stoppad tills modellen isolerats från den ytan; öppna inte hela statekatalogen,
symlänka inte policyn och kalla inte en lokal vendorpatch för stödd drift.


### 2026-10-27 — Verifierarkod skapar inte en betrodd verifierare

Ett strukturerat, hashbundet kvitto är ändå förfalskbart om modellen kan skriva
samma spool eller lämna barnprocesser som gör det efteråt. Separera modell och
kontrollplan med OS-skydd, terminera hela modellens processdomän, frys arbetsytan
och håll Git-metadata, tester, secrets, nätverk och kvittokanal utanför modellen.
Först därefter får exakt jobb/fence/attempt/payload/acceptans/bas/träd och
testresultat valideras till `completed`; annars ska utfallet vara fail-closed.


### 2026-10-26 — Governance-bindning kräver ACL, RLS och FK-index

Vid filewise-rebase ska nya kostnads-/usage-grindar på main bevaras före governance-eskalering. ACL-revoke ersätter inte RLS på privata tabeller; index behövs på refererande FK-kolumner, även för en sammansatt version/SHA-nyckel. Skilj befintliga owner-only SECURITY DEFINER-API:er från nya advisorregressioner och bevisa både icke-ägarnekande och positiv ägaråtkomst med verkliga SQL-roller i en återrullad CI-fixtur. Ett mockprov är inte Supabase Advisor- eller produktionsbevis.


- 2026-10-26, Codex: Governance-eskalering efter ett betalt svar får inte kasta bort observerad costUsd eller sessionId/runId. Bevara dem i ett strukturerat fel före avbrott, skilj observation från verifierat kostnadskvitto och sök markören i varje payload före textkonkatenering. Bevara även Git-filmoder vid API-baserad tree-rebase.




### 2026-10-26 — PR241: nested SECURITY DEFINER ärver samma ägare

Rättningen b07d71d med current_user/avstam-owner var otillräcklig och
ersätts av denna rättning: legacy zeus_vaxel_finish har samma ägare.
163 använder nu privat RLS-tabell utan API-grants, engångsbehörighet bunden
till log-id/backend/txid/målstatus/kostnad. Endast avstam skapar markören;
revokerad definer-trigger konsumerar den. Regresstester prövar giltig
syntetisk token + nested finish/GUC-spoof, privilegier/rollmedlemskap,
audit-fel/rollback samt positiv exakt-en-audit. Gemensam funktionsägare eller
caller-settable GUC är aldrig unik capability. Se
docs/reviews/GOVERNANCE-163-REPAIR-20261026.md för writer-inventering.
164 måste bevara markerprotokollet; ny exact-head CI och oberoende review
krävs. Ingen merge/apply eller modellkörning.

### 2026-10-26 — Osäker kostnad efter markerbaserad governance 163

Migration 164 ska genereras från exakt granskad 163 och bevara den privata, transaktionsbundna engångsmarkören för avstämning. Enda guard-diffen är att reserverad→osaker tillåts för alla klasser med oförändrad reservation; överdrag spärrar fortsatt bara research. Prova verklig service_role, GUC-spoof, nested legacy-finish, marker-ACL/precision, auditrollback och positiv exakt-en-audit. Tidigare gröna heads före markerprotokollet är inte slutbevis.


- 2026-10-26, Codex: Bevisa NULL-kostnad genom hela felkö- och reservationslivscykeln. En korrekt kain_slutfor räcker inte om avfarda eller kor_igen senare kan nollställa/releasa samma reservation. Persistenta runnerfaser ska fsync:as före spawn; krasch före startevent, och separata kill-/wait-fel, kräver syntetiska regressioner med ingen andra Popen och ingen release.


### 2026-10-27 — Varje migration i en stack måste vara säker även om nästa omdefinierar funktionen

En senare migration som nekar NaN/±Infinity reparerar inte att en tidigare migration tillfälligt accepterar värdet. Samordnad installation minskar fönstret men ersätter inte ett säkert mellanläge. Prova därför varje migrationsgräns separat och lägg regressionsprovet i den första migration som introducerar funktionen.


### 2026-10-27 — Verifiera dollar-quoting efter programmatisk GitHub-redigering

JavaScript `String.replace` tolkar `$$` i en ersättningssträng som en ensam dollarteckenliteral. När PostgreSQL-block skapas programmässigt ska ersättningen därför vara en funktion, och den nya Git-blobben ska jämföras mot den gamla innan refen flyttas. Läs dessutom den publicerade filen eller låt syntaxprovet verifiera exakt head; en skapad commit kan vara tom.


### 2026-10-27 — Porta inte legacy-runnern in i en ersättningsarkitektur

När en stack byggdes före beslutet att ersätta OpenClaw kan dess övriga migrations- och pollerändringar fortfarande vara giltiga, men runnerändringen måste omprövas mot aktuell main. Återställ legacy-runnern oförändrad och bind nya governanceprov till den faktiska Växelvägen; att förbättra eller testa ett inkompatibelt OpenClaw-CLI skapar falsk driftberedskap.

### 2026-10-27 — Pensionera en exekverare utan att radera ekonomiskt bevis

Ta bort runtime, kö-API och privata tabeller framåtriktat; skriv aldrig om
applicerade migrationer. Arkivera tabellpayload i en generisk owner-only yta
före DROP, stoppa icke-terminalt arbete och behåll central `okand_kostnad`.
Normalisera bara ett äldre artefaktbelopp till `NULL`, aldrig till noll, så att
den generiska ägaravstämningen senare kan bokföra ett verifierat belopp. Skilj
repoavveckling från hostavinstallation och Edge-undeploy.

### 2026-10-27 — Bind provider-räknare till uttrycklig semantik och session

Anta aldrig att tokenräknare är per anrop. En stateful adapter måste ange
`per_call` eller `cumulative`; kumulativ återupptagning kräver samma verifierade
session och en tidigare checkpoint. Saknad/fel session, minskande eller
felaktiga räknare och osäker transport ska behålla reservationen och stoppa
utan automatisk fallback.



### 2026-10-27 — Idempotensnyckeln följer det skickade utkastet

När ägaren skickar ett projekttillägg ska samma text behålla request-id och basversion över ett osäkert nätfel, så att ett nytt försök inte skapar en dubblett. Om ägaren skriver ny text medan det första anropet väntar är den texten ett nytt utkast med ny idempotensnyckel och får inte raderas av det äldre kvittot. Bind sena svar till session, klient och projekt; behandla läsfel som okänt och låt databasen ensam äga kravversion, mandat och budget.


### 2026-10-27 — En global listgräns får inte bli falsk tomhistorik

När en owner-vy läses för flera projekt får en global `limit` inte följas av klientfiltrering och sedan visas som "inga poster". Paginerad läsning ska antingen nå den efterfrågade projektraden eller stanna i uttryckligt okänt läge vid fel eller säker maxgräns; ett ofullständigt utsnitt är aldrig bevis på tom historik.

### 2026-10-28 — Behåll sökfrågan i engångsnyckeln och rädda slutsummeringen vid budgetstopp

En engångsspärr för webbläsning ska ignorera fragment och rena analysetiketter men
måste behålla alla andra query-parametrar; annars blir olika sökningar på samma
domän falskt samma sida. Koda Unicode i värd, sökväg och query till ASCII precis
före HTTP-anropet, utan att dubbelkoda befintliga procentsekvenser. För en
budgeterad Växel-körning: tillåt bara ett oberoende verifieringsförsök och
bevara agentens redan skapade slutsummering om verifieraren nekar eller inte kan
reservera nästa anrop. Höj aldrig budgeten eller gör en blind omkörning för att
dölja en sådan loop.

### 2026-10-30 — En statusfil som ingen äger blir 1 800 rader och slutar vara sann

`docs/OVERLAMNING.md` sade uttryckligen "det är ingen logg", men blev en logg på
över 1 800 rader, och `docs/PLAN.md` beskrev läget från 2026-10-12 medan arbetet
fortsatte dagligen. Status skrivs inte av den som råkar ha tid: den har en
namngiven plats (`README.md`, *Läget just nu*), en ägare och ett krav att
uppdateras i samma PR som ändringen. Historik flyttas till arkiv, aldrig
kvarlämnad som "öppna punkter".

### 2026-11-02 — En ny standardparameter bryter `.map(fn)`, och ett inbäddat kontrakt kan bära ett förbjudet ord
- När en ritfunktion får en ny valfri parameter (`utvBestallningKort(r,pref='utv')`) skickar `rader.map(utvBestallningKort)` index som andra argument, så parametern blir `0`. Skriv om anropen till `map(r=>f(r))` i samma ändring.
- `@contract("…")` bäddar in hela kontraktet, även `description`. En beskrivning som nämner serverrollen fäller sidans test "ingen hemlig nyckel i sidan". Bädda då in delarna med `#type`, `#required` och `#properties`, och ändra inte kontraktet.



- **v3: två agenter i samma vy (2026-11-02).** När en annan gren äger en v3-fil (t.ex. 41-beslut.js) byggs tillägget i en egen fil som lindar in den ägda funktionen (`beslutKort` i 41b-styrelse.js) i stället för att ändra filen; testet kräver resultatet så att en namnändring syns direkt vid sammanslagningen. RPC:er som svarar `void` (zeus_budget_besluta/sank) räknas klara först när raden läses om och har det beslutade läget.


### 2026-11-03 — Parallellitet kräver databasgrindar och orderunika artefakter
- En unik GitHub Actions-concurrency-grupp räcker inte: `zeus_moln_hinder`, aktiv-körningsindex och orderkön måste ändras tillsammans, annars är systemet fortfarande seriellt eller får race.
- Parallella order får bara väljas när explicita beroenden är godkända och sökvägar inte överlappar. Saknat `beror_pa` betyder sekventiellt för bakåtkompatibilitet.
- Gemensamma skrivbara artefakter skapar mergekonflikter. Använd en journal per order.
- Ägarens uppgiftsspecifika rollbeslut gäller framför äldre stående rolltext: Codex bygger migration 212; Claude får endast granska exakt sluthead.

### 2026-11-04 — Ett driftkvitto omfattar också status och genererad karta

Flytta migrationen till `i_drift`, skriv om dess `driftordning`, uppdatera `KARTA.migration`/`datum` och bygg om sidan i samma kvitto. Ange loggtid i UTC och skilj historiska driftprov från ännu oprövat skarpt utfall. Bevara senare main-ändringar när en äldre kvittogren kompletteras.

### 2026-11-05 — En ny leverantör rör fler ställen än migrationen

`create or replace function` tar bort en tidigare `set search_path` (191): upprepa den, och uppdatera självtest som jämför med den gamla listan (191:s `zeus_selftest_search_path_konstanter`). Leverantörs-id:n står också i kontraktens enum-listor, `contracts/providers.json`, växelns `IMPLEMENTERADE`/`availability.ts`, nyckelkontrollen och båda nyckelsidornas listor (test-v3-vaxeln kräver samma lista). Kör selftest.sh som `PGUSER=postgres`; som annan roll stoppas den redan vid 159 (trigger måste ägas av postgres).

### 2026-11-06 — Ett stopp ska namnge nästa åtgärd (251)

En regel som slutar med "Zeus slutar försöka" blir ett dött stopp när inget svep startar om ordern (a69c8518). Ge regeln en nästa åtgärd med egen gräns i stället för en fråga, och lägg utredningen på ett eget uppdrag: försöksgränsen i `contracts/zeus/governance.v1.json` räknas per uppdrag, så en utredning på det uppdrag som redan misslyckats eskalerar direkt. Bevis som byggde på en gammal regel (stopp vid kostnadstaket före 245) ska märkas som inaktuella, inte raderas. Nya inställningar ska in i `contracts/installningar.json` (ny kontrollsumma i `tests/test_contracts.py`, statusen i listan där) och sites-admin byggas om.

### 2026-11-06 — Ett läsfel i planeringen är ett uppdrag, inte en plan på gissningar (250)

`fetch_url` läser GitHub utan nyckel, så ett privat projektrepo ger 404 och planeraren gissar sökvägar (Polymorphic v4). Läs projektets repo med appens läsnyckel vid en fast commit och spara trädet, så att sökvägarna kan prövas i databasen. Men en grind får inte bli en broms: ett läsfel ger ett åtkomstuppdrag och väntande koddelar (som planeras om), inte ett avslag, och ägaren frågas bara när bara han kan laga åtkomsten. Tester som kör `run_task` i en egen namnrymd (`cloud/test_runtime.py`) ser inte modulens konstanter; skriv markörer som literaler i `run_task`.

### 2026-11-07 — Läs räkningen innan du byter plattform

En plattform som "känns dyr" var dyr av ett skäl som ingen jämförelse tog upp: Vercels byggminuter (75 % av
räkningen) från förhandsbyggen per `claude/*`-push, inte trafik eller funktioner. Hämta räkningen per tjänst
(`list_billing_charges`, en vecka i taget, eftersom en månad överskrider verktygets gräns) innan en flytt
föreslås, och rätta byggreglerna först (`deploymentEnabled`, `ignoreCommand`).

## Cockpitens samstämmighet (2026-11-07, Codex)

- 2026-11-23, Idéer tal-fel: en rad som bryter `zeus_ide_status.row` ska bli felrad (titel + fält), inte kasta hela `ideLasRader`. Filtrera rökprovets sandlåda (idé `…343000000002` / projekt `…343000000001`) före schema. Ändra klientproven som tidigare krävde att hela sidan dog.
- 2026-11-11, importer och idékort: 237 skapar en godkänd importidé med
  project_id och kortets problem/import.repo, inte de åtta idéfälten. Läs
  importer som projekt i Portfölj. Avgränsa idétrattens/Mottagets frågor före
  validering, limit och exakt sidräkning; hitta inte på saknade idéfält eller
  gör kontraktet svagare. Prova en blandad lista med riktig importform och
  kontrollera också att ett trasigt vanligt idékort fortfarande ger källfel.
  Källa: #143/6805103413 och 6805404969, 237:s zeus_projekt_importera.
- Beräkna faktisk aktivitet per unikt uppdrag en gång och återanvänd objekten i
  karta, centrum och kort. Leverantör, modell, projekt och molnkörning är olika
  dimensioner, inte olika uppdrag. En global worker-puls är inte uppdragsbevis.
- `agent_completed` avslutar ett agentsteg; workern kan därefter granska och
  leverera. Uppdragets terminalstatus eller `task_finished` avslutar uppdraget.
- Visuell åldring kan ändra hela vyn även när nätuppdateringen pausats för
  textinmatning. Bevara oskickat utkast, fokus och textmarkering vid omritning.

## Visuell leverans kräver hela skalet (2026-11-07, Codex)

En rättad dataprojektion innebär inte att en godkänd mockup är implementerad. Jämför också navigation, typografi, proportioner, kort, verktyg och responsivitet. Kontrollera både karta och Följ arbetet mot samma data. Vid omritning måste tangentbordsfokus återställas till en synlig kontroll i rätt dialogkontext; samma åtgärd kan finnas både i ett hopfällt kort och i en öppen detaljlåda.

## Arbetsrummet: tom kö är inte ett frisktecken (2026-11-07, Codex)

Visa väntande ägarbeslut och stoppat/avbrutet arbete även när uppdragskön är tom. Använd neutral tomgång;
grönt kräver faktiskt pågående arbete. Händelsen vaxel_reservation_slappt markerar osäker kostnad som
fortfarande räknas mot taket, inte återbetalning. Visa begripliga händelsenamn och skilj agentens avslutade
delsteg från färdig leverans. Reproducera motsägelsen i hela webbläsarvyn och kontrollera både mobil och bred skärm.

## Permanent samordning kräver ett samlat skrivägarskap (2026-11-07, Codex)

Samla ledning, byggkö och skrivägarskap hos den utsedda samordnaren. Stäm av separata direkta ägarorder och
registrera dem som avgränsade undantag; låt dem inte bli ett parallellt ledningsspår. Ge den oberoende
granskaren läsuppdrag på exakt head, inte stående bygg-, merge- eller driftuppdrag. En skickad rollavgränsning
är inte en mottagningskvittens. Samordnaren ansvarar för att avvikelser upptäcks och reds ut.

## Begränsad historik bevisar inte API-beredskap (2026-11-08, Codex)

Skriv "Inga anrop visas" när underlaget bara är de senaste anropen och månadens kostnad; "aldrig använd"
kräver livstidsbevis. Tomgång betyder "Inget aktivt jobb", inte verifierad nyckel/pris/routning. Håll okänd
månadskostnad skild från nollförbrukning även i detaljtexten. Ändra inte arbetsstatus eller godkänd rörelse
för att rätta formuleringar. Källa: [API-utredningen i #143](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6715039396).
## 2026-11-08 — Pröva modellval mot den faktiskt stödda verktygsvägen

Jämför databasens explicita modellista med Växelns i ordinarie CI; fristående prov av varje lista
fångar inte drift mellan dem (Claude NACK på #642, kommentar 6710747651). Mutera båda källorna
var för sig och kräv rött kontrakt. Skilj Vault-nyckel i rätt arbetsyta från krediter och adapterstöd.
Bevara andra rotorsakers kod i historiken när en PR avgränsas; grön lokal Postgres med stubbar
ersätter varken Supabase-gren, oberoende ACK eller ägarens drift-ja.


## 2026-11-08 — Bevara leverantörsorsaken genom hela återförsökskedjan

Källa: verkliga kontrollförsök #650 kommentar 6717662992 (Mistral 429 i run 42450069302 och DeepSeek 402 i run 42450206959).
Leverantörsfel kändes igen i Växeln men slutkuvertet blev 502; databasen schemalade därför samma modell igen.
Pröva både gatewayns faktiska HTTP-svar och klientens feltext mot databasens aktuella återförsöksklassning.
Kopiera inte leverantörens fria feltext till texten som styr återförsök: en siffra eller ”rate_limited” kan ändra utfallet.
Skilj ett låst utredningsförsök från ett vanligt uppdrag. Nästa utredningsmodell väljs av databasen inom befintligt tak,
inte genom att klienten rundar låset. Okänd transport/usage/bokföring är fortfarande okänd kostnad, aldrig en säker avvisning.
En manuellt startad reservmodell är inget bevis för automatisk återhämtning; efter driftsättning behövs ett nytt liveprov.

Qodo #652/6717799196 på 8c82f82: ett oläsligt HTML-401/403 kan komma från en proxy/WAF, inte leverantörens nyckelkontroll.
Bevara den försiktiga reservationen och demotera inte nyckeln för ett sådant svar; pröva också ett senare anrop genom samma nyckel.

### 2026-11-08 — begränsad maskinväg för läskvitton

- Skilj maskinens HTTP-läsrätt från mäklarprocessens interna servernyckel. Lämna inte ut service_role till ett workflow och kalla den read-only; använd signerad kortlivad identitet, exakt issuer/audience/repo/ref/workflow-bindning och en fast, parameterbegränsad läsfunktion.
- Kräva verklig PostgREST-session även på nya ägar-/server-RPC:er. Testa direkt SQL med falska claims separat från authenticator-vägen. Avsaknad av loggrader och icke-finit kostnad ska ge okänd avräkning, inte ett slutligt 0-kronorskvitto.
- Kör också nattens faktiska självteststartare. Den läser kolumnerna `test`, `ok`, `detalj`; en felaktig kolumn `namn` gav rött trots att det direkt anropade katalogprovet var grönt. Rätta producentens format, inte runnerns kontroll. Nya skyddade workflow-miljöer måste klassas i behörighetsinventeringen även när de bara använder OIDC och saknar DB-hemligheter.
- Dokumentera ett uttryckligt ägarundantag som undantag, aldrig som oberoende ACK. För en leverans där anslutningen saknar miljö-/secret-API: använd en fast main-bunden aktiveringsrutin i de befintliga skyddade CI-miljöerna; flytta aldrig deras nycklar till läsklienten. Supabase-grenen kan stanna på en äldre vy-kolumnkonflikt före den nya migrationen; skilj historiskt replayfel från den nya funktionens testutfall.
- Qodo #654/6718871048: anta aldrig att ZEUS_PRODUKTER_TOKEN når Carneteg/Project-Zeus; dokumenterat scope är produktorganisationen. Ett ägarundantag från separat review ersätter inte läsning av redan postade blockerande fynd. Codex missade kommentaren före merge och rättar före aktivering. Miljöadministrationen tas bort, ägaren skapar main-only-miljön och ingen ny bred nyckel införs. Mutationstesta varje credentialjobs checkout- och main/repo-grind. Ett headerlöst 401 är bara ett rökprov: prova tillförd ogiltig identitet och kräv sedan faktiskt giltigt OIDC-kvitto innan drift påstås verifierad.
- PostgREST översätter no_data_found/P0002 till HTTP 500. Verifiera det exakta SQLSTATE-svaret vid negativa HTTP-prov; acceptera aldrig ett godtyckligt 500 som bevis på behörighetsisolering. Katalogprov och lyckade positiva läsningar ersätter inte parameterproven efter det första avslaget.
- GitHub-repos skapade efter 2026-07-15 använder oföränderliga owner-/repo-ID:n i OIDC-subject. Matcha dokumenterade exakta former mot faktiska signerade claims och bevara separata ID-, workflow-, miljö- och main-grindar. Godkända 401-rökprov är inte bevis för att ett giltigt workflow kan läsa; kräv faktisk positiv OIDC-läsning.

### 2026-11-09 — befolkad dagsbaslinje och senare självtestkontrakt

- Ett självtest som stänger gamla ärenden kan ändå kollidera med dagens signatur:261:s svep skapar avsiktligt högst en dagsrapport även när en tidigare rad är stängd. Isolera signaturen endast inne i befintligt rollbackfall; bevisa tom/öppen/stängd baslinje, samma nattfel före rättning och helradsparitet efter varje körning.
- En äldre kopierad självtestkropp får inte skriva över senare migrationskontrakt. Bevara269:s beslutade261-anpassning och prova271 både på aktuell261/266 och på hela main-kedjan. DDL-vaktens mutationsloggar hör till uppställningens snapshot, inte till det anropade testets effekter. Ingen borttagen assertion eller budgetändring.


### 2026-11-09 — Separera HTTP-diagnos från behörighetsantagande

En generell kontrollkategori som ersatt HTTPError bevisar inte 403 eller saknad
rättighet. Logga bara validerad numerisk HTTP-status, aldrig headers/svar/URL.
Kontrollera producentens checkout-SHA: ett pull_request_target-jobb som kör main
prövar inte PR:ens föreslagna rättning. Redovisa införandespärren utan att bredda
scopes, flytta skrivtoken till PR-kod eller kalla en simulering för löst driftfel.

GitHubs faktiska branchmetadata ska avgöra vilka kontroller som är obligatoriska;
total röd status och blockerande required-check är olika uppgifter. Tolka endast
en sluten mängd kända X-Accepted-GitHub-Permissions-värden till fasta etiketter;
komma är AND, semikolon OR, okänd form förblir okänd. Logga aldrig råheadern.

2026-11-09, Kimi-granskningsväg: en namngiven granskare är inte en startad
modell. Skilj OIDC-identitet för läsning från identitet som får reservera
modellkostnad. Kör bara main-kod, läs hela PR via verifierade blobbar, bind
offert/kvittens till exakt bas/head och behåll kostnadskvittot även vid
headbyte eller ogiltigt utlåtande. Aktivera inte bootstrap utan rätt grind.


2026-11-09, #688: en avslutad utredningsrapport är inte en verifierad leverans.
Ge endast mergeutredningen läsning av den incidentbundna PR:ens låsta kod/diff;
måltext är inte behörighet. Bind task, claimtid, försök, körning och mergeärende
före och efter läsning. Slutför med villkorad uppdatering av samma claim och
kräv en matchad rad. Frys evidens före terminalstatus; en avsiktligt avslutad
task får inte felklassas som återkallad efteråt. Respektera att DB:s feltrigger
kan öka försöksnummer och schemalägga återförsök efter en giltig uppdatering.
Saknat underlag ska ge sista åtgärd VÄNTA, inte ett modellgissat STÄNG.
## 2026-11-08 — Ett äldre driftkvitto får inte skriva tillbaka senare drift

Synka kvittogrenen med aktuell main och för in bara dess migrationsrad. Bevara senare Advisors-baslinje och högsta kartnummer. Bokfört äldre ja kräver motsvarande testfixtur; grön produktionskontroll friskförklarar inte kvitto-PR:ens CI. Källa: #650, röda jobb128635484032/128635484099.

## 2026-11-09 — Textutredning ska rapportera utan filgodkännande

Begränsa 261-utredarens verktyg både i modellbegäran och före verklig dispatch;
prompttext ensam stoppar inte `write_file` från att skapa ett ägarkort. Tillämpa
begränsningen även när DDL-utredningen saknar merge-läsare. Behåll underlagets
claim-/behörighetskontroll och övriga verktygspolicyer; en tillåten verktygstyp
ger ingen ny reporätt. Prova både molnadapter och direkt worker med ett oanmält
skrivanrop, bevarad VÄNTA-rapport och nästa vanliga uppdrags approvalgrind.
Källa: #143/6736685666 och run42621991877, parkerad `write_file`-begäran.
Gemini #694: behandla ett ensamt verktygsnamn som ett namn, inte en teckenmängd;
återställ hela RUN_CONFIG mellan tester så att verktygsfiltret inte läcker.
### 2026-11-09 — Aktiva rollpekare ska följa senaste ägarbeslutet (#649/#681)

Rätta aktiva ingångsinstruktioner till Codex permanenta samordnings- och byggansvar. Bevara äldre
daterade rollbeslut som tydlig historik. När ett äldre roll-PR återupptas, ta inte med dess ersatta
generella AI-ACK-krav: #681:s riskbaserade verifiering och befintliga säkerhets-/ägargrindar gäller.
Läsgranskaren rapporterar utan att ändra head; Codex följer upp dess källbundna lärdomar i nästa
skrivande pass. Källa: #649/6715928050, #649/6716029394 och ägarbeslut #681.

### 2026-11-09 — äldre PR och separata åtkomstfel

- Grön CI på gammalt head överförs inte genom en konfliktlösning. Pröva kvarvarande konkreta fynd innan en gammal PR kallas ersatt eller färdig.
- En copyright-rad är inte ett betrott ägarfält. En denylist för villkorsord gör inte en licensparser fail-closed; neka tvetydig fri text och bevara kraven.
- Skilj Envoys CONNECT403 från produktionsserverns HTTP-status. Ett synligt Vercelteam med osynliga kända projekt och nekad deploymentlista visar anslutningens resursosynlighet, inte exakt vilken grant eller SSO-åtgärd som löser den.
- Ett nytt avvikelsebeslut ska dateras nu och kopplas till den exakta historiska incidenten. Skapa aldrig ett retroaktivt ja för att fylla en revisionslucka.

- Läs om riktiga ägarbeslut före slutstatus: ett svar kan ha kommit under arbetet. Ett nej ersätter inte väntan med ett eget ja; behåll bundna incidenter öppna och ställ inte samma avslagna fråga igen.

## 2026-11-09 — Objektivt modellval och köplats utan falska bevis

- Skilj lyckat API-anrop från godkänd leverans. Använd uttryckliga kvalitetsomdömen och samma prior för alla leverantörer; listordning är inte kvalitet. Spara kostnadsestimat, belastning, aktuellt rollkvitto och uteslutningar före betalt anrop.
- Bevara förmågekvittots ursprungliga tid och pröva utgång före reservation och transport. Ett nytt urvalsbeslut förnyar aldrig ett gammalt kvitto. Ett begränsat historikutdrag bevisar inte ledig kapacitet; läs aktiv belastning separat. Ett kandidatspecifikt läsfel ska inte stoppa en frisk, oberoende kandidat.
- Låt inte ett väntande kontrollplansuppdrag hindra att befintlig byggkö prövas. Behåll låsordningen orderrad före globalbudget; kalla inte bygget från en redan budgetlåst kontrollgren. Aktiv kontrollplans-exklusivitet får tas bort först när worker-/claim-/filisolering är bevisad.
- Budgetens gemensamma5000kr och Växelns separata2000kr är olika samtidiga gränser. Bevara den striktare gränsen; en totalram höjer inte tyst varje delbudget. Källor: sessionens P1-order, #688, #675/#273 och skrivskyddad snapshot16:14UTC; ingen ny produktionskörning påstås.

### 2026-11-10 — Baslinjer: API-val, svarstak och ägarsession

#706 löste den verifierade `tool_choice`-avvisningen. Omgång 6 tog emot alla fem fullständiga dokument men nådde `max_tokens=16000`: 272 148 in, 16 000 ut; 9,2419 kr modell och 0,24 kr moln. Det bevisar accepterat anrop, inte sparad rapport. Den historiska responsens innehållsfördelning är okänd.

#709 förberedde befintlig låg standardansträngning för baslinjer och säkra räknare vid tokenstopp. Uttryckliga val och alla verifierings-, citat-, budget- och ägargrindar består. Automatisk godkännandekontroll avvisade merge som risk för betalda analyser/rapportkvalitet. Exakt-head-bundet ägarbeslut krävs; en annan mergeväg får inte kringgå avvisningen.

Kontrollera molnkvittot innan en pausad task utlovas kunna återupptas: omgång 5 hade inget modellanrop men redan avslutat klar-kvitto med orsak `null`. Omgång 6 låg då i felkön och kunde efter godkänt införande återstartas med ägarens befintliga Kör igen, med samma frysta underlag. SQL-anslutningen är varken admin eller ägarsession; inga claims, räknare eller kvitton manipuleras.

#709 godkändes därefter uttryckligen av Tobias på exakt head `61282dd` och mergades som `da34015` genom ordinarie verktyg. Main-preflight med exakt mergeversion passerade utan exekverare. Det kvittot får inte kallas lyckad liveanalys. Ägaren har senare valt Kör igen; färsk kontroll 10 november 17:45:43 UTC visar samma uppdrag pending utanför felkön, utan claim, bakom fortsatt molnpaus. Den faktiska rapport-/frågekedjan återstår.
### 2026-11-10: prova hela självtestbatchens tid

Fem gröna sviter i en liten provgren är inte ett tidsbevis för en gemensam DO-sats på produktionshistorik.279 stoppades vid serverns120sekunder efter verifierad278. Reproducera med representativ storlek och mät varje hel svit. Paketstyrd delning till separata rollback-anrop bevarar alla assertioner, transaktionsvakter och tidsgränser. Kräv full katalog-/dataparitet efter både misslyckat och godkänt prov. Se279-PERFORMANCE-protokollet; inga historiska migrationer ändrades.

### 2026-11-11 — återuppta äldre självtest-PR mot faktisk drift

En senare migration kan äga fler självtestkroppar än dess huvudfunktion:
279/280 ändrar226,227,229 och lägger modellbevis i261. Jämför alla berörda
pg_proc-kroppar och metadata mot verklig drift innan en äldre kopia införs.
Behåll senare funktioner och historiska regressioner. Versionsvakten ska
stoppa okänd bas; lägg bara till exakt verifierade kanoniska föreversioner.


## 2026-11-08 — Veckofrys och sanningsrättning

Veckan 8–15 november ska Zeus leverera Polymorphic del 1 och rätta drift/tester, inte bygga nya egna funktioner. Håll nya PR till uttrycklig veckopunkt. Bevara historiska migrationer; rätta 255:s testförväntan framåtriktat utan budgetskrivning. Skilj DDL-spår från migrationshistorik och saknad nattlogg från grönt test. Oförändrade riktiga nycklar och isolerade testfixturer gäller även när nattproven är röda. Gemini granskar den faktiskt levererade headen; ingen egen ACK och ingen snävare C-lista före verifierad #645-drift.

## 2026-11-09 — DDL-spår och kroppshash är komponentbevis

Veckopunkt5/#660, Qodo6724414270: kalla inte en saknad migrationsrad bekräftad bokföringslucka innan hela filens lagrade SQL, senare ersättningar, data och ACL stämts av. Skilj MD5(prosrc), MD5(pg_get_functiondef) och filhash. Sex matchande241-kroppar och aktuella eftervillkor bevisar inte historisk DML/ärvda ACL. Behåll oklassificerat tills proveniensen räcker.

Vid avstämning av äldre SQL: jämför avvikande kroppar med senare definitioner på den angivna main-revisionen innan de kallas driftfel.230 har20 originalkroppar och fyra kroppar från237/261/262; också cron-kommandot har senare tillägg. Återinstallera inte äldre SQL för att återställa ett ursprungligt fingeravtryck. Katalog-/cron-konfiguration och historiskt gröna tester bevisar inte aktuell körning eller originalets dataåterfyllning. (2026-11-09, veckopunkt5.)

### 2026-11-09 — roller och historiska bevislänkar

- Jämför övergångsregler med aktuella ägarbeslut, inte bara dokumentets inledning. Rätta vem som samordnar/granskar utan att utöka mandat eller ändra C-listan. Äldre frysta agentpekare ska markeras, inte användas som tillstånd.
- När ett historiskt dokument flyttas ändras basen för relativa länkar. Behåll arkivkopian orörd och länka läsaren till en verifierad oföränderlig originalversion på rätt plats. Kontrollera varje relativt mål i just den revisionen; en aktuell fil på main bevisar inte ett historiskt länkmål.

2026-11-09, veckopunkt5/229: ta med schema-prefix när CREATE OR REPLACE-kroppar
söks i senare källor.252 deklarerar självtestet som public.zeus_selftest_byggorder_budget_229;
en parser som bara söker oprefixat namn missar korrekt match. Jämför också
uttryckliga rollvillkor separat från hela historiska ACL-kedjan.

2026-11-09, veckopunkt5/228: räkna inte DO-blockens dynamiska omskrivningar som
fullständigt jämförda CREATE OR REPLACE-kroppar. Märk separat vad som bara har
markör-/fingeravtrycksbevis; identiska kroppar i228/230 bevisar inte vilken
fil som installerades.245:s korta253-omslag är inte hela självtestet; jämför
också fore253-kroppen, som matchar252, innan någon testförlust påstås.

2026-11-12, Cockpit A (Codex): heltabells-SELECT=false bevisar inte att en
security_invoker-vy saknar läsrätt. Kontrollera SELECT på varje refererad
kolumn samt funktions- och RLS-beroenden. I zeus_secrets är metadatakolumnerna
läsbara medan vault_secret_id förblir nekad. Pass49:s motsatta grundorsak
återtogs i #143/6811800152. Native-läsning är inte ägarens HTTP-kvitto.
Pass51 hittade befintlig autentiserad GET500/57014 efter8098ms och
tidsmatchande PostgREST-stack i månadsmätningen, samt senare GET200.
Läs faktiska loggar med query_logs innan en ny behörighetsväg föreslås;
avbrottsstället bevisar inte en enskild funktions hela körtid. Se
[läsprovet](reviews/COCKPIT-A-LASPROV-2026-11-12.md).

## 2026-11-13 — En ny fail-closed-spärr får inte gå före avstämningen av en redan gjord extern effekt

Vid granskningen av #227 lades kontrollen av projektkontexten före 143:s `avstam_projektleverans`. Ett kontextfel kunde då
sätta ett parkerat uppdrag med en redan gjord push till `failed` utan avstämning. När en ny spärr läggs före modellanropet
ska den ligga efter de vägar som inte kör någon modell men stämmer av något som redan har hänt (push, publicering, kvitto).
Bevisa ordningen med ett test där den nya spärren kastar ett fel medan effekten väntar, och kör testet mot koden före
rättningen. Skriv också granskarens utlåtande i `docs/OVERLAMNING.md` samma dag: ett ACK som bara finns i chatten räknas inte.


2026-11-15, integration av #809 (Codex): vid konflikt i STATUS bevaras mains
hela driftmetadata och endast kandidatens egen post läggs tillbaka. Kontrollera
likhet maskinellt efter att den egna posten räknats bort; annars kan en äldre
gren återinföra redan installerade migrationer som ej i drift.

## 2026-11-15 — Tom stdout från psql bevisar aldrig att ett självtest är grönt

I #832 räknade 319:s regressionsgrind i `tests/db/selftest.sh` ett självtest som rött bara när `psql` skrev en rad på
stdout, och stderr kastades. Ett självtest som kastade ett fel gav tom stdout och räknades därför som grönt, och en lista
över självtesten som inte kunde läsas såg ut som en tom lista. Pröva `psql`:s slutstatus för sig: ett körfel är rött, och
en lista som inte kan läsas eller är tom stoppar provet. Låt bara stdout räknas som utfall (en NOTICE på stderr är inget
rött), och bevisa grinden med ett negativt prov: ett självtest som var grönt före och kastar efter ska göra grinden röd.
Källa: PR #832, head 3787a298, kommentar 6899884913.

## 2026-11-16 — Actions-kostnad: kontrakt.yml är kostnaden, och två spärrar begränsar vad som får sparas (Claude)

- Kontrakt står för omkring 73 % av Actions-minuterna (31 255 av 42 903 min 1–16 nov). Hela avgiften är Linux-minuter. Mät per workflow i Insights → Actions usage metrics innan något ändras.
- Ta inte bort push-triggern på main för att spara minuter: `scripts/auto_merge.py` bevakar CI på varje mergecommit och pausar auto-merge efter två timmar utan CI.
- Hoppa inte över Kontrakt-jobb per filväg: `scripts/kvalitet.fran_ci` kräver `success` (inte `skipped`) på alla fyra jobben, så kvalitetskvittot (#681) går sönder. Kvitto- och DRIFT_JA-PR:er rör dessutom STATUS.json, DRIFT_JA.json och sites-admin, där proven är relevanta.
- Säkert: `concurrency` som bara avbryter PR-körningar (en grupp per PR-nummer). En ny head gör den gamla headens resultat oanvänt.
- Kvarvarande multiplikator: regeln om att grenen måste vara uppdaterad, plus många öppna PR:er, ger en full körning per öppen PR efter varje merge. En sänkning av det kräver merge queue och ändringar i auto-merge-skripten, alltså ett ägarbeslut.

## 2026-11-17 — Kort startunderlag och mandat är skilda saker (Codex, 332)

Okänd kund eller pris ska uttryckas som okänt och blockera beroende steg, inte ersättas av en påhittad nolla eller ett automatiskt Proceed. Prova hela startvägen: en grön rapport-/planvalidator bevisar inte att uppdraget kräver byggmandat. PostgreSQL LEAST ignorerar NULL, så en saknad budgetrad kan inte ensam fungera som budgetspärr. 332:s nya undantag kräver därför uttryckligen befintligt byggmandat, aktuell rapport och matchande plan/order. Provet utan mandat ska vara rött för gammal kandidat och grönt först när uppdraget nekas. Detaljer: docs/reviews/KORT-STARTUNDERLAG-332-2026-11-17.md.

2026-11-17, uppföljning mot Claudes utredning på #884: ett nekat svar kan ändå få sparade delavsnitt från z318. Ett kompakt format ska därför generera ett komplett objekt på nytt, med fast nekandeåterkoppling men utan oprövade avsnitt. Prova också befintliga uppdrags måländringar, inte bara INSERT. När en gammal självtest provar återanvändning av ett äldre format ska dess mall bindas i den återrullade fixturen; ett nytt prov måste samtidigt köra den verkliga nya mallen och visa att det nya beteendet fungerar.

## 2026-11-17 — Följ upp tills införandets faktiska grind är nådd (Codex, 332)

En pushad kandidat är inte slutpunkten. Följ CI och granskning, rätta fynd och utför det isolerade provet inom mandatet. Kontrollera även publiceringsgrinden lokalt mot rollbackfiler: äldre självtesters syntetiska nycklar kan annars stoppa den. Vanlig SQL-strängfortsättning kan bevara exakt original-prosrc utan att publicera en sammanhängande nyckelform; bevisa med riktig schema-/katalog-/ACL-jämförelse och ändra aldrig nyckelgrinden för detta. Ett utgånget Supabase-bekräftelseanrop är inte en tillämpad migrering: återläs basen och redovisa den konkreta verktygsbekräftelsen, inte en antagen identitetsspärr.

2026-11-21, Polymorphic merge-kö: efter C-lista-merge (#961) restacka öppna cursor/-PR:er innan merge-async; prior GODKÄNN gäller bara Exact slutversion. Ignorera `publish`/`rapportera`/`Vercel`/`forhandsvisning` som soft-fail vid merge-poll.

## 2026-11-21 — Molnjobbets timeout-minutes får inte överstiga Zeus tidsgräns (343 L1)

`zeus-project-build.yml` hade fast `timeout-minutes: 240` medan Zeus bokför/svepet vid `zeus_moln_korning_timeout_min` (högst 215 = tid_tak 200 + 15). En hängd körning kunde då kosta ~15,84 kr. Sätt jobbets timeout från dispatch-indata `timeout_min` med fast övre tak 215; default 215 tills `zeus_moln_dispatch` skickar orderns värde. Bevisa med ett prov som läser workflowfilen (`tests/test_moln_timeout_workflow.py`). SQL-uppdatering av dispatch är separat (C-lista + drift).

## 2026-11-21 — Responses failed/cancelled: kasta vid saknad/ogiltig usage, släpp inte reservation (M1)

Efter #991: felvägen får inte bokföra 0 kr. Kasta `usage_missing`/`cost_invalid` så reservationen behålls. Opaka `openai_responses_item` bara med `role=assistant` och `type=reasoning`. Flödesprov med fetch-mock, inte bara strängassert.

## 2026-11-21 — Responses L1–L3 (#991 uppföljning)

incomplete av annat skäl än `max_output_tokens` → `stop_reason error` och HTTP 502 (inte 200). Historik med `openai_responses_item` ska hålla kvar Responses-vägen även utan verktyg (L2). Failed/cancelled med giltig usage ska anropa `rejectCandidate` och `zeus_modellanslutning_rapport` (L3). Kör `tests/vaxel-responses-flow.test.mjs` i `kontrakt.yml`.
2026-11-22, Polymorphic Lab-sec (Cursor, Hosting notes): Demo session mint kräver Cursor viewer (getIdentity); SessionStore har TTL/cap/rate; readBody default 1 MiB; .env.example får inte bära fast VAULT_MASTER_KEY. Privat Hosting + sample data tills hemligheter sätts.

2026-11-22, Polymorphic Offers-auth: GET `/workspaces/*/offers` ska kräva `requireSession`/`requireMutationAuth` som partners och offers/intents. e2e-smoke och hosted-auth.smoke ska asserta 401 utan Bearer.

2026-11-22, Polymorphic Lab-sec2: Demo-session mint sparar `cursorViewerSub`; `requireSession` kräver samma Cursor viewer. Per-session action rate (SESSION_ACTION_RATE_*). Master guide får inte visa färdig VAULT_MASTER_KEY-hex — bara `openssl rand -hex 32`.

2026-11-23, Polymorphic byggkö-stängning: när Demo Lab/G1–G2/Hosting-sec är på main är nästa steg BK-B/C eller discovery — inte fler auto-kö-rader. Markera Lab-sec2 gjort och skriv «Nästa (Tobias grind)» i README.

## 2026-11-22 — Styrning projektvakt även för budget och Godkänn förslag (#904 L1–L3)

Mandattilläggets `data-styr-projekt` + jämförelse mot `styrVisat()` räcker inte ensamt. Budgethöjning och Godkänn förslag (inklusive Godkänn alla) ska bära samma projekt-id i DOM och nekas om det inte matchar det visade projektet. Prova omritning efter projektbyte (P → Q → P) så att gamla knappar inte syns i den nya vyn.

## 2026-11-23 — Cursor kvitto efter C-lista-merge

När Tobias mergar C-lista-PR:er (#1008/#1014): uppdatera `RESERVATIONER.json` till Mergad och parkera stängda kvitto-PR:er (t.ex. #996) i IDEKO i samma pass. Ta nästa rad med byggare cursor; ta inte `kimi-styrning-projektvakt` om ROLLER/kanon pekar om den till Claude.

## 2026-11-23 — Målprofilens RPC-svar och unika uppdrags-id

`zeus_malprofil_satt` (237, i drift) är `returns jsonb` och lämnar ett objekt `{malprofil_id, version}`. PostgREST ger en lista bara för `RETURNS TABLE`/`SETOF`. Klienten ska ändå läsa båda formerna (`blMalprofilRad`) och provet ska täcka båda, så ett list-svar inte visas som misslyckad sparning. När två PR:er lägger uppdragsrader sist i `RESERVATIONER.json`: merga main och behåll varje uppdrags-id exakt en gång. Kopiera inte en annan PR:s rad in i den egna.

## 2026-11-26 — Målprofilsprovet måste anropa sparningen

`test-v3-satt-malprofil.cjs` ska köra `blMalprofilSpara` mot stubbad `sb.rpc` och `esc` ur `sites-admin/src/js/00-start.js` (ingen lokal kopia). Kräv `p_projekt` (inte `p_project`), escapad HTML och att `blUpptagna` ger bara ett rpc-anrop vid dubbelklick. Enbart form/HTML-asserts lämnar mutationer gröna.

## 2026-11-24 — Kommandobryggan 1800 px: fyll, centrera inte

Efter max-width 1800 på `.innehall` (flikar/#1046) fyller innehållet ytan efter sidomenyn på 1920 px (≈1700 px tillgängligt). Gamla `assertGreater(vanster, 0)` från 1020/1600-centrering blir röd. Behåll ≥1600/≤1800; kräv `vanster ≤ 1` (fullbredd), inte positiv centreringsmarginal.

## 2026-11-25 — Tobias: stäng öppna PR, sedan #1046

När Tobias säger stäng öppna PR och gå till en namngiven PR: stäng övriga via set_pr_status, parkera i IDEKO (gren + återstår), behåll den namngivna öppen, merge main + rebuild v3 innan ny Exact. Ägarorder går före KO.md-prioritering för det passet.

## 2026-11-25 — #1046 med inbäddning; rematch efter #1047

Tobias "1046 med inbäddning": Roadmap får behålla synliga uppdragsfält ur RESERVATIONER via `@reservationer()` (L8). Varje main-merge som rör RESERVATIONER.json kräver `node sites-admin/build.mjs` innan push, annars faller `build --check` i klienttester/Kontrakt.

## 2026-11-25 — Växeln planlås: las_familjer, aldrig tyst fallback

Planeringsuppdrag som ska gå till familjer med godtagna planer skickar `las_familjer` (provider-id-lista) i Växel-anropet. Fältet måste finnas i båda request-scheman och i `core.ts` TOP (additionalProperties: false). Filter efter `planRoutes`; tom behållen lista → 409 `ingen_modell` med tydlig text, aldrig fallback till andra familjer. Saknas fältet: oförändrat beteende. Schema är array-only — `null` avvisas (utelämna fältet). Filtrerade rutter får orsaken `utanför las_familjer` i assessment/skip en gång; tidig hoppade-push + skip ger annars dubbletter (unique inkluderar routes/toppRoutes).

## 2026-11-25 — Rematch: behåll grenens uppdragsrad när RESERVATIONER krockar

När main och en `cursor/`-gren båda ändrat `docs/zeus/RESERVATIONER.json`: ta main:s kö (nya rader och Mergad-kvitton) och behåll grenens egen uppdragsrad med exakt `gren` (samma sträng som grenen) och `pr`. `fel_i_uppdragspart` kräver den exakta grenen. Main kan ha nollställt raden till köad med ett kortare grennamn. Bygg om `sites-admin/v3/index.html` bara om `node sites-admin/build.mjs --check` faller, eller om en PR som bäddar in RESERVATIONER (som #1046) redan ligger på main.

## 2026-11-25 — Växeln: ogiltigt strukturerat svar är fel, inte klar

Ersatt 2026-11-26: auto på varje förekomst av ```json är för brett (se raden samma datum). Det som består: saknas eller trasigt block när kravet gäller → `status=fel` med kostnad, sedan nästa kandidat. `typat_beslut` har egen väg.

## 2026-11-27 — Växeln: JSON-kontrollen gäller inte en agentloop med verktyg

Auto-kravet på ` ```json`-block (2026-11-26 nedan) läser bara textdelen av svaret. Agentloopen skickar alltid verktyg, och svaret kan då vara `tool_use` med slutsvaret i `finish_task`. Följd i drift 27/11: Elpriskollens `[OMPLANERA]` fälldes på alla sex modeller med "saknar JSON-block" och modellerna spärrades en timme. Regel: auto är av när `request.tools` är en icke-tom lista; explicit `kraver_json_block: true` vinner. En ny formkontroll i Växeln ska provas mot den verkliga anropsformen från arbetaren (med verktyg), inte bara mot ett textsvar.

## 2026-11-26 — Växeln: smal JSON-kontroll, ren felväg, Tobias mergar

Auto på ```json var som helst i prompten räknar ett giltigt prosa-svar i `las-stor`, `sammanfatta` och `granska` som fel, kostar upp till två försök och spärrar modellen en timme (353). Auto: ta bort inbäddade exempel-staket (` ```json` + `{`/`[` … ` ``` `) först; kvarvarande ` ```json\b` är instruktion. Ordgräns så ` ```jsonc` inte träffar. Explicit `kraver_json_block: true` vinner; `false` stänger av. Omärkt ` ``` ` = saknar JSON-block (medvetet strikt). Beslutet (`status: "fel"`, `nasta: "fortsatt"`, avbryt för las-stor och kontrollprov) ligger i `struktureratSvarBeslut`. Felvägen i `index.ts` måste bokföra `kostnad_sek: cost` (inte 0) — prov i `strukturerat_svar_test.ts` och `test_contracts.py`. `supabase/functions/` står i mergevaktens `C_MAPPAR`: Tobias mergar, Cursor mergar inte. Ingen klient skickar `kraver_json_block` före publicering.

## 2026-11-25 — Växeln: unacknowledged_recent_failure avklingar

Tobias 2026-11-13-regeln (inget mer arbete efter okvitterat fel) hålls i `UNACKNOWLEDGED_HOLD_MS` (1 h). Efter hold blir familjen åter valbar som obekräftad eller med äldre kvitto; annars stänger den ute permanent (mistral-small/gpt-6-luna). Klar efter fel = omedelbar kvittering. Publicering av ändringen kräver Tobias.

## 2026-11-26 — Projektrail (#1091): återanvänd Väntar-på-dig-läsning

Vänsterkolumnen för projekt fylls ur samma `vantarLas`-underlag som fliken Väntar på dig (hook i bakgrundsslingan och öppna fliken), inte via egen `lasSlinga` eller nya bakgrundskällor. Annars höjs `test-v3-glesare-lasning.cjs`-taket. Projektsidan (`#projektsida/<uuid>`) får egna läsningar bara när den är öppen. Beslutkort måste komma från `beslutKort` (41-beslut.js); ingen parallell svarslogik. Klientprov som anropar `BYGGDA.*` direkt måste sätta `aktuellRutt` till samma rutt, annars returnerar vyn tidigt och lämnar kvar HTML från uppstarten.

## 2026-11-26 — Projektrail: ingen global padding, rör inte .topp

Rälen får inte sätta `.app{padding-left:sidobredd+rail}` eller `.topp{margin-left:…}` globalt. Det bryter Zeus layoutkontrakt (`test_bred_skarm_som_mockupen` ≥1600 px efter sidomenyn) och forenklad topp (absolut, `margin:0`) → horisontell rullning vid 761 px. Padding ska ligga under `body.pr-rail-visa`, aldrig på `.topp`.

## 2026-11-26 — Projektrail B1 vs cockpit_live

Beställningen (#1091 / PARITET) kräver kolumnen på alla vyer. `tests.test_cockpit_live` kräver samtidigt `.innehall ≥1600` och `vanster≤1` på 1920 (Tobias 2026-11-24). Räl-padding (~280 px) ger ~1420. Visa kolumnen enligt beställningen; ändra inte layoutkontraktet utan Tobias ja — eskalera krocken.

## 2026-11-26 — Projektsidans Senast hänt

Läs `zeus_handelselogg` med `.eq('project_id', id)`. Client-filter `!h.project_id||…` räcker inte: globala rader bland de N senaste kan tränga undan projektets egna. Fixture-rader måste följa `zeus_handelselogg.row.schema.json` (niva/aktor/kalla_id/typ-enum), annars ger `lasVy` tom lista via catch.

## 2026-11-26 — Projektrail B2: utanför flödet på Zeus

`tests.test_cockpit_live` kräver `.innehall ≥1600` och `vanster≤1` på 1920 (Tobias 2026-11-24). All `.app`-padding utöver `--sidobredd` skapar `vanster > 1` och krymper bredden. Lösning: `pr-rail-visa` visar rälen överallt (fixed, utanför flödet); `pr-rail-skjut` (bara `rutt.niva==='projekt'`) skjuter innehållet. På Zeus: `pointer-events:none` på rälen och `auto` på länkar, annars fångar den forenklad `.fk-mer`. Rör aldrig `.topp`.

## 2026-11-27 — Just nu (#1110): läget före pulsen

Rutan Just nu på cellvyerna ska svara beslut → ägare ur `zeus_projektens_lage` → okänt. Pulsens `orsak` ("Nästa del har ingen byggorder än") får aldrig styra när läget finns. Svarsknappar via `beslutKort` (samma `data-svar` → `svaraBeslut`). Portföljens Just nu-lista läser samma läge.

## 2026-11-26 — Projektrail B3: smal ikonrad (Tobias)

Overlay-räl på Zeus täckte innehållet (B3). Tobias: "Smal ikonrad (Rekommenderas)". Ihopfälld ~56 px (`--railikon`) med `padding-left: var(--railikon)` på `#innehall` (inte `.app`, inte `.topp`, inte `railikon+40`) ger överlapp 0 och `#vy ≥1600` på 1920 (1700−56−40 forenklad-höger). Välj `#innehall`: forenkladens `.innehall:has(#ckSkal…)` har ID-specificitet. Mät `#vy`, inte bara `.innehall`-lådan. Utfälld: `pr-rail-opp` overlay som fångar klick; Escape/klick utanför. Projektnivå: `pr-rail-skjut`. Överlappsprov: `tests.test_projekt_rail_overlap`.

## 2026-11-26 — Projektrail M2: vantarEfterLas

Spegla rälen från Väntar-läsningen via `vantarEfterLas(d)` i `41c-vantar.js`, inte genom att skriva över `vantarBakgrund`/`BYGGDA.vantar` i `63-projektsidor.js`. Annars blir senare 41c-ändringar verkningslösa.
## 2026-11-25 — Växeln hopporsakskoder

Hoppad rad i `zeus_vaxel_log.fel` ska vara en av `HOPP_ORSAKER` (verktyg, format, policy, anslutning, kvot). Fri text mappar via `hoppOrsakKod` i `skip()`; okänd text → `policy`. Publicering av Växeln krävs innan SELECT i drift visar bara koderna.

## 2026-11-25 — Projektmall väntelista mot låtsad adress

K5-mallen får väntelista med `data-url` på `https://example.invalid/...` tills Claude K5 (databas/RLS) är i drift. Skriptet ska använda `content-type: text/plain`, `credentials: "omit"` och aldrig nycklar/cookies. Prov ska fälla hemligheter och kräva samtyckestext + avregistreringslänk.

## 2026-11-26 — Väntelista: kör samtycke och e-post, publicera inte låtsad adress

Regex mot `zeus-vantelista.js` fäller inte att `!samtycke` tas bort. Kör skriptet i en attrapp-DOM: 0 fetch utan samtycke, 1 med giltig e-post. "abc" ska ge 0 anrop. E-post får vara högst 254 tecken. Sidan får inte publiceras förrän riktig mottagare och avregistrering finns; publicering kräver eget ja. Varningen ska vara en HTML-kommentar, inte synlig text, eftersom mallen kopieras till projektsidor.

## 2026-11-25 — Projektmall kontakt mot låtsad adress

K7-mallen får kontaktformulär med `data-url` på `https://example.invalid/zeus-kontakt` tills Claude K7 är i drift. Samma mönster som väntelistan: `text/plain`, `credentials: "omit"`, validera fält före låtsad URL, inga nycklar.

## 2026-11-28 — Inställningssökningen måste visa tabellvärdet på raden

`arbetsyta.budget` ligger i `zeus_workspaces.monthly_budget_sek`, inte i `zeus_installningar.varde`. Raden ska visa det värdet och en knapp Ändra som öppnar den inre `details.inst-rad` direkt. En rad utan ett enda värde ska visa Öppna, inte bara ett rubrikstarkt namn. Kortet Pengar läser förbrukning ur `zeus_cell_ekonomi` (gemensamt och Zeus utan projekt) och modelltrafik ur `zeus_vaxel_log` med status reserverad, klar, fel och osäker. Det gemensamma månadstaket är det enda som stoppar (252). Bygg om `sites-admin/v3/index.html` i samma commit, annars läser `test-v3-installningar.cjs` den gamla sidan. Genvägen Ändra fokuserar summary, inte fältet: `test_setting_shortcut_retains_keyboard_tab_stop` kräver att summary är `document.activeElement`. Stubben i `test_forenklad_brygga.py` får inte ge arbetsytan samma belopp som `budget.manadstak_totalt_sek`, för `test_unknown_summary_and_read_only_protected_routes` förbjuder `5 000` när inställningstabellen inte kan läsas.

## 2026-12-05 — En väntande migration med md5-lås måste läsas om mot drift före merge

407 (#1325) var godkänd och grön, men 410 hann i drift först och ersatte 262:s och 388:s självtester, som 407 md5-låser. En ren uppdatering mot main hade gett en PR som är grön i CI:s stubbaser men stoppar i driften ("har ändrats sedan kartläggningen; ingenting ändrat"). Före merge av en migration som ändrar eller låser befintliga funktioner: läs md5(prosrc) i drift med SELECT för varje låst funktion, och låt slutprovets driftlika bas ta med alla migrationer som har gått i drift sedan PR:en byggdes (här 405, 408, 409 och 410). Efter-värdena räknas fram genom att köra slutprovet lokalt på PG16 och läsa md5 i felmeddelandet.

## 2026-12-05 — En migrations självtest måste rymmas i driftflödets 120 sekunder

407:s självtest körde tolv andra sviter, cirka 146 s i drift (nattkörningens tider i `zeus_natt.result`). Driftflödets torrkörning väntar högst 120 s (`_http`), så körning 47512741374 stoppade med "nätverksfel: TimeoutError; inget ändrat". Läs sviternas tider i `zeus_natt.result` innan ett självtest anropar andra sviter, och låt de långsamma ligga i nattkörningen och slutprovet.

## 2026-12-07 — En migration som ersätter 363:s funktioner prövas inte i kedjans bas

363 (kritisk planering) står inte i `selftest.sh`-kedjans bas utan prövas på en egen driftlik bas i slutprovet. En ny migration som källkontrollerar 363:s `zeus_kritisk_kvar` eller spärr stoppar därför i basen ("är varken 363:s eller …"). Lägg den som 428: `continue` i nummerloopen och ett eget slutprov som bygger basen med `scripts/isolerat_prov.bas_ordning` (som 427:s). Med `ZEUS_428_BAS` (en redan byggd bas) tar en omkörning lokalt under en minut. `zeus_vaxel_log.id` är uuid, inte bigint.

## 2026-12-08 — 426: ett rullat tillbaka ja måste kunna prövas om, och ett självtest får inte låsa text som mutationsproven tar bort

En automatisk godkännare som rullar tillbaka sitt ja när 370 kastar P0370 (ett syskon byggs) måste logga ett eget utfall (`vantar_syskon`) och ha en omprövning som gör hela jämförelsen igen när syskonet är klart, annars står kortet tyst för alltid (triggern går bara en gång). Omprövningen ska bara gå när 370:s villkor inte längre gäller, så att den inte skriver en ny händelse var tionde minut. En länk som skrivs med `update ... where ... is null` loggas bara med `returning ... into` och ett kontrollerat id. Mutationsproven installerar den muterade migrationen: ett självtest som kräver exakt den text som en mutation tar bort stoppar installationen ("mutationen gick inte att installera") i stället för att fällas av beteendet. Låt självtestet pröva text som mutationerna lämnar kvar. Lokal bas för 426: kör basdelen av `teknisk_omplanering_426.sh` en gång till `zeus_selftest_426bas` och sätt `ZEUS_426_BAS`, då tar hela provet cirka 12 minuter.

## 2026-12-08 — Ett jobb med explicit permissions får inget utöver listan

`permissions:` på ett jobb sätter allt som inte står till `none`. Snabbspåret i Kontrakt hade `contents`, `actions` och `checks` men inte `pull-requests`, så `/commits/{sha}/pulls` misslyckades tyst (fångat som "inget bevis") och varje push till main körde om hela databaskedjan: 69 av 69 körningar 1–8 dec, ca 18 600 minuter. Läs loggens motivrad när en besparingsregel inte biter, och lägg till ett prov som slår upp exakt den behörighet varje API-anrop kräver. En etikett som styr dyr CI måste dessutom vara en händelse, inte ett tillstånd: en kvarsittande `klar-for-merge` körde kedjan på 378 headar.

## 2026-12-08 — Gör ägarens text begriplig i klienten, inte genom att skriva om frågan i G0

Tobias kunde inte besluta från Beslutskön: rubriker som "Skyddad merge: #1442 AGARBESLUT …", hashar, CI-länkar och ärende-UUID i brödtexten, och Ja/Nej om head och automatmerge. Frågans text i `zeus_agarbeslut` är samtidigt ett gränssnitt för G0: 272/320 känner igen `'Skyddad merge: #<nr> '` och letar kodversionen i `forklaring`, 306 matchar `'Utredning behöver ditt beslut%'`, och flera självtester skapar frågor med samma text. Därför översätts texten i v3 (`41a-beslut-klartext.js`) per korttyp (bunt, fragat_av, rubrik), och originalet står oförändrat i Detaljer. En ny korttyp i G0 bör få en egen gren i `ktTyp` och en rad i `test-v3-beslut-klartext.cjs`; annars får den bara den allmänna städningen. Kolumnerna `rekommendation`, `risk` och `kategori` fanns redan men visades inte på kortet.

## 2026-12-08 — Integrera en annan parts överlämnade PR utan att röra dess gren

Codex lämnade #1422 och stacken #1425 (bas = #1422:s gren) till Claudes integrationskö, men båda låg 22 commits efter main. Claude skapade `claude/integrera-1422-1425` från main, slog ihop #1425:s exakta head med en vanlig merge och öppnade #1451. Efter fristående GODKÄNN och grön databaskedja mergades #1451 med **merge-commit**, inte squash. Då hamnade båda headarna på main, och GitHub markerade #1422 och #1425 som mergade utan att någon rörde Codex grenar. Regler: integrera via en egen gren och använd merge_method=merge, aldrig squash. Annars når originalheadarna inte main och PR:erna blir liggande öppna. Kontrollera också reservationsrader som står som pågår efter att deras PR har mergats. De låser filer för andra parter (#1328 väntade på tre sådana rader).

## 2026-12-08 — Många parter som lägger till sist i samma lista krockar alltid; ge varje part en egen fil

Varje migrations-PR lade sitt nummer sist i `ej_i_drift` och sin text sist i `driftordning` i `STATUS.json`, och varje driftkvitto ändrade samma rader. 430 (#1427) och 431 (#1437) fick tre sammanslagningar av main var för att lösa `STATUS.json` för hand, och varje sammanslagning gav en ny head och en ny körning av databaskedjan. Git kan inte slå ihop två tillägg på samma ställe, oavsett sortering eller tomrader. Nu registreras en väntande migration som `supabase/migrations/vantar/NNN.json` och läses via `scripts/migrationsstatus.py`; bara driftkvittot ändrar `STATUS.json`. Samma mönster gäller varje register som flera PR:er växer samtidigt.

## 2026-12-10 — Ett nytt uppdragshuvud måste in i molnadapterns projektbundna mönster

433:s förslagsuppdrag (`[TEXTLÄGE] [KLASS:skriva] [ROLL:pm <projekt>] …`) föll 9 av 9 gånger 9–10/12. `cloud_runtime.PROJEKTBUNDET_MAL` kände bara igen BYGGPLAN, OMPLANERA, PROJEKTANALYS, PROJEKTLEDARE och SYSTEMKARTA, så rolluppdragen fick Zeus-briefen och "Arbeta endast med Zeus-noter i docs/cloud/". Modellen vägrade ("annat projekt än arbetsytan"), skrev förslaget som fil i docs/cloud/ (ett write_file-kort som Tobias godkände utan effekt) eller fick Växelns 409 projektisolering, och verifieraren underkände. Regel: när en migration inför ett nytt projektbundet uppdragshuvud, lägg huvudet i `PROJEKTBUNDET_MAL` och ett fall i `cloud/test_runtime.py` i samma PR, och läs agent_events (`agent_decision`, `agent_verification_failed`) innan du gissar på modellen.

## 2026-12-10 — Externa skillpaket: ta mönstret, inte paketet, och kolla vem som redan äger området

Tobias bad om "det som är värdefullt" ur fem öppna agent-skillpaket. Två av idéerna (ny läsare utan sammanhang, motbevis av fynd) hade förslagspanelen redan tagit samma dag (`docs/zeus/FORSLAGSPANEL.md` i PR #1483), och kravprovets skribent ligger i `cloud/` (Codex område) och ägs av tråden som slår på 435. Gör så här: läs registret och öppna planer före analysen, registrera alla kandidater som `reference_only` (testet i `tests/test_reference_registry.py` kräver ägarbeslut för annat), skriv mönstret med egna ord i en skill, och lämna det som hör till en annan ägare som underlag dit i stället för att bygga det själv. Ny spärr i databasen går i Tobias ordning (en spärr i taget), inte före.

## 2026-12-11 — En ny uppdragstyp ska klara ett riktigt provanrop innan flaggan slås på

`produktforslag.aktiv` slogs på 9/12, och förslagsuppdragen föll sedan 12 av 12 gånger av två olika orsaker. Den första var att molnadaptern inte kände igen rollhuvudet och därför gav Zeus-avgränsningen (#1484). Den andra var att modellen letade efter ett leveransverktyg som inte finns (#1495). Varje orsak hittades först efter flera misslyckade försök i drift, och Växeln valde samma modell igen trots verifierarens nej. Regel: en ny uppdragstyp (huvud, roll eller `*.aktiv`) provas före påslag. Prompten byggs i CI som i drift, och ett anrop mot en billig modell ska klara samma verifierare och svarsläsare. Samma felorsak två gånger i rad stoppar uppdragstypen och blir ett ärende; den körs inte igen blint. Plan: H7 och H1 i `docs/zeus/HARNESS-PLAN.md`.

## 2026-12-13 – Projektgränser i planeringsmål (#1540)

Pröva två projekt med egna markörer även i den kapade omplaneringen. Ett prov som väntar sig ett annat projekts markör kan låsa fast en läcka. Kontrollera både direkta anropsrättigheter och varje självtest som låser en ändrad funktions källa. Kör nattprovets, G0:s och slutprovets skilda installationsordningar.

## 2026-12-11 — Ett rolluppdrag behöver veta hur det levererar, inte bara vilket projekt det gäller

Efter #1484 fick 433:s förslagsuppdrag rätt projektavgränsning men vägrade ändå tre gånger (Pant 10/12 22:10–22:35 UTC): "inget produktförslag-verktyg, leverera via uppdragets verktyg". Avgränsningens ord "uppdragets verktyg" fick billiga modeller att leta efter ett verktyg som inte finns; 415 läser svaret ur finish_task:s sammanfattning. Regel: ett uppdrag vars svar databasen läser ur sammanfattningen ska säga det uttryckligen i sin avgränsning (`cloud_runtime.ROLL_BESKED`), och beskedet ska vara rollneutralt: QA:s och supportens regler för saknade uppgifter ("kan_ej_provas", "jag tar reda på det") får inte överskridas av en allmän uppmaning att anta. CI-fälla samma natt: databaskedjan föll först på 343:s fönster 00:00–00:20 UTC och vid omkörningen på 425:s fönster 02:00–02:45 UTC; starta inte en kedja kring midnatt UTC.

## 2026-12-13 – OMPLANERA (#1526, kommentar 7676663687, 0b5c58f)

Pröva även att en profil tillkommer efter godkännandet. Vid delbyte avgör den låsta planens steg kravet. Nya planförslag prövas separat.

## 2026-12-18 – Drift-ja för en migration utan eget självtest (#1649, #1650, körning 50235978365)

zeus-drift-godkand stoppar i forbered när en migration inte skapar något `zeus_selftest_*` utan argument (469: proven låg i 470:s självtest). Kontrollera före drift-ja-frågan att varje nummer har ett eget självtest. Saknas det: lägg ett hashbundet, rollbackbundet läsprov i `scripts/driftpaket/699.json` (som 454 och 469) i stället för att ändra SQL-filen, så gäller drift-ja:t fortfarande. Kvitto-PR:en utan provfil får CI genom en verklig ändring, inte en tom commit.

## 2026-12-18 – Gamla mergade migrationer: pröva alla källås mot drift före drift-ja (#1652, 456)

En migration som har väntat i veckor kan ha källkontroller (md5 av funktioner) som senare driftsatta migrationer har gjort inaktuella. 456 låser elva funktioner; 461, 464 och 466 hade hunnit skriva om självtesterna för 425, 440, 367, 424 och 427, så 456 skulle stoppa med "6 av 11 funktioner stämde". CI fångade det inte, eftersom kedjan installerar 456 före 460–464. Läs varje låst summa i G0 med SELECT innan drift-ja föreslås, inte bara ett urval, och låt en fristående granskare pröva installationen i driftens faktiska ordning. Kontrollera också att en gammal driftordnings "Advisors väntas bli … från …" stämmer med dagens baslinje (383: 27/0/163/1 blev 40/0/176/1).

## 2026-12-18 – En avklippt styrflagga är ingen flagga (Växeln, falsklarm i Idag)

Förbedömningen (klass `klassa`, Haiku) av rökprovets nattmarkör nådde max_tokens direkt efter `[GOVERNANCE_FLAG]` och sparade `governance_escalation: [GOVERNANCE_FLAG]\n\n**Regel:**`. 472 öppnade då ett ägarärende ("En AI-modell stoppade en uppgift") utan regel eller belägg, fast uppgiften gick vidare och blev klar. Läs `zeus_vaxel_log.tokens_out` mot klassens tak och flaggans text innan ett sådant kort tas som ett innehållsomdöme. Rättningen gäller bara tomma flaggor vid `max_tokens` i textklasser; i granska/koda, kontrollprov, las-stor och typat beslut får en flagga aldrig försvinna, även avklippt.

## 2026-12-19 – Ett ägarkort som bara pekar på ett id är inget beslutskort (476, Beslut)

Överlämningsvakten 476 skapar kortet "Överlämning behöver ditt beslut" med förklaringen "Ärende <id>" och Ja/Nej "Följ upp manuellt."/"Arbetet väntar." Tobias: "det här säger mig inget alls". Fyra kort kom samtidigt när 476 sattes i drift, alla för Codex utkast som stått still sedan 14–16 dec, och inget läser svaret. Regel: ett kort till ägaren ska säga vilken ändring det gäller och vad svaret faktiskt gör. När databasens text inte kan ändras (vakter matchar på den) läser klienten underlaget (här zeus_arende och zeus_agent_pr) och skriver klartexten, och klartexten får aldrig lova mer än vid_ja.

## 2026-12-19 – Kör merge-vaktens C-kontroll före varje merge, inte efter (#1668)

K1 del 2 ändrade `cloud/projektpr.py`, som står på C-listan (automerge) i `scripts/merge_vakt.py`. PR:en mergades efter GODKÄNN och grön CI men utan Tobias uttryckliga ja; "rätta k1" i AGARBESLUT gällde bara 485. Merge-vaktens ärende stängdes också för tidigt, och ett löst ärende går inte att öppna igen. Tobias gav ja i efterhand (Zeus-private #13). Regel: kör `merge_vakt.c_orsak(fil)` för varje fil i PR:en innan merge, och läs ärendets `beskrivning` innan det stängs.

## 2026-12-19 – Ett återställningsprov måste tåla senare migrationer på samma funktion (#1673)

485:s X7-prov körde 485:s återställning i en bas med alla migrationer. När 486 skrev om `zeus_produktforslag_rollpaket_433()` stoppade återställningen på sin egen spärr ("485: senare ändring i ..."), och slut-2 blev rött för alla PR:er. Att hoppa över varvet lämnar återställningen oprövad för gott (UNDERKÄNN). Rätt: ett negativt prov att spärren stoppar (savepoint, `\set ON_ERROR_ROLLBACK on`, `:LAST_ERROR_MESSAGE`), rulla tillbaka den senare migrationen, kör varvet och installera den senare migrationen igen.

## 2026-12-19 – En avklippt styrflagga utan belägg är ingen flagga

Natten efter rättningen i #1658 kom samma falsklarm igen: Haikus förbedömning (klassa, 1 000 tokens) av rökprovets nattmarkör hann skriva en regel om budgettak och köp men klipptes vid max_tokens före belägget. #1658 krävde bara att något ord utöver rubrikerna fanns, så flaggan gick igenom. Regeln är nu: vid max_tokens gäller en flagga i en textklass bara om den har ett belägg med innehåll. Annars prövas nästa kandidat, som ser samma underlag och flaggar igen om avvikelsen är verklig. Eskalerande klasser (granska, koda) och avslutade svar är oförändrade. Lärdom: pröva en rättning mot hur svaret klipps i nästa körning, inte bara mot det fall som syntes.

## 2026-12-21 – Teardown: spara formen, aldrig värdena

En teardown av en annans tjänst ska visa hur den fungerar, inte bära med sig dess data. `scripts/teardown.py` sparar
därför frågeparametrarnas namn och JSON-svarens nycklar och typer, plus en kontrollsumma per svar för att se
uppdateringstakten. Värden kan vara nycklar eller persondata. Kör inte verktyget i Actions här: i ett publikt repo
kan alla läsa stegens env (inputs) i loggen och ladda ner körningsfilerna, så vilka referenser vi studerar läcker.
Vänta inte på `networkidle` ensam: sidor med strömmande data (EventSource) blir aldrig tysta.
Lokalt prov: Python-paketet `playwright==1.55.0` vill ha sin egen Chromium-build (1187); förinstallerade
`/opt/pw-browsers` har en annan, så installera med `PLAYWRIGHT_BROWSERS_PATH` till en egen mapp.

## 2026-12-22 – Pröva hela planen på en gång, mot de riktiga spärrarna

Varje spärr i projektbygget säger nej till en del i taget och visar bara sitt första fel, så en plan med fyra fel
stannar fyra gånger. `scripts/provkor_plan.py` kör samma spärrar mot hela planen innan bygget och visar alla fel.
Två fel syntes först då, eftersom ingen spärr letar efter dem: ett låst kravprov som kräver text i en befintlig fil som
delen inte får ändra (delen kan aldrig bli grön; 474 fångar bara filer som saknas), och nya sidor som `.vercelignore` utesluter (delen blir grön men sidan svarar 404).
Pröva ett sådant verktyg åt båda hållen: hittar det stoppen som redan har hänt, och tiger det om planer som gick igenom?
Kopiera inte spärrens regel när den går att anropa: varje kopia i första versionen gav ett annat svar än spärren.
Efterspel samma dag: nästa bygge stannade i del 1 på något provkörningen inte såg. Ordern förbjöd avsändare på nya sidor, medan
K1 kräver den på varje sida; bara gamla sidors fel tålas. Kör man en grind mot koden som den är nu missar man det delen skapar.

## 2026-12-22 – Från drift-ja till kvitto: sex saker som kostade tid

Fem migrationer (497–501) gick från ja till drift samma kväll. Det här fastnade:

- Läs `schema_migrations` precis innan en driftkörning startas. 501 var redan installerad när byggaren skulle starta
  den. Alla sessioner delar GitHub-konto, så körningens `actor` säger inte vem som startade; skriv i tråden före start.
- Kör den migration som höjer advisors sist. `vantar/<nr>.json` anger "från"-talet, och det slutar stämma för nästa
  om ordningen kastas om.
- Driftflödets kvitto-PR får ingen CI, eftersom den skapas med arbetsflödets egen token. Lägg samma commit på en egen
  gren, öppna en egen PR och stäng robotens. Prov som kräver "inte i drift" vänds i samma PR.
- Grenskyddet på main har `strict=true` (avläst 2026-12-22), alltså måste main vara intagen. `CLAUDE.md` säger
  fortfarande false. Varje merge gör därför andras gröna PR:er inaktuella: samla småsaker och fråga vem som står på tur.
- Etiketten `klar-for-merge` ligger kvar efter en push och startar då ingen ny kedja. Ta bort den och sätt den igen.
- Ett rött kontraktsjobb som avbröts vid 10 minuter är tidsgränsen, inte koden. Läs slutet av loggen och kör om bara det
  jobbet. `merge_vakt` räknar dessutom en avbruten dubblettkörning som röd, så dess larm kan vara falskt.

### 2026-12-23 — Actions-loggen är publik: skriv ut utfall, aldrig innehåll

- `print` i arbetaren, agenten och `cloud/` hamnar i en logg som alla kan läsa sedan repot blev publikt. Måltext,
  byggplaner, modellsvar, verktygsresultat och undantags meddelanden hör hemma i `agent_tasks` och `agent_events`.
  Använd `safety_v2.fel_for_stdout` och agentens `_langd_for_stdout`; `tests/test_publik_logg.py` vaktar det.
- Ett undantag från databasen kan bära hela den nekade raden (`Failing row contains …`). Skriv ut typ och felkod.

### 2026-12-23 — Feltexten avgör om databasen kör om uppdraget

- `zeus_tillfalligt_fel` matchar uppdragets feltext mot `exekverare.tillfalliga_fel`. Koden `installation` matchade
  inget, så ett nätfel före start hamnade i felkön fyra gånger och väntade på ägaren. Ett nytt molnfel som är värt en
  omkörning ska säga det i texten ("tillfälligt"), och ett fel som inte är det får aldrig råka göra det.
- Skilj på före och efter att pengar är spenderade. En omkörning före första modellanropet kostar några öre; samma
  fel vid publiceringen hade byggt allt en gång till.

### 2026-12-24: grenprov av 456 (#1540), driftlik Supabase-gren på nio minuter
- En ny Supabase-gren stannar fortfarande vid 217 (071 saknas i historiken). Så blev basen driftlik: vänta tills
  grenen visar MIGRATIONS_FAILED, pausa cron, ge `public` driftens standardrättigheter och spela om historikens
  grant/revoke, kör `tests/db/recovery683_baseline.sql` och därefter 218 och framåt i `x7_lage.py ordning-sen456`
  plus de senare numren i `i_drift`. Filerna hämtas med `pg_net` från repots publika adress på en låst commit och
  jämförs med md5 innan de körs. Jämför sedan funktionernas md5 och ACL med drift före provet.
- Kör filen i en transaktion där cron-jobben slås på före och av efter: 322 och 426 kräver ett aktivt jobb.
- 425:s självtest fall 7 blir rött om hela filen körs med `execute` inifrån en funktion: funktionen letar efter sitt
  eget namn i `pg_context` och hittar det i filtexten. Kör slutkontrollen separat, det är inget fel i 425.
- Supabase-verktygets kostnadsfråga vid `create_branch` når inte ägaren i en projekttråd. Be ägaren skapa grenen i
  Supabase själv; prov och borttagning går därefter utan frågor.

### 2026-12-24: 509, leveranskvittots krav per del (#1760)
- Ett prov av en levererad del ska ha delens egna krav och sidor. Krav ur hela planen underkänner rätt byggda delar.
- Ett kvitto bedöms på sparade fakta. En rättad regel ändrar inte äldre kvitton, och svepet
  `zeus-leveranskvitto-400` gör inget nytt prov. Fyll aldrig i dem för hand.
- Pröva en ny kvittoregel mot en levererad sida utan att skriva: kör `projektpr.webblasarprov` med kraven från
  `zeus_order_provkrav_400` och bara markören `zeus-leveranskvitto` i adressen, och ge fakta till
  `zeus_leveranskvitto_innehall_400` i en SELECT.
- Två migrationer som väntar på drift-ja samtidigt läggs i en gemensam DRIFT_JA-PR. Två PR:er krockar på samma rader
  och kräver två godkännanden av ägaren.

### 2026-12-24: granskarens sakfel stoppar merge (506, 508)
- Ett svep som går igenom flera rader ska isolera fel per rad. Ett enda svar som en annan funktion nekade ("Ogiltig
  överlämning") stannade hela felutredningen (506).
- När molnet stoppar en order måste databasen läsa samma stopp. 508 visade tre vägar där frågan inte nådde ägaren:
  granskningshinder, miljöfel och 339:s återtag när en annan modellfamilj fanns kvar. Pröva varje väg till "ägaren får
  frågan" i databasen, inte bara att ordern stoppas.
- `incidentprov_907.sh` installerar 506 och 508 sist. En ny migration som byter 475-, 485-, 489- eller 497-källor ska in
  på samma ställe, annars faller de äldre provens återställning.
- "403 Forbidden" vid hämtning av `postgres:16` är Docker Hub, inte ändringen. Vänta tills körningen är klar och kör om de
  fallna jobben en gång.
- Kom överens om mergeordningen före databaskedjan. #1761 var grön i fyra delar av fem när #1760 mergades först, och hela
  kedjan (två timmar) fick köras om.

### 2026-12-24 — Sätt en larmgräns efter uppmätt takt, inte efter schemat

- GitHub kör schemalagda arbetsflöden när det finns plats. Ett schema på två körningar i timmen gav fyra per dygn och
  luckor på upp till tio timmar. En larmgräns på två timmar larmade därför varje dag, och ingen läste larmet längre.
  Mät luckorna i drift innan gränsen sätts, och sätt den över den största normala luckan.

### 2026-12-25: läs kravens ord innan ett produktförslag godkänns (502, 505)
- Förslagets krav måste stå ordagrant i planens `klart_nar` (433), och `zeus_order_provkrav_400` läser samma ord. Ett krav
  som bara säger att betalning inte är tillämplig ger ändå kravet på en betalknapp. Pröva kravtexterna mot sökorden med en
  SELECT före godkännandet; efteråt är förslaget låst.
- En migration som kräver en högre numrerad migration, eller en lägre som själv flyttats via `EFTER`, ska stå i `EFTER` i
  `tests/db/x7_lage.py`. Annars installerar provbasen dem i nummerordning och kedjan faller. Kör
  `tests/test_g0_migrationsordning.py` lokalt före kedjan.
- 2026-12-25, Claude: Ett jobb med `environment` kan fastna i `waiting` vid ett driftstopp hos GitHub. `timeout-minutes` gäller
  inte då, både cancel och force-cancel ger HTTP 409, och körningen håller sin concurrency-grupp tills GitHubs egen
  gräns avslutar den (30 dagars väntan, 35 dagar per körning). Byt gruppnamn i
  workflowen (ny grupp påverkas inte av den gamla låsningen) och uppdatera den låsta blobben i `cloud/test_workflow_secret_boundary.py`.

### 2026-12-25: låsta prov som Zeus själv byter (Pant del 1)
- Säger granskaren att låsta prov ändrats: kontrollera först om Zeus skrev filerna. Byggaren kan inte rätta det, så varje
  nytt försök faller på samma sak.
- Ett kravprov skrivs i den del där kravet prövas. Skrivs det tidigare låses det till fel filer.
- En stoppad del läggs inte om av `zeus_byggorder_nasta` efter en ändrad status: (plan, del, försök) är unikt och den
  lägger försök 0. Ett nytt försök behöver nästa nummer.
- Med ett byggskript kräver Vercel mappen `public/`, och paketlistan måste släppas ut i `.vercelignore`.
- Ett databasprov som jämför `string_agg` med en text behöver `order by`. Prov 365 föll på #1796 för att raderna kom i
  annan ordning (K före V), inte för ändringen.

### 2026-12-25: en styrflagga får inte bli ett tekniskt fel (rättning av 508)
- Ändras hur ett svar från granskaren tolkas: pröva även svaret som inte är ett utlåtande. 508 gjorde styrflaggan till ett
  fel, och Växeln spärrade då samma modell i samma uppdrag i en timme. Omförsöket efter en minut kunde aldrig lyckas.
- "Försök med en annan modell" hjälper bara om det finns en annan godkänd familj. Kontrollera det i policyn, inte i koden.
- Granskaren läser hela styrkontraktet. Regler som inte gäller före merge (produktionskontroll, antal försök) måste sägas i
  granskningens instruktion, annars flaggar den på dem.

### 2026-12-25: förenklad Kommandobrygga v3 (#1780–#1785, #1791, #1792)
- `main` kräver att grenen är i fas (strict=true, läst 2026-12-25; raden om strict=false i CLAUDE.md är inaktuell). En merge
  gör andras pågående databasprov ogiltiga, så fråga dem först. Ta in main, granska skillnaden på nytt och kör proven igen.
- Staplade PR:er kan mergas in i sina basgrenar av misstag (#1792 hamnade i #1785, inte i main). Håll dem som utkast tills
  basen är main. Markera klar för granskning före pushen, annars går det inte att merga när proven är gröna.
- Efter en squash av föregående steg: `git merge -s ours origin/main` bara när main och steggrenen har samma träd.
- Lös en granskares trådar när de är besvarade, före merge. Annars larmar vakten om blockerande fynd (#1783, #1785).
- Fråga aldrig ägaren om en databasändring som inte går att installera. 486 låser en gammal md5 och hade gett ett ja utan
  verkan. Pröva mot driften innan frågan ställs.
- En etikett som ser ut som en knapp blir tryckt på. Visa riktiga knappar, eller en mening om varför det inte finns några.
- Uppdatera sidan utan att störa: byt inte ut ett kort medan någon skriver, behåll fokus och rullning, och visa inte ett
  sparat svar som väntande. Ett sparat formulärutkast behöver frågans version i sin nyckel.
- Kontrollera om databasen redan har en väg innan en ny migration planeras. Steg 7 klarade sig med `zeus_agarbeslut`.
- Provfiler i `tests/*.py` ska gå att läsa som cp1252. Skriv typografiska citattecken som `\u201d`.

## 2026-12-26: omstart av en stoppad del (513, #1801)
- Ett besvarat ägarkort är fryst (317): status går aldrig från `verkstalld` till `inaktuell`. En ny fråga om samma sak
  behöver ett eget kort med egen bunt, en rad i `zeus_agarko_klass` och en bunt-funktion som `tests/test_migration_404.py` ser.
- Läs om kortets status i G0 precis före drift. Ägaren svarade på Pants kort medan 513 byggdes, så en migration som bara
  skrev om väntande kort hade inte gjort någonting.
- Ändras en funktion: sök dess gamla md5 i alla funktioner (`prosrc like '%<md5>%'`). `zeus_selftest_stoppad_omplanering_367`
  låser `zeus_stopp_svep_339` och blir annars rött, utan att X7-provet märker det.
- "GitHub svarade inte" är inte "appen är inte installerad". Fånga `GitHubSvaradeInte` före `AppTokenError`, annars får
  ägaren ett kort om att installera något som redan är installerat.

## 2026-12-26: larm som mejlas och mergevaktens falsklarm (#1789, #1802)
- GitHub skriver `cancelled` både när en körning ersätts och när ett jobb når sin tidsgräns. Läs orsaken i check-run-
  annotationerna innan ett avbrott räknas som ofarligt.
- En merge startar egna jobb på samma head. Bedöm CI utifrån det som gällde före mergen, annars ser varje merge ut att vänta.
- Supabase nekar `ALTER ROLE ... SET` för egna inställningar. Sätt värdet i cron-jobbets kommando i stället, och i alla jobb
  som behöver det: larmet om att timsvepet har stannat skickas av morgonjobbet, inte av timsvepet.
- En hemlighet som inte går att läsa tillbaka är inte klar när någon har sparat den. Skicka ett provlarm och kontrollera att
  notisens `skickat_476` i `zeus_agarnotis` har fått en tid. Svarskoden i `net._http_response` räcker inte: 204 kommer också
  när inget larm väntade eller dygnets två platser är slut. 403 är fel ringnyckel, 503 att en hemlighet saknas eller att
  mottagaradressen har fel form, och 502 att mejltjänsten eller databasen svarade med fel.

## 2026-12-26: provarloopen (514)
- En modell som letar fel hittar fel även i en hel produkt. Första rundan underkände den hela sidan 3 av 3 gånger (två
  avsiktliga bokningar kallades dubblett). Prova alltid mot en hel produkt flera gånger, inte bara mot trasiga, och låt
  koden kräva grund, ordagrant citat och återskapade steg.
- Playwrights `networkidle` är redan uppfyllt efter första laddningen, så "Sparar…" lästes som slutläge. Räkna egna
  pågående anrop i stället.
- Vercel bygger inte förhandsversioner för grenar som Zeus app pushar (BLOCKED). Räkna inte med en förhandsadress.
- Växelns idempotensnyckel är uppdrag, klass och löpnummer. Två roller med samma klass i samma körning behöver skilda
  löpnummer, annars får den andra rollen den förstas svar.
- 481:s startgrind stoppar även rättningsordrar i databasprov med påhittade projekt. Stäng av triggern i provets transaktion.
- Playwrights `route()` ser bara den första adressen. En 303 till en annan värd gick igenom spärren tills Chromes egen Fetch
  (CDP) användes. Prova alltid omdirigeringar, inte bara direkta länkar (granskningen av #1807).
- Ett prov som är rött även på main lokalt är inte därmed harmlöst. `test_nightly_isolation` kräver Docker och kan därför
  aldrig bli grönt i molnmiljön, men på GitHub visade det ett verkligt fel: en ny migration vars krav saknas i provets gamla
  bas ska listas med skäl i `docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py`.
- Listan över undantag finns på två ställen: även `tests/db/selftest.sh`. 514 saknades där, och databaskedjan hade fallit först
  vid inläggningen, eftersom kedjan bara körs med etiketten.

## 2026-12-26: krav som en annan del av planen bygger
- Byggaren och granskaren såg en order, inte planen. "Inga annonser utan inbjudan" (annonserna byggs i nästa del) blev därför ett
  sakfel, och byggaren stoppade i rättningen eftersom filerna inte fick ändras. Ordern visar nu planens övriga delar.
- Skriv en dels klart_nar så att allt går att visa i delens egna filer. Det som behöver en annan dels filer hör till den delen.

## 2026-12-26: "GitHub svarade inte" var vår egen adressregel
- Vissa GitHub-datorer (3 av 24 i mätningen) svarar 127.0.0.2 på api.github.com: GitHubs egen vidarekoppling på datorn, med
  GitHubs riktiga certifikat. Vår adressregel nekade den lokala adressen, och byggordern stannade som om GitHub var nere.
- Fel som kommer på 30 ms är inte ett uteblivet svar. Mät från en riktig körning innan du kallar felet tillfälligt.

## 2026-12-26: varje sorts stopp behöver en egen väg vidare
- 513 lät ägaren starta om en del efter granskarens sakfel, men inte efter publiceringskontrollen. Pants del 9 gav därför en ny
  plan, och planeraren tappade två delar som ägaren redan hade godkänt. Gå igenom alla utfall som kan stoppa en del när en
  sådan väg byggs, och skriv ut vilka som inte omfattas.

## 2026-12-26: skriv ut alla krav som kan stoppa en del
- Ordern fick publiceringskontrollens mått för sidans utseende, men inte kraven på avsändare, adress och rubriker. Nästa del föll
  därför två gånger på krav som byggaren inte kunde känna till, och byggaren gissade dessutom projektets adress. När en
  kontroll får stoppa en del ska hela dess kravlista stå i ordern, och ett prov ska jämföra listan med kontrollens egen kod. Skriv listan bara
  där kontrollen körs: ett importerat repo och Zeus eget repo har andra adresser och ska inte få projektets.

## 2026-12-26: den som skriver ett låst prov måste se det provet gäller
- Pant del 11 stoppades av tre låsta prov som var fel. Skribenten såg bara filnamnen och gissade formuleringar, och byggaren fick
  varken ändra provet eller koden. Regel: kan mottagaren inte rätta ett fel ska den som skapade det få se underlaget och rätta
  själv innan bygget börjar. Prova en ändrad prompt flera gånger mot det riktiga repot: första versionen såg rätt ut men blev
  helt rätt i bara en körning av fem. Prova också med samma väg som driften: första lösningen lutade sig mot en modellklass som
  Växeln nekar under bygget, och en tyst except dolde det. En svag modell med uträknade ledtrådar räckte (7 av 8).

## 2026-12-26: läs en regel ihop med reglerna under den
- Innan ett beslutskort om en databasändring skrivs: läs ändringens regel tillsammans med reglerna den ligger ovanpå, och
  räkna igenom det minsta riktiga fallet. 482 fyllde ut korta ordrar till fem krav, och 415 godkänner bara när inget krav
  är mätbortfall. Var för sig såg reglerna rimliga ut. Tillsammans kunde en order med två krav aldrig bli godkänd, och
  kortet nämnde det inte. Självtestet hade bara ett fall med fem krav och var därför grönt.
- När en reserv tar över en migration ska arbetet fortsätta på den ordinarie partens gren, efter ägarens ja.
  `tests/test_reservationer.py` stoppar en claude-gren som ändrar en migration som codex äger, och det provet ska inte kringgås.
- Ett självtest som anropar en funktion som återställningen tar bort går sönder efter återställningen. Provet får då en
  ersättare för funktionen, men ska också kontrollera att ingen återställd funktion fortfarande anropar den riktiga. Annars
  döljer ersättaren en ofullständig återställning.
- Visar en fråga till en modell text som svaret inte får innehålla kommer modellen att citera den, även när felskälet
  skickas med i nästa försök (kravprov, `import.meta`, tre av tre försök). Ta bort texten ur underlaget i stället för att
  bara förbjuda den i instruktionen.
- Räkna hela steget, inte bara det senaste felet. Kravprovens skribent (`gpt-6-luna`) fick fyra påbyggnader i frågan och
  misslyckades ändå i 8 av 24 körningar. `gpt-6.1-sol` gav rätt prov i 7 av 7 för cirka 8 kr per del, och provet blev rött
  i 4 av 4 när koden bröt mot kravet. Prova en starkare modell före den andra påbyggnaden.
- Växelns nyckel byggs av uppdrag, klass, anropsnummer och körning. Byter ett steg till samma klass som ett annat steg i
  samma körning krockar nycklarna, och det senare steget nekas. Pröva sådana byten med en falsk Växel som nekar använda
  nycklar; prov direkt mot leverantören visar inte felet (#1820, granskningsrunda 4).
- En återkoppling som kräver att en viss tid återstår måste jämföras med hur länge bygget brukar ta. Kravprovens förhandskoll
  krävde 10 av 15 minuter, medan byggena tar 5–14. Den hoppades över utan spår
  (Pant del 11, 2026-12-26). Räkna i G0 hur ofta en ny spärr eller hjälp faktiskt körs: här visade `verktyg.klar`, som
  aldrig var två, att inget klar hade nekats. `prov_nekad` och `prov_rott` sparas inte i `zeus_forsok`; det bör läggas till.
- Ett prov som kör kod med slutdatum måste låsa klockan och pröva båda sidor om datumet. `styrflagga_klass_test.ts` läste
  riktig tid, så main blev röd för alla PR:er när provet av billigare modell för kritisk planering löpte ut 2026-12-27 00:00.
  Den som lägger in ett slutdatum söker efter prov som når koden via `index.ts`, inte bara funktionens egna.
- Fråga ägaren om prisrader innan den sista delen byggs, inte efter. Publiceringskontrollen prövas en gång, vid delens inläggning, och
  kan inte göras om. Rader som ägaren har godkänt står som sha256 i `scripts/godkanda_loften.json`, så att ingen behöver skriva
  över hemligheten ZEUS_STRATEGIER_JSON, som inte går att läsa (Pant plan 12).
- Ett krav på hela produkten får inte prövas på varje del. Publiceringskontrollen läser hela sajten när en del läggs in, och
  projektslutet krävde fullt kvitto för alla delar. Delar före kontaktsidan och robots kunde då aldrig bli klara, och det
  märktes först när den sista delen byggdes. Följ ett nytt krav hela vägen till projektslutet med en plan på flera delar (517).
- Kör de självtest som läser en funktions källa innan du ändrar funktionen. 409 och 439 vaktar 400:s självtest med md5, och
  400 vaktar 388. En liten ändring i 388 gjorde därför tre andra självtest röda. En ny funktion som triggern anropar räckte (517).
- "Saknas" i leveranskvittot betyder både att provet inte kördes och att det föll. Innan en brist får ersättas av något senare:
  kontrollera att det senare provet innehöll samma krav (517, granskningsrunda 2). Jämför krav typ för typ: fler sidor är ett
  starkare krav för "sidan svarar" men ett svagare för "formuläret finns på någon av sidorna" (runda 3).
- Prov av en trigger på leveranskvittot ska följa molnets ordning: kvittot blir klart medan uppdraget fortfarande är `running`, och
  `completed_at` sätts efteråt. Provet satte tiden först, så en jämförelse med null syntes inte. Projektbygget hade då stått kvar
  som "bygger" för alltid, eftersom triggern bara körs en gång (517, runda 4).

## 2026-12-27: en omstart lönar sig bara när något har ändrats
- Av Pants stopp i plan 12 gav en omstart utan ny kunskap samma stopp igen (låsta prov, målytor, röda kravprov). Den lönade sig
  när felet var nytt för byggaren eller när orsaken i Zeus var rättad. Samma regel gäller en omstart för hand.
- Registrera ingreppet (zeus_ingrepp_registrera) med orderns id och PR-nummer först när rättningen gäller i drift. Från 521
  är den raden det som startar om delen, så en för tidig rad bränner delens enda omstart.

## 2026-12-27: en modell som inte står i routningen kan inte provas igen
- Ett enda fel från leverantören stänger modellens anslutning, och kontrollprovet som öppnar den igen kräver en rad i
  `zeus_routing`. En modell som väljs i Växelns kod måste därför godtas i `zeus_modellanslutning_prov_tillaten` och i Växelns egen
  kontroll av provet. Annars går arbetet tyst över till reserven för gott.
- Dygnspottarna räknar namngivna modeller. Byts modellen för kritisk planering ska pottarna och spärren få den nya modellen i
  samma ändring, annars går kostnaden utanför taket.

## 2026-12-28: mallen kan inte väljas efter en plan som inte finns, och `!/api/` bygger inga funktioner
- Repot skapas före projektets första plan (383). Det som beror på planen (databas, funktioner) måste därför läggas in när ordern
  byggs, inte när repot skapas.
- `.vercelignore` med `/*` följt av `!/api/` gav noll funktioner i `vercel build`; `!/api` gav dem. Prova en mall med Vercels eget
  byggverktyg (`vercel build` med en påhittad `.vercel/project.json` räcker), inte bara med egna textprov.
- En modell som ska döma om koden uppfyller ett krav måste se koden utan luckor. Rader som doldes för provskribenten (`export const`)
  gjorde att domaren inte såg priset och sade nej. Pröva domaren både mot rätt kod och mot kod med inlagda fel.

## 2026-12-28: en ny sorts stopp måste läggas in överallt där stopptexten läses
- Databasen skiljer stoppen åt på textens inledning ("Granskaren: Sakfel", "K1 stoppar"). Provarens "Provaren: ..." lades till i molnet
  (514) utan att frågan till ägaren (508, 513, 515) och omstarten (521) kände igen den. Sök efter de gamla inledningarna i alla
  funktioner i G0 (`pg_proc.prosrc`) när en ny läggs till, och pröva ordningen mellan stoppen, inte bara varje stopp för sig (523).
- Handvalda fall missade att ett rättat, nyare fel dolde ett äldre orättat. Kör alla ordningar av tre stopp mot två fasta regler i
  stället: det är billigt i databasen (1 728 ordningar på sex sekunder) och hittar det direkt.

## 2026-12-28: pröva en lättad regel mot verkliga fall före första granskningen (524)
- Innan en spärr lättas: kör den färdiga regeln mot de verkliga fallen, inte en skiss. När bara den första spärren togs bort släpptes
  inget fall igenom, för nästa spärr tog över. Den färdiga regeln hade sparat 1 av 24 kort.
- Pröva löftet med fall som byggaren inte har sett, och bygg det provet före den första granskningen.
- Liten vinst och en risk som ägaren uttryckligen har undantagit: lämna tillbaka valet till ägaren i stället för att laga regeln.

## 2026-12-29: en borttagen routningsrad kan göra ett annat provs mutation osynlig (525 och 287)
- 525 var grön i sitt eget prov, men databaskedjans grund föll i `tests/db/startvag_287.sql`, mutation E4. Självtestet för 287 var
  grönt. Mutationen syntes bara när väg 1 fanns i två byggklasser, och ordningen i `koda-stor` avgjorde vilken väg som blev etta.
- Ett mutationsprov ska själv ställa fram det läge som mutationen behöver, och visa att självtestet är grönt i det läget före mutationen.
- Ändras rader i `zeus_routing`: kör `SELFTEST_DEL=grund` lokalt på ett tomt kluster före etiketten. 276, 279–281, 285, 287,
  294, 295, 297, 299 och 302 körs sist, efter nummerordningen, så provet för den egna migrationen hittar inte felet.

## 2026-12-29: ett tomt svar betyder inte att kortet väntar (527)
- `zeus_agarbeslut` med `svar is null` gav åtta plankort som väntande till ägaren. Alla åtta var verkställda eller inaktuella.
  Läs `status` också, eller vyn `zeus_beslutsko`, innan ägaren får en siffra.

## 2026-12-29: ta bort en fråga där den visas, om databasen använder raden (1720)
- Frågan "Skyddad merge" gav ägaren Ja och Nej som inte lade in något. Raden i `zeus_agarbeslut` läses ändå av flera självtester,
  och av mergevakten när ett ja gavs före mergen. Sök efter alla läsare innan en frågetyp tas bort i databasen. Här räckte det att ändra sidan.
- Ett utlåtande kan stå på samma rad som "Granskningsrunda 3/3". Pröva läsningen mot verkliga kommentarer, inte bara mot mallen.

## 2026-12-29: mergevakten kan inte se vem som mergade (533)
- Tobias och Claude delar GitHub-konto. Ett undantag för "Tobias merge" går därför inte att bygga. Pröva beviset i stället:
  fristående GODKÄNN på exakt mergad version före mergen, och gröna obligatoriska prov.
- Läs ett ja smalt och ett nej brett. Ett ja kräver en bestämd rad med hela sha:n. Fri text som nämner GODKÄNN är inget ja,
  och varje senare kommentar från någon betrodd upphäver jaet. Tre granskningsrundor föll på försök att känna igen alla nej
  i fri text. En fjärde föll på förbehåll i samma kommentar som jaet
  ("men merga inte än"). Låt granskaren skriva `Förbehåll: inga` och kräv raden. Den och en regel om ordningen behöver ingen ordlista. Pröva mot riktig historik (185 PR:er) före första granskningen.
- Ändras `zeus_merge_vakt` måste självtesterna 316, 320 och 395 följa med, eftersom de låser källans md5 i kedja.

## 2026-12-29: driftlik provkopia för 516 och 518
- Kopian stannade vid 169, eftersom dess egna cron-jobb hann skapa ett uppdrag. Stäng av cron först och kör sedan resten från repot.
- pg_net skickar först efter commit. Kör `select net.wake()` i ett eget anrop om hämtningarna blir liggande.
- Kontrollera hämtade filer mot git-blob-sha. Hela basen till och med 519 gick på några minuter.

## 2026-12-28: kräv inte av modellen det som koden kan göra själv (idékö 57)
- Sex av sex expert- och domaruppdrag 21–22 december underkändes för att filen inte lästes tillbaka efter skrivningen. Regeln fanns
  bara i verifierarens instruktion, uppdraget sade inget om den, och rådet har ett enda verifieringsförsök. Panelens roller saknar
  dessutom läsverktyget. Ett beviskrav som koden kan uppfylla ska koden uppfylla (`board_memo.ReportReceipt`).
- Ett läskvitto gäller bara den senaste skrivningen. Glöm det gamla innan en ny skrivning prövas, och läs filen på nytt före domen.

## 2026-12-30: ett prov får inte bero på klockan
- Prov 440 satte en uppföljning två timmar fram och jämförde den med 03:46 samma dag. Mellan 00:00 och 01:46 blev provet utan 440
  grönt, och databaskedjan föll. Lägg uppföljningen ett dygn bort, eller ställ klockan i provet.
- Ett klockfel går att visa på minuter: en egen kastbar Postgres 16 startad med `faketime` på felets klockslag, en kopia av provets
  driftlika bas, och provet före och efter rättningen.

## 2026-12-30: mergevakten läste en ersatt G0-körning som röd (idékö 56)
- G0-provet avbryter sin egen äldre körning, precis som Kontrakt. Varje workflow med `cancel-in-progress` behöver samma
  bevis: orsaken i annotationen och en nyare helt grön svit på samma head. Det gav falsklarm på #1746, #1790, #1834, #1849 och #1850.
- Försök inte tolka fri text för att bli av med ett falsklarm. Två regler (lägesrapporten "ej mergad" och ett besvarat
  robotfynd, båda från #1891) föll i två granskningsrundor, eftersom verkliga nej också försvann. Skriv lägesrapporter på #1243
  och aldrig på en PR som väntar på merge. Ett robotfynd märkt high larmar även när det är fel.
- Säg inte "inget larm" direkt efter en merge. Databasen prövar vid nästa svep, upp till en kvart senare.

## 2026-12-30: ersatt körning kräver rätt PR och rätt tidsordning (rättar #1894)
- Codex hittade två fall som #1894 godkände fel: en grön körning för en annan PR på samma head, och en grön körning som var
  klar innan den avbrutna startade. Högre id är ingen tidsordning, och en check run säger inte vilken PR den hör till.
- Första rättningen föll i sin tur på samma sak: PR:er byter head, `/commits/{sha}/pulls` visar inte stängda PR:er från andra
  grenar (#1736/#1738), och `pull_requests` på en check run visar öppna PR:er nu, inte den körningen gällde (#1790).
  Svitens `head_branch` och tiden då en annan PR på grenen var öppen är det som går att lita på.
- Ett slumpprov mot ett eget facit hittar bara fel i sådant som facit känner till. Granska därför också vilka antaganden
  regeln och facit delar: identitet, tidsordning och källa.

## 2026-12-29: en ny producent i zeus_fraga_giltighet ändrar två självtester (532)
- Självtesterna för 341 och 344 listar producenterna i registret, och 343 låser 341:s summa. Sök efter registrets namn i alla
  självtester, inte bara efter funktionens md5, innan en rad läggs till.
- Ett räknande uttryck i samma sats som funktionen som skriver ser inte det nya. Kör funktionen först och räkna i nästa sats.
- Ett läge som stoppar planeringen måste räkna ägarens ord från när den senaste planen beställdes, inte från när den blev klar.
  Annars tappas det ägaren skriver medan planen byggs. Pröva varje väg en begäran kan komma in, även omförsök (356, 383)
  och ett nej till budgeten efter ett ja till planen (400).
- En migration som kräver andra nya migrationer ska också hoppas över i `legacy_pass_probe.py`, annars faller
  `test_nightly_isolation` i CI. Sök efter förra migrationens nummer i hela repot, även i `docs/reviews/`.
- 2026-12-30 (#1899): när ett jobb delas i fler matrisdelar behöver fyra ställen följa med: matrisen, `DELAR` i beviset, villkoret
  för steg som bara ska köras en gång (391) och texterna som nämner antalet. Pröva oberoendet genom att köra varje prov ensamt
  i ett nytt kluster innan delningen, och räkna proven i jobbens loggar efteråt.

2027-01-01, prov 244 och årsskiftet (Claude, orsaken hittad av Codex i #1243): mutationsprov E tömde bara
`zeus_model_prices`, men självtestet läser dagens pris, och från 2027-01-01 kommer det ur `zeus_model_price_schedule`.
Mutationen blev utan verkan och kedjan röd för alla databasändringar. Ett mutationsprov ska först visa att mutationen ändrade det
värde självtestet läser. Samma prisbyte gjorde `old_gemini` i 285 grön: det gamla felet syns bara med det gamla priset,
så den uppställningen låser priset. Kedjan har fler datumfällor: `zeus_selftest_moln_kokopplad` blir falskt röd första dryga
timmen varje svensk månad, eftersom den lägger körningar upp till 61 minuter bakåt.

2027-01-01, 538 (leadregistret, Claude): personuppgifter läcker till loggen genom databasens egna felrader ("Failing row contains ..."). Pröva
all text före skrivningen och byt oväntade fel mot en fast kod med bara sqlstate. Bevisa det med ett prov som framkallar ett fel i skrivningen
och läser både meddelandet och detaljen, och sök ett unikt märke i alla tabeller före och efter raderingen. Ett påhittat projekt i ett prov
skapas i fasen Validering: 481 nekar Bygge utan startunderlag. Upprepning i ett Postgres-mönster går högst till 255.
- 2027-01-01 (538, #1921): Skriv `create policy` utskrivet per tabell, inte i en slinga med `format()`. `scripts/advisors_kontrakt.py` ser aktivering av RLS i en slinga men inte policyer, och räknade fyra tabeller som saknade policy. Kör `tests.test_advisors_kontrakt` före push av varje ny migration; provet låg utanför de riktade proven och föll först i Kontrakt efter 9 minuter.

2027-01-01, formatkrav och verifieraren: två rätta supportsvar underkändes med att JSON-blocket saknades, fast det fanns.
Molnet ger ett enda verifieringsförsök, så ett läsfel fäller hela uppdraget. Kod avgör det som kod kan avgöra: är formatet fel
faller svaret utan modellanrop, och är det rätt får modellen uppdraget och svaret utan formatkravet. Ett kvitto till modellen
räcker inte, eftersom den då fortfarande har sista ordet. Lägg aldrig text ur svaret i det betrodda underlaget.

2027-01-01, Pants privata supportprov (531, 536, 537): ett godkännande som bara står i uppdragstexten godtas aldrig pålitligt av
en granskande modell, och ska inte göra det. Starkare text (536) ändrade inget. Skilj på vad koden kan pröva själv (åtgärden) och
vad modellen ska bedöma (svarstexten). Även därefter föll två av fem likadana ärenden på en AI-flagga, medan tre gick igenom. Är
fallet förutsägbart och frågan alltid densamma ska produktens egen kod lösa det, och AI bara ta avvikelserna. Starta inte fler
likadana prov förrän det första har klarat alla steg. Ett avbrutet uppdrag är inte en avslutad granskning: räkna bara `completed`
och `failed`.

2027-01-01, prov av om lärdomar hjälper (#1926): första provet kunde inte visa något, eftersom modellen klarade alla uppgifter
utan lärdom. Kör ett litet förprov utan lärdom innan uppgifterna låses, med andra uppgifter än provets. Förproven visade
också var minnet gör nytta: `gpt-6.1-sol` gjorde sällan allmänna fel i små uppgifter (4 av 36), men nästan alltid fel som beror på en
egenhet i projektets data som ordern inte nämner (20 av 20). Spara därför projektets egenheter före allmänna råd.
Ett prov som kör byggarens kod måste prövas även som vanlig användare: GitHubs maskiner nekade isoleringen som gick lokalt.
En ny `.sql`-fil var som helst i repot kräver databaskedjan, även om den bara används i ett prov.
2027-01-01, ett nytt steg före ägaren (540): lägg väntan i en egen tabell i stället för en ny status. En ny status i
zeus_produktforslag hade rört varje ställe som läser status forslag. Med en egen tabell räckte det att byta notisen och vyn,
och ett steg som står still kan inte dölja förslaget, eftersom vyn själv slutar dölja det när tiden gått ut. En sida som läser
en tabell med namngivna kolumner slutar fungera mellan deploy och migration när kolumnerna är nya: läs alla kolumner där.

2027-01-01, låst kravprov som delen inte kan göra grönt (Pants plan 15 del 2): provet kom från en tidigare del och krävde ordet
"godkänt" i ett dokument utanför delens filer. Delen byggdes klart för 35 kr innan byggaren stoppade ordern för det. Omprövningen
efter bygget fanns redan, men nås aldrig om byggaren stoppar i stället för att anropa klar. Pröva därför före bygget det som bygget
inte kan påverka. Provkörningen av planen sa "K1 inte kört", och det lästes som en upplysning: kör repots låsta prov mot main innan
en plan får ja, ett rött prov som bara läser filer utanför delen är ett stopp i väntan. En domare som får flytta provet fritt citerar
gärna kodrader som delen sedan skriver om; säg vilka filer den inte får citera. Pröva instruktionen med den riktiga modellen på det
verkliga fallet, flera gånger, innan den enda omstarten används.

2027-01-01, ett krav på bevis som delen inte kunde ta fram (Pants plan 15 del 2, försök 2): ordern krävde prov mot ett riktigt
DOM-träd, men paketlistan låg utanför delens filer. Byggaren skrev en egen DOM-modell och granskaren underkände den med rätta.
Sänk då inte kravet och mjuka inte upp granskaren. Låt Zeus lägga in verktyget före bygget, som databasgrunden. Visa att beviset går
att ta fram innan nästa betalda försök: samma sju prov kördes med jsdom mot den underkända koden och var gröna. Kontrollera också
alltid i planen att varje klart-när går att bevisa med filerna som delen får ändra.

2027-01-01, kvalitetskontrollen (415) kunde pröva 1 av 31 krav, eftersom testresultaten aldrig nådde den (Z019). Med bevis per
orderrad blev det 4, 7, 10 och 11 av 31 vid fyra omkörningar av samma leveranser (tre olika markörtexter), eftersom kontrollens instruktion inte säger vad
bevisen betyder; med en sådan mening blev det 14 av 31 två gånger. Målet 20 nåddes inte. Kör alltid en AI-bedömning mer än en gång
innan en siffra redovisas. Den fristående granskningen hittade att ett rådgivande bevis ändå kunde ändra utfallet: markörens text
innehöll en siffra (400 räknar den som ett värde på sidan) och provet kördes i byggytan före K1. Prova en rådgivande kontroll genom
den riktiga kedjan, med och utan den, och kräv samma utfall. Resten beror mest på hur raderna är skrivna:
flera saker i samma rad, "filen är orörd", "journalen anger" och sådant som kräver riktig databas eller en annan enhet. En rad i
Klart när ska vara en sak som ett prov kan visa. Prova bevisvägen på verkliga gamla leveranser innan den mergas, och hämta underlaget
ur G0 med kontrollsummor: en avskrift för hand saknade två fält. En provfils namn som börjar med streck blir en flagga till node.
Databasprovet X7 går att köra lokalt på några minuter: `PGHOST=/var/run/postgresql sh tests/db/incidentprov_907.sh zeus_selftest` som
postgres-användaren. Utan PGHOST stannar det i panel_470.sh, och det är inget fel i migrationen.

2027-01-01, fynd ur molnbygget utan migration: en rapport som bara ska läsas kan sparas som en rad i `agent_events` med
molnbyggets befintliga nyckel. Det kräver ingen databaskedja. Spara aldrig fynden i jobbloggen, som är publik. Läs ordern ur
`zeus_byggorder`, inte ur `order['mal']`: där ligger också tidigare försök, och de ger falska stopp.

2027-01-02, urval av lärdomar (539): kör ett nytt urval mot de gamla ordrarna, en i taget med bara det som fanns då, innan
granskningen. Det visade att tre nästan lika K1-fel tog alla platser, vilket de påhittade fallen inte hade visat. X7:s bas går att
bygga lokalt med PG16 på cirka två och en halv minut: pröva en ny migration där innan den går till databaskedjan. Mät båda mottagarna: jämförelsen gällde bara byggaren och missade att gamla
beställningsfel trängde ut alla sakfel för planeraren. Byggarens text räknas ut på nytt när bygget startar, så uppdragets sparade
mål (`agent_tasks.goal`) visar inte säkert vad byggaren fick.

2027-01-02, provaren (514): ett serverfel i driften är inte alltid ett fel i koden. Pants ägarsida svarade 503 för att ägarens kod med
avsikt inte var satt, och delen skulle byggas om. Skilj på produkten och driftens inställningar innan ett nej kostar ett nytt bygge.

2027-01-02, migrationsnummer: lås numret med `scripts/reservera_migration.py` innan SQL-filen skrivs. Att skriva numret i en fil räcker
inte. PR-kontrollen hoppas över lokalt, så 539 blev röd först på GitHub. Kör den på en provmerge med `GITHUB_ACTIONS=true`,
`GITHUB_EVENT_NAME=pull_request` och `GITHUB_HEAD_REF` satt till grenen.

2027-01-02, drift-post: `datum` i `DRIFT_JA.json` är dagen då citatet sades, inte dagen då posten skrivs. Skriv bara krav i `vantar/<nr>.json`
som SQL:en verkligen har. 539 angav 535 utan att använda den, och driftflödet hade stoppat.

2027-01-02, råd från granskaren: be bara om ett råd när ordern är en rättning, och släng ett råd som är för långt i stället för att klippa
det, för ett avklippt råd kan säga motsatsen. Spara det sist i körningen, annars kan en del som faller efter mergen lära ut fel sak.

2027-01-02, gränser i kontroller (idékö 57): räkna ut vad det minsta godkända svaret kräver innan en storleksgräns sätts. Styrelsens rubriker
tog ensamma 2 400 byte mot ett tak på 1 800, så inget memo enligt rollen kunde godkännas och modellen skrev om samma text åtta gånger.
Låt provet läsa kraven ur rolltexten i stället för en påhittad kort rapport.
