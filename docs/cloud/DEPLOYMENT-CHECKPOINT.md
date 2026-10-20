# Deploymentcheckpoint: klientkoppling och backendport

Status 2026-10-20: klient byggd och lokalt testad, backend saknas. Bas main da6b4dc. Ingen runtime-/workflowkoppling, ny RPC eller produktioninstallation. Ingen aktivering.

## Implementerat
cloud/deployment_checkpoint.py kopplar identitet → betrodd read → DeploymentLookup → compare-and-set → auktoritativ reread → pinnad DeploymentLookup → VercelObserver → register_published. Adaptrarna injiceras enbart av granskat kontrollplan; inga data från bundle, produktmiljö eller sidan används som konfiguration.

Sparningssvaret ignoreras som auktoritet: vinnaren läses alltid igen. Vid förlorad kvittens görs en enda läsning; saknad pin, ändrad konfiguration/fence eller nekad ägare stoppar före produktanrop. En konkurrerande giltig pin används efter oberoende metadataomkontroll. Vid omstart görs ingen ny kandidatsökning. Registreringsförlust behåller original-run/attempt och samma pin. Inga produktförsök eller terminalstatus skrivs av checkpointklienten.

## Backend som Claude ska implementera och granska
Det här är ett Pythonportkontrakt, inte påhittade existerande RPC:er.

- identity: exakt build_id (UUID), task_id (UUID), run_id (positivt heltal), run_attempt (positivt heltal). Ursprungliga byggkörningen behålls vid senare workflowpass.
- read(identity, worker_id): atomisk prövning av rätt build/task/run/attempt, aktuell worker/lease/fence, giltigt publiceringskvitto och godkänt projekt. Returnera exakt identity, fence (positivt heltal), trusted, publication, binding och pin (null eller sparad bindning).
- trusted: DB-fält till register_published, inklusive task_id/run_id/run_attempt/commit_sha/typ och projekt_slug för projekt. publication: exakt steg publicerad, commit, ref.
- binding: exakt task_id, commit, ref, team_id, project_id, repo_id och root_directory ur betrodd konfiguration. pin: exakt DeploymentLookup.PIN_FIELDS. Konfiguration måste vara fryst per bygge.
- save(identity, worker_id, fence, pin): atomisk CAS under giltig lease/fence; befintlig pin får aldrig ersättas. Kontrollera full identitet och fälten serverledes. Returnera den vinnande bindningen. read används ändå efteråt; inget lokalt filregister ersätter databasen.
- Backend behöver också en begränsad beständig återhämtningskö för publicerad-men-oregistrerad. Gammal skrivägare nekas och ny ägare kan återläsa samma pin under ny giltig lease. Backend- och kontraktstest krävs för race, omstart, timeout och frånkopplad tidigare ägare.
- DatabaseDenied från porten stoppar utan rå feltext. Övriga fel är okända utfall, inte gissat misslyckande. Skriv inga nycklar, metadata med env eller rå transportfeltext i posten.

## Testbevis
19 nya tester: sparad och osparad timeout, lyckat men ofullständigt svar, konkurrerande vinnare, omstart, förlorad registreringskvittens, ägarbyte/fencing, ändrad konfiguration, fel run/attempt/build, bool som run, manipulerad pin, byte/borttagning av deployment och sanitiserade fel. Ett prov använder riktiga DeploymentLookup och VercelObserver mot simulerad HTTP och kontrollerar en enda sökning över två pass samt ingen Authorization till produkten. Tillsammans med befintliga publicerings-/RPC-/previewprov:125. Simulerad DB/HTTP, inte PostgreSQL- eller liveprov.

## Faktiskt kontrollerat driftläge
- 0 öppna PR före detta arbete, main da6b4dc.
- Migrationslistans senaste post133, version20261019172157. Molnbyggtabell och previewregistrering saknas;134/135 inte i drift enligt registret och den läsande kontrollen.
- zeus_driftstatus nekades utan ägar-JWT. Ingen identitet simulerades för att passera vakten; worker-version är därför inte verifierad.
- Vercels get_project: produktion READY; previewskydd ssoProtection all_except_custom_domains. list_deployments för exakt team/projekt gav403 och Vercel CLI saknas. Commitmatch och previewåtkomst är inte verifierade. Inga tokens kopierades från UI/Vault.

## Fortsatt ordning
1. Claude granskar klienten och levererar atomisk backend enligt porten; komplettera serverprov och smal allowlisttransport först när kontraktet finns.
2. Inventera och torrprova mergade126–135 i beroendeordning enligt gällande installationsvillkor; uppdatera STATUS endast efter faktisk installation/hash/självtestkontroll.
3. Verifiera minsta verkliga Vercelåtkomst och lös skyddad preview utan att läcka nyckel till produkten. Inga skyddsinställningar ändrade här.
4. Koppla separata agent-/test-/publiceringsjobb och återhämtningskö.
5. Fullt godkänt acceptansprov inklusive obligatoriska integrationer, avbrott och återstart. Preview ensam räcker inte.
