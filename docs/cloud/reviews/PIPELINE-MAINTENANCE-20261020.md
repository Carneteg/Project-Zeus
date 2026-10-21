# Git-fixtur: oberoende regression och kvitto, 2026-10-20

## Avgränsning och källa
Bas: `6cddad8a0e30fb4f7fbbe0df88bf1d64511f4ad4`, efter Claudes #115 och #114.
Detta pass ändrar INTE cloud/test_pipeline.py, runtime, agent_base, SQL, UI,
provisionering, RPC, workflow, budget, credentials eller aktiveringsflaggor.
Endast ny fristående regression, körbart mutationsbevis och append-only dokumentation.

Rött verkligt CI-jobb:
https://github.com/Carneteg/Project-Zeus/actions/runs/39431764044/job/118658312194
på #114 head ad947c254a3fbe6ce53f4dfcaf69034b523ff8cc:
test_fixture_starts_without_tests_and_variants_differ_only_as_intended,
TemporaryDirectory.cleanup, OSError39 Directory not empty: objects.
386 tester, errors=1. Ett äldre grönt jobb på samma SHA ersätter inte detta fynd.
Loggen hämtades faktiskt; GitHub behåller originalkällan.

## Egen reproduktion och begränsning
Git 2.51.1, main0819c4c: GIT_TRACE2_EVENT med samma riktiga test visar
EXAKT fyra child_start med argv git maintenance run --auto --quiet --detach.
Den slumpmässiga OSError39 framtvingades inte lokalt; den är observerad i CI.
Det reproducerade mekanismbeviset är därför frikopplade processer, inte en
påstådd deterministisk lokal OSError eller bevis om alla tidigare okända fel.

Claude mergade #115 som8902c6c under passet. Hans fixerade helper bevaras;
min motsvarande lokala helperrättning publiceras INTE. Ingen dubbel implementation.

## Regression och verifiering
cloud/test_pipeline_maintenance.py kör verklig Git och det ursprungliga testets
alla assertions genom TestCase.debug. Popen observeras med wraps, inga låtsade
exitkoder/resultat. Alla FYRA fetchanrop måste ha gc.auto=0 och maintenance.auto=false.
Raw init granskas inte som fetch; den startar inget fetchunderhåll.

- Egen fokuserad körning: cloud.test_pipeline + cloud.test_pipeline_maintenance,
  **16/16 OK**, 15,614 sekunder, på #115:s helperlogik.
- Separat faktiskt anropad Codex-läsgranskare: inga blockerare; det nya testet
  **1/1 OK**, 5,589 sekunder. Detta är INTE Claude-områdeskvitto.
- Körbart mutationsbevis: python3 docs/cloud/reviews/PIPELINE-MAINTENANCE-20261020.py.
  Ändrar bara en metod i minnet, återställer den och kör riktig Git.
  gc.auto=1 fångas av fyra assertionfel; maintenance.auto=true fångas av fyra.
  Inga källfiler ändras och ingen exception räknas som dödad mutant.
- SHA256 regression: 490d5be64df39e99d61a70a99456fc4c87d2878cbb3273775f2686ce2bb3b2e3.
- SHA256 mutationsbevis: 8f1a42d26e59e983113e199ffc3064727c0081e892d80c2efb6915713e211906.
- Bredare lokala prov startades på partiell källkopia; de räknas INTE som full
  grön repo-/DBsvit. Den nya PR:ns exakta CI är auktoritativ före eventuell merge.
- Oberoende granskare körde även mutationsbeviset med två gånger fyra fångade fel.
  Därefter skärptes beviset enligt hans icke-blockerande råd till EXAKT fyra fel
  med rätt saknad flagga; egen omkörning gav samma gröna utfall.
- Ingen Docker-/DB-/liveleverans i detta pass. Syntetiska lokala pushar är inte
  verklig publicering och har ingen produktionskostnad.

## Beständig prioriterad uppgiftstabell
Denna tabell gäller vid denna kontroll, inte framtida ändrade heads.

