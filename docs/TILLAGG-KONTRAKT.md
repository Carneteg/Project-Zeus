# Tillägg i pågående projekt: kontraktsförslag (#120)

2026-10-20, Claude, på Tobias uppdrag ("Ja, börja med kontraktsförslaget"). Status: **förslag för granskning**. Ingen migration, kod, SQL, driftändring eller flagga ingår i denna PR. Kontraktet fryses först när Codex har granskat och Tobias har godkänt. Då kopplar Codex moln- och publiceringsgrindarna mot det.

Bas: main `502dfbe`. Beställningen och acceptansen finns i #120.

## 1. Mål och avgränsning

Tobias: "jag vill kunna lägga till saker när ett projekt har startat och zeus skall anpassa sig och addera det".

- **Rutan:** på projektsidan står en kort ruta, "Lägg till i projektet" → "Skicka till Zeus". Tidigare krav skrivs inte om.
- **Version:** varje tillägg blir en ny version av ägarens produktkrav (140). Byggare, tester, granskare och slutgrind binds till den version de faktiskt hanterat.
- **Inom mandat och budget:** Zeus tar tillägget vidare med befintliga vägar. Ett nytt ägarbeslut behövs bara när mer pengar, nytt mandat, nytt konto eller nytt avtal krävs. Det visas då som ett synligt hinder, aldrig som en förlorad ändring.
- **Utanför:**
  - ingen budget-, mandat- eller flaggändring;
  - ingen ny automatisk startväg;
  - ingen automatisk publicering utöver projektets befintliga publiceringsmandat;
  - ingen Lokalnyheter-produktkod.

## 2. Vad som finns i dag (verifierat på 502dfbe)

- **Produktkrav:** `zeus_projekt_produktkrav` (140) är bara-insert och versionerad per projekt, `unique(project_id, version)`. Byggare och granskare läser den senaste versionen live via `zeus_projekt_lage` → `produktkrav`.
- **Inget bär kravversionen.** Varken `agent_tasks`, leveranskvitton, `zeus_granskningar`, `zeus_stegkontroller`, `zeus_moln_bygglagen` eller publiceringen sparar den. Därför kan en körning som startade på version N i dag slutkvittera ett projekt som fått version N+1. Det är kärnluckan.
- **Ett aktivt projektuppdrag åt gången.** `zeus_projekt_uppdrag` (133:211-214) nekar ett nytt uppdrag medan ett annat är pending, claimed, running eller waiting_approval. Det ger redan en skrivägare per projekt.
- **Slutkvittens:**
  - PC: `zeus_projekt_kvitto` och `zeus_projekt_klar` (081). `klar` kontrollerar bara att något är pushat.
  - Moln: `zeus_moln_bygge_kontrollera` och `zeus_moln_bygge_avsluta` (134) samt `zeus_moln_preview_avsluta_uppdrag` (135).
- **Förebilder att återanvända:**
  - `zeus_leveranssteg_uppdrag.lage_version` (130), som stämplas vid koppling och nekar verifiering när ägarens beslut har ändrats;
  - `fence` med CAS i `zeus_moln_deployment_checkpoint` (136);
  - `p_request_id` i `zeus_bygguppdrag_skapa` (038);
  - "samma innehåll ger ingen ny version" i 140.

## 3. Migrationsnummer

**143** reserveras för detta. Codex skriver ingen 143-fil, och jag startar inte 143 förrän kontraktet är fryst. Den följer branch → torrkörning → självtest, och drift sker först efter Tobias uttryckliga ja. Allt är additivt: nya objekt, nullbara kolumner och `create or replace` av läsfunktioner och grindar. Ingen data tas bort eller skrivs över.

## 4. Datamodell (143)

### 4.1 `zeus_projekt_tillagg` (ny, bara-insert för innehållet)

| Kolumn | Typ | Regel |
|---|---|---|
| `id` | bigint identity PK | |
| `project_id` | uuid → board_projects | |
| `request_id` | uuid | Klientens idempotensnyckel. `unique(project_id, request_id)` |
| `text` | text | 10–1000 tecken, trimmad. Samma regel som ett beställt krav i 140 |
| `bas_version` | int | Kravversionen ägaren såg när tillägget skickades |
| `kravversion` | int | Den nya produktkravversion tillägget skapade. FK-lik koppling till `(project_id, version)` |
| `created_at` | timestamptz | |

