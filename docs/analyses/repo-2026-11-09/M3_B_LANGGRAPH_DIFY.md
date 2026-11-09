# M3-B — LangGraph och Dify

**Ansvarig:** Codex delagent `m1_governance` (OpenAI; exakt modell-ID/kostnad i SEK Ej verifierat). **Datum:** 2026-11-09. **Status:** avgränsad kod- och källanalys; upstreamprogram och tester har inte körts. Koordinatorn sparar och återläser rapporten. Ingen installation, import, produktionsändring eller ny Zeus-funktion.

Baslinje: [M1](M1_ZEUS_BASELINE.md), främst [agent-/återhämtningskedjan](M1_1_AGENTS.md), [arbetsminnet](M1_2_SKILLS.md), [budget och isolering](M1_3_GOVERNANCE.md) och [beslut/drift](M1_4_COCKPIT.md). M1 har redan claim, heartbeat, lås, checkpoints, avräkning och tre beslutslägen. Öppna behov gäller verifierad återhämtning och leveransinsyn, inte avsaknad av ett orkestreringsramverk.

## Beslutsrad

| Repo och pin | Nivå nu | Konkret behov | Rekommendation och viktigaste stopp |
|---|---|---|---|
| LangGraph, main `e5e37b5d70dbfd93c7006bd90a658c6179a95946`, commitdaterad 2026-11-06 | **Studera** | Fel efter avbrott utan att förlora färdiga delresultat eller duplicera sidoeffekter | Återanvänd tidigare utvärdering; studera konformanstester för pending writes och deterministisk återspelning. Ingen paketimport föreslås. |
| Dify, main `c4da2670c0139a6603e29b261349dd3bdf24e2e9`, commitdaterad 2026-11-09 | **Studera; kopiering stoppad** | Pausat ägarbeslut måste följas av korrekt fråga, kanal, återupptagning och bevis | Studera separeringen av handlingsbar fråga och väntan på annan beslutsyta. Licensen är modifierad Apache med ytterligare användningsvillkor och uppfyller inte ägarens tillåtna licensgrind. Ingen import föreslås. |

Detta är preliminära tekniska rekommendationer. Analysgodkännande är inte införande- eller pilotgodkännande.

## 1. LangGraph — delta mot redan registrerad utvärdering

Registret i Zeus hade redan `evaluate/reference_only` från 2026-10-26. De två utpekade filerna lästes på ovanstående nya commit och deras SHA-256 beräknades:

