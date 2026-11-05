# Migration 223 i drift (2026-11-05)

Tobias svarade ja i beslutskön 2026-11-05 11:12 UTC (fråga `4a5c235b`, "Installera migration 223"), efter att i chatten ha skrivit ”ja kolla kontextfönstret och lägg driftfråga för 223”. 223 ger klassen `las-stor`: ett läsuppdrag med minst 100 000 uppskattade tokens går bara till `gemini_vertex_eu`, utan reserv utanför EU.

## Versionskedja

| Bevis | Värde |
|---|---|
| PR | #529 (klassen) och #534 (hoppad rad i växelns logg) |
| Merge | `f33815e` (#529), `eacc51e` (#534, filens senaste ändring) |
| Migrationsblob | `9a70ab8c2547fa3cdeaacd9da7dec0001143517b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261105111552` |
| Namn | `223_las_stor` |
| Installationstid | 2026-11-05 11:15:52 UTC (12:15:52 svensk tid) |

## Kontroll före drift

Kontextfönstret för `gemini-3.8-flash` i Vertex AI: 1 048 576 tokens in och 65 536 tokens ut enligt Googles dokumentation (docs.cloud.google.com/vertex-ai/generative-ai/docs/models/gemini/3-8-flash). Tröskeln 100 000 ryms med god marginal. Nyckelkontrollen (countTokens för modellen i EU) svarade 200 samma dag.

## Körtext och verifiering

Körtexten är följande rad, en radbrytning och den oförändrade migrationsfilen från `eacc51e` utan filens sista radbrytning:

```sql
select set_config('zeus.drift_ja', '223 Tobias ja i beslutskön 2026-11-05 (fråga 4a5c235b)', true);
```

| Kontroll | Utfall |
|---|---|
| Körtext md5, lokalt och lagrat | `735262b4c6683dbc9af1c3b38f014509` |
| Körtext sha256, lokalt | `984db63675f44551f5e4b90904939db8f1064e4f670170da3b6632206acfc7b2` |
| Torrkörning (samma fil som på main) | självtest 6/6 → avslutande exception (rollback) |
| Installation 11:15 | `apply_migration`: success (Tobias vid skärmen för Supabase-kopplingens säkerhetsfråga om `drop ... if exists`) |
| Självtest i drift | `zeus_selftest_las_stor_223`: 6/6 |
| DDL-vakt | 16 loggrader med driftmarkören, 0 utanför flödet |

## Advisors före och efter

| Rapport | Före | Efter |
|---|---:|---:|
| RLS enabled, no policy (INFO) | 13 | 13 |
| Security ERROR | 0 | 0 |
| Authenticated security-definer executable (WARN) | 132 | 132 |
| Leaked password protection (WARN) | 1 | 1 |

Inga nya fynd. Performance-rapporten kördes inte om.

## Kvar

- **Växeln driftsätts om** (`supabase/functions/vaxel` från main). Först då flyttar växeln stora sammanfatta-anrop till `las-stor` och stoppar hårt med `las_stor_eu_nere`. Det kräver ett eget ja.
- Kommandobryggans klasslistor visar inte `las-stor` ännu.
