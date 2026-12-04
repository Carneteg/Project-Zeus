# G0 från planbeslut till första inlämning

Det nätlösa PostgreSQL 16-provet fortsätter med en kopia av samma projekt, mandat, baslinje, läskvitto, plan-SHA och väntande planfråga från #1232. Ett syntetiskt ägarsvar genom den autentiserade ordinarie RPC:n ska ge exakt en order för `docs/specifikation.md`. Den fryser planens första steg, sökväg och klart-när-villkor. Fel användare och fel planversion ska nekas före beslutet. En ny session får inte skapa ytterligare en order.

Arbetaren ska starta via den ordinarie infrastrukturen och molnkön, läsa ordern i databasen och faktiskt skriva, committa och överföra filen till lokalt Git. Den simulerade GitHub-mottagaren ger ett PR-nummer. PostgreSQL ska spara det tillsammans med rätt head och status `granskas`. Identisk återinlämning ska bevara ordern och avvikande head ska nekas. Första begäran om extern CI avslutar provet.

Ägare, leverantörssvar, Vercel och GitHubs PR-API är fixturer. Databasens beslut, kö, claim, inlämning och Git-objekt är verkliga i provmiljön. Rapporten omfattar endast denna första beställda fil. Produktverkan på en publik vattenståndssida, godkänd PR-granskning, merge, distribution och leveranskvitto kräver egna belägg.

Kör från ett rent träd på Linux med Docker och PostgreSQL-avbildningen tillgängliga:

```sh
sudo unshare --net -- setpriv --reuid "$(id -u)" --regid "$(id -g)" --init-groups -- bash scripts/g0_repokvitto.sh
```

Om migrationsfilen för 383 ännu finns på den separata X6-grenen används samma kommando med sökvägen till en checkout av `3264da733183115a9fbdf0610e98e5c055ba5d60` som sista argument. CI begränsar den temporära hämtningen till de två namngivna provgrenarna. Databasen startas med Docker-nätverk `none`. Python-processen kontrollerar att endast loopback finns före orderprovet.
