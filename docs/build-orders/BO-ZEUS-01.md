# BO-ZEUS-01: Gemensam processmodell och manuellt arbete

**Status:** TESTAD LOKALT. Se [INDEX](INDEX.md).

## Mål

Varje nödvändigt steg i ett projekt har ett av tre utförandelägen:
- **AUTOMATISKT**: Zeus utför steget inom budget och mandat.
- **MANUELLT GODKÄNT**: Tobias har beslutat att en person gör steget enligt instruktion.
- **BLOCKERAT**: varken automation eller en godkänd manuell väg finns.

Manuellt arbete är ett synligt, versionerat beslut och aldrig ett dolt misslyckande. Målet är högsta affärsnytta per ägartimme.

## Omfattning

1. Ett datakontrakt för leveranssteg med fälten: utförandeläge, ansvarig, orsak, beroenden, deadline, uppskattad och faktisk tid, engång eller återkommande, verifieringsmetod, konsekvens vid blockering, automationskostnad samt tröskel och återbetalningstid.
2. Ägarbeslut för byte till MANUELLT GODKÄNT. Zeus får föreslå men aldrig byta läge själv.
3. Kvittering och verifiering av ett manuellt steg. Beroende steg fortsätter först efter verifieringen.
4. Systemkartan och projektvyn visar antal och andel automatiska, manuella och blockerade steg.
5. Återkommande manuell tid summeras per projekt och för hela portföljen. Över tröskeln skapas ett automationsförslag med byggkostnad och återbetalningstid. Ingen budget tilldelas automatiskt.
6. Pågående migration 123 och systemkartan anpassas. Ingen separat modell byggs.

## Beroenden

BO-ZEUS-00 för styrdokumenten. Steg 1–3 bygger på 123 (systemkartan), som finns i #39.

## Data- och API-kontrakt

**Gjort i #39, migration 123 (i drift 2026-10-19):**
- Varje kartkomponent bär `utforande` (`automatiskt` | `manuellt` | `blockerat`), alltså Zeus förslag.
- `manuellt` kräver `manuellt_varfor`.
- Det som saknas kan aldrig vara automatiskt.

