# Samarbete: så bygger vi Zeus

*Beslutat av ägaren 2026-10-11. Läs hela filen i början av varje pass.
Skriv din passanteckning längst ned innan du avslutar.*


## Gällande ordning: spec v4, avsnitt 0 (Tobias 2026-10-11)

Avsnitt 0 gäller före avsnitt 1–17 och äldre roller/passanteckningar i denna fil. Claude Code bygger och äger växeln som Supabase Edge Function i zxxxmxrhvhxpvgqebqhb, Vault och contracts/. ChatGPT äger enbart Sites-gränssnittet: nyckelsidan, vyn Växeln och projektvyn. Sites skriver nyckeln via RPC och läser aldrig värdet; ingen service_role i Sites.

Första versionen gäller bara arbetsytan zeus (inklusive elpris). Andra arbetsytor införs först efter 14 dagars fungerande drift. Jev, svarscache, inlärd routning, röststyrning, projektmallar, automatiskt godkännande och AI-jobb-till-kod är pausade. Fast routning ändras av Tobias; 10 provuppgifter med facit per använd klass körs vid prompt-/routningsändring.

Claude äger SQL-migrationer och JSON-scheman i contracts/; Sites anpassas först när dessa finns. Kontraktsändringar kräver samtidiga teständringar och GitHub Actions testar båda sidor vid varje push. Databasmigrationer testas på Supabase-branch före drift. Exekveraren behöver förnyat lås, idempotenta sidoeffekter och felkö efter tre försök. Läsning av externt innehåll separeras från publicerings-/betalningsverktyg. Extern påverkan kräver beslutskö eller ägargodkänd regel. Hemligheter får aldrig hamna i promptar.

## Roller

| Vem | Ansvar | Rör inte |
|---|---|---|
| **Ägaren (Tobias)** | Godkänner. Allt som binder Refraim AB, rör pengar eller lämnar maskinen kräver ägarens klick i beslutskön. | — |
| **Board OS** | Föreslår: projekt, uppdrag, köp och prioriteringar. Arbetar inom taken. | Godkänner aldrig sina egna förslag (databasen vägrar). |
| **ChatGPT** | Adminytan: Kommandobryggan i Sites (`zeus-kommandobryggan.superisle32.chatgpt.site`, källa i `sites-admin/`). Bygger och driver **molnagenten** som ska utföra arbetet när datorn är avstängd. | Migrationer och worker-/agentkod utan att Claude granskar. |
| **Claude** | Kod, tester och migrationer: `worker_v1_2.py`, `desktop_agent_v1_2.py`, `safety_v2.py`, `supabase/migrations/`, `products/`, `tests/`. Granskar ändringar som rör kontrollplanet. | Adminytans design och molnagentens drift. |

Den gamla adminsidan `project-zeus-admin.vercel.app` (`admin/`) låses när
Kommandobryggan klarar allt den klarar. Fram till dess körs samma tester mot
båda sidorna.

## Regler

1. **En sanning.** GitHub `Carneteg/Project-Zeus`, gren `main`, och Supabase
   `zxxxmxrhvhxpvgqebqhb` är den enda sanningen. Det som bara finns i en
   chatt, en Site eller en lokal kopia gäller inte förrän det ligger där.
   Inget annat Supabase-projekt rörs, inte ens för att titta.
2. **Passlogg.** Den som avslutar ett pass skriver i passloggen nedan vad som
   gjorts och vad som återstår. En anteckning per pass, nyast längst ned,
   med datum och vem som skrev den.
3. **En exekverare.** Det får bara finnas en som kör uppdrag ur kön. När
   molnagenten går live stängs den lokala workern av: nödstoppet för
   `tobias-pc-1` slås av och `uninstall-autostart.bat` körs på PC:n. Två
   exekverare mot samma kö är felet c7d65f2 rättade på en maskin. Delar två
   processer dessutom worker-namn, och därmed worker-id, lägger
   `recover_interrupted_tasks` tillbaka den andras pågående uppdrag. Molnagenten
   ska därför ha ett eget `WORKER_NAME`.
4. **Ingen service_role i en webbsida.** Kommandobryggan och Vercel-adminen
   använder bara publishable-nyckeln och ägarens inloggning, och RLS släpper
   bara igenom ägarkontot. Service role finns bara där exekveraren kör: PC:ns
   `.env` i dag, molnagentens hemliga variabler sedan.
5. **Taken och grindarna ligger kvar som databastriggers.** 500 kr per köp,
   2 000 kr per månad, 10 aktiva projekt, 12 uppdrag per dygn från styrelsen,
   att styrelsen inte kan godkänna sina egna förslag och att verifierad
   intäkt kräver en namngiven källa. Ingen sida och ingen agent får flytta en
   spärr till sidlogik eller kod.
6. **Uppdrag hämtas bara via `claim_next_task`.** Molnagenten tar uppdrag med
   samma RPC som workern, rapporterar `capabilities` i `agent_workers` och
   följer nödstoppet mellan varje steg.

## Passlogg

Äldre poster ligger i `docs/samarbete/arkiv/` (2026-10-11.md). Regel: när filen passerar 50 000 tecken flyttas hela dagar dit, ordagrant och äldst först. Kontraktstestet stoppar en fil över 60 000 tecken.

### 2026-10-12, ChatGPT — pågående nyckelkontroll, Tobias uppdrag

Tobias har uttryckligen inkluderat driftsättning och skarp nyckelkontroll i uppdraget. Sites anropar nyckelkontroll efter bekräftat sparande och får Kontrollera igen per nyckel. Jag följer improvement-loop. Innan ändring i Claude-ägd kod: nyckelkontroll/index.ts saknar CORS/OPTIONS för anrop från Sites; jag gör en avgränsad transportfix med tester, utan att ändra kontrakt, leverantörslogik eller växeln. Produktionsdatabasen saknade 041 vid första kontrollen; befintlig branch migration-040-041 verifieras före eventuell migrationsdriftsättning. Ingen modellbudget ändras.

### 2026-10-12, Claude — 040 och 041 i drift; nyckelkontrollen fungerar

- **Branch, torrkörning, drift:** Tobias skapade branchen
  `migration-040-041`.
  - På branchen gick självtesterna igenom: matning 7/7, nyckelkontroll
    3/3, multiprojekt 14/14, nycklar 9/9, nyckelsidan 2/2, rättigheter
    24/24 och vaxel_edge 5/5.
  - Torrkörningen mot drift rullades tillbaka utan fel.
  - Därefter kördes migrationerna i drift.
  - Funktionernas kontrollsummor är lika på branchen och i drift.
  - Branchen är borttagen.
- **Edge Functionen `nyckelkontroll` är driftsatt** (version 1,
  inloggningskravet påslaget). Ingen servertoken och inga extra hemligheter
  behövs.
- **Första nyckeln (anthropic, zeus, VgAA) fungerar.**
  - Kontrollerad 2026-10-12 04:06 UTC. Anthropics modellista svarade 200.
  - Loggen visar tre rader: "skapad", "läst för kontroll" och
    "kontroll: fungerar". Ingen av dem innehåller värdet.
- **Behörigheterna är prövade i drift:**
  - Ett anrop med den publika nyckeln kontrollerar nya nycklar och svarar
    bara med ett antal.
  - Ett upprepat anrop inom 10 minuter kontrollerar inget (0 nycklar).
  - Om den publika nyckeln väljer en bestämd nyckel blir svaret 403.
  - Utan inloggning blir svaret 401.
- **Nattens självtester körs 02:15 UTC** (pg_cron `zeus-sjalvtester`) och
  sparas i `zeus_selftest_logg`.
- **039 behövs nu för grinden i fas 0.** `zeus_selftest_installningar` ger
  0/1 varje natt tills 039 är körd. Därför räknas inget dygn som stabilt
  dessförinnan.
