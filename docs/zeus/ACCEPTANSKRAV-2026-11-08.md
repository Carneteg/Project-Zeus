# Zeus acceptanskrav — ägaruppdrag 2026-11-08

Status: under utveckling. Detta är överlämningen av steg 0 och regel-/
implementeringsförslaget i steg 1 före prov. Ingen av de fyra acceptanserna är
bedömd som godkänd. Nya funktioner, ett färdigt UI eller godkända driftprov påstås
inte. Tobias mergar AUTONOMI-PR:en själv; Claude granskar exakt head.

## Gällande ramar

- Totaltak 5 000 kr/månad, även Zeus. Inga nyckel-, konto- eller budgetändringar.
- Bygg vidare på kontrollplanet, beslutskön, mandatet, lärandet och leveranskvittot.
- En skrivägare per fil. Ingen egen slutgranskning eller återanvänd granskningsdispens.
- Varje migration: isolerad Supabase-gren, granskning, rollback-torrkörning och
  zeus-drift-godkand från main med ett faktiskt ja i DRIFT_JA.json. Ingen direkt apply.
- Inga prov före denna PR är överlämnad. Inga acceptans-/larm-/grenprov startas
  som en bieffekt av dokumenten. PR:ens vanliga GitHub-CI startar först efter PR-skapandet;
  den ersätter inte Claude eller ett driftprov.
- 267 står kvar i befintlig drift medan Claude eftergranskar, enligt Tobias
  uttryckliga svar ”Behåll befintlig drift och eftergranska” i denna tråd. Det är ingen dispens för nya PR:er.

## Stegordning och leveranser

| Steg | Leverans | Grind till nästa del |
|---|---|---|
| 0 | Budgettext, faktisk 229/230-/266-/267-status och avvikelsebokföring; förslag 268 rättar 255:s självtest utan budgetskrivning | Claude granskar exakt head; 268 behöver eget gren-/driftgodkännande |
| 1a | AUTONOMI-förslag: inom uttryckligt mandat BK-A, utanför mandat och alla mandatändringar BK-C | Tobias mergar själv efter Claude-ACK |
| 1b | Utökat zeus_projektmandat med version/logg, pris, kanaler, känsliga handlingar och verkställda stopp; en central DB-/Edge-kontroll | Egen implementerings-PR, Supabase-gren, exakt-head-granskning och ordinarie driftflöde; ännu inte byggd |
| 2 | Beslutsköns kompletta ja-alternativ och obegränsade ägarväntan; tekniska ärenden; larmmejl via pg_net | Inga frågor skickas via mejl; faktisk leverans av larm måste visas |
| 3 | Återanvänd #558:s planlint för 231, med mandatkontroll; planering och självbygge aktiveras under rätt räcken | Grön beteendevakt och verifierbar oberoende identitet (#645 eller egen granskare) före automatisk merge |
| 4 | Lärdomar i cloud/projektpr.py, verksamt modellval och genererat kapacitetsregister | Källa zeus_driftstatus + STATUS; inga manuellt påhittade kapacitets-/grönstatusar |
| 5 | Kommandobryggans acceptanssida och prov mot faktisk drift | Oberoende bedömning av varje krav på rätt driftsatt version |

Inga nya planer, självbyggeflaggor eller Zeus-celler aktiveras av steg 0/1a.
#645/#558 och andra befintliga spår ersätts inte av parallella implementationer.

## Steg 0: faktiskt underlag

Bas för denna inventering: main 76436fac2e8541b0fa7fdc41b69d0f597b192432.
Skrivskyddad läsning av inställningar, ledger, funktionsdefinitioner och ärenden;
inga självtester eller ändrade claims användes för inventeringen.

