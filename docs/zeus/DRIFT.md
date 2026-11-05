# Driftflödet zeus-drift

Fas 2, steg 6. Tobias bad om det 2026-11-05. Workflowet `.github/workflows/zeus-drift.yml` installerar
mergade migrationer i drift utan människa. Det använder samma driftflöde som Claude, men bara för migrationer
som är BK-A enligt [`AUTONOMI.md`](AUTONOMI.md). Allt annat blir en BK-C-fråga i beslutskön.

Workflowet, skripten, baslinjen och proven står i C-listan i AUTONOMI.md. Varje ändring av dem kräver Tobias ja.

## Klassningen (`scripts/drift_klassa.py`)

Principen kommer från granskningen av #555 (2026-11-05). En migration är BK-A bara om varje sats har en form
som klassaren känner igen som säker. Allt den inte känner igen är BK-C.

Tobias lättade samma dag på den första, för stränga spärren ("nej jag vill inte behålla den stränga spärren").
Det här är BK-A:
- `update`, `delete` och `insert` i vanliga funktionskroppar, eftersom funktionens egna spärrar styr dem;
- `update` av befintliga rader vid installationen. Den redovisas i kvittot som "Data ändrad", och torrkörningen
  räknar raderna;
- orden budget och tak;
- nya tabeller, kolumner, index, typer, vyer, triggers och funktioner som inte är security definer;
- att ersätta en befintlig funktion som inte är skyddad;
- `drop function`, `drop trigger` och `drop index` av objekt som inte är skyddade;
- `alter table … drop constraint`, `drop default` och `drop not null`;
- nya inställningsrader;
- `execute` med en enda strängliteral. Literalen klassas med samma regler.

BK-C (stopp):
1. **Destruktiv SQL vid installationen:**
   - drop av allt utom funktion, trigger och index;
   - `truncate`, `delete` och `merge`;
   - en `alter table`-åtgärd som inte finns på listan över kända åtgärder, till exempel `drop column`, `type`,
     `rename`, `owner`, `disable`;
   - `create table … as` och materialiserade vyer;
   - skrivande CTE:er.
2. **Nycklar och konton:** vault, secret, auth, `zeus_tokens`, `nyckelformat` och `zeus_save_workspace_secret`,
   var som helst i koden, även i strängar.
3. **Nödstoppet, totaltaket och Zeus egna gränser:** en skrivning av `nodstopp`, `budget.manadstak_totalt_sek`,
   `bygge.order_max_sek`, `bygge.zeus_samma_fel_max` eller `zeus.takt_larm_sek_per_timme`, eller `update` av
   alla inställningar.
4. **Skyddade objekt.** Mängden räknas fram ur alla tidigare migrationsfiler. Ett objekt är skyddat om något av
   följande gäller:
   - det är security definer;
   - det har fått grant till anon, authenticated eller public;
   - det nämns i en policy;
   - namnet eller kroppen rör auth., vault., secret, `is_admin`, `zeus_request_role`, `_guard`, `_spärr`,
     `nodstopp`, `zeus_agarbeslut` eller `zeus_installningar`.

   Utöver det finns listan `SKYDDADE`: 057, 059, 061, 217, F36, `zeus_byggorder_guard`, taket per körning,
   totaltaket, nödstoppets vakter och ägarkontrollerna.

   Det här är BK-C:
   - att ersätta eller ta bort ett skyddat objekt;
   - att ersätta en befintlig security definer-funktion;
   - att skapa en ny security definer-funktion, utom när allt detta gäller:
     - samma fil stänger den för public, anon och authenticated (`revoke all on function … from public, anon,
       authenticated`), eftersom EXECUTE annars går till PUBLIC;
     - den får grant bara till service_role, eller till ingen;
     - den har `set search_path` med public eller en fast lista, aldrig med pg_temp först;
     - kroppen klarar hela klassningen.

     Självtester räcker det att stänga för anon och authenticated. En ny security definer-funktion med grant till
     authenticated är alltid BK-C;
   - varje grant till anon, authenticated eller public, även på funktioner;
   - `alter function`;
   - `revoke … from service_role` på något som redan finns.
5. **Triggers** på `zeus_agarbeslut`, `zeus_installningar`, `board_projects`, `zeus_providers`,
   `zeus_workspaces` eller i auth och vault, och en policy som vidgar åtkomsten (`true`, anon, public eller ingen
   ägarkontroll).
6. **Farligt var som helst:** cron och pg_cron, dblink, `lo_*`, copy, `pg_read*`, `net.*`, http,
   `pg_stat_activity`, `current_query`, set role och set session authorization. `set_config` är också BK-C,
   med två undantag:
   - en funktionskropp får sätta en egen inställning som filen själv inför, alltså ett namn som ingen tidigare
     migration använder;
   - i ett självtests återrullade del tillåts `set_config(…, true)` för `request.jwt.*` och `zeus.*`.

   `zeus.byggorder_fn`, `zeus.drift_ja`, `zeus.angra` och inställningar som redan används i historiken är alltid
   BK-C. I ett självtests återrullade del får rollen också sänkas med `set local role` till anon, authenticated
   eller service_role.
