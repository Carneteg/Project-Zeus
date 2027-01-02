# Kvitto: 541 i drift (2027-01-02)

**Beslut:** Tobias ja för 541 står i `supabase/migrations/DRIFT_JA.json` (2027-01-02: "Ja, kod och instruktion"). GitHub Actions run 53269475966 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/541_qa_kravbevis.sql` |
| Filens sha256 (godkänd) | `8df6fae7dc91f93810185a963d7872537a8942bb5fe92339c9f84f70ba12a192` |
| main | `6e652432dd236e7a86c164a9ab4a371a163afe0d` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20270102080142` |
| Namn | `541_qa_kravbevis` |
| Installationstid | 2027-01-02 08:01:42 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '541 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 53269475966', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_qa_bevis_541 3/3 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`694190a2ef83460e4283d72e14884775`), en sats | lika |
| Självtest i drift | zeus_selftest_qa_bevis_541 3/3 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 49/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende d01c5d8c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1936
- ärende 23614ad6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1938

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2027-01-02T08:01:42Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "6e652432dd236e7a86c164a9ab4a371a163afe0d",
  "migration_ledger": [
    {
      "version": "20270102080142",
      "name": "541_qa_kravbevis",
      "checksum_md5": "694190a2ef83460e4283d72e14884775",
      "sha256": "3cb1c24cc0c306933a4d9cbced4c1a622010b40292128820248dce6181cbaa2c",
      "checksum_avser": "markörraden plus supabase/migrations/541_qa_kravbevis.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_qa_bevis_541 3/3"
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
    "GitHub Actions run 53269475966",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2027-01-02: \"Ja, kod och instruktion\"",
    "supabase_migrations.schema_migrations 20270102080142"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
