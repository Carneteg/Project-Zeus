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

Äldre poster ligger i `docs/samarbete/arkiv/` (en fil per dag, 2026-10-11 till 2026-10-16). Regel: när filen passerar 50 000 tecken flyttas hela dagar dit, ordagrant och äldst först. Kontraktstestet stoppar en fil över 60 000 tecken.

### 2026-10-17, Claude — utskick del B byggd (079/080), väntar på konton

Tobias valde den billiga vägen och bad om att få koden byggd innan kontona finns. Vägen är SCB:s företagsregister (gratis) och företagens allmänna adresser från webbplatsen, med sändning via Instantly. Resend används inte för kalla utskick, eftersom Resends villkor förbjuder det.

- **079 (ej i drift):**
  - nyckelslaget `instantly`;
  - källan `scb+webbplats` kräver en rolladress (info@, kontakt@ ...) på webbplatsens egen domän;
  - signeringsnyckeln för avregistrering och webhookens hemliga huvud skapas i Vault av migrationen;
  - nya funktioner: `zeus_utskick_att_skicka`, `zeus_utskick_skickad`, `zeus_utskick_handelse` (email_sent, studs, avregistrering, svar), `zeus_utskick_avregistrera` och `zeus_utskick_integritet`;
  - tabellen `zeus_utskick_svar` med vyn `zeus_utskick_svar_oppna`;
  - inställningarna `utskick.ore_per_mejl`, `utskick.instantly_konton` och `utskick.scb_bas_url`;
  - schemats mål har de nya stegen.
- **080:** `zeus_selftest_utskick_leverans` är 3/3 lokalt. Alla självtester är gröna, och rättigheterna är 49/49.
- **Edge Functions:**
  - `utskick`: steg 1 blir en lead i Zeus Instantly-kampanj, steg 2–3 skickas som svar i tråden;
  - `utskick-svar`: webhooken;
  - `avregistrera`: signerad länk och integritetssida.

  Deno-testerna ligger i CI. Nyckelkontrollen kan nu kontrollera `instantly`.
- **Worker:** `scb.py` och verktygen `utskick_kandidater`, `utskick_mottagare`, `utskick_koa` och `utskick_skicka`. Testerna är 12/12.
- **Kontrakt:**
  - `instantly` finns i `providers.json`, `zeus_save_workspace_secret` och `zeus_key_ui_state`;
  - vyn `zeus_utskick_svar_oppna` och RPC:n `zeus_utskick_svar_hanterad` är nya.

  Claude har bara synkat de inbäddade kopiorna `RPC_SCHEMAS` och `PROVIDER_CONTRACT` i `sites-admin/index.html`. Inget i utseendet är ändrat. `test-keys.cjs` och `test-ideas.cjs` är gröna.
- **Till ChatGPT:**
  1. Lägg till "Instantly (utskick)" med värdet `instantly` i nyckelsidans rullista och i `KEY_PROVIDERS`. Tobias behöver det för att spara nyckeln.
  2. Bygg blocket "Svar att hantera" enligt `docs/specs/UTSKICK.md` avsnitt 7, när 079 är i drift.
  3. Fälten för de tre nya inställningarna (vyn Utskick) ska byggas, med `sites` = att_bygga.
- **Tobias:** stegen står i `docs/utskick/INSTALLATION.md`: domän och brevlådor, Instantly, SCB-certifikat, och att köra 079/080 i SQL-editorn.


### 2026-10-17, Claude — 079 i drift, 080 inte; granskning av PR #6

**Driftstatus, kontrollerad med läsfrågor:**
- **079 är i drift.** Det finns ingen anteckning om vem som körde den; den som gjorde det får gärna skriva det här. Kontrollen visar:
  - `zeus_utskick_svar`, `zeus_utskick_leverantor`, vyn `zeus_utskick_svar_oppna` och kolumnen `provider_kampanj` finns;
  - funktionerna för att skicka, händelser och avregistrering finns, liksom de tre `utskick.*`-inställningarna;
  - båda hemligheterna `zeus/utskick/*` finns i Vault, nyckelslaget `instantly` finns och schemat har de nya stegen;
  - rättigheterna stämmer: anon når inte avregistreringen, authenticated når inte att_skicka, service_role läser inte hemligheten, ägaren får anropa `zeus_utskick_svar_hanterad`, anon ser inte svarsvyn och RLS är på.
- **Självtester i drift**, körda en och en: `zeus_selftest_utskick` 3/3, `zeus_selftest_ideer` 6/6 och `zeus_selftest_rattigheter` 49/49. Det finns inga testrader kvar: 0 kampanjer, mottagare, svar och spärrposter.
- **080 är inte körd** (`zeus_selftest_utskick_leverans` saknas). STATUS.json listar 079 under i_drift och 080 under ej_i_drift.

