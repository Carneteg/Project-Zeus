# Tillägg i pågående projekt: kontraktsförslag (#120)

2026-10-20, Claude, på Tobias uppdrag ("Ja, börja med kontraktsförslaget"). Status: **förslag för granskning**. Ingen migration, kod, SQL, driftändring eller flagga ingår i denna PR. Kontraktet fryses först när Codex har granskat och Tobias har godkänt. Då kopplar Codex moln- och publiceringsgrindarna mot det.

Bas: main `502dfbe`. Beställningen och acceptansen finns i #120.

**Revision 2** svarar på Codex granskning av `d311df3`.
- **R1:** verifiering kräver nu proveniens per tillägg (4.2, 7.4); versionsordning räcker inte.
- **R2:** dispatch och uppdragsgrind är specificerade för levererade projekt, och `vantar_pa` skiljer väntan från hinder (6.1–6.2).
- **Preciseringar:**
  - en fryst leveranstupel (4.4);
  - ombindning bara före frysning (7.2);
  - `url` i händelser (4.3);
  - pensionerade gamla signaturer (7.3).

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

### 4.1 `zeus_projekt_tillagg` (ny, bara-insert)

| Kolumn | Typ | Regel |
|---|---|---|
| `id` | bigint identity PK | Tilläggets stabila identitet (proveniens). Följer tillägget genom alla versioner |
| `project_id` | uuid → board_projects | |
| `request_id` | uuid | Klientens idempotensnyckel; `unique(project_id, request_id)` |
| `text` | text | 10–1000 tecken, trimmad, samma regel som ett beställt krav i 140 |
| `bas_version` | int | Kravversionen ägaren såg när tillägget skickades |
| `kravversion` | int | Kravversionen tillägget skapade |
| `created_at` | timestamptz | |

En guardtrigger tillåter bara insert via `zeus_projekt_lagg_till`; update, delete och truncate nekas.

### 4.2 `zeus_projekt_krav_innehall` (ny, bara-insert): vilka tillägg varje kravversion innehåller

`(project_id, version, tillagg_id)` som primärnyckel. En rad betyder att tillägget ingår i den kravversionen.

- **Varje ny version fylls i av en trigger** efter insert i `zeus_projekt_produktkrav`, oavsett om versionen kommer från `zeus_projekt_lagg_till` eller från ägarens befintliga helersättning i 140.
- **Ett tillägg ingår** om dess exakta text finns i versionens `bestallda`. Jämförelsen sker efter `btrim` och `lower`, samma normalisering som 140:s dubblettspärr.
- **När ägaren tar bort, ersätter eller slår ihop ett tillägg** saknas det i nästa version. Det får då händelsen `ersatt` med den version där det försvann. Ägarens beslut och historiken står kvar, och 140:s skrivväg ändras inte.

Därmed kan **versionsordning ensam aldrig verifiera ett tillägg** (Codex R1). Motexemplet hanteras så här: v1[A] → tillägg v2[A,B] → ägarsparning v3[A] → B blir `ersatt` (v3). En godkänd leverans av v3 verifierar bara det v3 innehåller.

### 4.3 `zeus_projekt_tillagg_handelser` (ny, bara-insert)

Status härleds ur händelserna, så historiken skrivs aldrig över.

| Kolumn | Typ |
|---|---|
| `id` | bigint identity PK |
| `tillagg_id` | bigint → zeus_projekt_tillagg |
| `status` | `mottagen`, `inplanerad`, `byggs`, `verifierad`, `hinder` eller `ersatt` |
| `task_id` | uuid null |
| `kravversion` | int null: versionen händelsen gäller |
| `commit_sha` | text null: bara vid `verifierad` |
| `url` | text null: bara vid `verifierad`, den levererade adressen |
| `hinder` | text null: bara vid `hinder`, kort förklaring och vad som behövs |
| `created_at` | timestamptz |

### 4.4 `zeus_projekt_kravbindning` (ny, bara-insert): den frysta leveranstupeln

En rad per uppdrag och leveransförsök. Den gäller båda vägarna, PC och moln, och är den enda källan för vilken kravversion en artefakt byggdes mot.

