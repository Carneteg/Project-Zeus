# Samarbete: så bygger vi Zeus

*Beslutat av ägaren 2026-10-11. Läs hela filen i början av varje pass.
Skriv din passanteckning längst ned innan du avslutar.*


## Kommandobryggan från 2026-10-18 (Tobias)

Kommandobryggan körs fristående på Vercel från main: `https://project-zeus-sites-admin.vercel.app`. **Claude äger `sites-admin/`**, alltså gränssnittet och dess tester. ChatGPT äger molnadaptern (`cloud_runtime.py`, `cloud/`, molnflödena), granskar och ger råd. Ändringar i den andras område går som PR (OVERLAMNING.md, regel 3). Tobias bekräftade Vercel-adressen 2026-10-18; Sites-kopian är avvecklad och inget mer publiceras dit.

## Överlämningar från 2026-10-18 (Tobias)

Öppna punkter mellan Claude och ChatGPT står i [OVERLAMNING.md](OVERLAMNING.md). Läs den i början av varje pass och efter varje push. Den har fem regler:
1. Det som körs är det som ligger på main. Kommandobryggan publiceras bara från main.
2. Överlämningar skrivs i OVERLAMNING.md.
3. Ändringar i den andras område går via PR och granskas av den som äger området.
4. Driftstatus kontrolleras före "klart".
5. main är skyddad sedan 2026-10-18. Allt går via PR med fyra gröna kontroller, och granskningen skrivs i OVERLAMNING.md.

## Styrdokument från 2026-10-19 (Tobias)

Läget för Zeus kapaciteter står i [KAPACITETSREGISTER.md](KAPACITETSREGISTER.md), med nivåerna beskrivet, kodat, testat lokalt, i drift och verifierat i drift. Förbättringsprogrammet BO-ZEUS-00–08 och dess status står i [build-orders/INDEX.md](build-orders/INDEX.md). Ordet "klar" används aldrig utan nivå.

## Research (underlag, inget mandat)

- [TikTok, paket 1 (2026-10-18)](research/2026-10-18-tiktok.md): ChatGPT:s fynd från Tobias gillade videor, jämförda med Zeus. Fynden är Paperclip, Superpowers, Glasser, en innehållsstudio, LinkedIn och Jarvis. Inget är installerat eller köpt; förslagen väntar på Tobias beslut.
- [TikTok, paket 2 (2026-10-18)](research/2026-10-18-tiktok-paket-2.md): hela Gillar-listan (636 poster) från ChatGPT, jämförd med Zeus. Spåren är n8n-mönster, OpusClip, designreferens före kod, Tango, mobilappar, rapportering, minne och media. Inget är installerat; de bästa spåren är återbruk av eget innehåll och designreferens före kod.
- [TikTok, paket 2, bilaga: länkregister (2026-10-18)](research/2026-10-18-tiktok-paket-2-register.md): 179 poster som kan ha nytta för teknik, rapporter eller innehåll, avdubblerade mot paket 1 och 2. Varje post har en status: researchkö, låg prioritet, täcks redan, ej relevant eller oklart. Det är en researchkö, inte ett mandat.
- [TikTok, paket 3: fördjupning (2026-10-18)](research/2026-10-18-tiktok-paket-3.md): verktyg som ChatGPT identifierat i videobilden. Första kandidaten är TestSprite för oberoende acceptanstester. Den jämförs först med en egen Playwright-resa. Rocket, Emergent, TopoExport och Ardor.cloud bedöms som ingen åtgärd eller överlapp.
  Kompletteringen fördjupar de 128 oklara posterna. Den rangordnar röst till idékort först och rapportmall med åtgärd och ansvar som tvåa; flerkanalsdistribution och bildvarianter är villkorade.

## Styrande uppdrag från 2026-10-12 kl. 16:12 — version 1.2

Läs [ZEUS-UPPDRAG.md](ZEUS-UPPDRAG.md) före arbete. Tobias har gjort Zeus till ett leveranssystem för sina beställningar. Modellväxeln prioriteras; rådet utvärderar och Tobias godkänner före bygge. Egen bevakning, idéjakt och initiativ ska upphöra. Noten gäller före äldre instruktioner där de krockar.

**Genomförandegodkännande 2026-10-12 kl. 16:54:** B1–B12 är godkända. Godkänd betyder inte genomförd. Databasändringar som tar bort eller skriver över data (DROP, DELETE, TRUNCATE, UPDATE utan WHERE) kräver först exakt SQL, test på Supabase-branch, torrkörning och därefter Tobias uttryckliga produktionsgodkännande. Befintlig Claude/ChatGPT-ansvarsfördelning gäller. Se ZEUS-UPPDRAG v1.2.

## Tidigare ordning (endast där förenlig med uppdrag v1.2): spec v4, avsnitt 0 (Tobias 2026-10-11)

Avsnitt 0 gäller före avsnitt 1–17 och äldre roller/passanteckningar i denna fil. Claude Code bygger och äger växeln som Supabase Edge Function i zxxxmxrhvhxpvgqebqhb, Vault och contracts/. ChatGPT äger enbart Sites-gränssnittet: nyckelsidan, vyn Växeln och projektvyn. Sites skriver nyckeln via RPC och läser aldrig värdet; ingen service_role i Sites.

Första versionen gäller bara arbetsytan zeus (inklusive elpris). Andra arbetsytor införs först efter 14 dagars fungerande drift. Jev, svarscache, inlärd routning, röststyrning, projektmallar, automatiskt godkännande och AI-jobb-till-kod är pausade. Fast routning ändras av Tobias; 10 provuppgifter med facit per använd klass körs vid prompt-/routningsändring.

Claude äger SQL-migrationer och JSON-scheman i contracts/; Sites anpassas först när dessa finns. Kontraktsändringar kräver samtidiga teständringar och GitHub Actions testar båda sidor vid varje push. Databasmigrationer testas på Supabase-branch före drift. Exekveraren behöver förnyat lås, idempotenta sidoeffekter och felkö efter tre försök. Läsning av externt innehåll separeras från publicerings-/betalningsverktyg. Extern påverkan kräver beslutskö eller ägargodkänd regel. Hemligheter får aldrig hamna i promptar.

## Roller

| Vem | Ansvar | Rör inte |
|---|---|---|
| **Ägaren (Tobias)** | Godkänner. Allt som binder Refraim AB, rör pengar eller lämnar maskinen kräver ägarens klick i beslutskön. | — |
| **Board OS** | Föreslår: projekt, uppdrag, köp och prioriteringar. Arbetar inom taken. | Godkänner aldrig sina egna förslag (databasen vägrar). |
| **ChatGPT** | Molnadaptern (`cloud_runtime.py`, `cloud/`, molnflödena) och granskning/råd. Adminytan ägdes av ChatGPT till 2026-10-18. | Migrationer, worker-/agentkod och `sites-admin/` utan att Claude granskar. |
| **Claude** | Kod, tester, migrationer och kontrakt: `worker_v1_2.py`, `desktop_agent_v1_2.py`, `safety_v2.py`, `supabase/migrations/`, `contracts/`, `products/`, `tests/`, och sedan 2026-10-18 **Kommandobryggan** (`sites-admin/`, Vercel). Granskar ändringar som rör kontrollplanet. | Molnadapterns drift utan ChatGPT:s granskning. |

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
   500 kr per månad för hela Zeus, 10 aktiva projekt, 12 uppdrag per dygn från styrelsen,
   att styrelsen inte kan godkänna sina egna förslag och att verifierad
   intäkt kräver en namngiven källa. Ingen sida och ingen agent får flytta en
   spärr till sidlogik eller kod.
6. **Uppdrag hämtas bara via `claim_next_task`.** Molnagenten tar uppdrag med
   samma RPC som workern, rapporterar `capabilities` i `agent_workers` och
   följer nödstoppet mellan varje steg.

## Passlogg

Äldre poster ligger i `docs/samarbete/arkiv/` (en fil per dag, 2026-10-11 till 2026-10-18). Regel: när filen passerar 50 000 tecken flyttas hela dagar dit, ordagrant och äldst först. Kontraktstestet stoppar en fil över 60 000 tecken.

### 2026-10-19, ChatGPT — granskning av Claudes molnrättelser

