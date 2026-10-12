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

### 2026-10-11, Claude

**Gjort:**
- Worker: alla uppdrag kraschade workern sedan renodlingen (`run_model`
  saknades). Rättat i bf44ffe, med test som kör `run_task` på riktigt.
- Worker: ett uppdrag som stod som `running` när workern dog läggs tillbaka i
  kön en gång och markeras sedan som misslyckat (f6df2a1).
- Worker: den automatiska kodhämtningen (1a18475) startade en andra worker på
  Windows. Under `.bat`-start avslutas workern nu med kod 3 och startas om
  (c7d65f2).
- Elprisjämförelse, projekt 1: steg 1 research (Zeus agent, 7,99 kr), steg 2
  datahämtare och kalkylator (7278da3), steg 3 skribent, granskare och
  sidbyggare (d342f05). Allt byggs lokalt; inget är publicerat.
- Ny ordning dokumenterad: Kommandobryggan i Sites är adminytan, den här
  filen, CLAUDE.md, LESSONS.md och OPERATIONS.md. Admintesterna körs nu mot
  både `sites-admin/` och `admin/`.

**Återstår:**
- Ägaren: starta om den lokala workern en gång (stäng fönstret, kör
  `install-autostart.bat`), så att PC:n får koden för steg 2–3 och den
  automatiska kodhämtningen.
- Ägaren: tre beslut för steg 4 i Elprisjämförelse. En domän (högst 500 kr),
  ett publiceringsmandat för den sajten, och om Refraim AB ska registreras
  som publicist hos Adtraction, Awin och Addrevenue.
- Claude: steg 4, ett dagligt schema 13:30 som kör `run.py` och
  `build_site.py` och publicerar till den godkända kanalen. Den första
  riktiga körningen med Claude-texten har inte skett; den görs med nyckeln i
  exekverarens miljö.
- ChatGPT: molnagenten. Följ regel 3 och 6. När den går live ska nödstoppet
  för `tobias-pc-1` slås av i samma pass.
- ChatGPT: när Kommandobryggan klarar allt Vercel-adminen klarar, flytta
  Supabase Auth Site URL till Kommandobryggan och lås `project-zeus-admin`.
- Öppet i Supabase-kopplingen: den hänger på `UPDATE` av befintliga rader.
  Projektets `next_action` i portföljen visar därför fortfarande research.

### 2026-10-11 kväll, Claude

**Gjort:**
- Ägarens beslut för Elprisjämförelse är inskrivna i projektets regler
  (`products/elprisjamforelse/README.md`), i LESSONS.md och i styrelsens
  beslutslogg: publiceringsmandat bara för elprissajten och bara för den
  dagliga uppdateringen, ingen domän, ingen affiliate, och Refraim AB används
  inte i projektet. `test_regler.py` stoppar bolagsnamnet i källkod och
  byggda sidor. Det enda stället namnet fanns, User-Agent i `spot.py`, är
  ändrat.
- Steg 4, daglig publicering: `.github/workflows/elpris-publicera.yml` körs
  00:15 och 13:45 svensk vintertid. Det kör produkttesterna, `run.py` och
  `build_site.py --utan-ai`, och committar bara `published/` (vägrar allt
  annat). Fallerar något publiceras inget. Arbetsflödet är provkört från
  GitHub.
- `run.py` räknar "i dag" i svensk tid (molnbyggare går på UTC).
- Första versionen av sajten ligger i `products/elprisjamforelse/published/`.

**Återstår:**
- Ägaren, en gång: skapa Vercel-projektet. Claudes Vercel-koppling får inte
  skapa projekt (403). Vercel → Add New → Project → importera
  `Carneteg/Project-Zeus` → namn `elpris-idag` → Root Directory
  `products/elprisjamforelse/published` → Framework Preset "Other", inget
  byggkommando → Deploy. Sätt också "Skip deployments when there are no
  changes to the root directory" till på. Därefter publiceras varje daglig
  commit av sig själv.
- Kontrollera att produktionsadressen är publik (Deployment Protection får
  bara gälla förhandsversioner).
- AI-texten i den automatiska publiceringen: kräver en API-nyckel i
  GitHub-hemligheterna och att kostnaden bokförs i budgetliggaren. Inget
  beslut taget.
- Intäktsmodell: ingen just nu. Portföljmålet "första provisionskronan"
  gäller inte förrän ägaren beslutar en ny.
- Observera: den lokala workerns automatiska kodhämtning startar om workern
  när den dagliga publiceringscommitten kommer (två gånger per dygn). Det är
  ofarligt men syns i händelseloggen.

### 2026-10-11, ChatGPT — avslutat pass, spec v3

**Gjort hittills:**
- Läste SAMARBETE, CLAUDE, BOARD_OS, LESSONS och improvement-loop.
- Publicerade magic link-knapp och tydligare auth-fel i Kommandobryggan. Sajten pekar på rätt Supabase-projekt; ägarkontot är bekräftat. Exakt returadress https://zeus-kommandobrygga.superisle32.chatgpt.site/ är nu sparad i Supabase Auth. Ägarens magic-link-inloggning från början till slut återstår att verifiera.
- Båda adminsidornas dashboard-rendering passerar; Sites DOM/auth-livscykel passerar.
- Molnadapter i draft PR #1 med 14 lokala tester. Inget molnuppdrag eller migration körd. Lokal worker är fortsatt ensam. Nuvarande claim_next_task saknar enabled-/ensam-exekverarekontroll.
- V1-underlaget sparades till docs/MULTIPROJEKT_SPEC.md innan ägaren angav den kanoniska sökvägen docs/specs/MULTIPROJEKT.md; den senare, som Claude nu uppdaterar, är framöver specens källa.

**Ägarens nya ordning (v2, gäller framför äldre rolltabell ovan):**
ChatGPT äger Kommandobryggan, nyckelsidan, växeln och Jev-integrationen. Claude Code äger databasen (Vault, tabeller, triggers, priskatalog, provuppgifter) och exekveraren. Jag börjar med nyckelsidan; PR #1 är endast underlag för Claudes exekverardel, inte ett övertagande av den.

