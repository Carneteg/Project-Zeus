# Baslinjerapport och fullständigt ägarunderlag — 2026-11-09

Direktuppdrag: åtgärda Polymorphics stillastående baslinje och använd de tydliga utvecklingsdokumenten i Google Drive. Bas 6489c014b802303030b55b96ec903ed94b42f4a1. Codex är ensam skrivägare för denna avgränsade rättning. Intern verifiering enligt #681, inget oberoende AI-ACK.

## Verifierad orsak

Skrivskyddad produktionsläsning visar senaste PROJEKTANALYS failed/max_tokens, ingen sparad baslinjerapport och ingen väntande baslinjefråga. Svarsförsöken gav 15 512 respektive 16 000 utdata-tokens. Målet var 614 981 tecken. Driftens skriva-tak är 16 000 och höjs inte. Den felaktiga hänvisningen till ägarens Proceed är inte bevis för att en svarbar fråga finns. Migration 270 saknas i drift; den befintliga mergade rättningen #666 ändras eller installeras inte av denna kodpatch.

Läsaren `cloud/provision.py` kapade dessutom varje ägarfil vid 12 000 tecken, även i djup läsning. Krav i slutet av en ägarfil kunde saknas. Den befintliga repo-läsaren hade redan transportanpassade överlappande delar.

## Rättning

- En PROJEKTANALYS med exakt prefix och UUID får endast verktyget finish_task och explicit verktygsval. Ett vanligt textsvar kan därmed inte väljas som avsedd leveransväg. Rapportinstruktionen ber om högst 12 000 tecken, alla obligatoriska fält och minsta tillåtna listor. Det är en instruktion, inte en garanti för varje modells utdata.
- Ägarens utvecklingsdokument ska läsas före egna förslag; krav, förslag och verifierad implementation hålls isär. En källa som bara länkats räknas inte som läst.
- Ägarfiler i djup läsning delas med samma transportanpassade överlappning som repofiler. Sökväg och filhash behålls och delarna numreras. Databasen tillåter flera delar endast i djup läsning: en standardläsning som behöver flera delar blockeras därför med instruktion att välja djup läsning eller dela filen. Underlag som inte ryms ger ett tydligt blockerat resultat i befintligt protokoll, utan en ny åtgärds-enum.
- Negativa slice-gränser vid många ägarfilsdelar ersätts av noll, och ägardelar kapas inte med en slutlig list-slice. Bara faktiskt valda läs-först-filer undantas från den efterföljande djupa läsningen; många ägardelar får inte få en oläst README att räknas som läst. Det kompletta insamlade underlaget kontrolleras mot databasens antal-/teckengräns före första RPC-skrivningen. Ingen schablonreservation blockerar giltiga ägarfiler utan repo; standardfiler på 11 001–12 000 tecken godtas när även transporten rymmer dem.

Ingen automatisk retry, modell-/leverantörsändring, budgethöjning, verifieringslättnad, Proceed, ägarclaim eller direkt produktionsskrivning ingår. Normal slutförandeverifiering, citatkontroll och ägarens baslinjebeslut gäller fortfarande.

## Prov och risk

Före rättning: rapportanropet valde auto; ägarfilens slut saknades; för stort dokument gav ingen explicit blockering. Efter rättning: 101 riktade agent-/Växel-/projektimport-/ägardokumentprov gröna. Full Python: 1137 prov, OK med 14 befintliga skips. Full cloud före sista gränsfallsrättningen: 970 prov, OK. Slutlig cloud-omkörning redovisas i PR:en. Byggkontroll, klientens test-keys och diffkontroll gröna. Inga betalda modellanrop gjordes. CI- och chattkostnad är inte uppmätt.

Automatisk kvalitetsrisk kritisk. Separat mandatklass BK-C eftersom desktop_agent_v1_2.py står i mergevaktens C-lista. Den avgränsade beteenderisken är ändrad rapportväg och antal källdelar, vilket kan påverka modellutdata och insamlingsgränser. Detta sänker inte den automatiska klassen eller ägarkravet. Negativa prover täcker andra uppdrag, Unicode/transportstorlek, slutkrav och för stora filer. Revert av dessa kodändringar återställer tidigare beteende utan dataändring. Ingen SQL eller Edge-kod ändras; produktionsdatabasens egna gränser och isolering gäller som tidigare.

Ren separat worktree och nätverksfria regressioner är utvecklingsprov, inte en verifierad isolerad produktionskedja. git apply --reverse --check på hela patchen passerar; ingen återställning har körts i drift. Kritiska bevisfält för verklig isolering/återställning fylls inte med antagna värden. Lokala prov ersätter inte fyra obligatoriska GitHub-jobb på sluthead eller ett faktiskt slutfört modellprov. Ingen levande omanalys påstås godkänd.

## Drive-underlag och återstående åtkomst

Fem relevanta källor har lästs: POLY 0.4 mål/acceptans, daterad kodanalys, masterdokumentation, tekniska demokrav och arkitektur-/rapporteringslogg. Textkopior med URL, ändringsuppgift och SHA-256 är förberedda utanför Zeus-repot för Polymorphics egna projektfiler/repo. Drive-originalen är oförändrade. Innehållet importeras inte i Zeus-repot och en förberedd kopia räknas inte som registrerat analysunderlag.

ChatGPTs GitHub-installation är enligt faktisk kontroll bara på Carneteg, inte projektorganisationen. Polymorphics repo kan varken klonas i miljön (403) eller hittas genom anslutningen. Verktygen kan inte installera GitHub-appen eller utöka dess organisationsbehörighet. Ingen behörighet ändras via en annan identitet. Nästa steg är att ägaren kopplar rätt projektorganisation, därefter överförs underlaget i projektets eget scope, återläsning verifieras och en ny analys beställs genom befintlig behörig väg. Före en faktisk ny modellkörning ska källorna bevisligen finnas i aktuell analysomgång.

Qodo-granskning 6747934633 av äldre cd48a15 är genomgången. Slutlig kandidat provar verklig samlad storlek före RPC, 590k ägartext utan repo, för stor kombination med struktur, 11 500-teckens standardfil och transportstor Unicode. Risk/mandat står separat; kritisk produktionsverifiering påstås inte färdig. PR-textens äldre medelklass är ersatt.
