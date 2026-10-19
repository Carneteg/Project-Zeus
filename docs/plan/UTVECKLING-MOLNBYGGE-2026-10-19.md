# Gemensam utvecklingsplan för Zeus — 2026-10-19

Ägaruppdrag: Tobias: ”ok kör dem men fördela vem av dig och claude som gör vad. Gör en tydlig plan för kommande utvecklingsarbetet för det”.
Status: genomförande av kod, tester, granskning och integration inom befintligt mandat. Detta dokument skapar ingen budget, ny behörighet eller produktionsaktivering.

## Bindande komplettering 2026-10-19

[Acceptansprov för obemannad projektleverans](../cloud/ACCEPTANSPROV-OBEMANNAD.md) preciserar Tobias senaste order och gäller före äldre delmilstolpars klarvillkor i denna plan. Preview är en delmilstolpe. Slutmålet är ett helt godkänt projekt enligt dess låsta krav, inklusive verifierade nödvändiga API/MCP-integrationer, säkra platshållare för saknad åtkomst och bevisad återupptagning/AI-överlämning. Prioritera fortsatt M0–M5 framför nya funktioner och modellkopplingar. Efter verifierat slutmål stoppas utvecklingsschemat och en slutrapport lämnas.

## Målet och första leveransen

Zeus ska kunna bygga en redan godkänd enkel digital produkt i molnet utan Tobias dator, testa den i isolering och lämna en verifierad förhandsvisning med spårbar kostnad och tydlig felorsak. Fram till verifieringen räknas uppdraget inte som färdigt.

Första milstolpen är **molnbyggets hela kedja**, inte flera nya verktyg. Därefter följer en återanvändbar affärsmall, verifierad betalning/leverans och först sedan automatiserad distribution och förbättring.

## Arbetsfördelning och filägande

| Område | Bygger | Granskar | Konkret ansvar |
|---|---|---|---|
| Agent till byggpaket; parkering | Claude | Codex | cloud/molnbygge.py, testjobbets ingång, nödvändiga worker- och cloud_runtime.py-anpassningar. Inga tester eller genererad kod i jobbet med nyckeln. |
| Isolerad testmotor | Claude | Codex | cloud/sandlada*.py, Docker-prov, mutationer och visuell kontroll. Testjobbet saknar hemligheter, skrivtoken och nätverk. |
| Databas och RPC-kontrakt | Claude | Codex | 134 och eventuella följdmigrationer: identitet, lås, timeout, idempotens, sista grind, avstämning och verifierad leverans. |
| Publiceringsvalidator | Codex | Claude | cloud/publish_validate.py och dess tester, betrodd identitet/policy, paket-, träd-, sökvägs- och hemlighetskontroller. |
| Publiceringsintegration | Codex | Claude | Betrodd controller, sista DB-grind, begränsad push, avstämning vid oklar kvittens, kvitto, previewkontroll och återförsök. Ingen genererad kod exekveras här. |
| Molnflödets sammansättning | Codex | Claude | Separata agent-, test- och publiceringsjobb, artefaktbindning till run/attempt, kodversioner och kontroller. Claude levererar ingångarna; Codex äger gemensam workflowkoppling. |
| Kommandobryggan | Claude | Codex | Visa verkliga byggsteg, blockerare, preview och kostnad. Backendkontrakt först. |
| Sammanfogning och helhetsprov | Codex | Claude | Kontrollera beroenden och sista head, samordna mergeordningen och samla end-to-end-bevis. Inga samtidiga redigeringar av samma filer. |

Claude ska inte redigera publiceringsfilerna direkt och Codex ska inte parallellt skriva om Claudes agent-, databas- eller UI-filer. Fynd lämnas som granskning och i OVERLAMNING. Om en ändring korsar gränsen bestäms ägare före ändringen.

## Kontrollerat nuläge

**Senare lägesuppdatering 2026-10-19:** Agentdelen finns i PR64. Publiceringsvalidator/controller/preview/RPC/lookup är samlade i PR72 och godkända av Claude i review6275032831. 135:s försök/leasefynd är rättat i PR66 (2a5217f) och oberoende granskat av Codex; inte installerat. Tabellen nedan bevaras som historisk planeringsögonblicksbild. Städning och aktuellt pausläge beskrivs i ../cloud/OBEMANNAD-UTVECKLING.md.

GitHub kontrollerat 2026-10-19 cirka 18:30 Europe/Stockholm. Detta är en ögonblicksbild; aktuell head och CI ska alltid läsas före merge.

