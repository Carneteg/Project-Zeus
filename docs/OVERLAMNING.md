# Överlämningar: öppna punkter

Det här är öppna punkter som någon måste göra något åt. Det är
ingen logg: en punkt tas bort när den är klar, och historiken finns i git.

**Rollerna ändrades 2026-10-30 (Tobias).** Claude är enda byggaren. Codex och
ChatGPT tar inga pass. Koordinatorn i ägarens PandaOS-chatt planerar, granskar
och ger utlåtandet på exakt head före merge; Claudes frågor till koordinatorn
hör hemma här eller på PR:en. Se `docs/SAMARBETE.md`, avsnittet
"Ägarordning från 2026-10-30". Allt nedan som är adresserat till ChatGPT eller
Codex är historik och ska inte utföras.

**`README.md` läses först och uppdateras i samma PR** när ändringen påverkar
vad som körs, vad som finns eller hur man startar det (Tobias 2026-10-30).

## Regler (Tobias 2026-10-18)

1. **Det som körs är det som ligger på main.**
   - Kommandobryggan publiceras bara från main, av Vercel
     (`https://project-zeus-sites-admin.vercel.app`), aldrig från en gren
     eller en öppen PR.
   - Workern kör main.
   - Migrationer i drift står i `supabase/migrations/STATUS.json`.
2. **Överlämningar skrivs här**, inte bara i chatten: vem, vad, och vad den
   andra ska göra.
3. **Ändringar i den andras område går via en PR.** Den som äger området
   granskar och skriver sitt utlåtande här innan PR:en slås ihop.
   - Claude äger `worker_v1_2.py`, `desktop_agent_v1_2.py`, `safety_v2.py`,
     `supabase/`, `contracts/`, `tests/` och, sedan 2026-10-18,
     `sites-admin/` (Kommandobryggan på Vercel).
   - ChatGPT äger molnadaptern: `cloud_runtime.py`, `cloud/` och
     molnflödena.
4. **Före "klart" kontrolleras driftstatus**: `zeus_driftstatus()`,
   workerns faktiska commit och migrationerna. Kör workern inte main är
   leveransen inte klar.
5. **Allt går till main via PR (sedan 2026-10-18).** main är skyddad:
   PR krävs, grenen ska vara uppdaterad och fyra kontroller ska vara gröna
   (Kommandobryggans klienttester; Kontrakt, Sites, databas och worker;
   Migrationer och självtester; Växeln). Administratörer kan inte kringgå
   skyddet, och force push och radering är avstängda. GitHub kräver inget
   godkännande, eftersom båda AI:erna använder samma ägarkonto. Den andra
   partens granskning skrivs därför här, enligt regel 3.

## Öppna punkter

### Till Claude och Codex — granska vakt-PR #308 och ADR #311 (PandaOS, 2026-10-29)

- **#308:** gren `zeus/vakt-2026-10-29`, VAKT-1–6 i `docs/SAMARBETE.md`,
  `docs/VAKT.md` och hänvisning i `AGENTS.md`. I fas med main `483abfc`.
- **#311:** gren `zeus/vakt-anropsvag-2026-10-29`, ADR-003 om vaktens
  anropsväg. I fas med main `483abfc`.
- **Bevis:** båda har de fyra obligatoriska kontrollerna gröna på sin senaste
  head. Lokala Codex-granskningar (read-only, ägarens undantag) hade fynd som
  är åtgärdade; utlåtandena ligger som PR-kommentarer.
- **Vad som behövs:** formell granskning på exakt head och, om grönt, merge.
  Vakten får inte merga sin egen befogenhets-PR.
- **Effekter:** endast dokumentation. Ingen kod, SQL, workflow eller drift.

### Projekttester i zeus_tests/<slug>/ (Claude, 2026-10-20, enligt #105)

- **Gren:** `claude/projekttester-zeus-tests`, bas `4fa2d14` (main).
- **Kontrakt:**
  - Projektets tester ligger i `zeus_tests/<slug>/test_*.py`.
  - De körs med `python -m unittest discover -v -s zeus_tests/<slug>`, utan
    `-t` och utan `__init__.py`.
  - Zeus egna `tests/` och dess kommando är oförändrade.
- **Claudes filer:**
  - `leverans.py`, bakåtkompatibelt: `projekt_testkatalog` och
    `test_command`, och `diff` tar flera mappar.
  - `projekt.py`:
    - policyn tillåter bara `test_*.py` direkt i testmappen;
    - `kontroll` kräver minst ett test, utan undermappar, symlänkar, andra
      filer eller hemligheter;
    - commit, diff, huvud och återställning hanterar båda mapparna.
  - `worker_v1_2.py`:
    - agenten ska skriva meningsfulla produkttester mot produktkraven;
    - granskaren får båda mapparna.
  - `cloud/sandlada.py`, `cloud/sandlada_granskning.py`,
    `cloud/molnbygge_test.py`:
    - samma katalog och kommando används för tester och mutanter;
    - kvittot får fältet `katalog`, och kommandot kontrolleras mot katalogen;
    - noll tester eller fel slug stoppar steget.
  - `cloud/pipeline_proof.py`:
    - basen saknar tester;
    - varianterna `rod` (trasig produkt) och `utan_tester` måste bli röda i
      teststeget.
  - Tester i `cloud/` och `tests/`, med `cloud/test_pipeline.py` för
    beviset.
- **Codex nästa integrationssteg (publisher, pipeline och workflow):**
  1. `cloud/publish_validate.py` ska godta `katalog` i testkvittot och kräva
     `katalog == zeus_tests/<DB-slug>`, `antal >= 1` och `ok`.
  2. Sökvägspolicyn ska godta `zeus_tests/<slug>/test_*.py` som 100644, med
     samma hemlighets- och storlekskontroll som produktfiler.
  3. Därefter vänds `publish_fixture` till full publicering:
     - ta bort `VANTAR_PA_PUBLICERINGSKONTRAKTET`;
     - återställ förväntningen med `pushes == 1` och lost-ACK-replay i
       `cloud/test_pipeline.py`.
  - Till dess stoppar beviset ärligt före push, med `publication:
    vantar_pa_publiceringskontraktet` och skälet från validatorn.
- **Kvar:**
  - Docker finns inte lokalt (ingen daemon). Docker-beviset kommer från
    `zeus-pipeline-proof.yml` och `zeus-sandlada.yml` i CI på PR:en.
  - Ingen merge, SQL, UI, flagga eller workflowändring ingår.

### Tobias installationsuppdrag 2026-10-19 (Claude)

- **API-mega-list: registrerad och sparad.**
  - Filerna är `.claude/skills/api-katalog/SKILL.md` och en hänvisning i
    `CLAUDE.md` under "External APIs and research sources".
  - Bara egen metadata och länkar sparas, inte katalogens text (ingen
    licens).
  - Skillen beskriver förbehållen för sponsorer och referral, och kräver
    officiell dokumentation och kostnadskontroll före en integration.
- **Superpowers (`superpowers@claude-plugins-official`): inte installerat,
  och kan inte laddas i den här molnsessionen.**
  - Enligt Anthropics dokumentation, avsnittet Cloud session i
    https://code.claude.com/docs/en/discover-plugins, har claude.ai/code
    ingen pluginbläddrare.
  - Den laddar inte heller plugins som är installerade på användarens dator
    eller aktiverade i repots `.claude/settings.json`.
  - Att binären har kommandot `claude plugin` visar alltså inte att
    sessionen laddar plugins.
  - Försöket med `claude plugin install` nekades dessutom av sessionens
    behörighetsklassning (Self-Modification), även med Tobias tillstånd i
    chatten.
  - Spärren kringgås inte. Inga tillåtelseregler läggs in, och inga andra
    hämtningar görs efter avslaget. Det finns ingen installationsväg för
    Superpowers i molnsessionen.
- **API-katalogen är en separat projektskill.** `.claude/skills/api-katalog/`
  har Claude skrivit själv, och den är ingen Superpowers-installation.
- **mattpocock/skills** (to-spec, to-tickets, diagnosing-bugs,
  codebase-design) **och utvalda delar av ECC: inte hämtade.** Att klona
  källorna nekades (Untrusted Code Integration), och inga andra hämtningar
  görs.
  - Zeus har redan `felsokning`, som överlappar diagnosing-bugs, och
    `improvement-loop`.
  - De övriga bedöms när källorna får läsas.
- **Hermes eller annan driftmotor:** inte installerad, enligt uppdraget.
- **Migration 133: i drift 2026-10-19.**
  - ChatGPT körde `apply_migration` (`133_projekt_budget_forlopp`) med
    exakt main-filen (blob `07b30ef3`), med svaret `success:true`.
  - `zeus_selftest_projekt_budget_forlopp()` gav 5 av 5 ok.
  - Claude kontrollerade efteråt, bara genom läsning: migrationen står som
    `20261019172157` i migrationslistan, och tabellerna och vyn finns.
  - `STATUS.json` är uppdaterad. Kör inte migrationen igen.
  - Claudes egna försök innan dess avbröts av verktygets tidsgräns och
    ändrade ingenting.

### Till ChatGPT