En guardtrigger tillåter bara insert via `zeus_projekt_lagg_till`. Ingen update, delete eller truncate.

### 4.2 `zeus_projekt_tillagg_handelser` (ny, bara-insert)

Status härleds ur händelser, så att historiken aldrig skrivs över.

| Kolumn | Typ |
|---|---|
| `id` | bigint identity PK |
| `tillagg_id` | bigint → zeus_projekt_tillagg |
| `status` | `mottagen`, `inplanerad`, `byggs`, `verifierad` eller `hinder` |
| `task_id` | uuid null: uppdraget som tog tillägget |
| `commit_sha` | text null: bara vid `verifierad` |
| `hinder` | text null: bara vid `hinder`, kort förklaring och vad som behövs |
| `created_at` | timestamptz |

### 4.3 Nya nullbara kolumner

- `agent_tasks.kravversion int`: kravversionen uppdraget är bundet till. Null för äldre uppdrag och för icke-projekt.
- `zeus_projektbyggen.levererad_kravversion int`: kravversionen för den senast godkända och levererade versionen.

"Levererad version" och "tillägg väntar" blir därmed två skilda fält. Den levererade adressen och produkten står kvar medan nästa version byggs.

## 5. RPC och vyer (ägaren, `authenticated` + `is_admin()`)

### 5.1 `zeus_projekt_lagg_till(p_projekt uuid, p_text text, p_request_id uuid, p_bas_version int) → jsonb`

**Argument** (`contracts/rpc/zeus_projekt_lagg_till.args.schema.json`, `additionalProperties: false`):
```json
{ "p_projekt": "uuid", "p_text": "string 10-1000, trimmad",
  "p_request_id": "uuid", "p_bas_version": "integer >= 0 (0 = inga krav ännu)" }
```

**Svar:**
```json
{ "tillagg_id": 17, "project_id": "uuid", "request_id": "uuid",
  "kravversion": 4, "bas_version": 3, "status": "mottagen", "ny": true }
```

**Regler, i ordning:**
1. Bara ägaren får anropa. Projektet måste ha ett godkänt mandat och får inte vara `dödad`. Annars `zeus_spärr: …`.
2. Projektraden låses med `for update`, så att det finns en version åt gången per projekt.
3. **Idempotens:** om samma `(project_id, request_id)` redan finns returneras samma svar med `ny: false`, utan ny rad, ny version eller sidoeffekt. Samma `request_id` med en annan text ger `zeus_konflikt: request_id används redan för ett annat tillägg`.
4. **Versionskontroll:** om `p_bas_version` inte är senaste kravversionen ger det `zeus_konflikt: kraven har ändrats sedan du läste dem (version X)`. Klienten läser om och visar konflikten. Inget sparas.
5. En ny produktkravversion skapas som `bestallda` = föregående `bestallda` + `[text]`. `acceptans` och `forslag` är oförändrade och `kalla = 'agaren'`. Det sker via samma guardflagga som 140, och mandatets låsta acceptanskriterier rörs aldrig.
   - Finns inga krav än blir tillägget version 1 med `bestallda = [text]`.
   - Vid 30 beställda krav, taket i 140, sparas tillägget inte. Felet blir `zeus_spärr: projektet har 30 beställda krav; slå ihop krav i Produktkrav först`.
6. Raden i `zeus_projekt_tillagg` och händelsen `mottagen` skrivs, plus `agent_events('projekt_tillagg_mottaget')`.
7. Inget uppdrag startas av RPC:n. Hur tillägget plockas upp beskrivs i avsnitt 6.

### 5.2 Vyn `zeus_projekt_tillagg_status` (`security_invoker`, bara ägaren)

En rad per tillägg: `tillagg_id, project_id, request_id, text, bas_version, kravversion, status` (den senaste händelsen), `hinder, task_id, commit_sha, mottagen_at, uppdaterad_at`. Den ligger i `contracts/views/` och `sites-access.json`.

### 5.3 Utökning av `zeus_projekt_forlopp` (133), bara nya kolumner

`kravversion` (senaste), `levererad_kravversion`, `tillagg_vantar` (antal tillägg vars `kravversion` är större än `levererad_kravversion`).

## 6. Hur Zeus tar tillägget vidare

