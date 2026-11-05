# Migration 132 i drift (2026-11-05)

Tobias sa ja i chatten 2026-11-05, i två steg:
- Han svarade ”ja på allt” på Claudes lista. I listan stod 132 efter 126 och 128, och varje migration skulle köras för sig med driftflödet.
- Vid skärmen skrev han: ”Migration 132, 130 och 039, ja”.

**Vad 132 gör:** när The board svarar ÄNDRA på en idé startar nästa rond automatiskt.
- Workern anropar `zeus_ide_auto_rond(task)` när ett Board-uppdrag för en idé är slutfört.
- Nästa rond startar bara om utlåtandet är ÄNDRA, idén väntar på ägaren och det finns ronder kvar under `ide.max_ronder`. The boards utlåtande följer med i frågan.
- Vid KÖR, VÄNTA, STOPPA, ett oklart utlåtande eller en idé vid taket stannar idén hos ägaren som förut.
- Bara workern (service_role) får anropa funktionen.
- Kostnadstaket från 128 gäller per rond, och en ny rond börjar om från noll. Eftersom 132 startar upp till `ide.max_ronder` ronder (i dag 3) utan ägarens klick kan en idé kosta upp till ungefär tre gånger taket (3 × 25 kr) innan den hamnar hos ägaren. Inga data tas bort eller skrivs över.

## Versionskedja

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/132_ide_auto_rond.sql`, senast ändrad i `4341117`, oförändrad på main |
| Migrationsblob | `ff31614f1e05ffc355c9aab7bb363598ea05dcf4` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261105154124` |
| Namn | `132_ide_auto_rond` |
| Installationstid | 2026-11-05 15:41:24 UTC (16:41:24 svensk tid) |

## Kontroll före drift

Ingen migration med högre nummer definierar om `zeus_ide_auto_rond` eller `zeus_selftest_ide_auto_rond`. Ingen av funktionerna fanns i drift.

## Körtext och verifiering

Körtexten består av följande rad, en radbrytning och sedan den oförändrade migrationsfilen utan filens sista radbrytning:

```sql
select set_config('zeus.drift_ja', '132 Tobias ja i chatten 2026-11-05: ja på allt; vid skärmen: Migration 132, 130 och 039, ja', true);
```

| Kontroll | Utfall |
|---|---|
| Körtext md5, lokalt och lagrat | `9c3c77184d2dfcf3fc529de2cf514aec` |
| Körtext sha256, lokalt | `9a67006e58c221a32cac810ef900f7096259b4ad66a9a7e540e007263bf62232` |
| Torrkörning | `zeus_selftest_ide_auto_rond` 4/4, sedan avslutande exception (rollback) |
| Installation 15:41 | `apply_migration`: success |
| Självtest i drift | `zeus_selftest_ide_auto_rond` 4/4 |
| DDL-vakt | 2 loggrader med driftmarkören, 0 utanför flödet |

## Advisors före och efter

| Rapport | Före | Efter |
|---|---:|---:|
| RLS enabled, no policy (INFO) | 13 | 13 |
| Security ERROR | 0 | 0 |
| Authenticated security-definer executable (WARN) | 135 | 135 |
| Leaked password protection (WARN) | 1 | 1 |

Advisors visar inga nya fynd.

## Kvar

- Ingenting för 132. Workern på main anropar redan `zeus_ide_auto_rond` (`worker_v1_2.py`, prov i `tests/test_rad.py`) och ignorerade tidigare att funktionen saknades. Från och med nu startar ÄNDRA nästa rond.
