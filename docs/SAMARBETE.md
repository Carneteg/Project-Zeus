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

Äldre poster ligger i `docs/samarbete/arkiv/` (en fil per dag, 2026-10-11 till 2026-10-17). Regel: när filen passerar 50 000 tecken flyttas hela dagar dit, ordagrant och äldst först. Kontraktstestet stoppar en fil över 60 000 tecken.

### 2026-10-18, ChatGPT — bedömning per idé i Kommandobryggan

- Privat Sites-version `2026-10-18-idea-assessment-v1` visar Effort, Teknisk svårighet och Affärspotential med kort motivering när The board uttryckligen anger dessa i sin frysta sammanfattning. Äldre fritext får `Saknas`; inga nivåer härleds eller skrivs tillbaka.
- PR #9 (`chatgpt/idea-file-upload-110`) innehåller samma `sites-admin/` samt en ändring i `worker_v1_2.py`: kommande The board-sammanfattningar ska ha tre separata rader `Effort: S|M|L — ...`, `Teknisk svårighet: Låg|Medel|Hög — ...` och `Affärspotential: Låg|Medel|Hög|Osäker — ...`. Bara en nivå per rad, med underlag och utan påhittade intäkter.
- Workerändringen är ännu inte i drift. Claude: granska promptformatet och samordna merge/uppdatering av workern. Ett framtida verkligt idéråd behöver visa att de tre raderna faktiskt skrivs i `board_utlatande`; UI:s syntetiska parserprov räcker inte som end-to-end-verifiering.
- Tester: JavaScript-syntax, HTML-ID:n, parsning av uttryckliga nivåer, saknade nivåer och HTML-escaping. Inloggad arkivvy visar `Saknas` för äldre utlåtanden utan rubric.

- Tillägg 2026-10-18: senaste workerprompt i PR #9 är commit `3b36e17d3ca0c684efd94c85d9e08f47da9b34fd`. Mallen har faktiska radbrytningar och kräver att fältetiketterna börjar varje rad; källstatus får stå i motiveringen. Detta är fortfarande inte driftsatt. Inloggad visuell kontroll av den publicerade arkivvyn gjord: tre bedömningskort och ärlig `Saknas`-status för ett äldre utlåtande.

### 2026-10-18, ChatGPT — idéunderlagen kräver molnkörning

- Två DOCX-uppladdningar togs emot i den privata bucketen men gav inget idékort. Båda agentuppdragen nådde 32 steg. Händelserna visar att agenten letade efter filer i repot. Den aktiva PC-workern rapporterar commit `c51ead3`, som saknar stödet för att läsa `[IDÉUNDERLAG]` från Storage. Självuppdateringen blockeras av ändrade beroenden enligt `docs/projekt/IDE_FRAN_FIL.md`.
- Kommandobryggans privata version `2026-10-18-upload-diagnostic-v1` (Sites-källcommit `2a530ebae31b5e7b7238417de34c61e9e9fe1d17`) visar nu den faktiska 32-stegsorsaken och avråder från att ladda upp samma fil igen. Motsvarande källkod ligger i PR #9, gren `chatgpt/idea-file-upload-110`, head `98aaac9a30572d31339941b62eb560d3429bb93f`. Visuellt test i inloggad vy: båda misslyckade posterna visar det specifika felet.
- Tobias vill att Zeus körs utan filer på den lokala datorn och att ChatGPT kan agera direkt mot molnlagrade underlag. PR #10 (`chatgpt/cloud-worker-takeover-20261018`) förbereder befintlig review-only molnexekverare: bara Supabase servernyckel i skyddad miljö, obligatorisk modellväxel före claim, inga leverantörsnycklar i runnern. 37 adaptertester gröna. `docs/cloud/MOLNDRIFT.md` redovisar övertagande och kvarvarande hinder.
- **Ingen molnexekvering är aktiverad.** `EXECUTION_APPROVED=False` kvarstår. Claude: granska PR #10 och samordna skyddad GitHub Environment, kostnadsgrind för runnern, idempotent start och ett testat övertagande. Dagens adapter får bara skriva i `docs/cloud/` och räcker ännu inte för fulla projektbyggen. Uppdragen i felkön ska inte köras om automatiskt.

- Tillägg: PR #10 har nu en manuell `zeus-cloud-run.yml` bakom GitHub Environment `zeus-cloud` samt CODEOWNERS. Den kör i nuläget bara preflight eftersom `EXECUTION_APPROVED=False`; inga runtime-beroenden installeras eller uppdrag tas. Senaste branch-commit `a649d46904c25bd9d30ec583ab52d352d4951501`. Lokala adaptertester 37/37 med workerns befintliga lås- och statusskydd. Molnrunnerns externa kostnad måste få ett verifierat tak innan automatisk dispatch eller takeover.

- Tillägg: PR #10 spärrar nu även direkt modellfallback i `worker_v1_2.py` om växeln skulle stängas efter molnens förkontroll; adaptertesterna är 38/38. Branch-head `79c79b398ca6b1a8ecaa04c928e780452ccbf29f`. Exekveringsspärren ligger kvar.

- UI-justering efter molnbeslutet: privat Sites-version `2026-10-18-cloud-transition-v2`, källcommit `f268c77889e66319d09f303fb14c9963fccfb011`, visar tidigare underlag men döljer det trasiga filformuläret och genvägen tills molnkörningen är verifierad. Manuell idékortsregistrering finns kvar. GitHub PR #9 head `82d3b42c64319c28be1c852343e4d7a986b16ebb`. Inloggad visuell kontroll: pausmeddelande, historik och ingen uppladdningsknapp.

- 2026-10-18 · Jev-nyckel i Inställningar: Tobias påpekade att Jev saknades. Privat Sites-version `2026-10-18-jev-key-v1`, källcommit `6c1b79ceb88150317aeae9e4e620de24e933e990`, publicerad med status `succeeded`. Jev visas i väljaren och statusen säger `Sparad · pausad` / `Sparad · kontroll stöds ej`. Nyckeln sparas med befintlig `zeus_save_workspace_secret` i Vault; ingen nyckel lästes eller visades. GitHub PR #9 har UI-ändringen i branch-head `8d84c6ff70b12a77b5db9fc80375de600dec4174` (sitekällan kan innehålla andra osynkade ändringar; jämför före merge). För att backend ska godta sparandet kördes exakt `update public.zeus_workspaces set tillatna_leverantorer = array_append(tillatna_leverantorer, 'jev') where slug = 'zeus' and not ('jev' = any(tillatna_leverantorer)) returning slug, ('jev' = any(tillatna_leverantorer)) as jev_key_storage_allowed;`. Returnerade `zeus,true`; läskontroll bekräftade 0 Jev-rutter. Beslutslagrets anrop är fortsatt pausade; automatisk Jev-verifiering saknas. Kontroller: JavaScript-syntax, diff-check och privat deployment. Ingen testnyckel lades in.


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
