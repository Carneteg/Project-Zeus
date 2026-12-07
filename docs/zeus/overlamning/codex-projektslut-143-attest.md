# Verifiera molnets verkliga mergekedja inför 143

390 och 376 sparar orderkvitton och exakt slutlig merge. Den ordinarie V5-byggaren sparar dem efter GitHubs faktiska merge i projektets eget repo. 143:s äldre arbetsväg aktiveras däremot av ett pågående projektbyggsuppdrag som själv granskar och publicerar. För en release som redan ligger i molnet behövs en separat exekveringsväg innan 143 kan attestera samma leverans.

Den första läsporten kontrollerar att GitHubs repoid, varje PR:s bas och head, dess verkliga merge-SHA och squash-mergens enda förälder stämmer mot 390:s samtliga kvitton. En enda sammanhängande kedja måste sluta i registrerad release-SHA. Läsporten använder repots befintliga GitHub App med läsrätt för just projektets repo. Den gör inga skrivande repoanrop. Om GitHub squashade mot en senare bas än ordern läste lämnar porten kedjan obevisad.

```sh
python3 scripts/projekt_publiceringsbevis.py --underlag /path/to/390-case-underlag.json
python3 scripts/projekt_publiceringsbevis.py --underlag /path/to/390-case-underlag.json --kodunderlag
python3 -m unittest cloud.test_projekt_publiceringsbevis
```

Båda CLI-anropen förutsätter befintlig behörighet att läsa det registrerade projektets repo. Proven använder lokala Git-objekt och ersätter all extern transport. Resultatet `publication_chain_observed` är GitHubs revisionsbevis. `project_requirements_verified` är alltid falskt.

`--kodunderlag` läser GitHubs jämförelse mellan första orderns bas och slutreleasen. Det stämmer av jämförelsens bas, commitordning och fillista mot hela Git-träd med kontrollerade objekt-ID:n. `net_changes` visar skillnaderna vid release, `order_changes` visar varje orders skillnad och `intermediate_only_paths` visar vilka ändrade sökvägar som återställdes helt före release. Ändringar innehåller mode och objekt-ID före och efter. Den ordinarie projektspecifika läsvägen används sedan för själva filinnehållet. [GitHubs jämförelse-API](https://docs.github.com/en/rest/commits/commits#compare-two-commits)

Om en lista är avkortad eller identiteten avviker returnerar tillvalet en felkod och lämnar `code_review_input` tomt. En redan verifierad publiceringskedja finns kvar i samma svar. CLI-anropet utan flaggan fortsätter ge grundbeviset med samma anrop och svarsformat. Kodunderlaget är indata till en framtida fristående granskning.

För full leverans måste en ny riktig aktör i ordinarie kö fortfarande granska produktens krav och koden på exakt release, med verifierad arbetsidentitet skild från de faktiska byggarna, och en aktiv claim knuten till samma projekt. Eventuella tillägg, blockerande fynd, kravversion, pilot, stopp och publiceringsmandat prövas på nytt vid 143. Återanvänd `zeus_granskning_spara` och 143:s frysning och verifiering först när den särskilda exekveringsvägen och riktiga oberoende är visade. Den verifierade GitHub-historiken kan användas som externt underlag för kvitto, utan att upprepa den tidigare pushen.

[143:s frysning](https://github.com/Carneteg/Project-Zeus/blob/main/supabase/migrations/143_projekt_tillagg.sql#L1042) · [V5:s merge och 376-kvitto](https://github.com/Carneteg/Project-Zeus/blob/main/cloud/projektpr.py#L965) · [394:s arbetskvittens](https://github.com/Carneteg/Project-Zeus/pull/1233)

Den 4 december integrerades den granskade #1233-revisionen `fd37fdd28da82576925c2b0a1b0454c8a530f8ec`, inklusive huvudgrenens mergade #1222 och budgetprovets rättning #1299. Alla fyra sakfiler i denna PR är byteidentiska med tidigare granskade `b0569a0328160b0ad769c1c8a7edac1ea63c8fee`; endast denna överlämning kompletteras. Den egna reservationen sammanfördes utan konflikt. 48 riktade Pythonprov passerar lokalt. Ingen migration, aktivering, produktionsskrivning eller publicering ingår. Basen behålls på #1233 tills föregångaren är verifierat mergad. Fristående granskning och obligatorisk grön CI ska gälla den nya exakta revisionen före merge.
