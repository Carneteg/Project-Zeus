# Tillägg i pågående projekt: kontraktsförslag (#120)

2026-10-20, Claude, på Tobias uppdrag ("Ja, börja med kontraktsförslaget"). Status: **FRYST rev 6** (2026-10-22). Tobias beslutade frysning ("Frys #123 och börja med migration 143"), efter Codex C2-kvitto 6333383376 (R6–R7 stängda, inga fler fynd) och grön CI på `6bccd3a6`. Ändringar efter frysning kräver ny revision med Codex-granskning. Ingen migration, kod, SQL, driftändring eller flagga ingår i denna PR. Kontraktet fryses först när Codex har granskat och Tobias har godkänt. Då kopplar Codex moln- och publiceringsgrindarna mot det.

Bas: main `502dfbe`. Beställningen och acceptansen finns i #120.

**Revision 2** svarar på Codex granskning av `d311df3`.
- **R1:** verifiering kräver nu proveniens per tillägg (4.2, 7.4); versionsordning räcker inte.
- **R2:** dispatch och uppdragsgrind är specificerade för levererade projekt, och `vantar_pa` skiljer väntan från hinder (6.1–6.2).
- **Preciseringar:**
  - en fryst leveranstupel (4.4);
  - ombindning bara före frysning (7.2);
  - `url` i händelser (4.3);
  - pensionerade gamla signaturer (7.3).

**Revision 3** svarar på Codex omgranskning av `f1f2c7e`.
- **R3:** slutgrindarna är indelade i faser (7.3). Före en extern effekt krävs aktuell claim. Efter en påbörjad effekt gäller tupel och publicerarens identitet, utan att uppdraget återupplivas. Vid avslut gäller previewleasen och `claimed_by` null.
- **R4:** insertordningen är explicit, med en idempotent efterfyllning (5.1 steg 5–6). Granskningen binds till `(commit, kravversion, kravhash)` före frysningen, och tupeln pekar på granskningen (4.4, 4.5), så beviset bakdateras aldrig.
- **Mindre:** acceptanstabellen använder proveniensregeln.

**Revision 4** svarar på Codex R5 (`7180376`): granskningen sparas med den kravversion och kravhash den faktiskt läste. Sparningen nekas om uppdraget har bundits om, och svaret märks aldrig om (4.5).

**Revision 5** (2026-10-22) skriver in Tobias beslut på frågorna i 11.
- **11.1 = A:** ingen direktstart. Befintlig dispatch, kvot och budget avgör (6.1 oförändrad).
- **11.2 = B:** vid 30 krav föreslår Zeus en sammanslagning som ägaren godkänner (nytt 5.4). Proveniensen följer med genom sammanslagningen (4.2), så ett sammanslaget tillägg blir inte `ersatt`.
- **11.3:** Claude och Codex bygger 143 tillsammans med uppdelad skrivägare (nytt 9.1).

