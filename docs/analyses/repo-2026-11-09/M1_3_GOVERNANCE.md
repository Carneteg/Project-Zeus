# M1.3 — Budget, mandat och projektisolering

**Ansvarig:** Codex, delagent `m1_governance` (OpenAI; exakt modell-ID och SEK-kostnad Ej verifierat).  
**Status:** käll- och driftinventering genomförd; permanent sparning och återläsning utförs av koordinatorn. Detta är analys, ingen oberoende slut-ACK.  
**Kodbas:** `Carneteg/Project-Zeus@3efbfd2d0a38e5c85bde8609213371917fe34c9d`.  
**Driftkälla:** Supabase `zxxxmxrhvhxpvgqebqhb`, endast SELECT 2026-11-09, budgetögonblick 06:33:23 UTC. Inga data, inställningar, nycklar eller produktionsfunktioner ändrades.

## Nuläge och verifieringsnivå

| Förmåga | Klassning | Bevis och praktisk gräns |
|---|---|---|
| Gemensamt månadstak | Finns; aktuell konfiguration verifierad, avvisning vid överskridande inte omprovad | Driftfunktionen `zeus_budget_globalt_tak()` returnerar **5000 kr**. `zeus_budget_globalt_prova` låser globalt och jämför total + ny kostnad med taket. Källbevis [252:223–240, 339–358](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/252_inga_smatak.sql#L223); aktuell funktionsdefinition läst i pg_proc. |
| Reservation och avräkning | Finns; kod och aktuell total verifierade | Global total = `zeus_manad_kostnad(null) + zeus_budget_reserverat() + zeus_moln_manad_kostnad()`; molnet räknar pågående körningars värsta fall. En växelrad måste först ha status reserverad och giltigt pris. [252:252–297, 380–421](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/252_inga_smatak.sql#L380). Ingen ny betal-/reservationstransaktion körd här. |
| Projekt- och uppdragssmåtak | Finns som historiska värden; stoppar normalt inte byggvägen | 252 provar arbetsyte-/uppdragstak endast i `zeus_smatak_prov()`. Växelns 2000 kr och molnets 100 kr är informationsvärden, inte likvärdiga tak med globalt 5000. [252:328–358](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/252_inga_smatak.sql#L328). Detta ändrar inte ett särskilt ägarmandat för denna analys. |
| Idempotens och kostnadsosäkerhet | Finns; kodverifierat, konkurrensprov ej omkört | V5 har unik markör, unik kombination pilot/idempotency_key, transaktionslås och `okand_kostnad` som behåller reservation. [167:98–174](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/167_v5_budget_idempotens.sql#L98), [167:407–409, 492, 598–680](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/167_v5_budget_idempotens.sql#L598). Detta är den avgränsade V5-vägen; inte bevis för alla externa sidoeffekter. |
| Arbetsytebindning | Finns; driftsatt definition verifierad | `agent_tasks.workspace_id` är obligatorisk; triggern nekar byte av arbetsyta. Växelgrinden nekar mismatch mellan task och loggrad. [033:168–220](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/033_multiprojekt_workspaces.sql#L168), [252:235–240](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/252_inga_smatak.sql#L235). SELECT av pg_proc bekräftar aktuell `zeus_task_workspace_guard`. |
| Separata projektceller hela vägen | Delvis implementerad/verifierad | Arbetsytor, project_id/projekt_id och separat projektunderlag finns. Däremot är **prompt_context_provenance_gate_active=false** i styrkontraktet. Enbart workspace/RLS bevisar inte att varje prompt isolerats mellan affärsprojekt. [Kontrakt:10–15](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/contracts/zeus/governance.v1.json#L10). |
| RLS och läsåtkomst | Finns; katalogstatus verifierad, full negativ åtkomstresa ej körd | `agent_tasks`, `zeus_workspaces`, `zeus_projektfiler` har RLS på, FORCE RLS av. Deras ägarpolicy använder `is_admin()`, inte ett per-project-predikat. Ägarens sammanhållna insyn är avsiktlig; detta är inte i sig en konstaterad läcka. Service/definer-vägar måste dessutom upprätthålla projektidentitet. [033:482–498](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/033_multiprojekt_workspaces.sql#L482). |
| Nyckelisolering | Finns med uttrycklig delningsväg; statiskt verifierad | 248 får koppla samma Vault-post mellan arbetsytor i tillåten grupp; ägarfunktion krävs, request_id binds till argument och service_role saknar execute. Inga hemliga värden lästes. [248:164–263](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/248_nyckel_till_arbetsyta.sql#L164). Inte bevis för fysiskt separata nycklar per projekt. |
| Mandat, människogrind och försök | Finns; kontrakt och statiska tester verifierade | Kontraktet förbjuder korsprojektkontext och självhöjt mandat, anger två försök och oberoende granskning för budget/säkerhet/produktion. [Kontrakt](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/contracts/zeus/governance.v1.json#L34), [AUTONOMI: BK-C och C-listan](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/docs/zeus/AUTONOMI.md). Kontraktstext ensam är inte slutbevis för varje runtime-väg. |

## Färska läsbevis och budgetkonflikt

Read-only-frågor och utfall:

```sql
select now(), zeus_budget_globalt_tak(), zeus_budget_global_total(),
       zeus_budget_reserverat();
-- 2026-11-09 06:33:23.779444+00 | 5000 | 920.8581 | 0

select nyckel,varde from zeus_installningar
where nyckel in ('budget.manadstak_totalt_sek',
                'vaxel.manadstak_sek','moln.tak_sek_per_manad');
-- total 5000; växel 2000; moln 100.
```

**920,8581 kr är den globala funktionens total inklusive reservationer och molnets beräkningsregel. Det är inte denna M1-dels kostnad.** `zeus_budget_reserverat()=0` avser den namngivna hjälparens uppdrags-/V5-reservationer; ingen slutsats dras om att varje annan möjlig kostnadsosäkerhet är noll.

Dokumentkonflikten är verklig: generisk äldre ägarram/kontrakt nämner 500; AUTONOMI och migration 255 nämner 10000; faktisk drift returnerar 5000. Migration [255:14–26](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/255_totaltak_10000.sql#L14) är historiskt höjningsbeslut, inte bevis för dagens inställningsvärde. Ingen siffra eller gräns har ändrats. Ett tillgängligt globalt saldo ger inte i sig nytt mandat till analyskostnad.

SELECT av arbetsytor gav aurefold=0, mingle=0, projekt=2000, refraim=0, zeus=1500 kr i äldre monthly_budget_sek-kolumn. Aggregat över agent_tasks visade 34 uppdrag/3 olika projekt_id i arbetsytan projekt och 414 uppdrag/1 projekt_id i zeus. 5 respektive 413 saknar projekt_id; många är interna uppdrag, så detta är **inte** ett konstaterat regelbrott. Det visar varför separat arbetsyta inte kan antas vara ett komplett skydd per affärsprojekt. Exempelvis skapar projektanalysrutinen uttryckligen läsuppdrag i arbetsytan zeus och binder underlagen till project_id [237:749–843](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/237_projektimport.sql#L749).

## Tester och bevisens gräns

Tre befintliga tester i [tests/test_governance_contract.py](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/tests/test_governance_contract.py) kördes lokalt nätverksfritt: **3/3 OK**. De kontrollerar obligatoriska invarianter, att växelns inbäddade kontrakt har exakt samma bytes/hash som JSON-filen och att ännu oimplementerade grindar uttryckligen är markerade som inaktiva.

Snapshot verifierades mot GitHubs blob-SHA:
- kontrakt `1e7074301f124d7a029798fefdc58bb5aa997b76`;
- växel core.ts `cb67e646d0ad59b2f212143c4c2aeddbb8bd2372`;
- testfil `386ca050ba73a25f27b50c130e0ad2de8af880cc`.

Första lokala snapshotkopian hade ett extra radslut från kopieringen; bytekontrollen upptäckte det. Endast snapshotkopian korrigerades och originalblobbarna verifierades före den gröna körningen. Ingen produktkod ändrades.

Databassjälvtester som skriver testdata eller ändrar inställningar kördes **inte** i produktion. STATUS.json innehåller historiska gröna 252-kvitton från 7 november, men de utgör inte en ny körning den 9 november. Full race-/RLS-/service_role-/promptproveniensverifiering för samtliga projekt är **Ej verifierat**. Tre kontrakttester innebär inte att hela Zeus är grönt.

## Kostnad, blockerare och nästa steg

| Post | Faktisk / reserverad / uppskattad |
|---|---|
| Denna delanalys i ChatGPT/Codex | Faktisk SEK **Ej verifierat**; ingen ny Zeus-modellreservation eller betalt API-försök initierat av delagenten; uppskattning Ej verifierat. Ingen kostnadsfrihet påstås. |
| Tidigare 11,6901 kr | Tillhör Polymorphics misslyckade baslinje, återanvänds som historiskt felunderlag och bokförs inte om till externa M1. |
| Global ögonblicksbild | 920,8581 kr i global total; hjälparreservation 0 kr; är ingen projekt- eller milestonekostnad. |

**Blockerare:** exakt kostnad för abonnemangsanalysen saknas; dokumentvärden och aktuell budgetinställning skiljer sig; full projektproveniens saknar aktiv grind och komplett negativt testbevis. Ingen ny ägarfråga krävs för fortsatt läsanalys.

**Nästa åtgärd:** root sparar denna fil på dokumentationsgrenen och läser tillbaka exakt innehåll före M1.5. M2–M4 ska jämföra externa lösningar med befintlig global budgetlåsning/idempotens och fokusera på verifiering av projektkontext, inte föreslå en parallell budgetauktoritet. Kritiska driftsfel behåller förtur; eventuell rättning av runtime eller styrdokument ligger utanför denna delanalys.