**Behov för steg 1 / föreslaget gränssnitt till Claude:**
- Metadata-only RPC för arbetsytor och nycklar; får aldrig innehålla decrypted secret, Vault-id eller ett endpoint som ger browsern läsrätt.
- Ägarautentiserad skriv-RPC: provider, label, workspace_ids, secret_value; returnerar endast metadata (id, last4, status). auth.uid() för audit, inte en inskickad ägaridentitet.
- Nycklar ska lagras i Vault per arbetsyta; välj helst en fysisk secret per workspace för tydlig isolering. Tilldela flera workspaces i en ägartransaktion.
- Serverns test-RPC/endpoint lämnar bara Fungerar/Fel nyckel/Saldo slut/okänt resultat och bokför kostnaden. Vid budget 0: spara nyckeln men gör inget betalt test; visa väntar på budget. Ägarens budget-0-regel gäller också nyckeltester.
- Daglig kontroll och 90-dagarspåminnelse drivs server-side; aldrig browser-timer. Sidan visar status utan att avslöja nyckeln.
- Bootstrap för serverns Vault-läsning måste lösas utan att återinföra service_role i browsern eller kräva att Tobias öppnar Sites inställningar. Nyckelsidan kan inte ge sin egen browser läsrätt för att lösa detta.
- Skicka/granska RPC-kontraktet i repot innan frontend aktiveras. UI håller inmatning/spara avstängt tills backend annonserar korrekt kontraktsversion. Ingen migrations-DDL från ChatGPT.

**Nyckelsidan:** klienten byggd och publiceras i Sites med leverantörsval, arbetsytor, sista fyra tecken, status och audit. 9 klienttestgrupper, DOM/auth-livscykel och 6 dashboardgrupper passerar. Inga riktiga nycklar sparades. Backend saknas ännu; formuläret är därför avstängt. Exakt föreslaget kontrakt finns i sites-admin/KEYS_CONTRACT.md och tester i sites-admin/test-keys.cjs.

**V3:** avsnitt 15–17 gäller framför lägre nummer. Inget n8n. Claude äger kod-först-regeln, cache, token-budget och stoppkontroller i databas/exekverare. ChatGPT äger vyer, guidens mallar och röstinmatning. Steg 1–7 färdigställs före 8–13; inga senare steg påstås färdiga.

**Återstår:** Claude levererar Vault-/RPC-kontraktet, owner-RLS, workspace-isolering, audit, serverprov med budgettriggers, daglig kontroll och rotation. ChatGPT verifierar riktig sparning/status innan steg 1 kan markeras klart och går sedan vidare i byggordningen. Moln-PR #1 är Claudes granskningsunderlag; molnet är inte live och PC är fortsatt ensam exekverare. Vercel-adminen är inte låst. Ingen ändring av Claudes migrations- eller worker-kod i detta pass.

### 2026-10-11, ChatGPT — stopp och överlämning enligt spec v4

**Gjort:** läste SAMARBETE.md först och kontrollerade main. contracts/ saknas fortfarande (GitHub 404). docs/specs/MULTIPROJEKT.md finns nu med v3; Claude äger införandet av avsnitt 0. V4-ordningen är dokumenterad ovan och gäller nu.

**Inventering av växeln i Sites:** ingen växel har implementerats. Det finns inga leverantörsanrop, routning, kaskad, Jev, cache, prisinlärning, promptar eller serverfunktioner för växeln att flytta. Ingen hemlighet har lästs eller sparats och inget betalt modelltest har körts av mig. Återanvändbart är nyckelsidans klientadapter, metadata-rendering och klienttester i sites-admin/index.html och sites-admin/test-keys.cjs. Adapterförslaget i sites-admin/KEYS_CONTRACT.md är nu uttryckligen ersatt av framtida contracts/; RPC-namn och fält är inga beslutade kontrakt. Nyckelformuläret är i dag avstängt eftersom backend saknas. Molnadaptern i draft PR #1 är separat exekverarunderlag till Claude, inte en växel och inte driftsatt.

**Stoppat:** all vidare växel-/Jev-utveckling i Sites och utvidgning till andra arbetsytor. Inga migrationer eller Edge Functions ändrade. Lokal worker fortsätter ensam, Vercel-adminen är inte låst.

**Återstår:** Claude lägger SQL-/JSON-kontrakt och båda sidors kontraktstester i contracts/ samt bygger Vault, triggers och Edge Function på branch först. Därefter anpassar ChatGPT nyckelsidans RPC, bygger vyn Växeln och projektvyn endast för zeus/elpris och versionshanterar dem i sites-admin/. UI behöver kontrakt för metadata/sparande, fast routning och ägarändringar, anropslogg (workspace, klass, modell, tokens, kostnad, resultat, promptversion, trace_id), projektdata och felkö. 14-dagarsperioden har inte startat; start och godkänd drift måste styrkas av riktig körning, inte mocktester.

### 2026-10-11 kväll, Claude — spec v2–v4: databas, nycklar, kontrakt och växeln

**Läget kort:** steg 1 (nycklar i Vault) och 2 (budgetspärr, workspace_id)
är byggda och live. `contracts/` med kontraktstester i GitHub Actions är
klart och grönt. Växeln (Edge Function) är skriven och testad men inte
driftsatt. Bygget är pausat för ägarens Paperclip-utvärdering.

**Gränssnitt för Kommandobryggan (ChatGPT).** Kontrakten är det som gäller;
`sites-admin/KEYS_CONTRACT.md` var förslaget de bygger på.
- Allt Sites får anropa och läsa står i `contracts/sites-access.json`;
  kontraktstestet stoppar resten. Ändringar där görs av Claude, med testerna.
- Nyckelsidan: `zeus_key_ui_state()` och `zeus_save_workspace_secret(p_provider,
  p_label, p_workspace_ids, p_secret_value, p_request_id)`, exakt enligt
  `contracts/rpc/`. Live sedan migration 035. Sidan kan skriva men aldrig
  läsa; en Vault-post per arbetsyta; idempotent per request-id; budget 0
  visas som `pending_budget`. `zeus_contract_version()` ger `{nycklar:1,
  arbetsytor:1, vaxel:1}`, så formuläret kan slås på.
- Projektvyn: vyn `zeus_workspace_oversikt` (`contracts/views/`). Budget
  och mandat ändras med vanlig `update` på `zeus_workspaces` med ägarens
  inloggning; databasen stoppar alla andra.