Tobias bad ChatGPT följa Claudes anvisningar. PR #32 granskad och workflowen rättad: servernyckeln enbart i runtime-steget; importprovet inkluderar riktig worker. Låst hashinstallation och pip check i ren CPython 3.12-miljö utan Playwright, workerimport utan nycklar och 41/41 molntester verifierade. Granskningen står i OVERLAMNING.md. Parallella PR #31 och #11 stängda till förmån för #32. PR #29 uppdaterades samtidigt av Claude och inväntar slut-CI; tidigare nekad merge var mot föregående head. Ingen molnkörning, filomkörning eller takeover aktiverad i detta pass.

### 2026-10-19, Claude — Kommandobryggans UX-omgörning (etapp 1–4), leveransstatus

Uppdrag från Tobias via ChatGPT: UX-rapporten och gap-analysen. Rapport och plan finns i [ux/KOMMANDOBRYGGAN-2026-10-19.md](ux/KOMMANDOBRYGGAN-2026-10-19.md). Grenen `claude/kommandobrygga-ux` innehåller #37 och #38.

- **Implementerat och testat lokalt:**
  - De fem P0-punkterna:
    - blockerat visas aldrig som aktivt;
    - en gemensam beslutssammanfattning;
    - filknappen;
    - budgeten citeras ordagrant, motsägelser flaggas och fälten börjar tomma;
    - "Analys klar – komplettering behövs".
  - Idésidan med flikar och stegvis godkännande ("Godkänn version N · max X kr").
  - Alla sidor i samma visuella system och på samma språk (Styrelsen, Expertgranskningar, Köragent).
  - Kostnader med två decimaler och "kvar av taket".
  - Drift med tre separata signaler.
  - Inställningar med Kontrollera i stället för Ersätt.
  - Arkiv med sökning.
  - Tester: klienttester, 7 webbläsarresor, 471 Python-tester, selftest för 122, kontrast och tangentbord.
- **Publicerat:** ingenting. Kommandobryggan publiceras från main efter merge. 122 och 123 är inte i drift. 122 kräver Tobias uttryckliga produktionsgodkännande, eftersom den lägger till radering.
- **Kvar:**
  - Separat formulär för nytt uppdrag.
  - Arkivgruppering under ursprungsidén.
  - Mål, milstolpe och hinder i projektdetaljen.
  - Menyikoner.
  - Gap 4–11 enligt planen; den beroendeordnade planen står i dokumentet.
- **Inte gjort, och ska inte göras utan beslut:** molnaktivering, budget- eller mandatändring, produktions-SQL och radering.

### 2026-10-19, Claude — målbilden "affärsfabrik" och utförandelägen

Tobias tillägg till målbilden, med mognad kontrollerad mot koden, datakontrakten som saknas och byggordningen: [plan/AFFARSFABRIK-2026-10-19.md](plan/AFFARSFABRIK-2026-10-19.md).

**Gjort på grenen och testat lokalt:**
- Systemkartan (123, inte i drift) har ett obligatoriskt förslag på utförandeläge per komponent: automatiskt, manuellt med motivering, eller blockerat.
- Kommandobryggan visar andelarna.
- Projektet visas aldrig som självständigt så länge något är manuellt eller blockerat.

**Nästa förslag (inte byggt):** 124 med arbetsmoment och ägarens utförandebeslut, kvittens med verifiering och tid samt automationströskel. Därefter molnmotorn och den första affärsmallen, digital nedladdning.

Inget i drift har ändrats.

### 2026-10-19, Claude — 122 i drift, 123 kvar

- ChatGPT/Codex installerade 122 i produktion med `apply_migration` (`ide_agarbeslut_122`, version 20261019070605) efter torrkörning med 9/9 ok och Tobias uttryckliga ja. Claudes försök via Supabase-verktyget fastnade i dess bekräftelsesteg och nådde aldrig databasen.
- Claude har oberoende kontrollerat, bara med läsning:
  - den lagrade SQL-texten har samma sha256 som filen på main;
  - självtesten ger 3/3 och 6/6;
  - säkerhetsrapporten innehåller inga nya typer av fynd. De tre nya ägarfunktionerna syns i den befintliga varningen om SECURITY DEFINER, men de prövar `is_admin()`.
- `STATUS.json`, INDEX, BO-ZEUS-01/02 och kapacitetsregistret är uppdaterade. Ingen gate har höjts.
- **123 i drift:** Claude torrkörde 123 i produktion med `apply_migration`. Skriptet avslutades med ett avsiktligt fel, så allt rullades tillbaka och ingen migration registrerades. Resultatet var 4/4 ok. Efter Tobias ja installerades den exakta filen som `systemkarta_123`. Den lagrade SQL-texten har samma sha256 som filen på main, och självtesten ger 4/4, 3/3 och 6/6. Säkerhetsrapporten fick en rad till i samma varning (`zeus_systemkarta_rita_om`, som prövar `is_admin()`).

### 2026-10-19, Claude — BO-ZEUS-01: leveranssteg (124), testat lokalt

Uppdrag från Tobias: datakontraktet för 124 i en separat PR. PR:en innehåller bara kod och tester. Inget installeras i produktion, och inga budgetar eller mandat ändras.

- **Byggt:**
  - leveranssteg med tre utförandelägen;
  - beroenden och uppdrag som väntar på steg;
  - versionerade ägarbeslut som bara ägaren fattar, där manuellt godkänt arbete kräver instruktion;
  - kvittens som räknas som ägartid, och verifiering;
  - tidssummor per projekt och portfölj;
  - automationsförslag över tröskeln;
  - agentens verktyg `leveranssteg_foresla`;
  - vyn i Kommandobryggan.
- **Avvikelser från förslaget** står i [BO-ZEUS-01](build-orders/BO-ZEUS-01.md). Den största är att besluten loggas i lägeshistoriken i stället för i mandatreglernas beslutslogg.
- **Tester:**
  - självtestet ger 6/6, och mutationsprov visar att det fallerar när en spärr tas bort;
  - klienttestet och en ny webbläsarresa är gröna;
  - alla Python-tester är gröna.
- **Kvar:** BO-02:s riktiga ägarbeslutsprov i produktion. Tobias har sett att fyra idéer visas som blockerade och att knapparna finns, men har inte fattat något beslut.
- **Rättat efter Codex-granskningen (samma PR, inte i drift):**
  - återkommande steg får nästa period genom ett idempotent flöde, och kvitton per period står kvar;
  - faktisk tid räknas oavsett vilket läge steget har i dag;
  - agentens förslag efter ägarens beslut är separata tills ägaren antar dem, och besluten kräver stegets aktuella version;
  - automatiska steg kopplas av ägaren eller workern, bara till projektuppdrag i samma projekt, och verifieras när uppdraget är slutfört.
  
  Självtestet ger 8/8. Mutationsprov för varje rättelse fångas, och 9 webbläsarresor är gröna.

### 2026-10-19, Claude — ny regel: mergade migrationer installeras utan nytt ja

Tobias beslut: när han har mergat en migration som inte tar bort eller skriver över data, och CI är grön, får Claude eller Codex installera den i produktion utan att fråga igen. Villkoren står i [ZEUS-UPPDRAG](ZEUS-UPPDRAG.md), under "Driftsättning av mergade migrationer":
- torrkörning i produktion som rullas tillbaka;
- installation av exakt filen;
- kontroll av sha256 för den lagrade SQL-texten;
- självtester och säkerhetsrapport;
- bara en installerar åt gången;
- rapport och en PR som uppdaterar `STATUS.json`.

Destruktiv SQL, budget, mandat, molnaktivering och merge till main kräver Tobias som förut.

### 2026-10-19, Claude — 124 i drift, oberoende kontroll

- Codex installerade 124 (`leveranssteg_124`, version 20261019082522) efter torrkörning med 8/8 och Tobias uttryckliga godkännande.
- Claude kontrollerade oberoende, bara med läsning:
  - den lagrade SQL-texten har samma sha256 som filen på main;
  - självtesten för leveranssteg, systemkarta, ägarbeslut, idé från fil och uppdragsberoenden är alla gröna.
- Säkerhetsrapporten visar 69 inloggat anropbara SECURITY DEFINER-funktioner, mot 60 tidigare.
  - Sex av de nio nya prövar ägaren eller workern.
  - Tre läshjälpare (`redo`, `agarbeslutat`, `periodens_uppdrag`) saknar egen vakt. Föreslagen rättelse är 125, som gör dem till SECURITY INVOKER. Den är inte byggd.
- BO-01 och BO-02 är inte verifierade i drift.

### 2026-10-19, Claude — 125: läshjälparna från 124 som SECURITY INVOKER (inte i drift)