7. **`execute`** med något annat än en enda strängliteral, till exempel `||`, concat, format, en variabel eller
   `using`.
8. **DDL i kod.** En sats i ett do-block eller en funktionskropp måste börja med ett känt ord, till exempel raise,
   perform, select, insert, update, delete, return, if eller loop, eller vara en tilldelning.
9. **Anrop vid installationen.** Det gäller toppnivån, do-block, defaults, index och självtester utanför den
   återrullade delen. Bara följande är tillåtet:
   - kända läsfunktioner;
   - självtester;
   - befintliga funktioner som är stable eller immutable och inte skyddade;
   - filens egna funktioner. Deras kroppar prövas då som installationskod.
10. **Allt som inte går att tolka**, och satser som inte kan köras i en transaktion.

Ett självtests återrullade del är ett block som slutar med `raise exception 'zeus_selftest_rollback'` direkt före
blockets exception-avsnitt. Delen får inte innehålla exit, continue, return, commit, rollback, etiketter eller
externa anrop. Citerade namn och scheman normaliseras före varje kontroll, så `"Auth"."Users"` räknas som
`auth.users`.

`python3 scripts/drift_klassa.py --alla` visar klassningen av varje fil. Det kör ingen SQL.

## Vad som körs

Workflowet har två jobb.

**`zeus-drift`** har miljön `zeus-drift` och `SUPABASE_ACCESS_TOKEN`. Det kör bara grindkoden
(`scripts/zeus_drift.py` med `scripts/drift_klassa.py`) och får bara läsa i GitHub. Det går igenom `ej_i_drift`
i `STATUS.json`, i listans ordning. För varje migration:

1. **Grindar.** Nödstoppet ska vara av. Om det inte går att läsa räknas det som på. Advisors ska stämma med
   baslinjen i `supabase/advisors_baslinje.json`, och checkouten ska vara main.
2. **CI.** Kontrakt ska vara grön, både på den commit som senast ändrade filen och på main-head. Skriptet läser
   alla sidor av check runs. Medan CI kör väntar flödet. Om CI är röd på filens commit blir det en BK-C-fråga.
3. **Klassning och driftordning.** "Kör efter NNN" och "Kör tillsammans med NNN" prövas mot `i_drift`. Andra
   förbehåll ger BK-C, till exempel "måste", "kräver" och "driftsättas om". Meningen "Ej i drift; kräver eget ja."
   räknas inte, eftersom AUTONOMI har ersatt den regeln.
4. **Torrkörning i drift.** Frågan är `begin;`, körtexten, en rad som räknar ändrade rader
   (`pg_stat_xact_user_tables`, före självtesterna) och självtesterna. Den avslutas med ett DO-block som alltid
   gör `raise`, och sist `rollback;`. Markören i det avslutande raise har en nonce som slumpas för varje körning.
   Bara den exakta markören räknas som godkänd, så en migration kan inte förfalska ett godkänt utfall.
5. **Apply** med körtexten `select set_config('zeus.drift_ja','NNN zeus-drift BK-A <main-sha>',true);`, en
   radbrytning och filen utan sista radbrytningen, som migrationen `NNN_<namn>`.
6. **Självtesterna i drift**, med en ny nonce.
7. **md5** av den lagrade texten ska vara lika med md5 av körtexten, lagrad som en sats.
8. **DDL-loggen** (`zeus_ddl_logg`, 217). Varje rad sedan installationen började ska ha markören.
9. **Advisors.** Inget nytt fynd jämfört med läget före, det vill säga ingen ny `cache_key` på någon nivå och
   ingen ERROR, och samma antal som i baslinjen.

   Advisors kan inte se en transaktion som inte är committad, så ett nytt fynd kan inte hittas i torrkörningen.
   Det stoppar därför först efter apply. Då skapas en BK-C-fråga innan kvittot skrivs.

Jobbet skriver kvittona som utdata och skriver en sammanfattning i körningsvyn. SQL-fel skrivs aldrig ordagrant,
varken i loggen, i sammanfattningen eller i frågan. Bara SQLSTATE och högst 80 tecken visas, med citerade delar
och långa ord maskade.

**`zeus-drift-kvitto`** har ingen miljö och ingen hemlighet. Det prövar varje fält i kvittona, skriver
`docs/reviews/MIGRATION-NNN-DRIFT-<datum>.md`, flyttar posten till `i_drift` på sin plats (efter det närmaste lägre
numret, utan att resten sorteras om), lägger en rad i README, uppdaterar `KARTA` och bygger sidan med
`sites-admin/build.mjs`. Därefter öppnar det kvitto-PR:en. Repots byggkod körs alltså aldrig där nyckeln finns.

