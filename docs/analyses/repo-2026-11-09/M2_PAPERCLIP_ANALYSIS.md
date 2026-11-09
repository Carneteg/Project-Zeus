# M2 – Paperclip jämfört med Zeus

**Rekommendation: behåll Zeus och studera utvalda Paperclip-mönster.** Paperclip har verklig implementation för agenthierarki, uppdragsväckning, kontopooler, budgetreservationer och beständiga agentfiler. Ett införande av hela plattformen skulle samtidigt skapa ett andra styrsystem för kö, budget, behörighet och godkännanden. Ingen konkret beroendefri modul har här visats ge tillräcklig nettovinst för kopiering.

Datum: 2026-11-09. Ansvarig: Codex-delagent `m1_agents` (OpenAI). Paperclip: [`7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d`](https://github.com/paperclipai/paperclip/tree/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d), huvudgren `master`, commitdatum 2026-11-09T06:31:49Z enligt sparat pinunderlag. Zeus: `3efbfd2d0a38e5c85bde8609213371917fe34c9d`.

Status: avgränsad kodanalys färdig, lokalt sparad och återläst; root publicerar och verifierar fjärråterläsning. Ingen extern kod har klonats, installerats eller körts. Ingen produktionsändring, modellreservation eller import har gjorts. Detta är inte oberoende annan-leverantörs slutgranskning.

## Underlag och verifieringsnivå

Samtliga fem [M1-rapporter](M1_ZEUS_BASELINE.md), tidigare registerkontext och pinnade repoidentiteter lästes före jämförelsen. Registret hade ingen matchande tidigare Paperclip-post. M1 står i Granskning med vissa kostnads-/driftbevis okända; den godkända planen tillåter fortsatt M2-läsning när relevanta delresultat finns.

GitHubs rekursiva **serverdelträd** `6e772c5fce09486e53e2afbb2cee372987297752` gav 4198 poster utan trunkering. Bara relevanta filer hämtades. 33 lokala underlagsfiler matchar exakta Git-blobbar; `source/paperclip/SOURCE_MANIFEST.json` är lokalt manifest. Licensfil, README och manifest lästes på samma commit. Ett namn i trädet är inte funktionsbevis.

**Verifierat här** betyder granskad kod, beroenden eller metadata. Paperclips tester har lästs men **inte körts**. Ingen driftprestanda, full säkerhetsgranskning eller kompatibilitet med Zeus har testats.

## Funktionsjämförelse

P-referenser pekar på exakt granskad Paperclip-kod nedan; Z-referenser är M1-delrapporter med pinnade Zeus-bevis.

| Område | Zeus enligt M1 | Paperclips faktiska implementation | Bedömning och skillnad |
|---|---|---|---|
| 1. Agentorganisation | Rådet har separata expertuppdrag; Fördelarens rollnamn är delvis en prompt, inte sex agentprocesser. Z1 | `agents.ts` bygger organisation från `reportsTo` och läser chefskedja med cykel-/längdskydd. P1 | Tydligare uttrycklig organisationsmodell. Det är inte bevis för att en chef levererar autonomt. Studera ägarskap/hierarki; inför inte parallell organisation nu. |
| 2. Delegering och uppdragsberoenden | Byggplaner har `beror_pa`, sökvägskrockskontroll och DB-kö. Hela delegationskedjan ej liveverifierad. Z1 | `issue-hierarchy.ts` placerar barnuppdrag med djupgräns och bevarar lågtrustgränser; `issue-assignment-wakeup.ts` väcker tilldelad agent med task-/kommentaridentitet. P2 | Konkret handoff finns. Saknad assignee/backlog väcks inte; fångat väckningsfel loggas normalt och kan returnera null. Inget bevis att alla uppdrag alltid återtas. |
| 3. Heartbeat och kontinuerlig framdrift | Worker-heartbeat förnyar DB-lås; molnstart binder exakt task, 8/8 lokala dispatcherprov. Z1 | `heartbeat/dispatch-work.ts` registrerar schemalagda återförsök och ködränering, behåller kvarvarande scope vid avbrott/fel. `idle-timer-schedule.ts` räknar nästa framtida deadline och stoppar på ofullständigt underlag. P3 | Intressant event-/deadlinebaserat arbetssätt. Ingen uppmätt resursbesparing mot Zeus finns; inte motiv för nytt schemaläggningslager. |
| 4. Dubbelstart och samtidighet | DB-claim, exekverarlås, versions-/fencebundna checkpoints finns. Z1 | `agent-start-lock.ts` serialiserar starter i processens Map men går vidare efter 30 sekunder. P4 | Denna lilla låsfil är **inte** en distribuerad DB-lease eller garant mot dubbel exekvering. Ingen rekommendation att ersätta Zeus DB-lås med den. Hela Paperclips kö-/leasekedja har inte verifierats. |
| 5. Modell- och kontoval | Zeus routar efter klass, tillåtna leverantörer, adapter, pris, nyckel och order-/utredningslås. #675 pågår. Z1 | `ai-connection-router.ts` filtrerar behöriga kompatibla konton, anropar routerplugin, kontrollerar svaret och sparar task-pin/cursor under transaktion. P5 | Faktiskt kontopoolval, inte bara README. Vald medlem binds per task; läst kod bevisar inte sömlöst byte mitt i valfri pågående körning. Routerfunktionen är experimentellt aktiverad separat. |
| 6. Kvot, återförsök och arbetsläge | Säkert leverantörsavslag skiljs från osäker exekvering/kostnad. Aktuell hel fallbackkedja ej verifierad i drift. Z1 | `provider-limit-wait.ts` skjuter upp nytt arbete vid typat kvotstopp, sparar resetkälla/orsak/åtgärdslänk och försöker säkra återprov; annars släpps uppdragslås. Kontokvotsnotiser sparas separat och styr inte själva exekveringen. P6 | Bra separation mellan observerat saldo, antagande och körbeslut. Okänd reset får uttalad entimmesväntan, inte ett påhittat leverantörsbesked. Manuel/recovery/router har undantag; regeln ska inte kopieras som generell Zeus-policy. |
| 7. Budget och kostnadsosäkerhet | DB äger global ram, reservation och avräkning. Okänd kostnad behåller reservation. Z3 | `budget-reservations.ts` tar company-/run-/ägarlås, återanvänder hold endast för rätt recoveryägare och prövar aktuell budget/livscykel igen före dispatch. P7 | Stark motsvarighet till redan befintlig Zeus-auktoritet. Läst testkod skiljer löpande exponering från slutlig bokföring. Inte skäl att ha två kassaböcker eller importera USD-/centmodell. |
| 8. Beständiga filer och återupptagning | Molnfil- och deployment-checkpoints finns, men en avbruten modelltext är inte beständig rapport. Z1/Z2 | `agent-file-checkpoints.ts` verifierar mottagna bytes mot manifest, storlek, hash och föräldrasökväg. `agent-file-durability.ts` har Postgres-auktoritativ generation och objektlagrade bytes. P8 | Rikare explicit agentfilslivscykel. Durable-funktionen kräver opt-in och S3; kan inte beskrivas som alltid aktiv eller som gratis lösning på M1:s svarslängd. Semantisk lärande-/minneskvalitet ej verifierad. |
| 9. Skills: version, paket och granskning | Zeus har tre skilllager, hashbundna expertroller och utfallsbaserade lärdomar; generell skill-livscykel delvis verifierad. Z2 | `skill-snapshot.ts` hashar sorterade filvägar/bytes/exekverbart läge; paketinspektion redovisar externa/saknade resurser. Company-skillpolicy kontrollerar aktör och regel. P9 | Konkret nytta för versions-/provenienstest. Saknad materialiserad policy tillåter i den lästa tjänsten; automatisk mätbar förbättring av varje skill är inte verifierad. Zeus-strängare mandat får inte ersättas av denna default. |
| 10. Projekt- och behörighetsisolering | Arbetsytebindning finns, projektkontext hashkontrolleras; generell promptproveniensgrind är inaktiv. Z2/Z3 | `agent-project-access.ts` tillåter board att lägga till bara auktoriserade projekt i samma company under agentlås, loggar ändringar och nekar self-grant. P10 | Relevant för Zeus konkreta provenienslucka. Company och project motsvarar inte automatiskt en Zeus-cell. Varken denna tjänst eller negativa testfall bevisar full isolering i alla prompt-/pluginvägar. |
| 11. Godkännanden och mänsklig kontroll | Versionsbundet ja, C-lista och separat bygg-/drift-/Proceed-bevis gäller. Z3/Z4 | `approvals.ts` har pending/revision_requested, omarbetning, idempotent cancel och hire-livscykel. P11 | Användbar generell beslutscykel. Läst approvals-tjänst ger inget bevis för Zeus exakta C-lista, annan-leverantörsgranskning eller ACK på exakt Git-head. Behåll Zeus grindar. |
| 12. Cockpit och faktisk aktivitet | Tre lägen och fem ansvarsfält, fel visas okänt; 58 lokala prov, driftluckor kvar. Z4 | `live-events.ts` publicerar company-scopade händelser via processlokal EventEmitter. Scheduler uppdaterar också issues.updatedAt när monitorclaim tas/släpps. P12 | Händelsekanalen är inte i sig ett beständigt revisionsarkiv. Issue #20174 pekar på falskt färsk aktivitet; de relevanta skrivningarna finns i pinnad kod. Kopiera inte updatedAt som bevis att en agent arbetar. |
| 13. Felåterhämtningens bevis | Zeus har tappad-ACK/återläsning, fence och osäkerhetsstopp men röda nattfall. Z1/Z4 | Lästa tester kontrollerar kvotkälla/current target, ofullständigt underlag, ändrad revision, manipulerade checkpointbytes och nekat self-grant. P13 | Värdefull testdesign. Testfiler eller senaste release är inte bevis att Paperclip fungerar stabilt i Zeus drift. |

## Mognad, underhåll och öppna begränsningar

Senaste tre releaser lästes: [v2026.1106.0](https://github.com/paperclipai/paperclip/releases/tag/v2026.1106.0), v2026.1023.0 och v2026.1012.0. Release 6 november beskriver 515 commits och gör Runner till standard för nya agenter på kvalificerade värdar; Pipelines-experimentet tas bort. Äldre release anger ändrat workspace-låsprotokoll med krav att gamla processer stoppas före uppgradering. Detta visar aktiv utveckling och betydande förändringstakt, inte verifierad produktionsmognad.

Lästa aktuella öppna issue är rapporterade problem, inte allmänt fastslagna sårbarheter:

- [#20174](https://github.com/paperclipai/paperclip/issues/20174): monitorclaim/release gör uppgifter falskt färska. Den avgränsade mekanismen stöds av `scheduling.ts:603,636,991–992` i granskad commit.
- [#20189](https://github.com/paperclipai/paperclip/issues/20189): argumentvillkor kan gömma verktyg redan vid listning. Rapporten hänvisar annan commit; beteendet har **inte reproducerats eller verifierats** här.
- [#20173](https://github.com/paperclipai/paperclip/issues/20173): bundlad Claude CLI kan ge modellstödsfel trots ny värd-CLI. Rapporterad miljöspecifik begränsning; aktuell reproduktion **Ej verifierat**.
- [#20157](https://github.com/paperclipai/paperclip/issues/20157): kostsamt workspace-recoverysvep vid större historik. Angivna prestandasiffror är issueförfattarens uppgift, inte mätning i denna analys.

Ingen av dessa issue har åtgärdats eller stängts inom detta uppdrag.

## Licens, beroenden och säkerhet

[LICENSE](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/LICENSE) är **MIT** på samma commit, blob `a63594a5150d0ae00c3ddc36b61fa8f708c3ca8c`. Copyright-/licenstext måste följa eventuell kopia. Det bevisar inte att varje transitivt beroende eller extern tjänst har samma villkor.

[Rotmanifestet](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/package.json) kräver Node >=24.11.0 och pnpm 9.15.4, har postinstall och många patchade beroenden. [Servermanifestet](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/package.json) har **72 direkta dependencies**, 20 devDependencies och egen postinstall för Copilot-artefakter; bland annat Drizzle, Express, flera AI-/adapterpaket, auth, plugin-SDK och embedded Postgres. Den fulla transitiva licens-/sårbarhetskedjan är **Ej verifierat**.

Ett helt införande är därför **Ta in ramverk/BK-C**, inte Kopiera modul/BK-A, och skulle dessutom träffa uppdragets stopp för installationsskript. Ingen installation föreslås. Delar av checkpointkoden kör shell/remote-transport och filsystemoperationer; de hör inte hemma som blind import i Zeus kärncell. Inga nycklar, konton eller säkerhetspolicyer har lästs ut eller ändrats.

## Exakta återbruksenheter och vad som uttryckligen inte tas

| Enhet på pinnad commit | Nivå / konkret behov | Rekommendation |
|---|---|---|
| `server/src/services/agent-file-checkpoints.ts` + `server/src/__tests__/agent-file-checkpoints.test.ts` | **Studera**; M1:s behov att sparade delrapporter motsvarar verifierade bytes, inte bara agentens påstående. | Återanvänd testidéer för ändrade bytes, symlänkar, storlek och skrivning efter fångad generation. Zeus har redan hash/checkpoint; ingen ersättning behövs bevisligen. Kopiera inte transport-, shell- eller lagringskedjan. |
| `server/src/services/agent-provider-rate-limits.ts` + `heartbeat/provider-limit-wait.ts` | **Studera**; #675:s kvot-/resetkälla och fortsatt uppdragsansvar. | Jämför typad observation med faktiskt körbeslut och vad som händer om retry inte sparas. Detta kompletterar granskning av befintligt arbete; skapar ingen konkurrerande modellväxel. |
| `server/src/services/skill-snapshot.ts` + `skill-package-inspection.ts` | **Studera**; M1.2:s lucka i generell skillversion/proveniens. | Små tydliga komponenter, men filerna beror på Paperclip-typer och egna fel-/hjälpfiler. Inte verifierat fristående BK-A-kopieringspaket. Importera inte hela skillsplattformen. |
| `server/src/services/skill-source-retry.ts` | Teknisk **BK-A-kandidat**, men ingen importrekommendation: beroendefri 10-raders datum/backoff-hjälpare. | Stor ersatt kodvolym eller bättre nytta än Zeus befintliga backoff har inte visats. Avstå kopiering tills ett öppet behov och faktisk ersättning motiverar det. |
| `server/src/services/budget-reservations.ts` och `agent-project-access.ts` | **Studera**; race-/self-grant-/provenienstester. | Bevara principerna i Zeus egna DB-auktoritet. Ta inte deras tabeller, kassabok, dollarrepresentation, auth eller konto-/bolagsmodell. |

**Tas inte:** Paperclips server/UI, databas/migrationer, Runner, agent-API-nycklar, pluginhost, budget-/approvalauktoritet, postinstall, fjärrshell, publiceringsväg eller externa anslutningar. Ingen fil har lagts i Zeus produktkod eller `third_party/`; lokala lässnapshotar är analysunderlag.

## Vad Zeus redan gör bättre för detta uppdrag

Zeus är redan bundet till ägarens C-lista, modellkostnadsbokföring, separat projektavsikt och exakta leverans-/driftkvitton. De granskas mot den faktiska befintliga implementationen; ett nytt generellt approvalsystem har inte visats upprätthålla dessa exakta regler. Zeus har också avgränsade lokala testbevis från M1 för dispatcher, kontext och Cockpit. Paperclip har inte körts här och kan inte tillskrivas bättre kvalitet eller lägre totalkostnad på det underlaget.

Paperclips tydligare agent-/uppgiftshierarki och file-/skillinventering ger däremot konkreta mönster att jämföra med Zeus delvis verifierade helhetskedja. Ett organisationsdiagram botar inte en kvotstoppad granskarväg eller saknad persistent rapportinlämning.

## Kostnad, verifiering och nästa steg

| Post | Verifierad uppgift |
|---|---|
| Analyskostnad i SEK | **Ej verifierat** för ChatGPT/Codex och verktyg. Inga nya Zeus-modellanrop/reservationer initierades. Polymorphics 11,6901 kr hålls separat. |
| Installation/drift/integration | Ingen utförd. Faktisk framtida SEK-kostnad, arbetstid och underhåll: **Ej verifierat**. En hel plattform innebär fler tjänster, beroenden och styrmodeller; inget numeriskt estimat påhittas. |
| Förväntad tidsbesparing / ersatt kod | **Ej verifierat**. Någon kvantifierad nettobesparing finns inte för de fem utpekade enheterna. |
| Tester | Relevant testkod läst enligt P13, **inte körd**. Inga externa script, modeller eller API-förmågeprov startades. |
| Blockerare för införande | Saknat bevis för nettovinst, faktisk Zeus-kompatibilitet, full beroendelicens/säkerhet samt erforderliga importgrindar. Detta blockerar inte fortsatt godkänd läsanalys. |
| Nästa steg | Root sparar/återläser rapporten; M3 jämför övriga repos, M4 prövar enklare alternativ. M5 poängsätter med dessa osäkerheter. Ingen pilot, migration eller ägarfråga startas här. |

## Källnyckel – kod på samma Paperclip-commit

Länkarna nedan är primära källor. Radintervall i text är avgränsning av granskningen.

- **Z1–Z4:** [M1.1 agenter](M1_1_AGENTS.md), [M1.2 skills/minne](M1_2_SKILLS.md), [M1.3 governance](M1_3_GOVERNANCE.md), [M1.4 Cockpit/drift](M1_4_COCKPIT.md).
- **P1:** [agents.ts#L207](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/agents.ts#L207), särskilt 207–245.
- **P2:** [issue-hierarchy.ts#L39](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/issue-hierarchy.ts#L39) och [issue-assignment-wakeup.ts#L25](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/issue-assignment-wakeup.ts#L25).
- **P3:** [dispatch-work.ts#L6](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/heartbeat/dispatch-work.ts#L6) och [idle-timer-schedule.ts#L10](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/heartbeat/idle-timer-schedule.ts#L10).
- **P4:** [agent-start-lock.ts](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/agent-start-lock.ts).
- **P5:** [ai-connection-router.ts#L208](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/ai-connection-router.ts#L208), särskilt 208–282 och 27–65.
- **P6:** [provider-limit-wait.ts#L35](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/heartbeat/provider-limit-wait.ts#L35) och [agent-provider-rate-limits.ts#L12](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/agent-provider-rate-limits.ts#L12).
- **P7:** [budget-reservations.ts#L30](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/budget-reservations.ts#L30), särskilt 30–158.
- **P8:** [agent-file-checkpoints.ts#L32](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/agent-file-checkpoints.ts#L32) och [agent-file-durability.ts#L21](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/agent-file-durability.ts#L21), särskilt 21–37,56–128,141–202.
- **P9:** [skill-snapshot.ts](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/skill-snapshot.ts), [skill-package-inspection.ts#L46](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/skill-package-inspection.ts#L46), [company-skill-policy.ts#L115](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/company-skill-policy.ts#L115).
- **P10:** [agent-project-access.ts#L26](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/agent-project-access.ts#L26).
- **P11:** [approvals.ts#L15](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/approvals.ts#L15), särskilt 15–128,171–200.
- **P12:** [live-events.ts](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/live-events.ts) och [scheduling.ts#L603](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/heartbeat/scheduling.ts#L603).
- **P13, endast lästa tester:** [agent-file-checkpoints.test.ts#L58](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/__tests__/agent-file-checkpoints.test.ts#L58), [agent-project-access.test.ts#L157](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/__tests__/agent-project-access.test.ts#L157), [budget-live-attempts.test.ts#L56](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/__tests__/budget-live-attempts.test.ts#L56), [idle-recovery-schedule.test.ts#L273](https://github.com/paperclipai/paperclip/blob/7d92b6a7cd6274b36ba4c8434fd64bf0daa0470d/server/src/services/heartbeat/idle-recovery-schedule.test.ts#L273).