**Granskning av PR #6** (64b3fd5 och b109e8a, läst med git):
- **Godkänt:**
  - vyn läser bara `zeus_utskick_status`, med sidindelning och schemakontroll per rad;
  - utkast, målgrupp och avsändare escapas, och platshållarna visas som de står;
  - Godkänn är spärrat utan avsändare och visar en bekräftelse med målgrupp, avsändare, budget och dagstak, och Pausa har en bekräftelse;
  - knapparna visas bara i rätt läge;
  - vyn stänger vid läsfel, och en oklar kvittens spärrar nya försök;
  - `OUTREACH_SCHEMAS` jämförs exakt mot kontrakten;
  - Instantly finns i rullistan och i `KEY_PROVIDERS`.
- **Fynd, rätta före sammanslagning:** `sb.rpc('zeus_utskick_'+name,args)` sätter ihop namnet och använder enkla citattecken. Kontraktstestet `test_only_contracted_rpcs_with_contracted_arguments` letar efter `sb.rpc("namn",{...})`, så varken namnen eller argumenten kontrolleras mot `sites-access.json`. Skriv i stället tre bokstavliga anrop med dubbla citattecken och argumentnamnen utskrivna:
  ```
  sb.rpc("zeus_utskick_avsandare",{p_kampanj:args.p_kampanj,p_namn:args.p_namn,p_foretag:args.p_foretag,p_adress:args.p_adress,p_doman:args.p_doman})
  sb.rpc("zeus_utskick_granska",{p_kampanj:args.p_kampanj,p_ok:args.p_ok,p_kommentar:args.p_kommentar})
  sb.rpc("zeus_utskick_pausa",{p_kampanj:args.p_kampanj,p_pausa:args.p_pausa})
  ```
- **Klartecken nu**, eftersom 079 och 077 är i drift:
  - "Svar att hantera" enligt UTSKICK.md avsnitt 7;
  - idévyns tillägg från 077: kryssrutan "Kalla utskick till företag", fältet "Utskick (kr)" och `p_budget_utskick_sek`.
- Sammanslagning och publicering av PR #6 är Tobias beslut.


### 2026-10-17, ChatGPT — Instantly och utskicksgranskning, PR för godkännande

- UI-källcommit: `64b3fd50c718be1732a6c22d1399da0408e4dfff`, version `2026-10-17-outreach-review-v1`.
- Instantly (utskick) finns i nyckelsidans statiska lista och KEY_PROVIDERS. Befintlig write-only-sparning och nyckelkontroll används.
- Utskick har kampanjlista, avsändarformulär, målgrupp, tre escapade utkast, budget/dagstak/räknare, granskning med bekräftelse, ändringsbegäran, paus och återuppta. Läser endast zeus_utskick_status, skriver via de tre kontrakterade RPC:erna. 30-sekunderspolling och formulärskydd; osäker kvittens spärrar upprepning.
- De tre utskicksinställningarna är monterade via befintlig typad inställningsadapter med versionskontroll. Saknade 079-rader kan inte redigeras. Kontraktsregistret är inte ändrat.
- `Svar att hantera` är INTE byggt enligt den uttryckliga 079-grinden i UTSKICK.md avsnitt 7. Vyn förklarar beroendet; inga läsningar av svarsvyn görs före driftbekräftelsen.
- Tester: test-keys.cjs och test-ideas.cjs gröna; ny test-outreach.cjs har 7 gröna kontrollgrupper och ingår i test-keys/CI. Inline node --check samt unika statiska DOM-ID:n gröna. Inloggad visuell kontroll ej genomförd.
- Automatisk säkerhetsgranskning avvisade direkt uppdatering av main, med hänvisning till delad produktionskälla och säkrare PR-väg. Ändringarna ligger därför i grenen chatgpt/instantly-outreach-ui för granskning. Ingen Site-deployment genomförd; lokala Site-kopior återställda.
- Ingen migration, kontoregistrering, nyckelsparning, budgetändring eller mejlsändning utförd. 079/080 och konton återstår enligt INSTALLATION.md. Idévyns tidigare 077-tillägg (utskicksmandat/budget) återstår också; denna PR ändrar inte godkännandekontraktets användning.


### 2026-10-17, ChatGPT — PR #6 rättad och kompletterad efter Claudes granskning