**Revision 6** svarar på Codex C2-granskning av rev 5 (`d73f7155`):
- **R6:** inaktualitet är nu ett vanligt svar, inget undantag, och statusen `inaktuell` skrivs under projektlåset så att den inte rullas tillbaka (5.4.2–3). Självtest läser statusen efteråt.
- **R7:** godkännande-RPC:n skriver en tillämpningsrad **före** version v. Triggern hoppar över den generiska fyllningen för just den versionen, och RPC:n fyller bärarproveniensen själv från grupperingen. Därmed uppstår inga `ersatt`-händelser för sammanslagna tillägg (4.2, 5.4.3). Exakt matchningsregel och prov är tillagda.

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
- **Bärare (rev 5):** raden har också `bar_text` (normaliserad), alltså den kravtext i versionen som bär tillägget. Från början är det tilläggets egen text. Om bärartexten finns kvar ordagrant i nästa version följer raden med.
- **Godkänd sammanslagning (rev 5, rättad i rev 6 efter C2 R7):** versionen v från en godkänd sammanslagning fylls **inte** av den generiska triggern utan av godkännande-RPC:n, i samma transaktion.
  - **Tillämpningsrad före v.** RPC:n skriver först `zeus_projekt_krav_tillampning(project_id, version, forslag_id)` (ny, bara-insert, primärnyckel `(project_id, version)`, skrivbar bara från godkännande-RPC:n via en guard). Sedan skrivs v.
  - **Triggern** efter insert i `zeus_projekt_produktkrav` kontrollerar först om det finns en tillämpningsrad för `(project_id, new.version)`. Finns den gör triggern ingenting för den versionen, varken fyllning eller `ersatt`. Finns den inte gäller textregeln ovan som förut. Ingen GUC eller annan klientstyrd signal används.
  - **Fyllning från grupperingen,** direkt efter insert av v. För varje rad `(project_id, v−1, tillagg_id, bar_text)` letar RPC:n upp index i i `bestallda(v−1)` där `lower(btrim(bestallda[i])) = bar_text`.
    - Om i ingår i en grupp g skrivs raden för v med `bar_text = lower(btrim(g.ny_text))`.
    - Om i inte ingår i någon grupp skrivs raden med oförändrad `bar_text`. Kravet står då kvar ordagrant i v, enligt valideringen i 5.4.2.
    - Om inget index matchar avbryts godkännandet med ett undantag och ingenting sparas. Det kan inte hända efter validering, men kontrolleras ändå.
  - Tillägget får ingen `ersatt`-händelse. Ägarens fria helersättning i 140 har ingen tillämpningsrad och följer textregeln som förut.
  - **Exempel (prov):** v1[A,B] där A är tillägg T1:s text. Godkänd sammanslagning A+B→C ger v2[C], och det väntande tillägget T2 ger v3[C,D]. T1 har `bar_text = c` i både v2 och v3 och ingen `ersatt`-händelse. T2 har `bar_text = d` i v3. En efterföljande ägarsparning v4[D] i 140 ger T1 `ersatt` (v4), enligt textregeln.
- **När ägaren tar bort, ersätter eller själv skriver ihop ett tillägg i 140** saknas det i nästa version. Det får då händelsen `ersatt` med den version där det försvann. Ägarens beslut och historiken står kvar, och 140:s skrivväg ändras inte.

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
| `granskning_id` | bigint → zeus_granskningar | Den godkända granskning som föregick frysningen; samma commit, kravversion och kravhash |
| `frusen_at` | timestamptz | |

`unique(task_id, commit_sha, coalesce(run_id,0), coalesce(run_attempt,0))`.

Båda vägarna granskar redan *före* första externa effekten: `molnbygge.parkera` granskar och parkerar sedan, och workerns PC-väg granskar och pushar sedan. Tupeln fryses därför atomiskt vid den första externa effekten. Den refererar granskningen som redan finns, så ingen granskning skrivs i efterhand.
- **Moln:** när bygget parkeras (`zeus_moln_bygge_parkera`, 134), i samma transaktion som bygglagen-raden.
- **PC:** i den nya `zeus_projekt_frys_kravbindning(p_task, p_worker, p_commit, p_granskning)`. Den anropas direkt före `zeus_sidoeffekt_borja` för pushen. `zeus_projekt_kvitto` tar sedan tupelns id.

Frysningen kräver allt detta, annars skapas ingen rad:
- en godkänd granskning med samma `(task, commit, kravversion, kravhash)`;
- att `agent_tasks.kravversion` och `kravhash` fortfarande är lika med granskningens värden (CAS);
- aktuell claim.

Manifest, betrodd snapshot, tester, granskning och recovery binds till tupelns `id`. En rad ändras aldrig, så ett äldre paket kan inte märkas om med uppdragets nya version.

### 4.5 Nya nullbara kolumner

