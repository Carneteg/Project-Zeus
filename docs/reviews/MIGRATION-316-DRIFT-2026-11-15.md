# Kvitto: 316 i drift (2026-11-15)

**Beslut:** Tobias ja för 316 står i `supabase/migrations/DRIFT_JA.json` (2026-11-15: "driftsätt 827 och 828"). GitHub Actions run 43734630176 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/316_mergevakt_cockpit_ja.sql` |
| Filens sha256 (godkänd) | `315f1101ed557885700b18342843559658c8e2bece133ba3d80865569d0475c5` |
| main | `add7fecdef62dc5267ed7999ffb29846984c78d3` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261115161804` |
| Namn | `316_mergevakt_cockpit_ja` |
| Installationstid | 2026-11-15 16:18:04 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '316 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43734630176', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_cockpit_atgarder_272 2/2 zeus_selftest_mergevakt_cockpit_ja_316 25/25 |
| Lagrad md5 = md5 av körtexten (`a06fc2a2ee07ff3fe831957fd42eae98`), en sats | lika |
| Självtest i drift | zeus_selftest_cockpit_atgarder_272 2/2 zeus_selftest_mergevakt_cockpit_ja_316 25/25 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/160/1 → 20/0/160/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 5c170ed0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #811
- ärende f305ecf9 ddl_vakt (2 gånger): Migration 312 kördes utan ägarens ja
- ärende bcbf8b1a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #812
- ärende db81d0f6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #810
- ärende bc763001 ddl_vakt (2 gånger): Migration 313 kördes utan ägarens ja
- ärende 16b1a283 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #816
- ärende 8a1b189d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #815
- ärende 59614f7a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #814
- ärende cc890fc7 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #823
- ärende 39addc57 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #826
- ärende f592ab55 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #829
- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 09b7ef11 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #827
- ärende 62b6748d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #828

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-15T16:18:04Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "add7fecdef62dc5267ed7999ffb29846984c78d3",
  "migration_ledger": [
    {
      "version": "20261115161804",
      "name": "316_mergevakt_cockpit_ja",
      "checksum_md5": "a06fc2a2ee07ff3fe831957fd42eae98",
      "sha256": "0f54dd091a67394aeba803b55daec4f1482cbaf3871da588f9b96af85eaedc38",
      "checksum_avser": "markörraden plus supabase/migrations/316_mergevakt_cockpit_ja.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_cockpit_atgarder_272 2/2 zeus_selftest_mergevakt_cockpit_ja_316 25/25"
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
      "utfall": "20/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43734630176",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-15: \"driftsätt 827 och 828\"",
    "supabase_migrations.schema_migrations 20261115161804"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-15 17:25 CET)

Läst med SELECT mot produktionen efter körning 43734630176:

- `schema_migrations`: `20261115161804 316_mergevakt_cockpit_ja`.
- md5(prosrc), första 8 tecken, lika med 316 på main:
  - `zeus_merge_vakt` `f766d5de`
  - `zeus_cockpit_rapportera_272` `ec16b816`
  - `zeus_cockpit_agarja_316` `c205dbba`
  - `zeus_selftest_mergevakt_cockpit_ja_316` `7fe05658`
- `zeus_selftest_mergevakt_cockpit_ja_316()`: 25/25 ok.

317 körs härnäst, som en egen körning med eget kvitto.
