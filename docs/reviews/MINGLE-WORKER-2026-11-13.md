# Mingle: underlagets commits-svar och fasta felklasser

Codex bygge den 13 november 2026. Bas: main
`6e28ce631200b495ccc19281070de6fa8a91240b`. Beställning och skrivområde
finns i #143, kommentarer 6849963477 och 6853810243.

## Fel och rättning

Ett syntetiskt men giltigt svar med 15 commits och drygt 100 kB data
reproducerar felet genom den riktiga HTTP-inramningen: före rättningen blir
underlagskvittot `blockerad` med `transport`, trots ett fullständigt HTTP 200-svar.
Efter rättningen blir kvittot `klar` och alla 15 commitrader sparas.
Detta bekräftar kodfelet. Det bevisar inte storleken på Mingles historiska
GitHub-svar, som inte har hämtats med någon produktionsnyckel här.

Båda listläsningarna av commits får en uttrycklig gräns på 1 000 000 byte.
Övriga GitHub-anrop är inventerade: filträd har redan 4 MB, innehåll 1,5 MB
och blobbar en storleksbunden gräns. Enskilda metadata-, referens- och
skrivanropssvar behåller sin befintliga standardgräns. Enskilda git-commit-
objekt kan fortfarande nå denna gräns vid mycket stora commitmeddelanden;
de får då den nya tydliga felorsaken. Ingen generell obegränsad läsning införs.

Transporten skiljer på för stor kropp och timeout med undantag som fortfarande
är `PublicationPending` och behåller dess fasta meddelande. DNS-/adressregler,
TLS, metodspärrar, tidsgränser, redirects och automatisk återkörning ändras inte.
API-adaptern skiljer JSON-fel från nätfel. HTTP-fel med ogiltig JSON behåller
HTTP-statusklassningen. Inget leverantörsmeddelande skickas vidare.

Databasens befintliga kodlista ändras inte: `for_stort_svar` och `json` blir
`configuration`, timeout blir `transport`. Den fasta detaljklassen finns i
`orsak`, som befintlig RPC sparar i kö/händelse, och i ett lokalt kvitto som
workflödet skriver som `felklass`. HTTP-statusfel får `http_status` i loggen
och befintlig säker statusorsak i kön. Endast fyra fasta klassnamn loggas.
Ingen ny ägarfråga skapas för dessa tekniska fel.

## Prov och gränser

- Nytt HTTP-regressionsprov: rött före, grönt efter. Riktig stdlib-framing,
  ersatt DNS/TLS, syntetiskt GET-svar; inget nät eller modell.
- Åtta ytterligare prov: överstor Content-Length, överstor kropp utan längd,
  timeout, ogiltig JSON, HTTP-fel med/utan JSON, injicerad transport som
  försöker överskrida bytegränsen och fast workflowlogg.
- Fasta feltexter verifieras genom kö-RPC och kvitto. Syntetisk fjärrtext
  `SECRET_REMOTE_TEXT` får inte läcka; inga tekniska fel får `atgard`.
- Hela molnsviten: **953 tester gröna**. Efter den sista loggbegränsningen:
  **106 riktade tester gröna**. `cloud_runtime.py --preflight` grönt,
  `executor_started=false`. Diffkontroll grön.
- Inga produktionsskrivningar, externa modellkörningar, nya konton eller
  betalda provkopior. Chatt- och ordinarie CI-kostnad okänd.

## Leverans återstår

Pushad gren är underlag, inte driftsatt rättning. En PR-plats frigjordes när #787 mergades som a1b5b8c.
Den versionen av main är integrerad; faktisk Claude-slutgranskning och gröna
obligatoriska CI-jobb på exakt sluthead före merge. Nästa ordinarie retry efter
merge måste bekräfta Mingles verkliga läsning; ingen manuell kö-/driftändring
har gjorts. SQL306 i #791 är ett separat Claude-bygge.
