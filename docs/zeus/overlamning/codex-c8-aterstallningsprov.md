# C8:s jämförelse av publicerad kod efter återställning

[Byggplanens C8](https://github.com/Carneteg/Project-Zeus/blob/main/docs/zeus/BYGGPLAN.json) behöver två leveranser och en återställning. Befintliga 210 skapar en ny commit med målcommitens träd ovanpå main. Därför kan den återställda produktionen få en annan SHA än återställningsmålet.

Efter varje observerad version sparar operatören tre filer från [Elpriskollens produktprov](https://github.com/Carneteg/Project-Zeus/pull/1218) i en egen katalog. `before.json` och `after.json` kommer från den betrodda Vercel-läsningen före respektive efter provet. `probe.json` kommer från provet på den fasta deploymentadressen. Använd resultaten från samma körning och den beslutade fullständiga mål-SHA:n från återställningsbegäran.

```sh
python3 scripts/elpriskollen_aterstallningsprov.py \
  --checkout /sokvag/till/elpriskollen --mal-sha "$MAL_SHA" \
  --baslinje bevis/baslinje --andring-1 bevis/forsta \
  --andring-2 bevis/andra --aterstalld bevis/aterstalld
```

Jämförelsen läser Git-objekten lokalt. För två ändringar krävs tre olika publicerade träd i följd i Git-historiken. Målträdet ska ha observerats i baslinjen eller den första ändringen. Den återställda versionen kan vara den tidigare revisionen igen eller en ny commit efter den andra ändringen med exakt målträd. En verifierad PR-head från före squash kan ange målträdet. Om den återställda releasens commit skiljer sig från den tidigare observerade revisionen måste den fortfarande ligga efter ändring två i Git-historiken. Alla fyra observationer gäller Elpriskollens produktionsalias och samma Vercel-team. Varje prov måste ha slutförts innan nästa börjar.

Exitkod 0 och `source_comparison=pass` avser jämförelsen av observerade källträd. Varje fas redovisar sitt eget produktutfall och de fem kriterierna från 1218. Använd den betrodda verifieringskedjans körningsartefakter. En manuellt skapad JSON-fil ger inget oberoende produktionsbevis. En full C8-leverans kräver också godkända order- och produktkvitton, återställningsbeslut och den faktiska uppföljningen av ingrepp och väntetid.

Regressionsprovet kör `python3 -m unittest cloud.test_elpriskollen_aterstallningsprov` med riktiga lokala Git-committar och syntetiska deploymentobservationer. Det utför ingen publicering eller återställning i drift.
