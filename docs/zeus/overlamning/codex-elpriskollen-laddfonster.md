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

## Dagens laddfönster i en öppen flik

Vid svenskt midnattsskifte fortsatte den sammansatta kandidaten efter `prisintervall.patch` att visa föregående prisdygn. I SE2 låg gårdagens laddfönster 05.00–08.00 kvar under I dag. Kunden som läste timpriset kl. 18 fick 19 öre/kWh. Efter `oppet-prisdygn.patch` visade samma öppna flik det nya dygnets billigaste fönster 09.00–12.00, 44 öre/kWh kl. 18 och den aktuella raden 00.00. Ordinarie timbyte och höstens andra 02.00 uppdaterade markeringen utan ytterligare prisanrop. Vid nytt svenskt dygn hämtades det nya dygnets och morgondagens priser för valt område. [Prisuppgift och laddfönster](https://github.com/Carneteg/Project-Zeus/pull/1250) · [Svenskt prisdygn och aktuell timme](https://github.com/Carneteg/Project-Zeus/pull/1261)

Rättningen gäller endast `app.js` efter #1266:s befintliga femfilsmanifest `efter-prisintervall.sha256` med SHA-256 `b43959fce6c9418e42529eef01a2cc5a3c28f5016c62db36fab26cb662715bf1`. Patchens SHA-256 är `a33f4ae96b79f0e82fcc4ebcf494ff2000c71104b6340856fcef48a8939f9f93`. Det nya femfilsmanifestet har SHA-256 `e8a03d033f407c2086cecea5ee47d5b3e5d73b818fd331c9eaa14ea6fb343e7e`. [Föregående produkthandoff](https://github.com/Carneteg/Project-Zeus/pull/1266#issuecomment-7343754195)

Kör med samma nätisolering och Chromium som ovan. `K2` ska peka på produktkopian efter prisintervallpatchen. Kör föreprovet separat. Det ger exitkod 1 när de tre observerade felen återkommer.

~~~sh
prov="$PWD/docs/zeus/overlamning/elpriskollen-laddfonster"
(cd "$K2" && sha256sum --check "$prov/efter-prisintervall.sha256")
python3 "$prov/prova_oppet_dygn.py" "$K2" --manifest "$prov/efter-prisintervall.sha256"
~~~

~~~sh
kandidat=$(mktemp -d)
for fil in index.html app.js elpris.js stil.css zeus-besok.js; do
  cp "$K2/$fil" "$kandidat/$fil"
done
(cd "$kandidat" && patch --batch --fuzz=0 -p1 < "$prov/oppet-prisdygn.patch")
(cd "$kandidat" && sha256sum --check "$prov/efter-oppet-prisdygn.sha256")
python3 "$prov/prova_oppet_dygn.py" "$kandidat" --manifest "$prov/efter-oppet-prisdygn.sha256"
python3 "$prov/prova.py" "$kandidat" --manifest "$prov/efter-oppet-prisdygn.sha256"
~~~

Två separata starter av Chromium 154 gav 0/3 före och 3/3 efter med fasta prisdata. På den nya kandidaten passerade även tre tidigare områdesbyten, 20 prisdygnsfall, tolv K2-avläsningar över klockskiften och 32 avläsningar av prisintervall. Båda körningarna av de sju ordinarie paneluppgifterna fick sju förväntade utfall. Produktens egen PR, CI och skarpa release återstår hos produktteamet. För denna kandidat behöver releasesteget i #1283 kunna kontrollera det nya manifestet och samma produktcommit på alias och fast driftsättning. [Releaseverifieraren](https://github.com/Carneteg/Project-Zeus/pull/1283)
