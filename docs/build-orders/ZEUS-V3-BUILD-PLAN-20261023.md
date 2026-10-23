# Zeus V3 – beroendestyrd byggplan

Version: 1.0-draft  
Ägare: Tobias Carneteg  
Samordnare: Codex  
Källorder: `docs/ZEUS-UPPDRAG-TILLAGG-V3.md`  
Bas vid planering: `main@9c77871d0969cc37ec31b8c0781a4bb2ddeb34ae`  
Status: planerad, inte driftsatt

## Arbetsregel

Varje rad har exakt en skrivägare. En status får bara flyttas efter bevis på exakt commit och miljö. Dokumentation, grön CI eller en preview är inte driftbevis. Kostnad avser Zeus providerkostnad; okänd plattformskostnad anges separat.

| ID | Prioritet | Skrivägare | Tillåtna filer/scope | Beroenden | Mätbar acceptans | Status | Kostnad/bevis | Nästa handling |
|---|---:|---|---|---|---|---|---|---|
| V3-00 | P0 | Codex | Läsning av `STATUS.json`, mergade kontrakt och verifierade driftkvitton | Inga | 146, #154-runtime, globalt 500 kr-tak, nödstopp, workspaceisolering och ensam writer verifierade i rätt miljö | Pågår | Läsning 0 kr; main `9c77871d` | Samla färska driftbevis; stoppa endast beroende runtimearbete |
| V3-01 | P0 | Claude | Endast kontrollplansdokument i egen draft-PR | V3-00 eller dokumentarbete utan runtimekoppling | Domänklass, RAG, secret-intag, retention, budgetport och capabilitymodell är entydiga; oberoende review på exakt head | Väntar startkvittens | Ingen verifierad ny Claude-ACK för #175 | Kvittera bas, filscope och körstart innan skrivning |
| V3-02 | P0 | Claude | `worker_v1_2.py`, `cloud_runtime.py` och fokuserade testfiler efter fryst kontrakt | V3-01 | Okänd klass stoppar; `affarside` kan inte skriva Project-Zeus; `zeus_formaga` kan inte starta affärsflöde; mutationsprov röda utan grind | Blockerad | Delvis närliggande arbete finns i #169; får inte dubbleras | Återanvänd #169 och bygg endast verifierat gap |
| V3-03 | P0 | Claude | Befintlig dubblettgrind och testfiler | V3-01 | Samtidiga lika projekt ger en kandidat; likhet redovisas med befintligt ID och skillnad måste beläggas | Blockerad | #169 innehåller preliminär implementation | Exakt-head-review av #169, sedan gaptest |
| V3-04 | P0 | Claude | Kommandobryggans integrations-/inställningsyta och befintlig Vault-adapter | V3-01, säkerhetsdesign | Secret är write-only; fel scope nekas; UI/logg/artefakt läcker inget värde; sparad skiljs från verifierad | Blockerad | Inga secrets får skapas från planerings-PR | Speca negativa prov och återanvänd befintlig nyckelkontroll |
| V3-05 | P1 | Claude | Additiv Supabase-migration för befintligt lärandekontrollplan | V3-00–04, separat DB-review | RLS korsarbetsytetest nekar select/rank/update; källnyckelhash skiljs från innehållshash; retention/radering verifieras | Blockerad | Ingen SQL körd | Designreview före migrationsfil |
| V3-06 | P1 | Claude | `supabase/functions/vaxel/` och kontrakt/test | V3-05, känt embeddingpris | Atomisk reservation mot samma globala tak; okänt pris stoppar; settlement bokför faktisk kostnad | Blockerad | Ingen modellkostnad | Frys request/response och prisrad |
| V3-07 | P1 | Codex | Avgränsad `rag_sok`-adapter och tester | V3-05–06 | Serverbundet workspace; begränsade utdrag; TTL/osäkerhet/källa; promptinjektion avvisas | Blockerad | Ingen separat minnesdatabas | Bygg först efter fryst RPC-kontrakt |
| V3-08 | P1 | Claude | Rådets befintliga skill/prompts och test | V3-01 | Fem frågor krävs; saknat markeras; siffror uppfinns inte; nästa billigaste prov returneras | Blockerad | Modellkostnad 0 kr i fixtures | Implementera som fokuserad separat PR |
| V3-09 | P1 | Codex | Ny separat sandbox-workflow, runnerkod och tester | V3-00–01; workflow-review | Nätverkslös, uid 65534, read-only, resursgränser, inga secrets/write-token/host mounts, max två försök | Blockerad | #150 är uttryckligen inte sandlådan | Arkitekturspec + hotmodell före workflowkod |
| V3-10 | P2 | Codex | Providerbundna webhook-adaptrar | V3-00, V3-04, verifierad integration | Signatur, replay, idempotens, workspace, capability och budget verifieras före köpost; osäker effekt parkeras | Blockerad | Externa testkostnader okända → stoppläge | En provider per PR, Stripe först efter testnyckel |
| V3-11 | P2 | Codex | Analytics-adapter och kalkylatortest | V3-04 | Verifierad trafik/kostnad/intäkt; okänd attribution visas som osäker | Blockerad | Ingen leverantör vald | Inventera befintlig integration före nytt API |
| V3-12 | P2 | Codex | `visuell.py`, Playwright och växeladapter | V3-06, V3-09 | Mobil/desktop, overflow, felstater och kärnflöden; vision är stödbevis, inte ensam releasegrind | Blockerad | Visionpris måste vara känt | Hemlighetsfri fixturesvit först |
| V3-13 | P2 | Claude | Isolerade agentroller/prompts och handoffschema | V3-01, V3-09 | Sex roller i ordning; maskinläsbar handoff; Risk Manager-veto kan inte hävas; endast simulation | Blockerad | Inga livekonton/nycklar | Kontraktstest före agentkoppling |
| V3-14 | P0 | Codex | Obemannad worker-adapter i #172/#174-scope | V3-00 och separata DB-RPC:er | Auth, wake-id, ACK-deadline, lease/fence, dubblettskydd, restart och budget bevisade sammanhängande utan dator | Pågår i separata draft-PR:er | #172 receiver; #174 sändaradapter; ej drift | Exakt-head-review; bygg DB-port först efter ägarhandoff |
| V3-15 | P0 | Codex | Dashboardens läsmodell, inga hemligheter | Varje delsystems bevis | Visar Gjort/Pågår/Nästa/Blockerad per Zeus och projekt med orsak, ansvarig, nästa handling, commit, miljö och kostnad | Delvis klar på main | #170 mergad; driftdata måste verifieras | Koppla endast nya bevisfält som finns i befintlig sanningskälla |
| V3-16 | P0 | Oberoende granskare | End-to-end-bevis, inga byggfiler | V3-00–15 | Avbrott/återstart utan dubbla effekter, återkallad writer nekas, fel nyckel/scope nekas, rätt URL/commit/miljö/kostnad verifieras | Blockerad | Inte en självgranskning | Kör först när alla beroenden har exakt-head-bevis |

## Aktiv kritisk kedja

1. V3-00 verifierar verkligt driftläge.
2. V3-01 fryser kontrollkontraktet.
3. V3-02–04 stänger klassificering, dubbletter och secret-intag.
4. V3-05–07 bygger minneskedjan utan parallell budgetmotor.
5. V3-09 och V3-14 etablerar säker kodkörning och verklig molnväckning.
6. V3-08 samt V3-10–13 kopplas först när deras beroenden är verifierade.
7. V3-16 avgör levererad funktion; ingen byggare får godkänna sin egen slutleverans.

## Stopplinjer

- Ingen SQL, workflow, secret, flagga, behörighet eller produktion aktiveras från denna plan.
- Zeus får tilldela capabilities endast inom en versionsbunden ägarpolicy, minsta scope, budget, TTL och omedelbar återkallelse.
- Ett affärsprojekt får aldrig ärva skrivåtkomst till Project-Zeus.
- Hämtad kod eller nättext är oprivilegierad evidens tills licens, proveniens, sandbox och regression är verifierade.
- Saknad integration stoppar bara beroende steg; övrigt arbete fortsätter.
- Okänd extern effekt medför avstämning, inte blind retry.