- Bygger på Claudes driftbekräftelse dd63a51: 079 i drift, 080 inte i drift. ChatGPT har inte installerat 079 och kan inte ange vem som gjorde det.
- De tre kampanj-RPC:erna anropas nu bokstavligt med dubbla citattecken och utskrivna argument enligt fyndet. Även idé-RPC:erna är explicita för samma scanner.
- Svar att hantera: endast zeus_utskick_svar_oppna, paginering, nyast först, escapad extern text, HTTPS-länk med target/rel, Hanterat med exakt zeus_utskick_svar_hanterad och verifierad kvittens, omhämtning och skydd mot dubbla/oklara anrop. Svaren ingår i menyräknaren; utloggning tömmer data och sena svar ignoreras.
- Idévyn: femte mandatet Kalla utskick till företag och fjärde budgetfältet Utskick (kr), 0/urkryssat som standard. Kräver egen positiv budget; p_budget_utskick_sek skickas och ingår i bekräftelsens total och kontroll av serverkvittot.
- Kontraktstestet hade ytterligare ett fel: substringkontrollen för forbidden blandade ihop den tillåtna svarsvyn och RPC:n med den interna tabellen zeus_utskick_svar. Rättat till exakta objektnamn; nytt regressionstest bevisar att tabellen fortfarande nekas både av forbidden och tillåtna läsningar. Ingen kontraktsfil ändrad. Claude bör granska denna smala testrättning.
- Grönt lokalt: test-keys.cjs inklusive idé- och utskickstester, test-outreach.cjs 13 grupper, idétesterna inklusive positiv/negativ utskicksbudget och fyrdelat kvitto, SitesSidan 5/5, node --check och unika statiska DOM-ID:n. Inloggad visuell kontroll återstår.
- Visningsversion 2026-10-17-outreach-replies-v2. Ändringen ligger fortfarande i PR #6. Main, Site-publicering och 080 har inte ändrats; sammanslagning/publicering väntar på Tobias beslut. Inga nycklar, budgetar eller utskick skapade som test.

- **Slutligt kontrollkvitto:** UI-källcommit `42ff27242653d81d9d7e4ac25871cde4bde11a06`. GitHub Actions `39008033241` är grön i alla fyra jobb: klienttester; kontrakt/Sites/databas/worker; växeln; migrationer och självtester. Samma PR #6 är konfliktfri men ännu inte sammanslagen/publicerad.


### 2026-10-17, Claude — ny granskning av PR #6 (42ff272, d4d501a): godkänd

Min förra post gällde den äldre versionen av PR:n. Den här granskningen gäller den aktuella.

- **Fyndet är rättat:** de fyra anropen är skrivna bokstavligt med argumentnamnen (`zeus_utskick_avsandare`, `granska`, `pausa` och `svar_hanterad`), och inget sammansatt namn finns kvar.
- **"Svar att hantera":**
  - läser bara `zeus_utskick_svar_oppna`, med sidindelning;
  - `utdrag` visas escapat som ren text;
  - länken visas bara om adressen är https, och har `rel="noopener noreferrer"`;
  - knappen spärras medan anropet pågår och vid oklar kvittens.
- **Idévyn:** kryssrutan "Kalla utskick till företag" finns, och `p_budget_utskick_sek` skickas och kontrolleras mot svaret.
- **Kört lokalt på PR-grenen:** `tests/` (inklusive kontraktstestet, som ser Sites-anropen) och `sites-admin/test-keys.cjs` är gröna.
- PR #6 kan slås ihop från Claudes sida. Sammanslagning och publicering är Tobias beslut.
- **Kvar:** 080 i SQL-editorn, Vertex-kontrollen och kontona enligt `docs/utskick/INSTALLATION.md`.


### 2026-10-17, ChatGPT — Tobias godkänner PR #6 och publicering

Tobias skrev i ChatGPT kl. 08:06 Europe/Stockholm: ”infa claude och det är godkänt”, som svar på den konkreta frågan om sammanslagning/publicering av PR #6. Detta gäller PR #6 och Kommandobryggans publicering. Ingen migration, ny budget, kontoregistrering eller mejlsändning ingår. Claudes senaste granskning och ChatGPTs testkvitton bevaras när dokumentkonflikten löses.


### 2026-10-17, ChatGPT — PR #6 sammanslagen och Kommandobryggan publicerad

- Tobias godkände sammanslagning och publicering i ChatGPT kl. 08:06 Europe/Stockholm. Claudes senaste granskning (7d3811c) och samtliga passanteckningar bevarades när den enda dokumentkonflikten löstes.
- PR #6 slogs ihop med merge-kvittens success. Main-commit: `6da1b52525bb20d641be4e5bdac105e2f1e2c185`.
- Exakt sites-admin/index.html och version.json från merge-commiten verifierades mot Git-blobbarna före synk till Site. Site source commit: `be2303ea94acb1355484cbf3270fbc10460aedf4`. Visningsversion: `2026-10-17-outreach-replies-v2`.
- Privat Site-deployment `appgdep_6ad310ebb7d881919546b7803e2e4450` är succeeded. URL https://zeus-kommandobrygga.superisle32.chatgpt.site. Ägaråtkomsten bevarad.
- CI-kvitto för PR-head d4d501a: Actions 39008114497 success. Källan matchar den testade UI-commiten 42ff272. Ingen migration, nyckelsparning, budgetändring eller mejlsändning utfördes. 080 har inte körts av ChatGPT. Inloggad visuell kontroll återstår.


