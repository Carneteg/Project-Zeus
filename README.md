# Project Zeus

> **Korta baslinjer, kandidat 332 (17 november):** fem konkreta svar om byggt, nästa leverans, kund, intäkter och kompletteringar. Oklarheter stoppar beroende steg; oberoende isolerat arbete kan planeras inom befintligt mandat/budget. Byggd och lokalt provad, ej i drift. [Prov och återstående införande](docs/reviews/KORT-STARTUNDERLAG-332-2026-11-17.md).

> **Betaladapter 324 (byggd som 311), kandidat 16 november:** Växeln binder request och försöksnummer till en atomisk reservation/logg-INSERT. Dubbletter och obekräftad avräkning stoppar före nya anrop; V5 får egna försöksnycklar och obetalda skips. Omnumrerad till 324 av Claude (main har 322). Nativeprovet på en Supabase-gren är gjort (RPC-svar, 409 vid replay, 500 vid avvikande avräkning, roller, återställning och ominstallation). Kräver migration 324 före nya Växeln; inget är infört i drift. [Risk, prov och införande](docs/reviews/VAXEL-BETALADAPTER-311-2026-11-14.md).

> **SQL 284 i drift, 11 november:** merge- och installationslarm loggas utan automatiska utredningar. Torrkörning och efterprov 6/6; 26 väntande utredningar avbrutna, 82 ärenden stängda med historiken kvar. Molnet är fortsatt pausat och budgeten 5 000 kr. [Verifierat driftkvitto](docs/reviews/MIGRATION-284-DRIFT-2026-11-11.md).

> **Budgetfixtur 285 för SQL271, byggd kandidat 11 november:** alla 26 testfall
> bevaras och modellbudgeten prövas exakt på taket och ett öre över.
> SQL271:s godkända bytes ändras inte. Nativeprov är grönt: fem populationer 26/26 och 285+271 168/168.
> Claude Codes motpartsgranskning och slut-CI återstår före merge/drift.
> [Prov, risk och blockerare](docs/reviews/BUDGETFIXTUR-285-2026-11-11.md).

> **Startväg för kvittona, 287 (ej i drift):** en byggväg som bara saknar ett färskt kvitto och inte har någon trafik får ett kontrollprov, så att den kan väljas igen. Det gäller både när Zeus bygger ett projekt och när den bygger sig själv. Ägarbeslut 11 november, steg K3 i [åtgärdsplanen](docs/granskning/ZEUS_ATGARDSPLAN.md). Kräver att molnet är på. [Prov, risk och införande](docs/reviews/STARTVAG-KVITTON-287-2026-11-11.md).

> **Självtestisolering #673 återupptagen 11 november:** äldre kandidat jämförs med nuvarande 279/280 och produktionsdefinitioner. Alla kontrollfall bevaras; ingen installation påstås.

> **Projektimportens nattprov, 282 mergad / DRIFT_JA bekräftat:** den positiva
> 500-kronorsfixturen anpassas till provpopulationens befintliga budgetsumma.
> Produktionens tak/grind, de 22 testnamnen och 265-wrappern bevaras.
> [Prov, risk och införande](docs/reviews/PROJEKTIMPORT-282-2026-11-10.md).
> #703 är mergad som 73e2f66. SQL-koden är inte installerad; Tobias har bekräftat separat DRIFT_JA 11 november. Ordinarie driftprov återstår.
> Produktion och nästa verkliga natt är ännu inte verifierade.
>
> **Audit, 283 i drift / veckopunkt 4:** externa rapporter får en separat
> kontrollidentitet i vyn. Historiska poster och deras källa bevaras, medan
> fem inbyggda kontroller förblir exakt fem. [Risk och prov](docs/reviews/AUDIT-283-2026-11-10.md).

> **Dokumentprioritet, kandidat 2026-11-10:** djup repoinsamling läser textdokument i
> `docs/` före övrig kod inom samma tecken-/filgränser. Dokument som inte ryms
> fullständigt ger ett synligt läshinder. Det rättar ett verifierat fall där
> Polymorphics kod fyllde gränsen innan ägarens utvecklingsunderlag lästes.
> En sparad repokopia är fortfarande inte ett bevis på modelläsning.

> **Baslinjer och ägarunderlag, kandidat 2026-11-09:** rapportanrop väljer uttryckligen
> `finish_task` och ber om högst 12 000 tecken med bibehållet schema. Ägarfiler läses
> i överlappande delar i stället för att kapas efter 12 000 tecken. För stora
> ägarunderlag blir ett uttryckligt läshinder. [Prov och införande](docs/reviews/BASLINJE-AGARUNDERLAG-2026-11-09.md).

> **Aktuella roller (kanon 2026-12-01):** ChatGPT samordnar strategiskt. Codex leder teknisk planering och fördelning.
> Claude ansvarar för arkitektur, databas, felsökning och driftsättning. Båda bygger. Zeus och projektledarna driver
> affärsprojekten. Gällande ordning står i [`AGENTS.md`](AGENTS.md) och
> [`docs/zeus/ROLLER.md`](docs/zeus/ROLLER.md). Resten av det här stycket är historik:
> Codex samordnar och bygger permanent enligt Tobias beslut 2026-11-07 16:38.
> Andra modeller får avgränsade uppdrag med verifierad mottagning och en skrivägare per fil.
> Claude gör läsgranskningar när de beställs; inga äldre rolltexter startar stående pass.
> [Riskbaserad kvalitet](docs/zeus/KVALITET.md) enligt #681 gäller: AI-granskning är frivillig,
> intern verifiering märks som intern och befintliga säkerhets-, budget- och ägargrindar består.

> **Routingrättning 277 i drift:** Befintlig mergevakt och Cockpit verifierar ett äkta headbundet ja före faktisk GitHub-mergetid. Installerad 20261111000709, torrkörning och efterprov 16/16 vardera, oförändrade advisors. [Driftkvitto](docs/reviews/MIGRATION-277-DRIFT-2026-11-11.md). #652:s historiska nej och öppna incident består.
## Objektivt modellval och rättvis kö — 278–281 installerade, liveacceptans återstår

