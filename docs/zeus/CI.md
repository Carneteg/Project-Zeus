# CI: vad som körs när

Ägarbeslut: [AGARBESLUT.md](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md), 2026-11-26 ("lägre kostnad för GitHub Actions"), och Z0 (C17): 28/11 ("sänk Actions-förbrukningen, bara .github/workflows") och 29/11 ("vi kör på din rekommendation"). Tidigare lärdom: `docs/LESSONS.md`, 2026-11-16 (Actions-kostnad).

## Kontrakt (`.github/workflows/kontrakt.yml`)

De fyra obligatoriska kontrollerna (`scripts/auto_merge.py` OBLIGATORISKA, `scripts/kvalitet.py` REQUIRED) är jobben `python`, `sites`, `databas` och `vaxel`. Alla fyra körs alltid, på varje pull request, varje push till main och varje natt (02:41 UTC). Ingen obligatorisk kontroll hoppas över på jobbnivå: kvalitetskvittot kräver `success`, inte `skipped`.

Databaskedjan är tre jobb (2026-11-26; i ett jobb tog kedjan 70–112 minuter och avbröts vid 120 utan att något prov föll):

- `databasvag`, "Databaskedjan, snabbspår": steget "Snabbspår, behövs databaskedjan" (`scripts/ci_databas_behovs.py`) avgör om kedjan körs.
- `databasdel`, "Databaskedjan, del bas" och "del slut-1a" till "slut-4c": tretton parallella jobb som vart och ett återställer samma basbild och kör en del av kedjan (`SELFTEST_DEL` i `tests/db/selftest.sh`). Hoppas över när snabbspåret säger nej. Inte obligatoriska var för sig.
- `databas`, "Migrationer och självtester (Postgres 16 med Supabase-stubbar)": det obligatoriska kontrollnamnet. Jobbet samlar utfallet och körs alltid (`if: always()`). Det är grönt i exakt tre fall: alla tretton delar kördes och är gröna; snabbspåret säger att kedjan inte behövs; eller samma träd var redan grönt med alla delar i en tidigare körning (beviset nedan). Allt annat är rött med en läsbar orsak: "väntar på klar-for-merge", "avbruten" (körningen ersattes, inget prov föll) eller "en del är röd eller saknas". Vilket prov som föll står i den röda delens logg.

### Etiketten klar-for-merge och beviset för samma träd (Z0)

Snabbspårets utfall `databas` är ett av fem:

| Utfall | När | Delarna | Jobbet `databas` |
|---|---|---|---|
| `false` | Ändringen rör inget kedjan läser | hoppas över | grönt |
| `redan` | Kedjan behövs, och exakt samma träd (`git rev-parse HEAD^{tree}`) har redan varit grönt med alla delar | hoppas över | grönt, med körningen som bevis |
| `true` | Kedjan behövs: natten, push till main utan bevis, PR där etiketten `klar-for-merge` sätts i just den händelsen (under taket), eller PR där etiketten `kedja-extra` sätts | körs | grönt bara om alla delar är gröna |
| `vantar` | Kedjan behövs på en PR utan bevis, och händelsen är inte att etiketten sattes (också när etiketten sitter kvar från en tidigare head) | hoppas över | **rött**: "Databaskedjan väntar på klar-for-merge" |
| `tak` | Etiketten sätts, men kedjan har redan startat 3 gånger på PR:en, eller antalet gick inte att läsa | hoppas över | **rött**: "Databaskedjan har nått taket" |

**Publikt repo (Tobias 2026-12-09).** Repot är publikt, och GitHubs standardlöpare (ubuntu-latest, ubuntu-22.04, som alla jobb här använder) är då gratis. #1464 (push till main utan kedja, tak 1 per PR) är återkallad: push till main kör kedjan igen när inget bevis finns, nattkedjan körs som förut, och det finns inget tak per PR (`TAK = None` i `scripts/ci_databas_behovs.py`: ingen räkning, inga API-anrop; Tobias: "då behöver vi fixa actions utan tak"). Gäller bara så länge repot är publikt. Görs repot privat igen: sätt `TAK = 3` (en rad), så gäller räkningen, `kedja-extra` och utfallet `tak` som 2026-12-08. Större löpare och self-hosted löpare används inte; de skulle fortfarande kosta.

