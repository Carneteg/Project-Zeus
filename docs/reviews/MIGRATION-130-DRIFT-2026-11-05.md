# Migration 130 i drift (2026-11-05)

Tobias sa ja i chatten 2026-11-05, i två steg:
- Han svarade ”ja på allt” på Claudes lista, där 130 fanns med.
- Vid skärmen skrev han: ”Migration 132, 130 och 039, ja”.

Texten innehåller `drop policy if exists`, och då ställer Supabase-kopplingen en säkerhetsfråga. Därför kördes migrationen medan Tobias satt vid skärmen.

**Vad 130 gör:** Zeus kopplar och verifierar själv automatiska leveranssteg, utan ägarens klick (BO-ZEUS-01).
- Det sker genom samma kontrollerade verifiering, `zeus_leveranssteg_verifiera`, som ägaren använder. Ingen annan väg sätter ett steg som klart.
- Kopplingen sparar ägarens lägesversion. Ändrar ägaren sitt beslut blir kopplingen inaktuell.
- `zeus_leveranssteg_verifiera_vantande` verifierar slutförda uppdrag. Ett försök som nekas görs om senare: efter 1, 2, 4 minuter och så vidare, som längst var 60:e minut. Försöken sparas i `zeus_leveranssteg_verifieringar`, som bara ägaren kan läsa.
- `zeus_leveranssteg_for_uppdrag` visar projektets steg, bara metadata, och bara för workern.
- Manuella och blockerade steg berörs inte. Inga data tas bort eller skrivs över.

## Versionskedja

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/130_leveranssteg_auto_koppling.sql`, senast ändrad i `39c119f`, oförändrad på main |
| Migrationsblob | `3cdcfcdaab14a82f1fa408d2ffa7e052ae956d94` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261105154545` |
| Namn | `130_leveranssteg_auto_koppling` |
| Installationstid | 2026-11-05 15:45:45 UTC (16:45:45 svensk tid) |

## Kontroll före drift

- Ingen migration med högre nummer definierar om objekten i 130.
- `zeus_leveranssteg_koppla_uppdrag` och `zeus_leveranssteg_verifiera` behåller sina signaturer från 124.
- Självtestet i 220 (`zeus_selftest_leveranssteg`) anropar de här funktionerna. Därför kördes det som regressionskontroll i torrkörningen och efter installationen.

## Körtext och verifiering

Körtexten består av följande rad, en radbrytning och sedan den oförändrade migrationsfilen utan filens sista radbrytning:

```sql
select set_config('zeus.drift_ja', '130 Tobias ja i chatten 2026-11-05: ja på allt; vid skärmen: Migration 132, 130 och 039, ja', true);
```

| Kontroll | Utfall |
|---|---|
| Körtext md5, lokalt och lagrat | `9b2b9e267d550b17e3ebd4bb67a167f4` |
| Körtext sha256, lokalt | `4ca00622b2a5a71ce4b997f8748d60a5fa16b5f0c0128747e9d2e62c2cbd8320` |
| Torrkörning | `zeus_selftest_leveranssteg_auto` 7/7 och `zeus_selftest_leveranssteg` (220) 8/8, sedan avslutande exception (rollback) |
| Installation 15:45 | `apply_migration`: success |
| Självtest i drift | 130: 7/7, 220: 8/8, 132: 4/4 |
| DDL-vakt | 12 loggrader med driftmarkören, 0 utanför flödet |

## Advisors före och efter

| Rapport | Före | Efter |
|---|---:|---:|
| RLS enabled, no policy (INFO) | 13 | 13 |
| Security ERROR | 0 | 0 |
| Authenticated security-definer executable (WARN) | 135 | 135 |
| Leaked password protection (WARN) | 1 | 1 |

Advisors visar inga nya fynd.

## Kvar

- 039 (ångra en ändring av en inställning) torrkördes samma dag men kördes inte. Funktionen fungerar: i torrkörningen återställde ångringen routningen exakt. Men självtestet för inställningarna (065) väntar sig en modell som inte längre står först i drift, och klarade därför bara 18 av 19. Att köra 039 nu skulle få nattens självtest att falla. En liten migration som rättar testet körs tillsammans med 039, efter ja.