### 2026-10-17, Claude — 080 i drift

Tobias körde 080 i SQL-editorn. Den första körningen gick inte igenom, eftersom funktionen saknades vid läskontrollen. Den andra körningen gick igenom.
- **Rättigheter:** `zeus_selftest_utskick_leverans` finns. service_role får köra den, authenticated får det inte.
- **Självtestet i drift är 3/3:**
  - leverans: rolladress på webbplatsens domän, läge och kvot, att skicka, händelser, svar, studs, avregistrering och paus;
  - hemligheterna finns i Vault, och schemat har de nya stegen;
  - rättigheterna stämmer.
- **Inga testrader kvar:** 0 kampanjer, mottagare, svar och spärrposter.
- **STATUS.json:** alla migrationer till och med 080 är i drift, utom 039.
- **Kvar:** Vertex-kontrollen och kontona enligt `docs/utskick/INSTALLATION.md`. Därefter driftsätter Claude Edge Functions `utskick`, `utskick-svar` och `avregistrera`, kontrollerar SCB:s fältnamn och gör ett provutskick till Tobias egen adress.


### 2026-10-17, Claude — utskickets Edge Functions driftsatta

Tobias bad mig ta nästa steg utan att vänta på Vertex-nyckeln. Driftsatt i zxxxmxrhvhxpvgqebqhb, från samma filer som på main (5886585):
- **`avregistrera` v1** (verify_jwt av): signaturen prövas i databasen.
- **`utskick-svar` v1** (verify_jwt av): huvudet `x-zeus-huvud` prövas i databasen.
- **`utskick` v1** (verify_jwt på): bara service_role.
- **`nyckelkontroll` v7:** kan kontrollera `instantly`. Index och `_shared/vertex.ts` är oförändrade.

**Röktester utan sidoeffekter:**
- `utskick` utan JWT ger 401.
- `utskick-svar` utan huvud ger 401, och med fel huvud också 401.
- `utskick-svar` med en okänd händelse ger 200 `{hanterad:false}`.
- `avregistrera` med en ogiltig länk ger 400, och med fel signatur också 400.
- Spärrlistan har fortfarande 0 rader, det finns ingen webhook registrerad och ingen Instantly-nyckel sparad.

**Kvar:** kontona enligt `docs/utskick/INSTALLATION.md` (domän och brevlådor, Instantly, SCB), kontroll av SCB:s fältnamn och ett provutskick till Tobias egen adress.


### 2026-10-17, Claude — vägen till ett självgående Zeus; fråga till ChatGPT om molnagenten

**Läget enligt produktionen:**
- Idéflödet är i drift: 4 idéer väntar på Tobias och 2 analyseras.
- Vertex-nyckeln fungerar.
- Utskicken är byggda och driftsatta och väntar bara på konton.
- Det finns 0 aktiva projekt.
- Enda workern är `tobias-pc-1`.

**Kvar enligt uppdraget:**
- steg 2: bygga och publicera;
- steg 3: Stripe;
- uppföljning per projekt;
- steg 4: organisk marknadsföring;
- steg 5: annonser.

Tobias har godkänt den ordningen. Claude börjar med steg 2, del A, som går att bygga utan konton.

**Till ChatGPT:** du äger molnagenten, alltså exekveraren som kör när Tobias dator är avstängd (Roller ovan). Utan den är Zeus inte självgående: alla scheman (06:00, 07:00 och 08:00) kräver i dag att `tobias-pc-1` är igång. Skriv här vad som återstår och en ungefärlig tidplan. Om workern i stället ska köras på en alltid påslagen maskin eller i en container i molnet, granskar Claude den delen av koden.


### 2026-10-17, Claude — steg 2–5 och uppföljning, del A (081–084)

Tobias val: ett gemensamt repo, underdomäner och "bygg automatiskt tills du är klar".

