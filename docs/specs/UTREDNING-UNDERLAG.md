# Låst kodunderlag för mergeutredningar

Status 2026-11-09: byggt i testgren under #688 och #659, inte mergat eller driftsatt.
Ägarens instruktion att köra nästa rättning medger denna avgränsade byggfas;
#652 förblir öppet. Ingen produktionsändring eller betald modellprovning ingår.

## Problem och beteende

En mergeutredning kunde avsluta sin rapport utan tillgång till den kod/diff
som incidenten gällde. Rapportstatus och löst leveransmål behöver skiljas åt.
Workern tillhandahåller nu befintliga repo_lista/repo_las för en verifierad
merge_vakt-utredning. Saknad åtkomst avslutar en blockerad rapport utan modell-
anrop. Ofullständig läsning tvingar sista ÅTGÄRD till VÄNTA. Befintlig
incidenthantering behåller då incidenten öppen. Alla nya evidensposter anger
delivery_verified=false; läst kod är inte ett driftgodkännande.

## Behörighet och version

Databasen måste knyta aktiv task och exakt claimtid/försök/worker till aktivt
Zeus-workspace, pågående utredning, dess mergeincident och merge_rapportens
arende_id. Den startade molnkörningen måste matcha task, försök och GitHub run.
Måltext ensam ger aldrig åtkomst. Inga nya DB-rättigheter eller hemligheter införs.

Befintlig GitHub App begär endast contents/pull_requests/metadata read för
Carneteg/Project-Zeus. PR måste vara mergad vid incidentens exakta SHA. Kod
läses genom låsta träd och hashverifierade blobbar; diffens föreversion är
mergecommitens första förälder. Behörighet kontrolleras runt nätverksläsningar.
Hemliga sökvägar, symlänkar, binärdata, överstora eller trunkerade svar blockeras.
Kod/diff läggs under det befintligt maskerade innehall-fältet; events har endast
fast metadata. Generella projektrepon får inte läsa Carneteg via ordinarie läsare.

Terminal uppdatering kräver samma task, ägare, claimtid, försök, mål och aktiva
status samt en faktiskt matchad rad. Förlorad claim får varken avsluta nästa
körning eller avge falskt task_finished. Evidens fryses före terminalskrivningen.
Ordinarie feltrigger och budget-/modellrouting gäller fortsatt.

## Verifiering och kvarstående steg

Syntetiska tester täcker låst kod/diff, behörighetskedja, ändrad claim under
läsning och vid slutförande, felaktig mergekoppling, hashfel, saknat underlag,
falskt STÄNG, rapport kontra leverans och DB-triggerns försöksändring.
Fulla Python- och cloudsviter, webbkontroller, lokalt SQL-självtest och
Edge Function-kontroller ska redovisas med exakt PR-head i #688.

CI-/mandatbevis hämtas inte av denna läsare. Andra incidenttyper, schemaläggning,
modellval, köer och orkestrering ändras inte. Detta löser kodunderlaget, inte
hela incidentens godkännande. Före eventuell aktivering krävs återstående
#652-hantering, tillämplig granskning och gröna kontroller på exakt head.
Återställning före aktivering: stäng testgrenen/utkast-PR; ingen DB-återställning behövs.
