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

## 524: planer som ersätter en godkänd plan (Tobias 2026-12-28, "Bara planer med alla krav")

433 lämnade varje plan som ersätter en godkänd plan till ägaren. Från 524 godkänner Zeus också en sådan plan, när allt det här gäller:

- Den bär ordagrant varje krav i förslaget som inte är byggt. Är alla krav byggda går planen till ägaren.
- Den kostar högst det som återstår av förslagets kostnad. Den ersatta planen räknas med det som är byggt, och planerarens mål anger samma belopp.
- Den nämner inga webbadresser eller kanalord (426:s lista och 524:s egna ord för betalning, inloggning och personuppgifter) som saknas både i förslaget och i de planer ägaren själv har sagt ja till under förslaget. Listan "ingår inte", ägarens kommentar och varje textfält med "utan", "inte" eller liknande räknas inte som godkända. Gräns: en ny extern tjänst som bara nämns vid namn, utan webbadress, upptäcks inte, och ett ovanligt ord för till exempel betalning kan missas.
- Ägaren har inte sagt nej eller skrivit en kommentar på någon fråga i projektet, styrt om det eller ändrat målet sedan sitt senaste ja, och det jaet hade ingen kommentar. Kraven och mandatet är oförändrade sedan förslaget.
- Den gällande planen är inte spärrad och stoppades inte av pengar, ett tak eller en skyddsregel.
- Ingen del i projektet byggs eller granskas just nu, och planeringen började efter ägarens senaste ja.
- Zeus har inte redan godkänt två planer sedan ägarens senaste ja. 426 och 433 räknar samma kedja.

Planerarens mål listar bara de krav som återstår, också vid en omplanering efter ett stopp (367). Går kortet till ägaren för att en del byggs prövar 433 det inte igen; bara 426 prövar om.
