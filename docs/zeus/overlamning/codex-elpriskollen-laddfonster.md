# Elpriskollens billigaste sammanhängande laddfönster vid tidsomställning

K2 kräver att kunden ser det billigaste sammanhängande tretimmarsfönstret. Den låsta produktsidan räknade sammanhang genom att öka den lokala timsiffran med ett. Den missade därmed fönster över övergången till sommartid och slog ihop båda hösttimmarna 02 till ett timmedel. [Beslutat K2-prov](https://github.com/Carneteg/Project-Zeus/pull/1218) · [Kunduppgift](https://github.com/Carneteg/Project-Zeus/issues/1249) · [Tidigare kundprov](https://github.com/Carneteg/Project-Zeus/pull/1250)

Patchen använder prisradens tidsstämpel med offset för timmedlen och tre verkligt sammanhängande timmar. Det går fortfarande inte att hoppa över en saknad timme. De två hösttimmarna visar varsin offset och eget pris. Aktuell timme och de tre billigaste enskilda timmarna markeras på respektive rad. När en fönstergräns är tvetydig får den också en offset. Visningen behåller 24:00 vid dagens slut och låter användaren läsa upprepade timmar på 360 och 1 280 px.

## Aktuell kandidat för K2

Den fristående granskningen visade att tidsomställningspatchen lämnar fel vid ofullständiga timmar och prisintervall över tim- och dygnsgränser. Produktens kandidat består av tidsomställningspatchen följd av [prisintervall.patch](elpriskollen-laddfonster/prisintervall.patch), som ska appliceras på de fem filer som matchar `efter.sha256`. Den färdiga kopian ska matcha [efter-prisintervall.sha256](elpriskollen-laddfonster/efter-prisintervall.sha256). Båda filerna har samma SHA-256 som i den granskade överlämningen. Claude ansvarar för produktens egen PR, CI och release. [Körbevis för prisintervall](https://github.com/Carneteg/Project-Zeus/pull/1266#issuecomment-7343754195) · [Fristående granskning](https://github.com/Carneteg/Project-Zeus/pull/1266#issuecomment-7343773874)

## Version och omprov

Produktens original tillhör det registrerade produktrepot zeus-projekt/elpriskollen. Underlaget är de fem statiska produktfilerna som tidigare hämtades för K1, efter de två frysta patcharna i #1253 och #1261. Basen här är exakt d053b6924270ece5e5e2f9e9a63273e4d8f50a1e i Zeus. fore.sha256 låser produktkopian i det läget och efter.sha256 låser den ytterligare patchens resultat. Det aktuella GitHub-kontot får 404 från produktrepot och patchen lämnas därför i Zeus överlämningsrepo. Produktrepots npm-prov, faktiska produktcommit och identitetsverifierad release hör till nästa ordinarie leveranssteg. [Områdespatchen](https://github.com/Carneteg/Project-Zeus/pull/1253) · [Prisdygnspatchen](https://github.com/Carneteg/Project-Zeus/pull/1261)

Kör från Zeus-repots rot. PRODUKT ska peka på den låsta produktkopian efter #1253 och #1261. Använd Chromium med processandlåda och ett nät med enbart loopback. Provets priser och webbtrafik är syntetiska. [Tidigare isolerade körmiljö](https://github.com/Carneteg/Project-Zeus/blob/63eec517260d8c63f4550fa0a99c894e1ff780bc/.github/workflows/elpriskollen-omradesbyte.yml#L45-L56)

~~~sh
prov="$PWD/docs/zeus/overlamning/elpriskollen-laddfonster"
(cd "$PRODUKT" && sha256sum --check "$prov/fore.sha256")
efter=$(mktemp -d)
cp -a "$PRODUKT/." "$efter/"
(cd "$efter" && git apply --check "$prov/laddfonster.patch" && git apply "$prov/laddfonster.patch")
(cd "$efter" && sha256sum --check "$prov/efter.sha256")
python3 "$prov/prova.py" "$PRODUKT" --manifest "$prov/fore.sha256"  # Väntad exit 1 före rättningen.
python3 "$prov/prova.py" "$efter" --manifest "$prov/efter.sha256"   # Väntad exit 0 efter rättningen.
~~~

## Samma kunduppgift före och efter

Kunden väljer billigaste sammanhängande laddfönstret för samma elområde, SE3. På mobil och dator blev resultatet 4 av 12 före och 12 av 12 efter i Chromium. Tidsomställningsfallen avser frysta svenska dygn 28 mars och 31 oktober 2027.

| Fall | Före | Efter |
| --- | --- | --- |
| Vårens 23 timmar | 03:00–06:00 för 63 öre | 00:00–04:00 för 6 öre under tre verkliga timmar |
| Höstens första och andra 02 | 24 rader, samma aktuella rad samt 00:00–03:00 för 33,5 öre | 25 rader, olika pris och aktuell rad för varje 02, samt 01:00–03:00 för 6 öre |
| Höstens tvetydiga sluttid | 00:00–03:00 för 19,5 öre | 00:00–02:00 (UTC+01:00) för 6 öre |
| Verkligt saknad timme | 03:00–06:00 för 15 öre | 03:00–06:00 för 15 öre |
| Normal dag till dygnsslut | 21:00–24:00 för 6 öre | 21:00–24:00 för 6 öre |

På samma produktbytes passerade även alla 20 tidigare prisdygnsfall från #1261 och alla tre områdesbytesfall från #1253. Dessa resultat avser mellansteget med tidsomställningspatchen. Prisintervallpatchen lägger till grinden för komplett täckning innan priserna kan ge billigmarkering och laddfönster.
