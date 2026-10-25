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


## Ny verifiering 2026-10-25

- Produktion lästes: jobb `e6cbce22-3379-41e9-809f-c3069d1d0ad1` har status `completed` och resultat `ZEUS_KAIN_154_FINAL_OK` (88,5 s).
- Återrapportering är alltså klar. Två centrala reservationer är fortfarande `okand_kostnad`, totalt 2 kr. Jobbtabellens historiska 0,0000 är inte ett kostnadskvitto.
- Isolerad Supabase-gren skapades för provet. Vänta på färdig migrationsreplay: under CREATING_PROJECT visar tabeller och migrationslogg ett ofullständigt mellanläge. Ett för tidigt basåterförsök nekades av en dubblett och rullades tillbaka; slutbasen visade hela kedjan till 155.
- Originalfilen gav 5/5 gröna självtester, men extra negativt prov accepterade `NaN` som kvittobelopp. Rättningen nekar NaN och ±Infinity i RPC och tabellvillkor. Ingen historisk produktionsmigration ändras; 156 är ännu inte i drift.
- Exakt korrigerad kandidat applicerades om från tom kostnadsunderlagstabell på testgrenen. Nytt självtest: 6/6. Budget 1/1, gateway 14/14 och puls 3/3: totalt 24/24 gröna DB-fall.
- Separata icke-ägarprov: läsning och registrering nekas båda. Fokuserade Python-kontrakt: 10/10.
- Security Advisor har tre avsiktliga riktade observationer: deny-by-default RLS utan policy samt två authenticated SECURITY DEFINER-RPC:er med verifierad intern ägarkontroll. Performance Advisor: bara ännu oanvänt nytt index; inget oindexerat FK-fynd på tabellen.
- Ingen produktion, poller, token eller ny modellkörning ändrades. Full `zeus_driftstatus()` nekas av ägargrinden i den generiska SQL-sessionen; detta är inte verifierad full driftstatus.
- Efter push krävs ny CI på den nya slutheaden och faktisk oberoende Claude-review. En tidigare skickad kommentar är ingen utförd review. Kvitto/leverantörsbelopp för de verkliga reservationerna saknas fortfarande; migration 156 kan lagra bevis men avräknar inte.

Kandidatens SQL SHA-256: `b38189e70182a6a42e168ab76f5a925105706773d64d822a32c4d5488713156d`.


### 2026-10-25 — Codex: precision före append-only-insert (PR #208)

Oberoende agentreview på 62732d5f27305d77392458b278a9f38ae94270b2 hittade P2: oavrundade numeric-parametrar jämfördes med sexdecimaliga lagrade värden vid replay. Registrerings-RPC:n nekar nu överprecision innan insert för både kreditprocent och belopp; ingen tyst avrundning eller budgetändring införs. Nytt verkligt DB-prov kör båda typerna: sju decimaler nekas, sex decimaler skapas och återspelas med samma id. Före rättning: 5/7 gröna (precisionsprov och läsmodell röda); exakt korrigerad kandidat: 7/7. Budget/gateway/puls: 18/18; fokuserat Python: 10/10. Security/Performance Advisor oförändrade riktade observationer. SQL SHA-256 34bfc9901510fe0899bb4f1143012ea1b88b82adb3461a8c93c574824de5840c. Ny exakt-head CI och faktisk Claude-review krävs innan merge/produktion. Ingen produktion, poller, token eller modellkörning ändrad; testgrenen städas efter verifiering.

Claude ska särskilt kontrollera att tidigare P2 är stängd och att ogiltig precision nekas före idempotensnyckeln kan bindas till en rad. Oberoende reviewbegäran är inte ett godkännandekvitto.
