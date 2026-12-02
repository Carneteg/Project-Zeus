# F1 för ett låst externt repo

`cloud.repo_aterbruk.PinnedReader.pin()` kontrollerar GitHubs numeriska repo-ID, full commit och den faktiska trädreferensen i commitens metadata. Trädsvaret måste gälla samma Git-tree SHA och innehålla ett komplett index. Källkvittot innehåller SHA-256 över trädradernas sökväg, typ, läge och objekt-SHA i deterministisk ordning. Både en omflyttad standardgren och en annan ordning i GitHubs trädsvar kan därför hanteras utan att byta källa.

`inventory()` lämnar filvägar och kandidatlistor för tester, beroenden och licensdokument från indexet. Listade licensdokument är underlag för #671:s ordinarie filspecifika licenskontroll. Överkanten per lista redovisas med antal och avkortningsflagga. Innehåll, länkade filer, undermoduler och namn som matchar läsarens sekretessfilter lämnas utanför inventeringssvaren.

Behåll `inventory()["source"]` som det låsta underlagets JSON. Vid nytt försök läser samma befintliga GitHub GET-port exakt det sparade repo-ID:t, commiten och trädet.

```python
reader = PinnedReader(github_link(url), get)
initial = reader.pin().inventory()

locked = SourceLock(**initial["source"])
replayed = PinnedReader(github_link(url), get).pin(expected=locked).inventory()
```

Vid ändrat repo-ID stannar omspel före commitläsning. Ett avkortat träd, en avvikande trädreferens eller ändrat filträd under uppgivet träd-ID lämnar ingen färdig inventering. Varje försök börjar med tomt läsminne. Det skyddar mot återanvändning av tidigare data efter ett nekat omspel.

Resultatet gäller extern återbruksbedömning. Import av ett ägarprojekt använder den befintliga projektbundna läsaren i 237/250/330 med databasens registrerade repo-ID, rätt installation och eget beslut. Ett källkvitto godkänner varken licens, kostnad eller integration.

```sh
python3 -m unittest cloud.test_repo_aterbruk -v
```

Replayprovet bygger två riktiga Gitobjekt och flyttar standardgrenen i en temporär fixtur. GitHub-transporten ersätts lokalt. Negativa prov kontrollerar repo-ID-byte, trädbyte, avkortning, ändrade rader under samma träd-ID och fel källtyp utan innehållsanrop. Källkod från en kandidat körs aldrig i provet.

[#671](https://github.com/Carneteg/Project-Zeus/issues/671) · [#672](https://github.com/Carneteg/Project-Zeus/pull/672) · [#1241](https://github.com/Carneteg/Project-Zeus/issues/1241)
