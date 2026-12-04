# Elpriskollen använder svenska prisdygn

Elpriskollen frågade efter I dag och I morgon med datorns lokala kalender. Vid svensk midnatt kunde besökare i en annan tidszon därför se fel dags priser. Under sommartiden kunde raden för aktuell timme bli fel även när datumen stämde. Pris-API:t publicerar svenska prisdygn för SE1–SE4. [Pris-API](https://www.elprisetjustnu.se/elpris-api)

Vid sidstart och områdesbyte hämtar `app.js` båda dagarna utifrån samma ögonblick och markerar timmen i `Europe/Stockholm`. I `elpris.js` räknas morgondagens datum fram som nästa svenska kalenderdag över månadsskiften, årsskiften och sommartidsövergångar.

Det registrerade produktrepot är `zeus-projekt/elpriskollen`. Underlaget här bygger på de fem tidigare hämtade produktfilerna med den redan provade områdesrättningen i #1253 applicerad. `fore.sha256` låser den kopian. Patchen gäller `app.js` och `elpris.js`. `efter.sha256` låser resultatet. [Fryst områdesrättning](https://github.com/Carneteg/Project-Zeus/pull/1253#issuecomment-7321650772)

## Kör om i lokal Chromium

Kör från Zeus-repots rot. `PRODUKT` är den låsta lokala kopian efter #1253. Använd Playwright, Chromium med processandlåda och en nätisolering som endast har loopback, på samma sätt som [#1253:s provjobb](https://github.com/Carneteg/Project-Zeus/blob/63eec517260d8c63f4550fa0a99c894e1ff780bc/.github/workflows/elpriskollen-omradesbyte.yml#L45-L56).

```sh
prov="$PWD/docs/zeus/overlamning/elpriskollen-prisdygn"
(cd "$PRODUKT" && sha256sum --check "$prov/fore.sha256")
efter=$(mktemp -d)
cp -a "$PRODUKT/." "$efter/"
(cd "$efter" && patch --batch --fuzz=0 -p1 < "$prov/prisdygn.patch")
(cd "$efter" && sha256sum --check "$prov/efter.sha256")
python3 "$prov/prova.py" "$PRODUKT"  # Väntad exit 1 före kalenderfixen.
python3 "$prov/prova.py" "$efter"    # Väntad exit 0 efter kalenderfixen.
```

Provet läser uppstarten i SE3, byter till SE1, SE2 och SE4 och kontrollerar de två begärda kalenderdatumen, de synliga priserna, dagens prisruta och aktuell timme. Före patchen passerade bara det svenska normalfallet i de fyra områdena, 4 av 20. Med patchen passerade 20 av 20, och #1253:s tre tidigare snabbväxlingsfall passerade också. Pris- och webbanrop under Chromium-körningen är lokala testdata. #1253 och #1256 behåller sina frysta revisioner. Kalenderpatchen är applicerad i den kastbara produktkopian för provning. Skarp produktrevision, produktens egen CI och verifierad driftsättning är nästa ordinarie leveranssteg.
