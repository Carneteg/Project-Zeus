# Läget och planen för Zeus

**Läs den här filen före varje nytt uppdrag** (Tobias 2026-11-07). Den gäller alla som arbetar i repot: Claude,
Zeus egna byggare och granskare, och andra assistenter och modeller. Den är den gemensamma, aktuella planen.

**Planen är information, inte ett uppdrag** (Tobias 2026-11-07). Ingen modell eller assistent agerar på något i
den – bygger, granskar, mergar, kör i drift eller ändrar något – utan godkännande från Zeus koordinator. Arbete
börjar bara från ett uppdrag som koordinatorn har gett (en order eller ett uppdrag i Zeus, eller koordinatorns
uttryckliga uppdrag på en PR). Vem som är koordinator står i [`docs/OVERLAMNING.md`](../OVERLAMNING.md) (Tobias 2026-11-05: Claude är
koordinator och granskare); `docs/SAMARBETE.md` har ännu kvar en äldre rollbeskrivning. Ser du något i planen som borde göras, föreslå det för koordinatorn i stället för att göra det. Claude uppdaterar
den i en PR vid varje milstolpe (en merge, en körning i drift, ett nytt beslut från Tobias eller en ny spärr),
så att planen här alltid är den rätta.

Sanningen är fortfarande GitHub `main` och Supabase-projektet `zxxxmxrhvhxpvgqebqhb`: vilka migrationer som är i
drift står i [`supabase/migrations/STATUS.json`](../../supabase/migrations/STATUS.json). Säger filen här något annat
än STATUS.json eller databasen gäller de, och filen rättas. Styrningen står i [`UPPDRAG.md`](UPPDRAG.md) och
[`AUTONOMI.md`](AUTONOMI.md). Den här filen ändrar inga av deras regler; den enda regeln den själv bär är Tobias
regel om hur planen får användas (nedan).

**Senast uppdaterad:** 2026-11-07 efter #641, main `85fa987` (Codex övertagande nedan; Claudes handoff bevarad som daterat underlag). Tider i svensk tid om inte UTC anges.

## Codex övertagande — verifierat 2026-11-07

Tobias beslut **16:38 är permanent**: Codex samordnar och bygger Zeus. Claude är oberoende granskare på begäran.
Byggaren lämnar ingen slut-ACK på sitt eget arbete; en skickad begäran räknas inte som mottagning eller granskning.
Statusen nedan ersätter äldre roll- och kötexter där de krockar. `STATUS.json`, databasen och PR:ernas senaste
head/CI är fortfarande källorna till faktiskt läge.

### Bygge, granskning och nästa handling

| Arbete | Verifierat vid denna uppdatering | Ansvar / väntar på |
|---|---|---|
| #643 Vercels ignoreCommand | Mergad `3c1e5c6` efter Claude ACK på `a12cfc27`. Main-CI run 42392651186 grön. Admin, ship och sites-admin är READY, target production och commit `3c1e5c6` enligt Vercels deploymentmetadata. | Levererad; ingen manuell deployment startad. |
| #645 obligatorisk oberoende granskning | Föregående head `f82c199` har grön CI (42393106364) och faktisk Claude ACK (6710627844), men P2-1 blockerar aktivering: SQL/service_role kan förfalska leverantörssträngar. Codex har byggt separat Ed25519-granskningsbevis; det nya slutheadet behöver egen granskning/CI. | Grundförslaget är godkänt (App-ID, main-miljö, inga bypass även för admin, strict, befintliga kontroller kvar, 0 approvals/CODEOWNERS). **Ny signaturidentitet och publiknyckelvariabel behöver separat exakt ägarbeslut.** Privatnyckeln får bara finnas i isolerad Claude-signering, aldrig hos byggare/SQL/GitHub. Ingen produktionsnyckel eller plattformsinställning ändrad; Administration-åtkomst saknas. |
| #642 befintlig 266 | Head `bbc4ff1`, fyra obligatoriska CI-jobb gröna, run 42394505190. 926 Python-tester (9 skipped), 907 molntester och 60 klienttestfiler gröna lokalt. Full lokal Postgres-svit grön: 156 nattsviter, 1231/1231 fall; 266 7/7 och tre mutationer, 261 16/16 och 39 mutationer. | Codex ensam skrivägare; Claude ACK och slutlig main-synk återstår. Fortsättning efter #645 enligt prioriteten. Ingen duplicerande 266-PR, produktionsmigration eller historisk omkörning. |
| #639 ägaravsikt 265 | Claude ACK på `da9d869` och grön CI 42392267009; därefter ren main-synk till `d8b1b07`, alla 22 PR-filblobbar oförändrade. Nio kompletta frågor visas; servern nekar dold tolkning. | Efter #641 krävs slutlig main-synk med 264:s driftstatus bevarad, ny exakt-head-kvittens/CI. Fortsättning efter #645. C-listad merge följer ägargrinden. Verifiera sedan publicerad Cockpit från main före separat ja för 265 i DRIFT_JA.json. Inget sådant ja är registrerat. |
| #641 kvitto 264 | **Mergad `85fa987`** efter faktisk Claude ACK på `2460b4f` (6710585780) och fyra gröna CI-jobb i 42394907817. Kvittot matchar driftjobbet 128444786081/run 42386439628: version 20261107152749, torrkörning 9/9 och tre hashvärden. | Main bokför nu 264 i i_drift och kartan visar 264. Ingen ny migration kördes av kvittomergen. Claude rapporterar skrivskyddat efterprov vid 16:41: alla 11 reserverade rader osaker med samma 68,97 kr; det är Claudes bevis, inte en ny ägarsessionsläsning av Codex. |
| #644 överlämning | Claudes daterade handoff nedan bevaras; denna uppdatering beskriver Codex faktiska övertagande. | Codex uppdaterar; Claude granskar Codex tillägg på sluthead. |