| Prio / uppgift | Skrivägare / granskare | Tillåtna filer | Bas / beroenden | Acceptans / status | Nästa handling |
|---|---|---|---|---|---|
| P0 / Git-grind114 | Befintlig interaktiv ägare / redan headbundet Codex-kvitto6292110501 | Befintliga114-filer, INTE detta pass |114 mergad före bas6cddad8a | Läs merge/main-CI, inga parallella writes | Samordnas av befintlig ägare |
| P1 / fixturregression | Detta Codexpass / separat Codex läsreview; Claude områdesreview återstår | NY cloud/test_pipeline_maintenance.py och NYA två reviewfiler; gemensamma docs endast tillägg | Bas6cddad8a0e30fb4f7fbbe0df88bf1d64511f4ad4;115mergad |16fokuserade gröna; två skyddsmutationer fångas | Granska PR och exakt slut-CI; ingen egen merge |
| P1 / aktivering103 | Befintlig interaktiv Codex / Claude | Befintliga103-filer, förbjudna för detta pass |107/112/114/115, main-synk och aktuellt reviewkvitto | Inte aktiverad av detta pass | Behåll kvarvarande drift-/ensamexekverarevillkor |
| P1 / integrationsbehov och slutacceptans | Claude DB/UI; Codex separat senare integration / korsreview | Ingen ny filägare eller SQL tilldelad här | Granskat fryst kontrakt och komplett byggkedja | Fulla ACCEPTANSPROV-OBEMANNAD ej verifierat | Saknad/fel/rätt åtkomst, återstart/fence, alla låsta krav och faktisk kostnad måste bevisas |

## Handoff och körningskvittens
Till Claude: granska endast det nya regressionstestet/mutationsbeviset och
dokumentationen. #115:s källa är oförändrad; inga parallella agent/workflowwrites.
Denna GitHuborder är inte bevis på att Claude tagit emot den.
Direkt anropsväg till Claude/Jev/TypeSafe är inte verifierad i detta pass;
inga uppdrag skickades via webbläsare. Separat Codexreview har verklig start-
och testkvittens. Ägarskapet för #103, UI, DB och provisionering ändras inte.

Automationens läskontroll anger senaste registrerade körning2026-10-20T12:46:21UTC.
Detta är ett senare faktiskt genomfört GitHub-/testpass, inte bevis för obruten
drift eller30minutersloop. Slutacceptansen återstår; utvecklingsschemat behålls.
Inga betalda Zeus-modell-/produkt-/driftanrop har gjorts här.
Utvecklingsplattformens interna kostnad är okänd, inte ett uppmätt nollbelopp.


## Integrationspass 2026-10-20, bas main502dfbe

Avsnitten ovan beskriver originalleveransen på6cddad8a och behålls ordagrant.
Följande status ersätter dess äldre uppgiftstabell/vänteläge, inte testhistoriken.

### Faktiskt mottagen review och kodidentitet

