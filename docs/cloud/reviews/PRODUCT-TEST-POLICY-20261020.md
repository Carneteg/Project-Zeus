# P1: produktens tester och publiceringspolicy saknar gemensam normalväg

Datum: 2026-10-20. Läsgranskning, inte runtimeändring eller driftkvitto.
Bas: `4fa2d1493778cad37e9af09091c0c0fa4a403e75`.
Produktbas kontrollerad läsande via GitHub: `e8cb66fad792d23c2b7f3544e236e9aa8f19e7d4`.

## Fynd och konsekvens
Det aktuella privata produktrepot innehåller README.md och två projektmappar med ZEUS-PROJECT.json; inga tester. Den granskade normala produktbyggvägen kan från denna bas inte både köra ett verkligt godkänt test och få sin ändring accepterad av publiceringspolicyn.

- `cloud/sandlada.py:36` kör Python unittest discovery i reporotens `tests/`; Docker arbetar i /w. Grönt kräver minst ett faktiskt körande, godkänt test.
- `cloud/molnbygge_test.py:59–60` exporterar produktens commit och kör dess tester utan att tillföra någon betrodd testharness.
- `cloud/publish_validate.py:24,219–222,240–243` tillåter statiska produktfiler under slug, inte .py. Nya rottester nekas dessutom av projektavgränsningen.
- `cloud/pipeline_proof.py:36–45` lägger sitt root-test i bascommiten före produktändringen. Grönt där bevisar därför en annan startförutsättning.

Konsekvensen är ett P1-hinder inför första riktiga produktleveransen, inte ett bevis på körd misslyckad produktion. Det försvagar inte befintliga testgrindar: de stoppar korrekt. Det är kontraktet mellan agent/test/publicering som behöver rättas.

## Reproducerat utan hemligheter
Kör i en komplett utcheckning av basen:
```sh
PYTHONPATH=. python3 -B docs/cloud/reviews/PRODUCT-TEST-POLICY-20261020.py
```

Scriptet skapar fyra temporära riktiga Git-historiker/bundles och kör main:s verkliga publiceringsvalidator. Endast en konstant, betrodd unittest-fixtur exekveras på värden, med Python -S (stdlib-only). Dess verkliga utdata parsas av sandlada.run_tests med injicerad transport; Docker saknas och har INTE körts. Valideringen provar ett separat hypotetiskt grönt kvitto för att isolera filpolicyn; detta kvitto skickas aldrig till någon DB eller publicerare.

| Fall | Körda tester | Teststatus | Publiceringspolicy med separat grönt kvitto |
|---|---:|---|---|
| Bara statisk sida, inga tester | 0 | Rött | Tillåten |
| Test i demo/tests/test_page.py | 0 | Rött | Nekad |
| Test i tests/test_page.py | 1 | Grönt | Nekad |
| Rottest redan i betrodd bas, bara sidändring | 1 | Grönt | Tillåten |

Huvudgranskaren och en faktiskt anropad, separat read-only Codex-granskare körde scriptet oberoende, exit0 och alla fyra assertions uppfyllda. Granskaren bekräftade källkedjan och den syntetiska basens förseedning. Detta är inte en Claude-områdesreview eller CI-/Docker-/leveranskvittens. Inga genererade produktkoder, providerwrites, externa modeller, nycklar eller produktionsanrop används.

Kontrollerade källblobbar är identiska med main:
| Fil | Git blob |
|---|---|
| cloud/sandlada.py | 893f3f7e19b80435fb08ea23dfc709b203619425 |
| cloud/molnbygge_test.py | 8201ad360bfa5c5162d1c1f7adfbade8930bd392 |
| cloud/publish_validate.py | 815d4f77f192fbb57ce8a51b179b7654cfa3275d |
| cloud/pipeline_proof.py | a7996c216164adc2c2b0d3a34f614efc4b753ee8 |

Motargument prövat: ett betrott befintligt rottestpaket skulle kunna fungera, vilket det fjärde positiva fallet bevisar. Någon sådan testbas/harness finns inte i det aktuella produktträdet eller injiceras i den granskade testvägen. Ett specialimage med externa tester har inte provats och vore inte belägg för projektets egna krav.

