# Migration 220 i drift (2026-11-05)

Tobias skrev i chatten 2026-11-05: ”ja merga 517 och kör 220”. 220 rättar två självtester som föll varje natt på platstaket (`zeus_selftest_aterstallning` 3/4 och `zeus_selftest_leveranssteg` 1/8). Bara självtestet och testhjälpen `zeus_at_test_projekt` ersattes; inga produktionsfunktioner, tabeller, rättigheter eller tak ändrades.

## Versionskedja

| Bevis | Värde |
|---|---|
| PR | #517 |
| Sluthead | `fa5bf70` (CI: alla fem kontroller gröna) |
| Merge | `2f4d81a` |
| Migrationsblob | `6ab032fb8255e748bd7bb5cafd1b75bb9ae37caf` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261105062817` |
| Namn | `220_sjalvtest_platstak` |
| Installationstid | 2026-11-05 06:28:17 UTC (07:28:17 svensk tid) |

## Körtext och verifiering

Körtexten är följande rad, en radbrytning och den oförändrade migrationsfilen från merge-SHA ovan, inklusive filens sista radbrytning:

```sql
select set_config('zeus.drift_ja', '220 Tobias i chatten 2026-11-05: ja merga 517 och kör 220', true);
```

| Kontroll | Utfall |
|---|---|
| Körtext md5, lokalt och lagrat | `6ab8cebc5adbf5202b2059c75b8fa350` |
| Körtext sha256, lokalt | `b206443c8956fa37b11dde5b01bb47da488ecc9af864c6163fed8c46190c0975` |
| Torrkörning (före merge, samma fil som på main) | aterstallning 4/4, leveranssteg 8/8, driftstatus 4/4 → avslutande exception (rollback) |
| Rollback bekräftad | funktionernas md5 oförändrade (`ce0c507e…`, `c3f82539…`), platser_max 10, platser_fran_start 3 |
| Installation | `apply_migration`: success |
| Självtester i drift | aterstallning 4/4, leveranssteg 8/8, driftstatus 4/4 |
| Platstaket efter självtesterna | platser_max 10, platser_fran_start 3 (oförändrat) |
| Rättigheter | `zeus_at_test_projekt`: bara postgres; `zeus_selftest_leveranssteg`: postgres och service_role (som före) |
| DDL-vakt | 2 loggrader med driftmarkören, 0 utanför flödet |

## Advisors före och efter

| Rapport | Före | Efter |
|---|---:|---:|
| RLS enabled, no policy (INFO) | 13 | 13 |
| Security ERROR | 0 | 0 |
| Authenticated security-definer executable (WARN) | 132 | 132 |
| Leaked password protection (WARN) | 1 | 1 |

Performance-rapporten kördes inte om; migrationen skapar inga tabeller eller index.

## Kvar

- Nästa nattkörning av självtesterna ska visa båda gröna i `zeus_selftest_logg`.