## Stopp

- **Före apply** läggs en BK-C-fråga i beslutskön, en gång per migration. Den skapas med
  `zeus_agarbeslut_skapa_v2`, med typ `drift_migration`, `fragat_av zeus-drift` och rubriken
  "BK-C: migration NNN körs inte automatiskt", och förklaringen innehåller filnamn och orsak.
- **Efter apply** leder varje fel till en BK-C-fråga, och det gäller också API-fel i list_migrations, md5,
  DDL-loggen och advisors. Kvittot blir `MIGRATION-NNN-DRIFT-STOPP-<datum>.md` i en utkast-PR med rubriken
  "STOPP". Numret står kvar under `ej_i_drift`. Körningen blir röd.
- **En stoppad migration** blockerar alla senare i ordningen. Ordningen står still medan frågan är öppen. Den
  står också still om migrationen finns i drift men står under `ej_i_drift`, tills en människa har rättat
  STATUS.json.
- **Ett ja på en BK-C-fråga** kör inte workflowet. Claude kör migrationen med det vanliga driftflödet.

Ett lyckat kvitto ändrar bara docs, STATUS, README och kartan. Det är BK-A. PR:en skapas med workflowets
egen token, så CI startar först vid nästa push till grenen.

## Starta det

- **Automatiskt:** vid varje push till main som ändrar `supabase/migrations/**`. Det gäller också när ett kvitto
  mergas. Dessutom körs workflowet var 30:e minut.
- **För hand:** GitHub → Actions → "Zeus drift (mergade migrationer)" → Run workflow, från main.
  - `nummer` kör bara den migrationen, och den måste stå först i ordningen.
  - `prov` gör torrkörningen mot drift utan apply, frågor eller PR, och listar klassningen för alla väntande
    migrationer.

Bara en körning åt gången (`concurrency: zeus-drift`).

## Nyckeln: så lägger Tobias in den

Workflowet använder miljön `zeus-drift`, som bara main får använda, och dess enda hemlighet
`SUPABASE_ACCESS_TOKEN`. Inget annat jobb använder miljön.

1. **Skapa nyckeln i Supabase:** dashboard → kontot (uppe till höger) → **Access Tokens** →
   **Generate new token**. Ge den ett namn, till exempel `zeus-drift`, och en giltighetstid. Kopiera värdet en
   gång. Det visas inte igen.
2. **Lägg in den i GitHub:** repot Carneteg/Project-Zeus → **Settings** → **Environments** → **zeus-drift**.
   - Under *Deployment branches and tags* ska bara `main` vara vald.
   - Under *Environment secrets* väljer du **Add secret** (eller **Update** om den redan finns). Namnet ska vara
     `SUPABASE_ACCESS_TOKEN`, och värdet är det du kopierade.
3. **Klistra aldrig in värdet** i en chatt, en PR, en fil eller ett ärende. Om nyckeln kan ha läckt byter du den
   i både Supabase och GitHub.

Nyckeln behöver läsa och skriva databasen (`database/query`), använda migrationsendpointen
(`database/migrations`) och läsa advisors (`advisors/security`). Workflowet maskerar den med `::add-mask::`
och skriver aldrig ut den. Skalets kommandospårning används inte.

## Endpoints (Supabase Management API)

| Steg | Endpoint |
|---|---|
| Läsning, torrkörning, självtest och frågor | `POST /v1/projects/{ref}/database/query` (`{"query", "read_only"}`) |
| Apply, syns i `list_migrations` med version och namn | `POST /v1/projects/{ref}/database/migrations` (`{"query", "name"}`, huvudet `Idempotency-Key`) |
| Installerade migrationer | `GET /v1/projects/{ref}/database/migrations` |
| Advisors | `GET /v1/projects/{ref}/advisors/security` |

Projekt-ref är `zxxxmxrhvhxpvgqebqhb` och står fast i workflowet och i skriptet. Supabase märker query- och
advisor-endpointerna som beta. Om ett svar inte har den form som skriptet väntar sig stoppar flödet.

## Prov

- **`tests/test_drift_klassa.py`:**
  - varje regel åt båda hållen;
  - granskningens 22 kringgåenden av c4c6118 och varianter av dem;
  - alla befintliga migrationsfiler;
  - att `SKYDDADE` täcker 057, 059, 061 och 217.
- **`tests/test_zeus_drift.py`:**
  - hela flödet mot attrapper av Management API och GitHub;
  - nonce-markören och maskade fel;
  - stopp efter apply, kvittona mellan jobben och sidindelningen av CI;
  - kontraktet för workflowet: bara main, nyckeln och byggkoden i olika jobb, rättigheterna per jobb och
    concurrency.
- **`cloud/test_workflow_secret_boundary.py`:** workflowet är byte-låst. Nyckeln finns bara i sista steget av
  jobbet `zeus-drift` och bara i miljön `zeus-drift`.
