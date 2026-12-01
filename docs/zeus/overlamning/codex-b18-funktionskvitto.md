# B18 funktionsprov i leveranskvittot

- Mål: en godkänd byggorder utan prisvisning kan få komplett leveranskvitto.
- Ägare / reserv: Codex / Claude. Gren `codex/b18-funktionskvitto`.
- Byggordern kan beställa upp till fem unika element med `WEBBPROV: vattenstand | tal | cm` eller `WEBBPROV: ort | text | Göteborg` som klart-när-rader. Använd id på den färdiga sidan. Tal kräver angiven enhet. Text matchar exakt efter att avläst text normaliserats. Det här provet gäller produktion efter merge.
- Vid publicering läser Chrome namngivna textvärden i en isolerad kontext. Provet kräver unika id:n, kontrollerar beräknad stil och textens geometri och utesluter reservtext, stängda kontroller och text under synliga laddningslager. Täckningen bedöms på några punkter på den renderade texten. Datakällans aktualitet kräver eget prov.
- Databasen prövar de lästa värdena mot orderns godkända kriterier, kvittots adress, merge-SHA och provstart. Kvittot sparar kontrollernas utfall. Samma Vercel- och besöksgrindar som 376 gäller. Webbläsaren öppnar projektets produktionsalias och avläser ingen separat commitmarkör från sidan.
- En order utan WEBBPROV-rad använder det befintliga prisprovet. En ogiltig WEBBPROV-rad ger saknat funktionsprov. Tidigare klara kvitton bevaras.
- 387 gav 10/10 ovanpå både 376 och 380 i lokal PG16 och återställningen återgav respektive originalkälla. Det historiska 376-provet och dess tio mutationer passerade med 387 installerad i utgångsbasen. Lokala Chromium-prov kontrollerar synlighet. Molnets hemlighetsfria preflight prövar samma låsta Playwright och sandboxade process som byggarbetet, på en lokal adress utan externa anrop från fixturen.
- Vid G0-omprovet behöver den godkända vattenståndsordern ha sina uttryckliga WEBBPROV-rader. Första provet före 387 gav `saknas: ["webblasarprov"]` trots noll priser och fungerande sidladdning.
- #1198 vilar. Samordna dess omförsök med den nya provtypen innan båda går vidare. 378:s QA-texter behöver känna igen `funktionsprov`. 380 och 387 rör samma kvittobedömning. Om 387 installeras först behöver en senare 380 ta med funktionsgrinden. Vid gemensam testkedja behöver de historiska återställningsproven prova källorna i ordning 387, 380 och 376.
- Byggordrar godkända på första försöket: 14 av 42 enligt avläsningen den 1 december kl. 06.14 CET.
