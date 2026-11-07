# Migration i drift efter Tobias godkännande i GitHub

*Tobias 2026-11-06: han vill inte behöva vara på plats vid en viss tid för Supabases bekräftelser.
Workflow: `.github/workflows/zeus-drift-godkand.yml`, kod: `scripts/zeus_drift_godkand.py`, prov:
`tests/test_zeus_drift_godkand.py`.*

**Så körs det:** Claude startar workflowet med numret (Actions → Zeus drift efter godkännande → Run workflow,
`migration` = `NNN` eller `NNN,MMM`). Tobias trycker **Approve** i GitHub-appen när det passar honom.

Ingen automatisk klassning. Varje körning väntar på Tobias godkännande av just den körningen, och flödet är det i
[SAMARBETE.md](../SAMARBETE.md), "Drift av migrationer från 2026-11-04". Kvittot följer
[DRIFTKVITTO.md](../DRIFTKVITTO.md).

## Det Tobias gör en gång

I GitHub: **Settings → Environments → zeus-drift**.

1. **Required reviewers:** bocka i och lägg till dig själv (`Carneteg`). Spara.
2. **Prevent self-review: lämna AV.** Claude startar körningen från ditt konto, så du räknas som den som startade.
   Med spärren på kan ingen godkänna.
3. **Deployment branches and tags:** "Selected branches and tags" med bara `main` (enligt #555 redan gjort;
   kontrollera).
