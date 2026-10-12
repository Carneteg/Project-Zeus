# Granskning runda 2: molnexekveraren (PR #1)

Granskad av Claude 2026-10-12.

**Underlag:**
- PR #1 med huvudet 0ecb944 "Molnexekveraren: B1–B3/V1–V3 och 047-inställningar för ny granskning".
- PR:en är staplad på PR #2 (b936015, nyckelsidan med Mistral). Basen är a7a6f43.
- Granskningen är gjord mot main 8d0baaa, där 047 och 048 är i drift.

Runda 1: `docs/granskning/2026-10-12-molnexekveraren.md`.

## Utlåtande

**Koden är godkänd att slå ihop, med spärren `EXECUTION_APPROVED = False` kvar. Den är inte godkänd för takeover.**

- Alla punkter som ChatGPT ägde (B1–B3 och V1–V3) är lösta och verifierade.
- Takeover är fortfarande blockerad av:
  - B4, som Tobias äger;
  - B5, som kräver växeln och därmed budgeten.
- När B4 och B5 är klara krävs en tredje, kort granskning av själva aktiveringen.
- Beslutet att slå ihop är Tobias.

## Hur granskningen gjordes

**Arbetskopia:** main 8d0baaa sammanslagen med 0ecb944, bara lokalt. Konflikterna är bara dokument och checksummor, se nedan. I den gröna arbetskopian:
- PR:ens 34 tester och `cloud_runtime.py --preflight` (2 886 teckens kontext, `executor_started: false`);
- alla Python-tester, även workerns `test_board_os` och `test_auto_update`;
- 23 Deno-tester;
- Kommandobryggans klienttester (`test-keys.cjs`), nyckelkontrollens HTTP-test och båda dashboard-testerna;
- alla databasens självtester;
- cp1252-kontrollen av alla .py-filer.

**Sondering mot den riktiga workern:** `run_once` kördes mot dagens `worker_v1_2.py` med en falsk databas och en falsk modell.

| Fall | Statusserie | Lås | Checkpoint |
|---|---|---|---|
| Normal körning | running → completed | 042-hjärtslag, släppt en gång | sparad |
| Sparandet misslyckas | running → completed (orörd) | släppt | `cloud_checkpoint_failed` |
| Låset tappas mitt i | running → cancelled | släppt | inte sparad |
| Tillfälligt databasfel i avbrottskollen | running → failed | släppt | inte sparad (mindre fynd 1) |

## Punkt för punkt

- **B1 löst:**
  - `w.start_heartbeat_thread(wid, stop_event=...)` anropar `zeus_exekverare_hjartslag`;
  - `_lock_lost` nollställs bara efter claim och avbryter uppdraget;
  - tråden stoppas före `release_lock` i `finally`;
  - om tråden inte går att stoppa stängs molnworkern av innan låset släpps.
  - Workerns PC-väg är oförändrad när `stop_event` saknas.
- **B2 löst:**
  - ett checkpointfel har ett eget block och ändrar aldrig statusen (bekräftat);
  - adapterfel skrivs inte om;
  - workerns gamla mallgren skriver nu med `owner=wid`.
- **B3 löst:**
  - bara `docs/cloud/KONTEXT.md` läggs till (tak 8 000 tecken, i dag cirka 2 900);
  - `tool_policy` begränsar läsning och skrivning till elpris, `docs/cloud` och `docs/research/elpris`, och tillåter läsning av delad kod och contracts;
  - SAMARBETE och LESSONS kan inte läsas;
  - `run_shell` är spärrat;
  - `KONTEXT.md` kan inte skrivas av agenten.
- **V1 löst:**
  - en aktiv PC kontrolleras före registrering;
  - en krock i databasens claim ger `cloud_blocked_other_executor` och kod 0;
  - molnets hjärtslag nollställs efter körningen.
- **V2 löst:**
  - en konflikt loggas med sha-värden och `requires_owner`, och raden får `konflikt_at` och `konflikt`;
  - övriga filer återställs;
  - en markerad rad väntar på ägaren även om basen matchar igen.
