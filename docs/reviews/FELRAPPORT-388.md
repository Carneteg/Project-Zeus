# Felrapport 388: G0, intaget och statusen (B13, B5, B15, B10)

Datum: 2026-12-01. Allvar: P4 (inga pengar, inga data förlorade; ägaren fick dubbelarbete, en felaktig status och en onödig fråga). Rättning: migration 388 och Kommandobryggan v2/v3 på grenen `claude/g0-intag-och-status`. Källa: Codex G0-simulering (`docs/zeus/overlamning/codex-g0-simulering.md` på `codex/g0-simulering`). Läget i drift är läst med SELECT 2026-12-01; inget är skrivet.

## B13: dubbletter i idéintaget

**Vad hände.** Två uppladdningar av samma mening (`egen_ide.txt`, 100 byte, samma eTag `f2ceeba1…`) med olika filvägar, 20,8 sekunder isär (04:17:15 och 04:17:36 UTC), blev två underlag och två uppdrag. Båda gick till agenten och debiterades.

**Varför.** `zeus_ide_underlag_skicka` (110, med 385:s mål) jämförde bara filvägen. Klienten ger varje uppladdning en ny uuid-mapp, så samma innehåll fick alltid en ny väg. Det fanns inget begärande-ID och ingen innehållsnyckel.

**Varför det inte upptäcktes tidigare.** Proven för intaget (111, 113, 122, 182 och 385) prövade samma filväg två gånger, aldrig samma innehåll under en ny väg. Testfixturerna lade filer utan eTag, så samma innehåll gick inte ens att uttrycka. Klientens skydd ("ingen automatisk omsändning") gällde bara ett obekräftat svar, inte en andra uppladdning.

**Vilket prov fångar det.** `tests/db/g0_388.sql` (via `tests/db/g0_388.sh`, slutprov 388 i `tests/db/selftest.sh`) laddar upp samma innehåll två gånger med olika vägar och kräver samma underlag och uppdrag (`aterbrukad`). Provet visar också att samma prov utan 388 fäller just det fallet. Det prövar dessutom annan ägare, annat innehåll, tio minuter, ett avslutat eller misslyckat uppdrag (som aldrig återbrukas, inte heller inom fönstret), arkiverat underlag, taket och begärande-ID. Svaret bär underlagets `sokvag`, och klienten tar bara bort den uppladdade filen när den skiljer sig. En omsändning med samma filväg och begärande-ID raderar alltså aldrig underlagets egen fil (granskningen av 01bda6c9, fynd 2). `sites-admin/test-v3-ideer.cjs` och `sites-admin/test-ideas.cjs` prövar att klienten tar bort den nya kopian men aldrig underlagets egen fil, och visar det befintliga underlaget.

## B5: publicera omarkerat och en felaktig dialogtext

**Vad hände.** I idébeslutet var alla mandat omarkerade, också för ägarens egen idé. Publiceringen (376) kräver det sparade mandatet, så ett godkännande utan publicera gav ett projekt som aldrig kunde publiceras. Bekräftelsen sa "Mandatet kan inte ändras i efterhand", fast mandattillägg finns sedan 334.

**Varför.** Formuläret byggdes före 334 och före G0:s ägarflöde. Ingen standard sattes efter källan.

**Varför det inte upptäcktes tidigare.** Klientprovet sa uttryckligen "inget mandat förkryssat" (`test-v3-ideer.cjs`), och dialogtexten prövades inte mot 334.

**Vilket prov fångar det.** `sites-admin/test-v3-ideer.cjs` och `sites-admin/test-ideas.cjs`: publicera är förkryssat för en idé med källan `tobias` men inte för bevakningens. Bekräftelsen och sammanfattningen nämner mandattillägg och budgethöjning.

## B15: projektbygget står på vantar

**Vad hände.** Elpriskollen har klara leveranskvitton (376) för alla tre delar i byggplan v3 (2026-12-01 03:49, 03:52 och 03:56 UTC). Ändå står `zeus_projektbyggen` på `vantar`, utan `senaste_commit` och `klar_at`.

**Varför.** Inget skrev projektbygget när kvittona blev klara. 376 rör med avsikt bara adressen. Slutgrinden i 143 (`zeus_projekt_klar`) hör till det gamla uppdragsspåret (081), som byggplansspåret (185 och framåt) inte använder.

