# Kapacitetsregister

Vad Zeus kan, nivå för nivå. Registret är auktoritativt för frågan "är det kod, drift eller verifierad funktion?". `tests/test_styrdokument.py` kontrollerar formen, bevisen och övergångarna. Status för förbättringsprogrammet finns i [byggordningarna](build-orders/INDEX.md).

## Nivåer

Nivåerna i stigande ordning:
1. **BESKRIVET**: finns i styrdokument eller spec, men inte som kod.
2. **KODAT**: koden finns på main.
3. **TESTAT LOKALT**: automatiska tester är gröna i CI eller i en container.
4. **I DRIFT**: migrationerna står som `i_drift` i `supabase/migrations/STATUS.json`, och funktionerna och koden körs i produktion.
5. **VERIFIERAT I DRIFT**: kärnfunktionen har gett ett verkligt, dokumenterat resultat i produktion.

Kod som bara finns i en öppen PR räknas som högst TESTAT LOKALT, och PR:en anges i blockerare.

**Bevisformat:** `mig:NNN` är en migration. En sökväg inom backticks pekar på en fil i repot. "Verifierat:" följs av var resultatet är dokumenterat.

## Register

| # | Kapacitet | Det nivån gäller | Nivå | Bevis | Senast kontrollerad | Blockerare |
|---|---|---|---|---|---|---|
| 1 | Idéintag | Text eller fil till idékort, och bevakning | I DRIFT | `mig:073` `mig:075` `mig:110` `mig:111` `mig:121` `mig:122` `worker_v1_2.py` | 2026-10-19 | Ägarknapparna (överstyr, återuppta, radera, 122) är i drift men inte prövade i produktion. |
| 2 | Analys | Expertgranskningar, Domaren och Styrelsen | I DRIFT | `mig:049` `mig:073` `worker_v1_2.py` | 2026-10-19 | Omförsöket vid tomt svar (#36) är på main men inte verifierat på PC-köragenten. Ägaren kan överstyra en misslyckad Styrelse (122, i drift). |
| 3 | Budget och mandat | Versionerat ägarbeslut, tak och grindar | I DRIFT | `mig:073` `mig:077` `mig:081` `mig:093` `mig:114` `mig:118` | 2026-10-19 | Mandatet är ett paket. Utförandeläge per steg (124) är i drift men inte prövat med ett riktigt projekt. |
| 4 | System- och leveransplan | Systemkarta och beroenden mellan uppdrag | I DRIFT | `mig:123` `mig:116` | 2026-10-19 | Systemkartan (123) med utförandeförslag är i drift men har inte ritats för ett riktigt projekt. Strukturerad leveransplan saknas. |
| 5 | Enkla webbprodukter | Bygge av statisk sajt med kvitto och kvalitetsgrindar | I DRIFT | `mig:081` `mig:119` `projekt.py` `mutation.py` | 2026-10-19 | Kräver PC:n (lokalt repo). Ingen verifierad produkt i drift. |
| 6 | Olika produkttyper | Mallar per produkttyp | BESKRIVET | `privat:docs/ZEUS-UPPDRAG.md` | 2026-10-19 | Bara en typ finns: statisk sida med betallänk (BO-ZEUS-05). |
| 7 | Helt i molnet | Analysuppdrag utan lokal dator | TESTAT LOKALT | `cloud_runtime.py` `docs/cloud/MOLNDRIFT.md` | 2026-10-19 | `EXECUTION_APPROVED = False`. #35 och #34 är inte mergade. Molnet har ingen byggförmåga (BO-ZEUS-03/04). |
| 8 | Publicering | Vercel, efterkontroll och återställning | I DRIFT | `mig:081` `mig:103` `mig:107` `supabase/functions/publicera/index.ts` | 2026-10-19 | Bara statiska sidor. Ingen publicerad produkt är dokumenterad. |
| 9 | Betalning | Betallänk, signerad webhook och intäktsbokning | I DRIFT | `mig:083` `mig:089` `mig:091` `supabase/functions/stripe-webhook/index.ts` | 2026-10-19 | Inget riktigt köp är dokumenterat. Ingen checkout per kund och inga prenumerationer. |
| 10 | Produktleverans efter köp | Fil, åtkomst eller licens efter betalning | BESKRIVET | `privat:docs/ZEUS-UPPDRAG.md` | 2026-10-19 | Saknas helt (BO-ZEUS-06). |
| 11 | Organisk marknadsföring | Marknadsuppdrag varje vecka på sajten | I DRIFT | `mig:081` | 2026-10-19 | Ingen social kanal och ingen SEO-mätning (BO-ZEUS-07). |
| 12 | Annonser | Köp hos annonsplattform | BESKRIVET | `privat:docs/ZEUS-UPPDRAG.md` | 2026-10-19 | Bara budgetbokning finns (083), och den är inget plattformsköp. |
| 13 | Leads och kundhantering | Kalla B2B-utskick med svar och avregistrering | I DRIFT | `mig:077` `mig:079` `supabase/functions/utskick/index.ts` | 2026-10-19 | Ingen kampanj är dokumenterad. Inget CRM och ingen support. |
| 14 | Lönsamhetsmätning | Netto per månad och projekt | I DRIFT | `mig:040` `mig:081` `mig:120` | 2026-10-19 | Annons- och verktygskostnader bokas inte automatiskt. |
| 15 | Autonom förbättring | Utfall, lärdomar och förslag | I DRIFT | `mig:103` `mig:105` `beslut.py` | 2026-10-19 | Skuggläge. Inga experiment på produkterna (BO-ZEUS-08). |
| 16 | Flera affärer parallellt | Isolerade arbetsytor och projekt | I DRIFT | `mig:033` `mig:081` `tests/test_project_isolation.py` | 2026-10-19 | Exekveringen är seriell med lås (042, 095). |
| 17 | Minimal ägartid | Tidslogg, beslutskö och veckorapporter | I DRIFT | `mig:040` `mig:063` `mig:095` | 2026-10-19 | Tiden loggas i klump, utan koppling till projekt eller steg (BO-ZEUS-01). |

Ingen kapacitet står på VERIFIERAT I DRIFT. Det beror inte på att inget fungerar, utan på att inget verkligt resultat ännu är dokumenterat i repot med bevis. Kapaciteter som har fungerat i produktion (till exempel idékort från uppladdade filer) lyfts när beviset skrivs in här.

## Ändringslogg

En rad per nivåändring. Från "–" betyder första registrering. En nedgradering kräver en motivering som börjar med "Nedgradering:".

| Datum | # | Från | Till | Motivering |
|---|---|---|---|---|
| 2026-10-19 | 1 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 2 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 3 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 4 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 5 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 6 | – | BESKRIVET | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 7 | – | TESTAT LOKALT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 8 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 9 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 10 | – | BESKRIVET | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 11 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 12 | – | BESKRIVET | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 13 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 14 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 15 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 16 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
| 2026-10-19 | 17 | – | I DRIFT | Första registrering (BO-ZEUS-00). |
