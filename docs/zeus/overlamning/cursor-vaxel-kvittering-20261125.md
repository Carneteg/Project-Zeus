# cursor-vaxel-kvittering-20261125

## Mål
Avklingning av `unacknowledged_recent_failure` så mistral-small / gpt-6-luna inte stängs ute permanent (≈120 hopp/dygn). Tobias 2026-11-13-regeln gäller inom hold-fönstret.

## Gren / tip
- Gren: `cursor/vaxel-kvittering-ac0d`
- Tip: `7497d88cd468edc8f8eb2ea45adad86c7564bbb5`

## Gjort
- `UNACKNOWLEDGED_HOLD_MS` (1 h) i `selection.ts`: fel inom hold → block; efter hold → avklingning (UNVERIFIED eller äldre kvitto).
- Klar efter fel kvitterar fortfarande omedelbart (kontrollprov / lyckad retry).
- Deno-prov i `selection_test.ts`.

## Nästa
- Exact GODKÄNN på tip + grön CI.
- Merge enligt BK-A; **publicering av Växeln kräver Tobias** (regeln ändrar 2026-11-13-beteendet utanför hold).

## Hinder
Inga.
