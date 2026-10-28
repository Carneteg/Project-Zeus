# Zeus: kontrollerad självlärning

Status: prototyp, read-only. Ingen automatisk ändring av kod, regler, budget eller drift.

## Mål

Zeus ska samla erfarenheter och föreslå förbättringar utan att själv ändra produktionssystemet. Användaren får en kort sammanfattning; teknisk kontext bevaras för AI:n och granskningen.

## Livscykel

observation -> lärdom -> förslag -> eval -> beslut -> antagen/avvisad -> rollback

## Observation

En observation beskriver ett faktiskt utfall: källa, tidpunkt, uppgiftstyp, resultat, kostnad, tidsåtgång, användarfeedback samt säkerhets- och policyutfall. Observationer är fakta och får inte innehålla hemligheter eller tokens.

## Lärdom

En lärdom innehåller påstående, evidensreferenser, konfidens, motexempel eller osäkerhet, berörda evalueringsfall samt skapad och uppdaterad tid. Den får inte ensam ändra produktion.

## Förslag

Ett förslag innehåller hypotes, förväntad förbättring, risker, baseline, evalueringsplan, kostnadsgräns och rollback-plan.

## Eval

Förslaget körs först mot fasta evalueringsfall och jämförs med baseline. Resultatet visar förbättringar, försämringar, täckning, kostnad och säkerhetsgrindar. Ett förslag får inte antas om säkerhetsgrind eller kostnadsgräns fallerar.

## Beslut och rollback

Statusar: `foreslaget`, `under_eval`, `godkant`, `avvisat`, `parkerat`, `aterstallt`. Första fasen kräver mänskligt godkännande. Ett godkänt förslag måste ha version och verifierad rollback.

## Användarsvar

Användarläget visar slutsats i 1–3 meningar, vad som föreslås och nästa beslut. Teknisk evidens och evaldetaljer finns separat.

## Säkerhetsgrindar

- read-only i prototypfasen;
- inga produktionskod-, regel-, budget- eller driftändringar;
- samma kostnadstak och nödstopp som övriga molnkörningar;
- inga hemligheter i observationer eller lärdomar;
- varje antagen förändring kan återställas.

## Nästa implementation

1. Versionshanterat observationsformat.
2. Deterministiska evalexempel utan backendändring.
3. Read-only sammanfattning.
4. Förslag och beslut som dokument-/testdata.
5. Granskning av kostnad, säkerhet och rollback före aktivering.
