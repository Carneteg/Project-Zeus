# Automatisk byggplats för godkända projekt

Tobias beställning2026-10-20: nya byggen ska automatiskt få repo och nödvändiga system; utrymme, kvot och andra hinder ska återrapporteras tydligt.

## Flöde

1. Godkännande med byggbudget och publiceringsmandat skapar zeus_projektbyggen.139:s trigger köar en beständig infrastrukturpost i samma transaktion. Befintliga godkända projekt köas också, utan ändrade historiska uppdrag.
2. Zeus approved project infrastructure kör betrodd kod från main, utan produktcheckout, modell eller genererad exekvering. En femminuters lease binds till projekt, workflow-run och slumpad token. Varje extern skapning föregås av en färsk mandat-/lease-/nödstoppkontroll.
3. GitHub: återanvänd Carneteg/zeus-produkter. Finns det inte får bara en autentiserad Carneteg-användare skapa det, privat och initierat. En tom befintlig main initieras create-only. <slug>/ZEUS-PROJECT.json är en create-only markör för projekt-ID/slug, aldrig en överskrivning av någon annans mapp.
4. Vercel: skapa zeus-<slug> kopplat till samma repo och rätt rootDirectory. Befintligt registrerat projekt väljs med ID; ett saknat registrerat projekt ersätts inte tyst. Återläs name/accountId/repoId/org/repo/rootDirectory. Konflikt stoppas. Konto/team är befintliga Zeus-teamet team_PuWBYrjpPCi6WVCNAvUazNJY när ingen annan ägarinställning finns.
5. Kvittot registrerar bara saknat136-deploymentmål och jämför befintlig vinnare. En befintlig ägarkoppling skrivs aldrig över. Resursberedskap ändrar inte projektbygget till klar och skapar ingen verifierad URL/completed.
6. Hinder lagras som credentials/permission/quota/conflict/transport/configuration/unavailable med github/vercel/system, HTTPstatus och tid. Rå providertext och nyckelvärden lagras aldrig. Oklart externt utfall återläses nästa gång; ingen blind skapningsloop.

## Åtkomst och drift

- Befintligt Actionssecret ZEUS_PRODUKTER_TOKEN används i provisioneringssteget. Saknas det prövas sparad GitHubåtkomst för Zeus under den aktuella leasen. Vercelåtkomst återanvänds från samma säkra lager. Nycklar lämnar aldrig den betrodda processen till modell, gitfiler eller produktmiljö.
- infra_nyckel tillåter bara github/vercel och kräver samma giltiga projekt/run/lease; läsningen loggas utan värde. Den gamla zeus_edge_read_secret används internt och behåller sin legacy auditaktör, kompletterad med projekt/run-händelsen.
- Workflowet har contents:read för Zeus, checkout sparar inga credentials, inga beroenden installeras och ingen genererad kod körs. GitHubproduktnyckeln måste kunna skriva contents och, om repot verkligen saknas, skapa privat repo; Vercelnyckeln måste kunna skapa/läsa projekt i rätt team. Otillräcklig åtkomst visas som hinder, inte som färdig förberedelse.
- Normal kontroll timvis plus manuell/main-push-start. GitHub kan försena scheman. UI varnar efter två timmar utan aktuellt kvitto och pekar på miljögodkännande, anslutningar och Actionskvot. Ett blockerat providersteg ger beständig status även om workflowet kan avslutas normalt.
- Inga nya betalda planer, konton, databaser eller domäner beställs. Andra obligatoriska system måste få egna granskade adaptrar/integrationsbehov innan hela projektet kan kvitteras klart. Denna version förbereder GitHub och Vercel; den påstår inte att godtyckliga tredjepartssystem är provisionerade.
- SPLIT_BUILD_READY är fortsatt False. Full agent→isolering→publicering→återhämtning→verifiering och verkligt acceptansprov återstår. Byggplatsens status ersätter inte exekverarens kapabiliteter.

## Verifiering

39 fokuserade lokala Pythonprov, inklusive återspel utan skrivning, fel marker/projekt/repo/team, kvot, sekretess, återkallat mandat före skapning och snäv PUTtransport; UIproven visar kvot, stoppad automatik och att resurser inte är leverans.139:s sju SQLsjälvtestfall körs i den obligatoriska migrations-CIn. Ingen lokal Postgres eller komplett fullreposvit är påstådd. Oberoende Claude-review krävs före merge/installation och riktig workflowkörning krävs för driftbevis.

Officiella kontrakt: https://docs.github.com/en/rest/repos/repos ; https://docs.github.com/en/rest/repos/contents ; https://vercel.com/docs/rest-api/reference/endpoints/projects/create-a-new-project ; https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule


## Fynd rättade före drift

Claude fann att ett befintligt136-mål kunde kasta fel utan att spara hindret. Resultatfunktionen lagrar nu konflikten som blockerad, och klienten accepterar databasens blockerade kvitto framför sin lokala resurskontroll. Varken136-mål eller gammal Vercelkoppling skrivs över. En tom befintlig Vercel-IDplats får resurs-ID utan URL/klarstatus, för kompatibilitet med081.

Självtestet kontrollerar utgången/gammal lease, nyckelport med fel lease och exakt rätt spärrorsak, annan nyckeltyp, befintligt konfliktmål oförändrat med synligt hinder, pausat mandat, nödstopp, authenticated utan nyckelrätt och annan användares direkta RLS-läsning. Prov med tomt Vault får inte maskera en borttagen guard. Allt sker inom rullat block, utan nätanrop eller verkliga nyckelvärden.

Klienten nekar också en befintlig omärkt mapp och kontrollerar den nya mappen efter sin create-only markör, så en namnkonflikt inte blir ett övertagande. Om DB kvitterar konflikt blir status blockerad även när APIkontrollen var grön.43 fokuserade Pythonprov och UIgrupper är gröna lokalt. Stale-flaggan ingår i renderingssignaturen så en oförändrad rad varnar efter två timmar vid nästa polling. AktuellCI/Claude-review på senastehead krävs.
