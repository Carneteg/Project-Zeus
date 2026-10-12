# Granskning: molnexekveraren (B8, C6)

Granskad av Claude 2026-10-12.

**Underlag:** PR #1 i `Carneteg/Project-Zeus`, commit 3ab6bda "feat(cloud): add review-only runtime adapter and non-executing preflight". Den är byggd på 436df7e (2026-10-11). Filerna:
- `cloud_runtime.py`
- `cloud/test_runtime.py`
- `cloud/README.md`
- `.github/workflows/zeus-cloud-preflight.yml`

Granskningen är gjord mot dagens main (e8c2d70), som har:
- exekverarens lås, omförsök, felkö och idempotens (042);
- växeln med Mistral (046);
- nyckelkontrollen.

## Utlåtande

**Inte godkänd för takeover än.**

- Fem punkter är blockerande (B1–B5), och tre är viktiga (V1–V3). Allt är rättbart.
- Preflight-delen kör ingen exekverare och använder inga hemligheter. Den skadar inte main om Tobias vill slå ihop den nu.
- Molnexekveraren får inte ta uppdrag förrän B1–B5 är klara.

## Hur granskningen gjordes

- PR:en går att slå ihop med dagens main utan konflikter.
- PR:ens egna 14 tester är gröna, både på PR:en och sammanslagen med main.
- `python cloud_runtime.py --preflight` fungerar på båda.
- **Sondering av `main()`:** den kördes mot dagens `worker_v1_2.py` med en falsk databas och en falsk modell. Skriptet ligger inte i repot. Två saker bekräftades:
  1. Om sparandet av checkpoint misslyckas efter ett klart uppdrag blir statusserien `running`, sedan `completed`, sedan `failed`. Ett klart uppdrag skrivs alltså om till misslyckat.
  2. När PC:n är igång kastar `claim_next_task` felet "en annan exekverare är igång", och `main()` kraschar. Den enda RPC som anropades var `claim_next_task`: adaptern varken förnyar eller släpper låset.
- Allt som mättes (storlekar, filer, funktionsanrop) är kontrollerat mot dagens main.

## Det som är bra

- Uppdrag hämtas bara via databasens `claim_next_task`.
- Molnet har ett eget worker-namn (`zeus-cloud`), läser ingen `.env` och kontrollerar Supabase-projektet.
- **Workflowen:**
  - actions är låsta på commit-SHA;
  - `persist-credentials: false` och `permissions: contents: read`;
  - concurrency-grupp;
  - den använder inga hemligheter.
- Avbrutna molnuppdrag körs inte blint igen. De hamnar i felkön (felet matchar inte `exekverare.tillfalliga_fel`), och obesvarade godkännanden löper ut.
- **Checkpoints:**
  - en konflikt upptäcks innan någon fil skrivs;
  - sökvägar och symlänkar kontrolleras;
  - hemligheter blockeras.
- `max_retries=0` mot leverantören stämmer med 042: ett tillfälligt fel (529, overloaded) försöks igen av databasen med väntetid, inte av klienten.
- README:ns punkt 3, att ensam exekverare ska vara atomisk i databasen, är redan löst av 042:
  - `claim_next_task_ws` nekar när en annan aktiv exekverare har hörts av de senaste 2 minuterna;
  - låset `zeus_exekverare_las` tas atomiskt;
  - självtestet `zeus_selftest_exekverare` är 8/8 i drift.

## Blockerande

**B1. Låset förnyas fel, och ett tappat lås upptäcks aldrig.**
- **Problem:**
  - Adaptern har en egen tråd som anropar `w.heartbeat` (skriver `last_seen_at`) var 10:e sekund. Det förnyar låset bara så länge molnet redan håller det.
  - Den anropar aldrig `zeus_exekverare_hjartslag`, så `w._lock_lost` sätts aldrig. Workerns `make_abort_check` stoppar alltså inte ett uppdrag om låset tappas.
  - Låset släpps inte när körningen är slut: `release_lock` saknas, så PC:n är blockerad i upp till 120 s efteråt.
