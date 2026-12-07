# CI: vad som körs när

Ägarbeslut: [AGARBESLUT.md](AGARBESLUT.md), 2026-11-26 ("lägre kostnad för GitHub Actions"), och Z0 (C17): 28/11 ("sänk Actions-förbrukningen, bara .github/workflows") och 29/11 ("vi kör på din rekommendation"). Tidigare lärdom: `docs/LESSONS.md`, 2026-11-16 (Actions-kostnad).

## Kontrakt (`.github/workflows/kontrakt.yml`)

De fyra obligatoriska kontrollerna (`scripts/auto_merge.py` OBLIGATORISKA, `scripts/kvalitet.py` REQUIRED) är jobben `python`, `sites`, `databas` och `vaxel`. Alla fyra körs alltid, på varje pull request, varje push till main och varje natt (02:41 UTC). Ingen obligatorisk kontroll hoppas över på jobbnivå: kvalitetskvittot kräver `success`, inte `skipped`.

Databaskedjan är tre jobb (2026-11-26; i ett jobb tog kedjan 70–112 minuter och avbröts vid 120 utan att något prov föll):

- `databasvag`, "Databaskedjan, snabbspår": steget "Snabbspår, behövs databaskedjan" (`scripts/ci_databas_behovs.py`) avgör om kedjan körs.
- `databasdel`, "Databaskedjan, del bas" och "del slut-1" till "slut-4": fem parallella jobb som vart och ett bygger sin egen bas och kör en del av kedjan (`SELFTEST_DEL` i `tests/db/selftest.sh`). Hoppas över när snabbspåret säger nej. Inte obligatoriska var för sig.
- `databas`, "Migrationer och självtester (Postgres 16 med Supabase-stubbar)": det obligatoriska kontrollnamnet. Jobbet samlar utfallet och körs alltid (`if: always()`). Det är grönt i exakt tre fall: alla fem delar kördes och är gröna; snabbspåret säger att kedjan inte behövs; eller samma träd var redan grönt med alla delar i en tidigare körning (beviset nedan). Allt annat är rött med en läsbar orsak: "väntar på klar-for-merge", "avbruten" (körningen ersattes, inget prov föll) eller "en del är röd eller saknas". Vilket prov som föll står i den röda delens logg.

### Etiketten klar-for-merge och beviset för samma träd (Z0)

Snabbspårets utfall `databas` är ett av fyra:

| Utfall | När | Delarna | Jobbet `databas` |
|---|---|---|---|
| `false` | Ändringen rör inget kedjan läser | hoppas över | grönt |
| `redan` | Kedjan behövs, och exakt samma träd (`git rev-parse HEAD^{tree}`) har redan varit grönt med alla delar | hoppas över | grönt, med körningen som bevis |
| `true` | Kedjan behövs: natten, push till main utan bevis, eller PR med etiketten `klar-for-merge` | körs | grönt bara om alla delar är gröna |
| `vantar` | Kedjan behövs på en PR utan etiketten och utan bevis | hoppas över | **rött**: "Databaskedjan väntar på klar-for-merge" |

Invarianten: jobbet `databas` blir aldrig grönt för en ändring som kräver kedjan om inte kedjan har körts grön på exakt det trädet. En PR med databasändring är alltså röd tills etiketten sätts och kedjan har gått igenom; det är avsiktligt (en falsk grön är värre än en röd). Arbetsgången blir: granskning klar, sätt `klar-for-merge`, kedjan körs en gång (händelsen `labeled` startar den utan ny push), grönt, merge. En ny push efter etiketten kör kedjan igen på den nya headen.