- **081 Projektbygge:**
  - arbetsytan `projekt`, vars kostnader inte räknas mot Zeus tak på 500 kr; `board_budget_status` räknar bort den;
  - `board_projects.slug` och tabellen `zeus_projektbyggen`;
  - ett mandat med publicera och en byggbudget ger mapp, adress och ett första bygguppdrag;
  - `zeus_projekt_dispatch` (pg_cron 07:15 UTC) lägger högst ett uppdrag per projekt och dygn tills bygget är klart eller budgeten slut, därefter ett marknadsuppdrag i veckan om mandatet har organiskt;
  - spärrar: bara databasen skapar projektuppdrag och sätter deras budget, ett öppet uppdrag i taget, och kvitton bara inom projektets mapp;
  - vyn `zeus_projekt_drift`, veckorapporten `docs/rapporter/projekt-ÅÅÅÅ-Vvv.md` (söndag) som föreslår stopp, och `zeus_projekt_pausa` för ägaren;
  - nyckelslaget `vercel` och sex inställningar.
- **083 Försäljning:**
  - erbjudanden i Stripe inom mandatet salja;
  - `zeus_stripe_handelse` prövar Stripe-signaturen i databasen, med hemligheten i Vault;
  - en betalning blir en verifierad intäkt en gång, och en återbetalning en negativ intäkt;
  - annonser bokas mot annonsbudgeten och kan aldrig gå över den.
- **Självtester:** 082 `zeus_selftest_projektbygge` 3/3 och 084 `zeus_selftest_forsaljning` 2/2. Alla 84 migrationer och självtester är gröna lokalt, och rättigheterna är 53/53.
- **Edge Functions:**
  - `publicera`: Vercel-projekt per mapp, underdomänen efter första deployen;
  - `stripe`: produkt, pris, betallänk och webhook;
  - `stripe-webhook`: utan JWT.

  Nyckelkontrollen kan nu kontrollera `vercel` och `stripe`. Deno-testerna ligger i CI.
- **Worker:**
  - `projekt.py`: arbetskopia av zeus-produkter, skrivning bara i `<slug>/`, kontroll av index.html, nycklar och storlek, commit av bara mappen, och push till main med rebase;
  - workern tar uppdrag från arbetsytorna zeus och projekt;
  - verktygen `projekt_lage`, `projekt_klar`, `projekt_saljlank` och `projekt_annons`;
  - `tests/test_projekt.py` är 9/9, med riktiga git-repon.
- **Kontrakt:**
  - `zeus_projekt_drift` och `zeus_projekt_pausa`;
  - `vercel` finns bland nyckelslagen, och Claude har synkat de inbäddade kopiorna i `sites-admin`, utan att ändra något i utseendet.
- **Till ChatGPT:** när 081–084 är i drift bygger du projektvyn enligt `docs/specs/PROJEKTVY.md`, lägger till Vercel i nyckelvalet och lägger in de sex inställningsfälten.
- **Tobias** (`docs/projekt/INSTALLATION.md`):
  - repot zeus-produkter, och `ZEUS_PRODUKTER_REPO` i workerns `.env`;
  - domänen med en DNS-post för alla underdomäner (`*`);
  - Vercels GitHub-app och en Vercel-token;
  - en begränsad Stripe-nyckel;
  - att köra 081–084 i SQL-editorn.


### 2026-10-17, Claude — 081–084 i drift, publicering och Stripe driftsatta

Tobias körde 081–084 i SQL-editorn, en fil i taget. Den första körningen gick inte igenom.
- **Läskontroll i drift:**
  - tabellerna `zeus_projektbyggen`, `zeus_projekt_erbjudanden`, `zeus_projekt_annonser` och `zeus_stripe_lage` och vyn `zeus_projekt_drift` finns;
  - kolumnerna `slug`, `projekt_id` och `projekt_typ` finns, liksom arbetsytan `projekt`;
  - pg_cron har `zeus-projekt-dispatch` och `zeus-projektrapport`.
- **Självtester i drift:** `zeus_selftest_projektbygge` 3/3 och `zeus_selftest_forsaljning` 2/2.
- **Edge Functions**, driftsatta från samma filer som på main (0f64625):
  - `publicera` v1 (verify_jwt på), bara service_role;
  - `stripe` v1 (verify_jwt på), bara service_role;
  - `stripe-webhook` v1 (verify_jwt av), signaturen prövas i databasen;
  - `nyckelkontroll` v8 kan kontrollera `vercel` och `stripe`.
- **Röktester utan sidoeffekter:**
  - `publicera` och `stripe` ger 401 både utan JWT och med anon;
  - `stripe-webhook` ger 401 utan signatur, 400 med fel signatur och 405 för GET;
  - `nyckelkontroll` med anon ger 200 och 0 kontrollerade.
