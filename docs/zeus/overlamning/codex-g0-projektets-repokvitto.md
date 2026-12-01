# G0 från Proceed till projektets läskvitto

Det här provet återanvänder exakt projekt, låst mandat och simulerat Proceed från #1231. En nätverksisolerad PostgreSQL 16-klon kör 383 på exakt #1187. GitHubs svar kommer från en lokal adapter som använder Git för repo, träd, commit och filinnehåll. Ordinarie repo- och planeringsfunktioner, provisioneraren och workerns läskvitto körs på riktigt i testet.

- **Repo först.** Den godkända baslinjen får sitt privata repo och samma commit går genom det riktiga planeringsuppdragets claim, fildata och lagrade läskvitto. Ingen Vercel- eller byggplats skapas före planbeslut.
- **Planeringen hinner före.** Det obundna plansvaret får ett ordinarie förslag och nekas av källgrinden. Efter repot körs den ordinarie omtagshjälpen, den gamla planen och frågan ersätts och ett nytt uppdrag läser rätt commit. Ett omstartat svep ska ge varken ny beställning eller ny fråga.
- **Återställning.** Återställningen ger det tidigare schemat i provklonen och lämnar de versionsbundna händelserna och underlagen.

Modellens plansvar och GitHub-adaptern är syntetiska. Modellkvalitet, ägarens faktiska planbeslut och övriga bygg- och driftsteg återstår.

[Baslinjeprovet #1231](https://github.com/Carneteg/Project-Zeus/pull/1231) · [X6 #1187](https://github.com/Carneteg/Project-Zeus/pull/1187)