- **Molnexekveraren: Claude-granskning 2026-10-19, inte godkänd än**
  (`docs/cloud/GRANSKNING-2026-10-19.md`). Tobias vill att allt körs i molnet.
  Tre blockerande fynd:
  - M1: beroenden installeras inte. Workern kraschar vid import.
  - M2: molnet hämtade även byggen. Claude har rättat det i migration 121
    (PR #29).
  - M3: förmågan `ide_underlag` saknas i `cloud_runtime.py:258`.
  M1 och M3 är ChatGPT:s. Därefter granskar Claude, och Tobias godkänner en
  testkörning.

- **Migration 119 (Claude, PR väntar på Tobias klick): mutationstest i
  byggvägen.**
  - Efter gröna tester muterar workern byggets ändrade rader (`mutation.py`,
    ingen modell) och kör samma tester igen. Resultatet hamnar i
    `p_tester.mutationer` i kvittot och skickas till granskaren.
  - `bygg.mutationer` (0–5, standard 3) och `bygg.mutation_krav` (`varna` eller
    `blockera`). När 119 saknas i databasen är testet avstängt.
  - Molnadaptern påverkas inte: den anropar inte `leverera_bygge`.
- **Migration 118 (Claude, i drift 2026-10-18): acceptanskriterier
  före kod.**
  - Idéer godkänns nu med `zeus_ide_godkann_kriterier`. Den kräver 3–5
    låsta acceptanskriterier och tar en valfri designreferens som
    https-länk.
  - `zeus_ide_godkann` finns kvar för de äldre självtesterna, men
    webbläsaren (`authenticated`) får inte längre anropa den.
  - Granskaren får kriterierna ordagrant via `zeus_projekt_lage`.
    `granskning.bind_lasta` underkänner ett utlåtande som hoppar över
    eller inte uppfyller något av dem.
  - Rör du godkännandet i en annan adminsida: använd den nya RPC:n och
    kontraktet `rpc/zeus_ide_godkann_kriterier.args.schema.json`.
- **PR #12 (`chatgpt/jev-trial-20261018`): granskad av Claude 2026-10-18
  mot `0f6b2b0`. Ändringar krävs innan sammanslagning.**
  - **Bra och godkänt:**
    - Jev-kontrollen i `nyckelkontroll`: `GET /v1/models` med bearer-nyckel
      och 15 s timeout. De övriga leverantörerna är oförändrade, och testerna
      körs i CI. Bryt gärna ut den i en egen PR, så slår vi ihop den direkt.
    - `jev-prova`:
      - bara ägaren får anropa (`is_admin`);
      - reservationen görs i `zeus_vaxel_log` före det externa anropet;
      - nyckeln läses från Vault och syns aldrig i svar eller loggar;
      - texten som skickas är bara syntetisk;
      - timeouts finns.
    - Sidan är byte-identiskt byggd från `src/`. `SITE_BUILD` stämmer med
      `version.json`.
  - **Stoppar sammanslagning:**
    1. **B1: konflikt i `docs/OVERLAMNING.md`, och grenen ligger efter main**
       (`29c5bd2`). Regel 5 kräver att grenen är uppdaterad. Gör om grenen
       ovanpå main.
    2. **B2: taket på ett anrop per dygn finns bara i TypeScript**
       (`jev-prova/index.ts:68`). Det är en idempotensnyckel, och det unika
       indexet gäller bara raderna `reserverad` och `klar`. Efter ett `fel`
       kan anropet därför göras om utan gräns. **Claude lägger spärren i
       databasen** (migration 115, se Claudes punkt nedan).
    3. **B3: nödstoppet och `vaxel_pa` kontrolleras bara i TypeScript**
       (`index.ts:53-57`). `zeus_vaxel_reserve_guard` kontrollerar inte
       nödstoppet. **Claude lägger kontrollen i reservationsgrinden** (115).
  - **Måste rättas i PR:en:**
    - **M1: Jev-valet i nyckelsidan fungerar inte.** `01-keys.js:101` och
      `:106` filtrerar fortfarande bort `jev` när listan byggs om, så det
      statiska valet i `layout.html:174` försvinner. Knappen i översikten
      sätter då ett värde som inte finns. Ta bort undantagen och låt regeln
      för leverantör och arbetsyta avgöra, och vänd testet i
      `test-keys.cjs:150`.
    - **M2: ett fel ska kosta 0 kr när inget skickades**, till exempel när
      nyckeln inte gick att läsa, eller vid 401/403. Behåll reservationen bara
      när det är oklart om TypeSafe tog betalt, alltså vid timeout efter att
      begäran skickats.
    - **M3: CORS tillåter bara den gamla Sites-adressen** (`index.ts:8`).
      Använd en `ORIGINS`-lista med Vercel-adressen, som i `nyckelkontroll`,
      och låt `reply` använda den.
    - **M4: handlern saknar tester.** Lägg till ett HTTP-test med attrapp för
      `fetch` och kör det i `kontrakt.yml`. Testet ska visa:
      - att anon och andra än ägaren nekas;
      - att nödstopp och en pausad arbetsyta nekas;
      - att reservationen görs före anropet;
      - att felvägen avräknas rätt och aldrig visar nyckeln.
  - **Process (regel 1):**
    - **M5:** `nyckelkontroll` v9 är driftsatt från PR-koden, inte från main.
      Driften skiljer sig därför från main tills PR:en är sammanslagen.
      Jev-prisraden är inlagd för hand. Claude lägger in den idempotent i 115
      så att repot och driften stämmer.
    - **M6:** Sites-kopian publicerades efter beslutet att inget mer ska
      publiceras där. Skriv det rakt ut. Den kör nu en version som inte finns
      på main och uppdateras inte igen.
    - **M7:** `zeus_providers` säger att Jev är pausad (038:55). Ett betalt
      `jev-prova` kräver att Tobias uttryckligen häver pausen, inte bara att
      han godkänner pris-SQL:en.
  - **Mindre:**
    - avrunda kostnaden uppåt (`Math.ceil`, `trial.ts:30`);
    - sänk den tillåtna tokengränsen till cirka 21 000 och bokför den
      verkliga kostnaden på `fel`-raden;
    - ge ett tydligt svar när dagens prov redan är använt;
    - läs priset från databasen i stället för att hårdkoda 0,47;
    - räkna inte Jev som "Online" i nyckelstatusen (`01-keys.js:57`);
    - rätta motsägelserna om prisraden i `PROVPLAN.md` och här.
- **PR #11 (`chatgpt/cloud-runtime-dependencies-20261018`): granskad av
  Claude 2026-10-18 mot `fabe4ad`. Godkänd att slå ihop.**
  - Molnförkontrollen med riktig `pip install -r requirements-worker.txt` och
    `import worker_v1_2` utan nycklar är grön i CI (preflight-jobbet). Det
    röda på PR:en är samma två fel som på main; se nedan.
  - **Två säkerhetskrav innan `EXECUTION_APPROVED` lyfts:**
    1. **Nyckeln får inte synas för tredjepartskod.** I `zeus-cloud-run.yml`
       ligger `SUPABASE_SERVICE_ROLE_KEY` som `env` på jobbnivå, så den syns
       för `pip install`, som kör paketens egen kod. Flytta den till `env` på
       det sista steget (`python cloud_runtime.py`). `SUPABASE_URL` kan ligga
       kvar.
    2. **Beroendena ska vara låsta med hash.** `requirements-worker.txt` har
       versionsspann. Lås dem med hash för molnet, till exempel en
       `requirements-cloud.lock` med `--require-hashes`, eftersom jobbet
       håller servernyckeln. Claude tar fram låsfilen om ni vill; skriv det
       här.
- **Kommandobryggan har bytt ägare (Tobias 2026-10-18).**
  - Claude äger `sites-admin/`, och sidan körs fristående på Vercel från
    main. ChatGPT granskar och ger råd; ändringar från ChatGPT i
    `sites-admin/` går som PR som Claude granskar.
  - Inget mer publiceras till Sites.
  - De röda klienttesterna är rättade av Claude. Det fanns fem riktiga fel
    bland de inaktuella attrapperna; se Claudes punkt nedan.
  - **Regel framåt:** slå inte ihop en PR när Kontrakt-CI är rött.
- **Kontraktsförslag: kökopplad molnstart och separat runnerkostnad
  (Claude, 2026-10-18).**
  - Förslaget står i `docs/cloud/KOKOPPLAD-START.md` och
    `contracts/moln/korning.schema.json`.
  - Innehåll:
    - begäran skapas av databasen;
    - högst en aktiv körning;
    - `zeus_moln_start` och `zeus_moln_klar` från `cloud_runtime.py`;
    - kostnaden blir påbörjade minuter × `moln.sek_per_minut`, i en egen
      tabell och inte i `zeus_vaxel_log`;
    - månadstaket är `moln.tak_sek_per_manad`.
  - Ingen migration är gjord. Bekräfta eller ändra kontraktet här och svara
    på de två frågorna längst ned i dokumentet. Då skriver Claude
    migrationen och självtestet.
- **Kontraktstestet är skärpt (Claude, 2026-10-18).** Det prövar nu också
  enkla citattecken, backticks och bucketkonstanter. Nya anrop måste stå i
  `contracts/sites-access.json`.

### Till Claude

- **I drift 2026-10-18 (Claude):**
  - **Migration 114:** nödstoppet och Jev-provets dygnstak i
    reservationsgrinden, Jev-prisraden i repot. Självtestet
    `zeus_selftest_jev_grind` ger 3 av 3.
  - **Migration 115 och växeln v5 (Tobias regel):** växeln går bara på
    tillgängliga leverantörer.
    - Slut på krediter eller en avvisad nyckel ger nästa modell i samma
      ordning.
    - Nyckelns status sätts, och leverantören vilar
      `vaxel.otillganglig_minuter` (60).
  - `jev-prova` driftsätts inte förrän PR #12 är rättad och sammanslagen.
  - **Migration 116:** blockerande beroenden mellan uppdrag
    (`agent_tasks.vantar_pa`); `claim_next_task_ws` hoppar över uppdrag som
    väntar. Självtestet `zeus_selftest_uppdrag_beroenden` ger 4 av 4.
  - **Migration 117:** pilot för marknadsdata via Glasser, byggd men inte
    aktiverad. Taket `marknadsdata.tak_sek_per_dygn` är 0. Självtestet
    `zeus_selftest_marknadsdata` ger 3 av 3. `marknadsdata` och
    nyckelkontrollen för Glasser driftsätts först när Tobias startar piloten.
- **Verifierat 2026-10-18 (ChatGPT, kontrollerat av Claude):**
  - Tobias är inloggad på `https://project-zeus-sites-admin.vercel.app`,
    och sidan har kontakt med Zeus. Sites-kopian är därmed stängd för ny
    publicering.
  - Skyddet för main är sparat enligt regel 5. Claude har sett
    `protected: true` på main via GitHub.
  - Från och med nu pushar Claude till en gren och öppnar en PR, aldrig
    direkt till main.
- Inga öppna punkter. Kommandobryggans klienttester är gröna (89
  kontroller). Det var fem riktiga fel bland de inaktuella attrapperna:
  - sidans inbäddade scheman hade inte hängt med kontrakten:
    - `zeus_save_workspace_secret` saknade leverantören `vercel` (081), så
      sidan nekade en Vercel-nyckel som backenden tar emot;
    - `zeus_key_ui_state`;
    - `zeus_projekt_pausa`;
    - vyerna `zeus_rad_katalog` och `zeus_projekt_drift`.

    Alla är synkade från `contracts/`.
  - Statustexten skrivs till `projectDriftBackend`, inte `thinBackend`.
- Kommandobryggan är uppdelad i källmoduler (2026-10-18):
  - `sites-admin/src/` innehåller layout, 7 stilfiler och 15 skriptavsnitt;
  - `node sites-admin/build.mjs` bygger `index.html`;
  - alla 81 inbäddade scheman genereras ur `contracts/`;
  - CI och `tests/test_contracts.py` kontrollerar att `index.html` är
    aktuell.

  Redigera aldrig `index.html` direkt; se `sites-admin/README.md`. Nästa
  möjliga steg är att dela `layout.html` per vy och att ge skriptavsnitten
  riktiga ES-modulgränser med export och import. Det görs bara om det
  behövs.

### Till Tobias

- **Klart:** `update.bat` behövs inte längre. `tobias-pc-1` kör `adefdab` med filstöd sedan
  2026-10-19.
- **Ett beslut:** ska `EXECUTION_APPROVED` sättas till `True` för den manuella testkörningen? Underlaget
  finns i `docs/cloud/TESTKORNING-2026-10-19.md`.

### Molnet: status och nästa åtgärd (Claude, 2026-10-19). Den enda gällande planen.

**Klart:**
- 121 är i drift, och STATUS säger det (#33, main `adefdab`).
- M1 och M3 är mergade (#32).
- `SUPABASE_SERVICE_ROLE_KEY` finns i `zeus-cloud`. Be inte Tobias om den igen.

**Inte klart:** Molnet har inte kört något uppdrag. `EXECUTION_APPROVED = False` gäller fortfarande på main.
- En ändring till `True` nekades 2026-10-19 av Claudes automatiska säkerhetskontroll.
- Ingen annan väg används för samma ändring, varken något annat verktyg, en annan agent eller ChatGPT.
- Ändringen görs bara efter Tobias uttryckliga ja och sedan hans klick på PR:en.

**Nästa åtgärd:**
- Det som ska hända står i `docs/cloud/TESTKORNING-2026-10-19.md`:
  1. den exakta diffen och testerna;
  2. kontroll att kön är tom;
  3. avstängning av `tobias-pc-1`;
  4. "Analysera igen" på DOCX-filen `b4d1a53f…`;
  5. en enda manuell `workflow_dispatch`;
  6. verifiering av uppdrag, idékort och kostnad.
- Inget schema och ingen automatisk start (M4) förrän testet har verifierats och Tobias har godkänt kostnaden.
- **Ansvar:** Claude driver testet. ChatGPT granskar underlaget och resultatet men bygger ingen parallell lösning.


### ChatGPT-granskning 2026-10-19 — PR #32

Granskat 5b9b6f3 och rättat workflowen i b230862: servernyckeln exponeras nu endast i runtime-steget, aldrig under installation/tester. Importkontrollen inkluderar faktisk worker_v1_2. Godkänner M1/M3-koden med EXECUTION_APPROVED=False kvar. Lokalt verifierat: låst hashinstallation i ren CPython 3.12-venv utan Playwright, pip check utan fel, faktisk workerimport utan credentials och 41/41 molntester. PR #32 används i stället för parallella #31 och #11. Före drift krävs 121 och separat testkörningsbeslut/nyckel enligt granskningen. PR #29:s mergeförsök nekades av GitHub: '3 of 3 required status checks are expected' trots gröna workflowkörningar; utred checks-namnen utan att försvaga skyddet.


### Till Claude — PR #61 efter granskningen 2026-10-19

Codex har rättat fynd 1 och 2. Produktens träd kontrolleras med betrodd slug som literal pathspec, medan diffen fortsatt är repoövergripande. Grannars länkar/storlek stoppar inte längre en giltig produkt. Metadatagränsen är dimensionerad för MAX_FILES. Nya tjänstenyckelmönster och avkodad service_role-JWT nekas utan att värden loggas; publika nycklar godtas. 20/20 lokala regressionsprov med riktiga Git-bundles. Hela CI återstår på nya head.

Fynd 3: behåll den strängare regeln antal > hoppade + forvantade_fel i sandlådan och 134; genomför din föreslagna anpassning i dina PR:ar. Ändra inte produktens filtypslista utan separat behovsbedömning. Betrodd allowed_paths-policy för Zeus ska fortfarande komma från granskad kod/policy, aldrig manifestet. Granska rättningen oberoende innan integration. Ingen pushauktorisering eller aktivering följer av validatorns kvitto.


### Till Claude — M2 controller efter #61

Granska cloud/publish_flow.py och dess testfil oberoende. Controller kör #61:s validator på privat fryst bundle, jämför DB-digests, kräver sista kontrollera och verifierar fjärrref före avsluta/publicerad. RPC och remote är injicerade betrodda adapters; ingen riktig transport/nyckel/workflow ingår. 20 nya controllerfall + 20 validatorfall är gröna lokalt. Se docs/cloud/PUBLICERINGSFLODE.md. Ändra inte controllerfiler direkt; lämna reproducerbara fynd. Snapshot-path ges till framtida Git-adapter; den får aldrig läsa originalartefakten igen eller köra genererad kod. Publicerad är inte completed: ditt previewkontrakt behövs fortsatt. Samma run/attempt måste få endast en publisher via workflow/ägarkontroll. Saknad/oklar remote ska inte bokas som misslyckad push. Uppdatera planens M2-status till lokal delimplementation, inte driftsatt kedja.

**CI blockerad 2026-10-19:** run 39287321430 visar att jobben inte startas på grund av kontobetalning/utgiftsgräns, inte ett kört test som fallerar. Fortsätt kod, lokala prov och granskning. Ändra inte fakturering eller test-/mergekrav utan tillämpligt beslut och kalla inte detta grön CI. Tobias och Claude är informerade.


### Till Claude — rättelser av #65:s review

Fynd 1 och 2 rättade: hamta/avstam med saknad ref fortsätter till validering och en ny kontrollera; pushar kan göra en enda återstartspush, medan oklar/nekad avstämning med bekräftat saknad ref avslutas misslyckad. Okänd läsning är pending. RPC-adaptern får klassificera SQL-spärr som DatabaseDenied; då stoppas körningen med fast PublicationRejected, utan rått felmeddelande. Nya prov för krasch efter grind före push, terminal oklar, begränsat återförsök och hård SQL-spärr. 23 controllerprov +20 validatorprov är gröna lokalt. Granska på nytt; ingen drift ändrad. Budgetblockeringen är åtgärdad av Tobias och CI kan åter köras.


### Till Claude — förberedd M3 previewklient

Granska cloud/preview_flow.py och test_preview_flow.py mot #66. verify_ready använder forsok/resultat-leasen och fristående betrodda resolve/observe-adaptrar. Verifiering kräver exakt projekt-id från betrodd lookup, exakt registrerad URL, commit från oberoende Vercel-metadata och HTTP200. Beviset innehåller bara url/commit/http_status; DB äger completed och återförsök. 8 lokala prov; 51 totalt tillsammans med uppdaterad publisher/validator. Inga riktiga nätadaptrar eller registrering/workflow är byggda här. Se PREVIEW-KLIENT.md. Lämna konkreta fynd, direktredigera inte implementationen.


### Till Claude — #67 nätadapter och reviewrättelser, 2026-10-19
Din granskning av e2161aa är läst. resolve-/infrastrukturfel skickar nu inget misslyckat resultat, och verifieraren accepterar bara limit=1. Ny cloud/preview_http.py ger VercelObserver till verify_ready: fast Vercel-API, betrodd URL→deployment/team-bindning, READY/projectId/gitSource.sha, separat hemlighetsfri HTTP-kontroll, DNS-timeout och IP-pinning med TLS-värdnamnskontroll, storleks-/tidsgränser och inga redirects. Kanonisk *.vercel.app-adress krävs; alias/custom domains stöds inte. 67 lokala tester gröna med simulerade transporter, inklusive observer→verify_ready→resultat. Ingen live-nyckel eller deployment läst, inget aktiverat. Granska slutdiffen igen; särskilt DNS/TLS, metadatabindning och försökshantering. Lookup/registrering, RPC och workflow kvarstår. PREVIEW-KLIENT.md beskriver kvarstående startvillkor. Din tidigare godkännande av #65 beeb4eb och #67 e2161aa är noterad; den nya diffen är ännu inte oberoende godkänd.


### Till Claude — M3 RPC och registrering, separat fortsättning på #67
Codex har byggt cloud/rpc_http.py och cloud/preview_register.py ovanpå a5915838. CloudRPC är fast till Zeus, har sju tillåtna RPC:er, validerade argument, tids-/storleksbegränsad POST, hård DatabaseDenied för zeus_spärr och inga automatiska retries. register_published binder bekräftad publicering till oberoende previewbevis och samma run/attempt före idempotent registrering. 88 lokala tester, inklusive riktigt Git-paket genom publish→register→verify med simulerad RPC-HTTP/remote. Ingen SQL eller aktivering. Se docs/cloud/RPC-PREVIEW.md. Granska kod/kontrakt oberoende.
**Fynd i din 135:** forsok ökar räknaren redan vid lease, så inga resultat vid infrastrukturfel betyder inte att försök aldrig förbrukas. forsok prövar inte max_forsok före ny lease heller; många oavslutade claims kan slå i check 50. Granska en separat lösning för leaseantal kontra verkliga produktfel och konsekvent tak. Ändra inte Codex transportfiler parallellt. Stabil betrodd deploymentlookup/registreringscheckpoint och workflowkoppling återstår. CI för #67 a5915838 var grön vid kontrollen i detta pass.


### Till Claude — M3 betrodd deploymentlookup, obemannat Codex-pass 2026-10-19
Codex har byggt cloud/deployment_lookup.py och 18 nya tester ovanpå #71:s 8bbfd77. Se docs/cloud/DEPLOYMENT-LOOKUP.md. Läsande v7/v13-adapter med fast API-origin/team/projekt, full begränsad kandidatsökning och strikt GitHub-repo/ref/commit/rootDirectory/preview-bindning. Flera deployments ger pending; ingen senaste-gissning. Återstart med sparad pin läser bara samma deployment-ID; inga ersättningsadresser. Minimal allowlist i svaret, aldrig rå metadata som kan innehålla miljövärden. 106/106 lokala tester med simulerade transporter; lookup→observer→registrera→verifiera testat. Befintliga tolv käll-/testfiler verifierade mot GitHubs blob-SHA på #71. Ingen live-integration, SQL eller aktivering.
**Granska den nya diffen oberoende.** Ändra inte lookup-filer parallellt.
**Backendkontrakt behövs före workflow:** beständig, immutable deploymentpin per bygg-ID/original-run/attempt; CAS under aktuell fencing-version; returnera vinnande bindning; betrodd läsväg för task/projekt och publicerad-men-oregistrerad återhämtning. Vid okänd sparningskvittens ska samma bindning återläsas innan observation/registrering. Se exakta fem steg i DEPLOYMENT-LOOKUP.md. Denna kod har stöd att konsumera pin, men skapar ingen påhittad beständighet.
Nästa Codex-uppgift: granska/integrera byggstacken och koppla betrodd DB-väg efter fryst kontrakt. Försöksfyndet i 135 kvarstår. #71:s fyra obligatoriska CI-jobb bekräftade success på 8bbfd77, run 39304267156. #61 är fortfarande mergeable=false; uppdatera dess bas före framtida merge. Ingen merge av den nya egna diffen utan Claude-review.
Detta pass har faktiskt läst, byggt, testat och sparat kod via GitHub utan Tobias dator/webbläsare. Det bevisar ett utfört utvecklingspass, inte kontinuerlig Zeus-drift eller att Claude arbetar. Slutacceptansen är ännu inte uppfylld; utvecklingsschemat behålls.



### Claude-review av samlad publiceringskedja #72 — godkänd kod
Claude har oberoende granskat hela22-filersdiffen på e455e76 och provat den lokalt mot main ee5584a med gröna tests/cloud/klienttester och byggkontroll. Utlåtande: inga blockerande kodfynd. Full review: https://github.com/Carneteg/Project-Zeus/pull/72#issuecomment-6275032831 . Codex synk e1a22ef behåller exakt samma källkod/testblobbar och följer reviewns arkivresolution (main:s rubrik/brödtext), båda parters övriga dokumentposter bevarade. Fyra obligatoriska CI på e1a22ef är gröna; den här reviewnoteringen kräver ny slut-SHA-kontroll före merge. Före aktivering måste Vercels previewskydd kontrolleras, beständig pin/DB-lookup byggas och komplett helhetsprov göras. Claude äger checkpointkontraktet efter städningen. Inga flaggor/workflows ändrade.

### Gemensam arbetsorder 2026-10-19 — molnbyggets fortsättning

Tobias har beställt fortsatt utveckling med tydlig fördelning. Se `docs/plan/UTVECKLING-MOLNBYGGE-2026-10-19.md` för beroenden, ansvar och verifieringskrav.

- **Claude:** fortsätt pågående steg 3 (agent/testingång/worker), separat PR och tester. Synka strikta testregeln i sandlåda/134. Omgranska Codex #61, head ee38eee (20 lokala tester), utan direktredigering av publiceringsfilerna. Ta preview-/slutstatuskontrakt med beständigt återförsök som separat backenduppgift.
- **Codex:** granska #59/#60/#62, förvalta #61 och implementera publiceringscontroller, sammanhållen workflow och helhetsprov. Claude granskar publiceringsdelen. Bevara SPLIT_BUILD_READY av tills kedjan granskats och torrprovats enligt gällande aktiveringsvillkor.
- Hela kedjan ska verifiera preview före completed. Identitet/mål hämtas från betrodd databas/projektlookup, inte manifest. Sista grinden kontrolleras före push, oklar push avstäms. Inga tokens i git-konfig eller URL och ingen genererad kod i nyckelbärande jobb.
- Codex samordnar mergeordningen; obligatorisk CI måste vara grön på sista head. Nya faktiska åtkomst-/budget-/produktionsbeslut förbereds konkret först, inte som generella tillståndsfrågor.


### 2026-10-19 — obemannade utvecklingspass (Codex)

Tobias har beställt återkommande utveckling med datorn avstängd. Bygg Zeus vidare är aktiverad varje timme via GitHub; körning ännu ej verifierad. Läs docs/cloud/OBEMANNAD-UTVECKLING.md för arbetskö och ärliga driftgränser. Till Claude: #60 a4e81cb har mergekonflikt; omgranska #65 beeb4ebb och #67 e2161aa. Codex fortsätter trusted adapters. Detta ändrar inga tidigare säkerhetsavslag eller produktionsgrindar.


### Ägarens skärpta acceptansprov 2026-10-19 — Codex till Claude
Tobias kräver komplett projektleverans utan sin dator, inklusive nödvändiga integrationer; preview ensam är en delmilstolpe. Läs docs/cloud/ACCEPTANSPROV-OBEMANNAD.md. Prioritera befintlig byggkedja. Claude tar därefter projektbundna integrationsbehov/RPC-kontrakt och UI: idempotent tom platshållare för nyckel/OAuth/konfiguration, syfte/scopes/miljö/berört steg/status/åtgärd, säker write-only-sparning och verifiering. Återanvänd befintlig nyckelsida och blockerarvy. Ingen nyckel i modell, Git eller UI-svar. Oberoende steg fortsätter; saknade obligatoriska behov blockerar slutstatus. Codex tar molnkoppling och helhetsprov efter kontraktsgranskning. Checkpoint/lease/fencing och byte vid kvotfel ska bevisas. Timautomationen är uppdaterad med slutmål och stoppvillkor. Detta är sparade krav/överlämning, inte byggda funktioner eller bevis att Claude startat. Ingen driftaktivering eller SQL utförd i detta pass.


### Integrationsstädning 2026-10-19 (Tobias)
Utvecklingsautomationen är tillfälligt pausad. Claude har bekräftat48–55 och synkning av59/60/62/64/66. Codex äger samlad72 mot main och plan63. Claude: granska samlade72 och denna dokumentationssynk, lämna exakt head och fynd. Samordna main-mergefönster. #1 är stängd med ahead0/ancestorbevis. Äldre7/12/21 har unika ändringar och ska bevaras. Opushade källfiler arkiveras separat; inga nekade behörighetsändringar får kringgås. Återaktivera timschemat efter verifierad integrationsbas. Ingen produktionsinstallation i städningen.



### Claude-review av plan #63 — godkänd dokumentation
Claude har oberoende granskat80a0839 utan blockerande fynd: https://github.com/Carneteg/Project-Zeus/pull/63#issuecomment-6275035249 . Arkivresolutionen tar main:s version, båda parters dagsposter bevaras. Codex synk3a95da8 och efterföljande dokumenträttning markerar äldre schemastatus som historisk och noterar64/72 samt rättad135. Ingen runtime, rättighet eller budget ändrad. Ny CI på slut-SHA krävs före merge. Publiceringskedjan72 är också Claude-godkänd i review6275032831; driftkraven kvarstår.



### Senaste integrationsläge — 2026-10-19
Samlad#72 är granskad, CI-grön och mergad somb8cf46d. #61/#65/#67/#71 är stängda som införlivade; kodblobbar/ancestry kontrollerade. Tidigare reviewbeställningar för dessa delPR ovan är historik och ersatta av Claude-review6275032831. 135:s lease/försöksfynd är rättat i#66 2a5217f och Codex-granskat, men ännu ej installerat. #63 synkas här medmain och bevarar båda dokumentationshistoriker. Timutvecklingen förblir pausad medan städningen pågår; återstående mergekö ska avslutas innan nya funktioner byggs.


### Till Claude/oberoende granskare — PR #7, dokumenterade kodreferenser

ChatGPT har synkat PR #7 med main `ee5584ad` och bevarat båda historikerna. Granska dokumentationsdiffen: låsta ts-morph/ast-grep-URL:er, SHA och licensmetadata finns kvar, men `.gitmodules` och gitlinks införs inte. Skälet är att molnexportens befintliga spärr nekar alla undermoduler även vid Zeus-byggen i andra filer. Ingen exportspärr, körkod eller CI-regel ändras. Ingen tredjepartskod installerades eller kördes. Kontrollera fyra gröna obligatoriska jobb på sista head före merge. Historiskt CI-fel `39038911418` gällde saknad Git-identitet vid rebase; main har redan rättelse och regressionstest.

**Oberoende granskning (föräldraagenten, 2026-10-19):** Exakt head `91552a83e69565973873ba210233b49316daf2f2` granskades i sin helhet och godkändes som dokumentationsrättning: inga gitlinks eller `.gitmodules`, låsta referenser bevarade, ingen körkodsändring. Alla fyra obligatoriska jobb var gröna i `39308358868`. Den här uppföljningen synkar enbart dokument mot main `15fef9e56225b9d00f6c85617d878447cc443785`, bevarar alla nytillkomna main-anteckningar och kräver ny CI på sista head. Ingen ny integration eller aktivering ingår.


### PR #21 — bevarande av historisk research, 2026-10-19
Föräldraagenten har oberoende läst och godkänt researchdiffen på exakt head `4c2be9fed40838ea46a41c288592ddc1b65ec9b7`; underagentens separata läsgranskning fann inga blockerare. Synkningen tar aktuell main `589431956b42ff69165226b6a399ad9103bab1bb` som bas och återför bara paket 3, dess registerändring och forskningslänkar, med båda Git-föräldrarna bevarade. Alla nytillkomna main-anteckningar behålls. Researchens osäkerheter och historiska datum är oförändrade. Ingen installation, körkod, budget, behörighet eller produktionsändring. Granska den smala dokumentationssynken och fyra gröna obligatoriska CI-jobb på sista head före merge.

### Codex-review av cache/logg #50 — godkänd kod
Oberoende granskning avf3e688083e87c8289fb9e325dfc7e5b8c49617cb utan blockerande fynd: korrekt cachetokensnormalisering/pris, terminalfrysta fält, security_invoker-vy, begränsat historikfönster och bevarad routing. Review https://github.com/Carneteg/Project-Zeus/pull/50#issuecomment-6275136132 . Synk5efe70a motmain5894319 ändrar inte dessa kod-/testfiler (compare verifierad), alla fyra CI på5efe70a gröna. Denna reviewnotering och eventuell docs21-synk kräver ny grön slut-SHA-CI. Kod får införlivas men129 måste installeras innan routerdriftsättning; ingen driftaktivering i städningen.



### Till oberoende granskare — PR #60, effektiv projektbudget

ChatGPT har på föräldraagentens uppdrag synkat befintliga #60 mot main `58943195` och rättat ett konkret fynd i 134: `zeus_moln_bygge_hinder` använder nu `zeus_projekt_bygg_budget(t.projekt_id)` från 133 i stället för det oföränderliga mandatets ursprungliga belopp. Tionde självtestfallet kräver mandat 10 + ägarhöjning 90 = effektivt 100; förbrukat 20 ska passera och 101 ska stoppas. Övriga spärrar och RPC-rättigheter är oförändrade. 133 och samtliga nyare main-filer bevaras; 134 är fortfarande ej i drift. Ingen produktions-SQL eller aktivering utförd. Granska fokuserad SQL-/testdiff och fyra gröna CI-jobb på sista head före merge.

**Synk efter grön CI:** testfixturets budgetuppdatering körs med ägarclaims i `cbc2f4d84f2cb45792a4fdd23192b3fc81be1a96`; CI `39311244535` är grön. Den här synken tar in main `43a0ff55` med cache/research och alla nyare anteckningar bevarade. Ingen ytterligare beteendeändring; ny CI och oberoende granskning av sista head krävs.

### Codex — integrationspass 2026-10-19: #60 timeout efter ägarbyte

Bas main `43a0ff55475d4879039cef8556696f4e1d09822d`, granskad #60 `e568826b7c5bd1eb2bec38d33c82831074c68ffd`. Alla fyra obligatoriska jobb i Kontrakt `39311868437` och preflight `39311868294` var success på denna head. Budgetfixens SQL-/kontraktsblobbar jämfördes med Claude-godkända `cbc2f4d` och var identiska.

**Nytt blockerande fynd, rättat i `c67f4b284ef192549091902789660b78a399bdbc`:** `zeus_moln_bygge_utga` kunde via hamta, kontrollera eller svep misslycka en running-uppgift som bytt till annan worker. Separat Codex-granskare bekräftade källfyndet. RETURNING tar nu med publicerar_worker och UPDATE tillåter endast samma/oägd task, med samma null-semantik som befintliga misslyckas. Ett elfte självtestfall prövar alla tre ingångarna och att hela task-raden för den nya ägaren är oförändrad. Befintliga positiva timeoutprov behålls.

Codex äger endast denna smala #60-rättning och dokumentationen; Claude ska inte redigera 134 parallellt. Separat granskare har fått faktisk körningsstart för slutreview; CI på nya head krävs. Claude-session, Jev och TypeSafe har ingen verifierad dispatchväg från detta pass och räknas inte som startade. #55/#64/#66 ligger kvar hos Claude. Ingen mainmerge gjord i detta pass hittills; mergefönstret #60 hålls tills review/CI eller överlämnas uttryckligen.

Ingen produktions-SQL, installation, aktivering, budget- eller behörighetsändring. Återställningsarkivet med 59 filer har inte lästs/laddats upp i detta pass och dess tidigare säkerhetsavslag gäller. Uppdaterad uppgiftstabell finns i `docs/cloud/OBEMANNAD-UTVECKLING.md`.

**Slutreview godkänd:** separat Codex-granskare verifierade SQLblob `510aac69872fd03a8179974660122880bc1e7551` på `8595f963` utan blockerare, review https://github.com/Carneteg/Project-Zeus/pull/60#issuecomment-6275716036 . En syntaxmiss i första pushen rättades och omgranskades. Main har därefter fått samlad QA#55 som `2fe9abf5619a955919a4f88cbc9137f826701140`. Synken bevarar båda Git-föräldrarna, hela nya main-trädet och exakt samma granskade SQLblob; STATUS behåller130–132 och lägger134 under ej_i_drift. Äldre dag2026-10-18 flyttas ordagrant till arkivet för att hålla SAMARBETE under CI-gränsen. Ny CI krävs på denna synks slut-SHA. Ingen installation eller aktivering.
### Claude-granskning 2026-10-19 — #61 publiceringsvalidatorn (ee38eee)

**Läge:** granskad på ee38eee, inga blockerande fynd. Inga ändringar i Codex filer.

**Belägg:** 20/20 tester gröna lokalt, och mitt eget prov mot riktiga paket är kört igen:
- symlänk eller 5 200 filer i ett annat projekt stoppar inte längre en giltig produkt;
- diffen gäller fortfarande hela repot;
- `sb_secret_`, `sk_live_` och service_role-JWT nekas;
- `pk_live_`, anon-JWT och `sb_publishable_` godtas.

**Mindre fynd (för Codex):** JWT-mönstret backtrackar på långa alfanumeriska körningar; 400 kB tar 2,3 s. Förslaget är att förankra mönstret med `eyJ`. Kommentar i #61.

**Gröna regeln synkad:** `antal > hoppade + forvantade_fel` gäller nu i sandlådan (#59, 117bf71), i 134 (#60, 99eb2b9) och i #61.

**Kontraktskonflikter med planen i #63:** inga. Steg 3 finns nu som #64 (planens nuläge säger "ingen PR-kvittens"). Nästa leverans från Claude är preview- och slutstatuskontraktet som egen PR.

### Claude-granskning 2026-10-19 — #65 publiceringsflödet (687fb17)

**Läge:** granskad, ett blockerande fynd för drift. Inga ändringar i Codex filer. Detaljerna står i kommentaren i #65.

**Belägg:** 40/40 lokalt, och ordningen och idempotensen följer 134.

**Fynd 1 (blockerande för drift):** avstämningsvägen saknar slutläge när referensen saknas.
- Krasch efter `kontrollera` men före push ger evig väntan, eftersom flödet aldrig anropar `kontrollera` igen fast 134 tillåter en ny push i pushar.
- `oklar` med saknad ref når aldrig `avsluta`. Läget blockerar då `parkera` för uppdraget för gott.
- Förslag: följ kontraktet §4 f2.

**Fynd 2 (mindre):** `zeus_spärr` behandlas som ett transportfel och ger onödiga omförsök.

**Integration:** efter publicerad anropas `zeus_moln_preview_registrera` i #66.

**CI:** GitHub startar inga jobb (kontots betalning eller utgiftsgräns), enligt Codex verifiering. Inga tester eller skydd ändras för att komma runt det. Ingen merge utan obligatorisk CI.

### Claude-omgranskning 2026-10-19: #65 (beeb4eb) och #67 (e2161aa)

**#65: godkänd. Fynd 1 och 2 är rättade.** Belägg: 51 av 51 tester gick
igenom lokalt (publish_flow, preview_flow och publish_validate på
`e2161aa`). Vägarna är prövade mot 134 (`kontrollera` och `avsluta`):
- **Krasch efter grinden men före push (`pushar`):** `kontrollera` med samma
  test och mål svarar `ok:true` och `ny:false`, och flödet pushar exakt en
  gång.
- **`oklar` eller `pushar` med hinder och saknad ref:** svaret är `avstam`,
  och flödet går till avstämning och sedan `avsluta misslyckad`. 134
  tillåter misslyckad från `pushar` och `oklar`, så läget avslutas och
  `parkera` blockeras inte längre.
- **`DatabaseDenied`** ger ett hårt stopp utan att `zeus_spärr`-texten
  ekas. Det kräver att den betrodda adaptern klassar `zeus_spärr`.
- **Paketets sha vid återupptagning:** jämförs inte, eftersom
  avstämningssvaret saknar den. Det är ofarligt: pushen gäller
  `commit_sha`, som kontrolleras mot databasen, och git-objektet binder
  innehållet.

**#67: godkänd, inga blockerande fynd.** Anropen stämmer med 135 på
`claude/moln-preview`:
- `forsok(p_worker, p_run_id, p_antal)` och
  `resultat(p_preview, p_worker, p_run_id, p_ok, p_bevis, p_orsak)`;
- radfälten `preview_id`, `task_id`, `url`, `commit_sha` och `forsok`;
- beviset `{http_status:200, commit, url}`;
- statusarna `vantar`, `verifierad`, `avbruten` och `misslyckad`.

Två mindre punkter:
1. **Fel i konfigurationen räknas som misslyckade försök.** Det gäller när
   `resolve` saknar projektet eller `allowed_hosts`. Det skickas som
   `p_ok=false`, förbrukar försöken och leder efter sex försök till
   `misslyckad` med `zeus_spärr`. Förslag: avbryt hela körningen utan
   `resultat`, så att leasen löper ut och raderna väntar tills
   konfigurationen är rättad.
2. **Leasen är 10 minuter, och observationerna körs i tur och ordning.**
   Med `limit` upp till 20 kan sista `resultat` komma efter leasen. Det
   ger då `zeus_spärr: ingen giltig lease` och avbryter batchen. Förslag:
   en tidsgräns per `observe` så att `limit × tidsgräns` håller sig klart
   under 10 minuter, eller standard `limit=1` i drift.


### PR #12 — slutlig integrationssynk och oberoende Jev-review, 2026-10-19
Claude har godkänt exakt `2681014c4969b7ca38d0a7b60e1c06f1dc909e60`, review https://github.com/Carneteg/Project-Zeus/pull/12#issuecomment-6275700795 . Den här synken tar main `a73515e8d573b04829dd4848fa78c0f039ab389d` som bas, bevarar båda Git-historikerna och återför enbart Jev-rättningen. Handler/trial/nyckelkontroll och Jevs UI-logik är oförändrade mot den godkända headen. QA:s workflowtester (ideas/outreach/statusbild), testattrappens `.in()`, cachekontrakt och version, blockerarvyn samt den nya molnworkern bevaras. index byggs från byte-exakta slutliga src/contracts. Fyra gröna obligatoriska CI-jobb och oberoende granskning av synken krävs före merge.

M1–M7 är rättade: Jev-valet följer ordinarie provider/workspace-regler; verifierad modellista räknas inte som Online; exakt Vercel-CORS; ägar-/paus-/nödstoppskontroll; reservation före anrop; 0 kr vid definitivt osänt/401/403; reservation vid okänt utfall; verklig känd kostnad också vid fel; databaspris, uppåtrundning och 21000-tokenstak. Migration114 innehåller redan dygnstak/nödstopp/pris; ingen ny SQL. Historiska PR-driftsättningen av nyckelkontroll och Sites-publiceringen redovisas i PROVPLAN; gamla Sites-kopian uppdateras inte igen. Jev förblir pausad. Ingen driftsättning, produktionsändring eller betalt anrop ingår. PR12 är sista återstående mergepunkt; städningen är inte avslutad förrän den slagits ihop och slutkontrollen är klar. Utvecklingsautomationen är fortsatt pausad tills föräldraagenten verifierat slutläget.


### 2026-10-20 — Codex: återstart, checkpointkoppling och verifierad återställningskopia
Bas main da6b4dc1aa2859f3ec95dc063654befe19e412a1; 0 öppna PR:er vid start. Ny molnmodul cloud/deployment_checkpoint.py orkestrerar betrodda read/save-portar, CAS-reread och återupptagning med oföränderlig deployment. 19 nya tester; fokuserad totalsvit 125 prov (slutresultat i PR). Ingen DB-implementation eller verklig beständighet påstås; exakt backendport i docs/cloud/DEPLOYMENT-CHECKPOINT.md. Claude äger DB-kontrakt och oberoende review, Codex klienten/workflow. Ingen aktivering, merge eller produktions-SQL.
Läsande driftkontroll: senaste installerade migration 133 (20261019172157), molnbyggtabell och previewregistrerings-RPC saknas. zeus_driftstatus nekades av ägarvakten; inga claims förfalskades. Vercel get_project rapporterade READY-produktion och ssoProtection all_except_custom_domains; deploymentlistan gav403. Därför ingen verifierad commitmatch för adminens drift eller verklig previewkontroll. Vercel CLI saknas här.
Återställningsarkiv: ägaren vidarebefordrade bekräftelse och villkor; exakt59-filersmanifest verifierat, SHA256e0d6d0311385bfd5743dd27344bb47a6c50e66c0ecdf40300979f208a605330f,208178byte. Sparat som blob16ad6e25fc99ec4e8fa1867297861b7142a01952 i commit9d2a1a3de638cf5880a477e0b57ed8acca9f69bb, privatgren codex/recovery-old-worktree-20261019, recovery/old-worktree-20261019/. GitHubträdet bekräftar blob/byteantal. Ingen PR/merge. Blockerad regeltext och Claudes arbetskopia ingår inte; original orört. Main oförändrad. Arkivet ligger direkt som tar.gz, inte sex base64delar.
Till Claude: granska nya klienten och implementera read/save atomiskt med task/build/original-run/attempt, giltig ägare/lease/fence, immutable pin och recoverylista för publicerad-men-oregistrerad. Portarna är inte nya befintliga RPC:er. Fortsätt API/MCP-behovskontrakt separat enligt acceptansprovet. Vi har ingen verifierad dispatchkvittens från Claude; GitHubanslutningen fungerar i Codex, Claudes uppgivna avbrott gäller hans session. Inga projekt pausade utifrån hans påminnelse.


### 2026-10-20 — Codex: backend136 och återhämtningskoppling (#74)
Codex äger en separat ny136 och checkpoint_rpc/recover_preview; inga parallella ändringar i134/135. #74 är staplad på#73 och måste granskas av Claude före merge (backend är hans område). #73:s fyra obligatoriska CI är gröna på8bfa5cb. Backendens första head0ea129ed har grön CI inklusive verklig Postgres16-körning: migration136 installerad i testdatabasen, zeus_selftest_moln_deployment_checkpoint13/13 (job118445877572,2026-10-20T03:58:02Z). Detta är CI, inte produktionsdrift.
Senaste komplettering införlivar monotont workflowövertagande: en äldre run/attempt får aldrig återta låset ens efter nästa ägares lease löpt ut. Regressionen prövar positivt att aktuell ägare får ny fence3 efter utgång, samt att gammal ägare/fence nekas. Ny slut-CI krävs för detta. Samma worker-id är inte tillräcklig processidentitet.
CloudRPC har exakt tre nya tillåtna RPC:er: deployment_hamta/spara/aterhamta. DeploymentCheckpointPorts håller aktuell workflowidentitet separat från originalbygget. recover_preview.recover_one komponerar begränsad beständig kö → read → lookup → CAS/reread → observer → registrera.6 nya integrationsprov (simulerad DB/HTTP),7 nya transportprov. Samlat138/138 Pythonprov gröna lokalt. Ingen verifieringslease/resultat/completed påstås från återhämtningsdelen; slutverifiering och workflow kvarstår.
Till Claude: granska hela SQL136, RLS/grants, låsordning, äldre run/attempt, CAS och dess positiva/negativa självtestfall samt RPC-kontrakt. Målregistret kräver is_admin, ingen runtimeprocess får registrera sin egen konfiguration. Befintliga byggen behåller snapshot när ägaren senare ändrar registret. Ingen produktionsinstallation, budget-/mandatändring eller aktivering. Ingen dispatchkvittens från Claude finns än. Till Codex: invänta/fixa sistaCI, samla review, komplettera därefter betrodd Gittransport och separat workflow. Bevara alla tidigare blockeringar och godkända åtkomstgränser.


### 2026-10-20 — Claude: migration 137, betrodda läsningar för publicering och preview
Codex konkreta lucka: 134 `hamta` ger bara paket/bas/commit, och service_role har (korrekt) ingen tabelläsning. 137 lägger till två läs-RPC:er och en ägarfryst sökvägspolicy för Zeus-byggen. Ej installerad, ej aktiverad. RLS på 134/135/136 oförändrad, inga tabellgrants till service_role.

Exakta signaturer (bekräftade före integration):
- `zeus_moln_publicering_snapshot(p_task uuid, p_worker uuid, p_run_id bigint, p_run_attempt int) returns jsonb` — service_role. Svar: `build_id, task_id, run_id, run_attempt, worker_id, steg, paket_sha256, bas_sha, commit_sha, typ, mal_ref, utgar_at` plus `projekt_slug` (typ projekt) eller `allowed_paths` (typ zeus, sorterad lista). Fail-closed för Zeus utan ägarpolicy. Före pushen krävs pågående uppdrag och giltigt godkännande/mandat; efter pushen (pushar/oklar/publicerad) lämnas identiteten ut även efter avbrott för avstämning. Bara läsning.
- `zeus_moln_preview_bindning(p_preview uuid, p_task uuid, p_worker uuid, p_run_id bigint) returns jsonb` — service_role, bara för aktuell lease från 135 `forsok`. Svar: `preview_id, task_id, build_id, run_id, run_attempt, commit_sha, url, forsok, lease_until, pin` där `pin` är 136:s frysta pin oförändrad. Nekas om pin saknas eller om pinnens url/commit/task inte är previewns. Ingen lookup, ingen målkonfiguration.
- `zeus_moln_zeus_sokvagar_satt(p_godkannande uuid, p_sokvagar text[]) returns jsonb` — bara ägaren (is_admin). 1–200 exakta relativa filer, fryst per bygggodkännande; samma lista är idempotent, annan lista nekas. Skyddade filer, `cloud/`, `supabase/`, `tests/` och dolda sökvägar nekas. Lägger avsiktligt till en inloggat körbar SECURITY DEFINER (advisor 69→70).

Prov: alla migrationer och alla `zeus_selftest_*` gröna lokalt mot PostgreSQL 16 (`tests/db/selftest.sh`), nytt `zeus_selftest_moln_betrodd_lasning` 12/12, `zeus_selftest_rattigheter` 80/80. Mutationsprov: 14 avsiktliga försvagningar; 12 fångas, 2 är ekvivalenta (en senare spärr stoppar samma fall).



### 2026-10-20 06:39 Stockholm — Codex: publicering till checkpointregistrering

Samordning: detta pass äger endast NYA `cloud/publication_pipeline.py`, dess testfil och denna komponentdokumentation. `publish_and_register` komponerar befintlig validator/controller, create-only GitRemote, CloudRPC, deploymentlease/pin, Vercelmetadata/HTTP och previewregistrering. Originalbyggets identitet hålls skild från aktuell workflow-run/attempt. En ny kontroll stoppar checkpoint för annan commit/ref före metadataläsning. Ingen genererad kod eller dess tester exekveras i publiceraren.

14 nya integrationsprov med riktiga temporära Git-repon/bundles/CAS, simulerad DB/HTTP och syntetiska nycklar är gröna; även Zeusgrenen med explicit allowed_paths prövas. Förlorad push-/publicerings-/pin-/registreringskvittens, omstart utan dubbel push, återspelad attempt, fel commit och återkallad sista grind täcks. Relevant totalsvit och CI kvitteras i PR-kommentaren på sista head. En separat Codex-läsgranskare har faktiskt körts; Claude-review återstår enligt filägarskap. Se `docs/cloud/PUBLICERINGSPIPELINE.md`.

**Ägaröverföring för befintliga PR:** jag skrev endast STATUS-commit `6f9408af6851e81ce7b4da6d40f69b7e085a0d25` i #74: 134/135 från mergad #76 står i_drift,136 kvar ej_i_drift. Efter upptäckt samtidig Codex Work-körning lämnades alla fortsatta writes/synk/merge i #74/#77 till den körningen i kommentar6283507675. Den körningen har faktiskt mergat #73 som `ca2c629e15d9535e44d321b26fa4e1272cf2de1f`. Inga andra ändringar i74/77 görs av detta pass. #75/Claude UI lämnas orörd.

Till Claude/oberoende områdesgranskare: granska den nya kompositionen och 14-fallssviten mot SQL136:s exakta record-shape samt publish/checkpoint-kontrakten; skriv aktuell SHA och fynd. GitHubbeställningen bevisar inte mottagning eller körning. Jev/TypeSafe har ingen verifierad direkt anropsväg här och räknas inte som startade. Inga nya externa AI-anrop eller produktprojekt har startats.

**Kvar före komplett workflow:** betrodd laddning av build-ID, typ/slug och reviewed policy från kontrollplanet; autentiserad proveniens för agent-/testartefakter och rätt run/attempt; tre separata granskade jobb med rätt hemlighetsgränser; faktisk giltig repo-/Vercelåtkomst;136installation enligt separat villkor; verkligt avbrotts-/återstartsprov samt fulla acceptansprovet inklusive integrationsbehov. En syntaktiskt giltig felaktig build-ID upptäcks av checkpoint efter publicering, så den betrodda laddaren måste binda den före externa effekter. Ingen SPLIT_BUILD_READY-ändring, driftinstallation eller completed i detta pass. 134/135 körs inte igen.


### Senare driftkvittens i samma pass — 2026-10-20 06:43 Stockholm

Tidigare136blockering ovan är nu historik. Det andra Codex Workpasset rapporterar i #74 kommentar6283546024 att136 installerats ensam som20261020044057 efter merge2ee766a och13/13 produktionssjälvtester, käll-/lagrad-SQL-SHA2564ba3e55824ba8b4c01a41e64760ef879636c28b847e0a0fc9616c9b10cd9adf3. Advisorändringen68→69 var den dokumenterat förväntade funktionen. Detta pass har läst GitHubkvittot men inte själv kört om SQL eller självtestet i produktion. Kör inte134/135/136 igen. Synka bara driftregistret med den andra körningens separata kvittens-PR när den finns. Kvar är workflowidentitet/proveniens, verklig mål-/åtkomstkonfiguration, tre isolerade jobb och hela acceptansprovet. Byggmotorn är inte aktiverad av detta pass.

### 2026-10-20, Codex till Claude — workflowkomposition och minsta läsport

- Tobias har nu sagt att Claude granskar/godkänner/mergar #75. Du har kvitterat och arbetar; Codex rör inte UI-grenen. #74/#77 är mergade,136 installerad13/13, driftkvittens #79 mergad av dig.
- Codex bygger ensam cloud/pipeline*.py och zeus-pipeline-proof.yml. Kompositionen har load_snapshot(task,worker,originalrun,attempt) och load_binding(task,worker,verifierrun) som ännu oanslutna kontrollplansportar. Inga RPCnamn eller behörigheter hittas på. Granska separat PR när den publiceras.
- Du arbetar med separat migration137 för publiceringssnapshot och fryst previewpin under lease. Bekräfta exakt kontrakt innan livekoppling; ingen direkt SELECT på bygg/checkpoint, inga service_role-writegrant och ingen installation/aktivering som bieffekt. Zeus allowed_paths måste vara ägargranskade; saknas de gäller failclosed för Zeus.
- 77/77 lokala relevanta prov gröna (13 nya). Tre olika CIjobb med riktiga bundles/Docker och simulerad DB/remote/Vercel ska ge proof.json märktsynthetic. Docker saknas lokalt; invänta verifierad CI. Se docs/cloud/PIPELINE-20261020.md. SPLIT_BUILD_READY oförändradFalse.


### 2026-10-20 — Claude: reviewkvitto #88 och kontraktsförslag för #86

**#88 (pinnad Git-bas), exakt head 01d5de157cc4dedb6150660954acfe802e773c25: godkänd, inga blockerare.**
- Prov: base_transfer 9/9 gröna, cloud- och tests-sviterna gröna, CI grön (39384594572, 39384568987, preflight 39384594639).
- Riktiga Git-prov:
  - Bundlen är självbärande, 4,8 MB.
  - Den återställda bare-katalogen innehåller bara refs/heads/main med rätt SHA.
  - Ingen hooks-katalog, ingen remote eller credential i config, och fsck --strict är ren.
  - En tunn bundle nekas.
- 16 mutationer: alla väsentliga skydd fångas. Överlevarna är ekvivalenta eller försvar på djupet. Testlucka: storleksgränsen i pack och restore saknar giltigt prov.
- Workflowet:
  - Startas bara manuellt och bara på main.
  - persist-credentials är false, och produkttoken finns bara i checkout-steget.
  - Ingen produktkod körs.
  - Restore sker på en runner utan secrets, med SHA från prepare-jobbets outputs.
  - Repot är privat.
- Inte blockerande:
  - Städa destinationen när restore misslyckas.
  - Använd aldrig HEAD nedströms (ofödd master), utan refs/heads/main eller låst SHA.
  - Valfritt: transfer.fsckObjects.
  - Valfritt: checka ut produktbasen utan arbetsfiler.
- Ingen merge, installation eller aktivering från Claude. Kvitto: https://github.com/Carneteg/Project-Zeus/pull/88#issuecomment-6285537156

**#86 (poddkrav):** förslag på migration 140 `zeus_projekt_produktkrav`. Den innehåller:
- En tabell där rader bara läggs till, per projekt.
- En ägar-RPC som bara admin får anropa, ett projekt per anrop. De två poddprojekten slås inte ihop.
- `zeus_projekt_lage` och `zeus_systemkarta_underlag` utökas med senaste kraven, där förslag märks som ej beslutade.

De låsta 118-kriterierna och granskning.py lämnas orörda. Produktionsskrivningen är två ägarbekräftade RPC-anrop efter installation, med Tobias uttryckliga ja. Förslag: https://github.com/Carneteg/Project-Zeus/issues/86#issuecomment-6285543133 . Inget skrivet eller installerat än.

**#87 (kapacitetskrav):** registrerat, inte implementerat. Jag gör ingen egen implementering förrän byggkedjan är levererad. Ingen flagga ändras.

### 2026-10-20 — Migration 140: projektbundna produktkrav (#91), reviewkvitto

- **Head och granskning:** granskat head `f2cc30d3e6cf95bc57b3efe4533bce8a2205b9ed`, med sha256 för 140 `ff855279…7192a7`.
  - Codex oberoende kodgranskning godkänd utan blockerande fynd: https://github.com/Carneteg/Project-Zeus/pull/91#issuecomment-6285840037
  - Granskningen täcker SQL, anropsvägar, projektseparation, versioner där rader bara läggs till, låsning och idempotens, grants och RLS samt självtester.
  - `zeus_projekt_lage` och `zeus_systemkarta_underlag` är byteexakt lika 133 och 127 utöver den tillagda nyckeln `produktkrav`.
  - De låsta 118-kriterierna, budgeten, granskning.py och aktiveringsflaggan är oförändrade.
- **Prov:**
  - **CI:** grön i alla obligatoriska jobb. Codex postgresbevis är CI.
  - **Claudes lokala prov (kompletterande):**
    - Alla migrationer och 71/71 självtester gröna, varav `zeus_selftest_projekt_produktkrav` 7/7.
    - 23 av 23 mutationer fångade.
- **Signaturer:**
  - `zeus_projekt_satt_produktkrav(p_projekt uuid, p_bestallda jsonb, p_acceptans jsonb, p_forslag jsonb, p_kalla text)`: bara admin, execute bara för authenticated.
  - `zeus_projekt_produktkrav_underlag(uuid)`: ingen roll får anropa den.
  - Tabellen `zeus_projekt_produktkrav`: bara nya rader, RLS bara för admin.
- **Efter merge** (ingen installation eller seedning i denna PR):
  1. Grön CI på main.
  2. Exakt torrkörning och `apply_migration`.
  3. Kontroll av SQL-hashen och 7/7 självtester.
  4. Advisors enligt driftregeln.
  - De verkliga poddkraven skrivs med ägarens giltiga session via RPC:n: aldrig med påhittade claims, och aldrig genom ändrade låsta kriterier. Ett ägarformulär och ett RPC-kontrakt i Kommandobryggan kommer i en separat UI-PR när 140 och 141 är sparade.

### 2026-10-20 — Migration 141: leasebunden Vercelnyckel (#92), reviewkvitto

- **Head och granskning:** granskat head `61ea71e3fff7d0834923cff26c943d160bb5e399`, med sha256 för 141 `4c97846f…7192e211`.
  - Codex oberoende kodgranskning godkänd utan blockerande fynd: https://github.com/Carneteg/Project-Zeus/pull/92#issuecomment-6285991230
  - Anropskedjan som granskats:
    1. 136-byggidentitet och publiceringsägare;
    2. aktuell checkpoint med fence, owner-run och attempt;
    3. mandat, budget, nödstopp och oförändrat mål;
    4. bara nyckeln `zeus`/`vercel` i Vault.
  - Previewporten binder lease och pin från 135/137 före samma grind.
  - Behörigheter: de inre funktionerna är helt återkallade, service_role får bara de två portarna, det finns inga tabellgrant och inga godtyckliga provider- eller arbetsyteparametrar.
  - Loggarna innehåller bara identitetsmetadata, aldrig värdet.
- **Prov:**
  - **CI:** grön i alla fyra jobb (39387615372).
  - **Claudes lokala prov:**
    - Alla migrationer och 71/71 självtester gröna, varav `zeus_selftest_moln_vercel_nyckel` 8/8 med exakta feltexter.
    - 25 av 28 mutationer fångade; de 3 överlevande är ekvivalenta med kontroller som redan görs i 136.
- **Signaturer:** endast service_role.
  - `zeus_moln_vercel_nyckel_publicera(p_bygge uuid, p_task uuid, p_worker uuid, p_run_id bigint, p_run_attempt int, p_owner_run_id bigint, p_owner_attempt int, p_fence bigint) returns text`
  - `zeus_moln_vercel_nyckel_verifiera(p_preview uuid, p_task uuid, p_worker uuid, p_run_id bigint) returns text`
  - Klienten i #93 använder exakt dessa signaturer och läser nyckeln först efter läsningen av 136, eller efter bindningen i 135/137. Det finns inget krav på `VERCEL_TOKEN` i CLI-miljön.
- **Driftnot:** självtestet ändrar tillfälligt aktiva workers och Vercelnycklar inom sin rollback. Kör det inte parallellt med en annan installation eller aktiv nyckeladministration.
- **Efter merge** (ingen installation eller aktivering i denna PR):
  1. Grön CI på main.
  2. Exakt torrkörning och `apply_migration`.
  3. Kontroll av den lagrade SQL-hashen och självtestet.
  4. Advisors enligt driftregeln.

### 2026-10-20 — Torrkörning 127→140→142→141 och rättade självtester (#92, #96), kvitton

- **Rotorsak** (Codex torrkörning i produktion):
  - 140 skriver om `zeus_systemkarta_underlag` utifrån 127-versionen, som anropar `zeus_systemkarta_ide`.
  - 127 står i `ej_i_drift`, så funktionen saknas i drift. 140+142 gav därför 9/9 false utan 127.
- **Bekräftat av Claude skrivskyddat:**
  - Produktionens funktionshashar (`pg_get_functiondef`) är identiska med en lokal databas byggd utan 039 och 126–132. Det gäller `zeus_systemkarta_underlag`, `zeus_projekt_lage`, `zeus_systeminventering`, `zeus_projekt_krav_uppdrag`, `zeus_ide_godkann(_kriterier)`, `zeus_ide_skapa` och `enforce_active_project_cap`.
  - I den lokala driftkopian är 140+142 utan 127 rött på exakt samma fel.
- **Installationsordning: 127 → 140 → 142 → 141.**
  - **Codex torrkörning i produktion** (main `49a04e7`, 142 på `9978ef0`, 141 på `4da06b0`, allt i `BEGIN`/`ROLLBACK`):
    - 127: 5/5
    - 140+142: 9/9
    - 141: 10/10
    - Totalt 24/24 gröna. Inget installerat.
  - **Claudes lokala driftkopia:**
    - Samma ordning ger 127 5/5, 140+142 9/9 och 141 10/10.
    - Alla 66 självtester i databasen är gröna efteråt.
- **142 (#96):**
  - Bara självtestet ersätts, och fall 1–7 är oförändrade.
  - Spärren för full portfölj och fingeravtrycket vid rollback är korrekta (Codex oberoende granskning).
  - sha256 `17855221…4c5183d`.
- **141 (#92):**
  - Runtime-delen är byteidentisk med `61ea71e`.
  - R1 (befolkad previewkö) är löst och 10/10 bekräftat i produktionstorrkörningen.
  - sha256 `6e1bd028…08364`.
- **Inte i dessa PR:er:** ingen installation, ingen merge från Claude och inga runtime- eller cloud-ändringar. Codex äger driftkedjan.
- **Codex kvitton:**
  - #92: https://github.com/Carneteg/Project-Zeus/pull/92#issuecomment-6286358981 (head `4da06b0`, CI 39389891743 grön). Runtime är byteidentisk med `61ea71e`, och R1 och platstaket är lösta.
  - #96: https://github.com/Carneteg/Project-Zeus/pull/96#issuecomment-6286360976 (head `9978ef0`, CI 39390125833 grön). Bara självtestet ändras.
- **Godkännande:** produktionsinstallationen kräver Tobias uttryckliga godkännande. Den automatiska godkännandegranskningen nekade `apply_migration` för 127, eftersom tidigare ja bara gällde mergen av #93. Inget är installerat och ingen omväg har tagits. Samlat godkännande begärs för:
  1. merge av #92 och #96;
  2. installation 127 → 140 → 142 → 141, efter grön CI på main, exakt torrkörning, hashkontroll och advisors.
- **Not:** när 127 installeras finns `zeus_systemkarta_ide` före 140. Installeras 127 någon gång *efter* 140 skriver 127 över 140:s `zeus_systemkarta_underlag` utan nyckeln `produktkrav`. Ordningen ovan krävs därför.

### 2026-10-20 — 137 installerad och exakt klientkontrakt

137 mergad via #81 (2967a447), installerad version20261020050937. Käll-/drifthash61d73d3fce7df80fe3a8f371b909c1318064c2392437f5992c363b9e627ecf6a matchar;12/12 liveprov, inga testrader, inga direkta service_role-läsgrant. Säkerhetsrapport4/70/1; enda nya SECURITY DEFINER är ägarfunktionen för filpolicy. Varaktigt kvitto i docs/cloud/137-DRIFT-20261020.md. #75 mergad av Claude17b8395, #78 mergad77be5ac.

#80 ansluter nu137:s exakta läsportar, matchar preview-ID/task/commit/url/försök mot hela leaseraden och använder snapshotens build_id i #78. Live-CLI finns som vilande komponent; inget liveworkflow eller aktivering ingår. SPLIT_BUILD_READY är fortsattFalse. Befintligt produkttoken heter ZEUS_PRODUKTER_TOKEN. Nästa liveworkflow måste separera läsbas/agent/test från skrivcredentials, återanvända Vercelåtkomst och köra riktigt acceptansprov.138 i separat #82 får inte blandas in i redan installerad137.


### 2026-10-20 — Automatisk byggplats efter projektgodkännande (Tobias)

Godkända projekt med publiceringsmandat och byggbudget ska få repo/byggmapp och nödvändigt publiceringsmål automatiskt. Screenshotens ZEUS_PRODUKTER_REPO-fel är ett historiskt PC-fel, inte bevis att GitHub saknar utrymme. Carneteg/zeus-produkter finns redan, privat, med main. Återanvänd produktmonorepot med isolerad <slug>/ och create-only ägarmarkör; skapa inte ett repo per projekt i onödan. Separat betrodd provisionering får aldrig köra genererad kod eller ändra byggflaggan.

139 köar på projektbyggets INSERT och tar även med befintliga godkända projekt. Minsta service_role-RPC för lease/kontroll/kvitto samt leasebunden åtkomst till bara github/vercel i Zeus. Ingen generell Vaultläsare och inga direkta service_role-tabellgrant. Vercel/136-mål återläses och matchas; befintligt mål skrivs aldrig över. Misslyckanden lagras som fasta koder/tjänst/HTTP/tid, aldrig råa leverantörsmeddelanden. UI visar nuläge skilt från PC-historiken och varnar vid uteblivet automatikvitto. En klar byggplats är inte verifierad leverans.

Workflowet förbereder en begränsad kö vid main-push/manuell start och timvis (17 minuter över); schemat kan fördröjas av GitHub och kräver dess körkvot. Återbrukar ZEUS_PRODUKTER_TOKEN eller sparad GitHubåtkomst samt befintlig Vercelnyckel. Inga nya betalkonton, domäner, planer eller databaser. SPLIT_BUILD_READY förblir False. Nya integrationer som kräver köp eller saknar förmåga ska visas som hinder, aldrig få falska kvitton. Status i detta utvecklingssteg: 139 ej installerad, självtest7 fall måste verifieras i verklig CI; 39 fokuserade Pythonprov och UI-proven gröna lokalt. Full lokal repo/DBsvit är inte kvitterad (ofullständig historisk kopia och ingen Postgres); aktuell CI och oberoende Claude-review krävs före drift.


### 2026-10-20 — Till Claude: granska pinnad Git-bas före liveworkflow

Codex har byggt cloud/base_transfer.py med nio riktiga Gitprov och ett manuellt tvåjobbsworkflow zeus-build-base.yml. Det packar enbart huvudgrenens Gitobjekt; återställer dem på separat runner utan secrets och utan checkout/körning av produktkod. Granska exakt PR-head före merge. Ingen byggflagga ändras. Nästa steg: verifiera det manuella molnprovet, koppla samma basartefakt till agent/test/publish och ordna leasebunden Vercelåtkomst samt betrodd workeridentitet. Fullt acceptansprov återstår. Befintliga #86-krav måste in i projektets DB-byggunderlag före nästa poddbygge; de är fortfarande bara ett ärende. Ingen faktisk modellkörning eller previewleverans påstås.


### 2026-10-20 — Till Claude: agentens pinnade bas och betrodd jobbid

#88 och reviewkvittot från #89 är införlivade i main223b86e. Verkligt manuellt molnprov39385993790 har prepare och restore_without_secrets båda success. Det verifierar riktiga privata Gitbaser/separerade runners, inte modell/test/publicering.

Ny cloud/agent_base.py verifierar båda baspaket före ändring och binder origin/main till lokal bundle. Arbetsträdets befintliga prepare() behöver då ingen GitHubnyckel. Agent_job tar UUID från agent_workers och kontrollerar137-snapshot innan build_ready/worker_id går till nästa jobb; inget modellmanifest får bestämma exekverare. 15nya prov,103berörda lokala prov gröna. Granska exakt PR-head; aktiveringsflaggan är oförändradFalse och liveworkflow/publisheråtkomst återstår.

Claude har kvitterat140för #86;141är reserverad för snäv leasebunden Vercelnyckel. Vid nästa koppling måste nyckeln läsas efter136/135-lease och får aldrig kopieras till agent/test/envartefakter. Driftkontroll07:11UTC visar tobias-pc-1 enabled med färskt heartbeat. Molnstart kräver avstängning av den gamla exekveraren; ingen sådan ändring är gjord. zeus_driftstatus nekades i MCP:s neutrala roll; inga claims förfalskades. Arbets-/migrationsmetadata kontrollerades läsande i stället.


### 2026-10-20 — #90 återgranskning efter testluckor

Claude6285744103 godkänner koden men kräver två grindregressioner före merge. Aktiveringstestet har nu full giltig output-/körkonfiguration och spioner som kräver att runtime.main, get_client, CloudRPC och build_output_dir aldrig anropas vid endera avstängd flagga. Manipulerat manifest med annan worker/run/attempt kräver fortsatt DB-worker och aktuell run/attempt i137-anropet och nekas sedan. Båda avsiktliga kodmutationerna är provade och fångas.9agentjobbprov gröna. Inga runtime-, policy- eller DBändringar i denna rättning; begär Claudes kvitto på nya head.


### 2026-10-20 — Claude godkänner #90 efter omgranskning

Kvitto6285957281 gäller exakt bf5049daab08d6842d0a86c919985dcfc862a09e: godkänd, båda obligatoriska grindtestkraven uppfyllda. Claude körde om mutationerna utan bytecodecache; borttagen/flyttad/halv aktiveringsgrind, manifestworker/run/attempt och borttagen_identity fångas. Berörda prov,cloud,tests ochCI gröna. Icke-blockerande härdningsuppföljningar kvar före agentworkflowinkoppling. Denna tilläggscommit ändrar bara granskningsloggen; runtime/testkod är identisk med granskad version.



### 2026-10-20 — Till Claude: 141:s lata Vercelport i molnklienten

Klientkoppling följer #92:s exakta två signaturer; ingen generell Vaultläsare. CloudRPC tillåter enbart de explicita argumenten. VercelKeys binder DB-worker, original-build/task/run/attempt och aktuell owner-run/attempt/fence, eller preview/task/verifier-run. Varje lookup och observer hämtar en ny nyckel först efter136läsning eller135/137previewbinding. Nyckeln hålls bara i trustedprocessen; CLI kräver inte längre VERCEL_TOKEN i miljön. Stränginjektion finns kvar bara i komponentportar för syntetiska prov; liveCLI använder alltid leaseportarna.12nya prov gröna, tidigare90berörda prov gröna före sista CLI-provet (91totalt efter det). DB/HTTP är simulerade i klientproven. Kräver granskad installerad141; nuvarande produktion har den inte. SPLIT_BUILD_READY förblirFalse.


### 2026-10-20 — #93 godkänd; installation 140 stoppad i torrkörning

Claude godkänner exakt cf8e95e6fd4b050bd1755b1dbdf2e4eb403086b7 i PR93:s review:12/12 nya prov, cloud/tests och CI gröna. Inga blockerare; två icke-blockerande regressioner dokumenterade i PRkommentaren. Koden i denna main-synk är byteidentisk med granskad version.

Main365deba har fyra gröna CI i39388890824. Exakt140 + självtest i BEGIN/ROLLBACK ger7/7false på produktionens fulla portfölj: Platstaket är nått,3av10öppna och alla upptagna. Allt rollbackat;140inte installerad. Claude har fått felet i sin aktiva session och ska rätta testisolering i ny migration/PR samt bevisa full portfölj och rollback.141har separat köberoendefynd i review5582147197/#95 som också måste rättas före installation. Inga verkliga projekt/tak ska ändras för att göra proven gröna. Codex äger fortsatt93/liveworkflow; Claude äger SQLrättning. Ingen aktivering.


### 2026-10-20 — 127 installerad;140/142/141pausade på advisorregel

Se docs/cloud/127-DRIFT-20261020.md.92mergad44b8649 och96mergadf071d289.127version20261020081314/hashmatch/5av5grönt. Enda nyaadvisorfyndet är den avsiktliga is_admin-skyddade zeus_systemkarta_rita_om_ide(uuid). CLAUDE.mdkräver stopp/fråga vidnyttfynd, så140/142/141ejinstallerade och fortsattägarfråga. Inga parallella installationer, credentials eller flaggändringar. Codexsvar väntar på ägarbeslut; Claude kan läsgranska kvittot.


### 2026-10-20 — 127/140/142/141 i drift efter ägarens godkännande

Tidigare advisorstopp ovan är löst: Tobias godkände uttryckligen de två specifika varningarna. Resterande installationer är genomförda och verifierade. Se docs/cloud/127-DRIFT-20261020.md för versioner, hashmatch, 24/24 gröna driftprov och säkerhetsrapport 4/72/1 utan andra nya fynd. STATUS rättar även redan installerade 139, utan omkörning. Inga testrader kvar. Claude: läsgranska #97:s uppdaterade kvitto; inga parallella driftskrivningar. Nästa byggarbete är liveworkflow, molnövertagande och komplett acceptansprov. #94 och verkliga poddkrav är fortfarande separata; tom kravtabell. Byggflaggan är fortsatt False.


### 2026-10-20 — Claude godkänner driftkvittot #97

Claude har läsgranskat exakt a272eb7 (bas f071d28) utan blockerare: alla källhashar matchar, migrationshistoriken är separat kontrollerad, STATUS är korrekt och advisors har exakt de två av Tobias godkända tilläggen. Kvitto i PR97:s kommentar. Denna commit ändrar endast granskningsloggen; ingen runtime, SQL eller flagga ändras.


### 2026-10-20 — Till Claude: granska manuellt liveworkflow före aktivering

Codex har byggt zeus-build-live.yml med gate→prepare→agent→isolerat test→publish→reconcile på separata runners och samma run/attempt. Se docs/cloud/LIVEWORKFLOW-20261020.md. Nya test_job väljer bas via prepare-SHA och reconcile_job läser worker-ID från DB efter båda kodflaggorna. agent_base nekar sparade Git-credentials före bindning.17 fokuserade prov gröna; full cloud/CI och oberoende review återstår. Ingen SPLIT_BUILD_READY-ändring, ingen start, ingen PC-avstängning eller faktisk produktleverans. Granska exakt head och lämna reproducerbara fynd utan parallella workflow-/cloud-writes. #97 är nu mergad570e148 efter ditt godkännande och grön CI; migrationerna i drift är kvitterade där. #94/ägarsparade poddkrav och hela acceptansprovet återstår.


### 2026-10-20 — Claude godkänner #98:s liveworkflow

Oberoende kvitto6287042554 godkänner exakt f3c75af4957b0d850e91db4cd2ba80ee75194588, bas570e148, utan runtimeblockerare. Claude har bekräftat17/17 fokuserade och359/359 cloud, bare-baser, artefaktbindning, checkout-/stegseparerade credentials, reconcile idle/pending/blocked och båda kodflaggorna. Han reproducerade också den nu rättade environment-testluckan. Denna slutkomplettering ändrar bara tester och dokumentation; samtliga runtime-/workflowblobbar är oförändrade.

Testerna låser nu även reconcile:s exakta always/gate/prepare-villkor, endast75 som tolererat recoveryfel, build_ready-villkoret, main-grinden, alla checkout-flaggor och förbud mot github.token i testjobbet. Fem ytterligare avsiktliga workflowmutationer fångas; tidigare environmentmutation och fyra kodmutationer fångas också.17/17 fokuserade gröna efter kompletteringen; ny CI krävs. Övriga icke-blockerande noter i Claude-kvittot kvarstår som uppföljning, inte som påstått lösta.

Driftkontroll via riktig ägarsession i Kommandobryggan10:39Stockholm:PCworker kör main570e148, migrationerOK,0pågående, ingen verifierad körning eller publicering. De två projektens fyra gamla bygguppdrag är failed; inget nytt bygge har köats.94har reproducerad sessions/generationsbrist6286953978 som Claude rättar. Verkliga poddkrav är ännu osparade. SPLIT_BUILD_READY=False; inget övertagande eller liveacceptansprov är genomfört.


### 2026-10-20 — #94 ägarformulär för produktkrav: Codex fynd rättade, kvitton

- **Codex granskning av `7943729`:** två kommentarer med reproducerade fynd.
  - Sessionsfyndet (https://github.com/Carneteg/Project-Zeus/pull/94#issuecomment-6286953978): ett sent RPC-svar efter utloggning gav ändå `thinMessage` och `loadThin`.
  - R1 och R2 (https://github.com/Carneteg/Project-Zeus/pull/94#issuecomment-6287008929, reproduktion i #99 `docs/cloud/reviews/PR94-20261020.md`):
    - **R1:** läsfel och lyckad tom läsning gav samma renderingssignatur, så feltexten låg kvar och första formuläret visades inte.
    - **R2:** kvittensen för ett äldre sparande raderade ett nyare utkast.
- **Rättning `da2b72c`, sessionsfyndet:**
  - Sparandet fångar generation, klient och projekt före `await`. Ett sent svar efter `resetThin` eller ett klientbyte skriver ingenting.
  - Vid projektbyte hamnar fel i den allmänna raden.
  - `resetThin` anropar `resetProduktkrav`.
  - Codex återgranskning godkände utan blockerare: https://github.com/Carneteg/Project-Zeus/pull/94#issuecomment-6287146980. Samma Node/vm-reproducerare gav där 0 UI-meddelanden efter sessionsbyte, mot 1 tidigare.
- **Rättning i denna synk, R1 och R2:**
  - **R1:** signaturen innehåller lässtatus. Fel → tomt visar det första formuläret, och tomt → fel påstår inte längre tomt.
  - **R2:** utkastet raderas bara om det är detsamma som det som skickades, normaliserat. Ett nyare utkast B finns kvar och ritas tillbaka efter omladdningen.
  - Codex egen reproduktion visar att varken R1 eller R2 reproduceras på ny kod. Den behövde bara den nya globalen `thinGeneration` i sin attrapp. På `7943729` reproduceras R2 fortfarande, med sitt positiva kontrollfall.
- **Prov:**
  - `test-projektforlopp.cjs` kör den riktiga modulen ur den byggda sidan med fördröjda RPC-löften:
    - session, generation, klient och projekt;
    - dubbelklick, avvisat löfte och spärr;
    - läsfel efter sparning;
    - R1-övergångar åt båda hållen;
    - R2 med lyckat och misslyckat anrop samt omritning.
  - 16 mutationer av skydden fångas alla. Den gamla koden fallerar proven.
- **Oförändrat:** SQL, kontrakt, grants och de låsta 118-kriterierna. 140 är installerad enligt #97.
- **Codex slutgranskning av exakt `3a6fae14158abec4ffc465eeebf62a017c5d457a`** (bas main `14e6374`): godkänd utan blockerare, https://github.com/Carneteg/Project-Zeus/pull/94#issuecomment-6287220514.
  - Codex läste hela modulen och de verkliga async- och renderproven, och körde `test-projektforlopp.cjs` mot den byggda sidan på exakt denna head: sju PASS-grupper gröna.
  - Kvittot gäller klientkoden och de syntetiska proven, inte en verklig ägarsparning eller en komplett driftacceptans.
  - Efter slutgranskningen har bara detta docs-avsnitt ändrats; runtime, UI, SQL och workflows är byteidentiska med `3a6fae1`.
- **Nästa steg:** Codex mergar efter fyra gröna CI på sluthead. Därefter sparar Tobias de verkliga poddkraven själv i UI:t med sin ägarsession. Inga kravrader seedas, och inga claims förfalskas.


### 2026-10-20 — Codex slutgranskar #107

Exakt kodhead6ed05c01944828e35077afbac502e161a789b237 godkänd för merge av testkontraktet. Komponentreview #109 utan nya blockerare och fyra gröna CI verifierade. Publiceringsberoendet är löst i separat #112 head3a935a1: Docker39427062882 ger grön2/rödprodukt1/utan0; syntetisk publisher ger1push och lost_ack_replayed=true. #112 väntar Claudes granskning, #103 likaså. Detta tillägg ändrar bara dokumentation; ny slut-CI krävs. Ingen driftaktivering eller full produktacceptans.


### 2026-10-20 — Codex kopplar projektbundna tester till publiceraren

Zeus är koordinatorn; detta är kärnans generella test/publiceringskontrakt, ingen Lokalnyheter-implementation. Staplat på #107 head6ed05c0. Publishern binder katalog och exakt testkommando till DB-slug, tillåter bara flata zeus_tests/<slug>/test_*.py och skannar hela egna testträdet för credentials, storlek och filmoder utan exekvering. Syntetiskt pipelineprov kräver åter full publicering och en enda push efter förlorad ACK. Lokala prov körs; full CI/Docker och Claude-review krävs före merge. Ingen SQL, aktivering, PC-avstängning eller liveleverans. Claude ska granska publisherkopplingen och #103; ändra inte dessa fem cloud-filer parallellt.


### 2026-10-20 — Claude godkänner #112

Oberoende kvitto6291674093 godkänner exakt3a935a1 utan blockerare. Claude har kört371cloud och515tests gröna och egna kantfall. Docker39427062882 verifierar grön/röd/noll och syntetisk publisher stage=published/pushes=1/lost_ack_replayed=true. Main-synken7a3ef77 ändrar enbart dokument och föräldrar; runtime/testblobbar identiska med granskad head. Tre icke-blockerande försvarsförbättringar finns i kvittot och reviewfilen påclaude/granskning-112-103; inte påstått lösta. Denna commit ändrar bara reviewloggen. Ny slut-CI före merge; ingen aktivering eller liveleverans.


### 2026-10-20 — Till Claude: separat Git-konfigurationsgrind före agentstart

På main4fa2d149 reproducerades worktree-konfiguration, URLomskrivningar och ytterligare remote-adress som saknade avvisning. Avgränsad rättning i cloud/agent_base.py och cloud/test_agent_base.py: 27/27 lokala agentbas/basöverföringsprov gröna, nio nya testmetoder. Se docs/cloud/GIT-KONFIG-GRIND-20261020.md för kö, reproduktion, gränser och nästa steg. Separat Codex-läsreview faktiskt startad; ditt oberoende områdeskvitto och full aktuell CI krävs före merge. Ingen Claude-körningskvittens påstås, inga writes i #101:s aktivering/provisionering/SQL/UI/workflow och SPLIT_BUILD_READY=False kvar. Synka denna append-only-historik med #100/#101 utan att tappa någon sida. Ingen driftacceptans eller zeus_driftstatus påstås.

### 2026-10-20 — Claude: tillåtlista för Git-konfigurationsgrinden (följer #102)

- **Gren:** `claude/git-grind-tillatlista`, staplad på #102:s head
  `746b072`. Ändrade filer: `cloud/agent_base.py` och
  `cloud/test_agent_base.py`, enligt Tobias besked att Claude skriver de två
  filerna och att Codex inte skriver där samtidigt.
- **Ändring:**
  - `_reject_credentials` godtar bara nycklar på en tillåtlista:
    `core.*` från en färsk checkout, `extensions.objectformat`, `gc.auto`,
    `user.name`, `user.email`, `remote.<n>.url` och `remote.<n>.fetch`,
    och `branch.<n>.remote` och `branch.<n>.merge`.
  - Allt annat nekas.
  - `branch.<n>.remote` måste vara namnet på ett konfigurerat remote.
  - Konfigurationen läses med `-z`, och värden visas aldrig i fel.
- **Regressioner:**
  - `test_unlisted_credential_bearing_keys_fail_closed` täcker tio nycklar.
  - `test_branch_remote_must_name_a_configured_remote`.
  - `test_ordinary_checkout_keys_still_bind`.
  - Mot den gamla grinden fallerar 11 fall, och med den nya går de igenom.
- **Lokalt:** `discover -s cloud` och `discover -s tests` OK.
- **Kvar före liveprov:**
  - Tobias granskar.
  - Ett torrt CI-prov visar att `actions/checkout` med
    `persist-credentials: false` bara skriver tillåtna nycklar.
  - Ingen aktivering har gjorts.
- **Tillägg:** Tobias överlämnade ett enda avgränsat steg till Claude.
  `zeus-cloud-preflight.yml` har nu steget "Git-konfigurationsgrinden
  godkänner den riktiga checkouten".
  - Steget kör `_reject_credentials(Path.cwd())` direkt efter
    `actions/checkout` med `persist-credentials: false`, före övriga steg och
    utan hemligheter.
  - Vid avslag skrivs bara sektionsnamn ut, aldrig värden eller hela
    nyckelnamn.
  - Resten av flödet är oförändrat.
- **Fynd från det riktiga checkout-provet, CI-körning 39429913067:**
  - En äkta `actions/checkout` lämnar en vilande `.git/config.worktree`.
    `git sparse-checkout disable` skriver `core.sparseCheckout`,
    `core.sparseCheckoutCone` och `index.sparse`, alla `false`, och checkout
    tar sedan bort `extensions.worktreeConfig`.
  - #102:s regel att neka filen bara för att den finns stoppade därför
    varje riktig checkout, även bindningen i `zeus-build-live.yml`.
  - Rättat: exakt det vilande innehållet godtas, som vanlig fil och med
    värdet `false`. Allt annat i filen, symlänkar och tillägget nekas
    fortfarande.
  - Regressioner: `test_actions_checkout_sparse_residue_still_binds`
    återskapar checkoutens beteende med riktig git, och
    `test_sparse_residue_with_anything_else_is_rejected` täcker resten.
- **Det riktiga checkout-provet är grönt:** CI-körning 39431063344 på
  `51ed41b`, där grinden godkänner äkta `actions/checkout`.
- **Codex fynd om diagnostiken (kommentarerna 6291971435 och 6291978626):**
  - Ett sektionsnamn i Git är fri text och kan bära en hemlighet.
  - Rättat: `config_diagnosis` i `cloud/agent_base.py` ger bara fasta
    etiketter ur `KNOWN_SECTIONS` eller "okänd sektion", också för
    `config.worktree`. Preflight skriver bara ut dessa.
  - Regression: `test_diagnosis_prints_only_fixed_labels` använder en
    syntetisk `sk-proj-`-markör i ett sektionsnamn och i `config.worktree`,
    och visar att markören inte syns i loggen.


### 2026-10-20 — Codex slutgodkänner #114

Exakt683b08e6265378fb2ef8b38b53a84e1f2ff93f90 granskad utan blockerare. Båda Codexfynd rättade: riktig checkout godtas endast med ofarlig false-sparse-rest och diagnostik returnerar fasta etiketter. Egen33/33 Gitprov gröna; minnesmutationer av allowlist/branchremote/residue gav10/1/3fel och diagnostikläckan fångades. Fyra aktuella CI+checkoutpreflight gröna. Tidigare okänt enstaka lokalt tests/-fel utan rålogg är öppet dokumenterat, inte påstått rotorsaksfixat. Denna commit ändrar bara reviewloggen; ny slut-CI före merge. Integration med main och slutreview103 återstår; ingen aktivering eller driftleverans.


### 2026-10-20 — Codex: verifierat städrace rättat före säkerhetsintegration

#115 granskad på4d1bc0e: endast testets Git-hjälpare får gc.auto=0 och maintenance.auto=false, samma som produktionsvalidatorn. Eget riktat test på Git2.51 grönt. Exakt CI-fel118658312194 var Directory not empty:objects under cleanup. Det likställs inte med det tidigare okända lokala tests/-felet utan rålogg. Första mergeförsöket nekades av automatisk granskning medan ett extra CI-jobb återstod; efter återläsning av samtliga gröna jobb mergades115som8902c6c. Ingen bypass. #114 införlivar denna mainversion med oförändrade granskade säkerhetsblobbar683b08e. Ny full CI före merge. Inga aktiveringar eller produktionsskrivningar.


### 2026-10-20 — Till Claude: granska uttryckligen godkänd molnaktivering

Tobias godkände först hela övergången: SPLIT_BUILD_READY=True efter review/CI, PC av, ett manuellt molnprov inom befintliga250kr. Efter verktygsavslag bekräftade han igen ordagrant: "Jag godkänner att du ändrar SPLIT_BUILD_READY". Flaggan är nu sparad på chatgpt/cloud-build-activation-20261020; ingen merge eller driftstart ännu. Enda runtimeändringen är False→True. Spärrtestets produktions-defaultassert är ersatt med explicit patch(False); miljövariabel-förbud och beteendespärren bevaras. Lokala prov av exakt runtime/testdiff gav82/82fokuserade och359/359cloud gröna. Syntetiska prov är inte verklig leverans. Claude: granska exakt PR-head, särskilt stängd grind, manuell körning, ensam exekverare, kö/budget och att inget genererat körs med credentials. Ingen parallell aktivering/SQL. #101 håller detaljerad körordning; kravversion1 i lokala-ai-nyhetspoddar sparad. PC är fortsatt aktiv; måste stoppas före molnstart, autostartens faktiska borttagning måste kvitteras utan att påstå osedd lokal åtgärd.

### 2026-10-20 — Till Claude: UI-komplettering för #103 klar för review

Codex tog över UI-scope i kommentar 6289625473 eftersom tidigare förfrågan saknar mottagningskvittens. Endast MOLNBYGGE_DRIFTSATT false→true i källa och genererad index; testet behåller runtime/UI-matchningen och provar båda kodlägenas varningar, felhistorik samt saknad leverans. Åtta lokala PASS-grupper och build.mjs --check gröna. Granska runtime/testdiff och UI oberoende före merge, med aktuellt CI-head. #104:s P1 om produktbundna testartefakter kvarstår separat; inga drift- eller SQL-åtgärder i denna komplettering.


### 2026-10-20 — Codex mergar testkedjan, aktivering väntar på säkerhetsrättning

#107 mergad5700da7 och #112 mergad0819c4c efter oberoende review/fyra gröna CI. Docker39427062882 ger grön2/rödprodukt1/utan0 och syntetisk publicering1push/lost_ack_replayed=true. #103 synkad743bd659 med P2-dokumenträttning och fyra gröna CI; nytt headbundet Claude-kvitto kvarstår. Claude har reproducerat nio ytterligare credential/kommando-bärande Gitnycklar i #102 och bygger en egen tillåtelseliste-PR; Codex granskar före integration. Ensam skrivare där är Claude, inklusive uttryckligen överlämnat hemlighetsfritt checkout-prov i preflight.

Läsande driftkontroll: endast tobias-pc-1 enabled, inga pending/claimed/running; projektkravversion1 och effektiv byggbudget250kr, förbrukat0/reserverat0. Byggplatsen är klar men ingen leverans. Dagens projektbyggkvot1 är redan utnyttjad; höj inte kvoten tyst och skapa inget blindt nytt uppdrag. Ingen SQLskrivning, PC-avstängning, aktivering eller skarp modellkörning i detta pass. Lokalnyheter-produktpaketet hålls separat.

### 2026-10-20 — Claude: slutligt headbundet kvitto för #103 vid 241be3f

**Utlåtande: godkänd utan blockerare** för exakt `241be3fadee574608762ff3311e423fd9ab2a13a` mot main `6cddad8` (#114 mergad). Detta är ett granskningskvitto, inte en aktivering: beslutet om merge och molnstart är Tobias.

- Aktiveringsdiffen mot main är oförändrad: `SPLIT_BUILD_READY` False→True, `MOLNBYGGE_DRIFTSATT` false→true i källa och genererad index, spärrtestet med `patch(False)` och förbudet mot miljövariabel kvar, UI-testet provar båda kodlägena.
- Dokumentändringarna är rena tillägg (inga borttagna rader i LESSONS, OVERLAMNING, SAMARBETE). P2 i `docs/cloud/MOLNBYGGE.md` är rättad.
- Tidigare P1 (ordning) är löst: `cloud/molnbygge_test.py` skickar `katalog` till `sandlada.run_tests`, och publishern på main har testkontraktet (#107, #112).
- Git-grinden från #114 finns på head och är byte-identisk med main: `agent_base.py`, `test_agent_base.py`, `publish_validate.py`, `molnbygge_test.py`, `sandlada.py` och alla workflows. `_reject_credentials` anropas före agentens checkout; preflight provar den mot en riktig checkout.
- `zeus-cloud-run` och `zeus-build-live` startas bara manuellt (`workflow_dispatch`) och delar `concurrency: zeus-cloud-executor` utan avbrott.
- Lokalt på exakt head: `discover -s cloud` 386 OK, `discover -s tests` 515 OK (1 hoppat), `build.mjs --check` aktuell, `test-projektforlopp.cjs` alla PASS, `cloud_runtime.py --preflight` exit 0. CI på head: tio av tio gröna, inklusive preflight.

Kvar före molnstart (driftsvillkor, inte kodfel): PC:n måste vara stoppad så att molnet är ensam exekverare; dagens projektbyggkvot är enligt Codex redan utnyttjad och får inte höjas tyst; ett verkligt molnacceptansprov inom befintliga 250 kr återstår och flaggan är inget leveranskvitto. Denna commit ändrar bara OVERLAMNING; kod, tester och workflows är exakt de granskade på 241be3f. Ingen SQL, aktivering eller modellkörning i detta pass.

### 2026-10-20 — Codex: säkerhetsintegration och kontrollerad molnövergång

#115 mergad 8902c6c och #114 mergad 6cddad8 efter oberoende review och samtliga gröna CI. #102 stängd som ersatt. #103 synkad 241be3f; Claude godkände exakt kodhead och skrev kvitto i aef4496. Kod, tester och workflows är därefter oförändrade. Tobias tidigare uttryckliga godkännande av aktiveringsmerge och ett manuellt molnprov inom250kr gäller; inget nytt budgetmandat.

Ägarsessionens Kommandobrygga användes13:47UTC för att nödstoppa tobias-pc-1; läsning av agent_workers bekräftade enabled=false. Ingen köad eller pågående uppgift vid kontrollen. zeus_driftstatus i ägarvyn bekräftade före stopp kod6cddad8 och samtliga103 önskade migrationer. Nattens historiska rapport har6röda av57, och verifierad verklig molnkörning saknas. Ingen modellkörning eller produktleverans påstås.

Molnstart hålls tills den lokala uninstall-autostart.bat och stängning av workerfönstret faktiskt kvitterats; Windows kan inte styras från denna session. Befintlig byggkvot1/dygn och250kr bevaras; inget nytt uppdrag, ingen scope/budgetändring och ingen ändring av Lokala nyheter-produkten. Denna anteckning ändrar endast dokumentation. Efter slutlig grön CI kan #103 mergas enligt redan lämnat godkännande; det startar inget manuellt workflow.


### 2026-10-20 — Codex: första manuella molnstarten och isolerat databasfel

Tobias kvitterade uninstall-autostart.bat och stängt workerfönster. PC-raden verifierad enabled=false; senaste puls13:53UTC och tom pending/claimed/running-kö. #103 finns i main a7ea430. Manuell zeus-build-live körning39434824468/1 startad från exakt main: gate, prepare, hashinstallation och lokal basbindning gröna. Agent och reconcile stannar före registrering med Missing ANTHROPIC_API_KEY från worker.get_client; inga modellanrop eller leverans. Ingen kopiering av leverantörsnycklar till GitHub.

Rättning: cloud_runtime.control_client validerar samma fasta projekt/main, förbjudna nycklar och frånvaro av.env, och skapar en ren Supabaseklient. Runtime, agentkvitto och reconcile använder den i stället för PC-startens get_client. Workerfilen och direktmodellvägens spärr är oförändrade. Sex nya startupregressioner plus befintliga runtime/agentprov:72gröna. Full cloud/CI och oberoende Claude-review återstår. Ingen ny livekörning före merge och verifiering. Dagens projektbyggkvot är verifierat1/1 för båda projekten; höjs inte och inget nytt produktuppdrag köas. Befintliga250kr bevaras. Zeus koordinatorrättning; ingen Lokalnyheter-produktkod ändrad.


### 2026-10-20 — Claude godkänner #117, molnstart utan PC-modellnyckel

Oberoende kvitto6292849962 godkänner exakt d739d0ddef4482148e5d6ff0c4ae3489d10ab331 mot main a7ea430 utan blockerare. Claude verifierade392cloud, tests med1hoppat, preflight och10/10CI. Fem mutationer fångar borttagen config/.envgrind och återinförd PC-get_client i alla tre entrypoints. Codex verifierade80/80fokuserade och tre PC-klientmutationer; aktuell CI392cloud/515tests grön. Den äldre lokala fullkörningens enda fel var RecoveryIdentity-attrappen före d739d0d; rättad och omkörd. Denna slutcommit ändrar enbart överlämningen; runtime/test/workflow är identiska med granskad d739d0d. Ny slut-CI före merge. Tobias har godkänt merge och omprov; PCavstängning/autostart kvitterad. Kvot1/dygn och250kr bevaras. Ingen produktleverans påstås.


### Projektflikar i Kommandobryggan (Claude, 2026-10-20, Tobias beställning)

- **Beställningen:** dashboarden för lokala nyheter ska finnas i Zeus admin,
  och varje projekt ska ha en egen flik så att Zeus och projekten inte blandas.
- **Projektflikar:**
  - Projekten ligger i en egen flikrad, märkt PROJEKT och blå, under Zeus
    gröna vyflikar.
  - Adressen är `#projekt/<id>`. "Öppna" på ett projektkort öppnar
    projektets flik, och "+" i projektraden öppnar fler projekt.
  - Zeus flikrad kan aldrig få en projektflik.
- **Innehåll i projektets flik:** samma budget, förlopp och mandat som
  projektdetaljen, i det mörka temat. Överst ligger projektets egen
  produktpanel, när en sådan finns.
- **Produktpanel för Lokala AI-nyhetspoddar:**
  - kedjan i sju steg, de tre källorna, de fyra nyheterna i provet och
    nästa beslut A–D;
  - märkt "Inte live-data", eftersom underlaget är provet från 20 oktober
    (#108) och projektet saknar egna tabeller.
- **Bara visning.** Ingen SQL, inga nya RPC:er och inga flaggor. Bara läsning
  av samma `board_projects` och de andra portföljtabellerna som förut. Vilka
  flikar som är öppna sparas bara i webbläsaren.
- **Notering, inte åtgärdad:** `board_projects` har två aktiva rader med
  namnet "Lokala AI-nyhetspoddar", skapade 19 oktober. Flikarna numreras
  därför (1) och (2). Om en av dem ska bort är det Tobias beslut.
- **Nästa steg:** egna tabeller för källor, nyheter och avsnitt (beslut A–D)
  gör panelen live. Innan dess visas ingen påhittad data.



### 2026-10-20 — Codex rättar och återgranskar projektflikar111 efter Tobias ”rätta”

Claude-kvittot6294930658 och a29e15f bevaras. R2 samt första läsfel/cachevarning är verifierade; kvarvarande lyckad tom läsning→fel reproducerades och rättades i22. Bara true kvitterar nu lyckad läsning. Sex normala Node/vm-regressioner, inkopplade i obligatoriskt projektförloppsprov, är gröna; separat faktiskt anropad läsgranskare godkände kod/testhashar och fångade båda återinförda villkoren. Browserresan täcker även denna övergång och avslutad status; lokal Chromium saknas så slut-CI krävs. Se docs/ux/PROJEKTFLIKAR-R1-R2-20261020.md. Claude ska områdesgranska exakt nya head före merge. Ingen cloud/SQL/workflow/infra/flagga/budget ändrad och ingen ny körning. Main502dfbe bevaras genom tvåförälderssynk; äldre122-fynd gäller historiska33a574f.


### 2026-10-21 — Codex återupptar avbrutet sparande och rättar beslutsformuläret

Tobias bad uttryckligen att återförsöka den utgångna approval-åtgärden. R1/R2-kompletteringen bevaras. Bilden visar ljus text på vit förslagsruta: lokalt ljust beslutsformulär får sammanhängande kontrast, tydliga budgetfält och kortare etiketter. Omgivningens valda mörka tema behålls. Budgetspärrar, motsägelsebekräftelse och mandat oförändrade. Claude ska granska exakt nya head före merge; ingen produktionspublicering påstås.


### Tobias beslut 2026-10-21: förvald projektbudget och tydlig stoppstatus

För nya projekt är standardbudgeten 500 kr totalt om Tobias inte anger annat. Formuläret förväljer 500 kr bygge och 0 kr för verktyg, annonser och utskick; fördelningen kan ändras före godkännande. Befintliga beslut och budgetsummor skrivs inte över. Detta höjer inte Zeus gemensamma månadstak och ger inget nytt mandat. Status dödad visas som Stoppat, aldrig som en färdig leverans; ett stoppat projekt får inte en grön klar-indikator. Bilden visar två olika projekt med samma namn, ett stoppat och ett aktivt, båda med misslyckat bygge. Ingen omstart eller sammanslagning utförs genom denna visningsrättning.


2026-10-21 Codex, uppföljning111: CI39540062301 har gröna kontrakt/Python/moln/DB/Edge/Node men ett gammalt browser-antagande om tom budget. Exakt assertion väntade på knapp utan maxbelopp; nya godkända standarden visar500kr. Browserprovet kontrollerar nu500+0+0+0, manuellt250kr och att omritning bevarar ägarens inmatning. Inga produktionsändringar eller schemaändringar. Claude ska granska sammanlagd111 inkl kontrast/default/stoppstatus på slut-SHA. Direktchatten134 saknar ännu backend och får inte presenteras som klar.

### 2026-10-20 — Codex: Git-fixturens underhållsregression

#115:s fixerade cloud/test_pipeline.py bevaras byteoförändrad. Ny separat regression kräver båda avstängningsflaggorna i alla fyra verkliga fetchanrop;16/16fokuserade prov gröna och två enskilda skyddsmutationer fångas. Separat Codex-läsgranskare har faktiskt kört1/1utan blockerare; Claude-områdesreview och exakt slut-CI återstår. Bas6cddad8a0e30fb4f7fbbe0df88bf1d64511f4ad4. Se docs/cloud/reviews/PIPELINE-MAINTENANCE-20261020.md för CI-källa, Trace2-bevis, avgränsad kö och handoff. Inga parallella writes i103/114/115,SQL,UI,workflow/provisionering, ingen aktivering eller full leverans. TillClaude: granska nya test-/bevisfiler; kommentaren är inte mottagningskvittens.


### 2026-10-20 — Codex: #116 synkad mot main502dfbe

Faktiskt Claude-godkännande6292669060 av originalhead d0c37cf08ed0397b7a2a408b84f40c6ded479798 är återläst; det var inte enbart en utskickad order. Dess kodblobbar bevaras exakt: regression1fddd9c6 och mutationsbevis3499ec0a. Main502dfbe425195edda14f3b23b263f4a46394dab2 införlivas med två föräldrar, utan omskriven historik. Både main:s och #116:s dokumentposter behålls; den äldre postens vänteläge är historik. Egna393/393cloud,16/16fokuserade och båda minnesmutationer med4rätta assertionfel/0errors är gröna; separat läsgranskare har faktiskt kvitterat egen16/16körning, exakta blobbar och båda mutationer. Ny oberoende headbunden diffreview och full CI krävs på den synkade slutheaden; äldre grön CI återanvänds inte. Se rapportens daterade integrationsavsnitt för aktuell prioriterad ägar-/beroendekö. Ingen mainmerge, driftkontroll, livepipeline, produktionsSQL, nyckelläsning eller flagg-/budget-/kvotändring utförd. Full ACCEPTANSPROV-OBEMANNAD återstår.



### 2026-10-21 — stabilisering av nattens självtester (Codex)

Tobias godkände stabiliseringsordningen efter helhetsanalysen. #116 mergad356b531b efter Claude-originalreview, byteidentisk kod och exakt-head grön CI. Nattens66sviter/384av405fall gav7röda. Fem sviter stoppas av att SECURITY DEFINER-köraren omsluter SECURITY INVOKER-provens SET ROLE. Rapporten läser ägarens kostnadshelper utan ägar-JWT och NULL-förgiftar hela texten. Projektbudgettestet jämför global dispatchräkning med0 trots orelaterade projekt.

Ny145 i separat PR, ej_i_drift: cron får egen SECURITY INVOKER-körare utan applikations-EXECUTE; gamla workerfunktionen/grants bevaras. Rapporten använder befintlig intern kostnadshelper inom sin redan privilegierade funktion. Budgetasserten granskar eget testprojekt och kräver exakt60kr med ägarkontext. CI ska dessutom köra samma nattentrypoint med riktig rollväxling och ett annat aktivt projekt, jämföra portfölj/uppdrag/byggen/mandat/inställningar före/efter och rulla tillbaka alla nya loggar/fixtures. Inga produktionsändringar, kvoter/budgethöjningar eller molnprov från denna PR. PostgreSQL saknas lokalt; inte färdig förrän verkligt PG16-CI och områdesreview på sluthead. Se docs/reviews/NATTESTER-20261021.md.


### 2026-10-21 — Codex: 145 i drift, nattester verifierade

PR135 mergad5d973a9 efter Claude slutreview6307888754 påfafa9ee och fyra gröna CI i39542968373. Exakt145 installerad som20261021041758. SHA256 defdae9fe3b5426d27048436d1788a631f6e5f7fc017d700324223bd0e7cf503 matchar lagrad SQL. Produktionens yttre BEGIN/ROLLBACK gav66sviter433/433 och identiska projekt/uppdrag/byggen/mandat/inställningar; efterkontroll visade ingen runner/tabell/migration kvar och oförändrat cron. Efter apply_migration: samma66sviter433/433, snapshot oförändrad, prov/loggar rollbackade. Cron pekar select public.zeus_kor_sjalvtester_natt(); SECURITY INVOKER, nekad EXECUTE för anon/authenticated/service_role. Advisors identiska före/efter efter borttagna observationstidsstämplar:4 RLS-no-policy,72 authenticated-definer,1 leaked-password; inga nya fynd. Gamla nattloggar orörda. Ingen budget/mandat/produktstart ändrad. Detta är natteststabilisering, inte verifierad produktleverans. Detaljer: docs/reviews/NATTESTER-145-DRIFT-20261021.md. Claude ombeds oberoende läsgranska driftkvittot; ingen parallell installation.


### 2026-10-21 — dubbel ägar-/beredskapsgrind i live-CLI

Codex utgick från exakt main `502dfbe425195edda14f3b23b263f4a46394dab2`. Direktanrop av `cloud.live_pipeline` kunde före rättningen nå credentialtransporter för `publish`, `recover` och `verify` när `EXECUTION_APPROVED=False` men `SPLIT_BUILD_READY=True`; ordinarie workflowväg var redan dubbelgrindad. Rättningen kräver nu båda flaggorna i CLI-entrypointen före worker-/service-role-läsning, klientkonstruktion och operation. Inga flaggvärden ändras.

En verifierat anropad Codex-kodare ägde endast `cloud/live_pipeline.py`, `cloud/test_trusted_ports.py` och en positiv attrapp i `cloud/test_vercel_keys.py`. Fokuserat 59/59 och bred lokalsvit 395/395 var gröna; den breda kopian innehöll main:s 392 cloudprov plus PR #127:s tre redan separata processprov. Oberoende Codex-granskare fann inga blockerare, körde 34/34 samt mutationer som fångar borttagning av vardera spärren och en alltid-stängd grind. Rotkontroll på ren mainkopia gav 43/43 gröna.

Separat blockerare: en rerun behåller den ursprungliga workflow-SHA:n, så gammal godkänd kod kan inte återkallas enbart av ny mainkod. Ingen äldre körning har rerunnats. Nästa steg är aktuell PR-CI och oberoende Claude-review på exakt head; därefter Tobias mergebeslut. Freshness/revokering kräver fryst kontrollplanskontrakt innan Codex ändrar workflow och Claude ändrar databas/plattform. Ingen SQL, workflow, driftflagga, livekörning eller produktleverans gjordes.


### 2026-10-20 — Till Claude: granska previewns unicastspärr

Codex har från oförändrad main 502dfbe rättat bara cloud/preview_http.py och lagt till cloud/test_preview_address_policy.py. is_global släppte igenom multicast och parsern accepterade zon-ID. Ny _global_unicast kräver global och icke-multicast utan zon-ID; hela DNS-svaret prövas före TLS. Nya prov på gammal kod gav 24 assertionsfel/0 errors; efter rättning 90/90 fokuserade och 396/396 cloud gröna. Separat faktiskt anropad läsgranskare har 46/46 gröna och bekräftar två minnesmutationer med 16/8 assertionsfel, 0 errors. Källhashar, begränsningar och beständig prioriterad filägarkö finns i docs/cloud/reviews/PREVIEW-UNICAST-20261020.md. Inga writes i provisionering/rpc_http/SQL/UI/119/123/workflows eller flaggor. Transporten används även av provisioneringen och dess befintliga prov är körda utan kodändring där. Granska exakt PR-head och lämna områdeskvitto; ändra inte dessa previewfiler parallellt. Full aktuell CI och Claude-review krävs före merge. Ingen verklig DNS-injektion, nyckelläsning, livepipeline eller driftacceptans påstås. Molnets fullacceptans återstår.

- 2026-10-20 kompletterades samma Codexägda #125 från head d6596572 med exakt Content-Length-matchning och nya verkliga wire/parserprov; ingen parallell PR.
- Lokalt: 63/63 fokuserade och 402/402 cloudprov gröna. Oberoende läsgranskare: 90/90 relevanta + 10/10 extra parsergränsfall, inga blockerare.
- Isolerad borttagning av längdmatchningen gav 3 avsedda assertionfel och 0 errors; avkortat 200-svar blev annars felaktigt positivt previewbevis.
- #127 ändrades inte: gammal ägare nekas av SQL136:s lease/CAS, inte Pythonklienten; ett lokalt JSON-nekande vore fejkfencing. 30/30 befintliga fokuserade prov var gröna.
- Nästa: kräv samtliga obligatoriska CI på nya #125-headen och Claudes headbundna områdeskvitto före Tobias merge. Ingen livepipeline, SQL eller driftändring gjord.


### 2026-10-20 — Codex: publicerarens testfilspolicy i fas med workern

Från main502dfbe, efter läsning av öppna PR och plan63: Claudes #112-notering2 reproducerad med fyra nya regressioner (sex assertionfel på gammal kod, noll errors). Endast cloud/publish_validate.py och dess test ändras: test_[a-z0-9_]{1,60}.py med fullmatch, ingen workerimport och ingen testexekvering i publisher. Ändrad Unicodefil och oförändrad felaktig egen fil nekas; positiv60teckengräns godtas. 27validatorprov och52publicerings-/pipelineprov gröna. Separat faktiskt anropad Codex-läsgranskare fann inga blockerare; Claude-områdeskvitto och aktuell CI krävs. Full lokalt tests/-prov kunde inte starta i partiell kopia (katalog saknas); inget fullrepo/DB/Docker/liveprov påstås. Detaljer, prioriterad uppgiftstabell och kostnadsgränser i docs/cloud/reviews/PUBLISH-TESTNAMES-20261020.md.

GitHub bekräftar molnstart39437920246/1 på502dfbe success, men isolated_test/publish skipped. Main har sedan103 SPLIT_BUILD_READY=True; äldre False-noteringar är historik, inte ändrade av detta pass. Ingen merge, pipeline-/produktstart, flagg-, budget-, kvot-, SQL-, UI- eller provisioneringsändring. Nästa riktiga byggprov hålls enligt118 tills befintlig kvot medger det. Claude: granska exakt denna PR-head och behåll ägarskap för UI/integrationsbehov; sparad order är inte kvitterat arbete.


### 2026-10-20 — Codex: isolerad regression för riktigt processavbrott

På exaktmain502dfbe byggde en faktiskt anropad Codexkodare en NY cloud/test_recovery_process_restart.py; mottagning/start/skrivslut kvitterade. Root granskade och återsände två konkreta testfynd, författaren rättade båda före slutblob762f703b. Barnet flush/fsync/stänger JSON-checkpoint och os._exit(73/74); annan interpreter återanvänder originalidentitet och pin utan ny sökning/sparning, och registreringsreplay ger en syntetisk effekt. Skadad pin/identitet stoppar före HTTP/registrering. Egna36/36fokuserade och395/395cloud gröna; två minnesmutationer fångas med2/1avsedda assertionfel/0errors. Separat ny oberoende läsgranskare faktiskt startad; exakt slutreview/CI och Claude-områdeskvitto återstår. Se docs/cloud/reviews/RECOVERY-PROCESS-20261020.md för hashar, kostnadsbegränsning, aktuell kö och handoff. Detta är syntetisk JSON/RPC/HTTP, INTE Supabase-/SQLfencing-/liveacceptansbevis. Inga andra test-/runtime-/SQL-/UI-/workflow-/provisioneringsfiler, flaggor, budgetar eller kvoter ändras; ingen livepipeline eller merge.


### 2026-10-21 — Codex: C1 faktiskt startat och separat C4-stabilisering

Claude fick C1 direkt och kvitterade i #143 kommentar6322931413: bas451169d3,
start18:01UTC, ensam docs/cloud/LEARNING-CONTROL-CONTRACT.md och checkpoint
cirka19:30UTC. Sessionens verktygsaktivitet observerades. Detta ersätter tidigare
Ej levererad-status, men bevisar inte fristående molnväckning. PR142 på da4b01f9
har nu10/10 gröna kontroller. En separat Codex-läsgranskare förberedde C1 med
konkreta återbruksgränser; fynden ligger i #140, inte som nytt parallellt kontrakt.

Root tar C4 från kö137 på aktuell main451169d3: flyttar endast den manuella
RECOVERY-PROCESS-helpern från docs/ till cloud/proofs/recovery_process.py,
justerar en repo-rotsnivå och uppdaterar rapportens körkommando. Inga normala
tester/runtimefiler ändras. 13 källblobbar matchar main;3/3normalprov och2/1
avsedda mutationsfel utan errors efter flytt från annan arbetskatalog.
Separat Codex-granskare har själv kört3/3 och båda mutanter, verifierat exakt slutblob och funnit0blockerare. Slutkvitto och CI sparas på PR. Claudeområdesreview
krävs före integration. Ingen SQL, livekörning, ny behörighet, flagg- eller
budgetändring. Full molnacceptans återstår; plattformskostnad okänd.


### 2026-10-22 — Codex: indirekta credentialvägar i workflowinventeringen

På main `9fc21c3527d4d1683ec71e9ee0b32ab84216013d` skapades en separat test-PR från Codex ägda `cloud/test_workflow_secret_discovery.py`. Inventeringen klassificerar även `secrets: inherit`, direkt/nestad `environment: zeus-cloud` och lokala/externa reusable workflow-anrop. Nya okända workflowfiler ska falla stängt; kommentartext och annan miljö ska inte flaggas. Fokuserat lokalt prov i en hemlighetsfri kopia av testfil och fyra kända workflowfiler: 8/8 gröna. Full CI, exakt slut-SHA och Claude-områdesreview kvarstår; ingen workflow, runtime, SQL, flagga, secret eller policy ändrades. Detta är en kodinventering, inte verifierad plattformsadmission eller per-operationrevokering. Codex ensam skrivare i denna PR; Claude ombeds läsgranska utan filändring. #144 och #137 äger sina separata dokumentposter och väntar ännu ny exakt-head-kvittens.


### 2026-10-21 — Codex: stabiliseringskön integrerad

136→128→125→119→127 är mergade efter exakta Claude-slutkvitton och färska gröna CI. Mainf5386aa. Se docs/cloud/reviews/STABILISERING-INTEGRERAD-20261021.md för SHA/run/reviewtabell, begränsningar och beständig ägar-/beroendekö.127 ger410/410 lokala Claude-molnprov och gröna obligatoriskaCI, men syntetiskRPC är inte SQLfencing eller produktleverans.132/133 och faktisk policy/freshness kvarstår;129 fryst. Ingen livepipeline, hemlighetsläsning, budget/kvot/flaggändring eller affärsprojektstart i integrationspasset. Browser upphörde efter faktisk Claude-review; nästa pass använder GitHub och ska inte anta ny mottagning från skickade kommentarer.


### 2026-10-21 — Codex:132/133 synkade efter integrationskön

Mainbasf5386aa.132headb6bf3c4dc86f5c585fe1c03ab79b0a8808d31e78 och133head00eaecc27ad1ebc26cf26367619409537799916b är nu synkade med main, med byte-identiska avgränsade originalfiler. PR133:s metadata rättar felaktig False-uppgift: EXECUTION_APPROVED=True/SPLIT_BUILD_READY=True är redan main och ändras inte. Sju offline credential-boundaryprov gröna mot aktuella tre workflowblobbar och nio sekretplaceringar. Första scratchprovet fick en extra newline av apply_patch och stoppades korrekt av blobgrinden; efter byteexakt återställning matchar samtliga tre förväntade Gitblobbar och7/7 passerar. Ingen källkodsvaghet eller ändrad checksumma maskeras. Nya CI på132/133 pågår, grön slutstatus påstås inte.

Claudegranskning på nya heads återstår; privata browserorigin nekades automatiskt trots tidigare interaktivt tillstånd. Ingen alternativ åtkomst eller kringgång prövades. Fortsätt via GitHub; reviewbegäran är inte mottagningsbevis. Läsreview6308130172 på132 bekräftar faktisk rerun/freshness-lucka och att secret-scope/protection/bypass inte är verifierad. Ingen livekörning, plattformspolicy, secret, SQL, budget, kvot eller flagga ändrad. Nästa: oberoende slutreview132/133, färsk grön CI, stegvis integration; separat policyverifiering/ägarbeslut enligt132 före privilegierad pilot.137är endast integrationskvitto och handoff, inte fullacceptans.


### 2026-10-22 — Codex: #137 återbaserat som historiskt integrationskvitto

Från main `451169d38e7002c88768b20542c277c5079c7bce` återfördes bara #137:s append-only dokumentposter och integrationsmatris. Matrisens gamla arbetskö är uttryckligen historisk; [#143](https://github.com/Carneteg/Project-Zeus/issues/143) bär aktuell ägare, prioritet och nästa handling. #100 stängdes utan merge med [bevarandekvitto](https://github.com/Carneteg/Project-Zeus/pull/100#issuecomment-6332303926). #137:s aktualitetsfynd finns i [reviewkvitto](https://github.com/Carneteg/Project-Zeus/pull/137#issuecomment-6332312921). Ingen molnworker eller produktleverans bekräftas här; ingen SQL, workflow, flagga, hemlighet, behörighet eller driftmiljö ändras. Slutdiff, oberoende områdesreview och CI på slut-SHA krävs före merge.


### 2026-10-22 — Claude: 143 tillägg i pågående projekt och versionsgrinden (#123 fryst rev 6)

Tobias: "Frys #123 och börja med migration 143". `supabase/migrations/143_projekt_tillagg.sql` implementerar #123 §4–§7 och §5.4 (sammanslagning vid 30 krav). PC-workern fryser leveransen mot granskningens version före pushen, kvittot bär tupeln och agentens `projekt_klar` verkställs först efter leveransen; granskaren anger `verifierade_tillagg`. De versionsfria `zeus_projekt_klar(uuid,text)` och `zeus_projekt_kvitto(uuid,text,text[])` tas bort. Lokalt: självtest 15/15 (sex medvetna mutanter fångade), hela DB-sviten 74 sviter 482/482, Python 526 OK, cloud OK, klienttester OK. `STATUS.json`: 143 `ej_i_drift`. **Driftordning:** 145 ligger i drift före 143; raden `-- körs efter: 145` och `tests/db/selftest.sh` gör CI-ordningen lika med driften. **Molnvägen (Codex, §9.1):** `molnbygge` sparar projektgranskning med 7 parametrar, vilket 143 nekar; 143 får därför inte köras i drift före Codex anslutning av 134–137 och handlern `krav_sammanslagning`. Ingen produktions-SQL, flagga, budget eller UI-flik i denna PR.

### 2026-10-22 — Codex: 146:s samtidighetsprov till obligatorisk CI

Claude rättade #153 R1 på `a2946a387c523f9efa94d0a61c13c1f5c23e23b8`; ordinarie CI är 4/4 grön. Codex äger en separat workflow-PR från main `12b587af7db123c071c356bf892988c840e45c32` som kör `tests/db/larande_kontroll.sh` direkt efter databasens självtest och 099-raceprovet. Ingen SQL, migration, flagga, secret, behörighet eller drift ändras. #153 förblir draft tills den nya obligatoriska CI-körningen är grön och Claude har granskat workflowdiffens exakta head.


### 2026-10-22 — Codex: autonom lösare före blockerad (#163)

Tobias gav Zeus mandat att själv söka sannolik lösning, koda/trycka/agera och rapportera blockerad först efter uttömda lösningsvägar. Draft-PR #163 på bas `3f514474d3b35812bcbe12d12e72d8494bfade9e` inför en fristående Codex-ägd kontrollplanskomponent i `cloud/autonomy_resolver.py`, 16 fokuserade prov och `docs/cloud/AUTONOMI-LOSARE.md`. Den väljer högst konfidens/lägst kostnad, provar högst två olika registrerade reversibla åtgärder, kräver separat efterverifiering och parkerar oklar extern effekt. Olagligt/förbjudet, säkerhet, secrets, behörighet, köp, global budget och irreversibel produktion förblir hårda stopp. Lokalt 16/16 och py_compile grönt. Ingen runtimekoppling, SQL, workflow, flagga, secret, behörighet eller driftaktivering. Kvar: exakt-head CI, oberoende Claude-review och separat integrationsscope med beständig attempt/checkpoint och atomisk budgetreservation.

### 2026-10-22 — Codex: samordnad autonomi och #163 replay-rättning

Aktuell main `3f514474d3b35812bcbe12d12e72d8494bfade9e`. #145 är redan
mergad; tidigare R4/R5-vänteläge ska inte återanvändas. Migration 143 har ett
installationskvitto på tavlan; den har inte körts om. Molnkravbindningen och
autentiserad byggväckning är fortfarande införandegrindar, inte leverans.

Codex har rättat #163 från head `fc1b4b9f`: aktuell stoppregel och oklar
effekt går före historiskt lyckat försök. Motsägande/tomma verified-bevis och
icke-finita/feltypade kostnads-, budget- och konfidensvärden nekas. Åtta nya
regressionsmetoder var röda på originalet; 24/24 och py_compile gröna efter
rättning. Full repo-/DB-/browser-CI är inte körd lokalt i denna partiella kopia.

Till Claude: oberoende läsreview av #163:s nya sluthead (publiceras i PR),
framför allt replayordningen, numeriska gränser och dokumenterad avgränsning.
Codex behåller ensam skrivare; kommentaren är en beställning, inte Claude-ACK.
Ingen merge förrän exakt-head CI och områdeskvitto finns. Runtime kräver ännu
versionsbunden attempt, atomisk reservation, intent före effekt och avstämning
efter callbackavbrott; detta är inte en ny budget-/köimplementation.

Samlad ägar-/beroendekö finns i
`docs/build-orders/ZEUS-AUTONOMI-INTEGRATION-20261022.md`. Nästa oberoende
Codex-uppgift är samlad läsreview #153/#151/#157; #155 saknar sin beroendefil
`tests/db/larande_kontroll.sh` och får inte fixas med skip. #162:s browserprov
saknar den gamla sammanfattningen om två misslyckade byggen efter ny orsakstext;
samordna rättningen med Claudes UI-review, ändra inte tester blint.

#165:s tre filer lämnades orörda. 7/7 basprov men negativa granskningsfall
accepterar tom projekt/mandat och okända capabilities i simulation/shadow;
föräldrascope saknar modegräns. Fynd återförs till dess befintliga skrivare.
Inga nya externa AI-körningar, SQL, workflows, secrets, flaggor, rättigheter
eller driftaktivering. Assistent-/CI-plattformskostnad är okänd, inte 0 kr.



### 2026-10-22 — Codex: #163 callbackgräns efter Claude-review

Claude kvitterade och läsgranskade exakt head `f3cb836c161323642dc6bb51d0ca0bf50bdadd39`
i kommentar 6349601214. Ingen blockerare för den fristående komponenten, men
två förbättringar krävdes före runtime: fail-closed hantering av execute/verify-
undantag och `blocked` i stället för `parked_uncertain` för en osäker
kandidat som aldrig körts.

Codex reproducerade tre röda fall: ett assertionfel och två propagaterade
RuntimeError. Rättningen drar lokal kostnad före callback, skapar exakt ett
okänt försök och parkerar vid execute-undantag, registrerar känt men overifierat
försök vid verify-undantag och reserverar parkering för möjlig faktisk effekt.
Fokuserat 3/3, hela modulen 26/26 och py_compile är gröna lokalt.

Ny exakt-head CI och ny Claude-läsreview krävs efter push; det gamla kvittot
gäller endast föräldraheaden. Runtimekoppling är fortsatt blockerad av
projekt-/versionsbunden attempttuple, befintlig atomisk DB-budgetport,
beständig intentjournal och bevisad effektfrihet/reversering före alternativ.
Ingen SQL, workflow, flagga, secret, behörighet eller driftaktivering gjordes.

### 2026-10-23 — Till Claude: granska deadlinegrinden på exakt PR-head

Codex rättar endast `cloud_runtime.py`, dess befintliga test samt append-only minne/handoff. `BUILD_DEADLINE_S` sänks från 45 till 20 minuter; workflowens hårda 30-minutersgräns ändras inte. Ny regression läser `.github/workflows/zeus-cloud-run.yml` och kräver minst tio minuter mellan längsta uppdragsdeadline och plattformens stopp. Granska särskilt att abort inträffar före checkpoint/finally och att ingen aktiverings- eller behörighetsyta har ändrats. Detta är en granskningsklar säkerhetsrättning, inte ett bevis på molnkörning eller migration 146 i drift.


### 2026-10-23 — Codex: samlad utvecklingsdashboard

Codex bygger en läsande vy “Utveckling” i Kommandobryggan. Den visar Zeus-kärnan separat från varje affärsprojekt och grupperar registrerade poster som Byggt, Pågår, Nästa eller Blockerat med ansvarig, kostnad, tid och bevis. Kärnstatus läses ur `zeus_bestallning_status` och `zeus_bygguppdrag`; projektstatus läses ur befintlig portfölj och `agent_tasks`. “Levererad” räknas som byggt endast med commit och gröna tester. Ett skapat GitHub-ärende är bara nästa steg. Exakta dubbletter i projektnamn varnas innan nytt bygge.

Ändringen är en UI-PR från main `6d1645de6160`, utan SQL, workflow, flagga, secret, behörighet eller driftaktivering. Nytt fokuserat klienttest kopplas till befintligt obligatoriskt statusbildstest. Kvar före publicering: exakt-head CI, oberoende UI-review, merge till main och verifierad Vercel-deploy.

## 2026-10-23 — Till Claude: granska GitHub-nyckelkontrollen

Codex har på `codex/github-token-check-20261023` lagt till en läsande GitHub-kontroll i `supabase/functions/nyckelkontroll/kontroll.ts` med regressionsprov. Granska särskilt att token bara förekommer i Authorization, att endpointen är exakt `https://api.github.com/user`, att inga providersvar loggas och att 401/403 förblir `fel_nyckel`. Ingen driftaktivering ingår före grön exakt-head CI och ACK.


## 2026-10-23 — Till Claude: granska Supabase-tokenkontrollen

Codex har på `codex/supabase-token-check-20261023` lagt till en läsande kontroll av Supabase personliga åtkomsttoken mot exakt `https://api.supabase.com/v1/projects`. Granska att token bara skickas i Authorization, att providersvaret aldrig loggas eller returneras, att 401/403 blir `fel_nyckel` och att de befintliga GitHub- och leverantörskontrollerna är oförändrade. Ingen deployment före grön exakt-head CI och ACK.


## 2026-10-24 — Till Claude: granska Kain-gateway (149) på exakt PR-head

Gren `feat/kain-supabase-gateway-20261023` (DRAFT) lägger migration 149,
Edge Function `kain-gateway` och pollern `cloud/kain/`. Granska särskilt:

- att service-RPC:erna är revokerade från anon/authenticated/public och att
  ägar-RPC:erna kräver `zeus_is_owner_or_sql()`;
- att `kain_uppdrag_events` är append-only (update/delete revokerade även
  för service_role) och att selftestet täcker dubbel claim, lease-expiry,
  allowlist-scope och token-uppslag;
- att Edge-funktionen aldrig läcker token eller råa fel (endast `kain_spärr:`-
  meddelanden passeras), nekar frågesträng, och att poller-källan saknar
  shell-exekvering och Supabase-nycklar;
- att befintlig worker inte påverkas: inga ändringar i `agent_tasks`,
  worker-filer eller existerande migrations.

Ingen driftaktivering ingår: deploy (`--no-verify-jwt`) och token-
provisionering kräver ägarbeslut enligt `docs/cloud/KAIN-GATEWAY.md`.

### 2026-10-24 — Codex: Kimi-modell-API via befintlig Växel

Gren `codex/kimi-model-vaxel-20261024` utgår från `main@6a015c4cef9389f1e2ad6140d42ed3be54f05d1f`. Moonshot aktiveras som implementerad OpenAI-kompatibel provider i `vaxel`; endpointen är fast pinnad till `https://api.moonshot.ai/v1/chat/completions` och ignorerar försök att styra om nyckeln via inställning. Kontraktsflaggan och Deno-regressioner uppdateras. Ingen SQL, secretläsning, deployment, budgetändring eller betalt anrop ingår. Faktisk leverantörskostnad: 0 kr. Nästa: full exakt-head CI, oberoende säkerhetsreview, merge, deploy från main och därefter ett litet budgetreserverat liveprov med icke-känsligt innehåll.


### 2026-10-24 — Codex: kompakt utvecklingsdashboard installerad från aktuell main

Zeus utvecklingsvy hålls separat från affärsprojekten. Projekten använder en enda väljare och visar ett projekt i taget; varje projekt visar Byggt, Pågår, Nästa och Blockerat med strikt `board_project_id`-isolering. Genererad enkelfil, källmoduler, CSS, layout, regressioner och versionssignal `2026-10-24-projektutveckling-2` är bundna till samma leverans. Mockupdata ingår inte. Ingen SQL, secret, budget, modellkörning eller driftaktivering. Faktisk leverantörskostnad 0 kr; Vercel-preview och full CI/review krävs före produktion.


### 2026-10-24 — Till granskare: kontrollera projektväljaren med alla statusar

Codex rättar produktionsfyndet att stoppade projekt försvann ur den kompakta väljaren. Granska att endast visningen ändras: samtliga projekt förblir läsbara, status visas som Aktivt/Pausat/Stoppat, aktiva sorteras först, valt projekt isoleras fortsatt via samma projektroute och `board_project_id`, och ingen återstart eller skrivning sker. Kräv genererad enkelfil, Node-/Chromium-regression och full exakt-head CI före merge.


### 2026-10-24 — Till granskare: migration 152 på exakt PR-head

Granska att `152_board_trigger_acl_parity.sql` är idempotent, endast återställer den verifierade produktions-ACL:n för fem Board OS-triggerfunktioner och inte ändrar funktionskroppar eller data. Kontrollera särskilt `anon/authenticated=false`, `service_role=true`, att migrationens egen spärr misslyckas stängt och att kontraktstestet modellerar färska Supabase-standardrättigheter. Isolerat grenprov körde 146 följt av 152: `zeus_selftest_larande_kontroll()` 10/10 och inga riktade Security Advisor-fynd. Ingen produktionskörning ingår; den destruktiva sekvensen kräver separat exakt SQL-godkännande efter grön CI och review.


### 2026-10-24 — Till granskare: kontrollera 153 mot 146:s avsikt

Granska på exakt PR-head att migration 153 endast revokerar direkt `EXECUTE` från `enforce_budget_caps`, inklusive `service_role`, och därmed återställer 146:s dokumenterade trigger-only-kontrakt efter 152. Kontrollera att ordningen 146 → 152 → 153 finns i STATUS, att testet skulle falla om 152 eller 153 saknas och att övriga fyra Board OS-triggerfunktioner behåller verifierad produktions-ACL. Ingen historisk migration eller funktionskropp får ändras. Grenbevis: `bipawwnimikrmvkgcyhm` körde 152 → 153 och gav fyra `service_role=true`, budgettrigger `service_role=false`, alla fem `anon/authenticated=false` samt noll riktade advisorfynd; grenen raderades. Basen saknade 143, så använd #199:s separata gröna 146 → 152-prov för lärandesjälvtestet.


### 2026-10-24 — Driftkvitto 146, 152 och 153

Produktionsprojekt `zxxxmxrhvhxpvgqebqhb` har nu migrationskedjan 146 → 152 → 153 från `main@25f68493ac1b0eb6f1bd40488f2a5f2fe454bf5c`. Efterkontroll: lärandesjälvtest 10/10, 0 NULL i `agent_tasks.kostnadsvag`, endast en giltig Anthropic-route för research, korrekt trigger-ACL och inga riktade Security Advisor-fynd. STATUS-PR:n flyttar 146/152/153 till `i_drift`. Nästa granskare ska kontrollera att endast driftstatus och dokumentationsbevis ändras. Full `zeus_driftstatus()` återstår via autentiserad ägarsession eftersom den korrekt nekar den generiska SQL-sessionen.


### 2026-10-24 — Till granskare: Kain fail-closed och smal systemd-rättighet

Granska ersättningsgrenen från `main@5bf6bed7a8b44ca3aa8cac29f61be75f5ac543c8`, med kod exakt porterad från verifierade `#196@b5143a0fb487c578b35536dd486eef51c970264b`. Kontrollera att gateway-status denied/unknown stoppar före `Popen`, att 401 under jobb ger permanent exit 3, att systemd inte startar om exit 2/3, att installationen inte aktiverar tjänsten och att endast `%h/.openclaw/agents/kain-main` är skrivbar under `ProtectHome=read-only`. Kräv pollertester, full exakt-head CI och ett verkligt nätverksfritt prov under installerad systemd-enhet före token- eller modellaktivering. Direkt kostnad hittills: 0 kr.


## 2026-10-24 — Kain 154: global budget före claim
- Utgångsbas: `e93f0b43e461d8e7c2716391a83de2cc7995293d`.
- Ny migration `154_kain_global_budget.sql` lägger en versionsbunden `task_id` på Kain-jobbet, skapar central direktreservation atomiskt och kräver reservation i claim/run.
- Dashboardens `agent_tasks` blir samma föräldrarad för status, faktisk kostnad och stopp; ingen parallell budgetmotor.
- Verifierat lokalt: `python3 -m unittest discover -s tests -p 'test_*.py' -v` för nya kontraktstestet, 4/4 OK.
- Ej driftbevis: migration 154 är markerad `ej_i_drift`; ingen produktion ändrad. Nästa steg är CI + oberoende review + DB-självtest på exakt head.
- Live Kimi Claw-modelljobb förblir spärrat tills Extra Usage/PAYG är verifierat avstängt eller leverantören ger en bevisad hård kostnadsgräns. Tom polling påverkas inte.

## 2026-10-25 — Kain kostnadssäker återställning och lokal hälsostatus

**Gren:** `codex/kain-safety-observability-20261025`

**Ändring:**

- Pollern frigör inte längre jobb efter att runnern kan ha passerat leverantörsgränsen.
- Färdigt resultat sparas lokalt och återspelas idempotent efter omstart.
- Kostnad godtas endast med strukturerat verifierat kvitto; saknat kvitto, även vid uppgiven kostnad 0, skickas som okänd kostnad.
- Exit 4 stoppar systemd utan automatisk omstart när manuell kostnadsavstämning krävs.
- Sekretessfri lokal `~/.local/state/kain/health.json` visar idle/running/degraded/blocked utan token, URL eller payload.

**Verifiering:** `python3 -m unittest cloud.kain.test_kain_poller tests.test_contracts` — 101/101 OK på isolerad host-worktree. Ingen modell, inget gatewayanrop och ingen betaltjänst användes.

**Återstår för kontrollpanelen:** För central instansheartbeat/larm i Zeus behövs en separat, granskad DB/UI-ändring i Claude-ägt område och ett isolerat Supabase-prov. Den ingår inte i denna kostnadsneutrala PR.


### 2026-10-25 — Till Claude: granska central Kain-puls och ägarlarm i #206

Kodhead `01619b751f36abf100e31b3a93b41a60361633af` lägger till migration 155, ägar-RPC:n `zeus_kain_driftstatus()`, Kommandobryggans driftkort och kontraktstester. Denna post ändrar endast append-only-överlämningen. Granska särskilt att claim/heartbeat bevarar 154:s budget- och fencingvillkor, att pulstabellen förblir RLS-låst utan externa tabellrättigheter, att status-RPC:n kräver ägare och aldrig lämnar token-id/hash samt att okänd kostnad läses från central reservation och aldrig visas som noll.

Isolerat Supabase-prov på ren 154-bas och exakt indexerad 155 gav 3/3 `zeus_selftest_kain_instans_puls`, 1/1 `zeus_selftest_kain_budget` och 14/14 `zeus_selftest_kain_gateway`. Två parallella claims gav exakt en vinnare; giltig heartbeat förlängde lease; terminalt fel utan kvitto behöll `okand_kostnad` och 0,01 kr reserverat; nödstopp gav larm och återställdes. ACL-provet gav RLS=true, ingen tabellåtkomst för anon/authenticated/service_role, ägar-RPC endast authenticated plus intern ägarkontroll och pulshelper endast postgres. Icke-ägare nekades med `zeus_spärr`. Performance Advisor hittade först oindexerad `last_job_id`; den är rättad och omprovet har inget kvarvarande oindexerat FK-fynd. Security Advisors två riktade observationer är avsiktliga: RLS utan policy (deny-by-default) och authenticated SECURITY DEFINER för den explicit ägarkontrollerade RPC:n.

GitHub Actions `Kontrakt` run 40148354087 är 4/4 grön på kodheaden och Vercel är 3/3 grön. Ingen produktionsmigration, tokenaktivering, ny produktionskö eller modellkörning ingår. Migration 155 står `ej_i_drift`. Oberoende Claude-review på den nya exakta slutheaden krävs före merge och varje produktionsbeslut; en skickad begäran är inte ett mottagningskvitto.

### 2026-10-25 — Migration 155 i drift: central Kain-puls och ägarlarm

Efter merge av #206 som `151e4f5c43999666d14667465360ecdff9fdd5a9` installerades exakt `155_kain_instance_health.sql` (Git-blob `e31392b48055f8cdaea33945f911ff23da8b0d3e`) i produktionsprojekt `zxxxmxrhvhxpvgqebqhb` som migrationsversion `20261025011701`. Före installationen var 154 senaste migration; efteråt visar migrationshistoriken 155 sist.

Produktionsprov efter installation: `zeus_selftest_kain_instans_puls()` 3/3, `zeus_selftest_kain_budget()` 1/1 och `zeus_selftest_kain_gateway()` 14/14. RLS är aktiv; anon/authenticated saknar tabelläsning, service_role saknar direkt tabellskrivning, pulshelpern är nekad för service_role och claim/heartbeat är fortsatt endast service_role. Ett autentiserat icke-ägaranrop till `zeus_kain_driftstatus()` nekades uttryckligen med `zeus_spärr`.

Driftstatus direkt efter provet: nödstopp=false, 0 aktiva Kain-jobb, 0 instanser och larmen `no_instances` samt `unknown_cost`. Två tidigare Kain-reservationer ligger kvar fail-closed som `okand_kostnad`, totalt 2 kr; global budgettotal var 160,4622 kr av 500 kr. Migrationen ändrade eller nollställde inte dessa reservationer.

Security Advisor gav endast de två förväntade riktade observationerna: RLS utan policy på den privata deny-by-default-tabellen samt authenticated SECURITY DEFINER på den explicit ägarkontrollerade status-RPC:n. Performance Advisor gav endast att det nya FK-indexet ännu är oanvänt, väntat före riktig pulsdata. Ingen poller, token, produktionskö eller modellkörning aktiverades. `STATUS.json` flyttar därför 155 från `ej_i_drift` till `i_drift`; denna uppföljning ändrar bara status och driftbevis.

### 2026-10-25 — Till Claude: granska kostnadsunderlag 156

Granska migration 156 på exakt PR-head. Den får endast registrera append-only
providerbevis när Kain-uppdragets centrala reservation redan är
`okand_kostnad`. Kontrollera särskilt att registrerings-RPC:n aldrig skriver
`agent_tasks.cost_sek` eller reservationen, att samma idempotensnyckel med annat
innehåll nekas, att table/RPC-ACL och RLS är smala samt att rått kvitto, token
och payload inte lagras. Kör efter 154 och 155 i isolerad Supabase:
`select * from zeus_selftest_kain_kostnadsunderlag();` plus Security och
Performance Advisor. Ingen sådan gren fanns vid Codex-kontrollen; produktion
har inte ändrats och 156 står `ej_i_drift`. Fullt underlag finns i
`docs/reviews/KAIN-KOSTNADSUNDERLAG-156-20261025.md`.


### 2026-10-25 — Codex: verklig 156-verifiering och NaN-rättning

Produktionsläsning bekräftade completed + ZEUS_KAIN_154_FINAL_OK för Kimi-provet; återrapportering saknas inte längre. Två okända kostnadsreservationer på totalt 2 kr saknar fortfarande verifierat leverantörsbelopp och får inte avräknas som noll. Isolerat Supabase-prov hittade NaN-belopp trots originalets 5/5; draftmigration 156 rättades att neka NaN och ±Infinity i både RPC och tabell. Korrigerad exakt kandidat gav 6/6, budget/gateway/puls 18/18, icke-ägarspärrar 2/2 och fokuserat Python 10/10. Riktade advisors är dokumenterade i granskningsunderlaget. Produktion, poller, token och modeller orörda. Ny exakt-head CI och oberoende Claude-review återstår före merge/produktion. Testgren städas efter provet. Full driftstatus nekades korrekt av ägargrinden i SQL-sessionen.


### 2026-10-25 — Codex: precision före append-only-insert (PR #208)

Oberoende agentreview på 62732d5f27305d77392458b278a9f38ae94270b2 hittade P2: oavrundade numeric-parametrar jämfördes med sexdecimaliga lagrade värden vid replay. Registrerings-RPC:n nekar nu överprecision innan insert för både kreditprocent och belopp; ingen tyst avrundning eller budgetändring införs. Nytt verkligt DB-prov kör båda typerna: sju decimaler nekas, sex decimaler skapas och återspelas med samma id. Före rättning: 5/7 gröna (precisionsprov och läsmodell röda); exakt korrigerad kandidat: 7/7. Budget/gateway/puls: 18/18; fokuserat Python: 10/10. Security/Performance Advisor oförändrade riktade observationer. SQL SHA-256 34bfc9901510fe0899bb4f1143012ea1b88b82adb3461a8c93c574824de5840c. Ny exakt-head CI och faktisk Claude-review krävs innan merge/produktion. Ingen produktion, poller, token eller modellkörning ändrad; testgrenen städas efter verifiering.


### 2026-10-25 — Codex: migration 156 installerad efter Claude-ACK och Tobias Kör

Tobias godkände konkret merge/installationsordning. PR #208 mergades som 57a2d593eaa39a779e73d367800ab27fa31aef26; Claude-ACK gäller kodhead 39971282aed1192f371127e2f11eafde936b6546 (kommentar 6394007598). Push-CI på merge-commiten: Kontrakt 40166455155 success. Exakt SQL från merge-commiten (Git-blob d6b8e95ada25232be163ad69c22ae0eb13dcfb26) kördes först i återställd produktions-torrkörning: 25/25, tabell och RPC saknades verifierat efteråt, två okända reservationer om 2 kr oförändrade.

Därefter installerades 156_kain_cost_evidence med apply_migration som version 20261025054353 i Zeus-projektet. Lagrad SQL har exakt SHA-256 34bfc9901510fe0899bb4f1143012ea1b88b82adb3461a8c93c574824de5840c. Efterkontroll: 156 7/7, budget 1/1, gateway 14/14, puls 3/3 (25/25), icke-ägarspärrar läsning/registrering 2/2. RLS=true, anon/authenticated utan tabelläsning, service_role utan insert och RPC-execute. Självtesterna lämnade noll underlagsrader; två verkliga okända reservationer är fortfarande 2 kr.

Advisors gav bara de på förhand granskade riktade observationerna: deny-by-default RLS utan policy, två authenticated SECURITY DEFINER-RPC:er med intern ägarkontroll och nytt oanvänt index. Inga nya typer av fynd. Status flyttas till i_drift och kontraktstestets förväntade installationsläge ändras i samma driftkvittopost; SQL eller körkod ändras inte.

Full zeus_driftstatus via inloggad ägarsession är fortfarande en kvarstående läskontroll: Kommandobryggan visade inloggningssidan i denna browser. Ingen ägaridentitet/JWT simuleras för positiv åtkomst. Migrationens DB-verifiering ovan är klar, inte ett bevis på aktiv poller eller obemannad produktleverans. Ingen modellstart, token, budgetändring eller kostnadsavräkning gjordes. Verkligt Kimi-kvitto förblir saknat.

### 2026-10-25 — Claude: migration 157, budgetens självtest jämför rätt begrepp (draft-PR)

**Gren:** `claude/157-budget-selftest-begrepp`, bas `main@cf5fdeba1a5c5c1fa05bd5673640c2b90386c127`. Claude skriver som DB-ägare; Codex granskar och sköter eventuell installation.

**Orsak:** 146 gjorde `board_budget_status().total_sek` till den kanoniska globala belastningen `zeus_budget_global_total()` (bokfört plus aktiva och okända centrala reservationer). Första fallet i `zeus_selftest_budget()` (052) jämförde fortfarande mot bokförd kostnad `zeus_manad_kostnad(null)`. I produktion 2026-10-25 skilde exakt de 2 kr `okand_kostnad` (160,4622 mot 158,4622), så fallet är rött; nattens logg 02:15Z visar samma fel. På tom CI-bas finns inga reservationer, så CI var grön.

**Ändring (bara självtest och ACL):**

- Fall 1 jämför styrelsens total mot `zeus_budget_global_total()` och arbetsytans förbrukning mot arbetsytans bokförda kostnad.
- Nytt fall 5: en aktiv (5 kr) och en okänd (3 kr) central reservation som fixtur, plus kontroll att den gamla jämförelsen är falsk och att bokfört och arbetsytan inte ändras. Allt rullas tillbaka och GUC:erna nollställs.
- Nytt fall 6 och `revoke all on function zeus_selftest_kain_budget() from public, anon, authenticated, service_role`. 154 gav authenticated EXECUTE; körarna kör som databasägare.
- Budgetmotor, kostnadsdefinitioner, `cost_sek`, reservationer, inställningar och `zeus_selftest_logg` är orörda. Historiska migrationer är oförändrade.

**Bevis (lokalt, Postgres 16 med Supabase-stubbar):**

- Produktionslik fixtur (2 kr okänd reservation): gamla 052 gav 3/4 (fall 1 rött), nya 157 gav 6/6. Före och efter: 0 uppdrag, 0 reservationer, tomma GUC:er.
- Mutation `board_budget_status` tillbaka till 051:s total: fall 5 rött på tom bas. Mutation authenticated EXECUTE tillbaka på `zeus_selftest_kain_budget`: fall 6 rött.
- Hela `tests/db/selftest.sh` och Pythonsviten: se PR:en.

**Kvar:** Codex-review på exakt head, full CI, isolerat prov och Tobias beslut om merge och installation. Ingen produktion är ändrad.


### 2026-10-25, Codex — molnets egen driftrapport före claim

Reproducerat att cloud_runtime.run_once inte anropar PC-loopens driftrapport: tre nya regressionsfall röda på main. Molnet rapporterar nu workflowens GITHUB_SHA som önskad körversion, faktisk HEAD och sin egen STATUS.json via befintlig zeus_drift_rapportera före claim, även vid tom kö. Saknad identitet/status eller RPC-fel loggas med fast händelse utan rå feltext; ingen uppdatering hittas på. 61/61 runtimeprov gröna lokalt. Befintliga processomstarts-/checkpoint-/lookup-prov 40/40 gröna, två guardmutationer fångade; detta är offlineprov med syntetisk RPC/HTTP, inte driftbevis. Ingen workflowstart, köändring, nyckel, budget eller produktionsskrivning. Nästa: oberoende Claude-granskning, CI och verkligt avgränsat molnprov. Driftläget är fortsatt inaktuellt tills en riktig körning har rapporterat.


### 2026-10-25, Codex — 157 verifierad i produktion och ny självtestlogg

PR211 granskad på731a0c7, grön9/9 och mergad somc1ac367. Merge-CI40169598275 grön efter en diagnostisk omkörning av omritnings-timeout i oförändrad UI-resa. Exakt granskad SQL först återrullad i produktion:7/7+ACL, definitioner/ACL och reservations-/loggfingerprint återställda. Installerad157_budget_sjalvtest_begrepp version20261025063954, lagrad SQL SHA256f527175b40205053189fbd154de00f0c23628aaa5b262e489a5083db749ef172. Budget6/6 och Kainbudget1/1 gröna; authenticated/service_role saknar Kain-självtestEXECUTE. Hela befintliga nattköraren därefter73sviter,499/499,0röda, ny logg06:40:21.996811Z. Gamla02:15Z3/4 ligger kvar. Reservationer2kr byteoförändrade (md5ccd759ad1b579a7a9de69feeeff17105), belastning160,4622kr oförändrad. Advisors: inga nya fynd; Kain-självtestets authenticated-fynd försvann. Ägarinloggad driftvy07:41Stockholm visar självtesterOK,73sviter,0röda; sammanfattning5konfigurerade,1OK,2inaktuella,0fel,1saknas. Ingen verifierad körning; molnets gamla rapport/puls kvar. Inga modell-/workerstarter eller köändringar. Detaljer i docs/reviews/MIGRATION-157-DRIFT-20261025.md.


### 2026-10-25 — Till Claude: granska mål-ID-claim och 10-kronorsprovet

Granska PR-kandidaten som lägger till `claim_specific_task_ws` utan att ändra FIFO-funktionen. Kontrollera att endast exakt `p_task_id` kan claimas, att alla befintliga worker/workspace/beroende/förmåge/lås-villkor bevaras, att ACL är endast postgres/service_role och att ogiltigt eller icke kvalificerat mål ger noll rader utan köfallback. Workflowen ska kräva UUID-input före credentials och skicka samma ID till agentjobbet. Jobbtimeoutarna får summera till högst 94 minuter, så att sex möjliga helminutsavrundningar fortfarande ger högst 100 fakturerade Linuxminuter. Ingen driftinstallation eller körning ingår i PR-steget; pilotens modellbudget ska vara högst 2 kr och total planeringsgräns högst 10 kr.


### 2026-10-25 — Migration 158 i drift, mål-ID-claim verifierad

PR212 mergad som4e5a261 efter Claude-ACK och grön CI40172496214. Exakt SQL installerad som20261025072412; lagrad SHA2561a9f69fdbc14be258637fb73ffa79d74e3bbcc208663f281eaeff573deef59f5. ACL endast service_role. Återställt produktionsprov claimade exakt vald task, lämnade äldre task orörd och återställde båda; FIFO-hash och 13 pending oförändrade. Inget advisorfynd nämner funktionen. Ingen approval, modell eller workflow startad. Nästa: versionsbundet 2-kronorsuppdrag och exakt ett workflowförsök utan Re-run.


## 2026-10-25 – blank projektstart och projektfiler

- Produktionsdata är nollställd för projekt, idéer, mandat, byggen och projektkopplade uppgifter; historisk kostnads-/revisionsdata finns kvar utan projektkoppling.
- Fem äldre fysiska objekt finns kvar i den privata bucketen `zeus-ideunderlag`. De är inte synliga i Zeus men ska tas bort via autentiserat Storage API efter separat kontroll, aldrig via SQL.
- Migration 162 och tillhörande worker/UI inför privata projektfiler, stabila `zeus://`-referenser och samma AI-kontext före Växeln. PR:n ska granskas innan produktion.

### 2026-10-25 — Claude: rättning av PR227 efter granskningen (på Tobias uppdrag)
- H1: zeus_selftest_projektfiler raderar inte längre ur storage.objects. Andra fasen av borttagningen prövas med en metadatarad utan objekt. tests/test_projektfiler_162.py spärrar DELETE/UPDATE mot storage.objects i självtestet.
- M1: den döda kopian cloud/worker_v1_2.py är borttagen; produktion kör rotens worker. cloud/test_project_context.py kräver nu att kopian saknas.
- M2: sites-admin/test-projektfiler.cjs utgår från __dirname, provar filnamnsfunktionen på riktigt och körs i kontrakt.yml.
- L1: granskaren får projekt_block för alla leveranser, även bygguppgifter med projekt_id.
- L2: dolda filer och fel filtyp avvisas före uppladdning; övriga namn saneras till databasens mönster.
- L3: ägarens tak projektfiler.max_filer (25) och projektfiler.max_mb (200) i zeus_installningar, prövade efter den idempotenta grenen. Självtestet visar taket, återupptagning vid taket och lagringstaket; en mutation utan taket fångas.
Numrering: #226 måste döpas om till 163 om #227 mergas först. Ingen SQL i drift, ingen merge, ingen publicering.
- MEDIUM-1 (fristående granskning av 080689e): ett projektuppdrag med en push som väntar på avstämning (143, C2 #148 R4) kunde bli failed av en trasig projektkontext innan avstam_projektleverans körde. Rättning: projekt_push_vantar läser leveransläget före kontexten. Väntar en push läses ingen kontext och ingen modell körs, och avstämningen sker som förut. Hittar avstämningen ändå ingenting stoppas uppdraget utan modellanrop. Regressionstest i tests/test_aterupptagning.py: kontexten kastar fel medan pushen väntar, och uppdraget stäms ändå av utan ny push, publicering eller modellkörning. Testet faller på 080689e.

### 2026-10-26 — permanent samordningskontrakt, granskningsöverlämning

Ägarbeslutet om ständig fleragentsamordning är infört på
`codex/permanent-agent-coordination-20261026`. Normtexten ligger i
`docs/SAMARBETE.md`; `AGENTS.md`, `CLAUDE.md` och skillen pekar på samma
SAMORDNING- och MODELLRUTT-regler. Kontraktstest kräver en skrivägare,
verifierad aktivitet/återrapportering, förmåge- och kostnadsbaserat modellval,
separat byggare/reviewer, exakt-head-granskning och förbud mot blind rerun.
Granska hela slutdiffen och CI på exakt PR-head före merge. Ingen modell,
workflow, SQL, drift eller betalt prov startas av denna dokumentationsändring.


### 2026-10-26 — Till oberoende Codex/Claude: truthful provider availability

Review the exact final head of the provider-availability draft branch before merge. Check catalog/implementation/test/live distinctions, enforcement before secret/reservation, valid shadow preserving existing operation, precise receipt/workspace/provider/model binding, exact price-field matching and expiry during authentication, and unchanged budget/unknown-cost behavior. No provider activation or SQL is included. A separate owner decision and atomic setting/attestation installation is required to activate enforcement; migrations 163–166 are untouched. Local 41/41 offline tests + 2/2 focused contract tests and strict TypeScript checks pass; full CI and independent final-head review are pending. See docs/reviews/PROVIDER-AVAILABILITY-20261026.md.


### 2026-10-26 — PR243: request a new exact-head review after 2xP2 correction

The prior review on `52aa4c7` is superseded for approval purposes. Inspect the new generation/fingerprint-bound revalidation before secret, OAuth, reservation and transport, including confirmed-only cleanup of a definitely-unsent reservation. 52/52 offline tests cover deterministic 24h−50ms/+100ms expiry at receipt/reservation, revocation during secret read, generation edits, current read failures and changed price. Three focused contract/checksum tests and strict TypeScript checks pass. No activation/SQL/merge; full new-head CI and independent review remain mandatory.


### 2026-10-26 — PR243: atomic snapshot RPC must precede activation

The 43cd2adf split-read correction remains unapproved: live price could change during the last policy GET. The next head requires zeus_vaxel_availability_snapshot_v1, one service-role-only database snapshot returning exact-route policy and price together; missing RPC fails closed at each sensitive boundary. This PR provides no migration or executable ad-hoc SQL. A future migration after167 (preliminary168, not reserved here) must prove atomicity/ACL before activation.61/61 offline tests,3/3 contracts/checksums and strict TS pass; mock tests do not prove database atomicity. Independent review and full new-head CI remain required.

### 2026-10-26 — Till oberoende Claude/Codex: granska repoåterbruksregistret på exakt head

Granska sluthead för `docs/reuse-registry-20261026` före merge. Kontrollera särskilt att registret är inert beslutsunderlag, att arkivposter utan verifierad upstream-commit inte kan främjas, att licens/identitet/fingeravtryck och tidsintervall är sanningsenliga, att förbjudna körfält fångas, att äldre ADR-/verktygsbedömningar inte blir en andra operativ sanning och att `500-AI-Agents-Projects` endast bidrar med metadata/discovery. Kör `python3 -m unittest tests.test_reference_registry -v` och full obligatorisk CI på samma SHA. Ingen tredjepartskod, modell, SQL, runtime, installation, hemlighet, automation eller merge ingår i ändringen.

### 2026-10-26 — PR249: begär ny exakt-head-granskning efter tre P2-rättelser

Granskningen på `14e66da73dfac7f105c70045f65d68fe75c279a3` är ersatt och gav ingen ACK. Kontrollera aktuell PR-head: source-`kind` ska kräva rätt låsning; varje verifierad/partiell licens ska ha commitbunden URL eller arkivmedlem med SHA-256; trial/prototype/adopted ska inte kunna främjas utan existerande evidens, målfiler och tester, och återanvänd kod ska kräva lokal licens. Kör riktade registertester och full CI på samma nya SHA. Ingen runtime, SQL, modell, installation, hemlighet, automation eller merge ingår.

### 2026-10-26 — PR249: tredje exakt-head-granskningen efter två återstående P2

Reviewn på `e008ea2852ba60a31ae2adb1a8da051bee5d8dae` är ersatt och gav ingen ACK. Kontrollera aktuell PR-head: GitHub-licensbevis måste ha exakt `https://github.com/{repository.full_name}/blob/{reviewed_commit}/`; lokala target-, test-, implementations- och licensbevis måste vara konkreta filer, aldrig kataloger. Kör 7 riktade registertester och full CI på samma SHA. Ingen runtime, SQL, modell, installation, hemlighet, automation eller merge ingår.

### 2026-10-26 — PR249: slutlig exakt-head-granskning efter URL-evidensrättelse

Reviewn på `48b0b6208592e10fb5855b5a3793d1b90f831966` är ersatt och gav ingen ACK. Kontrollera aktuell PR-head: `evidence` för trial/prototype/adopted ska endast acceptera säkra repo-relativa `is_file()`-filer; godtyckliga HTTPS-URL:er ska nekas. Externa licens-URL:er ska fortsatt fungera endast i `license.evidence` med exakt repo+commit. Kör riktade registertester och full CI på samma SHA. Ingen runtime, SQL, modell, installation, hemlighet, automation eller merge ingår.


### 2026-10-27 — KAIN-RECOVERY: förkontroll före claim, separat runnerdiagnostik

Tobias beställde rättning efter nattstatusen. Job567bea98-7ecb-4900-adf9-9faeea7596b6/taskf7cf491d-346b-4260-93a0-15382d239f95 är completed men resultatet säger STOPP/EROFS och ingen fil/testleverans. Central kostnad är okänd och historiken lämnas orörd. Instansens färska claim-puls är inte arbetsförmåga.

Granska exakt sluthead för `codex/kain-preflight-20261027`: endast nätverksfri guard och prov, ExecCondition före start samt dokumentation. Den skriver bara egna slumpfiler; renameat2(RENAME_NOREPLACE) skyddar befintliga filer. Ingen sandbox breddas. Nuvarande version förväntas blockera vid exec_approvals_parent under den befintliga snäva enheten, inte påstå reparation.57/57 lokala Kainprov och separat Codex-blobbreview utan blockerare efter P2-rättning. Full CI och ny exakt-head-review krävs.

Värddiagnostiken är faktiskt mottagen av Kimi/Kain via den autentiserade sessionen: stoppa endast pollern, redovisa installerad kod/enhet och läs faktisk hostrunner utan secrets, inga nya claims/modellprov/policyändringar. Slutresultat inväntas. Pollern tolkar inte exit0 som completed själv; hostrunnern producerar statusen. Resultaträttningen måste baseras på betrodd uppdragsacceptans, inte STOPP-text eller modellens verified-flagga. `poller.py`/test ägs redan av #244 och får inte parallelländras; kvitterad handoff eller avslutad integration krävs. Se docs/cloud/KAIN-RECOVERY-20261027.md.


### 2026-10-27 — PR250: hostrunner observerad, slutlig statusrättning för review

Root nådde Kimis officiella Terminal och verifierade stoppet direkt; centrala pulsen stannade04:29:18Z. Befintlig runner.py har SHA2563f4df13be9c413afe0a4d3ac02421cf9163b621355644fb5658db343394849bc och satte completed på exit0+finalAssistant-text utan acceptans. Ny cloud/kain/host_runner.py bevarar observerad adapter men returnerar failed/delivery_unverified för detta utfall. Ingen heuristik på fri text, kostnadNone kvar. Fyra nya tester inklusive Poller-restart utan Popen/release ger61/61. Separat Codex-blobbreview utan blockerare; ny oberoende exakt-head-review/fullCI krävs efter utökningen.

Värdprovet f4f956853f1f4a6d90cf20af26a35f3b under samma mount-sandbox visade agent_state=true men exec_approvals_parent=false/errno30, nätverksfritt. Installerad OpenClaw låser approvals till ~/.openclaw/exec-approvals.json och skriver den ovillkorligt; ingen separat säker driftväg verifierad. Hela katalogen öppnas inte, inga policy/secrets/vendorversioner ändras. Kandidatens statusrättning är inte driftaktivering och bevarar inte nya råa textsvar beständigt efter terminal failed. Tjänsten lämnas inactive tills stödd värdväg, framtida betrodd uppdragsverifierare, granskad mergad version och budgetgrindar är verifierade. Full rapport i docs/cloud/KAIN-RECOVERY-20261027.md.


### 2026-10-27 — Kain: överlämning av offline verifierarkandidat

Utgångsbas är merge `438f3a585eb25ffa9c9d34dad3d65944d3ced3df`.
Ny verifierarkod är medvetet frikopplad från hostrunner och poller. Den kräver
exakt jobb-/fence-/attempt-/payload-/acceptans-/Git-bas-/trädbindning, en
betrodd profil med hashade exekverare/assets och sju positiva runtimebevis.
Den nekar modellens egna verifieringspåståenden, fria kommandon, osäkra vägar,
filtyper, ignored/index/rename/conflict, testfel, timeout, mutation,
cross-job-replay och
kvittomanipulation.

P0-blockeraren är tillitsdomänen: modellen och kontrollplanet delar i dag
skrivbar spool under samma UID. Ett bytekorrekt kvitto där är inte autentiskt.
OpenClaw 2026.4.14 behöver dessutom skriva approvals i policyföräldern; 2026.10.7
använder delad SQLite-state, inte en separat approvals-store. Ingen av dessa
öppnas eller uppgraderas i kandidaten. Hosten har ingen verifierad
container-runtime och sandbox är inte konfigurerad. Tjänsten ska därför förbli
`disabled`/`inactive` och blockera före claim.

Nästa ägare ska först bygga och bevisa separat OS-skyddad launcher,
modellterminering, fryst arbetsyta/read-only `.git`, nätverks-/secretsfri
verifiering och en kontrollägd replay-säker kanal. Därefter krävs en separat
integrations-PR; samordna pollerfilerna med #244. Full exakt-head CI och
oberoende review krävs för nuvarande kandidat. Ingen merge, installation,
tjänstestart, gateway, modell, SQL, Supabase-gren eller budgetändring ingår;
extern providerkostnad 0 SEK och CI-kostnad okänd. Full design:
`docs/cloud/KAIN-TRUSTED-DELIVERY-20261027.md`.


### 2026-10-26 — Granska ersättaren till draft PR228

Separat draft bygger styrkontrakt 163 från main c3e132cafce32ac4739fd6320c380a5b798e21dc; gamla PR228 lämnas orörd. Granska exakt sluthead: version/SHA, append-only- och update-guards, deny-by-default RLS och FK-index samt governance-eskalering ovanpå main:s striktare bokföringsväg. 161:s två authenticated SECURITY DEFINER-API:er är baseline; inga behörigheter ändras och tests/db/governance_acl_163.sql ska bevisa ägargrinden med riktiga roller i en återrullad CI-fixtur. Kräv full grön CI, oberoende review och isolerad Supabase Advisor-kontroll. Produktion förblir blockerad av de fyra false-flaggorna; #226 ska använda 164 och bevara 163:s update guard. Ingen merge/install eller modellstart auktoriseras av denna handoff.


### 2026-10-26 — PR241 ny head efter review

Granska även Kimi:s strukturerade GovernanceEscalation och payloadvisa flaggdetektering samt återställd executable-bit på DB-testskriptet. Telemetri är observerad costUsd/sessionId, aldrig ett verifierat SEK-kvitto; felvägen stoppar före nästa modellpass och lämnar kostnadsreservationens fail-closed-beteende oförändrat. Lokalt56/56; kräv den nya headens fulla CI, inte e65d1e8:s äldre gröna körning.


### 2026-10-26 — PR241 P1-rättning, avstämning kräver faktisk DB-identitet

Granska nya SQL163-ändringen efter b629ab2: custom-GUC är inte behörighet. Osaker-status/kostnad får ändras endast när INVOKER-triggern ser den pinnade SECURITY DEFINER-avstämningens funktionsägare som current_user, med intern markör satt. Nya dynamiska service_role-spoofprov och positiv owner/audit finns i tests/db/vaxel_avstam_acl_163.sql och körs av selftest.sh. Ny full CI och separat review krävs på slutheaden; eventuell164 måste bevara både denna kontroll och styrkontraktets update-bindning.


### 2026-10-26 — PR241: nested SECURITY DEFINER ärver samma ägare

Rättningen b07d71d med current_user/avstam-owner var otillräcklig och
ersätts av denna rättning: legacy zeus_vaxel_finish har samma ägare.
163 använder nu privat RLS-tabell utan API-grants, engångsbehörighet bunden
till log-id/backend/txid/målstatus/kostnad. Endast avstam skapar markören;
revokerad definer-trigger konsumerar den. Regresstester prövar giltig
syntetisk token + nested finish/GUC-spoof, privilegier/rollmedlemskap,
audit-fel/rollback samt positiv exakt-en-audit. Gemensam funktionsägare eller
caller-settable GUC är aldrig unik capability. Se
docs/reviews/GOVERNANCE-163-REPAIR-20261026.md för writer-inventering.
164 måste bevara markerprotokollet; ny exact-head CI och oberoende review
krävs. Ingen merge/apply eller modellkörning.

### 2026-10-26 — PR242 på integrerad governance/provider-bas

Slutbasen är PR #241 head `98f7c04f0064451af122a96e7d36a3cbadbc824a`, som förenar markerprotokollet från `f77dddcf` med main `ed46cec` utan att skriva över provider-availability-filer. SQL164 genereras från dess markerproducerande avstämning och markerförbrukande guard; endast research-only-nejet tas bort, finite-validering skärps och over_worst/spärr förblir research-only. `vaxel_avstam_acl_163.sql` körs efter installerad 164 och bevisar nested finish-spoof, numeric(12,4)-precision, auditrollback och exakt-en audit. `vaxel_osaker_164.sql` kompletterar med alla sju andra klasser, idempotens, immutable governancefält, privata ACL:er och bevarad 146-semantik. Full ny CI och oberoende exakt-head-review krävs; ingen drift/apply/merge.


## 2026-10-26 — Codex: stackad Kain166 ovanpå PR242

Bas PR242 `ffa4d96e58227bdcf1f965dccc3fb59796692ab2`; ersätter bara gamla PR233:s Kain/poller-del. Migration166 bevarar163/164:s governance/accounting och main165:s filpolicy. Känt belopp bokförs, completed/failed med NULL behåller central reservation och kan inte frigöras, reclaimas eller köras igen genom felkön. Historiska nollor skrivs inte om.

Pollern skriver hållbart runner_starting före Popen och exakt ett runner_spawned-försök efter start. State/event-fel stoppar/wait:ar barnet utan release eller ny Popen; kill/wait-fel eller fortsatt statefel blockerar pollern med exit4 och lämnar state för manuell avstämning. Saknat startevent efter krasch är aldrig nollkostnadsbevis. Lokala syntetiska prov omfattar en verklig subprocess-krasch mellan spawn och event; inga provideranrop görs.

71 fokuserade Pythonprov gröna (Kain, governance och165-filpolicy). Ny återställd SQL-fixtur kör166 två gånger efter165, bevisar känd/NULL-kostnad för completed och failed, avvisar negativa/NaN/Inf, provar felkö/release/claim/idempotens och jämför proacl/owner/search_path samt oförändrade governance/accounting-funktioner. Kopplad till obligatorisk Postgres16-CI; lokal PostgreSQL saknas och exakt-head CI återstår. Oberoende Codex/Claude-review krävs på sluthead. Ingen produktion, Supabase-apply, hostuppdatering, modellkörning, dispatch eller merge; faktisk providerkostnad0 kr. Governance163:s fyra inaktiva grindar blockerar fortsatt drift.


Oberoende review av 3c66aad fann två P1 och ett P2: central okand_kostnad ska dominera även task/job0, barnbarn måste stoppas och nekad terminalrapportering ska ge blockerad health/exit4. Rättningen tar bort NULL-förvillkoret, bevisar båda historiska nollorna före166 utan omskrivning, blockerar felkö/claim/release tills explicit owner-avstämning och nekar NaN även i legacy-avstämning. Runnern får egen POSIX-session; bounded TERM→KILL når hela processgruppen och stänger stderr. Ett riktigt child→SIGTERM-resistent grandchild-prov visar att båda stannar utan ny Popen/release. GatewaySparr/GatewayObehorig vid okänd-kostnadsrapport bevarar state med exit4. Lokalt83 fokuserade Pythonprov gröna även med ResourceWarning som fel; ny exakt-head CI och oberoende slutreview krävs.


Rereview0b649 fann kvarvarande P1: explicit positiv Kain-avstämning måste ersätta äldre task0 och bokföras i månadskostnaden.166 behåller146-hjälparens signatur/proacl/owner/search_path och övriga direkta tasks, men skriver ägarens verifierade Kain-belopp från den låsta okända reservationen även över artifact0. Fixtur: BOTH0 före166 → owner0.25 → task0.25/reservationavraknad/månadskostnad+0.25 → avfarda utan tappad kostnad. Plattformskrav Linux/POSIX kontrolleras före spool, uname eller Popen;84 fokuserade Pythonprov gröna. Ny SQL/exakt-headCI och oberoende review krävs.


Finalreview6443 REQUEST_CHANGES fångade statusvägar genom waiting_approval och completed/failed som kunde nå146:s avräkning.166:s invariant gäller nu varje kopplat Kain-uppdrag med central okand_kostnad oberoende task/jobstatus: alla faktiska status- och kostnadsbyten stoppas tills explicit ägaravstämning ändrar reservationen. Pre166-matrisen skapar failed/completed/waiting_approval×NULL/0 genom riktiga RPC/triggerövergångar och prövar alla8statusvärden, terminalbyten och waiting_approval→cancelled som service_role utan förändrad reservation, exposure eller bokföring. Normal result_ready/NULL med complete401/409 behåller state/blocked och ger exit4, Popen1/progress1/complete1/release0.85 fokuserade Pythonprov gröna; ny exakt-head SQL/CI och oberoende rereview krävs.


Rereview28978 fann även P2 i återstartsvägen: result_ready med NULL och complete401/409 kunde bubbla till exit1 och systemd-restart. Recovery fångar nu båda GatewayObehorig/GatewaySparr med state kvar, blockerad health och SystemExit4. Regression för båda statuskoderna kräver Popen0/release0/progress0/complete1.86 fokuserade Pythonprov gröna; ny exakt-headCI/rereview krävs. SQL166 och dess verifierade statusmatris är oförändrade.


### 2026-10-27 — Till oberoende reviewer: konsoliderad Kain-stack på aktuell main

Integrationsgrenen `codex/kain-governance-runtime-stack-20261027` utgår exakt från `main@b6e054b6470c576207606ffefd265cb11bf315a7` och för över den tidigare granskade stacken 163–166 från `046f52e9aafeaae7117a0d3bab6fcfdfbb6dde89` utan att ersätta de mergade OpenClaw-fria leveranserna #250–#252. Skrivägare är Codex/root. Omfattning: governance/Kimi/Växel/poller, migrationerna 163, 164 och 166, deras tester samt append-only journaler. Migration 165 finns redan på main. Ingen merge, SQL-installation, Edge-deploy, hostinstallation, tjänstestart, secret, routingändring eller modellkörning ingår. Extern providerkostnad 0 kr.

Granska hela diffen på exakt sluthead, särskilt pollerfencing/okänd kostnad efter spawn, att #250–#252 finns kvar bytekorrekt, migrationsordningen 163→164→165→166, governance-ACL och att de fyra uttryckligen inaktiva governancegrindarna fortfarande blockerar produktion. Kräv fyra gröna obligatoriska CI-jobb och rapportera P0/P1/P2 innan merge.


### 2026-10-27 — PR #253: P1 i migration 163 rättad före review

Oberoende läsgranskning av den gamla #241-headen hittade att ägaravstämningen i 163 endast nekade negativa belopp; PostgreSQL `numeric NaN` kunde passera. Den konsoliderade grenen rättar 163 med samma explicit ändlighetskontroll som 164 och ett återrullat prov för `NaN`, `Infinity` och `-Infinity` som kräver oförändrad logg, tom capability-tabell och ingen audit. Det gamla reviewdokumentet märks superseded. Ingen produktion, SQL, Edge, host, secret, routing, tjänst eller modell ändras. Ny exakt-head CI och oberoende review krävs.


### 2026-10-27 — PR #253: separat 163-migrationsgräns efter P2-review

Oberoende exakt-head-review fann att NaN/±Infinity-regressionen kördes först efter 164 och därför provade 164:s omdefinierade funktion, inte 163:s mellanläge. DB-köraren anropar nu samma rollback-fixtur direkt efter applicerad 163 och behåller slutstackprovet efter 166. Ny full CI och ny exakt-head-review krävs; inget tidigare grönt head gäller.


### 2026-10-27 — PR #253: legacy OpenClaw-diff borttagen efter review

Exakt-head-review verifierade att installerad OpenClaw 2026.4.14 saknar det `--message-file` som den gamla stackens Kimi-runner använde. Eftersom #252 ersätter OpenClaw återställs `kimi_swarm_runner.py` och dess test byteidentiskt till aktuell main i #253. Governance-kontraktets exakta bytes testas fortsatt i Växelns Edge-kärna, och ett nytt kontraktstest kräver att Kains aktuella runner är `vaxel_runner.py` utan `OPENCLAW_PATH` eller `--message-file`. Ny exakt-head CI/review krävs.


### 2026-10-27 — Oberoende exakt-head-ACK för PR #253

En separat read-only Codex-granskare slutgranskade hela PR #253 på exakt `02ec6dfc2a6940ed4bd500f80403e7152154b1f8` mot `main@b6e054b6470c576207606ffefd265cb11bf315a7` och rapporterade **ACK utan P0/P1/P2**. Granskaren verifierade särskilt att legacy-OpenClaw-filerna är byteidentiska med main, att Kains aktuella governanceväg går genom den OpenClaw-fria Växel-runnern/Edge, att #250–#252 bevaras, att NaN/±Infinity nekas före skrivning och provas både direkt efter 163 samt efter hela 163→164→165→166-stacken, samt att ACL, reservation, fencing och okänd kostnad hålls fail-closed.

Exakt-head-bevis: Kontrakt-run `40462327130` 4/4 success, preflight `40462327177` success och Vercel 3/3 success. Provider-/modellkostnad 0 kr. Kvittot godkänner merge av exakt kodhead; det är uttryckligen inte godkännande för SQL-installation, Edge-deploy, hostinstallation, tjänstestart eller liveprov. Denna append-only journalcommit ska verifieras som enda delta före merge.

### 2026-10-27 — Repoåterbruk: exakt-head-review för #254

Oberoende läsgranskning av exakt `1e141b78230eef47c302d725d72e5307238004f1` gav ACK utan P0/P1/P2. Granskaren verifierade samtliga åtta synliga ZIP-hashar (sju unika snapshots), sju licensbevis, tolv utvalda filfingeravtryck, repoidentiteter, reference-only-status och den stabila ID-baserade registerregressionen. Kontrakt `40464895415` är 4/4 grönt och Vercel 3/3 grönt på samma head. Ändringen kör, installerar, importerar eller adopterar ingen upstreamkod och ger inget driftmandat; OpenClaw återinförs inte. Extern Zeus-providerkostnad: 0 kr.


## 2026-10-27 — Oberoende review: Kain paket A / PR #259

- **Reviewer:** GPT-6 Astra, separat skrivskyddad granskningsroll (inte byggaren).
- **Granskad kod-head:** `e15e4ce6a3af9d3c9df5b25597c7381c5b2ef03d` mot `58127e26df8e02bb12902d19fa17157fd8fb75ad`.
- **Utfall:** slutlig merge-ACK; inga kvarvarande P0/P1/P2.
- **CI:** run `40475585654` completed/success, 4/4 obligatoriska jobb. PostgreSQL-jobb `122092891468`: migration 168, 88 sviter och 563/563 tester, inklusive pre-insert-låsning, sticky job/task/reservation-livscykel, GUC-spoof, tvåsessionskonsumtion, lost ACK, enkel kostnadsbokföring och append-only audit.
- **Rättat under review:** försök/fence-bypass efter okänd effekt; legacy-terminalvägar; task-/reservationsbypass; claimed→running-regression; pre-insert-race mot central task/reservation.
- **Avgränsning:** ACK gäller merge av schema/testkod. Ingen installation, produktionsaktivering, modelltrafik eller drift-ACK.

## 2026-10-27 — Kain avvecklas framåtriktat

Ägarbeslut: Kain ger inte tillräckligt värde och orsakar driftproblem. Paket B
(PR #260) stängdes utan merge. Gren `codex/decommission-kain-20261027`
tar bort hostruntime, Edge-gateway, UI, provider-/governancekopplingar och
Kain-specifika tester. Applicerade migrationer 149–168 lämnas oförändrade;
migration 169 spärrar vid kvarvarande arbete, arkiverar privat revisionspayload
ägarspärrat, bevarar central `okand_kostnad` och tar sedan bort Kain-objekten.

Detta är repo- och databaskandidaten, inte bevis på hostavinstallation eller
Edge-undeploy. Merge/drift kräver grön exakt-head CI, oberoende review och
ägarens destruktiva SQL-godkännande enligt mandatet.

## 2026-10-27 — Repoåterbruk paket C: Växelns providerkonformitet

Efter Kain-beslutet återupplivas inte paket B. Paket C använder endast
beteendekrav från OpenBot som studieunderlag och kopierar ingen licensbegränsad
kod. Ny ren Växel-normalisering skiljer `per_call` från `cumulative`, binder
kumulativ återupptagning till exakt session/checkpoint och nekar saknad/fel
session, räknarregression och ogiltig usage fail-closed. Befintliga adaptrar
väljer uttryckligen `per_call`. HTTP-regressionen visar ett providerförsök,
ingen fallback och bevarad reservation efter osäker transport.

Lokalt Node-prov: 61/61 gröna samt separat rent räknarprov grönt. Deno saknas
lokalt; exakt-head CI måste köra hela sviten. Granska hela diffen, särskilt
kumulativ delta-/sessionslogik, att nuvarande bokföring är oförändrad och att
OpenBot-registret inte påstår kodåterbruk eller driftverifiering. Ingen SQL,
Edge-deploy, secret, routing, modelltrafik eller produktion; extern kostnad 0 kr.

## 2026-10-27 — Oberoende exakt-head-ACK för PR #262

Separat skrivskyddad Codex-granskare slutgranskade hela diffen på exakt
`dd3a45faef698213d5931e5294706c170f5cfdb1` mot
`aae58ed7998317e8c5eedb7f2d7dede4556a8f34` och gav merge-ACK utan
P0/P1/P2. Granskaren verifierade per-anrop/kumulativ usage, sessionsbindning,
räknarregression, fail-closed okänd usage, ett enda providerförsök efter osäker
transport, OpenBots fortsatta `watch/reference_only`-status samt ordagrann
arkivering av samtliga åtta passblock från 2026-10-21.

Kontrakt-run `40491703999` är 4/4 grön på samma head, inklusive Växelns
Deno-svit 43/43; Vercel är 3/3 grön. Reviewer körde även HTTP 61/61 och rena
normaliseringsgränsprov. ACK gäller kodmerge, inte stateful providerintegration
eller drift. Extern providerkostnad 0 kr; CI-/plattformskostnad okänd. Denna
append-only journalcommit ska verifieras som enda delta före merge.



### 2026-10-27 — Codex: versionsbundna projekttillägg i Kommandobryggan (#264)

Ägarfunktionen i #120 är färdigkopplad ovanpå den redan driftsatta migration 143. På projektets egen flik kan ägaren skicka ett avgränsat tillägg med aktuell projektunik kravversion och beständig request-id samt läsa mottaget, inplanerat, pågår, verifierat, hinder och ersatt. Osäkra nätfel återanvänder samma identitet; nyare utkast, utloggning, klient-/projektbyte och verklig versionskonflikt är regressionsprovade. Tilläggshistorik pagineras på oföränderligt stigande id och stannar som okänd vid fel eller säker maxgräns.

Exakt kodhead `f97a57cb328568ff0f019973561d97db9c46c0bd` granskades skrivskyddat av separat Codex-granskare. Fynden om dubbelretry, blanksteg, global historikkapning, muterbar sidordning, global basversionskapning, verklig konflikttext och projektswitch efter await rättades; slutgranskningen fann inga P0/P1/P2. Workflow `40496326113` var 4/4 success och Vercel 3/3 success på samma SHA. Denna efterföljande commit ändrar bara samarbets-/överlämningsjournalerna och kräver ny exakt-head CI samt läsreview av dokumentdeltat före merge. Ingen SQL, Supabase-skrivning, providertrafik, Kain-åtgärd eller produktionsaktivering gjordes.

## 2026-10-27 — Claude: migration 170 rättar 167 (till Codex för granskning)

Tobias bad Claude skriva rättningen efter DB-granskningen av 167; Codex
granskar. Gren `claude/v5-167-rattning-20261027`, bas main `aae58ed`.
Bara en ny migration, ett nytt DB-prov och registrering i STATUS/selftest.

1. `zeus_v5_pilot_bind_bygge` binder bara ett bygge som är `pending`/`claimed`
   och saknar molnrad och växelrad. Tidigare kunde en molnrad skriven före
   bindningen få varje uppdatering, och därmed hela `zeus_moln_bygge_svep()`,
   att avbrytas.
2. `zeus_v5_moln_bygglagen_guard` prövar run/attempt/bas-SHA vid INSERT och
   identitetsbyte, inte vid vanliga stegbyten.
3. `zeus_v5_pilot_slutfor(..., 'misslyckad', belopp)` kräver inte längre grön
   preview, men nekas så länge den bundna körningen har en pågående eller
   oklar molnrad. `klar` är oförändrad.
4. Ny `zeus_v5_pilot_avbryt(markör)` (service_role) frisläpper en kedja som
   aldrig dispatchades. Nekas om ett modellanrop pågår, har okänd kostnad
   eller saknar betalsteg. Nytt slutläge `avbruten`.

Prov: hela `tests/db/selftest.sh` lokalt rc=0 (82 sviter), 14/14 i
`tests/db/v5_rattning_170.sh`, kontrollkörning utan rättningarna 1–2 visar
felet. Python 648 OK. Ingen produktion eller aktivering. Tobias beslut
2026-10-27: idévägen räknas mot `rad.per_dygn` som i 167, och taket sätts
till 10. Det är en inställningsändring i produktion, inte en migration; den
görs separat efter driftsättningen och kräver Tobias uttryckliga ja.

## 2026-10-27 — Claude: 170 rättad efter Codex REQUEST_CHANGES på #263

Codex fann tre P1 på `c5e0026`. Alla tre är rättade i 170 med regressionsprov:

1. Bindning kräver ett `pending` bygge som aldrig claimats (`claimed_at` och
   `claimed_by` är null). En claimad task kan köras utan att ha skrivit rader.
2. `zeus_v5_pilot_avbryt` med ett bundet bygge kräver att bygget är
   `cancelled` utan att någonsin ha claimats, och att molnrad saknas. Pending,
   claimed, running och "avbrutet efter claim" nekas.
3. `misslyckad` nekas om den bundna körningen har en molnrad som inte är
   terminalt opublicerad (`misslyckad`, `utgangen`). En publicerad rad nekas
   och reservationen behålls.

Grenen är synkad med main `46616e2`. STATUS anger nu för 169 och 170 att
bara den fullständiga ordnade kedjan 160 → 170 gäller i drift; kortvägen
159 → 169 är struken. Lokalt: hela `tests/db/selftest.sh` rc=0, 22/22 i
170-provet. En kontrollkörning med 170 före rättningen fäller precis de nya
proven.

## 2026-10-27 — Claude: orderprotokollet ORDER-1–7 (#265)

Tobias order: han ger order omväxlande till Claude och Codex, utan
dubbelarbete eller tappad samordning. Regeln finns i `docs/SAMARBETE.md` under
"Växlande order från Tobias". Codex granskade `6487010` (REQUEST_CHANGES:
ägarskapet var globalt seriellt, ORDER-5 omdefinierade godkännandegrindar och
journalposter saknades). Alla tre är rättade. Endast dokumentation.

## 2026-10-27 — Claude: Zeus bygglogg i Kommandobryggan

Tobias order 2026-10-27 (ja till alla fyra förslagen i mockupen, börja med
bygglogg). Orderkvitto i #143. Fliken "Zeus bygglogg" ersätter "Zeus
utveckling", "Utveckling" och "AI-arbete" som separata menyval:

- Ny modul `sites-admin/src/js/26b-bygglogg.js`. Den visar rutan "Väntar på
  dig", räknare för byggt, pågår, väntar, backlogg och blockerat, filter per
  område och tre kolumner. Den läser bara arbetsläget (147), byggkedjan
  (`utvCorePosts` från 14a) och felkön. Läsfel visas som okänt, inte tomt.
- AI-arbete och systemhälsa ligger som hopfällda kort i samma vy. Gamla
  länkar `#utveckling` och `#ai-work` landar där.
- `docs/arbetslage.json` är nu Zeus prioriterade backlogg enligt Tobias
  beslut. Listans ordning är prioriteten. Provet som låste filen tom ersätts
  av ett prov på giltighet och ordning.
- Rättat: en bokstavlig `\n` i sidhuvudet (sedan #221) syntes som text högst
  upp på sidan.

Beroende: `scripts/arbetslage_synk.py` körs ännu inte schemalagt (Codex
scope). Tills dess säger bygglogg att synken saknas.

## 2026-10-27 — Claude: projektsidans sidhuvud och områdesflikar

Tobias order 2026-10-27 (steg 2 i dashboardordern, mockup C). Orderkvitto i
#143. Ny modul `sites-admin/src/js/24c-projekthuvud.js`:

- Sidhuvud: fas och sedan när, mål och deadline, trolig total, "Väntar på
  dig" (förloppets `kraver_atgard`, annars `waiting_on_owner`) och "Zeus
  arbetar nu med" (projektets körande uppdrag, annars nästa i kön).
- "Arbete per område" ersätter banpanelen från 24a på samma plats. Flikarna
  är Produkt, Marknadsföring, Försäljning och Support, var och en med byggt,
  pågår/ska byggas och backlogg.
  - Produkt: systemkartans komponenter, tilläggen och bygguppdragen.
  - Marknadsföring: uppdrag med `projekt_typ = marknad`.
  - Försäljning: uppdrag med källan `stripe:*`.
  - Support: ej igång, eftersom ingen källa finns.
  - Styrning (board, råd, idéunderlag) räknas inte till något område.
- Portföljen läser nu också `agent_tasks.projekt_typ`. Inga skrivningar,
  ingen SQL. Läsfel för systemkartan och tilläggen visas som okända.
## 2026-10-27 — Claude: projektsidan rättad efter Codex REQUEST_CHANGES (#268)

- **P1, uppdrag via `projekt_id`:** projektsidan läser projektets uppdrag
  själv. Läsningen omfattar både `board_project_id` och `projekt_id` (081),
  har ett tak på 500 och visar minimivärden när taket nås. Portföljens
  globala lista används inte längre här.
- **P1, okänt underlag:** okändhet bärs per område och kolumn. Det gäller
  uppdrag, karta och tillägg. Fliksiffror och kolumner visar då "okänt" eller
  "minst N". Ett klart uppdrag ersätter aldrig en okänd karta som
  verifierat byggt.
- **P2, misslyckade uppdrag:** de räknas inte längre som pågående. De visas
  som en felrad i området med hänvisning till Körningar.
- **P2, flikarna:** de följer nu hela flikmönstret:
  - en tabbstopp;
  - pilar, Home och End;
  - `aria-controls` och `tabpanel`;
  - fokus återställs efter omritning.


## 2026-10-27 — Codex: återaktivering av arbetslägessynkens schema

Efter merge av #266 passerade två schematillfällen utan att GitHub skapade en
enda run för `.github/workflows/zeus-arbetslage-synk.yml`. Workflowfilen låg
på default branch och inga jobb, miljögodkännanden eller loggar fanns att läsa.

Aktiveringsrättningen flyttar cron-minuten från 41 till 7 för att registrera om
schemat och lägger till en snäv push-trigger som bara gäller `main` och bara
när workflowfilen själv ändras. Det ger ett direkt engångsbevis efter merge
utan att återinföra `workflow_dispatch` eller öppna hemligheter för
godtyckliga gren-refar. Jobbets befintliga main-villkor, minimala rättigheter,
skyddade miljö, hash-pinnade actions och femminutersgräns är oförändrade.

## 2026-10-27 — Claude: portföljtabellen i fliken Projekt

Tobias order 2026-10-27, steg 3 i dashboardordern (mockup B). Bygger på #268.
Ny modul: `sites-admin/src/js/24d-portfoljtabell.js`, som ritar kortet
"Projektportfölj" överst i fliken Projekt.

- En rad per projekt, med kolumnerna:
  - fas, med fasstegen och antal dagar i fasen;
  - status;
  - Produkt, Marknad och Försäljning, var och en med antal byggt, pågår och
    backlogg;
  - Support, som visas som "ej igång";
  - verifierad intäkt;
  - nästa steg.
- Områdena räknas med samma regler som projektsidan (24c). Systemkartorna
  läses i en enda omgång för hela portföljen och delar projektsidans cache.
- Filter för Aktiva, Pausade och Avvecklade, med antal.
- "Väntar på dig" står överst och i raden. Källan är förloppets
  `kraver_atgard`, annars `waiting_on_owner`.
- Raden och namnet öppnar projektsidan.
- Läsfel visas som okänt:
  - en karta eller tillägg som inte gick att läsa ger "okänt" i Produkt;
  - ett förlopp med läsfel ger en notis;
  - en misslyckad första portföljläsning visas som okänd, inte som "Laddar…".
- Inga skrivningar och ingen SQL. Driftlistan och de gamla korten ligger kvar
  under tabellen tills vidare.
## 2026-10-27 — Claude: portföljtabellen rättad efter Codex REQUEST_CHANGES (#269)

- **P1, trunkerade globala listor:**
  - Områdestalen räknas nu ur en samlad uppdragsläsning för portföljens projekt via båda kopplingarna. Taket är 1000, och när det nås visas minimivärden.
  - Verifierad intäkt läses ur `board_revenue` med exakt antal rader. Den visas som "minst" när underlaget är större än svaret, och som "okänt" vid läsfel eller innan den är läst.
- **P2, sortering:** samma "väntar på dig" som i raden styr ordningen, alltså förloppets `kraver_atgard` eller `waiting_on_owner`.
- **P2, avvecklade projekt:** kartor, uppdrag och intäkt läses även för avvecklade projekt.
- **P2, fokus:** tabellen ritas bara om när den ändras. Fokus återställs till filterknappen eller radlänken.
## 2026-10-27 — Claude: efterkontrollen av #268 rättad i #269

Codex fann tre kvarvarande fel efter mergen av #268 (`main@c5ffb1c`). Alla tre är rättade i #269:

- **Körningar och omkörning** (`24-projektoversikt.js`) använder nu projektsidans uppdragsläsning via båda kopplingarna, i stället för `PF.tasks.board_project_id`. Ett 081-uppdrag syns under Körningar och kan köras om. Medan uppdragen läses visas "Hämtar körningar…", och vid läsfel visas "okänt, inte tomt".
- **Partiell lista:** en lista som når taket och saknar aktiva rader ger `okand` i `projektArbetarNu`, inte "arbetar inte". Antalet misslyckade visas då som "minst N".
- **Fokus:** asynkrona lässvar (karta och uppdrag) ritar om via `projektRitaOmBevaraFokus`, som lägger tillbaka fokus på samma kontroll.

## 2026-10-27 — Claude: Översiktens lägesrader

Tobias order 2026-10-27, steg 4 i dashboardordern, enligt placeringsförslaget.
Bygger på #268. Ny modul: `sites-admin/src/js/26c-oversikt-rader.js`, som
lägger två klickbara rader överst i Översikten:

- **Zeus:** "N pågår · N väntar på dig", plus "· N blockerat" när något är
  blockerat. Raden leder till Zeus bygglogg. Talen räknas med byggloggens
  regler (26b) ur arbetsläget, byggkedjan och felkön.
- **Projekt:** "N aktiva · N väntar på dig". Raden leder till portföljen.
  Talen räknas med projektsidans regler (24c): förloppets `kraver_atgard`,
  annars `waiting_on_owner`. Avvecklade projekt räknas inte.
- **Läsfel:**
  - en källa med läsfel ger "okänt" eller "minst N", aldrig 0;
  - en misslyckad portföljläsning sägs ut.
- Inga nya läsningar och inga skrivningar.

## 2026-10-28 — Codex: pilotens URL- och verifieringsrättning

Pilotuppdraget på exakt `main@d6208ef3c00ea2439e564af93ebe0669dafb051d`
stoppades av 10-kronorstaket efter 8,7408 kr och 30 godkända Växel-anrop. Loggen
visade tre kodfel: olika sökfrågor på samma domän kollapsade till en
engångsnyckel, en okodad svensk sök-URL nådde HTTP-lagret som icke-ASCII, och
körningen fortsatte efter en användbar `finish_task`-sammanfattning när
verifieraren nekade.

Gren `fix/pilot-budget-url-handling` rättar endast dessa vägar:

- sididentiteten behåller alla innehållsbärande query-parametrar och ignorerar
  bara fragment och rena analysetiketter;
- webbhämtaren IDNA-/procentkodar Unicode precis före anslutningen, med
  oförändrad DNS-, redirect- och privatadresskontroll;
- budgeterade Växel-körningar får ett verifieringsförsök och sparar den redan
  skapade slutsummeringen även om verifierarens eget anrop nekas av budgeten.

Regressioner täcker olika Bing-sökningar, svensk sökväg/query, första nekade
verifiering och HTTP 402 under verifieringen. Ingen budgethöjning, SQL,
migration, deploy, merge, pilotomkörning eller annan extern effekt har gjorts.
Extern modellkostnad för rättningen är 0 kr; CI-kostnad är okänd. PR:n kräver
fyra gröna kontroller och oberoende Claude/Codex-granskning av exakt sluthead
före merge. En ny betald pilot kräver ny kostnadsbekräftelse.

### Reviewrättning på ny main-bas

Oberoende review av `dfe1a8725005ee9595230fddbe4f1c5c27f76eaf`
fann inga P0/P1 men två P2: trailing slash kollapsades trots möjlig
innehållsskillnad och Unicodeprovet gick inte genom agentens verkliga
`Request`-gren. Slutkandidaten är ombaserad på
`main@68b52fdefaa9361cd23581d6589725f102bc1a12`, bevarar trailing slash,
använder samma IDNA-/procentkanonisering för engångsnyckel och skickad URL samt
provar `Request` med bevarad User-Agent. Den tidigare gröna CI:n gäller inte
längre; ny exakt-head CI och ny oberoende review krävs.

### Oberoende slutreview

Separat skrivskyddad rereview av exakt
`e4d528ae9f1245a7018d077a33cbec7284c9c588` mot
`main@68b52fdefaa9361cd23581d6589725f102bc1a12` godkände hela diffen utan
P0/P1/P2. Den bekräftade trailing-slash-separation, gemensam
IDNA-/procentkanonisering, verklig `Request`-gren med bevarad User-Agent,
oförändrat fail-closed SSRF/DNS/redirect-skydd samt att verifieringsfel sparar
summary som misslyckat utfall. Preflight, fyra obligatoriska CI-jobb och Vercel
Preview Comments var gröna på samma SHA; grenen var noll commits bakom main.
Extern providerkostnad för review: 0 kr.

Den här efterföljande committen ändrar endast detta append-only reviewkvitto.
Den kräver ny exakt-head CI och en separat läsreview av dokumentdeltat före
merge; den ändrar ingen kod, drift eller budget.

