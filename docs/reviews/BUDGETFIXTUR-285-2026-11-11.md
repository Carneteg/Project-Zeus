# Budgetfixtur 285: billiga modeller och oförändrad SQL271

Tobias beställer fixturrättningen och SQL271-installationen, se
[#143/6793187649](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6793187649).
Rotorsaken är verifierad i
[#143/6792242990](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6792242990).

Det äldre testet sätter modellens månadstak till 1 kr och förutsätter ett
avslag. MiMo kostar 0,40 kr och Gemini 0,92 kr för testets tokenmängd, med
0 kr förbrukat i produktion. Budgetvakten tillåter dem korrekt. I en tom
provbas saknas de anslutningarna; Sonnet kostar 2,45 kr och avslås.
Det oförändrade testet reproducerar därför 26/26 i tom bas men 25/26 med
vardera billiga leverantörens syntetiska metadata. Inga riktiga nycklar behövs.

## Exakt ändring

285 ersätter endast budgetgränsens uppställning i den befintliga
`zeus_selftest_byggorder_budget_229()`. Alla 26 testnamn och historiska
fall bevaras. Den gamla negativa kontrollen stärks med en positiv gräns:

1. Samma verkliga prognos, modell och orderbudget används genom båda proven.
2. En ny syntetisk arbetsyta med egen testbudget isolerar loggningen från
   projektets befintliga arbetsytebudget. En enda ny syntetisk reservation
   används; ingen avslutad eller tidigare loggrad ändras.
3. Modellens tillfälliga provtak beräknas från dess verkliga månadsförbrukning
   och prognos. Reservationen fyller exakt återstående marginal. Både
   `zeus_modell_inom_tak` och `zeus_byggorder_egen_modell` ska tillåta valet.
4. Ett öre läggs till på samma nya reservation. Båda funktionerna ska nu
   neka valet. Exakta summeringar kontrolleras före respektive anrop.
5. Budgetfallet rullar omedelbart tillbaka sin egen arbetsyta, reservation
   och modellbudget. En uttrycklig kontroll kräver att provraderna är borta
   innan nästa fall körs. Den vanliga självtest-rollbacken återställer resten.

Prognosvakten 0–100 kr verifierar den befintliga testkontextens orderbudget
på 100 kr. Det är ingen ny runtimegräns. NaN/oändliga/ogiltiga uppställningar
stoppar uttryckligen i stället för att kunna ge falskt grönt.

Installationens strikta vakt kräver den lästa föreversionen
`7b2e648659def1561ee6eb04762298e5` och exakt ägare/ACL/config/invoker/volatilitet.
Omkörning godtar bara den exakta nya kroppen. Inga runtimefunktioner,
behörigheter, riktiga arbetsytor, budgettak eller larm ändras vid installation.
SQL271:s godkända SHA256 är oförändrad:
`ca6239c1177d6e532d0dad6f309e64eb57d664e5b5806069b29894ebc685472e`.

## Prov och återställning

- Katalogprovet visar exakt en ändrad fixturekropp, alla andra public-funktioner
  och all metadata oförändrade, idempotens och explicit exakt återställning.
- Fem giltiga populationer: tom bas, MiMo, Gemini, båda och befintlig
  månadsförbrukning. Samtliga 26 fall ska bli gröna i varje population.
- Gamla fixturen återinförs i två negativa kontrollpopulationer och ska ge
  det kända 25/26-felet. Ingen gammal testkod raderas ur historiken.
- Tre runtime-mutanter: takkontrollen alltid tillåtande, alltid nekande,
  samt eget-val-funktionen utan månadstak. Alla måste fångas av samma
  budgetfall. Varje icke-ok-rad loggas med namn och detalj.
- Två avsiktligt ogiltiga fixturer saknar det negativa öret respektive
  budgetfallets egen rollback. Var och en ska stoppas före fallkörningen
  med en uttrycklig felrad. De ersätter inga av de 26 giltiga testfallen.
- Alla public/vault-bastabellers radfingeravtryck och hela funktionskatalogen
  jämförs efter varje rollback. Sekvensräknare ingår inte i radpariteten.

[Förberett före-/återställningspaket](RECOVERY-285-2026-11-11.json) innehåller
produktionens faktiska föredefinition. Query-SHA256:
`c96d6ee36e4f756ff52cbcfadce2bf36aba0c6eb7ea9669006e096ad86ef2ea2`.
Paketet används bara efter kontroll av exakt installerad efterkropp och
metadata, med ordinarie driftmarkör/grind. Verklig migrerings- och
beslutshistorik raderas inte. Lokal explicit återställning är verifierad.

Det befintliga driftpaketet binder 285:s SQL och en tillfällig postgres-only
provhjälpare till SHA256. Hjälparen kör hela den verkliga 26-fallssviten och
finns bara i rollback-proven, aldrig i installationen. Inga driftgrindar
ändras. CI kör 285 efter alla bevarade historiska 279/280/281-prov, före
271-matrisen och nattkedjan. Inga äldre prov tas bort.

SQL-filen skapades med `supabase@3.1.0 migration new`, därefter namngiven med
repots reserverade migrationsnummer 285. Nummer 284 ägs av #730 och ändras
inte i detta uppdrag.

## Faktiskt lokalutfall på kandidatens SQL-bytes

- 106 riktade Pythonprov gröna: 84 driftgrind, 15 driftpaket, 7 beroendehuvud.
- Hela `tests/db/selftest.sh` med Postgres 16 och nätet avstängt: exit 0,
  inklusive alla bevarade historiska prov, nya 285, kombinationen med 271:s
  168 fall och nattkedjan. Inget produktions-/nativeutfall härleds från detta.
- Installerad kropp i den lokala slutkedjan: `0f54ee63d8e72390069461cbdc9f06f9`.
- Fem giltiga populationer ger 26/26 var. Gamla fixturen ger 25/26 i båda
  billiga populationerna. Bypass-mutanterna ger 25/26 respektive25/26;
  alltid-nekande budgetvakt ger 20/26 och fångas även av det positiva gränsfallet.
- Båda ogiltiga uppställningarna stoppas uttryckligen med varsin felrad
  före fallkörningen. Alla 12 icke-ok-rader från kontrollproven loggas med detalj.

[Maskinunderlag och alla negativa rader](BUDGETFIXTUR-285-2026-11-11.json).

## Nativeprov nu slutfört

Tobias godkände därefter hela paketet 3fc32c0b…6ddcaa. Alla 46 beroenden och
aktuella nativeprov är nu genomförda. Fem giltiga populationer ger 26/26,
alla negativa kontroller fångades och kombinationen 285+271 ger 168/168.
[Fullt nativekvitto och råa rader](NATIVE-285-271-2026-11-11.md). Alla provgrenar
är borttagna. Claude-granskning, slut-CI och driftgrindar återstår.

## Tidigare blockerade nativeförsök, bevarad historik

Uppdatering efter Tobias uttryckliga ja till 273: en andra provgren skapades och
befintliga 218–228 återskapades. Automatisk godkännandegranskning avvisade
befintliga 229 två gånger trots verifierad tom och pausad provgren. 273-ja
godtogs inte som 229-ja. Inga nya 285/271-nativefall kördes och ingen annan
väg användes för att köra avvisad 229. Grenen 35b7a9bb-0562-4c3e-9653-090a6e68985c
är borttagen. Ett separat 268-prov, vars enda beroende är 255, blev grönt; det
ersätter inte 285/271-provet.

Det [versionsbundna QA-paketet](QA-BEROENDEN-268-284-285-271-2026-11-11.json)
listar alla 46 befintliga beroenden, deras hashvärden, ordning och isoleringsvillkor.
Tobias behöver godkänna hela paketet för att undvika en fråga per beroende.

Följande beskriver första försöket före273-godkännandet:

En tillfällig schema-only Supabase-gren skapades till den redan redovisade
kostnaden 0,01344 USD/timme plus användning. Automatisk schemaåterspelning
stoppade före 218 på det historiska 071-vyberoendet. Privata originalvyer
bevarades, aktuella vyer återskapades med exakt ägare/ACL/security_invoker,
cron pausades och befintlig bas återskapades genom 272. Inga riktiga
användare, modellnycklar, uppdrag eller aktiva arbetare fanns i grenen.

Den automatiska godkännandegranskningen avvisade befintliga 273 två gånger,
även efter faktisk beroende-/isoleringskontroll. Skälet var dess privilegierade
modellåterprovsfunktioner och cron-schema, med krav på ett uttryckligt
användargodkännande för just återspelningen. Ingen alternativ endpoint,
indirekt körning eller annan väg användes för att kringgå avslaget.

273 är redan driftsatt i produktion som `20261109123941` och krävs av
279:s anslutningstyper och nyckel-/provkontroller, som 229/280 i sin tur
använder. Befintlig oförändrad 273-SHA256:
`8198a01cc0e791f188d96fcfa1b96f40fdcb26cf9a65a555c8ef14e1a9c2d005`.

**Inga nya nativefall för 285 eller kombinationen 285+271 kördes.** Lokal
Postgres 16 med Supabase-stubbar redovisas separat och ersätter inte nativeprov.
Provgrenen är borttagen och list_branches visar bara main. Produktion är
oförändrad och 271/285 är inte installerade. Faktisk molnfaktura är okänd;
inga externa modellanrop gjordes. CI-/chattkostnad är okänd.

## Risk, mandat och faktisk nästa grind

Mandatklass BK-A: endast icke-destruktiv fixturekod, inget på den aktiva
C-listan över runtimebudget, RLS/auth, nycklar eller larm ändras. Kvalitetsrisk
hög: en gammal finansiell testförväntan rättas i databasen. Isolerat prov,
negativa tester, återställning och driftkontroller krävs för att kunna lita
på rättningen. Ingen riskklass är ett bevis för utförda prov.

DRIFT_JA-posten registrerar det stående mandatet från #727 och aktuellt
fixturuppdrag; den påstår inte att nativeprov eller granskning är genomförda.
Nuvarande ROLLER från #727 kräver Claude Codes granskning av Codex större
jobb på exakt slutversion. Codex bygger och äger kön, slutgranskar inte sig
själv och beställer inte andra assistenters uppdrag.

Tobias har nu godkänt hela QA-paketet och nativeprovet är genomfört enligt
kvitto ovan. Claude-granskning av exakt sluthead återstår enligt ROLLER.
Efter godkänt nativeprov, faktisk motpartsgranskning och grön slut-CI följer
285-drift och sedan oförändrad 271, med torrkörning, efterprov, lagrad hash,
DDL-kontroll, advisors och kvitto i #143/LAGE. Ingen installation har gjorts.

## Kö och granskningsbar leverans

#731 och #726 är mergade. #555 och #730 är öppna; 285 kan därför öppnas
som tredje PR. Ingen fjärde öppnas. Grön slut-CI och Claude-granskning krävs
på exakt slutversion. Intern verifiering är ingen ACK.
