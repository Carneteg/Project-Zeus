# Zeus — driftkvitto

Detta dokument definierar beviset för faktisk drift. Det är inte en manuellt underhållen statuslista.

## Obligatoriskt innehåll

Varje produktionsändring ska ge ett versionsbundet kvitto med:

| Fält | Krav |
|---|---|
| `verified_at` | UTC-tid för kontrollen |
| `repository` | Exakt repository |
| `main_commit` | Exakt SHA som avsedd version jämförs mot |
| `migration_ledger` | Produktens faktiska migrationsposter med version, namn och checksumma |
| `edge_functions` | Funktionsnamn, deploy-version och bundle-/käll-SHA |
| `database_checks` | Namngivna självtester och utfall |
| `security_checks` | Namngivna kontroller och nya fynd |
| `drift` | `none`, `expected` eller `unexpected` |
| `evidence_refs` | Körnings-, PR-, deploy- eller frågeidentifierare |
| `verified_by` | Utförare och eventuell oberoende granskare |

## Beslutsregel

- `none`: avsedd version och faktisk drift överensstämmer.
- `expected`: en känd, dokumenterad övergång pågår. Endast uttryckligen tillåtna steg får fortsätta.
- `unexpected`: stoppa den berörda kedjan. Starta ingen modell, migration, deploy eller fallback som bygger på den osäkra versionen.

En rad i `supabase/migrations/STATUS.json` är planerings- och repo-evidens, inte ensam bekräftelse på produktion.

## Maskinläsbart exempel

```json
{
  "verified_at": "2026-10-26T00:00:00Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "<40-char-sha>",
  "migration_ledger": [
    {
      "version": "<version>",
      "name": "<name>",
      "sha256": "<sha256>"
    }
  ],
  "edge_functions": [
    {
      "name": "vaxel",
      "deploy_version": "<version>",
      "source_sha": "<sha>"
    }
  ],
  "database_checks": {
    "<check>": "pass"
  },
  "security_checks": {
    "<check>": "pass"
  },
  "drift": "none",
  "evidence_refs": [
    "<run-or-deploy-id>"
  ],
  "verified_by": [
    "<actor>"
  ]
}
```

Platshållarna får aldrig publiceras som ett verkligt driftkvitto. Ett genererat kvitto måste bygga på färska, lästa produktionsvärden.