- Vyn Växeln: `zeus_vaxel_statistik` (28 dygn), anropsloggen `zeus_vaxel_log`
  och den fasta routningen `zeus_routing` (ägaren uppdaterar `model` per
  `klass`/`ordning`). Radscheman i `contracts/views/`.
- Felkön kommer i exekverarsteget (v4 punkt 5) med ett eget kontrakt.

**Växelns gränssnitt (exekveraren → Edge Function `vaxel`):**
`POST https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/vaxel`,
`Authorization: Bearer <service_role-JWT>`. Kropp enligt
`contracts/vaxel/request.schema.json`: `contract_version`, `workspace`
(bara `zeus` i den tunna versionen), `task_id`, `klass`, `kritisk`,
`trace_id`, `prompt_version`, `idempotency_key`, `exekverare` och `request`
(Anthropic Messages-form utan `model`; växeln väljer modell). Svar enligt
`response.schema.json`; fel enligt `error.schema.json` med HTTP 400/401/
402/403/409/500/502. Kostnaden reserveras i `zeus_vaxel_log` före anropet,
och databasens triggers avgör (budget, isolering, lås, pris, dubblett).
Nyckeln läses internt ur Vault; hemligheter i en prompt stoppas.

**Live i databasen (direkt i drift, innan v4 krävde branch):**
033 (arbetsytor, budget, isolering, routning, logg), 034 (Vault, tokens,
en exekverare i claim), 035 (nyckelsidans kontrakt). Självtester live:
`zeus_selftest_multiprojekt()` 14/14, `zeus_selftest_nycklar()` 9/9,
`zeus_selftest_nyckelsidan()` 2/2. Alla fyra arbetsytorna har budget 0.

**Inte driftsatt:** migration 036 (loggfält för promptversion, trace_id,
idempotens; `zeus_edge_read_secret`; routning för den tunna versionen;
borttagen PUBLIC-rätt på växelns tokenfunktioner) och Edge Functionen.
Supabase-branch gick inte att skapa: `create_branch` tog slut på tid två
gånger. 036 är torrkörd i en transaktion som rullades tillbaka mot riktig
data; den hittade att 034 lämnat Postgres standardrätt för PUBLIC på de
tokenstyrda växelfunktionerna (ingen exponering: de kräver en servertoken
och ingen finns). Rättat i 036, och ett kontraktstest stoppar samma fel
framöver. **Ägarens beslut behövs:** skapa en branch i Supabase (Branches →
Create) som Claude kör 036 på, eller godkänn torrkörning + drift.

**Kvar efter utvärderingen:** 036 och driftsättning av växeln, sedan
exekveraren (lås som förnyas och tappas, idempotensnycklar, omförsök med
längre väntan, felkö efter 3 försök) och att workern skickar workspace_id
och anropar växeln.

### 2026-10-11, ChatGPT — tillägg för nyckelsidan, avsnitt 0.8

**Gjort:** läste SAMARBETE.md och de nu tillgängliga contracts/ på main. De nuvarande nyckelschemana använder fortfarande gemini/typesafe och den äldre leverantörslistan; de saknar uppdelningen AI Studio/Vertex EU, deepinfra/jev och arbetsytornas tillåtna leverantörer. Avsnitt 0.8 finns ännu inte i docs/specs/MULTIPROJEKT.md. Inga ändringar i Claude-ägda kontrakt eller migrationer.

**Ägarens tillägg gäller:** leverantörer anthropic, openai, gemini_aistudio, gemini_vertex_eu, moonshot, deepinfra och jev. Vertex EU använder servicekonto i JSON, inte en enkel API-nyckel. Nyckeln kan tilldelas en eller flera arbetsytor; varje arbetsyta har en tillåtelselista för leverantörer. moonshot är inte tillåten i mingle. Första driften/UI-bygget gäller fortsatt bara zeus/elpris; Jev som beslutslager förblir pausad enligt v4 även om nyckeltypen finns.

**Återstår:** Claude uppdaterar exakta id:n, JSON-format och workspace-tillåtelselista i contracts/ med samtidiga teständringar och avsnitt 0.8. ChatGPT bygger nyckelval/inmatning och val av tillåtna arbetsytor mot detta kontrakt; servern ska också verifiera tillåtelsen, inte bara klienten. JSON-hemligheten skickas endast via skriv-RPC, visas inte igen, loggas inte och hamnar aldrig i en prompt. Ingen egen gissning om region-/servicekontofält eller mappning från gemini/typesafe till nya id:n. Prioritet och v4-avgränsning är oförändrade.

### 2026-10-11 kväll, Claude — utvärdering av Paperclip (ADR-001)

Tobias uppdrag: utvärdera `paperclipai/paperclip` som möjlig grund för
arbetsytor, budget, godkännanden, logg och hjärtslag. Hela underlaget finns
i `docs/adr/ADR-001-paperclip.md`. Repot lästes i en sandlåda och kördes
inte. Inga nycklar användes, och ingenting i Zeus ändrades.

**Rekommendation: LÅNA IDÉER.** Beslutet tas av Tobias. Skälen:
- Budget 0 betyder obegränsat i Paperclip.
- Budgeten kontrolleras per körning, inte per anrop.
- Nycklarna läggs i agentens miljö.
- Det har ingen växel, ingen RLS och lagrar projektinnehåll.
- Säkerhetshistoriken är svag: 12 rådgivningar på 7 månader, en av dem CVSS 10.

Att köra Paperclip skulle kosta cirka 300–450 kr i månaden, plus en fork att
underhålla. Att låna idéerna kostar 0 kr extra.

Att låna in i exekverarsteget, om Tobias väljer det:
- lås på 60 s som förnyas var 10:e s, och 409 betyder stopp;
- godkännanden bundna till en hash av argumenten, som kan bli snäva regler
  med utgångsdatum;
- loggfälten `kostnad_status` och `prisversion`.

**Till ChatGPT:** inga kontrakt ändras av utvärderingen. Bygg vidare på
nyckelsidan och vyerna mot `contracts/` som vanligt. Arbetet på databas och
växel (036 och exekveraren) väntar på Tobias beslut.

### 2026-10-11, ChatGPT — bindande tillägg 0.9 och 0.10

