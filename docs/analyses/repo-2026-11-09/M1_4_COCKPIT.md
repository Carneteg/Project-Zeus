# M1.4 – Cockpit, beslutskö och drift

**Ansvarig:** Codex delagent `m1_cockpit` (OpenAI). **Datum:** 2026-11-09. **Status:** delrapport färdig för beständig publicering och återläsning; ingen annan-leverantörs slutgranskning lämnad. **Kodversion:** [Zeus main `3efbfd2d0a38e5c85bde8609213371917fe34c9d`](https://github.com/Carneteg/Project-Zeus/tree/3efbfd2d0a38e5c85bde8609213371917fe34c9d).

## Avgränsning och metod

Läst LAGE.md, AUTONOMI.md, AGENTS.md, BESLUTSKO.md, relevanta befintliga UI-moduler, migrationerna269/270/272, STATUS.json samt aktuella ärenden/PR670,673,677,666. Källkoden är pinnad; GitHub- och SQL-status är skrivskyddade ögonblicksbilder cirka06:34UTC. Inga nya funktioner, installationer, produktionssjälvtester, betalda Zeus-modellanrop eller ändringar i godkännanden utfördes.

LAGE och STATUS är daterade dokument, inte bevis för aktuell produktion. Ett lokalt simulerat test bevisar avgränsad logik, inte inloggad ägarresa i drift.

## Nuläge per förmåga

| Förmåga | Klassning | Verifierat och begränsning |
|---|---|---|
| Tre kölägen | Finns och fungerar i lokala prov; drift delvis verifierad | `nu/vantar/kommande` och separat verifierade mergeresultat. Färska versionsbundna kontroller krävs innan ägarknapp visas. UI20/20prov gröna. |
| Ansvarig, blockerare, konsekvens, nästa steg, bevis | Finns och fungerar i lokala prov | Alla fem fält renderas på befintliga kort; begränsade GitHub-länkar, escape av text, kontrolltid och SHA. Faktisk ägarvy ej omprovad här. |
| Läsfel, inaktuell eller ofullständig källa | Finns och fungerar i lokala prov | Fel/timeout/ogiltiga rader, mer än500rader och gammal avstämning ger okänt antal samt spärrade knappar; ett lyckat tomt svar är däremot noll. |
| Upptäcka saknade köärenden | Delvis implementerad | UI upptäcker PR utan kort, kort utan arbetsrad och ägarberoende steg utan beslutslänk.272 kan skapa deduplicerat versionsbundet kort när kontrollerna är klara. För generella projekt-/milestoneblockerare är kopplingen inte fullständigt verifierad. |
| Återanvända giltiga godkännanden | Finns och fungerar i lokala prov; snäv omfattning |272 kontrollerar `cockpit272:<pr>:<head>`, svarja, faktisk svarare och tid. Befintligt annat beslut blockerar ny dubblett tills omfattningen stämts av. Ett äldre ja flyttas inte till ny SHA. Detta verifierar inte automatiskt samtliga historiska godkännanden. |
| Markera löst efter resultat | Finns och fungerar i lokala prov; scope endast merge |272 kräver mergad PR, giltig mergeSHA och grön mergeCI. Kvitto säger uttryckligen att drift/projektleverans kräver separat verifiering. Mergen ensam är inte löst. |
| Projektbaslinje och Proceed/Adjust | Delvis byggd; känt driftgap |41-beslut visar hela baslinjen och spärrar Ja vid oläst/saknat underlag.270:s deduplicerade fråga om ny läsning finns på main men dess hjälpare saknas i drift. Ett nytt läsgodkännande är inte Proceed. |
| Terminala utredningsfel → svarbar fråga | Byggd men ej driftsatt |269 har hjälpare och svep för terminala fel utan nytt modellförsök. Hjälparen saknas i faktisk drift. Att en incident finns i loggen bevisar inte svarbart ägarbeslut. |
| Verklig agentaktivitet/modell/kostnad | Finns och fungerar i lokala prov; drift ej fullständigt verifierad |59e sammanför explicit projektkopplade tasks, körningar, events och observerade modellförsök. Reservation räknas inte som faktisk modell. Gamla signaler stoppar puls; okänd kostnad blir inte noll;38/38prov gröna. |
| Stabil drift och komplett pilotleverans | Bristfällig enligt aktuella arbetskvitton |673 redovisar natt9nov144/156gröna,12röda;271 är fortfarande ej merge-/driftklar. Polymorphic är separat projekt; baslinjens status och kostnader får inte bli Zeus analysresultat. |

## Kodbevis

Samtliga länkar är låsta till ovanstående SHA.

- **Köprojektion och klientgrindar:** [60b-cockpit-atgarder.js#L25](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/sites-admin/v3/src/js/60b-cockpit-atgarder.js#L25) läser fyra källor med explicit fel. [L42–104](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/sites-admin/v3/src/js/60b-cockpit-atgarder.js#L42) styr färskhet, grupper, knapp och saknade ärenden. [L106–122](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/sites-admin/v3/src/js/60b-cockpit-atgarder.js#L106) renderar de fem fälten och okända antal.
- **Persistent rapport/kö:** [272_cockpit_atgarder.sql#L4](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/272_cockpit_atgarder.sql#L4) kräver betrodd serverroll, versionsbundna länkar och färsk tid;L34låser perPR;L42–96bevarar beslut, särskiljer arbete från ägarbeslut och skapar saknat kort;L101–124sparar infoärende och verifierat mergeutfall. L126–127nekar klienternas exekvering.
- **Återhämtning:** [269_utredning_till_beslut.sql#L10](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/269_utredning_till_beslut.sql#L10) och [270_baslinjehinder_i_beslutskon.sql#L8](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/supabase/migrations/270_baslinjehinder_i_beslutskon.sql#L8).270L81–112kräver verklig ägarsession, samma begäran, och separatProceedefterrapport.
- **Baslinjens svarsyta:** [41-beslut.js#L31](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/sites-admin/v3/src/js/41-beslut.js#L31) läser ägarbeslutens metadata;L94–106spärrarJa vid oläst rapport/okända uppgifter;L136–137visar läsfel som felruta. Att rapporten är läst är uttryckligen en klientspärr, inte en extra databasgaranti.
- **Arbetsbild:** [59e-cockpit-arbete.js#L94](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/sites-admin/v3/src/js/59e-cockpit-arbete.js#L94) projekterar verkligt underlag;L161–210hanterar projektkonflikt, modellhistorik, terminalstatus och kostnad;L216–223redovisar ofullständighet. [60a-cockpit-folja.js#L6](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/sites-admin/v3/src/js/60a-cockpit-folja.js#L6) stoppar rörelse vid gammalt underlag och skiljer körning från leverans.

## Aktuella driftbevis och avvikelser

Skrivskyddad SQL mot`zxxxmxrhvhxpvgqebqhb`,06:33–06:34UTC:

```sql
select name,version from supabase_migrations.schema_migrations
where name ~ '^(269|270|272)_' order by name;
-- en rad: 272_cockpit_atgarder, 20261109053404

select to_regprocedure('public.zeus_utredning_agarfraga_269(uuid)'),
       to_regprocedure('public.zeus_baslinjehinder_fraga_270(uuid)');
-- null, null
```

272:s rapportfunktion finns. `has_function_privilege(...,'EXECUTE')` gavanon=false,authenticated=false,service_role=true. Det bekräftar ACL i drift, inte alla datavägar. Inga funktioner anropades för att skriva data eller köra självtest.

[Driftworkflow42567985710](https://github.com/Carneteg/Project-Zeus/actions/runs/42567985710) ärcompleted/success på exaktmainSHA,05:33–05:34UTC. [Kvitto-PR677](https://github.com/Carneteg/Project-Zeus/pull/677) anger272:smd5`724504b47fecba571eedeecfc1305d19`,2/2självtester ochadvisors15/0/155/1. Dessa självtester/advisors har **inte körts om** i denna inventering. PinnedmainSTATUSlistar272`ej_i_drift`; detta är dokumentationseftersläpning medan677äröppen, inte skäl att återinstallera272.

Aktuell SQL visar23infoärenden från`cockpit_arbetslage`. För673är gruppenkommande, blockerareutkast, granskning saknas, head`572427cf87a9bf2fac5fa03212bb1300b1945ec6`. För677ärgruppenvantar,ansvarigGemini,blockeradgranskning,head`eaf71a2519b5fae60df0d09df2200258957beaa9`. Att kortet sägerGemini bevisar inte att en tillgänglig granskare faktiskt anropats.

[666](https://github.com/Carneteg/Project-Zeus/pull/666) är redan mergad`ce117b51834414f25647b09b67aa1c35205b4651` efter ägarens engångsundantag frånGemini. Dess **aktuella** blockerare är återstående269/270installation, inte ett nytt mergeja eller en nyGemini-beställning för den tidigare mergen. Förväntningen att666ska vara granskningsblockerad var korrekt före ägarundantaget och mergen; daterade uppgifter får inte återanvändas som dagens status.

## Tester faktiskt körda här

Befintliga tester på pinnade källfiler, inga beroenden installerade:

| Kommando | Resultat | Bevis |
|---|---|---|
| `node test-v3-cockpit-atgarder.cjs` | exit0,20fall | Testar666granskningsväntan, färdigtbeslut, saknatkort, giltigtja, nySHA, varje läsfel, inaktuellkälla, mergeskildfrånlöst och HTML-skydd. |
| `node test-v3-cockpit-arbete.cjs` | exit0,38fall | Testar egenarbetssignal, terminalstatus, cache/urvalsgräns, faktiskmodell, projektkonflikter, kostnad/okänt och nästa planerade del. |

Exakta befintliga testfiler: [åtgärder](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/sites-admin/test-v3-cockpit-atgarder.cjs), [arbetsunderlag](https://github.com/Carneteg/Project-Zeus/blob/3efbfd2d0a38e5c85bde8609213371917fe34c9d/sites-admin/test-v3-cockpit-arbete.cjs). Lokalstdout sparad som`m1-recovery/source/cockpit/TEST_ACTIONS.txt` och`TEST_WORKSTATE.txt`. HelaUI-CI, inloggad ägarresa och generellt alla knappar: **Ej verifierat i denna del**.

## Blockerare, ansvar och nästa steg

| Blockerare | Ansvarig | Konsekvens | Nästa tillåtna steg |
|---|---|---|---|
|269/270saknas i drift | Befintlig driftägare/Codex, Tobias vid ägargrind | Terminala utredningar och saknad baslinjerapport har inte dessa nya automatiska kövägar | Fortsätt separat godkänd driftordning med gren/torrkörning/grind. Ingen installation i analysen. |
|272kvitto väntar i677;mainSTATUSefter | Befintlig kvittoägare och oberoende granskare | Dokument kan visa äldre driftstatus | Verifiera677:saktuellakontrollerochgranskning; ingen dubbelinstallation. |
|12röda nattsviter enligt673 | Befintlig byggägare673/271 | Stabilt nattläge saknas | Prioriterat befintligt reparationsspår före nya funktioner; ingen provomkörning i produktion här. |
|Cockpit koppling för nyaM1deluppgifter ej läst i ägarsession | Root/Codex | Rapportfiler ensamma bevisar inte synlig uppföljning i appen | Återläs beständiga rapporter och redovisa registrering/synlighet somEjverifieratomåtkomstsaknas. |
|Ingen inloggad ägarresa körd här | Root/Codex | Fullt driftutfall kan inte påstås av dessa58lokalaprov | Återanvänd tidigare verkliga kvitton med deras datum/scope; annars behållEjverifierat. |

**Kostnad:** denna delagents faktiskaSEK,CI- och chattkostnad är **Ej verifierat**. Inga nya Zeus-modellanrop eller reservationer initierades av delagenten. Detta betyder inte att arbetet är kostnadsfritt. Polymorphics tidigare11,6901kr hör dess egna misslyckade baslinje och ska stå separat. Ingen ägarattest, historik eller kostnad har ändrats.