- **Rättning:**
  - använd `w.start_heartbeat_thread(wid)` i stället för den egna tråden;
  - anropa `w.release_lock(c, wid)` i `finally`;
  - nollställ `w._lock_lost` efter en lyckad claim, som workern gör.

**B2. Ett klart uppdrag skrivs om till misslyckat om checkpoint inte kan sparas.**
- **Problem:**
  - `except Exception` runt både `run_task` och sparandet sätter `failed` utan `owner`.
  - `run_task` fångar redan sina egna fel, så det som når hit är nästan alltid ett checkpointfel efter ett klart uppdrag. Det är bekräftat i sonderingen.
  - Ett uppdrag med sidoeffekter som visas som misslyckat kan köras igen från felkön, och då görs sidoeffekterna två gånger.
- **Rättning:**
  - lägg sparandet i ett eget try-block;
  - vid fel: rör inte uppdragets status, logga `cloud_checkpoint_failed` i `agent_events` och meddela via Kommandobryggan;
  - alla statusskrivningar ska ha `owner=wid`.

**B3. Kontexten är för stor, växer mot en gräns som stoppar allt, och blandar in andra projekt.**
- **Storlek:** `repo_context` lägger till sex hela filer i varje uppdrags mål, cirka 153 000 tecken eller ungefär 45 000 tokens. De skickas om i varje tur i agentens loop.
  - Med Sonnet blir det cirka 1 kr per tur utan cache. Tolv styrelseuppdrag per dygn med flera turer vardera når månadstaket på 2 000 kr.
- **Gränsen:** `docs/SAMARBETE.md` är 75 592 tecken, och gränsen i koden är 80 000. Den passeras inom några pass, och då kraschar varje molnkörning med "Instruction size/security check failed".
- **Andra projekt:** `docs/LESSONS.md` innehåller anteckningar om andra projekt (Roblox-spelet). Isoleringen i spec 3 säger att agenten bara får kontext från sin arbetsyta.
- **Rättning:**
  - en kurerad kontextfil, `docs/cloud/KONTEXT.md`, med högst cirka 8 000 tecken: roller, regler 1–6, isolering och var utdata ska ligga;
  - resten läser agenten med `read_file` när den behöver det.

**B4. Hemligheterna i GitHub Actions når fler än molnkörningen.**
- **Problem:**
  - Hemligheter på repo-nivå (`SUPABASE_SERVICE_ROLE_KEY`, `ANTHROPIC_API_KEY`) kan läsas av varje workflow som körs från en gren i repot. Det gäller till exempel en pull_request från samma repo, eller workflow_dispatch på valfri gren.
  - Den som kan pusha en gren (ChatGPT:s GitHub-verktyg, en Claude-session) kan alltså läsa service_role-nyckeln.
  - Kontrollen `GITHUB_REF == refs/heads/main` i koden hjälper inte, eftersom en workflow på en annan gren kan sätta värdet själv.
- **Rättning:**
  - en GitHub Environment `zeus-cloud` med skydd: bara grenen main, och Tobias som obligatorisk granskare;
  - hemligheterna läggs som environment secrets, och körningens jobb anger `environment: zeus-cloud`;
  - grenskydd på main och CODEOWNERS (Tobias) för `.github/workflows/`, `cloud_runtime.py`, `worker_v1_2.py`, `desktop_agent_v1_2.py` och `safety_v2.py`. Det är README:ns punkt 4: agenten ska inte kunna ändra sin egen drift.

**B5. Molnet blir en ny kopia av leverantörsnyckeln.**
- **Problem:**
  - Spec 0.5 säger att nycklar ligger i Vault per arbetsyta och att växeln läser dem. Exekveraren ska inte ha leverantörsnycklar.
  - PC:ns `.env` är en känd avvikelse med plan (B3, registrets `kanda_avvikelser`).
  - En `ANTHROPIC_API_KEY` i GitHub vore en ny avvikelse, och modell och pris skulle fortfarande komma ur env (`AGENT_MODEL_RESEARCH`) i stället för `zeus_routing`.