Ägarens P1-uppdrag 2026-11-09 genomförs i befintlig Växel, byggkö och Cockpit. Kandidaten jämför verifierad rollförmåga, godkänd kvalitet, förväntad kostnad och belastning samt sparar urvalsskäl. Migrationerna 278–281 är nu verifierade i drift. 279/280 passerade 82/82 efterprov vardera och 281 14/14, med oförändrade advisors; molnet är fortsatt pausat. [Driftkvitto 281](docs/reviews/MIGRATION-281-DRIFT-2026-11-10.md). Tidigare gemensamma självtestbatcher stoppade före apply och ersattes av de verifierade, rollbackbundna proven. [Avgränsad rättning och provbevis](docs/reviews/279-PERFORMANCE-2026-11-10.md). Slutbeviset med tre samtidiga uppdrag på två leverantörer återstår. [Ändringar, testbevis och införandegrindar](docs/reviews/MODELLFORDELNING-PARALLELLITET-2026-11-09.md).

## GitHub-länkintag och selektivt återbruk — under utveckling

`cloud/repo_aterbruk.py` förbereder skrivskyddad läsning vid låst commit,
beslutsutfall och ett isolerat importförslag utan skrivning eller körning.
Det är ännu inte kopplat till Beställ, databasen eller appen Zeus byggare i drift.
[Tolv förberedda bedömningar](docs/scouting/GITHUB-LANKINTAG-2026-11-08.md)
finns i det befintliga referensregistret; inga kandidater är importerade eller
ägarbesvarade. [Leveranskontraktet](docs/specs/GITHUB-LANKINTAG.md) skiljer lokala
prov från återstående driftkrav. Scoutens #559 och självbyggets vakt återanvänds;
ingen rättighet, nyckel, migration eller produktionsinställning ändras här.

> **Utredningsunderlag, mergat för molnkörning 2026-11-09:** Rättningen under #688 binder
> mergeutredningens kod och diff till incidentens exakta PR och merge-SHA. En färdig rapport
> betyder inte verifierad leverans. Saknat underlag ger VÄNTA utan ett blint modellförsök.
> Se [driftkvittot](docs/reviews/MIGRATION-273-276-DRIFT-2026-11-09.md). #692 är mergad; DB273–276 och Växeln23 är installerade;
> #652:s revisionsavvikelse är öppen. Ägaren har nu beställt merge/drift av kontrollerade leveranser.

> **Textutredning 261, begränsad rapportväg:** incidentutredaren lämnar rapporten i
> `finish_task.summary` och begränsas till anteckning, befintlig webbläsning och redan behörighetsbundna
> repoläsningar. Filskrivning, shell och kontrollplansändringar nekas före godkännandehanteringen,
> även om inget merge-underlag finns. Vanliga uppdrags filgodkännanden är oförändrade.
> Befintliga beslutskort stängs inte av rättningen. Molnarbetaren hämtar main vid nästa ordinarie start; liveutfallet för en verklig utredning är ännu inte omprovat.

> **Leverantörsfel, installerad rättning 2026-11-09:** Växeln bevarar saldofel (402), nyckelfel
> (401/403) och anropsgräns (429) i ett strukturerat felkuvert. Workern avslutar ett modelllåst
> utredningsförsök vid dessa säkra avvisningar; befintligt databassvep väljer nästa modell inom samma
> försöksgräns. Vanliga 429-fel behåller ordinarie väntande återförsök. Merge och publicering av Växeln är genomförda;
> nytt betalt liveprov är inte utfört. Inga krediter fylls på och inga nycklar ändras.

