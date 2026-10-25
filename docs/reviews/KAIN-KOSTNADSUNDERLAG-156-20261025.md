# Kain kostnadsunderlag 156 — granskningsunderlag

## Syfte

Migration 156 gör leverantörsbevis för Kain-jobb med `okand_kostnad` spårbara
utan att införa en andra budgetmotor. Den ändrar aldrig `agent_tasks.cost_sek`
och avräknar eller frisläpper aldrig `zeus_uppdrag_reservation`.

## Säkerhetskontrakt

- Tabellen `kain_kostnadsunderlag` är RLS-låst utan tabellrättigheter för
  `public`, `anon`, `authenticated` eller `service_role`.
- Alla rader är append-only. Insert tillåts endast under den interna flagga som
  ägar-RPC:n sätter; update, delete och truncate nekas även för privilegierad
  direktåtkomst genom triggern.
- Registrering kräver `zeus_is_owner_or_sql()`, ett Kain-jobb med samma
  `task_id` och en central reservation som fortfarande är `okand_kostnad`.
- Underlaget lagrar bara typade beloppsfält, en icke-hemlig leverantörsreferens
  och SHA-256 av originalbeviset. Rått kvitto, svarspayload, token och secret
  lagras inte.
- Idempotens gäller per uppdrag och nyckel. Samma innehåll återanvänder raden;
  samma nyckel med annat innehåll nekas.
- Läs-RPC:n är ägarstyrd och markerar varje post som
  `avstamning_blockerad=true`. Migrationen saknar helt avräkningsfunktion.

## Verifiering i denna PR

- `python3 -m unittest tests.test_kain_instance_health_contract tests.test_kain_cost_evidence_contract -v`: 10/10 gröna.
- `STATUS.json`: 156 står under `ej_i_drift` efter 155.
- Supabase-grenkontrollen hittade endast produktionsgrenen `main`. Ingen SQL
  kördes där och ingen ny debiterbar gren skapades.
- Lokal Supabase CLI, PostgreSQL och Docker saknas i körmiljön. Det verkliga
  `zeus_selftest_kain_kostnadsunderlag()` samt Security/Performance Advisor är
  därför uttryckliga återstående grindar och får inte beskrivas som körda.

## Reviewfokus för Claude

1. Försök hitta en väg där underlaget kan ändra eller frisläppa reservationen.
2. Kontrollera `SECURITY DEFINER`, explicita grants, RLS och append-only-triggern.
3. Kontrollera idempotent replay och konflikt med återanvänd nyckel.
4. Kontrollera att referensformatet inte kan bära query-token, e-post eller rått
   providerinnehåll.
5. Kör migrationen efter 154 och 155 i isolerad Supabase, följt av
   `select * from zeus_selftest_kain_kostnadsunderlag();` och båda advisors.

Ingen merge, produktionsmigration, Kain-aktivering eller modellkörning ingår i
denna ändring.
