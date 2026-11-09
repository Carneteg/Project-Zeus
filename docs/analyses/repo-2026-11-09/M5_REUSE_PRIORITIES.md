# M5 — Viktad prioritering och pilotunderlag

Datum: 2026-11-09. Ansvarig: Codex (OpenAI). Underlag: sparad/återläst [M4](M4_ARCHITECTURE_COMPARISON.md), [M2](M2_PAPERCLIP_ANALYSIS.md) och [M3](M3_REPOSITORY_REVIEWS.md). Status: transparent analysbedömning; ingen implementation, pilotstart eller oberoende slut-ACK.

**Rekommendation:** prioritera befintlig drift/Polymorphic. För framtida teknisk utvärdering: LangGraphs konformanstestmönster och Superpowers skillprov. Ingen kandidat når planens85-poängsgräns för rekommenderad isolerad pilot. **Antal föreslagna/startade piloter: 0/0.**

## Poängmodell och osäkerhet

Slutpoäng för denna analysrevision = summa(kriteriepoäng 0–5 × vikt) /5. Vikter: behov 30%, kompatibilitet 20%, mognad 15%, säkerhet/licens 15%, kostnad 10%, komplexitet 10%. Hög siffra betyder bättre: låg integrationskostnad och låg komplexitetsrisk ger högre poäng. Det är analysens bedömning av avgränsat återbruk, inte ett uppmätt benchmark eller en produktkvalitetscertifiering. Preliminära popularitets-/relevansbetyg från beställningen har inte använts som evidens.

|Repo|Behov30|Kompatibilitet20|Mognad15|Säkerhet/licens15|Kostnad10|Enkelhet10|Total0–100|
|---|---|---|---|---|---|---|---|
|Paperclip|4|2|3|3|1|2|**56**|
|Superpowers|4|4|3|3|2|4|**70**|
|Orca|3|2|3|3|1|2|**50**|
|LangGraph|4|4|4|3|2|4|**73**|
|Public APIs|2|3|2|3|2|3|**49**|
|Dify|3|1|3|0|1|1|**35**|
|n8n|3|2|4|0|1|1|**42**|

Gränser enligt planen:85–100 isolerad pilot;70–84 fortsatt teknisk utvärdering;50–69 begränsat återbruk/bevakning;under50 avstå. Hårda licens-/säkerhetsstopp och saknat behov gäller oavsett poäng. Dify/n8n:s0 för licens/säkerhetskriteriet avser att deras valda kod inte passerar ägarens licensgrind; det är inte ett påstående att deras studerade idéer är olagliga eller att all kod är sårbar.

## Motiv för varje slutpoäng

|Repo|Avgörande underlag och rekommendation|
|---|---|
|LangGraph73|Konkret replay-/delresultatbehov, avgränsade MIT-testmönster, etablerad versions-/checkpointstruktur. Utvalda filer är oförändrade från tidigare register. Paketimport överlappar Zeus och drar beroenden. Fortsatt teknisk utvärdering av provmönster, inte ramverk.|
|Superpowers70|Skillbeteende-/rapportklassning adresserar en dokumenterad M1-lucka och kan studeras utan runtime. Stor överlappning med befintliga skills och ingen uppmätt kvalitetsförbättring. Hooks/lokal journal tas inte. Fortsatt teknisk utvärdering.|
|Paperclip56|Många verkliga funktioner och konkreta kvot-/checkpointfall; hög överlappning med Zeus DB, beroenden och snabb förändringstakt. Nettotid/kostnad inte visad. Begränsad mönsterstudie. Ingen plattform eller kodkopia.|
|Orca50|Bra race-/osäkerhetsfall, men stor IDE/daemon-/SQLite-yta och annan projektsemantik. Begränsad testmönsterstudie/bevakning. Ingen produktintegration.|
|Public APIs49|Katalogens existens nu verifierad; #86 ger möjligt källbehov. Ingen vald API, ingen ersatt Zeus-kod eller leverantörsvillkors-/kostnadsverifiering. Avstå integrationsförslag nu; behåll som möjlig behovsstyrd upptäcktsreferens.|
|n8n42|Konkreta RSS-/köåterstartsfall, men licensgrind stoppar valda koden och Bull/Redis skulle dubblera state/drift. Avstå kod-/ramverksinförande. Studier är möjliga utan produktberoende.|
|Dify35|Fråga/resume-mönster är relevanta, men licensgrind, stor Graphon/plattformsberoendeyta och brist på kompatibilitetsbevis. Avstå kod-/ramverksinförande.|

