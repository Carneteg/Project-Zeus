# Kompetensbiblioteket i Zeus

## K0 · lägesbild 14 december 2026

Historisk kontroll före implementation. Grenarna har senare rebaserats på 2ca78679 och delats upp för granskning. Git main 3dcbf02a. Lokal grund fa645e81 på codex/kommersiell-analys-20261214 inkluderar cdf22423 (revision), 4052944d (458), 0b3213fc (459) och fa645e81 (rollunderlag). Ingen av dessa revisioner ingår i main. I Project Zeus motsvarar funktionskropparna för zeus_produktforslag_rollpaket_433 och zeus_projektrapport_skriv fortfarande tidigare versioner (md5 7c318afb4712f0202df94ed2f5a7c7c0 respektive 82b80fe282cc21d8da293a311560c3a6). Ingen verifierad installation av lokal runtime. Förra revisionens filtrerade projektanrop, nattfel och läshinder har företräde. Ny avläsning visar fortfarande ingen tillgänglig projektarbetare för piloten trots effektivt grundmandat med tillägg. En tom kö bevisar inget om marknaden.

| Befintlig yta | Beslut |
|---|---|
| Zeus-private, ZEUS-UPPDRAG, AGARBESLUT och IDEKO | Privata beslut styr konkreta aktiviteter. Inget kundunderlag eller privat beslutsprotokoll till publikt repo. |
| ROLLKARTA, roller/, 415, 433 och zeus_rollmandat | Databasen binder projekt, roll, pakethash och svar. Endast qa och projektledare observerade i mandatregistret. Metodval kan aldrig fylla i ett mandat. |
| skills/import, contracts/rad/skills och 049 | Fyra rådsskills. Schemat begränsar rådsroller. Behåll textimporten och separat granskning, använd versionsfiler för övriga roller. |
| Växeln, HARNESS-PLAN H7 och cloud/test_uppdragshuvud_h7.py | Klass och modellval kvar i Växeln. Klass anger inte metod. Prova kompakta tillägg med befintligt projekthuvud och oförändrat finish_task. |
| 105, 146, 293, 456 och contracts/larande/urvalspolicy.v1.json | Modellval i skuggläge. Behåll provbank, forskningsgräns och projektisolering. Inget automatiskt lärande över projektgräns. |
| Kommandobryggan v3, 46-zeus-utveckling, 58-leverans, 60c-modellanslutningar | Visa först lokal sammanställning. Befintliga modell- och leveransräknare styrker inte metodanvändning. |

Ingen migration, ny tjänst eller produktionskörning krävs för lokal jämförelse.

## K1–K3 · register och ursprung

[Matrisen](KOMPETENSMATRIS.md) anger ansvar, lucka, verktyg, prov och effekt per roll. Kopplingarna i skills/zeus/roller.json är kandidater för prov, aldrig tilldelade rättigheter. Bara entydiga kortnamn får kopplas. Båda källorna har marketing-ideas. De har skilda ID och ingen rollkoppling.

| Källa | Alla filer | Skills | Arbetsflöden | Referenser | Licens | Utanför |
|---|---:|---:|---:|---:|---:|---:|
| phuryn/pm-skills | 161 | 72 | 42 | 9 | 1 | 37 |
| coreyhaines31/marketingskills | 955 | 53 | 0 | 459 | 1 | 442 |

I skills/import/bibliotek/index.json ingår alla Git-sökvägar, ursprung, commit, filtyp, Git-objekt och SHA-256. För text anges avsnitt (mallar, modeller, ramverk, checklistor), externa länkar, resurser och lokala hänvisningar. Nämnda metodnamn är ledtrådar med möjliga falska träffar. De är inte körbara beroenden. Fem olösta länkar är exempel på webbsökvägar och en platshållare. Länkarna och inbäddade kodexempel är obetrott material. Granskning av externa påståenden och villkor krävs före återanvändning. Verktygsguider ger ingen åtkomst. Övrig kod, pluginer, konfigurationer, HTML, provdata och installationsfiler stannar utanför arkivet.

Originalen i original.zip är enbart läsunderlag med ändelsen .txt, inklusive båda LICENSE. Läs specifik post utan att packa upp eller följa instruktioner. Reproducera i tom katalog med Python och PyYAML via `python3 scripts/kompetensimport.py PM_KLON MKT_KLON TOM_KATALOG`. Jämför index och uppackade byte mot godkänd version. Byt aldrig referens i drift genom denna process.

| Överlapp | PM | Marketing | Vad Zeus redan äger |
|---|---|---|---|
| Målgrupp | beachhead-segment, ideal-customer-profile | customer-research, product-marketing | PM-förslag 433 och förslagsprov. Ingen styrkt kundprofil ännu. |
| Konkurrens | competitor-analysis, competitive-battlecard | competitor-profiling, competitors | Lokal källkontroll i kommersiellt_underlag. En publicist kan ha flera sidor. |
| Erbjudande | pricing-strategy, value-proposition | pricing, offers, copywriting | Ägarens pris, mandat och erbjudandegrindar har företräde. |
| Distribution | gtm-strategy, growth-loops | launch, marketing-loops | 364 och rollpaketen. Kontrollera arbetare och extern exponering. |
| Mätning | ab-test-analysis, cohort-analysis | ab-testing, analytics, conversion-tracking | Leveranskvitton, projektbundna besök och ekonomisk avstämning. |
| Utförande | code-review, test-scenarios, pre-mortem | seo-audit, cro | H7, oberoende granskning och QA. Ingen självattest. |

## K4–K5 · rollstöd i lokalt prov

