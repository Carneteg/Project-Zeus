# Projektfiler och gemensam AI-kontext

## Resultat

Varje projekt får privata filer med stabila referenser. Ett projektuppdrag läser de filer som Tobias markerat för AI och lägger samma avgränsade kontext framför Växeln. Modellvalet kan därför bytas eller eskaleras utan att Claude, GPT, Kimi eller Mistral får olika projektunderlag.

## Gränser

- Bucket: `zeus-projektfiler`, privat.
- Format: txt, md, pdf och docx.
- Storlek: högst 10 MB per fil.
- Högst fem aktiva AI-filer per projekt.
- Högst 80 000 extraherade tecken per uppdrag.
- Sökväg: `<project_uuid>/<file_uuid>/<säkert_filnamn>`.
- Filreferens: `zeus://projekt/<project_uuid>/fil/<file_uuid>`.
- Byggreferens: `zeus://projekt/<project_uuid>/bygge/<commit|ej-pushat>`.
- Varje filversion binds med SHA-256. Workern verifierar bytes efter hämtning.
- Hela fil- och byggmanifestet får en digest som binds till checkpoints och skickas till både byggare och granskare.

Om en vald fil saknas, inte kan extraheras, har ändrade bytes eller bryter en gräns stoppas uppdraget före modellanropet. Filinnehåll serialiseras som JSON-data innanför en digestbunden gräns och får inte styra agenten.

## Dashboard

Projektets detaljsida har flerfilsuppladdning, anteckning, stabila referenser, senaste byggreferens och ett val per fil för om den ska ingå i AI-uppdrag. Inga publika fil-URL:er skapas.

Borttagning är tvåfasig och kan återupptas efter tappade svar: filen avaktiveras först, objektet tas bort med Storage API och metadata raderas först när databasen verifierat att objektet är borta. Ett projekt med kvarvarande filer nekas radering (avsiktlig FK RESTRICT).

## Rensning 2026-10-25

Produktionsdata återställdes till noll projekt, idéer, projektbyggen, mandat och projektkopplade uppdrag. Historisk kostnads- och revisionsdata behölls men kopplades loss från projekten. Fem äldre objekt i `zeus-ideunderlag` saknar nu metadata; de måste tas bort med Supabase Storage API, aldrig genom SQL mot `storage.objects`.

## Driftsättning

Ändringen ligger bakom migration 162 och ska granskas innan produktionsmigration eller Sites-publicering. Ordning: migration, worker, Kommandobryggan, därefter ett pilotprojekt med en ofarlig txt-fil och verifiering av promptkvittot i två olika modellvägar.