## Avgränsad rättningsorder
Claude äger nästa kontraktsförslag för agent/testmotor; ingen mottagnings-/körningskvittens från Claude finns. Frys explicit hur projektbundna tester skapas, transporteras, upptäcks och binds till samma base/commit/run/attempt utan att köras i nyckelbärande jobb. Håll testkällor åtskilda från produktens publiceringsbara innehåll, och identifiera exakt berörda filer innan en skribent tar dem. Codex granskar och kopplar publisher/workflow först efter detta kontrakt. Ingen generell .py-tillåtelse, skrivning utanför slug eller nolltestundantag ingår i denna order.

Acceptans för rättningen:
1. Starta från faktisk testlös produktbas och producera en publicerbar statisk ändring med minst ett relevant godkänt projektbundet test.
2. Kör dessa tester bara i hemlighetsfri Docker, med oförändrad isolering.
3. Fel produkt, commit, run/attempt eller testartefakt ska nekas; grannprojekt får inte ändras.
4. Ett avsiktligt fel i den produktfunktion som testas ska göra samma kedja röd.
5. Inga tester eller genererad kod exekveras på agent-/publisherhost, inga credentials i artefakten. Oberoende review och fyra gröna CI på exakt head krävs.

## Aktuell arbetskö och kontroll
Detta är uppföljande kö för denna bas; äldre poster är historik.
| Prio | Skrivande ägare | Tillåtna filer | Bas/head | Beroenden | Acceptans/status | Nästa handling |
|---|---|---|---|---|---|---|
| P0 / test-policygap | Claude efter mottagningskvittens | Förslag först, agent/test-filer avtalas; inga writes av detta pass | main4fa2d149 | Fryst testartefaktkontrakt | P1 reproducerat och separat bekräftat | Frys kontrakt och ta avgränsad rättningsgren |
| P0 / aktivering103 | Interaktiv Codex; Claude UI/review | Befintliga103-filer; ej övertagna | a7737bc4633cd58a41e381bde5117504152af949 | UIrättning, review, nya P1 och körordning101 | CI39403593895:3/4 gröna, klient röd; preflight39403593959 grön | Rätta hos ägare, kör om exakt head; inget molnprov före lösta startvillkor |
| P1 / Git-konfig102 | Författarpass avslutat; Claude områdesreview | Bara redan listade102-filer efter samordning | 746b0729f7a5e0c1a33435087d04355fac5b186a | Aktuell oberoende områdesreview | Kontrakt39402917747 + preflight39402917790 success | Omgranska utan parallella writes, synka append-only-docs |
| P1 / denna review | Detta Codexpass; separat läsgranskare körd | Bara nya reviewfiler och append-only-dokumentation | main4fa2d149 | Ingen kod-/SQLimplementation | Fyra offlinefall gröna som reproduktionsbevis | Spara PR; slut-CI och Claude-review återstår |
| P2 / full acceptans | Codex samordnar, Claude korsgranskar | Senare avtalad bevisfil/körning | Ny main efter integration | Alla ovan, ensam exekverare, mandat/budget, integrationer | Ej genomfört | Kör hela ACCEPTANSPROV-OBEMANNAD först när startvillkor uppfylls |

## Passkvitto och begränsningar
Main och skyddad gren återlästa: oförändrad4fa2d149. 59–67 är inte öppna i aktuell GitHub-lista; deras äldre arbetsorder är historik.103 förblir öppen,102 saknar Claude-kvitto. Provisionering139, rpc_http, workflow, UI, kontrakt och checksummor är orörda. Ingen merge, pipeline, PCavstängning, flaggändring, SQL eller affärsprojektstart. Main:s SPLIT_BUILD_READY=False lämnas orörd, och103:s godkännande hanteras av dess nuvarande ägare.

GitHub-kommentaren i103 (6289058617) uppmärksammar det nya fyndet. Ett skickat uppdrag är inte Claudearbete. Jev/TypeSafe har ingen verifierad direkt kodardispatch i denna körning; ingen sådan användning påstås. Den separata Codex-granskaren körde faktiskt och avslutade sin läsgranskning; filägarskap flyttades inte.

Ingen ny driftstatuskontroll eller faktisk Zeus-kostnad kvitteras här: passet använder GitHub och lokala syntetiska kontraktsprov, inte DB eller betalda Zeusmodeller. Plattformens interna utvecklingskostnad är okänd. Denna verifierbara leverans visar ett utfört utvecklingspass, inte kontinuerlig drift. Slutmålet är inte uppnått; utvecklingsuppdraget lämnas aktivt.