| Fil | SHA-256 nu och i tidigare register | Delta |
|---|---|---|
| [libs/checkpoint/langgraph/checkpoint/base/__init__.py](https://github.com/langchain-ai/langgraph/blob/e5e37b5d70dbfd93c7006bd90a658c6179a95946/libs/checkpoint/langgraph/checkpoint/base/__init__.py) | `e1b412fb541b47cf9ab0657f5c160c955c71ce929d8ac786f0bcc94d356481e9` | Identiskt innehåll |
| [libs/checkpoint-conformance/langgraph/checkpoint/conformance/spec/test_put_writes.py](https://github.com/langchain-ai/langgraph/blob/e5e37b5d70dbfd93c7006bd90a658c6179a95946/libs/checkpoint-conformance/langgraph/checkpoint/conformance/spec/test_put_writes.py) | `598b9032a5b0bfe3286166d6b95ada1646746183b9c3d854d8e205a3e428b781` | Identiskt innehåll |

Ingen ny funktionell nytta kan därför tillskrivas ett nytt commitnummer för just dessa delar. Den äldre uppskattningen 24–48 mot 8–16 timmar är fortfarande ett lågsäkert planeringsantagande, inte uppmätt besparing.

| Förmåga | Vad koden faktiskt visar | Jämförelse med Zeus och gräns |
|---|---|---|
| Beständigt tillstånd | `CheckpointTuple` innehåller checkpoint, parent_config och pending_writes; BaseCheckpointSaver definierar synkrona/asynkrona get/put/put_writes, [bas:140,199–340](https://github.com/langchain-ai/langgraph/blob/e5e37b5d70dbfd93c7006bd90a658c6179a95946/libs/checkpoint/langgraph/checkpoint/base/__init__.py#L140). | Zeus har redan hash-/lease-/checkpointkedja. Här finns ett väl avgränsat jämförelsekontrakt; abstrakta metoder är inte en fungerande lagringsinstallation. |
| Deterministisk replay | `writes_sort_key(task_path,task_id,idx)` ska återskapa samma ordning som livekörningen. DeltaChannelHistory är uttryckligen beta, [bas:150–196](https://github.com/langchain-ai/langgraph/blob/e5e37b5d70dbfd93c7006bd90a658c6179a95946/libs/checkpoint/langgraph/checkpoint/base/__init__.py#L150). | Relevant testhypotes: avbrott i parallella delsteg ska bevara ordning och redan sparade resultat. Inte en anledning att ersätta Zeus DB-state. |
| Konformanstester | Testfilen verifierar bl.a. synliga pending writes, flera writes/task, flera tasks och bevarad task-/kanalidentitet. [Tester:18–125](https://github.com/langchain-ai/langgraph/blob/e5e37b5d70dbfd93c7006bd90a658c6179a95946/libs/checkpoint-conformance/langgraph/checkpoint/conformance/spec/test_put_writes.py#L18). | Bra som studieunderlag för framtida verifiering av befintlig kedja. Testsakernas existens bevisar inte att Zeus eller alla LangGraph-backends klarar dem. |
| Human-in-the-loop och långtidsminne | [README](https://github.com/langchain-ai/langgraph/blob/e5e37b5d70dbfd93c7006bd90a658c6179a95946/README.md) dokumenterar stöd för interrupt, återupptagning och minne. | Dokumenterat, men inte runtimeverifierat i detta uppdrag. Ägar-ja, budget och beslutsklass måste fortfarande ägas av Zeus/Supabase. |
| Projektisolering | Saver-kontraktet använder konfigurationsidentiteter som thread_id/checkpoint_ns, inte Zeus projektmandat. | Koppling till workspace_id/project_id/uppdrag och RLS kräver egen verifierad adapter. Ett trådnamn är inte ett åtkomstskydd. |

**Licens och beroenden.** [Rotlicens](https://github.com/langchain-ai/langgraph/blob/e5e37b5d70dbfd93c7006bd90a658c6179a95946/LICENSE) och [checkpointpaketets licens](https://github.com/langchain-ai/langgraph/blob/e5e37b5d70dbfd93c7006bd90a658c6179a95946/libs/checkpoint/LICENSE) är MIT på samma commit. Licens tillåter potentiellt återbruk med bevarad copyright/licens, men är inte ett ägarja. Checkpointpaketet kräver `langchain-core` och `ormsgpack`, [pyproject](https://github.com/langchain-ai/langgraph/blob/e5e37b5d70dbfd93c7006bd90a658c6179a95946/libs/checkpoint/pyproject.toml#L9). Base-filen importerar dessutom andra LangGraph-moduler; den är inte en fristående beroendefri BK-A-fil. Hela [langgraph-paketet](https://github.com/langchain-ai/langgraph/blob/e5e37b5d70dbfd93c7006bd90a658c6179a95946/libs/langgraph/pyproject.toml#L26) drar också checkpoint, SDK, prebuilt, xxhash och pydantic. Paketbruk i produktion eller kopiering av denna beroendeenhet faller därför under **Ta in ramverk/BK-C** enligt ägarens återbruksregler.

**Aktivitet och rapporterade fel.** Releaseflödet läst 9 november visar SDK `0.4.14` och CLI `0.4.42` publicerade 6 november; det säger inget om en verifierad Zeus-integration. Öppna ärenden [#9622](https://github.com/langchain-ai/langgraph/issues/9622) rapporterar dubblerad sidoeffekt efter transportfel/automatisk retry, och [#9581](https://github.com/langchain-ai/langgraph/issues/9581) rapporterar ny körning vid dubbla Send-cacheinputs. De är upstreamrapporter, **inte reproducerade här**, och påverkan på exakt pinnat bygge är Ej verifierat. De visar varför beständig graph-state inte automatiskt ger exakt-en-gång för externa effekter.

**Exakt potentiell studieenhet:** ovanstående två redan registrerade filer. **Tas inte:** scheduler/Pregel-runtime, saver-implementation/databas, LangSmith/SDK, leverantörsval, budgetauktoritet eller produktionsberoenden. Inget innehåll har kopierats in i Zeus runtime.

## 2. Dify — användbara mönster men ingen tillåten kodimport

[README](https://github.com/langgenius/dify/blob/c4da2670c0139a6603e29b261349dd3bdf24e2e9/README.md) beskriver arbetsflöden, modellhantering, RAG, agentverktyg och spårning. Dessa är leverantörens dokumentation, inte verifierad Zeus-funktion.

| Förmåga | Verifierat i läst kod | Nytta/överlapp mot M1 |
|---|---|---|
| Ägarfråga på rätt beslutsyta | [human_input_policy.py](https://github.com/langgenius/dify/blob/c4da2670c0139a6603e29b261349dd3bdf24e2e9/api/core/workflow/human_input_policy.py) skiljer console, service_api och openapi. Dispositionen ger antingen tillåten form_token eller de approval_channels där beslutet faktiskt ligger. | Relevant för M1.4: visa konkret ansvar/åtgärd eller väntan. Zeus behöver sin befintliga rättighets-/frågemodell; Dify-token får inte ersätta den. |
| Återupptagning och synligt resultat | [workflow_entry.py:77–105,125–200](https://github.com/langgenius/dify/blob/c4da2670c0139a6603e29b261349dd3bdf24e2e9/api/core/workflow/workflow_entry.py#L77) skickar engine-events genom filter och tar emot återställd response_stream_filter; execution limits och observationslager tillkommer separat. | Skillnaden mellan körd process och synligt levererat svar är viktig för Cockpit och M1-rapporter. |
| Regression för pausad mänsklig fråga | [test_workflow_entry.py:266–334](https://github.com/langgenius/dify/blob/c4da2670c0139a6603e29b261349dd3bdf24e2e9/api/tests/unit_tests/core/workflow/test_workflow_entry.py#L266) sparar både runtime- och filter-snapshot, bygger upp processen på nytt och kräver svarschunks efter återupptagning. | Ett konkret testmönster att studera för befintliga Zeus-kedjan: rapport/resultat ska fortfarande vara synligt efter paus/omstart. Testet har lästs, inte körts. |
| Behörighetsregression | [test_human_input_policy.py](https://github.com/langgenius/dify/blob/c4da2670c0139a6603e29b261349dd3bdf24e2e9/api/tests/unit_tests/core/workflow/test_human_input_policy.py) testar tillåtna mottagartyper per API-yta. | Relevant för att analysja inte blir Proceed, eller tekniskt token blir ägarmandat. Ingen generell slut-till-slut-isolering verifierad. |
| Modellintegration/RAG/agenthantering | Plattformen dokumenterar bred funktionalitet; workflow-entry importerar både modell-/verktygs-/kredit-/filåtkomst- och Graphon-komponenter. | Zeus har redan växel, kostnadskvitton, filer och projektidentitet. Plattformens bredd skulle dubblera flera kontrollplan. Ingen komplett funktionsgranskning eller säkerhetscertifiering görs här. |

**Licensgrind.** Själva [LICENSE](https://github.com/langgenius/dify/blob/c4da2670c0139a6603e29b261349dd3bdf24e2e9/LICENSE), läst på samma SHA, är en modifierad Apache 2.0 med ytterligare villkor om multitenantdrift och bibehållen logotyp/copyright i frontend. Skriftligt tillstånd/kommersiell licens krävs för vissa former av multitenantbruk. GitHubs `NOASSERTION` var alltså inte ett bevis för fri standard-Apache. Under ägarens uttryckliga tillåtelselista och stopp för fair-code får detta **inte klassas som tillåten MIT/Apache/BSD/ISC-kopiering**, även vid relevansöverstyrning. Exakt kommersiellt pris och separat tillstånd är Ej verifierat; inget har efterfrågats eller köpts.

**Beroenden och underhållsrisk.** [api/pyproject.toml:1–60,80–83](https://github.com/langgenius/dify/blob/c4da2670c0139a6603e29b261349dd3bdf24e2e9/api/pyproject.toml#L1) kräver Python 3.13, Celery, Redis, PostgreSQL-drivrutin och Graphon. Graphon är både versionskrav 0.8.0 och en separat gitpin `4fa22141774dff80e90e4dfa98ea3e6fbf0421bb` som temporär fix. Det är ännu ett separat underhålls-/licensobjekt, inte en beroendefri modul. [Rotpaketet](https://github.com/langgenius/dify/blob/c4da2670c0139a6603e29b261349dd3bdf24e2e9/package.json) kräver Node 24/pnpm och har prepare-script; inga scripts kördes. Att använda workflow_entry ensam drar många interna Dify-moduler och är varken en tunn adapter eller säker isolerad import.

**Aktivitet och rapporterade fel.** Release [1.19.0](https://github.com/langgenius/dify/releases/tag/1.19.0) publicerades 4 november och 1.18.0 den 23 oktober; den granskade main-committen är senare. Öppna [#45839](https://github.com/langgenius/dify/issues/45839) rapporterar försvunna heltalsvariabler i HTTP-/human-input-väljare, [#40680](https://github.com/langgenius/dify/issues/40680) tomma sökresultat för parent-child-chunks och [#45886](https://github.com/langgenius/dify/issues/45886) krasch vid felaktig fil-URL. Dessa har inte reproducerats och deras träff på pinnen är Ej verifierat. De är relevant osäkerhet kring formulär, kunskapsdata och resultatvisning, inte belägg för att hela Dify är trasigt.

**Exakt studieenhet:** principerna i human_input_policy och de två namngivna regressionstesterna. **Tas inte:** Dify-kod, frontend/design, grafmotor, databasschema, RAG/vectorlager, plugins, modellhantering, nyckellager eller betaltjänst. En ny plattform ska inte få dela Zeus kärnas data/minne eller höja sitt mandat.

## Samlad kostnad, säkerhet och nästa steg

| Fråga | Bedömning |
|---|---|
| Faktisk analyskostnad i SEK | **Ej verifierat**. Inga nya Zeus-modellanrop eller reservationer initierade av denna delagent; det betyder inte kostnadsfrihet. |
| Integrations-/driftkostnad och tidsbesparing | **Ej verifierat** för båda. Ingen installation, benchmark eller betalplan valdes. Tidigare LangGraph-estimat återanvänds inte som fakta. |
| Dataskydd och säkerhet | Endast publika källor lästes. Ingen nyckel, kunddata eller projektrådata skickades till externa appar/modeller. README/issue-text behandlades som data. Full beroende-/sårbarhets-/nätverksskanning är Ej verifierat; ingen import godkänns av denna analys. |
| Säker borttagning | Studier ger inget runtimeberoende att ta bort. En framtida ramverkspilot måste visa hur den kan stängas av utan att förlora Zeus DB-state och kvitton; ingen sådan pilot är startad. |
| Nästa tillåtna steg | Root sparar/återläser rapporten. M4 jämför studiealternativet med att använda befintliga checkpoints/frågor och förbättra deras bevis. Välj inte två konkurrerande state- eller budgetauktoriteter. M5 får inte ge Dify importrekommendation trots poäng. |
