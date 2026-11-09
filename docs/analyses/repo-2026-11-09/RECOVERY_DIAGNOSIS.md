# Återhämtning: verifierad grundorsak och rapportkontrakt

Datum: 2026-11-09. Ansvarig: Codex. Kodbas: `3efbfd2d0a38e5c85bde8609213371917fe34c9d`.

## Två skilda uppdrag

Den godkända externa analysen M1–M6 finns i [ägarunderlaget](https://docs.google.com/document/d/1hid28zyS6Aeepz_B9otYW8HP_APaq6DFbaFdH6dKubc/edit). M1 är en inventering av Zeus. Sökning i agent_tasks efter Paperclip, M1_ZEUS och EXTERNA_REPON samt GitHub-ärenden efter Paperclip gav inga träffar vid kontrollen. Detta bevisar inte att inget annat registreringsnamn finns. Någon misslyckad extern M1-körning är **Ej verifierad**.

De tidigare 11,6901 kr hör till **Polymorphics** task `6aa78287-e0ae-44aa-8bff-1c00ee7cda42`, inte till en verifierad extern M1-körning. Projekt, godkännanden och kostnader hålls åtskilda.

## Verifierad felorsak för Polymorphic-körningen

[Jobblogg 129007898817](https://github.com/Carneteg/Project-Zeus/actions/runs/42570936279/job/129007898817) visar först ett textsvar utan verktygsanrop, därefter omförsök och `SAFETY STOP: model response reached max_tokens` kl. 06:10:08 UTC. Uppdraget är `failed`, målet innehåller 614981 tecken. Källkoden `desktop_agent_v1_2.py:55` sätter MAX_TOKENS=16000; `cloud/worker.py` begränsar vidare mot klassens tak; läst `zeus_klasser.skriva.max_tokens_tak=16000`. Felet är modellsvarets utdatagräns vid omförsöket efter felaktig svarskanal. Det finns inget belägg för ett avslag på databasens rapportlängd.

Agentloopen accepterar verktygsanrop; enbart text slutför inte uppdraget. Projektbaslinjens befintliga kontrakt är `finish_task.summary` med kort motivering och ett inhägnat JSON-block (rapport, framtid, gap), validerat av `zeus_projektanalys_ur_uppdrag`. Ett utkast i loggen är inte en accepterad rapport. Vilken enskild rapportsektion som förbrukade mest av den avbrutna andra utmatningen är **Ej verifierat**. Ingen färdig analys eller byggstart/Proceed har verifierats för detta försök.

Bevarat: ägar-ja `2c181ae4-eee8-48d1-ba83-765b29b962b0`, misslyckad task, loggar, modell- och molnkvitton, [manuellt underlag](https://github.com/Carneteg/Project-Zeus/issues/670#issuecomment-6733693331). Historik: modell 11,2901 kr + moln 0,40 kr = 11,6901 kr; detta får inte flyttas till Zeus M1.

## Kontrakt för den externa analysen

Här krävs fristående UTF-8 Markdown-filer, inte att Zeus inventering pressas genom Polymorphics projektbaslinje-JSON. `SUBMISSION_PROBE.md` har skrivits till separat dokumentationsgren och återlästs med exakt samma innehåll före delanalyserna. GitHub-commit för provet: `4d9b85b002c7df697816906c891725de5598cffd`.

M1.1–M1.4 får högst cirka 2500 ord var, egna filägare och beständig sökväg. Större bevis ligger i separata underlag. Varje fil sparas och jämförs med återläst innehåll innan M1.5. Endast misslyckad del görs om. M1.5 länkar delrapporterna. Inga generella token-, mandat- eller orkestreringsgränser ändras. Ingen produktion ändras och ingen blind betald omkörning startas.

Kostnad för denna Codex/ChatGPT-analys i SEK är **Ej verifierat**; inga nya Zeus-modellanrop eller reservationer har initierats i återhämtningsarbetet. Detta är inte ett påstående om kostnadsfri körning.
