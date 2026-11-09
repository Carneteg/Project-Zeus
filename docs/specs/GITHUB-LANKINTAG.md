# GitHub-länkintag och selektivt återbruk

Direktuppdrag: Tobias 2026-11-08. Codex är samordnare och ensam skrivägare.
Denna specifikation beskriver hela beställningen. Kod i PR:ens första del är
en **nätverksfri, ej inkopplad förberedelse**, inte en levererad driftkedja.

## Befintliga vägar som behålls

| Källa | Återbruk | Förändring som fortfarande behövs |
|---|---|---|
| #559, migration 238, `scripts/zeus_scout.py` | Behovsdriven upptäckt, filspecifik licensgranskning, avstängt schema | Gemensamt kandidatintag; kopiera när tillåtet efter ägarsvar; BSD/ISC i verifieraren; inga egna import-PR:er från Scouten |
| `.claude/skills/repo-aterbruk` | Delta först, max tre kandidater per behov, register, licens/säkerhet, test och rollback | Behåll; ägarens senare exakta beslut gäller vid konflikt |
| `third_party/references/registry.json` | Inert kunskaps-/beslutsregister | Tolv låsta referensbedömningar, inte runtime-/mandatkälla |
| 237, projektimport | Befintligt projekts kontext, App-åtkomst, underlag och baslinje | Selektiv modulimport skapar inte ett nytt projekt och konsumerar ingen projektplats |
| 250, `cloud/repo_las.py` | GET-only App-läsning, samma commit, hemlighetsfilter, `repo_lista`/`repo_las` | Ny avgränsad kandidatläsare, inte en utvidgad rätt att byta planerarens eget repo |
| 211, självbygge och `cloud/sjalvvakt.py` | Tunn adapter/test i befintlig isolerad byggväg | Betrodd separat kopierare skriver bara nya `third_party/<repo>@<sha>/`-filer efter svar och scanning; ingen utökning av självbyggets tillåtna mappar |

LAGE.md och AUTONOMI.md har lästs före implementation. Den senare direktordern
har företräde: 25 kr per bedömning, tre ägarsvar och alltid ägarmerge för #559
och C-listan. Ingen ändring av global månadsbudget ingår. Befintliga ofärdiga
status-/budgetdokument rättas i sina redan pågående uppdrag, inte här.

## Gemensamt intag och bedömning

Beställ-rutan på Hem (`58-leverans.js`) och Scouten ska använda samma typade
databaskommando. Projektets Beställ-läge i `55-tradar.js` behöver samma väg.
En GitHub-länk ska inte också starta den vanliga bygg-/idévägen. Inga nya
externa agenter, projekt, konton eller leverantörer skapas av intaget.

Inmatningen får ett beständigt request-id och projekt-id. Databasen binder
bedömningen till relevant backlogg-/issue-id och behovsversion. Ingen modell
väljer sin egen behörighet, kostnadsgräns eller vilka tidigare behov som räknas.
Flera försök och samma kandidat på samma commit använder samma bedömnings-id.
En ändrad commit, licens, filuppsättning eller behovsversion är en ny bedömning
som inte ärver tidigare svar. Max tre kandidater ska prövas under lås för samma
verkliga behov; alternativa påhittade under-id:n öppnar inte fler platser.

Läsning före svar sker med en kortlivad läsnyckel från Zeus byggare, utan klon,
installation, skript eller kodkörning. Repots numeriska id, kanoniska namn,
40-teckens commit, fullständigt träd och varje läst fils blob-id verifieras.
Redirect, trunkerat träd, symlänk, undermodul, hemlighet och innehållsbyte ger
stopp/okänd läsning, aldrig ett komplett grönt licens- eller säkerhetsbevis.

Bedömningen ska besvara: öppet behov, ersatt egen kod och underhållsrisk.
Kortet bär relevans, nivå, exakta filer, licens med omfattning/filhash på samma
commit, överlapp, uttrycklig avgränsning, faktisk/reserverad/uppskattad/okänd
kostnad och borttagningskonsekvens. Kandidat utan öppet behov avvisas, men dess
bedömning sparas för ägarens möjliga relevansöverstyrning.

**25-kronorsgrinden måste vara atomisk i databasen på Växelns verkliga
reservationer.** Alla bedömningsförsök och modellanrop delar samma ram. Ramen
omfattar faktisk förbrukning plus pågående/okänd reservation plus nästa anrops
värsta fall. Den globala budgeten, nödstoppet och befintliga försöksgränser
gäller samtidigt. `budget_sek:25` i ett klientanrop och den lokala
`assessment_room()`-kontrollen är inte tillräckliga driftgrindar efter 252.
Bygg-/granskningskostnad efter ägarsvaret har egen tydlig beställningsram och
får inte döljas i bedömningens 25 kr.

