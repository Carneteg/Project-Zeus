# Kvitto: 323 i drift (2026-11-16)

**Beslut:** Tobias ja för 323 står i `supabase/migrations/DRIFT_JA.json` (2026-11-16: "det ingår i ditt mandat"). GitHub Actions run 43951039680 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/323_github_prisrad.sql` |
| Filens sha256 (godkänd) | `95056481d718515012270f1b16e8084e83bbaf68c96f116d12b3798fd0bd1a43` |
| main | `1f16874919cfbf4bcaa635d9fa6e189ac6439c82` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261116203431` |
| Namn | `323_github_prisrad` |
| Installationstid | 2026-11-16 20:34:31 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '323 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43951039680', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_github_prisrad_323 5/5 |
| Lagrad md5 = md5 av körtexten (`4cca7e6a3b5df6f811b1d5782dee49a7`), en sats | lika |
| Självtest i drift | zeus_selftest_github_prisrad_323 5/5 |
| DDL-vakt | 1 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 23/0/160/1 → 23/0/160/1 |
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
- ärende 0585a180 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #833
- ärende 874b9afc merge_vakt (1 gånger): Merge utan leveranskvitto: PR #836
- ärende e660b92f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #799
- ärende d3fe5421 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #832
- ärende 453a3c1d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #838
- ärende 2ce10b60 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #834

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-16T20:34:31Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "1f16874919cfbf4bcaa635d9fa6e189ac6439c82",
  "migration_ledger": [
    {
      "version": "20261116203431",
      "name": "323_github_prisrad",
      "checksum_md5": "4cca7e6a3b5df6f811b1d5782dee49a7",
      "sha256": "3d2a91d73a51ee3bd978abdf774f572979244b6d5f9a9261f6ba089416a65fa3",
      "checksum_avser": "markörraden plus supabase/migrations/323_github_prisrad.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_github_prisrad_323 5/5"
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
      "utfall": "23/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43951039680",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-16: \"det ingår i ditt mandat\"",
    "supabase_migrations.schema_migrations 20261116203431"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-16 cirka 21:47 CET, bara SELECT)
- **schema_migrations:** 20261116203431 `323_github_prisrad`.
- **`zeus_github_priser_315`:** två verifierade rader, `ubuntu-latest` och `ubuntu-24.04`, 6,6 öre per minut, giltiga 2026-11-16 00:00 till 2027-02-16 00:00 UTC, källa docs.github.com.
- **Självtest:** `zeus_selftest_github_prisrad_323` 5/5, md5 `834603ca…`.
- **Advisors (security):** 23/0/160/1, oförändrade.

## Molnprov efter 323 (Claude, 2026-11-16, bara SELECT)
- **Molnet på** 20:47:05 UTC (`exekverare.molnet = true`, Tobias "kör 1–3 direkt"). Före: 0 aktiva körningar, reservation 0, 2 giltiga priser.
- **Första körningen 01c2c61f** (uppdrag FORDELNING-UTFALL):
  - begärd 20:48:00, startad 20:49:09, klar 20:49:20;
  - GitHub-run 43953497572 success, ubuntu-latest;
  - slutavräknad 20:49:40 med kvitto i `zeus_github_kvitton_315` och 323:s prisrad;
  - kostnad 0,13 kr (2 min × 6,6 öre).
- **Därefter tre körningar till:** BYGGPLAN klar (0,20 kr) och två PROJEKTANALYS failed i verifieringen (0,20 kr var, grundorsaken utreds). Alla fyra är slutavräknade med kvitto, och reservationen är tillbaka på 0.
- Samlat kvitto per dygn (Tobias kostnadsbeslut 2026-11-16): samma PR tar med 325.
