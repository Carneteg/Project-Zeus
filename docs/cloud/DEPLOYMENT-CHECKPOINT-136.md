# Databasport för deploymentcheckpoint, migration136

Status: kodförslag på separat PR, staplad på73. Ingen installation eller aktivering. Claude måste granska SQL och portkontrakt före merge. Codex skriver endast denna136 och nya checkpoint_rpc.py; inga parallella SQLändringar beställda.

136 skapar ägarstyrt målregister, en fryst målkonfiguration/pin per publicerat bygge, lease med fencing och begränsad återhämtningskö. Identitet kommer från134, inte från artefakt. Både original-run/attempt och aktuell workflow-run/attempt prövas: samma worker-id får inte innebära samma process. Låset gäller10min och nytt workflow måste invänta utgång; varje övertagande ökar fence. Gammal körning/fence nekas vid save. Pin byts aldrig efter första sparningen. read/save returnerar minimala metadata utan hemligheter. read återanvänder fryst konfiguration även om ägaren senare ändrar projektregistret. CASvinnaren återläses av73.

Owner-RPC zeus_moln_deployment_mal_satt(projekt,team,project,repo,root) kräver is_admin; ingen service_role. Ett verkligt granskat mål måste anges före runtime. Koden skapar inga Vercelprojekt eller nycklar. zeus_moln_deployment_hamta/spara/aterhamta är endast service_role. Tabeller har RLS och ingen direkt service_roleåtkomst. Inre hjälpare är återkallade. Köpost är en kandidat, inte en claim.

cloud/checkpoint_rpc.DeploymentCheckpointPorts kopplar73:s portkontrakt till de tre nya RPC:erna via fast projektorigin och exakt argumentlista i CloudRPC. Ingen automatisk retry. Aktuell workflowidentitet är konstruktionsinput från betrodd workflow, inte från artefakt. Originalidentiteten följer kandidaten från recoverykön.

13 PostgreSQLsjälvtestfall: rättigheter, saknat mål, identitet/snapshot, CASvinnare, processkollision, fence, omstart, fryst konfiguration, fel task/build/attempt, adress/okända fält, recoverykön, annan worker/avbrott, RLS/direktskrivning. De använder riktiga134övergångar och rullar tillbaka hela fixturen. Lokal PostgreSQL saknas; kört DBbevis ska läsas ur CI före påstående om godkänd databas. 7 nya Pythontransportprov körda lokalt tillsammans med tidigare37fokuserade prov. Samlad publiceringssvit ska verifieras i slutversionen.

Kvar: oberoende Claudegranskning, greenCI på exakt sluthead, säkerhetsgenomgång, installationsordning126–136, ägarens granskade målmetadata, verklig Vercelåtkomst/previewskydd, transportprov mot riktig backend och isolerad workflowkoppling. Ingen ny tjänst eller betald APIåtgärd startas av migrationen. Budget/mandat/aktiveringsgrindar är oförändrade.

## Senaste prov och nästa grind
Första head0ea129ed: alla fyra obligatoriska CIjobb godkända; PostgreSQLsjälvtest13/13 i39366963260/job118445877572. Senaste slutkomplettering förbjuder även ett äldre workflow att återta ett utgånget lås; regressionen löper ut även efterträdarens lease och kräver positivt ny fence3. NyCI på sluthead krävs.138/138 Pythonprov gröna lokalt inklusive nya7 transportprov och6 recover_one-prov. recover_one kopplar nu kö → checkpoint → lookup/observer → previewregistrering; status är fortfarande vantar, inte verifierad leverans. Inga produktionsanrop eller aktiveringsflaggor.

Sluträttning: recoverykön hoppar över byggen utan registrerat mål (om ingen fryst checkpoint finns) och återkallade mandat, så en blockerad kandidat inte står framför andra körbara. Måländringar loggas med enbart ofarliga identifierare i agent_events. Självtestet kräver att mål-löst bygge inte finns i körkön. b7334c var4/4CIgrön; denna sista SQLändring kräver nyCI.
Vercelkontroll: känd deployment via v13 gav404; autentiserad web_fetch_vercel_url på Kommandobryggans version.json nekades403 i read_protection_bypass. Detta gäller Codexanslutningens scope, inte ett prov av Zeus sparade Vaultnyckel. Inget skydd eller konto ändrades. Skarp previewåtkomst är ännu inte verifierad.

## Oberoende review och rättningar 2026-10-20
Claude granskade ec3ad21 i kommentar 6283325066. Före installation rättas kösvält: kandidater utan tidigare försök kommer först, därefter tidigast leaseutgång. Självtest 11 kräver både att ett aldrig försökt bygge går före ett utgånget problembygge och att två utgångna kandidater roterar efter försökstid. Kön parkerar inte permanenta fel automatiskt; fortsatt pending kräver synlig driftuppföljning och mandatstyrd hantering, inte tyst klarstatus.

Aktivt lås returnerar nu SQLSTATE 55P03 (lock_not_available), inte P0001/zeus_spärr. CloudRPC klassar detta som PublicationPending utan rått felmeddelande och utan retry. Nytt portprov kör detta genom register_checkpointed: ingen lookup, observation eller registrering får ske. Äldre workflow och ogiltig skrivlease förblir slutligt nekade.

När en nyare workflow-run har tagit över kan Re-run av en äldre run aldrig återhämta bygget, oavsett attempt. Starta en NY workflow-run. Ändra inte den monotona ägarspärren för att komma förbi detta.

Installationsanvisning: ägar-RPC mal_satt tillför avsiktligt en inloggat körbar SECURITY DEFINER, skyddad med is_admin. Förväntad advisorbas blir därför 69 i stället för 68 i denna kategori; jämför exakt funktion och behörighet, inte bara totalantal. Kör självtest när köragenten är ledig: transaktionen återställs men låser agent_workers och zeus_installningar under tiden. 134/135 är redan installerade och ska inte köras igen; driftbevis finns i #76. 136 är fortfarande inte installerad. Ny CI och Claudes återgranskning av rättningarna krävs.
