# Styrkontrakt 163: reparerad ersättare till draft PR228

Bas: `c3e132cafce32ac4739fd6320c380a5b798e21dc`. Ursprunglig draft:
[#228](https://github.com/Carneteg/Project-Zeus/pull/228), head
`e12be8de618630b9870fe6925b7bfe2c1ecff616`. Ingen force-push av den grenen.
Byggare: Codex repair_pr228. Slutgranskare: separat Codex/Claude.

## Avgränsad ändring

- Originalets version/SHA, fullständiga byte-exakta kontraktsinjektion,
  oföränderliga task/logg-bindningar och append-only-aktiveringsjournal bevaras.
- RLS aktiveras uttryckligen på båda privata kontraktstabellerna. Inga
  API-policyer eller nya tabell-/funktionsgrants införs.
- Refererande index täcker aktiveringens version och task/loggsammansättningens
  version + SHA. Katalogtest kräver giltiga, färdiga, fulla prefixindex.
- Självtestet är också stängt för service_role, inklusive ärvda standardgrants.
- Rebasekonflikten i Edge löses genom att bevara main:s validering av usage,
  finita kostnader och bokföringsfas. Governance-eskalering avräknar ett
  verifierat betalt svar och stoppar leverans; misslyckad avräkning behåller
  reservationen och gör inget ytterligare leverantörsanrop.
- STATUS.json bevarar main:s övriga migrationsstatus och kräver uttryckligen
  de fyra ännu inaktiva grindarna före produktion. 164 måste bevara update guard.

## Advisorgräns och bevis

`authenticated_security_definer_function_executable` för
`zeus_kimi_swarm_skapa_v1` och `zeus_kimi_swarm_status_v1` tillkom i 161,
som redan finns oförändrad på denna main-bas. Detta är inte en ny ACL-ändring
i 163. Behörigheten behövs för det befintliga ägar-API:t; en blanket-revoke
skulle bryta kontraktet. Båda funktionerna har pinnad search_path, explicit
intern ägarkontroll och saknar EXECUTE för anon/service_role.

`tests/db/governance_acl_163.sql` provar verklig authenticated-roll med
syntetiska CI-claims: en icke-ägare nekas både skapa/läsa och en ägare kan
läsa samt återspela samma skapande utan dubblett. Den verifierar även Kain-RLS,
att status inte lämnar token/payload samt att nya privata ytor saknar grants.
Token-, uppdrags- och reservationsfixturer rullas tillbaka; inga modeller körs.
163:s ordinarie självtest provar RLS/policyer och samtliga tre FK-index.

Förväntade isolerade Advisor-observationer: deny-by-default RLS utan policy
på två nya tabeller och initialt oanvända nya index. De får inte förväxlas
med RLS-disabled eller unindexed_foreign_keys. Baselinefynden från 161 ska
redovisas separat och godkännas av oberoende granskare, inte döljas.
En faktisk isolerad Supabase Advisor-körning återstår; katalog-/CI-proven
ersätter inte det produktionsvillkoret.

## Verifiering och kvarstående grindar

- Lokalt: governance + Kimi Python 14/14; HTTP-accounting 12/12.
- PostgreSQL/Deno saknas i byggmiljön; full DB-/Edge-/repoverifiering måste
  därför ske via canonical Kontrakt på exakt pushad head.
- Oberoende review krävs på samma head, separat från byggaren.
- Ingen produktionsmigration, deployment, merge eller betald modellkörning.
- Budgetmarginal, full promptproveniens, Kain DB-attestering och pinnad
  systemkonfiguration står fortsatt `false`. Produktionsaktivering är
  blockerad tills separat granskad kontraktsversion implementerar dem.


## Reviewrättning på efterföljande head

`tests/db/selftest.sh` återfår mode `100755`. Kimi granskar varje payload
före textkonkatenering, även nested/toolform och båda stödda omslag.
`GovernanceEscalation` bär tillgänglig observerad costUsd och sessionId/runId
till befintlig redigerad stderr-väg; saknad/icke-finit kostnad blir null,
aldrig noll eller ett verifierat kvitto. Inget nästa pass eller completed-
resultat produceras. Nya regressioner var röda på e65d1e8; governance/Kimi/
poller56/56 efter rättning. SQL och fyra inaktiva flaggor är oförändrade.
Full CI och oberoende review måste gälla nya slutheaden.


## P1: caller-settable GUC gav avstämningsbypass

Den ärvda 146-grinden litade endast på `zeus.vaxel_avstam_fn=1`, trots att
service_role har direkt UPDATE och kan sätta custom-GUC. 163 kräver nu även
`current_user` lika med funktionsägaren för exakt
`public.zeus_vaxel_avstam(uuid,numeric)`, `prosecdef=true` och pinnad
`search_path=public`. Triggern anges uttryckligen SECURITY INVOKER, så en
direkt service_role-UPDATE inte ärver avstämningens ägaridentitet. GUC:n
är endast ett ytterligare sammanhangsvillkor, aldrig ensam behörighet.

`tests/db/vaxel_avstam_acl_163.sql` bygger ett verkligt research-anrop via
lärandeförsök och normal reservation. Under riktig service_role sätts GUC:n
till1; fyra statusbyten, separat kostnadsändring, separat statusändring och
direkt RPC ska nekas. Metadata-only förblir tillåtet. Därefter måste ägarens
SQL-only-avstämning ändra kostnad/status, behålla governance-bindningen och
skapa exakt ett `vaxel_avstamd`-event med ursprunglig reservation. Omprov på
terminal rad nekas. Katalogkontroll låser security modes, ägare, search_path
och RPC-ACL. Allt rullas tillbaka. Detta är CI-bevis, inte produktionsdrift.

Ingen ändring görs i historiska146 eller i grants. 164 måste bevara denna
behörighetskontroll när update-guard ändras igen.
