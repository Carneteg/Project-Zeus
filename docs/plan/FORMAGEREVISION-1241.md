# Revision av projektens tillgångar och operativa förmågor

Avläst 1 december 2026. Detta är F0-underlag för [#1241](https://github.com/Carneteg/Project-Zeus/issues/1241) och den ordinarie [leveransplanen](EXTERNA-FORMAGOR-1241.md). Kodbas vid inventeringen var `24c1ec936f7cf5d78c3fc9951d458424f42eb70b`. Produktionsunderlag kommer från skrivfria SQL-frågor om drift, rättigheter och kvitton. En konfiguration, en lyckad läsning från Codex, ett anrop från Zeus och ett effektprov i en kundprodukt är olika belägg. Projektet ska återanvända den billigaste befintliga vägen som uppfyller kravet. Verktyg som saknar ett godkänt användningsfall ligger kvar som kandidater.

## Behörighetsrevision

**60 aktiva nyckelposter** fanns i `zeus_secrets_oversikt`. I senaste registrerade kontrollen hade 42 status fungerar, 8 okontrollerad, 6 felaktig nyckel, 3 okänd och 1 saldo slut. Noll hade ett registrerat nyckelprov senaste sju dygnen. Tabellen nedan anger antal metadataobjekt. En leverantör kan ha flera nycklar eller arbetsytor. En lyckad modellkörning belägger endast den använda vägen. Revisionen läste inga hemliga värden, nyckelfragment, kundidentifierare eller mottagaruppgifter.

| Tjänst | Aktiva poster / senast markerade fungerar | Återläst användning och nästa kontroll |
|---|---:|---|
| Anthropic, OpenAI | 6/5 respektive 6/5 | 171 respektive 183 klara Växelrader de senaste sju dygnen. Testa rätt projekt, uppgiftsklass och budgetreserv före dirigering. |
| Mistral, DeepSeek, Xiaomi MiMo | 3/2, 8/6, 6/5 | 127, 11 respektive 24 klara Växelrader senaste sju dygnen. Analysera fel per använd väg utan att lägga en fungerande annan nyckel till grund för dess status. |
| Gemini AI Studio, Gemini Vertex EU, Moonshot | 5/4, 6/5, 5/4 | Senast observerade klara rader inom 30 dagar var 17, 12 respektive 22 november. Kräver färskt, rollbundet kvitto för prioriterat bruk. |
| Jev, Instantly | 3/2 respektive 1/0 | Jev saknade klar rad i detta 30-dagarsurval. Instantly hade slut på saldo i den överlämnade avläsningen. Återanvänd annat giltigt underlag för Jev och håll betalda utskick pausade utan beslut. |
| GitHub | 1/1 | Zeus byggar-App läste Elpriskollens låsta `f62191c7` 1 december och tre senare order följdes till produktmerge. Codex egen koppling gav 404 på den registrerade produktrevisionen. Använd projektets tilldelade läsjobb med rätt installation och numeriskt repo-ID. [Produktkörning](https://github.com/Carneteg/Project-Zeus/actions/runs/46571689227/job/142384134651) |
| Supabase | 7/1 | Tre registrerade fel och tre okända. Denna läsanslutning når Zeus produktionsmetadata. Kvittera rätt arbetsyta och operation, ett tekniskt ärende per aktuell orsak. Befintlig driftgrind gäller för varje ändring. [Driftordning](../zeus/DRIFT.md) |
| Vercel | 1/1 | Elpriskollens registrerade team, projekt och alias finns. Denna anslutning fick 404 på projekt/deployment och 403 på listning i samma team. Claude har tidigare läst den historiska produktreleasen. Nästa behöriga läsare ska binda aktuellt alias, deployment och Git-SHA före och efter provet. [Historisk release](https://github.com/Carneteg/Project-Zeus/issues/1134#issuecomment-7300512544) |
| Stripe | 2/1 | En registrerad felaktig nyckel. Signerad webhook och befintligt testläge kontrolleras per godkänt projekt. Samtliga fyra aktiva affärsprojekt saknade bokförda intäktsrader i `board_revenue` vid avläsningen. Kontrollera testhändelse och återspel innan någon skarp betalning kan övervägas. [Befintlig väg](../../supabase/migrations/089_stripe_rattelser.sql) |
| Composio, DeepInfra, Nebius | 0 aktiva | Behåll vilande. En lagrad post medför varken aktiv åtkomst eller nytta för piloten. |

Sju dygn i `zeus_vaxel_log` gav 72,20 kr på rader med status klar, 3,40 kr på fel och 1,39 kr på osäkra rader. Totalt 76,99 kr i loggen. Moln, CI och annan infrastruktur tillkommer. Jämför modellens samlade kostnad inklusive omtag med godkänt resultat i samma projekt och uppgiftstyp. Om sambandet till ett godkänt resultat saknas är kostnaden per resultat okänd. Budgettaket på 5 000 kr/månad i ägarens lägesbild är ingen beställning av nya tjänster. [Försökskostnad](../../supabase/migrations/204_forsokskostnad.sql)

**Så slutförs en enskild anslutningskontroll.** För en godkänd order återanvänder Zeus arbetsytans kontrollerade verktyg. Spara tjänst, projekt/arbetsyta, ändamål, minsta rättighet, version, senaste tekniska kontroll, senaste lyckade användning, utgång/rotation, kostnadsgräns och reservväg. Låt teknikärendet äga en nekad rättighet eller frånkoppling. Konton, nycklar, nya pengar och andra ägarfrågor går till ägarens vanliga kö med alternativ. Bekräfta anslutningen genom en tillåten, avgränsad operation och återuppta samma order exakt en gång. Modellen får endast verktygets svar. Prova fel projekt, saknad behörighet, dyrare anrop än reserv, utgången behörighet och dubbla callbacks. Den här avläsningen ersätter inte individuella prov för de 60 posterna. [Nycklar och förmågor](../zeus/FORMAGELUCKOR.md) · [Kommandobryggans uppdrag](https://github.com/Carneteg/Project-Zeus/issues/1243)

## Tjänster att utvärdera vid ett faktiskt behov

| Behov | Befintlig förmåga och bevisgräns | Kandidater och krav före anslutning |
|---|---|---|
| Webbläsare, användarprov och kodkörning | Playwright/Chromium, Docker med avskilt nät, PG16 och verklig lokal Git används i de körda proven. | Standardisera samma order och målversion i befintliga tester. E2B kräver belagd kapacitetsbrist och beslut om kostnad. Webbläsarstyrning mot tjänst utan API behöver tillåten origin, projektkonto och styrda verktyg. [G0-prov](https://github.com/Carneteg/Project-Zeus/actions/runs/46696493708/job/142817828048) |
| Research, källinhämtning, offentliga data | #671, API-katalogen och den officiella källans egen dokumentation kommer först. | Firecrawl, Tavily, Brave Search och Apify är alternativa vägar; SCB och öppna myndighets-API:er kan ge primärkällan direkt. Jämför högst tre kandidater för en konkret fråga, med datum, täckning, lagring och pris. [API-katalogen](../../.claude/skills/api-katalog/SKILL.md) |
| Upptäckt av MCP och aktuell dokumentation | Repoets GitHub-/Supabase-MCP är läsinställningar för klienter. `agent_mcp_servers` hittades i `arkiv_2026_10` med en aktivt markerad arkivrad, och inte i public. | MCP Registry och DeepWiki kan ge uppslag. Verifiera officiell leverantör, tillåtna metoder, projektscope, autentisering och ett faktiskt läsanrop. Agentbryggan kräver separat tvåvägskvitto. [MCP](../zeus/MCP.md) · [#1238](https://github.com/Carneteg/Project-Zeus/issues/1238) |
| Fel, säkerhet, domän och DNS | Befintlig incidentkö, bygg-CI, härkomst- samt licensprov räcker för första G0-felen. Vercels registrerade adress finns för Elpriskollen. | Sentry vid belagd lucka i feldiagnos. OpenSSF Scorecard som ett kompletterande underlag vid extern modul, ihop med filspecifik licens och SBOM. Cloudflare/DNS först vid konkret domänbehov. Testa zonläsning och återställning utan att ändra DNS. [Återbruk](../../cloud/repo_aterbruk.py) |
| Mätning och försök | 091 mäter sidvisningar och 376 refererar till provbesök. De överlappar. | PostHog, Google Analytics och Google Search Console bereds när ett namngivet beslut kräver ny data. Angivna syften, samtycke, dataretention, separat projekt, testtrafik och metod för kontrollgrupp behöver finnas. [Besöksmätning](../../supabase/migrations/091_besok.sql) |
| Betalning, ekonomi och kommunikation | Stripe-testväg, `board_revenue`, `zeus_cell_ekonomi`, befintliga utskick med kontroll och återtag. | Stripe, Fortnox, Resend, HubSpot, Freshdesk och Gmail prövas var för sig mot betalning, avstämning, tillåten mottagare, säljbehov eller support. Testa signerade och upprepade händelser mot testkonto. Avregistrering och återkallelse måste fungera före verkliga utskick. [Utskick](../../supabase/migrations/079_utskick_leverans.sql) |
| Dokument, media, marknadsföring | Projektets eget repo och minne räcker för första underlagen. Ägarens klientåtkomst ger inte Zeus en driftanslutning. | Google Drive, OpenAI för bild, ElevenLabs och Runway kräver konkret produkttillgång och nyttomått. Google Ads, Meta Business och LinkedIn kräver godkänt syfte, kanal, spend och stoppvillkor. [Projektresan](../zeus/PROJEKTRESA.md) |
| Automatisering och leverantörsbyte | Befintlig kö, leasing, återupptagande och versionsbundna händelser ska användas först. | n8n eller annan orkestrering bara om en tillgänglig funktion saknas. Prova dubbel händelse, avbrott, signatur och reserv med rätt scope och budget. Betald provväg förutsätter befintligt kostnadsmandat. [Ordinarie arbetsfördelare](../../supabase/migrations/364_arbetsfordelare.sql) |

## Tillgångsbild för varje aktiv affär

**B** = registrerat och underbyggt enligt noten, **D** = delvis belagt, **?** = saknar tillräckligt underlag, **–** = ingen sådan registrering i kontrollerat fält. Ett streck betyder inte att företaget saknar en extern tillgång. Varje kolumn avser bara det namngivna projektet.

| Tillgång | Elpriskollen | Firecrawl-inspirerad tjänst | Lokal pantinsamling | Claude-BugHunter |
|---|---|---|---|---|
| 1. GitHub-repo | B, registrerat numeriskt ID, känd läsning | D, reponamn väntar på ID | – | – |
| 2. Databas och lagring | D, projektposter i Zeus | D, projektposter i Zeus | D, projektposter i Zeus | D, projektposter i Zeus |
| 3. Test/produktion | D, tidigare publicerad version, tre kvitton, färsk releaseläsning öppet | D, provisionering väntar | – | – |
| 4. Säkerhetskopia och återställning | D, nio lokala C8-prov, produktens skarpa återställning återstår | ? | ? | ? |
| 5. Projektbundna API-rättigheter | D, repo-App och publiceringsmandat belagda | D, mandat och tak finns; anslutning oprövad | ? | ? |
| 6. Domän och varumärke | D, registrerat Vercel-alias | ? | ? | ? |
| 7. Avsändardomän för e-post | ? | ? | ? | ? |
| 8. Betalning | – i projektets Stripe-kontofält | – | – | – |
| 9. Produktanalys och kunddata | D, fem sidvisningar på sju dygn, tre kända orderprov | D, 091 har noll rader i urvalet | D, samma urval | D, samma urval |
| 10. Marknadsföringskanal | ? | D, organiskt mandat och annonser är tillåtna; kanalanslutning oprövad | ? | ? |
| 11. Support och kunskapsbank | ? | ? | ? | ? |
| 12. Användarvillkor och integritetspolicy | ? | ? | ? | ? |
| 13. Mandat och budget | B, effektivt `publicera`, verktygs-/annonstak 0 kr i grundmandatet | B, `publicera/organiskt/annonser/salja`, 250 kr per verktygs-/annonsram | B, noll i dessa ramar, ingen av fyra externa handlingar tillåten | B, samma ram och scope |
| 14. Dataskyddsbedömning där den krävs | ? | ? | ? | ? |
| 15. Intäktsmodell och mätbart mål | D, `goal_source=besok`, mått saknas | ? | ? | ? |

Underlag är `board_projects`, `zeus_projekt_infra`, `zeus_projektbyggen`, `zeus_projektmandat`, `zeus_projekt_mandat_tillater`, `board_revenue` och projektspecifikt matchade 091/376-rader. Ett gemensamt projektsystem styrker inte egen applikationsdatabas eller behörighet för samtliga verktyg. Kontrollera okända tillgångar i den ordning ett godkänt kundresultat kräver dem. [Mätdefinitioner](../zeus/LEVERANSRAMVERK.md) · [Första verkliga produktbeviset](https://github.com/Carneteg/Project-Zeus/issues/1134#issuecomment-7300512544)

## Operativ infrastruktur och minsta effektprov

| Förmåga | Befintlig väg, nästa utfall och motprov |
|---|---|
| Molndator | Ordinarie kö och molnkörningar. Under senaste dygnet fanns 18 begärda körningar, 13 med status klar. Följ ett längre körfönster, uteblivet hjärtslag och återstart innan kontinuerlig tillgänglighet påstås. |
| Webbläsarstyrning | Kör verklig användarväg och läs synlig effekt. Blockera främmande origin och kundkontakt i provmiljön. En lyckad sidladdning godkänner inget produktkrav. |
| Företagsminne | Återläs projektets beslut, baslinje och källversion efter omstart. Inaktuellt eller annat projekts citat ska nekas. |
| Kundservice | Återanvänd kontaktformulär, arbetskö och projektärenden. Visa att en syntetisk fråga får en ansvarig och ett besvarat ärende i test. Dubbel leverans ger ett ärende och fel mottagare stoppas. |
| Ekonomistyrning | Stäm av faktiska intäkter, kostnader och marginal på projektets period. Visa antagna och osäkra värden separat. Testköp får inte höja intäkt i skarp rapport. |
| Marknadsbevakning | Käll- och datumfäst ett nytt påstående för en namngiven affärsfråga. Motbevis och uppdaterad källa ska kunna ändra rekommendationen. |
| Experimentmotor | Återanvänd hypotes/baslinje/eftermätning. Två förbättringsförslag hittades, inget med eftermätning; noll rader i det lästa experimentregistret. Fördefiniera mätregel, risk och återgång. Syntetiska svar är metodprov. |
| Resursplanering | Befintlig kö och 60/40. Verifiera att en väntande affärsfråga i A inte blockerar ett oberoende resultat i B. Visa faktisk tid, väntan och nästa ansvarig. |
| Juridik och GDPR | Granska ändamål, dataminimering, samtycke vid behov, lagring, avregistrering och personuppgiftsbiträde före ny kundintegration. Beslut om ny juridisk förpliktelse går genom ägargrinden. |
| Katastrofåterställning | Kör med riktiga versionsobjekt, återläs rätt produkt efter rollback, mät återställningstid och dataförlust. Skilj ny commit med rätt träd från annan commit med liknande innehåll. |
| Kompetensutveckling | Specialist får ett avgränsat behov, version, minsta verktyg och ett reproducerbart sakprov. Återkomst, fel och kostnad jämförs mot tidigare metod. Oprövad skill får ingen större befogenhet. |
| Leverantörsbevakning | Jämför befintlig leverantör och högst tre belagda kandidater. Kontrollera kostnad, villkor och utfasning på samma acceptansprov innan ett beslut fattas. |

Körbara referenser för dessa tester finns i [tvåprojektsprovet](https://github.com/Carneteg/Project-Zeus/pull/1230), [C8-provet](https://github.com/Carneteg/Project-Zeus/pull/1228), [flödet efter leverans](https://github.com/Carneteg/Project-Zeus/pull/1240) och [F1-kandidatens läsprov](https://github.com/Carneteg/Project-Zeus/pull/1245). Tabellen anger nästa kontroll också där ett skarpt slutprov saknas.

## Första förbättringsloopen och ägarvy

**Elpriskollen.** Hinder: råa sidvisningar innehåller produktprov. Föremätning: fem sidvisningar på sju dygn, varav tre unika besöks-ID säkert matchades mot samma projekts orderkvitton. Två rader förblir oklassificerade. Verifierat kundutfall är okänt. Codex har reserverat [#1248](https://github.com/Carneteg/Project-Zeus/pull/1248) för det första läsprovet. Claude äger inkopplingen i den ordinarie veckorapporten. Första åtgärd är att återanvända ordinarie projektrapport för rå trafik, identifierade teknikprov och återstående oklassificerad trafik. Kör på samma projekt och tidsfönster, två gånger efter omstart. Ett annat projekts kvitto och en dubblerad referens får inte ändra resultatet. Kontrollera användarens prisuppgift på beslutad release som separat effekt. Betalt analysverktyg övervägs först när en affärsfråga fortfarande saknar svar. [#1134](https://github.com/Carneteg/Project-Zeus/issues/1134) · [Historiskt panelbevis](https://github.com/Carneteg/Project-Zeus/actions/runs/46694305118/job/142809919790)

I befintliga Kommandobryggan ska ett tjänstebehov visa **projekt, hinder, vilken effekt som ska förbättras, föreslagen tjänst, befintligt alternativ, rättigheter, kostnad eller okänd kostnad, mandat, ansvarig och nästa test**. Behövs enbart en teknisk rättning äger teknikern kön. Framsteg kräver en otvetydig observation efter åtgärden. Ett exempel för pausade Mingle skapar ingen fråga eller order. [Förmågeluckor](../zeus/FORMAGELUCKOR.md) · [#1243](https://github.com/Carneteg/Project-Zeus/issues/1243)

