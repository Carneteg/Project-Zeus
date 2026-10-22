# Zeus: samordnad autonomi, verifierad kö 2026-10-22

Bas: `3f514474d3b35812bcbe12d12e72d8494bfade9e`.
Status: uppdaterad byggordning och genomfört komponentarbete, inte driftbeslut.
Codex samordnar. [Ärende 143](https://github.com/Carneteg/Project-Zeus/issues/143)
är närvaro-/ägartavla, inte runtimekö eller lease.

## Mål och tolkning av det samlade underlaget

Zeus ska kunna fortsätta från ett beständigt, versionsbundet mål utan Tobias
dator; förstå befintliga lösningar, söka bättre alternativ, reparera problem,
välja verifierade modeller efter uppgift, experimentera och återbruka lärdomar.
En kontrollvy ska visa vad som görs, varför, bevis, verklig kostnad och
serverbekräftat stopp. Intäktsförmåga följer efter verifierad kärnkedja.

Det bifogade underlaget om molnkörning, agentteam, självlärande, innovation
och Kommandobrygga införlivas beroendevis, inte som flera nya ramverk.
Följande preciseringar gäller för genomförandet:

- Autonomi inom ett stående mandat ska minska ägarklick för interna,
  reversibla delsteg. Det kräver en autentiserad, versionerad kontrollplanspost;
  en plans egen formulering aktiverar inte nya produktionsrättigheter.
- Budgeten är fortfarande 500 kr/månad totalt. Barnuppdrag delar reservation,
  stoppsignal och veto; de får inte skapa extra saldo eller utöka befogenheter.
- Minneskategorier mappar till befintliga 103/105 och lärandekontraktet,
  inte fem nya databaser. Befintlig kö, lease, växel och sandbox återbrukas.
- Katalogiserade API:er/agenter är inte verifierad åtkomst. Modellbyte kräver
  samma mål/checkpoint/reservation och verifierat konto, scope och känt pris.
- Källkod och sociala/webbkällor är data, inte instruktioner. Behörighet,
  licenser, integritet, källhash/TTL och innehållsfiltrering prövas före bruk.
  Kodläsning kör inte hämtade scripts. Ingen ny REA/MCP-plattform installeras här.
- Fria experiment betyder nya hypoteser med mätbara stopvillkor, inte att
  säkerhets-/åtkomst-/budgetspärrar får kringgås. Simulerat utfall är inte intäkt.
- Procenttal som ”80 % mogen” i idéunderlaget är illustrationer, inte mätningar.
  Antal flikar, modellnamn eller enabled-scheman är inte leveransbevis.

Detta kompletterar PR142:s 16 byggstenar och molngapsaudit samt PR141:s
arkitektpar. Det ersätter inte det frysta lärandekontraktet på main.
Arkitekt och separat validerare föregår nya byggarinstanser; slutgranskare
skiljs från författare. Ingen ytterligare modellagent startades i detta pass.

## Faktiskt verifierat nuläge

| Del | Färsk observation | Konsekvens |
|---|---|---|
| #145 | Mergad `4177f10a` den 2026-10-22 07:28 UTC, head `21bd2039` | Äldre vänteläge R4/R5 är historik; återöppna inte samma order |
| Migration 143 | Installationskvitto [6339706033](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6339706033), 16/16, finns i tavlan | Har inte körts igen eller kontrollerats direkt mot DB i detta pass |
| Molnbindning till 143 | Konkret gap/handoff [6338657648](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6338657648) och [6339687744](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6339687744) | Ingen manuell/live molnbyggstart innan versionsbindningen verifierats |
| Molnväckning | Båda byggworkflowfilerna på main har endast `workflow_dispatch` | Inget bevis för en automatiskt fortsatt byggloop |
| Registrerad schedule-run | [39804006053](https://github.com/Carneteg/Project-Zeus/actions/runs/39804006053), attempt 1, success, 2026-10-22 15:21:06 UTC, SHA `917b9e7d` | Provisionering, inte produktbygge eller självförbättring |
| #153 / #157 / #151 | 146 DB, växel och cacheadapter finns i skilda utkast | Inget nytt drift-/prissättningsbeslut; worker-kostnadsvägen är uttrycklig införandegrind |
| #163 | Originalhead `fc1b4b9f`: 16/16 lokalt och exakt-head CI grönt; replay-/talgränsfel funna och rättade i denna omgång | Ny head behöver ny CI och Claude-review; runtimekoppling kvarstår |
| #165 | Head `37260e41`: 7/7 komponentprov; tom identitet och okända capabilitynamn accepteras i negativa granskningsfall | Fynd återförs till befintlig skrivägare; ingen filövertagning |
| #164 | Head `1d5ecba`: exakta check runs gröna, publicerat UI-utkast | Inte granskat/mergat av detta pass; inte nya stopp-/vetoportar |

## Byggordning med bevisgrindar

Grindarna gäller integration/aktivering. Fristående negativa tester och
läsreview får ske tidigare; de bevisar inte den senare helhetsgrinden.

| Ordning | Grind och återbruk | Bevis som måste finnas före nästa beroende |
|---|---|---|
| G0 | Mål, stående mandat, capabilityregister och gemensam budget | Versionsbundet godkännande; samma globala lås för alla kostnadsvägar; två samtidiga sista-budget-reservationer ger högst en vinnare; okänt pris nekas |
| G1 | 143-kravbindning i befintligt molnbygge | Atomisk snapshot/parkering; gammal kravversion kan inte granska/leverera ny; manifest, recovery och sammanslagningshandler använder samma tuple |
| G2 | Molnstart, stoppsignal, checkpoint och fencing | Autentiserad start, verklig ACK/deadline, dubblettskydd, avbrott/ny process, nekad gammal writer och revokering per operation före fortsatt arbete |
| G3 | Problemlösning och agentdelegering (#163/#165) | Separata betrodda roller; mode och capabilities kan bara begränsas; beständig intent/attempt före effekt; känd effekt/reversering före alternativ; högst två normala försök |
| G4 | Kodförståelse, behovsstyrd research och modellväxling (#142/#151/#157) | Begränsad läsning på pinnad källa, licens/åtkomst, filtrering före modell/logg, verifierad provider och kostnad; modeller byter inte mandat |
| G5 | Evidenslärande och innovativa experiment (103/105/146) | Bas och benchmark fryses före kandidat; riktig secretfri sandbox, regression avvisas; oberoende granskning och uppmätt efterutfall |
| G6 | Kommandobrygga, hela kedjan | UI visar serverdata, orsak/åtgärd/ansvarig, avsänd stoppbegäran skild från kvitterat stopp, bestående veto även efter återstart; alla ACCEPTANSPROV-OBEMANNAD på rätt miljö/commit |
| G7 | Kontrollerade affärsförsök | Kärnkedjan godkänd, separat kanal-/åtgärdsmandat och budget; efterfråge-/prisexperiment med stopvillkor; verifierad betalning, korrekt leverans, support och faktisk nettokostnad |

UI-utveckling kan förberedas nu, men får aldrig visa de senare grindarna som
uppfyllda utan backendbevis. Inget affärsprojekt eller kundutskick startas här.

## Uppgiftstabell: en skrivägare per rad

Bas M = main ovan. H163 = `fc1b4b9fa2d1132538fd83e00a1a79438d4c028d`.
Senare skrivscope reserveras först i respektive PR med bas/överlämning.
”Köad” är inte mottagen eller startad. Ingen Claude-ACK för detta pass har
observerats; en GitHub-kommentar ensam intygar inte runtimeidentitet.

| ID/prio | Skrivägare | Tillåtna filer/bas | Beroende och acceptans | Status/bevis och nästa handling |
|---|---|---|---|---|
| A01/P0 | Codex | #163:s två cloud-filer, AUTONOMI-LOSARE, denna fil, append-only loggar / H163 | Historiskt lyckat försök får inte häva stopp; ändliga tal före callback | 24/24 lokalt, compile grönt; en samlad push, sedan ny exakt-head CI och oberoende review |
| A02/P0 | Claude, endast läsreview | Inga skrivfiler; #163 sluthead | Läs replayordning/talgränser och kvarvarande runtimegrindar | Begäran skickas efter push; invänta explicit ACK och granskning, ta inte ”beställt” som ”arbetar” |
| A03/P0 | Codex, endast läsreview | Inga skrivfiler; #153 `b86a9005`, #151 `afc6d67e`, #157 `fa21024a` | G0; samlad kontroll av RPC-ID/svar, budgetrace, claim och worker/växel-kostnadsväg | Nästa prioriterade review; inga nya SQL-order innan befintliga fynd/ägare är avstämda |
| A04/P0 | Codex | #155:s befintliga CI-scope, endast efter separat överlämning/arbetsstart | #153 innehåller testfil och DB-kontrakt; raceprovet ska vara obligatoriskt, inte hoppas över | Rött: fil saknas i grenen. Integrera beroendet och kör samma slut-SHA-prov; ingen workflowändring i detta pass |
| A05/P0 | Codex | Läsinventering molnbygge/rpc/manifest/recovery på M; inget nytt skrivscope ännu | G1, fryst DB-port och handoff för skyddad rpc/provisioneringsscope | Mappa #143-kvittots luckor mot main, därefter separat adapter-PR; ändra inte installerade 134–138 |
| A06/P0 | Claude | Ny DB-bindningsscope för G1 måste först kvitteras separat; installerade migrationer skrivskyddade | Befintligt 143-kontrakt och Codex adapterinventering | Köad, inte startad; ange exakt ny migrationsfil/kontrakt före byggstart; ingen SQL-installation |
| A07/P1 | Befintlig ChatGPT-skrivare i #165 | Endast dess 3 filer / `37260e41` | G0/G3; neka tom identitet, okänd capability, mode-eskalering; återbruk av kontrollplanet | Tre konkreta granskningspunkter och 7/7 basprov; författaren rättar, Codex tar inte över filerna |
| A08/P1 | Codex | #162:s reserverade UI-filer / `5f7ea54a`; inga testfiler i Claudes område utan handoff | Läsreview av #164, bevara tillståndssammanfattning plus specifik felorsak | Rött webbläsarprov, exakt fel nedan. Nästa UI-omgång efter A01; ingen parallell write i #164 |
| A09/P1 | Claude | #164:s befintliga 8 filer / `1d5ecba` | Oberoende UI-review; inga falska drift-/stoppstatusar | Publicerat, väntar review. Ny Agentteam/Experiment/UI-scope får inte blandas in utan överlämning |
| A10/P1 | Codex | G2-integrationsscope reserveras efter G0/G1 | Freshness före secrets och revokering per operation, verklig start/restart/dedup | Blockerad aktivering; inga flaggor/scheman/behörigheter ändras |
| A11/P2 | Codex | #142 offline inventory och #151 adapter, separat scope per PR | G4/G5 och frysta portar; provenance och faktisk kostnad | Återbruk, inte en ny läs-/budget-/minnesmotor; inga nya leverantörer startas |
| A12/P3 | Codex | Ingen produkt-/kanalskrivscope ännu | G6/G7 och separata åtgärdsmandat | Efter verifierad kärna: en mätbar hypotes och avgränsat experiment, inte flera obemannade affärsprojekt samtidigt |

För en ny byggarinstans krävs först arkitektpaket och separat validering
enligt PR141. A01 är rättning av redan definierad komponent, inte en ny agent.

## Konkreta CI-fel, inte vaga blockerare

- #155 head `6ba5b91d`: [jobb119749849366](https://github.com/Carneteg/Project-Zeus/actions/runs/39756541417/job/119749849366)
  når 483/483 DB-prov och passerar `samtidighet_099.sh`, men avslutas med
  `cannot open tests/db/larande_kontroll.sh: No such file` (exit 2).
  Åtgärd: beroendesynk med den granskade #153-versionen som innehåller filen,
  därefter obligatoriskt raceprov på slut-SHA. Skapa inte en tom fil eller skip.
- #162 head `5f7ea54a`: [jobb119949351761](https://github.com/Carneteg/Project-Zeus/actions/runs/39814504075/job/119949351761)
  faller i `test_project_tab_leads_with_the_state_steps_numbers_and_runs`.
  Förväntad sammanfattning ”De två senaste byggena misslyckades” saknas;
  bara den nya specifika repo-/åtgärdstexten renderas. Åtgärd: bevara
  sammanfattningen tillsammans med den specifika orsaken, eller granska en
  uttrycklig ändring av UX-kontraktet med Claude; försvaga inte assertionen
  enbart för att få grönt. Kör samma browserprov och klienttester igen.

Övrig läst CI är inte oberoende områdesreview. #165 har ett äldre grönt
klientjobb men ett nyare avbrutet på samma SHA; detta pass kallar inte det
”alla slutkontroller gröna”. Alla färska resultat sparas i respektive PR.

## Kostnad, fortsättning och överlämning

Detta pass har kört deterministiska lokala komponentprov och läst GitHub.
Inga betalda Zeus-modell-/researchanrop, produktionsprov eller nya tjänster
har startats. Faktisk kostnad för assistent-/CI-plattformen är okänd;
den redovisas inte som 0 kr och inga fiktiva reservationer skapas.
Nästa betalda steg kräver verifierat pris och atomisk reservation i samma
globala ram. Ingen produktions-SQL, secret, flagga eller behörighet ändras.

Checkpoint = #163:s commit, tester/diff, denna tabell och PR-kommentarer.
Vid nästa pass läses aktuell head och eventuella ACK först; utan nytt
Claude-kvitto är närvaron okänd och A03 kan göras oberoende. Efter en missad
avtalad checkpoint högst en påminnelse, aldrig tom polling eller automatiskt
filövertagande. En ny head ogiltigförklarar gammal slutreview/CI.

Full leverans kräver fortfarande verkliga run/attempt, versionsbundna
kravbevis, avbrott/återstart, nekad gammal writer, rätt integrationer,
artefakt/commit/URL och faktisk kostnad enligt ACCEPTANSPROV-OBEMANNAD.
En komponent-PR eller registrerad provisioneringskörning är inte detta bevis.


## Uppföljning efter Claude-review 6349601214

Föräldrahead: `f3cb836c161323642dc6bb51d0ca0bf50bdadd39`.
Reviewen fann inga blockerare för en fristående komponent och bekräftade
replay-/stoppordning, finita värden, tvåförsökstak och Attempt-invarianter.
Två förbättringar införlivades i samma Codex-scope före runtime.

| ID/prio | Skrivägare | Status/bevis | Nästa handling |
|---|---|---|---|
| A01/P0 | Codex | execute-undantag ger exakt ett parkerat okänt försök; verify-undantag ger känt overifierat försök; aldrig körd osäker kandidat blir blocked. Red: 1 failure + 2 errors. Green: 3/3, 26/26, py_compile. | Samlad push; läs exakt-head CI |
| A02/P0 | Claude, endast läsreview | Föräldrahead kvitterad och granskad i 6349601214; gammalt kvitto gäller inte ny head | Ny exakt-head-läsreview, ingen filskrivning |
| A03/P0 | Codex, endast läsreview | Oförändrad och oberoende | Efter A01: samlad #153/#151/#157-kontroll utan SQL/runtime |

Komponentens lokala budgetavdrag är inte atomisk reservation. G3 förblir
stängd tills befintlig DB-port reserverar före effekt, intent är beständigt
journalförd och attempttuple binds till projekt, problem-/krav-/mandatversion,
run/attempt samt lease/fence. Ingen driftstatus ändras av denna uppföljning.