| Kolumn | Typ | Regel |
|---|---|---|
| `id` | bigint identity PK | |
| `task_id` | uuid → agent_tasks | |
| `kravversion` | int | |
| `kravhash` | text | `zeus_projekt_produktkrav.sha256` för den versionen |
| `commit_sha` | text | 40 hex |
| `paket_sha256` | text null | Molnet: samma som `zeus_moln_bygglagen.paket_sha256` |
| `run_id`, `run_attempt` | bigint null | Molnet: samma som bygglagen |
| `frusen_at` | timestamptz | |

`unique(task_id, commit_sha, coalesce(run_id,0), coalesce(run_attempt,0))`. Tupeln fryses atomiskt:
- **Moln:** när bygget parkeras (`zeus_moln_bygge_parkera`, 134), i samma transaktion som bygglagen-raden.
- **PC:** i `zeus_projekt_kvitto`.

Manifest, betrodd snapshot, tester, granskning och recovery binds till tupelns `id`. En rad ändras aldrig, så ett äldre paket kan inte märkas om med uppdragets nya version.

### 4.5 Nya nullbara kolumner

- `agent_tasks.kravversion int` och `agent_tasks.kravhash text`: versionen uppdraget arbetar mot just nu. Den kan bara bindas om enligt 7.2.
- `zeus_projektbyggen.levererad_kravbindning bigint` → `zeus_projekt_kravbindning`: tupeln för den senast godkända leveransen. "Levererad version" och "tillägg väntar" är därmed skilda fält, och den levererade adressen och produkten står kvar medan nästa version byggs.
- `zeus_granskningar.kravbindning bigint` och `zeus_granskningar.verifierade_tillagg bigint[]`: granskaren bedömer en specifik tupel och anger uttryckligen vilka tillägg som är uppfyllda.

## 5. RPC och vyer (ägaren, `authenticated` + `is_admin()`)

### 5.1 `zeus_projekt_lagg_till(p_projekt uuid, p_text text, p_request_id uuid, p_bas_version int) → jsonb`

**Argument** (`additionalProperties: false`):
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
1. Bara ägaren får anropa. Projektet måste ha mandat och får inte vara `dödad`, annars `zeus_spärr: …`.
2. Projektraden låses med `for update`.
3. **Idempotens:** samma `(project_id, request_id)` ger samma svar med `ny: false`, utan ny rad eller sidoeffekt. Samma id med annan text ger `zeus_konflikt: request_id används redan för ett annat tillägg`.
4. **Versionskontroll:** om `p_bas_version` inte är senaste versionen blir svaret `zeus_konflikt: kraven har ändrats sedan du läste dem (version X)`. Inget sparas.
5. En ny produktkravversion skapas: `bestallda` = föregående + `[text]`. Acceptans, förslag, `kalla = 'agaren'` och mandatets låsta kriterier är orörda.
   - Finns texten redan i `bestallda` nekas tillägget med `zeus_spärr: kravet finns redan`, och ingen tom version skapas.
   - Vid 30 beställda krav, taket i 140, kommer `zeus_spärr: projektet har 30 beställda krav; slå ihop krav i Produktkrav först`.
6. `zeus_projekt_tillagg`, innehållsraderna (4.2), händelsen `mottagen` och `agent_events('projekt_tillagg_mottaget')` skrivs.
7. Inget uppdrag startas av RPC:n (avsnitt 6).

### 5.2 Vyn `zeus_projekt_tillagg_status` (`security_invoker`, bara ägaren)

En rad per tillägg:
- `tillagg_id, project_id, request_id, text, bas_version, kravversion`;
- `status`: den senaste händelsen;
- `hinder, task_id, commit_sha, url, mottagen_at, uppdaterad_at`;
- `vantar_pa`, som förklarar varför inget uppdrag har skapats ännu (6.2).

### 5.3 Utökning av `zeus_projekt_forlopp` (133), bara nya kolumner

`kravversion` (senaste), `levererad_kravversion`, `tillagg_vantar` och `vantar_pa`.
- `tillagg_vantar` räknar tillägg som ingår i senaste versionen men inte är `verifierad` (4.2 och 7.4).
- Ett `ersatt` tillägg räknas aldrig som väntande, och heller aldrig som verifierat.

## 6. Hur Zeus tar tillägget vidare

### 6.1 Dispatch och uppdragsgrind (Codex R2)

I dag returnerar `zeus_projekt_uppdrag(…,'bygg')` null när bygget är `klar` (133:208), och `zeus_projekt_dispatch` (081:290) väljer då `marknad`. 143 ändrar *bara valet*, med `create or replace`:

- **`zeus_projekt_dispatch`:** för ett `klar` projekt med väntande tillägg (`tillagg_vantar > 0`) väljs `bygg`, annars `marknad` som i dag. Ett projekt som inte är klart får `bygg` som i dag.
- **`zeus_projekt_uppdrag`:** `bygg` tillåts för `klar` endast när det finns väntande tillägg. Det finns fortfarande en enda aktiv byggare per projekt (133:211). Dygnskvoten `projekt.uppdrag_per_dygn`, budgettaket, mandatkontrollen och nödstoppet är oförändrade.
- **När uppdraget skapas** stämplas `kravversion` och `kravhash` med senaste versionen, och de väntande tilläggen får `inplanerad`.
- **Den tidigare leveransen bevaras:** `zeus_projektbyggen.status` förblir `klar`, och `url` och `levererad_kravbindning` står kvar tills en ny tupel har godkänts och levererats. Ingen ny status som gör en levererad produkt "ej klar".
- **Ingen separat direktstart.** Den dagliga dispatchen (`15 7 * * *`) är den enda startvägen. Fråga 11.1 avgör om det ska ändras.

### 6.2 `vantar_pa`: varför inget har startat (skilt synligt)

Det är en läsfunktion `zeus_projekt_tillagg_vantar_pa(project_id)`, utan sidoeffekt. Den returnerar den första som gäller av:

| Värde | Betydelse |
|---|---|
| `aktivt_uppdrag` | Ett uppdrag pågår; tillägget tas vid nästa säkra kontrollpunkt eller i nästa omgång |
| `nodstopp` | Nödstoppet är på |
| `mandat` | Mandatet tillåter inte publicering, så ett nytt ägarbeslut behövs |
| `kvot` | Dygnskvoten för bygguppdrag är förbrukad (X av Y); nästa försök är vid nästa dispatch efter midnatt |
| `budget` | Byggbudgeten räcker inte (X kr kvar, minst 1 kr krävs), så ett ägarbeslut behövs och budgeten höjs inte |
| `schema` | Allt är tillåtet; väntar på nästa schemalagda dispatch (tid) |

`mandat` och `budget` skrivs också som händelsen `hinder` på tilläggen, en gång per orsak och version. De kräver Tobias. `kvot`, `schema` och `aktivt_uppdrag` är väntan, inga hinder.

### 6.3 Lägen

| Läge när tillägget kommer | Vad som händer |
|---|---|
| Inget aktivt uppdrag, inget bygge än | Kraven gäller från första bygget, och tilläggen blir `inplanerad` när uppdraget skapas. |
| Agentsteget pågår, ingen tupel fryst | Ombindning vid nästa säkra kontrollpunkt (7.2). Tilläggen blir `byggs`. |
| En tupel är fryst (test, granskning eller publicering pågår) | Ingen ombindning. Körningen levererar sin tupel. Tilläggen väntar till nästa omgång (6.1). |
| Projektet är `klar` | Den levererade versionen står kvar. Nästa dispatch väljer `bygg` (6.1) inom kvot och budget. |
| Budget eller mandat räcker inte | Händelsen `hinder` med förklaring. Ändringen ligger kvar och ingen budget höjs. |

## 7. Versionsgrinden: en äldre körning får aldrig slutkvittera en nyare version

### 7.1 Bindning

`agent_tasks.kravversion` och `kravhash` sätts när uppdraget skapas. `zeus_projekt_lage` får `uppdragets_kravversion` och returnerar kraven för just den versionen, inte den senaste.

### 7.2 Ombindning: `zeus_projekt_kravkontroll(p_task uuid, p_worker uuid, p_kravversion int) → jsonb` (bara service_role)

- Uppdraget måste vara `running` med `claimed_by = p_worker`, och `p_kravversion` måste vara uppdragets nuvarande version. Annars kommer `zeus_spärr: inaktuell kravversion` och workern avbryter.
- **Ombindning tillåts bara om ingen `zeus_projekt_kravbindning`-rad finns för uppdraget**, det vill säga innan något har frusits. Den sker med CAS på `(kravversion, kravhash)`. Svaret blir `{ombunden: true, kravversion, kravhash, nya_krav}`.
- Finns en fryst tupel kommer `{ombunden: false, orsak: 'fryst'}`. Det gäller även en sen ombindning efter frysning, som därför aldrig kan märka om ett äldre paket.
- Den gamla versionen är en nekad fence. Varje slutgrind som får den gamla versionen nekar.