## Nivå och ägarsvar

| Nivå | Effekt |
|---|---|
| Studera | Läs mönster, kopiera inget; ingen installerad runtime |
| Kopiera modul, BK-A | En avgränsad fil/mapp, verifierad tillåten licens, inga egna produktionspaket; behov och ersatt kod styrks; annan leverantör granskar exakt PR-head |
| Ta in ramverk, BK-C | Varje produktionsberoende eller modul som drar egna paket; fråga ägaren varje gång med ersättning, kostnad och konsekvens vid borttagning |

| Svar | Beständigt utfall |
|---|---|
| Nej | Arkivera med ursprunglig bedömning kvar; ingen import |
| Ta in | Följ bedömningens exakta föreslagna nivå/filer; relevant=false kräver i stället motivering |
| Ta in med motivering | Spara ägarens text som egen källa bredvid oförändrad Zeus-bedömning; överstyr relevans, inte hårda grindar |

Ägaridentiteten måste vara en riktig autentiserad ägarsession, inte ett
booleskt fält, modelltext, GitHub-kommentar eller falsk JWT-claim i SQL.
Upprepade identiska svar är idempotenta; motstridigt svar kräver ny explicit
åtgärd. Räknaren för överstyrningar kommer från beständiga beslut, inte från
klientens lokala state eller antalet återförsök. Den ska visas i Kommandobryggan.
För första listan ska varje kort besvaras individuellt innan något tas in.

## Hårda grindar och kärnans skydd

- MIT, Apache-2.0, BSD-2-Clause, BSD-3-Clause, 0BSD och ISC är den första
  uttryckliga listan. Motsvarande licenser kräver verifierad klassning innan
  de kan godtas; okänd licens är stopp. GPL/AGPL/LGPL, SSPL och fair-code kan
  aldrig öppnas av en motivering. Rotens SPDX-sträng räcker inte som filbevis.
- Licensfil, NOTICE, underkatalogernas villkor, REUSE och manifest verifieras
  på samma 40-teckens commit som de valda filerna. Scanresultat och filhashar
  står i importkvittot. Ändrad omfattning gör svaret föråldrat.
- Inga installationsskript körs. En modul med installationsskript stoppas före
  import även efter motivering. Egna paket flyttar nivån till ramverk, men
  öppnar inte licens-, script-, nätverks- eller hemlighetsgrindarna.
- Ingen nätverkskod i Zeus egen cell, inga hemligheter, symlänkar eller
  undermoduler. Statisk scanning är inte bevis för att godtycklig kod är säker;
  oberoende granskning och begränsad körmiljö behövs före aktivering.
- Importerad kod och licens/kvitto skrivs bara som nya filer under
  `third_party/<repo>@<sha>/`. Owner/repo behöver en krockfri normalisering;
  första förslaget använder `owner--repo@sha`. Inga befintliga filer ersätts.
- Samma PR innehåller en tunn egen adapter och test i `cloud/` eller
  `sites-admin/`. Kärnan anropar bara adaptern. Ingen direktkörning av
  upstreaminnehåll i granskare eller workflow. Befintlig nekad lista behålls.
- Rör adaptern en C-listad fil mergar Tobias. Ingen skrivväg får en ny rätt
  bara genom att filen ligger i en adapter- eller third_party-katalog.
- En egen beständig av/på-inställning per modul, av från början tills rätt
  version verifierats. Två verkliga driftfel från unika körnings-id:n stänger
  modulen atomiskt och öppnar exakt ett deduplicerat ärende. Timeout är inte
  ett lyckat anrop; duplicerade felkvitton får inte dubblera räknaren.
- Bedömning, svar, import, aktivering, felavstängning och återtag loggas i
  `zeus_sjalvandring`. Återtag gör en revert-PR med kvitto och samma
  gransknings-/mergegrindar. Ingen direkt reset, borttagen historik eller
  försvagad vakt. Registry är fortsatt en inert referens, inte verkställare.

Scouten får upptäcka och lämna kort genom samma flöde. Regeln "skriv om,
kopiera aldrig" ersätts av Tobias beslut: kopiera direkt när licensen tillåter,
med licens, låst commit och kvitto. **Scouten importerar aldrig själv.**
238:s schema är avstängt; inget påslag ingår före verifierat gemensamt flöde.

## Första koddelens verkliga omfattning