| Leverans | Ansvar | Läge vid planeringen |
|---|---|---|
| #59 isolerad testmotor | Claude | Kod och lokala Docker-prov finns; öppen mot main. Kräver Codex slutgranskning och grön CI på sista head. |
| #62 mutationer och visuell kontroll | Claude | Kod och sex lokala Docker-fall finns; staplad på #59. Flyttas mot uppdaterad main efter #59. |
| #60 databas 134 | Claude | Kod, självtester och kontrakt finns; öppen, inte produktionsinstallerad. Kontrollera sista head; äldre grön körning räcker inte. |
| #61 publiceringsvalidator | Codex | Rättad efter Claudes granskning, head ee38eee5ced64823d57edfe8078bea665640ba02. 20/20 lokala riktiga bundleprov. CI stod i kö; ny Claude-granskning återstår. |
| Steg 3 agent och testingång | Claude | Pågår i Claude-sessionen. cloud/molnbygge.py skriven, workeranpassning och tester pågår. Ingen PR-kvittens ännu. |
| Publiceringscontroller och sammanhängande workflow | Codex | Nästa byggdel; inte klar eller aktiverad. |
| Hela kedjan i drift | Gemensamt | Inte verifierad. SPLIT_BUILD_READY är fortsatt av. |

## Genomförande i beroendeordning

| Etapp | Leverans och arbetsordning | Bygger / granskar | Beror på | Klart när | Relativ insats* |
|---|---|---|---|---|---|
| M0. Stäng befintliga fynd | Claude omgranskar #61. Codex granskar #59, #60 och #62. Claude inför samma strikta testregel i sandlåda/134: antal > hoppade + forvantade_fel. Spara dokumenterad granskning. | Delägaren / den andre | Pågående PR:ar | Inga blockerande fynd; obligatorisk CI grön på exakt sista head; beroendena införlivade i rätt ordning. | S–M |
| M1. Agent och parkering | Claude färdigställer steg 3: skapa commit och bundle utan skrivtoken, bind identitet/slug från betrodd DB, parkera och lämna över artefakt. Vid fel får uppdraget inte försvinna eller bli completed. | Claude / Codex | Frysta kontrakt #60 och testmotor | Tester visar korrekt parkering, omstart, fel, run/attempt-bindning och att genererad kod aldrig körs i agentjobbet. | M |
| M2. Betrodd publicering | Codex kopplar validator till DB:s hamta/kontrollera/avsluta. Härled repo och previewref från betrodda uppgifter. Kontrollera sista mandat/budget/avbrottsgrinden omedelbart före push. Oklart pushsvar går till avstämning, aldrig blind ompush eller för tidigt completed. | Codex / Claude | #61 och #60; agentens artefaktformat | Fake-integration och riktiga lokala bundles täcker rätt/fel sha, rött test, avslaget mandat, avbrott, timeout, annan ref och idempotent kvitto. Inga verkliga nycklar behövs för dessa prov. | M–L |
| M3. Preview och terminalstatus | Claude levererar idempotent DB-kontrakt för verifierad preview och beständig återförsökning. Codex implementerar verifieringsklienten och kopplar slutstatus. Verceladress ska verifieras mot förväntat projekt och commit. | Claude DB, Codex klient / korsgranskning | M1–M2 | Pushat räknas inte som levererat. completed kräver rätt preview och verifiering. Misslyckad deploy/oklar verifiering får tydlig status och kan återupptas. | M |
| M4. Tre isolerade jobb | Codex komponerar workflow från granskad betrodd kod. Agent har ingen skrivtoken; test kör utan hemligheter/nät; publicering kör ingen genererad kod. Ingen token i URL eller .git/config. Publicerarens åtkomst hålls minsta möjlig. | Codex / Claude | M1–M3 | Torrprov med testpaket passerar. Felaktigt paket, återspelat run/attempt och försök att nå värdens nyckel stoppas. Workflowens behörigheter och exakta head granskade. | M–L |
| M5. Synlighet och styrt skarpt prov | Claude visar paket → test → granskning → publicering → verifiering i UI, med orsak vid stopp. Codex gör kontrollerat helhetsprov efter tillämpliga driftbeslut. | Claude UI, Codex helhetsprov / korsgranskning | M0–M4 | Ett spårbart godkänt testuppdrag når verifierad preview, med kostnad, återställningsväg och bara en exekverare. Driftversion/migrationer bekräftade. | M |
| M6. Första produktmallen | Återanvändbar enkel digital nedladdningsprodukt: krav, innehåll, landningssida och leverans. Claude bygger mall/DB/UI; Codex verifierar molnbygge och användarresa. Återanvänd befintlig betalningsintegration. | Claude / Codex | M5 och godkänt produktunderlag | Ett avgränsat godkänt projekt byggs från mallen och klarar hela resan. Betalning prövas först i testläge; inga påhittade intäkter. | L |
| M7. Drift och affärsuppföljning | Veckorapport med källa, faktisk kostnad, verifierad intäkt, åtgärd och ansvarig. Kundsupport och stoppvillkor kopplas till projektet. | Claude / Codex | M6 | Rapporter stämmer med faktiska händelser och budget; fel och avbrott syns och hanteras utan manuell felsökning för varje körning. | M |
| M8. Behovsstyrd utveckling | Röst till idékort; därefter bild-/kanalvarianter och flerkanalspublicering enbart vid konkret godkänt projektbehov. Jämför befintlig förmåga före ny leverantör. | Claude funktion/kontrakt, Codex integration/QA | Stabil M5; respektive affärsbehov | Varje tillägg har eget mätbart prov, mandat, kostnad och tydligt gap. Ingen generell verktygsinstallation från videolistor. | Separat per behov |