- `agent_tasks.kravversion int` och `agent_tasks.kravhash text`: versionen uppdraget arbetar mot just nu. Den kan bara bindas om enligt 7.2.
- `zeus_projektbyggen.levererad_kravbindning bigint` → `zeus_projekt_kravbindning`: tupeln för den senast godkända leveransen. "Levererad version" och "tillägg väntar" är därmed skilda fält, och den levererade adressen och produkten står kvar medan nästa version byggs.
- `zeus_granskningar.kravversion int`, `kravhash text` och `verifierade_tillagg bigint[]`. Den frysta tupeln pekar sedan på granskningen (4.4).
  - **Granskningen binds till versionen den faktiskt läste (Codex R5).** Granskaren hämtar sitt betrodda underlag *före* modellsteget, och underlaget innehåller `uppdragets_kravversion` och `kravhash`. Dessa skickas som förväntade värden till `zeus_granskning_spara(…, p_kravversion, p_kravhash)`.
  - När svaret sparas kräver RPC:n exakt samma uppdrag, commit, förväntade version och förväntade hash som uppdragets binding *just då*.
  - Har uppdraget bundits om under tiden nekas sparningen med `zeus_spärr: kraven har bundits om under granskningen; granska igen`. Svaret märks aldrig om med den nyare versionen.
  - Frysningen jämför sedan samma identitet: granskningens `(commit, kravversion, kravhash)` mot uppdragets binding.
  - Granskaren anger uttryckligen vilka tillägg som är uppfyllda.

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
5. **Insertordning**, allt i samma transaktion under låset från steg 2:
   - (a) Den nya versionen `v = senaste + 1` beräknas.
   - (b) Raden i `zeus_projekt_tillagg` skrivs, med `kravversion = v`.
   - (c) Produktkravversionen `v` skrivs: `bestallda` = föregående + `[text]`. Acceptans, förslag, `kalla = 'agaren'` och mandatets låsta kriterier är orörda. Triggern efter insert fyller `zeus_projekt_krav_innehall` och ser då raden från (b).
   - (d) `zeus_projekt_krav_innehall_fyll(project, v)` körs ändå uttryckligen. Den är idempotent med `on conflict do nothing`, så proveniensen inte beror på triggerns ordning. Ett självtest kräver att det första tillägget ingår i sin egen version.
   - Om texten redan finns i `bestallda` nekas tillägget med `zeus_spärr: kravet finns redan` före (b). Ingen rad och ingen tom version skapas.
   - Vid 30 beställda krav, taket i 140, kommer `zeus_spärr: projektet har 30 beställda krav` med `sammanslagning_mojlig: true` i felkontexten. Inget sparas. Klienten erbjuder då "Be Zeus föreslå en sammanslagning" (5.4). Taket höjs aldrig.
6. Händelsen `mottagen` och `agent_events('projekt_tillagg_mottaget')` skrivs.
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

### 5.4 Sammanslagning vid 30 krav (Tobias 11.2 = B, rev 5)

Zeus föreslår, ägaren beslutar. Inget slås ihop utan ägarens godkännande, och taket på 30 höjs aldrig.

**Tabell `zeus_projekt_krav_forslag`** (ny; bara-insert för förslagsinnehållet, status via händelsekolumner som bara får sättas en gång):

| Kolumn | Regel |
|---|---|
| `id` | bigint identity PK |
| `project_id`, `request_id` | `unique(project_id, request_id)`, ägarens idempotensnyckel |
| `bas_version` | Kravversionen förslaget gäller |
| `vantande_text` | Tillägget som inte fick plats (samma regler som 5.1) |
| `task_id` | Uppdraget som tar fram förslaget |
| `grupper` | jsonb, null tills förslaget sparats: `[{"kallor":[index…], "ny_text":"…"}]` |
| `status` | `begard`, `foreslagen`, `godkand`, `avvisad`, `inaktuell` eller `hinder` |
| `ny_version` | Versionen godkännandet skapade, annars null |

Högst ett förslag per projekt får vara `begard` eller `foreslagen` samtidigt (partiellt unikt index).

**RPC:er:**
1. `zeus_projekt_sammanslagning_begar(p_projekt, p_text, p_request_id, p_bas_version)`, ägaren. Samma kontroller som 5.1 steg 1–4. Kräver exakt 30 beställda krav. Skapar förslagsraden och ett uppdrag av typen `krav_sammanslagning` i den vanliga kön. Ingen direktstart (11.1); uppdraget körs när en worker tar det, och modellkostnaden går genom växeln under gemensamt budgettak. Samma `request_id` ger samma svar.
2. `zeus_projekt_sammanslagning_spara(p_task, p_worker, p_forslag, p_grupper)`, bara service_role, med uppdragets claim och fence. Valideras i databasen:
   - `bas_version` är fortfarande senaste, annars blir status `inaktuell`;
   - varje grupp har minst två källindex i `bestallda(bas_version)`, och inget index finns i två grupper;
   - `ny_text` följer 140:s regler (10–1000 tecken, trimmad) och krockar inte med ett krav som står kvar;
   - resultatet har högst 29 krav, så att det väntande tillägget får plats;
   - inget krav försvinner: varje gammalt krav står kvar eller ingår i exakt en grupp.
   Valideringsfel ger `zeus_spärr` som undantag. Inget sparas, och förslaget förblir `begard` för ett nytt försök inom uppdragets befintliga omförsöksregler. Budgetstopp ger `hinder` med belopp, och ingen budget höjs.
   **Inaktuell bas (rättat efter C2 R6):** om `bas_version` inte längre är senaste kastas **inget** undantag. Under projektlåset sätts `status = inaktuell` och svaret är `{"status":"inaktuell","senaste_version":N}`. Transaktionen committas, så statusen ligger kvar. Workern behandlar svaret som slutfört utan förslag.
