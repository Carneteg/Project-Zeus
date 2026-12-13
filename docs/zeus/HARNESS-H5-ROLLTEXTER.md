# H5: vad rolltexterna lovar och vad som finns

Punkt H5 i [HARNESS-PLAN.md](HARNESS-PLAN.md). Tobias sade ja den 10 december 2026 ("Ja, i planens ordning", [AGARBESLUT](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)). Genomgången är gjord 2026-12-12 och läser main `3e742a0` och G0 med bara SELECT. `kravprov.aktiv` slogs på 07:07 UTC samma dag, och `flodesprov.aktiv` är av.

Den går igenom de texter som en modell får som instruktion:

- byggarens systemtext och verktygsbeskrivningar (`cloud/projektbygge.py`)
- projektmallens regler (`projektmall/AGENTS.md`)
- avgränsningarna i molnadaptern (`cloud_runtime.py`)
- Zeus-briefen (`docs/cloud/KONTEXT.md`)
- rollpaketen i databasen: QA (415), rådslaget (416) och produktförslaget (433)

För varje påstående om en spärr eller kontroll står svaret på frågan om mekanismen finns.

## Kort

Fyra påståenden stämmer inte. Två lovar en kontroll som inte görs, och två beskriver en väg som har ändrats. Rättningarna är små och listas under "Åtgärder". Resten stämmer, delvis med förbehåll: sökvägsspärren, containern utan nät, journalkravet, QA-svarets form, att inget byggs utan godkänt förslag, briefens skydd och produktionsprovet i webbläsaren.

## Påståenden som inte stämmer

| # | Text (källa) | Påståendet | Läget | Allvar |
|---|---|---|---|---|
| F1 | Verktyget `klar` (`cloud/projektbygge.py`) och regel 6 i projektmallen | "Ordern är byggd, provad och står i byggjournalen." Regel 6: "Klart betyder att `npm test` går igenom och att proven täcker det ordern kräver." | Journalen kontrolleras: utan uppdaterad journal nekas `klar` ("nekad: lägg först till avsnittet …"), och nekas det fler än två gånger stoppas bygget (`JOURNAL_NEKAD` = 2). Proven körs inte av `klar`. `npm test` prövas först i projektets CI före merge. Sedan 12/12 07:07 UTC kör 435 de låsta kravproven efter bygget men före PR, bara i projektvägen med automerge (inte vid import) och för projekt med godkänt förslag (`zeus_kravprov_order_435`, `cloud/projektpr.py` cirka rad 1099–1108). Proven körs också på basen före bygget. Ett rött prov stoppar då ordern utan att byggaren får rätta. För andra ordrar prövas inte "proven täcker det ordern kräver". | Medel. Det här är vad H2 rättar: proven ska köras redan i `klar`, så att byggaren kan rätta. |
| F2 | Verktyget `blockerad` (`cloud/projektbygge.py`) | "Avslutar bygget utan ändringar och skickar orsaken till Zeus och ägaren." | Byggarens stopp stoppar ordern. 424/427 låter projektledaren planera om, och 427 säger uttryckligen att ingen fråga om stoppet går till ägaren. Ägaren ser orsaken först indirekt, när den nya planen ska godkännas. | Låg. Texten är fel, men beteendet är det beslutade. |
| F3 | Rådslagets rollpaket (`zeus_radslag_rollpaket_416`) | "databasen jämför valen och frågar ägaren när rådgivarna är oeniga eller frågan är en affärsfråga" | Sedan 421 avgörs oenighet i en fråga som inte är en affärsfråga av projektets projekt-vd, genom ett arbetsärende. Bara affärsfrågor och handlingar utanför mandatet går till ägaren. | Låg. Rådgivaren kan tro att ägaren avgör. |
| F4 | Produktförslagets rollpaket (`zeus_produktforslag_rollpaket_433`) | "Kraven ska gå att mäta: minst ett säger när produkten är klar och minst ett om den lönar sig" och "Kostnaden får inte vara högre än byggbudgeten som återstår." | `zeus_produktforslag_skapa_431` och tabellens villkor kontrollerar bara 1–5 krav med text och mått på 3–200 tecken. Ingen kontroll gäller klart- eller lönsamhetskrav, och ingen kostnad prövas mot budgeten. Underlaget visar dessutom "Byggbudget kvar: 99999999.00 kr" när taket är obegränsat (`zeus_obegransad_sek`), så modellen kan inte följa regeln ens om den vill. Budgeten (`zeus_byggplan_kvar` och 400:s budget) prövas först vid planen. | Medel. Förslaget når ägaren utan de två kraven. |