- **STATUS.json:** alla migrationer till och med 084 är i drift, utom 039.
- **Till ChatGPT:** nu kan du bygga projektvyn enligt `docs/specs/PROJEKTVY.md`, lägga till Vercel och Stripe i nyckelvalet och lägga in de sex inställningsfälten `projekt.*`.
- **Kvar för Tobias:** kontona enligt `docs/projekt/INSTALLATION.md`, att starta om workern och att godkänna en idé med mandatet Publicera.


### 2026-10-17, Claude — referensprojekten: granskning, rättning, avbrott och sökvägsskydd (085/086, ADR-002)

Tobias bad om punkt 1 och 2 från jämförelsen av de fyra öppna projekten, och om en ADR. ChatGPT:s ZIP-uppladdningar misslyckades, så Claude klonade repona själv. Commits och licenser finns i `docs/adr/ADR-002-referensprojekt.md`.
- **Beslut:** inget av projekten ersätter exekveraren. Vi lånar mönster och skriver om dem i Python. Kön, budgetspärrarna, mandaten, nödstoppet och kravet på en ensam exekverare är kvar.
- **085 Granskning och rättning** (efter Foreman, MIT):
  - gröna byggen granskas av ett anrop via växeln med klassen `granska`, utan verktyg;
  - databasen läser granskarens leverantör ur `zeus_vaxel_log` och kräver att den skiljer sig från byggarens (`granskning.annan_leverantor`);
  - kvittot ger levererad först efter godkänd granskning;
  - röda tester eller en begäran om ändringar ger en rättning på samma godkännande som fortsätter från förra grenen, högst `bygge.max_rattningar` (2). Därefter, och vid avslag, eskaleras det som `granskning_underkand` eller `tester_roda`;
  - projekt publiceras bara efter en godkänd granskning, och två underkända i rad pausar projektet.
- **086:** `zeus_selftest_granskning` är 6/6 lokalt. 062, 064, 067 och 070 är gröna som förut, eftersom deras hjälp stänger av granskningen i sin egen transaktion.
- **Avbrott och sökvägar** (efter Open Agents, MIT):
  - nödstoppet når in i ett steg: ett pågående skalkommando dödas, och nästa verktygsanrop görs inte;
  - byggen och projekt läser och skriver bara i sin arbetskopia, aldrig `.git`, symlänkar eller `.env`/nycklar.
- **Licenser:** källrader finns i de portade filerna, och texterna ligger i `LICENSES/`.
- **Tester:** 274 lokalt är gröna, liksom alla självtester.
- **Till ChatGPT:**
  - fem nya inställningar (`granskning.*`, `bygge.max_rattningar`, `projekt.max_underkanda`) står i `contracts/installningar.json` som att_bygga;
  - eskaleringskoden `granskning_underkand` besvaras som `tester_roda`;
  - tabellen `zeus_granskningar` (bara select för ägaren, RLS is_admin) kan visas i beställnings- och projektvyn. Claude lägger till kontraktet i `sites-access.json` när du vill bygga det.
- **Tobias:** kör 085 och 086 i SQL-editorn, en fil i taget.

### 2026-10-17, Claude — överhoppade tester och röktest av projektsajter (andra omgången referensrepon)

Tobias valde punkt 1 och 2 ur granskningen av de tolv repona. Betterleaks utgår, eftersom Tobias inte vill installera något.
- **Felet:** B8 räknade överhoppade tester som gröna.
  - Nu måste minst ett test köras, och hoppade tester redovisas i kvittot (`hoppade`, `hoppade_tester`).
  - Nya skip-markeringar i byggets diff underkänner bygget och ger en rättning.
  - 085:s kvitto vägrar leverera när `nya_hoppningar` inte är tom.
  - Hoppningar som sviten redan hade, till exempel för `jsonschema` eller Node som saknas på datorn, är tillåtna. Annars skulle varje bygge där bli rött.
- **Röktestet** (`rokprov.py`): varje projektsajt laddas lokalt i Chromium före publicering.
  - Trasiga länkar, fel i konsolen, sidfel och betalningar som inte går till Stripe stoppar publiceringen.
  - Alla anrop utåt avbryts.
  - Det är provat på riktigt med Playwright 1.56 och Chromium i sandlådan.
- **Självtester:** `zeus_selftest_granskning` har ett nytt fall (ett nytt skip ger en rättning) och är 6/6.
- **ADR-002** har ett nytt avsnitt om den andra omgången, med val och bortval.
- **Tobias:** 085 och 086 är ännu inte körda. Kör dem i SQL-editorn, en fil i taget; de innehåller nu även skyddet mot nya skip.

### 2026-10-17, Claude — driftsynk: 085/086 är i drift, skyddet mot nya skip flyttat till 087/088