**Migration 124 (#42, i drift 2026-10-19). Kontraktet som det godkändes:**
- **`zeus_leveranssteg`:**
  - `id`, `project_id`, `komponent_id` (pekar på kartan), `titel`;
  - `lage` (`automatiskt` | `manuellt_godkant` | `blockerat`, startvärde `blockerat`), `lage_version`, `beslut_id`;
  - `ansvarig`, `orsak`, `instruktion` (jsonb-checklista), `verifiering`, `senast`;
  - `aterkommande` (engång eller frekvens), `uppskattad_min`, `konsekvens_blockerad`;
  - `automation_kostnad_sek`, `troskel_min_manad`.
- **`zeus_leveranssteg_beroenden`:** `steg_id`, `vantar_pa_steg`, plus kopplingen till `agent_tasks.vantar_pa` (116) så att ett uppdrag kan vänta på ett steg.
- **`zeus_leveranssteg_lagen`:** historik som bara kan utökas, med `steg_id`, `fran`, `till`, `version`, `beslutat_av`, `motivering` och `created_at`. Ett lägesbyte raderar aldrig historik.
- **`zeus_leveranssteg_kvitton`:** `steg_id`, `utford_av`, `faktisk_min`, `resultat`, `bevis`, `verifierad_at` och `verifierad_hur`.
- **RPC:er:**
  - `zeus_leveranssteg_foresla` (agenten, får bara föreslå);
  - `zeus_leveranssteg_besluta` (bara ägaren, loggas i `zeus_beslutslogg`);
  - `zeus_leveranssteg_kvittera`;
  - `zeus_leveranssteg_verifiera`.
- **Vyer:**
  - `zeus_projekt_utforande`: antal och andel per läge;
  - `zeus_manuell_tid`: per projekt och portfölj; kvitton matas in i `zeus_agartid_vecka`;
  - `zeus_automationskandidater`: över tröskeln, skapar förslag i `zeus_forbattringsforslag` (105).

**Så byggdes 124, och där det avviker från förslaget ovan:**
- **Ägarbesluten loggas i `zeus_leveranssteg_lagen`, inte i `zeus_beslutslogg`.** Beslutsloggen (093) gäller mandatregler och har egna obligatoriska fält och en egen spärr. Lägeshistoriken kan bara utökas och bär från, till, version, `beslutat_av` och motivering.
- **Beslut kräver aktuell version.** Varje steg har `version`, som höjs vid varje ändring, även av agentens förslag. `zeus_leveranssteg_besluta` kräver den version ägaren läste, så ett förslag som kom efter att ägaren läste steget gör beslutet ogiltigt. Varje ägarbeslut är en ny `lage_version`.
- **Separata förslag efter ägarens beslut (Codex-granskningen).** När ägaren väl har beslutat om ett steg ändrar agentens nya förslag aldrig det beslutade underlaget: instruktion, ansvarig, verifiering och beroenden. Förslaget sparas i `forslag_detaljer` och `forslag_vantar_pa` och gäller först när ägaren antar det (`p_anta_forslag`). Det ger en ny ägarversion och en rad i historiken där `antog_forslag` är sant.
- **Komplettering i Kommandobryggan.** Ägaren kan fylla i ett ofullständigt förslag i ett synligt formulär (ansvarig, instruktion, tid, hur ofta och verifiering) och godkänna det manuella arbetet i samma beslut.
- **Återkommande arbete.** `zeus_leveranssteg_ny_period` öppnar nästa period när den aktuella är klar. Funktionen tar periodens nummer och är idempotent. Kvitton bär sin period, och tidigare kvitton och beslut står kvar. Ett beroende är uppfyllt när steget det pekar på har blivit klart minst en gång (`forsta_klar_at`), så en ny period blockerar aldrig steg eller uppdrag som redan har kunnat fortsätta.
- **Faktisk tid.** `zeus_manuell_tid` summerar alla kvitton oavsett vilket läge steget har i dag. Den planerade återkommande tiden gäller steg som i dag är manuellt godkända.
- **Automatiska steg.** `zeus_leveranssteg_koppla_uppdrag` kopplar ett projektuppdrag till stegets aktuella period. Projektuppdrag skapar bara databasen, inom mandatet. Kopplingen görs av ägaren i Kommandobryggan eller av workern (service_role), aldrig av ett agentargument, och kräver samma projekt. Ett nytt uppdrag kan bara ersätta ett som har misslyckats eller avbrutits. Verifieringen kräver att periodens uppdrag är slutfört, och Kommandobryggan visar Verifiera först då.
- **Agenten byter aldrig läge, inte heller till blockerat.** Agenten föreslår med `zeus_leveranssteg_foresla`, och ett nytt steg börjar alltid som blockerat. Även automatiskt kräver ägarens beslut tills kapacitetsregistret blir data.
- **Bara ägaren kvitterar.** Kvittot får `ansvarig` som utförare, och tiden förs in i `zeus_tidslogg`, alltså i `zeus_agartid_vecka`.
- **Verifiering görs av ägaren eller agenten.** Ett manuellt steg verifieras mot sitt senaste kvitto. Ett automatiskt steg är klart först när dess uppdrag är slutfört. Ett underkänt steg öppnas igen.
- **Uppdrag kan vänta på steg.** `agent_tasks.vantar_pa_steg` är en ny kolumn, och `zeus_uppdrag_vantar` (116) räknar nu med den. `claim_next_task_ws` är oförändrad.
- **Återbetalningstid redovisas som kostnad per sparad ägartimme.** Det finns inget värde per ägartimme i systemet, så `zeus_automationskandidater` visar kostnad per sparad ägartimme första året. Standardtröskeln är 60 minuter i månaden när steget saknar egen tröskel.
- **Automationsförslagen skrivs till `zeus_forbattringsforslag` (105)** med `kraver_agare` och samma signatur per steg. Ingen budget tilldelas och inget mandat ändras.
- **Agentens verktyg `leveranssteg_foresla`** finns bara i ett kartuppdrag, efter `systemkarta_spara`. Workern sätter projektet från uppdraget, och fält utanför kontraktet tas bort.
- **Kommandobryggan** visar stegen under systemkartan i den godkända idén: andelar, manuell tid, Zeus förslag och beroenden. Där finns knapparna Godkänn manuellt arbete, Sätt automatiskt, Blockera, Kvittera, Verifiera och Underkänn.

## Säkerhetsgrindar

- Databasen nekar att någon annan än ägaren sätter `manuellt_godkant`.
- `automatiskt` kräver en verifierad förmåga, som kopplas in när kapacitetsregistret blir data (en senare del).
- Ingen DELETE på steg eller lägeshistorik.
- Inga budget- eller mandatändringar.

## Tester

- Selftest i Postgres:
  - ett testprojekt med ett steg av varje typ;
  - beslut, kvittens och verifiering avblockerar nästa steg;
  - agenten kan inte godkänna;
  - historiken finns kvar efter två lägesbyten.
- Klienttest: andelar, och att projektet aldrig visas som självständigt när det har manuella eller blockerade steg.
- Webbläsarresa: beslut, kvittens och avblockering.

## Exitkriterier

- Testprojektet har ett steg av varje typ.
- Ett manuellt steg kan beslutas, kvitteras och verifieras, och nästa steg avblockeras då.
- Projektet visas aldrig som helt autonomt när manuella steg finns.
- Ingen data eller manuell historik försvinner vid lägesbyte.

## Rollback

124 lägger bara till tabeller, vyer och funktioner. Rollback är en migration som tar bort funktionerna och sätter tabellerna i skrivskydd. Tabellerna droppas inte, eftersom det vore destruktivt och skulle kräva SQL-villkoret.

## Ägaråtgärder

- Godkänna datakontraktet ovan innan 124 skrivs.
- Godkänna produktionskörningen av 124: torrkörning, sedan ditt klick.

## Demonstrationsscenario

Projektet "Testprodukt" har tre steg:
- Sidan byggs: AUTOMATISKT.
- Stripe-kontot skapas: Zeus föreslår manuellt, och Tobias godkänner MANUELLT GODKÄNT med en checklista och 15 minuter uppskattad tid.
- Nyhetsbrevet: BLOCKERAT.

Tobias kvitterar Stripe-steget efter 12 minuter. Verifieringen kontrollerar att kontot finns, och byggsteget som väntade på det startar. Projektvyn visar 1 automatiskt, 1 manuellt godkänt och 1 blockerat, och projektet visas inte som självständigt.

## Leveranskvitto

Selftestets utfall i produktion, en skärmbild av projektvyn med andelarna, samt raderna i `zeus_leveranssteg_lagen` och `zeus_leveranssteg_kvitton` för demoprojektet.

## Nuläge (2026-10-19)

- **Implementerat och testat lokalt (#39):**
  - utförandeförslag per kartkomponent;
  - databasregler;
  - andelar i systemkartan;
  - spärren mot "självständig".
- **I drift (2026-10-19):** 123, alltså systemkartan med utförandeförslag per komponent och databasreglerna. Klientdelen (andelar och spärren mot "självständig") publiceras från main.
  - Torrkörd i produktion med 4/4 ok och rullad tillbaka, sedan installerad med `apply_migration` som `systemkarta_123` (version 20261019071730), efter Tobias uttryckliga ja.
  - Den lagrade SQL-texten har samma sha256 som filen på main (`7401fc4b…40ac8e`). Självtestet efter installationen ger 4/4.
- **Verifierat i drift:** inget. Ingen karta har ritats för ett riktigt projekt än.
- **Implementerat och testat lokalt (PR:en för BO-ZEUS-01):** 124 med leveranssteg, beroenden, versionerade ägarbeslut, kvitton, verifiering, tidssummor och automationsförslag, agentens verktyg och vyn i Kommandobryggan.
  - `zeus_selftest_leveranssteg` ger 8/8 efter Codex-granskningen. Mutationsprov visar att testet fallerar när något av följande försvagas:
    - ägarkontrollen;
    - stegberoendet;
    - de separata förslagen;
    - projektkontrollen vid koppling;
    - periodens idempotens;
    - att ett beroende räknas som uppfyllt efter första färdigställandet;
    - kravet på slutfört uppdrag;
    - att faktisk tid räknas oavsett läge.
  - Klienttestet `sites-admin/test-leveranssteg.cjs` och två webbläsarresor i `tests/test_resa_ide.py` är gröna. Den första prövar beslut, kvittens, verifiering och avblockering. Den andra prövar komplettering, att anta ett förslag, ny period samt koppling och verifiering av ett automatiskt steg.
- **I drift (2026-10-19):** 124 från #42 (main 1c05304).
  - Codex torrkörde med `apply_migration` i ett yttre block som rullades tillbaka och fick 8/8. Efter Tobias uttryckliga godkännande installerade Codex `leveranssteg_124` (version 20261019082522).
  - Claudes oberoende kontroll: den lagrade SQL-texten har samma sha256 som filen på main (`e38e0a15…0c8f`), och det finns bara en post för 124. Självtesten ger leveranssteg 8/8, systemkarta 4/4, ägarbeslut 3/3, idé från fil 6/6 och uppdragsberoenden 4/4.
  - Säkerhetsrapporten är inte helt grön. Antalet SECURITY DEFINER-funktioner som inloggade kan anropa ökade från 60 till 69.
    - Sex av de nio nya prövar ägaren eller workern: `besluta` och `kvittera` prövar `is_admin()`, medan `verifiera`, `koppla_uppdrag`, `ny_period` och `automationsforslag` prövar `is_admin()` eller service_role.
    - Tre läshjälpare saknar egen ägarvakt: `redo`, `agarbeslutat` och `periodens_uppdrag`. De läser förbi RLS, så en inloggad användare som inte är ägaren och som känner till ett stegs id kan få ett ja/nej eller ett uppdrags-id tillbaka. Rättat genom 125, se nästa punkt.
- **I drift (2026-10-19):** 125 från #45 (main e1bc32a), som gör de tre läshjälparna till SECURITY INVOKER och tar bort service_roles direkta anropsrätt.
  - Codex granskade PR:en (review 5570224885). Codex gjorde också en egen torrkörning som rullades tillbaka och gav 6/6 och 8/8, och installerade sedan `leveranssteg_lasare_invoker_125` (version 20261019102938).
  - Claudes oberoende kontroll:
    - den lagrade SQL-texten har samma sha256 som filen på main (`35d79a71…7147`);
    - de tre hjälparna är inte längre SECURITY DEFINER;
    - service_role och anon saknar anropsrätt, medan authenticated har den (vyerna);
    - självtesten ger invoker 6/6, leveranssteg 8/8, rättigheter 72/72, vyrättigheter 2/2, systemkarta 4/4 och uppdragsberoenden 4/4;
    - inga testrader finns kvar.
  - Säkerhetsrapporten visar 66 inloggat anropbara SECURITY DEFINER-funktioner, mot 69 före 125, och ingen av de tre finns med. Två befintliga fynd kvarstår oförändrade: fyra tabeller med RLS men utan policy (INFO) och avstängt skydd mot läckta lösenord.
- **Implementerat och testat lokalt (130, inte i drift):** workern kopplar och verifierar automatiska steg genom samma kontrollerade verifiering som ägaren använder.
  - Agenten har två nya verktyg i projektuppdrag. `projekt_steg_lista` läser projektets steg via `zeus_leveranssteg_for_uppdrag`, bara metadata. `projekt_steg_koppla` kopplar uppdraget via `zeus_leveranssteg_koppla_uppdrag`, som nu sparar ägarens lägesversion i kopplingen.
  - När ett projektuppdrag slutförs, och var femte minut, anropar workern `zeus_leveranssteg_verifiera_vantande`. Den låter varje kopplat steg gå genom `zeus_leveranssteg_verifiera`, och det finns ingen annan väg som sätter ett automatiskt steg klart.
  - `verifiera` har fått två spärrar för automatiska steg, och de gäller både ägaren och workern. Stegen det väntar på ska vara klara, och kopplingen ska vara gjord under ägarens aktuella beslut.
  - Varje försök sparas i `zeus_leveranssteg_verifieringar` med antal försök, senaste fel och nästa försök (1, 2, 4 … högst 60 minuter). Ett steg som väntar på ett annat, eller ett tillfälligt fel, blir därför klart senare i stället för att fastna.
  - Uppdrag med `vantar_pa_steg` blir hämtbara när steget har verifierats.
  - Självtestet `zeus_selftest_leveranssteg_auto` ger 7/7 och prövar:
    - väntande föregångare;
    - ägarbeslut som ändrats efter kopplingen;
    - läge och period som bytts under körningen;
    - avblockering av väntande uppdrag;
    - idempotens och återförsök.
- **Verifierat i drift:** inget. Ett riktigt projekt där steg föreslås, beslutas, kvitteras och verifieras i Kommandobryggan saknas fortfarande. Koppling av uppdrag görs av ägaren tills workern kan göra det.
- **Blockerare:** prov med ett riktigt projekt.
- **Nästa ägarbeslut:** göra provet med det första riktiga projektet.
