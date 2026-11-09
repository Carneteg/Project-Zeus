# Modellanslutningar och återprov — 273

Ägare: Codex. Beställare: Tobias, direkt uppdrag i ChatGPT 2026-11-08. Bas: main f8b9db0b36134160346f2ac1745b46ac679c688e. Samordning: #143. Migration 273 reserverad; 268–272 tillhör andra uppdrag.

## Leverans

Befintlig Växel får beständiga anslutningskort och kontrollerat reservövertagande. När en leverantör säkert avvisat ett anrop kan databasen byta modell för samma uppdrag och roll. Källfynd, uppdragsläge, kodversion och tidigare kostnadsbokföring behålls. Ny granskare måste ha annan leverantörsfamilj än byggaren, rätt klass, godkänd utvärdering, faktiskt lyckat rollanrop, aktuell pris- och workspacebehörighet. Okänd verkställighet eller debitering blockerar nytt anrop till avstämning.

Kort visar separat leverantörsbesked, ägaruppgifter och antaganden. Svensk lokal tid omvandlas explicit med Europe/Stockholm; tvetydiga och obefintliga sommartidsklockslag avvisas. Påfyllning betyder endast redo för kontrollprov. Tillgänglig kräver databasbundet, kostnadsavstämt kontrollprov med exakt förmågesvar; återhämtning ändrar inte redan övertaget arbete.

Molnåterprov använder befintlig agent_tasks/molnkörningskö med befintlig runnerreservation och slutbokföring. Ny capability skyddar mot gamla workers. Ett särskilt workflow eller ny leverantör införs inte. Kontrollschemat behåller försöksräknare och unika aktiva prov; samma ägarbegäran återanvänds vid osäkra svar.

## Verifiering och drift

Lokala HTTP-återhämtningsprov: 26/26. Tidigare växelbokföring: 105/105. Klientmodul: 31/31. Kontraktsprov: 115/115, inklusive schemaproven. Molnrunner: 20/20. Första DB-körningen på 909d14b gav 11/12: ett tvetydigt SQL-alias. Felet är rättat och DB-felen ger nu exakt SQL-kontext. Browserproven på 910c422 passerade. DB-provet där visade att testfixturen saknade befintliga styrkontraktsstämplar; fixturen är rättad utan att försvaga spärren. Nya scenarier och slutlig DB-körning måste fortfarande verifieras på senaste head. Inga betalande modellprov eller produktionsändringar har genomförts. Faktiska kostnader för modellen som bygger i chatten är okända; inga nya API-kostnader från syntetiska lokala prov.

All implementering har gjorts av OpenAI Codex (huvudagent och tre avgränsade underagenter för SQL, UI och molnrunner). Detta är inte en oberoende leverantörsgranskning.

## Driftsättningsgrindar

C-listad ändring: oberoende granskning på exakt head, grön CI, isolerad Supabase-gren, rollback-prov och ägarens godkännande före produktionsmigration. Därefter Edge, workerregistrering och UI samt verifierat molnprov när Cockpit är stängd. Befintlig global budget ändras inte. installation av 273 får inte bokföras som lyckad återhämtning.

Kortets åtkomstväg är Växel/API. Externa chattabonnemang och GitHub Code Assist är separata åtkomstvägar och blir inte verifierat tillgängliga av ett API-prov. Denna leverans får inte användas som bevis att ett sådant abonnemang återställts. Adapter för deras faktiska fel och kontrollprov krävs innan de kan få samma automatiska hantering.

## Samordning

Modulen 60c och dess CSS är separata från #674:s pågående Cockpitändring. Genererade HTML-filer och layout måste byggas om efter eventuell basuppdatering; ingen annan PRs nya migrationsnummer eller källmodul ingår.

Kompletterande säkerhet: nyckelbevis binds även till nyckelns ändringstid, en ny incident efter återhämtning får egen försöksserie, schemat upptäcker utgångna prov utan att beställa en ny betald körning, och historiska reservkvitton visas inte som pågående arbete.

Qodo granskade 910c422 (kommentar 6726076191). Fem fynd är åtgärdade för omgranskning: osäker kostnad stoppar samma logiska operation medan andra identifierade uppdrag kan använda reserv; rollbevis kan återanvändas över behöriga arbetsytor; definitiva fel i ägaruppgifter frigör formuläret; avstängd funktion och borttagna vägar kan inte starta eller fortsätta ett prov. Ett fel utan kostnadsuppgift är fortfarande osäkert och får aldrig bokföras som noll. Qodos faktiska underliggande modell/leverantör har inte bekräftats; någon oberoende slut-ACK finns inte.


## Fortsättning 2026-11-09

Sammanfogad med main `3efbfd2d0a38e5c85bde8609213371917fe34c9d`, inklusive #674. Både migration 272 och 273 behålls i statusfilen och åtkomstkontrakten sammanfogas. Genererade sidor byggda från förenade källor.

Ett definitivt `missing_connection`-avslag från ägar-RPC:n frigör nu formuläret och förklarar att åtkomst saknas. Tidigare låstes kortet som om begärans utfall var okänt. Nytt regressionsprov misslyckades före rättningen och passerar efteråt; paus går därefter att begära med nytt begäran-ID. Osäkra transportutfall behåller sin tidigare spärr.

Lokalt efter sammanfogning: 131/131 HTTP-/bokföringsprov, 32/32 anslutningsklientprov och befintliga Cockpit-/sanningsprov passerar. Python körde 141 fall: 131 passerade, fyra schemavalideringar och sex browserfall hoppades över eftersom jsonschema/Playwright saknas här; de måste verifieras i CI på nya head. Inget lokalt överhoppat prov räknas som grönt.

Supabase-grenen `codex-recovery-273-validation` (`xzsdvsithlicemrptfzh`) finns nu, skapad 2026-11-08 22:50 UTC efter föregående kvitto. Läsning visar migrationshistorik till 217, inga hemligheter eller uppdrag, samtliga cronjobb inaktiva. Försök att fortsätta med oförändrad 218 avvisades atomiskt: befintlig vy har `elpris_ok` där 218 vill införa `exekverare_lage` (42P16). Det är en äldre återspelningskonflikt i testgrenens bas, inte ett godkänt 273-prov. Inga säkerhetsgrindar ändrades för att passera den. 273-/rollback-prov i Supabase återstår; ingen produktion har ändrats.

Denna fortsättning utfördes av OpenAI Codex, utan nya underagenter eller externa modellprov. Ingen oberoende slut-ACK på den nya sammanfogningen finns ännu.
