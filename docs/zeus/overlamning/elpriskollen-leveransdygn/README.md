# Elpriskollens timpriser per svenskt leveransdygn

Den 3 december 2026 kl. 16 i en syntetisk SE2-fixtur svarade adressen för den 4 december med HTTP 200 och 24 timposter daterade den 3 december. På #1298:s fem filer visades 19 öre kl. 18 under både ”I dag” och ”I morgon”. Vid korrekt tidsstämplade svar visades 19 respektive 44 öre. En mobil på 360 px och en dator på 1280 px gav samma resultat i två nätlösa starter av Chromium 154.0.8037.57. [Produktkraven](https://github.com/Carneteg/Project-Zeus/issues/1249) · [Reservation](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7389291463)

Patchen jämför varje beräknad timmes leveransdatum i Stockholm med prisadressen för dygnets rubrik. Kontrollen sker efter att korsande intervall har behandlats. Om morgondagens svar enbart innehåller dagens timmar får användaren ett tekniskt felbesked, och dagens giltiga priser finns kvar. En bekräftad 404 för morgondagen visar det tidigare publiceringsbeskedet. [Produktpatch](leveransdygn.patch) · [Rättade fem filer, SHA-256 per fil](efter.sha256)

## Upprepa produktprovet

Utgå från en separat kopia av produktens fem filer efter #1298. Kör från kopians katalog. `ZEUS` är en absolut sökväg till denna Zeus-revision. Kör Python-kommandona i ett nätverksutrymme med enbart loopback, Playwright och Chromium.

```sh
k3="$ZEUS/docs/zeus/overlamning/elpriskollen-dygnsfel"
dygn="$ZEUS/docs/zeus/overlamning/elpriskollen-leveransdygn"
sha256sum -c "$k3/efter.sha256"
python "$k3/prova.py" .
patch --batch --fuzz=0 -p1 < "$dygn/leveransdygn.patch"
sha256sum -c "$dygn/efter.sha256"
python "$k3/prova.py" .
```

Med denna revisions verifierare ska första körningen rapportera `fail` för `tomorrow_wrong_day` och avslutas med status 1. Andra körningen ska rapportera `pass`. Verifieraren skickar dagens SE3-kvartar som svar på morgondagens URL. Den läser dagens 24 priser och felbeskedet samt kontrollerar båda dygnens 48 priser efter nytt val av SE4. Den provar också 503, nätavbrott, trasig JSON och bekräftad 404. Det ordinarie K1-releaseprovet känner igen den nya femfilskombinationen som `fixed_with_delivery_day`. [K3](../../../../cloud/elpriskollen_browser.py) · [K1-releaseprov](../../../../scripts/elpriskollen_k1_releaseprov.py)

Källmanifestet i #1298 har SHA-256 `a7d63082bd5b0d7e81e9d73b8a1762641f988a158016136c1310a59595b6c47e`. Eftermanifestet har SHA-256 `fb6ae0f75020f8d237a9f4b72a906425a829c8f27077f99d041460c7b543b56a`. Patchens SHA-256 är `c17dcab1af7c605c80d5e363ece3c2eaaba715fc8f59075122c37364460e374b`. De lokala proven använde syntetiska priser och kostade 0 kr i externa anrop. Claude äger produktens PR, CI och publicering. Kundutfall och produktrelease är okända. [Överlämning till produktägaren](https://github.com/Carneteg/Project-Zeus/issues/1249#issuecomment-7389294995)