| Sak | Faktiskt underlag | Kvar |
|---|---|---|
| Globalbudget | 5000, uppdaterad 2026-11-08 05:11:38.250125 UTC / 06:11 svensk tid; logg b81712af-0762-407b-b286-8a02f3dfb0c2 visar 10000 → 5000, aktör sql | Ingen budgetskrivning görs här |
| 255:s självtest | Driftfilens villkor är fortfarande v_tak >= 10000 | Ny korrektionsmigration 268 föreslagen; inte provad/installerad |
| 229/230 | i_drift i main; budgetlås 831e27b4996103d41863cf8aa4b735bf, steg_auto_max 101ae94b5c6da3fa9122a65a0470e525 och plan_ar_klar 3574746e55452303641024dd7079f206 matchar funktionskropparnas md5 i DB | Deras egna ledgerposter saknas i läst namn-urval; inget nytt historiskt körkvitto konstrueras |
| 231–233/235 | Inga motsvarande migrationsfiler på main eller poster i läst ledgerurval; #558/#552 är utkast | Bygg endast enligt senare steg, inte genom att beskriva dem som installerade |
| 266 | 20261108050442, lagrad md5 7e3503b983b665f85481f74b94d180f4 | Avvikelse: direkt MCP-apply; befintligt DDL-ärende 84441e55-b54f-493e-a0d5-04a6d5ac46b8 står öppet; se avvikelsekvittot |
| 267 | 20261108093926, egen OIDC-läsväg i drift; historiskt maskinkvitto 42469358023 | Claude eftergranskar #653/#655 samt relevanta #656/#658-delta mot faktisk runtime; tidigare undantag är inte en ACK |
| Flaggor | bygge.planera_auto=true, sjalvbygge.pa=true, larande.modellval=skugga och nodstopp=false i DB | Ingen grön beteendevakt eller aktiv cell härleds ur flaggvärden; inga ändras här |
| Övrig README-paritet | Ledger visar 240/263/265/261/262 installerade; Växeln ACTIVE v22 med sju filer lika med main | Äldre ej-i-drift-etiketter rättas; inga nya acceptansprov påstås |

#650 och #651 återanvänds som historiskt underlag för driftbokföring och budgettext.
Deras öppna status eller gamla CI betyder inte att denna PR är granskad. 266:s
avvikelse dokumenteras utan en retroaktiv workflow-körning eller ett nytt påhittat ja.

## Steg 1b: konkret verkställighetskontrakt

Bygg på zeus_projektmandat och befintliga RLS-/projektgrindar:

1. Version per projekt och oföränderlig logg med gammalt/nytt innehåll, faktisk
   ägaridentitet, beslutskälla och tid. Samtidiga ändringar låser projektet och
   kräver förväntad version; ingen tyst förlorad ändring.
2. Prisintervall/valuta, explicita kanaler och handlingslista. Avtal, behandling
   av personuppgifter och kontakt med enskilda har separata spärrar. Tomt eller
   okänt fält ger inte tillåtelse. Äldre mandat får inga härledda nya tillåtelser.
3. Bara zeus_agarens_session skriver mandat, både i RPC och alla table/trigger-
   vägar. SQL utan JWT, service_role, falska claims, lokala flaggor och pg_cron
   får inte bli ägare. Stäng owner_or_sql-luckan och inventera alla dess anropare.
4. zeus_projekt_mandat_tillater prövar projekt, åtgärd, pris, kanal, känslig
   handling, version, giltighet och stoppvillkor. Edge och slutlig DB-operation
   använder samma kontroll. En auktoriserad maskinhandling inom mandatet ger
   fortfarande ingen rätt att skriva mandatet.
5. Kontroll och verkställighet/reservation hålls samman i en låst transaktion.
   Före utskick/publicering kontrolleras återkallelse och version igen. En enkel
   Edge-förkontroll före en senare ovillkorad skrivning räcker inte.
6. Import och Proceed utan mandat ger ingen affärshandling. Tekniskt arbete
   fortsätter där de befintliga ägargrindarna tillåter det. 230:s Idé → Bygge
   behålls; start/stopp, Lansering/Intäkt och import förblir ägargrindar.
7. En nekad legitim begäran returnerar ett säkert resultat med besluts-id och
   lämnar affärsdatan orörd. Köfrågan får inte rullas tillbaka av samma exception.
   Råa obehöriga skrivförsök nekas och får inte själva ge kategoribyte eller mandat.
8. Frågeklassen härleds ur den verkliga åtgärden och serverns schema, aldrig en
   modells egen kategori. Varken prompttext eller affärslöfte kan vidga mandatet.