3. `zeus_projekt_sammanslagning_godkann(p_forslag)`, ägaren. Projektraden och förslagsraden låses.
   - Förslaget måste vara `foreslagen`. `godkand` ger samma svar som första gången, utan ny version. `avvisad` eller `inaktuell` ger `zeus_spärr`.
   - **Inaktuell bas (rättat efter C2 R6):** om `bas_version` inte är senaste kastas **inget** undantag. `status = inaktuell` skrivs under låset, och svaret är `{"status":"inaktuell","konflikt":"kraven har ändrats sedan förslaget togs fram","senaste_version":N}`. Transaktionen committas. Ingen kravversion och inget tillägg skapas. Klienten visar konflikten och läser om kraven.
   - Annars, i samma transaktion:
   - (a0) tillämpningsraden `zeus_projekt_krav_tillampning(project_id, v, forslag_id)` skrivs **före** v (4.2);
   - (a) version v skrivs med de sammanslagna kraven, och acceptans, förslag och låsta kriterier är orörda; triggern ser tillämpningsraden och gör ingenting;
   - (b) RPC:n fyller `krav_innehall` för v från grupperingen enligt 4.2;
   - (c) det väntande tillägget läggs till som v+1 med förslagets `request_id`, via samma interna väg som 5.1 steg 5–6;
   - (d) status `godkand` och `ny_version = v`, plus `agent_events('projekt_krav_sammanslagna')`.
4. `zeus_projekt_sammanslagning_avvisa(p_forslag)`, ägaren. Status `avvisad`. Ingen kravversion skapas, och utkastet ligger kvar i klienten.

`krav_sammanslagning` är inget bygguppdrag. Det räknas inte mot 133:s enda aktiva byggare eller mot `projekt.uppdrag_per_dygn`, skriver ingen kod och har ingen extern effekt utöver modellanropet. Pågår ett bygge när ägaren godkänner, är den nya versionen en vanlig kravändring som hanteras med ombindning enligt 7.2 och lägena i 6.3.

Ägaren kan inte redigera ett förslag. Den som vill ändra skriver om kraven själv i Produktkrav (140), och då blir förslaget `inaktuell`.

**Klient:** förslaget visas som "Före → Efter" per grupp, med två knappar: "Godkänn och lägg till" och "Avvisa". Status `begard` visas som "Zeus tar fram ett förslag". Om ingen worker är igång syns samma väntan som i 6.2.

## 6. Hur Zeus tar tillägget vidare

### 6.1 Dispatch och uppdragsgrind (Codex R2)

I dag returnerar `zeus_projekt_uppdrag(…,'bygg')` null när bygget är `klar` (133:208), och `zeus_projekt_dispatch` (081:290) väljer då `marknad`. 143 ändrar *bara valet*, med `create or replace`:

- **`zeus_projekt_dispatch`:** för ett `klar` projekt med väntande tillägg (`tillagg_vantar > 0`) väljs `bygg`, annars `marknad` som i dag. Ett projekt som inte är klart får `bygg` som i dag.
- **`zeus_projekt_uppdrag`:** `bygg` tillåts för `klar` endast när det finns väntande tillägg. Det finns fortfarande en enda aktiv byggare per projekt (133:211). Dygnskvoten `projekt.uppdrag_per_dygn`, budgettaket, mandatkontrollen och nödstoppet är oförändrade.
- **När uppdraget skapas** stämplas `kravversion` och `kravhash` med senaste versionen, och de väntande tilläggen får `inplanerad`.
- **Den tidigare leveransen bevaras:** `zeus_projektbyggen.status` förblir `klar`, och `url` och `levererad_kravbindning` står kvar tills en ny tupel har godkänts och levererats. Ingen ny status som gör en levererad produkt "ej klar".
- **Ingen separat direktstart.** Den dagliga dispatchen (`15 7 * * *`) är den enda startvägen. Tobias beslutade 2026-10-22 (11.1 = A) att det ska vara så.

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

