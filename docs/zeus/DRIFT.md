# Migration i drift med Tobias ja i DRIFT_JA.json

**Stående drift-ja (2026-12-07):** för en teknisk migration utanför C-listan skrivs posten i `DRIFT_JA.json` med Tobias stående ja enligt [AUTONOMI.md, ändring 2026-12-07](AUTONOMI.md#ändring-2026-12-07-stående-drift-ja-för-tekniska-migrationer), fortfarande bunden till filens sha256. C-listade migrationer kräver Tobias summabundna ja som förut. Flödet nedan är oförändrat.

*Tobias 2026-11-06: han vill inte behöva vara på plats vid en viss tid för Supabases bekräftelser. Tobias
2026-11-07: repot är privat på en plan utan required reviewers, så miljön `zeus-drift` kan inte ha en, och "det är
okej att den inte väntar på mig". Workflow: `.github/workflows/zeus-drift-godkand.yml`, kod:
`scripts/zeus_drift_godkand.py`, prov: `tests/test_zeus_drift_godkand.py`.*

## Ja och Nej i Kommandobryggan

*Tobias 2026-12-25, "Ja, bygg knapparna".* Tobias kan ge sitt ja till en migration med knappen på Idag.

1. Den som vill ha ett ja lägger `docs/zeus/driftfragor/NNN.json` i en PR: `fraga`, `varfor`, `ja`, `nej` och `rad` i
   vardagssvenska och `sql_sha256` för exakt den SQL-fil som ligger på main. Skriv aldrig affärsdata där, repot är publikt.
2. `scripts/agent_aktivitet.py` (workflowet zeus-agentaktivitet) ställer frågan i beslutskön när numret väntar och
   summan stämmer. Ändras SQL-filen blir frågan inaktuell. Då krävs en ny förklaring och ett nytt svar.
   Kontrollera före PR:en att migrationen går att installera i dag, till exempel att källorna den låser med md5 stämmer
   med databasen. Annars lovar kortet något som inte går att göra.
3. Svaret sparas i `zeus_agarbeslut` med vem och när. Ett nej tar bort kortet tills SQL-filen ändras. Ångrar Tobias sig ger han sitt ja i chatten.
4. Ingen larmar om ett nytt ja: Claude läser svaren i `zeus_agarbeslut`. Efter ett ja för Claude in posten i `DRIFT_JA.json` med datum, citatet från kortet, frågans id och samma `sql_sha256`.
   Kontrollera först att raden i `zeus_agarbeslut` har `status` ja, `svar_av` och samma summa i `detaljer`.

Tar Tobias tillbaka ett ja installeras ändringen inte och posten tas bort ur `DRIFT_JA.json` om den hunnit dit. Avsluta
frågan som inaktuell med `zeus_agarbeslut_verkstall` innan nästa rapport. Gör likadant med en öppen fråga vars
förklaring rättas, eftersom skriptet bara jämför SQL-filens summa. Installera inom 24 timmar från svaret, annars
loggar 253:s DDL-vakt ett incidentärende.

Skriptet svarar aldrig och installerar aldrig. Granskning, torrkörning, självtester och grindarna nedan är oförändrade.

## Körningen

**Så körs det:** Claude startar workflowet med numret (Actions → Zeus drift efter godkännande → Run workflow,
`migration` = `NNN` eller `NNN,MMM`). Ingen människa trycker på något: körningen väntar inte på ett godkännande.

Tobias egna ja klassas inte automatiskt. Byggarens lågriskpost prövas också av klassaren (se Lågrisk nedan). Grindarna är fyra:
1. **Listan:** numret står i `supabase/migrations/DRIFT_JA.json`, med Tobias citat och datum. `forbered` vägrar
   ett nummer som inte står där, och `kor` läser listan igen från samma checkout (`github.sha`). Filen ligger under
   `supabase/migrations/`, så den är C-listad och bara Tobias ändrar den. Det är "Tobias ja per migration" i repot.
   **Ägarbeslut 2026-11-11 ("Zeus avgör lågrisk själv"):** för en lågriskmigrering (BK-A, se
   [ROLLER.md](ROLLER.md)) för byggaren själv in posten, med datum, det citatet och som källa PR:en och, för ett
   större jobb, granskarens kvitto. En PR som bara för in en sådan post och raden i `STATUS.json` räknas som
   lågrisk. Migrationer på C-listan, destruktiv SQL och kritisk kvalitetsrisk kräver som förut Tobias eget ja.
   En lågriskpost har citatet "Zeus avgör lågrisk själv", måste ha `sql_sha256` och körs bara om klassaren säger
   BK-A (se [Lågrisk: klassaren som extra grind](#lågrisk-klassaren-som-extra-grind-555)).
   Listan har nu 237, 243, 247, 248, 249, 250, 251, 252 och 253, med Tobias ja i chatten 2026-11-06 (för 237, 247,
   248 och 250 återgivet av koordinatorn). Fältet `beslut_utan_vantan` bär beslutet från 2026-11-07 att en körning
   inte väntar på ett godkännande i GitHub.
2. **main:** workflowet kör bara på main, och `kor` kräver att miljön `zeus-drift` bara tillåter grenen main.
3. **Torrkörningen** (begin … rollback, med vakten för transaktionen).
4. **Självtesterna** N/N i torrkörningen och i drift, och kontrollerna efter apply.

253 körs med Tobias ja på `drift_migration` i beslutskön (svar ja, inom 24 timmar). Utan det loggar 253:s DDL-vakt
körningen som ett incidentärende, men stoppar den inte (se nedan). Flödet är det
i [SAMARBETE.md](../SAMARBETE.md), "Drift av migrationer från 2026-11-04". Kvittot följer
[DRIFTKVITTO.md](../DRIFTKVITTO.md).

## Lågrisk: klassaren som extra grind (#555)

Ägarbeslutet 2026-11-11 låter byggaren föra in posten för en lågriskmigrering (BK-A). Den statiska klassaren
`scripts/drift_klassa.py` (från #555) är en extra grind för just de posterna. Det finns fortfarande bara en väg
till drift: det här workflowet. #555:s eget workflow, som körde mergade migrationer utan någon post, finns inte.

En post räknas som byggarens lågriskpost när citatet är "Zeus avgör lågrisk själv". Då gäller, i `forbered` och
igen i `kor`:

1. Posten har `sql_sha256` för exakt filen. Annars körs inget.
2. Commiten som förde in filen på mains första-förälder-kedja hittas, och dess förälder finns. Utcheckningen har
   hela historiken (`fetch-depth: 0`); en grund utcheckning stoppar.
3. Den commiten ändrar inte grindens filer (klassaren, `scripts/zeus_drift_godkand.py`, workflowet och
   `.github/CODEOWNERS`) och ingen annan befintlig migrationsfil. `STATUS.json`, `DRIFT_JA.json` och `CHECKSUMS*`
   får ändras. Filen har inte ändrats efter att den kom in, och numret är högre än alla migrationsfiler i
   föräldern.
4. Filen skapar bara nytt. Inget objekt som filen skapar (även med `create or replace`), ändrar, tar bort eller
   sätter rättigheter på får stå i någon migrationsfil hos föräldern. Detta prövas av grinden från main-HEAD,
   oberoende av klassarens version och av objektens namn (Codex NACK på c633969: en ersatt kvalitetsgrind).
   Grinden läser filen med en egen SQL-lexer (Codex NACK på 0c39d1d): kommentarer, även nästlade, skiljer tokens
   åt, strängar och citerade namn läses som i Postgres och dollar-kroppar lexas som SQL. Det som inte går att
   inventera säkert stoppar: dynamisk SQL (`execute`), ett annat schema, en oavslutad kommentar eller sträng, och
   DDL-former utanför listan.
5. Klassaren och migrationshistoriken tas från föräldern, inte från main-HEAD, och klassaren säger BK-A. Klassaren
   räknar dessutom ersättning av en befintlig grindfunktion (kvalitet, mandat, leverans, merge, ägarbeslut, drift,
   självändring, nödstopp) som hård C.
6. I `kor`, före torrkörningen: inget som klassaren kallar nytt eller som filen skapar (tabeller, vyer och
   funktioner) finns redan i drift.

Allt annat stoppar före torrkörningen, och då krävs Tobias eget ja i `DRIFT_JA.json`. Klassaren är medvetet
strängare än definitionen av lågrisk i [ROLLER.md](ROLLER.md): den godkänner bara satsformer den känner igen
(standardnej), så de flesta äldre migrationer skulle kräva Tobias ja (`python3 scripts/drift_klassa.py --alla`).
Reglerna står i klassarens dokumentation överst i `scripts/drift_klassa.py`. Kvittot och kvitto-PR:en säger att
det var en lågriskpost och inte Tobias eget ja. Markören `zeus.drift_ja` är oförändrad.

`.github/workflows/zeus-drift-lint.yml` (`scripts/drift_lint.py`) visar om klassaren skulle godta en ny eller ändrad
migrationsfil och hur den kan skrivas om. Sedan 2026-11-26 körs den bara vid push till main som rör
`supabase/migrations/**` och varje natt, inte på PR ([CI.md](CI.md)). Före merge körs klassningen lokalt:
`python3 scripts/drift_lint.py --bas origin/main`. I CI tas klassaren och lint-skriptet från bas-sha och körs med
`python3 -I`; utcheckningen läses bara som data. Det är bara information och stoppar aldrig en merge.

## Mall för nya migrationer

En ny migration blir BK-A när den följer de här reglerna:

1. **Security definer:** `set search_path = public, pg_temp`. Direkt efter `create function` står
   `revoke all on function <namn>(<typer>) from public, anon, authenticated;`, med samma signatur.
   - En intern funktion får grant bara till `service_role`.
   - En funktion för ägaren får `grant execute … to authenticated` bara om första satsen är
     `if not public.is_admin() then raise exception '…'; end if;`. Då stängs den bara för public och anon.
2. **Självtest:**
   - funktionen heter `zeus_selftest_*` och returnerar `table (test text, ok boolean, detalj text)`;
   - alla skrivningar, och `set_config('request.jwt.claims', …, true)`, står i ett inre `begin … exception`-block
     som är rak kod och slutar med `raise exception 'zeus_selftest_rollback';`;
   - funktionen stängs med `revoke all … from public, anon, authenticated, service_role` och har ingen grant;
   - migrationen anropar den aldrig själv;
   - testet läser inte tabelldata in i variabler eller utdata, utom ur tabeller som filen själv skapar.
3. **Ingen `delete` i funktionskroppar.** Markera raden i stället, till exempel `status = 'arkiverad'`.
4. **`zeus_installningar`:**
   - nya rader läggs till med `insert … (…, nyckel, …) values (…)` och `on conflict (nyckel) do nothing`, med en
     ny nyckel som ensam strängliteral och utan ord som rör tak, budget, kostnad, nödstopp eller rättigheter;
   - en rad som samma fil lägger in får uppdateras med `where nyckel = '<nyckel>'`. Befintliga inställningar ändras
     aldrig av en BK-A-migration.
5. **Vyer:** `with (security_invoker = true)`.
6. **Policyer:** `to authenticated using (public.is_admin())`, utan or och utan true.
7. **Skrivningar vid installationen** bara i nya tabeller som filen skapar. Triggers bara på dem, med egna
   funktioner. `revoke … from authenticated` bara på egna objekt.

Exemplet `MALL_900` i `tests/test_drift_klassa.py` följer mallen och ger BK-A.

## Det Tobias gör en gång

I GitHub: **Settings → Environments → zeus-drift**.

1. **Deployment branches and tags:** "Selected branches and tags" med bara grenen `main` (enligt #555 redan gjort;
   kontrollera).
2. Hemligheten `SUPABASE_ACCESS_TOKEN` ska finnas under miljöns secrets (enligt #555 redan gjort).

Jobbet `kor` prövar först att miljön finns och bara tillåter grenen main:
- `GET environments/zeus-drift` ska ha `deployment_branch_policy` med `custom_branch_policies`. "Protected
  branches" godtas inte, eftersom det kan omfatta fler grenar.
- `GET environments/zeus-drift/deployment-branch-policies` ska vara exakt grenen `main`.

Annars körs ingenting. Required reviewer krävs inte. Finns ändå ett godkännande i GitHub för körningen loggas det.

## Vad som händer

| Jobb | Miljö och nycklar | Vad |
|---|---|---|
| `forbered` | ingen | NNN står i `supabase/migrations/DRIFT_JA.json`, exakt en `supabase/migrations/NNN_*.sql` på main, NNN under `ej_i_drift` (i `STATUS.json` eller som `supabase/migrations/vantar/NNN.json`, se [README](../../supabase/migrations/vantar/README.md)), de förutsättningar som går att läsa ("kräver NNN", "kör efter NNN" i driftordningen, "NNN kräver …" i filen) under `i_drift` eller tidigare i listan, minst ett självtest `zeus_selftest_*` i filen och ingen transaktionskontroll på toppnivå (se Torrkörning). Jobbsammanfattningen visar Tobias ja ur listan, sha256, storlek, självtester och varje rad med drop, delete eller truncate. |
| `kor` | `zeus-drift`, `SUPABASE_ACCESS_TOKEN` bara i körsteget, `concurrency: zeus-drift` utan cancel-in-progress | Väntar inte. Prövar att miljön bara tillåter main, att varje nummer står i DRIFT_JA.json (från `github.sha`) och att filen har samma sha256 som visades, att nödstoppet är av och att advisors är baslinjen (se Advisors nedan). Listar väntande larm från `ddl_vakt` och `merge_vakt`. Sedan per migration, i ordning, stopp vid första fel: inte redan i drift, torrkörning, apply, md5, självtester, DDL-loggen, advisors, larm. |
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
select set_config('zeus.drift_ja', 'NNN Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run <run_id>', true);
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
driftordningens "Advisors väntas bli a/b/c/d" (se Advisors nedan). Ett fel efter apply ger ett STOPP-kvitto som utkast,
numret står kvar under `ej_i_drift`, och senare nummer i listan körs inte.

**Advisors (från 243, 2026-11-07):** baslinjen före en körning är det värde som `STATUS.json` har registrerat för
den senaste migrationen i `i_drift` (listan är i körordning): sista "Advisors a/b/c/d" i dess driftordning, som
`bygg` skriver med raden om driften. Bara när inget är registrerat där gäller reservvärdet i koden (13/0/137/1,
läget före 243). Varje nummer under `ej_i_drift` som ändrar advisors anger i sin driftordning "Advisors väntas bli
a/b/c/d från e/f/g/h". Med "från" prövas läget före innan något körs, så att en körning i en annan ordning stoppar
före apply och inte efter. Saknas uppgiften väntas advisors vara oförändrade. Övriga lints får aldrig ändras.
Säkerhetsegenskapen är densamma som förut: varje ändring av advisors som inte står i repot stoppar körningen,
mellan körningar (baslinjen) och efter apply (det väntade värdet). Hur värdena räknas (nya security definer-funktioner
som `authenticated` får köra, nya tabeller med RLS utan policy) står i PR:en som införde regeln och i kvittot för 243
(`docs/reviews/MIGRATION-243-DRIFT-2026-11-07.md`).

**Kommalista som stoppar:** kvitto-PR:en räknar upp per nummer vad som hände: lyckades (alla kontroller höll),
stoppade efter apply, utfall okänt, stoppade före apply (inte installerat) och kördes inte. Den säger "alla
kontroller höll" bara när varje nummer i körningen lyckades. Även ett oväntat fel mitt i listan stoppar som ett
vanligt stopp: kvittona för nummer som redan gått igenom skrivs alltid ut, så att `bygg` och `kvitto` körs för dem.

Nyckeln skrivs aldrig ut: den maskeras i steget, skickas bara i Authorization-huvudet till api.supabase.com, och
SQL-fel visas bara som SQLSTATE och en maskad kortversion.

## Under 253: incidentärende utan ja i beslutskön

Före 253 godtar `zeus_ddl_vakt` (217) en körning genom Management API med markören. Med 253 i drift godtar den en
markerad körning **bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt** (status ja, svar
ja, besvarad de senaste 24 timmarna). Listan DRIFT_JA.json syns inte för databasen. Utan ett sådant ja blir
körningen ett **incidentärende** i `zeus_arende` (källa `ddl_vakt`), inte en fråga i kön.

- Workflowet skriver ut ett ja på `drift_migration` för numret om det finns, men skriver aldrig ett ägarsvar och
  markerar ingen fråga. Det gör Claude efter körningen.
- Ett incidentärende för körningens egen markör räknas som känt brus i kvittot, inte som fel. En DDL-rad utan
  markören stoppar alltid.
- Kör 253 själv: ställ först en fråga `drift_migration` för 253 och låt Tobias svara ja i beslutskön inom 24 timmar
  före körningen (STATUS.json för 253), annars blir 253:s egen DDL efter den nya vakten ett incidentärende.
- **Följduppgift:** en kvittotyp för körningar med ja i DRIFT_JA.json, så att `zeus_ddl_vakt` kan godta en körning
  som har listan som underlag i stället för att öppna ett ärende. Den kräver en egen C-listad migration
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
     - i commiten och i båda jämförelserna har varje fil status `added` (kvittot i `docs/reviews/`) eller
       `modified` (STATUS.json, kartan och de byggda sidorna), och ingen har `previous_filename`. `renamed`,
       `removed`, `copied`, `changed` och okänd status stoppar, så att en commit inte kan döpa om en kodfil till
       en kvittosökväg eller ta bort en fil i listan;
   - att varje nummer har exakt ett kvitto, och att det nämner run-id:t, repot och migrationens fil.

   Sedan öppnar jobbet PR:en, eller återanvänder den som redan finns. Ett STOPP-kvitto blir ett utkast.

## Gränser

- Bara `workflow_dispatch` på main, högst tio nummer per körning, inga dubbletter.
- Baslinjen för advisors står i `supabase/migrations/STATUS.json` (C-listad, som `DRIFT_JA.json`), med ett
  reservvärde i koden. Ett nytt väntat värde är en ändring av STATUS.json i en PR, och regeln är en kodändring
  (C-listan: `.github/workflows/` och den här filen).
- GitHub håller en körning åt gången i gruppen `zeus-drift` och högst en väntande; startas en tredje ersätts den
  väntande. Starta därför en körning i taget.