SEK-kostnader och faktisk besparing är okända för alla alternativ; därför har kostnadskriteriet inte fått höga poäng. Mognad avser läst kod, release-/teststruktur och kända rapporter, inte körd upstream-CI. Små poängskillnader ska inte tolkas som statistisk säkerhet; ett nytt faktiskt prov eller pris/licensförändring kräver ombedömning av berörd kandidat, inte omstart av hela analysen.

## Högst fem konkreta återbruksförslag — fyra rangordnade

|Prio / problem|Exakt studieenhet och varför den egna kedjan behöver bevis|Minsta verifierbara resultat|Kostnad, ersättning och gräns|
|---|---|---|---|
|1. Avbrott får inte tappa eller dubblera delresultat|LangGraphs test_put_writes.py och BaseCheckpointSaver-kontrakt. Zeus har checkpoints men en avbruten rapport är inte automatiskt sparad|Samma befintliga uppdrag återupptas efter avbrott, tidigare verifierad del återanvänds, identitet/ordning bevaras och dubbel sidoeffekt uteblir|Tidigare24–48 mot8–16h är en lågkonfidensplanering från register, inte besparing. SEK Ej verifierat. Studera/anpassa providéer; inget saver-/runtimepaket|
|2. Skills ska ge mätbart bättre leverans|Superpowers testing-skills-with-subagents.md och handling-reports.md. Zeus generella skill-livscykel saknar verifierat effektmått|Jämför samma avgränsade feluppgift utan/med befintlig skill; färre falska klarbesked och ingen ökad ägarbörda|2–4h är delanalysens testdesignhypotes; SEK och tidsbesparing Ej verifierat. Ändring av .claude/ ligger på C-listan, inget sådant införs här|
|3. Kvotobservation måste ge rätt ansvar och nästa steg|Paperclip agent-provider-rate-limits.ts och heartbeat/provider-limit-wait.ts. Befintligt #675 hanterar samma behov men hel driftkedja ej verifierad|Leverantörsdata skiljs från antagande, osäker kostnad dubbleras inte och sparat återprov/fråga kan återläsas|SEK/tid Ej verifierat. Använd som granskningsunderlag för befintligt arbete, ingen ny växel eller parallell PR i samma filer|
|4. Tappat kvitto/sent fel får inte skriva över färdig leverans|Orcas db-task-dispatch-races.test.ts och orchestration-mutation-recovery.test.ts. Zeus befintliga claim/checkpoint behöver sådana negativa prov|Okänd dispatch stäms av före retry; färdigt resultat består när gammalt fel anländer|3–6h är lågkonfidens testmappningshypotes, inte faktisk vinst. SEK Ej verifierat. Ingen Orca-kod/databas/daemon|

Varje källa och exakta låsta fil ligger i M2/M3:s kodlänkar. Inget förslag har visat kvantifierad kodbesparing som motiverar BK-A-kopia. Ingen rekommendation bygger på att en ny plattform automatiskt löser granskar-/kvot-/driftproblemen.

## Pilotgrind — inga piloter föreslås i denna revision

Planen kräver verifierat behov, mätbart utfall och tydligt kostnadstak för varje rekommenderad pilot. Ingen kandidat når85 och ingen faktisk integrations-/underhållskostnad eller separat pilotreservation är verifierad. Ett påhittat belopp skulle inte göra ett beslut svarbart. Därför startas ingen pilot och inget nytt ägar-ja begärs för fortsatt redan godkänd läsanalys.

Om framtida faktisk provmappning mot befintlig Zeus-kod visar mervärde ska ett separat litet pilotunderlag ange: exakt enhet/commit/licens, nuvarande jämförelseutfall, ersatt kod/arbete, tid/kostnadstak, mandat-/datagräns, oberoende granskare, godkännandekriterier och avstängning/rollback. Det ska prövas efter kritiska driftfel och prioriterad projektleverans, inte skapa en ny Zeus-funktion före15november.

## Verifiering och kostnadsstatus

Sju repoidentiteter, poäng och viktsumma har kontrollerats deterministiskt. Poängen är analysomdömen. M1:s 75 lokala tester verifierar befintliga Zeus-komponenter; inga externa jämförelseprov, kandidat-API-provanrop, nya Zeus-modellkörningar eller piloter har utförts. Källhämtningar via GitHubs/Drives API och skrivskyddade Supabase-läsningar har däremot utförts och redovisas som underlag. Analysens faktiska SEK och exakt total inklusive Polymorphics 11,6901 kr är Ej verifierat för den okända delen; COST_LEDGER.json redovisar separata poster.

Nästa steg: M6 sammanställer beslutsläget och återstående verifieringsgrindar. Inget ägarkort om införande ska skapas när relevant kostnads-/licens-/granskningsunderlag saknas.
