# Samordning, närvaro och datoroberoende framdrift

Kontrollerat 2026-10-21 mot main
`451169d38e7002c88768b20542c277c5079c7bce`. Detta är käll- och
integrationsgranskning, inte driftsatt orkestrering eller ny kontrollplan.

## Ansvar och gemensamt mål

Codex ansvarar för framdrift, prioritering, uppföljning och integration.
Claude ansvarar för kontrollplan, agent, DB, befintlig sandbox och UI.
Aktuell samordningstavla och tidsbundna kvitton finns i
[ärende143](https://github.com/Carneteg/Project-Zeus/issues/143), kopplat till
utvecklingskön137 och helhetsplanen142. Det ersätter spridda statusuppgifter,
inte befintlig runtimekö eller låsning. Arkitektpar före andra byggare och
oberoende granskning enligt141 gäller fortsatt.

Claude har EN reserverad skrivuppgift C1:
`docs/cloud/LEARNING-CONTROL-CONTRACT.md` enligt140 kommentar6321234815
och6321575818. Codex gör därefter en samlad läsreview C2. Molnväckningens
verifiering C3 ägs av Codex. Köade läsreview139/141/142 startar efter C1;
de innebär ingen rätt att parallelländra Codexfiler. Detta dokument är en
integrationsaudit, inte en konkurrerande version av Claudes kontrakt.

Zeus slutmål är att självständigt omsätta uttryckligen godkända uppdrag till
verifierade lösningar, återbruka erfarenheter och föreslå mätbara förbättringar
utan Tobias dator. Varje start ska återläsa samma godkända mål/kravversion,
mandat, budget, relevanta belägg och checkpoint. Saknad eller ändrad målversion
stoppar beroende steg. Slutbilden omfattar alla16 byggstenar; inget nytt
affärsprojekt startas av denna beställning.

## Vad som faktiskt finns

| Del | Verifierad källa | Slutsats och gräns |
|---|---|---|
| Äldre molnexekverare | `.github/workflows/zeus-cloud-run.yml`, blob60eb4f0bc7b00469994cc56339e479c836108c0c | Endast workflow_dispatch, en run_once; ingen schemalagd byggloop i filen |
| Separerad livekedja | `.github/workflows/zeus-build-live.yml`, blob93b2ecb7412396bc6110770b4ab7176558034aee | Endast workflow_dispatch; prepare/agent/test/publish/reconcile finns, men filen väcker inte nästa uppdrag automatiskt |
| Projektinfrastruktur | `.github/workflows/zeus-project-infrastructure.yml`, blob43b9dbe1894bb11013e11170bfe08e75504635c8 | Schemalagd provisionering är en annan förmåga än byggande |
| Faktisk molnkörning | [run39642153082](https://github.com/Carneteg/Project-Zeus/actions/runs/39642153082), event schedule, main451169d3, 2026-10-21T17:15:21Z, completed/success | Visar att infrastrukturjobbet körts; bevisar inte produktbygge, Claude-start eller självförbättring |
| Aktivering | `cloud_runtime.py` på samma main: EXECUTION_APPROVED=True och SPLIT_BUILD_READY=True | Flaggvärden är inte fullacceptans. Freshness132:s två skyddslager och ägarvillkor kvarstår |
| Claude-kontakt | Befintlig Project Zeus-session lästes direkt; sista svaret avsåg132/139, och sidan visade avslutat svar | Ingen startkvittens för C1. Senare beställningar i GitHub har inte visats mottagna |
| Direkt leveransförsök | Browseranslutningen blev otillgänglig innan det förberedda C1-meddelandet kunde skrivas/skickas; en begränsad återkontroll gav samma fel | Meddelandet får inte rapporteras som levererat. Ingen åtkomstregel ändrades |
| Molnväg till Claude | Den separata molnwebbläsaren omdirigerades till återautentisering | Ingen verifierad datoroberoende anropsväg; inga credentials efterfrågades eller transporterades |

Källgranskningen utesluter inte att andra externa triggers finns. En sådan
trigger måste visas med faktisk konfiguration, autentisering och run-kvitto;
den får inte antas från en prenumeration, katalogpost eller öppen webbsida.
Codex fortsättningsuppdrag är aktivt, men senast avlästa registrerade resultat
var en plantext. Det är inte bevis på ständig kodproduktion. En teknisk
begränsning i kontaktvägen ändrar inte Claudes filägarskap.

Jobb119368180838 i ovanstående run är prepare; dess steg för provisionering
och beständiga blockerare är completed/success. Detaljerna visar alltså ett
utfört steg, inte bara att workflowen finns. Inget steg bygger/testar/publicerar
en produkt i denna workflow.

## Närvaroprotokoll

Varje arbetsrad ska bära task_id, utförare, bas-SHA, exakt filscope,
status, faktisk starttid, senaste observerade aktivitet, bevislänk,
nästa kontrolltid, blockerare och kostnad/reservation eller uttryckligen okänd.

| Status | Minsta bevis |
|---|---|
| Beställt | Sparad order; inget påstående om mottagning |
| Kvitterat | Utförarens svar med uppgift, bas och scope |
| Arbetar | Färskt körningsbevis/checkpoint, inte bara tidigare ACK |
| Närvaro okänd | Avtalad checkpoint passerad utan nytt bevis |
| Väntar granskning | Pushad head, tester och skrivslut |
| Blockerad | Konkret saknad förutsättning och nästa handling |
| Frisläppt | Explicit scope-handoff; vid runtimebyte även verifierat återkallad lease/fence |

GitHub-tavlan är inte en teknisk lease. Att ändra ägarnamnet där återkallar
inte den tidigare körarens skrivrätt. Tystnad får aldrig automatiskt frigöra
filer. Högst en aktiv skrivuppgift per huvudägare och en påminnelse per missad
checkpoint; annars välj oberoende arbete. Codex stämmer av vid varje pass
och mottagen leverans. Samma GitHub-konto används av båda assistenterna:
en kommentar ensam attesterar inte runtimeidentitet.

## Minsta acceptans för molnframdrift

Detta är provkrav, **inte utförda prov**. Kontrollkontrakt och befintliga
säkerhetsförvillkor måste vara uppfyllda innan privilegierad koppling/prov.

| Prov | Obligatoriskt resultat |
|---|---|
| Molnstart | Ett avgränsat godkänt uppdrag startar utan PC, browser eller lokal process; betrodd run/attempt-kvittens |
| Mottagning | Samma task_id, attempt_id och godkända målversion i startkvitto, checkpoint och resultat |
| Dubblett | Två leveranser ger högst en aktiv skrivägare och ingen dubbel debitering/extern effekt |
| Avbrott | Beständig checkpoint återläses i ny körning, gammal writer nekas före övertagande |
| Uteblivet svar | Fast avtalad deadline markeras som okänd/blockerad; begränsat återförsök, aldrig evig väntan |
| Budget/åtkomst | Reservation före betalt steg inom gemensamma500kr/mån; saknad åtkomst eller okänt pris stoppar steget |
| Lärande | Källor är data, benchmark fryses före kandidat, regression avvisas; förbättring ändrar aldrig mandat eller säkerhetsregler |
| Leverans | Exakt commit/artefakt, verkliga tester, oberoende review, faktisk kostnad och versionsbundet Tobiasbeslut före produktion |

Nästa handling är att återfå faktisk kontakt med Claude och få C1-kvittot,
samt kartlägga en redan godkänd molntransport mot samma kontrollplan.
Inga nya scheman, plattformsbehörigheter, livepiloter, SQL-filer eller andra
exekverare införs i detta pass. API-nycklar får inte bli modell- eller Gitdata.
Utvecklingsplattformskostnad är okänd; inga kostnadsbesparingar påstås.
