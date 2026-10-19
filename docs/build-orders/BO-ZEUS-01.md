# BO-ZEUS-01: Gemensam processmodell och manuellt arbete

**Status:** PÅGÅR. Se [INDEX](INDEX.md).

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

**Nästa steg, migration 124 (förslag):**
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
- **Inte påbörjat:** 124, beslut, kvittens och tidssummor.
- **Blockerare:** datakontraktet för 124 är inte godkänt.
- **Nästa ägarbeslut:** godkänna datakontraktet för 124.
