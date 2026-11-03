# Migration 212: kontroll i efterhand (2026-11-03)

Codex körde migration 212 i drift 16:56:33 UTC utan att Tobias sagt ja i driftflödet. Tobias bad 2026-11-03 Claude att kontrollera den "som om du själv kört den". Den här filen är kvittot från den kontrollen. Från och med nu gäller Tobias regel: **ingen annan än driftflödet med Tobias ja får köra migrationer i produktion.**

## Hur den kördes
- Den finns i `supabase_migrations.schema_migrations` som version **20261103165633** (`212_parallelbygge_budget`).
  - `created_by` = "tobias.carneteg@gmail.com via Codex".
  - Raden har en `idempotency_key`. Det har ingen av driftflödets rader.
- Enligt Postgres-loggen kom satsen `begin; -- 212: …` 16:56:33.225 från **`application_name` = `supabase/dashboard-query-editor`**, som användaren `postgres`.
  - Det är Supabase-panelens SQL-editor i en inloggad session på Tobias konto, eller samma API-väg som panelen använder.
- Driftflödets `apply_migration` loggas i stället som `mgmt-api`. Det gäller 211, 214 och 215 i dag.
- Det är den enda migrationen märkt "via Codex" (1 av 209).

## Kontrollen
| Steg | Resultat |
|---|---|
| Filen på main | `supabase/migrations/212_parallelbygge_budget.sql` från `3b0764c` (#450), 27 334 byte |
| md5 i drift (`array_to_string(statements,';')`) | `0f1f263633c208a75670388acd6ad02e`, **identisk med filen inklusive sista radbrytningen** (utan den: `68042582…`) |
| `zeus_selftest_parallelbygge` i drift | 8/8 |
| `zeus_selftest_sjalvbygge`, `zeus_selftest_styrkontroller`, `zeus_selftest_start_utan_schema`, `zeus_selftest_stanna_efter_del` | 0 fel |
| Advisors (säkerhet) | 13/0/131/1, oförändrat mot baslinjen |
| Molnkörningar begärda sedan 16:56:33 | 0 |
| Nya eller ändrade byggordrar sedan 16:56:33 | 0 |
| Anrop till växeln sedan 16:56:33 | 0, 0 kr |
| Nya uppdrag (`agent_tasks`) sedan 16:56:33 | 0 |
| `zeus_start_logg` sedan 16:56:33 | 0 |
| pg_cron `zeus-parallelbygge-fyll` (`* * * * *`) | aktiv, 46 körningar och 0 fel vid kontrollen |
| Läget | Zeus cell pausad, `sjalvbygge.pa` av, `nodstopp` av, inget planera-protokoll pågår, Polymorphic 5/5 klara |

**Slutsats:** det som körs i drift är exakt den mergade filen. Självtesterna är gröna och advisors oförändrade. Ingenting har byggts, startats eller kostat något sedan körningen. Ingen återställning behövs.

## Kvar att rätta (uppföljning som byggorder)
Det här gör Claude, inte Codex, enligt Tobias beslut 2026-11-03.
1. `zeus_byggorder_fyll_ko` och `zeus_parallelbygge_fyll` fångar inte fel per projekt eller varv. Ett projekt med pågående planering, eller ett nått tak på fyra samtidiga körningar, fäller hela minutkörningen.
2. `zeus_selftest_parallelbygge` prövar inte beteende (nasta, beroenden, taket på 100 kr, parallellvakten och vakten för modellbudgeten). Test 1 blir rött när ägaren ändrar en av de fem inställningarna.
3. Mindre punkter:
   - En plan som blandar delar med och utan `beror_pa`.
   - En begärd körning kontrolleras inte mot stopp eller paus.
   - En omkörning av migrationen faller på `create unique index` utan `if not exists`.

## Spärr mot nya körningar utanför driftflödet
Förslag och beslut finns i chatten 2026-11-03. Spärren kräver Tobias ja, och kopplingen tas bort av Tobias.
