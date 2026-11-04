# Migration 216: driftkvitto (2026-11-03)

Migration 216 installerades i Project Zeus produktion den 3 november 2026 kl. 18:31:35 UTC. Tobias hade uttryckligen skrivit **”ja merga 464 och kör 216”**. Codex utförde driftsteget; Claude hade byggt PR #464 och används inte som byggare eller verkställare i detta kvitto.

## Exakt källa och körväg

| Kontroll | Kvitto |
|---|---|
| Mergad källa | `supabase/migrations/216_mjuk_kostnadsvarning.sql` på `main`, blob `5e341d2564a39d9bae5da1f8df3dc5c2cf6cbfd3` |
| Lagrad SQL | md5 `ddd5dff3b1db9a786b835b4efbc19947`, byte-identisk med källfilen; oberoende kontrollerat av Claude i PR #465 |
| Main före körning | `a940190f6fc024f962c7754f0658e4ca9d847c9a` |
| Körväg | Supabase Management API via `apply_migration`; inte SQL-editorn |
| Migrationshistorik | Version `20261103183135`, namn `216_mjuk_kostnadsvarning` |
| Databasändring | `zeus_forsok.mjuk_varning jsonb` finns och är nullable |
| Funktioner | `zeus_forsok_logga`, `zeus_projekt_tidslinje` och `zeus_selftest_mjuk_varning` uppdaterade enligt migrationen |

## Driftverifiering

| Prov | Resultat |
|---|---|
| `zeus_selftest_mjuk_varning()` | **4/4 gröna** |
| Varning sparas och okända nycklar tas bort | Grön |
| Okänd typ, textformat och varv 0 nekas; null ger ingen varning | Grön |
| Tidslinjen visar varningen | Grön: ”Mjuk varning vid 80 % av kostnadstaket i steg 31 (4.1 av 5 kr).” |
| Försök utan varning är bakåtkompatibelt | Grön |
| Självtestets projekt efter rollback | 0 kvarvarande rader |
| Skarpa försök med mjuk varning vid kontrollen | 0 |

## Rättigheter och säkerhet

- `zeus_forsok_logga(uuid,jsonb)`: bara `service_role` har execute; `anon` och `authenticated` saknar execute.
- `zeus_selftest_mjuk_varning()`: bara `service_role` har execute.
- `zeus_projekt_tidslinje(uuid)`: `authenticated` har execute och funktionen behåller sin ägarkontroll.
- Säkerhetsrådgivaren efter migrationen: 13 informationsfynd för RLS utan policy, 131 varningar för exponerade security-definer-funktioner och 1 varning för leaked-password protection. Det är den befintliga baslinjen; inget nytt fynd är kopplat till kolumnen eller den service-role-låsta loggfunktionen.
- Prestandarådgivaren visar befintlig teknisk skuld: 115 oindexerade foreign keys, 12 oanvända index och 1 auth-anslutningsinställning. Ingen automatisk sanering gjordes i detta driftsteg.

## Bedömning

**Byggd:** workerlogiken och migrationen finns på `main` via #464.

**Verifierad:** CI var grön före merge och databasens driftstest är 4/4 efter installation.

**Driftsatt:** databasdelen av 216 är installerad i Project Zeus produktion.

**Ännu inte bevisat i verklig körning:** inget skarpt byggförsök har efter installationen passerat 80 % och lämnat ett verkligt `mjuk_varning`-kvitto. Det första sådana utfallet ska kontrolleras separat; syntetiskt självtest är inte samma sak som ett skarpt försök.

## Kvittorättning 2026-11-04

Codex kompletterade `STATUS.json` (216 i `i_drift` och installerad i `driftordning`), systemkartans migrationsnummer och datum samt byggde om Kommandobryggan. Tidsangivelsen ovan följer databasloggen i UTC. Ingen migration kördes om och inga databasinställningar ändrades.

Claude bekräftade de historiska driftbevisen i granskningarna på PR #465 och strök processinvändningen 2026-11-04 efter Tobias rollbeslut i #467. Rättningen kräver ny oberoende granskning på sitt exakta sluthead; det tidigare driftprovet ersätter inte den granskningen.