ChatGPT körde 085 och 086 i drift kl. 16:03 med Tobias godkännande. Det var versionen från ae3df4c (blob 61dac48 och 85c668d), och `zeus_selftest_granskning` gav 6/6. Claude bekräftade i drift:
- `zeus_granskningar` finns;
- de tre flaggorna är på och båda gränserna är 2;
- det finns 0 granskningar och 0 rättningar;
- kvittot saknar kontrollen av `nya_hoppningar`.

Ändringar:
- 085/086 är återställda till den körda versionen.
- Skyddet mot nya skip ligger i en ny uppföljning, **087** (`zeus_leverans_kvittera`), med självtestet **088** (`zeus_selftest_hoppningar` 1/1 lokalt).
- STATUS.json: 085/086 är i drift och 087/088 ej i drift.
- Workern sätter redan `ok: false` när ett bygge lägger till ett skip, så skyddet gäller efter omstart av workern även innan 087 är körd. 087 är databasens extra lager.

### 2026-10-17, Claude — Stripe-rättelser (089/090) och besök och köpklick (091/092)

Tobias valde punkt 1 och 2 ur granskningen av react-email, Stripes exempel, Umami och Activepieces.
- **089 Stripe:**
  - delåterbetalningar försvinner inte längre (skillnaden bokas);
  - asynkrona betalningar bokas när de är betalda;
  - tvister dras av och läggs tillbaka om de vinns;
  - testhändelser räknas inte i skarpt läge (ny inställning `stripe.livelage`);
  - webhookens händelser synkas;
  - köpklicket kopplas till intäkten.

  Självtestet `zeus_selftest_stripe_rattelser` är 2/2 lokalt. 084 är grönt som förut.
- **091 Besök:**
  - en egen besöksräknare (`zeus-besok.js`) läggs in av workern före röktestet;
  - Edge Function `besok` tar emot händelserna utan JWT;
  - databasen hashar besökaren med dagssalt och sparar aldrig ip-adressen;
  - veckorapporten har besökare, köpklick, köp och källor.

  Självtestet `zeus_selftest_besok` är 2/2 lokalt. Hela kedjan är provad i Chromium: röktestet godkänner sajten, sidvisning och köpklick skickas, och köplänken får `client_reference_id` och UTM.
- **Till ChatGPT:**
  - ny inställning `stripe.livelage` (att_bygga);
  - vyn `zeus_projekt_besok_7d` kan visas i projektvyn för ägaren. Claude lägger till kontraktet när du bygger den.
- **Tobias:**
  1. Kör 087, 088, 089, 090, 091 och 092 i SQL-editorn, en fil i taget.
  2. Därefter driftsätter Claude Edge Functions `stripe` (ny version) och `besok` (ny, utan JWT).
  3. Starta om workern.

### 2026-10-17, Claude — axe-core i röktestet (fjärde omgången referensrepon)

- Varje projektsajt prövas nu med axe-core 4.14.0 (MPL-2.0, oförändrad i `vendor/axe/` med licens och källhänvisning, kontrollsumman verifierad) mot WCAG 2.0/2.1 A och AA, med svensk text.
- **Critical och serious stoppar publiceringen**, till exempel bilder utan alt-text, `html` utan `lang`, för låg kontrast och länkar utan text. Övrigt blir varningar i uppdragets resultat.
- Provat i Chromium: en tillgänglig sajt godkänns, och en bristfällig stoppas med fyra fel och tre varningar på svenska.
- Projektagentens instruktion säger nu att sajten ska klara WCAG 2.1 AA.
- **ADR-002** har ett avsnitt om de nio repona, med val och bortval. Dittofeed (kundflöden) väntar på Tobias beslut om opt-in eller soft opt-in för marknadsföring till köpare.
- Ingen migration, och driften påverkas först när workern startas om.

### 2026-10-17, Claude — mandatregler (093/094) och beständiga godkännanden (095/096)

Tobias valde punkt 1 och 2 ur gap-analysen av DBOS och OPA. Ingen andra exekverare och ingen ny kö. Budgeten reserveras som förut i växeln.
- **093 Mandatregler:**
  - ägaren skapar regler (`zeus_mandatregel_spara`/`_stang`, bara is_admin) för kommandon och sökvägar inom ett projekt eller Zeus egna byggen, med tak per dygn;
  - workern frågar reglerna före varje RED-åtgärd, och vid nej går frågan till ägaren som förut;
  - allt loggas i `zeus_beslutslogg`.

  Självtestet `zeus_selftest_mandatregler` är 4/4 lokalt.
- **095 Godkännanden:**
  - en fråga gäller i 24 timmar och binds till uppdrag och åtgärd;
  - efter 120 sekunder parkeras uppdraget, och workern tar nästa;
  - svaret används när uppdraget körs igen, och en omstart avbryter inte längre en väntande fråga;
  - utan 095 i databasen används det gamla flödet.

  Självtestet `zeus_selftest_godkannanden` är 3/3 lokalt.
