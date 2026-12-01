# codex-agentbrygga-1238

- Mål: neutral tvåvägspilot i molnet, med verifierbara korrelations-ID, eventkvitton, modellkvittens och stopp.
- Ägare / reserv: Codex / Cursor; Claude äger DB- och driftsteget enligt aktuell kanon.
- Gren: `codex/zeus-agentbrygga-1238`; `db136e35` och `5ebc2f34` GODKÄNN EFTER RÄTTNING; tredje rättningscommit. Ingen PR ännu (befintlig Codex-kö över 3–5).
- Gjort: lokal testbar Node-server, OAuth-verifiering/sessionkontroll, krypterad prenumeration, CAS/outbox, signerade callbacks och fast Claude-rutinadapter. Slutlig atomisk dispatchgrind inkl mottagarroll, stopp/race, återkallad access, kvittoavstämning, verifieringscache, rotation/TTL, audience och gemensam config. Preview-fixtur; inget i prod. 13/13 riktade node:test med mockade externa mottagare.
- Nästa steg: ny fristående källgranskning på rättningscommit, ordinarie lås-/CI-prov; native SQL i isolerad godkänd provmiljö och OAuth-bevis, därefter verkliga kontoanslutningar under ägarens nyckel-/behörighetsbeslut.
- Hinder: ingen isolerad molnmiljö finns; dependency lock ej framställd i nätbegränsad miljö. Verklig modell- och eventkommunikation ej verifierad. Inget nytt API-anrop till modellerna eller betald tjänst i detta bygge.
- Senast uppdaterad: 2026-12-01 18:01 CET av Codex.
- Andel byggorder godkända på första försöket: 14 av 42 (SELECT 2026-12-01 18:01 CET mot `zeus_byggorder`; status godkand och forsok=0).

# Tillägg efter ägarbeslut 2026-12-01

- Tobias godkände isolerad pilot inom befintliga konton, nya strikt avgränsade testnycklar/behörigheter, 50 SEK totalt, ingen produktionsåtkomst. Ingen extra Claude-användningskredit.
- Föregående commit 63dd20d8: fristående källgranskning GODKÄNN, endast källkod. Senaste kandidat kompletterar med Supabase Auth-hook, samtyckessida, SDK, bundling och native SQL-fixtur. Ny fristående granskning krävs på denna version.
- Native SQL PASS i separat Supabase-preview `fazicbilrtdafecsyovp` (with_data=false); rollback verifierat: 0 auth users, 0 OAuth clients, 0 access/settings, version/expiry 0, runtime NOLOGIN, ingen obehörig schemaåtkomst. Testet avgränsat till syntetiska rader; inga riktiga token/kontoanslutningar. Dashboard markerade preview Unhealthy efter äldre migrationsreplay; riktad SQL fungerade. Inte production-ready.
- Lokal npm-test: 15/15. Lockfil + SDK-bundle + native Vercel-build återstår (lokal registry ENOTFOUND). Vercel-connector create_project svarade 403; CLI saknade fungerande login. Vercels ägar-UI visade alternativ för tomt separat projekt. Ingen befintlig produktionsvärd återanvänds.
- Status: inte installerad, verklig modellkommunikation och eventkvittens ej verifierade. Inga produktionsdata, merge eller nya stående modell-API-kostnader.
# Tillägg: avskild värd, avstängd databas och källrättning

- Vercel-ägar-UI skapade tomt projekt `zeus-agentbrygga-1238`, ID `prj_EKoXYKuGbG5oA9Ri8QyCdk6tLgXK`, ingen Git-koppling, ingen deployment, ingen integration eller hemlighet, inget produktionsbyte. API-get på exakt projekt-ID i rätt team returnerar 404. Existerande ChatGPT OAuth-behörighet visar läs/skriv till auktoriserade projekt utan UI för att lägga till ett enskilt projekt. Ingen bred ny auth-grant och ingen omkoppling av befintlig integration. Endast ny avgränsad åtkomst till just detta projekt behövs; alternativt godkänd isolerad uppkopplad byggväg.
- Supabase-preview `fed37f58-d2b1-46da-8cf1-7ede462bfd44` återställd med noll provrader, avslutad efter MIGRATIONS_FAILED för äldre replay och sedan raderad; verktyget bekräftade success, lista visar enbart main. Ingen fortsatt preview-kostnad. Exakt debiterat belopp har ännu inte verifierats. Inga betalda Claude-anrop.
- 39ee68f7 fristående GODKÄNN EFTER RÄTTNING. Ny exakt per-klient scope-mängd i UI, signerat token och Auth-hook; tidigare icke-verifierbart samtycke nekas, samtyckets user.id måste matcha testägaren. 16/16 lokala prov. Först säkras isolerat native scope-prov (SQL-test uppdaterat men ej omkört efter preview-stängning) och faktisk discovery, lock/CI/SDK-bundle; därefter realprov. Ingen A2A ännu, inget pass på faktisk modellkommunikation.