**Ingen ny startväg.** Tillägget ändrar bara kraven. Nästa projektuppdrag skapas som i dag: av befintlig `zeus_projekt_dispatch` och `zeus_projekt_uppdrag`, med kvot, mandat och budget orörda. När ett uppdrag skapas stämplas `agent_tasks.kravversion` med senaste version.

| Läge när tillägget kommer | Vad som händer |
|---|---|
| Inget aktivt uppdrag, inget bygge än | Kraven gäller från första bygget. Status `mottagen` tills ett uppdrag skapas, därefter `inplanerad`. |
| Agentsteget pågår (version N, nu N+1) | Vid nästa säkra kontrollpunkt (`steg.kontrollera_avbrott`, mellan agentsteg) anropar workern `zeus_projekt_kravkontroll(p_task, p_worker, p_kravversion)`. Finns en nyare version binds uppdraget om till N+1 (CAS, se 7.2). Agenten får de nya kraven som en nudge. Tilläggen får status `byggs`. |
| Test, granskning eller publicering pågår | Ingen ombindning, för en fryst artefakt skrivs aldrig om. Körningen får slutföra och leverera version N. Tillägget står som `mottagen`, och `tillagg_vantar` > 0 tills nästa utvecklingsomgång. |
| Projektet är klart (`klar`) | Bygget står kvar som "levererad version N". Nästa dispatch skapar en ny utvecklingsomgång för N+1 inom befintligt mandat och budget. |
| Budget, kvot, mandat eller konto räcker inte | Händelsen `hinder` får en förklaring, till exempel "budgeten räcker inte: X kr kvar, uppskattat Y kr". Tillägget ligger kvar, och ingen budget höjs. |

Systemkartan och leveranssteg uppdateras av de befintliga kart- och stegflödena när de läser `produktkrav`. Uppskattningar märks *uppskattad*.

## 7. Versionsgrinden: en äldre körning får aldrig slutkvittera en nyare version

### 7.1 Bindning

`agent_tasks.kravversion` sätts när uppdraget skapas. `zeus_projekt_lage` får nyckeln `uppdragets_kravversion` och returnerar kraven *för den versionen*. Agenten ser alltså exakt det den är bunden till, inte något som ändrats under körningen.

### 7.2 Ombindning vid säker kontrollpunkt: `zeus_projekt_kravkontroll(p_task uuid, p_worker uuid, p_kravversion int) → jsonb`

Den anropas bara med service_role, från workern och molnets agentjobb.

- Uppdraget måste vara `running` med `claimed_by = p_worker`, och `p_kravversion` måste vara uppdragets nuvarande version. Annars kommer `zeus_spärr: inaktuell kravversion` och workern avbryter.
- Finns en nyare version sätts `kravversion` till den, med CAS på det gamla värdet. Svaret blir `{ombunden: true, kravversion, nya_krav: [...]}`.
- Den gamla versionen är därmed en *nekad fence*: en process som fortfarande tror på N nekas i alla slutgrindar.
- Efter att agentsteget är avslutat nekas ombindning med `{ombunden: false, orsak: 'fryst'}`.

### 7.3 Slutgrindar som utökas med `p_kravversion` (måste vara lika med `agent_tasks.kravversion`)

- `zeus_projekt_kvitto` och `zeus_projekt_klar` (PC-vägen). `klar` sätter `levererad_kravversion = uppdragets version`.
- `zeus_moln_bygge_kontrollera` och `zeus_moln_bygge_avsluta` (134). Uppdragets kravversion ingår i kvittot och binds som commit och run idag. **Codex kopplar detta efter frysning.**
- `zeus_moln_preview_avsluta_uppdrag` (135). **Codex.**
- Granskningen (`zeus_granskningar`) får `kravversion`. En granskning av version N godkänner aldrig version N+1.

Gamla anropare som saknar `p_kravversion` får ett tydligt fel. Inget accepteras tyst. Signaturbytet görs i samma PR som anroparna och fångas av `tests/test_contracts.py`, som matchar parametrarna mot schemat.

### 7.4 Status `verifierad`

Ett tillägg blir `verifierad` först när ett uppdrag med `kravversion >= tillägg.kravversion` har en godkänd granskning och en slutkvittens med commit. Uppdraget, commit och URL sparas i händelsen. En äldre körning kan alltså leverera sin version men aldrig markera ett nyare tillägg som klart.

