# Migration 126 i drift (2026-11-05)

Tobias sa ja i chatten 2026-11-05.

**Underlag för ja:et.** Claude rekommenderade i chatten en uttrycklig lista:
- 126 i drift först, sedan 128 och sedan 132, en i taget med driftflödet;
- 130;
- 039 när Tobias sitter vid skärmen;
- 131 vilar;
- merge av #543.

Tobias svarade på den listan med ”ja på allt”. Ja:et gäller alltså bara punkterna i listan, och för 126 bara driften av filen som den ser ut på main (`1c3b7ae`). Därefter skrev han ”Jag godkänner härifrån då jag inte är vid datorn”. Det handlade om hur han godkänner (i chatten i stället för i beslutskön), inte om vad han godkänner. Frågan i beslutskön (`cb6fb0dd`) stängdes som redan utförd.

126 ger idékortet signaltyper: teknik, kundproblem och betalningsvilja. Frågan till rådet grupperar beläggen per typ, och vyn `zeus_ide_status` får kolumnen `signaler`, som kontrakten och idévyn redan läser.

## Versionskedja

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/126_ide_signaltyper.sql`, senast ändrad i `3b5e6c5`, oförändrad på main `1c3b7ae` |
| Migrationsblob | `1342c886904b2d21012a79bf9258112fb46259f1` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261105143537` |
| Namn | `126_ide_signaltyper` |
| Installationstid | 2026-11-05 14:35:37 UTC (15:35:37 svensk tid) |

## Kontroll före drift

Ingen migration med högre nummer definierar om objekten i 126. Läget i drift:

| Objekt | Läge i drift |
|---|---|
| `zeus_ide_kort_fel` | 073:s version. 126 är samma text, plus en kontroll av signaltypen. |
| `zeus_ide_fraga` | 075:s version. 126 behåller texten och grupperar efterfrågan per signaltyp. |
| `zeus_ide_status` | Samma 28 kolumner i samma ordning. `signaler` läggs till sist. |

Befintliga data påverkas inte: 20 belägg har redan en signal, och 0 av dem är ogiltiga.

## Körtext och verifiering

Körtexten är följande rad, en radbrytning och den oförändrade migrationsfilen utan filens sista radbrytning:

```sql
select set_config('zeus.drift_ja', '126 Tobias ja i chatten 2026-11-05: ja på allt', true);
```

| Kontroll | Utfall |
|---|---|
| Körtext md5, lokalt och lagrat | `731b1a66fe4e9fbf86e6984736634b34` |
| Körtext sha256, lokalt | `de7ff3329b18042e5059e0ceadec29f2bf2ef88de03c766100a11a65383cd23c` |
| Torrkörning, med samma fil som på main | `zeus_selftest_signaler` 4/4, därefter avslutande exception (rollback) |
| Installation 14:35 | `apply_migration`: success |
| Självtest i drift | `zeus_selftest_signaler` 4/4 |
| DDL-vakt | 5 loggrader med driftmarkören, 0 utanför flödet |

## Advisors före och efter

| Rapport | Före | Efter |
|---|---:|---:|
| RLS enabled, no policy (INFO) | 13 | 13 |
| Security ERROR | 0 | 0 |
| Authenticated security-definer executable (WARN) | 132 | 132 |
| Leaked password protection (WARN) | 1 | 1 |

Advisors visar inga nya fynd.

## Kvar

- 128 (tak per idé) körs efter detta. Den innehåller `delete` i sitt självtest, så Supabase-kopplingens säkerhetsfråga kräver att Tobias är vid skärmen.
- 132 (automatiska idéronder) körs först när 128 är i drift.
