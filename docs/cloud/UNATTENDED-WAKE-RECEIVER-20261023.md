# Obemannad molnväckning: mottagare

Status: granskningsklar komponent, inte verifierad obemannad drift.
Bas: `9c77871d0969cc37ec31b8c0781a4bb2ddeb34ae`.

## Leverans

- `zeus-cloud-run.yml` tar emot `repository_dispatch: zeus-work-available` utan ett tomt tidsschema.
- Ett separat tvåminutersjobb validerar GitHub-identitet och payload innan miljön `zeus-cloud` eller Supabase-hemligheten blir tillgänglig.
- Väckningen innehåller endast schema, UUID, könamn och ett högst tio minuter långt tidsfönster. Budget, capabilities, mål och andra auktoritetsfält nekas.
- Händelsen är bara en signal. Befintlig databasclaim, lease, fencing, kill switch och budgetgrind bestämmer fortfarande om något får köras.
- Manuell start finns kvar men är begränsad till ägaridentiteten.

## Verifiering

| Prov | Resultat |
|---|---|
| Normal och manuell admission | Grön |
| Fel repo, ref, workflow, commit, run eller event | Nekas |
| Fel avsändare, bot, ändrad action eller publik repo | Nekas |
| Extra auktoritetsfält, fel kö/schema/UUID | Nekas |
| För tidig, utgången eller för lång signal | Nekas |
| Överstor, ogiltig eller symlinkad eventfil | Nekas |
| Rå payload i felutskrift | Förekommer inte |
| Hemligheter i admissionjobbet | Inga |
| Mutation som tar bort avsändarkontrollerna | Testet blir rött (3 fel) |

Lokalt: `python -m unittest -v cloud.test_wake_admission` = 9/9 och
`py_compile` grönt.

## Kvar före verifierad obemannad worker

Det saknas fortfarande en serverbunden sändare som atomiskt reserverar en
väckning endast när ett körbart uppdrag finns, sparar `wake_id` och
dispatchkvitto, och hindrar dubblettdispatch. Den delen hör till befintlig
databas-/workerägare och ska återanvända global budget, lease och fencing.
Ingen SQL, Edge Function, secret, schemainstallation eller live-dispatch ingår
i denna komponent. Efter sändaren krävs avbrotts-/återstartsprovet i
`docs/cloud/ACCEPTANSPROV-OBEMANNAD.md`.
