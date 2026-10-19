# Referensprojekt: TypeScript och modellval

Sammanställt av ChatGPT på Tobias uppdrag, 2026-10-17. Underlag för granskning, inte beslut om implementation eller ny driftplattform. Ingen källkod från projekten har importerats genom detta dokument.

| Projekt | Funktion enligt projektets dokumentation | Möjligt värde för Zeus | Begränsning |
| --- | --- | --- | --- |
| [Aider](https://github.com/Aider-AI/aider) | Kodredigering i befintliga repon, kodkarta och architect/editor-läge med två modellanrop | Referens för TypeScript-redigering och uppdelning mellan planering och ändringar | Verktyget är skrivet i Python. Två steg kan öka tid och kostnad. Apache-2.0 enligt repo. |
| [LiteLLM](https://github.com/BerriAI/litellm) | Modellanslutningar, kostnadsspårning, routing och fallback; dokumenterar även automatisk routing | Jämför adapter- och routingmönster med Växeln | Överlappar Växeln. Kontrollera LICENSE och separata enterprise-villkor per fil/funktion före återanvändning. |
| [RouteLLM](https://github.com/lm-sys/RouteLLM) | Routing mellan starkare och billigare modell utifrån prompt och kalibrerad tröskel | Referens för uppdragsbaserat modellval | Inte en färdig optimerare för Zeus TypeScript-arbete. Kalibrera på egna uppdrag; vissa routrar använder embeddings. Kontrollera licenser för kod, vikter och data separat. |
| [Vercel AI SDK](https://github.com/vercel/ai) | Leverantörsoberoende TypeScript-API, strukturerade svar och verktygsanrop | Referens för TypeScript-baserade modelladaptrar och verktyg | Väljer inte automatiskt bästa modell för varje uppdrag. Standardexempel kan använda Vercel AI Gateway; direkta leverantörsadaptrar finns. Kontrollera licens per paket före kopiering. |

## Rekommenderad utvärdering

Förslag från ChatGPT, inte uppmätt effekt:

1. Behåll Växeln som ingång för modellanrop och budgetkontroll. Undvik en andra fristående gateway eller kö utan uttryckligt arkitekturbeslut.
2. Klassificera uppdrag efter typ, komplexitet, risk, kontextbehov och nödvändiga verktyg. Välj bara bland modeller som är tillåtna och har klarat relevanta tester.
3. Börja enkla uppdrag med en billigare kvalificerad modell. Eskalera vid dokumenterat misslyckande, med begränsat antal försök och budgetkontroll inför varje anrop.
4. För TypeScript: bedöm verkliga ändringar med projektets typkontroll, lint, tester och vid behov webbläsartester. Mät kostnad per godkänd leverans inklusive routing, granskning och omförsök.
5. Använd tidigare identifierade Promptfoo för jämförbara uppdrag och Langfuse som möjlig referens för spårning. Modellnamn, pris och resultat ska kunna uppdateras utan hårdkodade leverantörsrankningar.
6. Återanvänd utvalda mönster först efter filgranskning. Bevara licenser och upphovsrätt. Inga nya konton, köp, behörigheter eller produktionsändringar följer av denna lista.

## Primärkällor

- Aider architect/editor: https://github.com/Aider-AI/aider/blob/main/aider/website/docs/usage/modes.md
- LiteLLM automatisk routing: https://github.com/BerriAI/litellm-docs/blob/main/docs/proxy/auto_routing.md
- LiteLLM licens: https://github.com/BerriAI/litellm/blob/main/LICENSE
- RouteLLM kalibrering och begränsningar: https://github.com/lm-sys/RouteLLM#threshold-calibration
- Vercel AI SDK: https://github.com/vercel/ai#readme

Status: dokumentationsgranskning. Ingen integration eller besparing är verifierad.

Utvalda låsta källreferenser (ts-morph och ast-grep) finns i [referensregistret](../../third_party/references/README.md). Registret innehåller metadata och länkar; inga undermoduler eller produktionsberoenden införs.