Den separata lokala grenen **codex/utredning-tool-compatible-model är stoppad och bevarad utan PR**. 266 fortsätter
enbart i den befintliga #642. 265/266 är inte driftsatta genom dessa åtgärder. Kostnad för pass/CI/Vercel är inte
uppmätt; inga betalda modell-API-anrop gjordes i dessa lokala prov.

### Claudes tre avstängda pass — funktion och faktisk körning

| Funktion | Vem kör / bevis | Kvarstående osäkerhet |
|---|---|---|
| Beslutskö och audit | Codex är samordnare och kör den manuella kontrollen. GitHub `zeus-agarbeslut.yml` verkställer befintliga ja; senast verifierad run 42393749937 success, 16:55:53 UTC. Senaste manuella auditkvitto: #143 kommentar 6709787966. | Ny ägarsessionsbunden läsning av beslutskö/incidenter är inte kvitterad här. zeus_driftstatus nekade denna anslutning; inga andra RPC:er används för att kringgå låset. |
| Framdrift i roadmap | Codex driver bygget och PR-kön; #642 är ny konkret byggleverans. `zeus-koordinator.yml` ger pulsjournal; senast verifierad schemakörning 42390579800 success, 16:17:53 UTC. | Ett samlat Codex-timpass har konfigurerats tidigare, men faktisk körning är inte verifierad. Det får inte beskrivas som en bevisat fungerande ersättning för alla gamla pass. |
| Cockpitens arbetsläge/dashboard | GitHub `zeus-arbetslage-synk.yml` kör synken; senast verifierad run 42393771494 success, 16:56:09 UTC. Codex håller PR:ernas ansvar/väntar på/nästa aktuellt via det befintliga flödet. | Verklig ny synktid i zeus_arbetslage är inte omverifierad här. `zeus-agentaktivitet.yml` är försenad: senast verifierad run 42380133353 success, 14:07:51 UTC, trots tiominutersschema. Orsaken är okänd. |

**Artefakten ”Zeus läge”, dataset version 332: EJ ÖVERTAGEN / INAKTUELL.** Den är skild från Cockpitens synk.
Uppdateringskälla och åtkomst begärdes i #143 kommentar 6709326990 och är fortfarande inte verifierade. Codex
ändrar inte en annan agents privata artefakt på gissning. Övriga produkt- och marknadsföringsscheman lämnas orörda.

### Konkret väntar på Tobias

- Ägarstegen för #645: App/installation och säkra miljönycklar samt aktivering av godkända main-inställningar, efter
  faktisk Claude-kvittens och granskad bootstrap. Tillägget med isolerad Ed25519-granskaridentitet och endast
  publiknyckel i GitHub behöver ett nytt exakt beslut innan någon produktionsnyckel skapas. Förslaget finns i #645,
  `docs/zeus/OBLIGATORISK-GRANSKNING.md` där.
- C-listad merge för #639 och, efter verifierad Cockpit-publicering, ett separat driftbeslut för exakt 265.
- Ägarsession/åtkomst för de kontroller som nekas; saknat bevis är okänt. Historiska incidenter körs inte om automatiskt.


## Överlämning från Claude till Codex (2026-11-07 16:45)