> **Överordnad styrregel: [AUTONOMI.md](docs/zeus/AUTONOMI.md), gäller från 2026-11-05.** Zeus beslutar själv om interna saker inom taken (BK-A). Tobias ja krävs första gången per projekt och kategori när något involverar andra människor (BK-B). Nycklar, konton, destruktiv SQL, pengar ut från Tobias konto, nödstopp och höjning av projektens totaltak kräver alltid en människa (BK-C). Zeus egen cell ligger under totaltaket tills Tobias beslutar annat. Inga småtak för något projekt (Tobias 2026-11-06, migration 252, i drift sedan 2026-11-07): totaltaket, 5 000 kr i månaden (ägarbeslut 2026-11-08), är det enda penningtaket.
>
> **Styrande uppdrag: [Zeus v2.0](https://github.com/Carneteg/Zeus-private/blob/main/docs/ZEUS-UPPDRAG.md), gäller från 2026-10-16.** Vid motstridiga äldre beskrivningar gäller uppdragets senaste version, och AUTONOMI.md före båda.

Zeus tar en idé hela vägen till produkt, marknadsföring och försäljning. Systemet hittar och utreder idéer och startar interna projekt och byggen själv efter analysen. Tobias ja krävs första gången ett projekt involverar andra människor.

## Kontrollkvitto för DB-återläsning

Migration 267 och den smala maskinläsningen är i drift. Ett faktiskt GitHub-OIDC-
kvitto är verifierat mot databasens taskstatus, modellförsök, körningar och bokföring.
Ägarspärrarna är oförändrade. [Produktionskvittot](docs/reviews/DB-LASKVITTO-DRIFT-2026-11-08.md)
redovisar tester, kodparitet och den inloggade ägarvyns verifieringsbegränsning.
Lösning och behörighetsgräns finns i [DRIFT-LASKVITTO](docs/specs/DRIFT-LASKVITTO.md).

## Koordinatorns puls — införande godkänt 2026-11-11

Pulsen beskriver endast lästa kontrollutfall, med okända och överhoppade
kontroller skilda från lyckade tester. Den utfärdar inget mergebeslut eller
ACK. Befintligt timschema återanvänds; faktiskt driftutfall kvitteras i #143.

## Läget just nu

*Städning 2026-12-12: punkterna nedan är från början av november. Projektens läge i kedjan står i [`docs/zeus/KEDJELAGE.md`](docs/zeus/KEDJELAGE.md) (avläst i drift), och vilka migrationer som körs i drift står i [`supabase/migrations/STATUS.json`](supabase/migrations/STATUS.json). En PR som ändrar vad som körs uppdaterar fortfarande det här avsnittet (Tobias 2026-10-30, docs/PLAN.md i Carneteg/Zeus-private).*

**Cockpitens status (i drift, #648):** väntande ägarbeslut och stoppade uppdrag skiljs från tom
uppdragskö. Agenthändelser visas med begripliga namn; osäker kostnad beskrivs utan att antyda återbetalning.
Mergad som 639ea76 efter grön slut-CI; serverad HTML är verifierat byteexakt mot main.
Leverantörskartan säger nu "Inga anrop visas" för tomt historikunderlag och "Inget aktivt jobb" vid känd
tomgång. Det är inte ett test av API-tillgång; okänd månadskostnad beskrivs som okänd. Aktivitetsregler,
layout och rörelse behålls, och inga uppdrag eller leverantörer startas av visningen.

> **Den aktuella planen och vad som väntar på vem står i [docs/zeus/LAGE.md](docs/zeus/LAGE.md).** Läs den före varje nytt uppdrag (Tobias 2026-11-07).

**Uppdaterad 2026-11-07.** Sektionen beskriver vad som körs och finns, och uppdateras i samma PR som ändringen; den får aldrig beskriva något som inte längre finns. Planen, alltså vad som väntar på vem och nästa steg, står i [docs/zeus/LAGE.md](docs/zeus/LAGE.md).

- **Incidentutredarens modellval 266:** i drift 2026-11-08 06:04 svensk tid. Slutgrenprov 8/8 och fyra mutationer; produktionstorrkörning och efterprov 266 8/8 + 261 16/16, advisors oförändrade. Ingen historisk incident återstartad. Se [driftkvittot](docs/reviews/MIGRATION-266-DRIFT-2026-11-08.md).
- **I drift:** Supabase-kontrollplanet, molnexekveringen och Kommandobryggan på Vercel. PC:n behövs inte för molnkörningar. Migration 212 för säkra parallellbyggen är installerad och verifierad enligt STATUS.json. Inget projekt är live och ingen intäkt är verifierad.
- **Driftmätning 218:** installerad 2026-11-04, självtest 7/7. Det nya måttet för körning på begäran börjar 2026-11-05; tidigare dygn behåller pulsmåttet. Manuellt hälsoprov och schemaproven 4 november kl. 09:30 och 09:40 svensk tid var utan hinder. Första avslutade dygnet är ännu inte verifierat. Se [driftkvittot](docs/reviews/MIGRATION-218-DRIFT-2026-11-04.md).
- **Prognos och export 219:** installerad 2026-11-05, självtest 3/3, advisors oförändrade. Se [driftkvittot](docs/reviews/MIGRATION-219-DRIFT-2026-11-05.md).
- **Självtester mot platstaket 220:** installerad 2026-11-05; aterstallning 4/4 och leveranssteg 8/8 i drift, advisors oförändrade. Se [driftkvittot](docs/reviews/MIGRATION-220-DRIFT-2026-11-05.md).
- **Byggagenternas aktivitet 221:** installerad 2026-11-05, självtest 5/5, advisors oförändrade. Codex, Claude Code, Kimi och Zeus byggare rapporteras var tionde minut. Se [driftkvittot](docs/reviews/MIGRATION-221-DRIFT-2026-11-05.md).
- **Klassen las-stor 223:** installerad 2026-11-05, självtest 6/6, advisors oförändrade. Stora läsuppdrag (minst 100 000 tokens) går bara till Vertex AI i EU när växeln har driftsatts om. Se [driftkvittot](docs/reviews/MIGRATION-223-DRIFT-2026-11-05.md).
- **Flöde utan stopp 224:** installerad 2026-11-05, självtest 23/23 (och tidsestimatet 3/3), advisors oförändrade. Tiden ingår i planens ja upp till 30 min, en stoppad order håller inte sina sökvägar och den genererade sidan krockar aldrig. Se [driftkvittot](docs/reviews/MIGRATION-224-DRIFT-2026-11-05.md).
- **Signaltyper i idékortet 126:** installerad 2026-11-05, självtest 4/4, advisors oförändrade. Idévyn visar belägg per teknik, kundproblem och betalningsvilja. Se [driftkvittot](docs/reviews/MIGRATION-126-DRIFT-2026-11-05.md).
- **Tak per idé 128:** installerad 2026-11-05, självtest 5/5. Analysen av en idé stoppas i växeln när ronden kostat taket (standard 25 kr), och ägaren kan sätta ett eget tak på idékortet. Advisors +3 avsiktliga rader (13/0/135/1). Se [driftkvittot](docs/reviews/MIGRATION-128-DRIFT-2026-11-05.md).
- **Automatiska idéronder 132:** installerad 2026-11-05, självtest 4/4, advisors oförändrade. När styrelsen svarar ÄNDRA startar nästa rond utan ägarens klick, högst `ide.max_ronder` ronder med 25 kr per rond. Se [driftkvittot](docs/reviews/MIGRATION-132-DRIFT-2026-11-05.md).
- **Automatiska leveranssteg 130:** installerad 2026-11-05, självtest 7/7 och 220 8/8, advisors oförändrade. Zeus kopplar och verifierar automatiska steg genom samma verifiering som ägaren, med återförsök. Se [driftkvittot](docs/reviews/MIGRATION-130-DRIFT-2026-11-05.md).
- **Kedjan 243–253 och 237 i drift 2026-11-07** genom `zeus-drift-godkand` med Tobias ja i `supabase/migrations/DRIFT_JA.json`, en körning i taget och med kvitto för varje (tider i svensk tid). Advisors efter kedjan: 15/0/152/1.
- **Projektkanvasen 243:** i drift 2026-11-07 kl. 03:57 (run 42331634676), självtest 22/22, advisors 13/0/137/1 → 13/0/145/1 (+8 avsiktliga ägar-RPC:er). Se [driftkvittot](docs/reviews/MIGRATION-243-DRIFT-2026-11-07.md).
- **Jev i typade beslut 247:** i drift 2026-11-07 kl. 04:42 (run 42335172157), självtest 11/11, advisors oförändrade. Se [driftkvittot](docs/reviews/MIGRATION-247-DRIFT-2026-11-07.md).
- **Nyckel till en annan arbetsyta 248:** i drift 2026-11-07 kl. 06:33 (run 42343226897), självtest 17/17, advisors 13/0/145/1 → 13/0/147/1. Se [driftkvittot](docs/reviews/MIGRATION-248-DRIFT-2026-11-07.md).
- **Kostnad per order och miljöfel 249:** i drift 2026-11-07 kl. 07:10 (run 42345766521), självtest 13/13, advisors oförändrade. Kostnaden för en order är summan av alla försök, och ett fel i miljön räknas inte mot modellen. Se [driftkvittot](docs/reviews/MIGRATION-249-DRIFT-2026-11-07.md).
- **Nästa åtgärd vid fel 251:** i drift 2026-11-07 kl. 07:10 (run 42345766521), självtest 14/14, advisors oförändrade. Samma fel två gånger ger en utredningsorder i stället för stopp. Se [driftkvittot](docs/reviews/MIGRATION-251-DRIFT-2026-11-07.md).
- **Inga småtak 252:** i drift 2026-11-07 kl. 07:12 (run 42345766521), 18 självtester gröna, 252:s eget 11/11 medräknat, advisors oförändrade. Se [driftkvittot](docs/reviews/MIGRATION-252-DRIFT-2026-11-07.md).
- **Beslutsrouting 253:** i drift 2026-11-07 kl. 07:32 (run 42347422400), självtest 19/19, advisors 15/0/147/1 → 15/0/148/1. Beslutskön får bara affärsbeslut och ägaråtgärder; tekniska händelser blir ärenden. Se [driftkvittot](docs/reviews/MIGRATION-253-DRIFT-2026-11-07.md).
- **Projektimport och baslinje 237 (i drift 2026-11-07 kl. 07:49, run 42348610864; självtest 22/22, advisors 15/0/148/1 → 15/0/152/1; [driftkvittot](docs/reviews/MIGRATION-237-DRIFT-2026-11-07.md)):** ägaren kan importera ett befintligt repo som projektcell (`zeus_projekt_importera`); repot verifieras bara och skapas eller skrivs aldrig över. Varje projekt (utom Zeus egen cell) får först en ⚡ Zeus Project Baseline Report ur sina egna filer, med nuläge, framtidsbild med intäktsmodell och gapet, och ingen plan, order eller infrastruktur skapas förrän ägaren svarat Proceed. Mingle och Aurefold importeras med sina rapporter enligt `docs/projekt/import/` (genom en importknapp i Cockpit som byggs i en egen PR); rapporterna blir frågor i beslutskön. Polymorphic skrevs in vid installationen och får sin rapport som en fråga; dess godkända plan och ordrar körs vidare, och nästa plan kräver Proceed. Platstaket blir 8 (Tobias 2026-11-05). Bara ägarens repon importeras (Carneteg eller projektorganisationen, aldrig en fork eller annan ägare), skrivskyddat. Läsdjupet är standard eller djup (alla textfiler i delar; Polymorphic läses djupt). Kan repot inte läsas (till exempel appen Zeus byggare saknas på ett privat repo, som gav 404 för Polymorphic 2026-11-06) blir det ett synligt hinder och en fråga, aldrig en plan på gissningar. Baslinjen säger om en adminsida/testsida finns och märker varje gapsteg A (internt) eller B (affär).
- **Bygge i ett importerat repo 240 (ej i drift; C-listad, Tobias mergar):** byggvägen för Mingle, Aurefold och andra importerade repon. Molnet bygger en order i projektets eget repo bara när importen är verifierad, ägaren har svarat Proceed och delen spårar till baslinjens gap; nyckeln kommer från appen Zeus byggare på just det repot (Contents och Pull requests, aldrig Administration eller Workflows), grenen heter `zeus/<order>-<run>` och PR:en går mot repots standardgren. Byggaren får ett eget avsnitt för ett befintligt projekt (bygg vidare, skriv inte om, läs först filerna baslinjen citerar, fråga hellre än gissa). Zeus mergar aldrig i ett importerat repo: granskarens ja blir en fråga i beslutskön (den första per projekt BK-B), ägaren mergar själv och svarar. Skyddade sökvägar nekas i plan och order och står i frågan om en PR ändå rör dem; ett projekt utan CI får "ingen CI", som aldrig räknas som grönt; inga Zeus-filer hamnar i repot om projektet inte redan har `docs/zeus/orders/`. Kräver att Tobias installerar appen Zeus byggare på repot.
- **Baslinjen ryms 263 (ej i drift):** Polymorphics första baslinje stoppades av max_tokens 2026-11-07. Mallen `projekt_baseline` v2 ber om svaret direkt i `finish_task.summary` i första steget, med ett citat per påstående och tak för längden (cirka 10 000 tokens); v1 står kvar som historik. Agenten (`desktop_agent_v1_2.py`) skickar målet en gång per anrop i stället för tre. Svarstaket (16 000) höjs inte.
- **Ägarens avsikt 265 (PR, ej i drift; C-listad):** Zeus gissar aldrig affärsavsikten (Tobias 2026-11-07). Per projekt finns ägarens avsikt för nio nycklar (syfte, målgrupp, intäktsmodell, tillväxtmål, exit och ägande, marknadsposition, framgång, hemsida och adminsida) i `zeus_projekt_avsikt`, versionerad och med källa: ägarens ord eller ett citerat grundarbeslut, aldrig ett förslag. Mallen `projekt_baseline` v3 kräver avsnittet Ägarens avsikt, och databasen nekar en baslinje som anger avsikt utan citat ur ägarfilen, README eller docs/DECISIONS/. Ett citat är bara underlag: Proceed sparar aldrig en avsikt, utan baslinjens läsning visas med citatet i frågan och gäller först när ägaren svarar "bekräfta" eller med egna ord. Det som är okänt blir EN samlad fråga per projekt i beslutskön (affärsbeslut, bunt `agarens_avsikt`) med korta alternativ och fritext; ägaren svarar Ja med en rad per fråga, eller med `zeus_avsikt_satt`. Plandelar som beror på en okänd avsikt väntar och kort som strider mot den flaggas (`zeus_projekt_avsikt_flaggor`). Ja till en hemsida eller adminsida blir ett kort på kanvasen (adminsidan privat bakom inloggning; hemsidans första publicering är BK-B). Tobias ord för Mingle (gratis, många användare, sälja till ett bolag, utmana datingappars betalmodell) gäller när Mingle importeras, och Polymorphic får hemsida och adminsida. Självtest `zeus_selftest_avsikt_265`, mutationsprov i `tests/db/avsikt_265.sql`.
- **Källåtkomst 250 (i drift 2026-11-07 kl. 07:11, run 42345766521; självtest 15/15, advisors 13/0/147/1 → 15/0/147/1; [driftkvittot](docs/reviews/MIGRATION-250-DRIFT-2026-11-07.md)):** planeraren läser projektets eget privata repo vid en fast commit med appen Zeus byggare (`cloud/repo_las.py`, verktygen `repo_lista` och `repo_las`, bara läsning och bara det repot) i stället för `fetch_url`. Ett läsfel avslår ingen plan: det blir ett åtkomstuppdrag, och delar som bygger på kod väntar och planeras om mot koden när repot går att läsa; delar utan kod fortsätter. Appens id (`ZEUS_BYGGARE_APP_ID`) och nyckel (`ZEUS_BYGGARE_APP_KEY`) finns i miljön `zeus-cloud`, och `zeus-cloud-run.yml` skickar dem till körsteget.
- **Incidenter utreds 261 (PR, ej i drift; C-listad):** öppna tekniska ärenden får ett utredningsuppdrag av stoppvakten (en annan leverantör, 20 kr i tak, högst två försök), samma fel två gånger ger en utredning före nytt försök, och samma röda CI-jobb i flera ordrar hos flera byggare blir ett systemfel som inte räknas mot byggarna. Ingen teknisk fråga i beslutskön.
- **Cockpitens gemensamma arbetsbild (2026-11-07):** nodkartorna, Zeus centrum och Följ arbetet använder samma unika uppdrag och deras egna signaler. Zeus självbygge hålls separat. Rörelse kan stängas av; avslutad körning betyder inte verifierad leverans. Läsning var fjärde sekund när cockpiten är synlig och inget formulär skrivs. Källfel, gammal signal och ofullständigt urval visas som okänt. Se [leveransbeskrivningen](docs/reviews/COCKPIT-SAMSTAMMIGHET-2026-11-07.md); driftstatus kräver ett separat Vercel-kvitto på PR:en.
- **Beteendet som beslutat 262 (PR, ej i drift; C-listad):** beteendegranskningen 2026-11-07 fann regler som aldrig verkar. Underlagskön (237) startar provisioneringen från molnsvepet varje minut i stället för att vänta på GitHubs schema; en godkänd byggplan med mätbart klart när uppfyller fasgrindens milstolpe, så Idé → Validering går av sig själv (Lansering kräver fortfarande ägarens ja); lärandet läser byggförsökens felsignaturer (samma fel tre gånger ger en lärdom; systematiska CI-fel räknas inte mot byggarna); och beteendevakten prövar sju regler varje timme och öppnar ett incidentärende per regel som faller, aldrig en fråga. Senaste läget i vyn `zeus_beteendevakt`.
- **Samordning:** aktuella roller och beroenden står i [koordineringsplanen](https://github.com/Carneteg/Zeus-private/blob/main/docs/plan/KOORDINERING-2026-11-04.md). Öppna PR:er, ägarbeslut och verifierade driftbevis är skilda steg.

**Driftkvitto 216 (kompletterat 2026-11-04):** mjuk kostnadsvarning är installerad sedan 2026-11-03, med 4/4 godkända driftprov. Ett skarpt 80 %-utfall är ännu inte verifierat. Se [kvittot](docs/reviews/MIGRATION-216-DRIFT-2026-11-03.md).

## Från idé till försäljning

1. **Idéer:** veckovis idébevakning, daglig GitHub-bevakning och Tobias egna förslag. Underlaget ska beskriva problem, målgrupp, belagd efterfrågan, konkurrens, intäktsmodell, kostnad, risker och stoppvillkor.
2. **Analys:** alla aktiva rådsskills, sedan Domaren och sist The board. En rekommendation är aldrig ett godkännande.
3. **Beslut:** Zeus beslutar om interna starter, budget inom taken och mandat (BK-A). Tobias ja krävs första gången per projekt och kategori när något involverar andra människor (BK-B).
4. **Genomförande:** inom godkänd budget och mandat bygger och publicerar Zeus produkten, marknadsför, säljer, tar betalt och svarar kunder. Kalla B2B-utskick kräver även granskning av första omgången enligt uppdraget.
5. **Uppföljning:** varje projekt rapporterar mot budget och stoppvillkor. Zeus stoppar ett internt projekt själv och loggar beslutet.

**Modellväxeln är en kärnfunktion:** modellval ska väga kvalitet, faktisk kostnad och tid per uppgift. Betalda modellsteg ska gå genom samma budgetkontroll och loggning.

**Budget:** totaltaket för all förbrukning är **5 000 kr i månaden** (`budget.manadstak_totalt_sek`; Tobias 2026-11-08: ”Ändra budget permanent till 5000”). Värdet är sparat i produktion 2026-11-08 05:11:38 UTC och återläst som 5000. Ändringslogg b81712af-0762-407b-b286-8a02f3dfb0c2 visar 10 000 → 5 000. Det ersätter både äldre chattinstruktioners 500 kr och 255:s tidigare 10 000 kr; inga övriga skyddsregler ändras. Sedan migration 252 kom i drift 2026-11-07 är totaltaket det enda penningtaket i databasen, även för molnkörningar och Zeus egen cell: taken per order, plan, cell och körning, uppdragets och arbetsytans budget i växeln, modellernas månadstak och budgetfrågorna stoppar inte längre, och `vaxel.manadstak_sek` och `moln.tak_sek_per_manad` är bara information. Kvar är skyddet mot loopar, takt-larmet 500 kr i timmen (`zeus.takt_larm_sek_per_timme`, bara ett meddelande) och nödstoppet. Tobias ramar 2026-11-07: Codex-ordrarna #603 och #610 har tillsammans en egen ram på högst **2 500 kr**, och den första piloten, i projektet Polymorphic, högst cirka **300 kr**; båda ryms under totaltaket. Zeus höjer en budget själv bara inom cellens och planens ram; totaltaket höjer bara Tobias (AUTONOMI.md).

**Mandat:** efter godkännandet arbetar Zeus utan upprepade frågor inom omfattning, budget och mandat. Nya konton och domäner skapar Tobias, och första avtalet per projekt kräver hans ja. Ändringar i Zeus egen kod mergas enligt BK-A i AUTONOMI.md; ändringar i Zeus regler kräver hans klick. Produktkod får publiceras inom projektets mandat; den första publiceringen följer AUTONOMI.md, ändringen 2026-11-25. Nödstopp, databasspärrar, projektisolering, Vault och SQL-villkoret i uppdraget gäller fortsatt. Mergade migrationer som inte tar bort eller skriver över data får installeras utan nytt ja efter torrkörning och kontroller (uppdraget, "Driftsättning av mergade migrationer").

**Repot är publikt sedan 2026-12-09 och förblir publikt (ägarbeslut 2026-12-10 i
[AGARBESLUT.md](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)).** Dela aldrig nycklar och skriv inga nya
affärsuppgifter här. Affärsdokumenten (ägarbeslut, uppdraget, idékön, planer och research)
ligger sedan 2026-12-12 i det privata repot `Carneteg/Zeus-private`. Proven läser dem via
`tests/privat/` (körs isolerat i workflowen zeus-privat-prov), och CI checkar ut repot med hemligheten `ZEUS_PRIVAT_TOKEN`. Inget innehåll härifrån
kopieras till ett annat projekts repo.

## De tre lagren

| Lager | Vad | Var |
|---|---|---|
| **Händerna** | Agenten: filer, terminal, webbläsare, webben — bakom en semantisk säkerhetsgrind. Ingen skärm, inget skrivbord | `desktop_agent_v1_2.py`, `safety_v2.py`, `browser_controller.py` |
| **Styrningen** | Idéanalys, ägarens budget och mandat, projekt- och leveransgrindar; spärrarna ligger i databasen | `supabase/migrations/`, `worker_v1_2.py`, [`docs/ZEUS-UPPDRAG.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/ZEUS-UPPDRAG.md) (i Carneteg/Zeus-private) |
| **Mätningen** | Faktiska kostnader, verifierade intäkter, leveranser och veckorapporter mot budget och stoppvillkor | `supabase/migrations/`, `sites-admin/index.html` |

## Layout

| Path | Syfte |
|---|---|
| `desktop_agent_v1_2.py` | Agentloopen (OBSERVE→REASON→ACT→VERIFY), verktyg, verifiering och live-styrning |
| `safety_v2.py` | Semantisk säkerhetsgrind: GREEN / RED (kräver godkännande) / BLOCKED (aldrig, inte ens med godkännande) |
| `worker_v1_2.py` | Hämtar uppdrag ur Supabase, kör agenten, relayar godkännanden, rapporterar kostnad och förmågor |
| `browser_controller.py` | Persistent Chromium (Playwright), text-/etikettbaserad interaktion |
| `sites-admin/index.html` | Kommandobryggan, ägarens adminyta på Vercel från main (`https://project-zeus-sites-admin.vercel.app`): portfölj, beslutskö, cockpit, rapporter, scheman, godkännanden. Codex samordnar nuvarande filägarskap; äldre Claude-ägarskap är historik |
| `admin/index.html` | Den gamla Vercel-adminen, samma funktioner. Låses när Kommandobryggan klarar allt |
| `docs/SAMARBETE.md` | Vem gör vad (ägaren, ChatGPT, Claude, Board OS), reglerna och passloggen |
| `ship/` | Tidigare publiceringsyta. Produktpublicering enligt v2.0 beskrivs i `docs/projekt/INSTALLATION.md`; Zeus-repot är publikt (ägarbeslut 2026-12-10) |
| `supabase/migrations/` | Hela kontrollplanet som SQL — taken och spärrarna bor här, inte i Python |
| `tests/` | `python -m unittest discover tests` |
| `archive/v1.0-v1.1/` | Frysta kontrollpunkter (v0.19, v1.0-agenten, `safety.py`, v1.1-workern, v1.1-handoffen). Historik — körs inte |

## Köra

Zeus kör i molnet sedan 2026-10-28 (migration 172): svepet i databasen begär en
GitHub Actions-körning (`zeus-cloud-run.yml`) för nästa uppdrag, och körningen
använder alltid koden på `main`. Ingen dator behöver vara på. PC-workerns
startfiler (`start-worker.bat` och liknande) togs bort 2026-10-29.

Nödstopp: slå av `exekverare.molnet` eller använd nödstoppet i Kommandobryggan.

För utveckling kan workern köras lokalt med `python worker_v1_2.py` och en `.env`
bredvid filen (aldrig mot drift samtidigt som molnet är på: en exekverare åt gången).

Full genomgång: `OPERATIONS.md`.

Migrationer i drift: den utsedda operatören startar `zeus-drift-godkand.yml` med numret inom befintligt mandat; Codex samordnar. Det körs bara om numret står i
`supabase/migrations/DRIFT_JA.json` (Tobias ja per migration), från main, och ingen väntar på ett godkännande i
GitHub. Därefter torrkörning, apply, kontroller och kvitto-PR:
[`docs/zeus/DRIFT.md`](docs/zeus/DRIFT.md).

Teardown av en referenstjänst (från 2026-12-21, bara för hand): `scripts/teardown.py` läser en publik adress i en
webbläsare och sparar skärmbilder och nätverksanrop privat, aldrig i repot och inte i Actions. Regler och arbetsgång:
[`docs/zeus/TEARDOWN.md`](docs/zeus/TEARDOWN.md).

Provkörning av en byggplan (från 2026-12-22, bara för hand): `scripts/provkor_plan.py` prövar alla delar mot
spärrarna innan något byggs och ger en samlad lista. Den rapporterar bara och är ingen spärr:
[`docs/zeus/PROVKORNING.md`](docs/zeus/PROVKORNING.md).

**Provarloopen (514)** är på sedan 2026-12-29 (`provarloop.aktiv`, Tobias ja) och provar varje publicerad del innan den godkänns. `zeus-provarloop-prov.yml` startas för hand från main och provar den på rökprovets
sandlåda utan att ändra inställningen, se [KRAVPROV.md](docs/zeus/KRAVPROV.md).

## Doktrin och dokument

- `docs/zeus/AUTONOMI.md` — överordnad styrregel: beslutsklasserna BK-A, BK-B och BK-C, vad som når beslutskön och vilka grindar som ändras i 229–233
- `docs/BESLUTSKO.md` — beslutskön; från migration 253 får den bara affärsbeslut och ägaråtgärder, och tekniska händelser blir ärenden (`zeus_arende`) med rutinmandatet (`zeus_mandat`) och leveranskvittot (`zeus_leveranskvitto`)
- [`docs/BOARD_OS.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/BOARD_OS.md) (i Carneteg/Zeus-private) — styrelsens stadga: mandat, grindar, tak, trappa, Stripe
- `docs/LESSONS.md` — bindande arbets- och säkerhetsregler, läses före varje uppdrag
- `docs/ROADMAP.md` — vision och säkerhetscharter
- `docs/TODO.md` — vad som faktiskt väntar, på ägaren och på bygget

## Historik: renodlingen 2026-10-10

Följande beskriver läget den dagen och ger inga nya mandat. Senare beslut i uppdrag v2.0 har företräde.

Allt som inte tjänade idén *agenterna skapar affär, följer budget,
maximerar vinst* är borta: skrivbordsstyrningen och skärmdumparna,
scouten med sitt källregister, minnet, skills-kanalen, MCP-klienten,
YouTube- och Instagram-uppslagen, mejlnotiserna, nio admin-mallar och sex
admin-kort. Agenten gick från 34 verktyg till 19 och från 2 801 till
1 488 rader; workern från 1 614 till 1 103; admin från 2 058 till 1 431.

Kvar: styrelsen som driver portföljen, budgetliggaren med sina tak,
intäktstrappan, Stripe-inläsningen, och de händer som behövs för att
bygga och sälja — filer, terminal, webbläsare, webben.

## Status och nästa steg

Skilj alltid mellan kod på `main`, genomförda migrationer, aktiv worker och verifierad leverans. Den här README:n är inte en realtidskontroll av driften och garanterar inte intäkter.

- Överordnad styrregel för vem som beslutar: `docs/zeus/AUTONOMI.md`.
- Styrande mål och mandat: [`docs/ZEUS-UPPDRAG.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/ZEUS-UPPDRAG.md) (i Carneteg/Zeus-private).
- Installation av projektbygge, publicering och försäljning: `docs/projekt/INSTALLATION.md`.
- **Polymorphic — Zeus äger bygget (pausat i `zeus_projekt_status` enligt KEDJELAGE.md, avläst 2026-12-10):** Zeus skall läsa och följa [`docs/projekt/polymorphic/`](docs/projekt/polymorphic/) varje gång (CLAUDE.md, `dna-schema.ts` v2.0.0, masterfiler). DNA-baslinje P1–P3 ligger där. MVP byggs inte i Hercules. Full produktstart väntar Tobias ja (IDEKO 25).
- Projektvyns kontrakt: `docs/specs/PROJEKTVY.md`.
- Modellroller, bygg-/granskningsloop och isolerade projektceller: [`docs/specs/MODELLROLLER-OCH-PROJEKTISOLERING.md`](docs/specs/MODELLROLLER-OCH-PROJEKTISOLERING.md).
- Vad Zeus kan, nivå för nivå (beskrivet, kodat, testat lokalt, i drift, verifierat i drift): [`docs/KAPACITETSREGISTER.md`](docs/KAPACITETSREGISTER.md).
- Förbättringsprogrammet och dess status: [`docs/build-orders/INDEX.md`](docs/build-orders/INDEX.md).
- Vilka migrationer som är körda i drift: [`supabase/migrations/STATUS.json`](supabase/migrations/STATUS.json).
- Samarbete och överlämningar: [`docs/SAMARBETE.md`](docs/SAMARBETE.md) och [`docs/OVERLAMNING.md`](docs/OVERLAMNING.md). Kontrollera driften separat.
- GitHub-referenser ska bedömas efter bidrag till godkänd leverans och försäljning, kostnad, driftbörda, licens och överlapp med befintlig kod. Nedladdad kod är inte en verifierad integration.

## Cockpitens designstudie (2026-11-07)

V3 använder det godkända skalet med Cockpit, Projekt, Beslut och Ekonomi, en separat Zeus-ingång och kontextmenyer för befintliga vyer. Kartans verktyg, prioriterat beslut, händelser och Följ arbetet ligger i samma visuella struktur som designstudien. Aktivitet, modeller och projekt kommer fortsatt från driftdata. Zoom och rörelse är lokala visningsval. Se `docs/qa/COCKPIT-DESIGN-2026-11-07.md` för provomfattning och driftsättningsgräns.

## Utredningarnas modellval — rotorsak 1 (2026-11-08)

Befintliga #642/266 avgränsas till verktygskompatibelt modellval och ett CI-kontrakt mot Växelns
modellista. Den är inte i drift. Leverantörernas faktiska bortfall, daterad fördelning och kvarvarande
Supabase-gren-/gransknings-/ägargrindar står i
[rotorsaksunderlaget](docs/reviews/LEVERANTORSBORTFALL-2026-11-08.md).

## Kommandobryggans meny (v3)

Toppmenyn har tre val: Idag, Projekt och Zeus. Till höger ligger Under huven och Stoppa Zeus, som är
samma nödstopp som under Drift. Under huven samlar allt tekniskt i nio områden med ett sökfält. Mörkt är standard; ljust eller Följ systemet väljs under Inställningar. Fråga Zeus och
Logga ut ligger i sidfoten.

Idag visar besluten som kort. Ägarfrågor, produktförslag, agentens godkännanden och eskaleringar besvaras med
Ja eller Nej på kortet, med samma spärrar som tidigare i Beslutskön, och bygggodkännanden i ett formulär på kortet. Svaret skickas efter tio sekunder och kan ångras
till dess; lämnas sidan skickas det direkt. Inte nu fäller ihop kortet till nästa dag i den webbläsaren, och
beslutet räknas fortfarande. En ändring i databasen besvaras också med Ja eller Nej på kortet,
när den har en förklaring i `docs/zeus/driftfragor/` (se [DRIFT.md](docs/zeus/DRIFT.md#ja-och-nej-i-kommandobryggan)). Utan förklaring har kortet inga
svarsknappar och hänvisar till chatten med Claude. Numret står alltid i rubriken. Till höger står fel som
lagas, månadens AI-kostnad och projekten. Frågor som Zeus sköter själv, till exempel skyddade merger, ligger hopfällda
under besluten och går att besvara. Larm besvaras ett i taget; Ja till alla larm finns inte på Idag. Ägaren beslutade detta 2026-12-24 (Zeus-private #26).

Projekt visar varje aktivt projekt med steg, nästa steg och vem det väntar på, och pausade projekt med
Återuppta. Projektsidan visar besluten först, sedan vad som händer nu, vad som kommer, vad som är byggt och de
senaste händelserna. Bredvid står målet, vad Zeus aldrig får göra och månadens AI-kostnad. Där kan ägaren pausa
projektet, skicka en ändring och skriva om målet. Den tidigare projektsidan ligger under Projektets teknik som
Underlag. Projekt importeras under Projektens teknik.

Zeus (`#zeus-nu`) har ett cirkeldiagram med tre lägen: AI-modeller (när de senast användes, klara anrop och
kostnad de senaste sju dagarna), Projekt (vilket steg de är i) och Roller (de som varit aktiva de senaste sju
dagarna). Puls visas bara när något arbetar. Under diagrammet står det som kommer härnäst och ett fält för att
beställa eller fråga. Skicka sänder inget förrän ägaren har valt vilket det är. Den tidigare sidan (`#cockpit`)
heter Arbetsläget och ligger under Bygge och granskning.

Under Bygge och granskning ligger Bygguppdrag (`#bygguppdrag`): beställningarnas förlopp, funktionsbeställningar,
öppna ändringar, vem som gör vad, det som byggs i projekten och Säg till Codex. Hela planen (`#planer`) ligger under
Planer och Ärenden (`#arenden`), det Zeus och assistenterna hanterar utan ägaren, under Prov och vakter. Kostnader
visar också nettovinsten mot nästa mål och projektens budget. Notiserna slås på under Inställningar.

Gömda sidor: Hem, Zeus just nu, Agenter, Så funkar Zeus, Alla projekt, Portföljen, Byggkarta, Roadmap och byggare,
Beslutskön och Väntar på dig. De gamla adresserna öppnar den nya platsen (`GOMDA` i `10-rutter.js`). En gömd sida går
att öppna med `#gammal/` före adressen, till exempel `#gammal/hem`, tills koden raderas tidigast två veckor efter att
ändringen är publicerad. Projektets Agent-flik byggdes aldrig och är borttagen.

## Omritning under nätväntan

Kommandobryggans omritning bevarar även kort som öppnas eller stängs och observerad scroll under
en pågående hämtning. En layoutorsakad scroll-reset när innehållet ersätts tar inte över användarens
senaste position. Regressionen körs genom navigationsprovet och ett isolerat Chrome-prov i CI.
Versionsbindning, provomfattning och driftsättningsgräns står i
[leveransbeskrivningen](docs/reviews/OMRITNING-INFLIGHT-2026-11-08.md).


## Kvalitetsmodell från 9 november 2026

*Historik:* ägarbeslut #681 avskaffade då generellt obligatoriskt AI-ACK. I dag krävs fristående granskning på exakt head enligt [AGENTS.md](AGENTS.md). [Riskbaserad kvalitet](docs/zeus/KVALITET.md) skiljer verifiering från mandat; befintliga säkerhets- och ägargrindar består. PR:en förbereder första producent-/DB-steget; den innebär inte att hela M3 eller produktionen är verifierad.

275 förbereder [intern verifiering med bevarad kravbindning](docs/reviews/INTERN-VERIFIERING-275-2026-11-09.md): explicit workeradapter, verkliga kriteriebevis och typade kvitton utan AI-leverantör. DB275 är installerad enligt driftkvittot; ingen automatisk workeromkoppling är aktiverad.
