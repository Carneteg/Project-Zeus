# Tre badplatser till första byggda sidfil

- Uppdraget är ett isolerat integrationsprov på ägarens beställning den 2 december. Gren `codex/g0-tre-badplatser-byggstart`, bas #1235 på `23dd11246a1970feff03cce385ecf93d617be6fb`.
- Aktuella granskade källor från #1277, #1279 och #1280 är sammanslagna i provgrenen. Inga produktionsdata används.
- Rådsprovet använder verklig agentloop och sparar sina syntetiska slutsvar. Det positiva PG-scenariot tar dessa svar som modellfixtur. Databasen skapar egna idé-, rond-, mandat-, analys-, plan-, order- och jobbobjekt genom ordinarie funktioner.
- Ett simulerat ägarbeslut binder budget och krav i provdatabasen. Extern GitHub, Vercel och modeller är lokala adaptrar. Första projektordern ska faktiskt bygga index.html med tre provplatser i lokal Git.
- Byggkvitto och HTML exporteras som CI-artefakt. Status byggs måste ha observerats före inlämning. Faktisk drift och full produktleverans är egna bevis.
- Nästa steg är kastbar PG16-körning och oberoende granskning av exakt slutversion. Provgrenen ska inte mergas som produktionsrättning.
- Modeller i utvecklingsarbetet följer sessionens Codex-modell. Provet startar inga modeller.