**Varför det inte upptäcktes tidigare.** 376:s prov gäller ett kvitto per order, aldrig projektet. Ingen svit läste projektbygget efter den sista ordern i en plan.

**Vilket prov fångar det.** `tests/db/g0_388.sql`. Ett kvitto i en äldre plan ändrar inget. En av två delar klar ger fortfarande `vantar`. Den sista delen ger `klar` med det sista kvittots `mergad_sha` och `klar_at`. Utan aktiv plan ändras inget. `zeus_selftest_g0_388()` prövar triggern i drift.

**Vad som händer efter klart i 081:s uppdragsväg.** `zeus_projekt_dispatch` (210) frågar efter ett marknadsuppdrag för ett klart projektbygge utan väntande tillägg (`zeus_projekt_tillagg_vantar = 0`), annars efter ett bygguppdrag. `zeus_projekt_uppdrag` (143/374) ger ett bygguppdrag för ett klart projekt bara när tillägg väntar, och bara i det delade repot. Ett marknadsuppdrag kräver organiskt i mandatet och projektets budget. Med bara publicera i mandatet, som Elpriskollen, startar inget uppdrag; det prövas i `tests/db/g0_388.sql`. Med organiskt i mandatet startar ett marknadsuppdrag inom mandat och budget, som 081 avsåg.

**Historiska rader (kräver Tobias, inte byggt).** 388 ändrar bara framtida kvitton. Elpriskollens rad blir inte klar av installationen, eftersom dess kvitton blev klara före 388 och ett klart kvitto aldrig ändras. En engångsrättning skulle skriva befintliga rader: för varje projekt vars aktiva plan har klara kvitton för alla delar, kör `select public.zeus_projektbygge_klar_388(<sista orderns id>)` (för Elpriskollen order `42f08ee1-a020-4501-abc6-ea303a23ccb2`, del 3). Den ska köras först efter 388 och efter Tobias ja.

## B10: extra ägarfråga om Validering → Bygge

**Vad hände.** Svepet lade frågan "Steg upp: … (Bygge)" för ett giltigt projekt med godkänd plan. Det skedde fast Tobias 2026-11-27 sa "Zeus sköter steget till bygge." (fjärde gången enligt honom själv). I drift finns fem frågor om steg 2: fyra besvarade ja men inte verkställda, och en verkställd.

**Varför.** 357 satte `zeus_steg_auto_max()` till 1 enligt valet 2026-11-25. Beslutet 2026-11-27 ersatte valet men fördes aldrig in i databasen. 357:s självtester låste dessutom fast det gamla valet ("inte 1 (Validering)").

**Varför det inte upptäcktes tidigare.** Ägarbeslutet fördes in i protokollet utan en uppdragsrad eller en migration. Självtesterna prövade det beteende som skulle bort och var gröna.

**Vilket prov fångar det.** `tests/db/g0_388.sql`: Zeus höjer ett giltigt projekt med godkänd plan från Validering till Bygge utan ägarfråga. Bygge → Lansering är fortfarande en fråga, och ägaren kan ångra steget. `zeus_selftest_nasta_steg_230` (del 5), `zeus_selftest_beteende_262` (del 5 och 6) och `zeus_selftest_fasgrind_357` (del 8) prövar nu beslutet 2026-11-27.

**Följdfel som granskningen hittade (01bda6c9, fynd 1).** 262:s vakt `zeus_beteende_fas_fast` räknar projekt under `zeus_steg_auto_max()`. Med 2 skulle den räkna Validering, och rökprovets sandlåda (eget rött krav) och projekt med en obesvarad eller ej verkställd fråga skulle öppna incidentärendet "Fasen står still fast planer godkänns". 388 låter vakten räkna bara projekt vars grind är grön och som inte har en öppen begäran. Proven i `tests/db/g0_388.sql` täcker tre fall: grön grind ger fel som förut, ett rött krav räknas inte, och en begäran med svaret ja räknas inte.

**Kvar.** Frågor som redan väntar eller är besvarade ja men inte verkställda (`zeus_steg_auto` hoppar över ett projekt med en öppen begäran) står kvar. Ägaren kan trycka Höj steget, eller så görs frågan inaktuell. Att stänga dem skriver befintliga rader och kräver Tobias.
