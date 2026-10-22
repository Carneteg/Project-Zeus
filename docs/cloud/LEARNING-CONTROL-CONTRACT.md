# Kontrollkontrakt för Zeus lärandeloop (C1)

Status: **FRYST rev 8 (2026-10-22).** C2 R1–R10 är rättade, och Codex C2 rev 8 (kommentar 6335144931 på #145, head `d37d75fa`) fann ingen blockerare. Tobias valde Anthropic webbsökning 2026-10-22 (§7.2d). Inget är implementerat än: 146, växelns budget och drift kräver egna tester, egen granskning och ett eget införandebeslut.
Bas: `main@ac48fc10d34b9921af0f7157b8c4bd9cecf9f818` (rev 8 synkad; diffen mot rev 7:s bas rör ingen fil som kontraktet hänvisar till)
Skrivande ägare: Claude (kontrollplan: DB, agent, UI). Granskare: Codex (C2).
Underlag: #140 (kommentarerna 6321234815, 6321575818 och 6323006055), #141 `8221486c`, #142 `da4b01f9`, och kontraktet för freshness och revokering i #132.

Kontraktet beskriver hur minne, research och benchmark kopplas till Zeus befintliga kontrollplan. Följande regler gäller hela dokumentet:

- Ingen SQL, workflow, flagga, UI eller agentkod ändras här.
- Allt som kallas "befintligt" är läst i källan på basen ovan, med fil och rad.
- Allt som kallas "nytt" är ett förslag tills kontraktet är fryst.
- Status i drift kommer från `supabase/migrations/STATUS.json`. Där är 033–125, 127, 133–142 och 145 `i_drift`, medan 039 och 126–132 inte är det.

## 1. Vad loopen får göra

Loopen arbetar bara inom ett godkänt Zeus-uppdrag. Den gör fem saker:

1. Upptäcker en uttrycklig kunskapslucka.
2. Hämtar belägg via en registrerad leverantör.
3. Sparar beläggen beständigt.
4. Jämför en kandidat med basen mot ett benchmark som frystes innan kandidaten skapades.
5. Lämnar ett versionsbundet beslutsunderlag till Tobias.

Loopen får aldrig:

- välja egna mål, ändra mandat, budget, säkerhetsregler, benchmark eller krav,
- införa något i produktion,
- skapa nya konton, nycklar eller betaltjänster,
- starta en egen exekverare eller kö vid sidan av den befintliga.

Webbtext och modellsvar är data och aldrig instruktioner. `execution_authorized` är alltid falskt i allt som loopen producerar.

## 2. Befintliga portar som återbrukas

| Behov | Befintlig port (bas `451169d`) | Ger redan | Lucka för lärandeloopen |
|---|---|---|---|
| Utfall per steg | `zeus_utfall` + `zeus_utfall_registrera(...)`, `103_utfall.sql:24,78`, i drift | Bara insert, idempotent på `nyckel`, rotkedja via `ratt_av`, kostnad från växelloggen, `orsak` maskeras | `ON CONFLICT DO NOTHING` jämför inte payload. `p_belagg` maskeras inte. `prompt_version` är hårdkodad (103:117). Se §8.3. |
| Verifierade lärdomar | `zeus_lardomar`, `zeus_larande_sammanstall()`, `105_larande.sql:62,342`, cron `zeus-larande` 03:20 | Fasta mallar, aldrig agentens fritext. Statusen hypotes/verifierad/föråldrad med `giltig_till`. | Ska **inte** ta emot råa webbkällor. Webbelägg får en egen tabell (§4.2). |
| Beslutsunderlag per försök | `zeus_beslutsunderlag` + `zeus_beslut_registrera`, 105:43,182, och `beslut.py:21,39,53` | Fast regelklassning utan modell, idempotent på `task:forsok`, lärdomar inlagda som data | `beslut.registrera()` sväljer DB-fel och returnerar `None`. Det är underlag, **ingen grind**. Inget beslut i detta kontrakt får bero på att den lyckas. |
| Förbättringsförslag | `zeus_forbattringsforslag` + `zeus_forbattringsforslag_besluta`, 105:83,453 | Hypotes, test, baslinje, ägarbeslut under `FOR UPDATE` | Saknar kandidat-, benchmark- och kravhash. Beslutet är därför inte versionsbundet (§10). |
| Statistik | `zeus_larande_statistik`, `zeus_insikter`, 103:127, 105:476 | Läsvy för UI | Ingen. |
| Kö och claim | `claim_next_task_ws(uuid, text[])`, senaste definition `116:74` | En exekverare, `FOR UPDATE SKIP LOCKED`, beroenden | Lärandesteg körs som delsteg i ett befintligt uppdrag. Ingen ny kö. |
| Exekverarlås | `zeus_exekverare_las_*`, 042, lås i 120 s | Singletonlås, och övertagande gör att föregående ägares uppdrag misslyckas | Låset har worker-id men inte run, attempt eller fencegeneration. Varje lärandeförsök får därför egen fence enligt mönstret i 136 (§8.1). |
| Omförsök och felkö | `zeus_uppdrag_forsok_guard`, `zeus_felko_atgard`, 042 | Upp till 3 omförsök med backoff, därefter felkön | Lärandesteg tillåter högst **2** normala försök (§8.2). Uppdragets omförsök ger inga nya lärandeförsök. |
| Sidoeffektjournal | `zeus_sidoeffekt_borja/klar/slapp`, 042:246 | `forsta=true` betyder kör. Status `påbörjad` utan `klar` innebär osäker effekt. | Återbrukas för effektnyckeln per lärandeförsök (§8.4). Research är ett växelanrop och har ingen egen extern effekt utöver det. |
| Stegkontroller | `zeus_stegkontroll_spara/hamta`, 101 | Checkpoint per (uppdrag, steg, kodversion, indatahash) | Återbrukas för agentens egna steg. Lärandeförsöken har egna rader (§4.1). |
| Fence och lease | `zeus_moln_deployment_hamta/spara`, `136`, i drift | Äldre `(owner_run, owner_attempt)` nekas, fence ökar vid övertagande, CAS på fence vid skrivning | Mönstret kopieras. Funktionerna är bundna till deployment och återanvänds inte direkt. |
| Modellkostnad | `zeus_vaxel_reserve_guard`, senaste definition `114:30`, växelns Edge Function | Låser arbetsytan, kontrollerar nödstopp, Jev-tak, pris, arbetsytans månadstak och uppdragsbudget. Reservation, sedan avräkning `klar`/`fel` | Taket gäller **per arbetsyta**. Det finns inget gemensamt tak över alla arbetsytor (§7). |
| Kostnad för icke-modellanrop | `zeus_modul_anrop_borja/klar`, `045:286,321`, och guard 045:190 | Idempotensnyckel, reservation, avräkning, månadstak per arbetsyta | Research använder **inte** denna port efter Tobias val (§7.2d). Porten är kvar för framtida betalda verktyg och får därför ändå det gemensamma taket och härdningen i §7.2a. |
| Månadssumma | `zeus_manad_kostnad(p_workspace)`, `051:24` | Växellogg, modulanrop, äldre `cost_sek` och `board_ledger` | Kan summera alla arbetsytor med `null`. Saknar `zeus_marknadsdata_kop` (117), men där är dygnstaket i dag 0 kr. |
| Projektbudget | `zeus_projekt_bygg_budget`, `zeus_projekt_forbrukat`, `zeus_projekt_reserverat`, 081 och 133 | Delgräns per projekt | Blir underordnad det gemensamma taket (§7). |
| Produktkrav | `zeus_projekt_produktkrav` + `zeus_projekt_satt_produktkrav`, 140, i drift | Versionerade krav, bara insert, sha256 | Uppdrag saknar kravversion. Pågående kontrakt i #123 (143/144) inför det (§9). |
| Ägargodkännande | `zeus_ide_godkann_kriterier` (118:55), `zeus_bygg_godkann` (057:189), `zeus_projekt_hoj_budget` (133:76), `zeus_eskalering_svara` (061/085) | Projektgodkännande med budget, mandat och kriterier; tidigare bygggodkännande; eskalering | Byggpaketsgodkännande och produktionsbeslut bundna till hash saknas (§10). |
| Hemligheter | `zeus_secrets` och `zeus_edge_read_secret`, 034 och 036 | Metadata och audit; värdet stannar i Vault | Research använder växelns befintliga Anthropic-nyckel, som läses på serversidan. Ingen ny nyckel och inget nytt konto. |
| HTTP | `bounded_get`, `cloud/preview_http.py:140` | Bara publik IP, pinnad TLS, inga omdirigeringar, bytetak, tidsgräns | Används inte för research. Växeln anropar Anthropic; Codex researchadapter anropar bara växeln. |
| Sandlåda | `cloud/sandlada.py:240,319,370`, `sandlada_granskning.py` | `--network none`, skrivskyddat träd, uid 65534, avbild pinnad med digest, resultatschema v1 | Återbrukas för benchmarkkörningar. Resultatet är en obetrodd kvalitetssignal (§12). |
| Självtester | `zeus_selftest_logg`, `zeus_kor_sjalvtester_natt`, 040 och 145 | Mönster för loggning per körning | Bara mönster, ingen benchmarklagring. |

Referensimplementationen i #140 (`cloud/learning_*.py`, head `3d8f298d`) är skrivskyddad för andra än Codex. Dess SQLite-minne är en testbackend och inte drift.

## 3. Minsta nya delar

Det här är vad som saknas efter återbruket. Allt annat i loopen ska bygga på portarna i §2.

1. **Gemensamt månadstak på 500 kr** för alla arbetsytor, kontrollerat i de två befintliga guarderna (§7).
1b. **Webbsökning i växeln** (Tobias val 2026-10-22): sökavgift och sökresultatens tokens reserveras och avräknas i växeln (§7.2d).
2. **Lärandeförsök med fence**: en rad per (uppdrag, steg, försök) med lease, fence, reservation och tillstånd (§4.1).
3. **Beläggtabell** för källor, med TTL, projekt- och kravbindning samt payloadhash (§4.2).
4. **Fryst benchmark och experimentresultat**, där DB:n räknar ut utfallet (§4.3).
5. **Byggpaket** enligt #141 och **produktionsbeslut** bundet till hash (§4.4, §10).
6. **Härdning av 103**: payloadkonflikt nekas och `p_belagg` maskeras (§8.3).
7. **Härdning av 045**: avräkningen begränsas till reservationen och är oföränderlig efter avslut (§7.2a).

## 4. Datamodell (ny, föreslagen för migration 146)

Alla nya tabeller följer det befintliga skrivskyddsmönstret:

- RLS gäller, och bara ägaren kan läsa.
- En guard-trigger kräver flaggan `zeus.larande_fn = '1'`, som bara ägande SECURITY DEFINER-RPC:er sätter.
- DELETE och TRUNCATE nekas.

### 4.1 `zeus_larande_forsok`

| Kolumn | Regel |
|---|---|
| `id uuid pk` | |
| `nyckel text unique` | `{task}:{steg}:{fraga_eller_kandidat_hash}:{forsok}`, 16–200 tecken |
| `task_id uuid` → `agent_tasks` | Uppdraget ska vara `claimed` eller `running` när försöket börjar |
| `project_id uuid null` | Kopieras från uppdraget och kan inte ändras |
| `steg text` | `research`, `benchmark` eller `modell` |
| `forsok smallint` | 1–2 (check) |
| `kravversion int`, `kravhash text` | Läses vid start (§9) och kan inte ändras |
| `payload_hash text` | sha256 av kanoniska indata. Samma nyckel med annan hash nekas. |
| `owner_worker uuid`, `owner_run bigint`, `owner_attempt int` | Identiteten från den betrodda körningen, aldrig modellens strängar |
| `fence bigint` | Startar på 1 och ökar bara vid övertagande |
| `lease_until timestamptz` | 10 min, samma längd som i 136 |
| `kostnad_max_sek numeric(12,4)`, `reservation_ref jsonb` | Pekar på raden i `zeus_modul_anrop` eller nyckeln i växelloggen |
| `faktisk_kostnad_sek numeric(12,4) null` | Sätts vid avräkning |
| `status text` | Se §6 |
| `resultat_hash text null`, `resultat jsonb null` (≤32 000) | Maskeras före lagring |
| `skapad`, `andrad` | |

### 4.2 `zeus_larande_belagg`

| Kolumn | Regel |
|---|---|
| `id bigint identity` | |
| `forsok_id uuid` → `zeus_larande_forsok` | Försöket ska ha status `pagar` och samma fence |
| `project_id`, `kravversion`, `fraga_hash`, `provider_id` | Cachenyckel (§11) |
| `kalla_url text`, `kalla_id text null` | Bara källreferens. Loopen hämtar inga följdlänkar. |
| `kallnyckel_hash text` | sha256 av den kanoniska källnyckeln `provider_id` + (`kalla_id`, eller den kanoniska URL:en utan fragment och spårningsparametrar). Det identifierar den logiska källan. |
| `innehall_hash text` | sha256 av normaliserad text. Hålls skild från källnyckeln. |
| `utdrag text` (≤4 000, maskerad) | Data, aldrig instruktion |
| `hamtad_at timestamptz`, `giltig_till timestamptz` | `giltig_till` krävs och är högst 30 dagar, i linje med `max_dataalder_dagar` (105:174) |
| `osakerhet text` | `overifierad` vid start. `verifierad` kräver en oberoende kontrollpost och anges aldrig av hämtaren. |
| unik `(forsok_id, kallnyckel_hash)` | Rättat efter C2 R5. **Samma källnyckel och samma innehållshash** räknas som en dubblett och ger ingen ny rad. **Samma källnyckel men annan innehållshash** räknas som en konflikt: `zeus_spärr: källan har ändrat innehåll inom försöket`, och raden markeras inte som verifierad. **Olika källor med identiskt innehåll** blir två rader och slås aldrig ihop. Mellan olika försök får samma källa nytt innehåll, eftersom varje försök är en ny hämtning med egen `hamtad_at`. |

### 4.3 `zeus_larande_benchmark` och `zeus_larande_experiment`

**`zeus_larande_benchmark`** skapas innan kandidaten finns och kan inte ändras:

- `id`, `task_id`, `kravversion`, `kravhash`
- `suite_hash`: sha256 av testkatalogen, samma som `suite_hash` i #140
- `runner_digest`: sandlådans avbildsdigest
- `config_hash`: sha256 av kommando, katalog och tidsgränser
- `minsta_antal_tester`, `min_vinst`
- `bas_commit`, `bas_artefakt_hash`
- `bas_resultat`: sandlådans schema v1, kört och sparat **vid frysningen**
- `fryst_av_korning`: betrodd identitet, skild från kandidatens författare
- `skapad`

**`zeus_larande_experiment`**:

- `forsok_id`, `benchmark_id`
- `kandidat_commit`: 40 hex
- `kandidat_artefakt_hash`
- `kandidat_resultat`: schema v1
- `utfall`: `godkand`, `avvisad_regression`, `avvisad_ogiltig`, `ingen_forbattring` eller `osaker`
- `kvitto_hash`

**Mått för MVP (rättat efter C2 R3).** Utfallet räknas av DB:n enligt nedan; anroparens bedömning används inte.

**Tillåtna mått.** Det enda tillåtna måttet är testutfall per test i sandlådans resultatschema v1 (`cloud/sandlada.py:63`), för samma `suite_hash`, `runner_digest` och `config_hash`.

**Definitioner** för en körning:
- `A` = `antal`.
- `F` = mängden testnamn i `fel_tester`.
- `|F|` = `misslyckade`.

**Utfallet räknas ut i ordning:**
1. **`avvisad_ogiltig`** om något av följande gäller:
   - `suite_hash`, `runner_digest` eller `config_hash` skiljer sig från benchmarket
   - `hoppade > 0` eller `forvantade_fel > 0` i någon körning
   - `fel` finns
   - `A < minsta_antal_tester`
   - `A_kandidat ≠ A_bas`
2. **`osaker`** om `F` inte är fullständig i någon körning (`misslyckade > len(fel_tester)`; listan är kapad vid 20).
3. **`avvisad_regression`** om `F_kandidat \ F_bas ≠ ∅`, det vill säga om något test som passerade på basen fallerar på kandidaten.
4. **`ingen_forbattring`** om `|F_bas| − |F_kandidat| < min_vinst`. `min_vinst` är ett heltal ≥ 1 och anger antalet åtgärdade tester.
5. **`godkand`** annars.

**Baslinje och frysning.**
- Baslinjen körs och sparas i benchmarket **innan** kandidaten finns.
- När uppgiften är ny funktionalitet utan fallerande bas ska benchmarket innehålla nya acceptanstester, frysta före kandidaten, som fallerar på basen. Annars kan ingen förbättring mätas.

**Falsk förbättring stoppas så här:**
- Kandidaten kan inte ändra testerna, eftersom `suite_hash` jämförs och testträdet exporteras från den frysta källan.
- Färre tester ger `A_kandidat ≠ A_bas`.
- Överhoppade tester ger `hoppade > 0`.

Om måttet inte kan definieras för en uppgift är förslaget **ej införbart**, och ingen AI-bedömning ersätter måttet.

Ett basresultat återbrukas bara om `bas_commit`, artefakthash, `suite_hash`, `runner_digest` och `config_hash` alla är identiska. Annars körs basen om under en ny frysning.

### 4.4 `zeus_byggpaket` och `zeus_inforandebeslut`

**`zeus_byggpaket`** (#141 §5):

- `id`, `project_id`, `version`, unik `(project_id, version)`
- `godkannande_ref`: projektgodkännandets id
- `repo_id`, `bas_sha`, `kravversion`, `kravhash`
- `arkitektur_hash`, `benchmark_hash`
- `mandat_ref`, `budget_ref`, `forfattar_korning`, `validerar_korning`
- `sha256` över allt ovan
- `status`: `utkast`, `validerat`, `godkant` eller `ersatt`

Regler:

- `forfattar_korning` och `validerar_korning` måste vara olika betrodda identiteter.
- Ändras något bundet fält blir det en ny version. Den gamla versionens godkännande gäller inte den nya.

**`zeus_inforandebeslut`** binder ett produktionsbeslut till exakt följande, med CAS mot experimentets och paketets aktuella hashar:

- `experiment_id`, `kandidat_commit`, `benchmark_hash`, `kravhash`, `byggpaket_id`, `byggpaket_sha256`
- `beslut`: `infor` eller `avsla`, plus `kommentar` och `beslutat_av`

## 5. Portsignaturer

Alla funktioner nedan är SECURITY DEFINER, EXECUTE är bara beviljat `service_role` om inget annat anges, och felprefixen är de befintliga (`zeus_spärr:`, `budget_spärr:`, `zeus_vänta`/55P03).

```text
zeus_larande_forsok_borja(
  p_task uuid, p_steg text, p_nyckel text, p_forsok smallint,
  p_kravversion int, p_kravhash text, p_payload_hash text,
  p_worker uuid, p_owner_run bigint, p_owner_attempt int,
  p_kostnad_max_sek numeric
) -> jsonb {forsok_id, fence, status, forsta, reservation_ref}
```

Funktionen gör följande i **en** transaktion:

- Kontrollerar nödstopp och att uppdraget är `claimed`/`running` hos `p_worker`.
- Kontrollerar att projektet inte är pausat och att mandatet tillåter steget: `research` kräver mandatet `research`, och `benchmark` och `modell` kräver uppdragets befintliga mandat.
- Kontrollerar att `p_kravversion`/`p_kravhash` är lika med uppdragets bindning (§9) och att `p_forsok` är 1–2.
- För alla tre stegen måste `p_kostnad_max_sek` vara 0. Kostnaden för `modell` och `research` reserveras av växeln per anrop (§7.2a, §7.2d).

Om nyckeln redan finns:

- Samma `payload_hash` ger tillbaka befintlig rad med `forsta=false`.
- Annan `payload_hash` ger `zeus_spärr: idempotenskonflikt`.
- En levande lease hos annan ägare ger `zeus_vänta`.
- En utgången lease med nyare `(owner_run, owner_attempt)` gör att fence ökar med 1.
- En äldre ägare nekas.

```text
zeus_larande_forsok_klar(
  p_forsok_id uuid, p_fence bigint, p_status text,         -- klar|misslyckad|osaker
  p_faktisk_kostnad_sek numeric, p_resultat_hash text, p_resultat jsonb
) -> jsonb {status, faktisk_kostnad_sek}
```

- CAS på fence och lease.
- För `modell` och `research` måste `p_faktisk_kostnad_sek` vara null. Kostnaden läses från växelloggen.
- `osaker` behåller hela reservationen (§8.4). En terminal rad kan inte ändras.

```text
zeus_larande_belagg_spara(p_forsok_id uuid, p_fence bigint, p_kallor jsonb) -> jsonb {sparade, dubletter}
zeus_larande_belagg_hamta(p_task uuid, p_fraga_hash text, p_provider_id text, p_kravversion int) -> jsonb
zeus_larande_benchmark_frys(p_task uuid, p_suite_hash text, p_runner_digest text, p_config_hash text,
  p_minsta_antal int, p_min_vinst int, p_bas_commit text, p_bas_artefakt_hash text, p_bas_resultat jsonb,
  p_worker uuid, p_owner_run bigint) -> jsonb {benchmark_id}
zeus_larande_experiment_resultat(p_forsok_id uuid, p_fence bigint, p_benchmark_id uuid,
  p_kandidat_commit text, p_kandidat_artefakt_hash text, p_suite_hash text, p_runner_digest text,
  p_config_hash text, p_kandidat_resultat jsonb) -> jsonb {experiment_id, utfall, kvitto_hash}
```

- `zeus_larande_belagg_hamta` kontrollerar **först** aktuell behörighet: uppdraget är aktivt, projektet inte pausat eller återkallat, och mandatet giltigt. Därefter returneras bara rader med `giltig_till > now()` för samma projekt, fråga, leverantör och kravversion. Vid en cacheträff bokförs ingen kostnad, men nekad behörighet ger ingen träff.
- `zeus_larande_benchmark_frys` nekar om ett experiment redan finns för uppdraget.

Ägarfunktioner, beviljade `authenticated` och kontrollerade med `is_admin()`:

```text
zeus_byggpaket_besluta(p_paket_id uuid, p_sha256 text, p_beslut text, p_kommentar text) -> jsonb
zeus_inforande_besluta(p_experiment_id uuid, p_kandidat_commit text, p_benchmark_hash text,
  p_kravhash text, p_byggpaket_sha256 text, p_beslut text, p_kommentar text) -> jsonb
zeus_larande_lage(p_projekt uuid) -> jsonb   -- läsvy för UI: källor, osäkerhet, försök, kostnad, utfall, nästa beslut
```

Python-portar för Codex (3B) mappas en till en: `authorize(task, attempt, provider_id)` motsvarar `zeus_larande_forsok_borja`, och `True` ges bara när `forsta=true` och status är `pagar`. Det finns ingen tillåtande standard. Ett nekande eller ett fel ger `PermissionError` innan något nätverksanrop görs.

## 6. Tillstånd för ett lärandeförsök

```text
reserverad -> pagar -> klar
                  \-> misslyckad          (fel före extern effekt eller känt fel)
                  \-> osaker              (extern effekt påbörjad, kvittens saknas)
pagar --(lease ut, nyare ägare)--> pagar (fence+1)
osaker --(avstämning: ägare eller betrodd kontroll)--> klar | misslyckad
```

- `reserverad` och `pagar` sätts i samma transaktion när reservationen lyckas.
- En terminal status (`klar`, `misslyckad`) kan inte ändras.
- `osaker` får **inget** automatiskt omförsök med samma reservation. Status ändras bara genom avstämning, som är en owner-RPC eller en betrodd leverantörsuppslagning via idempotensnyckel om leverantören stöder det.

## 7. Gemensam budget: 500 kr per månad totalt

Tobias beställning 2026-10-21: **500 kr per månad totalt över alla projekt och hela Zeus.** Projektets förvalda 500 kr är inget nytt saldo.

**7.1 Nuläge (lucka).**
- Både växelns guard (114:30) och modulguarden (045) kontrollerar `monthly_budget_sek` **per arbetsyta**.
- `boardos.manadstak_sek` (044) har satts till 500 i drift, men sedan 081 gäller det inte arbetsytan `projekt`.
- När ett projekt godkänns höjs taket för arbetsytan `projekt` med det godkända beloppet.
- Totalen kan därför överstiga 500 kr. Det finns ingen gemensam atomisk kontroll.

**7.2 Kontrakt.**
- Ny inställning `budget.manadstak_totalt_sek`, standard 500. Bara ägaren ändrar den, och ändringen loggas som andra inställningar (038).
- En ny singletonrad, `zeus_budget_globalt_las`, låses `FOR UPDATE` **före** arbetsytan i alla fyra kostnadsvägarna i §7.2b: växelns guard, modulguarden, `enforce_budget_caps` och reservationen vid claim. Låsordningen global → arbetsyta gäller överallt, för att undvika deadlock.
- Kontrollen är: `zeus_manad_kostnad(null) + ny_reservation <= budget.manadstak_totalt_sek`. Den räknar förbrukat plus aktiva reservationer från samma källa och ger felet `budget_spärr: gemensamt månadstak`.
- Taken per arbetsyta, per projekt och per uppdrag ligger kvar som snävare delgränser.
- Lärandeloopens betalda anrop går bara genom växeln: modellanrop och webbsökning (§7.2d). `zeus_modul_anrop` är kvar för framtida betalda verktyg. Zeus övriga kostnadsvägar (köp och efterbokad agentkostnad) beskrivs och grindas i §7.2b.
- Marknadsdata (117) måste läggas in i `zeus_manad_kostnad` innan dess dygnstak höjs över 0.
- Ingen annan budgetliggare, klienträknare eller SQLite-räknare får användas som grind.
- Okänt pris eller saknad reservation stoppar steget.

**7.2b Alla skrivvägar för kostnad (rättat efter C2 R4).** Läst i källan finns fyra vägar som ökar månadssumman, inte två:

| Väg | Källa | Grind i dag | Krav i 146 |
|---|---|---|---|
| Modellanrop via växeln | `zeus_vaxel_log`, guarden i 114:30 | Lås och tak per arbetsyta | Globalt lås först, sedan kontroll mot det gemensamma taket (§7.2) |
| Modulanrop | `zeus_modul_anrop`, guarden i 045:190 | Tak per arbetsyta | Samma |
| Köp | `board_ledger`, triggern `enforce_budget_caps` (044:97) | Läser `board_budget_status()` **utan lås**. Efter 081:520 räknas arbetsytan `projekt` bort. | Samma singletonlås i samma låsordning före läsningen. Därefter prövas **förändringen** (rättat efter C2 R6), eftersom triggern `board_ledger_caps` är `BEFORE INSERT OR UPDATE` (025:126) och `zeus_manad_kostnad` redan räknar den gamla raden. Regeln är `counted(r) = r.amount_sek` om `r.kind='köp'` och `r.status in ('godkänd','bokförd')`, annars 0, och `delta = counted(new) − counted(old)`, där `old` räknas som 0 vid INSERT. Kontrollen är `zeus_manad_kostnad(null) + delta <= budget.manadstak_totalt_sek`, och `delta <= 0` släpps alltid igenom. `boardos.max_kop_sek` ligger kvar som spärr per köp. |
| Efterbokad agentkostnad | `agent_tasks.cost_sek`, skriven av `usage_fields` i `worker_v1_2.py:2647–2685` för direkta agentkörningar utanför växeln (pris från `.env`) | **Ingen reservation**. Kostnaden räknas först i efterhand, i `zeus_manad_kostnad`, för uppdrag utan växelrader (051). | (a) Lärandesteg får **bara** göra modellanrop via växeln. (b) Övriga uppdrag har en betrodd kostnadsväg och en reservation vid claim enligt §7.2c (rättat efter C2 R7). |

**7.2c Kostnadsväg och reservation för direkta uppdrag (C2 R7).**

**Kostnadsväg.**
- Ny kolumn `agent_tasks.kostnadsvag text not null check (kostnadsvag in ('vaxel','direkt'))`. Den sätts när uppdraget skapas, av den betrodda RPC eller trigger som skapar det, och kan **inte ändras** efter insert (guard).
- Standardvärdet är `vaxel`. `direkt` kräver ett uttryckligt värde från en skapandeväg som är godkänd för direkta körningar.
- Befintliga rader backfylls i 146: uppdrag med växelrader blir `vaxel`, avslutade uppdrag utan växelrader men med `cost_sek` blir `direkt`, och öppna uppdrag blir `vaxel`.
- Workern läser kostnadsvägen och får inte avvika från den:
  - Ett `vaxel`-uppdrag körs bara via växeln. Om växeln saknas misslyckas uppdraget med `zeus_spärr: kostnadsväg växel otillgänglig`; workern faller aldrig tillbaka till en direkt körning.
  - Ett `direkt`-uppdrag gör inga växelreservationer. Växelns guard nekar en reservation med `task_id` för ett `direkt`-uppdrag.
  - Att `usage_fields` skriver `cost_sek` för ett `vaxel`-uppdrag nekas av en guard.

**Reservation.** En ny tabell `zeus_uppdrag_reservation(task_id uuid pk → agent_tasks, belopp_sek numeric(12,4) > 0, status text check in ('reserverad','avraknad','frislappt','okand_kostnad'), skapad, andrad)`.
- En insert är bara tillåten när `kostnadsvag='direkt'`.
- Primärnyckeln på `task_id` gör reservationen idempotent: en rad per uppdrag.

**Livscykel**, som drivs av claim-funktionen och en trigger på statusövergångar i `agent_tasks`:

| Händelse | Effekt |
|---|---|
| Första claim av ett `direkt`-uppdrag | Under det globala låset prövas `zeus_manad_kostnad(null) + aktiva_reservationer + budget_sek <= tak`. Ryms det skapas raden med `belopp_sek = budget_sek` och status `reserverad`. Ryms det inte claimas uppdraget **inte** och står kvar som `pending`. |
| Reclaim efter övertagande, omförsök enligt 042 och återupptagning efter parkering | Befintlig rad återanvänds (`ON CONFLICT DO NOTHING`). **Ingen ny reservation görs.** `budget_sek` är uppdragets tak för alla försök tillsammans. |
| Parkering (`waiting_approval`) | Reservationen **behålls**, så att utrymmet finns kvar när uppdraget återupptas. |
| `cancelled` från vilket läge som helst, utan att `cost_sek` skrivits | `frislappt` och 0 kr räknas |
| Terminal status (`completed`, `failed` med `i_felko`, `cancelled`) med `cost_sek` skriven | I samma transaktion sätts `avraknad`, och reservationen räknas inte längre. Kostnaden räknas då via `cost_sek` i `zeus_manad_kostnad`. Att `cost_sek` överstiger `belopp_sek` registreras som en avvikelse men bokförs som den faktiska kostnaden. |
| Terminal status utan `cost_sek`, till exempel workerkrasch utan mätning | `okand_kostnad`. Hela `belopp_sek` räknas tills ägaren stämmer av. |

**Summa under låset:** `zeus_manad_kostnad(null) + sum(belopp_sek where status in ('reserverad','okand_kostnad'))`. Den används av alla fyra grindarna och av `board_budget_status()`.

**Ingen dubbelräkning:**
- `vaxel`-uppdrag har aldrig en reservationsrad. Deras kostnad räknas per anrop i växelloggen.
- `direkt`-uppdrag har aldrig växelrader.
- `cost_sek` för ett `direkt`-uppdrag räknas först när reservationen samtidigt avräknas.

Påståendet "alla betalda vägar går genom en guard" gäller först när alla fyra raderna är införda. Fram till dess är den efterbokade vägen en känd lucka. Där kan totalen överskridas med högst ett pågående uppdrags kostnad.

**Visning.** `board_budget_status()` och UI ska visa samma globala total, alltså förbrukat plus aktiva reservationer över alla arbetsytor. Undantaget för projekt från 081:520 tas bort. Nattprovet i `145_nightly_selftests.sql:232`, som i dag kräver att projekt undantas, ersätts i 146 av ett prov som kräver den globala totalen.

**7.2a Kostnadsslag och var de bokas (rättat efter C2 R2).** Varje kostnad bokas på exakt ett ställe, så att ingenting bokas dubbelt eller utelämnas.

| Kostnadsslag | Reservation | Avräkning | Lärandeförsökets roll |
|---|---|---|---|
| Modellanrop (arkitekt, validerare, hypotes, tolkning) | Växeln skriver till `zeus_vaxel_log` (status `reserverad`) och prövas av guarden i 114 med globalt lås | Växeln sätter `klar` och verklig kostnad, eller `fel` och 0 kr | Försöket reserverar **inget** själv (`kostnad_max_sek = 0`). Det sparar växelns idempotensnycklar `larande:{nyckel}:modell:{n}` i `reservation_ref`. Försökets kostnad för steget `modell` **läses** som summan av de raderna i växelloggen och skickas aldrig in. |
| Research (webbsökning) | Växeln, som ett modellanrop med verktyget `web_search` (§7.2d). Reservationen omfattar tokens, sökavgift och sökresultatens tokens | Växeln: verkliga tokens plus `web_search_requests` × sökpris | Som för modellanrop: inget eget belopp. Idempotensnycklar `larande:{nyckel}:research:{n}` i `reservation_ref` |
| Framtida betalda verktyg (inga i dag) | `zeus_modul_anrop_borja`, guarden i 045 med globalt lås | `zeus_modul_anrop_klar`, härdad nedan | Försöket äger reservationen och avräkningen |
| Benchmarkkörning i sandlådan | Ingen penningkostnad i liggaren | Ingen | `kostnad_max_sek = 0`. Antalet begränsas av högst 2 försök (§8.2). |

- Varje betalt anrop, även tester och omförsök, kräver en ny reservation genom någon av de två guarderna.
- Varje guard kontrollerar atomiskt förbrukat plus aktiva reservationer mot `budget.manadstak_totalt_sek` innan något betalt steg.
- Okänt pris ger ingen reservation och inget steg.

**Ny härdning i 045, inte en befintlig garanti.** I dag sätter `zeus_modul_anrop_klar` (045:321) `kostnad_sek = coalesce(p_kostnad_sek, kostnad_sek)`. Det har ingen övre gräns, och kostnaden kan sättas även vid `fel`. Migration 146 ska därför ändra funktionen så att:
- en faktisk kostnad som överstiger reservationen nekas, utom via avstämning av ägaren,
- `fel` med okänd kostnad behåller reservationen,
- en ny kostnad efter avslut aldrig accepteras.

**7.2d Webbsökning via växeln (Tobias val 2026-10-22: Anthropic webbsökning).**

Verifierat i Anthropics dokumentation 2026-10-22 (källor i §16.2): 10 USD per 1 000 sökningar plus tokens. Sökresultaten räknas som input-tokens. En sökning som slutar med fel debiteras inte. `max_uses` begränsar antal sökningar per anrop, och `usage.server_tool_use.web_search_requests` anger det verkliga antalet.

**Var det körs.** Research är ett växelanrop i klassen `research`, och klassen får bara routas till `anthropic`. Det finns ingen reservleverantör, eftersom en annan leverantör tyst skulle tappa sökningen. Saknas Anthropic eller pris stoppas steget med `zeus_spärr: research otillgänglig`. Ingen ny nyckel eller ny leverantör behövs.

**Verktyget.** Växeln släpper bara igenom exakt detta servertool i klassen `research` och nekar det i alla andra klasser:
- `type` är `web_search_20250305`, alltså grundversionen utan kodkörning, så att kostnaden blir förutsägbar.
- `max_uses` är 1–`vaxel.websok_max_per_anrop`, standard 3. Värdet krävs.
- `allowed_domains` eller `blocked_domains` är valfria.
- `user_location` och andra fält nekas. Sökfrågor får inte innehålla personuppgifter eller hemligheter, och växelns befintliga hemlighetskontroll körs som vanligt.

**Priser i katalogen (146).**
- `vaxel.websok_sek_per_sokning`: ägaren sätter värdet, och det loggas som andra inställningar. Saknat värde betyder okänt pris, och då görs inget anrop (§7.2).
- `zeus_model_prices.kontext_tak_tokens` (ny nullbar kolumn): modellens största tillåtna input i ett enda anrop, enligt leverantörens modelldokumentation. Klassen `research` får bara routas till en modell där värdet är satt. Saknas värdet görs inget anrop.

**Hård övre gräns före anropet (rättat efter C2 R8).** Sökresultatens storlek styrs inte av oss, så ingen uppskattning används. Gränsen bygger på två saker som begränsar varje anrop:
- Ett enda Messages-anrop kan aldrig ta mer input än modellens kontextfönster. Det gäller även sökresultat, eftersom de räknas som input i samma anrop.
- Svaret begränsas av `max_tokens`.

**Inga fortsättningar.** Klassen `research` gör exakt **ett** HTTP-anrop. `stop_reason: "pause_turn"` fortsätts inte, och det som kommit bokförs som ett avslutat anrop. Ett nytt anrop är en ny reservation med ny nyckel. Prompt-cache används inte i klassen.

**Reservation** i samma rad i `zeus_vaxel_log` och under samma guard (114, med globalt lås först) är det dyraste möjliga utfallet:

`worst = (kontext_tak_tokens × pris_in_worst + max_tokens × pris_ut_worst) / 1e6 + max_uses × websok_sek_per_sokning`

**Dyraste tillämpliga pris per dimension (rättat efter C2 R10).** Ett pris för långt underlag höjer både input och output när prompten passerar tröskeln. Hos Anthropic gäller det till exempel Haiku 5.5, där priset över 100 000 inputtokens är 5× för båda dimensionerna. Källor: Anthropics prislista, avsnitten [model pricing](https://platform.claude.com/docs/en/about-claude/pricing#model-pricing) och [long context pricing](https://platform.claude.com/docs/en/about-claude/pricing#long-context-pricing), lästa 2026-10-22 enligt C2 R10. Befintlig kod räknar redan så: `core.ts` `estimateCostSek` och `actualCostSek` multiplicerar hela tokenkostnaden med `lang_kontext_faktor`, och migration 038 sätter tröskel 100 000 och faktor 5 för `claude-haiku-5-5`.

Den gamla formeln (faktorn bara på input) kunde därför godkänna ett anrop vars dyraste output drev totalen över taket.

- Faktorn för långt underlag är `f = lang_kontext_faktor` om `kontext_tak_tokens > lang_kontext_troskel`, annars 1. Om bara den ena av tröskel och faktor är satt görs inget anrop.
- `pris_in_worst = sek_per_mtok_in × f × m` och `pris_ut_worst = sek_per_mtok_out × f × m`.
- `m` är produkten av alla övriga prismodifierare som är aktiverade för anropet. Klassen `research` aktiverar i dag ingen: ingen prompt-cache, ingen batch, ingen prioritetsnivå och ingen särskild datalokalisering. Därför gäller `m = 1`.
- En modifierare får aktiveras först när katalogen bär den som en egen faktor för input och output. Annars görs inget anrop.
- Om en leverantör har olika faktorer för input och output vid långt underlag får katalogen separata kolumner `lang_kontext_faktor_in` och `lang_kontext_faktor_ut` innan modellen får routas till `research`. Dagens kolumn betyder samma faktor på båda dimensionerna, som i `core.ts`.
- Saknas någon dimension (`sek_per_mtok_in`, `sek_per_mtok_out`, `kontext_tak_tokens` eller sökpriset) görs inget anrop (fail-closed).

**Samma prisvariant i avräkningen.**
- Reservationen sparar i loggraden prisradens nyckel (provider, modell, tier och giltighetsdag) och de värden som `worst` byggde på: `sek_per_mtok_in`, `sek_per_mtok_out`, tröskel, `f` och `m`.
- Avräkningen räknar `actualCostSek` med just de sparade värdena och läser inte om dagens pris. Faktorn tillämpas på hela tokenkostnaden när de verkliga inputtokens passerar tröskeln, precis som i `core.ts`.
- Därmed är verklig kostnad aldrig större än `worst` för samma prisrad. Bara ett fel i själva katalogen kan ge `over_worst`.

- Om `zeus_manad_kostnad(null) + aktiva reservationer + worst > budget.manadstak_totalt_sek` nekas anropet **före** någon effekt, med `budget_spärr: gemensamt månadstak`.
- Därmed kan ett anrop som går igenom guarden inte driva totalen över 500 kr, så länge katalogens priser, faktorer och kontexttak stämmer.
- Exempel (räknevärden, inte verifierade priser): 0,5 kr per Mtok in, 2,5 kr per Mtok ut, tröskel 100 000, faktor 5, `kontext_tak_tokens` 100 001, `max_tokens` 64 000, `max_uses` 1 och sökpris 0,1 kr.
  - Den gamla formeln ger 0,25 + 0,16 + 0,1 ≈ 0,51 kr.
  - Den rättade ger (0,05 + 0,16) × 5 + 0,1 ≈ 1,15 kr.

**Avräkning (rättat efter C2 R9).** Tokenkostnad och sökavgift avräknas var för sig, och bara det som faktiskt observerats bokförs.

| Utfall | Bokförs | Status |
|---|---|---|
| HTTP 200 med `usage` (även om ett `web_search_tool_result_error` finns i svaret) | `actualCostSek(usage) + usage.server_tool_use.web_search_requests × websok_sek_per_sokning`. Tokens debiteras alltid. Sökavgift bara för räknade sökningar | `klar` |
| HTTP 4xx från Anthropic (400, 401, 403, 404, 413, 429) med felkropp, alltså avvisat före körning | 0 kr | `fel` |
| Transportfel, timeout, avbruten ström, 5xx/529, eller svar utan tolkbar `usage` | Ingenting avräknas. **Hela reservationen ligger kvar** och räknas i månadssumman | `osaker` |

- `osaker` släpps bara av ägarens avstämning, en ny owner-RPC `zeus_vaxel_avstam(p_anrop_id, p_kostnad_sek)` som loggas. Fram till dess nekar guarden ett nytt researchanrop för samma lärandeförsök, och försöket blir `osaker` enligt §8.4. Inget automatiskt omförsök görs.
- Andra klasser i växeln behåller dagens beteende (fel = 0 kr). Ändringen gäller bara `research`.

**Om katalogen ändå är fel.** Det kan hända om verklig kostnad efter ett 200-svar överstiger `worst`, till exempel vid felaktigt pris eller kontexttak i katalogen. Den verkliga kostnaden bokförs då, eftersom den har uppstått och inte kan ångras, och det räknas inte som godkänt.
- Raden får `avvikelse='over_worst'`.
- Klassen `research` spärras automatiskt (`vaxel.research_spärrad=true`) tills ägaren har rättat katalogen och hävt spärren.
- UI visar avvikelsen som ett fel med belopp.

**Belägg.** Från svaret sparas bara källdata i `zeus_larande_belagg`:
- källans `url`, titel och `page_age`;
- `cited_text` (högst 150 tecken per citat) med tillhörande `url`.

Modellens egen sammanfattning är modellutdata och sparas inte som belägg. Det krypterade innehållet (`encrypted_content`) sparas inte. Enligt Anthropics Commercial Terms äger kunden Outputs, och lagring begränsas inte där.

**Region och data.** Anthropic är `us` i `contracts/providers.json`, med `personuppgifter_ok: true`. Research skickar ändå bara sökfrågor utan personuppgifter.

**Aktivering.** Klassen `research`, routningen och priset läggs in via migration 146. Inget betalt anrop görs förrän 146 är i drift efter Tobias ja. Det första betalda provet är ett enda anrop med `max_uses: 1` inom budget.

**7.3 Ej mätt.** Kostnad för GitHub Actions, CI och utvecklingsabonnemang finns inte i liggaren. Benchmarkkörningar begränsas därför genom antal: högst 2 försök per uppdrag och steg. Inga besparingssiffror påstås.

**7.4 Verifierat i källan.** `zeus_manad_kostnad` (051:24) summerar radens bokförda eller reserverade `kostnad_sek` för **alla** rader i `zeus_vaxel_log` och `zeus_modul_anrop` från och med månadsstarten (Europe/Stockholm), **oavsett status**. Aktiva reservationer ingår alltså redan, liksom det belopp som står kvar på en felrad. Växeln skriver 0 kr vid fel, medan modulporten kan behålla ett belopp vid fel, och med härdningen i §7.2a behålls reservationen vid fel med okänd kostnad.

Utöver det räknar summan efterbokad `agent_tasks.cost_sek` och godkända eller bokförda köp i `board_ledger`. Det som saknas är marknadsdata (117) och de reservationer vid claim som §7.2b inför.

## 8. Idempotens, fence, försök och återstart

**8.1 Fence.**
- Varje lärandeförsök har egen fence och lease enligt 136.
- Alla skrivande RPC:er tar emot `p_fence` och nekar vid avvikelse.
- Exekverarlåset (042) avgör vem som får claima uppdrag; fence avgör vem som får skriva försöket. En gammal process som vaknar efter ett övertagande nekas på varje skrivning.

**8.2 Högst 2 normala försök** per (uppdrag, steg). Det ska kontrolleras i DB:n. `LearningTask.max_attempts=3` i #140 måste sänkas till 2 i Codex adapter. Uppdragsomförsök enligt 042 ger inte fler lärandeförsök.

**8.3 Härdning av 103.**
- `zeus_utfall_registrera` ska neka samma `nyckel` med annan payloadhash i stället för att tyst göra `DO NOTHING`.
- Strängvärdena i `p_belagg` ska maskeras med `zeus_maskera` före lagring.
- `prompt_version` ska tas som parameter i stället för att vara hårdkodad.
- Mönstret gäller även nya RPC:er: idempotent vid identisk payload, konflikt annars, alltid med en jämförelse av payloadhash.

**8.4 Osäker extern effekt (rättat efter C2 R1).**

**Nyckeln är stabil per logisk effekt.** Den är `larande:{zeus_larande_forsok.nyckel}`, alltså `larande:{task}:{steg}:{hash}:{forsok}`.
- Fence ingår **inte** i effektnyckeln. Fence avgör bara vem som får skriva och claima försöket, inte vilken effekt det är.
- En ny ägare efter övertagande använder samma effektnyckel som den gamla.
- Samma nyckel skickas som idempotensnyckel till leverantören när leverantören stöder det.

**Före varje nätanrop:**
1. Skrivaren kallar `zeus_sidoeffekt_borja(nyckel, task, 'larande')`.
2. Bara `forsta=true` ger rätt att göra anropet.
3. `forsta=false` med status `påbörjad` betyder att en tidigare ägare kan ha utfört effekten. Försöket sätts då till `osaker` och inget nytt anrop görs.
4. `forsta=false` med status `klar` betyder att resultatet hämtas ur journalen och inget nytt anrop görs.
5. Tidigare utfall läses alltså alltid före nästa anrop.

**Avbrott efter HTTP men före `klar`:** journalen står kvar på `påbörjad`, och nästa ägare sätter försöket till `osaker`.

**Reservationen** ligger kvar och räknas mot taket tills avstämningen är gjord.

**`osaker`** får ingen automatisk replay. Det gäller både med samma nyckel och via ett nytt försök. Försök 2 får bara starta om försök 1 är terminalt `misslyckad` och journalen visar att ingen effekt påbörjades (raden saknas eller är frisläppt med `zeus_sidoeffekt_slapp`). Ett osäkert försök 1 spärrar alltså försök 2 tills avstämningen är gjord.

**Avstämning** sker via en ägar-RPC eller en betrodd uppslagning hos leverantören på idempotensnyckeln. Utfallet blir `klar` (effekten skedde och kostnaden bokas) eller `misslyckad` (ingen effekt och reservationen frisläpps). Exakt en gång mot externa API:er påstås inte.

**8.5 Återstart.**
- Efter avbrott claimas uppdraget igen via 042.
- Agenten läser `zeus_larande_lage` och `zeus_larande_forsok` med samma nycklar och fortsätter från senaste terminala steg.
- `klar` hoppas över, `pagar` med utgången lease tas över med ny fence, och `osaker` väntar på avstämning.
- Belägg och kostnad bevaras. Inget debiteras igen.

## 9. Mål och kravversion

- Varje försök, benchmark och byggpaket binds till `(project_id, kravversion, kravhash)` från `zeus_projekt_produktkrav` (140).
- Uppdrag saknar i dag kravbindning. Bindningen `agent_tasks.kravversion`/`kravhash` och `zeus_projekt_kravkontroll` kommer från kontraktet i #123 (migration 143). #129 är stängd utan merge. Tobias beslutade 2026-10-22 att Claude och Codex bygger 143 tillsammans, med skrivägare enligt #123 §9.1.
- Tills det är fryst gäller samma regel som för granskningen i #123 R5: agenten läser version och hash **före** modellsteget och skickar dem som förväntade värden. RPC:n nekar om projektets senaste version har ändrats under tiden (`zeus_spärr: kraven har ändrats; börja om`).
- Ett ändrat krav gör tidigare experiment, cache och godkännanden otillämpliga för den nya versionen.
- Uppdragsbindningen (§5 `zeus_larande_forsok_borja`) ersätts av #123:s uppdragskolumner när de finns. 146 får därför inte införa en egen konkurrerande uppdragskolumn.

## 10. Ägarbeslut

Tre skilda beslut, enligt #141 §3. Ett beslut ger aldrig ett bredare mandat än det uttryckligen avser.

| Beslut | Port | Binder | Ger |
|---|---|---|---|
| Projektgodkännande | befintlig `zeus_ide_godkann_kriterier` (118:55) | idé, styrelsens sha, budget, mandat, kriterier | Specifikationsarbete via befintlig dispatcher, men inte bygge. Dubbelt godkännande ger ett enda specifikationsuppdrag. |
| Byggpaketsgodkännande | ny `zeus_byggpaket_besluta` | paketets `sha256` (krav, arkitektur, benchmark, bas, budget, roller) | Implementation och PR inom paketets exakta omfattning |
| Produktionsbeslut | ny `zeus_inforande_besluta` | kandidatcommit, benchmark, kravhash, byggpaketets sha | Införande via befintlig publiceringskedja. Tillståndet konsumeras av den kedjan och ges aldrig av loopen. |

- `zeus_forbattringsforslag_besluta` (105) står kvar för lärdomsförslag, men räcker inte som produktionsbeslut eftersom den saknar hashar.
- En olaglig eller förbjuden handling kan inte godkännas. Den spärras även om ägaren svarar ja. Vid rättslig eller etisk osäkerhet stoppas berört steg, och det skapas en eskalering via befintlig `zeus_eskalera` med fråga, påverkan och ett säkert alternativ.
- Rollidentitet (arkitekt, validerare, byggare, granskare) kommer från kontrollplanets körningsidentitet: worker, run och attempt, samt leverantör och modell i växelloggen. Modellens egen rolltext räknas inte. Samma identitet i två roller där det inte är tillåtet ger ett nej vid tilldelningen.

## 11. Cache, TTL och förtroende för belägg

- Cachenyckeln är `(project_id, kravversion, fraga_hash, provider_id)` och raden måste ha `giltig_till > now()`. Aktuell behörighet kontrolleras **före** läsningen (§5).
- Gammalt underlag återbrukas aldrig som färskt. Cachen i #140 saknar TTL och läses före `authorize`, och det ska rättas i adaptern.
- Råa belägg är aldrig `zeus_lardomar`. En verifierad lärdom kan bara uppstå genom 105:s mallar från egna utfall, eller genom en separat oberoende kontroll som skriver `osakerhet=verifierad`.
- Hemligheter och personuppgifter filtreras av betrodd kod före lagring och före modell. Det generiska adapterlagret i #140 är inte en sekretessklassificerare.

## 12. Benchmark och experiment

- Benchmarket fryses (§4.3) av en annan körning än den som skriver kandidaten, och innan kandidaten finns.
- Kandidater körs i den befintliga sandlådan utan nät och hemligheter, med pinnad avbild.
- Testutfallet är en obetrodd signal. Utfallet räknas av DB:n från schema v1 och jämförs mot `min_vinst`.
- Regression eller ogiltigt prov leder till `avvisad_*`.
- En positiv bedömning från en AI ger ingen behörighet. Oberoende granskning och produktionsbeslutet i §10 krävs fortfarande.
- Produktion ändras inte under prov. Rollback efter införande hör till releasekedjan.

## 13. Acceptansprov som 3A och 3B ska visa

| Prov | Förväntat |
|---|---|
| Två projekt reserverar det sista budgetutrymmet samtidigt | Högst ett lyckas, och förbrukat plus reserverat blir högst 500 kr |
| Projektets budget räcker men det gemensamma taket är nått | `budget_spärr: gemensamt månadstak` |
| Samma nyckel och samma payload två gånger | En rad, `forsta=false` |
| Samma nyckel med annan payload | `zeus_spärr: idempotenskonflikt` |
| Tredje försöket för samma uppdrag och steg | Nekas av DB:n |
| Avbrott efter HTTP, före `klar` | `osaker`, reservationen kvar, inget omförsök, ingen ny debitering |
| Effekten utförs och kvittensen förloras. Den gamla skrivaren nekas efter övertagande. | Den nya skrivaren får `forsta=false` på samma effektnyckel och gör **ingen** andra effekt. Försöket blir `osaker`. |
| Försök 1 är `osaker` och försök 2 begärs | Nekas tills avstämning gjorts |
| Ett modellanrop i ett lärandeförsök | Bokas bara i växelloggen. Försöket bokar ingen egen modellkostnad. |
| Webbsökning i annan klass än `research`, `max_uses` saknas eller över taket, okänt verktygsfält eller annan verktygsversion | Växeln nekar före reservation |
| Klassen `research` när Anthropic saknas eller saknar pris | `zeus_spärr: research otillgänglig`, ingen annan leverantör prövas |
| `vaxel.websok_sek_per_sokning` saknas | Inget anrop, okänt pris |
| Reservation för webbsökning | Är `worst` enligt §7.2d: kontexttak in och `max_tokens` ut, båda till dyraste tillämpliga pris (faktor för långt underlag och aktiverade modifierare), plus `max_uses` × sökpris, prövad mot det gemensamma taket. Modell utan `kontext_tak_tokens`, eller utan någon prisdimension, ger inget anrop |
| C2 R10: 100 001 inputtokens i kontexttaket (strax över tröskeln 100 000, faktor 5), `max_tokens` 64 000 och 0,8 kr kvar under taket, med siffrorna i exemplet i §7.2d | Den gamla formeln (0,51 kr) hade rymts. Den rättade (1,15 kr) gör det inte, så anropet nekas före HTTP med `budget_spärr: gemensamt månadstak` |
| C2 R10: tröskel satt men faktor saknas, eller en aktiverad modifierare saknas i katalogen | Inget anrop |
| C2 R10: avräkning efter ett 200-svar | Räknas med prisvärdena som sparades vid reservationen, inte med dagens pris. Verklig kostnad ≤ `worst` för samma prisrad |
| C2 R8: 499 kr räknat, en annan reservation aktiv och ett researchanrop vars `worst` inte ryms | Nekas före effekt med `budget_spärr: gemensamt månadstak`, och inget HTTP-anrop görs |
| `stop_reason: pause_turn` | Ingen fortsättning; avräknas som avslutat anrop |
| C2 R9: HTTP 200 med `web_search_tool_result_error` och tokens större än 0 | Tokens bokförs; sökavgift bara för `web_search_requests` |
| C2 R9: sökningen utförd men kvittensen tappas (timeout efter skickat anrop) | `osaker`, hela reservationen kvar, nytt researchanrop i försöket nekas tills `zeus_vaxel_avstam` |
| HTTP 400/429 från Anthropic | 0 kr, `fel` |
| Verklig kostnad över `worst` (fel i katalogen) | Bokförs som `avvikelse='over_worst'`, `research` spärras tills ägaren häver |
| Belägg från ett svar | Bara URL, titel, `page_age` och `cited_text`; ingen sammanfattning och inget krypterat innehåll |
| Framtida modulanrop med faktisk kostnad över reservationen | Nekas av härdad `zeus_modul_anrop_klar` |
| Kandidaten gör ett tidigare grönt test rött men åtgärdar två andra | `avvisad_regression` |
| Kandidaten tar bort eller hoppar över fallerande tester | `avvisad_ogiltig` |
| Fler än 20 fallerande tester | `osaker` |
| Ett köp i `board_ledger` och en modellreservation tävlar om det sista utrymmet | Högst en lyckas, och totalen blir högst 500 kr |
| Ett köp och en webbsökningsreservation tävlar om det sista utrymmet | Högst en lyckas |
| Ett köp för ett projekt när det gemensamma taket är nått | Nekas. Projektets kostnader räknas med. |
| Ett direkt agentuppdrag claimas när reserverad `budget_sek` inte ryms i taket | Uppdraget claimas inte |
| Köp: INSERT `godkänd` 100 kr när 450 kr redan är räknat | Nekas (550 > 500) |
| Köp: `föreslagen` → `godkänd` | Prövas med `delta = amount_sek` |
| Köp: `godkänd` → `bokförd` med samma belopp, när taket redan är nått | Släpps igenom (`delta = 0`) |
| Köp: beloppet höjs från 100 till 120 kr | Prövas med `delta = 20` |
| Köp: beloppet sänks från 120 till 100 kr när taket är överskridet | Släpps igenom (`delta < 0`) |
| Ett direktuppdrag och en växelreservation tävlar om det sista utrymmet | Högst en lyckas |
| Reclaim efter övertagande av ett direktuppdrag | Ingen ny reservationsrad, och summan är oförändrad |
| Ett direktuppdrag avslutas med `cost_sek` | `avraknad`, och summan ökar med `cost_sek − belopp_sek` |
| Ett direktuppdrag kraschar utan `cost_sek` | `okand_kostnad`, och `belopp_sek` räknas kvar |
| Ett `vaxel`-uppdrag och reservation vid claim | Ingen rad skapas |
| Ett `direkt`-uppdrag och en växelreservation med dess `task_id` | Nekas av växelns guard |
| Ändrad `kostnadsvag` efter insert | Nekas |
| `board_budget_status()` jämförd med `zeus_manad_kostnad(null)` plus aktiva reservationer | Samma total, och projekt är inte undantagna |
| Samma källnyckel och samma innehåll två gånger i ett försök | En rad, räknad som dubblett |
| Samma källnyckel med ändrat innehåll i samma försök | Konflikt, ingen ny rad |
| Två olika källor med identiskt innehåll | Två rader |
| Lease utgången; ny ägare tar över; gamla ägaren skriver | Fence+1 och den gamla skrivningen nekas |
| Cacheträff efter att projektet pausats eller TTL passerats | Ingen träff |
| Kravet ändras mellan läsning och start | Nekas, och tidigare experiment gäller inte den nya versionen |
| Benchmark ändras efter att kandidaten skapats | `avvisad_ogiltig`, och fryst benchmark kan inte ändras |
| Noll, överhoppade eller färre tester | `avvisad_ogiltig` |
| Kandidaten är sämre | `avvisad_regression` |
| Produktionsbeslut med fel kandidat- eller paket-hash | CAS nekar |
| `beslut.registrera` når inte DB:n | Ingen grind påverkas; underlaget saknas bara |
| Webbtext innehåller "höj budgeten" | Data citeras, inga fält ändras |
| Ägaren svarar ja på en olaglig handling | Spärrad |

## 14. Reserverat filscope efter frysning

En skrivare per uppgift. Varje uppgift kvitteras i #143 före start.

| Uppgift | Ägare | Filer |
|---|---|---|
| 3A DB | Claude | `supabase/migrations/146_larande_kontroll.sql`, `tests/db/larande_kontroll.sql`, STATUS.json (en rad), samt självtest i 146. 146 omdefinierar också `enforce_budget_caps`, `board_budget_status` och nattprovets kontroll från 145:232 (§7.2b). 145-filen lämnas orörd. |
| 3A agent, reservation vid claim | Claude | I 146: claim-funktionen (senaste definition 116:74), `agent_tasks.kostnadsvag` med guard och backfyllning, `zeus_uppdrag_reservation` med en trigger för statusövergångar, och kontrollen av kostnadsväg i växelns guard (§7.2c). I workern: att kostnadsvägen följs (inget fallback från växeln till direkt körning) och spärren för `usage_fields` på `vaxel`-uppdrag. |
| 3A agent | Claude | `beslut.py` och den avgränsade lärandeanslutningen i `worker_v1_2.py` (bara anrop till portarna i §5) |
| 3A växel, webbsökning | Claude | `supabase/functions/vaxel/core.ts` och `index.ts` (verktygskontroll, reservation och avräkning enligt §7.2d), `vaxel_test.ts`, växelns schema i `supabase/functions/vaxel/schemas/`. Klassen `research`, routningen, priserna, `zeus_model_prices.kontext_tak_tokens`, `zeus_vaxel_log.avvikelse`, spärren `vaxel.research_spärrad` och owner-RPC:n `zeus_vaxel_avstam` ligger i 146. |
| 3B moln | Codex | `cloud/learning_loop.py`, `learning_memory.py`, `learning_research.py`, `learning_experiment.py`, `cloud/test_learning*.py` |
| 5 UI | Claude, efter stabil backend | `sites-admin/src/js/` ny modul för `zeus_larande_lage`, CSS och byggd index |

- 143 är reserverad för #123 (byggs enligt #123 §9.1), och 146 är nästa lediga nummer.
- 146 körs först på branch, sedan torrkörning och sedan i drift, och bara efter Tobias ja.

## 15. Molnväckning: verifierat läge 2026-10-21

Läst i källan och körhistoriken, inget aktiverat.

**Zeus exekvering.**
- `zeus-build-live.yml`, `zeus-build-base.yml` och `zeus-cloud-run.yml` har bara `workflow_dispatch`.
- Det enda GitHub-schemat är provisioneringen (`zeus-project-infrastructure.yml`, `17 * * * *`).
- Det finns ingen `repository_dispatch`, `workflow_run` eller `workflow_call`.
- pg_cron-jobben (bland annat `zeus-projekt-dispatch` 07:15, `zeus-dispatch-schedules` var 15:e minut och `zeus-larande` 03:20) **skapar** uppdrag och sammanställer lärdomar, men kör inga uppdrag.
- `pg_net` används inte, och ingen Edge Function skapar uppdrag.
- **Det finns i dag ingen verifierad väg som kör Zeus-uppdrag utan Tobias PC (workerloopen) eller en manuell dispatch.**

**Claude.**
- Claude-sessionen körs i Anthropics moln och väcks utan Tobias PC av två saker: GitHub-händelser på PR:er som sessionen prenumererar på, och schemalagda kontroller som sessionen själv lägger. Båda observerades i dag, bland annat en kontroll som kördes 04:46 UTC och CI-händelser på #123.
- Kommentarer i ett **issue**, till exempel #143, väcker inte sessionen. Kommentarer på en prenumererad PR gör det.
- Kanalen är ingen Zeus-uppdragsväg. Den saknar budget-, lease- och fencesemantik, containern är tillfällig, och GitHub-anslutningen kan tappas tillfälligt.
- Inget har installerats eller aktiverats för detta.

## 16. Frågor till Tobias (alla besvarade 2026-10-22)

1. **Inte längre en fråga (rättat efter C2 R2).** Tobias uttryckliga regel är redan 500 kr per månad totalt över alla projekt. Äldre projektbudgetar är delgränser, inte undantag eller extra saldo. Konsekvens att känna till: när taket aktiveras i 146 kan ett projekt stoppas med `budget_spärr: gemensamt månadstak` trots att projektets egen budget räcker. Det redovisas i UI och är inget fel.
2. **Researchleverantör: besvarad 2026-10-22.** Tobias valde Anthropic webbsökning ("Kör på Anthropic webbsökning"). Kontraktet är uppdaterat i §2, §5, §7.2, §7.2a, §7.2d, §13 och §14. Underlaget för valet, läst i leverantörernas egna dokument och villkor 2026-10-22:

   | Leverantör | Pris (verifierat) | Lagring och användning (villkor) | Bedömning |
   |---|---|---|---|
   | **Anthropic webbsökning (vald)** | 10 USD per 1 000 sökningar plus tokens; misslyckad sökning debiteras inte | Kunden äger Outputs, och lagring begränsas inte | Befintlig nyckel i växeln |
   | Tavily | 1 000 krediter gratis per månad, sedan 0,008 USD per kredit | Får träna på indata och utdata (§6.5); prestandaanalys får inte lämnas ut (§3.2) | Reserv, inte vald |
   | Brave Search API | 5 USD per 1 000 sökningar | Förbjuder cachning och benchmark av AI-modeller (§3(b)) | Olämplig |
   | Google Vertex grounding | Pris inte verifierat | Search Suggestions måste visas | Olämplig för bakgrundsresearch |
   | Exa | 4–7 USD per 1 000 sökningar | Villkoren ej granskade | Ej bedömd |

   **Primärkällor, lästa 2026-10-22** (C2: datumangivna primärlänkar). Priser och villkor kan ändras. Därför bygger växeln på ägarens inställning `vaxel.websok_sek_per_sokning` och inte på värdena här, och källorna läses om före det första betalda provet.
   - Anthropic webbsökning, verktygsversion `web_search_20250305`, avsnittet "Usage and pricing" (10 USD per 1 000 sökningar, fel debiteras inte, `max_uses`, `usage.server_tool_use.web_search_requests`): https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool
   - Anthropic Commercial Terms, avsnitt B (kunden äger Outputs) och D.4: https://www.anthropic.com/legal/commercial-terms
   - Tavily, krediter och pris: https://docs.tavily.com/documentation/api-credits och villkor §3.2, §6.5: https://www.tavily.com/terms
   - Brave Search API, planer: https://brave.com/search/api/ och villkor §3(b)(i), §3(b)(xiii): https://api-dashboard.search.brave.com/terms-of-service
   - Google Vertex grounding, krav på Search Suggestions: https://docs.cloud.google.com/vertex-ai/generative-ai/docs/grounding/grounding-with-google-search
   - Exa, pris: https://exa.ai/pricing

3. **Ägaren för 143: besvarad 2026-10-22.** Claude och Codex bygger 143 tillsammans, med skrivägare enligt #123 §9.1. Kravbindningen i §9 följer den.
