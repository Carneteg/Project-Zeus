# Migration 221 i drift (2026-11-05)

Tobias skrev i chatten 2026-11-05: ”ja merga 519 och 521 och kör 221”. 221 ger Kommandobryggan byggagenternas aktivitet ur GitHub (Codex, Claude Code, Kimi-koordinatorn, Zeus byggare): tabellen `zeus_agent_pr`, rapporteringen `zeus_agent_pr_rapportera(jsonb)` (bara service_role) och vyn `zeus_agent_aktivitet` (security invoker, bara ägaren ser rader).

## Versionskedja

| Bevis | Värde |
|---|---|
| PR | #521 |
| Sluthead | `97bc79e` (CI: alla sex kontroller gröna, main inmergad) |
| Merge | `fcbe700` |
| Migrationsblob | `dc0e3736de2279b6460754e316c713fc1b32a42b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261105071337` |
| Namn | `221_agentaktivitet` |
| Installationstid | 2026-11-05 07:13:37 UTC (08:13:37 svensk tid) |

## Körtext och verifiering

Körtexten är följande rad, en radbrytning och den oförändrade migrationsfilen från merge-SHA ovan, inklusive filens sista radbrytning:

```sql
select set_config('zeus.drift_ja', '221 Tobias i chatten 2026-11-05: ja merga 519 och 521 och kör 221', true);
```

| Kontroll | Utfall |
|---|---|
| Körtext md5, lokalt och lagrat | `6b61153551b788094c481a40526672a3` |
| Körtext sha256, lokalt | `2cda28e58629a4b3fbaa8e4b75f426eeedb8c9f4a14075be270a7c0975b2c603` |
| Torrkörning (samma fil som på main) | självtest 5/5 → avslutande exception (rollback) |
| Rollback bekräftad | `to_regclass('public.zeus_agent_pr')`, vyn och funktionen: null efter torrprovet |
| Första installationsförsöket 07:06 | avbrutet av Supabase-kopplingens säkerhetsfråga (`drop policy if exists`) utan svar inom tidsgränsen; kontrollerat efteråt: ingen tabell, ingen migrationsrad |
| Installation 07:13 | `apply_migration`: success (Tobias vid skärmen) |
| Självtest i drift | `zeus_selftest_agentaktivitet_221`: 5/5 |
| DDL-vakt | 8 loggrader med driftmarkören, 0 utanför flödet |
| Rader i `zeus_agent_pr` vid installation | 0 (fylls av workflowet var tionde minut) |

## Advisors före och efter

| Rapport | Före | Efter |
|---|---:|---:|
| RLS enabled, no policy (INFO) | 13 | 13 |
| Security ERROR | 0 | 0 |
| Authenticated security-definer executable (WARN) | 132 | 132 |
| Leaked password protection (WARN) | 1 | 1 |

Inga fynd för de nya objekten. Performance-rapporten kördes inte om.

## Kvar

- Bekräfta att `.github/workflows/zeus-agentaktivitet.yml` rapporterar (första körningen efter installationen) och att vyn får rader.
- Cockpitens noder för byggagenterna (egen PR).
- Ägaren: kontrollera i GitHub att environment `zeus-cloud` bara tillåter main.