**Engångsetikett och tak (Tobias 2026-12-08).** 1–8 december körde 378 olika PR-headar hela kedjan, eftersom etiketten satt kvar och varje ny commit (221) eller intagning av main (157) körde den igen; 199 av dem avbröts av nästa push. Nu gäller etiketten bara i händelsen `labeled`. Kedjan kördes högst **3 gånger per PR** (till 2026-12-09; nu inget tak, se ovan): räkningen (`kedjor_pa_pr`) läser PR:ens körningar av Kontrakt och räknar dem där någon del startade, också avbrutna. Etiketten efter taket ger `tak`. Etiketten `kedja-extra` ger en körning till utan att räkna taket och sätts bara av Tobias (en regel, inte ett tekniskt skydd: alla parter använder samma konto). Verkställaren (`agarbeslut_verkstall.etikett_igen`, också i `auto_merge`) sätter `klar-for-merge` igen med appens nyckel när main har tagits in i en ja-PR och kedjan väntar på etiketten; den rör aldrig en PR som är röd av ett prov eller taket, och aldrig `kedja-extra`. Största antal körningar per PR med taket: 3, plus en per `kedja-extra` från Tobias.

Invarianten: jobbet `databas` blir aldrig grönt för en ändring som kräver kedjan om inte kedjan har körts grön på exakt det trädet. En PR med databasändring är alltså röd tills etiketten sätts och kedjan har gått igenom; det är avsiktligt (en falsk grön är värre än en röd). Arbetsgången blir: granskning klar, sätt `klar-for-merge`, kedjan körs en gång (händelsen `labeled` startar den utan ny push), grönt, merge. En ny push efter etiketten kör inte kedjan: ta bort och sätt etiketten igen när PR:en är klar (räknas mot taket).