4. Hemligheten `SUPABASE_ACCESS_TOKEN` ska finnas under miljöns secrets (enligt #555 redan gjort).

Saknas steg 1 startar jobbet utan att vänta. Därför prövar jobbet `kor` först två saker, och om någon fattas körs
ingenting:

- att miljön `zeus-drift` har `Carneteg` som required reviewer och en grenregel (`GET environments/zeus-drift`).
  `actions/runs/<id>/approvals` skiljer inte på försök i samma run och har ingen tidsstämpel. Med required reviewer
  kräver GitHub ett nytt godkännande för varje försök, så det är kontrollen av miljön som binder godkännandet till
  det försök som körs;
- att GitHub har ett godkännande från `Carneteg` i miljön `zeus-drift` för körningen.

## Vad som händer

| Jobb | Miljö och nycklar | Vad |
|---|---|---|
| `forbered` | ingen | Exakt en `supabase/migrations/NNN_*.sql` på main, NNN under `ej_i_drift`, de förutsättningar som går att läsa ("kräver NNN", "kör efter NNN" i driftordningen, "NNN kräver …" i filen) under `i_drift` eller tidigare i listan, minst ett självtest `zeus_selftest_*` i filen och ingen transaktionskontroll på toppnivå (se Torrkörning). Jobbsammanfattningen visar sha256, storlek, självtester och varje rad med drop, delete eller truncate. Det är det du godkänner. |
| `kor` | `zeus-drift`, `SUPABASE_ACCESS_TOKEN` bara i körsteget, `concurrency: zeus-drift` utan cancel-in-progress | Väntar på ditt godkännande. Prövar miljöns required reviewer och grenregel, godkännandet och att filen har samma sha256 som visades, att nödstoppet är av och att advisors är 13/0/137/1 (13/0/138/1 när 253 är i drift). Listar väntande larm från `ddl_vakt` och `merge_vakt`. Sedan per migration, i ordning, stopp vid första fel: inte redan i drift, torrkörning, apply, md5, självtester, DDL-loggen, advisors, larm. |
| `bygg` | ingen | Kvittot, `STATUS.json` (NNN till `i_drift`) och `KARTA.migration`/`KARTA.datum`, `node sites-admin/build.mjs`. Kartan visar den högsta migrationen i `i_drift`: körs 237 när 255 redan är i drift står kartan kvar på 255 med 255:s datum. Bara de byggda filerna laddas upp som artefakt. |
| `kvitto` | bara `GITHUB_TOKEN` | Skriver kvittot på nytt utan byggkod, läser byggets filer som data och öppnar kvitto-PR:en. Idempotent: finns kvittogrenen redan pushas inget nytt, och finns en PR för grenen återanvänds den. En gren som redan finns återanvänds bara efter samma prövning som i läget `kvitto_igen`, mot körningens commit. CI startar först vid nästa push (workflowets token); Claude uppdaterar grenen och mergar efter grön CI. |
| `kvittoigen` | bara `GITHUB_TOKEN` | Bara i läget `kvitto_igen` (se nedan); då körs inget annat jobb. |

**Torrkörning:** `begin;`, transaktionens id, markörraden, hela filen, självtesterna och ett avslutande `raise`,
`rollback;`, som en enda fråga genom `POST /v1/projects/{ref}/database/query`. Självtesternas svar bär bara räkneverk
(N/N per självtest) och en nonce per körning.

Det avslutande raise rullar bara tillbaka det som hör till torrkörningens egen transaktion. En sats i filen som
styr transaktionen (`commit`, `end`, `rollback`, `abort`, `begin`, `start transaction`, `savepoint`, `release`,
`prepare transaction`, `commit prepared`) skulle committa allt före sig, så att migrationen blev kvar i drift utan
post i `schema_migrations`. Därför:

- `forbered` avvisar en fil som har en sådan sats på toppnivå, alltså utanför dollar-citerade kroppar
  (`$$ … $$`, `$tagg$ … $tagg$`), strängar (`'…'`, `E'…'`), citerade namn (`"…"`) och kommentarer (`--`, `/* */`).
  `begin … end;` inuti en `$$`-kropp godtas. `begin atomic` avvisas också, eftersom kroppen har semikolon som inte
  går att dela säkert. Filer som 150, 151 och 169 (`begin; … commit;`) körs alltså inte genom flödet. Som i
  Postgres räknas varje tecken utanför ASCII, även astrala tecken, som en del av ett namn: `x😀$a$` är ett namn och
  inte en dollar-tagg, och `åE'…'` är namnet `åE` följt av en vanlig sträng och inte en E-sträng;
- som extra vakt sparar torrkörningen transaktionens id direkt efter `begin`. Är id:t ett annat vid självtesterna
  har transaktionen brutits. Då kör flödet ingen apply och skriver ett STOPP-kvitto med läget **"okänt —
  torrkörningen kan ha lämnat ändringar i drift, kontrollera innan omkörning"**, aldrig "inget ändrat". Vakten
  skriver varje anrop med schemat (`pg_catalog.txid_current()`, `pg_catalog.current_setting`,
  `pg_catalog.set_config`, `operator(pg_catalog.<>)`, `::pg_catalog.text`) och sätter `search_path` till
  `pg_catalog, pg_temp` medan den prövar. En fil som skapar `public.txid_current()` eller sätter
  `search_path = public, pg_catalog` kan alltså inte förfalska jämförelsen. Den tidigare `search_path` återställs
  före självtesterna. Markörraden skrivs däremot ordagrant som i SAMARBETE.md, utan schema, eftersom md5 och
  tidigare kvitton bygger på den formen. Den står först i körtexten, före filen, så filen kan inte påverka den.

**Apply:** `POST /v1/projects/{ref}/database/migrations` med `{"query": körtexten, "name": "NNN_namn"}` och
`Idempotency-Key: zeus-drift-godkand-NNN-<run_id>`. Det är samma endpoint som `apply_migration` använder: den kör
texten och skriver posten i `supabase_migrations.schema_migrations`. Körtexten är

```sql
select set_config('zeus.drift_ja', 'NNN Tobias godkände körningen i GitHub-miljön zeus-drift, run <run_id>', true);
```

ordagrant i den form som SAMARBETE.md skriver, följd av en radbrytning och filen utan sista radbrytningen. md5 räknas
på just den texten. Supabase dokumenterar att endpointen bara är öppen för vissa konton. Bara en tydlig vägran
(400, 401, 403, 404, 409 eller 422) räknas som "inget ändrat", och först när `list_migrations` har lästs efteråt och
bekräftar att migrationen inte står i drift.

**Apply utan säkert svar** (tidsgräns, nätverksfel, en anslutning som bryts efter att begäran skickats, ett oläsligt
svar, 5xx, 408, 429, 499 och andra 4xx, eller en vägran som listan inte kunde bekräfta): frågan kan fortfarande köra på servern och committa
senare. Flödet frågar då efter migrationen i `list_migrations` och efter en post i `schema_migrations` med namnet
och körtextens md5, direkt och sedan tio gånger med 30 sekunder emellan. Syns den körs kontrollerna som vanligt.
Syns den inte blir det ett STOPP-kvitto med läget **"okänt — kan fortfarande committas på servern, kontrollera
innan omkörning"**, jobbet misslyckas och senare nummer körs inte.

**Kontroller efter apply:** versionen i `list_migrations`; `md5(statements[1])` i
`supabase_migrations.schema_migrations` lika med md5 av körtexten och exakt en sats; självtesterna N/N; DDL-loggen
(217) har bara rader med körningens markör; advisors i fyra hinkar (RLS utan policy INFO / ERROR / security definer
för authenticated WARN / läckta lösenord WARN, övriga får inte ändras) lika med läget före, eller med
driftordningens "Advisors väntas bli a/b/c/d" (253: 13/0/138/1). Ett fel efter apply ger ett STOPP-kvitto som utkast,
numret står kvar under `ej_i_drift`, och senare nummer i listan körs inte.

**Kommalista som stoppar:** kvitto-PR:en räknar upp per nummer vad som hände: lyckades (alla kontroller höll),
stoppade efter apply, utfall okänt, stoppade före apply (inte installerat) och kördes inte. Den säger "alla
kontroller höll" bara när varje nummer i körningen lyckades. Även ett oväntat fel mitt i listan stoppar som ett
vanligt stopp: kvittona för nummer som redan gått igenom skrivs alltid ut, så att `bygg` och `kvitto` körs för dem.

Nyckeln skrivs aldrig ut: den maskeras i steget, skickas bara i Authorization-huvudet till api.supabase.com, och
SQL-fel visas bara som SQLSTATE och en maskad kortversion.

## Under 253: incidentärende utan ja i beslutskön

Före 253 godtar `zeus_ddl_vakt` (217) en körning genom Management API med markören. Med 253 i drift godtar den en
markerad körning **bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt** (status ja, svar
ja, besvarad de senaste 24 timmarna). Godkännandet i GitHub-miljön syns inte för databasen. Utan ett sådant ja blir
körningen ett **incidentärende** i `zeus_arende` (källa `ddl_vakt`), inte en fråga i kön.

- Workflowet skriver ut ett ja på `drift_migration` för numret om det finns, men skriver aldrig ett ägarsvar och
  markerar ingen fråga. Det gör Claude efter körningen.
- Ett incidentärende för körningens egen markör räknas som känt brus i kvittot, inte som fel. En DDL-rad utan
  markören stoppar alltid.
- Kör 253 själv: ställ först en fråga `drift_migration` för 253 och låt Tobias svara ja i beslutskön inom 24 timmar
  före körningen (STATUS.json för 253), annars blir 253:s egen DDL efter den nya vakten ett incidentärende.
- **Följduppgift:** en kvittotyp för miljögodkända körningar, så att `zeus_ddl_vakt` kan godta en körning som har
  GitHub-godkännandet som underlag i stället för att öppna ett ärende. Den kräver en egen C-listad migration
  (larmen i 217).

## Kvitto igen

Gick kvittogrenen att pusha men inte PR:en att skapa, kan migrationen inte köras om, eftersom den redan står i
`list_migrations`. Då finns två vägar, och ingen av dem kör något mot databasen:

1. **Kör om jobbet `kvitto`** i samma körning (Re-run failed jobs). Det hittar grenen och öppnar PR:en.
2. **Läget `kvitto_igen`:** starta workflowet med `migration` = samma nummer som körningen och `kvitto_igen` =
   den körningens run-id. Bara jobbet `kvittoigen` körs, utan miljö och utan hemlighet. Det prövar tre saker:
   - att körningen är det här workflowet, startad med `workflow_dispatch` på main i det här repot;
   - att grenen `zeus-drift-godkand/kvitto-<nummer>-run-<run-id>` finns och är exakt en kvittocommit ovanpå
     körningens commit (`head_sha`, den som jobbet `kvitto` checkade ut). Det prövas på tre sätt:
     - commitens enda förälder är `head_sha`;
     - `GET /compare/<head_sha>...<gren>` visar exakt en commit och bara kvittofiler;
     - `GET /compare/main...<gren>` visar exakt en commit före main och samma filer. Det är det PR:en kommer
       att visa, och det betyder att `head_sha` finns på main;
   - att varje nummer har exakt ett kvitto, och att det nämner run-id:t, repot och migrationens fil.

   Sedan öppnar jobbet PR:en, eller återanvänder den som redan finns. Ett STOPP-kvitto blir ett utkast.

## Gränser

- Bara `workflow_dispatch` på main, högst tio nummer per körning, inga dubbletter.
- Baslinjen för advisors står i koden. En ny baslinje är en kodändring (C-listan: `.github/workflows/` och den här
  filen).
- GitHub håller en körning åt gången i gruppen `zeus-drift` och högst en väntande; startas en tredje ersätts den
  väntande. Starta därför en körning i taget.
