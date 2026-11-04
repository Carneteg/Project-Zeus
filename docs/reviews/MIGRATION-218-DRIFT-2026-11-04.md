# Migration 218 i drift (2026-11-04)

Tobias gav instruktionen ”kör nästa steg” efter Codex godkännande av #471. Codex tog migrationsoperatörsrollen och dokumenterade ensam driftägare på #471 före körning. Claude byggde migrationen; Codex granskade och installerade. Ingen ny kod eller säkerhetspolicy byggdes i detta pass.

## Versionskedja

| Bevis | Värde |
|---|---|
| PR | #471 |
| Granskad kodhead | `d8b8e8feaf26635a755f645a2f3b662b4e6f7dd5` |
| Sluthead | `ff87dcc185edb53ca254bb8f1385c525c81548da` |
| Sluthead jämfört med granskad | Endast samordningsdokument från main; kompletterat utlåtande på #471 före drift |
| Merge | `9329a372f07988735fc0eb6ba931153434c4c2d6` |
| Migrationsblob | `7acb6b261a43d63ff5cc2cc5ffabf8919ba6b983` |
| Sluthead-CI | Kontrakt 41797118635: fyra obligatoriska jobb success |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261104082334` |
| Namn | `218_exekverare_pa_begaran` |
| Installationstid | 2026-11-04 08:23:34 UTC (09:23:34 svensk tid) |

## Körtext och verifiering

Körtexten är följande rad, en radbrytning och den oförändrade migrationsfilen från merge-SHA ovan, inklusive filens sista radbrytning:

```sql
select set_config('zeus.drift_ja', '218 Tobias ja i chatten 2026-11-04; Codex operator', true);
```

| Kontroll | Utfall |
|---|---|
| Körtext md5, lokalt och lagrat | `464879b2dfc4e8048881e84f67ea3488` |
| Körtext sha256, lokalt | `fd3580b26039139eb6d7fa74fcde4a28fe4ed07889e73ca897fe3a1af96dd023` |
| Exakt SQL-jämförelse | `array_to_string(statements, E'\\n') = körtext`: true |
| Torrkörning | BEGIN → migration → självtest 7/7 → ROLLBACK |
| Rollback bekräftad | `to_regclass('public.zeus_exekverare_matt')`: null efter torrprovet |
| Installation | `apply_migration`: success |
| Självtest i drift | `zeus_selftest_exekverare_218`: 7/7 |
| Regressionsprov i drift | `zeus_selftest_larm_217`: 8/8 |
| DDL-vakt | På, `evtenabled=O`; 38 loggrader med driftmarkör, 0 utanför flödet |
| Hälsoprovets cron | Jobb 28, `zeus-exekverare-prov`, `*/10 * * * *`, active=true |
| Schemalagda prov | 08:30:00 och 08:40:00 UTC: cron runid 18349/18373 succeeded; båda prov med hinder=null, försummat=false, nästa uppdrag/bygge=null |
| Första manuella prov | 08:25:57 UTC: hinder=null, försummat=false, nästa uppdrag/bygge=null |
| Bytesdag | 2026-11-05 i Europe/Stockholm |
| Historik | 0 dygn före bytesdagen med nytt exekverarläge |

CI:s databaslogg på den granskade koden visade dessutom ACL 36/36 och historikfixtur med/utan pågående molnkörning, oförändrade riktiga dygnsrader. Driftproven ovan är egna körningar i produktionsdatabasen.

## Advisors före och efter

| Rapport | Före | Efter |
|---|---:|---:|
| RLS enabled, no policy (INFO) | 13 | 13 |
| Security ERROR | 0 | 0 |
| Authenticated security-definer executable (WARN) | 131 | 132 |
| Leaked password protection (WARN) | 1 | 1 |
| Performance: unindexed FK (INFO) | 117 | 117 |
| Performance: unused index (INFO) | 14 | 14 |
| Performance: auth connections (INFO) | 1 | 1 |

Den enda nytillkomna säkerhetsvarningen gäller `public.zeus_exekverare_dygn_lage(p_fran date)`. Läsfunktionen behövs av security-invoker-vyn och kontrollerar behörighet via den privata `_vid`-funktionen. `_vid` är inte exekverbar av app-roller. Ingen annan ny security- eller performance-avvikelse observerades. Varningen är dokumenterad, inte undanröjd.

## Vad som återstår

- Första avslutade dygnet enligt det nya måttet kan observeras efter 2026-11-06 00:00 svensk tid. Ingen dygnslogg eller 14-dygnsstabilitet påstås vara verifierad ännu.
- Kvitto-PR #477 uppdaterar även KARTA.migration till 218 och den byggda v3-sidan; CI och oberoende granskning krävs på rättningens sluthead före merge. Ingen ny migration behövs.
- Ingen modellstart, budgethöjning, projektaktivering eller pilotstart utfördes.

## Samordningsavvikelse och rättning

Claude dokumenterade på #471 att ett parallellt installationsförsök gjordes innan operatörskommentaren uppmärksammades. Databasens spärr nekade det med `zeus_spärr: bytesdagen sätts bara av migration 218`; ingen andra migrationsrad registrerades. Codex förblir operatör för den lyckade installationen. [Claudes kontroll och händelsebeskrivning](https://github.com/Carneteg/Project-Zeus/pull/471#issuecomment-6626219046).

Claudes oberoende granskning av kvitto-PR #477 hittade K1: statusen visade 218 men kartan 217. Rättningen sätter KARTA.migration till 218 och kör `node sites-admin/build.mjs`. Lokalt passerade `test-v3-karta.cjs`, `test-v3-drift.cjs` och `build.mjs --check`. Den genererade v3-filens Git-blob `c8a4dff3c2a4ad09cfc59b2b1b4febd0faf424c3` är identisk mellan lokal Node-byggning och uppladdat innehåll. Ny exakt-head-CI och Claudes omgranskning återstår vid rättningens inlämning.

## Kostnad och modeller

| Post | Status |
|---|---|
| Byggare | Claude (föregående byggpass) |
| Granskare och migrationsoperatör | Codex |
| Nya betalda modell-/API-prov | Inga |
| Reserverad ny modellbudget | Ingen |
| Chatt, CI och driftplattform | Faktisk kostnad okänd |
