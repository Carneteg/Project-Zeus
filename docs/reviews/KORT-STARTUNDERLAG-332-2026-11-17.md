# Kort startunderlag, kandidat 332 — 17 november 2026

Tobias: ”Jag tycker inte att baslinjerapporterna skall vara stora och långa utan mer koncista och konkreta … vad som är byggt, vad som skall byggas. Vem som är kund, vad man skall tjäna pengar och hur … skall ändå projektet påbörjas så kompletterar jag”. Genomförande beställt med ”ja kör på att ändra detta”. Codex bygger denna avgränsade kandidat. Claude är underrättad i #143 och behåller projektets övriga samordning.

## Beteendet

Rapporten har fem avsnitt: byggt, nästa leverans, kund, intäktsmodell och kompletteringsfrågor. Riktmärke 350 synliga ord; källor och stegberoenden ligger under detaljer. Högst fem fakta/nästa steg och sex frågor. Saknade affärsuppgifter anges uttryckligen som okända, intäktsmål som null. Faktapåståenden kräver fortfarande verkliga filcitat. Äldre rapporter kan läsas.

Ett aktuellt, validerat kort underlag får ge en preliminär startplan före baslinjens Proceed. Endast oberoende isolerade A-steg utan väntande frågor eller tidigare steg får ingå. Byggplanen måste fortfarande godkännas och uppdraget kräver befintligt byggmandat/budget. Prisbeslut, kundkontakt och publicering följer sina vanliga beslut. Importer som publicerar vid merge får inget nytt startundantag. Adjust, ny underlagsomgång, stoppad order eller avvikande sökvägar återkallar undantaget.

## Kod och prov

Framåtriktad migration samt återställning 332, uppdaterad workerprompt och v3-rapportvy. Migrationen kontrollerar 17 befintliga funktionskällor/ägare/ACL och sju eventuella egna funktioner före DDL. Originaldefinitionerna kommer från läst drift/main; PostgreSQL 17-basens källor matchar. 265:s avsiktsprov behåller sina sakliga kontroller men följer aktiv mallversion och det nya kompakta exemplet.

Intern lokal verifiering med PostgreSQL 17 och hela main-basens migrationskedja:

- Startkedjan 18/18: verklig 319-trigger sparar rapport, plan- och ordertrigger körs, verklig uppdragsfunktion skapar uppdrag med mandat och nekar utan; beroenden och återkallande provas.
- Avsikt 13/13 och äldre import 22/22. Sju nya funktioner saknar execute för API-roller.
- Två installationer; fyra negativa käll-/ACL-stopp för installation/återställning; en mutation gör startproven röda.
- Återställning två gånger ger exakt föreschema och funktionsdefinitioner/ACL/ägare. Ominstallation ger samma schema och gröna prov. Promptversionerna är append-only.
- DDL, startkedja 18/18, avsikt 13/13 och återställning är dessutom körda som postgres utan superuser, createrole, createdb eller bypassrls.
- Pythonprov för prompt, äldre rapporter, 319, workergrind, isoleringsordning och driftregler; klientens riktiga rapportfunktion provas utan nätanrop. Genererad v3 är aktuell.

`tests/db/kort_startunderlag_332.sh` körs efter de historiska kontrakten i `selftest.sh`. Om #883 införs först måste provet registreras i dess delning.txt och i rätt del; inga grindar/workflows ändras här.

## Risk och återstående införande

Kritisk kvalitetsrisk/C-lista: baslinjen är en arbetsflödesgrind. Detta är intern lokal verifiering, inte oberoende granskning, CI-kvitto eller ett Supabase-grenprov. Lokal SQL-klassning anger auth och dynamisk SQL i den befintliga 265-självtestkroppen; standardprovaren godtar inte den som ett generiskt rent lokalprov. Dess grind ändras inte. Ett riktigt Supabase-prov och versionsbunden granskning krävs före ordinarie driftbeslut. Produktionsdata, budgetar och rättigheter har inte ändrats.

Återställningen återför definitioner och NOT NULL samt lägger tillbaka gammal prompttext som ny version. Den vägrar om ett nytt kort underlag eller null-mål redan lagrats: då krävs en granskad databevarande återställningsplan. Efter ren rollback är den gamla 265-självtestens hårdkodade version-3-kontroller historiskt inaktuella mot den återställda promptens nya versionsnummer; de sakliga kontrollerna består. Ominstallation återför kompatibla versionsprov.

Det befintliga 319-självtestet har lokalt samma röda kontroll av nästa nekandeblock både före och efter 332, med 328 i basen. Det döljs inte och räknas inte som grönt. Hela nattkedjan eller faktisk modellgenerering har inte verifierats av detta riktade lokala prov.

Ingen merge, installation, workerutrullning eller faktisk projektexekvering är utförd. Nästa steg är Claude-granskning, obligatorisk CI, Supabase-prov och ordinarie versionsbundet införande.
