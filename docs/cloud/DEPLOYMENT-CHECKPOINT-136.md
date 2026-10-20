# Databasport för deploymentcheckpoint, migration136

Status: kodförslag på separat PR, staplad på73. Ingen installation eller aktivering. Claude måste granska SQL och portkontrakt före merge. Codex skriver endast denna136 och nya checkpoint_rpc.py; inga parallella SQLändringar beställda.

136 skapar ägarstyrt målregister, en fryst målkonfiguration/pin per publicerat bygge, lease med fencing och begränsad återhämtningskö. Identitet kommer från134, inte från artefakt. Både original-run/attempt och aktuell workflow-run/attempt prövas: samma worker-id får inte innebära samma process. Låset gäller10min och nytt workflow måste invänta utgång; varje övertagande ökar fence. Gammal körning/fence nekas vid save. Pin byts aldrig efter första sparningen. read/save returnerar minimala metadata utan hemligheter. read återanvänder fryst konfiguration även om ägaren senare ändrar projektregistret. CASvinnaren återläses av73.

Owner-RPC zeus_moln_deployment_mal_satt(projekt,team,project,repo,root) kräver is_admin; ingen service_role. Ett verkligt granskat mål måste anges före runtime. Koden skapar inga Vercelprojekt eller nycklar. zeus_moln_deployment_hamta/spara/aterhamta är endast service_role. Tabeller har RLS och ingen direkt service_roleåtkomst. Inre hjälpare är återkallade. Köpost är en kandidat, inte en claim.

cloud/checkpoint_rpc.DeploymentCheckpointPorts kopplar73:s portkontrakt till de tre nya RPC:erna via fast projektorigin och exakt argumentlista i CloudRPC. Ingen automatisk retry. Aktuell workflowidentitet är konstruktionsinput från betrodd workflow, inte från artefakt. Originalidentiteten följer kandidaten från recoverykön.

13 PostgreSQLsjälvtestfall: rättigheter, saknat mål, identitet/snapshot, CASvinnare, processkollision, fence, omstart, fryst konfiguration, fel task/build/attempt, adress/okända fält, recoverykön, annan worker/avbrott, RLS/direktskrivning. De använder riktiga134övergångar och rullar tillbaka hela fixturen. Lokal PostgreSQL saknas; kört DBbevis ska läsas ur CI före påstående om godkänd databas. 7 nya Pythontransportprov körda lokalt tillsammans med tidigare37fokuserade prov. Samlad publiceringssvit ska verifieras i slutversionen.

Kvar: oberoende Claudegranskning, greenCI på exakt sluthead, säkerhetsgenomgång, installationsordning126–136, ägarens granskade målmetadata, verklig Vercelåtkomst/previewskydd, transportprov mot riktig backend och isolerad workflowkoppling. Ingen ny tjänst eller betald APIåtgärd startas av migrationen. Budget/mandat/aktiveringsgrindar är oförändrade.

## Senaste prov och nästa grind
Första head0ea129ed: alla fyra obligatoriska CIjobb godkända; PostgreSQLsjälvtest13/13 i39366963260/job118445877572. Senaste slutkomplettering förbjuder även ett äldre workflow att återta ett utgånget lås; regressionen löper ut även efterträdarens lease och kräver positivt ny fence3. NyCI på sluthead krävs.138/138 Pythonprov gröna lokalt inklusive nya7 transportprov och6 recover_one-prov. recover_one kopplar nu kö → checkpoint → lookup/observer → previewregistrering; status är fortfarande vantar, inte verifierad leverans. Inga produktionsanrop eller aktiveringsflaggor.