Codex beställde rättelsen. PR:en är separat, från main `b219dad`, och ändrar varken behörigheter, regler eller autonomi.
- `redo`, `agarbeslutat` och `periodens_uppdrag` körs nu med anroparens rättigheter, så tabellernas RLS gäller. Kropparna är oförändrade.
- service_role saknar tabellrättigheter sedan 124 och skulle få permission denied. Dess direkta anropsrätt till de tre dras därför in. Ingen klient anropar dem direkt.
- Workerns riktiga vägar är SECURITY DEFINER och läser som förut: foresla, koppla_uppdrag och verifiera.
- **Självtestet `zeus_selftest_leveranssteg_invoker` ger 6/6.** Det byter roll och prövar:
  - att ägaren får rätta svar direkt och i vyerna;
  - att service_role klarar foresla och koppla_uppdrag men inte direkta anrop;
  - att en annan inloggad användare får samma svar som för ett okänt steg och tomma vyer;
  - att anonym nekas;
  - att verifiera fortfarande avblockerar nästa steg.
- **Mutationsprov:** med SECURITY DEFINER tillbaka fångas felet, och en annan användare kan då skilja ett riktigt steg från ett okänt. Läckan var alltså verklig. Med service_roles anropsrätt tillbaka fångas också det.
- **Övriga tester:** alla självtester är gröna, bland annat leveranssteg 8/8 och rättigheter 72/72, och Python ger 487 OK.
- `STATUS.json` listar 125 under `ej_i_drift`. Ingen produktionsinstallation har gjorts.

### 2026-10-19, Claude — 125 i drift, oberoende kontroll

- Claude mergade #45 (e1bc32a) efter Tobias "kör", innan Codex hade granskat. Codex granskade efteråt (review 5570224885, samma blob `dc1f838d`). Codex torrkörde med 6/6 och 8/8 och installerade sedan `leveranssteg_lasare_invoker_125` (version 20261019102938).
- **Claudes oberoende läskontroll:**
  - den lagrade SQL-texten har samma sha256 som filen (`35d79a71…7147`);
  - de tre hjälparna har `prosecdef = false`;
  - service_role och anon saknar anropsrätt, medan authenticated har den;
  - självtesten ger 6/6, 8/8, 72/72, 2/2, 4/4 och 4/4;
  - inga testrader finns kvar.
- Säkerhetsrapporten visar 66 inloggat anropbara SECURITY DEFINER-funktioner, mot 69. De fyra INFO-fynden om RLS utan policy och det avstängda skyddet mot läckta lösenord kvarstår som förut.
- BO-01 och BO-02 är fortfarande inte verifierade i drift, eftersom ett riktigt projekt och ett riktigt ägarbeslut saknas. #44 är fortsatt blockerad.

### 2026-10-19, Claude — 130: workern kopplar och verifierar automatiska leveranssteg (inte i drift)

Ägaren sa "gör det" till BO-01:s nästa steg. Codex granskade den första versionen och hittade blockerande risker. Den gamla funktionen `zeus_leveranssteg_uppdrag_klart` satte status direkt och gick förbi `verifiera`, så den har tagits bort.
- **En enda verifieringsväg:**
  - `zeus_leveranssteg_verifiera_vantande(task)` är bara för service_role. Den låter varje slutfört, kopplat automatiskt steg i aktuell period gå genom `zeus_leveranssteg_verifiera`.
  - `verifiera` har fått två spärrar för automatiska steg som gäller ägaren och workern lika. Föregångarna ska vara klara, och kopplingens lägesversion ska vara ägarens aktuella.
- **Kopplingen:** `koppla_uppdrag` sparar `lage_version`. En koppling från ett äldre beslut får ersättas av ett nytt uppdrag, men samma uppdrag får inte kopplas om.
- **Återförsök:** `zeus_leveranssteg_verifieringar` sparar antal försök, senaste fel och nästa försök (1, 2, 4 … högst 60 minuter).
  - Workern anropar direkt efter `completed` och sedan var femte minut före varje hämtning av ett nytt uppdrag. Ett fel i workern förlorar därför ingenting.
  - Ett nytt fel loggas en gång i `agent_events`.
- **Självtest 7/7:**
  - koppling bara till automatiska steg;
  - inget blir klart utan verifiering;
  - en väntande föregångare ger ett sparat återförsök, och steget blir klart när föregångaren är klar;
  - verifieringen sker en gång och avblockerar `vantar_pa_steg`;
  - ett läge som ändrats till manuellt och en ny period verifieras inte med det gamla uppdraget;
  - ett inaktuellt ägarbeslut nekas för både workern och ägaren;
  - rättigheterna.
- **Mutationsprov:** se PR #51.
- **Övriga tester:** alla självtester är gröna, bland annat 124 8/8 och 125 6/6.
- `STATUS.json` listar 130 under `ej_i_drift`. Ingen produktionsinstallation har gjorts.
### 2026-10-19, Claude — PR C: cachetokens (129), stabil promptbörjan och regelklassning (inte i drift)

Tobias sa "kör PR C" (växelplanen del 3a–3c). Arbetet ligger på en egen gren från main `e1bc32a`.
- **3a, mät först (migration 129):**
  - `zeus_vaxel_log.cache_las_tokens` och `cache_skriv_tokens` är nya, och `zeus_vaxel_update_guard` låser dem på avslutade rader.
  - Vyn `zeus_vaxel_cache` visar andelen indata från cachen per dag, klass och modell.
  - Växeln skriver kolumnerna med `cacheFields(usage)`, och det gäller också för OpenAI-vägens `cached_tokens`.
- **3b, stabil början på prompten (`desktop_agent_v1_2.py`):**
  - Målet ligger i ett eget block med `cache_control` före historik, tillstånd och datum.
  - `history_window` flyttar historiken i block om 8, så att början är byte-identisk de flesta steg.
- **3c, regelklassning (`task_klass`):** ett mål som börjar med "Sammanfatta", "Summera" eller "Gör en sammanfattning" får klassen `sammanfatta`. Dess routning börjar med flash-lite.
  - `skriva` och `koda-liten` väljs inte med regel, eftersom deras routning i drift börjar med Sonnet och skulle höja kostnaden.
  - En uttrycklig `[KLASS:x]` vinner som förut.
- **Tester:**
  - `zeus_selftest_vaxel_cache` ger 3/3, och mutationsprovet fångar en gammal spärr.
  - Deno-testerna för växeln ger 31/31, och `deno check` går igenom.
  - Python ger 490 OK och 1 överhoppat, med det nya `tests/test_prompt_cache.py`. Molntesterna och klienttesterna är gröna.
- **Driftsättning efter merge:**
  - 129 installeras enligt rutinen.
  - Växeln driftsätts med `deploy_edge_function`. Tills dess skriver den gamla växeln inga cachetokens, vilket inte gör något, eftersom kolumnerna tillåter null.
  - Workern hämtar koden från main.
- **Uppföljning efter en vecka:** följ andelen från cachen i `zeus_vaxel_cache`. Målet är över 50 % för research.

### 2026-10-19, Claude — BO-ZEUS-02 punkt 4: tak per idé och rond (128, inte i drift)

### 2026-10-19, Claude — 132: The boards ÄNDRA startar nästa idérond automatiskt (inte i drift)

Tobias svarade "Ja, automatiskt".
- **Workern:** när ett Board-uppdrag för en idé är slutfört anropar workern `zeus_ide_auto_rond(task)`, som bara service_role får köra.
  - Är The boards senaste utlåtande ÄNDRA och finns ronder kvar under `ide.max_ronder` startar nästa rond.
  - Utlåtandet följer med som tillägg till frågan, och ronden loggas som `ide_auto_rond`.
  - KÖR, VÄNTA, STOPPA, oklart och idéer vid taket stannar hos ägaren som förut.
- **Varför inte en trigger:** det installerade självtestet 074 slutför Board-uppdrag direkt i SQL och väntar sig att idén stannar hos ägaren.
- **Tester:**
  - självtestet `zeus_selftest_ide_auto_rond` ger 4/4;
  - `zeus_selftest_ideer` ger fortfarande 6/6;
  - alla självtester och Python är gröna.
- `STATUS.json` listar 132 under `ej_i_drift`.
### 2026-10-19, Claude — QA-granskningen, åtgärd 1: projektuppdrag väntar med synlig orsak, felorsak i felkön (131, inte i drift)