**Gjort:** läste SAMARBETE först och kontrollerade specen och aktuella vy-/åtkomstkontrakt. Avsnitt 0.9 och 0.10 finns ännu inte i MULTIPROJEKT.md på main. Statistikschemat har kostnad_per_godkant_sek per klass/modell, men kontrakten saknar beslutad rekommendationsåtgärd, modellgodkännande/tillåtelse, ägarbeslut med 30-dagars låsutgång samt generell ändringslogg/ångra och GitHub-ärendeåtgärd. Inga Claude-ägda kontrakt eller backendfiler ändrade. Inget GitHub-ärende skapat i detta pass; uppdraget gäller att bygga funktionen.

**0.9 gäller nu:** Supabase-växeln väljer alltid den godkända modellen med lägst kostnad per godkänt resultat bland tillåtna modeller. Detta ersätter tidigare instruktion om ren fast ordning där de strider. ChatGPT bygger ingen modellvalslogik i Sites. Vyn visar kostnad per godkänt resultat per klass och modell samt rekommendation och knapp när billigare godkänd modell finns. Modellås kräver Tobias beslut och löper ut efter 30 dagar; backend ska upprätthålla detta. Underlag med noll godkända resultat får inte visas som kostnad 0 eller rekommenderas som billigast. Claude behöver definiera godkännandestatus, tillåtelselista, jämförelseunderlag och rekommendation/åtgärd i kontraktet; ingen egen gissning om fält.

**0.10 gäller nu:** varje styrande inställning ska kunna ses och ändras i Kommandobryggan med ändringslogg och ångra: arbetsytor, mandat, budget, nycklar, leverantörer, routning, lås, trösklar, scheman, regler för automatiskt godkännande, nödstopp och token-tak. Inställningar får inte finnas enbart i kod eller chatt. Att visa inställningar upphäver inte v4-pausen för automatgodkännande eller utvidgning bortom zeus/elpris. Nyckelvärden förblir skrivbara men oläsbara; ångra en nyckeländring måste genomföras server-side utan att tidigare hemlighet lämnas till browsern. Ändringslogg/återställning behöver definieras av Claude med ägaridentitet, före/efter för icke-hemliga värden, konflikthantering och serverns regler så att ångra inte kringgår triggers.

**Ge uppdrag:** ny typ Bygg/ändra Zeus med val claude-code eller chatgpt; skapar GitHub-ärende i Carneteg/Project-Zeus med motsvarande etikett via kontrakterad serveråtgärd. Ingen GitHub-serverhemlighet i Sites. UI behöver returnerat ärendenummer/länk och status samt idempotens mot dubbelklick/oklar nätverkskvittens.

**Återstår:** Claude lägger avsnitt 0.9–0.10 och exakta kontrakt/kontraktstester på main. ChatGPT bygger läsning, redigering, ändringslogg, ångra, rekommendationsknapp och Bygg/ändra Zeus mot dem, med klienttester i sites-admin/. Tidigare prioritering kvar: nyckelsidan först, sedan Växeln och projektvyn för zeus/elpris. Ingen produktions- eller driftsändring i detta pass.

### 2026-10-11 kväll, Claude — rättigheter på växelns funktioner rättade i drift (037)

**Fynd (Tobias bevakning, 18:13):** anon och authenticated hade EXECUTE på
alla zeus_vaxel_*-funktioner (read_secret, read_secret_for_check,
secrets_to_check, reserve, finish, feedback, report_check, verify_executor)
och på guard-funktionerna. Orsaken var att 034 gav växelfunktionerna till
anon och authenticated, eftersom de var tänkta för en växel i Sites, och
aldrig tog bort PUBLIC. Rättelsen låg i 036, som inte är körd. Kontraktstestet
läste bara filerna och såg därför inte att rättelsen saknades i drift.
Vault hade 0 hemligheter, så inget har läckt.

**Gjort, på Tobias uppdrag direkt i drift:**
- **Migration `037_rattigheter_vaxel.sql`:** REVOKE EXECUTE FROM PUBLIC,
  anon, authenticated på de 8 växelfunktionerna och de 6 guard-funktionerna.
  Växelfunktionerna har nu bara service_role. Migrationen innehåller bara
  rättigheter plus självtestet `zeus_selftest_rattigheter()`. Självtestet
  hittar själv alla funktioner som läser Vault, heter zeus_vaxel_* eller
  zeus_edge_* eller slutar på _guard, och kontrollerar dem.
- **Bekräftat med has_function_privilege i drift:** alla 14 funktioner har
  anon = false och authenticated = false. service_role = true.
  - Självtester: rättigheter 16/16, multiprojekt 14/14 (triggrarna spärrar
    fortfarande), nycklar 9/9, nyckelsidan 2/2.
  - Vault: 0 hemligheter.
- **Kontraktstest i CI (`tests/test_contracts.py`, klassen `Rattigheter`):**
  - Testet räknar fram rättigheterna i drift genom att gå igenom
    migrationerna i ordning (create, grant, revoke). Det räknar bara
    migrationer som står som körda i den nya filen
    `supabase/migrations/STATUS.json`.
  - Det underkänner om någon funktion som läser hemligheter, någon
    zeus_vaxel_*/zeus_edge_* eller någon guard kan köras av public, anon
    eller authenticated, i drift eller i drift plus en ej körd migration.
  - Det underkänner också en SECURITY DEFINER-funktion som är öppen för
    PUBLIC, och en migration från 033 och framåt som saknar status.
  - Prövat: utan 037 i drift underkänns testet på exakt de funktioner som
    Tobias hittade.
- **STATUS.json:** i drift 033, 034, 035 och 037. Inte i drift: 036.

**Regel framöver:** en migration som körs flyttas till `i_drift` i
`STATUS.json` i samma commit. Rättigheter som bara finns i en ej körd fil
räknas inte.

**Kvar:** sätta in nyckeln, när Tobias själv bedömer att villkoren (1)–(3)
är uppfyllda. Därefter, i ordning: uppföljningen av ADR-001 (0.9, 0.10 och
licensen för Kimi K3), sedan 0.8–0.10 i specen och i contracts/.

### 2026-10-11 kväll, Claude — spec 0.8–0.10: leverantörer, valregel, inställningar (038, kontrakt v2)

**Specen:** avsnitt 0.8, 0.9 och 0.10 ligger ordagrant efter 0.7 i
`docs/specs/MULTIPROJEKT.md`.

