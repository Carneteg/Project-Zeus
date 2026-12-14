# Harness-planen: Zeus mot de sju delarna i "Harness Engineering"

Status: **godkänd, bygget pågår.** Tobias 2026-12-10 kl. 13:26 svensk tid: "Ja, i planens ordning" ([AGARBESLUT](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)). H7 lades till 2026-12-11; Tobias samma dag kl. 05:34 svensk tid: "bra, då kör vi på detta" (förs in i AGARBESLUT i en egen PR, #1511). Byggt: H1:s brytare som migration 443 (skuggläge först; villkoret för att slå på den står i migrationen). Underlag: Tobias TODO 2026-12-09 15:26 och 2026-12-10 ("Gör en planering för hur detta skall implementeras").

Källor: rapporten [Harness Engineering: Anatomy, Architecture, and Evolution of Coding Agents](https://arxiv.org/abs/2609.00006) (Barbaste, Darrigol, Vu, Wiltberger, juli 2026), main `5415f79` och G0 (bara SELECT, 2026-12-10 cirka 12.40 UTC).

## Kort

**Rekommendation:** bygg först två billiga saker som tar bort mest fel per krona: en förkontroll av Växelns vägar (punkt H1) och att byggaren inte får säga "klar" förrän proven är gröna (H2). De kommer före allt nytt i planfasen, men efter det som redan är bestämt från 12/12.

**Största risken:** att planen läses som svaret på att ingen intäkt har kommit. Den är inte det. Intäkten hänger på steg 7 i kedjan (erbjudande och betalning), och det är inte ett harnessfel. Se avsnittet "Det här löser planen inte".

## Vad rapporten säger, kort

Rapporten läser källkoden i elva kodagenter. Huvudtesen är att harnessen (allt runt modellen) avgör om agenten fungerar. De sju delarna och det som är mest relevant för Zeus:

| Del | Rapportens viktigaste iakttagelse |
|---|---|
| Loop | Tydliga stoppvillkor, tak och fastnat-detektering. Hermes nekar "klar" om koden ändrats utan ny verifiering. Gemini CLI stoppar efter fem identiska anrop. |
| Verktyg | Litet standardutbud, resten laddas vid behov. Registrering skilt från vad varje roll får se, med tillgänglighetsprov. |
| Kontext | Stabil början på prompten för cache, läs vid behov, beständiga fakta i filer som går att granska. |
| Säkerhet | Regler i mekanismer, inte i prompttext. "Behandla det prompten påstår som önskemål": kontrollera att spärren finns i koden. |
| Orkestrering | Underagenter bara när uppgiften delar sig rent, med egen kontext och strukturerade svar. Kostar mycket (cirka 15 gånger fler token). |
| Tillägg | SKILL.md och MCP är standard. Leveranskedjan är risken. |
| LLM-integration | Medvetet val av hur hårt man binder sig till en leverantör, och mät vad cachemissar kostar. |

Två iakttagelser är extra viktiga för Zeus: en avancerad loop ger inte bättre resultat (Mini-SWE-Agent med en enkel loop presterar som OpenHands), och det mesta av koden finns till för annat än själva uppgiften. Det talar för få, riktade mekanismer, inte en ombyggnad.

## Gap-analys: Zeus mot de sju delarna

Bevis från G0 de senaste 14 dagarna: 408 agentuppdrag, varav 184 misslyckade (45 %). Av dem var 128 Växelns `HTTP 409 ingen_modell`: cirka 75 saknad rollbehörighet, kvot eller okänd orsak, och 50 "tidigare verkställighet eller debitering måste stämmas av". Toppen var 7–8 december (53 och 26 per dygn), och i dag 0. Cirka 40 nekades av verifieraren. Byggordrar 30 dagar: 45 godkända, 11 stoppade, 1 planerad.

| Del | Zeus i dag (bevis) | Lucka | Redan planerat från 12/12 |
|---|---|---|---|
| Loop | `cloud/projektbygge.py`: tak för varv (40), tid, kronor; mjuk varning; journal krävs före klar; `blockerad` med orsak | **Verktyget `klar` godtas utan att harnessen själv kör proven** (rad 516). Ingen detektering av upprepade identiska anrop i byggloopen (finns bara i `desktop_agent_v1_2.py`). | 435 kör de låsta kravproven efter bygget men före PR och stoppar då ordern; byggaren får aldrig rätta i loopen. 437 provar efter publicering. |
| Verktyg | Fast verktygslista per byggare; Växeln väljer modell per klass och roll | **Inget prov i förväg på att varje aktiv roll och klass har minst en tillåten modell.** Det gav cirka 75 misslyckade uppdrag på 14 dagar, de flesta 7–8 december. 3 561 "hoppad: policy" i Växeln på 7 dagar. | Nej |
| Kontext | Systemkarta, byggjournal per projekt, sammanfattning av tidigare försök (203), AGENTS.md och LESSONS. Cache används (Anthropic cirka 22 miljoner cachelästa token på 30 dagar). | Ingen mätning av vad cachemissar kostar per klass. Liten lucka. | Nej |
| Säkerhet | Databasspärrar, C-lista, DRIFT_JA, skyddsregler i sandlådan, ingen nätåtkomst vid bygge | **Rolltexter påstår saker som ingen mekanism prövar**, till exempel att `klar` betyder "byggd, provad". Ingen genomgång av sådana påståenden. | Goldfish-granskning (#1486) granskar ändringar, inte detta |
| Orkestrering | Roller (pm, EM, utvecklare, QA, granskare), rådslag 416, omplanering, 425/426 projektledaren agerar på stopp | **Ingen spårning krav → del → prov.** Stopp får fritt formulerade utfall; ett krav som släpps syns inte som skuld. Samma orsak kan fälla hundra uppdrag innan någon ser den. | Förslagspanelen (#1483), planprov (idékö 49), rättning av förslagsfasen (#1484) |
| Tillägg | SKILL.md i `.claude/skills/`, referensregistret `third_party/references/registry.json`, MCP | Ingen lucka värd att bygga nu | Goldfish-skill (#1486) |
| LLM-integration | Växeln med flera leverantörer, pris-snapshot, trace-id, kvot | Kostnaden är ojämnt fördelad mellan leverantörer, och kostnaden per godkänt resultat mäts inte som ett tal. | Flytta dyra uppgifter till billigare modeller efter 11/12 |

## Lån från software factory-repona

Bedömt efter [repo-aterbruk](../../.claude/skills/repo-aterbruk/SKILL.md): bara mönster, ingen kod. Registret uppdateras först när ett mönster faktiskt byggs, med låst commit.

| Repo | Licens | Låna | Ta inte |
|---|---|---|---|
| [Agent-Field/SWE-AF](https://github.com/Agent-Field/SWE-AF) | Apache-2.0 | (1) Kravens väg PRD → ärende → verifierare: varje acceptanskriterium följer med och prövas mot koden efteråt. (2) Fasta utfall när ett ärende fastnar: ändra krav, byt angreppssätt, dela, acceptera med skuld, omplanera. (3) Släppta krav sparas som typad skuld med allvar och syns i PR:en. (4) Beroendegraf utan cykler och filkonflikter per nivå innan bygget. | Att granskningen godkänns automatiskt när varven tar slut (krockar med Zeus grindar). 400–500 anrop per bygge. Deras mätvärde bygger på en enda liten uppgift. |
| [superplanehq/superplane](https://github.com/superplanehq/superplane) | Apache-2.0 | En körningspost per steg med indata, utdata, omförsök och kostnad, och att samma kontroller körs varje gång med felet tillbaka till agenten. Zeus har det mesta redan (`agent_tasks`, `zeus_vaxel_log`, trace-id), så bara som mall för H6. | Plattformen själv: den ersätter, den kompletterar inte. |
| [Agyn](https://github.com/agynio/platform) ([artikel](https://www.alphaxiv.org/abs/2605.27575)) | AGPL-3.0 | Inget nu. Hemligheter bara i den container som behöver dem stämmer med Zeus regel. | Kubernetes, OpenZiti, Terraform. Artikeln har inga mekanismer för planering eller verifiering. AGPL gör kodlån olämpligt. |
| macaron-software/software-factory | "Other" (oklar) | Inget. Ingen åtkomst till koden härifrån, senaste push mars 2026, licensen oklar. | Allt tills licens och innehåll går att läsa. Status: bevaka. |

## Den prioriterade planen

Ordningen förutsätter det som redan är bestämt: (1) rättningen av förslagsfasen (#1484), (2) 436, 435 och 437 på en i taget för Elpriskollen Pro, (3) förslagspanelen och goldfish-granskningen, (4) planprovet (idékö 49). Punkterna nedan upprepar inte dem. De läggs in där de inte krockar med "en spärr i taget". Kostnad är byggtid för Claude eller Codex plus driftkostnad; båda är uppskattningar med säkerhet angiven.

| # | Vad | Del | Nytta | Kostnad | Risk | När |
|---|---|---|---|---|---|---|
| **H1** | **Förkontroll av Växelns vägar.** Ett självtest (bara SELECT) som för varje aktiv roll och klass visar att minst en modell är tillåten, har pris och inte står i kvot-spärr. Rött ger ett ärende, inte hundra misslyckade uppdrag. Kompletteras med en brytare: samma felorsak två gånger i rad för samma uppdragstyp (inte bara Växelns 409, även verifierarens nej) pausar den uppdragstypens nya försök och lägger ett ärende. Verifierarens nej ska också räknas som ett underkännande för modellen i Växeln; i dag valdes samma modell igen trots upprepade nej (#1495). | Verktyg, LLM | Hög. Förkontrollen fångar cirka 75 av 184 misslyckade uppdrag (40 %). Brytaren begränsar alla 128 med 409, även de 50 som gällde avstämning, till ett ärende per orsak. | Låg: ett självtest och en liten migration för brytaren, cirka en dag. | Låg. Brytaren får inte stoppa andra projekt (isoleringen): den gäller per uppdragstyp och projekt. | Först, 12/12. Ingen ny grind för produkterna, bara ett prov av Zeus egen väg. |
| **H2** | **Klar först när proven är gröna.** När byggaren anropar `klar` kör harnessen själv `npm test` och, när 435 är på, samma låsta kravprov som i dag körs först efter bygget. Rött nekar `klar` och byggaren får utdata och kan rätta, högst tre gånger, sedan stopp med orsak. I dag stoppas ordern direkt utan chans att rätta. Byggaren får fortfarande aldrig ändra `tests/krav/`. | Loop | Hög. Fångar fel innan ordern stoppas eller når CI och verifierare (cirka 40 nekade av verifieraren på 14 dagar). Sparar CI-minuter. | Låg: en ändring i `cloud/projektbygge.py` med prov, ingen migration, cirka en dag. | Medel: långsamma prov äter tidstaket. Utan 435 provar H2 bara byggarens egna prov, som kan vara tomma, därför byggs H2 när 435 är på. | Efter att 435 är på (då provar H2 rätt prov). |
| **H3** | **Kravspårning i planprovet.** Varje krav i förslaget (högst 5) ska peka på minst en del, ett kravprov-id och slutprovet. Planprovet nekar en plan där ett krav saknar väg, och kontrollerar beroenden (ingen cykel) och att två delar på samma nivå inte skriver samma fil. Lån från SWE-AF. | Orkestrering | Hög mot planfel och krav som inte går att pröva. | Medel: ingår i planprovets bygge (idékö 49), plus en vy. Cirka 1–2 dagar extra. | Låg om den byggs i planprovet, hög om den blir en egen grind. | Del av idékö 49, inte en egen spärr. |
| **H4** | **Fasta utfall och skuld vid stopp.** När en order stoppas väljer projektledaren (425/426) ett av fem utfall: ändra krav, byt angreppssätt, dela, acceptera med skuld eller omplanera. "Ändra krav" och "acceptera med skuld" sparar kravet som skuld med allvar, och skulden syns i leveranskvittot och nästa förslag. | Orkestrering | Medel–hög. Krav försvinner inte tyst, och Tobias ser vad som släppts. | Medel: migration (tabell och utfallstyp), ändring i 425:s prompt och kvittot. 2–3 dagar. | Medel: ny styrning. Måste vara samma väg som 425, inte en parallell. | Efter 437 och panelen. |
| **H5** | **Genomgång av påståenden i rolltexterna.** Läs varje rolltext och styrtext (`zeus_provkrav_styrtext_400`, byggarens verktygsbeskrivningar, rollpromptarna) och lista varje påstående om en spärr. För var och en: finns mekanismen? Saknade blir ärenden eller tas bort ur texten. | Säkerhet | Medel. Tar bort falsk trygghet, till exempel "klar = provad". | Låg: en läsgenomgång, cirka en halv dag, ingen kod. | Låg. | Kan göras direkt efter 11/12, parallellt (ingen kod). |
| **H6** | **Kostnad per godkänt resultat som ett tal.** En vy: kronor i Växeln per godkänd order och per projekt, uppdelat på planering, bygge och granskning, och cachemissarnas andel. Underlag för att flytta dyra uppgifter till billigare modeller. | LLM, kontext | Medel. Gör projektinstruktionens mål ("lägsta kostnad per godkänt resultat") mätbart. | Låg: en vy, en halv dag. | Låg. | Parallellt efter 11/12. |
| **H7** | **Torrkörning före påslag.** En ny uppdragstyp (nytt uppdragshuvud, ny roll eller ny `*.aktiv`-flagga) får inte slås på förrän den har klarat två prov. (a) Utan modell, i CI: för varje uppdragshuvud som migrationerna skapar byggs prompten som molnadaptern gör, och provet kontrollerar att rätt avgränsning och rätt leveranssätt kommer med. (b) Med modell, en gång före påslag: ett riktigt anrop mot en billig modell, och mot den modell Växeln skulle välja i drift om den skiljer sig, genom samma verifierare och samma svarsläsare som i drift, ska ge minst ett godkänt svar. Flaggan kan bara slås på när ett godkänt provkvitto finns för uppdragstypens nuvarande promptversion. Rolluppdragen har i dag ingen promptversion, så H7 inför den först. | Loop, säkerhet | Hög. Produktförslagsfasen föll 12 av 12 gånger av två olika orsaker (#1484: fel avgränsning; #1495: modellen letade efter ett verktyg som inte finns). Den första hade CI-provet (a) fångat utan modell. Den andra hade troligen synts i provanropet (b), men bara säkert om provet körs med samma modell som Växeln väljer i drift. Förslagspanelen och kravprovets skribent är nästa nya uppdragstyper. | Låg–medel: (a) ett CI-prov, cirka en halv dag; (b) en provkörning och en spärr på flaggan, 1–2 dagar. Driftkostnad: ett billigt anrop per ny uppdragstyp. | Låg. Provet ska använda samma kod som driften, annars provar det fel sak. | Tillsammans med H1, 12/12. Tills spärren finns görs (b) för hand före varje påslag, till exempel förslagspanelen. |

**Uteslutet med skäl:** egen kontextkompaktering (byggena är korta, 40 varv), fler underagenter (dyrt, och Zeus roller är redan separata uppdrag), embedding-sökning (ingen av de elva använder det), ny plattform eller ramverk (ingen av de elva importerar ett).

## Det här löser planen inte

Intäkten avgörs av steg 7 i [kedjan](KEDJELAGE.md) (erbjudande och betalning). Ingen av rapportens delar eller repona hanterar det. Bättre harness gör produkterna bättre och billigare, men inte sålda.

**Beslutat:** Tobias sade ja 2026-12-10 kl. 21:03 svensk tid ([AGARBESLUT](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)). Elpriskollen Pro (testfallet efter 11/12) får "erbjudande med betallänk publicerat" som ett av sina högst 5 krav, så att kravprov och flödesprov också prövar köpet. Pengar, Stripe-konto, pris och första externa kommunikation är fortfarande Tobias beslut enligt AGENTS.md.

## Hur vi ser att det fungerar

Läses med SELECT i G0 en gång i veckan efter att en punkt slagits på. Baslinje 2026-12-10, 14 dagar:

| Mått | Baslinje | Mål efter H1–H4 |
|---|---|---|
| Andel misslyckade agentuppdrag | 45 % (184 av 408) | under 20 % |
| Misslyckade uppdrag med Växelns 409 | 128 (75 vägfel, 50 avstämning) | vägfel under 10; högst 3 uppdrag per orsak innan ärende |
| Verifierarens nej | cirka 40 | halverat |
| Stoppade byggordrar som är planfel (30 dagar) | 4 verkliga stopp (utom rökprovet): 2 planfel enligt byggaren (424: exakt SHA, platshållare) och 2 ersatta planer | 0 planfel |
| Krav utan prov i godkända planer | mäts inte | 0 |
| Ny uppdragstyp som faller på sina första försök i drift | förslagsfasen: 12 av 12 | 0 (H7) |
| Kronor per godkänd order i Växeln | mäts inte | baslinje sätts med H6 |

## Nästa steg

1. Tobias har sagt ja (2026-12-10). Inget byggs före 12/12.
2. H1, H7 och H5 först, parallellt med rättningen av förslagsfasen. H7 är tillagd 2026-12-11 efter Tobias fråga om hur misstaget i förslagsfasen undviks, och han sade ja samma dag. H2 när 435 är på. H3 i planprovets bygge. H4 och H6 därefter.
3. Varje punkt får egen gren, reservation, PR, fristående granskning och DRIFT_JA enligt [DRIFT.md](DRIFT.md).
