# #699: beroendeordning i befintlig installerare

Byggare: Codex 1, intern verifiering. Bas main
`22bf93e315a717aa321c65b88a924a9c5875ef6f`. Uppdrag och skrivscope:
[#143/6759191393](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6759191393).
Detta är en avgränsad rättning under #688, inte ett nytt införandesystem.

## Fel och rättning

På #699-head `1de28ba445de9cef71f145970c6c4d09b6f59fd8` deklarerar
280 sitt beroende med `-- Requires279, whose ...`. Installerarens svenska
beroendeparser gav tom lista. I nätfria fixturer accepterade förberedelsen
därför både en ensam 280 och ordningen 280→279. SQL:s egen beroendevakt
är ett ytterligare skydd, men ersätter inte förberedelsens ordningskontroll.

Parsern läser nu även engelska Requires-deklarationer i filens inledande
radkommentarer, med eller utan mellanrum före numret och med fortsatta listor.
Den läser inte engelska referenser ur SQL-strängar, funktionskroppar eller
lös prosa. Tresiffriga nummer får inte vara prefix till längre identifierare.
Svenska deklarationer och registret fungerar som tidigare. Saknat beroende
stoppar förberedelsen; installerat eller tidigare listat beroende godtas.

## Prov

`python3 -m unittest tests.test_drift_dependency_headers tests.test_zeus_drift_godkand`

- Före rättningen: sex misslyckade assertioner i sju nya testmetoder,
  inklusive båda felaktigt godtagna ordningarna.
- Efter rättningen: 91/91 testmetoder godkända, inklusive samtliga 84
  befintliga installerartester. Ingen SQL eller nättrafik i dessa prov.
- Nya negativa fall bevarar stopp vid saknat ägar-ja och saknat självtest.
  Tillfälliga godkännanden är uttryckligen testattrapper; inget DRIFT_JA ändras.

## Risk, återställning och kvarstående arbete

Rättningen kan stoppa en tidigare accepterad plan när dess deklarerade
beroende saknas. Den får aldrig ge en ny rätt att installera. Installerarens
JA-, hash-, självtest-, transaktions-, budget- och efterkontroller ändras inte.
Ingen workflow-, migrations-, STATUS-, nyckel- eller behörighetsändring ingår.
Återställning före införande är att lämna denna PR omergad; efter kodinförande
gäller versionsbunden revert genom ordinarie PR/CI. Ingen produktions-DDL
utförs av denna kodändring i sig.

Detta löser endast den engelska beroendedeklarationen. Det skapar inte saknade
deklarationer för 279/281 och löser inte självtestvägen för 278/281.
Kanonisk 278 får inte skrivas om för att tillfredsställa parsern. Befintlig
#699-ägare behåller SQL och gemensamma register. Verkligt N/N, strikt
278→279→280→281, originaldefinitioner/ACL och ett isolerat provat
återställningspaket återstår före produktionsprövning. Tidigare begränsad
testgrensåtkomst återanvänds inte. Ingen merge, drift, M6 eller kritisk
bevisflagga godkänns genom detta protokoll. Exakt-head-CI och slutlig
risk-/ägarprövning återstår efter publicering.