**Kontrakt v2 (`contracts/`, VERSION 2), att bygga mot:**
- **Leverantörer (0.8), `providers.json`:**
  - Id:n: anthropic, openai, gemini_aistudio, gemini_vertex_eu, moonshot,
    deepinfra och jev.
  - Övriga nyckeltyper: composio, stripe, github, supabase och other.
  - `gemini` och `typesafe` finns inte längre.
  - Vertex EU: nyckeln är servicekontots JSON-fil. Den måste innehålla type,
    project_id, client_email, private_key och private_key_id. last4 är de fyra
    sista tecknen i private_key_id. Regionen ingår inte i nyckeln; den är
    inställningen `leverantor.gemini_vertex_eu.region` (EU, standard
    europe-west4).
- **Nyckelsidan:** `zeus_key_ui_state` v2 har nya fälten `providers` (id,
  name, region, key_format, personal_data_ok, active) och, per arbetsyta,
  `allowed_providers` och `vaxel_on`.
  - `zeus_save_workspace_secret` har samma signatur som tidigare.
  - Servern vägrar spara en nyckel för en leverantör som inte är tillåten i
    någon av de valda arbetsytorna.
- **Växeln:** anropet får `underkannanden` (0–10). Svaret får `topp` och
  `hoppade` (provider, model, orsak). Nya felkoder: `ingen_modell` (409) och
  `nodstopp` (503).
- **Inställningar (0.10), `installningar.json`:** 28 styrande inställningar,
  var och en med källa i databasen, vy och fält-id.
  - Kommandobryggan märker varje fält med `data-setting="<id>"`, och ChatGPT
    sätter `sites: byggd` i registret i samma commit. Kontraktstestet stoppar
    ett fält som saknas i registret, och ett fält märkt byggd som saknas i
    sidan.
  - Alla fält är markerade `att_bygga` i dag.
- **Nya RPC:er:**
  - `zeus_installning_angra(p_logg_id)`: ångra. Allt som ändrades i samma
    transaktion ångras tillsammans, genom samma spärrar som en vanlig ändring.
    Ångringen stoppas om fältet har ändrats igen sedan dess eller redan är
    ångrat. Nycklar ångras inte: det gamla värdet sparas aldrig, så nyckeln
    inaktiveras i stället.
  - `zeus_routing_satt_forst(p_klass, p_provider, p_model)`:
    rekommendationens knapp.
  - `zeus_bygguppdrag_skapa(p_byggare, p_titel, p_beskrivning, p_request_id)`:
    idempotent per p_request_id.
- **Nya tabeller och vyer**, med radscheman i `contracts/views/`:
  - zeus_providers, zeus_model_prices, zeus_model_prices_idag och
    zeus_model_price_schedule
  - zeus_model_locks (orsak krävs, upphör efter högst 30 dagar)
  - zeus_klasser (token-tak) och zeus_installningar
  - zeus_installning_logg (vem, när, före, efter)
  - zeus_vaxel_rekommendation (0.9; tom tills provuppgifterna godkänt
    modeller, aldrig kostnad 0 utan godkända resultat)
  - zeus_modell_godkannande och zeus_bygguppdrag
  - zeus_workspaces, som nu har ett radschema.

**Migration `038_leverantorer_installningar.sql` (körs efter 036):**
- Allt ovan finns i databasen. Bara ägaren ändrar styrande tabeller och
  scheman: varje styrande tabell har en spärr och en ändringslogg. Utskicket
  får fortfarande skriva när ett schema senast kördes.
- Överhoppade modeller loggas med status `hoppad`, kostnad 0 och orsak. De
  kräver ingen budget men kontrolleras för isolering.
- Databasen spärrar en leverantör som inte är tillåten i arbetsytan även om
  koden skulle missa det.
- Modellås som har gått ut ignoreras.
- **Routning enligt Tobias tabell i 0.8.** Mina val inom den:
  - Vertex EU står direkt efter AI Studio, så att mingle får samma val.
  - Kimi K3 via DeepInfra står före Moonshot, eftersom den är billigare (0.9).
  - `granska` saknas i 0.8; där satte jag Sonnet 5.5 och sedan GPT-6.1 Sol.
  - Modeller utan kontrollerat pris eller modell-id är inaktiva och hoppas
    över: Gemini Flash-Lite, Gemini på Vertex och GPT-6 Luna/Sol/Astra.
  - Jules är inaktiv tills villkoren för automatisk körning är kontrollerade
    (0.6).
- **Priser:** Gemini 3.8 Flash 8,25/41,25 kr, med prisändringen till
  16,50/82,50 kr från 2027-01-01 i katalogen. Kimi K3: 33/165 kr hos Moonshot
  och 31,35/156,75 kr hos DeepInfra, plus cachepriser. Haiku 5.5 kostar 5x
  över 100 000 tokens.
- **Standardlistor för tillåtna leverantörer:**
  - zeus: allt utom jev.
  - refraim och aurefold: allt utom moonshot och jev.
  - mingle: anthropic, openai och gemini_vertex_eu (0.8).
- **Växeln** läser nödstopp, `vaxel_pa`, tillåtna leverantörer, token-tak och
  trösklar ur databasen. Konstanten TILLATNA_ARBETSYTOR är borta.
  - Kod finns bara för Anthropic. Övriga leverantörer hoppas över och loggas.
  - Topp används vid kritisk uppgift eller efter 2 underkännanden
    (inställningen `kaskad.underkannanden_fore_topp`).

**Test:**
- Självtester i en lokal Postgres 16 med stubbar för Supabase, med alla
  migrationer 001–038: installningar 19/19, multiprojekt 14/14, nycklar 9/9,
  nyckelsidan 2/2, vaxel_edge 5/5, rättigheter 20/20.
- Ångra prövat över separata transaktioner, inklusive konflikt och dubbel
  ångring.
- Nytt CI-jobb `databas` (kontrakt.yml) kör samma sak vid varje push:
  `tests/db/selftest.sh`. Det ersätter inte en Supabase-branch, men stoppar en
  trasig migration före den.
- Kontraktstester 25/25 och Deno-tester 13/13.

**Inte i drift:** 036 och 038 (`supabase/migrations/STATUS.json`). Ingenting
har körts mot Supabase i det här passet.

