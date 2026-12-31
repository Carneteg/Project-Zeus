# Kvitto: 534 i drift (2026-12-31)

**Beslut:** Tobias ja för 534 står i `supabase/migrations/DRIFT_JA.json` (2026-12-31: "534 har mitt driftgodkännande"). GitHub Actions run 52930768511 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/534_omplanering_rad.sql` |
| Filens sha256 (godkänd) | `d5a4d3c3bf5acd3dfc54ae8721ba15ae6c496787c3534dee7fed8f6fb5ad16ba` |
| main | `fcc9379c4ea76a0d99ab42834438b8a643c50d46` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261231082427` |
| Namn | `534_omplanering_rad` |
| Installationstid | 2026-12-31 08:24:27 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '534 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52930768511', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_omplanering_rad_534 6/6 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`eb44c1eeb16a551ec4961f49d11fe1bb`), en sats | lika |
| Självtest i drift | zeus_selftest_omplanering_rad_534 6/6 |
| DDL-vakt | 7 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 49/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Grenprov före installationen

Grönt i en tillfällig Supabase-kopia, som är borttagen: installation, återställning, ominstallation, beteendeprov, rättigheter och advisors. Redovisat i [#1540](https://github.com/Carneteg/Project-Zeus/issues/1540#issuecomment-8248781739).

## Väntande larm efter körningen

- ärende d8382be1 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1901

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-31T08:24:27Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "fcc9379c4ea76a0d99ab42834438b8a643c50d46",
  "migration_ledger": [
    {
      "version": "20261231082427",
      "name": "534_omplanering_rad",
      "checksum_md5": "eb44c1eeb16a551ec4961f49d11fe1bb",
      "sha256": "f0cf9313a39c7fe457bb664563d5dba940959d89b1cb1cca731a07c5825a326d",
      "checksum_avser": "markörraden plus supabase/migrations/534_omplanering_rad.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_omplanering_rad_534 6/6"
    },
    {
      "namn": "lagrad md5 = körtexten",
      "utfall": "pass"
    },
    {
      "namn": "DDL-vakt",
      "utfall": "pass"
    }
  ],
  "security_checks": [
    {
      "namn": "Supabase advisors (security)",
      "utfall": "49/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 52930768511",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-31: \"534 har mitt driftgodkännande\"",
    "supabase_migrations.schema_migrations 20261231082427"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
