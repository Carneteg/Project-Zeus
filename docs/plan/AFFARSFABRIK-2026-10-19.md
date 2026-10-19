# Affärsfabriken: målbild, nuläge och byggordning (2026-10-19)

Tobias tillägg 2026-10-19 till målbilden och gap-analysen, via ChatGPT, samordnat mot aktuell kod. Underlaget är en kodkartläggning av repot på grenen `claude/kommandobrygga-ux`, plus `supabase/migrations/STATUS.json` för vad som är i drift. Inget projektinnehåll är läst.

Dokumentet är prioriteringsunderlag. Det godkänner inte produktionsändringar, ny budget eller molnaktivering.

## 1. Målbild

Zeus ska självständigt kunna driva flera olika digitala affärer parallellt, med minimal ägartid. Målet är minimal ägartid, inte automation för automationens skull. Det som optimeras är total ägartid, kostnad, kvalitet och ledtid.

Manuellt arbete är tillåtet när Tobias uttryckligen beslutar det. Då är det ett synligt, versionerat projektbeslut, inte ett dolt misslyckande.

### Förslag till definition av uppnått mål (Tobias)

- Minst 3 olika affärer i verklig drift.
- Molnkörning utan lokal dator för de automatiska stegen.
- Minst 90 % av rutinuppdragen hanteras automatiskt, eller är manuellt godkända med mätt tidsåtgång.
- Högst ett oförutsett tekniskt ingripande per projekt och månad.
- Tobias lägger totalt högst 5 timmar i veckan.
- Minst 99 % av produktleveranserna efter köp är korrekta.
- Alla kostnader är kopplade till ett projekt.
- Varje projekt har en verifierad lönsamhetsrapport.
- Varje affärsmall har en verifierad återställning.
- Manuella återkommande steg syns med tid, ansvar och automationsbeslut.

## 2. Mognad, kontrollerad mot koden

Tobias siffror är prioriteringsindikatorer, inte en kodräkning. Kolumnen "Kod" sammanfattar vad som finns.

- **I drift:** migrationen är körd i produktion (033–121; 039, 122 och 123 är inte i drift).
- **Ej i drift:** byggt men inte driftsatt.

| Förmåga | Tobias | Kod (bevis) | Bedömning |
|---|---|---|---|
| Idéintag | 75 | I drift: text och fil till idékort (073, 110, 121) och veckobevakning (075). Ägarknapparna i 122 är inte i drift. | 75 |
| Analys | 65 | I drift: rådet (049) och Styrelsen (073). Tomma modellsvar stoppar kedjan; åtgärden ligger i #36 och 122, som inte är i drift. | 60 tills #36 och 122 är i drift |
| Budget och mandat | 80 | I drift: `zeus_projektmandat` (073, 077, 118), grindar (055, 057, 059, 081, 093, 114). Mandatet är ett paket och saknar läge per förmåga och steg. | 75 |
| System- och leveransplan | 40 | Systemkartan (123) är inte i drift och bara information. Beroenden mellan uppdrag finns i drift (116). Ingen strukturerad leveransplan. | 25 i drift, 40 efter 123 |
| Enkla webbprodukter | 45 | I drift: `projekt.py`, kvitton (061), mutation, granskning, röktest och checkpoints. **Kräver PC:n** (lokalt repo). | 40 |
| Olika produkttyper | 25 | Bara en typ: statisk sida plus Stripe-betallänk till engångspris (083). Inga mallar. | 10 |
| Helt i molnet | 20 | `EXECUTION_APPROVED = False` på main. Molnet körs bara manuellt (`workflow_dispatch`). Molnet har ingen byggförmåga. Scheman och Edge Functions ligger däremot redan i molnet. | 15 |
| Publicering | 50 | I drift: Vercel (081), efterkontroll (103) och git-återställning (107). Bara statiska sidor. | 50 |
| Betalning | 55 | I drift: betallänkar, signerad webhook, intäktsbokning, återbetalningar och tvister (083, 089, 091). Ingen checkout per kund och ingen prenumeration. | 45 |
| Produktleverans efter köp | 25 | Saknas. Webhooken bokar bara intäkt. Ingen kund-, order- eller leveranstabell. | 5 |
| Organisk marknadsföring | 25 | Ett marknadsuppdrag i veckan om mandatet tillåter det (081). Ingen social integration och ingen SEO-mätning. | 15 |
| Annonser | 15 | Bokning inom budget (083). Inga köp mot annonsplattformar. | 10 |
| Leads och kundhantering | 20 | I drift: utskick via Instantly med svar och avregistrering (077, 079). Inget CRM och ingen support. | 20 |
| Lönsamhetsmätning | 45 | I drift: `zeus_manad_netto` (040) och `zeus_projekt_drift` (081, 120). Annons- och verktygskostnader bokas inte automatiskt. | 45 |
| Autonom förbättring | 20 | I drift men i skuggläge: utfall (103), lärdomar och förslag (105) samt mutation (119). Inga experiment på produkterna. | 20 |
| Flera affärer parallellt | 25 | Arbetsytor och isolering finns (033, 081), men exekveringen är seriell med en exekverare och lås (042, 095). | 20 |
| Minimal ägartid | 20 | I drift: tidslogg och veckosumma (040), grinden 300 min/vecka, beslutskö och veckorapporter. Tiden loggas i klump, utan koppling till projekt eller moment. | 20 |