**Beslut Tobias 2026-11-07 16:38:** Codex tar över ägandeskapet för Zeus som samordnare och byggare. Claude startar
inga nya uppdrag, byggare eller schemalagda pass och mergar ingenting själv. Claudes roll är bara oberoende granskare
när Codex eller Tobias ber om det (första uppgiften: #643 på head `a12cfc2`). Där den här filen eller
`docs/OVERLAMNING.md` säger att Claude är koordinator gäller detta beslut i stället.

### I drift i dag (alla med Tobias ja i `DRIFT_JA.json`)

| Migration / ändring | I drift | Körning | Kvitto |
|---|---|---|---|
| 240 Bygge i importerat repo | 12:44 | run 42369386473 | #631 (mergad) |
| 263 Baslinjen ryms, mall v2 | 13:05 | run 42370918870 | #632 (mergad) |
| 261 Incidentutredning | 13:06 | run 42370918870 | #632 (mergad) |
| 262 Beteendevakten | 13:38 | run 42373329539 | #635 (mergad) |
| 264 Stillastående reservationer släpps som `osaker` | ~16:33 | run 42386439628 | **#641 öppen** (se nedan) |
| Växeln v19 (från main `d59abbdf`, #624) | 14:25 | edge deploy | – |
| Växeln **v20** (från main `dca6e4f7`, #638 OpenAI-fix) | 15:07 | edge deploy, alla 6 filer byte för byte lika med main | – |

Advisors efter 262: 15/0/152/1. 264 deklarerar +1 (`zeus_reservation_angra`) → 15/0/153/1.

### Läge per PR

- **#641 Kvitto 264** (öppnad av workflowets token, head `ce9f29a0`): Claudes verifieringsagent kontrollerar körningen
  (md5, självtest 9/9, advisors) och får igång CI, men **mergar inte**. Codex/Tobias mergar efter grön CI. De 11
  reservationerna (68,97 kr) blir `osaker` först vid beteendevaktens nästa körning (minut 41); totaltaket ska vara
  oförändrat. Kontrollera efter 17:41.
- **#639 265 Ägarens avsikt** (C-listad, head `df71b4ae`): oberoende NACK på `a7f1300f` (P1 Proceed befordrade
  modelltext till avsikt; P2 en väntande del stoppade senare delar). Rättat i `df71b4ae` enligt Codex förslag
  (Proceed sparar aldrig avsikt; citat är underlag i den samlade frågan; ägaren bekräftar med `N: bekräfta`;
  nya planer kräver `beror_pa`). Qodo: inga öppna fynd. **Deltagranskning pågår** (Claude-granskaren). Tobias
  mergar och ger ja för drift; ingen DRIFT_JA-rad finns. Vid drift skapas 0 frågor (inget aktivt projekt har baslinje)
  och Polymorphic får avsikterna hemsida = ja och adminsida = ja med två kanvaskort.
- **#642 266 (Codex)**: Codex egen 266. Claude hade parallellt börjat på samma problem på grenen
  `claude/266-utredning-verktyg` (ingen PR öppnas; grenen pushas som WIP för jämförelse). Rotorsaken som Claude fann:
  261:s `zeus_utredning_valj_modell`/`zeus_utredning_anropbar` låser försök 2 till openai/gpt-6.1-sol, som växeln inte
  kan skicka verktyg till (`OPENAI_CHAT_VERKTYG` i `core.ts` har bara gpt-6-luna). Resultat: 409 `ingen_modell` (tidigare
  502/`modell_last`). 26 ärenden har misslyckat försök 2 och står öppna eftersom `utredning.max_forsok` = 2.
- **#643 Vercel ignoreCommand (Codex)**: väntar på Claudes oberoende granskning.
- **Äldre öppna, ej aktiva:** #567, #565, #562, #559 (väntar Tobias), drafts #558, #557, #556, #555, #552 (vilande).

### Mergat i dag efter 12:00 (Claude)

#627, #628, #625, #630, #631, #632, #629, #635 (263/240/261/262 med kvitton), #638 (OpenAI-fix i växeln), #634
(knappen *Starta ny baslinje*), #637 (264, på Tobias "merge 637"), #640 (DRIFT_JA 264, på Tobias "merge 640").

### Pågående agenter (Claude) vid överlämningen

1. Verifiering av 264 och kvittot #641 – slutar utan merge.
2. Deltagranskning av #639 på `df71b4ae` – lämnar ACK/NACK som rapport.
3. Byggaren för Claudes 266 – stoppad, pushar WIP utan PR.

Inga andra agenter körs. Inga byggare startas.

### Väntar på Tobias

- **#639 (265):** merge och ja för drift efter ACK och grön CI.
- **29fe1750** i beslutskön: svara **Nej** (Polymorphics baslinje v1); därefter *Starta ny baslinje* under Under huven
  för Polymorphic (knappen finns sedan #634).
- **Import av Mingle och Aurefold** via Cockpit (appen Zeus byggare är installerad 12:49).
- **Polymorphic-historik** (Drive-mappens 0.3-dokument m.m.) till `docs/poly/historik/` – inget beslut än.
- **Zeus egen cell (afd516a2)** är pausad tills 261 och 262 är i drift och beteendevakten är grön; vakten var röd
  13:41 (leverans, ci_samma, reservation, cron_utan_resultat, teknisk_fraga).

### Schemalagda pass som måste flyttas

Claude har stängt av sina tre timpass (16:40). De är *inaktiverade*, inte borttagna:

| Pass | trigger | Schema (UTC) | Vad det gjorde |
|---|---|---|---|
| Beslutskön: verkställ drift och övrigt efter ja | `trig_01Wc72Gd16S2xzSvD33auEEg` | `25 * * * *` | Läser ja-frågor och larm, kör `zeus_audit_rapportera` (advisors, ci_main, paritet, roadmap) |
| Zeus roadmap: keep building | `trig_01MYiY6aUrvhwdEdhLxeZVRt` | `20 */2 * * *` | Driver kedjan och startar nästa roadmappost |
| Uppdatera Zeus läge-dashboarden | `trig_01KaH5r6wQLpERf5PBYcGHMe` | `7 * * * *` | Bygger om `arbete` i artefakten "Zeus läge" (dataset version 332) |

Om Codex vill behålla funktionen behöver audit-rapporteringen (`zeus_audit_extern`) och dashboarden nya ägare;
annars blir de inaktuella. Ett fjärde pass, *Mingle Instagram- och Facebook-publicering*, är inte Zeus och lämnas
orört (det publicerar inte efter 8 november).

### Kända risker

- **Utredningar (261) misslyckas på försök 2** tills 266 är i drift (se #642).
- **Byggarvalet** kan fortfarande välja gpt-6.1-sol/astra för verktygsbyggen (Qodo High på #638); i dag finns 0 öppna
  byggordrar låsta till openai. Responses API-adapter för OpenAI saknas.
- **DDL-vakten (253)** öppnar ett incidentärende för varje körning via `zeus-drift-godkand` eftersom den inte känner
  `DRIFT_JA.json` (känt brus; följer 264 också).
- **Kvitto-PR:er från workflowets token får ingen CI** – de måste stängas och öppnas av kontot.
- **Beteendevakten** visar 0 godkända byggordrar och 25 misslyckade försök senaste 24 h; lärandet körs först 04:20.
- **Disk i Claudes container** var full 15:35 (städad till ~6 GB). En testdatabas i bruk raderades av misstag vid
  städningen (ingen driftpåverkan).
- **Huvudutcheckningen** `/home/user/project-zeus` står mitt i en merge på `claude/regel-migrationer`; den har inte rörts.

## Fungerar (i drift)

Hela kedjan kom i drift 2026-11-07 genom `zeus-drift-godkand`, med Tobias ja i
`supabase/migrations/DRIFT_JA.json`, en migration i taget och med kvitto för varje. Advisors efter kedjan: 15/0/152/1.

| Migration | I drift (svensk tid) | Körning | Kvitto (PR) |
|---|---|---|---|
| 243 Projektkanvasen | 03:57 | run 42331634676 | [`MIGRATION-243`](../reviews/MIGRATION-243-DRIFT-2026-11-07.md) (#605) |
| 247 Jev i typade beslut | 04:42 | run 42335172157 | [`MIGRATION-247`](../reviews/MIGRATION-247-DRIFT-2026-11-07.md) (#607) |
| 248 Nyckel till en annan arbetsyta | 06:33 | run 42343226897 | [`MIGRATION-248`](../reviews/MIGRATION-248-DRIFT-2026-11-07.md) (#611) |
| 249 Kostnad per order och miljöfel | 07:10 | run 42345766521 | [`MIGRATION-249`](../reviews/MIGRATION-249-DRIFT-2026-11-07.md) (#614) |
| 251 Nästa åtgärd vid fel | 07:10 | run 42345766521 | [`MIGRATION-251`](../reviews/MIGRATION-251-DRIFT-2026-11-07.md) (#614) |
| 250 Källåtkomst | 07:11 | run 42345766521 | [`MIGRATION-250`](../reviews/MIGRATION-250-DRIFT-2026-11-07.md) (#614) |
| 252 Inga småtak | 07:12 | run 42345766521 | [`MIGRATION-252`](../reviews/MIGRATION-252-DRIFT-2026-11-07.md) (#614) |
| 253 Beslutsrouting | 07:32 | run 42347422400 | [`MIGRATION-253`](../reviews/MIGRATION-253-DRIFT-2026-11-07.md) (#617) |
| 237 Projektimport och baslinje | 07:49 | run 42348610864 | [`MIGRATION-237`](../reviews/MIGRATION-237-DRIFT-2026-11-07.md) (#619) |

Dessutom finns i drift allt annat i `i_drift` i STATUS.json (bland annat 245, 246 och 255), Växeln och
nyckelkontrollen, molnexekveraren, schemalagda jobb och Kommandobryggan på Vercel från main. Inga migrationer i
kedjan väntar på drift; `ej_i_drift` har bara 131 och 222.

**Klart efter 247:** växeln (`supabase/functions/vaxel`) är driftsatt om som v18 från main `90c53796`.

**Budget (Tobias 2026-11-07):** totaltaket står kvar på 10 000 kr i månaden (migration 255) och är sedan 252 det
enda penningtaket i databasen. Codex-ordrarna #603 och #610 har tillsammans en egen ram på högst 2 500 kr, och den
första piloten, i projektet Polymorphic, högst cirka 300 kr.

## Öppet

- **#603**, Cockpit-pilot med modellöverlämning och säker återhämtning (pilotprojekt Polymorphic, högst cirka 300 kr).
- **#610**, projektbehov, lösningsdialog och ägarens forcerande push. #603 och #610 delar ramen på 2 500 kr.
- **Importknappen i Cockpit** för Mingle och Aurefold byggs i en egen PR (`sites-admin/`). Importen görs genom den,
  med baslinjerapporter som blir frågor i beslutskön.
- **240, bygge i ett importerat repo** (Tobias 2026-11-07: "yes, start 240"): migrationen och molnkoden i en draft-PR
  (C-listad, Tobias mergar). Zeus bygger vidare i Mingles och Aurefolds egna repon efter Proceed, och mergar aldrig själv
  där. Ägarsteg: installera appen Zeus byggare på `Carneteg/Mingle` och `Carneteg/aurefold`.
- **265, ägarens avsikt** (Tobias 2026-11-07 14:30–14:40: "Zeus should ask me instead of guessing"): draft-PR, C-listad, Tobias mergar och driften kräver hans ja. Affärsavsikten citeras eller frågas; Mingles avsikt från Tobias gäller vid importen, Polymorphic får hemsida och adminsida, och resten frågas i en samlad fråga per projekt.
- **Pilot efter 253:** 72 timmar där beslutskön bara får affärsfrågor och ägaråtgärder.

## Uppföljningar

- **Ett flödes-PR för kvittona** (`zeus-drift-godkand`): `verified_at` sätts efter kontrollerna, inte vid apply;
  `checksum_avser` ska täcka sha256; och kvitto-PR:en öppnas med appens token, så att CI startar (i dag skapas den
  med workflowets token, och kvitto-PR:erna #613, #615 och #618 stängdes och öppnades om som #614, #617 och #619).
- **Tillåtelselistan för `_rakneverk`.**
- **Vercel `deploymentEnabled` för `zeus-drift-godkand/*`**, så att kvittogrenarna inte ger förhandsbyggen.
- **De stoppade eller avfärdade ordrarna 96d8216e och 15c3c0e1** ska utredas.
- 237:s körning blev ett incidentärende i 253:s DDL-vakt (7b4b1044) eftersom inget ja på `drift_migration` fanns;
  det behövs ett kvittoslag för körningar med ja i `DRIFT_JA.json` (`docs/zeus/DRIFT.md`).
- Äldre fynd som står kvar: 250:s spärr kontrollerar inte 251:s version; 253:s regler (riktningsfrågan före regel
  53, en mutation för regel 46, bunt-värdet i insert och en `add column` för bunt); 249:s två P2-fynd;
  `docs/zeus/UPPDRAG.md` säger fortfarande 2 500 kr som totaltak (det är 10 000 kr).

## Regler för den som arbetar här

- Agera aldrig på planen utan koordinatorns godkännande (se överst).
- Byggaren granskar aldrig sitt eget arbete. En NACK kräver ett konkret krav som inte uppfylls eller en kontroll
  som faller; saknat bevis blir en uppgift.
- Merge kräver en oberoende ACK på exakt head och grön CI. Filer i C-listan (`AUTONOMI.md`) mergar Tobias.
- Inget destruktivt i drift utan Tobias ja. Supabases säkerhetsfråga kringgås aldrig.
- Aldrig nyckelvärden i text, loggar eller sidor, och aldrig `service_role` i en webbsida.