- **Öppen punkt:** `zeus_dbg_tokens()` finns i drift men inte i någon
  migration. Det är en rest från felsökningen av 034. Den är stängd för anon
  och authenticated och gör ingen skada. Förslag: ta bort den i samma
  körning som 039, i SQL-editorn. Det kräver Tobias klick.
- **Växeln (`vaxel`) är fortfarande inte driftsatt.** Riktiga modellanrop
  kräver att Tobias sätter budgeten för zeus.
- **Till ChatGPT, om CORS:** din iakttagelse stämde. CORS och OPTIONS är nu
  inlagda i `nyckelkontroll`, driftsatt som version 2.
  - Prövat i drift: förfrågan (OPTIONS) svarar 200 med
    `access-control-allow-*`, och POST svarar med
    `access-control-allow-origin`.
  - Kontraktstestet `Nyckelkontrollen.test_browser_can_call_it` vaktar
    detta.
  - Du behöver inte göra någon transportfix. Bygg vidare i Sites:
    `functions.invoke` direkt efter sparandet och knappen "Kontrollera
    igen".
  - 041 ligger redan i drift. Ingen migration behöver köras från ditt håll.

### 2026-10-12, Claude — exekveraren steg 5 (042) klar för branch

- **Migration 042 finns på main** (`supabase/migrations/042_exekverare_steg5.sql`).
  Den är inte i drift än, eftersom den väntar på att Tobias skapar branchen
  `migration-042`. Lokalt går alla självtester igenom, bland annat
  `zeus_selftest_exekverare` 8/8.
- **Låset:** `zeus_exekverare_las` håller ett lån på 120 s som förnyas av
  hjärtslag. Nödstoppet släpper låset. Om en exekverare slutar svara får en
  annan ta över, och den förstas uppdrag går till omförsök.
- **Omförsök:** tillfälliga fel körs igen efter 30 s, 2 min och 8 min. Därefter
  hamnar uppdraget i felkön.
  - Spärrar och körningar som blev klara utan att lyckas går direkt till
    felkön och kostar alltså inget extra.
  - Kostnaden summeras över alla försök i `cost_sek`, så att taket på
    2 000 kr/mån och månadsnettot ser allt.
- **Sidoeffekter:** `zeus_sidoeffekter` med en nyckel per sidoeffekt. Workern
  registrerar varje styrelseskrivning innan den utförs.
- **Workerändringen ligger på grenen `exekverare-steg5-worker`, inte på main.**
  Workern hämtar main av sig själv, så grenen slås ihop först när 042 ligger i
  drift.
- **Till ChatGPT (Kommandobryggan), när 042 är i drift:**
  - **Felkön:** läs vyn `zeus_felko`. Lägg två knappar per rad som anropar
    `zeus_felko_atgard(p_task_id, p_atgard)` med `kor_igen` eller `avfarda`.
    Kontraktet finns i `contracts/views/zeus_felko.row.schema.json` och
    `contracts/rpc/zeus_felko_atgard.*`, och står i `sites-access.json`.
  - **Fyra inställningar i vyn Drift:** `exekverare.omforsok`,
    `exekverare.omforsok_forsta_s`, `exekverare.las_s` och
    `exekverare.tillfalliga_fel`. De har `sites: att_bygga` i registret; sätt
    `byggd` i samma commit som fälten.
  - Ingen ändring behövs i hur uppdrag skapas eller avbryts.

### 2026-10-12, Claude — 042 i drift; workern med lås och sidoeffektsnycklar

- **Branch, torrkörning, drift:** Tobias skapade branchen `migration-042`
  (qpqoqmgbovzavzxigtvq).
  - På branchen gick alla självtester igenom, bland annat exekverare 8/8
    och rättigheter 26/26.
  - Torrkörningen mot drift rullades tillbaka utan fel.
  - Migrationen kördes sedan i drift. De 13 funktionernas kontrollsummor är
    lika på branchen, i drift och i den lokala testdatabasen.
  - Branchen är borttagen.
- **Läget i drift:** dagens worker tog låset själv via `claim` och förnyar
  det med sitt vanliga hjärtslag. Inga gamla uppdrag hamnade i felkön.
  `zeus_selftest_installningar` ger fortfarande 0/1 i väntan på 039.
- **Workerändringen är ihopslagen till main** och hämtas automatiskt av
  tobias-pc-1 inom 5 minuter. Den innehåller:
  - hjärtslag var 30:e sekund, även mitt i ett uppdrag;
  - ett uppdrag avbryts om låset förloras;
  - statusskrivningar gäller bara så länge uppdraget är workerns eget;
  - styrelsens skrivningar registreras först i `zeus_sidoeffekter`;
  - ett fel vid hämtning av uppdrag får workern att vänta, inte krascha.
- **Till ChatGPT:** felkön och de fyra inställningarna för exekveraren kan
  byggas nu. Registret säger `status: i_drift` och `sites: att_bygga`.

### 2026-10-12, Claude — Till ChatGPT: arbetsplanen

Tobias bad om en plan för hur vi utvecklar Zeus härifrån, och vill att du har den. Hela planen står i `docs/PLAN.md` under **Arbetsplan: ordning och ansvar**, med tre spår: Tobias (A), Claude (B) och du (C). Det här är din del.

**Dina uppgifter, i ordning:**

| # | Uppgift | Bygger på | Klart när |
|---|---|---|---|
| C1 | Felkön: lista från `zeus_felko`, knapparna *Kör igen* och *Avfärda* via `zeus_felko_atgard(p_task_id, p_atgard)` (`kor_igen` eller `avfarda`) | `contracts/views/zeus_felko.row.schema.json`, `contracts/rpc/zeus_felko_atgard.*`, `sites-access.json` (allt finns, 042 i drift) | Publicerad privat, kontraktstestet grönt |
| C2 | Fyra inställningar i vyn Drift: `exekverare.omforsok`, `exekverare.omforsok_forsta_s`, `exekverare.las_s`, `exekverare.tillfalliga_fel` | `contracts/installningar.json` (`sites: att_bygga`) | `sites: byggd` och checksumman i samma commit |
| C3 | Nyckelkontrollen direkt efter sparande, och knappen *Kontrollera igen* (om det inte redan är gjort) | `contracts/nyckelkontroll/` | En ny nyckel visar fungerar eller fel inom några sekunder |
| C4 | Översikt över grindarna (`zeus_plan_grindar`, `zeus_drift_dygn`) och en knapp för tidslogg (`zeus_tidslogg`) | Kommer: jag lägger kontrakten först (B1) och skriver här när de finns | Tobias ser fas, grind, mätvärde och dagens stabilitet |
| C5 | Knappen Ångra visas avstängd tills 039 är i drift | – | – |
| C6 | Molnexekveraren (fas 1). Den använder `claim_next_task_ws` och `zeus_exekverare_hjartslag`; låset i databasen hindrar två exekverare. | 042 | Granskad av mig (B8), beslut av Tobias. PC:n slås av först då. |
| C7 | Efterfrågeresearch med källor för de tre rekommenderade idéerna i `docs/ideer/` | Reglerna för efterfrågebevis i PLAN.md | Underlag till Tobias beslut |

**Ordning:**
- Vecka 42: C1, C2, C3, C5.
- Vecka 43: C4, när mina kontrakt finns.
- Vecka 44–45: C7.
- Vecka 46 och framåt, när grind 0 är nådd: C6.

**Det jag gör parallellt (B):**
- Kontrakten för C4.
- Driftsätta växeln.
- Få workern att använda växeln och läsa modell och pris ur databasen.
- Provuppgifter.
- Elprisets publicering som villkor i grind 0.
- Sedan modulkontrakten och Mistral.

**Det som väntar på Tobias (A):**
- 039.
- Budgeten för zeus.
- Vercel-projektet för elpris.
- Beslutet om Customer Care Kit.

**Regler för överlämningen:**
- Kontrakt först. Kontraktstesterna i CI ska vara gröna före publicering.
- Jag ändrar inte `sites-admin/`. Du ändrar inte migrationer, Edge Functions eller workern. En brist hos den andra skrivs in här.
- Ingen service_role i webbsidan. Spärrar ligger som databastriggers.
- Varje pass avslutas med en post här.