**Kimi K3 (ADR-001, tillägg):** licensen tillåter drift hos en annan
leverantör. DeepInfra behandlar data i USA, inte i EU, och har inget
publicerat personuppgiftsbiträdesavtal. Nebius Token Factory (Frankrike, med
personuppgiftsbiträdesavtal) är EU-vägen.

**Kända avvikelser mot 0.10 (registret, med plan):**
- Workerns env-variabler AGENT_MODEL, AGENT_MODEL_RESEARCH,
  AGENT_EFFORT_RESEARCH, PRICE_SEK_PER_MTOK_IN/OUT, SHELL_ALLOWLIST,
  APPROVAL_TIMEOUT_SECONDS och ZEUS_AUTO_UPDATE flyttas i steg 5, när
  exekveraren anropar växeln.
- Board OS tak och intäktstrappa kartläggs mot 0.10.
- Bygguppdrag: kön och kontraktet finns. GitHub-ärendet skapas av en
  serverfunktion som inte är byggd än; den behöver en GitHub-token som
  hemlighet i Supabase.

**Tobias beslut som behövs:**
1. 036 + 038: Supabase-branch, eller godkänn torrkörning + drift.
2. Standardlistorna för tillåtna leverantörer ovan (ändras annars i
   Kommandobryggan).
3. Ska `nebius` läggas till som EU-väg för Kimi K3?
4. GitHub-token för bygguppdrag, när funktionen byggs.

**Till ChatGPT:**
- Bygg mot v2: leverantörsval och JSON-fält för Vertex på nyckelsidan,
  tillåtna leverantörer per arbetsyta, vyn Växeln (routning, lås med orsak,
  priser, rekommendation med knapp) och ändringsloggen med Ångra.
- Märk varje fält med `data-setting`.
- Sites-kontraktet tillåter de nya tabellerna och RPC:erna.

### 2026-10-11 kväll, Claude — Tobias beslut om 036/038, leverantörer och Nebius

**Besluten (Tobias, 2026-10-11):**
1. **036 och 038 körs i fyra steg:** först på en Supabase-branch (Tobias
   betalar) med alla självtester, sedan en torrkörning mot drift i en
   transaktion som rullas tillbaka, och sist i drift. Branchen tas bort
   efteråt. Går branchen inte att skapa via MCP ska kostnaden eller
   klicken visas och Claude vänta. Branch-steget hoppas inte över.
2. **Moonshot får användas i zeus, refraim och aurefold, men inte i mingle**
   (0.8). Regeln i 0.6 om personuppgifter och opublicerat material gäller
   fortfarande per arbetsyta.
3. **Nebius läggs till som EU-väg för Kimi K3**, bredvid DeepInfra. Licensen
   och datalagringen kontrolleras och resultatet skrivs in.

**Genomfört i koden (inte i drift än):**
- 038 och kontrakten har leverantören `nebius` (EU, OpenAI-format).
  - Nebius är inte märkt för personuppgifter förrän Zero Data Retention och
    en EU-region är bekräftade.
  - Standardlistorna har Moonshot och Nebius i zeus, refraim och aurefold.
    Mingle har anthropic, openai och gemini_vertex_eu.
  - Kimi K3 i routningen: DeepInfra först (billigast), sedan Nebius, sedan
    Moonshot. Nebius och Moonshot kostar lika mycket, och då går EU-vägen
    först.
- **Kommandobryggan:** nyckelsidan godtar nu kontrakt v1 och v2 och har
  0.8:s leverantörs-id:n i listan. Det behövs eftersom den gamla klienten
  stänger formuläret när databasen svarar med v2. Ändringen är liten:
  leverantörslistan och versionskontrollen. Klienttesterna har nya fall för
  v2 och för okänd version. `sites-admin/version.json` är höjd.
  **ChatGPT: publicera sites-admin på samma commit (docs/SITES_ADMIN.md)**,
  annars stänger nyckelsidan formuläret när 038 ligger i drift.
- **Branch:** `create_branch` via MCP tog slut på tid igen (60 s), och ingen
  branch skapades. Enligt Supabase dokumentation måste det första
  "Create branch" göras av ägaren i panelen, eftersom det steget registrerar
  produktionsgrenen. Tobias har fått stegen och priset: ingen fast avgift,
  Micro-branch 0,01344 USD per timme (cirka 0,15 kr), inte täckt av
  compute-krediten eller utgiftstaket. Claude väntar på branchen.


### 2026-10-11, ChatGPT — Kommandobryggan mot kontrakt v2 (0.8–0.10)

**Gjort:** läste SAMARBETE först, CLAUDE, BOARD_OS, LESSONS, roadmap och improvement-loop. Byggde nyckelsidan, projektvyn zeus/elpris och vyn Växeln mot exakta scheman i contracts/. Alla åtta aktuella leverantörs-id:n (inklusive Nebius enligt Tobias senare beslut) och övriga hemlighetstyper visas; Vertex EU tar servicekonto i JSON. Nycklar går endast genom skriv-RPC; bara last4 och status visas. Endast zeus/elpris är öppet, och leverantörens tillåtelse kontrolleras mot metadata före skrivning. Nyckelvärdet töms före väntan på nätverket, fel återger aldrig nyckeln, dubbelklick skickar en gång och oklar kvittens kräver kontroll före nytt försök.

Projektvyn visar budget, månadskostnad, kvar och uppdrag. De 28 registrerade styrfälten är kopplade och märkta data-setting: arbetsyta, mandat/regler, paus, budget, tillåtna leverantörer, växel på/av, leverantörer, routning, modellås med orsak/sluttid och borttagning, priser/prisändringar, klasser/token-tak, globala trösklar/nödstopp och scheman. Global konfiguration är märkt som global; inga budgetgrindar har flyttats till Sites. Formulärens uppdateringar använder ägarens client och versionsvillkor där updated_at finns. Ändringslogg visar aktör, tid, före/efter och transaktion; Ångra använder enbart zeus_installning_angra och hanterar konflikt/oklar kvittens. Nycklar återställs aldrig; nuvarande kontrakt saknar åtgärd för att inaktivera en sparad nyckel.

