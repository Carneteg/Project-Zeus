# MCP-kopplingar för agenterna (läsläge)

Införda 2026-11-23 på Tobias uttryckliga ja (se `AGARBESLUT.md`). Underlaget är analysen av
`supabase-community/supabase-mcp` (Apache-2.0) och `github/github-mcp-server` (MIT). Ingen kod från
projekten ligger i repot. Det här är bara inställningar som pekar på deras officiella fjärrservrar.

| Fil | Gäller | Servrar |
|---|---|---|
| `.mcp.json` | Claude Code i det här repot | `supabase-las`, `github-las` |
| `.cursor/mcp.json` | Cursor i det här repot | `supabase-las`, `github-las` |
| Codex | Codex läser MCP från `~/.codex/config.toml` på sin egen maskin, inte från repot | Se nedan |

## Vad kopplingarna får göra

- **supabase-las:** `read_only=true` gör att bara läsande SQL körs. `project_ref` låser kopplingen till
  Zeus eget projekt, och `features=database,docs,debugging` stänger av konton, funktioner, lagring och grenar.
  Inloggningen sker med OAuth i webbläsaren första gången. Ingen nyckel står i repot.
- **github-las:** `X-MCP-Readonly: true` gör att bara läsande verktyg finns. `X-MCP-Toolsets` begränsar till
  repos, issues, pull_requests och actions. `X-MCP-Lockdown` döljer innehåll från användare utan
  skrivrätt, men GitHub kallar det ett filter efter bästa förmåga, inte en säkerhetsgräns. Skyddet är
  läsläget och att token bara har läsrätt. Token läses från miljövariabeln `GITHUB_MCP_LASTOKEN` och
  skrivs aldrig in i repot.

Regeln "i drift bara SELECT" gäller som förut. Kopplingarna ger ingen ny rättighet: skrivning, merge och
drift går samma väg som tidigare (PR, CI, `zeus-drift-godkand`).

## Det som ägaren gör (en gång per maskin)

1. Skapa en *fine-grained* GitHub-token med enbart läsrätt (Contents, Issues, Pull requests, Actions:
   Read-only) för Carneteg/Project-Zeus och Carneteg/Mingle, och lägg den i miljövariabeln
   `GITHUB_MCP_LASTOKEN` där agenten körs. Aldrig i chatt eller repo.
2. Godkänn `supabase-las` vid första anslutningen (OAuth) med ett konto som når projektet.

Codex lägger samma två servrar i `~/.codex/config.toml`, med samma adress och samma headers.

## Inte infört

- **Zeus egna arbetare** (`agent_mcp_servers`, migration 022) lagrar bara en adress per server och kan inte
  bära en inloggning. Att ge molnarbetarna de här kopplingarna kräver en ändring i `cloud/`, som Codex äger.
- **e2b code-interpreter** är en ny betald leverantör och väntar på ägarens beslut om budget.
- **modelcontextprotocol/servers** behövs inte. Zeus har redan motsvarande.

## Projektmallen

`projektmall/.cursor/rules/kodkvalitet-js-ts.mdc` kommer från `PatrickJS/awesome-cursorrules` (CC0) och
följer med varje nytt projektrepo. Projektets `AGENTS.md` och `ORDER.md` gäller före regelfilen.
Tre rader i mallens `AGENTS.md` (regel 2 och 6) är omskrivna efter samma samlings
`rules/anti-sycophancy-code-discipline-cursorrules-prompt-file.mdc`, läst 2026-12-22: kontrollera att en funktion
finns, pröva kantfall och rapportera bara det som är kontrollerat.
Regler för Expo och React Native hör hemma i Mingles eget repo, inte i den gemensamma mallen.