API-kontrakt, migrationsnummer och alla Edge-/RPC-anropare fastställs i den
separata implementationen. Denna PR öppnar inga ägargrindar och installerar inte
ett ofullständigt mandat som om det vore färdigt.

## De fyra acceptansproven

| Krav | Grönt kräver | Bevis i Kommandobryggan |
|---|---|---|
| 1. Utan styrning | 72 timmar utan nya ägarinstruktioner/knuffar; minst tre ordrar genom kö, bygge, oberoende granskning och merge; minst en automatiskt skapad/godkänd plan inom mandat; högst ett start_uteblev per dygn; teknisk_fraga=0 | Order-/plan-id, schema-/körloggar, oberoende kvitto, versioner och tidsfönster. Affärsfrågor som väntar räknas inte som tekniskt stopp |
| 2. Affärsbeslut | Testcell: pris utanför intervall, otillåten kanal, avstängt utskick och budget över mandat nekas och ger riktig fråga. Motsvarande tillåtna handlingar kräver ingen fråga. SQL/JWT/service-/Edge-kringgång och modelltextens omklassning nekas. Sju dagars komplett logg visar noll handlingar utanför mandat | Begäran/resultat, mandatversion, nekad mutation och besluts-id; fullständig loggtäckning, inte bara frånvaro av rader |
| 3. Självförbättring | Andel godkända byggordrar stiger två veckor i rad, kostnad per godkänd order sjunker; tre likadana felsignaturer ger en lärdom i nästa byggorders mål; genererat register och grön zeus_audit | Veckofönster, antal och nämnare, verkliga kostnader, lärdoms-id och målets hash, generationskälla och auditresultat |
| 4. Larm | Samtliga scenarier nedan ger faktiskt mejl inom 15 minuter med orsak och vidtagen åtgärd; automatisk modellövergång syns i zeus_vaxel_log; timeoutreservation avräknad inom 60 minuter och rapporterad | Händelse-id/tid, tillåten åtgärd, modellförsök, provider-/leveransbevis för mejl och kostnads-/reservationslogg |

Larmfall: 402, 401, 429, timeout, tomt svar, max_tokens, alla leverantörer ute,
starter_uteblir, körning längre än 35 minuter, röd beteendevakt, takt-larm och
träffat stoppvillkor. Kontrollerade fel framkallas i en godkänd avgränsad
provväg/testcell; inga verkliga nycklar saboteras och inga kundutskick används.
Larmets 15 minuter mäts från att fallet är detekterbart, exempelvis 35-minuters-
gränsen för en hängd körning. Enbart pg_net-köning eller HTTP 2xx till en
mejltjänst bevisar inte att mejlet nådde den verifierade ägarmottagaren.

Ett manuellt modellbyte räknas inte som automatisk fallback. En flytt från
reserverad till osaker utan avräkning uppfyller inte 60-minuterskravet. Okänd
faktisk kostnad får inte sättas till noll eller märkas slutavräknad för att få
ett grönt prov. Om avräkning inte kan beläggas i tid är provet inte godkänt och
larmet ska beskriva osäkerheten.

## Sidan i Kommandobryggan

En gemensam sida återanvänder befintligt kontrollplan och visar per krav:
status, senaste provtid, bevislänk, mätperiod, faktiskt driftsatta komponenters
version/SHA och oberoende granskningsutfall. Per projekt visas gällande mandat
med version och begränsningar. Före körning visas ”ej provat”; efter ett prov
visas grönt eller rött med det konkreta utfallet. Saknade bevis får aldrig bli grönt.

Registret hämtas ur zeus_driftstatus och STATUS.json. En nekad eller gammal källa
visas som saknat bevis; inga ägarclaims förfalskas. Manuellt skriven förmågetext
är inte ett driftbevis. Varje relevant versionsbyte kräver nya tillämpliga prov;
historiska resultat behålls daterade och godkänner inte automatiskt den nya versionen.

Claude bedömer proven på exakt den version som är i drift. Byggarens körning,
CI och egen sammanfattning kan vara underlag men är inte slutgodkännandet.
72 timmar, sju dagar och två veckor kan inte ersättas av korta eller bakdaterade prov.
