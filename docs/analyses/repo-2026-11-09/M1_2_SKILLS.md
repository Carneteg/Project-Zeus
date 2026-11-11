# M1.2 — Skills och arbetsminne

Datum: 2026-11-09. Ansvarig: Codex-delagent `m1_skills` (OpenAI). Status: **Sakgranskad delrapport; lokal återläsning verifierad separat. Beständig GitHub-publicering och återläsning utförs av koordinatorn.**

Kodbas: [Zeus main `3efbfd2d0a38e5c85bde8609213371917fe34c9d`](https://github.com/Carneteg/Project-Zeus/tree/3efbfd2d0a38e5c85bde8609213371917fe34c9d). Inga produktionsändringar, installationer eller betalda Zeus-modellanrop har utförts i denna del.

## Nuläge och bevis

| Förmåga | Bedömning | Verifierat underlag och begränsning |
|---|---|---|
| Återanvändbara arbetsmetoder i repot | Finns; användningsdisciplin delvis verifierad | Sju `SKILL.md` finns under `.claude/skills/`. `improvement-loop` beskriver läsning av lärdomar, val av relevant skill och återföring till Git. Detta är processbeskrivning, inte bevis att alla molnuppdrag automatiskt väljer eller förbättrar skills. |
| Äldre förslagsbibliotek för skills | Delvis verifierat | [008:10–27](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/008_agent_skills.sql#L10) definierar `agent_skills` med proposed/approved/rejected/retired och admin-RLS. Aktuell promptinjektion från detta äldre bibliotek har **inte verifierats** i de lästa produktionsfilerna. Migrationens kommentar ensam räcker inte som driftbevis. |
| Specialistroller i Rådet | Byggt; statiskt verifierat | [049:37–64](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/049_radet.sql#L37) binder skilltext till SHA-256, tillåtna arbetsytor och skyddad katalog. [workern:2514–2542](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/worker_v1_2.py#L2514) kontrollerar roll och hash före modellanrop; domare/board får expertresultat. Aktiv körning och dagens leveranskvalitet är Ej verifierat här. |
| Erfarenhetsminne från verifierade utfall | Byggt; aktiv kvalitet Ej verifierat | [105:342–440](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/105_larande.sql#L342) sammanställer fasta lärdomar: problem efter tre rotuppdrag, verifierat efter fem på minst två dagar, föråldring efter tid eller förbättring. Agentens egen klar-text räcker inte. |
| Relevanta lärdomar i nästa bygge | Byggt; statiskt verifierat | [beslut.py:53–65](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/beslut.py#L53) skickar högst fem maskerade lärdomar med högst 300 tecken vardera som DATA. [workern:3823–3847](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/worker_v1_2.py#L3823) registrerar underlag och för in lärdomarna för leveransuppdrag. Detta är inte automatisk förbättring av valfri skill. |
| Anteckningar under en modellkörning | Finns; begränsad beständighet | [agenten:1173–1208](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/desktop_agent_v1_2.py#L1173) behåller högst 40 anteckningar à 600 tecken under historikkomprimering. [2073–2126](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/desktop_agent_v1_2.py#L2073) initierar tom historik/anteckningar vid varje körning. Dessa anteckningar är alltså inte i sig ett återstartssäkert rapportarkiv. Automatisk återladdning efter processdöd är Ej verifierat. |
| Långsiktiga ägarfakta/preferenser | Delvis verifierat | [017:11–25](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/017_agent_memory.sql#L11) definierar `agent_memory`, typer, källuppdrag och godkännandestatus. `project` är där fritext; detta bevisar inte den senare projektisoleringen. Automatisk aktuell hämtning av godkända minnen är Ej verifierat i denna avgränsade läsning. |
| Samma verifierade projektunderlag för modellvägar | **Verifierat i lokala befintliga prov: 6/6** | [cloud/project_context.py:25–98](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/cloud/project_context.py#L25) kräver projektets lagringssökväg, verifierar filhash, begränsar antal/tecken och skapar manifestdigest. [100–144](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/cloud/project_context.py#L100) kapslar data i digestbundet JSON. Prov verifierar också koppling till agent, granskare och checkpoint. Driftbeteende över verkligt leverantörsbyte är inte testat här. |
| Återupptagning efter avbrott | Delvis verifierat | [workern:3817–3860](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/worker_v1_2.py#L3817) skiljer verifierat agentsteg från lärdomar och binder kontextdigest. [deployment_checkpoint.py:41–145](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/cloud/deployment_checkpoint.py#L41) använder auktoritativ återläsning och låst deployment efter tappad skrivkvittens. Det gäller deployment, inte automatisk återställning av en avbruten analysrapport. |
| Testad förbättring/versionering | Byggstenar finns; generell skill-livscykel delvis implementerad | [146:313–448](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/146_larande_kontroll.sql#L313) ger kravversionsbundet försök, belägg, fryst benchmark, experiment och införandebeslut. [146:917–1034](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/146_larande_kontroll.sql#L917) avvisar ändrad suite/runner/config eller kravversion. Detta bevisar inte att varje SKILL.md har automatisk kvalitetsmätning, modellanknytning och rollback i drift. |

## Vad som faktiskt testats

Källfiler hämtades med exakt commit ovan till en separat lässnapshot. Befintligt prov kördes:

```text
PYTHONPATH=cloud python3 -m unittest discover -s cloud -p test_project_context.py -v
Ran 6 tests in 0.002s — OK
```

Proven omfattar samma modellneutrala kontext, inbäddade falska instruktioner, fel projektväg, ändrade filbytes, JSON-expansion över gränsen samt kopplingen till produktionsworkern. Provets fake-klient gör inga nätverksanrop. Det sista provet är källkodskontroll, inte full körning av en modellväxling.

Produktionsworkern är **`worker_v1_2.py` i reporoten**. Prov [test_project_context.py:90–104](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/cloud/test_project_context.py#L90) avvisar en gammal kopia under cloud/.

[docs/projekt/LARANDE.md](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/docs/projekt/LARANDE.md) beskriver ett historiskt självtest 7/7 för 105/106 den 17 oktober. Det har **inte körts om** här. Nuvarande lärdomsantal, nattlig sammanställning, aktiva skillversioner, faktisk förbättring per skill samt återställningsprov i drift är **Ej verifierat**.

## Brister och relevans för senare jämförelse

1. Tre skilda lager får inte förväxlas: Git-sparade arbetsmetoder, äldre föreslagna skills och checksummebundna expertroller. Att en fil finns innebär inte att molnagenten använder den automatiskt.
2. Generell automatisk skillupptäckt → val → kvalitetsprov → godkänd ny version → återställning är inte verifierad som sammanhängande flöde. Extern jämförelse bör pröva denna konkreta lucka, inte införa ett andra minneslager.
3. Körningsanteckningar överlever historikkomprimering men initieras tomma vid ny körning. M1-delrapporter ska därför sparas som egna filer innan beroende analys fortsätter.
4. Erfarenhetsbaserat modellval är ett annat lager än skill-lärande. Policyfilens skugglägestext och äldre dokument ska inte användas som bevis för dagens aktivering; M1.1 verifierar modellväxeln.

## Ansvar, blockerare, nästa steg och kostnad

| Fält | Verifierat läge |
|---|---|
| Leverans | Denna avgränsade M1.2-rapport med pinnade kodreferenser och 6/6 lokala tester. |
| Blockerare | Ingen blockerare för filpublicering. Saknade färska drift- och effektmått hindrar påståendet att generell skillförbättring fungerar i drift. |
| Nästa steg | Koordinatorn publicerar och återläser filen. M1.5 använder dessa statusgränser; M2/M3 jämför endast konkreta luckor. |
| Kostnad | Denna ChatGPT/Codex-delagents faktiska kostnad i SEK: **Ej verifierat**. Ingen ny Zeus-reservation eller betald modell-API-körning initierad. |
| Tidigare 11,69 kr | Tillhör Polymorphics misslyckade baslinje; får inte bokföras som Zeus externa M1. |
| Granskning | Delanalys från samma leverantör som koordinatorn; ingen oberoende annan-leverantörs-ACK eller mergebehörighet. |