### 7.3 Slutgrindar

Alla slutgrindar tar `p_kravbindning bigint` (tupelns id). De kräver att tupeln hör till uppdraget, att uppdraget är `running` och ägt av anroparen, och att `agent_tasks.kravversion` är lika med tupelns version.

- **PC:** `zeus_projekt_kvitto` fryser tupeln och returnerar dess id. `zeus_projekt_klar(p_task, p_kravbindning, p_sammanfattning)` sätter `levererad_kravbindning`.
- **Moln:** `zeus_moln_bygge_parkera` fryser tupeln. `zeus_moln_bygge_kontrollera`, `zeus_moln_bygge_avsluta` (134) och `zeus_moln_preview_avsluta_uppdrag` (135) kräver tupeln. Recovery i 136 binds till samma tupel. **Codex kopplar dessa efter frysningen.**
- **Granskning:** `zeus_granskningar.kravbindning` måste vara tupeln, och dess commit måste vara tupelns commit.

**Gamla signaturer pensioneras uttryckligen.** 143 kör `drop function` på de gamla överlagringarna (till exempel `zeus_projekt_klar(uuid, text)`) i samma migration, så det finns aldrig en versionsfri slutväg kvar. Anroparna byts i samma PR.

En worker med gammal kod får då ett tydligt fel och stannar. Det är avsiktligt: den säkra riktningen.

`tests/test_contracts.py` kontrollerar att varje slutgrind saknar en överlagring utan `p_kravbindning`.

### 7.4 `verifierad`, med proveniens och inte versionsordning

Ett tillägg blir `verifierad` först när allt detta gäller för samma tupel T:
1. T är levererad: `levererad_kravbindning = T`, med commit och URL.
2. Tillägget ingår i T:s kravversion enligt `zeus_projekt_krav_innehall`.
3. Den godkända granskningen av T har tilläggets id i `verifierade_tillagg`.

Ett tillägg som ingår men saknas i granskningens lista förblir väntande och syns som det. Ett `ersatt` tillägg kan aldrig bli verifierat. Händelsen sparar uppdrag, commit och URL.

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
- Tabellerna `zeus_projekt_krav_innehall` och `zeus_projekt_kravbindning`, triggern på 140 (bara efter insert, ingen ändring av 140:s skrivväg), `zeus_projekt_tillagg_vantar_pa`, ändrad `zeus_projekt_dispatch` och `zeus_projekt_uppdrag`, service_role-RPC:n `zeus_projekt_kravkontroll` och slutgrindarna i 7.3 med `drop function` av de gamla signaturerna. Grindarna för moln och publicering kopplas av Codex.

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
| Codex R1: v1[A] → tillägg v2[A,B] → ägarsparning v3[A] → leverans v3 | Självtest: B blir `ersatt` (v3) och aldrig `verifierad`; `tillagg_vantar` räknar inte B |
| Codex R2: klart projekt med väntande tillägg | Självtest: dispatch väljer `bygg`; en aktiv byggare; kvot och budget orörda; `url` och den levererade tupeln står kvar; `vantar_pa` skiljer kvot, budget och schema |
| Sen ombindning efter frysning; äldre paket | Självtest: `kravkontroll` efter frysning ger `fryst`; slutgrind med en annan tupel nekas; tupelraden är oföränderlig |
| Ingen versionsfri slutväg | Kontraktstest: inga överlagringar utan `p_kravbindning` |
| Full CI och oberoende granskning av sista SHA före merge | Som vanligt; ingen driftleverans påstås från spec eller kommentar |

## 11. Öppna frågor till Tobias

1. **Hur vidare efter ett tillägg?** Förslaget är att inget nytt startar av sig självt: befintlig dispatch, kvot och budget bestämmer när nästa omgång körs. Vill du i stället att "Skicka till Zeus" skapar nästa utvecklingsomgång direkt när projektet är klart, fortfarande inom kvot och budget?
2. **Taket på 30 beställda krav (140):** när det nås nekas tillägget med en förklaring. Räcker det, eller vill du att Zeus föreslår en sammanslagning?