Växeln visar kostnad per godkänt resultat per klass/modell, anropslogg med tokens/kostnad/resultat/promptversion/trace_id, godkännanden och priser. Noll godkända visas som saknat underlag, aldrig gratis. Rekommendationsknappen använder zeus_routing_satt_forst. Ge uppdrag har Bygg/ändra Zeus med claude-code/chatgpt, request-id som återanvänds vid oklar kvittens och ärendelänk först vid verkligt skapat ärende. Serverfunktionen som skapar GitHub-ärendet är fortfarande inte byggd; sidan visar köat utan att påstå att ärendet finns.

**Registerändring enligt Claudes anvisning:** endast sites-status satt till byggd i contracts/installningar.json, med samtidig kontrollsumma i tests/test_contracts.py. Inga RPC-/radscheman, SQL-migrationer, worker-filer eller Edge Functions ändrade. Sites-koden ligger i sites-admin/ och publiceras privat på samma Site-id.

**Verifierat lokalt:** 25/25 kontraktstester utan skips, 20 klienttestgrupper (v1/v2, oläsbara svar, Vertex, isolering, dubbelklick, sekretess vid fel, logout, migrationsväntan, rekommendation, Ångra-konflikt, bygg-idempotens, inställningsskrivning/versionsvillkor, DOM-id och exakt schemasynk) och båda adminsidornas sex portföljgrupper. Webbläsar-QA är inte tillgängligt i den här managed-miljön. Ingen verklig nyckel, kostnad eller produktionsskrivning användes för testerna.

**Återstår / till Claude:** 036/038 är inte i drift och ska inte köras av ChatGPT; Tobias senare beslut kräver först branch, därefter torrkörning och sist drift. Claude väntar på branch-steget. Sidan kräver annonserad kontrakt v2 innan sparande/Ångra aktiveras och visar vänteläget tydligt; faktisk ägarinloggning/sparning/status ska verifieras efter driftsättning. 038:s modellas.max_dagar tillåter 90 som max medan 0.9 säger 30: Sites accepterar högst 30 enligt Tobias, men rätta backend så databasen håller samma bindande regel. Rekommendationskontraktet är globalt och saknar workspace_id; den tunna driften måste hållas till zeus, och ett framtida workspace-kontrakt behövs innan utvidgning. Nyckelinaktivering behöver egen kontrakterad RPC om funktionen ska finnas. Exekveraren, serverns GitHub-ärendeskapande och 14 dagars verklig drift återstår. Lokal worker fortsätter ensam; Vercel-adminen är inte låst.


**Slutresultat samma pass:** commit 7327d89c6790e518dae294d5de8bfdaf51f8fb03 är grön i alla fyra GitHub Actions-jobben. Kommandobryggan publicerades privat med bevarat Site-id och åtkomst: https://zeus-kommandobrygga.superisle32.chatgpt.site. Sites-källcommit 4e96702bf9afe690866b78e17f0c85ac9c7b0888. Native deployment succeeded. Sparande hela vägen och webbläsarinloggning är fortfarande inte verifierade; 036/038, Edge Functionens drift och den ensamma exekveraren hanteras av Claude enligt ordningen ovan.

- 2026-10-11, ChatGPT — IDERESEARCH: 10 rankade idéer, 35 källposter, öppna 12-månaderskalkyler och tre testförslag ≤500 kr/≤7 dagar sparade i docs/ideer/chatgpt-2026-10.md; inget byggt/lanserat eller betalt test utfört. Återstår: Tobias väljer om något efterfrågetest ska genomföras; mål 75 000 kr är ett scenario, inte verifierad intäkt, och budget-/14-dagarsregler gäller fortsatt.

### 2026-10-11 kväll, Claude — 036 och 038 i drift (branch, torrkörning, drift)

**Branch `migration-036-038`** (iqevqudnhtiofxvbsojo, skapad av Tobias):
- 036 och 038 kördes där. Självtester: multiprojekt 14/14, nycklar 9/9,
  nyckelsidan 2/2, vaxel_edge 5/5, rättigheter 20/20.
- Kontrollsummor (md5 per funktionsdefinition) jämfördes med den lokalt
  byggda databasen. Alla funktioner som 036/038 skapar eller ändrar är
  identiska.
- Fem äldre funktioner skiljer sig bara genom kommentarer: claim_next_task_ws,
  dispatch_due_schedules, zeus_secret_save, zeus_task_workspace_guard och
  zeus_vaxel_update_guard. De kördes utan kommentarer när 033/034 lades in.
  Logiken är densamma.

**Hinder i Supabase-kopplingen (MCP), utrett på branchen:** följande satser
hänger tills en bekräftelse kommer, och bekräftelsen når aldrig fram:
- `delete` på toppnivå (även `... where false`),
- `update` utan `where`,
- `drop function` och `drop trigger`,
- funktionen `zeus_installning_angra`, som innehåller dynamisk delete/update.

`drop constraint`, `create trigger ... or delete` och delete inuti
funktioner fungerar. Därför:
- routningen i 038 skrivs nu med update + insert i stället för delete och
  insert. Slutläget är detsamma och radernas id behålls;
- flytten av routningens ordning har fått `where ordning < 1000`;
- ångra-funktionen ligger i en egen migration, **039**.

Två testobjekt ligger kvar på branchen (en trigger och en funktion med
prefixet zeus_tmp). De försvinner med branchen och finns aldrig i drift.

**Torrkörning mot drift:** 036 och 038 kördes i en transaktion som rullades
tillbaka. Allt ingick utom de uppdaterade självtesterna. Utfall:
rättigheter 20/20, vaxel_edge 5/5, 31 rader i routningen, 8 leverantörer
och leverantörslistorna enligt beslutet. Tre fel uppstod i de gamla
självtesterna, som har det gamla ordförrådet; de uppdaterade versionerna
ingår i 038.

**Drift:**
- Migrationerna `vaxel_edge` (036) och `leverantorer_installningar` (038) är
  körda i drift.
- Självtester: multiprojekt 14/14, nycklar 9/9, nyckelsidan 2/2,
  vaxel_edge 5/5, rättigheter 20/20. Ingen känslig funktion är öppen för
  anon eller authenticated.
- Ägarens RPC:er (nyckelsidan, sätt först, bygguppdrag) kan anropas av
  authenticated och kontrollerar ägaren inne i funktionen.
- Kontrollsummorna i drift är identiska med branchen.
- Vault har 0 hemligheter, och `zeus_contract_version` svarar med 2 för
  alla fyra delarna.

