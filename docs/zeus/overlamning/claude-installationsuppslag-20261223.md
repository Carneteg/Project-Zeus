# claude-installationsuppslag-20261223

Gjort: `cloud/github_app.py` gör om uppslaget av GitHub-appens installation när GitHub inte svarar, i alla tre
nyckelfunktionerna (projektens organisation, självbygget och importerade repon).

Varför: ett projektbygge 2026-12-23 stannade på `stage=lookup kind=transport status=unknown` innan kod hämtats eller
någon modell anropats (körning 51207170042). Samma fel stoppade byggen 2026-12-09 och 2026-12-22, och båda gick igenom
steget vid nästa körning.

Avgränsning: bara läsningen görs om, högst fyra försök. POST som utfärdar nyckeln görs inte om, eftersom ett tappat svar
kan lämna en giltig nyckel som ingen kan återkalla.

Avbrott: `_bounded_request` gör om även SIGTERM-hanterarens undantag till `PublicationPending`. Uppslaget går därför igenom
undantagskedjan och försöker igen bara när varje led är ett nätfel. Ett avbrutet bygge stannar direkt, som förut.

Granskningsrunda 1: UNDERKÄNN d6d3fa97 (avbrottet svaldes, och löftet om POST var bara provat i en av tre funktioner).
Båda är rättade och har prov.

Återstår: ny fristående granskning, grön CI och Tobias mergebeslut (`cloud/github_app.py` står på C-listan). Felet som
blir kvar efter fyra försök heter fortfarande `installation` och hamnar i felkön som förut.