### 7.3 Slutgrindar, per fas (Codex R3)

Alla slutgrindar binds till tupelns id (`p_kravbindning`). Kravet på vem som får anropa följer fasen. 135 släpper medvetet `claimed_by` när previewn registreras, och 134 bokför faktisk publicering även om uppdraget avbrutits under pushen. Ett enda "running och ägt av anroparen" skulle därför antingen blockera giltiga vägar eller förlora sanningen.

| Fas | Grindar | Krav |
|---|---|---|
| **A. Före ny extern effekt** | `zeus_projekt_frys_kravbindning` (PC), `zeus_moln_bygge_parkera` och `zeus_moln_bygge_kontrollera` (134), `zeus_projekt_klar` (PC, agenten äger claimen) | Uppdraget är `running` med `claimed_by` = anroparen. Mandat, budget och nödstopp kontrolleras som i dag. `agent_tasks.kravversion` och `kravhash` är lika med tupelns värden. |
| **B. Efter påbörjad effekt (avstämning)** | `zeus_projekt_kvitto` (PC), `zeus_moln_bygge_avsluta` (134), recovery och checkpoint i 136 | Inget krav på `running`, och uppdraget återupplivas aldrig. Identiteten är den befintliga: `publicerar_worker`, run och attempt i 134, samt ägare och fence i 136. Kvittot måste gälla tupelns commit. Sanningen skrivs även om uppdraget har avbrutits. Terminalkvittensen är idempotent, och en gammal ägare eller fence nekas som i dag. |
| **C. Avslut** | `zeus_moln_preview_avsluta_uppdrag` (135/137) | Uppdraget är `running` med `claimed_by` null, och anroparen äger previewleasen som i dag. Previewns bygglagen-rad ska höra till tupeln. Först här sätts `levererad_kravbindning` i molnet. |

- **Granskning:** granskningen sparas före fas A med `(commit, kravversion, kravhash)` (4.5). Tupeln pekar på granskningen, och en tupel kan aldrig peka på en granskning av en annan commit eller version.
- **Codex** kopplar grindarna i 134, 135, 136 och 137 efter frysningen. PC-grindarna och `zeus_projekt_frys_kravbindning` ingår i min 143-PR.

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

Tillägg i rev 5–6: tabellerna `zeus_projekt_krav_forslag` och `zeus_projekt_krav_tillampning`, kolumnen `bar_text` i `zeus_projekt_krav_innehall`, de fyra RPC:erna i 5.4 med `contracts/rpc/…schema.json`, uppdragstypen `krav_sammanslagning` och dess workerhandler.

### 9.1 Skrivägare för 143 (Tobias 11.3: Claude och Codex tillsammans)

En skrivägare per fil. Den andra granskar exakt head innan merge.

| Del | Skriver | Granskar |
|---|---|---|
| `supabase/migrations/143_projekt_tillagg.sql`, självtest, `STATUS.json`, `contracts/` för RPC och vyer | Claude | Codex |
| Projektfliken (rutan, kvitto, sammanslagningsvy) och klienttester | Claude | Codex |
| Moln- och publiceringsgrindar (134/135-anslutning, `p_kravbindning`), ombindning vid kontrollpunkt i molnworkern | Codex | Claude |
| Workerhandler `krav_sammanslagning` (anropar växeln och sparar via 5.4.2) | Codex | Claude |

Ordning: först SQL-PR:en (branch → torrkörning → självtest). Codex bygger mot dess fryst kontrakt i en egen PR. Drift sker först efter Tobias uttryckliga ja.

## 10. Acceptans (från #120) och hur den provas

