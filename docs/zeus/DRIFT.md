# Driftflödet zeus-drift

Fas 2, steg 6. Tobias bad om det 2026-11-05. Workflowet `.github/workflows/zeus-drift.yml` installerar
mergade migrationer i drift utan människa. Det använder samma driftflöde som Claude, men bara för migrationer
som är BK-A enligt [`AUTONOMI.md`](AUTONOMI.md). Allt annat blir en BK-C-fråga i beslutskön.

Workflowet ligger i `.github/workflows/` och hör därför till C-listan. Det mergas bara med Tobias ja.

## Vad som körs

`scripts/zeus_drift.py` tar migrationerna under `ej_i_drift` i `supabase/migrations/STATUS.json`, i listans
ordning. För varje migration:

1. **Grindar.** Nödstoppet (`zeus_installningar.nodstopp`) ska vara av. Om det inte går att läsa räknas det
   som på. Advisors ska stämma med baslinjen i `supabase/advisors_baslinje.json`. Checkouten ska vara main.
2. **Filen på main.** CI (Kontrakt) ska vara grön på den commit som senast ändrade filen. Medan CI kör väntar
   flödet. Om CI är röd blir det en BK-C-fråga.
3. **Statisk klassning** med `scripts/drift_klassa.py`, och kontroll av driftordningen. Om texten i
   `driftordning[NNN]` har ett förbehåll som maskinen inte kan pröva blir det BK-C. Förbehåll är till exempel
   "måste", "kräver", "efter att PR:en ... är mergad", "driftsättas om" och "tillsammans med". "Kör efter NNN"
   prövas mot `i_drift`. Den gamla meningen "Ej i drift; kräver eget ja." räknas inte som ett förbehåll,
   eftersom AUTONOMI har ersatt den regeln för BK-A.
4. **Torrkörning i drift.** Frågan är `begin;`, sedan körtexten och självtesterna, och sist ett DO-block som
   alltid slutar med `raise`. Därefter kommer `rollback;`. Inget blir kvar, även om API:t skulle ignorera
   `rollback`.
5. **Apply** med körtexten `select set_config('zeus.drift_ja','NNN zeus-drift BK-A <main-sha>',true);`, en
   radbrytning och filen utan sista radbrytningen. Den registreras som en migration med namnet `NNN_<namn>`.
6. **Självtesterna i drift.** Det är alla `zeus_selftest_*` som filen skapar. Varje test ska ge minst en rad,
   och alla rader ska ha `ok`.
7. **md5** av den lagrade texten i `supabase_migrations.schema_migrations` ska vara lika med md5 av
   körtexten, och texten ska vara lagrad som en sats.
8. **DDL-loggen** (`zeus_ddl_logg`, 217). Varje rad sedan installationen började ska ha markören, och ingen
   rad får ligga utanför flödet.
9. **Advisors.** Inget nytt fynd (ny `cache_key`) jämfört med läget före, och samma antal som i baslinjen.

En migration som stoppas blockerar alla senare migrationer i ordningen. Stoppar flödet före apply läggs en
fråga i beslutskön, en gång per migration. Frågan skapas med `zeus_agarbeslut_skapa_v2`, typ
`drift_migration`, `fragat_av` `zeus-drift` och rubriken "BK-C: migration NNN körs inte automatiskt".
Förklaringen innehåller filnamn och orsak. Tabellen har ingen kolumn för beslutsklass, så klassen står i
rubriken och förklaringen. Stoppar en kontroll efter apply skrivs kvittot ändå, med STOPP, och en fråga läggs.

Om Tobias svarar ja på en BK-C-fråga kör inte workflowet migrationen. Claude kör den med det vanliga
driftflödet, med hans ja som markör, och skriver kvittot.

Efter körningen skapar workflowet en kvitto-PR på grenen `zeus-drift/kvitto-...`. Den innehåller:
- `docs/reviews/MIGRATION-NNN-DRIFT-<datum>.md`;
- `STATUS.json`, där posten flyttas till `i_drift` på sin plats, efter det närmaste lägre numret, utan att
  resten sorteras om, och `driftordning[NNN]` beskriver installationen;
