# claude-github-tyst-omstart-20261223

**Mål:** Zeus startar själv om en byggorder som stannade för att GitHub inte svarade före start.

**Gren:** `claude/project-thread-8njj7w`

**Gjort**

- `cloud/github_app.py`: `GitHubSvaradeInte` när uppslaget av installationen är obesvarat även efter #1740:s omförsök.
- `cloud/projektpr.py`: felet före start blir `Bygget stoppades: GitHub svarade inte före start (tillfälligt fel)`.
  Databasens befintliga regler gör resten: `zeus_tillfalligt_fel` känner igen "tillfälligt", `zeus_uppdrag_forsok_guard`
  lägger uppdraget som väntande i 30 s, och molnets svep startar samma order i en ny körning. Taket är
  `exekverare.omforsok` (1 i drift). Andra stoppet går till felkön som förut.
- Prov: enhetsprov i `cloud/` och ett G0-fall som kör stopp, omstart och andra stoppet mot den riktiga databasen.

**Avgränsning:** tystnad när nyckeln utfärdas (POST) eller vid publiceringen körs inte om. Det första för att ett
tappat svar kan lämna en giltig nyckel, det andra för att hela bygget skulle betalas en gång till.

**Nästa steg:** Tobias ja till merge. Efter merge: läs `task_retry_scheduled` i `agent_events` vid nästa stopp.

**Hinder:** inga.
