# Läs om Elpriskollen publicerat K1-rättningen

Elpriskollens tidigare webbprov visade att ett sent äldre elområdessvar kunde skriva över dagens priser för det senaste valet. En femraders ändring i `app.js` rättade tre oberoende svarsföljder. K1-läsaren jämför det som serveras med de fem filer som redan provades, både före och efter den ändringen. [Produktpatch och användarprov](https://github.com/Carneteg/Project-Zeus/pull/1253#issuecomment-7321650772)

## Kör från denna gren

```sh
python3 scripts/elpriskollen_k1_releaseprov.py public
python3 scripts/elpriskollen_k1_releaseprov.py release \
  --team-id TEAM --project-id prj_CXVTv4RCVyMjOCkLPvnYz3BI41M7 --repo-id 1474406672 --git-sha KOMMITT
```

`public` läser endast det offentliga aliasets fem statiska resurser två gånger. Resultatet visar de observerade fingeravtrycken och klassar dem som `baseline`, `fixed` eller `different`. Den observationen saknar commit- och deploymentbindning.

`release` använder den registrerade projektidentiteten, förväntad full Git-SHA och befintlig `VERCEL_READ_TOKEN` i miljön. Vercels registrerade produktionsalias och fasta driftsättning kontrolleras kring läsningarna. Aliaset behöver en faktiskt rapporterad `updatedAt`. Samtliga bytes måste överensstämma mellan adresserna och vid upprepad läsning. Nekad läsning, aktiv utrullning eller en ändrad release lämnar underlaget okänt. Token används bara i Vercels metadataanrop.

Lägg till `--replay` för att upprepa de tre ursprungliga K1-scenarierna på exakt de fem hämtade filerna. De måste matcha den provade rättningen före Chromium får läsa dem. Provet kör den låsta `prova.py` från #1253. Det kräver en vanlig användare på en verifieringsvärd med Playwright, Chromium och befintlig rätt att köra `sudo -n unshare`. Webbläsaren körs med processandlåda i en separat nätverksnamnrymd och får ingen token. Använd värdens redan installerade Playwright-webbläsare eller ange dess katalog med `PLAYWRIGHT_BROWSERS_PATH`. Aliaset och filerna kontrolleras igen efter omprovet.

`verified_fixed_bytes` styrker källmatchningen och releaseidentiteten. `replayed_fixed_journey` visar dessutom de tre syntetiska kunduppgifternas utfall på samma avlästa bytes. Båda ger exitkod 0. `journey_unverified` bevarar en styrkt källmatchning och ger exitkod 1 när omprovet saknar ett positivt utfall. En offentlig observation, annan källversion och okänd eller ändrad release ger också exitkod 1. En ny kombination av filer behöver ett eget användarprov. Projektets slutattest, faktisk kundnytta och nya prisobservationer har egna bevis.

## Källfingeravtryck

De fem ursprungsfilerna jämfördes med #1253:s `kallfiler.sha256`. Exakt `omradesbyte.patch` applicerades med `patch --fuzz=0` i en separat kopia. Bara `app.js` ändrades, från `10613e2974b71d12e96c33b15ee94988d911170ba952e0a1b3bec682546ce4f4` till `ebf8203d9bf0e5ff835f259487ac2ac321b3d13f75674595dda215b9795e9421`. Läsaren förankrar både fingeravtrycksfilen och patchen i sina SHA-256-värden. [Låst källunderlag](https://github.com/Carneteg/Project-Zeus/tree/63eec517260d8c63f4550fa0a99c894e1ff780bc/docs/zeus/overlamning/elpriskollen-omradesbyte)

Reservationsspåret bygger på #1253. K1-ändringen ska fortfarande landa i Elpriskollens eget repo innan den registrerade driftsättningen kan visa den i produktion. [Ägaruppdrag och ansvar](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-7322445446)
