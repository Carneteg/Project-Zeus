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


## P1: avstämning kräver privat engångsbehörighet

Den ärvda146-grinden litade på caller-settable `zeus.vaxel_avstam_fn=1`.
Den första rättningen (`b07d71d`) jämförde också `current_user` med avstam-
ägarens identitet. Oberoende review visade att den inte räckte: den äldre
service_role-RPC:n `zeus_vaxel_finish` är också SECURITY DEFINER med samma
ägare och kunde avsluta en osäker rad utan avstämningens audit.

Slutimplementationen använder i stället `public.zeus_vaxel_avstam_context`:
RLS på, inga policyer och alla tabellrättigheter återkallade från PUBLIC,
anon, authenticated och service_role. Endast den SQL-only, revokerade
`zeus_vaxel_avstam` skapar en rad efter befintlig ägargrind och radlås.
Raden binds till logg-id, verklig `pg_backend_pid()`, `txid_current()` och
exakt målstatus/kostnad. Update-triggern konsumerar den atomiskt en gång.
Triggern är SECURITY DEFINER för att läsa/radera den privata markören,
med pinnad search_path och återkallad EXECUTE; inga API-grants tillkommer.
En GUC eller gemensam funktionsägare ger aldrig avstämningsbehörighet.

Avstam behåller146:s ägargrind, NULL/0-regel, over-worst-spärr och audit.
En lyckad övergång lämnar ingen markör; misslyckad UPDATE eller audit rullar
tillbaka hela anropet. Markören binds även till målbeloppet så att en annan
skrivväg inte kan konsumera den för ett annat resultat. Ingen roll skapas
eller ärvs. API-rollernas eventuella medlemskap i tabellägarrollen nekas av
katalogregressionen; produktionsroller måste verifieras separat före drift.

`tests/db/vaxel_avstam_acl_163.sql` använder verklig research-reservation och
riktig service_role. Spoofad GUC + direkt status/kostnads-UPDATE nekas, liksom
`zeus_vaxel_finish` med giltig syntetisk servertoken för både klar och fel.
Direkt markör-INSERT/SELECT och avstam-RPC nekas. Katalogprov kontrollerar
RLS, policyer, effektiva ACL, rollmedlemskap och funktionernas security/path.
Ett injicerat audit-fel efter UPDATE måste lämna ursprunglig reservation,
inget audit-event och ingen markör. Positiv ägaravstämning ska ge exakt ett
audit-event, bevara governance-bindningen och konsumera markören. Omprov på
terminal rad nekas. Hela fixturen rullas tillbaka.

Markörens målbelopp har samma numeric(12,4)-precision som loggen. Ett positivt
prov med fler decimaler låser tidigare avrundningsbeteende och oförändrat
audit-/returbelopp; katalogprovet kräver att kolumnernas typer förblir lika.

Writer-inventering: samtliga162 migrationsfiler på main c3e132c kontrollerades
mot GitHub-tree/blob-SHA. Andra loggskrivare är `zeus_vaxel_finish`,
`zeus_vaxel_feedback` (endast godkand), samt fasta självtestfunktioner.
Dynamisk SQL i `zeus_installning_angra` har en fast tabellallowlist som inte
innehåller markören/loggen; självtestorkestrering väljer fasta katalogfunktioner,
och driftstatus läser endast migrationsmetadata. Inga befintliga writer paths
skriver den nya markören. Ingen SET ROLE-grant eller ny roll införs. Godtycklig
SQL som databasägare är redan administrativ behörighet, utanför API-gränsen.

Historiska146 ändras inte. 164 måste bevara det nya markerprotokollet när
update-guard ändras igen. Fyra inaktiva governance-flaggor och kontrakts-SHA
är oförändrade. Lokal governance3/3 + accounting12/12 passerar; full DB/Deno
kräver GitHub CI eftersom de verktygen inte finns lokalt. Ny exakt head måste
ha full CI och oberoende Codex/Claude-review före merge; ingen driftinstallation
eller betald modellkörning har gjorts.


## Addendum 2026-10-27 — superseded head

This report applies only to the old head `98f7c04f0064451af122a96e7d36a3cbadbc824a`. A later exact-head review found that migration 163 accepted PostgreSQL non-finite `numeric` values in owner reconciliation. The consolidated PR #253 fixes migration 163 to reject `NaN` and `±Infinity` before any context, log or audit write and adds a rolled-back regression. This old report is not approval for #253; new exact-head CI and independent review are mandatory.
