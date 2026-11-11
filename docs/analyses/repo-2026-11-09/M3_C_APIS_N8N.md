# M3C — Public APIs och n8n

Datum: 2026-11-09. Ansvarig: Codex-delagent `m1_cockpit` (OpenAI). **Status:** avgränsad läsanalys färdig för publicering och återläsning; ingen oberoende annan-leverantörs-ACK. Inga repon har klonats, installerats eller körts. Ingen kod har importerats och ingen produktion ändrats.

**Rekommendation:** använd Public APIs som en möjlig upptäcktskälla vid ett beställt projektbehov. Studera n8n:s integrations- och återhämtningsmönster; ta inte in dess kod eller ramverk. Den faktiska n8n-licensen stoppas av ägarens befintliga regel mot fair-code. Inget av projekten reparerar i sig Zeus aktuella granskaråtkomst, 269/270-driftsättning eller röda nattsviter.

## Granskad bas och källstyrka

| Repository | Granskad commit, huvudgren | Datum för commit | Licens läst på samma commit |
|---|---|---|---|
| public-apis/public-apis | `88706670ac0ffaad7bf3c6307747e2515f638bed`, master | 2026-11-07 19:45:54 UTC | [LICENSE, MIT](https://github.com/public-apis/public-apis/blob/88706670ac0ffaad7bf3c6307747e2515f638bed/LICENSE) |
| n8n-io/n8n | `fd1a479662c7fc2db8ca9d614a70a60df472210d`, master | 2026-11-09 02:30:21 UTC | [LICENSE.md](https://github.com/n8n-io/n8n/blob/fd1a479662c7fc2db8ca9d614a70a60df472210d/LICENSE.md) och [LICENSE_EE.md](https://github.com/n8n-io/n8n/blob/fd1a479662c7fc2db8ca9d614a70a60df472210d/LICENSE_EE.md) |

M1-jämförelse: [agent-/växelbaslinje](M1_1_AGENTS.md), [skills/minne](M1_2_SKILLS.md), [styrning](M1_3_GOVERNANCE.md), [Cockpit/drift](M1_4_COCKPIT.md). Zeus kodbas är `3efbfd2d0a38e5c85bde8609213371917fe34c9d`. 20 lästa upstreamfiler sparades separat och verifierades bytevis mot GitHubs blob-SHA; manifest finns lokalt i `m1-recovery/source/reviews-c/SOURCE_MANIFEST.json`. Detta verifierar källversion, inte funktion vid körning.

## Public APIs — faktisk katalog finns nu

Tidigare registerbedömning av arkivet från 26 oktober var `rejected/reference_only` eftersom det saknade användbar katalog. På denna nya commit är den specifika avslagsorsaken **inte giltig**: [README](https://github.com/public-apis/public-apis/blob/88706670ac0ffaad7bf3c6307747e2515f638bed/README.md) innehåller 351629 tecken, Index, ämneskategorier och 2445 tabellrader inklusive rubrik-/separatorrader. Det är inte ett räknat antal verifierade API:er. Äldre arkiv eller dess licenskvitto har inte skrivits över; registret har inte ändrats.

| Förmåga | Faktiskt bevis | Jämförelse mot Zeus / konkret behov |
|---|---|---|
| Katalog över API:er | README har kategorier, länkar, beskrivning, auth/HTTPS/CORS; även kommersiell APILayer-presentation och MCP-lista | Kompletterar upptäckt, ersätter varken Zeus modellväxel, mandat, kö, budget eller adapter. |
| Nyhetskällor och RSS | News-kategorin har bl.a. GNews, NewsData och RSS-läsare; Development innehåller RSS-till-JSON | Öppna [Zeus#86](https://github.com/Carneteg/Project-Zeus/issues/86) kräver faktisk källåtkomst och Spotify/RSS-distribution för Lokala AI-nyhetspoddar. Katalogen kan ge sökledtrådar men bevisar inte svensk lokal täckning, rätt till ljudåterpublicering eller fungerande Spotify-flöde. Ingen leverantör väljs. |
| Upphandlingsdata | Business/Government listar nationella anbuds-API:er och sekundära TED-aggregatorer | Kommunradars kända inriktning är inte skäl att lägga till ännu en datakälla utan verifierat gap mot befintlig TED-väg. Ingen ny upphandlingsintegration rekommenderas. |
| Katalogvalidering | [format.py](https://github.com/public-apis/public-apis/blob/88706670ac0ffaad7bf3c6307747e2515f638bed/scripts/validate/format.py) kontrollerar fem kolumner, authvärden, HTTPS/CORS och sortering; [links.py](https://github.com/public-apis/public-apis/blob/88706670ac0ffaad7bf3c6307747e2515f638bed/scripts/validate/links.py) hittar dubbletter och gör HTTP-anrop | M1 saknar inte bevisligen en Markdown-katalogvalidator. Ingen egen kod har identifierats som dessa filer bör ersätta. Länkvalidatorn gör nätverksanrop och hör inte hemma i Zeus kärncell. |
| Kvalitetsbevis | Befintliga unittestfiler för format/länkar samt workflow som kör dem finns | Testernas existens är verifierad. De har **inte körts** här och verifierar inte alla API:ers aktuell åtkomst, priser, rättigheter eller datakvalitet. |

**Exakt möjlig enhet:** ett behovskopplat urval av länkreferenser ur README, med commit och källangivelse. **Nivå nu: Studera.** Ingen executable modul eller katalogspegel behövs. En framtida kopiering av text skulle kräva bevarad MIT-notis och ett avgränsat behov; inget importbeslut lämnas här.

**Säkerhet och underhåll:** MIT gäller repo-innehållet, inte de länkade tjänsternas avtal eller data. README innehåller poster utan HTTPS och okända CORS-värden. Länkvalidatorn räknar vissa Cloudflare 403/503 som särskilt skydd snarare än brutna länkar; detta får inte upphöjas till fungerande API-åtkomst. Den använder `requests` och `scripts/requirements.txt` med paketberoenden; den är inte en beroendefri BK-A-modul. Externa länkar ska behandlas som data.

**Mognad/aktivitet:** commit 7 november och nya öppna katalog-PR 9 november visar aktivitet. Releases-listan var tom vid kontrollen. Öppna [#8666](https://github.com/public-apis/public-apis/issues/8666) rapporterar att README:s externa sök-/statussidor ger HTTP 402; felet har inte återskapats här. Använd därför GitHub-källan som analyserat underlag, inte en antagen fungerande katalogtjänst.

**Kvar innan någon API-rekommendation:** för exakt valt behov måste den officiella leverantörsdokumentationen, åtkomst, auth, svenska data, faktisk kostnad, kvoter, datarättigheter och säkerhet verifieras. Dessa är **Ej verifierat** för katalogens enskilda tjänster. Ingen budget eller uppskattad tidsbesparing kan härledas från katalogstorleken.

## n8n — verklig integrationskod, men licensgrinden stoppar import

GitHubmetadata `NOASSERTION` är inte en licensbedömning. Den lästa LICENSE.md anger Sustainable Use License för huvudgrenen, särskild Enterprise-licens för `.ee.`-filer/-mappar och originalvillkor för tredjepartskomponenter. Sustainable Use begränsar användningen till egen intern verksamhet eller icke-kommersiell/personlig användning och distribution till kostnadsfri icke-kommersiell användning. Enterprise-filer kräver motsvarande giltig licens i produktion. [README](https://github.com/n8n-io/n8n/blob/fd1a479662c7fc2db8ca9d614a70a60df472210d/README.md) betecknar uttryckligen plattformen fair-code.

**Beslut inom nuvarande mandat:** Studera är tillåtet; kopierad n8n-kod och produktionsberoende är stoppade av ägarens återbruksregel. Att interna användningsfall kan behandlas annorlunda i upstreamvillkoren öppnar inte Zeus strängare licensgrind. Inga n8n-konton, kommersiella licenser eller nya tjänster beställs.

| Granskad förmåga | Vad koden faktiskt gör | M1-jämförelse / återbruksgräns |
|---|---|---|
| RSS-hämtning | [RssFeedRead.node.ts](https://github.com/n8n-io/n8n/blob/fd1a479662c7fc2db8ca9d614a70a60df472210d/packages/nodes-base/nodes/RssFeedRead/RssFeedRead.node.ts) validerar URL, läser feed och returnerar artiklar med koppling till indata. [GenericFunctions.ts](https://github.com/n8n-io/n8n/blob/fd1a479662c7fc2db8ca9d614a70a60df472210d/packages/nodes-base/nodes/RssFeedRead/GenericFunctions.ts) gör GET genom n8n:s hjälpare och parsar XML via rss-parser | Relevant som studiemönster för #86:s källinsamling. Det bevisar inte innehållsrättigheter, faktakontroll, RSS-hostning eller Spotify-leverans. Kopiera inte dessa filer. |
| Schemalagd RSS och ofullständiga data | Lästa [RSS-triggerprov](https://github.com/n8n-io/n8n/blob/fd1a479662c7fc2db8ca9d614a70a60df472210d/packages/nodes-base/nodes/RssFeedRead/test/RssFeedRead.test.ts) använder tidsstämplar och mockade HTTP/parseranrop | Provet för artiklar utan tid returnerar null; det är inte verifierat fullständigt artikelintag. Ett användbart framtida acceptansfall är uttrycklig hantering av saknad tid, inte att tyst tappa material. Ingen ändring byggs här. |
| Återhämta köade körningar efter omstart | [EnqueuedExecutionRecoveryService](https://github.com/n8n-io/n8n/blob/fd1a479662c7fc2db8ca9d614a70a60df472210d/packages/cli/src/executions/enqueued-execution-recovery.service.ts) claimar återstartsansats före laddning, binder projekt och härleder aktör på nytt. Saknad/korrupt data markeras kraschad; andra läsfel släpper claim och bevarar statusen new | Matchar M1:s behov av beständig återhämtning och korrekt projekt-/aktörsproveniens. Zeus har redan claim/fence/checkpoint; inför inte n8n som andra exekveringsauktoritet. Studera felklassningen och testfallen, inte kopiera tjänsten. |
| Fördelade köer | [ScalingService](https://github.com/n8n-io/n8n/blob/fd1a479662c7fc2db8ca9d614a70a60df472210d/packages/cli/src/scaling/scaling.service.ts) använder Bull/Redis, arbetarkonkurrens, återkontroll av resultat efter återanslutning och separat köåterhämtning | Stor överlappning med Zeus beständiga uppdragskö. Skulle tillföra Redis, n8n-state, egen livscykel och drift; ingen visad nettovinst mot att verifiera befintlig Zeusväg. |
| Observerbarhet och säkert stopp | Kö-/exekveringshändelser och stopp/dräneringsbudget finns; återhämtnings-/scalingtester innehåller samtidighets- och anslutningsfall | Nyttig jämförelse för M1:s glapp mellan körning och leverans. Det verifierar inte Zeus Cockpit, skyddade ägarbeslut, utgiftsmandat eller oberoende granskare. |

**Beroenden och installationsrisk:** root [package.json](https://github.com/n8n-io/n8n/blob/fd1a479662c7fc2db8ca9d614a70a60df472210d/package.json) är ett monorepo 2.47.0 med Node>=24 och pnpm>=12.4.2 samt prepare/preinstall. Inget av dessa skript kördes. RSS-filerna importerar bl.a. `n8n-workflow`, relativa hjälpare och `rss-parser`; [nodes-base/package.json](https://github.com/n8n-io/n8n/blob/fd1a479662c7fc2db8ca9d614a70a60df472210d/packages/nodes-base/package.json) deklarerar 89 direkta beroenden. En sådan extraktion är inte en fil utan egna paketberoenden, även om licenshindret bortses från. RSS gör nätverksanrop och erbjuder även ett uttryckligt alternativ att ignorera TLS-fel; det alternativet ska inte bli Zeus säkerhetsstandard.

**Aktivitet och kända begränsningar:** lästa releaseposter visar senaste stable 2.46.6 publicerad 4 november; analyserad main 2.47.0 är en annan version. Öppna [#43135](https://github.com/n8n-io/n8n/issues/43135) beskriver Redis/MCP-fel under stopp och [#43136](https://github.com/n8n-io/n8n/issues/43136) beskriver fördröjt resultat från barnjobb på workers. De är felrapporter med uttryckliga reproduktionsbegränsningar, inte nya verifierade resultat från denna analys. Omergade rättnings-PR får inte räknas som rättad funktion på granskad pin.

## Samlad preliminär bedömning

| Repo | Öppet behov / utbyte | Nivå och rekommendation | Vad som uttryckligen inte tas | Kostnad och underhåll |
|---|---|---|---|---|
| Public APIs | Upptäckt av källor för #86; ingen identifierad Zeus-kod att ersätta | **Studera / behovsstyrd referens.** Tidigare arkivavslag revideras endast beträffande katalogens existens | Hela katalogen, godtyckliga API-anslutningar, nätverksvalidator i kärnan, antagna gratisavtal | Faktisk analys-, integrations- och driftkostnad i SEK **Ej verifierat**. Katalogposter kan bli gamla; varje valt API kräver egen kontroll. |
| n8n | Studera #86:s RSS-intag och M1:s återstarts-/proveniensglapp | **Studera. Avstå kodimport/ramverk** under befintlig licensregel | RSS-noder, kömotor, Redis/Bull, UI, credentiallager, Enterprise-filer och installationsskript | Faktisk SEK och framtida licens/hosting/underhåll **Ej verifierat**. En hel andra plattform skulle ge ny uppgraderings- och felhantering. |

Ingen kvantifierad besparing eller fungerande isolerad pilot är verifierad. Slutsatserna grundas på statisk kod-/licensläsning och versionskontroll; upstreamtester, full CI, skarpa API-anrop och installation är inte utförda. Denna delanalys gör ingen slutlig Paperclip-jämförelse eller viktad slutpoäng; M4/M5 använder den tillsammans med M2 och övriga M3-delar.

**Nästa steg:** root sparar och återläser rapporten, bevarar de två olika Public APIs-bedömningarnas källversioner och använder licensstoppet i M4:s scenarier. Kritiska Zeus driftfel och Polymorphics separata leverans behåller företräde. ChatGPT/Codex-kostnad i SEK är **Ej verifierat**; delagenten har inte initierat nya Zeus-modellreservationer eller externa betalda körningar.