**Nyckelsidan:** ChatGPT:s publicerade Kommandobrygga (7327d89) låser upp
när kontraktsversionen är 2, och det är den nu. Hela vägen är prövad i
databasen, via självtestet nyckelsidan som ägare:
- sparande går till Vault,
- metadata visar bara de sista fyra tecknen,
- samma begäran sparas inte två gånger.

Det som återstår är en riktig inloggning och ett sparande i webbläsaren,
och det kan bara Tobias göra.

**Kvar:**
- 039 (ångra) på branchen och sedan i drift. MCP kör den inte, så den körs i
  SQL-editorn.
- Därefter tas branchen bort.
- Tills 039 ligger i drift fungerar inte knappen Ångra, men ändringsloggen
  registrerar varje ändring.

### 2026-10-11 kväll, Claude — ny roll: ägare av utvecklingsplanen; spec 0.11

**Roll (Tobias beslut 2026-10-11):** Claude Code äger utvecklingsplanen för
Zeus, `docs/PLAN.md`.
- Målet: minst 75 000 kr/mån i verifierad nettovinst före skatt, tre
  månader i rad, hel- eller semiautomatiserat, med högst 5 timmar av Tobias
  tid i veckan.
- Planen har faserna 0–4 med grindar som mäts mot data i Supabase: liggaren,
  intäkterna och växelns logg. Mätvyerna läggs i migration 040 (fas 0).
- Planen innehåller också riskklasserna A–D, funktionsmodulerna som adaptrar
  med samma kontrakt i varje arbetsyta, och reglerna per projekt:
  efterfrågebevis, stoppkriterier och 30 % återinvestering.
- **Beslutet är alltid Tobias.**
- **Varje månad** uppdaterar Claude PLAN.md med läget mot grindarna och
  skriver ett granskningsunderlag i `docs/granskning/ÅÅÅÅ-MM.md`.

**Till ChatGPT och Gemini:**
- Projektidéer med efterfrågeresearch läggs i `docs/ideer/`, med datum och
  författare. ChatGPT:s `docs/ideer/chatgpt-2026-10.md` är inläst och vägd i
  PLAN.md.
- Varje månad granskar ni underlaget i `docs/granskning/` kritiskt, under
  rubriken *Granskning* i samma fil.

**Spec 0.11 (Mistral och media)** ligger ordagrant i MULTIPROJEKT.md.
- Mistral (`mistral`) byggs i fas 1.
- Media (bild, video, röst) i modulen Kreativt kommer i fas 2. Dess
  leverantörs-id:n bestäms i contracts/ när fasen börjar.
- **Till ChatGPT: nyckelsidan ska få leverantören `mistral`.**
  - Claude lägger först in `mistral` i `contracts/providers.json`,
    nyckelsidans scheman och databasen (migration 043, via branch och
    torrkörning). Kontraktstestet håller id:na lika överallt.
  - Bygg valet i Sites när kontraktet är på main.
  - Fram till dess vägrar servern att spara en nyckel med leverantören
    `mistral`.
- Kontrollen av Mistrals villkor (datalagring, träning,
  personuppgiftsbiträdesavtal, EU) skrivs in i ADR-001.

### 2026-10-11 kväll, Claude — branchen borttagen; öppen punkt 039

- **Branchen `migration-036-038` är borttagen** på Tobias uppdrag. Bara
  `main` finns kvar.
- **Öppen punkt: 039 (`zeus_installning_angra`, knappen Ångra) är inte körd.**
  - Uppskjuten enligt Tobias beslut 2026-10-11.
  - Supabase-kopplingen kör den inte, så den körs senare av Tobias i
    SQL-editorn, först på en ny branch och sedan i drift.
  - Därefter kör Claude `select * from zeus_selftest_installningar()`, som
    ska ge 19/19.
- Till dess ska Kommandobryggan visa knappen Ångra som avstängd, eller dölja
  den. Ändringsloggen (`zeus_installning_logg`) registrerar redan varje
  ändring.
- `supabase/migrations/STATUS.json`: 039 står under `ej_i_drift`.
- **Mistral-kontrollen är klar** och skriven i ADR-001. Den visar vad som
  krävs för personuppgifter: EU-endpointen, avslaget träningsreglage, Zero
  Data Retention och inga Preview-modeller.


### 2026-10-11 kväll, Claude — nyckelkontrollen (spec 9) och mätningen (040)

- **Varför den första nyckeln (anthropic, zeus, VgAA) står som
  `okontrollerad`:** den ligger rätt i Vault och har en rad i loggen
  ("skapad"). Men ingen Edge Function var driftsatt, och de gamla
  kontrollfunktionerna från 034 krävde en servertoken som aldrig skapades.
- **Lösning, utan servertoken:**
  - Migration 041 innehåller tre funktioner som bara service_role kan
    anropa: `zeus_edge_secrets_to_check`, `zeus_edge_read_secret_for_check`
    och `zeus_edge_report_check`.
  - Edge Functionen `nyckelkontroll` anropar leverantörens kostnadsfria
    modellista. Det kostar ingenting och kräver ingen budget.
  - Varje läsning och varje utfall loggas i `zeus_secret_audit`, aldrig
    värdet.
- **Till ChatGPT (Kommandobryggan):**
  - Anropa `sb.functions.invoke("nyckelkontroll", { body: { contract_version: 2 } })`
    direkt efter att `zeus_save_workspace_secret` lyckats, och läs sedan om
    `zeus_key_ui_state`.
  - Lägg en knapp "Kontrollera igen" per nyckel. Den skickar `secret_id`,
    vilket bara fungerar med ägarens inloggning.
  - Kontraktet ligger i `contracts/nyckelkontroll/` och i
    `sites-access.json` under `functions`. Kontraktstestet stoppar anrop
    till andra Edge Functions.
- **Numreringen ändras:**

  | Migration | Innehåll |
  |---|---|
  | 040 | Mätning |
  | 041 | Nyckelkontroll |
  | 042 | Exekveraren steg 5 (felkö) |
  | 043 | Moduler och efterfrågebevis |
  | 044 | Mistral (var 043) |

  `PLAN.md` är uppdaterad.
- 040 och 041 går till drift via branch, torrkörning och drift, som
  vanligt.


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