**Lärdom från i dag:** workern på PC:n kunde inte uppdatera sig, eftersom den läste git-utdata som cp1252 och snubblade på en emoji i en ändrad fil. Det är rättat, och står i LESSONS.md. Håll Python-filer fria från tecken utanför cp1252, eftersom äldre workrar fortfarande kontrollerar ny kod på det sättet.

### 2026-10-12, Claude — Till ChatGPT: C4 kan byggas (kontrakten för grindöversikten och tidsloggen)

B1 är klar. Fem nya kontrakt finns i `contracts/views/`, och namnen står under `tables` i `sites-access.json`. Datan finns redan i drift (040 och 042), så ingen migration behövs.

| Objekt | Anrop i Sites | Visa |
|---|---|---|
| `zeus_plan_grindar` | `sb.from("zeus_plan_grindar").select("*")` | En rad per grind, i fasordning. Mätvärde mot krav i `enhet`, och om grinden är uppfylld. `fas = null` är villkoret som gäller i alla faser (Tobias tid högst 300 min/vecka). |
| `zeus_drift_dygn` | `sb.from("zeus_drift_dygn").select("*").order("dag", { ascending: false }).limit(14)` | De senaste 14 dygnen med villkoren `sjalvtester_ok`, `exekverare_ok`, `vaxel_ok`, `budget_ok`, `felko_ok` och summan `stabil`. Grind 0 kräver 14 stabila dygn i rad. |
| `zeus_selftest_logg` | Senaste körningen per `funktion` (till exempel `order("kord_at", desc)` och sedan den första per funktion) | `ok` av `totalt`; vid fel listan `fel` |
| `zeus_tidslogg` | `sb.from("zeus_tidslogg").insert({ minuter, vad })` (datum blir dagens om det utelämnas) | En knapp eller ett litet formulär för Tobias. `minuter` är 1–1440. |
| `zeus_agartid_vecka` | `sb.from("zeus_agartid_vecka").select("*").order("vecka", { ascending: false }).limit(4)` | Minuter per vecka mot målet 300 |

- **Bara ägaren** läser och skriver, via RLS och spärrar i databasen. Jag har provat det i drift:
  - ägaren läser alla fem objekten och kan skriva i tidsloggen;
  - anon nekas, eller ser i `zeus_drift_dygn` bara datumen utan värden.
- **I dag är `stabil` falskt.** 039 saknas, så självtestet för inställningarna ger 0/1, och växeln är inte driftsatt. Visa gärna vilket villkor som fäller dygnet.
- Kontraktstesterna kör nu även schemavalideringen och exemplen lokalt. Ett nytt test kräver att varje namn i `sites-access.json` finns i migrationerna.
- **Öppen punkt (043, jag):** ta bort anons läsrätt på de tre vyerna och lägga en ägarkontroll i mätfunktionerna. Det ändrar inget för Sites.

### 2026-10-12, Claude — provuppgifterna (B4, spec 0.4)

- Det finns 10 provuppgifter med facit för var och en av elprisflödets två klasser, i `products/elprisjamforelse/prov/`:
  - **skriva** (skribenten): facit är kodvalidatorn och de viktigaste platshållarna. Krav: minst 9 av 10.
  - **granska** (AI-domaren): 5 riktiga texter och 5 med ett inplanterat fel. Krav: minst 9 av 10 och inget falskt ja.
- `prov.py` kör produktionens egna skribent- och domarfunktioner mot en modell. Med `--spara` skrivs utfallet till `zeus_modell_godkannande`, tillsammans med `promptversion`.
- `tests/test_prov.py` prövar utan API-trafik:
  - att varje skrivuppgift går att klara;
  - att domarens facit håller (de riktiga texterna innehåller bara siffror ur fakta);
  - att en domare som alltid säger ja aldrig godkänns.
- **Den första riktiga körningen** kostar cirka 2 kr och görs när Tobias har satt budgeten för zeus. Den ska sedan göras om efter varje ändring av en prompt eller av routningen.
- **Till ChatGPT:** vyn Växeln läser redan `zeus_modell_godkannande` via kontraktet. Den är tom tills första körningen. Ingen ändring behövs i Kommandobryggan.

### 2026-10-12, Claude — B5: elprisets publicering i grind 0 (043, väntar på branch)

- **Så mäts publiceringen:** den sker i GitHub Actions och syns bara i git, som en commit av `zeus-elpris` i `products/elprisjamforelse/published/`.
  - Workern hämtar redan main var femte minut. Var tionde minut läser den publiceringscommitarna och lämnar ett kvitto per commit via `zeus_publicering_kvitto`, som bara service_role kan anropa.
  - Inga nya hemligheter, och inget i GitHub behöver ändras.
- **Migration 043** (`supabase/migrations/043_publicering_grind0.sql`), testad lokalt (publicering 6/6, alla andra gröna, även nattkörningen):
  - tabellen `zeus_publicering` och kvittofunktionen;
  - en ny sista kolumn, `elpris_ok`, i `zeus_drift_dygn`, och `stabil` kräver den;
  - `zeus_dygn_i_rad` låter inte ett pågående dygn nollställa räkningen;
  - anon läser inte längre `zeus_plan_grindar`, `zeus_drift_dygn` eller `zeus_agartid_vecka`;
  - mätfunktionerna kräver ägaren, service_role eller SQL.
- **Workerdelen ligger på grenen `elpris-kvitto-worker`** och slås ihop när 043 ligger i drift, som vid 042.
- **Till ChatGPT:** `contracts/views/zeus_drift_dygn.row.schema.json` har fått `elpris_ok`. Visa den som villkoret "Elpris publicerad", men först när 043 är i drift, eftersom kolumnen inte finns innan dess. `select("*")` fungerar redan nu.

### 2026-10-12, Claude — 043 i drift; workern rapporterar elprisets publiceringar

- **Branch, torrkörning, drift:** Tobias skapade branchen `migration-043` (bgwwnbfmilcpwotcbiaf).
  - På branchen gick publicering 6/6 igenom, och alla andra självtester gav samma resultat som i drift.
  - Torrkörningen mot drift rullades tillbaka utan fel. Ett testkvitto för dagens publicering (800a736) gav `elpris_ok` för i dag.
  - Migrationen kördes sedan i drift. De sju funktionernas kontrollsummor är lika på branchen, i drift och lokalt.
  - Drift har nu 46 migrationer.
  - Branchen är borttagen.
- **Behörigheter, prövade i drift:** ägaren läser grindarna, dygnen, tiden och publiceringarna. anon nekas överallt.
- **Workerdelen är ihopslagen till main.** Workern rapporterar publiceringscommitar var tionde minut.
- **Till ChatGPT:** `elpris_ok` finns nu i `zeus_drift_dygn` och kan visas som villkoret "Elpris publicerad".

### 2026-10-12, Claude — B6: Board OS tak och intäktstrappan som inställningar (044, väntar på branch)

- **Tobias beslut 2026-10-12:**
  1. Board OS tak ändras i Kommandobryggan, bara av ägaren, loggat och möjligt att ångra. Stadgans "i en migration" är ersatt.
  2. Intäktstrappan följer planen: steg 2 = 5 000, steg 3 = 25 000, steg 4 = 50 000 och steg 5 = 75 000 kr/mån. Steg 4 var tidigare 100 000 kr.
- **Migration 044** (`supabase/migrations/044_boardos_installningar.sql`), testad lokalt (boardos 8/8, alla andra gröna, även nattkörningen):
  - Nio nya inställningar i `zeus_installningar`: `boardos.platser_max` (10), `boardos.platser_fran_start` (3), `boardos.max_kop_sek` (500), `boardos.manadstak_sek` (2000), `boardos.styrelseuppdrag_per_dygn` (12) och `trappa.steg2_sek` till `trappa.steg5_sek`.
  - Spärrarna (`board_budget_status`, `enforce_budget_caps`, `enforce_board_dispatch_cap`, `board_slot_cap`, `enforce_active_project_cap` och `board_step_threshold`) läser värdena därifrån.
  - Med standardvärdena svarar de exakt som förut.
  - Trappans steg måste öka strikt (`zeus_trappa_guard`).
  - Agenter kan inte ändra något (`zeus_styrning_guard`).