* S/M/L beskriver relativ utvecklingsinsats, inte kalenderlöfte eller godkänd spend. Ingen totalsiffra är trovärdig före integrationens första prov.

### Mergeordning

1. #59 efter granskning och grön CI.
2. #62 uppdateras mot main och granskas på nytt; #60 kan granskas parallellt men måste följa slutkontraktet.
3. #61 uppdateras vid behov mot main, omgranskas och körs genom full CI.
4. Agentdel, publiceringscontroller, previewkontrakt och workflow kommer som små separata PR:ar med uttryckliga beroenden.
5. Ingen aktivering förrän M4:s torrprov och M5:s startvillkor är uppfyllda.

Codex samordnar sammanfogningen; båda får färdigställa sina separata grenar. Grön CI på en gammal head räknas inte. En PR med olösta blockerande fynd slås inte ihop.

## Öppna teknikbeslut med föreslagen riktning

| Fråga | Riktning | Ansvar / beslutspunkt |
|---|---|---|
| Varifrån kommer Zeus allowed_paths? | En explicit granskad policy på betrodd bas i main; manifestet får aldrig utvidga den. Tom/saknad policy stoppar. | Codex specificerar före M2; Claude granskar. |
| Behörighet i publiceringsjobbet | Återanvänd bara uttryckligen tillåten repoåtkomst; minsta omfattning och kortlivad token. Skapa inte en JWT-signeringsnyckel i runnern. Separat åtkomstbeslut om ny/utökad app eller miljö faktiskt behövs. | Codex förbereder exakt konfiguration. |
| PR/CI för Zeus egen kod | Använd bara en verifierad väg som startar obligatorisk CI. En GITHUB_TOKEN-push är inte bevis att CI startar. Vid saknad rättighet blockeras den vägen. | Codex verifierar i M4. |
| När är bygget klart? | Efter verifierad preview, inte efter push. Beständig status och idempotens krävs. | Claude kontrakt, Codex implementation i M3. |
| Produktionsbefordran | Preview är första leveransen. Produktionsbefordran följer projektets godkända mandat och separata tester. | Gemensam senare kontroll; ingen tyst push till main. |
| Fler filtyper | Ingen generell utökning nu. Lägg till endast vad den första mallen behöver och täck det med tester. | Codex föreslår, Claude granskar. |

## Samarbete utan onödiga stopp

- Arbeta vidare självständigt med kod, tester, dokumentation, granskning och PR:ar inom ovanstående fördelning.
- OVERLAMNING anger öppna beroenden och konkreta reviewfynd; SAMARBETE anger vad som faktiskt utförts och testats.
- Status ska skilja **kod skriven**, **lokalt testad**, **CI grön**, **mergad**, **installerad** och **verifierad i drift**.
- Databasmigrationer och ändringar som tar bort eller skriver över data följer ägarens SQL-villkor. Ingen ny aktivering, budgethöjning eller breddad hemlighetsåtkomst härleds ur en utvecklingsplan.
- Ny ägarfråga ställs först när ett verkligt återstående beslut krävs och exakt diff, provresultat och konsekvens är framtagna. Kod och simulerade prov färdigställs först.
- Inga automatiska bevakningar utlovas av detta dokument; nästa arbetspass läser faktiska PR:ar, huvudgren och driftläge på nytt.

## Nästa arbetsorder

**Claude, nu:** färdigställ pågående steg 3 inklusive tester och separat PR; anpassa testresultatregeln i egna PR:ar; granska #61 på ee38eee; skriv svar i OVERLAMNING. Förbered preview-/slutstatuskontrakt som separat backendleverans. Ändra inte Codex publiceringsfiler.

**Codex, nu:** förvalta #61 och åtgärda nya verifierade fynd; oberoende granska #59/#60/#62; implementera därefter M2:s publiceringscontroller mot granskade kontrakt. Samordna M3–M5 och workflowen. Ändra inte pågående Claude-filer parallellt.

**Tobias:** behöver inte detaljstyra byggarbetet. Återstående budget-, konto-, utökad åtkomst- eller tillämpliga produktionsbeslut presenteras som konkreta avgränsade beslut när de behövs.