**Slutsats:** helheten ligger nära Tobias 35–40 %, med en skev profil. Styrning, budget och mandat, analys och intag är starka. Kundkedjan är svagast: produkttyper, leverans efter köp och distribution. Molnet är den andra stora flaskhalsen, eftersom allt bygge kräver PC:n.

## 3. Utförandeläge: vad som stöds och vad som saknas

**Stöds i dag:**
- `zeus_projektmandat.mandat[]` fungerar som ett grovt läge per förmåga, för publicera, organiskt, annonser och salja. Det som inte finns i listan är blockerat.
- `zeus_mandatregler` och `zeus_beslutslogg` (093) avgör när något får gå automatiskt.
- `agent_approvals` (095) har hash, deadline och parkering.
- `zeus_eskaleringar` (061) har fråga och svar, men är bunden till en beställning.
- `zeus_tidslogg` (040) har minuter och fritext.

**Saknas:** ett begrepp för manuella moment, ansvarig, instruktion, verifiering och tid per moment. Det finns heller ingen andel automatiskt/manuellt/blockerat per projekt.

**Gjort nu på grenen** (123 är inte i drift, så kartan kunde ändras utan migrationsskuld):
- Varje komponent i systemkartan har ett obligatoriskt förslag på utförandeläge: `utforande` = `automatiskt`, `manuellt` eller `blockerat`.
- `manuell` kräver `manuellt_varfor`, det vill säga vad, varför och hur ofta.
- Databasen nekar att något som `saknas` märks `automatiskt`.
- Kommandobryggan visar andelarna, till exempel "1 av 3 automatiskt · 1 manuellt (förslag) · 1 blockerat".
- Projektet visas aldrig som självständigt så länge något är manuellt eller blockerat.
- **Kartan bär bara förslag.** Ett manuellt moment blir *godkänt* först genom ett ägarbeslut (se 4), och räknas som blockerat tills dess.
- Testat lokalt: selftest 4/4, klienttest och agentens verktygsschema.

## 4. Datakontrakt som saknas (förslag, inte byggt)

Ordningen är den rekommenderade byggordningen. Varje rad är en egen migration med torrkörning och Tobias klick.

### 1. Arbetsmoment och utförandebeslut (124)

**`zeus_arbetsmoment`**, ett moment per projekt och förmåga eller kartkomponent:

| Fält | Innehåll |
|---|---|
| `project_id`, `komponent_id`, `forma` | Vilket projekt och vilken förmåga momentet gäller. |
| `lage` | `automatiskt` / `manuellt_godkant` / `blockerat`. Startvärdet är `blockerat`. |
| `version`, `beslut_id` | Versionerat. Ägarbeslutet loggas i `zeus_beslutslogg`. |
| `vad`, `varfor_manuellt`, `instruktion` | `instruktion` är en jsonb-checklista. |
| `ansvarig` | Tobias eller en utsedd person. |
| `senast`, `blockerar` | Deadline, och vilka uppdrag eller moment som väntar. |
| `aterkommande` | Engång eller återkommande, plus frekvens. |
| `uppskattad_min` | Uppskattad arbetstid. |
| `verifiering` | Hur resultatet prövas och registreras. |
| `automation_troskel_min_manad` | Gräns för när automation bör föreslås. |
| `manuell_kostnad_sek_tim`, `automation_kostnad_sek` | Kostnad för manuellt arbete jämfört med automation. |

**`zeus_arbetsmoment_utforanden`**, kvittensen: `moment_id`, `utford_av`, `faktisk_min`, `resultat`, `bevis` (länk eller kvitto), `verifierad_at` och `verifierad_hur`.

**Grindar i databasen:**
- Agenten får bara föreslå. Endast `zeus_arbetsmoment_besluta` (ägaren) sätter `manuellt_godkant` eller byter läge.
- `automatiskt` kräver en verifierad förmåga (punkt 2).
- `agent_tasks.vantar_pa` (116) utökas så att ett uppdrag kan vänta på ett kvitterat och verifierat moment. Då kan beroenden fortsätta när det manuella arbetet är klart.

**Vyer:**
- `zeus_projekt_autonomi` visar andelar per läge.
- Kvittensernas `faktisk_min` matas in i `zeus_agartid_vecka`.
- `zeus_automationskandidater` visar återkommande manuella minuter över fyra veckor mot tröskeln. Därifrån skapas ett förslag i `zeus_forbattringsforslag` (105) med byggkostnad och återbetalningstid. Budget tilldelas aldrig automatiskt.

