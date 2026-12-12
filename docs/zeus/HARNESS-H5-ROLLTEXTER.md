# H5: vad rolltexterna lovar och vad som finns

Punkt H5 i [HARNESS-PLAN.md](HARNESS-PLAN.md). Tobias sade ja den 10 december 2026 ("Ja, i planens ordning", [AGARBESLUT](AGARBESLUT.md)). Genomgången är gjord 2026-12-12 och läser main `3e742a0` och G0 med bara SELECT.

Den går igenom de texter som en modell får som instruktion:

- byggarens systemtext och verktygsbeskrivningar (`cloud/projektbygge.py`)
- projektmallens regler (`projektmall/AGENTS.md`)
- avgränsningarna i molnadaptern (`cloud_runtime.py`)
- Zeus-briefen (`docs/cloud/KONTEXT.md`)
- rollpaketen i databasen: QA (415), rådslaget (416) och produktförslaget (433)

För varje påstående om en spärr eller kontroll står svaret på frågan om mekanismen finns.

## Kort

Fyra påståenden stämmer inte. Två lovar en kontroll som inte görs, och två beskriver en väg som har ändrats. Rättningarna är små och listas under "Åtgärder". Resten stämmer: sökvägsspärren, containern utan nät, journalkravet, QA-svarets prövning, att inget byggs utan godkänt förslag, briefens skydd och produktionsprovet i webbläsaren.

## Påståenden som inte stämmer

| # | Text (källa) | Påståendet | Läget | Allvar |
|---|---|---|---|---|
| F1 | Verktyget `klar` (`cloud/projektbygge.py`) och regel 6 i projektmallen | "Ordern är byggd, provad och står i byggjournalen." Regel 6: "Klart betyder att `npm test` går igenom och att proven täcker det ordern kräver." | Journalen kontrolleras: utan uppdaterad journal nekas `klar`. Proven körs inte av `klar`. `npm test` prövas först i projektets CI före merge, och kravprov 435 körs efter bygget men före PR. Det sker bara när `kravprov.aktiv` är på, och den är av. "Proven täcker det ordern kräver" kontrolleras inte alls i dag. | Medel. Det här är vad H2 rättar. |
| F2 | Verktyget `blockerad` (`cloud/projektbygge.py`) | "Avslutar bygget utan ändringar och skickar orsaken till Zeus och ägaren." | Byggarens stopp stoppar ordern. 424/427 låter projektledaren planera om, och 427 säger uttryckligen att ingen fråga går till ägaren. Ägaren får alltså inget. | Låg. Texten är fel, men beteendet är det beslutade. |
| F3 | Rådslagets rollpaket (`zeus_radslag_rollpaket_416`) | "databasen jämför valen och frågar ägaren när rådgivarna är oeniga eller frågan är en affärsfråga" | Sedan 421 avgörs oenighet i en fråga som inte är en affärsfråga av projektets projekt-vd, genom ett arbetsärende. Bara affärsfrågor och handlingar utanför mandatet går till ägaren. | Låg. Rådgivaren kan tro att ägaren avgör. |
| F4 | Produktförslagets rollpaket (`zeus_produktforslag_rollpaket_433`) | "Kraven ska gå att mäta: minst ett säger när produkten är klar och minst ett om den lönar sig" och "Kostnaden får inte vara högre än byggbudgeten som återstår." | `zeus_produktforslag_skapa_431` och tabellens villkor kontrollerar bara 1–5 krav med text och mått på 3–200 tecken. Ingen kontroll gäller klart- eller lönsamhetskrav, och ingen kostnad prövas mot budgeten. Underlaget visar dessutom "Byggbudget kvar: 99999999 kr" när taket är obegränsat (`zeus_obegransad_sek`), så modellen kan inte följa regeln ens om den vill. Planens ram (`zeus_produktforslag_planram_433`) prövas först vid planen. | Medel. Förslaget når ägaren utan de två kraven. |

Två påståenden stämmer i sak, men orden lovar mer än mekanismen:

- **Avgränsningen för rolluppdrag** (`ROLL_BESKED` i `cloud_runtime.py`) säger: "Rollpaketet överst kommer från Zeus databas (styrkontraktet med sin sha256)". Summan som 415:s `zeus_roll_vack_415` skriver är paketets egen sha256. Den är inte bunden till Zeus styrkontrakt (`zeus_styrkontrakt_aktiv`). Att paketet kommer från databasen stämmer, men ordet "styrkontraktet" antyder en kontroll som inte görs. Allvar: låg.
- **"Fråga aldrig om ett ämne som redan är besvarat"** (produktförslaget) gäller bara exakt samma ämnesnyckel (`zeus_produktforslag_fraga_431`). En ny formulering av samma fråga med en annan nyckel går igenom. Allvar: låg. Det är så det är tänkt, men det bör stå i texten.