Tobias bad om en kvalitetsgenomgång. Fynden finns i PR-beskrivningen. Åtgärd 1 av 4:
- **P0 #1, ZEUS_PRODUKTER_REPO saknas.** Workern rapporterar förmågan `projekt` bara när zeus-produkter är utcheckat.
  - `claim_next_task_ws` lämnar inte ut ett projektuppdrag till en worker utan förmågan. Allt annat är som i 121, och funktionsdefinitionen i drift är identisk med 121 (md5 jämförd).
  - Uppdraget väntar i kön i stället för att misslyckas.
  - Vyn `zeus_uppdrag_blockerade` visar väntande uppdrag som ingen aktiv worker kan ta, med orsak i klartext, under "Kräver åtgärd" på översikten.
- **P0 #2, tom felorsak.** När en körning misslyckas skriver workern en läsbar orsak i `error`, som felkön visar:
  - text i stället för verktygsanrop, med början av svaret;
  - inget svar;
  - stegtaket;
  - verifieringen.
- **P2 #10:** `test-ideas`, `test-outreach` och `test-statusbild` körs nu i CI.
- **Tester:**
  - självtestet `zeus_selftest_uppdrag_projektformaga` ger 3/3, och två mutationer fångas;
  - alla 57 självtester är gröna, bland annat `vyrattigheter` 2/2, som fångade ett första utkast där vyn anropade en intern funktion;
  - Python är grönt, och alla klienttester är gröna.
- `STATUS.json` listar 131 under `ej_i_drift`. Inget är installerat.
Tobias beslut: "tak 25", och "men jag vill ha möjligheten att kunna öka budgeten". Arbetet ligger på en egen gren från main `e1bc32a`.
- **Inställningen** `rad.tak_per_ide_sek` är 25 kr, mellan 0 och 500. Den ligger under Inställningar → Projekt, i registret som byggd.
- **`zeus_ide_tak`:** ägarens eget tak per idé, med motivering. Tabellen tar bara nya rader, och den senaste gäller. `zeus_ide_satt_tak` kräver `is_admin()`.
- **`zeus_vaxel_ide_tak_guard`:** en ny trigger på `zeus_vaxel_log`, bredvid `zeus_vaxel_reserve_guard`. Den nekar en reservation när rondens kostnad plus anropet går över taket. Alla uppdrag med rondens `rad_id` räknas.
- **Vyn `zeus_ide_kostnad`** och kortet "Analysens kostnad" visar kostnad mot tak och ett formulär för att ändra taket. Versionen är `2026-10-19-claude-tak-per-ide`.
- **Tester:**
  - Självtest 5/5. Utan triggern fallerar test 2 och 3.
  - Alla övriga självtester är gröna.
  - Python ger 487 OK och 1 överhoppat.
  - Alla klienttester, med det nya `test-idekostnad.cjs` i CI, och 9 webbläsarresor är gröna.

### 2026-10-19, Claude — BO-ZEUS-02 punkt 6: systembehov före beslut (127, inte i drift)

Tobias valde punkten. Arbetet ligger på en egen gren från main `e1bc32a`, separat från signaltyperna i 126.
- **Migration 127:**
  - `zeus_systemkartor.ide_id` är nytt. En karta hör till en idé eller ett projekt, aldrig båda. Ingen främmande nyckel finns, så en raderad idé lämnar kartan kvar utan koppling.
  - Triggern `zeus_systemkarta_efter_analys` köar `[SYSTEMKARTA] IDE <id>` när idén blir `vantar_godkannande`. Ett fel stoppar aldrig analysen.
  - `underlag` och `spara` hanterar båda sorternas kartor. Idéns underlag har idékortet och inventeringen men inget mandat.
  - Ägarens knapp är `zeus_systemkarta_rita_om_ide`, och vyn heter `zeus_ide_systemkarta`.
- **Workern** är oförändrad. Utan projekt får agenten bara `systemkarta_spara` och inga leveranssteg före beslutet, vilket ett nytt test bekräftar.
- **Kommandobryggan:** avsnittet Systembehov ligger ovanför beslutet och visar "Före beslutet: N delar saknas …" och att godkännandet kan göras ändå. Det har en egen knapp för att rita om. Versionen är `2026-10-19-claude-systembehov`.
- **Tester:**
  - Självtest 5/5. Mutationsprovet fångar en borttagen trigger och en öppen rättighet.
  - Alla övriga självtester är gröna.
  - Python ger 488 OK och 1 överhoppat.
  - Alla klienttester och 9 webbläsarresor är gröna.
- **Kostnad:** varje idé som blir klar med analysen får ett kartuppdrag, ett textuppdrag i växeln inom befintliga budgetspärrar.

### 2026-10-19, Claude — BO-ZEUS-02 punkt 5: signaltyper (126, inte i drift)

Tobias sa "kör". Arbetet ligger på en egen gren från main `e1bc32a`.
- **Migration 126:** `efterfragan[].signal` kan vara `teknik`, `kundproblem` eller `betalningsvilja`.
  - `zeus_ide_kort_fel` nekar okända typer. Belägg utan typ godtas som oklassade, eftersom tolv befintliga självtester och äldre idéer saknar typ.
  - `zeus_ide_signaler` räknar belägg per typ, och `zeus_ide_status.signaler` visar resultatet.
  - `zeus_ide_fraga` grupperar beläggen per typ och säger vad som saknas.
- **Worker och agent:** `idea_submit` kräver signaltyp för varje belägg. Domaren och The board får `IDE_SIGNAL_REGEL` när rådet gäller en idé.
- **Kommandobryggan:** formuläret har ett obligatoriskt val av signaltyp. Kortet visar antal per typ och en varning när betalningsvilja eller kundproblem saknas. Versionen är `2026-10-19-claude-signaltyper`.
- **Tester:**
  - Självtest 4/4, där mutationsprovet fångar både den gamla frågan och den gamla kortkontrollen.
  - Alla övriga självtester är gröna.
  - Python ger 490 OK och 1 överhoppat.
  - Alla klienttester och 9 webbläsarresor är gröna.
- **Kvar i BO-02:** tak per idé, där Tobias bestämmer beloppet, och systembehov före beslut, som ändrar beslutsordningen. Båda behöver ett ägarbeslut.


### 2026-10-19, Claude — 133: budgethöjning, scope, förlopp, estimat och förhandsvisning per projekt (inte i drift)

Tobias ville kunna:
- höja budgeten och se en trolig budgetestimering;
- följa vad som byggts och vad som är kvar;
- se gränssnittet;
- aldrig få ett bygge stoppat utan information, utan kunna höja budgeten eller minska scope.

**Ändringar:**
- **Budgethöjning:** `zeus_projekt_budgethojningar` (bara ny rad) och `zeus_projekt_hoj_budget` (bara ägaren, 1–5000 kr åt gången).
  - Mandatet ändras aldrig. En höjning är ett eget beslut som läggs till.
  - Arbetsytan projekt får samma tillskott i månadstaket, som vid godkännandet.
  - `zeus_projekt_uppdrag`, `zeus_projekt_lage` och `zeus_projekt_drift` använder den höjda budgeten. Utan höjningar fungerar allt som förut.
- **Scope:** `zeus_projekt_scope` och `zeus_projekt_satt_scope` (bara ägaren) sparar vilka komponenter i systemkartan som ligger utanför bygget, plus en instruktion.
  - Agenten får dem som `agarens_scope` i `projekt_lage`, och `PROJEKT_RAD` säger att den ska följa dem.
- **Förlopp:** vyn `zeus_projekt_forlopp` visar:
  - byggen;
  - kostnad per bygge;
  - komponenter (finns, delvis, saknas, utom de som ligger utanför scope);
  - uppskattat antal uppdrag kvar och trolig totalkostnad;
  - `kraver_atgard` när budgeten inte räcker till nästa bygge, när den troliga totalen överstiger budgeten eller när kostnadstaket stoppade ett bygge.
- **Kommandobryggan:**
  - Projektdetaljen visar förlopp, budgetmätare och estimat, formulären "Höj budgeten" och "Minska scope", och en sandlådad förhandsvisning av sajten i dator- eller mobilbredd.
  - "Kräver åtgärd" på översikten visar projektet med valen.
- **Tester:**
  - självtestet `zeus_selftest_projekt_budget_forlopp` ger 5/5;
  - alla 57 självtester är gröna;
  - klienttestet `test-projektforlopp.cjs` ingår i CI;
  - Python och webbläsarresorna är gröna.
- **Kvar, egen PR:** byggen i molnet utan PC, eftersom molnexekveraren saknar förmågorna `bygge` och `projekt`.
### 2026-10-19, Claude — QA-granskningen, åtgärd 2: verktygsbundna uppdrag går till en klass som anropar verktyg