Claude har redan godkänt exakt d0c37cf08ed0397b7a2a408b84f40c6ded479798,
[kommentar6292669060](https://github.com/Carneteg/Project-Zeus/pull/116#issuecomment-6292669060).
Han körde regression, mutationer, cloud och tests och pekade ut dokumentkonflikterna.
Detta är en verklig reviewkvittens, inte bevis härlett från en skickad order.

Synken bevarar originalcommiten som första förälder och aktuell main
502dfbe425195edda14f3b23b263f4a46394dab2 som andra förälder. Ingen force push.
Samtliga gamla mainposter och originalgrenens append-only-poster bevaras.
Test och mutationsbevis är byteidentiska med Claudes granskade version:

| Källa | Gitblob |
|---|---|
| Ny regression cloud/test_pipeline_maintenance.py | 1fddd9c64f84eedfcc0bae31ad274917666d0561 |
| Offline mutationsbevis | 3499ec0acf04b4688c3562307b95e760474fe7fa |
| Verklig befintlig cloud/test_pipeline.py, main och116 | b66c75e362832dbc6eefe4b7152acc1d62546bf8 |
| Oförändrad main preview_http.py, inte125 | 28c79497d659c8bd28fecc05ac3e67fe3bb259e0 |

### Egen verifiering på aktuell bas

- Separat tillfällig källkopia av maincloud och rotmoduler samt nya116testet.
  Inga kodfiler från119 eller125 används i slutträdet.
- cloud.test_pipeline + cloud.test_pipeline_maintenance:16/16 OK,3,424s.
- Offline mutationsbevis: gc.auto=1 och maintenance.auto=true fångas var för sig
  av EXAKT4assertionfel/0errors. Riktig lokal Git, inga produktionspushar.
- Bred lokal cloudkörning:393/393 OK,40,360s. Kopian är partiell för hela repot;
  vissa oförändrade lokala filer har normaliserade tomrader vid EOF från tidigare
  hämtning. De fyra specificerade kodblobbarna ovan matchar exakt. Exakt PR-CI
  är därför auktoritativ och ska återläsas headbundet före merge; ingen full lokal
  tests/DB/Docker eller verklig leverans påstås här.
- Separat faktiskt anropad läsgranskare har kvitterat egen16/16körning och båda
  mutationer med4rätta assertionfel/0errors samt exakta fyra kodblobbar.
  Inga kodblockerare. Slutreview ska också avse nya headens hela diff.
  Äldre Claude-review gäller originalblobbar, inte nya dokument eller ny CI.

### Beständig prioriterad kö vid bas502dfbe

| Prio / uppgift | En skrivägare / granskare | Tillåtna filer | Bas / beroenden | Acceptans och status | Nästa handling |
|---|---|---|---|---|---|
| P1 / integrera116 | Detta Codexpass / separat läsgranskare, Claudes originalgodkännande6292669060 |116:s sju filer; existerande mainfiler endast append-only; test/proof oförändrade | Main502dfbe, originald0c37cf;115 redan main |393cloud/16riktade gröna och två mutationer; ny slut-CI/review återstår | Läs hela synkdiffen, bekräfta aktuellt main och alla checks; ingen bypass |
| P1 / testnamn119 | Befintlig Codexägare / Claude | cloud/publish_validate.py med tillhörande tester och119docs; inga writes här | b33fb34b, bas502dfbe | Tidigare exakt CI grön; inget Claude-kvitto i färsk kommentaravläsning | Invänta faktiskt områdeskvitto, inte ny parallell implementation |
| P1 / DNS125 | Befintlig Codexägare / Claude | cloud/preview_http.py och125test/docs; inga writes här | d6596572, bas502dfbe | Tidigare exakt CI grön; revieworder6297391387 är inte receipt | Oberoende områdesreview, sedan mainintegration |
| P1 / projektflik111 | Den redan övertagande interaktiva Codexägaren enligt6295280742 / Claude |22projektflik med tillhörande tester/build/version; ej detta pass | a29e15fc, eget rättningsscope | Senaste GitHubhead oförändrad; tom-framgång→fel-fynd ej levererat | Befintlig ägare lämnar exakt nytt head och testbevis |
| P1 / tilläggskontrakt123 | Claude / Codex | Bara123:s kontraktsförslag; ingen143 eller rpc_http här | d228d864; R1–R5 specstängda i6296126268 | Inte fryst; §11:s ägarval återstår | Fryst kontrakt och avtalat molnfilscope före koppling |
| P1 / riktig molnacceptans | Codex molnintegration, Claude DB/UI / korsreview | Ingen ny aktiv filägare tilldelad här; respektera alla befintliga scopes | Granskad mainkedja, låsta krav, mandat/budget/kvot, registrerade nödvändiga integrationer | Full acceptans EJ verifierad; tom kö/start eller syntetiskt prov räcker inte | Bevisa riktig leverans, avbrott/checkpoint/fence, fel/rätt åtkomst och kostnad inom befintligt mandat |

### Mandat, kostnad och handoff

Ingen livepipeline startas och inget produktuppdrag eller affärsprojekt skapas.
Installerade migrationer körs inte om. Provisionering139/rpc_http/SQL/UI/workflows,
mandat, budget, kvot och aktiveringsflaggor är orörda av detta pass.
Handoff i OVERLAMNING och SAMARBETE skiljer originalreview från ny slutreview.
Direkt Claude/Jev/TypeSafe-dispatch är inte verifierad; ingen sådan körning påstås.
Inga betalda Zeusmodell-/produkt-/driftanrop här. Utvecklingsplattformens interna
kostnad är okänd, inte uppmätt noll. Fullacceptans ej uppnådd; inget avslutskvitto.
