# Läget och planen för Zeus

## 17 november: kort startunderlag, kandidat 332 (Codex)

Tobias har beställt korta konkreta baslinjer och start av oberoende arbete trots okända affärsuppgifter. Separat gren `codex/koncis-baslinje-20261117`; Claude underrättad i #143. Rapporten har fem avsnitt, null för okända mål och stegvisa beroenden. Inget Proceed skapas av modellen. Byggplanens ja, mandat, budget och externa beslut består. Lokalt PG17-prov av verklig rapport→plan→order→uppdrag och återställning är grönt. Ej i drift; CI, Claude-granskning och Supabase-prov återstår. [Underlag](../reviews/KORT-STARTUNDERLAG-332-2026-11-17.md). #883 överlappar testkedjan: registrera 332:s nya prov i delningen om den införs först.

## 16 november: prisraden för GitHub Actions som migration 323

315 (GitHub-slutavräkning) är i drift men `zeus_github_priser_315` är tom, så varje
avräkning blir `pris_saknas`. 323 lägger in GitHubs officiella pris för Linux 2-core
(0,006 USD/min, docs.github.com, läst 2026-11-16) gånger Zeus försiktiga kurs 11 kr/USD:
6,6 öre/min för `ubuntu-latest` och `ubuntu-24.04`, giltigt 2026-11-16 till 2027-02-16
(sedan ny avläsning). Tobias 2026-11-16: "det ingår i ditt mandat". Källkontroll mot
315:s avräkning i drift, idempotent, stopp vid annan överlappande rad, självtest
`zeus_selftest_github_prisrad_323`, återställning som vägrar efter kvitton. STATUS
(`ej_i_drift`), `tests/test_migration_323.py`, prov i `tests/db/github_prisrad_323.sh`.
Advisors väntas bli 23/0/160/1 från 23/0/160/1 (324 i drift först). Drift-ja i
`DRIFT_JA.json` bundet till SQL-filens sha256; fristående granskning GODKÄNN EFTER RÄTTNING på
f8a4f1c5 (rättningen gällde STATUS och testet, inte SQL). Claude äger.

## 16 november: Växelns betaladapter övertagen av Claude, omnumrerad till 324

Tobias 2026-11-16: Codex är ur loopen, Claude tar över #809 ("Ta över och slutför,
granska och drift ja"). Codex gren `codex/vaxel-reservation-receipt-20261114`
(31413c16) är orörd; arbetet går vidare på `claude/311-vaxel-reservation` med main
`d1ecfebd` inmergad (LESSONS, LAGE och STATUS lösta så att båda sidor står kvar).

Main har 322, och drift-grinden nekar ett migrationsnummer som inte är högre än det
högsta i föräldern. 323 är upptaget av `claude/323-github-prisrad`, så 311 heter nu
324 i allt (fil, tabell, RPC, självtest, prov och Växelns anrop). Bara namnen och
källkontrollens md5 ändrades; logiken är densamma som Codex 311.

Nativeprovet är gjort på en Supabase-gren som rekonstruerades minimalt med driftens
definitioner (grenar stannar vid 218). Migrationen var byte-lik med filen. RPC-svaret
med service_role är ett objekt; Växelns kvittokontroller godtar riktiga svar; replay
och ny HTTP på en reserverad eller avräknad nyckel ger 409; avräkning utan rad eller
med avvikande värde ger 500; anon och authenticated nekas. Efter återställningen
nekas service_role och historiken står kvar; ominstallationen ger självtestet 6/6.
Advisors väntas bli 23/0/160/1 från 22/0/160/1. Grenen är borttagen.