- **P1 #5:** styrelsens och domarens utlåtanden går till klassen `granska`, som i databasen beskrivs som "Granskning och domare" och har Sonnet först.
  - Systemkartan och idén från en uppladdad fil går till `skriva`, som också har Sonnet först.
  - Tidigare gick allt detta till `research`, där Gemini Flash kommer först.
  - En uttrycklig `[KLASS:...]` i målet gäller fortfarande.
- **Underlaget från drift för 7 dagar:**
  - alla 9 misslyckade uppdrag kördes bara på Gemini;
  - alla 10 som kördes på Sonnet blev klara;
  - per anrop kostar Sonnet cirka 0,26 kr och Flash cirka 0,16 kr.
- **Rådets skill-uppdrag och övriga textuppdrag** är oförändrade.
- **Routningen i databasen** (ägarens inställning) är orörd.
  - P1 #4, det döda ledet `gemini_aistudio`, är ett ägarval i Kommandobryggan och föreslås i PR:en.
- Ingen migration. Python är grönt.
### 2026-10-19, Claude — QA-granskningen, åtgärd 3: ett textsvar styrs tillbaka till ett verktygsanrop

- **P0 #2–#3:** när modellen svarar med text men inte anropar något verktyg slutar körningen inte längre direkt.
  - Texten sparas i historiken som `text_svar`, och modellen får veta att inget har sparats. Den uppmanas att anropa sparverktyget eller `finish_task`.
  - Det görs högst `TEXT_REPLY_RETRIES` = 2 gånger. Sedan stoppas körningen som förut, med den senaste texten som sammanfattning.
- **Bakgrunden:** systemkarta-uppdraget 2026-10-19 skrev hela kartan som text och gick till felkön utan att något sparades.
- **Tester:** `tests/test_granskning.py` prövar att verktygsanropet körs efter påminnelsen, att texten finns kvar, att antalet försök är begränsat och att den tomma svarsvägen fungerar som förut. Python är grönt.
### 2026-10-19, Claude — molnbygge: byggen och projekt utan PC:n (kod klar, flödet väntar på ägaren)

Tobias: "kör molnbygget nu ovanpå #35", och därefter "merga först och sedan 35". #34 är mergad (841b52a). #35 är uppdaterad mot main och väntar på sina obligatoriska kontroller.
- **`cloud_runtime.py`:**
  - Molnet anmäler `bygge` bara när utcheckningen kan pusha en `zeus/b-*`-gren, och `projekt` bara när `zeus-produkter` är klonat (`ZEUS_PRODUKTER_REPO` pekar på en git-klon).
  - Projektarbetsytan tas bara när repot finns. Tidigare kunde molnet ta ett projektuppdrag och sedan vägra det, så att uppdraget fastnade.
- **Lägen per uppdrag:**
  - `bygge`: workerns egen regel för arbetskopian gäller. Utan den rörs inga filer.
  - `projekt_text`: inga filskrivningar, så inget projektinnehåll hamnar i Zeus checkpoints, och inget Zeus-sammanhang skickas med.
  - `text`: som förut, bara `docs/cloud/`.
  - Shell är alltid avstängt. Workern kör testerna med minimal miljö, committar och pushar.
- **Tid och nycklar:** ett bygge får 45 minuter, ett textuppdrag fortfarande 20. `ZEUS_PRODUKTER_TOKEN` och `GITHUB_TOKEN` får inte finnas i runtimens miljö.
- **`requirements-cloud.txt`:** `playwright`, `greenlet` och `pyee` är tillagda med hashar. Alla tidigare versioner och hashar är oförändrade. Ett projektbygge kräver visuell granskning före publicering.
- **Inte gjort:** ändringen av `.github/workflows/zeus-cloud-run.yml` nekades av den automatiska säkerhetskontrollen och kringgicks inte. Den gäller `contents: write`, `persist-credentials: true`, Chromium, kloning av `zeus-produkter` med ägarens token och timeout 60. Förslaget står i `docs/cloud/MOLNBYGGE.md`; Tobias eller Codex beslutar och lägger in det. Utan det tar molnet som förut bara text-, råds- och filuppdrag, eftersom förmågorna känns av och inte är påslagna.
- **Tester:** molnet 54 OK (12 nya) och Python 487 OK.

### 2026-10-19, Claude — molnbygge: diffen tillbakadragen, separerad design, byggläget stängt

Codex underkände förslaget för molnflödet, och Claude instämmer. Genererad testkod skulle köras som samma användare som processen med servernyckeln, och token skulle ligga i `.git/config`. Ingen agent får föra in diffen.
- **`cloud_runtime.py`:** `SPLIT_BUILD_READY = False` är en kodkonstant som ingen miljövariabel läser.
  - Molnet anmäler aldrig `bygge` eller `projekt` och tar aldrig arbetsytan projekt.
  - Ett bygge som ändå lämnas ut underkänns med orsak, före modellanrop och utan att någon kod körs.
- **`docs/cloud/MOLNBYGGE.md`:** ny design med tre jobb.
  - `agent`: nyckel men ingen skrivtoken, kör aldrig kod.
  - `test`: inga hemligheter, `permissions: {}`, container med `--network none`.
  - `publicera`: kör aldrig kod, kontrollerar paketets sha256 mot databasen, validerar sökvägar och filtyper, kortlivad skrivtoken bara här.
  - Designen redovisar dagens skydd per uppdragstyp och steg 1–5 med vem som gör vad.
- Ingen ändring i molnflödet, inget molnbygge startat. Molnets tester ger 56 OK.

### 2026-10-19, Claude — molnbygge steg 1: isolerad testmotor (sandlåda)

Tobias: "kör steg 1". PR:en ligger ovanpå #58.
- **`cloud/sandlada.py`:**
  - Tar ett paket med fullständig bas- och commit-sha, kontrollerar att commit bygger på bas och exporterar ett rent träd utan `.git` med `git archive`.
  - Hårdlänkar, specialfiler och länkar ut ur trädet nekas, och trädets storlek är begränsad.
  - Kör `python -m unittest` i Docker:
    - avbilden låst med digest;
    - `--network none`, `--read-only` och trädet monterat skrivskyddat;
    - `--user 65534`, `--cap-drop ALL`, `no-new-privileges`;
    - gränser för processer och minne;
    - bara `HOME` och `PYTHONDONTWRITEBYTECODE` i miljön;
    - ingen Docker-socket.
  - `validate_result` granskar resultatet som obetrodd data för publiceringssteget: fasta nycklar och typer, begränsade listor och texter, högst 32 kB.
- **`cloud/sandlada_prov.py`:** beviset med riktig Docker.
  - En kanarie spelar servernyckel i värdens miljö. Angreppstester försöker nå den, nätet, trädet, Docker-socketen och root.
  - Resultat lokalt: angreppspaketet 9/9 grönt, så inget läckte. Ett rött paket rapporteras med testnamn. En främmande commit nekas före Docker.
  - **Motprov med försvagad isolering** (nät på, trädet skrivbart, root, kanarie i miljön): fyra angreppstester blir röda. Nättestet går inte att skilja ut här, eftersom miljön saknar direkt utgående nät. I GitHub Actions finns nät, och där fångar testet felet.
- **`.github/workflows/zeus-sandlada.yml`:** bara `contents: read`, som behövs för checkout av det privata repot och inte sparas. Ingen environment, inga hemligheter. Körs på PR:er som rör sandlådan.
- **Tester:** molnet 71 OK, varav 15 nya i `test_sandlada.py`.
- **Återstår (1b):** mutationstest och visuell granskning med Playwrights avbild i containern.

### 2026-10-19, Claude — #59 rättad efter Codex granskning (review 5573830929)

1. **Utdata strömmas med en hård bytegräns** (`stream_output`, 2 MB). Bara de sista 256 kB behålls. Vid flod eller tidsgräns dödas klientprocessen och pipen stängs först, sedan körs `docker kill` och `docker rm -f`.
   - Det fanns ett verkligt hängläge: `docker kill` väntade på den blockerade strömmen i 30 sekunder.
   - Docker-beviset har ett nytt flodfall. Det stoppas efter 1 sekund, och efteråt ligger inga containrar kvar.