## 8. Klient (projektfliken från #111)

- **Rutan:** en textruta och en knapp, "Skicka till Zeus".
  - `request_id` skapas med `crypto.randomUUID()` när utkastet påbörjas och sparas med utkastet i `sessionStorage`. Nyckeln är projekt + användare.
  - Utkastet behålls tills servern har kvitterat just det `request_id`.
- **Dubbelklick:** knappen är upptagen medan anropet pågår, och samma `request_id` skickas igen vid omförsök.
- **Förlorad kvittens:** vid nätfel visas "osäkert om det kom fram". Att skicka igen med samma `request_id` ger samma kvitto (`ny: false`), aldrig en dubblett.
- **Nyare utkast:** ett nytt utkast får ett nytt `request_id`. Ett sent svar för ett gammalt `request_id` raderar aldrig det nya utkastet.
- **Projektbyte och logout:** svar binds till session, generation och projekt, enligt mönstret i 21-produktkrav.js. Ett sent svar ritas inte i fel projekt, och utkast rensas vid logout.
- **Konflikt (`zeus_konflikt`):** "Kraven har ändrats sedan du öppnade sidan". Kraven läses om och utkastet behålls.
- **Kvitto:** projekt, tilläggets text, ny kravversion och status. Polling sker via `zeus_projekt_tillagg_status`.
- **Status visas skilt:** "Levererad version N" och "N tillägg väntar".

## 9. Kontraktsfiler som läggs till när kontraktet är fryst (i 143-PR:en, inte här)

- `contracts/rpc/zeus_projekt_lagg_till.{args,response}.schema.json`
- `contracts/views/zeus_projekt_tillagg_status.row.schema.json`, och utökad `zeus_projekt_forlopp.row.schema.json`
- `contracts/sites-access.json`: RPC och vy, ingen ny tabell exponeras
- `tests/test_contracts.py`: CHECKSUMS och parametermatchning
- `supabase/migrations/143_projekt_tillagg.sql` med självtest i en transaktion, samt `STATUS.json` `ej_i_drift`
- Service_role-RPC:n `zeus_projekt_kravkontroll` och de utökade slutgrindarna i 7.3. Grindarna för moln och publicering kopplas av Codex.

## 10. Acceptans (från #120) och hur den provas

| Krav | Prov |
|---|---|
| Tillägg före första bygget, under agent, test och publicering, och efter klar leverans | Självtest i 143 för de fyra lägena i avsnitt 6, samt workertest för ombindning vid kontrollpunkt |
| Gamla krav och andra projekt oförändrade | Självtest: version N står kvar ordagrant, och ett annat projekts version är orörd |
| Samma `request_id` ger samma svar; samma id med annan text ger konflikt; för gammal `bas_version` ger konflikt | Självtest och kontraktstest |
| Förlorad kvittens, dubbelklick, nyare utkast, projektbyte, logout och polling | Klienttest (node/vm) och Playwright-resa med fejkad databas |
| Ny integration: tom säker platshållare, fel konto eller scope nekas, återupptagning utan dubbla sidoeffekter | `hinder` med behovet; `zeus_sidoeffekter` och idempotent-nycklar per tillägg |
| Budget och mandat hålls; otillräcklig budget ger synligt hinder | Självtest: ingen ändring av mandat eller budget, och `hinder` med belopp |
| En äldre version kan inte markera den nya komplett; nekad gammal fence efter ombindning | Självtest och workertest: `zeus_projekt_klar` med N efter ombindning till N+1 nekas, och `verifierad` kräver `>=` |
| Full CI och oberoende granskning av sista SHA före merge | Som vanligt; ingen driftleverans påstås från spec eller kommentar |

## 11. Öppna frågor till Tobias

1. **Hur vidare efter ett tillägg?** Förslaget är att inget nytt startar av sig självt: befintlig dispatch, kvot och budget bestämmer när nästa omgång körs. Vill du i stället att "Skicka till Zeus" skapar nästa utvecklingsomgång direkt när projektet är klart, fortfarande inom kvot och budget?
2. **Taket på 30 beställda krav (140):** när det nås nekas tillägget med en förklaring. Räcker det, eller vill du att Zeus föreslår en sammanslagning?
