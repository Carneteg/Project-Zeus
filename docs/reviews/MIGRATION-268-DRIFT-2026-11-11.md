# SQL 268 i produktion — 11 november 2026

Installerad som `20261111145639 / 268_totaltak_sjalvtest_5000` från main
`58465e7fbeaa89c864d4e2e66f13a29609da2605` via direkt Supabase MCP enligt
SAMARBETE.md. Ingen Actions-installation påstås. Tobias befintliga DRIFT_JA
gäller; Tobias har uttryckligen godkänt Kimi som granskare av 268. Läsgranskning:
[#726/6798721058](https://github.com/Carneteg/Project-Zeus/pull/726#issuecomment-6798721058).
Obligatorisk CI är grön på sluthead 7b8f1cd och merge 8ff7a003.

- Käll-SHA256: `0cd26cfc89cf463797965fa5e98707e060e99a14754fccbb239c8f1e98c153ec`.
- Lagrad körtext md5: `afe71f08d9651d831ec082a24b991d5e`, exakt en statement.
- Körtext SHA256: `7869210c2d42875d1a2ed87b43a91995d112e1ba15c6b1fc0eed163f9b0c1aac`.
- Torrkörning och efterprov: **1/1 vardera**, med nonce, transaktionsvakt och tvingad rollback.
- Båda råa rader: `totaltaket följer Tobias beslut: 5000 kr per månad`, `ok=true`, `detalj=null`.
- Förekropp `93851ca6578b993816351f5b6c4aec8c` återläst efter torrkörning.
- Installerad kropp `64a83bba6403caaa2f3278d9573daf6c`, postgres-only ACL,
  search_path pg_catalog, security definer och stable matchar kandidaten.
- Security-advisors **20/0/157/1**, performance **170**, health **0**: samma
  faktiska fynd före/efter, endast observationstid och ordning normaliserade.
- DDL: en CREATE FUNCTION med egen sanningsenlig MCP-markör, inga andra.
  253:s kända incidentbrus bevarat, ärende `3c7caf2f-95b6-4139-a452-5c349fd86681`.
- Budgeten **5000** oförändrad, molnet pausat, inga aktiva byggen eller claimade uppdrag.

Underhållsvakt: lock_timeout 1 s, statement_timeout 90 s, NOWAIT och kontroll
av pausat moln/inga aktiva arbetare. Inga externa modellanrop. Faktisk API-/chattkostnad okänd.

[Maskinkvitto med råa prov, DDL och advisors](MIGRATION-268-DRIFT-2026-11-11.json).
[Nativeprov](NATIVE-268-2026-11-11.md) och [återställningspaket](RECOVERY-268-2026-11-11.json).
Rollbackhash `ef6b00658c88de038d813621499e174cc933aa813ac9847cded32cc243b569b9`.
Återställningen kräver matchande installerad kropp och metadata; budgetvärdet
och migrationshistoriken ändras inte. Gamla självtestfelet vid 5000 återkommer.
Rollbackpaketet är nativeprovat men kördes inte i produktion.

Kartan står kvar på 284, högsta installerade nummer. 285/271 kördes inte i detta pass.