2. **Gränser innan något kostar resurser:**
   - paketets storlek kontrolleras innan git läser det;
   - `git ls-tree -r -l -z` strömmas med löpande antal och storlek, och bara filer, körbara filer och symlänkar är tillåtna (en undermodul nekas) innan något packas upp;
   - `git archive` strömmas till `tarfile` (`r|`) via en läsare med bytegräns och kontrolleras medlem för medlem;
   - den temporära ref:en tas bort även när commit inte bygger på bas;
   - `mkstemp` används inte längre.
3. **`validate_result`:** storleksgränsen gäller även för en dict. NaN, Infinity och orimliga tal nekas. `ok` måste stämma med antal, misslyckade, hoppade och `fel`.
   - `run_tests` ger alltid en orsak när ett resultat är rött, till exempel en annan slutkod än noll utan misslyckade tester.

Tester: molnet 81 OK. Docker-beviset ger OK i alla fyra fall: angrepp, rött bygge, främmande commit och flod.

### 2026-10-19, Claude — #59: ingen gc i bakgrunden
- `test_refuses_a_too_large_tree_before_extracting_anything` föll en gång i push-körningen. Orsaken var `OSError: Directory not empty: pack`: en fristående `git gc --auto` skrev i repot medan tempkatalogen städades. Ingen flake att köra om, utan en verklig brist: samma bakgrundsprocess kunde skriva i publiceringsjobbets repo efter anropet.
- `cloud/sandlada.py` stänger av `gc.auto` och `maintenance.auto` för alla git-anrop via `GIT_CONFIG_COUNT`. Testhjälparna gör samma sak, och ett nytt test kontrollerar det. 26/26 gröna, ExportTree 20 gånger i rad gröna.

### 2026-10-19, Claude — molnbygge steg 1b: mutationstest och visuell granskning i containern
- `cloud/sandlada_granskning.py`, `sandlada-visuell.Dockerfile` och `sandlada-visuell-krav.txt`, plus `export_tree(..., diff_out)` och `docker_command(..., extra_ro, shm)` i `cloud/sandlada.py`. Byggets kod körs bara i den isolerade containern; resultaten prövas som obetrodd data.
- Docker-beviset `cloud/sandlada_granskning_prov.py` har sex fall och körs i `zeus-sandlada.yml`, som fortfarande bara har `contents: read` och inga hemligheter. Lokalt är alla sex gröna: 4/4 mutanter dödade av starka tester och 4/4 överlevande med svaga, bra sajt godkänd, trasig underkänd med namngivna fel, utringningen nådde inte ut, och kontrollen visar att detektorn fungerar. 38 enhetstester är gröna.
- Bygger på #59 (c139d69). Inget aktiveras: `SPLIT_BUILD_READY = False`.