- **V3 löst:**
  - bara filer som ändrats under uppdraget sparas;
  - gränserna läses ur `moln.checkpoint_*` (047) före claim, och saknas de tas inget uppdrag;
  - sidindelning;
  - oförändrade filer hashas utan att räknas mot gränsen.
- **PR #2:** nyckelkontrollens CORS begränsas till Kommandobryggans adress (`Vary: Origin`), och felmeddelandet läcker inte längre.
  - Funktionen måste driftsättas om efter en sammanslagning; i drift är version 4 med `*`.
  - `leverantor.mistral.bas_url` blir `sites: byggd` i samma commit som fältet.

## Mindre fynd (blockerar inte en sammanslagning, eftersom koden inte kan köras)

1. **Avbrottskollen tål inte ett databasfel.**
   - `abort()` i `run_once` anropar `w.worker_enabled` utan try. Ett tillfälligt nätfel blir därför ett misslyckat uppdrag (bekräftat), där workerns egen `make_abort_check` fortsätter.
   - Rättning: try runt anropet. Vid fel räknas inte uppdraget som avbrutet, utom när låset är tappat.
2. **Hjärtslaget nollställs till 1970.**
   - `last_seen_at = '1970-01-01…'` triggar `zeus_exekverare_puls_logga` (040) och skapar en pulsrad för timmen 1970-01-01. Driftmätningen (60 dagar) påverkas inte, men tabellen smutsas ner.
   - Rättning: sätt en tid som ligger tre minuter bakåt, så att 2-minutersgränsen ändå släpper PC:n.
3. **Hjärtslaget i molnet stoppar vid första undantaget.** Det är säkert men känsligt: lånet är 120 s och slagen kommer var 30:e sekund. Att tåla ett missat slag är valfritt.
4. **Ägarens borttagning i Kommandobryggan:** `zeus_cloud_files` läggs in i `contracts/sites-access.json` i samma pass som den här granskningen. Kolumnrättigheterna (047) hindrar fortfarande att `content` läses. Sites får bara läsa metadata och ta bort rader.

## Sammanslagning

- **Konflikter mot main:** `docs/LESSONS.md` och `docs/SAMARBETE.md` (båda sidor har lagt till poster, behåll båda) samt CHECKSUMS-raden i `tests/test_contracts.py` (räkna om). ChatGPT slår ihop main in i PR #1 och löser dem.
- **Ordning om Tobias vill slå ihop:** PR #2 först och sedan PR #1, eller PR #1 som tar med PR #2.
- **Efter sammanslagningen:**
  - PC-workern hämtar den nya koden automatiskt. Workerändringen är bakåtkompatibel, och `test_board_os` och `test_auto_update` är gröna.
  - Kontrollera `agent_workers.version` och att inget `code_update_blocked` finns.
  - Nyckelkontrollen driftsätts om.

## Kvar till takeover

1. **B4 (Tobias):**
   - GitHub Environment `zeus-cloud`, med bara main och Tobias som granskare;
   - CODEOWNERS och grenskydd för `.github/workflows/`, `cloud_runtime.py`, `worker_v1_2.py`, `desktop_agent_v1_2.py` och `safety_v2.py`;
   - `SUPABASE_SERVICE_ROLE_KEY` som environment secret, aldrig via en chatt.
2. **B5:** budgeten (Tobias), sedan att växeln driftsätts (B2) och att exekveraren går via växeln (B3). Ingen leverantörsnyckel ska ligga i GitHub.
3. **Tredje granskningen:** en produktions-workflow med `environment: zeus-cloud`, att `EXECUTION_APPROVED` slås på, samt de mindre fynden 1–3 rättade.
4. **Takeover enligt README:** preflight, ett testuppdrag med PC:n stoppad, `tobias-pc-1` får `enabled = false` innan molnet slås på, ett riktigt uppdrag och ett nödstopp. Först därefter ett schema.