Beviset läses ur GitHub, aldrig antas (`scripts/ci_databas_behovs.bevis`): jobbet `databas` skriver notisen "Databaskedjan grön" med trädet och körningens id, men bara när alla delar kördes och är gröna. En senare körning på samma commit (PR-headen; på main PR:en som mergades in som exakt den commiten, `/commits/{sha}/pulls`) läser check runs med det obligatoriska namnet (`filter=all`), notisen (annotationerna), jobbet, körningen (`kontrakt.yml`, `pull_request`, samma head och repo) och körningens försök, där alla fem delar ska finnas en gång och vara gröna. Varje avvikelse eller fel ger inget bevis, och då körs kedjan (main) eller väntar på etiketten (PR). Natten frågar aldrig efter bevis och kör alltid hela kedjan. En squash-merge på main ger samma träd som PR:ens mergecommit när main inte har flyttat sig (kontrollerat för #1163: båda `3519b7fb`); har main flyttat sig är trädet ett annat och kedjan körs.

Snabbspårets jobb har därför läsrätt till Actions och check runs (`actions: read`, `checks: read`) och jobbets token i steget som kör skriptet; inget annat jobb har mer än `contents: read`.

En etikett som inte är `klar-for-merge` startar också en körning (GitHub kan inte filtrera på etikettens namn). Den avbryter inte en pågående körning utan köar bakom den (`concurrency`), och hittar då beviset om den pågående blev grön. En ny push och etiketten `klar-for-merge` avbryter som förut. När en push avbryter en körning blir den gamla headens `databas` rött med orsaken "avbruten", inte som ett fallet prov; grått (cancelled) eller överhoppat går inte utan att försvaga invarianten, eftersom auto-mergen (`merge_vakt.GRON`) och branch protection räknar `skipped` som grönt.

### Delarna

| Del | Innehåll | Tid (snabb till långsam löpare) |
|---|---|---|
| `bas` | Alla migrationer med proven i nummerloopen, alla `zeus_selftest_*`, de parallella blocken (271–318, 319, 320, 315–322, 328) och de tre samtidighetsproven (099, 146, 5000 kr) | 24–43 min |
| `slut-1` | Basen, sedan slutproven 357, 361, 363, 367, 407, 377, 408, 399, 400 | 27–45 min |
| `slut-2` | Basen, sedan 339, 341, 412, 352, 420, 356, 373, 416, 907, 411, 385, 409, 410, 384, 401 | 27–45 min |
| `slut-3` | Basen, sedan 343, 344, 348, 350, 353, 375, 376, 423, 358, 389, 421, 390, 417, 392, 405, 395, 403 | 27–45 min |
| `slut-4` | Basen, sedan 332, 336, 337, 340, 342, 347, 349, 354, 355, 364, 419, 365, 366, 418, 386, 415, 388, 404 | 27–45 min |

Basen (14–24 minuter) är densamma i varje del, så ett slutprov möter samma databas som i en hel körning. Slutproven är blocken efter `parallella_klara` i `selftest.sh`; vart och ett arbetar bara i egna kastbara kopior eller på en egen bas. Tiderna är räknade på körningarna 45810756462, 45791480465 och 45801565237 (slutproven tog tillsammans 52–85 minuter, det längsta är 358 med 9–12). Tidsgränsen per del är 120 minuter (75 till 2026-12-04, då Tobias valde "Höj gränsen till 90" efter att slut-3 och slut-4 nått 75 på långsamma löpare på #1319, trots gröna prov; 90 till 2026-12-06, då Tobias valde "Höj till 120 minuter" efter att slut-2 och slut-4 nått 90 på #1366 med basen på 24 minuter och main låg på 85–90 minuter i varje del). Auto-mergens tur (`TUR_MAX` i `scripts/agarbeslut_verkstall.py`) är gränsen plus 5 minuter, 125. 2026-12-01 nådde slut-1 gränsen mitt i 385:s slutprov (körning 46593404085: bas 27, slut-3 32, slut-4 45, slut-2 50 och slut-1 över 75 minuter), så 385 och 386 flyttades till slut-3 och slut-4. 389 (från #1212) lades i slut-1, som då nådde 63 minuter; den flyttades till slut-3 (36 minuter). 388 lades i slut-1, som var kortast efter flytten (40 minuter på körning för 745f73e6, mot slut-2 63 och slut-4 66). 395 (ett transaktionsbundet prov på någon minut) lades i slut-3, som var kortast (36 minuter). 399 (en egen driftlik bas som 386:s, ett par minuter lokalt; omnumrerad från 396, som #1252 har reserverat) lades i slut-1. 400 (egen driftlik bas, cirka 4 minuter lokalt på PG16) lades i slut-1, som efter flytten av 388 och 365 var kortast. 403 (egen driftlik bas, cirka 4 minuter lokalt på PG16) lades i slut-3, som var kortast. 404 (egen driftlik bas som 401:s med 403, cirka 4 minuter lokalt) lades i slut-4, eftersom slut-3 fick 403. 2026-12-03 nådde slut-1 gränsen igen på #1308 (körning 47188635927, head d3a5aa64: bas 33, slut-2 43, slut-4 45, slut-3 46 och slut-1 över 75 minuter, avbruten mitt i 400:s slutprov; 358:s slutprov tog ensamt cirka 18 minuter), så 358 flyttades till slut-2 och 361 (cirka 3,5 minuter) till slut-4. På nästa head (7ae1cd0c) nådde i stället slut-4 gränsen två gånger (körning 47205980222, med omkörning) på långsamma löpare: basen tog 25 minuter mot 14, 363 12 mot 8 och 364 8 mot 4,5, och slut-4 avbröts i 386 före 404, medan slut-1 slutade på 44 minuter. Därför flyttades 361 och 363 (tillsammans cirka 15 minuter på långsam löpare) till slut-1. 405 (egen driftlik bas som 404:s, cirka 2 minuter lokalt på PG16) lades i slut-4: på nattkörningen 47259906113 (2026-12-04, samma slutprov som nu) tog slut-3 38 minuter, slut-4 51 och slut-1 70, och slut-2 nådde gränsen 75; slut-1 och slut-2 ligger alltså nära taket; slut-3 var kortast men hölls fri enligt uppdraget. I raden står 405 före 388, så att listproven för 388 och 404 (`388, 404 |`) håller. 2026-12-04 nådde slut-2 gränsen på #1319 (körning för cbdf77bb: basen 20 minuter, 358:s slutprov 14,5 minuter, avbruten i 401) liksom på nattkörningen 47259906113, så 358 flyttades till slut-3 (38 minuter på nattkörningen). Raden för slut-2 visar nu också 366 och 907, och raden för slut-3 392 (från #1222), som redan låg där i `SLUTPROV`. På nästa körning (head 2651b87b, långsamma löpare: basen 24 minuter mot 14) nådde i stället slut-3 och slut-4 gränsen, trots att alla prov som hann köras var gröna: slut-1 68, slut-2 43, slut-3 över 75 (avbruten i 385; 358 tog 15,6 minuter) och slut-4 75 (alla prov klara, 405 inräknat, men avbruten vid gränsen). Därför flyttades 385 till slut-2 och 405 (cirka 6 minuter) till slut-3; 344 och 350 står kvar i slut-3, eftersom listprovet för 375 låser början av raden. 358 (cirka 9 minuter på snabb, 16 på långsam löpare) ligger i slut-3: med den i slut-2 blev slut-2 skev (cirka 40 minuters slutprov på snabb löpare mot cirka 27 i de andra) och beräknat över 90 minuter på långsam löpare (fristående granskning av d3bad086, där slut-2 och slut-3 fick snabba löpare: 56 och 44 minuter, slut-1 68 och slut-4 70 på långsamma). Med 358 i slut-3 blir slut-2 cirka 77 och slut-3 cirka 85 minuter på långsam löpare; det ryms under gränsen 90 (#1323), inte under 75.

Fem delar kostar fler Actions-minuter per full körning än ett jobb (ungefär 130–220 mot 76–120), eftersom basen byggs fem gånger. I gengäld går ingen körning förlorad vid tidsgränsen, och en körning där kedjan inte behövs kostar två korta jobb.

410 (egen driftlik bas som 405:s, med 408 och 409, och tio mutationsprov, cirka 4 minuter lokalt på PG16) lades i `slut-2`, som hade mest marginal på de senast redovisade körningarna (43 minuter mot 68–75 för de andra). Numret står före 384 och 401 i tabellen och före 401 i `SLUTPROV`, så att raden fortfarande slutar på "384, 401 |" och `SLUTPROV` på 401. 409 (#1339) står närmast före 410 i båda listorna.

418 (egen driftlik bas som 410:s, med 408, 409 och 410, fem mutationsprov och ett sparat ångerprov, cirka 4,5 minuter lokalt på PG16 med basbygget) lades i `slut-4`, eftersom `slut-2` redan har 409 och 410 och `slut-1` och `slut-3` ligger närmast gränsen. Numret står före 386 i tabellen, så att raden fortfarande slutar på "388, 404 |", och efter 386 i `SLUTPROV`, så att listan fortfarande slutar på "409:2 410:2 401:2" som 410:s listprov kräver.

419 (egen driftlik bas som 418:s, med 408–412, 407 och 418 i driftens ordning, och tretton mutationsprov, cirka 4,5 minuter lokalt på PG16 med basbygget) lades i `slut-4`, den lättaste delen på senaste main-körningen 47659350923 (92e334fe: slut-4 67, slut-2 72, slut-1 76 och slut-3 83 minuter). Numret står efter 364 i tabellen och i `SLUTPROV`, så att listproven för 404, 415 och 418 (`366, 418, 386, 415, 388, 404 |`, `386:4 418:4 389:3`) och 410/411 (`409:2 410:2`, `411:2 401:2`) håller.

420 (egen driftlik bas som 418:s, med 382–418 i driftens ordning, eftersom kedjan saknar 341:s zeus_halsa och andra slutprovs vyer; basen, installationen, beteendet, återställningen och fem mutationsprov tar cirka 40 sekunder lokalt på PG16) lades i `slut-2` efter 352, mitt i raden, så att listproven för 412 ("339, 341, 412, "), 411 och 410 (slutet "384, 401 |" och `SLUTPROV` på 401) står kvar.

411 (egen driftlik bas som 410:s, med 410, och ett mutationsprov; installationen och provet tar sekunder, basen några minuter) lades i `slut-2` före 385, så att raden fortfarande slutar på "385, 409, 410, 384, 401 |" och `SLUTPROV` på 401.

2026-12-05 nådde `slut-2` gränsen 90 minuter både på main (538bf2bc, efter 407) och på #1357 (859f7141: bas 35, slut-4 38, slut-3 58, slut-1 70, slut-2 avbruten i 411 efter 90; slutproven i slut-2 tog 5–8 minuter styck på långsam löpare). Därför flyttades 352 och 356 till `slut-3` och 365 och 366 till `slut-4`, de två kortaste delarna; listproven för 375 och 403 låser början och slutet av raden för slut-3, så de står mitt i. Beräknat blir slut-2 cirka 70, slut-3 cirka 70 och slut-4 cirka 50–75 minuter på långsam löpare. Fyra delar räcker inte länge till: nästa steg är en femte del i arbetsflödet (C-listad fil, kräver Tobias). På nästa körning (56de765c) blev slut-2 klar på 61, slut-1 67 och slut-4 44 minuter, men slut-3 nådde gränsen i sitt sista prov (405): basen 24 minuter och 358 ensamt 16. Därför flyttades 352 och 356 tillbaka till `slut-2`, och 358 står kvar i `slut-3` (i `slut-4` hade den gett cirka 98 minuter på långsam löpare, där slut-4 med sina 13 gamla prov tog 70 på d3bad086). Beräknat på långsam löpare: slut-2 cirka 83, slut-3 cirka 85 och slut-4 cirka 83 minuter. Marginalen är liten; en femte del behövs.

412 (egen driftlik bas med 403 och 404 som i drift; installationen och provet tar sekunder, basen några minuter) lades i `slut-2`, som var kortast på 2026-12-05 (65 minuter på ad3eed11 mot 77–83 för de andra; slut-4 har redan 365, 366 och 415). Numret står efter 341 i raden.

408 (egen driftlik bas som 404:s, cirka 5 minuter lokalt på PG16) lades i `slut-1`, eftersom 405 och 406 lägger sina i `slut-2` och `slut-3`. Numret står före 399 och 400 i tabellen, så att raden fortfarande slutar på "399, 400 |".

415 (egen driftlik bas som 410:s, med 410, och sju mutationsprov, cirka 3 minuter lokalt på PG16) lades i `slut-4`, som efter flytten av 405 till `slut-3` hade ett prov mindre. Numret står före 388 och 404 i tabellen och före 401 i `SLUTPROV`, så att raden fortfarande slutar på "388, 404 |" och `SLUTPROV` på 401.

416 (rådslaget; egen driftlik bas som 415:s, med 415 installerad först, och sju mutationsprov, cirka 4,5 minuter lokalt på PG16) lades först i `slut-3`, men på #1366 (head 4f87a42b, 2026-12-05) nådde slut-3 gränsen 90 minuter med 416 (utan 416 tog slut-3 85 minuter på #1364), medan slut-4 tog 58 och 42 minuter. På #1366 (head 15b4bfd4, 2026-12-06, långsam löpare: basen 24 minuter) nådde sedan slut-4 gränsen i 416:s slutprov; utan 416 hade den slutat på cirka 89 minuter, medan slut-2 tog 53. 416 står därför i `slut-2`, efter 373 i tabellen (411:s listprov låser "907, 411, 385, 409, 410, 384, 401 |"), och efter 415 i `SLUTPROV`. slut-4 ligger nära gränsen även utan 416.

417 (supporten; egen driftlik bas med 415 och 416 installerade först, och elva mutationsprov, cirka 2,5 minuter lokalt på PG16) lades i `slut-3`, som var kortast på #1366 (head 5077f943, 2026-12-06: slut-3 54 minuter mot slut-2 74, slut-1 85 och slut-4 93). Numret står efter 390 i tabellen, så att raden fortfarande börjar som förut (375:s listprov) och slutar på "392, 405, 395, 403 |", och efter 416 i `SLUTPROV`.

421 (rådslagets oenighet utanför affärsfrågor till projekt-vd; egen driftlik bas med 415, 416 och 417 installerade först, och fyra mutationsprov) lades i `slut-3`, som var kortast på main efter #1367 (bf7ac4b8, 2026-12-07: slut-3 70 minuter mot slut-4 75, slut-1 84 och slut-2 101). Numret står efter 389 i tabellen, så att raden fortfarande börjar som förut (375:s listprov) och slutar på "390, 417, 392, 405, 395, 403 |" (417:s listprov), och efter 417 i `SLUTPROV`.

423 (supportens bugg till verifierad rättning; egen driftlik bas med 415, 416 och 417 installerade först, nio mutationsprov, några minuter lokalt på PG16 när basen finns) lades i `slut-3` efter 376, eftersom raden låses i början (375:s listprov) och i slutet ("390, 417, 392, 405, 395, 403 |"), och efter 417 i `SLUTPROV`.

409 (egen driftlik bas som 405:s, cirka 4 minuter lokalt på PG16) lades i `slut-2`, som var kortast på de senast redovisade körningarna (43 minuter mot 68–75 för de andra). Numret står före 384 och 401 i tabellen och före 401 i `SLUTPROV`, så att raden fortfarande slutar på "384, 401 |" och `SLUTPROV` på 401.

407 (egen driftlik bas med driftens cron-jobb, några minuter lokalt på PG16) ligger också i `slut-1`. Numret står före 377, så att 408:s listprov (`377, 408, 399, 400 |`) håller.

390 körs också i `slut-3`. På #1214 nådde den tidigare `slut-1` 75 minuter mitt i 385-provet. På #1211 gick `slut-3` med både 385 och 389 klart på 41 minuter. 390:s tvåprojekt- och återställningsfall tog cirka en sekund mellan första och sista provobservationen i #1214. [#1214](https://github.com/Carneteg/Project-Zeus/actions/runs/46618824781) · [#1211](https://github.com/Carneteg/Project-Zeus/actions/runs/46625575764) 2026-12-01 nådde `slut-1` 75 minuter mitt i 388:s slutprov på #1247 (körning 46707662282: basen klar efter 24 minuter, 377 startade efter 70); 388 flyttades till `slut-4`, som var lättast (38 minuter). Utan 388 hade `slut-1` slutat efter cirka 70 minuter (358 16,5, 367 15, 365 7), så 365 flyttades också, till `slut-2` (51,5 minuter).

Ett nytt slutprov: lägg blocket sist i `selftest.sh` med `if hoppa NNN; then :; elif …` som de andra, och lägg `NNN:del` i `SLUTPROV` i den del som har minst att göra. Provet `tests/test_ci_databas_behovs.py` (klassen Delning) fäller ett slutprov som saknas i `SLUTPROV`, står i två delar eller saknar block, ett provskript efter de parallella blocken utan `hoppa`, och en matris i `kontrakt.yml` som inte är `bas` plus varje slutdel. `selftest.sh` gör samma kontroll när den körs och skriver vilka slutprov delen körde. Utan `SELFTEST_DEL` kör skriptet allt, som förut.

| Händelse | Databaskedjan |
|---|---|
| Natten (schedule på main) | Alltid hela kedjan. Röd natt pausar auto-mergen (`scripts/agarbeslut_verkstall.nattlage`) tills nästa gröna natt eller en grön omkörning. |
| Pull request | Bara när PR:ens ändring (`HEAD^1..HEAD`) rör det kedjan läser, och då bara med etiketten `klar-for-merge` (annars rött, "väntar"), och inte om samma träd redan är grönt. |
| Push till main | Samma regel för vad som rör kedjan, för pushens commit; ingen etikett krävs. Inte om när samma träd var grönt på PR:en. En push med flera commits, en force-push eller en okänd before-sha räknas som att kedjan behövs. |

Regeln, i ordning (listan `DATABAS` i skriptet, med fil:rad för varje beroende):

1. Tom eller oläsbar ändringslista: kör.
2. Kör om en fil matchar: `supabase/**` (utom `supabase/migrations/STATUS.json` och `DRIFT_JA.json`), `tests/db/**`, `*.sql` var som helst, `scripts/isolerat_prov.py`, `scripts/zeus_drift_godkand.py`, `scripts/ci_databas_behovs.py`, `.github/workflows/kontrakt.yml`, `tests/test_m3m4_scheduler_contract.py`, `tests/fixtures/skyddade_sokvagar_237.json`, `tests/test_board_os.py`, `cloud/project_context.py`, `docs/reviews/nightly-isolation-2026-11-15/**`, `docs/reviews/725-textlage-2026-11-13/**`.
3. Räknas inte (kända områden som kedjan inte läser): `.gitignore` i roten (exakt den filen), `docs/**`, `sites-admin/**`, `admin/**`, `projektmall/**`, `cloud/**`, `contracts/**`, `scripts/**`, `tests/**` och Markdown i roten.
4. Allt annat kör: nya eller okända toppnivåmappar, rotfiler som `worker_v1_2.py` (den laddas av `tests/test_board_os.py`), andra workflows.

Provet `tests/test_ci_databas_behovs.py` (klassen Beroenden) läser `tests/db` och de moduler workern laddar och fäller de vanligaste formerna av ett nytt beroende som inte står i listan (`$REPO/…` i skalskript och `from cloud.x import` på modulnivå). Vakten är inte heltäckande: andra skrivsätt, till exempel `ROOT / "…"`, `"$REPO"/…` eller `from cloud import x`, fångas inte. Ett nytt beroende utanför `supabase/` och `tests/db/` ska därför läggas i listan för hand i samma PR, och nattkörningen är det sista skyddet.

Nästa steg, en ögonblicksbild av basen som PR:er återställer, är beskrivet men inte byggt: [CI-BASBILD.md](CI-BASBILD.md).

## Tvinga fram en full körning

- Vänta på natten, eller kör om den senaste nattkörningen i GitHub (Actions, Kontrakt, körningen med händelsen schedule, "Re-run all jobs").
- På en PR: ändra en fil som kedjan läser och sätt etiketten `klar-for-merge`. En omkörning ("Re-run") av en grön PR-körning kör inte om delarna, eftersom trädet redan är grönt; en ny commit gör det. Kontrakt har med flit ingen `workflow_dispatch` (granskningen av 61da4290, B1).
- Lokalt: `sh tests/db/selftest.sh` mot en Postgres 16 med `PGHOST` och övriga `PG*` satta, som i jobbet. Det kör hela kedjan i ett svep; `SELFTEST_DEL=bas` eller `SELFTEST_DEL=slut-2` kör en del som i CI.

## Övriga

- **Zeus riskbaserad kvalitet** (`zeus-quality.yml`, jobbet "Kvalitetsverifiering (681)"): körs på varje PR och push till main, oförändrad. Möjlig senare besparing som kräver ägarens ja: låta en ny push till samma PR avbryta PR:ens pågående körning.
- **Zeus drift-lint (information)** (`zeus-drift-lint.yml`): bara vid push till main som rör `supabase/migrations/**` och varje natt (03:17 UTC), aldrig på PR. Den är inte obligatorisk, så `paths`-filtret lämnar ingen hängande kontroll. Före merge: `python3 scripts/drift_lint.py --bas origin/main`.
- **Molnflödenas concurrency-grupper** (`zeus-cloud-run.yml`, `zeus-build-live.yml`, `zeus-cloud-preflight.yml`): gruppen heter `zeus-cloud-executor-zeus` (och `zeus-cloud-executor-projekt-<uuid>` när databasen skickar indatan `projekt`, vilket den inte får göra förrän arbetarnamnet är unikt per körning) i stället för `zeus-cloud-executor`. Övergång: en körning som startade under det gamla namnet serialiseras inte mot en ny, så mergen bör ske när ingen `zeus-cloud-run` eller `zeus-build-live` pågår.
- **Projektmallarnas RLS** (`tests/db/projektmall_rls.sh`): mallen supabase-apps migrationer mot Postgres 16 i en egen databas med Supabase-stubbar och ett mutationsprov. Körs i varje del av databaskedjan (`selftest.sh`, några sekunder).