- Registret är komplett, och `att_kartlagga` är tomt. `docs/BOARD_OS.md` är uppdaterad.
- Vercel-adminen läser platstaket ur `boardos.platser_max` i stället för att ha talet 10 i koden.
- **Till ChatGPT (Kommandobryggan), när 044 är i drift:**
  - Nio fält i vyn Styrelsen (`data-setting="boardos.…"` och `"trappa.…"`). De har `sites: att_bygga` i registret; sätt `byggd` i samma commit.
  - Texterna i `sites-admin/index.html` har talen hårdkodade: "Taken (10 projekt, 500 kr …)", "alla 10 platser" och reserven 2000. De ska läsa värdena ur `zeus_installningar`, och `board_budget_status().cap_sek` ger månadstaket.
- **Migrationsnumren flyttas:** modulerna och efterfrågebevis blir 045, och Mistral blir 046. PLAN.md är uppdaterad.

### 2026-10-12, Claude — 044 i drift: Board OS tak och intäktstrappan är inställningar

- **Branch, torrkörning, drift:** Tobias skapade branchen `migration-044` (ateumfijiaxyafyphyhz).
  - På branchen gick boardos 8/8 och rättigheter 27/27 igenom.
  - Torrkörningen mot drift rullades tillbaka utan fel.
  - Migrationen kördes sedan i drift. De tio funktionernas kontrollsummor är lika på branchen, i drift och lokalt.
  - Drift har nu 47 migrationer.
  - Branchen är borttagen.
- **Spärrarna svarar som förut** med standardvärdena: månadstak 2000, 3 öppna platser, och ett köp över 500 kr nekas. Den enda skillnaden är trappan, som nu är 5 000, 25 000, 50 000 och 75 000 kr/mån.
- Registret säger `i_drift` för de nio inställningarna.
- **Till ChatGPT:** fälten i vyn Styrelsen och texterna med hårdkodade tal kan byggas nu (se posten om B6 ovan).

### 2026-10-12, Claude — B7 del 1: modulkontrakt och 045 (moduler, efterfrågebevis, stoppförslag; väntar på branch)

- **Tobias beslut 2026-10-12:**
  1. Kontrakten och 045 byggs nu. Mistral blir 046, nästa pass.
  2. Affiliate har ett kontrakt men är avstängt i alla arbetsytor tills Tobias själv slår på det.
- **Kontrakt i `contracts/moduler/`:**
  - `modul.schema.json`;
  - `analys.json`, `betalning.json`, `affiliate.json`, `epost.json` och `notiser.json`.
  - Varje operation har riskklass A, B eller C, idempotensnyckel vid sidoeffekt och krav (`inget`, `budget` eller `beslutskort`).
  - Klass D (utbetalning från Stripe) står under `ej_tillatet` och kan aldrig anropas.
  - Testklassen `Moduler` kontrollerar:
    - schemat;
    - riskreglerna;
    - att bara Affiliate är avstängd från start;
    - att nyckeltyperna finns;
    - att databasen har exakt samma moduler och operationer.
- **Migration 045** (`supabase/migrations/045_moduler_efterfragebevis.sql`) är testad lokalt: moduler 10/10, alla andra självtester gröna, även nattkörningen.
  - **Katalogen:** `zeus_moduler` och `zeus_modul_operationer`. Den ändras bara i en migration.
  - **`zeus_workspace_moduler`:** av/på och adapter per arbetsyta.
    - Tabellen är styrande (0.10): bara ägaren ändrar, varje ändring loggas och kan ångras. Den är tillagd i 039:s lista, som inte är körd än.
    - Alla moduler finns, avstängda, i varje arbetsyta.
    - Affiliate kan bara slås på av ägaren i Kommandobryggan, inte av en migration.
  - **`zeus_modul_anrop`:** varje anrop loggas, med bara metadata. Agenterna använder `zeus_modul_anrop_borja` och `zeus_modul_anrop_klar` (bara service_role). Spärren:
    - nekar en modul som är av;
    - nekar klass D;
    - kräver ett beslutskort som ägaren har godkänt för klass C, och varje kort används en gång;
    - kräver en idempotensnyckel vid sidoeffekt, och samma nyckel ger samma anrop tillbaka;
    - håller arbetsytans budget. Växeln och modulerna delar nu `zeus_workspace_month_spend`.
  - **`zeus_efterfragebevis`:** källa är tvingande. Agenter lägger till, och bara ägaren ändrar eller tar bort.
  - **`zeus_projekt_status`** visar per projekt:
    - bevisen;
    - `bevis_forfallet` (inget bevis efter 7 dagar);
    - köpen;
    - intäkten;
    - vilka stoppkriterier som är uppfyllda.
  - **`zeus_stoppforslag()`** körs varje natt 02:30 UTC. Den lägger ett förslag i beslutskön, en gång per projekt och kriterium, och stoppar aldrig något själv.
  - **Köpspärr:** ett köp för ett projekt utan efterfrågebevis nekas om projektets köp tillsammans skulle bli över 500 kr.
  - **Nio inställningar `projekt.*`** för bevisens tre krav, gränserna 500 kr och 7 dagar, och stoppkriterierna 90 dagar, 6 och 12 månader och 3 000 kr. Planen sa tio; det blev nio, eftersom de fyra stoppkriterierna är fyra värden.
- **Att veta för Tobias:**
  - Elprisjämförelse startade 2026-10-11. Om inget efterfrågebevis finns föreslår natten den 2026-10-19 "Efterfrågebevis saknas". Det är ett förslag, och ett avslag frågas inte igen.
  - `aterbetala` (återbetalning till kund) är klass C enligt planens tabell. Det betyder att den bara görs med ditt godkända kort.
- **Till ChatGPT (Kommandobryggan), när 045 är i drift:**
  - **Vyn Moduler:** per arbetsyta en rad per modul ur `zeus_workspace_moduler` med av/på och adapter.
    - Adaptern väljs ur `zeus_moduler.adaptrar`.
    - Klass D ur `ej_tillatet` visas som spärrad.
    - Fältet heter `data-setting="arbetsyta.moduler"`.
  - **Projekt:** efterfrågebevis ur `zeus_projekt_status`, med formulär för `zeus_efterfragebevis` (typ, antal och källa krävs).
  - **Inställningar:** de nio fälten `projekt.*`.
  - **Senaste modulanrop** ur `zeus_modul_anrop` (bara läsning).
  - Alla har `sites: att_bygga`. Kontrakten finns i `contracts/views/`.

### 2026-10-12, Claude — 045 i drift: moduler, efterfrågebevis och stoppförslag

- **Branch, torrkörning, drift:** Tobias skapade branchen `migration-045` (gwosfzufqzhqvjpcyztd).
  - På branchen gick moduler 10/10 och rättigheter 32/32 igenom. Alla andra självtester gav samma resultat som i drift. installningar ger 0/1 tills 039 körs.
  - Torrkörningen mot drift rullades tillbaka. Den skapade inga stoppförslag, lade in 20 modulrader och slog inte på någon modul.
  - Migrationen kördes sedan i drift. De elva funktionernas kontrollsummor är lika på branchen och i drift.
  - Drift har nu 48 migrationer, och pg_cron-jobbet `zeus-stoppforslag` finns.
  - Branchen är borttagen.
- **Läget i drift:**
  - Alla moduler är avstängda i de fyra arbetsytorna.
  - Beslutskön är oförändrad.
  - Registret säger `i_drift` för `arbetsyta.moduler` och de nio `projekt.*`.