Beviset läses ur GitHub, aldrig antas (`scripts/ci_databas_behovs.bevis`): jobbet `databas` skriver notisen "Databaskedjan grön" med trädet och körningens id, men bara när alla delar kördes och är gröna. En senare körning på samma commit (PR-headen; på main PR:en som mergades in som exakt den commiten, `/commits/{sha}/pulls`) läser check runs med det obligatoriska namnet (`filter=all`), notisen (annotationerna), jobbet, körningen (`kontrakt.yml`, `pull_request`, samma head och repo) och körningens försök, där alla tretton delar ska finnas en gång och vara gröna. Varje avvikelse eller fel ger inget bevis, och då körs kedjan (main) eller väntar på etiketten (PR). Natten frågar aldrig efter bevis och kör alltid hela kedjan. En squash-merge på main ger samma träd som PR:ens mergecommit när main inte har flyttat sig (kontrollerat för #1163: båda `3519b7fb`); har main flyttat sig är trädet ett annat och kedjan körs.

Snabbspårets jobb har därför läsrätt till Actions, check runs och pull requests (`actions: read`, `checks: read`, `pull-requests: read`; den sista från 2026-12-08, utan den gav `/commits/{sha}/pulls` aldrig PR:en, och alla 69 push-körningar med kedjan 1–8 dec körde om den trots att 64 redan var gröna på PR:en) och jobbets token i steget som kör skriptet; inget annat jobb har mer än `contents: read`.

En etikett som inte är `klar-for-merge` startar också en körning (GitHub kan inte filtrera på etikettens namn). Den avbryter inte en pågående körning utan köar bakom den (`concurrency`), och hittar då beviset om den pågående blev grön. En ny push och etiketten `klar-for-merge` avbryter som förut. När en push avbryter en körning blir den gamla headens `databas` rött med orsaken "avbruten", inte som ett fallet prov; grått (cancelled) eller överhoppat går inte utan att försvaga invarianten, eftersom auto-mergen (`merge_vakt.GRON`) och branch protection räknar `skipped` som grönt.

### Delarna

**Basbilden (2026-12-08).** Jobbet `databasgrund` bygger basen en gång från tom databas och sparar den som artefakt; varje del återställer den och kräver att avtrycket är lika med den byggda (`tests/db/selftest.sh`, `basbild_avtryck`). Delen `alla` (lokalt) bygger alltid själv. Se [CI-BASBILD.md](CI-BASBILD.md).

| Del | Innehåll | Tid (snabb till långsam löpare) |
|---|---|---|
| `bas` | Alla migrationer med proven i nummerloopen, alla `zeus_selftest_*`, de parallella blocken (271–318, 319, 320, 315–322, 328) och de tre samtidighetsproven (099, 146, 5000 kr) | 24–43 min |
| `slut-1` | Basen, sedan slutproven 357, 361, 363, 367, 407, 377, 408, 399, 400 | 27–45 min |
| `slut-2` | Basen, sedan 339, 341, 412, 352, 420, 356, 434, 373, 416, 907, 411, 385, 409, 410, 384, 401 | 27–45 min |
| `slut-3` | Basen, sedan 343, 344, 348, 350, 353, 375, 376, 423, 424, 427, 439, 358, 389, 421, 390, 417, 392, 405, 395, 403 | 27–45 min |
| `slut-4` | Basen, sedan 332, 336, 337, 340, 440, 342, 347, 428, 426, 430, 349, 354, 425, 355, 364, 419, 365, 366, 418, 386, 415, 388, 404 | 27–45 min |

**Tolv slutdelar (2026-12-30).** Varje rad `slut-N` ovan körs i CI som tre jobb, `slut-Na`, `slut-Nb` och `slut-Nc`. `SLUTPROV` säger vilken del provet hör till och `UNDERDEL` vilken bokstav; proven och deras innehåll är oförändrade. Ett nytt slutprov läggs i båda listorna. Saknas det i `UNDERDEL`, eller står det två gånger, stoppar varje del före databasen. Fördelningen är räknad på mediantiden per prov i 130 kedjor 2026-12-23 till 2026-12-30 (81 slutprov, 296 minuter i följd):

| | a | b | c |
|---|---|---|---|
| `slut-1` | 25 min (med G0-provet 391) | 25 min | 24 min |
| `slut-2` | 23 min | 24 min | 24 min |
| `slut-3` | 27 min | 27 min | 27 min |
| `slut-4` | 24 min | 24 min | 24 min |

Tiderna gäller proven, utan start och återställning av basbilden. Hela kedjan beräknades ta cirka 57 minuter mot 117 (median). Uppmätt i en körning, 52845182986 (107209bf, 2026-12-30): 55 minuter, varav grunden 21 och längsta delen (`slut-4a`) 34; delarna väntade 5–7 sekunder på löpare, och loggarna visar 81 av 81 slutprov, vart och ett en gång. Tiden när flera kedjor går samtidigt är inte mätt.

Basen (14–24 minuter) är densamma i varje del, så ett slutprov möter samma databas som i en hel körning. Slutproven är blocken efter `parallella_klara` i `selftest.sh`; vart och ett arbetar bara i egna kastbara kopior eller på en egen bas. Tiderna är räknade på körningarna 45810756462, 45791480465 och 45801565237 (slutproven tog tillsammans 52–85 minuter, det längsta är 358 med 9–12). Tidsgränsen per del är 180 minuter från 2026-12-08 (Tobias: "öka till 180 minuter", efter att 25 av 366 delar tagit minst 100 minuter och en nått 120 sedan 2026-12-06); 120 före det (75 till 2026-12-04, då Tobias valde "Höj gränsen till 90" efter att slut-3 och slut-4 nått 75 på långsamma löpare på #1319, trots gröna prov; 90 till 2026-12-06, då Tobias valde "Höj till 120 minuter" efter att slut-2 och slut-4 nått 90 på #1366 med basen på 24 minuter och main låg på 85–90 minuter i varje del). Auto-mergens tur (`TUR_MAX` i `scripts/agarbeslut_verkstall.py`) är gränsen plus 5 minuter, 185. 2026-12-01 nådde slut-1 gränsen mitt i 385:s slutprov (körning 46593404085: bas 27, slut-3 32, slut-4 45, slut-2 50 och slut-1 över 75 minuter), så 385 och 386 flyttades till slut-3 och slut-4. 389 (från #1212) lades i slut-1, som då nådde 63 minuter; den flyttades till slut-3 (36 minuter). 388 lades i slut-1, som var kortast efter flytten (40 minuter på körning för 745f73e6, mot slut-2 63 och slut-4 66). 395 (ett transaktionsbundet prov på någon minut) lades i slut-3, som var kortast (36 minuter). 399 (en egen driftlik bas som 386:s, ett par minuter lokalt; omnumrerad från 396, som #1252 har reserverat) lades i slut-1. 400 (egen driftlik bas, cirka 4 minuter lokalt på PG16) lades i slut-1, som efter flytten av 388 och 365 var kortast. 403 (egen driftlik bas, cirka 4 minuter lokalt på PG16) lades i slut-3, som var kortast. 404 (egen driftlik bas som 401:s med 403, cirka 4 minuter lokalt) lades i slut-4, eftersom slut-3 fick 403. 2026-12-03 nådde slut-1 gränsen igen på #1308 (körning 47188635927, head d3a5aa64: bas 33, slut-2 43, slut-4 45, slut-3 46 och slut-1 över 75 minuter, avbruten mitt i 400:s slutprov; 358:s slutprov tog ensamt cirka 18 minuter), så 358 flyttades till slut-2 och 361 (cirka 3,5 minuter) till slut-4. På nästa head (7ae1cd0c) nådde i stället slut-4 gränsen två gånger (körning 47205980222, med omkörning) på långsamma löpare: basen tog 25 minuter mot 14, 363 12 mot 8 och 364 8 mot 4,5, och slut-4 avbröts i 386 före 404, medan slut-1 slutade på 44 minuter. Därför flyttades 361 och 363 (tillsammans cirka 15 minuter på långsam löpare) till slut-1. 405 (egen driftlik bas som 404:s, cirka 2 minuter lokalt på PG16) lades i slut-4: på nattkörningen 47259906113 (2026-12-04, samma slutprov som nu) tog slut-3 38 minuter, slut-4 51 och slut-1 70, och slut-2 nådde gränsen 75; slut-1 och slut-2 ligger alltså nära taket; slut-3 var kortast men hölls fri enligt uppdraget. I raden står 405 före 388, så att listproven för 388 och 404 (`388, 404 |`) håller. 2026-12-04 nådde slut-2 gränsen på #1319 (körning för cbdf77bb: basen 20 minuter, 358:s slutprov 14,5 minuter, avbruten i 401) liksom på nattkörningen 47259906113, så 358 flyttades till slut-3 (38 minuter på nattkörningen). Raden för slut-2 visar nu också 366 och 907, och raden för slut-3 392 (från #1222), som redan låg där i `SLUTPROV`. På nästa körning (head 2651b87b, långsamma löpare: basen 24 minuter mot 14) nådde i stället slut-3 och slut-4 gränsen, trots att alla prov som hann köras var gröna: slut-1 68, slut-2 43, slut-3 över 75 (avbruten i 385; 358 tog 15,6 minuter) och slut-4 75 (alla prov klara, 405 inräknat, men avbruten vid gränsen). Därför flyttades 385 till slut-2 och 405 (cirka 6 minuter) till slut-3; 344 och 350 står kvar i slut-3, eftersom listprovet för 375 låser början av raden. 358 (cirka 9 minuter på snabb, 16 på långsam löpare) ligger i slut-3: med den i slut-2 blev slut-2 skev (cirka 40 minuters slutprov på snabb löpare mot cirka 27 i de andra) och beräknat över 90 minuter på långsam löpare (fristående granskning av d3bad086, där slut-2 och slut-3 fick snabba löpare: 56 och 44 minuter, slut-1 68 och slut-4 70 på långsamma). Med 358 i slut-3 blir slut-2 cirka 77 och slut-3 cirka 85 minuter på långsam löpare; det ryms under gränsen 90 (#1323), inte under 75.

Tretton delar kostar fler Actions-minuter per full körning än ett jobb, eftersom varje del startar en egen databas och återställer basbilden (basen byggs bara en gång, i `databasgrund`). I gengäld går ingen körning förlorad vid tidsgränsen, och en körning där kedjan inte behövs kostar två korta jobb.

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

430 (rolluppdrag i klassen granska får en behörig modell; egen driftlik bas med 415, 416 och 417 installerade först, sex mutationsprov och ett prov utan 430, cirka 2 minuter lokalt på PG16 när basen finns) lades i `slut-4` efter 426, eftersom slut-4 var näst kortast på #1398 (head b6dded4a, 2026-12-07: slut-1 54, slut-4 74, slut-3 90 och slut-2 99 minuter) och raden för slut-1 är låst i sin helhet av 407:s listprov. Numret står efter 426 i `SLUTPROV`.

439 (egen driftlik bas som 409:s, med 409 installerad, cirka 5 minuter lokalt på PG16 med basbygget) lades i `slut-3` efter 427, där 427:s listprov tillåter nya nummer (`427, (?:\d{3}, )*358`), och efter 423 i `SLUTPROV`.

437 (flödesprov bakom spärren; egen driftlik bas som 439:s men utan 409, med 400:s tre funktioner som i drift, cirka 4 minuter lokalt på PG16 med basbygget) lades i `slut-2`, eftersom `slut-3` saknar marginal, och efter 439 i `SLUTPROV`. Den står inte i tabellraden, eftersom listproven för 420, 434, 416 och 411 låser hela raden för slut-2.

423 (supportens bugg till verifierad rättning; egen driftlik bas med 415, 416 och 417 installerade först, nio mutationsprov, några minuter lokalt på PG16 när basen finns) lades i `slut-3` efter 376, eftersom raden låses i början (375:s listprov) och i slutet ("390, 417, 392, 405, 395, 403 |"), och efter 417 i `SLUTPROV`.
425 (projektledaren agerar; egen driftlik bas som 420:s men med 411, 412 och 407 före 418 som i drift (424 kräver 407), med 420, 415, 419, 416, 421 och 417 installerade som i drift, åtta mutationsprov och samma prov en gång till med 424 installerat först när 424:s SQL finns; cirka 6 minuter lokalt på PG16 med en färdig bas) lades i `slut-4`. `slut-1` var kortast men dess rad är låst av 407:s och 408:s listprov, och i `slut-3` finns ingen plats sedan 423 står efter 376 (raden är låst i början av 375:s, efter 376 av 423:s och från 358 av 421:s listprov). Numret står efter 354 i tabellen, före "355, 364, 419, 365, 366, 418, 386, 415, 388, 404 |" (419:s listprov), och efter 421 i `SLUTPROV`, före "411:2 401:2" (411:s listprov).

424 (byggarens stopp till omplanering; egen driftlik bas med 418 och 419 installerade först, och nio mutationsprov, cirka 6 minuter lokalt på PG16) lades i `slut-3`, som var näst kortast på #1396 (421:s körning 47766213015, 2026-12-07: slut-1 46 minuter, slut-3 57, slut-4 95 och slut-2 98). `slut-1` var kortast, men dess rad är låst i sin helhet av 407:s listprov; `slut-3` ryms gott under gränsen. Numret står efter 423 i tabellen ("375, 376, 423, 424, 358"), så att raden fortfarande börjar som förut (375:s listprov), 423 följer direkt efter 376 och raden slutar på "358, 389, 421, 390, 417, 392, 405, 395, 403 |" (421:s listprov). I `SLUTPROV` står 424 direkt efter 421 och före 423 (421:s, 424:s och 411:s listprov).

427 (omplaneringen efter byggarens stopp för projekt med baslinje; egen driftlik bas med 419 och 424 installerade först, engångsprov i driftens läge och sex mutationsprov, cirka 5 minuter lokalt på PG16 med basbygget) lades i `slut-3` direkt efter 424, som den bygger på. Enligt de senast redovisade tiderna (#1396: slut-1 46, slut-3 57, slut-4 95 och slut-2 98 minuter) är `slut-1` kortast men låst i sin helhet av 407:s listprov, och `slut-3` näst kortast; `slut-4` får dessutom 425 och 426 från deras grenar. 424:s listprov för raden godtar nu prov mellan 424 och 358 (`tests/test_migration_424.py`), så att raden fortfarande börjar som förut (375:s listprov), 423 följer direkt efter 376 och raden slutar på "358, 389, 421, 390, 417, 392, 405, 395, 403 |". I `SLUTPROV` står 427 direkt efter 424 och före 423 (421:s, 424:s och 411:s listprov).

428 (dygnstaket för Opus i skriva delat i byggplanernas och looparnas pott; egen driftlik bas med 363 som 427:s, självtest, återställning och fyra mutationsprov, cirka 5 minuter lokalt på PG16 med basbygget) lades först i `slut-3` direkt efter 427. Där nådde slut-3 gränsen 120 minuter på #1417 (körning 47911369057, head 4741f12d: 428:s slutprov grönt på cirka 6 minuter, avbruten i 423 som sista prov; slut-1 75, slut-2 73, slut-4 61 minuter), så 428 flyttades till `slut-4`, före 349, eftersom listprovet för 425 låser `349, 354, 425, 355 … 404 |`. slut-3 ligger kvar nära gränsen (cirka 114 minuter på samma löpare utan 428); 358, 423, 424 och 427 är låsta i raden av sina listprov. I `SLUTPROV` står 428 efter 423 och före 411 (427:s och 411:s listprov). 427:s listprov för raden godtar nu prov mellan 427 och 358 (`tests/test_migration_427.py`), som 427 gjorde med 424:s.

426 (Zeus godkänner en teknisk omplanering och tekniska utredningar går till projektledaren; egen driftlik bas med 419 och 424 installerade först, och tretton mutationsprov, cirka 5–6 minuter lokalt på PG16 med basbygget) lades i `slut-4`, eftersom `slut-1`:s rad är låst av 407:s listprov och 423, 424 och 425 redan läggs i `slut-3`; `slut-4` (95 minuter på #1396) ryms under jobbets 120 minuter. Numret står efter 354 i tabellen, så att raden fortfarande slutar på "355, 364, 419, 365, 366, 418, 386, 415, 388, 404 |" (419:s listprov), och efter 424 och 423 i `SLUTPROV` (424:s, 411:s och 401:s listprov). Efter 428 (2026-12-08) står 426 i `slut-4` direkt efter 428 och före 349 (425:s listprov låser "349, 354, 425, 355 … 404 |"), och i `SLUTPROV` efter 428 och före 425; slut-4 väntas bli cirka 67–69 minuter (61–63 minuter med vart och ett av proven, och cirka 6 minuter för det andra).

434 (självdiagnos vid stillestånd; egen driftlik bas som 425:s med 424 och 425 installerade som i drift, tjugofem beteendeprov och sjutton mutationsprov, cirka en minut lokalt på PG16 med basbygget) lades i `slut-2`, som var kortast på #1417 (slut-2 73, slut-1 75 minuter; slut-3 ligger nära gränsen och slut-4 har fått 426 och 428). Numret står efter 356 i tabellen, så att 420:s listprov ("339, 341, 412, 352, 420, 356,") och 416:s ("373, 416, 907, ") håller, och i `SLUTPROV` direkt före 425, så att 425:s listprov ("425:4 411:2 401:2") håller.

440 (projektledaren ser om ett tidigare beslut blev utfört; på 434:s driftlika bas med 424 och 425, nio beteendeprov och nio mutationsprov, cirka två minuter lokalt på PG16 med basbygget) lades i `slut-4`, eftersom raderna för `slut-1`, `slut-2` och `slut-3` är låsta av listproven (408, 416, 434, 411, 439 och 424). Numret står efter 340 i tabellen, så att 430:s listprov ("342, 347, 428, 426, 430, 349,") och 425:s håller, och i `SLUTPROV` efter 430, så att 430:s (" 426:4 430:4 ") och 434:s listprov håller.

409 (egen driftlik bas som 405:s, cirka 4 minuter lokalt på PG16) lades i `slut-2`, som var kortast på de senast redovisade körningarna (43 minuter mot 68–75 för de andra). Numret står före 384 och 401 i tabellen och före 401 i `SLUTPROV`, så att raden fortfarande slutar på "384, 401 |" och `SLUTPROV` på 401.

407 (egen driftlik bas med driftens cron-jobb, några minuter lokalt på PG16) ligger också i `slut-1`. Numret står före 377, så att 408:s listprov (`377, 408, 399, 400 |`) håller.

390 körs också i `slut-3`. På #1214 nådde den tidigare `slut-1` 75 minuter mitt i 385-provet. På #1211 gick `slut-3` med både 385 och 389 klart på 41 minuter. 390:s tvåprojekt- och återställningsfall tog cirka en sekund mellan första och sista provobservationen i #1214. [#1214](https://github.com/Carneteg/Project-Zeus/actions/runs/46618824781) · [#1211](https://github.com/Carneteg/Project-Zeus/actions/runs/46625575764) 2026-12-01 nådde `slut-1` 75 minuter mitt i 388:s slutprov på #1247 (körning 46707662282: basen klar efter 24 minuter, 377 startade efter 70); 388 flyttades till `slut-4`, som var lättast (38 minuter). Utan 388 hade `slut-1` slutat efter cirka 70 minuter (358 16,5, 367 15, 365 7), så 365 flyttades också, till `slut-2` (51,5 minuter).

Ett nytt slutprov: lägg blocket sist i `selftest.sh` med `if hoppa NNN; then :; elif …` som de andra, och lägg `NNN:del` i `SLUTPROV` i den del som har minst att göra. Provet `tests/test_ci_databas_behovs.py` (klassen Delning) fäller ett slutprov som saknas i `SLUTPROV`, står i två delar eller saknar block, ett provskript efter de parallella blocken utan `hoppa`, och en matris i `kontrakt.yml` som inte är `bas` plus varje slutdel. `selftest.sh` gör samma kontroll när den körs och skriver vilka slutprov delen körde. Utan `SELFTEST_DEL` kör skriptet allt, som förut.

| Händelse | Databaskedjan |
|---|---|
| Natten (schedule på main) | Alltid hela kedjan. Röd natt pausar auto-mergen (`scripts/agarbeslut_verkstall.nattlage`) tills nästa gröna natt eller en grön omkörning. |
| Pull request | Bara när PR:ens ändring (`HEAD^1..HEAD`) rör det kedjan läser, och då bara i händelsen där etiketten `klar-for-merge` sätts (annars rött, "väntar"), inget tak medan repot är publikt (med `TAK = 3` högst 3 gånger, sedan rött, "taket"; `kedja-extra` från Tobias ger en till), och inte om samma träd redan är grönt. |
| Push till main | Samma regel för vad som rör kedjan, för pushens commit; ingen etikett krävs. Inte om när samma träd var grönt på PR:en. En push med flera commits, en force-push eller en okänd before-sha räknas som att kedjan behövs. |

Regeln, i ordning (listan `DATABAS` i skriptet, med fil:rad för varje beroende):

1. Tom eller oläsbar ändringslista: kör.
2. Kör om en fil matchar: `supabase/**` (utom `supabase/migrations/STATUS.json` och `DRIFT_JA.json`), `tests/db/**`, `*.sql` var som helst, `scripts/isolerat_prov.py`, `scripts/zeus_drift_godkand.py`, `scripts/ci_databas_behovs.py`, `.github/workflows/kontrakt.yml`, `tests/test_m3m4_scheduler_contract.py`, `tests/fixtures/skyddade_sokvagar_237.json`, `tests/test_board_os.py`, `cloud/project_context.py`, `docs/reviews/nightly-isolation-2026-11-15/**`, `docs/reviews/725-textlage-2026-11-13/**`.
3. Räknas inte (kända områden som kedjan inte läser): `.gitignore` i roten (exakt den filen), `docs/**`, `sites-admin/**`, `admin/**`, `projektmall/**`, `cloud/**`, `contracts/**`, `scripts/**`, `tests/**` och Markdown i roten.
4. Allt annat kör: nya eller okända toppnivåmappar, rotfiler som `worker_v1_2.py` (den laddas av `tests/test_board_os.py`), andra workflows.

Provet `tests/test_ci_databas_behovs.py` (klassen Beroenden) läser `tests/db` och de moduler workern laddar och fäller de vanligaste formerna av ett nytt beroende som inte står i listan (`$REPO/…` i skalskript och `from cloud.x import` på modulnivå). Vakten är inte heltäckande: andra skrivsätt, till exempel `ROOT / "…"`, `"$REPO"/…` eller `from cloud import x`, fångas inte. Ett nytt beroende utanför `supabase/` och `tests/db/` ska därför läggas i listan för hand i samma PR, och nattkörningen är det sista skyddet.

Nästa steg, en ögonblicksbild av basen som PR:er återställer, är beskrivet men inte byggt: [CI-BASBILD.md](CI-BASBILD.md).

## Tidsberoende databasprov

I Kontrakt kör `Alla Python-tester` en sökning i SQL- och skalfiler under `tests/db`.
`python3 -m unittest tests.test_tidsprov` listar `TIDSKANDIDAT` med fil och rad för direkta klockläsningar, timuttag, konvertering till klockslag och nattfönster med aktuell tid.
Det är en radvis sökning. Den kan missa anrop via andra funktioner eller över radbrytningar. En träff kan vara avsiktlig och stoppar därför inte CI.

I `slut-4` kör `projektledare_agerar_425.sh` även `tidsprov.py` i de kastbara 425-baserna utan och med 424.
Kontrollen jämför de 16 beteendefallen och självtesterna i 410, 419 och 425, totalt 35 domar per klockslag och bas.
Den låser indata till 419:s nattfönster vid 03.00, 12.00 och 22.30 CET den 15 januari. Originalets predikat körs med den valda tiden när anropet gäller transaktionens tid. Explicita tidpunkter och serverns klocka lämnas i fred. Varje provsvit körs i en egen transaktion som rullas tillbaka.
Lägg till fler jämförbara självtester med förväntat antal i `SVITER`.

Sök efter `TIDSSKILLNAD` i loggen för fil, rad, delprov och utfall per tid. Nya skillnader, genomgående röda prov, fel tidsläge och ofullständiga sviter fäller kontrollen.
Den historiska basen före 461 har en känd skillnad i `supabase/migrations/425_projektledare_agerar.sql`, del 8 (rad 861, villkoret på rad 1246).
Bara röd vid 03.00 och grön vid båda övriga tider rapporteras som känt utfall. Ordinarie installation, självtester, mutationer och rollback har kvar sina krav.

Kör lokalt med `sh tests/db/projektledare_agerar_425.sh zeus_selftest_tid` mot den isolerade testservern.
Vid felsökning av fall 16, kontrollera även ordningen vid lika tidsstämplar. I basen före 456 läser 363 de fem senaste lärdomarna från alla projekt.
Flera tidigare fall hade samma `uppdaterad_at` som fall 16. Med samma data men ändrad fysisk radordning blev målet 7713 tecken utan plandelar vid alla tre tiderna.
Fall 16 tidsätter nu sina båda projekt separat och kontrollerar att fem lärdomar à 300 tecken kommer med.

## Tvinga fram en full körning

- Vänta på natten, eller kör om den senaste nattkörningen i GitHub (Actions, Kontrakt, körningen med händelsen schedule, "Re-run all jobs").
- På en PR: ändra en fil som kedjan läser och sätt etiketten `klar-for-merge` (ta bort och sätt igen om den redan sitter; inget tak medan repot är publikt från Tobias). En omkörning ("Re-run") av en grön PR-körning kör inte om delarna, eftersom trädet redan är grönt; en ny commit gör det. Kontrakt har med flit ingen `workflow_dispatch` (granskningen av 61da4290, B1).
- Lokalt: `sh tests/db/selftest.sh` mot en Postgres 16 med `PGHOST` och övriga `PG*` satta, som i jobbet. Det kör hela kedjan i ett svep; `SELFTEST_DEL=bas` eller `SELFTEST_DEL=slut-2a` kör en del som i CI, och `SELFTEST_DEL=slut-2` kör 2a, 2b och 2c i följd.

## Övriga

- **Zeus riskbaserad kvalitet** (`zeus-quality.yml`, jobbet "Kvalitetsverifiering (681)"): körs på varje PR och push till main, oförändrad. Möjlig senare besparing som kräver ägarens ja: låta en ny push till samma PR avbryta PR:ens pågående körning.
- **Zeus drift-lint (information)** (`zeus-drift-lint.yml`): bara vid push till main som rör `supabase/migrations/**` och varje natt (03:17 UTC), aldrig på PR. Den är inte obligatorisk, så `paths`-filtret lämnar ingen hängande kontroll. Före merge: `python3 scripts/drift_lint.py --bas origin/main`.
- **Molnflödenas concurrency-grupper** (`zeus-cloud-run.yml`, `zeus-build-live.yml`, `zeus-cloud-preflight.yml`): gruppen heter `zeus-cloud-executor-zeus` (och `zeus-cloud-executor-projekt-<uuid>` när databasen skickar indatan `projekt`, vilket den inte får göra förrän arbetarnamnet är unikt per körning) i stället för `zeus-cloud-executor`. Övergång: en körning som startade under det gamla namnet serialiseras inte mot en ny, så mergen bör ske när ingen `zeus-cloud-run` eller `zeus-build-live` pågår.
- **Projektmallarnas RLS** (`tests/db/projektmall_rls.sh`): mallen supabase-apps migrationer mot Postgres 16 i en egen databas med Supabase-stubbar och ett mutationsprov. Körs i varje del av databaskedjan (`selftest.sh`, några sekunder).

### G-D, väntade advisors i Kontrakt

Kör `python3 -m unittest tests.test_advisors_kontrakt -v`. Kontrakt kör samma prov via unittest discover.
Varje väntande fil i `supabase/migrations/vantar/` jämförs med sin SQL. Redan driftsatta nummer
hör till kvittohistoriken. Basen hämtas med driftens `baslinje` ur det sista Advisors-värdet i senaste kvittot.
Vid ändring krävs `Advisors väntas bli X från Y` med rätt bas och resultat. Vid oförändrat antal kan en
senare körning ange samma värde på båda sidor för en planerad bas.

De fyra talen räknar RLS utan policy, ERROR (ny tabell utan RLS), SECURITY DEFINER som authenticated får köra
och läckta lösenord (oförändrat av SQL). Anon-åtkomst och olåst search_path ger egna fel.
472 ger fyra INFO. 466 ger fyra INFO och tre WARN enligt PostgreSQLs funktionsrättigheter.
Provet tar bort prognosen och muterar antal, bas, behörigheter och sökväg.

Kontrollen läser deklarativ SQL och RLS-slingan med FOREACH och format i 466. Godtycklig dynamisk SQL,
ärvda rollmedlemskap och tidigare privilegier på ersatta funktioner kräver fortfarande
katalogkontrollen i driftens torrkörning. Vid en ny DDL-form utökas provet med en fixtur.