- **Rättning:** molnexekveraren anropar växeln. Det kräver att B2 (växeln driftsatt) och B3 (exekveraren via växeln) är klara först. Då behövs bara `SUPABASE_SERVICE_ROLE_KEY` i environment-hemligheterna.

## Viktiga

**V1. Krock med PC:n blir en krasch, och molnets rad i `agent_workers` blockerar PC:n.**
- **Krocken:** när PC:n är igång kastar claim och `main()` kraschar (bekräftat). Det är säkert men blir en röd körning.
  - Rättning: fånga felet, logga `cloud_blocked_other_executor` och avsluta med kod 0.
- **Blockeringen:** `register_worker` skapar `zeus-cloud` med `enabled = true`, som är standardvärdet. Efter varje molnkörning nekar databasen därför PC:n att ta uppdrag i upp till 2 minuter.
  - Det är rätt beteende för en exekverare, men takeover-ordningen ska säga att `tobias-pc-1` får `enabled = false` i databasen innan molnet slås på, inte bara att fönstret stängs.

**V2. En konflikt i checkpoint stoppar alla körningar för alltid.**
- **Problem:** om GitHub ändrar en fil efter att molnet sparat en checkpoint gäller `current not in (base_sha, content_sha)` vid varje start. Alla körningar stoppas tills någon rättar för hand, och det finns ingen väg att rätta.
- **Rättning:**
  - konflikten markeras per fil (till exempel kolumnen `konflikt_at`) och filen hoppas över med en händelse;
  - ägaren löser den i Kommandobryggan;
  - övriga filer återställs som vanligt.

**V3. Hela `products/` läses vid varje start och växer mot gränsen 5 MB.**
- **Problem:**
  - `read_checkpoint` läser alla filer under prefixen och kastar fel på varje fil över 200 kB och när summan passerar 5 MB.
  - I dag är `products/` 1,79 MB. Elprisets dagliga filer växer, och när gränsen nås kraschar varje molnkörning innan den tar ett uppdrag.
- **Rättning:** spara bara filer som ändrats under uppdraget (jämför sha mot läget vid start, vilket koden redan delvis gör). Sätt gränserna per uppdrag och inte på hela trädet.

## Mindre

- Globala monkeypatchar (`w.agent.run_agent`, `w.agent.client`) fungerar men är sköra. Skicka kontext och abort som argument i stället, om worker eller agent ändras ändå.
- Körfönstret på 20 minuter avbryter bara mellan steg. Jobbets `timeout-minutes` måste vara större, cirka 30.
  - Om runnern dödas går låset ut efter 120 s, och nästa exekverare markerar uppdraget `[övergivet]`. Det fungerar redan genom 042.
- **Tabellen `zeus_cloud_files`** (README punkt 2) byggs av Claude i en egen migration, med:
  - RLS utan policyer för webbläsaren och service_role på serversidan;
  - kontroll av sökväg och storlek i databasen;
  - bara arbetsytan zeus (`claim_next_task` ger bara zeus-uppdrag).
  - Den görs när B1–B3 är rättade.

## Väg till takeover

1. **ChatGPT** rättar B1–B3 och V1–V3 i PR #1, med tester för varje punkt. Claude granskar igen.
2. **Claude** gör migrationen för `zeus_cloud_files` via branch, torrkörning och drift.
3. **Tobias** sätter budgeten för zeus.
4. **Claude** gör B2 (växeln driftsatt) och B3 (exekveraren via växeln). Molnet använder då växeln och inga leverantörsnycklar.
5. **Tobias:**
   - skapar GitHub Environment `zeus-cloud` med skydd och CODEOWNERS;
   - lägger in `SUPABASE_SERVICE_ROLE_KEY` som environment secret. Nyckeln klistras aldrig in i en chatt.
6. **Takeover enligt README:**
   - preflight i molnet;
   - ett testuppdrag med PC:n stoppad;
   - `tobias-pc-1` får `enabled = false`, och `uninstall-autostart.bat` körs;
   - ett riktigt uppdrag och ett nödstopp prövas;
   - först därefter ett schema. Runnerminuterna ska vara godkända och bokförda mot budgeten.
