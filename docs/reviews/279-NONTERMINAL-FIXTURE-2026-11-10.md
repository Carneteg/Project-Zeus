# 279/280: isolera återupptagbara uppdrag i självtest 226

Uppdatering efter låsgranskning: städningen avgränsas till Zeus kontrollarbetsyta
och omges av en verifierad underhållsgrind. Andra arbetsytor lämnas orörda.
[Låsfynd, rättning och samtidighetsbevis](718-LOCK-FENCES-2026-11-10.md).

Ägarbeställning: rätta båda kandidatmigrationernas självtest så att alla
icke-avslutade uppdrag neutraliseras före provet, behåll alla fall, ny PR och
grön CI samt nytt hashbundet driftbeslut. Bas main cfd867f. Intern verifiering.

Run19 42818456102 och run20 42818716596 stoppade före apply på 33/36.
Deras loggar sparade bara räknare och de saknar artefakter. Separat diagnostik
reproducerade de tre felraderna; se #143 kommentarer 6768237686/6768317716.
Ett godkänt, parkerat waiting_approval-kontrolluppdrag valdes före testbygget.
Testet neutraliserade enbart pending. Byggstarten fick därför ett kontroll-id;
två negativa byggstartprov blev följdfel. Funktionen som väljer kontrollarbete
och typvakten i byggstarten ändras inte av denna rättning.

I 226:s befintliga inre exception/rollbackblock i både 279 och 280:
slå av dispatch före fixturändringen och sätt Zeus kontrollarbetsytas pending,
claimed, running och waiting_approval till cancelled. Ingen rad raderas. Terminala completed,
failed, cancelled och done_test lämnas orörda. Hela fixturen återställs av det
befintliga rollbackblocket när självtestet returnerar, även vid fel.
Detta är ingen permanent rensning eller återstart av produktionsuppdrag.
De senare pending-stegen som ordnar testets egna syntetiska uppdrag behålls.

Alla 36 testnamn, assertions, negativa ägarvals-/byggstartprov och övriga
självtestfall är oförändrade. Runtimefunktionerna och SQL281 är oförändrade.
Den redan befintliga populationsregressionen körs efter både279 och280 och
utökas med samtliga åtta uppdragsstatusar. Alla36+23fall ska passera två gånger
med exakt samma testidentiteter och oförändrade public/Vault-fingerprints.
Tar man bort enbart den nya uppdragsisoleringen måste exakt de tre observerade
fallen åter bli röda (33/36). Den befintliga mutationen av verklig
kostnadsordning måste fortfarande bli röd: fixturen döljer inte ett felaktigt
modellval. Äldre leverantörs-/rollbackmutationer behålls också.

Återställningskedjan279→280→281 och281→280→279 regenereras och provas i lokal
nätverksisolerad Postgres16 mot den tidigare read-only produktionskatalogen.
Funktioner, ägare, ACL och index måste återställas exakt. Detta är lokal
isolerad provning, inte ett nytt Supabase-nativeprov. Den tidigare Supabase-
provgrenen är borttagen enligt ägarbeslut. Ingen ny betalgren skapas här.

Nya SQL-hashar finns i699.json och DRIFT_JA.json/foreslag_drift_ja med
godkand=false. De tidigare godkännandena bevaras som ersatta/historiska;
de får inte godkänna dessa nya SQL-bytes. Ingen merge eller drift beställdes
för de ännu okända hashvärdena. Före införande krävs nytt verkligt ägarja,
nativebevis enligt grinden, aktuellt CI, torrkörning, efterprov och advisors.
Kritisk risk: breda tillfälliga uppdragsuppdateringar kan ta lås. Inga
verkliga nycklar, modelltransporter, budgethöjningar eller produktionsprov.

Polymorphic-spåret hanteras separat i #717. Godkännandet är redan approved;
waiting_approval är parkeringen fram till nästa claim. Aktuell molnpaus
förhindrar återupptagningen. Ingen status eller inställning ändras här.
