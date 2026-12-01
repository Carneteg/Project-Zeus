# F0 · Två daterade versioner av ett källdokument

Det första läsprovet i [den Firecrawl-inspirerade färdplanen](https://github.com/Carneteg/Project-Zeus/blob/9a7df021206179b142a39e6697042347e21e6ffd/docs/plan/EXTERNA-FORMAGOR-1241.md) jämför dokumentationen om varaktig körning i den befintliga XState-referensen. Rapporten ger en läsare båda commitdatumen, kanoniska källänkar, innehållsfingeravtryck och det faktiska radändringsunderlaget.

```sh
python -m scripts.zeus_kalljamforelse > kalljamforelse.html
```

Använd en befintlig GitHub-läsnyckel i miljövariabeln `GITHUB_TOKEN`. Öppna den lokala HTML-filen i webbläsaren. Kommandot läser den fastställda filen via befintlig PinnedReader. Fel repo, ersatt fil, nekad åtkomst eller saknat datum ger felutfall. HTML visar källans rader som text.

- Tidigare källa, 7 november 2026 kl. 15.19.36 UTC. [XState-dokumentation](https://github.com/statelyai/xstate/blob/975ba721932b5bc84f77c50a467ae6093e1392cf/docs/durable-execution.md)
- Senare källa, 1 december 2026 kl. 15.05.49 UTC. [XState-dokumentation](https://github.com/statelyai/xstate/blob/71b6b6dcccba785b2ca68e992bd30fe231b560fa/docs/durable-execution.md)
- Verkligt delta med 99 tillagda och 55 borttagna rader. Tillkommet avsnitt om inspektion av en pågående körning är synligt i jämförelsen.

Codex hämtade båda exakta Git-objekten och jämförde tids- och blobuppgifter med GitHub. Under användarprovet fick befintliga PinnedReader ett lokalt läsgränssnitt byggt av de verkliga Git-träden och filblobbarna. Chromium visade den byggda rapporten vid 360 och 1280 px, inklusive rätt datum, två commitbundna länkar och de faktiska ändringarna. Codex-miljön blockerade direkt HTTPS till GitHubs API. Det egna API-anropet kördes därför mot provsvar, med faktisk källinhämtning separat.

`python -m unittest -v tests.test_zeus_kalljamforelse` omfattar fem prov inklusive fel repo, ändrad fil, nekad åtkomst och innehåll som försöker skapa HTML. Inga nya inköp eller modellprov ingick. Detta är ett direktbyggt Codex-prov för #1241.