- en rad i README;
- `KARTA.migration` i Kommandobryggan, när numret är det högsta i drift.

Kvittot ändrar inget i C-listan och mergas som BK-A. PR:en skapas med workflowets egen token, så CI startar
först vid nästa push till grenen. Tills kvittot är mergat står migrationen i drift men under `ej_i_drift`.
Då gör flödet ingenting, så att ingenting körs två gånger.

## Starta det

- **Automatiskt:** vid varje push till main som ändrar `supabase/migrations/**`. Det gäller också när ett kvitto
  mergas, så då tar flödet nästa migration i ordningen. Workflowet körs dessutom var 30:e minut som reserv.
- **För hand:** GitHub → Actions → "Zeus drift (mergade migrationer)" → Run workflow, från main.
  - `nummer` kör bara den migrationen, och den måste stå först i ordningen.
  - `prov` gör torrkörningen mot drift utan apply, frågor eller PR, och listar klassningen för alla väntande
    migrationer.
- **Lokalt:** `python3 scripts/drift_klassa.py --alla` visar klassningen av varje fil. Det kör ingen SQL.

Bara en körning åt gången (`concurrency: zeus-drift`).

## Nyckeln: så lägger Tobias in den

Workflowet använder miljön `zeus-drift`, som bara main får använda, och dess enda hemlighet
`SUPABASE_ACCESS_TOKEN`. Inget annat workflow använder miljön.

1. **Skapa nyckeln i Supabase:** dashboard → kontot (uppe till höger) → **Access Tokens** →
   **Generate new token**. Ge den ett namn, till exempel `zeus-drift`, och en giltighetstid. Kopiera värdet en
   gång. Det visas inte igen.
2. **Lägg in den i GitHub:** repot Carneteg/Project-Zeus → **Settings** → **Environments** → **zeus-drift**.
   - Under *Deployment branches and tags* ska bara `main` vara vald.
   - Under *Environment secrets* väljer du **Add secret** (eller **Update** om den redan finns). Namnet ska
     vara `SUPABASE_ACCESS_TOKEN` och värdet är det du kopierade.
3. Klistra aldrig in värdet i en chatt, en PR, en fil eller ett ärende. Byt nyckeln i Supabase och i GitHub om
   den kan ha läckt.

Nyckeln behöver läsa och skriva databasen (`database/query`), använda migrationsendpointen
(`database/migrations`) och läsa advisors (`advisors/security`). Workflowet maskerar den med `::add-mask::`
och skriver aldrig ut den. Skalets kommandospårning används inte.

## Endpoints (Supabase Management API)

| Steg | Endpoint |
|---|---|
| Läsning, torrkörning, självtest, frågor | `POST /v1/projects/{ref}/database/query` (`{"query", "read_only"}`) |
| Apply, syns i `list_migrations` med version och namn | `POST /v1/projects/{ref}/database/migrations` (`{"query", "name"}`, huvudet `Idempotency-Key`) |
| Installerade migrationer | `GET /v1/projects/{ref}/database/migrations` |
| Advisors | `GET /v1/projects/{ref}/advisors/security` |

Projekt-ref är `zxxxmxrhvhxpvgqebqhb` och står fast i workflowet och i skriptet. Supabase märker
query- och advisor-endpointerna som beta. Om ett svar inte har den form som skriptet väntar sig stoppar
flödet.

## Prov

- `tests/test_drift_klassa.py`: positiva och negativa fall för klassaren, och klassaren mot alla befintliga
  migrationsfiler.
- `tests/test_zeus_drift.py`: hela flödet mot attrapper av Management API och GitHub. Det täcker ordningen,
  BK-C-frågan, nödstoppet, prov, kontrollerna efter apply, kvittot och att token aldrig skrivs ut. Det
  innehåller också ett kontrakt för workflowet: bara main, bara `zeus-drift`, en hemlighet och concurrency.
- `cloud/test_workflow_secret_boundary.py`: workflowet är byte-låst. Token finns bara i sista steget, och bara i
  miljön `zeus-drift`.