Drift-ja fanns i `DRIFT_JA.json` (#857). 324 är i drift sedan 2026-11-16 19:34 CET
(zeus-drift-godkand run 43930100291): självtest 6/6, advisors 23/0/160/1. Nya Växeln
publiceras därefter från main.

## 16 november: nattfixen övertagen av Claude, paketerad som migration 322

Tobias 2026-11-16: Codex är ur loopen, Claude tar över nattfixen från början till
slut ("Ta över allt"). Codex gren `codex/nightly-isolation-20261115` (5e93b40c) är
orörd; arbetet går vidare på `claude/nattfix-isolering`, med main `26132a0d`
inmergad (konflikterna i LAGE och IDEKO lösta så att båda sidor står kvar).

Produktionen är oförändrad: natten faller fortfarande efter 120 s (run 73795,
16 november 02:15–02:17 UTC), senaste rad i `zeus_selftest_logg` är 10 november.
Läst med select: hela natten tog 44,8 s den 10 november och slog i 120 s från den
11:e, efter bland annat 279. Ingen enskild prognosfunktion är långsam (N2, se
[paketet](../reviews/nightly-isolation-2026-11-15/README.md)); summan i en sats är felet.

Runner, inställningstest och cronbyte är nu `supabase/migrations/322_natt_isolering.sql`
med återställning, självtestet `zeus_selftest_natt_isolering_322`, STATUS (`ej_i_drift`),
`tests/test_migration_322.py` och ett prov sist i `tests/db/selftest.sh`. N8 (mutant X5)
fångas av acceptansprovet och N9 (omkörning samma dag) är rättad. Införande bara genom
`zeus-drift-godkand` efter Tobias hashbundna ja i `DRIFT_JA.json`; återställningen tar
bort schemat zeus_natt med dess kvitton (destruktiv, kräver Tobias). Utkast-PR, CI och
granskning av slutversionen återstår. Claude äger.

## 16 november: Claude tar över 315 från Codex (#817)

Tobias 2026-11-16: "Ta över allt". Claude har mergat main (316–319 i drift)
in i Codex 848dda82 på claude/315-slutavrakning. Patchen av
zeus_selftest_moln_kokopplad (execute av pg_get_functiondef) är omskriven till
statisk create or replace i migration och återställning, så att isolerat_prov
kan prova 315; ny SQL-SHA256 e356b6e2…8fbc, rollback 150d008b…39ff (även Geminis fynd på #843, 174:s självtesthjälp och granskningens P2: körningar utan run_id stängs som okvitterade på sitt tak i sin månad med ägarärende, och utan minutpris reserveras taket per körning i stället för det globala taket).
Codex-grenens drift-ja för 315 gäller inte ny SHA och togs inte med: ett
nytt ja kommer i en separat DRIFT_JA-PR. Molnet är av tills 315 är infört och
provat med en prisrad för GitHub och ett provuppdrag för 2–5 kr.

## 15 november: M1 beslutad och införd i nattkandidaten — Codex

**Senaste byggsteg, H2:** [midnattsracet på347e28ae](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6899528181)
är rättat i kandidaten genom en enda klockavläsning per kontrollanrop.
Ett nytt tidsgräns-/mutationsprov ingår i befintlig CI-ingång. Historiska
dygn behåller sina kontrollrader. Verifiering redovisas i paketets
`current_h2`; tidigare S1/M1-bevis nedan gäller sina äldre kodversioner.
Ingen merge eller installation följer av rättningen. Codex äger bygget;
Claude ska läsa den nya exakta headen. S2/PR-kötaket och driftgrindarna består.

**Uppföljning av [Opus slutläsning6899122884](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6899122884):**
H1/M1/M2 är godkända i sak. S1 (falskt grönt i Sites med fler än200
loggrader) är återskapat mot73a56d54 och rättat i kandidaten: dagens
passkontroll får ny tidsstämpel; äldre Stockholmsdagar bevaras. Fyra
206-postersscenarier ingår i det ordinarie acceptansprovet. PG16:s tre
CI-ingångsprov passerar lokalt142,551s. Ny head kräver Claudes omläsning.
S2 (faktisk GitHub-kod-CI) kvarstår; sju ordinarie öppna PR:er ligger
över taket tre. Ingen extra PR skapas och produktionsfelet är kvar.
Se paketets senaste verifiering; äldre fullpass nedan är historiska.

Tobias godkände nattens acceptanskriterium i
[#143/6897439544](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6897439544)
och beställde ”inför och verifiera kriteriet”. Samma nattgren integrerar
mainadd7fecd. Detta är ett kandidatbygge, inte installerad drift.

Ordinarieprov och299 körs i samma pass.226 bevaras och provas separat
under planerat underhåll. Rapporten visar alla tre grupperna, skiljer körda
sviter från inventerade och visar **Pausad / aktivering ej verifierad**
under molnpaus. Avbrott, saknade kvitton, verkliga testfel och ändrad
version/konfiguration kan inte ge grönt. Underhåll varken skapar ett eget
grönt nattkvitto eller ändrar tidigare nattloggar.

**Ny faktisk verifiering efter M1:** PG16/PG17.6 vardera 134 acceptanskontroller,
45 runnerkontroller och 20/20 fångade mutationer. H1 mot riktiga legacy-vyer:
18 kontroller på PG16. Befintlig unittest-CI-ingång: 3/3 lokalt godkända.
Fullpass 16:32–16:42UTC på bas add7: 186 katalogposter,185 körda i nattprofilen,
184 ordinarie sviter passerar, 1444/1446 assertioner inklusive 299:s 0/2 under paus.
226 provas separat 36/36. Nattstatus Pausad, aktivering ej verifierad;
inget grönt stabilt dygn. Nattkommandot tog 484,0 s, maxsvit 46,5 s,
0 timeouter. Ägarstate och runtimeparitet är bevarade; samtliga egna
provcontainrar borttagna. Detta är lokal intern verifiering, inte native
pg_cron, faktisk sluthead-GHA eller oberoende Claude-ACK.

Efter fullprovet tillkom main `ce5e1586` (#836), enbart 316:s driftkvitto
och STATUS. Dessa två filer är införda byteidentiskt. Samtliga 289 indata
till fullprovet är verifierat identiska mellan den provade basen add7 och
ce5e; ingen runtime- eller provkod ändrades i denna metadata-integration.
Fullpasset ovan behåller sin faktiska bas add7 och sina ursprungliga tider.
23 riktade status-/migrationsprov passerar efter kvittointegrationen.

[Exakt acceptans, kvittobindning och prov](../reviews/nightly-isolation-2026-11-15/ACCEPTANCE.md).
Maskinbeviset i samma paket redovisar den aktuella verifieringen;
underliggande K8-kvitton nedan gäller uttryckligen sina äldre heads och
har inte omklassats. M1:s ägarfråga är besvarad. Slutheadens granskning,
GitHub-kod-CI, nativepg_cron och ordinarie införandegrindar kvarstår.
Codex äger bygget; Claude granskar slutversionen. Ingen ny PR,
produktionsinstallation, molnflagga, kostnadsreservation eller schemaändring.

## 15 november: K8 återverifierad efter 317:s merge — Codex

Main fick317 somf2774113 under publiceringen av nattkandidaten6604.
Codex tog därför in den nya basen byteidentiskt i samma nattgren. Nattens
runner/settings/cutover/rollback är oförändrade; 317:s nya skydd bevaras.

Nytt fullpass15:27–15:37UTC:186/186 riktiga sviter kvitterade,185
passerar,1480/1482 assertioner,0timeouter,543,4sekunder,max51,0.
31721/21 och31625/25 passerar inne i nattloopen. Endast299 är
blocked_context0/2 under ägarpausen. Helheten förblir failed och ger fel;
inget aktiveringsprov räknas som grönt. Ägarstate och runtime oförändrade.
289main-filhashar verifierade; native-katalogens184 plus316/317 körs.

13riktade Pythonprov, inklusive båda riktiga PG16-integrationerna, är
gröna efter integrationen. De tidigare1586Python (16skip) och953molnprov
gäller bas94b9 och bevaras som sådana; runtimekoden i M2 är oförändrad.
185-passkvittot nedan gäller också94b9, inte den nya integrationsversionen.

Detta är fortsatt intern lokal verifiering. Faktisk sluthead-CI, Claude-
slutgranskning, nattkontextens acceptans, nativepg_cron och ordinarie
införandegrindar återstår. Ingen ny PR, produktionsinstallation, budget,
molnflagga eller schemakonfiguration har ändrats. Codex äger beredningen;
Claude ska granska slutversionen. Det avbrutna kostnadsförsöket återstartas inte.

## 15 november: K8:s M2 verifierad, nytt fullpass på aktuell main — Codex

Tobias ”kör 1” återupptar den befintliga nattkandidaten. Main94b9 är
integrerad med 316 och 318:s driftkvitto bevarade. Ingen ny PR, migration,
produktionsinstallation eller ändring av molnflagga/schema har gjorts.

Nykört i nätlösa PG16/PG17.6: 45 runnerkontroller och 15/15 riktade
mutationer på båda versionerna. Per-steg-källhash, ACL och ägare stoppas
före anrop; pågående cronjobb stoppar cutover. H1 före/efter mot de
riktiga legacy-konsumenterna:17/17 på PG16. Ny unittest-ingång kör de
riktiga SQL-proven i befintlig Python-CI; ingen workflowfil ändras.
Lokalt1586 Pythonprov OK (16 skip; de två nattproven körda),953 molnprov
OK. Dessa är intern verifiering, inte faktisk sluthead-CI eller Claude-ACK.

Fullpass15:07–15:16UTC:185 riktiga sviter kvitterade,184 passerar,
1459/1461 assertioner,0 timeouter,530,1sekunder. Endast299 är
blocked_context0/2 under ägarens molnpaus.226 har36/36. Helheten är
fortsatt failed och kommandot ger fel; blockerat räknas inte som grönt.
288 main-filhashar är verifierade. Färsk native-katalog har184 sviter;
main tillför316 och dess kända272-ersättning, uttryckligt versionsbundna.
Första förkontrollens stopp på just272 är bevarat, inte grönförklarat.

Kvar: faktisk sluthead-CI efter PR-plats, ny Claude-slutgranskning,
acceptanskriterium för separata nattkontexter, native pg_cron, numrerad
paketering och ordinarie införandegrindar. Codex äger fortsatt beredning;
Claude granskar. Det avbrutna Supabase-kostnadsförsöket återstartas inte.
Äldre noter nedan gäller sina daterade versioner.

## 15 november: nattfixens H1 rättad lokalt, ny slutgranskning återstår

Codex har rättat Claudes H1-fynd om falskt gröna delpass på den befintliga
kandidatgrenen. En uttrycklig röd passkontroll skyddar legacy-vyerna tills
hela passet är godkänt. A/B mot de riktiga tre konsumenterna reproducerar
60/184 som grönt före rättningen och rött efter; även avbrott före finish,
watchdog och dygnsgräns är provade. 17 H1-kontroller och 40 regressioner är
gröna lokalt i nätlös PG17.6. Blandade kontextfel maskerar inte längre
riktiga fel. Detta är intern byggverifiering, inte motparts- eller nativeprov.

Äldre fullpass gäller b92369e3 och överförs inte till den nya runnern.
M2 om CI/mutationer, separata nattkontexter, ny Claude-granskning och
införandegrindar återstår. Inget är installerat: produktionsrun 68269 föll
fortfarande på 120 sekunder vid läsningen 11:23 UTC, och senaste hela
logg är 10 november. Molnexekveraren förblir pausad. PR-taket är överskridet;
ingen ny PR skapas. Codex äger rättning och fortsatt verifiering.

## 15 november: nattfix provad lokalt, införande återstår — Codex

Tobias godkände rekommendationen att isolera sviternas transaktioner och
tidsgränser. [Kandidaten](../reviews/nightly-isolation-2026-11-15/README.md)
på `codex/nightly-isolation-20261115` bevarar samma cronjobb och schema;
ingen produktion eller global timeout har ändrats. Veckopunkt 4.

Nätlös PG17.6, JIT av, 3988 syntetiska loggrader och ursprungliga
runtimefunktioner: alla 184 lokala sviter körda och kvitterade utan timeout;
183 sviter gröna, 1434/1436 fall. Underhåll 226: 36/36. Aktivering 299: 0/2
eftersom molnet förblir pausat; detta är ett redovisat kontexthinder,
inte en grön helhet. Main har fått 318:s extra svit; produktionen hade
fortfarande 183 vid läsningen 09:18 UTC. Inställningstestets loggrad är
rättad och exakt återställning provad. Inga gamla fall har tagits bort;
prestandaförslagen används inte.

Produktionens senaste natt är fortfarande 68269, failed efter 120 sekunder;
senaste sparade helhet 10 november. Lokala prov är inte native-/produktionsbevis.
Slutläsningen 09:32 UTC visar 184 definitioner efter annat arbetsspårs
318-införande; nattfunktionen och felet är oförändrade. Ny main 91fde006
ändrar godkännandeposten och två testfiler, ingen runtime-SQL, jämfört
med provbasen. PR-taket är fortsatt
överskridet: sju vanliga och automatiska 794/830 vid slutläsningen;
ingen ny PR öppnas. Codex äger fortsatt beredning efter plats i kön:
Claude-slutläsning av exakt version, CI, native/pg_cron och återställning,
därefter konkret ägargrind och ordinarie driftflöde. Det avbrutna
Supabase-kostnadsförsöket återstartas inte.

#809 har separat versionsbunden CI: fyra kodjobb gröna på 427ab1c9 i 43694358194;
faktisk Claude-slutläsning och nativeprov kvarstår. Ingen merge/drift.

## 15 november: 310:s merge bevarad i ny 311-integration

Under Codex integrationsarbete mergades #799 i en annan process som
main `b4be9326` från granskade e3d37870. 310 är mergad, inte påstått
nativeprovad eller installerad. 311-integrationen tar nu in även denna
main. STATUS bevarar alla main-poster och lägger endast till311 som
väntande; DRIFT_JA och 310:s filer bevaras exakt från main.

selftest.sh sammanfogades utan konflikt. Dess exakta 311-ändringslista
mot b4be är identisk med e574:s ändringslista mot f277; 310:s hela block
finns kvar. SQL311, rollback och Växelns runtime/beteendeprov är
byteidentiska med e574. Ny CI krävs på den nya headen. Den kortlivade
157a62e2 gällde föregående main1bd och har inga återanvända CI-kvitton.
Shellsyntax och23 riktade metadata-tester passerar lokalt; inga nya
runtime-/nativeprov påstås. M1 lämnas exakt73a56d54 för Opus oberoende
slutgranskning. Ingen merge av809, drift, ny provgren eller reservation.

## 15 november: main f2774113 integrerad efter Claudes slutläsning

Konflikten efter 427ab1c9 är löst med aktuell main som grund. STATUS
bevarar samtliga main-kvitton och lägger enbart till 311 som ej i drift.
DRIFT_JA bevaras byteidentisk med main; #833:s förslag tas inte in här. Självtestskriptet
är en riktig trevägssammanfogning; dess tillägg mot main är exakt samma
tillägg som 311 hade mot sin gamla bas. Shellsyntax är grön. Ingen
runtime-, SQL-, rollback- eller beteendeprovsfil ändras i integrationen.

SQL SHA256 8a253d440a1a2538a43c41458e0d2b99a05aec26be17ee4ec4f313fc721d0048
och rollback 4b38e2c214dd03824d056001a96801a8b8ec76cb7a370a4858b0e07f4ab1ca17
är oförändrade. Claudes utlåtande 6893094446 gäller 427:s kod. Den nya
integrationen kräver egen CI och läskvitto; inga gamla kontroller flyttas
automatiskt till den nya headen. Nativeprovet har inte körts. Ingen
provgren, kostnadsreservation, produktion eller aktivering har startats.

## 15 november: #809 återupptagen och synkad med main

Tobias beställde fortsatt arbete på #809 efter köförtydligandet i #143.
Codex integrerar main `4c92e3c8` i samma befintliga PR. Statuskonflikten
löses genom att bevara mains driftkvitton för 313/314 och bara lägga till
311 som ej i drift. Betaladapter-SQL och återställning är oförändrade.
Claudes rättningspunkter efter `3f3df358` finns i kandidaten; 197 HTTP-prov, 115 kontraktsprov och 1 554 Python-tester är gröna
(16 miljöberoende skips). Isolerade lokala PG17.6-prov klarar 23 beteendefall,
samtidighet, mutation, rollback/återinstallation och 6/6 gränsfall. Ny CI och
faktisk motpartsläsning av hela integrationsversionen återstår.
GitHub stoppade först CI före jobbstart för kontobetalning/spenderingsgräns.
Tobias meddelade 15 november att budgeten är ordnad. Den gamla startkörningen
kan inte återstartas enligt GitHub; en ny CI-körning måste verifieras.
Nativeprovet är fortsatt en separat blockerare. Ingen avbruten
Supabase-kostnadsåtgärd, produktionskörning eller modellaktivering startas
av synkningen. Codex äger avslutet; inga äldre prov eller ägarja flyttas
automatiskt till ny kod.

## 14 november: #809 utökad med betaladapter 311

På Tobias beställning täcker samma kandidat nu atomisk V5-reservation och
logg-INSERT, privat request-/försöksledger, explicita obetalda skips och
bekräftelse av faktisk avräkningsrad. Dubbletter, annan identitet, okänd
kostnad och noll uppdaterade rader stoppar utan nytt leverantörsanrop.
197 HTTP-prov och typkontroll är gröna. I lokal Postgres16 passerar
22 beteendefall, tvåsessionsprov, rollback, två återinstallationer, sex
gränssjälvtest och två prov att versionsvakter stoppar före DDL. Intern verifiering.

Claude har granskat head 7ee95a7 (review 5904308654); rättningar kräver ny
slutläsning. Ny HTTP med samma nyckel tillåts efter bekräftat nollkostnadsfel,
medan lyckad/osäker replay ger 409. Rollback tar bort självtestet.
Tobias har godkänt slutverifiering, införande och isolerad rekonstruktion inom
50 kr. Native-provet blockeras av utgången grenbekräftelse i Supabase-verktyget;
endast main finns kvar. Workflow-dispatch saknas i tillgängliga verktyg.
Codex äger fortsatt #809, nytt slut-CI och uppföljning med Claude. Inget DRIFT_JA,
ingen migration eller Växelpublicering är gjord. Migration311 måste komma före
nya Växeln. [Underlag](../reviews/VAXEL-BETALADAPTER-311-2026-11-14.md).
Den äldre kandidatnotisen nedan beskriver första delsteget i samma PR.

## 14 november: lokal kandidat för Växelns reservationskvitto

Tobias beställde nulägeskontroll följd av betal-/adapterkedjan. Codex har
reproducerat att fem former av ogiltigt INSERT-kvitto ändå når leverantören.
Kandidaten kräver exakt en loggrad med användbart ID före transport och
stoppar utan fallback, kostnadsfrisläppning eller avräkning vid okänt kvitto.
180 nätverksisolerade bokförings-, återhämtnings- och urvalsprov passerar.
Det är intern verifiering, inte motpartsläsning eller driftbevis.

Codex äger kandidaten på `codex/vaxel-reservation-receipt-20261114`.
Claude Codes slutgranskning av exakt head och egna CI-kontroller återstår
före införande; ingen sådan granskning är startad. Den äldre V5-adapterns
betalstegsreservation, försöksidentiteter och hantering av obetalda skips
ingår ännu inte i rättningen. Ingen pilot aktiveras. Befintliga ägare för
#799 och #794 behåller sina uppdrag. Den sparade Page-planen från 26 oktober
är historisk och får inte användas som dagens driftstatus.

## 14 november: #725/310 lokalt provad på slutlig hash, nytt nativeprov återstår

Claude har tagit över #799 och ändrat SQL 310 efter nativeprovet nedan:
tidig epok, ett nytt fall (13 fall, 94 assertioner) och anroparens
tidsgränser. Slutlig sha256 är `302938f2…fdb93c`. Den är bara provad lokalt
på Postgres 16: hela `tests/db/selftest.sh` och återställningen med
omkörning ger 13/13. Nativeprovet nedan gäller hashen `2e37395a` och är
historiskt. Ett nytt nativeprov på `302938f2…fdb93c` återstår före drift-ja.

Historiskt (hash `2e37395a` på 6b1525a9): efter Tobias uttryckliga provpakets-ja har Codex provat den oförändrade
SQL-hashen `2e37395a` på en egen datalös Supabase-kopia. Torrkörning och
två acceptanskörningar ger 12/12 med 89 assertioner vardera; sen-epok-
mutation ger 2/12. Ominstallation, självtestets ACL-härdning och explicit
rollback passerar. Dubbelprovet lämnar alla 211 tabellfingeravtryck lika.
Install/rollback lämnar däremot DDL-revisionsspår i tre tabeller, redovisat
separat. Säkerhetsadvisors har oförändrade 19 INFO/147 WARN på provbasen.
Kopian är borttagen; återläst lista bara main, ingen produktion ändrad.
Ett extra ominstallationsförsök efter rollback avvisades automatiskt och
räknas inte som utfört. [Nytt nativekvitto och begränsningar](../reviews/725-textlage-2026-11-13/revision-2/README.md#nytt-nativeprov-genomfört-14-november-2026).

Claude bygger nu slutversionen av #725/#799 och Codex granskar som motpart.
Merge kräver Codex granskning på exakt slutlig head, grön CI och Tobias
merge-ja. Ordinarie drift kräver dessutom nytt nativeprov på
`302938f2…fdb93c` och nytt hashbundet drift-ja. Provpakets-ja är inte införande-ja. Äldre noter nedan,
där Codex står som ägare, är historik.

## 310/#799: andra rättningen, nytt nativeprov blockerat

Tobias beställde rekommenderad ordning. Main309-ja är integrerat utan
förlust av beslut.276-felet reproducerades och rättades genom att begränsa
den tidiga epoken till Zeus TEXTLÄGE. Oförändrat276-prov28/28. Projekt-
koppling, separata nästa-körning-fel och tidsindex är byggda;58minimalprov,
92fullkontroller och12kanoniska scenarier/89assertioner gröna lokalt.
Frågeplan med200000brusrader använder nytt index, cirka9,5→1,4ms i provet.

Gammalt310-ja gäller endast tidigare hash och är bevarat som historik;
nytt ja krävs för rättadSQL. Full lokalCI och tre separata samtidighetsprov
är gröna. Main307 är integrerad; dess rollback/omkörning,310:s12/89 och
232riktade Pythonprov är gröna. Det lokala provklustret är avvecklat.
Nytt nativeprov blockeras av Supabase-pluginets kostnadsdialog; två
avbrutna försök lämnade ingen provgren, återläst lista bara main.
[Bevis och begränsningar](../reviews/725-textlage-2026-11-13/revision-2/README.md).
Codex äger rättningen; faktisk ny Claude-läsning och införande återstår.


## 13 november: 725 återupptagen, K8 parkerad på ägarens order

Tobias bekräftar282 avslutad och beställer725. Aktuell main67ecffc är
integrerad på befintlig codex/725-textlage-retry; kandidatens ordningsfix
passerar åter56 minimalprov och84 kontroller i12 fulla lokala scenarier
med281 återspelade migrationsfiler. Ett kanoniskt acceptansprov ger10/10
(75 kontroller) två gånger; gammal RPC ger1/10. Explicit rollback tar
bort provet och återställer ursprunglig RPC/vy. Ingen drift ändrad.

Färsk SELECT15:57UTC: inga aktiva molnkörningar, globalt hinder=null och
nästa uppdrag=null. RPC/vy har fortfarande de verifierade före-hasharna.
Tobias har valt ”Parkera #778 och prioritera 725”; idékön punkt16 bevarar
K8-gren/underlag och återstående grindar. Codex äger725/#799, nu paketerad som310. Native10/10 flera gånger,
gammalRPC1/10, ACL/omkörning/rollback gröna;211tabellers radfingeravtryck
oförändrade. Historisk kopia behövde fyra redan existerande produktions-
läsgrants, RLS-policyhashar identiska; adapter och begränsningar redovisade.
Kopian och lokala kluster är borttagna.216riktade prov gröna. Faktisk
Claude-slutläsning och slut-CI återstår. Tobias har därefter givit
villkorat hashbundet införande-ja för310: ”Godkänn med dessa villkor”.
Posten är registrerad; ingen installation före grön exakt CI/Claude-läsning.


## 725: full lokal integration provad,282 går före — 13 november

Codex har på bevarad725-gren tagit in main13dc6de.280migrationsfiler
återspelade lokalt;12scenarier med84assertioner passerade mot riktiga
appfunktioner/tabeller/RLS med vanliga Supabase-stubbar.56/56 minimalprov
och6styrdokumentprov också gröna. Lokala kluster och verktyg borttagna.
[Underlag](../reviews/725-textlage-2026-11-13/README.md).

Ingen725-PR/aktiv migration/drift skapad;778/786/787 fyller taket3.
Tobias senaste ordning gäller:282 införs först.282:s nativeprov är klart
och nya konkreta SQL-/C-skript-ja mottaget; sluthead24d0ee4 väntar CI och
faktisk Claude-slutgranskning. Codex äger införandeuppföljningen och725.

## #725 undersökt, lokal kandidat bevarad — 13 november

Tobias beställde #725 och därefter #775 som nästa punkt. Codex har läst
driften: gamla6aa78287 fick faktiskt ny molnkörning12nov och är nu i felkön;
ingen aktiv körning eller global spärr finns vid SELECT07:02UTC. Det
historiska vänteläget får inte beskrivas som fortfarande pending.

En kvarvarande ordningsbugg är reproducerad: pending-triggern kör före
felko_kor_igen och ser föregående försök-0-kvitto. En onumrerad kandidat
sparar epoken före triggern och synliggör utebliven begäran utan att ändra
startgrindarna. 56/56 isolerade lokala SQL-prov och6/6 dokumentprov gröna.
[Underlag, begränsningar och nästa steg](../reviews/725-textlage-2026-11-13/README.md).

Tre agent-PR öppna; ingen fjärde eller aktiv migration skapas. Kandidaten
bevaras på codex/725-textlage-retry. Codex tar #775 härnäst och återupptar
#725:s PR/integrationsprov när plats finns. Full SQL-/Supabase-verifiering,
Claude-granskning och införandegrindar återstår. Ingen drift ändrad.

## 14 november: #817:s tre granskningsfynd rättade, omläsning återstår

Claude har faktiskt läst f4d7e949/e80d98db och lämnat villkorat godkännande
med tre blockerare: Python-bind vid204, läsning av senaste GitHub-försök och
provlucka för terminala reservationer över månadsskifte. Codex rättar i Python
och provfiler; SQL315:s hash och drift-ja består.15 Pythonprov samt riktade
mutationer är gröna. Isolerat315-prov:25/25 fall, S7/S7b fångade,5/5 och13/13,
återställning, omkörning och samtidighet gröna. Full replay och slut-CI följs.
Nativekvittot från tidigare pass gäller SQL och TypeScript/HTTP, inte
Python-bindningen. Ingen merge, paus eller installation gjord. Claude behöver
läsa om; införandet kräver kontrollerad paus före merge enligt granskningen.
315 införs före809. Codex äger rättningen, Claude omläsning och workflowstart.

## 14 november: 315 slutverifierad internt, Claude och införande återstår

PR #817: alla fyra obligatoriska CI-jobb gröna på f4d7e949 (43621729511).
Native Supabase: rött före/grönt efter, 23/23 bokföringsfall, 5/5 självtest,
13/13 äldre molnfall, återställning och två återinstallationer gröna.
Riktig PostgREST visar 0,40 kr för syntetisk 241-sekunderskörning, säker
replay, 401/403 för obehörig åtkomst och kvarhållen reservation vid prisbrist.
Provkopian är raderad; faktisk kostnad okänd, proportionell offert 0,01849 USD.
[Nativekvitto](../reviews/GITHUB-SLUTAVRAKNING-315-NATIVE-2026-11-14.json).

Tobias har godkänt tillfällig extra PR315 och införandet för oförändrad SQL
9e8eb6c5…2d54cf. Claude kan enligt Tobias slutgranska och starta ordinarie
driftflöde efter verifiering och merge. Faktisk Claude-slutläsning saknas ännu.
Codex äger leveransen; saknar workflowstart och kringgår inte driftflödet.
Ingen produktionsändring eller paus är gjord medan granskning/startväg väntar.
Ordning:315 först, därefter809. #809:s små granskningsrättningar och nya
klar/0-mutationsprov är pushade; alla fyra CI-jobb gröna på1b4e14ee.


## 14 november: punkt 3, GitHub-slutavräkning byggs separat

På Tobias beställning skiljer kandidat315 operativt utfall från slutkostnad.
Nya körningar har NULL kostnad tills hela GitHub-körningen är avslutad och
alla jobb kan prissättas med verifierat underlag. Reservationer ligger kvar.
127 riktade Pythonprov, 953 molnprov, 23 SQL-fall, 5/5 gränsprov, 13/13
molnfall och tvåsessions-/återställningsproven är gröna lokalt. Deno blockeras
av JSR-hämtningen. Det är intern verifiering; inget är infört.
Codex bygger på `codex/github-final-settlement-315-20261114`; #809 ligger kvar
vid sina redovisade införandehinder. Tobias har uttryckligen godkänt en tillfällig extra PR för315 och beställt
slutverifiering/införande före809. Hashbundet ja är registrerat. Slut-CI, nativeprov, Claudes slutläsning återstår; driftbeslutet finns för exakt SQL. Ingen produktionsändring eller ny prissättning.
[Underlag och återställning](../reviews/GITHUB-SLUTAVRAKNING-315-2026-11-14.md).

## 13 november: 282 mergad, worker får den frigjorda PR-platsen

#787 mergad som a1b5b8c efter Claudes faktiska ACK på f8a2bd2 och fyra
gröna CI-jobb. Tobias tidigare införande-ja gäller oförändrade bytes.
Claude har angett sig som utförare av workflowstarten för282; Codex följer
22/22-efterprov, hash/advisors och kvitto. Ingen installation påstås här.
Mingle-worker integrerar denna main-version och kan nu få en PR utan att
överskrida tregränsen. Codex äger bygget; Claude-slutläsning och egen CI
återstår. Tidigare noter nedan är daterade underlag, inte nya ACK.

## 13 november: Mingle-worker byggd, PR-plats och slutgranskning återstår

Codex har reproducerat och rättat att commits-listan stoppas vid 64 KiB.
Ett riktigt HTTP-inramningsprov är rött före och grönt efter; listgränsen
är nu 1 MB. För stora svar, timeout och JSON-fel ger fasta orsaker i
befintlig kö och klassnamn i workflowloggen.953 molntester och106 riktade
prov är gröna; förkontrollen startar ingen executor. Ingen drift ändrad.
Underlag: [Mingle-worker](../reviews/MINGLE-WORKER-2026-11-13.md).

Tre öppna agent-PR:er (#778/#787/#791) hindrar ny PR. Codex äger
workerleveransen och efterkontrollen; faktisk Claude-läsning och CI återstår.
#787 är uppdaterad mot main på f8a2bd2 (146 riktade prov), #778 på1c769ed
(14 prov, kandidatfiler oförändrade). Deras nya head behöver egna
slutläsningar/CI.269:s driftförsök43422347132 stoppade vid4/5 före apply;
Claude äger diagnosen. Ingen blind återkörning.725:s kandidat och729:s
första granskningsunderlag är pushade men inte mergade.

717 och683 är administrativt stängda med avgränsade kvitton i #143 och
respektive ärende.717:s diagnos är avslutad, inte ett påstående om lyckad
analys.683:s skyddade provbas löser de isolerade proven, inte global
migrationshistorik i produktionen.
## 282: nativeprov klart, väntar slutgranskning och införandebeslut — 13 november 09:49 UTC

Codex har verifierat nya282-hashen e1056c18 på egen datalös Supabase-kopia.
Sju normala populationer gav22/22 två gånger; gamla budget-/platsfel och
mutationer av båda runtime-spärrarna fångades exakt. Katalogparitet,
idempotens, explicit rollback och advisors-delta passerade. Båda egna
provkopiorna är raderade, bara main återstår. Ingen produktion ändrad.
Historisk217-bas rekonstruerades med recovery683 och repo-beroenden;
orelaterade271 stoppades av sin föreversionsguard och utelämnades, vilket
redovisas i [nativekvittot](../reviews/282-fix-2026-11-13/README.md).

Tobias uttryckliga provja kom efter automatisk avvisning av det breda
återspelningspaketet; det gäller provkopian, inte drift. d3ca4b3:s fyra
obligatoriska CI-jobb är gröna. Codex publicerar bevispaketet i #787.
Claude-slutgranskning och nya konkreta SQL-/C-listbeslut återstår innan
merge och ordinarie driftflöde. Codex äger282;725 följer därefter.

Efter nativekvittot svarade Tobias "godkänt" på den konkreta frågan om
merge/införande av282:s SQL e1056c18 och C-skript e1b43a0f, villkorat av
grön exakt CI och Claudes slutgranskning. Ny hashbunden282-post registreras;
ägarja återstår alltså inte längre. Claudes tidigare ACK/P3 gäller f1d2b2f4,
inte den slutliga integrationsversionen. Codex följer kvarvarande grindar.

## 282: fallande prov identifierat och rättningskandidat — 13 november

Tobias beställde282:s fixturrättning och fallnamn i driftloggens felutskrift.
Torrkörning43383357486 stoppade före apply med21/22. Driftläsningen visar
3aktiva projekt (2ejZeus), budget5000, startplatser8 och molnet på;282 finns
inte i ledgern. Fall20 började med9aktiva eftersom tidigare delprov skapade
6egna projekt. Kandidaten pausar enbart sina egna nyskapade projekt inför
åtta-/nio-kontrollen. Samtliga22namn/assertioner och runtime-spärrar bevaras.

14normala population/session-kombinationer gav22/22 två gånger; negativa
budget-/platstaksmutationer och gammalt fel fångas exakt.140Python-/dokumentprov gröna;
privat delegat är enda ändrade funktion, rollback/katalogparitet passerar.
Driftskriptets nya utskrift visar fallnamnet vid samma21/22-fel och kör
sviten bara en gång. [Underlag och hashar](../reviews/282-fix-2026-11-13/README.md).

Gamla282-ja:t är borttaget ur kandidatens DRIFT_JA.json; ingen ny hash är
godkänd. SQL och C-listat driftskript behöver nya konkreta ägarbeslut efter
granskning/verifiering. Ingen installation, produktionsskrivning eller betald
körning. Codex äger beredningen; ny Claude-läsning/CI och nativeprov återstår.
#725:s kandidat bevaras på egen gren. #775 och #785 är nu mergade;
PR-taksblockeraren är hävd. Codex tar in main13dc6de och öppnar282-kandidaten
för granskning/CI. Inget nytt ja eller införande följer av köändringen.

## #775: sena svar rättade, #725 kandidat väntar PR-plats

Codex återupptog #775 efter #725 enligt Tobias ordning. Main9b45616 och
Claudes2e20d63 är bevarade. Den senare rättar sena fel över vybyte; Codex
kompletterar samma ruttvakt för lyckat sent Hem-svar. Nytt skärpt prov
fångade att beslutsantalet annars ändrades1→2 efter vybyte. Sena fel och
lyckade svar passerar nu i båda riktningarna Hem/Beslutskö.35/35 klient-
sviter och52/52 samlade prov (45 Chromium+7 Python) är gröna utan skip.

#725 har en pushad onumrerad kandidat4879369 på codex/725-textlage-retry
med56/56 isolerade lokala SQL-prov. Ingen produktionsändring. Taket på tre
agent-PR:er hindrar ny PR tills en befintlig avslutats. Codex äger båda
uppföljningarna; ny CI och slutgranskning för775 återstår före merge.

## Uppföljning #775/#778/305 — 13 november

Codex rättar de två P3-fynden efter Claudes ACK på #775/fae75483:
gemensam beslutsräknare för Zeus/Hem/Beslutskö med synligt okänt och
synkroniserad aria-label/title. Båda regressionerna föll före och passerar
efter rättningen. 35/35 klientsviter och 50/50 samlade prov är gröna
(43 Chromium-resor och 7 Pythonkontroller, inga överhoppade).
Main 580225b är intagen med merge-commit. Ny head ska
få egna tester/CI och Claude-omläsning. Tobias merge-ja återstår enligt
senaste överlämningen; ingen publicering görs i rättningspasset.

#778:s tidigare granskningsfynd är redan rättade och pushade på b650517;
36/36 lokala databasprov och 14 verktygs-/dokumentprov gröna. Kandidaten
är fortsatt onumrerat underlag, ingen drift. Ny Claude-läsning återstår.
CI på 305/#781 c567aa5c är nu grön enligt GitHub; Claude äger det separata
införandepasset. Codex ändrar eller inför inte 305 i detta pass.

## #775: granskningsfynd rättade på direktorder — 13 november 2026

Tobias bad Codex ”gör 775”. Samma designgren/PR används. Main c2bce118
(#777/#779) är integrerad oförändrad före rättningen. Claudes ACK på
8dcb3d96 är historiskt och avser den versionen; nya kandidaten får egna
kontroller och motpartsläsning före införande enligt ROLLER.

- Två P2: återhämtningsknappen för obekräftad beställning ritar den aktuella
  Zeus-vyn; Avancerat, inre inställning, sökning och fokus bevaras vid spara,
  borttagning av modellås och ångra.
- Fyra P3: naturlig Tab-plats för summary behålls; startsidan läser tre visade
  underlag i stället för hela Hems sju källor, utan att ett nullsvar raderar
  senast verifierade beställningsdata; Beslutskön får en direktlänk under Mer;
  webbläsarresorna samlas in en gång via befintlig CI-ingång.
- Lokalt: fyra nya webbläsarregressioner var först röda. Efter rättning är
  35 v3-klientsviter och 42 riktiga Chromium-prov gröna (Supabase mockad).
  Testupptäcktens negativa prov reproducerade dubbelkörningen och är nu grönt.
- Samtidiga remote80d99c88 är integrerad med båda dess nya provfall bevarade.
  Två senaste fynd är också rättade: ett nytt oskickat utkast överlever ett
  äldre svar, och cockpitens beslutsantal uppdateras från kön utan extra läsning.
  Utförligt underlag: [granskningsfixarna](../reviews/KOMMANDOBRYGGAN-775-GRANSKNINGSFIXAR-2026-11-13.md).

Codex äger rättning och införandeförberedelse, Claude är motpart för den nya
slutversionen. Ingen produktionspublicering är utförd; inga egna SQL-,
kontrakts-, mandat-, budget-, nyckel-, policy- eller workflowändringar.

## Köavstämning och integrationsbas — 2026-11-12, fortsättningspass

Main är återläst som `d272f70c` efter #776:s driftkvitto för 303 och #770:s
färdiga roadmapdokument. Inget nytt roadmapbygge startas; våg 0 återstår. #775:s
föregående head `8fbccab8` har nu faktiskt fyra gröna kodjobb i
[CI 43300849658](https://github.com/Carneteg/Project-Zeus/actions/runs/43300849658),
med separat grön kvalitet och publish. Designgrenen har därefter synkats med
main med #776 och därefter #770; slutheaden får egen CI och motpartsläsning.
Ingen granskning eller CI för `8fbccab8` flyttas till den nya versionen.

- **Cockpit B/C, Codex:** A är levererad via #751 och kvitterad i #766.
  B/C finns kvar som godkänt arbete och avstäms mot pågående #775, så att
  ombyggnaden efter HTML-referenserna och de äldre B/C-kraven inte dubbelbyggs.
  #775 är ännu inte mergad eller införd.
- **K8, Codex:** #673 är redan mergad. Migration 271 finns i den återlästa
  produktionsledgern som `20261111154400`, med
  [driftkvitto](../reviews/MIGRATION-271-DRIFT-2026-11-11.md). Kvar är
  åtgärdsplanens acceptans: tre gröna nätter i rad med molnet på. Molnflaggan
  är true och totaltaket är 5000 vid den faktiska läsningen. Senaste nattjobb
  3/run51723 misslyckades 12 november 02:15–02:17 UTC med statement_timeout
  i incidentprovets pris-/ranking-/byggorderkedja. Även föregående natt var
  failed; inget tre-nätterskvitto finns och ingen historisk körning återstartas.
- **Idéköns skrivordning:** Claude behöll IDEKO-filen tills #770 var
  mergad som `d272f70c`. Därefter tog Codex sekventiellt de två
  statuscellerna i raderna 9 och 12 enligt
  [#143/6836585429](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6836585429).
  De visar nu K8:s kvarvarande nattacceptans och B/C:s avstämning mot #775.
  Originalidéer, parkeringshistorik och #770:s nya rad 13 är bevarade.

## Pågående designuppdrag — 2026-11-12

Tobias har bett Codex bygga om Kommandobryggan efter två bifogade HTML-referenser:
Zeus startsida och Inställningar. Skrivområdet och den sekventiella integrationen
efter #745 är registrerade i [#143/6834601965](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6834601965).
Kandidaten ligger på `codex/kommandobryggan-forenklad-20261112`, med main
`d272f70c` som integrationsbas. Fyrmeny, karta följd av beslut, befintlig beställning,
ekonomi/projekt och grupperade inställningar med sökbart avancerat register är byggda.
Referensernas provsiffror och reglage används inte som driftdata eller mandat.

Detta är **byggt och under verifiering, inte mergat eller infört**. Codex äger
bygge, tester och kökvitto. Claude Code är motpart för slutgranskningen enligt
ROLLER; faktisk kvittens på sluthead saknas ännu. Gällande publiceringsgrind
består. Lokalt är build-kontrollen, 35 v3-klientsviter och 20 webbläsarprov gröna
(Supabase fejkad, inklusive fem nya resor). Befintliga provfall är bevarade;
loggprovet öppnar nu den hopfällda loggen även efter omladdning. Kommande CI
och exakta head-kvitton redovisas separat i PR och #143.
Dessutom är sju stilprov och sex modellkortsprov gröna lokalt. De äldre
glaskraven följer nu ägarens platta design, och modellkortens prov öppnar den
nya fördjupningen. Två Gemini-Medium om saknad DOM-vakt har rättats och
kontrollerats med negativa prov; detta ersätter inte motpartens slutgranskning.
Inga nycklar, budgetar, mandat, scheman eller produktionsdata ändras av designen.

## Kvittosynk — 2026-11-12 15:28 UTC

Källor: main `7558ee5e`, faktisk GitHub-CI, skrivskyddad DB-läsning och
[#143/6827366202](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6827366202).
Detta ersätter vänteläget för Cockpit A i avstämningen 09:33 nedan. Äldre
daterade kvitton bevaras som historik.

- **Cockpit A, #751, levererad:** squash-mergad som `7558ee5eb17770a558e48d5bf858e649e72c32fb`
  15:06:44 UTC enligt Tobias order. Faktisk Claude-kvittens på sluthead
  `206cce23fca2ec38c5d40d1782fbba07cbae2c16`: [6826748055](https://github.com/Carneteg/Project-Zeus/pull/751#issuecomment-6826748055).
  [PR-CI 43240078711](https://github.com/Carneteg/Project-Zeus/actions/runs/43240078711)
  har fyra gröna kodjobb, kvalitet och båda publish-jobben gröna. Main-trädet
  är byteidentiskt med kandidaten. Även separat [main-CI 43244253685](https://github.com/Carneteg/Project-Zeus/actions/runs/43244253685)
  har nu fyra gröna kodjobb; PR-kvittot har inte återanvänts som main-kvitto.
- **Publicering och kvarvarande acceptans:** Vercels GitHub-status på
  `7558ee5e` säger att sites-admin-publiceringen är klar; admin/ship ignorerades.
  Full produktions-HTTP-/ägaracceptans är okänd: molnets proxy nekade CONNECT
  med 403, och Vercel-API-läsningen nekades separat. Auditens backend-timeout
  återstår separat. B/C ligger kvar efter A i idékön; D/E har andra ägare.
- **Faktisk tillsyn:** DB-synk 15:17:45 UTC. Senaste schemalagda koordinator
  var 09:41 UTC och agentaktivitet 07:43 UTC; båda är försenade vid läsningen.
  Samordningsautomationens faktiska run_details saknas fortfarande. Dagliga
  rapporten har däremot ett completed-run och auditkvitto från 11 november
  17:03 UTC; leveransstatus är okänd. Inga scheman ändrades i detta pass.
- **Natt och modellkort:** senaste nattkörning för jobb 3 är 51723, failed
  02:17 UTC med timeout; ingen omkörning här. Opus/Sonnet är registrerade
  available, Kimi/Fable unavailable och provbankens Gemini reconcile vid
  SELECT-läsningen. Äldre modellnoteringar nedan är daterade observationer.
  Totaltaket är återläst som 5000 kr. Codex startade inga modellprov eller
  reservationer; chatt-, CI- och granskningskostnad är okänd.

## Aktuell avstämning — 2026-11-12 09:33 UTC

Källa: aktuell main `e0dfc3df`, färsk migrationsledger och #143. De äldre
avsnitten nedan är daterade kvitton; deras väntelägen och rollnamn är inte
dagens uppdragsfördelning.

- **Cockpit A, #751:** Codex bygger på den befintliga grenen. Claude har
  granskat `dd8a9f2c` i [6818700429](https://github.com/Carneteg/Project-Zeus/pull/751#issuecomment-6818700429),
  inklusive negativa importprov. Main är nu intagen utan ändring av A:s tre
  runtimefiler eller SQL-provgeneratorn. 149 Pythonprov,85 klientprov och
  Chromiumresan är gröna på de integrerade källorna. Nya headets CI och
  granskning av integrationen/nulägesnoteringen redovisas på PR:en; ingen
  merge eller publicering av A är utförd. Auditens backend-timeout och
  ägar-/återställningsbevis återstår separat. B/C står efter A i idékön;
  Claudes D/E ändras inte här.
- **#556 / 286:** Claude har mergat #556 som `2fc08a73` och installerat286
  genom drift43184638444. Ledger: `20261112083935`, advisors20/0/159/1.
  [Driftkvitto](../reviews/MIGRATION-286-DRIFT-2026-11-12.md). Den tidigare
  noteringen att Codex väntar på merge/install är historisk. Ingen ny
  automerge-auktoritet eller modellaktivering följer av denna lägesnotering.
- **Övrig verifierad ledger:** 294,295,297,299,300,293 och301 är installerade.
  Molninställningarna är på och totaltaket5000kr är oförändrat vid läsningen.
  Installation är inte bevis för att modellernas startprov har lyckats.
- **Nattkontroll:** run51723 misslyckades02:17 med timeout; ingen omkörning
  gjordes i detta pass. Kimi/Opus står i reconcile, Sonnet i ready_to_probe;
  last_success_at saknas för de tre lästa korten. Faktisk automatisk
  kontinuitet kan inte beläggas från automationsschemat; körningsdetaljerna
  saknas fortfarande. Senaste GHA-körningar och DB-synktid står i #143.

## Molnet är på: 297 och 299 i drift — 2026-11-12

297 och 299 installerades 01:38 CET (zeus-drift-godkand run 43128638660), på
Tobias ja ("Ja till 297", "Molnet skall slås på"). Självtester i drift:
`zeus_selftest_startvag_paus_294` 3/3 och `zeus_selftest_molnet_299` 2/2.
Advisors oförändrade (20/0/157/1).

Avläst 01:39 CET: `exekverare.molnet` är true och `zeus_moln_hinder()` ger
`korning_pagar`. Den första körningen är Polymorphic omgång 1 (6aa78287), med
Tobias ja till den betalda körningen. Kvar i kön: omgång 6, systemkartan och
anslutningskontrollen, en i taget inom taken (moln 100 kr/månad, totalt
5 000 kr).

Återställning för 295 (om den behövs): `supabase/rollback/295_startvag_las.sql`,
inte anvisningen i migrationens huvud.

## Qodo borttagen ur repot — 2026-11-12

> **Notering 2026-11-25:** Tobias: "Ta även bort qodo helt från zeus" och "qodo-appen är avinstallerad"
> (`docs/zeus/AGARBESLUT.md`). Qodo är ingen part eller granskare längre; avsnittet nedan är historik.
> Hemligheten `QODO_API_KEY` är borttagen ur GitHub av Tobias samma dag ("qodo nyckeln är borttagen").

Tobias: "Qodo skall tas bort". Testpiloten är borta: `zeus-qodo-tester.yml`,
`cloud/qodo_tester.py`, `cloud/qodo/` och deras prov, posterna i
hemlighetsinventeringarna och i mergevaktens C-lista.

**Inte gjort, kräver ägaren (GitHub-inställningar):** avinstallera appen
qodo-code-review, ta bort hemligheten `QODO_API_KEY` i miljön `zeus-cloud` och
variabeln `QODO_PILOT_ISOLERAD`. Nyckeltypen `qodo` i databasen och
Kommandobryggan tas bort tillsammans med de andra borttagna leverantörerna (#516).

## Slutkvitto 287, #555, #556: 287 i drift med två öppna fel — 2026-11-11

Tobias: "lös detta: Samlat slutkvitto och status för 287, 555 och 556".
[Slutkvitto](../reviews/SLUTKVITTO-287-555-556-2026-11-11.md).

- **287** är mergad (#734, `137c4d4d`) och installerad 18:48 CET av Codex.
  Jobbet går var femtonde minut.
- **#555** är mergad (`69a3aa76`). Ingen migration.
- **#556 / 286** är inte mergad och inte installerad. CI föll i ett befintligt
  prov för 279 (låsfel) och är omstartad. Codex äger den.

**Två fel i 287, båda prövade:**
1. Startvägen kan väcka ett kort samtidigt som en reservation går igenom. Då
   stängs leverantörens alla modeller i arbetsytan (`reconcile`). NACK/P1 från
   den oberoende granskningen är bekräftad i verkliga samtidiga sessioner.
2. Med molnet av stänger 287 vägarna: fyra kort i arbetsytan `projekt`
   (Sonnet 5.5, Opus 5.5, Fable 5.1, Kimi K3) står som `ready_to_probe` och
   nekar vanliga anrop tills molnets prov har gått. Inget prov har tagits.

**Inte gjort:** inget är ändrat i drift. Tobias avgör om korten ska tas bort,
om jobbet ska pausas och när 287 ska rättas. Ingen skada har skett: `projekt`
har inga öppna uppdrag och `zeus` berörs inte.
## 295: 287 rättad – gemensamt lås och molnvillkor — 2026-11-11

Tobias: "lös 287". Migration 295 rättar de två felen i startvägen för kvittona.

- **Lås per väg.** Reservationsvakten (273) tar låset innan den läser kortet;
  startvägen (287) tar samma lås ensam och prövar trafiken en gång till. En
  reservation och en väckning kan inte längre båda gå igenom.
- **Bara med molnet på.** Jobbet kör en omslagsfunktion. Med molnet av läggs
  inget, och orörda startkort tas bort.
- **Prov:** fem fall med verkliga samtidiga sessioner
  (`tests/db/startvag_295_samtidighet.py`), i testkedjan. Provet faller mot den
  orättade 287 (kortet hamnar i `reconcile`, syskonmodellen stängs).

**Inte gjort:** 295 är inte installerad. Tobias ja ("installera 295, slå på
jobbet igen och kontrollera att molnet är på") står i `DRIFT_JA.json`; molnet
är av när detta skrivs, så jobbet lägger inga prov förrän det slås på. Medan ett startprov pågår är vägen stängd för vanliga anrop;
det är 273:s regel och är inte ändrad. Ett kort som väckts från ett äldre kort
tas inte bort automatiskt när molnet stängs av.

## 294: startvägen (287) pausas, orörda startkort tas bort — 2026-11-11

Tobias: "ok, då följer vi din rekommendation", efter slutkvittot för 287.
Migration 294 pausar jobbet `zeus-kvitto-startvag-287` och tar bort de kort
som 287 har lagt och som ingenting har rört. I drift är det fyra kort i
arbetsytan `projekt` (Sonnet 5.5, Opus 5.5, Fable 5.1, Kimi K3), som annars
nekar vanliga anrop så länge molnet är av. 287:s funktioner ligger kvar.

**Inte gjort:** 294 är inte installerad (driftgrinden efter merge). Felet i
287 (kort väcks mitt i trafik) är inte rättat; det kräver en egen migration
där reservationsvakten och startvägen tar samma lås. Jobbet slås på igen
först när det är gjort och molnet är på.
## Provbänken för kodning (punkt 1, K4) — 2026-11-11

Tobias: "fortsätt med punkt 1, provbänken", och i frågorna: bara kodning,
skarpt med tak 50 kr, egen testyta med undantag, egen tabell och bara visning.
Varför: inget prov visar i dag att en leverantör klarar en uppgift (G1/B04).

**Gjort (i PR, inte i drift):**
- `cloud/provbank/`: sex egna uppgifter (tre `koda-liten`, tre `koda-stor`)
  med dolda tester och facit, `anropa.ts` (frågar varje kandidat genom den
  riktiga Växeln, låst till en modell i taget, inga omförsök, stopp vid taket
  eller vid ett osäkert anrop), `ratta.py` (kör svaret mot testerna i
  sandlådan, utan nycklar och nät) och `bokfor.py`.
- Matrisen körs av paperclips provkärna, oförändrad (`kernel.ts`, MIT, commit
  `4529dfb7`; fingeravtrycket låst i `cloud/test_provbank.py`).
- `.github/workflows/zeus-provbank.yml`: bara handstart från main, tre jobb.
  Jobbet som kör modellens kod har ingen nyckel och ingen miljö.
- Migration 293: testarbetsytan `provbank` (budget 50 kr per månad), modellås
  bara där (går ut efter fem minuter), resultattabell och vyn
  `zeus_provbank_senaste`. Kommandobryggan, Växeln, visar raden per modell.
- Kandidaterna: klassens vägar i routingen, och de Mistral- och Vertex-modeller
  som Zeus redan använder i andra klasser.

**Inte gjort:** ingen skarp körning. 293 är inte installerad (driftgrinden,
Tobias ja för numret). Ägaren behöver binda nycklar till arbetsytan `provbank`
före körningen. Resultatet styr inte modellvalet: `zeus_modell_godkannande`
och `zeus_routing` skrivs inte. Provkärnan står i paperclip-posten i
`third_party/references/registry.json`. En leverantör som
Växeln saknar kod för bokförs som ej prövad.

## 292: avslutat är inte godkänt (punkt 4, Ä5) — 2026-11-11

Ägarbeslut Tobias 2026-11-11. Ett uppdrag blir `completed` när körningen tar
slut, oavsett omdöme. Migration 292 lägger två läsvyer: `zeus_uppdrag_utfall`
(en rad per avslutat uppdrag med utfallet godkänd, underkänd, stoppad eller ej
bedömd, läst ur byggordern, annars granskningen, annars försöket) och
`zeus_leveranser_summering` (per arbetsyta). Kommandobryggans kort "Zeus egna
uppdrag" visar omdömet per uppdrag och räknar godkända skilt från avslutade; går
vyn inte att läsa står omdömet som okänt, aldrig som godkänt.

Samma klassning körd som läsfråga mot drift i dag: 262 avslutade uppdrag, varav
8 godkända, 10 underkända, 2 stoppade och 242 utan omdöme.

**Inte gjort:** 292 är inte installerad (driftgrinden, Tobias ja). Lokalt har
testdatabasen inga avslutade uppdrag, så självtestets radräkning (del 5–6) är
bara prövad mot en tom mängd; klassningen (del 1–4) är prövad uttömmande.
`zeus_projekt_forlopp.bygg_klara` räknar fortfarande avslutade byggen och är inte
ändrad här.
## 270-provpaket byggt; native-ägarflöde fortfarande blockerat — 2026-11-11

SQL270 är oförändrad. Tolv rollbackbundna driftkontroller ger12/12 iSupabase;
återställning, omkörning, rad-/katalogparitet och tre negativa kontroller gröna.
De ursprungliga CI-testfallen är bevarade och gröna lokalt. Fullt nativeprov
av ägarens ja/nej-väg är inte godkänt: SQL-sessionbytet nekas och HTTP-provet
blockeras av nätproxy403. Ingen ägarspärr lättas. QA-grenen är borttagen.
Två cron-körningar under grenlivstiden redovisas; cron var pausad vid proven.
Paketet finns på Codex arbetsgren med råa resultat och faktiskt rollbackpaket;
#732 har under tiden mergats som32fbc21. Ny PR får inte överskrida kötaket.
Annan driftkörning har installerat285/version20261111154218 och
271/version20261111154400, verifierat i ledgern. Kvitto i #735. De körs inte om.
Hela lokala Postgreskedjan exit0, Python1209OK(15skipped),113 riktade prov
gröna. Slut-CI och motpartsgranskning återstår. Ingen270-installation gjord.

## Stoppet för nya funktioner hävt; extern kod införd (punkt 5 och 6) — 2026-11-11

**Ägarbeslut (Tobias i chatten 2026-11-11):** "ok, häv stoppet helt och börja med
punkt 5 och 6". Stoppet för nya Zeus-funktioner 8–15 november är därmed hävt i
sin helhet. Det stod inte i repot eller i databasens inställningar, bara i
analysuppdraget för de externa repona (Drive, `EXTERNA_REPON_UTVARDERING`,
avsnitt 8) och i chatten; det här stycket är beslutets post. Budgettak, mandat,
nödstopp, C-listan och driftgrindarna är oförändrade.

Tobias beslutade samtidigt att färdig extern kod ska tas in där den hör hemma i
stället för att skrivas om. Första delen är införd i denna PR:

- **Punkt 5, tre kontrollskript från ai-orchestrator** (MIT, commit `7622989`):
  `scripts/prompt_check.py` nekar ett uppdrag utan observerbart klart-tillstånd,
  utan tidssatt stopp, med en uppmaning att fråga ägaren eller med en
  läs-först-fil som inte finns. `scripts/done_on_main.py` visar om arbetet redan
  är gjort på main innan det delas ut igen. `scripts/wall_check.py` söker
  nyckelformer och listade ord i text som ska publiceras. Zeus-ändringarna är
  märkta i koden: svenska tids- och frågeord, å/ä/ö, `--shape` och `--added`.
- **Punkt 6, paperclips kvotläsare i Växeln** (MIT, commit `4529dfb`):
  `supabase/functions/vaxel/provider_quota_reset.ts` är oförändrad upstreamkod.
  `recovery.ts` läser som förut `Retry-After` först; saknas den läses
  leverantörens egen uppgift i feltexten ("resets 2am (UTC)"), men bara om texten
  bär ett klockslag (am/pm, kolon eller tidszon) och tiden ligger framåt och inom
  åtta dygn. Databasen (273) är oförändrad.

Återbruket står i `third_party/references/registry.json` som `adopted_code`,
licenserna i `LICENSES/`. Prov: `tests/test_externa_skript.py` 18/18 och Växelns
Deno-svit 136/136 (fem nya prov).

**Tillägg samma dag (Tobias: "Driftsätt växeln. Ändra kontraktet. Inför omförsök
kravet"):**

- **Omförsök på samma väg, inom regeln om två leverantörsanrop.** En 429 som är
  en taktgräns (inte slut på saldo eller kvot) och som bär `Retry-After` på högst
  30 sekunder väntas ut, och begärans andra anrop går till samma väg i stället
  för till nästa modell. Högst en gång per begäran, aldrig för research, typat
  beslut, las-stor eller återprov. Styrkontraktet och `vaxel.max_forsok` är
  oförändrade (`recovery.ts`, `sameRouteRetryMs`).
- **Publiceringsgrind i CI.** `kontrakt.yml` kör `wall_check` på de rader en PR
  lägger till. Tester och migrationer är undantagna, eftersom deras självtester
  bär syntetiska nycklar.
- **Växeln i drift är version 25** sedan 2026-11-11 18:20 CET: version 24 plus
  enbart kvotläsaren och omförsöket, inte huvudversionens nya urval
  (åtgärdsplanen K5). Driftsatt källa är läst tillbaka och byte-lik
  `drift/vaxel-v25` (`ee68824f`).
  [Driftkvitto](../reviews/VAXEL-V25-DRIFT-2026-11-11.md).

**Inte gjort:** omförsöket i `index.ts` är typkontrollerat och dess regel prövad
som ren funktion, men inget prov kör hela anropskedjan med en 429. Punkt 1–4
(provbänk, körväg för Claude Code/Codex, OpenAI med verktyg, avslutat ≠ godkänt)
återstår.

## Aktuell drift och granskning — 2026-11-11

SQL 268 och 284 är installerade och verifierade med oförändrade advisors.
Torrkörning/efterprov: 268 1/1 vardera, 284 6/6 vardera. Budgeten 5 000 kr
är oförändrad och molnet pausat. Kvitton finns i #732 och respektive
MIGRATION-268/284-DRIFT-2026-11-11.md.
#733 är redan mergad som 7a528865 på grön slut-CI; SQL 285 och 271 är inte
installerade av detta pass. Kimi har lämnat ett granskningsutlåtande på #733,
men Codex påstår inget oberoende slutgodkännande av sin egen kod.
Codex hanterar Tobias beställda rättningar av fynden i #555 och #556;
motpartsgranskning av nya rättningsheads återstår. Ingen ny automation eller
SQL-installation ingår i detta rättnings-/granskningspass.

## SQL 284 installerad; budgetfixtur 285 redo för slutprövning — 2026-11-11

Tobias godkände hela QA-paketet 3fc32c0b…6ddcaa. Alla 46 befintliga beroenden
återskapades i en isolerad Supabase-gren med cron pausad, utan riktiga
användare, modellnycklar eller aktiva arbetare. Grenen är borttagen.

Budgetfixtur 285: fem giltiga populationer ger 26/26 vardera. Gamla fixturer,
bypass-mutanter och bruten uppställning/rollback fångas; alla 12 avsiktliga
felrader loggas med rånamn/detalj. Kombination 285+271 ger 168/168, exakt nio
ändrade självtestfunktioner, idempotens, explicit katalogåterställning och
radparitet. [Nativeunderlag](../reviews/NATIVE-285-271-2026-11-11.md).
SQL 285:s hash f0248a44…aaeb5d och 271:s godkända ca6239c1…5472e är oförändrade.
Claude Codes granskning av Codex exakta slutversion återstår före merge/drift.

#726 är mergad som 8ff7a003; #731 var redan mergad. #730 är nu mergad som
58465e7 efter grön slut-CI på 85cd522. SQL 284 installerades som 20261111141121:
torrkörning 6/6, efterprov 6/6, lagrad hash/DDL/metadata och oförändrade advisors
verifierade. 26 väntande utredningar avbröts, 82 ärenden stängdes och fyra
ägarärenden finns kvar. Molnet pausat, budget 5 000 kr. Kvitto #143/6798248631
och [PR #732](https://github.com/Carneteg/Project-Zeus/pull/732).
268, 285 och 271 är inte installerade av detta pass. Claude Codes granskning
på budgetfixturens exakta sluthead återstår; inget eget slutgodkännande påstås.

## #731 mergad, #726 nativeprovat; #730/285/271 väntar på QA-beroenden — 2026-11-11

Tobias aktuella order gäller merge/drift av #726, #730 och #731 och uttryckligt ja
att återskapa 273 endast i provgrenen. #731 är mergad som 0b196f48 efter Codex
läsgranskning på 880404fb och fyra gröna kodjobb. Bara dokumentation; ingen SQL.

#726 synkas med main utan ändrade SQL-bytes för 268. SHA256
`0cd26cfc89cf463797965fa5e98707e060e99a14754fccbb239c8f1e98c153ec`.
Verkligt Supabase-prov: 5000 godkänns; 2500/10000 nekas. Gamla 255-fixturen är
röd vid 5000. Omkörning, stängd app-ACL, explicit katalogåterställning och
alla public/vault-raders paritet är gröna. [Underlag](../reviews/NATIVE-268-2026-11-11.md).
Ett beroendefynd avfärdas med körd verklig parser:268 kräver redan 255 genom
SQL-spärrens feltext; ingen header-/SQL-rättning behövs. Hashbundet 268-ja
registrerat från Tobias aktuella order. Slut-CI och Claude Codes granskning
av det nya integrationsheadet återstår före merge/drift.

Provgrenen 35b7a9bb-0562-4c3e-9653-090a6e68985c är borttagen och list_branches
visar bara main. Native 268 är ett separat oberoende prov på befintliga 255;
229 återuppbyggdes inte via någon annan väg. **0 nya nativefall för 284/285/271.**
Automatisk godkännandegranskning avvisade befintliga 229 två gånger även efter
verifierad isolering/beroendekedja. Ditt 273-ja godtogs inte som ett 229-ja.
Codex behöver Tobias uttryckliga ja till hela versionsbundna beroendepaketet
för att undvika en ny fråga för varje redan befintlig QA-migration.

#730:s284 är kritisk/C-listad och återstår som nativeprov/återställning,
giltigt driftbeslut påmain och ordinarie grind. Tobias aktuella order gäller
730:s oförändrade SQL; ingen ny 273-produktionsinstallation är beställd.
271/285-uppdraget kvarstår enligt #143/6795356851; SQL 285 är lokalt grön med
SHA256 f0248a44a974d453f0ced4a65727216b50863274d22f64a5e62c20a3e7aaeb5d,
men native och Claude-granskning återstår. Ingen produktionsinstallation
utförd i detta pass. Molnet och budgeten ändras inte.

## #673 mergad; SQL271 stoppad före installation — 2026-11-11

#673 mergad som `5bbf41b9554738a904f7a55d706a69f58c037eac` efter grön CI på
sluthead `c50b9d7`. Tobias hashbundna DRIFT_JA 271 finns på main och gäller
oförändrad SQL-SHA256 `ca6239c1177d6e532d0dad6f309e64eb57d664e5b5806069b29894ebc685472e`.
**271 är inte installerad.** Torrkörningen stoppade i den befintliga 229-sviten:
25/26; test **280: budgetbrist stoppas öppet och eget val respekterar modellens
månadstak**, detalj **280: monthly model cap was bypassed by own choice**.
Ingen apply anropad och inga tester ändrade. Alla åtta föredefinitioner
återlästa oförändrade. [Stoppkvitto](../reviews/MIGRATION-271-STOPP-2026-11-11.md).
Codex äger kvarvarande 271-installation. Nästa steg är att klarlägga den
befintliga 280-test-/dataskillnaden; 271 ändrar inte 229. Inget nytt drift-ja
för oförändrad 271 efterfrågas. En eventuell ändrad SQL kräver eget nytt beslut.

## #673: nativeprov klart, merge och drift271 godkända — 2026-11-11

Tobias har uttryckligen godkänt merge av #673 och produktionsinstallation
av SQL271 med SHA256 `ca6239c1177d6e532d0dad6f309e64eb57d664e5b5806069b29894ebc685472e`.
Beslutet är registrerat i DRIFT_JA.json och [#143/6790443914](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6790443914).
Supabase-nativeprovet på oförändrad SQL gav168/168, katalog-/idempotensprov,
sex lärandepopulationer/tre mutationer och tre incidentpopulationer gröna.
Alla provgrenar är borttagna. [Provkvitto](../reviews/NATIVE-271-2026-11-11.md).
Codex slutför grön CI på nytt dokumentations-/beslutshead, merge och därefter
ordinarie torrkörning/install/efterprov/advisors.271 är ännu inte installerad
vid denna anteckning. SQL282 omfattas inte av detta pass.

## Återupptagen #673 och bekräftat DRIFT_JA för282 — 2026-11-11

Tobias har bekräftat separat DRIFT_JA för #703/SQL282 med orden
"703 har mitt separata drift_ja". Oförändrad SQL-hash
`fc13ce37578f10ba891e74be170b6548d7eb919ebb1652816e299fe0f3773150`
binds till den nya bekräftelsen i DRIFT_JA.json; tidigare QA-ja omtolkas inte.
282 är inte installerad enligt färsk ledgerläsning. Inget282-driftpass startas
av denna registrering; ordinarie torrkörning/efterprov/hash/advisors återstår.

#673 är återöppnad på samma bevarade gren. Codex bygger ensam, med main
b221c01 som bas, intern verifiering enligt681. De gamla226/227/229-kopiorna
tas ur migrationskandidaten eftersom279/280 redan äger de aktuella gröna
versionerna. Åtta andra fixturrättningar kvarstår; samtliga elva sviter/168
kontrollfall provas fortsatt. Ingen runtimefunktion, timeout, budget,
nyckel, behörighet eller verklig historik ändras av installationen.
Inget DRIFT_JA för271 antas av återupptagandet. Aktuell fullCI, verkligt
isolerat Supabase-prov och återställningskvitto krävs före slutligt införande.
En tidigare avbruten kostnadsåtgärd återstartas inte utan nytt giltigt mandat.

Nattens120s-avbrott i46289 är en separat observerad blockerare. Lokal
diagnos nådde99sviter/735fall vid120s men är inte en produktionsorsak eller
grön natt. Detta fixturpass påstår inte att hela nattens tidsproblem är löst.
#697:s senare schema26 och manuella27 är faktiskt verifierade i
[#143/6787611387](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6787611387);
00:07-anteckningen nedan är tidigare ögonblicksbild, inte en kvarstående pulsblockerare.

## #723, #697 och #696 mergade; SQL 277 i drift — 2026-11-11

Tobias uttryckliga merge-/driftorder och förtydligande "ja, 696" är utförda:
#723 `bd422691`, #697 `81968897`, #696 `c07687fd`. Alla fyra obligatoriska
CI-jobb och kvalitet var gröna på respektive exakt sluthead. #696:s sluthead
är `6bcb729`, Kontrakt 42926385643; 256 riktade prov gröna. #697:s sluthead
är `deb3968`, Kontrakt 42923910620; 60 riktade prov gröna. Båda fulla
kodpatcherna har återställts byteexakt till respektive main i borttagna
isolerade kopior. Intern verifiering enligt #681, ingen oberoende ACK påstås.

SQL 277 är installerad som `20261111000709 / 277_cockpit_mergebevis`, från
main `c07687fd7ce236edef5cfc675758088a3f7dba02`. Källhash
`43e6810c6419f14db99c535ee7540e984649858a0610ae0503bde7c58b932b79`,
lagrad md5 `cca04b48c35311dc250082da8befe134`, en statement. Torrkörning
16/16 och efterprov 16/16, alla rader sparade, full katalog-/tabellradparitet
före/efter rollback. Advisors oförändrade 20/0/157/1, performance 170,
health 0. DDL 5/5 med egen markör, 0 andra; känt 253-incidentbrus bevarat.
[Drift- och maskinkvitto](../reviews/MIGRATION-277-DRIFT-2026-11-11.md).
[Slutkvitto #143](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6782877044).

#697:s nya pulskod finns på main i det befintliga workflowet och oförändrade
timschemat. Vid kvittots produktionsavstämning 00:07 UTC var en ny faktisk
publicerad puls ännu inte observerad; den senaste var 22:17 UTC från gamla
main. Anslutningen saknar workflow_dispatch och CLI-token är ogiltig. Codex
följer ordinarie schema och redovisar ny körningslänk, head och faktiskt
publicerat utfall i #143; ingen manuell kommentar räknas som workflowbevis.
Om schemat inte kör behöver Tobias starta befintliga `zeus-koordinator.yml`
på main, varefter Codex verifierar utfallet. Inget nytt schema skapas.

Molnet är fortfarande pausat, budgeten 5 000 kr och inga arbetare, molnbyggen
eller faktiskt claimade uppdrag var aktiva vid efterkontrollen. Inga nya
Supabase-grenar eller betalda modellprov skapades. #698/278 var redan i drift
och installerades inte om. SQL 282 är fortsatt **inte godkänd eller installerad**.
#652:s verkliga nej och historiska öppna incident består; den nya vägen
friskförklarar varken den eller sin egen införandemerge retroaktivt.
Det finns inga öppna agent-PR:er när detta kvitto förbereds; endast detta
avslutande dokumentationskvitto öppnas. Idéköns tio parkerade PR:er bevaras.

## PR-kö: fyra leveranser mergade, två ägarbeslut återstår — 2026-11-10

#708, #694, #648 och #703 är mergade i beställd ordning. Tio andra PR:er
är parkerade och stängda först efter att deras rader fanns på main i
[IDEKO.md](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/IDEKO.md); originalgrenarna är behållna. #720 var mergad före
någon stängning. Inget parkerat arbete återupptas utan ägarens ja.

#703 är mergad som `73e2f66` från `3913886` efter grön slut-CI 42879071106.
SQL 282 och rollback är byteexakta mot det gröna nativeprovet; alla 22 fall
och negativa budgetprov består. **282 är inte installerad:** eget hashbundet
DRIFT_JA saknas. SQL-hash `fc13ce37578f10ba891e74be170b6548d7eb919ebb1652816e299fe0f3773150`,
rollback `c40c241832e63429ad728253ca4da1e1e1989d9db15f32b88c4a92682e9f8c9c`.
Därefter återstår produktionstorrkörning, efterprov och advisors enligt grinden.
Kvitto #143/6776705244. QA-ja är inget produktionsbeslut.

#648 är mergad som `639ea76`, sluthead `5389201`, samtliga obligatoriska
kontroller gröna. Faktisk HTTPS 200 och serverad HTML byteexakt mot main,
SHA256 e3c39e236bde52589349b7f67b769a3ed555fc38b39afb18dbd5fe0d74904f9f.
64 klienttestfiler, 15 riktiga Chromium-prov och 18 åtgärdsprov gröna.
Arbetsstatus skiljer väntan, avbrott och okända källor från tomgång;
leverantörshistorik påstår ingen verifierad API-tillgång. Kvitto #143/6776183834.

#694 är mergad som `b459f7b` med grön slut-CI, 15 riktade prov,
1 189 Pythonprov (15 befintliga skips), 985 molnprov, tre fångade mutationer
och verklig isolerad återställning. Textutredningar har avgränsad läs-/rapport-
väg och nekande dispatch. Vanliga uppdrags approvalgrindar består. Worker
hämtar main vid nästa normala start; lyckat liveincidentutfall påstås inte.
Ingen gammal approval besvarades och inget uppdrag startades om.
Kvitto #143/6775807502. Molnet förblir pausat.

Efter dokumentationskvittot återstår bara #697 och #696 i PR-kön. Ägaren har
uttryckligen reserverat deras beslut. Codex synkar kandidaterna med aktuell
main och verifierar samtliga obligatoriska kontroller på exakt sluthead
innan frågorna tas upp. Faktiska slutheads och CI-länkar finns på respektive PR.
Ingen av dem mergas av denna dokumentation.

- [#697](https://github.com/Carneteg/Project-Zeus/pull/697): beslutet gäller
  införande av pulsen som redovisar lästa kontrollutfall utan att påstå
  mergeklarhet. Åtta nätfria pulstestmetoder och totalt 60 riktade prov gröna;
  tre regressioner faller på gamla main. Nettot är tre filer, ingen workflow-
  eller rättighetsändring. Kritisk C-listegrind och ägarbeslut består.
- [#696](https://github.com/Carneteg/Project-Zeus/pull/696): beslutet gäller
  framåträttad bindning mellan verkligt Cockpit-ja och exakt GitHub-merge.
  SQL 277 är oförändrad mot tidigare verkligt native-/rollbackprov,
  SHA256 `43e6810c6419f14db99c535ee7540e984649858a0610ae0503bde7c58b932b79`.
  172 riktade prov gröna; bool som PR-nummer nekas. 277 är varken mergad
  eller installerad och saknar eget DRIFT_JA. #652:s nej/historik består.

[Samlat kökvitto och införandegränser](../reviews/PR-KO-2026-11-10.md).
Nya idéer stannar i idékön; inget nytt funktionsarbete har startats.

## 18-rapport, #720 och 281 verifierade; PR-kön städas — 2026-11-10

Kvällens schemakörning startade 18:04:23 svensk tid och avslutades 18:07:17.
Rapporten skrevs 18:06:53 med rånyckeln zeus_veckorapport_20261110 och
återlästes via zeus_audit som extern:zeus_veckorapport_20261110; separat
DB-jämförelse bekräftar samma innehåll och ingen oprefixad rad i vyn.
Körnings-ID a06a4aa1-c7dc-8321-adec-e382e7f68e67, kvitto #143/6773870269.

#720 är mergad som `3eee9cf6` efter samtliga gröna körda kontroller på
`fc6de296`. ROLLER/IDEKO:s PR-tak och parkeringsregel gäller.
281 är installerad som `20261110173829`, oförändrad godkänd källhash
`6ccd4a80…45a2750`. Torrkörning och efterprov 14/14, alla fall bevarade;
lagrad md5 `4f5910b902c1b31a530bd1cabc3d5769`, exakt en statement.
Katalogparitet och DDL-markör verifierade. Security-advisors 20/0/157/1,
performance/health oförändrade. Molnet är av, budgeten 5 000 kr. Inget
Polymorphic-/M6-uppdrag har startats i detta pass.
[281-kvitto](../reviews/MIGRATION-281-DRIFT-2026-11-10.md).

#708 har nu slutförts, inklusive detta driftkvitto och
parkeringsraderna i [idékön](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/IDEKO.md). #676, #673 och #660 parkeras enligt
ägarens uttryckliga order. Äldre behörighets-/autonomiförslag #565, #562,
#558, #557, #556, #555 och #552 bevaras också som parkerat arbete med
återstående grindar i samma kö. Raderna sparas före stängning och grenarna
behålls. Därefter slutförs #694, #648 och #703 en i taget. #697/#696 bereds
innan endast ägarens konkreta beslut återstår. Ingen ny PR öppnas över taket.

## 279/280 i drift och verifierade — 2026-11-10

#718 är mergad som `305bcce3` efter grön CI. Tobias förtydligade uttryckligen
ja till vanlig CREATE INDEX i det pausade fönstret för befintliga hashvärden.
Före start: exakt 3 805 loggrader; båda index byggdes på 30,513 ms sammanlagt
på produktionsdata i ett rollbackprov. Låsväntan är begränsad till 1 s och
installations-DDL till 60 s per sats. Godkända SQL-källhashar är oförändrade.

279 är installerad som `20261110162450`, 280 som `20261110163212`.
Torrkörning: 279 82/82, 280 59/59. Efterprov: 82/82 efter vardera steget,
alla rader loggade. Lagrade checksummor, en statement, full katalogparitet och
DDL-markörer verifierade. Security-advisors 20/0/157/1; performance/health
också oförändrade. Molnet är fortsatt pausat, budgettaket 5 000 kr.
Inga aktiva byggen eller claimade uppdrag. 281 installerades senare i samma pausade läge; se kvittot ovan.
Kartan står kvar på 283, högsta installerade migrationsnummer.

Slutkvittot är mergat i #721; det tidigare stoppet där är historik.
[279](../reviews/MIGRATION-279-DRIFT-2026-11-10.md),
[280](../reviews/MIGRATION-280-DRIFT-2026-11-10.md),
[alla produktionsrader](../reviews/MIGRATION-279-280-DRIFT-2026-11-10.json).
Nativeprovgrenen är borttagen. Ingen historisk incident eller Polymorphic/M6
har återstartats. Kvittot och den lokala resursstädningen är klara.

## 279/280: återupptagbart kontrolluppdrag störde självtest — 2026-11-10

Run19/20 stoppade på33/36 före apply. De tre felen reproducerades: ett godkänt
waiting_approval-uppdrag valdes före testbygget. Ny kandidatfix isolerar alla
icke-avslutade uppdrag inne i226:s befintliga rollbackblock, med alla testfall
kvar. Låsgranskningen ledde till avgränsad Zeus-städning och en underhållsgrind
före DDL, självtest och efterprov. Samtidiga aktiveringar spärras och andra
arbetsytors uppdrag lämnas skrivbara. [Låsbevis](../reviews/718-LOCK-FENCES-2026-11-10.md).
Nytt ägarbeslut efter grönt Supabase-nativeprov registreras i#718 för
279 `89b958e4…16043c5` och280 `ad735c42…cc7c01`. Fem sviter82/82 efter
vardera steget, populationsregression och samtidighetsprov gröna; provgrenen
är borttagen. [Nativekvitto](../reviews/718-NATIVE-2026-11-10.md).
Installationen är genomförd i pausat fönster; aktuellt driftkvitto finns ovan. [Underlag](../reviews/279-NONTERMINAL-FIXTURE-2026-11-10.md).
Polymorphics parkerade utredning följs separat i#717; den är godkänd men molnet
är avstängt. Ingen återstart eller statusändring är gjord.

## 279/280: nativeprov grönt och #715 mergad — 2026-11-10

#715 är mergad som `eace5e9`. Exakt SQL 279 och 280 har prövats i isolerad
Supabase PostgreSQL 17.11: fem sviter 82/82 efter vardera steget och native
populations-/mutationsregression grön. Alla slutrader finns i kvittot; inga
ordinarie självtestrader var inte ok. Inget test borttaget. Tobias villkorade
DRIFT_JA för 279 `c8d80b34…1e63a27` och 280 `5ee523a9…602eb464` registreras
i #716. Ingen ny produktionsinstallation påstås. Ordinarie driftgrind gäller.
[Nativekvitto](../reviews/715-NATIVE-2026-11-10.md).

## Polymorphic: #709-kvitto och köad återstart bakom molnpaus — 2026-11-10

Aktuell läsning 17:45:43 UTC: samma task c09b85f4 är pending, i_felko=false,
`claimed_by` är `null`. Molnet är fortsatt av. Ingen ny återstart eller modellkörning
görs i detta dokumentationspass. Nedan bevaras det daterade förloppet från morgonen.

#700, #702, #704 och #706 är mergade. #706 är `a8817fe` och löste den
verifierade `tool_choice`-avvisningen. Växeln 24 är fortfarande ACTIVE vid denna
kontroll. Main har senare nått `b490740` genom #699; det betyder inte att dess
Edge-/databasdelar påstås driftsatta i detta Polymorphic-kvitto.

Ägaren begärde omgång 6 genom sin riktiga session. Insamling `42770826149`
och worker `42771264586` använder `a8817fe`. Alla fem Drive-källor är
fullständiga i åtta delar, exakta mot verifierade original, och varje
neutraliserad del finns i uppdragets faktiska mål. Projektets frysta repo är
`29cf751`. Leverantören accepterade anropet: 272 148 in och 16 000 utgående
token, bokfört 9,2419 kr; molnkostnad 0,24 kr. Modellen nådde max_tokens.
Task `c09b85f4-23c1-4748-8b2d-be32953aaddb` var då failed i felkön. Ingen
sparad rapport eller Proceed/Adjust-fråga finns. Inga automatiska omförsök görs.
Detta bevisar komplett underlag och accepterat anrop, inte en färdig rapport
eller att modellens innehållsförståelse verifierats. Svarets blockfördelning
fanns inte i den historiska loggen.

**#709 är godkänd av Tobias och mergad som
`da3401507e08eeacfebe01fbe232ae3d7b67c0f1`.** Tobias svarade ”o, då sätter
vi det i merge och produktion” på exakt sluthead
`61282dd1bcf50d7cb8ed0225bf975b6f30e8922e`. Mergeverktyget använde samma
expected_head_sha. Agentkod, tester och protokoll är återlästa byteidentiska
mot den godkända versionen. Ingen extra Edge-publicering krävs av denna patch:
molnarbetaren hämtar main enligt det befintliga produktionsflödet.

Main-körning `42776274819`, workerjobb `129695385723`, har hämtat exakt
`da34015`, passerat 985 cloudprov och preflight med executor_started=false.
Det är verifierad kod/preflight på produktionsgrenen, inte en ny liveanalys.
Den använder befintlig effort=low som baslinjestandard för rapport och
slutverifiering, med bevarat uttryckligt val. Hela underlaget, max_tokens=16000,
modeller, citatkontroll, ägargrindar och nekande verifiering består.
Stopp-event får endast fasta blocktypsräknare och textteckenantal, inga
svarstexter, tankeinnehåll eller verktygsdata. Mindre modellansträngning kan
försämra rapportkvalitet; ingen lyckad liveeffekt påstås.

Intern verifiering efter basuppdatering: 1 169 Pythonprov (15 befintliga
undantag), 985 cloudprov, 10/10 isolerade rapportprov från exakt sluthead och
verklig omvänd patch som återställer alla 1 703 basfiler byteexakt.
Alla fyra obligatoriska kodjobb, kvalitet och cloud preflight är gröna på
exakt sluthead 61282dd. **Automatisk godkännandekontroll avvisade merge**
för påverkan på betalda analyser och rapportkvalitet samt saknat exakt-head-
bundet ägarbeslut. Hög statisk klassning ersätter inte den högre
införandespärren: kritisk risk och uttryckligt ägarbeslut gäller. Detta
ägarbeslut finns nu på exakt head; ordinarie mergeväg användes efter svaret.
Den tidigare avvisningen bevaras som historik, inte som ett aktuellt stopp.

Ägaren har nu valt **Kör igen** för omgång 6: event `felko_kor_igen`
2026-11-10 08:42:28 svensk tid på samma task c09b85f4. Den är pending,
i_felko=false, först enligt zeus_moln_nasta_uppdrag; tidigare kostnad och
samma frysta dokument bevaras genom ordinarie funktion. Inget nytt
modellanrop har gjorts efter klicket.

**Driftstoppet vid morgonens kontroll var molnet_av**, inte en saknad ägarbeställning.
exekverare.molnet sattes true→false 08:03:30 svensk tid, logg
84ffd9e0-59ba-4d38-8031-a8aedb1e86cb. Drift 42776226861 installerade 278;
279:s tidigare torrkörning stoppade då före apply, och 280–281 kördes inte i den tidigare körningen. Dessa migrationer har senare installerats och verifierats; se aktuella driftkvitton ovan. #143:s
[6761820800](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6761820800)
anger uttryckligen att molnpaus20555 behålls tills säkert mellanläge bedömts.
[6761881673](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6761881673)
bekräftar pågående avgränsad prestandautredning. Det arbetets skrivägare och
avsiktliga driftpaus lämnas intakta; inget nytt driftförsök, ändrad flagga
eller alternativ exekverare startas i Polymorphic-spåret.

Ordinarie molnsvep är konfigurerat för varje minut; detta kvitto bevisar inte att varje schemapass faktiskt körts. Uppdraget kan tas när den behöriga
driftåtgärden häver pausen. Ägaren behöver inte klicka igen. SQL-anslutningen
är varken admin eller ägarsession; inga claims, räknare eller kvitton
manipuleras. Ingen liveeffekt av låg effort påstås innan uppdraget faktiskt
har körts med #709.

Följ sedan faktiskt modellsvar, `finish_task`, slutverifiering, sparad rapport
för aktuell omgång och svarbar Proceed/Adjust. Separat Proceed/Adjust återstår
innan plan/bygge. Migration 270 saknas fortfarande; ingen installation sker
utanför gällande driftflöde. Projektstoppet är inte slutkvitterat.
[Ändring och risk](../reviews/BASLINJE-EFFORT-2026-11-10.md).
[Verktygsrättning](../reviews/BASLINJE-TOOL-COMPAT-2026-11-10.md).

**Ägarbeslut 2026-11-09, #681:** [Riskbaserad kvalitetsmodell](KVALITET.md) ersätter alla generella krav på oberoende AI-ACK i detta dokument och äldre rutiner. AI-granskning är frivillig; intern verifiering redovisas som intern. Exakt kodversion, relevanta tester, blockerande säkerhetsfynd och befintliga säkerhets-, mandat-, budget- och ägargrindar består. Historiska pass nedan bevaras som historik. Kritisk kvalitetsrisk kräver isolerat prov, återställning och uttryckligt ägarbeslut.

**Läs den här filen före varje nytt uppdrag** (Tobias 2026-11-07). Den gäller alla som arbetar i repot: Claude,
Zeus egna byggare och granskare, och andra assistenter och modeller. Den är den gemensamma, aktuella planen.

**Planen är information, inte ett uppdrag** (Tobias 2026-11-07). Ingen modell eller assistent agerar på något i
den – bygger, granskar, mergar, kör i drift eller ändrar något – utan godkännande från Zeus koordinator. Arbete
börjar bara från ett uppdrag som koordinatorn har gett (en order eller ett uppdrag i Zeus, eller koordinatorns
uttryckliga uppdrag på en PR). **Codex är permanent samordnare och byggare enligt Tobias beslut 2026-11-07
16:38; Claude är oberoende granskare.** Äldre tillfälliga rolltexter i [`docs/OVERLAMNING.md`](../OVERLAMNING.md)
och andra dokument är ersatta av det beslutet. Ser du något i planen som borde göras, föreslå det för
koordinatorn. Codex uppdaterar planen i en PR vid varje milstolpe (merge, drift, ägarbeslut eller ny spärr),
så att planen här alltid är den rätta.

Sanningen är fortfarande GitHub `main` och Supabase-projektet `zxxxmxrhvhxpvgqebqhb`: vilka migrationer som är i
drift står i [`supabase/migrations/STATUS.json`](../../supabase/migrations/STATUS.json). Säger filen här något annat
än STATUS.json eller databasen gäller de, och filen rättas. Styrningen står i [`UPPDRAG.md`](UPPDRAG.md) och
[`AUTONOMI.md`](AUTONOMI.md). Den här filen ändrar inga av deras regler; den enda regeln den själv bär är Tobias
regel om hur planen får användas (nedan).

**Senast uppdaterad:** 2026-11-07 21:03 svensk tid, main `0487a7f`. Drift-/passkontrollerna nedan är daterade 19:26 UTC; de påstås inte vara omkörda. Claudes handoff bevaras som daterat underlag.

## Verifierad milstolpe — 2026-11-08 06:04 svensk tid

**266 är nu i drift**, version 20261108050442. Supabase-anslutningen fungerade vid återupptagandet.
Codex körde slutversionens 8/8, fyra mutationer, modellval och idempotens i en isolerad, rekonstruerad Supabase-gren, därefter torrkörning med rollback och apply av endast mergad 266 i produktion.
Efterprov: 266 8/8 och 261 16/16. Security Advisor oförändrad 15/0/154/1. Lagrad SQL innehåller exakt mergad fil.
Testgrenen är verifierat borttagen. Ingen historisk incident återstartad, inget nytt modell-API-uppdrag.
Claude ACK på c5f05ff finns i #642 kommentar 6716012213; merge 9568445 är verifierad.
Driften gjordes direkt via Supabase MCP; ingen Actions-körning påstås, och DRIFT_JA-registret kompletteras efteråt.
[Kvitto](../reviews/MIGRATION-266-DRIFT-2026-11-08.md). Tidigare vänteläge nedan är daterad historik.
Nästa rotorsak och verkligt modellutfall efter 266 återstår; systemet är inte därmed friskförklarat.
## Äldre PR:er och revisionsåtgärd — 2026-11-09

Aktiva rollpekare följer nu permanent Codexsamordning och #681. En passiv strikt licensparser från #559 och
apptoken-rättningen för den befintliga manuella publiceringsvägen #567 införs som avgränsade delmål.
Scout-discovery, automatisk import och nytt publiceringsjobb aktiveras inte av detta införande.
[Leveransscope och bevis](../reviews/OLDER-PRS-688-DELIVERY-2026-11-09.md).

#652:s incident är fortsatt öppen. Ägaren svarade nej på avvikelsebeslut `b5a199d5-04e9-40c3-a9dc-67ce8f554ba1`;
ingen acceptans eller stängning görs och samma fråga ställs inte igen. #562 är fortfarande blockerad för aktivering: Node/Qodo-processens
nyckelgräns är olöst, och nyckelfritt verkligt Actions-prov stoppade på DNS för den låsta klientens värd.
Vercelanslutningens projekt-/deploymentåtkomst kräver separat klarläggande av befintliga grants; miljöns
CONNECT403 är ett annat fel och säger inget om produktionssidans HTTP-status.
[Alla 16 äldre PR-spår](../reviews/OLDER-PRS-688-2026-11-09.md) har separata kvarstående krav.

## Kontrollerat införande — 2026-11-09

#686 och #692 är mergade. Databas273–276 och Växeln23 är installerade från main6b753; exakta SQL-hashar, produktionsprov och Edge-källparitet är återlästa. Vercels GitHub-status säger att sites-admin-bygget är klart, men full produktionsläsning/aliasverifiering återstår på grund av anslutningens403/404. #652:s historiska revisionsärende och egna DDL-avvikelser hålls öppna. M1/M6 är inte slutkvitterade.
[Driftkvitto](../reviews/MIGRATION-273-276-DRIFT-2026-11-09.md).

## Ägarbeslut om budget — 2026-11-08

Tobias: **”Ändra budget permanent till 5000”**. Gällande månadsram är 5 000 kr.
Codex sparade budget.manadstak_totalt_sek = 5000 i produktion 2026-11-08 05:11:38 UTC och återläste värdet.
Ändringslogg b81712af-0762-407b-b286-8a02f3dfb0c2: 10000 → 5000, aktör sql. Inga egna claims, ändrade funktioner eller kringgång av validering användes.
Detta ersätter den äldre instruktionstextens 500 kr och tidigare databasvärde 10000. Befintliga kostnader och reservationer ligger kvar; ingen budget nollställdes.
Det tidigare begärda modellprovet återupptogs som avgränsat TEXTLÄGE-uppdrag bac3e85d-5b9b-4771-b812-c8aa37014fc0 genom ordinarie kö, med befintlig standardbudget 10 kr. Efterkontroll: uppdraget är completed med exakt svar ZEUS_266_LIVE_OK_20261108; molnkörning 42449824450 är klar utan orsak/fel. Två verkliga Växelanrop till anthropic/claude-sonnet-5-5 är klar, totalt bokfört 0,2247 kr. Detta verifierar ordinarie modell-/molnkedja, inte incidentutredarens alternativa modellval eller hela Zeus.
Operatör OpenAI Codex. Inga kodändringar eller migrationer ingår i budgetbeslutet.

## Aktuellt direktuppdrag — 2026-11-08 02:40 svensk tid

### Senaste direktuppdrag: DB-återläsning i drift, 2026-11-08 09:57 UTC

Tobias godkände produktion och överskred separat granskning. Undantaget är
uttryckligt, ingen oberoende ACK. Fyra gröna CI-jobb krävdes före varje kodmerge.
Migration 267 installerad via 42468051485, version 20261108093926, lagrad md5
c2669b9ca959bbdf1319c7256bd1ddb1; 6/6 självtester och väntad advisor-delta.
Testgrenens sex verkliga HTTP-prov passerade, och grenen är borttagen.

Edge drift-lasare version 4 är ACTIVE och aktiverad med egen JWT-verifierare.
Fem nedladdningsbara runtimefiler matchar main 97b0ecd; deno.lock skickad men
inte returnerad av käll-API:t. Giltigt OIDC-kvitto i 42469358023 är schema- och
hashvaliderat och avstämt mot faktiska DB-tabeller: två modellförsök, fyra anrop,
0,0896 kr bokfört, ingen reservation eller osäker kostnad och settled=true.
Saknad/ogiltig identitet får 401. Direkt SQL med falsk claim nekas fortfarande.

Produktnyckelns felaktiga scope, PostgRESTs P0002-status, Deno-hämtningens 504
samt GitHubs nya immutable-ID-subject rättades under leveransen. Inga nya
modelluppdrag startades för läsprovet. Befintlig driftstatus, ägarspärr och RLS
är oförändrade. Inloggad ägarvy är inte liveverifierad i denna session.
[Produktionsprotokoll](../reviews/DB-LASKVITTO-DRIFT-2026-11-08.md),
[driftkvitto 267](../reviews/MIGRATION-267-DRIFT-2026-11-08.md) och
[specifikation](../specs/DRIFT-LASKVITTO.md). Kvitto-PR #657 samlar status/karta
med slutprotokollet; ordinarie grön CI krävs även där. Tidigare validerings-WIP
bevaras separat och äldre daterade passkontroller nedan är inte omkörda här.

### Senare direktuppdrag: rätta leverantörsfel, 2026-11-08

Tobias: **”Rätta felhanteringen”**, efter kontrollprovet i #650 kommentar 6717662992.
Codex ensam skrivägare. Mistral gav 429 och DeepSeek 402; inget alternativ gav modellsvar.
Byte till DeepSeek initierades manuellt och räknas inte som bevis för automatisk fallback.
Byggd rättning bevarar säkra leverantörsavvisningar som strukturerade fel genom Växeln till workern.
Databasens eget utredningslås avgör om ett försök ska avslutas; befintligt svep väljer nästa modell.
Tvåförsöksgräns, budget, RLS, nödstopp, transportosäkerhet och bokföringsgrindar ändras inte.
Ingen ny migration. Lokalt: 105 nätverksfria HTTP-/logikprov och 5 verkliga workerklientprov gröna.
Skrivskyddad DB-kontroll: utredningsfel/saldofel är inte tillfälliga; vanlig 429 är tillfällig.
**Ej driftsatt:** oberoende exakt-head-granskning och CI, merge, Edge-publicering och liveprov återstår.
Worker från main ska komma före ny Edge-version; upprepade historiska 2/2-ärenden startas inte automatiskt.
Kompatibilitet: äldre Edge utan metadata får äldre klienthantering tills Edge publicerats.


Tobias senaste direkta order är leverantörernas **rotorsaker 1–9 i angiven ordning**:
en rotorsak per PR, inget nästa steg byggs före föregående bevisats i drift.
Den ersätter byggordningen i den äldre daterade tabellen nedan, som bevaras som historik.

- **Codex bygger rotorsak 1 i befintliga #642/266**, från uppdaterad main `fe99df4`.
  Senast hämtade remote-head `ccee6016` bevaras och tas in via vanlig merge; ingen ny 266-gren.
  Slutdiffen begränsas till verktygskompatibelt modellval och regression. Repo/PR-läsning och
  runtime/UI-delarna bevaras i historiken för rotorsak 7 och ingår inte i detta steg.
- **#645, #648 och #649 är pausade** för det nya uppdraget och är inte mergade/publicerade av Codex.
  Redan mergade #643/#641/#639/#644/#646/#647 återöppnas inte. Den separata stoppade modell-WIP:en bevaras utan PR.
- **Claude är endast oberoende läsgranskare** på exakt nytt head. Tidigare NACK/ACK och CI får inte återanvändas
  som slutkvittens för ändrad kod. Codex rättar fynd; Tobias beslutar om merge och produktion.
- **Driftgrindar kvar:** riktig Supabase-gren med verifierat skrivägarskap och slutresultat. Det egna första försöket
  skapade ingen gren (kostnadsbekräftelsen löpte ut). En annan gren upptäcktes senare 01:43 UTC:
  `test-266-complete-replay`, `MIGRATIONS_FAILED`, med pågående test_restore-migrationer;
  ansvar/kostnad/head/slutkvitto är begärda i #642 kommentar 6715767652. Ingen dubblett skapas.
  Därefter krävs
  gröna prov, faktisk Claude-ACK, Tobias merge, torrkörning med rollback och separat Tobias-ja enligt DRIFT_JA-flödet.
  Migration 266 är inte i drift vid den faktiska kontrollen i leverantörsunderlaget.
- **Gamla 2/2-ärenden:** Codex ansvarar för senare manuell prövning mot verifierat underlag;
  inga historiska incidenter körs om automatiskt eller som del av detta steg.
- Leverantörstabellen visades före rättning. Mistral har nyckel i `zeus` men inte `projekt`;
  DeepInfra/Nebius saknar adapter i v20. Färskt saldo, aktuell budgetreservation och fungerande
  dispatch av nya modelluppdrag är ännu inte verifierade och räknas inte som aktiva modeller.

Källor, klassfilter och anropsfördelning före/efter:
[leverantörsbortfall 2026-11-08](../reviews/LEVERANTORSBORTFALL-2026-11-08.md).
Exakt sluthead, tester, CI, granskningsbegäran och återstående bevis registreras i #642 och #143.
De äldre drift-/synktiderna nedan är inte omkörda av denna planuppdatering.

## Codex övertagande — verifierat 2026-11-07

Tobias beslut **16:38 är permanent**: Codex samordnar och bygger Zeus. Claude är oberoende granskare på begäran.
Byggaren lämnar ingen slut-ACK på sitt eget arbete; en skickad begäran räknas inte som mottagning eller granskning.
Statusen nedan ersätter äldre roll- och kötexter där de krockar. `STATUS.json`, databasen och PR:ernas senaste
head/CI är fortfarande källorna till faktiskt läge.

Tobias har åter betonat att **Codex ska leda arbetet**. Codex är ensam skrivägare för #645, denna handoff
och befintliga #642. Claude får avgränsade läsgranskningar med exakt head, inga stående bygg-, merge-, drift-
eller passuppdrag. Rollavgränsningen är skickad i #645 kommentar 6712344218; faktisk mottagningskvittens
är ännu inte verifierad. Claudes avslutade #639/#646/#647 hänvisar till separata Tobias-instruktioner och
är inte en generell delegation av samordningen. Codex ansvarar för att upptäcka och reda ut parallella spår.

### Bygge, granskning och nästa handling

| Arbete | Verifierat vid denna uppdatering | Ansvar / väntar på |
|---|---|---|
| #643 Vercels ignoreCommand | Mergad `3c1e5c6` efter Claude ACK på `a12cfc27`. Main-CI run 42392651186 grön. Admin, ship och sites-admin är READY, target production och commit `3c1e5c6` enligt Vercels deploymentmetadata. | Levererad; ingen manuell deployment startad. |
| #645 obligatorisk oberoende granskning | Head `26332ffdab4d8681cda66b536f3ce7c58e66a091`, fyra jobb success i 42402444685 och **faktisk Claude ACK 6712079111**. Byggd gemensam signerad funktion för Carnetegs repon. | **Första prioritet, Codex rättar** P2-A (verifierad credentialgräns/tillitsankare/fingeravtryck) och P2-B (tidsbegränsat bevis) före aktivering. Claude granskar rättningen på ny exakt head, bygger den inte. Tobias utvidgade exakta App-/signerar-/grenskyddsförslag väntar på beslut; inga nycklar/inställningar ändras. Förslaget har 0 approvals/CODEOWNERS, App-ID-bindning, strict, admin-skydd och tom bypass. |
| #642 befintlig 266 | Head `bbc4ff1`, fyra jobb success i 42394505190 men **Claude NACK 6710747651**. P1: kontraktstest som jämför SQL:s verktygsmodellista med Växelns saknas. Faktisk App-läsåtkomst för checks/statuses är också overifierad före merge. | Codex ensam skrivägare; rättar NACK efter #645. 266 är ej i drift. Ingen duplicerande gren, migration eller historisk incidentomkörning. |
| #639 ägaravsikt 265 / #646 drift-ja | Mergade som `2355c62` respektive `31c0c4a`. Claude rapporterar separat Tobias-order, ACK 6711394110 på `41452a54` och grön CI 42400837431. Publicerad v2/v3 uppges byte-identisk med main före drift (6711405268); det är Claudes publiceringsbevis. | Avslutade Claude-åtgärder; de ger ingen stående fortsättningsroll. Codex samordnar fortsättningen och har inte kört parallell drift. |
| #647 kvitto 265 | **Mergat `0487a7f`** efter fyra gröna jobb på `fb6d4410`. Drift 42403002111/job 128494683414 verifierar version `20261107184759`, md5 `54c7ecb1545012b5fe62f319eab5a438`, direkt-SQL-prov 22/22, 6/6 och 13/13. | Main bokför nu 265 i drift. Claudes 6712051650 avgränsar Qodo-/Codex-fyndet: ägarsessionsvägen är **overifierad i drift**, provad i CI via avsikt_agare_265.sql. Ingen gissad produktionssession körs. |
| #641 kvitto 264 | **Mergad `85fa987`** efter faktisk Claude ACK på `2460b4f` (6710585780) och fyra gröna CI-jobb i 42394907817. Kvittot matchar driftjobbet 128444786081/run 42386439628: version 20261107152749, torrkörning 9/9 och tre hashvärden. | Main bokför nu 264 i i_drift och kartan visar 264. Ingen ny migration kördes av kvittomergen. Claude rapporterar skrivskyddat efterprov vid 16:41: alla 11 reserverade rader osaker med samma 68,97 kr; det är Claudes bevis, inte en ny ägarsessionsläsning av Codex. |
| #644 överlämning | Claudes daterade handoff nedan bevaras; denna uppdatering beskriver Codex faktiska övertagande. | Codex uppdaterar; Claude granskar Codex tillägg på sluthead. |

Den separata lokala grenen **codex/utredning-tool-compatible-model är stoppad och bevarad utan PR**. 266 fortsätter
enbart i den befintliga #642. Codex har inte kört någon 265/266-driftsättning i detta pass. Kostnad för pass/CI/Vercel
är inte uppmätt; inga betalda modell-API-anrop gjordes i dessa lokala prov.

**CI och drift är olika bevis:** fyra obligatoriska main-jobb är gröna i 42402998939 på `31c0c4a`.
Separata exekverarkörningar har ändå fallerat, senast 42404871629/job 128500295178 kl. 19:11 UTC:
`växeln HTTP 409 ingen_modell: ingen modell i klassen skriva är tillgänglig för arbetsytan zeus`.
Det gällde incidenten om merge #646, försök 2/2. Ingen automatisk omkörning görs; grön CI friskförklarar inte runtime.

### Claudes tre avstängda pass — funktion och faktisk körning

| Funktion | Vem kör / bevis | Kvarstående osäkerhet |
|---|---|---|
| Beslutskö och audit | Codex samordnar manuellt. GitHub `zeus-agarbeslut.yml` verkställer befintliga ja; senaste verifierade 42404363233 success, 19:04:16 UTC. | Aktuella ja-frågor/incidenter och DB-roadmap/paritet är **okända**: zeus_driftstatus nekar fortfarande ägarsession. Ingen alternativ RPC används. Driftjobbets historiska larm är inte en ny köläsning. |
| Framdrift i roadmap | Codex driver PR-kön; detta pass uppdaterar befintliga handoff #644. `zeus-koordinator.yml`: senaste verifierade schema 42390579800 success, 16:18:18 UTC. | Koordinatorpulsen är **försenad** trots timschema :07. Konsoliderade Codex-tasken är enabled; peek visar legacy last_run_time 19:23:44 UTC men next_run_time=null och inga run_details/result. Det bevisar inte obevakad slutförd tillsyn. Inga nya automations skapas. |
| Cockpitens arbetsläge/dashboard | `zeus-arbetslage-synk.yml` 42404395266 success, 19:04:41 UTC. Jobb 128498853857 loggar 19:04:39.3329861 UTC: 200 rader skrivna, 0 borttagna. `zeus-agentaktivitet.yml` har ny lyckad schemakörning 42402714423, 18:44:02 UTC. | Skrivkvittot är verifierat; tabellens verkliga senaste synktid är inte återläst. Agentaktivitetens senaste körning ligger åter mer än tio minuter bakåt vid denna kontroll; kontinuerlig tiominutersdrift är inte bevisad. Inga blinda omkörningar. |

Supabase-advisors är omlästa: security 15 RLS INFO / 0 ERROR / 154 definer WARN / 1 lösenords-WARN,
jämfört med 153 definer efter 264. Performance INFO: 155 FK, 11 oanvända index, 1 auth-anslutningar
(tidigare FK 148). Dessa är faktiska fynd, inte gröna drift-/paritetsbevis.

**Artefakten ”Zeus läge”, dataset version 332: EJ ÖVERTAGEN / INAKTUELL.** Den är skild från Cockpitens synk.
Uppdateringskälla och åtkomst begärdes i #143 kommentar 6709326990. Claude har rapporterat källa i 6710522721:
Tobias äger artefakten https://claude.ai/artifact/NtR1YwvQ7JfEgeVwzUcRpH, tidigare arbete.json / asset
`/_blob/38dd87f027fc68101abbbbd42fe2ed92` och datasets/arbete version 332, avstängd trigger
`trig_01KaH5r6wQLpERf5PBYcGHMe`. Codex har inte verifierat delning, direkt källåtkomst eller uppdateringskontrakt
och ändrar inte artefakten på gissning. Övriga produkt- och marknadsföringsscheman lämnas orörda.

### Konkret väntar på Tobias

- **#645:s utvidgade exakta inställningsbeslut:** central granskningsapp för alla Carnetegs repon, isolerad gemensam
  signerare och App-bunden obligatorisk kontroll per visad målgren. Endast publik granskningsnyckel i den centrala
  main-miljön, inga nyckelkopior i byggjobb. Tabellen och minsta rättigheterna finns i #645:s
  `docs/zeus/OBLIGATORISK-GRANSKNING.md`. Inget aktiveras före detta beslut, faktisk Claude ACK och grön CI.
- Delning/åtkomst för gamla artefakten om den ska tas över; källa är rapporterad men direkt åtkomst overifierad.
- Ägarsession/åtkomst för de kontroller som nekas; saknat bevis är okänt. Historiska incidenter körs inte om automatiskt.


## Överlämning från Claude till Codex (2026-11-07 16:45)

**Beslut Tobias 2026-11-07 16:38:** Codex tar över ägandeskapet för Zeus som samordnare och byggare. Claude startar
inga nya uppdrag, byggare eller schemalagda pass och mergar ingenting själv. Claudes roll är bara oberoende granskare
när Codex eller Tobias ber om det (första uppgiften: #643 på head `a12cfc2`). Där den här filen eller
`docs/OVERLAMNING.md` säger att Claude är koordinator gäller detta beslut i stället.

### I drift i dag (alla med Tobias ja i `DRIFT_JA.json`)

| Migration / ändring | I drift | Körning | Kvitto |
|---|---|---|---|
| 240 Bygge i importerat repo | 12:44 | run 42369386473 | #631 (mergad) |
| 263 Baslinjen ryms, mall v2 | 13:05 | run 42370918870 | #632 (mergad) |
| 261 Incidentutredning | 13:06 | run 42370918870 | #632 (mergad) |
| 262 Beteendevakten | 13:38 | run 42373329539 | #635 (mergad) |
| 264 Stillastående reservationer släpps som `osaker` | ~16:33 | run 42386439628 | **#641 öppen** (se nedan) |
| Växeln v19 (från main `d59abbdf`, #624) | 14:25 | edge deploy | – |
| Växeln **v20** (från main `dca6e4f7`, #638 OpenAI-fix) | 15:07 | edge deploy, alla 6 filer byte för byte lika med main | – |

Advisors efter 262: 15/0/152/1. 264 deklarerar +1 (`zeus_reservation_angra`) → 15/0/153/1.

### Läge per PR

- **#641 Kvitto 264** (öppnad av workflowets token, head `ce9f29a0`): Claudes verifieringsagent kontrollerar körningen
  (md5, självtest 9/9, advisors) och får igång CI, men **mergar inte**. Codex/Tobias mergar efter grön CI. De 11
  reservationerna (68,97 kr) blir `osaker` först vid beteendevaktens nästa körning (minut 41); totaltaket ska vara
  oförändrat. Kontrollera efter 17:41.
- **#639 265 Ägarens avsikt** (C-listad, head `df71b4ae`): oberoende NACK på `a7f1300f` (P1 Proceed befordrade
  modelltext till avsikt; P2 en väntande del stoppade senare delar). Rättat i `df71b4ae` enligt Codex förslag
  (Proceed sparar aldrig avsikt; citat är underlag i den samlade frågan; ägaren bekräftar med `N: bekräfta`;
  nya planer kräver `beror_pa`). Qodo: inga öppna fynd. **Deltagranskning pågår** (Claude-granskaren). Tobias
  mergar och ger ja för drift; ingen DRIFT_JA-rad finns. Vid drift skapas 0 frågor (inget aktivt projekt har baslinje)
  och Polymorphic får avsikterna hemsida = ja och adminsida = ja med två kanvaskort.
- **#642 266 (Codex)**: Codex egen 266. Claude hade parallellt börjat på samma problem på grenen
  `claude/266-utredning-verktyg` (ingen PR öppnas; grenen pushas som WIP för jämförelse). Rotorsaken som Claude fann:
  261:s `zeus_utredning_valj_modell`/`zeus_utredning_anropbar` låser försök 2 till openai/gpt-6.1-sol, som växeln inte
  kan skicka verktyg till (`OPENAI_CHAT_VERKTYG` i `core.ts` har bara gpt-6-luna). Resultat: 409 `ingen_modell` (tidigare
  502/`modell_last`). 26 ärenden har misslyckat försök 2 och står öppna eftersom `utredning.max_forsok` = 2.
- **#643 Vercel ignoreCommand (Codex)**: väntar på Claudes oberoende granskning.
- **Äldre öppna, ej aktiva:** #567, #565, #562, #559 (väntar Tobias), drafts #558, #557, #556, #555, #552 (vilande).

### Mergat i dag efter 12:00 (Claude)

#627, #628, #625, #630, #631, #632, #629, #635 (263/240/261/262 med kvitton), #638 (OpenAI-fix i växeln), #634
(knappen *Starta ny baslinje*), #637 (264, på Tobias "merge 637"), #640 (DRIFT_JA 264, på Tobias "merge 640").

### Pågående agenter (Claude) vid överlämningen

1. Verifiering av 264 och kvittot #641 – slutar utan merge.
2. Deltagranskning av #639 på `df71b4ae` – lämnar ACK/NACK som rapport.
3. Byggaren för Claudes 266 – stoppad, pushar WIP utan PR.

Inga andra agenter körs. Inga byggare startas.

### Väntar på Tobias

- **#639 (265):** merge och ja för drift efter ACK och grön CI.
- **29fe1750** i beslutskön: svara **Nej** (Polymorphics baslinje v1); därefter *Starta ny baslinje* under Under huven
  för Polymorphic (knappen finns sedan #634).
- **Import av Mingle och Aurefold** via Cockpit (appen Zeus byggare är installerad 12:49).
- **Polymorphic-historik** (Drive-mappens 0.3-dokument m.m.) till `docs/poly/historik/` – inget beslut än.
- **Zeus egen cell (afd516a2)** är pausad tills 261 och 262 är i drift och beteendevakten är grön; vakten var röd
  13:41 (leverans, ci_samma, reservation, cron_utan_resultat, teknisk_fraga).

### Schemalagda pass som måste flyttas

Claude har stängt av sina tre timpass (16:40). De är *inaktiverade*, inte borttagna:

| Pass | trigger | Schema (UTC) | Vad det gjorde |
|---|---|---|---|
| Beslutskön: verkställ drift och övrigt efter ja | `trig_01Wc72Gd16S2xzSvD33auEEg` | `25 * * * *` | Läser ja-frågor och larm, kör `zeus_audit_rapportera` (advisors, ci_main, paritet, roadmap) |
| Zeus roadmap: keep building | `trig_01MYiY6aUrvhwdEdhLxeZVRt` | `20 */2 * * *` | Driver kedjan och startar nästa roadmappost |
| Uppdatera Zeus läge-dashboarden | `trig_01KaH5r6wQLpERf5PBYcGHMe` | `7 * * * *` | Bygger om `arbete` i artefakten "Zeus läge" (dataset version 332) |

Om Codex vill behålla funktionen behöver audit-rapporteringen (`zeus_audit_extern`) och dashboarden nya ägare;
annars blir de inaktuella. Ett fjärde pass, *Mingle Instagram- och Facebook-publicering*, är inte Zeus och lämnas
orört (det publicerar inte efter 8 november).

### Kända risker

- **Utredningar (261) misslyckas på försök 2** tills 266 är i drift (se #642).
- **Byggarvalet** kan fortfarande välja gpt-6.1-sol/astra för verktygsbyggen (Qodo High på #638); i dag finns 0 öppna
  byggordrar låsta till openai. Responses API-adapter för OpenAI saknas.
- **DDL-vakten (253)** öppnar ett incidentärende för varje körning via `zeus-drift-godkand` eftersom den inte känner
  `DRIFT_JA.json` (känt brus; följer 264 också).
- **Kvitto-PR:er från workflowets token får ingen CI** – de måste stängas och öppnas av kontot.
- **Beteendevakten** visar 0 godkända byggordrar och 25 misslyckade försök senaste 24 h; lärandet körs först 04:20.
- **Disk i Claudes container** var full 15:35 (städad till ~6 GB). En testdatabas i bruk raderades av misstag vid
  städningen (ingen driftpåverkan).
- **Huvudutcheckningen** `/home/user/project-zeus` står mitt i en merge på `claude/regel-migrationer`; den har inte rörts.

## Fungerar (i drift)

Hela kedjan kom i drift 2026-11-07 genom `zeus-drift-godkand`, med Tobias ja i
`supabase/migrations/DRIFT_JA.json`, en migration i taget och med kvitto för varje. Advisors efter kedjan: 15/0/152/1.

| Migration | I drift (svensk tid) | Körning | Kvitto (PR) |
|---|---|---|---|
| 243 Projektkanvasen | 03:57 | run 42331634676 | [`MIGRATION-243`](../reviews/MIGRATION-243-DRIFT-2026-11-07.md) (#605) |
| 247 Jev i typade beslut | 04:42 | run 42335172157 | [`MIGRATION-247`](../reviews/MIGRATION-247-DRIFT-2026-11-07.md) (#607) |
| 248 Nyckel till en annan arbetsyta | 06:33 | run 42343226897 | [`MIGRATION-248`](../reviews/MIGRATION-248-DRIFT-2026-11-07.md) (#611) |
| 249 Kostnad per order och miljöfel | 07:10 | run 42345766521 | [`MIGRATION-249`](../reviews/MIGRATION-249-DRIFT-2026-11-07.md) (#614) |
| 251 Nästa åtgärd vid fel | 07:10 | run 42345766521 | [`MIGRATION-251`](../reviews/MIGRATION-251-DRIFT-2026-11-07.md) (#614) |
| 250 Källåtkomst | 07:11 | run 42345766521 | [`MIGRATION-250`](../reviews/MIGRATION-250-DRIFT-2026-11-07.md) (#614) |
| 252 Inga småtak | 07:12 | run 42345766521 | [`MIGRATION-252`](../reviews/MIGRATION-252-DRIFT-2026-11-07.md) (#614) |
| 253 Beslutsrouting | 07:32 | run 42347422400 | [`MIGRATION-253`](../reviews/MIGRATION-253-DRIFT-2026-11-07.md) (#617) |
| 237 Projektimport och baslinje | 07:49 | run 42348610864 | [`MIGRATION-237`](../reviews/MIGRATION-237-DRIFT-2026-11-07.md) (#619) |

Dessutom finns i drift allt annat i `i_drift` i STATUS.json (bland annat 245, 246 och 255), Växeln och
nyckelkontrollen, molnexekveraren, schemalagda jobb och Kommandobryggan på Vercel från main. Inga migrationer i
kedjan väntar på drift; `ej_i_drift` har bara 131 och 222.

**Klart efter 247:** växeln (`supabase/functions/vaxel`) är driftsatt om som v18 från main `90c53796`.

**Budget (Tobias 2026-11-07):** totaltaket står kvar på 10 000 kr i månaden (migration 255) och är sedan 252 det
enda penningtaket i databasen. Codex-ordrarna #603 och #610 har tillsammans en egen ram på högst 2 500 kr, och den
första piloten, i projektet Polymorphic, högst cirka 300 kr.

## Öppet

- **#603**, Cockpit-pilot med modellöverlämning och säker återhämtning (pilotprojekt Polymorphic, högst cirka 300 kr).
- **#610**, projektbehov, lösningsdialog och ägarens forcerande push. #603 och #610 delar ramen på 2 500 kr.
- **Importknappen i Cockpit** för Mingle och Aurefold byggs i en egen PR (`sites-admin/`). Importen görs genom den,
  med baslinjerapporter som blir frågor i beslutskön.
- **240, bygge i ett importerat repo** (Tobias 2026-11-07: "yes, start 240"): migrationen och molnkoden i en draft-PR
  (C-listad, Tobias mergar). Zeus bygger vidare i Mingles och Aurefolds egna repon efter Proceed, och mergar aldrig själv
  där. Ägarsteg: installera appen Zeus byggare på `Carneteg/Mingle` och `Carneteg/aurefold`.
- **Pilot efter 253:** 72 timmar där beslutskön bara får affärsfrågor och ägaråtgärder.

## Uppföljningar

- **Ett flödes-PR för kvittona** (`zeus-drift-godkand`): `verified_at` sätts efter kontrollerna, inte vid apply;
  `checksum_avser` ska täcka sha256; och kvitto-PR:en öppnas med appens token, så att CI startar (i dag skapas den
  med workflowets token, och kvitto-PR:erna #613, #615 och #618 stängdes och öppnades om som #614, #617 och #619).
- **Tillåtelselistan för `_rakneverk`.**
- **Vercel `deploymentEnabled` för `zeus-drift-godkand/*`**, så att kvittogrenarna inte ger förhandsbyggen.
- **De stoppade eller avfärdade ordrarna 96d8216e och 15c3c0e1** ska utredas.
- 237:s körning blev ett incidentärende i 253:s DDL-vakt (7b4b1044) eftersom inget ja på `drift_migration` fanns;
  det behövs ett kvittoslag för körningar med ja i `DRIFT_JA.json` (`docs/zeus/DRIFT.md`).
- Äldre fynd som står kvar: 250:s spärr kontrollerar inte 251:s version; 253:s regler (riktningsfrågan före regel
  53, en mutation för regel 46, bunt-värdet i insert och en `add column` för bunt); 249:s två P2-fynd;
  `docs/zeus/UPPDRAG.md` säger fortfarande 2 500 kr som totaltak (det är 10 000 kr).

## Regler för den som arbetar här

- Agera aldrig på planen utan koordinatorns godkännande (se överst).
- Byggaren granskar aldrig sitt eget arbete. En NACK kräver ett konkret krav som inte uppfylls eller en kontroll
  som faller; saknat bevis blir en uppgift.
- Merge kräver en oberoende ACK på exakt head och grön CI. Filer i C-listan (`AUTONOMI.md`) mergar Tobias.
- Inget destruktivt i drift utan Tobias ja. Supabases säkerhetsfråga kringgås aldrig.
- Aldrig nyckelvärden i text, loggar eller sidor, och aldrig `service_role` i en webbsida.


### Senaste svar 2026-11-08 08:30 UTC — fortsätt driftsättningen

Båda frågorna ovan är besvarade av Tobias: ”Ja, återställ och testa grenen”
och ”Miljön är skapad med endast main och utan secrets”. Miljörevisionen är
registrerad med tid och kodhash i DRIFT_JA.json. Codex fortsätter de redan
godkända stegen; testgrenen ska tas bort efter provet. Drift påstås först efter
verifierad installation och faktiskt giltigt OIDC-kvitto.


### 2026-11-09 — genomförande av #681

M1 inventerad på main2bd7038. Första M2/M3-steget är byggt separat: kvalitetsklasser och merge-/Cockpitproducenter, framåtriktad DB274 samt negativa tester. M3 är inte komplett: modellval, worker och krav-/leveransbindning har äldre AI-grindar kvar. Ingen merge eller drift i detta pass; #670:s övriga leveranser och gamla C-listan består. Se KVALITET.md och AI-ACK-INVENTERING-681-2026-11-09.md.

### Säkerhetsfortsättning #681 — 9 november

Ägarens ”då kör vi säkerhetsarbetet” verkställs i befintlig #682. Intern verifiering275 förbereds med bevarade FK-/kravbindningar, låst task-/worker-/versionsscope och kriteriemappning; automatisk drift är inte aktiverad.224 riktade Pythonprov(4befintliga skips) och70 kvalitetsprov i ren standardmiljö är gröna lokalt. Ny exakt-head-CI och faktisk SQL-provning återstår innan 275 kan kvitteras testad. Inga produktioner eller testgrenar har ändrats av detta pass. Separat ägare återställer isolerad274-testgren; #273-grenen är orörd.

2026-11-09, #681: kandidat276 skiljer byggstart från slutverifiering. Ingen AI-granskare krävs för start; saknade kriteriebevis ger fortsatt verifieringsarbete utan automatgodkännande eller betald rättningsloop. Ej mergat/driftsatt. Verkligt isoleringsprov blockerat av #683, ingen grön rollback. Se [276-protokollet](../reviews/GRANSKARE-VALFRI-276-2026-11-09.md).

## Framåträttning av Cockpit-mergebevis — 2026-11-09

277 är byggd och provad i lokal full SQL-kedja samt verklig isolerad Supabase-rollback. Exakt PR/head/merge-SHA och GitHubs merged_at binds till ett riktigt tidigare Cockpit-ja; inga gamla ägarposter ändras. #652:s ägare har avböjt avvikelseacceptans och incidenten hålls öppen. Ingen installation/DRIFT_JA finns för277. Tidigare head e7130c8 hade 4/4 CI; normal integration med main72c7a5a kräver nya exakt-head-kontroller och slutgranskning. Inget versionsbundet produktionsmandat skapas här; ordinarie C-/ägar-/driftgrindar återstår. [Bevis och införandegräns](../reviews/COCKPIT-MERGE-PROOF-277-2026-11-09.md).