| Krav | Prov |
|---|---|
| Tillägg före första bygget, under agent, test och publicering, och efter klar leverans | Självtest i 143 för de fyra lägena i avsnitt 6, samt workertest för ombindning vid kontrollpunkt |
| Gamla krav och andra projekt oförändrade | Självtest: version N står kvar ordagrant, och ett annat projekts version är orörd |
| Samma `request_id` ger samma svar; samma id med annan text ger konflikt; för gammal `bas_version` ger konflikt | Självtest och kontraktstest |
| Förlorad kvittens, dubbelklick, nyare utkast, projektbyte, logout och polling | Klienttest (node/vm) och Playwright-resa med fejkad databas |
| Ny integration: tom säker platshållare, fel konto eller scope nekas, återupptagning utan dubbla sidoeffekter | `hinder` med behovet; `zeus_sidoeffekter` och idempotent-nycklar per tillägg |
| Budget och mandat hålls; otillräcklig budget ger synligt hinder | Självtest: ingen ändring av mandat eller budget, och `hinder` med belopp |
| En äldre version kan inte markera den nya komplett; nekad gammal fence efter ombindning | Självtest och workertest: `zeus_projekt_klar` med N efter ombindning till N+1 nekas; `verifierad` kräver proveniens enligt 7.4 (ingår i den levererade tupelns version och finns i granskningens `verifierade_tillagg`), aldrig versionsordning |
| Codex R3: preview släpper claimen; publicering efter avbrutet uppdrag | Självtest: fas B bokför publicering för ett avbrutet uppdrag utan att återuppliva det; fas C slutför med `claimed_by` null och leasen; gammal ägare eller fence nekas |
| Codex R5: ett fördröjt granskningssvar för N sparas efter ombindning till N+1 | Självtest och workertest: sparningen nekas (`kraven har bundits om under granskningen`) och svaret får aldrig N+1; en ny granskning av N+1 sparas och godtas vid frysningen |
| Codex R4: första tillägget ingår i sin egen version; granskningen före frysningen | Självtest: tillägg 1 finns i `krav_innehall` för v1; frysningen nekas utan en godkänd granskning med samma commit, kravversion och kravhash |
| Codex R1: v1[A] → tillägg v2[A,B] → ägarsparning v3[A] → leverans v3 | Självtest: B blir `ersatt` (v3) och aldrig `verifierad`; `tillagg_vantar` räknar inte B |
| Codex R2: klart projekt med väntande tillägg | Självtest: dispatch väljer `bygg`; en aktiv byggare; kvot och budget orörda; `url` och den levererade tupeln står kvar; `vantar_pa` skiljer kvot, budget och schema |
| Sen ombindning efter frysning; äldre paket | Självtest: `kravkontroll` efter frysning ger `fryst`; slutgrind med en annan tupel nekas; tupelraden är oföränderlig |
| Ingen versionsfri slutväg | Kontraktstest: inga överlagringar utan `p_kravbindning` |
| Rev 5: sammanslagning vid 30 krav | Självtest: tillägg nr 31 nekas med `sammanslagning_mojlig`; förslag med överlappande index, för många krav, försvunnet krav eller dubblett nekas; godkännande skapar v (sammanslagen) och v+1 (tillägget); ett sammanslaget tillägg ingår via bäraren och blir aldrig `ersatt`; inaktuell `bas_version` vid spara och godkänn ger svaret `inaktuell` utan undantag, och en efterföljande läsning visar `status = inaktuell` samt att ingen ny kravversion, inget tillägg och ingen tillämpningsrad skapats (C2 R6); exemplet i 4.2 (v1[A,B] → v2[C] → v3[C,D] → v4[D]) ger T1 `bar_text = c` i v2 och v3, ingen `ersatt` förrän v4, och triggern skapar inga rader för v2 (C2 R7); en tillämpningsrad kan inte skrivas utanför godkännande-RPC:n; avvisning skapar ingen version; samma `request_id` ger inget nytt förslag; taket 30 är orört |
| Full CI och oberoende granskning av sista SHA före merge | Som vanligt; ingen driftleverans påstås från spec eller kommentar |

## 11. Tobias beslut (2026-10-22)

1. **Hur vidare efter ett tillägg? A.** Ingenting startar direkt. Tillägget hamnar i kön, och nästa omgång körs när ordinarie dispatch, kvot och budget tillåter (6.1).
2. **Taket på 30 krav? B.** Zeus föreslår vilka krav som kan slås ihop, och ägaren godkänner (5.4). Taket höjs aldrig.
3. **Vem bygger 143?** Claude och Codex tillsammans, med skrivägare enligt 9.1.

Inga öppna frågor återstår. Kontraktet fryses när Codex har granskat rev 5.
