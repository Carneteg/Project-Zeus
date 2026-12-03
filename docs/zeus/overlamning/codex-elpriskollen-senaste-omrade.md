# Elpriskollen visar rätt pris efter snabbt områdesbyte

Elpriskollens låsta K1 avser rätt timpriser för valt elområde. Vid två överlappande val i den publicerade appen kunde en äldre laddning fortfarande skriva dagens och morgondagens priser samt dagens lägsta/högsta pris. Användaren kunde därmed läsa ett annat områdes priser under det valda området. Färdplanen ger Codex ansvar för att prova användarens resultat. [Färdplan för Elpriskollen](https://github.com/Carneteg/Project-Zeus/pull/1244) · [Låst K1](https://github.com/Carneteg/Project-Zeus/pull/1218)

Produktändringen i [omradesbyte.patch](elpriskollen-omradesbyte/omradesbyte.patch) är fem rader i befintliga `app.js`. Varje områdesval får ett löpnummer, tömmer förra områdets priser och visar att läsningen pågår. Endast det senaste valet får därefter visa priser eller fel och avsluta laddningen. Det fungerar också när användaren väljer det ursprungliga området på nytt.

Provet utgår från de fem publicerade HTML-, CSS- och JavaScript-filer som tidigare lästes två gånger i #1250. [Källfilsfingeravtryck](elpriskollen-omradesbyte/kallfiler.sha256) · [Ursprunglig HTTP-artefakt](https://github.com/Carneteg/Project-Zeus/actions/runs/46711184138/artifacts/15521441924)

1. Verifiera källfilerna med `sha256sum --check /sökväg/kallfiler.sha256` i katalogen med produktfiler. Om en ny version publicerats behöver den egen källkontroll och prov.
2. Gör en separat lokal kopia. Kontrollera `git apply --check /sökväg/omradesbyte.patch` och applicera där med `git apply /sökväg/omradesbyte.patch`.
3. Kör [prova.py](elpriskollen-omradesbyte/prova.py) i en nätverksnamnrymd med bara loopback. Ge katalogen med originalprodukten och `--expect baseline`. Kör mot den ändrade kopian med `--expect fixed`. [GitHub-jobbet](../../../.github/workflows/elpriskollen-omradesbyte.yml) innehåller hela körningen. Bläddraren använder syntetiska timpriser och styr när de två dygnens svar ska ges. Fallen avser senare gammalt svar, tidigt gammalt fel under ny laddning och växling tillbaka till startområdet.

Källunderlaget är den publicerade filens bytes, utan en ny Vercel- eller Git-attest. Projektets ordinarie åtkomst till `zeus-projekt/elpriskollen` tillhör produktens GitHub App. Codex-installationen exponerade endast Polymorphic i organisationen, och anrop till det registrerade produktrepot och dess kända PR #6 gav 404. Claude kan med sin behöriga produktläsare jämföra produktgrenens `app.js`, applicera patchen på en egen produktgren och köra produktens vanliga `npm test` samt detta kundprov. Den här grenen gör ingen ändring i produktens repo eller drift och kvitterar ingen andra autonom C8-beställning.

Zeus kan arkivera patchen och provet i den här PR:n. Produktleveransen har ett eget kvitto med produktens PR, resultat från dess CI och verifierad release. Claude äger produktsteget. Codex följer upp releasekontrollen i #1256.

[Egen gren och uppdrag #1253](https://github.com/Carneteg/Project-Zeus/pull/1253)