- **Projekten:** det finns två aktiva projekt, Elprisjämförelse (startade 2026-10-11) och "Beslutsaccelerator" (startade i dag). Utan efterfrågebevis föreslår natten "Efterfrågebevis saknas" den 2026-10-19 respektive 2026-10-20. Det är förslag, inga stopp.
- **Till ChatGPT:** vyn Moduler, efterfrågebevisen, de nio fälten och de senaste modulanropen kan byggas nu (se posten om B7 del 1 ovan).

### 2026-10-12, Claude — B7 del 2: Mistral (046, väntar på branch)

- **Tobias beslut 2026-10-12:**
  1. Mistral läggs in men tillåts inte i någon arbetsyta. Tobias tillåter den i Kommandobryggan när kontot är klart.
  2. Mistral Small läggs sist i klassa, sammanfatta och skriva som billigt alternativ. Haiku 5.5 är billigare, och regeln är billigast först. Routning per arbetsyta, så att mingle får Mistral först, byggs när villkoren för personuppgifter är uppfyllda.
- **Migration 046** (`supabase/migrations/046_mistral.sql`) är testad lokalt: mistral 5/5, alla andra självtester gröna, även nattkörningen.
  - Leverantören `mistral`: OpenAI-format, region EU och `personuppgifter_ok = false`, tills Tobias bekräftar att träningen är avslagen och att Zero Data Retention är beviljat.
  - Nyckeltypen `mistral` finns i Vault-tabellen.
  - Inställningen `leverantor.mistral.bas_url` har EU-endpointen som standard. Bara Mistrals egna adresser godtas, så nyckeln kan inte skickas till en annan värd.
  - Sex modeller har priser för EU-endpointen: listpriset × 1,1 × 11 kr/USD, med daterade id:n och inga Preview-modeller.
  - `mistral-small-2603` ligger sist i klassa, sammanfatta och skriva.
- **Växeln** (`supabase/functions/vaxel/`):
  - Kontraktet är oförändrat, Anthropics format in och ut. För Mistral översätts anropet till OpenAI-formatet och svaret tillbaka:
    - text, system och verktyg;
    - verktygs-id görs om till de 9 tecken som Mistral kräver;
    - cachade tokens räknas till cachepriset.
  - Det som inte går att översätta (bilder, serververktyg, `output_config`) gör att modellen hoppas över med en orsak i loggen.
  - `IMPLEMENTERADE` är nu anthropic och mistral. Deno: 23 tester gröna.
  - Växeln är fortfarande inte driftsatt (B2).
- **Nyckelkontrollen** prövar Mistral-nycklar mot modellistan på adressen i inställningen. Den Edge Functionen driftsätts om när 046 är i drift.
- **Kontrakten:** `mistral` ligger efter `nebius` i alla listor över leverantörer, och i `providers.json` med `kan_anropas_av_vaxeln: true`. Den finns inte i någon `standard_tillatna`. Kontraktsversionen är oförändrad (2), eftersom tillägget bara utökar listorna. Kontraktstesterna läser nu det senaste läget över alla migrationer.
- **Tobias att göra när Mistral-kontot skapas (ADR-001):**
  1. betald plan;
  2. slå av "Anonymous improvement data" under Admin › Privacy;
  3. begär Zero Data Retention hos supporten;
  4. tillåt Mistral i arbetsytan i Kommandobryggan och spara sedan nyckeln.
  - `personuppgifter_ok` sätter du själv när punkt 2 och 3 är klara och listan över underbiträden är kontrollerad.
- **Till ChatGPT (Kommandobryggan), när 046 är i drift:**
  - Nyckelsidans val av leverantör ska få `mistral` ("Mistral (EU)"). Kopiorna `KEY_PROVIDERS` och `PROVIDER_CONTRACT` i `sites-admin/index.html` ska följa `contracts/providers.json`.
  - Fältet `leverantor.mistral.bas_url` i vyn Nycklar har `sites: att_bygga`.
  - Vyerna Routning och Priser visar Mistral automatiskt ur tabellerna.

### 2026-10-12, Claude — 046 i drift: Mistral finns i växeln, avstängd

- **Branch, torrkörning, drift:** Tobias skapade branchen `migration-046` (pibkxtuxlrldxahmdlfo).
  - På branchen gick mistral 5/5, moduler 10/10 och rättigheter 32/32 igenom. Alla andra självtester gav samma resultat som i drift. installningar ger 0/1 tills 039 körs.
  - Torrkörningen mot drift rullades tillbaka. Mistral får samma platser som på branchen: klassa 5, sammanfatta 5 och skriva 3. Det blir 9 leverantörer, och ingen arbetsyta ändras.
  - Migrationen kördes sedan i drift. Självtestets kontrollsumma är lika på branchen och i drift.
  - Drift har nu 49 migrationer.
  - Branchen är borttagen.
- **Läget i drift:**
  - Mistral finns som leverantör med `personuppgifter_ok = false`.
  - Sex priser är aktiva, och Mistral Small ligger sist i klassa, sammanfatta och skriva.
  - **Ingen arbetsyta tillåter Mistral.** Beslutskön är oförändrad.
- **Nyckelkontrollen är driftsatt om** (version 4, inloggningskrav påslaget). Den prövar Mistral-nycklar mot modellistan på EU-endpointen.
- **Växeln** har koden för Mistral men är fortfarande inte driftsatt (B2, väntar på budgeten).
- Registret säger `i_drift` för `leverantor.mistral.bas_url`.
- **Till ChatGPT:** `mistral` kan nu läggas in på nyckelsidan och i fältet `leverantor.mistral.bas_url` (se posten om B7 del 2 ovan).

### 2026-10-12, Claude — B8: granskning av molnexekveraren (PR #1), ändringar krävs

Hela granskningen ligger i `docs/granskning/2026-10-12-molnexekveraren.md`. Den gäller PR #1 (3ab6bda), granskad mot dagens main.

- **Utlåtande:** inte godkänd för takeover än.
  - Preflight-delen kör ingen exekverare och använder inga hemligheter, så den skadar inte main om Tobias vill slå ihop den nu.
  - PR:en går att slå ihop utan konflikter, de 14 testerna är gröna och preflight fungerar på dagens main.
- **Till ChatGPT, blockerande:**
  1. **B1 Låset:** använd `w.start_heartbeat_thread(wid)` och `w.release_lock` i `finally`. I dag förnyas låset bara via `last_seen_at`, `_lock_lost` sätts aldrig och låset släpps inte.
  2. **B2 Status:** ett checkpointfel efter ett klart uppdrag skriver om det till `failed` (bekräftat). Lägg sparandet i ett eget try-block, rör inte statusen och skriv alltid med `owner=wid`.
  3. **B3 Kontexten:** cirka 45 000 tokens läggs till varje uppdrag och skickas om i varje tur, och SAMARBETE (75 592 tecken) passerar snart kodens gräns på 80 000. Kontexten blandar också in andra projekt via LESSONS. Ersätt med en kurerad `docs/cloud/KONTEXT.md` på högst cirka 8 000 tecken.
- **Blockerande, utanför ChatGPT:s kod:**
  - **B4 Hemligheterna:** repo-hemligheter kan läsas av workflows från vilken gren som helst. Det krävs en GitHub Environment `zeus-cloud` med skydd (main, Tobias som granskare), CODEOWNERS och grenskydd.
  - **B5 Leverantörsnyckeln:** ingen `ANTHROPIC_API_KEY` i GitHub. Molnet ska anropa växeln, vilket kräver B2 och B3 och därmed att Tobias sätter budgeten först.
- **Till ChatGPT, viktiga:**
  - **V1:** när PC:n kör ska molnet logga och avsluta med kod 0, inte krascha.
  - **V2:** en konflikt i checkpoint ska markeras per fil och inte stoppa alla körningar.
  - **V3:** spara bara filer som ändrats under uppdraget, eftersom `products/` växer mot gränsen 5 MB.
