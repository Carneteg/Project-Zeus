# Z1 Körmiljön: molnkörningarnas fel per grundorsak (2026-11-30)

Uppgift Z1 i [BYGGPLAN.json](BYGGPLAN.json), analysdelen. Ägarorder 2026-11-28: gruppera 231 runtime_fel, 50 bygge_fel
och 17 start_uteblev efter faktisk orsak innan något rättas. Inget är rättat här: ingen kod, ingen databas.

Underlaget är läst av Claude 2026-11-30 cirka 17 UTC, bara med SELECT mot produktionen (zxxxmxrhvhxpvgqebqhb):
`zeus_moln_korningar`, `agent_events` och `agent_tasks`. För start_uteblev är också GitHub Actions läst, med
körningslistan för `zeus-cloud-run.yml`. Inga nycklar eller hemligheter förekommer i texten. Felrader som citeras är
förkortade.

## Läget och klart-villkoret

November 2026 (`begard_at` från 2026-11-01) till och med avläsningen:

| Utfall | Antal | Varav senaste 7 dygnen |
|---|---:|---:|
| klar | 310 | 86 |
| runtime_fel | **235** (ordern säger 231; 4 har tillkommit 29–30/11) | 65 |
| bygge_fel | **50** | 0 |
| start_uteblev | **17** | 15 |
| reservgranskare_saknas | 2 | 2 |
| hangd_fore_claim | 1 | 0 |

**Andel misslyckade de senaste sju dygnen (`begard_at >= now() - 7 dygn`): 82 av 168 = 48,8 %.** Klart-villkoret är
under 10 %, så det är **inte uppfyllt**. Utan GitHub-avbrottet 24/11 (15 start_uteblev) blir det 67 av 153 = 43,8 %.
De tre sista dygnen (28–30/11) misslyckades 6 av 22 (27 %). Per dygn: 23/11 6 av 15, 24/11 31 av 53, 25/11 4 av 16,
26/11 25 av 44, 27/11 10 av 18, 28/11 2 av 6, 29/11 1 av 7, 30/11 3 av 9.

## Var felen uppstår

- **runtime_fel**: `.github/workflows/zeus-cloud-run.yml` kör `cloud_runtime.py`, som kör agenten i
  `desktop_agent_v1_2.py` via `worker_v1_2.py`. Felraden skrivs i `agent_events` (`task_failed.error` i
  `worker_v1_2.py:4327`, `task_to_felko.fel`), och orsaken formuleras i `agent_fel_orsak`
  (`worker_v1_2.py:2208`). Modellanropen går till Växeln (`supabase/functions/vaxel/index.ts`). Ett fel därifrån
  blir `växeln HTTP <kod> <fel>: …` i `worker_v1_2.py:2821`.
- **bygge_fel**: `.github/workflows/zeus-project-build.yml:71` kör `cloud/projektpr.py`. Alla byggstopp skrivs som
  `Bygget stoppades: …` i `cloud/projektpr.py:1096`. Taken och byggaren ligger i `cloud/projektbygge.py`.
- **start_uteblev**: svepet `zeus_moln_svep` avslutar en begäran som inte har startat inom 15 minuter
  (`supabase/migrations/342_moln_lasordning.sql:123-127`) och begär direkt nästa (rad 129–135).

Metod: varje körning knöts till den första felhändelsen (`task_failed`, `task_to_felko`, `task_retry_scheduled`, och
för bygge också `byggorder_forbedomning_stopp` och `byggorder_paus`) för samma uppdrag mellan `startad_at` och `klar_at`
(±5 s). När verifieringen underkände svaret lästes också verifierarens skäl (`agent_verification_failed.feedback`).
Frågan finns sist i dokumentet.

## runtime_fel: 235 körningar, 17 grundorsaker

Tiderna är `begard_at` i UTC. "7 d" är antalet de senaste sju dygnen. Exempel-id är `zeus_moln_korningar.id`.