Tre påståenden stämmer i sak, men orden lovar mer än mekanismen:

- **Avgränsningen för rolluppdrag** (`ROLL_BESKED` i `cloud_runtime.py`) säger: "Rollpaketet överst kommer från Zeus databas (styrkontraktet med sin sha256)". 415:s `zeus_roll_vack_415` skriver samma sak i målet: "Rollpaket (styrkontrakt, sha256 …)". Summan är paketets egen sha256. Uppdraget som helhet är bundet till det aktiva styrkontraktet genom `zeus_uppdrag_styrkontrakt_guard`, men själva paketet prövas inte mot kontraktet. Att paketet kommer från databasen stämmer. Allvar: låg.
- **QA:s rollpaket** säger att varje belägg pekar på underlaget med en sökväg. `zeus_qa_ur_uppdrag_415` prövar bara sökvägens prefix (kvitto., provkrav. …), inte att sökvägen finns i underlaget. "Gissa aldrig: saknas mätningen skriver du kan_ej_provas" prövas inte alls. Allvar: låg. Svaret prövas fortfarande mot kraven och kvittots status.
- **"Fråga aldrig om ett ämne som redan är besvarat"** (produktförslaget) gäller bara exakt samma ämnesnyckel (`zeus_produktforslag_fraga_431`). En ny formulering av samma fråga med en annan nyckel går igenom. Allvar: låg. Det är så det är tänkt, men det bör stå i texten.

## Påståenden som stämmer

| Text | Påståendet | Mekanismen |
|---|---|---|
| Byggarens systemtext | Bara filer inom orderns sökvägar får ändras, allt annat nekas | `ByggFel('… ligger utanför orderns sökvägar')` för write_file och delete_file, och samma prov i slutkontrollen |
| Byggarens systemtext, `run` | Kommandon körs i en container utan nät | `docker run --network none` (`sandbox_command`); bara `install` får nät |
| `install` | npm ci utan installationsskript | `INSTALL = ('npm', 'ci', '--ignore-scripts', …)` |
| Byggarens systemtext | Byggjournalen ska uppdateras före avslut | `klar` nekas med "nekad: lägg först till avsnittet …" (`cloud/projektbygge.py` rad 781). Nekas det fler än två gånger stoppas bygget med "byggaren uppdaterade inte byggjournalen". |
| `blockerad` | Saknade filer gör att ordern körs igen när de finns på main | 419 (felkön körs om vid ny main) |
| Projektmallen, regel 10 | Zeus öppnar produktionsadressen i en webbläsare efter merge | 400:s produktionsprov (`sidfakta` med webbläsarens DOM och logg). Flödesprovet 437 finns men är av. |
| QA:s rollpaket | Ditt svar är ett förslag som databasen prövar | `zeus_qa_ur_uppdrag_415` läser svaret, prövar formen och beläggens prefix och verkställer inget själv (förbehållen ovan) |
| Produktförslagets rollpaket | Inget byggs förrän ägaren har godkänt | `zeus_produktforslag_fore_plan_433` beställer ett förslag i stället för en plan tills ett förslag är godkänt. Undantagen är 367:s omplanering och ägarens riktning. |
| Zeus-briefen | KONTEXT.md kan inte skrivas, och andra projekt och LESSONS/SAMARBETE läses inte | Skrivspärren i `cloud_runtime.py` och läslistan `shared_reads` |
| Zeus-briefen | Budgettak, mandat och isolering ligger i databasen | Triggrarna på `agent_tasks` (budget, workspace, projekt, styrkontrakt) |