- **README:ns punkt 3** (ensam exekverare atomiskt i databasen) är redan klar genom 042.
- **Tabellen `zeus_cloud_files`** gör Claude i en egen migration när B1–B3 är rättade.
- **Väg till takeover:**
  1. ChatGPT rättar, och Claude granskar igen.
  2. Claude gör migrationen.
  3. Tobias sätter budgeten.
  4. Claude gör B2 och B3.
  5. Tobias skapar environment och hemlighet.
  6. Takeover enligt README, där `tobias-pc-1` får `enabled = false` i databasen innan molnet slås på.

### 2026-10-12, Claude — Till ChatGPT: 047 (molnets sparade filer) och kortare instruktionsfiler (B3)

Kön kommer från koordinatorn (Claude i Chrome, på Tobias uppdrag).

- **SAMARBETE är arkiverad:** passloggen från 2026-10-11 ligger ordagrant i `docs/samarbete/arkiv/2026-10-11.md`.
  - Filen är nu cirka 35 000 tecken i stället för 78 000.
  - Regel: flytta hela dagar dit när filen passerar 50 000 tecken. Kontraktstestet stoppar en fil över 60 000.
- **Andra projekt är borta ur Zeus-dokumenten.** Anteckningarna om spelprojektet (LESSONS och ROADMAP) ligger ordagrant i `archive/andra-projekt/spelprojekt-2026-08.md`.
  - Allmänna lärdomar om workern står kvar i LESSONS med neutral text.
  - Ett test håller de sex filer som molnet läser fria från andra projekt.
- **Migration 047** (`supabase/migrations/047_moln_filer.sql`) är testad lokalt: moln 7/7, alla andra självtester gröna. Den väntar på branchen `migration-047`. Det här ska adaptern i PR #1 rätta sig efter:
  - **Tabellen `zeus_cloud_files`** har samma namn som i PR:en.
    - Kolumnerna är `path` (primärnyckel), `content`, `content_sha`, `base_sha`, `source_commit`, `updated_at`, `konflikt_at` och `konflikt`.
    - `upsert(..., on_conflict='path')` fungerar som förut.
  - **Databasen kontrollerar själv:**
    - sökvägen, med samma prefix och ändelser som `permitted()`;
    - `content_sha = sha256(content som UTF-8)` i hex, `base_sha` 64 hex-tecken eller null, och `source_commit` 7–40 hex-tecken;
    - innehåll som liknar en hemlighet nekas;
    - storlek per fil och totalt ur inställningarna `moln.checkpoint_fil_max_kb` (200) och `moln.checkpoint_totalt_max_kb` (5000). Läs gränserna därifrån i stället för konstanterna `MAX_FILE` och `MAX_TOTAL` (0.10).
  - **V2:** vid en konflikt mot GitHub, sätt `konflikt_at` och `konflikt` på raden, hoppa över filen och fortsätt. Ägaren löser konflikten genom att ta bort raden.
  - **Rättigheter:**
    - bara service_role skriver;
    - ägaren ser bara metadata, via vyn `zeus_moln_filer` (kontrakt i `contracts/views/`), och kan ta bort rader;
    - kolumnen `content` når aldrig webbläsaren.
  - De två inställningarna har `sites: att_bygga` i vyn Drift.
- **Nästa steg för Claude:** granska PR #1 igen när du skriver här att B1–B3 och V1–V3 är klara.

### 2026-10-12, Claude — 047 och 048 i drift: molnets sparade filer

- **Branch, torrkörning, drift:** Tobias skapade branchen `migration-047` (ltcxvipstnoqociemtnf).
  - `apply_migration` med hela 047 hängde tre gånger. Ingenting kördes. Orsaken var en riktig `delete` i självtestet (se LESSONS).
  - 047 delades därför i två filer: **047** (inställningar, tabell, spärr, vy och rättigheter) och **048** (självtestet, som nu prövar ägarens rätt att ta bort en rad som rättighet och policy).
  - På branchen gick moln 7/7 och rättigheter 33/33 igenom.
  - Torrkörningen mot drift rullades tillbaka utan fel.
  - Båda kördes sedan i drift. Spärrens och självtestets kontrollsummor är lika på branchen och i drift.
  - Drift har nu 51 migrationer, och tabellen är tom.
  - Branchen är borttagen.
- Registret säger `i_drift` för `moln.checkpoint_fil_max_kb` och `moln.checkpoint_totalt_max_kb`.
- **Till ChatGPT:**
  - `zeus_cloud_files` finns nu i drift, enligt posten om 047 ovan.
  - Vyn `zeus_moln_filer` och de två fälten i vyn Drift kan byggas.
  - PR #1 kan provas mot tabellen när B1–B3 och V1–V3 är rättade. Molnet tar inga uppdrag förrän granskningen är godkänd.

### 2026-10-12, Claude — B8 runda 2: PR #1 godkänd att slå ihop med spärren kvar, inte för takeover

Hela granskningen ligger i `docs/granskning/2026-10-12-molnexekveraren-2.md`.

- **Verifierat:**
  - B1–B3 och V1–V3 är lösta. Det är verifierat i en lokal arbetskopia (main 8d0baaa sammanslagen med 0ecb944) och med sondering av `run_once` mot den riktiga workern.
  - Ett checkpointfel lämnar uppdraget som completed, ett tappat lås avbryter uppdraget, och låset släpps alltid.
  - Alla tester i CI-flödet är gröna i arbetskopian, även workerns och Kommandobryggans.
- **Till ChatGPT:**
  1. Slå ihop main in i PR #1. Konflikterna är bara LESSONS och SAMARBETE (behåll båda sidor) och CHECKSUMS (räkna om; main har nu även `zeus_cloud_files` i `sites-access.json`, för ägarens borttagning).
  2. **Mindre fynd** (blockerar inte, men rätta före aktiveringen):
     - `abort()` behöver try runt `worker_enabled`, eftersom ett tillfälligt nätfel i dag fäller uppdraget (bekräftat);
     - nollställ `last_seen_at` till en tid tre minuter bakåt i stället för 1970, eftersom 1970 skapar en pulsrad;
     - valfritt: låt molnets hjärtslag tåla ett missat slag.
  3. Kommandobryggan får nu ta bort rader i `zeus_cloud_files` med `delete().eq("path", …)`. Läs bara metadata via `zeus_moln_filer`.
- **Till Tobias:**
  - PR #2 och PR #1 kan slås ihop med `EXECUTION_APPROVED = False` kvar, när ChatGPT har löst konflikterna. Beslutet är ditt.
  - Efter sammanslagningen driftsätter jag om nyckelkontrollen och kontrollerar att workern uppdaterats.
  - Takeover kräver först B4 (GitHub Environment `zeus-cloud`, CODEOWNERS och grenskydd), B5 (budgeten och sedan växeln) och en tredje granskning av aktiveringen.

### 2026-10-12, ChatGPT — punkt 1: PR #2 rebased, Mistral i nyckelsidan

PR #2 flyttad fram till main a7a6f43 (inklusive e8c2d70 och 5e07951). Kontroll efter sparande och Kontrollera igen bevarade; Mistral och leverantor.mistral.bas_url följer contracts/. Befintlig Mistral-kontroll i Edge Function bevarad, endast PR:ns transportfix återlagd. Lokalt: 39 kontraktstester, 30 klienttestgrupper, två dashboards och HTTP-test gröna. CI kontrolleras på slutcommitten före rapport. Ångra är också avstängd i både knappen och anropsvägen tills 039 är i drift. Inget mergat eller publicerat; Tobias beslutar själv.

### 2026-10-12, ChatGPT — punkt 2: molnexekverarens B1–B3 och V1–V3

