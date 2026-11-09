# M1.1 – Agentorkestrering och modellväxel

Datum: 2026-11-09. Ansvarig: Codex, delagent `m1_agents` (OpenAI). Granskad kodbas: `3efbfd2d0a38e5c85bde8609213371917fe34c9d`. Inga produktionsändringar eller nya Zeus-modellanrop har genomförts.

**Slutsats:** Zeus har redan beständig uppdragskö, databasstyrd exekvering, hjärtslag, avbrottshantering, modellroutning och flera återhämtningsmekanismer. En stabil, självständig leverans med automatiskt modellbyte och fungerande oberoende granskarväg är däremot inte verifierad. Ny extern orkestrering skulle överlappa mycket befintlig kod; jämförelsen bör börja med de verifierade luckorna nedan.

## Nuläge och klassificering

| Område | Klassificering | Vad koden faktiskt visar | Begränsning / drift |
|---|---|---|---|
| Uppdragskö och tilldelning | Finns; komponenttest verifierat | Workern tar uppdrag via `claim_next_task_ws`. Molnstart knyter en körning till ett DB-vald task-ID innan claim; samma ID skickas till runtime. | Åtta lokala dispatcherprov passerar. Detta är inte bevis för att hela produktionskön töms eller prioriteras rätt. [A1, A2] |
| Hjärtslag och exklusivt ägarskap | Delvis verifierat | DB-lås förnyas i egen tråd, oberoende av pågående modellanrop. Förlorat lås eller två missade hjärtslag i molnläget avbryter fortsatt arbete. | Aktuell lease, aktiv worker och pulsfrekvens i drift har inte lästs i denna delanalys: **Ej verifierat**. [A1] |
| Parallella byggen | Finns i implementation | Migration 212 inför uttryckliga beroenden, sökvägskrockkontroll och max antal parallella ordrar; köpåfyllning finns. Utan `beror_pa` används sekvens. | 212 är historisk implementation; senare migrationer kan ersätta funktioner och budgetvillkor. Dagens effektiva DB-funktion och faktisk samtidig drift är **Ej verifierat** här. Inga historiska småtak rekommenderas återinföras. [A3] |
| Autonom delegation och agentorganisation | Delvis implementerad | Rådet kan bygga separata expertuppdrag med domare/board som läser tidigare taskresultat. Fördelaren har däremot flera roller och rådgivare i ett sammanfogat promptunderlag. | Sex rollnamn i Fördelarens kontrakt bevisar inte sex samtidiga agentprocesser. Full kedja från öppet behov till aktivitet, mottagning och leverans är **Ej verifierat**. [A1:1227–1251,1461–1527] |
| Modellval och leverantörsväxling | Finns men bristfällig driftbild | Klassroutning, eskalering, modell-/order-/utredningslås, aktiva leverantörer, tillåtna arbetsytor, adapter-, pris- och nyckelkontroller finns. Ett lås väljer endast den låsta modellen. | Flera adapterfunktioner betyder inte att aktuell åtkomst fungerar. Utredningar kräver att DB:s svep väljer ett nytt lås när föregående modell avvisar. [A4, A5] |
| Fel, kvot och säker återhämtning | Delvis verifierat | Säkra 402/429-/nyckelavslag klassificeras strukturerat. Workern låter DB äga byte av utredningsmodell. Osäker transport, usage eller bokföring behåller reservation och stoppar nytt modellförsök. | Ingen ny skarp fallback-körning gjord. Fördröjd vanlig 429 och utredningsmodellbyte är olika vägar. Förbättring #675 är ännu öppen. [A1:2570–2658, A5:514–669] |
| Tillgänglighetsbevis | Delvis byggt | `availability.ts` skiljer katalogförd, implementerad, testad, liveverifierad och anropbar. Färskt pris och terminalt kostnadskvitto kan verifieras. Saknad policy betyder shadow. | Filens egna kommentarer anger separat aktivering; att en provider finns i listan får inte kallas driftverifierad. Dagens enforce-läge är **Ej verifierat** här. [A6] |
| Beständig återstart | Finns; avgränsad lokal verifiering | V172 skiljer aldrig claimat uppdrag från fel efter claim och avslutar körningen i finally. Runtime återläser sparade filer, kontrollerar konflikt och sparar ändringar med hashes. Deployment-checkpoint har CAS/fence, låst pin och obligatorisk återläsning. | Checkpoint är avgränsad till tillåtna filer/storlekar; det är inte en garanti att en lång modellkontext eller en avbruten rapport finns sparad. Deployment-checkpointens egna prov lästes men kördes inte här. [A2, A7, A8] |
| Leverans- och granskningsgrind | Finns; granskarväg blockerad | Workern kräver fryst kravbindning och verifierad leverans innan projektklart. Separata bygg-, test- och publiceringssteg stöds. | #678 bygger en manuell Kimi-väg, men den är avstängd, ogranskad och inte liveverifierad. Ingen oberoende slut-ACK lämnas av denna OpenAI-delagent. [A1:2198–2215, A9] |
| Aktivitet och identitet | Delvis implementerad | Migration 221 härleder agentetikett från GitHub-grenprefix och registrerar PR/head/tid. | `codex/` eller `koordinator/` är en härledd etikett, inte ett bevis på vilken faktisk modell som körde eller fortfarande arbetar. [A10] |

## Pågående arbete som ska återanvändas