Projektmallens regel 7 (bara CI-jobbet `test` är obligatorisk mergekontroll, och Vercel Preview får aldrig krävas) är inte prövad mot projektens grenskydd i den här genomgången.

`zeus_provkrav_styrtext_400` är en klassning av styrande text och inget löfte till en modell. Att den måste beskriva FLÖDE innan 437 slås på står redan i [KRAVPROV.md](KRAVPROV.md).

## Åtgärder

Varje åtgärd blir en egen liten PR i den vanliga ordningen.

1. **F1 rättas av H2.** H2 låter `klar` köra `npm test` och, för ordrar som har låsta kravprov, samma kravprov som 435 kör efter bygget. Texten i `klar` ändras i samma PR till det som då prövas. Eftersom 435 nu är på är H2 nästa punkt i planens ordning. Fram till dess står texten kvar: CI prövar `npm test` före merge och 435 kravproven före PR.
2. **F2 (rättad 2026-12-13, #1542):** `blockerad` säger nu att bygget "skickar orsaken till Zeus, där projektledaren planerar om; ägaren får ingen egen fråga om stoppet", i stället för "Zeus och ägaren". Ändringen ligger i `cloud/projektbygge.py` med ett prov på texten.
3. **F3 (rättad 2026-12-13, migration 452, i drift):** rådslagets rollpaket säger det 421 gör: oenighet i en fråga som inte är en affärsfråga avgörs av projekt-vd, och bara affärsfrågor och handlingar utanför mandatet går till ägaren. Kvar: en datarad i `416_radslag.sql` (rad 70) beskriver fortfarande det gamla beteendet.
4. **F4:** två delar.
   - Underlaget visar "obegränsad" i stället för 99999999 kr (rättad 2026-12-13, migration 452, i drift).
   - `zeus_produktforslag_skapa_431` kräver minst ett krav om när produkten är klar och minst ett om lönsamhet. Ett förslag utan dem nekas med skäl, så att modellen kan rätta. Kostnaden prövas mot det som återstår av byggbudgeten (`zeus_byggplan_kvar`, med 400:s budget som 433 använder vid planen) när ett tak finns.
   - Kontrollen av klart- och lönsamhetskrav och av kostnaden mot budgeten återstår. Den ändrar vad modellen måste leverera, så den kräver först ett H7-provanrop, och budgetkontrollen räknas till C-listan och kräver Tobias beslut. Förslagspanelen (idékö 48) ger bara underlag och är ingen spärr (ägarbeslutet 2026-12-10), så kontrollen ska ligga i databasen och inte i panelen.
5. **ROLL_BESKED, målet från 415 och "redan besvarat":** ändra "styrkontraktet" till "rollpaketet med sin sha256" både i `cloud_runtime.py` och i målet som `zeus_roll_vack_415` skriver. Rollpaketet för produktförslag får säga "samma ämnesnyckel" i stället för "samma ämne". QA:s rollpaket ska antingen prövas (att sökvägen finns i underlaget) eller formuleras så att det inte lovar mer.
   - Rättat 2026-12-13: `cloud_runtime.py` (#1542), produktförslagets "ämnesnyckel" och QA:s text, som nu bara lovar formen och sökvägens början (452, i drift).
   - Kvar: målet som `zeus_roll_vack_415` skriver säger fortfarande "styrkontrakt". 415:s självtest låser den texten, så rättningen kräver en egen migration.

Nya rolltexter prövas från och med nu av H7: ett CI-prov som bygger prompten och ett provanrop genom samma verifierare. Där ska också finnas ett prov för att varje påstående om en spärr i texten pekar på en mekanism.
