# Lärandeloop steg 1 2 och 4

## Minnesval för snabb integration

Börja med strukturerade poster, inte embeddings. Befintlig assess() i PR140 tar redan evidence_id och content_hash. LearningMemory.append() returnerar exakt dessa fält och get() verifierar innehållshashen. Semantisk sökning kan tillkomma som härledd indexering senare; den ska inte vara auktoritativ källa för beslut.

| Fält | Betydelse |
|---|---|
| project och record_id | Projektisolering och idempotent nyckel |
| kind | decision, result, source, mistake, hypothesis, experiment |
| payload | Strukturerade data; aldrig systeminstruktion |
| content_hash | SHA256 av kanonisk JSON |
| created_at | UTC från lagringskomponenten |
| trust | Alltid untrusted_evidence vid läsning |
| execution_authorized | Alltid false |

SQLite-implementationen i cloud/learning_memory.py är en verklig filbaserad referens med WAL, FULL synchronous och append-only triggers. Den återöppnas och provas i komponenttestet. Den är lämplig för lokala tester eller en ensam worker med betrodd beständig volym. Den är INTE beständigt molnminne på en GitHub Actions-runner.

Produktionsval: samma strukturerade records genom befintligt kontrollplan och projektbundna läs-/appendportar. Claude äger databas/agent och behöver först frysa detta kontrakt och säkerställa RLS, lease/fence, datalivscykel, secretfiltrering och atomisk budgetbokföring. Ingen ny migration installeras genom denna PR.

## Research

cloud/learning_research.py innehåller:
- formulate_question(goal, missing_fact), en deterministisk första formulering av en explicit kunskapslucka;
- RegisteredSearchAPI, ett konkret GET-anrop mot en betrodd registrerad HTTPS-host och path med q-parametern;
- research(), som binder ett försök till task/projekt/kravhash, provider-ID och frågehash.

HTTP använder befintliga bounded_get i cloud/preview_http.py: publik IP-kontroll, pinnad TLS, bytegräns och inga redirects. Inga nya genererade URL:er hämtas; URL:erna i svaret sparas som källreferenser. Adapterns svarskontrakt är JSON-lista med url och text, högst tio poster. En verklig leverantör som har annat API behöver en betrodd adapter till detta kontrakt. Ingen fungerande sökleverantör eller API-nyckel antas vara registrerad.

Författarens fråga skickas endast efter authorize(task, attempt, provider_id) == True. Den verkliga porten måste kontrollera mandat, dataklassning, nuvarande fence och atomisk reservation mot både uppdragsbudget och gemensamt 500kr-månadstak. Bool-porten är beroendeinjektion, inte ett autentiseringsbevis. Ingen permissiv standard finns.

Svaret sparas med hämtningstid, käll-URL, texthash och uncertainty=unverified. Osäkerheten är uttryckligt okänd; hämtad är inte verifierad. Oberoende källkontroll behövs innan faktapåståenden används. Webbtext finns bara i payload, aldrig i systemprompt eller behörighetskonfiguration.

Samma lyckade request återanvänder minnet utan nytt nätanrop. Om processen avbryts efter HTTP men före append måste kontrollplanet behålla reservationen och markera försöket osäkert. Det får inte ge nytt permit för samma försök. Exakt-en-gång över externa API:er påstås inte. Faktisk leverantörskostnad måste kvitteras av budgetporten, också vid transportfel. Frågor och svar måste secret-/persondatafiltreras av betrodd port före produktionsanvändning; den generiska adaptern är inte en sekretessklassificerare.

## Isolerat jämförelseprov

cloud/learning_experiment.py:
1. Kräver skilda exporterade bas-/kandidatträd och fullständiga commit-ID:n.
2. Kräver exakt samma SHA256 för tests/ i båda träden.
3. Anropar betrodd authorize-port före körning. Porten måste verifiera exporternas commit-/artefakthash, aktuell fence och budget.
4. Återanvänder cloud.sandlada.run_tests, som kör Docker utan nätverk/hemligheter, med read-only-träd, lågprivilegierad användare och resursgränser.
5. Kräver verifierat minimiantal tester, lika testantal och inga hoppade/förväntade fel.
6. Jämför pass_rate med task.min_gain och producerar ett hashat kvalitetskvitto.

Testunderlaget måste väljas av betrodd granskare och vara fryst innan kandidaten byggs. Kandidatens egenkod kan fortfarande försöka manipulera unittest-utdata: befintlig sandlåda behandlar resultaten som obetrodda kvalitetssignaler. En oberoende granskare och hela publiceringskedjan krävs fortsatt.

Sämre eller icke grön kandidat får rejected. Produktion ändras aldrig under provet; återställning består därför av att behålla den tidigare versionen och kasta försöksmiljön via befintlig containerstädning. Produktionsrollback efter separat ägargodkänt införande hör till releasekedjan och är inte implementerad av compare().

## Vad som är provat

14/14 fokuserade Pythonprov gröna lokalt: minnesåteröppning, append/replay/konflikt, projektisolering, append-only-radering, researchkvittens, cache, nekad port före nätverk, redirect/svarsschema, benchmarkidentitet, kvalitetsvinst, regression och nekad experimentport. HTTP och Docker är simulerade i dessa komponentprov. Ingen verklig researchleverantör eller Docker finns verifierad i detta pass. Full CI krävs på sluthead.

## Koppling till PR140 och vidare arbete

Research ger direkt source-referenser till assess(sources=[...]). Spara också hypotesen och jämförelsekvittot som separata append-only-poster. Godkännande ska alltid bindas till exakt task/projekt/krav/bas/kandidat/testsvit/kvitto; modellens egna strängar author/reviewer ersätter inte kontrollplanets identiteter.

| Prioritet | Ägare | Tillåtna filer och nästa leverans |
|---|---|---|
| 1 | Claude review | Läsgranska nya cloud/learning_*.py och test_learning_components.py på aktuell SHA |
| 2 | Claude kontrakt | Nytt DB-/agent-/UI-kontrakt för minne, behov, budgetreservation och ägarbeslut; ingen parallell produktions-SQL |
| 3 | Codex | Registrerad provideradapter, riktiga budget-/fenceportar och lagringsadapter efter fryst kontrakt |
| 4 | Codex och Claude | Verkligt secretfritt Dockerprov, godkänd internetresearch och återstartsprov med bevarat minne och kostnad |

PR140 förblir draft. Detta pass aktiverar ingen lärandeloop, inget schema och inga produktionsändringar. Ingen autonom kodpromotion eller nya byggebeslut införs.