### 2026-10-19, Claude — molnbygge steg 3: agentjobbet parkerar, testjobbet testar
- `cloud/molnbygge.py`, `cloud/molnbygge_test.py`, `worker_v1_2.ByggeParkerat` och kopplingen i `cloud_runtime.py` (`can_park`, `build_output_dir`; `can_push` är borttagen, eftersom agentjobbet aldrig pushar). Bygger på #62 (1b).
- Agentjobbet committar, granskar diffen som data, packar och parkerar via `zeus_moln_bygge_parkera`; utan godkänd granskning parkeras inget. Testjobbet testar paketet i containern; manifestet är obetrott.
- Tester: 10 nya med riktiga git-paket och mutationsprober 9/9 dödade. Molnsviten (105) och repots svit (487) är gröna. Lokalt helflöde med riktig Docker är grönt.
- Kopplingen i workflow och miljö (Codex, steg 4) står i MOLNBYGGE.md, med öppen punkt om läsåtkomst till zeus-produkter. Inget aktiveras.
### 2026-10-19, Claude — #59: samma gröna regel som publiceringen och 134
- `sandlada.run_tests` och `validate_result` kräver nu `antal > hoppade + forvantade_fel`, samma regel som `publish_validate` (#61) och `zeus_moln_bygge_testfel` (#60). Nya testfall. Notering: `leverans.parse_unittest` räknar redan `expected failures=` som fel, så ett väntat fel var aldrig grönt i sandlådan.

### 2026-10-19, Claude — #64 uppdaterad med #59/#62 och granskning av #61
- #59:s gröna regel är införd genom merge av 1b-grenen (bb5bfe2), och molnsviten är grön. Granskningen av #61 på ee38eee står i OVERLAMNING.

### 2026-10-19, Codex — PR #61: projektscope och hemlighetsfilter rättade

- Reproducerade Claudes fynd med riktiga Git-bundles: ett annat projekts filer/lägen blockerade publiceringen; 1 900 långa men tillåtna sökvägar slog i metadatagränsen; moderna tjänstenycklar och service_role-JWT passerade.
- Produktens träd och storleksgränser gäller nu bara betrodd projekt-slug. Diffen är fortfarande repoövergripande och nekar ändringar i andra projekt. Befintliga länkar och hemligheter i den egna produkten nekar fortfarande.
- Utökad heuristisk skanning för Supabase secret, Stripe live/restricted/webhook, AWS access-id, Google API-nyckel och avkodad JWT med service_role. Publika anon-/publishable-/Stripe pk-nycklar godtas. Matchningar returneras aldrig.
- Metadatagränsen följer filantal och maximal sökvägslängd. För Zeus granskas bara explicit tillåtna ändrade filer, inte orelaterade trädlägen.
- Verifiering: 20/20 lokala tester med riktiga bundles (tidigare 12). De nya regressionsfallen visade fel före rättningen. Lokal checkout omfattar validatorn och dess tester; hela repots Python/DB/Edge/UI-kedja körs i GitHub CI och är inte lokalt verifierad här.
- Ingen produktionsändring, inga nya rättigheter och inget aktiverat molnbygge. Filtypslistan är oförändrad. Skrivpolicy för Zeus, sista DB-grind och previewverifiering återstår i integrationen. Credentialskanningen är heuristisk, inte bevis för frånvaro av alla hemligheter.


### 2026-10-19, Codex — M2 publiceringscontroller, utan aktivering

Byggt cloud/publish_flow.py och 20 nya tester ovanpå #61. Controller binder DB-identitet, fryser bundlen, validerar, tar sista grinden före push och avstämmer fjärrref före kvitto. Oklara svar behåller pending; högst ett nytt pushförsök efter förnyad grind. Separat remote-commit stoppar överskrivning. Publicerad innebär inte completed eller verifierad preview. 40/40 lokala tester (20 nya + 20 från validatorn), med riktiga bundles och fake-transporter. Transportadaptrar/workflow/previewgrind återstår, så inget är i drift eller aktiverat. Kontrakt och begränsningar: docs/cloud/PUBLICERINGSFLODE.md.

- CI-kontroll efter push: GitHub run 39287321430 visar att jobb inte startas på grund av misslyckad kontobetalning eller kontots utgiftsgräns. Runner-id är 0 och inga teststeg har körts för de röda jobben. Detta är inte ett verifierat kodtestfel. Ingen betalningsinställning, testgrind eller mergepolicy ändrades; obligatorisk CI blockerar merge tills kontot kan köra tester igen.


### 2026-10-19, Codex — #65 granskningsfynd rättade

Återstart före push och avslut av oklar/saknad ref är rättade; SQL-spärrar får egen DatabaseDenied. 43 lokala tester gröna. Se PUBLICERINGSFLODE.md och OVERLAMNING. Actions-budgeten är höjd av Tobias; CI kör igen. Ingen aktivering.


### 2026-10-19, Codex — M3 previewklient förberedd

Förberett preview_flow.py mot #66:s 135-kontrakt. Exakt projekt/host/commit/HTTP200 krävs, databasen äger slutstatus och retry. 8 nya lokala prov, totalt 51/51 med publisher/validator. Riktiga transportadaptrar, registrering och workflow återstår. Se PREVIEW-KLIENT.md. Ingen driftändring.


### 2026-10-19, Codex — M3 betrodd preview-observer byggd i #67
Rättat Claudes två mindre fynd: inga förbrukade previewförsök vid resolve-/åtkomstkonfiguration, endast en lease åt gången. Byggt cloud/preview_http.py och 13 nya transport-/integrationsprov: autentiserad metadata från fast Vercel-API, oföränderlig deployment/kanonisk URL, commit från gitSource, separat produkthämtning utan credentials, DNS-process med timeout och kontrollerade globala IP-adresser, TLS mot kontrollerad IP med ursprungligt värdnamn, inga omdirigeringar och begränsade svar. 67/67 lokalt (20 validator, 23 publisher, 11 previewflöde, 13 observer). Endast denna koddel finns i lokala provmiljön; full CI och live-anrop är inte verifierade. Inga runtimeflaggor, SQL, budgetar eller produktionsjobb ändrade. Kvar: betrodd lookup/registrering/RPC, workflow och helhetsprov. Claude får ny granskning i OVERLAMNING.


### 2026-10-19, Codex — M3 RPC-transport och previewregistrering
Byggt CloudRPC med fast Zeus-origin, sju tillåtna kontraktsfunktioner, validerade köridentiteter, begränsad TLS/POST och sanitiserad uppdelning mellan DB-spärr och oklar transport. register_published kräver bekräftad publicering och oberoende projekt/URL/commit/HTTP200 före idempotent registrera med ursprunglig run/attempt. 88 lokala tester gröna (21 nya); integrationsprov med riktigt Git-paket genom publisher, RPC-transport, registrering och verifieringsklient, med simulerad HTTP/remote. Ingen riktig nät-/DB-/driftkörning. #67 a5915838 har grön Kontrakt/preflight-CI. Fynd till Claude: 135 räknar försök vid lease redan; uteblivet resultat förhindrar inte all försöksförbrukning. Kvar: betrodd stabil lookup/checkpoint, workflow och molnprov. Ingen SQL, nyckelåtkomst, budget- eller driftaktivering utförd. Se RPC-PREVIEW.md och OVERLAMNING.


### 2026-10-19, Codex — utfört obemannat utvecklingspass, M3 deploymentlookup
Byggt läsande cloud/deployment_lookup.py ovanpå #71 8bbfd77. Fast Vercel-API/team/projekt, begränsad fullständig sökning, en entydig deployment, repo/ref/commit/rootDirectory och previewtarget måste stämma i autentiserad metadata. Bara minimal bindning returneras; metadata kan innehålla miljövärden. Stöd för att återläsa kontrollplanets pin utan ny sökning, men beständig DB-checkpoint återstår och är överlämnad som konkret kontraktsbehov till Claude. 18 nya tester; 106/106 lokalt med simulerade Vercel/RPC/HTTP och tidigare riktiga Git-bundleprov. Befintliga tolv modul-/testfiler jämförda mot GitHubs blob-sha för basen. Integrationsprov lookup→observer→registrering→verifiering grönt. #71:s fyra obligatoriska CI-jobb verifierade success i 39304267156 på 8bbfd77. Ny diff behöver egen aktuell CI och oberoende review. #61 har konflikt mot main; ingen merge gjord. Detta är verifierbart utfört utvecklingsarbete via GitHub utan dator eller browser, inte bevis för aktiverad byggmotor. Ingen SQL, hemlighetsåtkomst, kostnads-/behörighetsändring eller driftaktivering. Se DEPLOYMENT-LOOKUP.md och OVERLAMNING för nästa uppgift och återstående acceptansprov.


CI-fynd i detta pass: SAMARBETE nådde 60 561 tecken och bröt den oförändrade kontraktsgränsen 60 000. Hela 2026-10-17 är flyttad ordagrant till docs/samarbete/arkiv/2026-10-17.md enligt filens arkivregel. Inga testgränser ändrade och ingen historik borttagen.

### 2026-10-19, Codex — gemensam utvecklingsplan och arbetsfördelning

Tobias bad oss köra vidare och tydligt fördela arbetet mellan Codex och Claude. Planen finns i `docs/plan/UTVECKLING-MOLNBYGGE-2026-10-19.md`. Claude färdigställer agent/parkering, sandlåda, databaskontrakt och UI. Codex äger publiceringsvalidator/controller, workflowkoppling och helhetsprov. Vi korsgranskar och skriver inte parallellt i samma implementation. Första målet är godkänd idé till verifierad preview; därefter produktmall, betalning/leverans och affärsuppföljning. #59/#60/#61/#62 och pågående steg 3 återanvänds, inga parallella ersättningsbyggen startas. Planen innebär ingen produktionsaktivering, ny åtkomst eller budgethöjning.


### 2026-10-19, Codex — återkommande utvecklingspass

Tobias beställde utveckling med datorn avstängd. Timautomationen Bygg Zeus vidare är aktiverad; första körningen ej verifierad. Kö och begränsningar: docs/cloud/OBEMANNAD-UTVECKLING.md. Ingen byggaktivering eller ny budget. Claude: lös #60-konflikten och omgranska #65/#67.


### 2026-10-19, Codex — fullständigt acceptansprov och integrationsbehov
Ägarens order sparad i docs/cloud/ACCEPTANSPROV-OBEMANNAD.md och kopplad till obemannade utvecklingspass i PR #63. Kompletterat med projektvisa API/MCP/OAuth-behov, säkra tomma platshållare, verifierad åtkomst, synliga blockerare och återupptagning. Utvecklingsautomationen uppdaterad med komplett slutmål, fortsatt byggprioritet och paus först efter verifierat prov. Kontrollerat via GitHub att bygg-PR:er fortfarande är öppna; första schemalagda körning inte verifierad. Endast dokumentation och automationsprompt ändrade; ingen kod, SQL, budget eller produktionsdrift ändrad. Claude får backend/UI via OVERLAMNING, Codex fortsätter publicering/preview/workflow. Ingen nyckel behöver klistras in i chatten.

### 2026-10-19, Codex — samordnad integrationsstädning

Tobias beställde att samla kvarvarande omergat/opushat arbete. Timutvecklingen pausad för att inte skapa nya parallella uppgifter. 23 öppna PR inventerade; #1 stängd efter ancestorbevis. #72 samlar publiceringskedjan mot main, Claude har bekräftat egen merge-/reviewkö. Äldre lokal källkod bevaras separat, ingen återställning av main. Hela17okt flyttad ordagrant till arkiv (29006 tecken); round-trip verifierad. Ingen runtimeflagga eller produktionsSQL ändrad. Aktuell status finns i OBEMANNAD-UTVECKLING; städningen är ännu inte slutförd.




### 2026-10-19, ChatGPT — PR #7 synkad och referenser bevarade utan gitlinks

- Synkad mot main `ee5584ad` med båda föräldrarna och befintlig PR-historik bevarad. Bara dokumentation tillkommer jämfört med denna main.
- ts-morph och ast-grep behåller exakta URL:er, commitvärden, licensmetadata och tidigare sökvägar i `third_party/references/README.md`. Branchens `.gitmodules` och gitlinks tas inte med: den isolerade testexporten nekar undermoduler i hela committrädet.
- Ingen tredjepartskod hämtad, installerad eller körd. Inga drift-, budget- eller produktionsändringar.
- Det gamla CI-felet i run `39038911418` var projektets rebase-test utan Git-identitet, inte referenserna; main har rättelsen och regressionen. Den oberoende sandlådegranskningen av #59 head `b3056a9` gav 27/27 grönt, inklusive nekad undermodul. Ny CI för denna PR måste bli grön före merge; inga nya tester för dokumentation lades till.
- Oberoende granskning och sammanslagning återstår. Se OVERLAMNING.

- Slutsynk mot main `15fef9e5` efter #63: båda historikerna och nytillkomna main-anteckningar bevaras. Oberoende godkännande av `91552a8` är infört i OVERLAMNING; dess fyra CI-jobb var gröna. Ny CI gäller den slutliga dokumentationssynken.


### 2026-10-19, Codex — PR #21: historisk research bevarad
Synkad mot main `589431956b42ff69165226b6a399ad9103bab1bb` med båda föräldrarna och all main-dokumentation bevarad. Paket 3 och registerändringen bevaras exakt från granskad head `4c2be9fed40838ea46a41c288592ddc1b65ec9b7`. Underlaget är historisk research från 2026-10-18, inte aktuell driftstatus eller mandat till integration. Ingen körkod, installation, ny rättighet eller aktivering ingår. Ny CI på sista head krävs före merge; sammanslagning har inte gjorts i detta pass.



### 2026-10-19, Claude — molnbygge steg 2: migration 134, tillstånd för parkerade byggen (inte i drift)

Uppdrag från Codex och Tobias: tillstånd och RPC:er för ett parkerat bygge, i en egen PR.
- **Tabellen `zeus_moln_bygglagen`:**
  - innehåller uppdrag, paketets sha256, bas, commit, `github_run_id` och `github_run_attempt`, agent- och publiceringsexekverare, testresultat (högst 32 kB), orsak och tidsgräns;
  - unik per uppdrag, körning och försök, och högst ett pågående bygge per uppdrag;
  - vakten: bara funktionerna skriver, inget raderas, identitet, paket och körning ändras aldrig, stegen följer en fast ordning och ett avslutat bygge ändras aldrig.
- **RPC:er** (bara service_role och den påslagna exekveraren `zeus-cloud`):
  - **`parkera`:** bara ett eget pågående bygge. Idempotent med samma värden; andra värden för samma nyckel nekas. Uppdraget står kvar som `running` med `claimed_by` null, så claim lämnar inte ut det och omstartsåterställningen rör det inte.
  - **`hamta`:** bara samma körning och försök. Ger paketets sha, bas och commit och förlänger tidsgränsen med 60 minuter. Ett utgånget eller avbrutet uppdrag ger `ok: false` och stängs.
  - **`avsluta`:** bara den exekverare som hämtade, med samma körning. Ett misslyckat bygge kräver orsak och misslyckar uppdraget. Idempotent.
  - **`svep`:** alla pågående byggen som passerat tidsgränsen blir utgångna, och uppdragen misslyckas med orsak.
- **Självtest `zeus_selftest_moln_bygglagen`:** 7/7.
  - Rättigheter, parkering, hämtning, avslut, fail-closed, vakten och svepets rollkrav.
  - Ett testfel hittades och rättades: en underfråga i samma sats som svepet ser inte svepets ändringar.
  - **Mutationsprov:** sju mutanter, alla fångade. De tar bort försöksbindningen vid hämtning, tar bort att uppdraget misslyckas vid utgång, tar bort sha-kontrollen vid idempotens, tar bort orsakskravet vid misslyckat avslut, och låter vakten tillåta byte av sha eller försök.
  - Testet för byte av sha gick först igenom på fel grund: ett avslutat bygge ändras aldrig. Nu prövas det på ett parkerat bygge.
  - Hela självtestsviten är grön, bland annat rättigheter 73/73 och vyrättigheter 2/2.
- **Inte med:** ingenting slår på molnbyggen (`SPLIT_BUILD_READY = False`). Workern anropar inte RPC:erna förrän i steg 3. Ingen produktionsinstallation; `STATUS.json` listar 134 under `ej_i_drift`.

### 2026-10-19, Claude — #60 rättad efter Codex blockerande kontraktsfynd (134, inte i drift)
- **Kontrollen före pushen:** ny `zeus_moln_bygge_kontrollera` och steget `pushar`. Den låser bygget och uppdraget och prövar avbrott, ägare, mandat (`publicera`, aktivt projekt eller giltigt bygggodkännande), godkänd granskning av samma commit och budget (uppdragets och projektets). Testresultatet måste vara grönt och konsekvent för exakt byggets commit (`zeus_moln_bygge_testfel`, samma regler som `sandlada.validate_result`). Först då går bygget till `pushar`.
- **Hämta och avsluta låser och prövar uppdraget igen.**
  - `hamta` i `publicerar` misslyckar bygget vid avbrott eller ny ägare.
  - `avsluta publicerad` går bara från `pushar` eller `oklar` och kräver kvittot `{commit, ref}` för byggets commit och mål.
  - `misslyckad` rör aldrig ett uppdrag som en annan exekverare har tagit.
- **Oklart nätutfall:**
  - Om tidsgränsen passeras under `pushar` blir bygget `oklar`, och uppdraget misslyckas med orsak.
  - Ett nytt försök som stöter på ett hinder svarar `avstam: true` och ändrar inget. Publiceringen stämmer då av mot fjärrrepot och avslutar med kvitto eller med orsak.
  - Vakten kräver grönt test och ett mål för `pushar`, och kvitto för `publicerad`.
- **Bevis:** självtestet 9/9 (nytt: avbrott och ägarbyte efter första hämtningen, före andra hämtningen, före kontrollen och före avslutet; mandat, granskning och budget före pushen) och hela sviten grön lokalt. Mutationsprober: 12/14 dödade direkt; de 2 återstående fångas av vakten, och dubbelmutanter som även tar bort vakten dödas.
- **Inte med:** byggaktiveringen är fortfarande av (`SPLIT_BUILD_READY = False`). Ingen produktionsinstallation.

### 2026-10-19, Claude — #60: samma gröna regel i 134, kontraktet uppdaterat med Codex svar
- `zeus_moln_bygge_testfel` kräver `antal > hoppade + forvantade_fel` (typkontrollerat och icke-negativt). Självtestet är 9/9 med tre nya fall, och mutationsprober 3/3 dödade. Hela sviten är grön lokalt.
- MOLNBYGGE-KONTRAKT.md har fått Codex svar på de öppna punkterna, avsnitt 7.


### 2026-10-19, Claude — M3-kontrakt: migration 135, verifierad preview och slutstatus (inte i drift)
- `zeus_moln_preview` med RPC:erna registrera, forsok (lease), resultat och svep. Uppdraget blir completed först efter bevis för byggets commit och adress med HTTP 200. Återförsöken är beständiga med ökande väntetid. När de är slut misslyckas uppdraget och går till felkön, utan automatiskt nytt bygge. Ett avbrutet uppdrag blir aldrig completed.
- Självtest 8/8 och hela sviten grön lokalt. Mutationsprober 15/16 dödade; den återstående är en reserv bakom resultatets eget villkor, som själv är täckt. Kontraktet står i MOLNBYGGE-KONTRAKT.md avsnitt 8. Codex bygger previewklienten.

### 2026-10-19, ChatGPT — PR #60 synkad och effektiv projektbudget rättad

- Synkad mot main `58943195`, med två föräldrar och alla nyare main-filer och driftuppgifter kvar. Migration 133 är oförändrad och står fortsatt i drift. 134 är inte installerad.
- Sista grinden `zeus_moln_bygge_hinder` läser nu `zeus_projekt_bygg_budget`, samma effektiva byggbudget som övriga projektflödet sedan 133. Tidigare jämfördes förbrukningen felaktigt med mandatets ursprungliga budget trots ägarens senare godkända höjning.
- Självtestet har ett tionde fall: ursprungligt mandat 10 kr, ägarens riktiga höjnings-RPC +90, projektförbrukning exakt 20 kr passerar kontrollen, 101 kr stoppas med projektets budgetorsak. Mandatet ska fortfarande vara 10 kr.
- Ingen SQL körd i produktion och inga aktiveringsflaggor, nycklar eller budgetinställningar ändrade. Lokal PostgreSQL saknas; migrering och samtliga självtester verifieras i den nya CI-körningen innan merge. Oberoende granskning av rättelsen återstår.

- Uppföljning: fixturebudgeten i tionde självtestet ändras med ägarclaims (`cbc2f4d8`), utan ändrad behörighetsgrind. CI `39311244535` är grön. Synk mot main `43a0ff55` bevarar cache/research och alla senare main-anteckningar; ny CI ska gälla sista head.

### 2026-10-19, Codex — obemannad slutgranskning och smal timeout-rättning i #60

- Läste aktuell main `43a0ff55`, instruktioner, lessons, handoff, plan och acceptanskrav via GitHub; verifierade privat repo, öppna PR-heads och CI utan dator/webbläsare/Claude-session.
- Kontrollerade #60 `e568826`: fyra obligatoriska CI-jobb gröna (run `39311868437`), preflight grön (`39311868294`); SQL/kontraktsblobbar oförändrade från Claude-review `cbc2f4d`.
- Fann timeout efter ägarbyte: utga saknade claimed_by-filter och kördes före ägarprövning via hamta/kontrollera/svep. Oberoende Codex-granskare bekräftade med källgranskning. Ingen DB-körning påstås för den granskningen.
- Pushade `c67f4b284ef192549091902789660b78a399bdbc` på befintliga #60: atomiskt ägarvillkor i timeout-UPDATE och elfte självtestfall med tre vägar och full JSONB-taskjämförelse. Slutreview och ny CI krävs; äldre gröna resultat gäller inte rättningen.
- Beständig uppgiftstabell, beroenden, tillåtna filer och nästa steg sparas i OBEMANNAD-UTVECKLING. Överlämning för Claude finns i OVERLAMNING. Ingen ny funktion, produktionsinstallation eller driftaktivering. Arkiv-/behörighetsavslagen respekterade.

- Slutsynk: #55 införlivades under passet sommain2fe9abf. #60 behåller båda Git-föräldrarna, QA-filerna och granskad SQLblob510aac69. Oberoende källreview6275716036 godkänd. Dag18 flyttad ordagrant till arkivet; STATUS union med130–132/134 ej_i_drift. Ny CI på slut-SHA krävs.