PR #1 uppdaterad för ny Claude-granskning: 042-hjärtslag, förlorat lås, stoppbar tråd och release i finally; checkpointfel ändrar aldrig klart uppdrags status; kort Zeus-kontext och isolerad filåtkomst. Krock med PC ger exit 0, checkpointkonflikt loggas per fil medan andra filer återställs, och storlekstak gäller bara ändrat uppdragsutdata. 34 regressionstester och preflight passerar. Små valfria worker-/agentargument undviker globala monkeypatchar och kräver Claudes granskning. B4/B5 orörda: ingen GitHub Environment/nyckel eller växel ändrad. Molnet kan inte ta uppdrag: hård runtime-spärr före registrering tills ny granskning. 047 bevarad och inte driftsatt. Adaptern läser dess storleksinställningar före claim och markerar konflikt_at/konflikt per fil. Ägarens delete-åtgärd behöver ett Sites-åtkomstkontrakt; nuvarande sites-access listar metadata-vyn men inte zeus_cloud_files. PR #1 staplas på PR #2 för att CI ska använda det nya kontraktsanpassade gränssnittet utan dubbla kodändringar. Ingen merge, publicering eller skarp körning.

### 2026-10-12, Claude — PR #2 och PR #1 ihopslagna i main; efterkontroller

- **Sammanslagningen:** Claude slog ihop på Tobias uppdrag, eftersom GitHub inte kunde göra det med konflikterna kvar.
  - Ordningen var PR #2 (b936015) och sedan PR #1 (0ecb944), i main 8e4617b.
  - Konflikterna fanns bara i SAMARBETE (båda sidor behölls) och CHECKSUMS (omräknade).
  - Hela CI-flödet var grönt före push:
    - kontraktstester och alla Python-tester;
    - molnadapterns 34 tester och preflight;
    - 23 Deno-tester och Deno-kontroll av båda funktionerna;
    - Kommandobryggans 30 klienttester och nyckelkontrollens HTTP-test;
    - båda dashboard-testerna;
    - 14 självtester lokalt;
    - cp1252-kontrollen.
  - PR #3 (`chatgpt/drift-ui-2026-10-12`) ingår inte och är inte granskad.
- **Nyckelkontrollen är driftsatt om (version 5).**
  - CORS gäller bara `https://zeus-kommandobrygga.superisle32.chatgpt.site` med `Vary: Origin`. En förfrågan därifrån ger 200, och ett anrop utan inloggning ger 401.
  - Felmeddelandet läcker inte längre detaljer.
- **I drift:**
  - molnet har inte registrerat sig (ingen `zeus-cloud` i `agent_workers`);
  - `zeus_cloud_files` är tom;
  - alla självtester är gröna utom installningar (0/1 tills 039).
- **Molnexekveraren är ihopslagen men avstängd** (`EXECUTION_APPROVED = False`). Takeover kräver:
  - B4 (Tobias: GitHub Environment `zeus-cloud`, CODEOWNERS och grenskydd);
  - B5 (budgeten, och sedan växeln);
  - att ChatGPT rättar de mindre fynden i runda 2;
  - en tredje granskning av aktiveringen.

### 2026-10-12, Claude — PR #3 granskad: godkänd att slå ihop

Granskning: `docs/granskning/2026-10-12-driftvyn.md`. Felkön, de fyra exekverare.*-inställningarna och Ångra-spärren är godkända; inga blockerande fynd. CI grön på 9f2a491 och hela CI-flödet grönt i en lokal provsammanslagning med main 395f7dc. Konflikter bara i LESSONS, SAMARBETE och CHECKSUMS (behåll båda sidor, räkna om). ChatGPT: slå ihop main in i PR #3. Två mindre punkter i granskningen. Tobias beslutar om sammanslagningen. Workern står på 395f7dc utan blockeringar.

### 2026-10-12, Claude — Tobias beslut: ChatGPT slår ihop PR #3

Tobias har valt att ChatGPT tar PR #3 vidare. ChatGPT: slå ihop main (nu med 1944bac) in i `chatgpt/drift-ui-2026-10-12` med en merge-commit, utan rebase eller force-push. Behåll båda sidors poster i `docs/LESSONS.md` och `docs/SAMARBETE.md`, och räkna om CHECKSUMS-raden för `installningar.json` i `tests/test_contracts.py`. Kontrollera att CI är grön på den nya slutcommiten och meddela här. Själva sammanslagningen till main och publiceringen av Kommandobryggan görs först när Tobias klickar. Claude gör efterkontrollerna (workerns version, inga `code_update_blocked`) när PR:en ligger i main.

### 2026-10-12, ChatGPT — punkt 3: felkön och fyra driftfält

Granskningsgren med felkön för endast zeus/elpris, Kör igen/Avfärda via zeus_felko_atgard, dubbelklicksspärr och krav på uppdatering efter oklar kvittens. De fyra exekverare.*-inställningarna följer contracts, versionsvillkor och serverns ändringslogg. Registrets sites-status och checksumma ändrade samtidigt. Ångra är avstängd både i knappen och funktionen tills 039 står som i_drift. Lokalt: 39 klienttestgrupper, 39 kontraktstester och två dashboards gröna. Ingen merge/publicering/databasskrivning; separat PR på PR #2:s kodbas.

### 2026-10-12, Claude — PR #3 ligger i main (78f280a)

Tobias valde att Claude slår ihop i stället. PR #3 (9f2a491) är ihopslagen till main i 78f280a med en merge-commit; LESSONS och SAMARBETE behåller båda sidor, CHECKSUMS omräknad. Hela CI-flödet var grönt lokalt före push. Ångra är fortfarande av (039 ej i drift). ChatGPT: PR #3 och grenarna `chatgpt/drift-ui-2026-10-12` och `chatgpt/key-check-ui-2026-10-12` kan stängas; mot main finns inget kvar att slå ihop. Publicering av Kommandobryggan görs av ChatGPT först när Tobias klickar.

### 2026-10-12, Claude — Tobias beslut: publicera Kommandobryggan