`cloud/repo_aterbruk.py` innehåller URL-prövning, pinnad GET-läsning via
injicerad transport, blobkontroll, lokalt kostnadsförprov, kortvalidering,
statiska fynd, tre olika beslutsutfall och ett skrivfritt importförslag.
Kopieringsförslag kräver betrodd filspecifik licensverifierare. Den gamla
Scout-verifieraren täcker ännu inte BSD/ISC; den får inte kringgås med en
modellgenererad proof-dict. Inga funktioner är exponerade som modellverktyg.

Första exekverbara scanunderlaget stöder Python-hjälpkod utan importer,
attributanrop, externa callbacks eller klasser, samt datafiler. Modulers
interna export av sys/os är inte en säker gräns. En framtida körväg måste
också binda JSON-indata/-utdata och en separat nätverksfri process.
JavaScript/TypeScript/native code stoppas som ej stödd tills en separat
granskad scanner/körmiljö finns. Detta är en redovisad implementationslucka,
inte en omklassificering av beställningen eller ett krav på ramverksbyte.

Modulen autentiserar inte svar, ändrar inte databas, skapar inte beslutskort,
klonar inte, skriver inte importer, laddar inte kod, bygger inte adapter eller
testar en riktig modulinställning. Ett godkänt lokalt planförslag bär alltid
`release_status:not_authorized`. Det är aldrig ett merge-/driftgodkännande.

## Återstående genomförande och bevis

En skrivägare per fil/effekt. Ingen migration är numrerad av detta förarbete;
268–270 har befintliga ansvariga. #665 äger bland annat `40-hem.js`, `30-data.js`,
`60-cockpit.js` och genererad `v3/index.html`; synkning/skrivslut krävs innan
samma filer tas upp här. Den rena käll-/policykoden kan granskas oberoende.

| Steg | Leverans och grind |
|---|---|
| 1 | Skrivfri kärna, 12 referenser och denna specifikation; Gemini läser exakt head. Ingen egen ACK |
| 2 | Atomiskt kandidat-/besluts-/kostnadstillstånd i DB; verklig App-GET-väg; återanvänd 250 utan att ge planeraren ett godtyckligt repo |
| 3 | Beställ på Hem/projekt och samma kö som Scouten; riktiga Nej/Ta in/Motivering-kort och överstyrningsräknare |
| 4 | Licens-/supply-chain-scanning och separat avgränsad kopierare; adapter/test i samma PR; ingen självbyggevakt ändras |
| 5 | Per-modul flagga, tvåfelsavstängning, ärende, självändringslogg och revert-PR |
| 6 | Gemini på exakt sluthead och grön obligatorisk CI; Tobias mergar #559/C-lista; Supabase-gren → rollback-torrkörning → zeus-drift-godkand med verkligt ja i DRIFT_JA.json |
| 7 | Verkliga liveprov nedan och därefter individuella kort för första listan. Ingen kandidat importeras före dess svar |

## Acceptansmatris

| Krav från ägaren | Lokal evidens i första delen | Driftbevis som fortfarande krävs |
|---|---|---|
| Inklistrad länk → kort inom 25 kr | URL/commit/blob och kostnadsgräns provas | Beställ → App → modellreservation → beständigt kort; alla försök och osäker kostnad inom ramen |
| Nej arkiverar | Distinkt planutfall | Verkligt autentiserat svar, återläst arkiv, bevarad bedömning och ingen import |
| Ta in följer förslaget | Exakta föreslagna bytes/hashar, inga skrivningar | DB-svar, scan före skrivning, PR, adapter/test, flagga, CI och driftkvitto |
| Ta in med motivering | Separat bevarad bedömning/text, hårda fynd stoppar | Verklig ägarkälla, återläst överstyrningsräknare, samma säkra importväg |
| GPL stoppas trots motivering | Planprov med GPL-licens nekas | Riktig låst GPL-källa genom App- och licensverifieraren, även efter riktigt motiverat svar |
| Modul med installationsskript stoppas | Root-manifestets postinstall och scripts provas utan körning | Riktig fil/manifest-scanning genom hela importvägen; inget paket eller skript körs |
| Modul går att stänga av | Ej byggt | Riktig modulflagga, inga fortsatta anrop; två unika fel ger av och exakt ett ärende |
| Adapterns test grönt i CI | Förberedelsemodulens egna tester körs av befintlig cloud-discovery | En verkligt importerad godkänd modul, tunn adapter och meningsfullt test i samma PR och rätt CI-version |

Kostnad: inga direkta betalda modell-API-anrop i förarbetet; chatt/anslutningar/CI
okända. Utförare hittills: Codex. Gemini räknas som granskare först efter ett
faktiskt versionsbundet svar, inte efter en skickad begäran.