## Påståenden som stämmer

| Text | Påståendet | Mekanismen |
|---|---|---|
| Byggarens systemtext | Bara filer inom orderns sökvägar får ändras, allt annat nekas | `ByggFel('… ligger utanför orderns sökvägar')` för write_file och delete_file, och samma prov i slutkontrollen |
| Byggarens systemtext, `run` | Kommandon körs i en container utan nät | `docker run --network none` (`sandbox_command`); bara `install` får nät |
| `install` | npm ci utan installationsskript | `INSTALL = ('npm', 'ci', '--ignore-scripts', …)` |
| Byggarens systemtext | Byggjournalen ska uppdateras före avslut | `klar` nekas med "byggaren uppdaterade inte byggjournalen" |
| `blockerad` | Saknade filer gör att ordern körs igen när de finns på main | 419 (felkön körs om vid ny main) |
| Projektmallen, regel 10 | Zeus öppnar produktionsadressen i en webbläsare efter merge | 400:s produktionsprov (`sidfakta` med webbläsarens DOM och logg). Flödesprovet 437 finns men är av. |
| QA:s rollpaket | Ditt svar är ett förslag som databasen prövar, och beläggen pekar på underlaget | `zeus_qa_ur_uppdrag_415` prövar sökvägarna (kvitto., provkrav. …) och kan_ej_provas |
| Produktförslagets rollpaket | Inget byggs förrän ägaren har godkänt | `zeus_produktforslag_fore_plan_433` beställer ett förslag i stället för en plan tills ett förslag är godkänt. Undantagen är 367:s omplanering och ägarens riktning. |
| Zeus-briefen | KONTEXT.md kan inte skrivas, och andra projekt och LESSONS/SAMARBETE läses inte | Skrivspärren i `cloud_runtime.py` och läslistan `shared_reads` |
| Zeus-briefen | Budgettak, mandat och isolering ligger i databasen | Triggrarna på `agent_tasks` (budget, workspace, projekt, styrkontrakt) |

`zeus_provkrav_styrtext_400` är en klassning av styrande text och inget löfte till en modell. Att den måste beskriva FLÖDE innan 437 slås på står redan i [KRAVPROV.md](KRAVPROV.md).

## Åtgärder

Varje åtgärd blir en egen liten PR i den vanliga ordningen.

1. **F1 rättas av H2.** H2 låter `klar` köra `npm test` och, när 435 är på, kravproven. Texten i `klar` ändras i samma PR till det som då prövas. Fram till dess står texten kvar, eftersom CI ändå prövar `npm test` före merge.
2. **F2:** `blockerad` säger "skickar orsaken till Zeus (projektledaren planerar om)" i stället för "Zeus och ägaren". Det är en ändring i `cloud/projektbygge.py` med ett prov på texten.
3. **F3:** rådslagets rollpaket säger det 421 gör: oenighet i en fråga som inte är en affärsfråga avgörs av projekt-vd, och bara affärsfrågor och handlingar utanför mandatet går till ägaren. Det kräver en migration som byter `zeus_radslag_rollpaket_416`, med md5-kontroll.
4. **F4:** två delar.
   - Underlaget visar "obegränsad" i stället för 99999999 kr. Detta är redan noterat som nästa sak att pröva i förslagstråden.
   - `zeus_produktforslag_skapa_431` kräver minst ett krav om när produkten är klar och minst ett om lönsamhet. Ett förslag utan dem nekas med skäl, så att modellen kan rätta. Kostnaden prövas mot planens ram (`zeus_produktforslag_planram_433`) när ett tak finns.
   - Båda kräver en migration. Förslagspanelen (idékö 48) kan ta kontrollen av kraven i stället, och då tas meningen bort ur rollpaketet tills panelen finns.
5. **ROLL_BESKED och "redan besvarat":** ändra ordet "styrkontraktet" till "rollpaketet med sin sha256". Rollpaketet för produktförslag får säga "samma ämnesnyckel" i stället för "samma ämne". Det är små textändringar, som görs tillsammans med 2 och 4.

Nya rolltexter prövas från och med nu av H7: ett CI-prov som bygger prompten och ett provanrop genom samma verifierare. Där ska också finnas ett prov för att varje påstående om en spärr i texten pekar på en mekanism.
