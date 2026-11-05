# Migration 224 i drift (2026-11-05)

Tobias svarade ja i beslutskön 2026-11-05 13:31 UTC (fråga `5b994a8c`, driften av 224) och skrev i chatten ”224 - ja”. Han satt vid skärmen när Supabase-kopplingen ställde sin säkerhetsfråga. 224 gör att en godkänd byggplan kan byggas utan att fastna:

- Tiden för en order ingår i ja:et till planen, upp till `bygge.tid_auto_max_min`, som är 30 min.
- En order som byggaren har stoppat håller inte längre sina sökvägar.
- Den genererade filen `sites-admin/v3/index.html` ger aldrig en sökvägskrock.

## Versionskedja

| Bevis | Värde |
|---|---|
| PR | #535 |
| Merge | `c490632` |
| Migrationsblob | `cd79dd35223191dfddac28ce419dbc8e6b125d6a` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261105134646` |
| Namn | `224_flode_utan_stopp` |
| Installationstid | 2026-11-05 13:46:46 UTC (14:46:46 svensk tid) |

## Körtext och verifiering

Körtexten är följande rad, en radbrytning och den oförändrade migrationsfilen från `c490632` utan filens sista radbrytning:

```sql
select set_config('zeus.drift_ja', '224 Tobias ja i beslutskön 2026-11-05 (fråga 5b994a8c)', true);
```

| Kontroll | Utfall |
|---|---|
| Körtext md5, lokalt och lagrat | `8506665a872db0d8810757c3a3a18e26` |
| Körtext sha256, lokalt | `73052ecbc9da108e6c6d1096b81a14b2f968a47d17722b7a111b8216dd2ba43f` |
| Torrkörning (samma fil som på main) | `zeus_selftest_flode_224` 23/23, sedan avslutande exception (rollback) |
| Installation 13:46 | `apply_migration`: success. Supabase-kopplingens säkerhetsfråga gällde `delete from zeus_modell_budget` i självtestens återrullade transaktion. |
| Självtest i drift | `zeus_selftest_flode_224` 23/23, `zeus_selftest_tidsestimat` 3/3 |
| DDL-vakt | 8 loggrader med driftmarkören, 0 utanför flödet |

## Advisors före och efter

| Rapport | Före | Efter |
|---|---:|---:|
| RLS enabled, no policy (INFO) | 13 | 13 |
| Security ERROR | 0 | 0 |
| Authenticated security-definer executable (WARN) | 132 | 132 |
| Leaked password protection (WARN) | 1 | 1 |

Advisors visar inga nya fynd. Performance-rapporten kördes inte om.

## Första effekt

Direkt efter installationen, 13:47, skapade Zeus del 2 i byggplan v5 ("v3 nyckelvy: Kontrollera ger synlig återkoppling per rad", #510). Del 2 delar den genererade filen med del 1 men krockar inte längre med den.

Del 2 startar ändå inte än. Del 1 (#533) står i granskning och har samma byggleverantör, och 211 sprider byggen över leverantörerna, så del 2 får vänta.

## Kvar

- Ändringarna i självbygget (`cloud/sjalvbygge.py` och `cloud/projektpr.py`) är redan med på main via #535. Molnet använder dem vid nästa körning.
- Ett sent ja kan sänka tiden. Den kan i framtiden få en egen källkolumn. Detta och ett prov för en vilande order i `zeus_byggorder_nasta` står som P3 under Kvar i #535.