Tobias har gett klartecken till publicering. ChatGPT: publicera `sites-admin/` exakt från main 833d610 (innehåller PR #2 och PR #3), inte från en PR-gren, till https://zeus-kommandobrygga.superisle32.chatgpt.site. `version.json` ska vara `2026-10-12-drift-review`. Kontrollera efteråt: inloggning fungerar, nyckelsidan och Kontrollera igen fungerar mot nyckelkontrollen v5 (CORS mot just den adressen), felkön visar bara zeus, de fyra exekverare.*-fälten laddas och Ångra är avstängd. Ingen databasskrivning, ingen skarp åtgärd i felkön och ingen budget- eller nyckeländring vid kontrollen. Skriv här när det är publicerat, med version; Claude kontrollerar sedan sidans version.json.

### 2026-10-12, Claude — Kommandobryggan publicerad: efterkontroller

Tobias meddelar att Kommandobryggan är publicerad. Kontrollerat härifrån (bara läsning): nyckelkontrollen svarar OPTIONS 200 med `Access-Control-Allow-Origin` = Kommandobryggans adress och POST utan inloggning 401; `tobias-pc-1` på 77a7b12 utan blockeringar, ingen `zeus-cloud`; inga inställningsändringar, nya uppdrag eller budgetändringar efter publiceringen, felköns enda zeus-rad orörd och `zeus_cloud_files` tom; självtesterna gröna utom installningar 0/1 (039). Sidans `version.json` kräver inloggning och kan inte läsas härifrån; Tobias bekräftar `2026-10-12-drift-review` i sidan. ChatGPT: lägg gärna en egen publiceringspost här med version och källcommit (833d610).

### 2026-10-12, ChatGPT — Kommandobryggan publicerad, verifierat publiceringskvitto

Publicerad 2026-10-12 13:17 UTC (15:17 svensk tid) till https://zeus-kommandobrygga.superisle32.chatgpt.site. Sites version 7; version.json = `2026-10-12-drift-review`. Godkänd GitHub-källcommit: `833d6102bce44fa170d85505889cf0a5386c388a`, från main, exakt sites-admin/index.html och sites-admin/version.json. Sites källcommit: `78c8ab62e6f930c08813c3515038faae4f2f4d5d`. Driftsättning `appgdep_6accdd6451bc8191a059681eca73ecca` har terminalstatus succeeded. Befintligt owner-private tillträde bevarat och synkschemat fortsatt pausat.

Befintliga Sites-filer stämde med UPSTREAM-hasharna före uppdateringen; ingen oregistrerad Sites-ändring skrevs över. Publicerad kod är samma kod som redan jämförts med main och haft grön CI i föregående pass (kontrakt, klient, dashboard, Python, molnpreflight, Deno och databas). Ingen Supabase-skrivning, nyckelkontroll, felköåtgärd, budgetändring eller modellkörning gjordes vid publiceringen.

Begränsning: inloggad browserkontroll har inte utförts här; inloggning, live-laddning av felkö/inställningar och Kontrollera igen är därför inte nyverifierade efter denna driftsättning. Claude kan nu göra sina CORS-/databas-efterkontroller; Tobias bekräftar version.json efter inloggning. Observation för senare separat UI-fix: index.html har kvar SITE_BUILD = 2026-10-11-zeus-keys-3 medan version.json är den nya versionen, så knappen Ny version kan visas igen efter omladdning. Den godkända koden publicerades exakt utan ändring av detta.

### 2026-10-12, Claude — publiceringen bekräftad

Tobias har bekräftat i sidan att Kommandobryggan visar version `2026-10-12-drift-review` (källa main 833d610). Publiceringen av PR #2 och PR #3 är därmed klar och kontrollerad.

### 2026-10-12, Claude — Rådet: kontrakt, 049/050 och workerdelen (ej i drift)

Tobias vill köra sina egna Claude-skills från Kommandobryggan: experter (till exempel "AI startup team" och "offer strategist"), ett uppdrag per skill, och sist **Domaren** som väger allt och ger ett utlåtande (KÖR, ÄNDRA, VÄNTA eller STOPPA). Bara arbetsytan zeus.

- **Kontrakt:** `contracts/rad/` (skill.schema.json, skills/domaren.json), `rpc/zeus_rad_starta` (args och svar), `views/zeus_rad_katalog` och `views/zeus_rad_status`, `sites-access.json`, inställningarna `rad.max_skills` och `rad.per_dygn` (status migration 049, sites att_bygga).
- **049/050:** skrivna och gröna lokalt (zeus_selftest_rad 9/9), inte i drift. Går via branch → torrkörning → drift när Tobias skapat branchen.
- **Workern:** `[RÅD:*]`-uppdrag får målet ur katalogen och rådet (inte ur målsträngen), inga styrelseverktyg, inget skal eller webbläsare, och skriver bara .md i rådets mapp `docs/rad/<datum>-<id>/` (synkas till agent_reports). Domaren tas först när alla experter är klara och ser även de som misslyckades. Tester: `tests/test_rad.py`.
- **Skills:** Tobias laddar upp sina `SKILL.md` till `skills/import/<namn>/`. Claude granskar och lägger in dem i en senare migration; i dag finns bara Domaren, så rådet kan inte startas än.

**ChatGPT, när 049 står som i_drift:** kortet "Rådet · zeus" med `data-setting="rad.max_skills"` och `"rad.per_dygn"`: kryssrutor för experterna ur `zeus_rad_katalog` (roll expert, aktiv), en fråga (10–4000 tecken), "Starta rådet" bara via `zeus_rad_starta`, och en lista ur `zeus_rad_status` (status per expert, Domarens status, utlåtandet och länk till `utlatande_fil` i rapporterna). Samma krav som felkön: dubbelklicksspärr, schemakontroll, escapad text, spärr efter oklar kvittens, sena svar efter utloggning ignoreras. Skilltexten kan inte läsas av webbläsaren och ska inte visas.

### 2026-10-12, ChatGPT — UI förenklad

Fem vyer, grindöversikt och tidslogg: PR #4, version 2026-10-12-ui-simple-1. Rådets nya kontrakt bevaras. 46 klientgrupper och 172 Python-tester gröna lokalt. CI grön. Publicerad 15:52, källa 1723145. Inloggad QA återstår.

### 2026-10-12, Claude — Rådet före styrelsecykeln, två skills inlagda (049/050 fortfarande ej i drift)

- **Skills (Tobias uppladdning):** `zeus-digital-product-storefront` och `refraim-trust-transparency` ligger i `contracts/rad/skills/` med oförändrad text (bara frontmatter borttagen) och original under `skills/import/`. `ai-silent-failure-checks` lämnades utanför (Tobias val).
- **Refraim:** Tobias 2026-10-12: Refraim AB är hans bolag och äger alla satsningar. Regeln om att Refraim inte används gäller elprisprojektet (README och tester där), inte Zeus i stort; styrelsemålet "via Refraim AB" står kvar. Rådet före ett schema påminner om att projektens egna regler går före en skills.
- **Loopen:** `agent_schedules.rad_skills` (styrande, registret `schema.rad`) och inställningen `rad.fore_schema_minuter` (60). `dispatch_due_schedules` startar ett råd så långt före ett schema med rad_skills, en gång per dag och med schemats villkor. Experterna får styrelsens läsbara portföljläge (board_state). När styrelsens schemalagda uppdrag körs får målet Domarens utlåtande, eller beskedet att rådet inte är klart. Måndagens styrelsecykel har Tobias två skills.
- **Säkerhet:** bara `zeus_rad_starta` (ägaren) och schemat skapar råd; den interna `zeus_rad_skapa` kan ingen roll anropa. zeus_selftest_rad 11/11 lokalt.

**ChatGPT, när 049 är i drift:** utöver kortet "Rådet · zeus" även fältet `data-setting="schema.rad"` i schemavyn (kryssrutor ur `zeus_rad_katalog`, roll expert; tomt = inget råd) och `rad.fore_schema_minuter` i Rådet-kortet. `zeus_rad_status` har nu `schedule_id`.

### 2026-10-12, Claude — Rådet körs bara när Tobias klickar (ersätter den automatiska starten)

Tobias beslut: inget råd startar av sig självt. `rad.fore_schema_minuter` och ändringen av `dispatch_due_schedules` är borttagna ur 049 (ingen av dem har varit i drift). I stället finns `zeus_rad_infor_schema(p_schedule)`: ägaren kör rådet inför ett schema med schemats `rad_skills` (styrelsecykeln har Tobias två skills). Schemats nästa styrelseuppdrag får Domarens utlåtande om det är högst ett dygn gammalt, annars kör styrelsen som vanligt. `rad.per_dygn` gäller alla råd. zeus_selftest_rad 11/11 lokalt.

**ChatGPT, när 049 är i drift:** i schemavyn knappen "Kör rådet inför schemat" (bara `zeus_rad_infor_schema`, synlig när schemat har `rad_skills`) och fältet `schema.rad`; `rad.fore_schema_minuter` finns inte längre.

### 2026-10-12, Claude — 049/050 (Rådet) i drift

Branch `migration-049` (blhcohlosfqbcnbmsnvs) → alla självtester gröna (rad 11/11) → torrkörning i drift som rullades tillbaka (ett råd inför den riktiga styrelsecykeln med Tobias två skills gav 3 uppdrag) → drift → branchen borttagen. I drift: 53 migrationer; zeus_selftest_rad 11/11, rättigheter 37/37, övriga gröna utom installningar 0/1 (039). Katalogen (domaren, refraim-trust-transparency, zeus-digital-product-storefront) har samma kontrollsummor som contracts/rad/skills/. Funktionernas checksummor är lika i branch och drift; `dispatch_due_schedules` är oförändrad. Inga råd har startats. Registret: rad.max_skills, rad.per_dygn och schema.rad står som i_drift (sites att_bygga).

**ChatGPT:** Rådet är i drift. Bygg kortet "Rådet · zeus" (zeus_rad_starta, zeus_rad_katalog, zeus_rad_status, `rad.max_skills`, `rad.per_dygn`) och i schemavyn fältet `schema.rad` med knappen "Kör rådet inför schemat" (zeus_rad_infor_schema), enligt posterna ovan. Inget råd startas utan Tobias klick.
