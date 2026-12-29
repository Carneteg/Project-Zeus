# Produktförslagsfasen: plan

Tobias 2026-12-08 08:14: "bra då tar vi från skiss till att implementera det i zeus". Idé och tillägg: idékö punkt 45 ([IDEKO.md](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/IDEKO.md)). Skiss: https://claude.ai/artifact/NnMRvLhxj3ypvXYsdAt3oj

## Vad som redan finns och återanvänds

| Behov | Finns i dag | Används så här |
|---|---|---|
| Ett ja per projekt | 408: ägarens ja på idékortet räknas som ja på baslinje, avsikt och plan | Förslagets ja tar plan-ja:ts plats i alla projekt före deras nästa plan (se punkt 5) |
| Sparade beslut | 265: `zeus_projekt_avsikt` (nyckel, värde, ägarens citat, versioner, aldrig överskrivet) | Svar på Zeus frågor sparas här; Zeus läser före varje förslag |
| Ytor | 265: nycklarna `hemsida` och `adminsida` | En mockup per yta |
| Krav | `zeus_projektmandat.acceptanskriterier`, `board_projects.goal_*` | Förslagets högst 5 krav skrivs dit vid ja och följer med till plan och slutprov |
| Projektledare | 390/410 (verkställer, startar före första planen) | Sammanställer förslaget |
| Roller | 375 (pm, em, utvecklare, qa, granskare, drift, ekonomi) | Designer saknas och läggs till |
| Notis | Webbläsarnotis för nya beslut medan bryggan är öppen (`59c-paritet-c.js`) | Ny notis när en uppgift är klar |
| Produktförslag med underagent | [PRODUKTFORSLAG-AGENTER.md](PRODUKTFORSLAG-AGENTER.md) (#1284, Codex, ej infört i runtime) | Fasen är den runtime som regeln beskriver |

## PR-ordning

1. **Denna PR:** planen och reservationer (431–433). Ingen kod.
2. **431, datamodell bakom spärr.** `zeus_produktforslag` (versioner, högst 5 funktioner och 5 krav, ytor, teamets rader, kostnad), ägarens RPC:er (godkänn, ändra, nej, svara på fråga), `zeus_agarnotis`. Inställningen `produktforslag.aktiv` är av. Rör inte byggkedjan. C-listad (ny RLS): Tobias summabundna drift-ja.
3. **Kommandobryggan.** Vy enligt skissen (chatt, förhandsvisning, flikar Förslaget, Beslut, Vem gör vad, Byggplan) och notisklockan. Läser 431; visar inget så länge `produktforslag.aktiv` är av.
4. **432, designerroll.** Efter att 430 är i drift. Rollpaket `docs/zeus/roller/designer.md` med skills (mockup per yta, designgranskning, tillgänglighet, UX-text, designsystem). Anropas av projektledaren, EM eller Zeus.
5. **433, växeln.** För alla projekt, även Vatten, Pant och Elpriskollen före deras nästa plan (Tobias val 2026-12-08 08:17): förslag före plan, förslagets ja ersätter 408:s plan-ja, krav till mandat och slutprov, notis när en uppgift är klar. Kräver Tobias ja (ändrar ägarbeslutet i 408). Ägarbeslutet förs in i `AGARBESLUT.md` i en egen PR som Tobias mergar.

## Leveransen 11/12

431–432 rör inte byggkedjan. 433 gör att Vatten, Pant och Elpriskollen får ett förslagskort före sin nästa plan. Det kan försena dem före 11/12; Tobias valde det 2026-12-08 08:17 och accepterade risken. En plan som redan är godkänd påverkas inte. Inga ändringar i 426, 429 eller 430:s filer.

## 524: planeraren får veta vilka krav som återstår (Tobias 2026-12-28, "Nej, förbättra bara planeraren")

Vem som godkänner en plan ändras inte. En plan som ersätter en godkänd plan går till ägaren som förut, utom de rent tekniska omplaneringar som 426 godkänner.

- 433:s mål listar bara de krav som inte är byggda när projektet har en gällande plan (den godkända, annars den senaste spärrade), och de byggda för sig. Beloppet räknar den planen med det som är byggt.
- Omplaneringsmålet efter ett stopp (367) saknade kraven i ägarens förslag. Nu får det de krav som återstår, efter de återstående delarna och före äldre stopprader, om de får plats.

Prövat och bortvalt: att 433 själv godkänner en ersättningsplan som bär alla krav. Skyddet mot nya tjänster var en ordlista, och en ny betaltjänst som bara nämndes vid namn släpptes igenom (granskningsrunda 4 på #1851). 426 använder samma sorts ordlista.

## 527: ägaren godkänner varje byggplan tills vidare (Tobias 2026-12-29)

Reglerna i 408, 426 och 433 finns kvar men svarar inte i ägarens ställe medan 527 är i drift. Varje byggplan väntar på ägarens ja, också när förslaget är godkänt. Undantag: det schemalagda rökprovet kör sin egen testplan utan kort (ägarbeslut 2026-11-20). Ägarens ja och nej, baslinjens Proceed och redan godkända planer är som förut.

Pausen hävs med återställningen av 527. Då ska också texterna i Kommandobryggan tillbaka (`63d-projekt.js`, `50c-ideer-skriv.js`, `67-produktforslag.js` och `67b-forslag-i-beslut.js`), liksom `docs/BESLUTSKO.md` och `tests/test_forenklad_brygga.py`. Kort som redan väntar ligger kvar hos ägaren.
