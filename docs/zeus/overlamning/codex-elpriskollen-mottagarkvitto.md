# Elpriskollens mottagarkvitto för sidvisning

K4 i det låsta Elpriskollen-mandatet kräver att produktens ordinarie sidvisning når Zeus besöksmottagare. Verifieraren kontrollerar först de frysta produktkraven på rätt release. Vid ett lyckat klientprov tar den en färsk releaseobservation och armerar 393 inom samma 392-anspråk. En ny Chromium-session använder produktens egen statistikfunktion. Verifierarens transport tillåter ett enda observerat native beacon med exakt syntetisk markör, genom samma Edge-mottagare.

Mottagaren binder anropet till markörens hash, gällande lease, exakt projekt, låst underlag, provets immutable Vercel-adress och den faktiska Origin-headern. Efter en ny releaseobservation måste verifieraren läsa exakt en mottagen rad med rätt ID inom tidsfönstret. 392 läser själv raden innan den tar emot ett godkänt K4-resultat. Äldre rader, ändrad scope, andra aktörers sidvisningar, dubbel mottagning och utgångna anspråk håller K4 öppet. Samtliga fem styrkta prov lämnar fortfarande ärendet öppet för 143/390.

Det avgränsade provspåret sparar ingen IP-adress, user-agent, cookie, hänvisare eller rå markör. Provet ligger utanför 091:s affärsrader och statistik. Markören hålls också utanför Vercels sid-GET och den sparade rapporten. Den gamla Edge-versionen avvisar det separata immutable värdnamnet. Läget mellan publiceringarna kan ge ett uteblivet kvitto. Verifierarens produktprocesser har inget Supabase-token. Edge och verifierarens förälder använder den befintliga tjänsterollen. Kontrollen skiljer en publik browserhändelse från en sparad mottagarrad, med den betrodda tjänsterollen som gemensam tillitsgräns.

Den nya arbetaren kan återuppta ett äldre ärende som redan fastnade på mottagarkvittot. Den ordinarie kögrinden låser upp högst en gång per aktuellt ärendedigest. Föregående rapport och händelsehistorik finns kvar.

Ordinarie `Kontrakt` kör Deno-proven för besöksmottagaren, Python-/Chromiumprovet och det körda 393-provet i slut-3 på 392:s isolerade projektfixtur. SQL-provet använder verkliga 390/392-anspråk, medan observationer och browserpayload är fixturer. Återställningen verifierar exakt 392-källa, arkiverar tekniska mottagarrader och lämnar affärsloggen orörd. Ingen migration, Edge-publicering eller skarp sidvisning ingår i utkastet.

[#1218](https://github.com/Carneteg/Project-Zeus/pull/1218) · [#1222](https://github.com/Carneteg/Project-Zeus/pull/1222)

Ordinarie bas-CI på `61f5f244` visade att två RPC:er band Zeus gemensamma funktionskod direkt till produktnamnet. 393 registrerar nu behörig produktslug i en privat tabell. RPC:erna matchar projektets slug mot den registreringen. Det isolerade provet tar tillfälligt bort registreringen och kräver avslag med en i övrigt giltig release och lease. Samma prov kör 071:s befintliga kontroll av oberoendet mellan Zeus drift och produktkoden. [Tidigare CI-fynd](https://github.com/Carneteg/Project-Zeus/actions/runs/46677719649/job/142750556687)
