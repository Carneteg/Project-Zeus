# Verifiera molnets verkliga mergekedja inför 143

390 och 376 sparar orderkvitton och exakt slutlig merge. Den ordinarie V5-byggaren sparar dem efter GitHubs faktiska merge i projektets eget repo. 143:s äldre arbetsväg aktiveras däremot av ett pågående projektbyggsuppdrag som själv granskar och publicerar. För en release som redan ligger i molnet behövs en separat exekveringsväg innan 143 kan attestera samma leverans.

Den första läsporten kontrollerar att GitHubs repoid, varje PR:s bas och head, dess verkliga merge-SHA och squash-mergens enda förälder stämmer mot 390:s samtliga kvitton. En enda sammanhängande kedja måste sluta i registrerad release-SHA. Läsporten använder repots befintliga GitHub App med läsrätt för just projektets repo. Den gör inga skrivande repoanrop. Om GitHub squashade mot en senare bas än ordern läste lämnar porten kedjan obevisad.

```sh
python3 scripts/projekt_publiceringsbevis.py --underlag /path/to/390-case-underlag.json
python3 -m unittest cloud.test_projekt_publiceringsbevis
```

Arbetsbeskrivningen i det första kommandot förutsätter behörighet att använda produktionens uppgifter. Proven ersätter all extern transport och skapar inga credentials. Outputen `publication_chain_observed` är GitHubs revisionsbevis. `project_requirements_verified` är alltid falskt.

För full leverans måste en ny riktig aktör i ordinarie kö fortfarande granska produktens krav och koden på exakt release, med verifierad arbetsidentitet skild från de faktiska byggarna, och en aktiv claim knuten till samma projekt. Eventuella tillägg, blockerande fynd, kravversion, pilot, stopp och publiceringsmandat prövas på nytt vid 143. Återanvänd `zeus_granskning_spara` och 143:s frysning och verifiering först när den särskilda exekveringsvägen och riktiga oberoende är visade. Den verifierade GitHub-historiken kan användas som externt underlag för kvitto, utan att upprepa den tidigare pushen.

[143:s frysning](https://github.com/Carneteg/Project-Zeus/blob/main/supabase/migrations/143_projekt_tillagg.sql#L1042) · [V5:s merge och 376-kvitto](https://github.com/Carneteg/Project-Zeus/blob/main/cloud/projektpr.py#L965) · [394:s arbetskvittens](https://github.com/Carneteg/Project-Zeus/pull/1233)