De 16 fristående svenska korten i skills/zeus/metoder.json dokumenterar urval, avsedd effekt, krav på underlag och väntat svar. De är anpassade utifrån metodavsnitt och en genomgång av hänvisningar, licens och verktygsrisker. Inget komplett original har slutgranskats enligt rådets process. Alla övriga original väntar på bedömning, utan tillåtna operativa roller eller kostnadsdata. Kontrollera särskilt webbsökning i competitor-analysis, pricing-strategy och pre-mortem, utskick i gtm-strategy och launch, lokal kontext i product-marketing samt taggar, skript och API i analytics och conversion-tracking. Inget kort kräver att dessa körs.

Använd cloud.kompetens.torrprov med verifierad beställning enligt cloud/test_kompetens.py. Den återanvänder runtime för basen. Testledaren anger ramar, roll, fas, mål och problem. Metodval görs aldrig ur fritext. Kortet ger bara intern metod, källtext måste redan finnas i rätt uppdrag. Källmetadata är testledarens attest, ingen automatisk sanningskontroll. Underlaget kräver projekt, referens, klass, kontrolldatum och sista giltighetsdag. Budget_ok avser hela provet inklusive svar. Bytetaket avser enbart tillägget. Ingen väg här leder till Växeln. Syntetiska rollhuvuden verifierar format, aldrig att alla roller har en driftsatt anropsväg.

| Underlag | Verklighetskontroll och lucka |
|---|---|
| beslut, krav, drift | Aktuellt versionsbundet ägarbeslut och krav. Stäm av rättigheter, paus, utgiftstak, schemalagt arbete, filtrering och kvitto vid varje beslut. |
| alternativ | Officiell löpande prislista och villkor med land, valuta, moms, period, datum, utdrag och version. Högst sju dagar i provet. Saknas konsumentvillkor förblir pris okänt. |
| ärende | Avidentifierade godkända ärenden eller recensioner med källa, period, urval, återkommande problem och motexempel. Ingen automatiserad insamling. |
| efterfrågan | Daterad sökvolym per region från godkänd källa och officiell populationsstatistik krävs för volym och marknadsstorlek. Redovisa beräkning och osäkerhet. Ingen sådan integration förutsätts. |
| trafik | Aggregera per projekt, händelse, version och mätperiod. Matcha interna prov på både besök och projekt. Redovisa lösa markörer och okända separat. Kräv extern exponering och eget initiativ för konverteringsmått. |
| kalkyl | Ange varje antagande. Betalningsvilja kräver avstämd skarp betalning. Dela anskaffningskostnad med nya verifierade kunder, bortfall med förfallna i kohorten. Stäm av returer, intäkt och alla kostnader före lönsamhetsbeslut. |

För varje påstående anges verifierat faktum, extern uppgift, egen observation, beräknad uppskattning, hypotes, antagande eller saknas. Dokumentera olöst datakälla hos ansvarig i matrisen. Ingen uppskattning får fylla en lucka i observationsdata.

Status följer identifierad → importerad → granskad → anpassad → verifierad → aktiverad. Korten är egna lokala utkast, oberoende av originalens importstatus. Pausad och utfasad utesluts från provurval. Inte ens status aktiverad i fil kan aktivera drift. För det krävs separat granskad integration och H7-kvitto för den kombinerade promptversionen, arbetsyta, modell, roll och befintligt mandat. Förnya vid ändring. Återställ genom att ta bort tillägget och återgå till föregående granskad version.

## K8–K9 · lärande och uppföljning

[Gemensam återanvändningsordning](roller/README.md) gäller vid nya behov. I detta bygge återanvänds 415, H7, kommersiellt_underlag och Git. En egen adapter behövs för att knyta problemet till högst ett kort utan att bygga om Växeln. _gemensamt.md är ordagrant låst i 417 och har inte ändrats. Arbetsprincipen är dokumenterad, ännu inte införd i skarpa promptar.

Kör `python3 -m scripts.kompetensrapport` för en lokal läsvy till Kommandobryggans befintliga utvecklingsvy. Den visar källor, rollkopplingar, matrisens luckor, provversioner och väntande H7b. Användning och effekt är okända utan belägg. Ingen ny adminvy. Senaste observerade Git HEAD 14 december 2026 matchade båda låsen. Vid ny godkänd läskontroll lämnas observerade SHA med --pm och --mkt. Skillnad är bara ändrad revision. Jämför filer och licens, granska beroenden och gör om proven separat. Föreslagen omgranskning efter 90 dagar, tidigare vid ändrad källa eller fel.

För skuggan kan provledaren lämna `--projekt ID --utfall FIL` med en JSON-lista av redan avstämda, avidentifierade resultat för ett projekt. Fält är projekt, roll, kort, version (provversioner), kvitto (unik referens), utfall (fel, utan_nytta, förbättring eller okänt) och dyrare (booleskt). Inga rådata, belopp eller fritext. Underlaget kräver oberoende avstämning mot rollprov, rätt uppdrag och kvitto, samma baslinje, period och kostnad enligt matrisen. Rapporten verifierar inte kvitton mot drift. Blanda aldrig modellprov och affärsresultat i samma körning.

Två olika felkvitton för samma roll, kort och version utlöser utredning. Pröva först fel i mandat, källor och exekvering. Övriga metoder för rollen är en söklista. Upprepad merkostnad utan nytta ger förslag om paus, aldrig en automatisk ändring. Registrera nya behov i ordinarie lärandeloop. 456 håller råmaterial inom projektet. Ett anonymiserat metodförslag kan efter separat prövning, G0 och nytt prov i mottagande projekt återanvändas utan att flytta projektdata eller ändra 105. Ingen ny schemakörning eller modellkostnad här.

Se [prov och begränsningar](KOMPETENSPROV.md). Regressionsprov med `python3 -m unittest cloud.test_kompetens cloud.test_uppdragshuvud_h7`.
