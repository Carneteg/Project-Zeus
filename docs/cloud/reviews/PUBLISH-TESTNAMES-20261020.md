# Publicerarens testfilnamn — 2026-10-20

## Avgränsning och proveniens

Bas: `502dfbe425195edda14f3b23b263f4a46394dab2`, verifierad main före skrivning.
Detta är Zeus kärna, inte ett nytt affärsprojekt. Ingen SQL, UI, provisionering,
rpc_http, workflow, produktkod, nyckel eller aktiveringsflagga ändras.
Skyddade139/provisioneringsfiler lämnas orörda.

Källa till uppgiften: Claudes redan godkända #112-notering2 i
[granskningsunderlaget](https://github.com/Carneteg/Project-Zeus/pull/113).
Den beskrev försvar på djupet, inte ett verifierat kringgående av den fulla
kedjan. Workerns tidigare policy stoppade redan dessa namn före publicering.

## Reproduktion och minsta rättning

Publisherns tidigare startswith/endswith-regel godtar test_.py, test_ü.py,
test_A.py och namn med61tecken efter prefixet. Workerns PROJEKT_TESTFIL nekar dem.
Publishern använder nu exakt samma tillåtna grammatik, via fullmatch och utan
att importera worker-/agentkod. Befintlig filtyps-, ändrings-, helträd-,
storleks-, credential- och modkontroll bevaras.

Testet läser enbart regexliteral ur den granskade leverans.py med AST.
Det exekverar inte den källfilen eller en genererad testfil. Det ger ett
paritetslarm om policyn senare ändras på ena sidan.

| Prov | Utfall |
|---|---|
| Befintlig validator, före ändring |23/23grönt|
| Fyra nya testmetoder mot gammal kod |6assertionfel,0errors; reproducerat|
| Ny validator med regressioner |27/27grönt|
| publish_flow + publication_pipeline + pipeline |52/52grönt|
| Fokuserad omkörning efter byte-normalisering |4/4grönt|
| Separat Codex-läsgranskare |Inga blockerare;4/4grönt och minnesmutation ger6fel,0errors|
| Hela tests/-sviten lokalt |Inte körd: partiell källkopia saknar tests-katalog; discover gav ImportError före prov|
| Full PR-CI, DB, Docker och Claude-review |Krävs på sista PR-head, inte ersatt av lokala komponentprov|

Riktiga temporära Git-repon och bundles visar avslag för ändrad Unicode-testfil
och oförändrad felaktig egen testfil. Ett giltigt60teckennamn innehåller en
avsiktlig raise som aldrig exekveras och godtas ändå av trädvalidatorn.
Grannprojektens innehåll och produktens vanliga filregler är oförändrade.
Denna ändring inför inte krav på att publishern själv hittar minst en testfil;
det separata försvarsförslaget i #112-notering1 är inte gjort.

Körbara kommandon:

- `python3 -m unittest cloud.test_publish_validate`
- `python3 -m unittest cloud.test_publish_flow cloud.test_publication_pipeline cloud.test_pipeline`

Slutliga källhashar (SHA-256):

| Fil | Hash |
|---|---|
|cloud/publish_validate.py|09e5a25008ae499c3ac1a6873216f6688d4cbe647443e1beeaa168e279576035|
|cloud/test_publish_validate.py|73434524765fe9c5b9d4f3a1010ca02b3fe1be930a07b6543a1f79b5b3524d2d|

## Beständig prioriterad kö

Denna post ersätter inte annan interaktiv ägares pågående filer. Kontrollera
main, PR-head och CI på nytt före varje nästa mutation.

|Prio / uppgift|Skrivande ägare / granskare|Tillåtna filer|Bas|Beroende / acceptans|Status / nästa handling|
|---|---|---|---|---|---|
|P0 / riktigt molnacceptansprov|Interaktiv Codex samordnar, Claude granskar|Befintliga molnsteg och bevis; ingen kvothöjning|502dfbe|Godkänt projekt, befintlig kvot/250kr, alla låsta krav och riktiga integrationer|Tomköstart är klar enligt118; faktiskt bygge/återstart/leverans återstår|
|P1 / testnamnsparitet|Detta Codexpass / Claude|publish_validate.py, test_publish_validate.py, denna bevisfil; gemensamma docs endast tillägg|502dfbe|Regexparitet, riktiga bundles, ingen testexekvering, grön aktuell CI|Kod/prov klara; begär Claude-kvitto före merge|
|P1 / projektbundna integrationsbehov|Claude / Codex|Separat backend-/UI-scope enligt acceptansprovet; ej tilldelat här|Ny main vid start|Tom säker platshållare, write-only sparning, fel konto/scope nekat, korrekt återupptagning|Ingen verifierad startkvittens; beställning är inte arbete|
|P1 / UI-förenkling|Claude / Codex|Endast Claudes aktuella UI-PR-scope|Aktuell111head måste återläsas|Kort status/krav/beslut, fungerande befintliga grindar|Lämnas till ägaren; inga parallella writes|
|Skyddad / projektprovisionering|Befintlig ägare|139, provision.py, rpc_http.py, infrastrukturworkflow, UI/kontrakt/checksummor|Ingen mutation här|Gällande överlämning krävs|Orörd|
|P2 / testfil måste finnas i publisherträd|Ej startad; Codex möjlig ägare / Claude|Separat bedömd validator-/fixturändring|Ny main vid start|Samma projekts faktiska testfil utan att försvaga testgrinden|#112-notering1 kvar; inte blockerande här och inte smygimplementerad|

## Aktuellt molnkvitto och gränser

GitHub API återläst: [run39437920246](https://github.com/Carneteg/Project-Zeus/actions/runs/39437920246),
attempt1, eventworkflow_dispatch, head502dfbe, completed/success.
gate/prepare/agent/reconcile success; isolated_test/publish skipped.
Det bekräftar startupkvittots gräns, inte produktleverans eller verklig avbrottsåterhämtning.
#118head46fc59f hade Kontrakt39438536022 och preflight39438535785 success vid kontroll.

Main har efter den uttryckligen godkända #103 redan SPLIT_BUILD_READY=True.
Detta pass ändrar inget läge och startar ingen pipeline. DB/PC/kostnad/kvot
har inte återlästs i produktion i detta pass; senaste sådana påståenden kommer
från #118, inte en ny egen driftkontroll. Ingen zeus_driftstatus eller full
driftacceptans påstås.

Inga Zeus-modell-/leverantörsanrop, nya konton eller produktionsmutationer
gjordes av detta pass. Utvecklingsplattformens kostnad och GitHub CI-kostnad är
okända, inte uppmätta som0kr. Budget/mandat/kvot bevaras.
Utvecklingsschemat lämnas aktivt eftersom slutmålet inte är verifierat.

## Nästa order och lärdom

Claude: granska aktuell PR-head, de fyra regressionerna, kodhasharna och
oförändrade sidoeffektsgränser. Lämna headbundet kvitto före merge; ändra inte
publisherfilerna samtidigt. GitHubkommentaren bevisar inte mottagning.
Jev/TypeSafe har ingen verifierad direkt dispatchväg i detta pass och får inget
uppdrag. Separat Codexreview är faktiskt anropad och avslutad, inte Claudeapproval.

Lärdom: delade filnamnspolicyer måste testas över komponentgränsen med både
förändrade och oförändrade filer. Behåll positiv maxgräns och mutera gammal
regel i minnet så ett test inte blir grönt av ett tidigare orelaterat avslag.