| Arbete / ansvar | Färskt verifierat läge | Blockerare och nästa steg |
|---|---|---|
| #675, Codex | Öppen på `a19975ec421d372783d65212c0edc17ec6fff918`. Fyra huvudjobb och preflight gröna i [42566104138](https://github.com/Carneteg/Project-Zeus/actions/runs/42566104138). Separata publish-jobb röda, senast [42568071068](https://github.com/Carneteg/Project-Zeus/actions/runs/42568071068). | PR beskriver 12/12 SQL-prov i testgren; det är PR-författarens kvitto, inte ett nytt direktprov av denna agent. Oberoende exakt-head-granskning, röd rapportpublicering och produktionsgrind återstår. Ingen parallell ändring gjordes. |
| #678, Codex | Utkast, öppet på `917b71b930fd0bd118015ad4617623d5f05943e5`. Fyra huvudjobb gröna i [42572233103](https://github.com/Carneteg/Project-Zeus/actions/runs/42572233103), isolated grönt i [42572233036](https://github.com/Carneteg/Project-Zeus/actions/runs/42572233036). Separat publish rött i [42572255472](https://github.com/Carneteg/Project-Zeus/actions/runs/42572255472). | Kimi kan inte granska sin egen oaktiverade väg. Annan redan fungerande oberoende granskarväg eller särskilt ägarundantag behövs enligt PR. Denna analys begär inget nytt godkännande och aktiverar inget. |

CI-status lästes från GitHubs check-runs för respektive fulla head; grön huvud-CI har inte likställts med alla kontroller gröna, oberoende granskning eller drift.

## Verifiering som faktiskt körts

- 25 nedhämtade relevanta källfiler verifierades lokalt mot GitHubs exakta blob-SHA från den pinnade main-trädet. Manifest: `m1-recovery/source/agents/SOURCE_MANIFEST.json`.
- `python3 -m unittest cloud.test_v172_dispatch -v`: **8/8 gröna**, exit 0. Befintliga tester verifierar exakt start/task, stopp före claim, runtimefel efter claim, avbrott, aldrig claimat task, oläslig task samt fel indata före DB. Supabase och barnprocess är simulerade; inga produktionsanrop. Lokalt kvitto: `m1-recovery/source/agents/dispatcher-tests.txt`.
- Inga nya tester eller runtimefiler har byggts. Ingen drift, installation eller betald modellkörning har utförts.

## Risker och fortsatt analys

1. **Återhämtning är fler än en mekanism.** Kö/claim, filcheckpoint, deployment-checkpoint, modellkontext och rapportinlämning måste jämföras separat. En sparad fil kan finnas trots misslyckad task; en modelltext kan saknas som accepterad rapport.
2. **Längdgräns är verklig.** `desktop_agent_v1_2.py:55` har MAX_TOKENS=16000 och stoppar på modellens `max_tokens` före verktygsexekvering på rader 2204–2221. Detta stöder små beständiga rapporter, inte höjning av gränsen. Den konkreta misslyckade Polymorphic-körningen och 11,6901 kr hör till det separata projektet; se [RECOVERY_DIAGNOSIS.md](RECOVERY_DIAGNOSIS.md).
3. **Aktuella DB-definitioner och livekedja återstår.** Ingen slutsats om frånvaro dras när en driftläsning eller ett prov inte gjorts. M2 ska jämföra Paperclips faktisk task-/lease-/heartbeat-/handoff-kod mot dessa befintliga Zeus-mekanismer, särskilt bevis för framdrift och återupptagning.
4. **Ingen ny orkestrering nu.** Den viktigaste kända luckan är verifierad leverantörsåterhämtning och oberoende granskarväg. #675/#678 ska inte dupliceras av en extern plattform.

## Kostnad och leveransstatus

Faktisk Codex/ChatGPT-kostnad i SEK: **Ej verifierat**. Inga nya Zeus-modellanrop eller budgetreservationer initierades av delagenten. Lokala test-/verktygskostnader i SEK: **Ej verifierat**, inte noll. Tidigare 11,6901 kr redovisas endast som Polymorphics historik.

Delanalysen är färdig som lokal rapport. Root ansvarar för beständig GitHub-publicering, exakt återläsning och samlad M1-status; detta dokument påstår inte att M1.5, oberoende granskning eller alla driftprov är klara.

## Pinnade kodbevis

Alla A-referenser avser samma main-commit ovan.

- [A1: worker_v1_2.py](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/worker_v1_2.py#L203): workers/förmågor 203–259, claim/hjärtslag 293–351, omstart 410–449, rådgivar-/rådsuppdrag 1227–1251 och 1461–1527, klient 2570–2765, klart-grind 2198–2215.
- [A2: v172_dispatch.py](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/cloud/v172_dispatch.py#L29) och [dess åtta befintliga prov](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/cloud/test_v172_dispatch.py#L100).
- [A3: parallell kö/dependency/sökvägskontroll, migration 212](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/212_parallelbygge_budget.sql#L111).
- [A4: modellval/lås/eskalering/behörighet, core.ts](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/functions/vaxel/core.ts#L430), särskilt 430–562 och OpenAI-verktygslistan 787–879.
- [A5: reservation, anrop och avräkning, index.ts](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/functions/vaxel/index.ts#L244), särskilt 244–475 och 514–669.
- [A6: availability.ts](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/functions/vaxel/availability.ts#L36).
- [A7: filcheckpoint och targeted claim, cloud_runtime.py](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/cloud_runtime.py#L452), särskilt 452–514 och 617–636.
- [A8: deployment-checkpoint](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/cloud/deployment_checkpoint.py#L39) och [RPC-gräns](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/cloud/checkpoint_rpc.py#L14).
- [A9: #678](https://github.com/Carneteg/Project-Zeus/pull/678) och [#675](https://github.com/Carneteg/Project-Zeus/pull/675), färsk PR- och exakt-head-checkläsning.
- [A10: agentetiketter, migration 221](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/221_agentaktivitet.sql#L84).