| # | Grundorsak | Antal | 7 d | Först | Senast | Exempel-id | Kodplats |
|---|---|---:|---:|---|---|---|---|
| R1 | **Läsverktygen saknades i uppdraget.** `repo_lista`/`read_file` nekades ("repository tools require a bound planning or authorized incident-evidence task", "File is outside this Zeus task workspace"), och verifieraren underkände sedan ett svar utan underlag. Utredningar (261) och byggplaner. | **41** | 0 | 2026-11-07 12:10 | 2026-11-17 02:56 | 629097c8-7bc4-4543-832c-0a11bd7ff1a1 | `desktop_agent_v1_2.py:1452-1458`, `cloud_runtime.py:184` |
| R2 | **Utredningen var låst till en modell som avvisade anropet.** gpt-6.1-sol svarade HTTP 400 invalid_request_error (16). Låset från 261 höll sedan kvar utredningen på samma modell: HTTP 409 modell_last (16). | **32** | 0 | 2026-11-07 12:29 | 2026-11-07 13:52 | 0d10ef6f-3b0f-4492-be73-a376830a7e92 | `supabase/functions/vaxel/core.ts:486`, `core.ts:752` |
| R3 | **Svaret uppfyllde inte uppdragets innehållskrav.** Verifieraren underkände formatet, längden, saknade fält, att inga idéer skickades in eller att ordningen i gapet inte följdes. | **28** | 7 | 2026-11-02 05:00 | 2026-11-30 09:49 | 8905a22d-3aea-43fa-9bed-18fde687fada | `desktop_agent_v1_2.py:2531-2539`, `worker_v1_2.py:2235` |
| R4 | **Växelns spärr för okvitterat arbete eller ej avstämd debitering** (HTTP 409 ingen_modell). Texterna: "en modell som inte har kvitterat sitt senaste arbete får inget mer" (14) och "tidigare verkställighet eller debitering måste stämmas av" (9). | **23** | **19** | 2026-11-13 09:48 | 2026-11-26 20:04 | a567a686-cbca-406c-b585-08b2f59a146f | `supabase/functions/vaxel/index.ts:503`, `index.ts:283`, `index.ts:590` |
| R5 | **Agenten upprepade ett misslyckat verktygsanrop.** `systemkarta_spara` 8, som databasen nekade med "okänt lager" eller "det som saknas kan inte vara automatiskt", och agenten skickade samma karta igen. Dessutom `fetch_url` 3 (HTTP 403/404), `repo_lista` 2, `read_file` 2, `run_shell` 1 och `board_state` 1. | **17** | 9 | 2026-11-09 07:24 | 2026-11-27 19:23 | 0cca81ee-456e-440a-ac60-c59534f5263d | `desktop_agent_v1_2.py:2575-2595`; lagerlistan `desktop_agent_v1_2.py:610`; spärren `supabase/migrations/123_systemkarta.sql:211` |
| R6 | **Taktgräns hos leverantören** (`taktgrans` 8, mistral HTTP 429 rate_limited 5, `leverantor_taktgrans` 3) | 16 | 1 | 2026-11-08 05:15 | 2026-11-26 06:00 | f4f53cb4-93d9-4c6b-a245-ff108e742169 | `worker_v1_2.py:2733`, `supabase/functions/vaxel/core.ts:726` |
| R7 | **Verifieraren skrev VERIFIERAT/VERIFIERAD, men domen lästes som underkänd.** Det svenska domslutet tolkades inte. | 10 | 0 | 2026-11-09 05:10 | 2026-11-20 07:00 | 95b60676-d3b2-4fc2-80c7-10e45c697096 | `desktop_agent_v1_2.py:1835` (rättat i #924, 2026-11-20) |
| R8 | **Anslutningen bröts** ("Server disconnected", httpx). Fångades inte som tillfälligt fel. | 9 | 5 | 2026-11-09 06:24 | 2026-11-26 20:24 | 4022d880-8b69-406c-b2d3-912877a1c80b | `worker_v1_2.py:4327`; återförsöket finns bara i avbrottskollen, `cloud_runtime.py:533-540` |
| R9 | **Leverantören gav inget giltigt strukturerat svar** ("saknar JSON-block"). Sex modeller i rad 2026-11-27 13:23–13:43, dessutom 2 `leverantorssvar_osakert`. | 8 | 6 | 2026-11-07 08:25 | 2026-11-27 13:43 | 84dda327-a6f8-4fdf-b206-db3fb6f38a3e | `supabase/functions/vaxel/core.ts:600`, `core.ts:672`, `index.ts:1039` |
| R10 | **Ingen modell i klassen skriva för arbetsytan zeus** (HTTP 409 ingen_modell) | 8 | 0 | 2026-11-07 14:20 | 2026-11-07 19:50 | 59877fab-58c4-48c0-90ae-22f169fac369 | `supabase/functions/vaxel/index.ts:1063` |
| R11 | **Växeln svarade HTTP 504 utan text.** Gatewayens tidsgräns, alla 8 på 26/11. | 8 | **8** | 2026-11-26 06:04 | 2026-11-26 20:50 | 0e399299-6459-44cf-b27a-0cdac2642a80 | `worker_v1_2.py:2821` (`VAXEL_TIMEOUT_S = 420`, `worker_v1_2.py:2665`) |
| R12 | **Leverantören avvisade anropsformatet** (claude-sonnet-5-5 HTTP 400 invalid_request_error 5, "HTTP 400: se Växelns logg" 2). Bara 10/11. | 7 | 0 | 2026-11-10 04:59 | 2026-11-10 06:05 | c4506cff-69ee-4699-8bbb-13ac831fdf45 | `worker_v1_2.py:2750-2752`, Växelns leverantörsanrop |
| R13 | Agenten svarade med text i stället för att anropa ett verktyg | 6 | 1 | 2026-11-09 10:50 | 2026-11-24 06:38 | f783aced-5dc6-43cd-83c9-4594f3ef8918 | `worker_v1_2.py:2216` |
| R14 | Modellsvaret nådde max_tokens | 6 | 2 | 2026-11-07 08:31 | 2026-11-24 06:53 | 2984d314-7b30-4c51-a873-7db33fc582d8 | `worker_v1_2.py:2221` |
| R15 | Växelns governance_escalation (HTTP 409) | 4 | 3 | 2026-11-20 16:43 | 2026-11-28 06:00 | 824aac71-a65b-41d5-ae2b-e4f9ee4d49a1 | `supabase/functions/vaxel/index.ts:976` |
| R16 | Verifieraren kunde inte köras (RuntimeError, 3), eller verifieringen gav tom återkoppling (2) | 5 | 2 | 2026-11-13 09:44 | 2026-11-27 18:23 | 35f19c36-7ad1-46d6-9ede-feff38d1f123 | `worker_v1_2.py:2230-2234` |
| R17 | Övrigt: shell saknas i molnet 2, stegtaket 1, underlaget redan avgjort 1, Växeln HTTP 500 statement timeout 1, deepseek HTTP 402 saldo 1, ingen felhändelse 1 | 7 | 2 | 2026-11-01 09:22 | 2026-11-26 18:46 | 7cf85048-caed-4815-a1db-aa53248e74f0 | `cloud_runtime.py:42`, `worker_v1_2.py:2219` |

Summa: 235. **De som fortfarande pågår (senaste 7 dygnen): R4 19, R5 9, R11 8, R3 7, R9 6 och R8 5.**

## bygge_fel: 50 körningar, 7 grundorsaker

Alla stoppas i `cloud/projektpr.py:1096` ("Bygget stoppades: …"), i steget `python cloud/projektpr.py` i
`.github/workflows/zeus-project-build.yml:71`. **Inget bygge_fel efter 2026-11-20 07:41.**

| # | Grundorsak | Antal | 7 d | Först | Senast | Exempel-id | Kodplats |
|---|---|---:|---:|---|---|---|---|
| B1 | **Kostnadstaket eller budgeten nådd**: kostnadstaket för försöket 9, Växeln HTTP 402 budget_sparr 9, förbedömningen "budgeten räcker inte" 1 och "samma fel (kostnadstak) två gånger" 1 | **20** | 0 | 2026-11-02 07:07 | 2026-11-06 15:27 | 0164f18e-1e76-4fd6-8d73-84d27f60d226 | `cloud/projektbygge.py:695`; `supabase/functions/vaxel/core.ts:746` |
| B2 | **Leverantörens svar var osäkert** (Växeln HTTP 502 leverantorssvar_osakert: kimi-k3 8, claude-fable 1) | **9** | 0 | 2026-11-02 09:08 | 2026-11-07 07:13 | fb4e2f13-dfe9-476c-9f99-e00aea20d824 | `supabase/functions/vaxel/index.ts:1039` |
| B3 | **Förbedömningen väntade på ägarens ja till tiden** | **6** | 0 | 2026-11-03 04:45 | 2026-11-05 10:28 | 22df988d-b4be-45e7-be27-719c385b9189 | `supabase/migrations/280_providerparallelitet.sql:733` |
| B4 | Byggaren slutade utan att anropa klar (3), eller stoppade ordern som ogenomförbar (2) | 5 | 0 | 2026-11-01 15:39 | 2026-11-06 14:03 | a1d2384b-4799-4c6c-ab16-6bf89663e860 | `cloud/projektbygge.py:732` |
| B5 | Tidsgränsen eller tidstaket för bygget | 3 | 0 | 2026-11-02 08:51 | 2026-11-02 16:54 | fbf7f7d4-dc14-4b39-a22e-60ec4f25989f | `cloud/projektbygge.py` (taket, 203) |
| B6 | Provet `unittest discover -s cloud` var rött | 2 | 0 | 2026-11-07 06:23 | 2026-11-20 07:41 | faeb180e-3c2c-49d5-9102-eccf66fe82b1 | `cloud/projektbygge.py` (provsteget) |
| B7 | Övrigt: git fetch "Repository not found" 1, ordern saknade giltigt `forsok` 1, kimi HTTP 429 engine_overloaded 1, Växeln HTTP 403 utan text 1, förbedömningen krävde en annan leverantör 1 | 5 | 0 | 2026-11-01 12:34 | 2026-11-07 06:41 | e5183f71-8019-411d-9d81-c0c609bbddef | `cloud/projektbygge.py:101-132` |

## start_uteblev: 17 körningar, 2 grundorsaker

| # | Grundorsak | Antal | 7 d | Först | Senast | Exempel-id | Kodplats |
|---|---|---:|---:|---|---|---|---|
| S1 | **GitHub startade inte arbetsflödet** (`startup_failure`, inga jobb, ingen logg) 2026-11-24. Det gällde hela kontot: run 45358989314 till 45413091051, alla på commit b392f023d6. Nästa dispatch 15:06 (run 45421541947) på samma commit lyckades. Svepet begärde en ny körning var 15:e minut, så ett avbrott blev 15 fel. | **15** | **15** | 2026-11-24 08:46 | 2026-11-24 14:21 | 7f63922e-83be-4eea-b42d-227c21b95f64 | `supabase/migrations/342_moln_lasordning.sql:123-135` |
| S2 | Körningen startade men band aldrig sin rad (14/11 `httpx.ReadTimeout` före bindningen; 12/11 `failure`, loggen är borta) | 2 | 0 | 2026-11-12 13:43 | 2026-11-14 19:00 | b0d5ad1c-f648-47d7-8cf1-0b771d3554f4 | bindningen i `cloud_runtime.py` (start) |

S1 är kontrollerat igen 2026-11-30 mot GitHub Actions-API:t: 15 `startup_failure` mellan 08:46:01 och 14:21:01, och
`success` 15:06:01. Vilken kontospärr det var visar inte API:t.

## De tre största grupperna

1. **R1 Läsverktygen saknades: 41** (runtime_fel, 7/11–17/11, upphört).
2. **R2 Utredningen låst till en modell som avvisade anropet: 32** (runtime_fel, bara 7/11, upphört).
3. **R3 Innehållskrav ej uppfyllda: 28** (runtime_fel, pågår, 7 de senaste 7 dygnen).

B1 Kostnadstaket (20) är störst bland bygge_fel. S1 GitHub-avbrottet (15) är störst bland start_uteblev.
**Störst bland de pågående är R4, Växelns spärr: 19 av 82 misslyckade de senaste sju dygnen.**

## Rättningsförslag per grupp

Typ: K = kod, W = workflow, M = migration. Byggare enligt BYGGPLAN: Z-stegen är Claudes, med Codex som reserv.
Inget är byggt.

| # | Förslag | Typ | Vem bygger | Prioritet |
|---|---|---|---|---|
| R4 | Z2a: ett okvitterat fel släpper efter en väntetid, men bara när felet bevisligen inte gav någon debitering. Ingen modell tillgänglig blir en signal till Zeus (teknisk blocker som Zeus löser själv, till exempel med reserv eller byte enligt Z2b), inte ett tyst runtime_fel och inte ett ägarbeslut. | K (Växeln `index.ts:283/503/590`) + M (kvittens och avstämning) | Claude (Z2), reserv Codex | **1, pågår** |
| R5 | Neka hela kartan i ett steg: databasens felrad ska nämna de tillåtna lagren och vad som är fel. Låt `systemkarta_spara` validera mot enum i klienten innan anropet. Låt upprepningsspärren tillåta ett nytt anrop med ändrade argument, men inte samma argument igen. | K (`worker_v1_2.py:1147`, `desktop_agent_v1_2.py:610`) | Claude (Z1-rättning), reserv Codex | 2 |
| R11 | Växeln svarar inom gatewayens tidsgräns: ett eget svar med orsak före 504, och kortare anrop mot leverantören. Workern klassar ett 504 utan text som tillfälligt med ett omförsök. | K (Växeln `index.ts`, `worker_v1_2.py:2750`) | Claude (Z3, LiteLLM-lagret), reserv Codex | 3 |
| R3 | Inte ett körmiljöfel: uppdragstexten och agenten. Låt verifierarens skäl följa med i ett nytt försök på en starkare modell (som Z4 för byggorder), och mät per uppdragstyp. | K (`desktop_agent_v1_2.py` omförsöket) | Claude (Z4), reserv Codex | 4 |
| R9 | Undersök körningen 27/11 13:23–13:43 (samma uppdrag, sex modeller utan JSON-block). Om formkravet ligger i uppdraget och inte i prompten till leverantören, lägg in det i systemprompten. Annars ska tolkningen i `core.ts:600` hitta blocket. | K | Claude (Z3) | 5 |
| R8 | Klassa `Server disconnected` och `RemoteProtocolError` som tillfälliga, med omförsök av samma steg, som i avbrottskollen `cloud_runtime.py:533`. | K (`worker_v1_2.py`) | Claude, reserv Codex | 6 |
| R1 | Upphört efter 17/11 (läsrätten i #871, #876 och #886). Kvar: när ett läsverktyg saknas ska uppdraget stoppas som `underlag_saknas` före modellanropet, i stället för att verifieraren underkänner efteråt. | K (`desktop_agent_v1_2.py:1452`) | Claude | låg |
| R2, R10, R12 | Upphört (7/11 och 10/11). Låset ska falla tillbaka till nästa kandidat med loggat byte. Det är Z2b. | K (Växeln `core.ts:486`) + M | Claude (Z2), reserv Codex | ingår i Z2 |
| R6 | Låg nivå (1 senaste 7 dygnen). Omförsök efter väntetid finns. Ingen åtgärd nu. | – | – | – |
| R7 | Rättat i #924 (2026-11-20). Inget sedan dess. | – | – | klar |
| R13, R14, R15, R16, R17 | Små (sammanlagt 10 senaste 7 dygnen). R15 är styrningsregler som fungerar som avsett och ska bli en ägarfråga, inte ett fel (Z2c). R16: verifieraren ska få ett omförsök på en annan modell. | K | Claude | låg |
| B1–B7 | Inget pågår (0 sedan 20/11). B1 och B3 hanteras i dag av förbedömningen (280) och budgetspärren. B2 av Z3 (osäkert leverantörssvar). B6 av Z5 (prov före inlämning). | – | Claude (Z3–Z5) | ingen egen |
| S1 | En ny migration som ersätter `zeus_moln_svep` (`342_moln_lasordning.sql:123-135`): efter två start_uteblev i rad inom en timme ska svepet sluta begära nya körningar och lägga en post om att GitHub inte startar körningar, tills en körning startar igen. Ett avbrott blir då 2 fel i stället för 15, och en signal. Vilken spärr GitHub satte går inte att se i API:t, och körningen 15:06 lyckades, så den hade redan släppt. Orsaken utreds som en teknisk fråga av Claude; bara om den visar sig vara ett affärsbeslut (plan eller betalning) går den till ägaren. | M | Claude (drift-ja med sha256), reserv Codex | 2 (för 10 %-målet) |
| S2 | Bind raden tidigare, före första nätverksanropet, och gör ett omförsök på läsningen. | K (`cloud_runtime.py`) | Claude | låg |
| Workflow | Ingen grundorsak ligger i `zeus-project-build.yml` eller `zeus-cloud-run.yml`. Ingen workflow-ändring föreslås. | – | – | – |

**Räkneexempel för klart-villkoret.** Med R4, R5, R11 och R8 borta och S1 nere på 2 fel hade de senaste sju dygnen gett cirka
82 − (19 + 9 + 8 + 5 + 13) = 28 fel av 168 (17 %). För under 10 % krävs också R3 och R9, alltså verifieringsomförsöket
i Z4 och strukturkravet i Z3.

## Frågan (för omkörning, bara SELECT)

```sql
with k as (select * from zeus_moln_korningar where begard_at >= '2026-11-01' and orsak = 'runtime_fel')
select k.id, k.begard_at,
  (select coalesce(e.data->>'error', e.data->>'fel') from agent_events e
    where e.task_id = k.task_id
      and e.created_at between k.startad_at - interval '5 s' and k.klar_at + interval '5 s'
      and e.event_type in ('task_failed', 'task_to_felko', 'task_retry_scheduled')
      and coalesce(e.data->>'error', e.data->>'fel') is not null
    order by e.created_at limit 1) as fel,
  (select e.data->>'feedback' from agent_events e
    where e.task_id = k.task_id
      and e.created_at between k.startad_at - interval '5 s' and k.klar_at + interval '5 s'
      and e.event_type = 'agent_verification_failed'
    order by e.created_at limit 1) as feedback
from k;
```

Grupperingen gjordes med `case` på felraden, som i tabellerna: R1 när verifierarens skäl säger att `repo_lista`,
`read_file` eller ett läsförsök misslyckades eller nekades, och R7 när skälet börjar med VERIFIERA. För bygge_fel
används samma fönster med `byggorder_forbedomning_stopp` och `byggorder_paus`, och `task_to_felko` först.
Sjudygnsandelen:
`select count(*) filter (where status <> 'klar'), count(*) from zeus_moln_korningar where begard_at >= now() - interval '7 days'`.

Föregående redovisning (29/11, gren `claude/z1-kormiljo-felanalys`, ej pushad) har samma huvudgrupper. Den här
versionen grupperar efter grundorsak i stället för felrad: verifieringsfelen är delade i R1, R3, R7 och R16, och
Växelns fel efter orsak. Den lägger också till kodplats, exempel-id och rättningsförslag.