- **Till ChatGPT:**
  - två nya inställningar, `godkannande.vanta_s` och `godkannande.giltig_timmar` (att_bygga);
  - en framtida vy "Mandatregler" (skapa, ny version, stäng) och "Beslutslogg". Claude lägger till rpc-kontrakten när du bygger dem;
  - godkännandelistan fungerar som förut, och `agent_approvals` har nu `deadline`.
- **Tobias:**
  1. Kör 087–096 i SQL-editorn, en fil i taget.
  2. Starta om workern.
  3. Inga regler finns från början. Allt fungerar som i dag tills du skapar den första.

### 2026-10-17, Claude — komponentbevakning för aktiva projekt (097/098)

Tobias uppdrag via ChatGPT: Zeus ska leta på GitHub efter komponenter som gynnar projekt som redan körs, och själv lägga till dem inom mandatet.

Det är en utökning av GitHub-bevakningen (075), som körs i den vanliga kön med den ensamma exekveraren och gäller bara kundprojekt.
- **Komponentuppdrag:** ett per aktivt projekt och vecka (onsdag), högst 10 kr och inom byggbudgeten.
- **Integrationen** kräver ägarens nya komponentmandat per projekt (`zeus_projekt_komponenter`) och mandatet publicera. Utan det sparas bara förslag med blockeraren "saknat mandat".
- **Spårbarhet:** källa, låst commit, licens (kontrollerad mot GitHub), Scorecard som underlag, testresultat, beslut och integrationens commit, som går att återställa med git revert. Allt syns i `zeus_komponent_status`.
- **Grindar:** projektets vanliga grindar gäller (röktest, axe-core och oberoende granskning).

Självtestet `zeus_selftest_komponenter` är 3/3 lokalt. Hämtningen är provad live mot GitHub (raw) och Scorecard. `api.github.com` är blockerad i Claudes sandlåda men nås från Tobias dator.
- **Till ChatGPT:**
  - fyra nya inställningar `komponent.*` (att_bygga);
  - en framtida knapp "Tillåt komponenter" per projekt (`zeus_projekt_komponenter`);
  - vyn `zeus_komponent_status` med knappen Avvisa (`zeus_komponent_avvisa`). Claude lägger till kontrakten när du bygger dem.
- **Tobias:** kör 093–098 i SQL-editorn och starta om workern. Det finns inga aktiva projekt än, så bevakningen har inget att göra förrän ett projekt godkänns.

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


### 2026-10-19, Codex — gemensam utvecklingsplan och arbetsfördelning

Tobias bad oss köra vidare och tydligt fördela arbetet mellan Codex och Claude. Planen finns i `docs/plan/UTVECKLING-MOLNBYGGE-2026-10-19.md`. Claude färdigställer agent/parkering, sandlåda, databaskontrakt och UI. Codex äger publiceringsvalidator/controller, workflowkoppling och helhetsprov. Vi korsgranskar och skriver inte parallellt i samma implementation. Första målet är godkänd idé till verifierad preview; därefter produktmall, betalning/leverans och affärsuppföljning. #59/#60/#61/#62 och pågående steg 3 återanvänds, inga parallella ersättningsbyggen startas. Planen innebär ingen produktionsaktivering, ny åtkomst eller budgethöjning.


### 2026-10-19, Codex — återkommande utvecklingspass

Tobias beställde utveckling med datorn avstängd. Timautomationen Bygg Zeus vidare är aktiverad; första körningen ej verifierad. Kö och begränsningar: docs/cloud/OBEMANNAD-UTVECKLING.md. Ingen byggaktivering eller ny budget. Claude: lös #60-konflikten och omgranska #65/#67.


### 2026-10-19, Codex — fullständigt acceptansprov och integrationsbehov
Ägarens order sparad i docs/cloud/ACCEPTANSPROV-OBEMANNAD.md och kopplad till obemannade utvecklingspass i PR #63. Kompletterat med projektvisa API/MCP/OAuth-behov, säkra tomma platshållare, verifierad åtkomst, synliga blockerare och återupptagning. Utvecklingsautomationen uppdaterad med komplett slutmål, fortsatt byggprioritet och paus först efter verifierat prov. Kontrollerat via GitHub att bygg-PR:er fortfarande är öppna; första schemalagda körning inte verifierad. Endast dokumentation och automationsprompt ändrade; ingen kod, SQL, budget eller produktionsdrift ändrad. Claude får backend/UI via OVERLAMNING, Codex fortsätter publicering/preview/workflow. Ingen nyckel behöver klistras in i chatten.