### 2. Kapacitetsregister (125)

Förmåga per projekt i tre nivåer: konfigurerad, testad och verifierad i drift. En sparad nyckel är inte detsamma som en anslutning som fungerar, och det är inte heller detsamma som att Zeus kan leverera produkten. Systemkartans `finns` ska peka hit i stället för på fritext.

### 3. Leveransplan (126)

Kartans komponenter kopplas till steg med beroenden, acceptanskriterier (118), budget och utförandeläge. Varje steg blir ett `agent_tasks` med `vantar_pa`. Frontend kan byggas innan betalningen finns, men produkten märks inte köpbar.

### 4. Affärsmall (127)

| Fält | Innehåll |
|---|---|
| `typ` | nedladdning, abonnemang, AI-verktyg, rapport, lead eller innehåll. |
| `leveransmekanik` | Hur produkten levereras efter köp. |
| `krav` | Förmågor i kapacitetsregistret. |
| `aterstallningstest` | Datum för senast verifierade återställning. |

Ett projekt instansierar en mall.

### 5. Kund, order och leverans (128)

Kund (minsta möjliga persondata), order per Stripe checkout-session och leverans med idempotensnyckel. Webhooken skapar ordern. Leveransen sker exakt en gång och kan kontrolleras i efterhand. Detta mäter kravet på 99 % korrekta leveranser.

### 6. Kanaler och experiment (129)

Distributionskanal per projekt, experiment med mål, budget och period samt mått i kedjan besök → köpklick → köp → leverans → användning. Besök och köpklick finns redan (091).

### 7. Parallell exekvering

Låset flyttas från en global exekverare till lås per projekt och resurs, med flera molnexekverare. Det är ingen ny tabell, men det kräver en ändring av 042/095.

### 8. Målvy

`zeus_malbild_status` räknar definitionen i avsnitt 1: antal affärer i drift, andel automatiskt eller manuellt godkänt, ingripanden, ägartid, leveransprocent, kostnader med projektkoppling och verifierade återställningar.

## 5. Byggordning mot en reproducerbar affärsfabrik

En affärsmall, ett komplett kundflöde, två kanaler och en förbättringsloop först. Därefter fler mallar och projekt.

0. **Merga det som finns.** #36, #39 (innehåller #37 och #38) och driftsättning av 122 och 123.
   - 122 lägger till radering och kräver torrkörning, visad SQL och Tobias uttryckliga produktionsgodkännande.
1. **Arbetsmoment och utförandebeslut (124).** Det kommer först eftersom det är billigt, gör alla senare steg ärliga och låter manuella engångssteg (konto, domän, avtal) låsa upp den första affären utan att projektet felaktigt visas som självständigt.
2. **Molnmotorn (byggspår 1).**
   - Det godkända manuella molnprovet: #35 plus `docs/cloud/TESTKORNING-2026-10-19.md`. Kräver Tobias ja.
   - Sedan händelsestart från kön med lås, timeout, kostnadstak och checkpoints.
   - Sedan byggförmågan i en isolerad molnmiljö.
   - Bevis: ett bygge från rent läge med PC:n avstängd.
3. **Kapacitetsregister (125) och leveransplan (126).** Systemkartan kopplas till verifierade förmågor och körbara steg.
4. **Första affärsmallen: digital nedladdning (127 + 128).**
   - Varför: den bygger på det som redan fungerar (statisk sida, publicering, Stripe, webhook) och har den enklaste leveransmekaniken: en tidsbegränsad länk per checkout-session, idempotent.
   - Bevis: testköp → rätt fil → kvitto → intäkt → lönsamhetsrapport, samt en verifierad återställning av mallen.
5. **Två distributionskanaler (129).**
   - Organiskt innehåll och SEO på sajten (delvis finns, 081).
   - Utskick via Instantly (finns, 077/079), med manuellt godkänd första kvalitetsgranskning.
   - Annonser kommer först efter dessa två, eftersom köpet hos plattformarna saknas helt.
6. **Förbättringsloop.** Mål och budget → experiment → beteende och köp → resultat → nästa åtgärd inom mandatet. Skuggläget i 105 lyfts per regel med Tobias beslut.
7. **Fler mallar och parallell exekvering.** Abonnemang eller rapporttjänst som nummer två, lås per projekt och flera exekverare. Det tredje projektet startas när ägartiden mäts under målet.

## 6. Ansvar och beslut

- **Zeus gör inom mandatet:** research, exekvering, omförsök, rapportering och rutinmässig support.
- **Tobias beslutar:** riktning, budgethöjning, nya externa åtaganden, större förändringar, manuellt utförandeläge och projektstopp.
- Zeus föreslår automation när tröskeln passeras, men tilldelar aldrig budget och byter aldrig läge själv.
- Målet för ägartid är en samlad beslutsstund i veckan plus verkliga undantag.
