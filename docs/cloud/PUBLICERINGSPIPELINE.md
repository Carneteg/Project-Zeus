# Publicering till beständig previewregistrering

Status2026-10-20: omonterad komponent, inte workflow eller aktivering.
`cloud/publication_pipeline.py:publish_and_register` binder ihop befintliga
adaptrar utan att köra genererad kod. Den nya komponenten ändrar inga grindar.

| Ordning | Betrott steg | Bevis / stopp |
|---|---|---|
|1|Kontrollera original-build/task/run/attempt samt aktuell workflowägare|Identitet kommer från kontrollplanet, aldrig manifestet|
|2|Befintlig publish-controller validerar snapshot, manifest och testresultat|Fel checksumma, commit eller attempt stoppar före push|
|3|Sista databasgrind, create-only GitRemote och auktoritativ fjärravstämning|Ingen befintlig ref får ändras; oklart svar är Pending|
|4|Beständigt publiceringskvitto|Ingen deploymentläsning före bekräftat kvitto|
|5|Fenced checkpointläsning|Checkpointens trusted/publication måste matcha den publicerade committen och refen|
|6|Vercelmetadata, CAS-pin, auktoritativ omläsning och metadataomkontroll|Ingen ny adress väljs efter sparad pin eller förlorad kvittens|
|7|Separat autentiserad metadata och hemlighetsfri produkt-GET; registrera|Resultatets stage är preview_registered, aldrig completed|

Originalbyggets run/attempt följer alltid med. Den aktuella ägarens
owner_run_id/owner_attempt används enbart till deploymentleasen. Registrering
är skild från verifieringsjobbet i135 och från samtliga låsta projektkrav.
Återhämtning av ett publicerat men oregistrerat bygge kan fortsätta separat
via `recover_preview.recover_one` om processen försvinner.

## Verifiering

14 nya integrationsfall använder verkliga temporära Gitrepon, bundles,
snapshotvalidering och create-only push mot lokalt bare-repo. Befintliga
CloudRPC, GitRemote, publish, checkpoint, lookup och observer körs tillsammans.
Gitnätanrop omdirigeras uttryckligen i testet till den lokala fjärren;
PostgREST och Vercel/produkt-HTTP simuleras. Alla nycklar är syntetiska.
Ingen genererad testkod exekveras och inga riktiga integrationer påstås provade.

Fall: projekt och Zeus med reviewed allowed_paths, fel originalidentitet,
fel aktuell ägare, återspelad attempt, fel testcommit, återkallad sista grind,
förlorad Git-/publicerings-/pin-/registreringskvittens, återstart utan andra
pushen, annan checkpointcommit, tillfällig låskonflikt och fel Vercelcommit.
Nycklar kontrolleras separat i Git-, DB-, metadata- och produkttransporten.

Kör: `python -m unittest cloud.test_publication_pipeline -v`.
Exakt kod/testhash, totalsvit, oberoende läsgranskning och ny CI sparas i PR.

## Återstående förutsättningar

- En betrodd loader ska binda build-ID, typ/slug, policy och ursprunglig
  run/attempt till databasen före publicering. Ett syntaktiskt giltigt men
  felaktigt build-ID upptäcks först vid checkpointläsning efter publicering.
- Den producerande agent-/testkörningens autentiserade proveniens, rätt
  run/attempt och artefaktdigest ska verifieras av workflowen. Denna komponent
  autentiserar inte ett godtyckligt JSON-testresultats ursprung.
- Tre isolerade jobb, smal runtimeåtkomst, faktisk Git/Vercelåtkomst,
  136installation och acceptansprovet återstår. Här finns ingen CLI, miljö-
  eller Vaultladdning och inget nytt schema.
- Vercel403 i Codexanslutningen bevisar inte att Zeus sparade nyckel är fel.
  Be inte om redan sparade nycklar; prova via granskad runtimeväg när den finns.

Komponenten är ett steg mot M4 i planen, inte en färdig obemannad byggkedja.

## Oberoende komponentreview

Separat Codex-läsgranskare `review_publication_pipeline` läste implementationen,
14-fallssviten och SQL136:s record-shape; körde samtliga14 fall och godkände utan
blockerande fynd. Ingen fil ändrades av granskaren. Claude-områdesreview återstår.

| Fil | Granskad SHA256 |
|---|---|
| cloud/publication_pipeline.py |1b98721432724c0e517e731e40ca2640337ff1ee48956a09f73ce9c7a207706d|
| cloud/test_publication_pipeline.py |8d31e706c38cbc89abbfde7c3e05c1cb31e9d63ed10579fb6f85cc7da41132b5|

Granskningsbeviset gäller en komponent med simulerad DB/HTTP. Det ersätter inte
verifiering av betrodd loader, jobbkällor, riktiga integrationer eller aktivering.
