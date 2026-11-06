# Driftflödet zeus-drift

Fas 2, steg 6. Tobias bad om det 2026-11-05. Workflowet `.github/workflows/zeus-drift.yml` installerar
mergade migrationer i drift utan människa. Det använder samma driftflöde som Claude, men bara för migrationer
som är BK-A enligt [`AUTONOMI.md`](AUTONOMI.md). Allt annat blir en BK-C-fråga i beslutskön.

Workflowet, skripten, baslinjen och proven står i C-listan i AUTONOMI.md. Varje ändring av dem kräver Tobias ja.

## Klassningen (`scripts/drift_klassa.py`)

Principen kommer från granskningen av #555 (2026-11-05). En migration är BK-A bara om varje sats har en form
som klassaren känner igen som säker. Allt den inte känner igen är BK-C.

**Standardnej (koordinatorns beslut efter granskningens fjärde omgång, 7c2aecf, 2026-11-06).** Klassaren täpper inte
längre hål ett i taget. BK-A gäller bara en snäv vitlista av satsformer och mål; allt annat är BK-C. Tobias lättnad
från 2026-11-05 ("update av rader vid installationen") gäller inte tabeller och inställningar som rör tak, budget,
kostnad, nödstopp, ägarbeslut, utskick, spärrlista eller rättigheter: C-listan i AUTONOMI går före.

Vitlistan, satsform för satsform:
- **`create table`** av en ny tabell i public (ingen annan migrationsfil, inte heller en senare, skapar den), med
  `enable row level security` i samma fil (annars BK-C), index, policyer, kommentarer och `alter table` på den egna
  tabellen (de kända åtgärderna, även `drop constraint`, `drop default` och `drop not null`). En främmande nyckel mot
  en befintlig tabell godtas bara utan `on delete`/`on update` (eller med `no action`) och aldrig mot en skyddad
  tabell (till exempel `zeus_agarbeslut`);
- **`create index`** på en befintlig tabell som inte är skyddad, med uttryck och predikat av bara läsfunktioner,
  kolumner och literaler. **`create unique index`** bara på en ny tabell i filen;
- **`alter table` på en befintlig tabell** bara `add column` med en typ och eventuellt en default av läsfunktioner och
  literaler: utan check, references, generated, not null, unique, primary key eller constraint. Allt annat på en
  befintlig tabell är BK-C (`add constraint`, även `check … not valid`, `set not null`, `validate`, RLS, `drop …`,
  `set default`). På en skyddad tabell är all `alter table` BK-C;
- **`comment on`** bara på en tabell, vy eller funktion som filen skapar, och på kolumner i en ny tabell eller som
  filen lägger till;
- **vyer, typer, sekvenser och domäner** bara i public (inte `pg_temp` eller ett annat schema);
- **`insert` och `update` vid installationen** (toppnivån, do-block, egna funktioner som anropas och triggers som
  körs) bara i nya tabeller som filen skapar, och i `zeus_installningar` med två former:
  `insert … (… nyckel …) values (…'<ny nyckel>'…)` där nyckeln är en ensam strängliteral i varje rad, ingen tidigare
  migration nämner den och den inte är skyddad, eventuellt med `on conflict (nyckel) do nothing` eller
  `do update`; och `update zeus_installningar … where nyckel = '<literal>'` för en nyckel som samma fil lägger in.
  `insert … select`, en sammansatt nyckel och varje ändring av en befintlig inställning är BK-C;
- **`create trigger`** bara på en ny tabell i filen och bara med en triggerfunktion som filen skapar;
- **`create function`** enligt punkt 4 nedan. Ett namn ur listan över läsfunktioner (`LASFUNKTIONER`, till
  exempel `public.lower(text, int)`) är BK-C;
- **skrivningar i funktionskroppar** (`insert`, `update`) i tabeller som inte är skyddade. Skyddat är
  `zeus_agarbeslut` (på alla nivåer, även i ett självtests återrullade del; frågor skapas bara med
  `zeus_agarbeslut_skapa*`), de skyddade tabellerna, tabeller med tak, och namn som rör tak, budget, kostnad,
  ledger, nödstopp, ägarbeslut, utskick, kampanjer, mejl, spärrlista, rättigheter, roller, Stripe, betalning,
  publicering, deploy, inställningar, skyddsregler och larm. En `update` av en kolumn för kostnad, budget, tak, pris
  eller belopp i en befintlig tabell är BK-C. En skrivning genom en vy är BK-C. `delete` i en funktionskropp och
  `update` i en triggerfunktion är BK-C;
- **`create view`** med `security_invoker = true`. En vy som läses vid installationen prövas som
  installationskod (dess funktioner körs då); en befintlig vy som läses vid installationen är BK-C;
- **grant** enligt punkt 4; **`revoke`** från service_role, anon och public. `revoke … from authenticated` är BK-A
  bara på objekt som filen själv skapar (och självtester); på befintliga objekt tar det ägarens åtkomst och är BK-C;
- **`set_config` av en befintlig flagga** bara för flaggorna i vitlistan `TILLATNA_FLAGGOR`, i dag
  `zeus.arbetslage_fn` (tabellen `zeus_arbetslage`, 147, styr inget i Zeus), och bara i en intern funktion som
  sätter och återställer den (punkt 6). Alla andra befintliga flaggor är BK-C, till exempel `zeus.sokvagar_fn`,
  `zeus.produktkrav_fn`, `zeus.granskning_fn`, `zeus.moln_korning_fn`, `zeus.moln_bygge_fn`, `zeus.exekverare_fn`,
  `zeus.tillagg_fn`, `zeus.steg_fn`, `zeus.utfall_fn` och `zeus.projektfil_fn`. En ny egen flagga som ingen tidigare
  migration nämner får sättas;
- **anrop vid installationen** bara till kända läsfunktioner (som inte finns som egna eller tidigare skapade
  funktioner med samma namn), självtester och filens egna funktioner, som då prövas som installationskod. En
  befintlig funktion godtas inte längre bara för att den är stable eller immutable;
- `drop function` och `drop trigger` av objekt som inte finns i historiken, och att ersätta en policy (drop och
  create av samma policy i samma fil). `drop index` är BK-C;
- `execute` med en enda strängliteral. Literalen klassas med samma regler.

Allt som körs vid installationen prövas som installationskod: triggers på de tabeller filen skriver i (funktionen
och villkoret), policyer på tabeller som filen tvingar RLS på, funktioner i vyer som läses, defaults, index och
egna funktioner.

**Ny eller befintlig** (granskningen av 98e8aeb). Klassaren räknar ett objekt som befintligt om någon annan
migrationsfil har det, även en senare. Driftflödet tar klassaren och migrationshistoriken från föräldern till den
commit som förde in migrationen på main (`git log --first-parent`; `git show` för klassaren och `git archive` för
`supabase/migrations` till en tempkatalog), inte från main-HEAD. Det är BK-C om samma commit ändrar grindens filer
(`scripts/drift_klassa.py`, `scripts/zeus_drift.py`, `.github/workflows/zeus-drift.yml`, `.github/CODEOWNERS`),
ändrar eller tar bort en annan migrationsfil (utom `STATUS.json` och `CHECKSUMS*`), om migrationen redan fanns i
föräldern, eller om numret inte är högre än alla migrationsfiler i föräldern. Till sist prövar torrkörningen det
levande katalogläget: först i transaktionen står ett block som gör `raise` om en relation (`to_regclass`) eller
funktion (`pg_proc` i public) som klassaren kallar ny redan finns i drift. Då misslyckas torrkörningen och flödet
stannar med en BK-C-fråga. Det täcker också objekt som skapats utanför migrationerna.

En separat migration (BK-C, inte skriven än) kan lägga en vakt i databasen som tvingar `status = 'vantar'` vid
insert i `zeus_agarbeslut`. Den skulle stänga förfalskade ägar-ja oberoende av klassaren.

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
   `bygge.order_max_sek`, `bygge.zeus_samma_fel_max` eller `zeus.takt_larm_sek_per_timme`, och varje ändring av en
   befintlig inställning (standardnej).
4. **Skyddade objekt (Tobias 2026-11-05, andra lättnaden).** Hård C är:
   - listan `SKYDDADE`: 057, 059, 061, 217, F36, `zeus_byggorder_guard`, taket per körning, totaltaket,
     nödstoppets vakter, `is_admin`, `zeus_request_role`, `zeus_require_owner` och `zeus_save_workspace_secret`;
   - namn med `_guard`, `_vakt`, `_spärr`, `nodstopp`, `secret` eller `vault`;
   - funktioner vars tidigare kropp rör vault, secret, `zeus_tokens` eller `nyckelformat`;
   - taken och triggerfunktionerna (granskningen av d847635). Listan räknas fram ur migrationerna: varje befintlig
     triggerfunktion (`returns trigger`, eller körd av en `create trigger`) och varje funktion som 025, 028, 044 och
     146 skapar (taken och budgetspärrarna). Namnformerna `enforce_*`, `zeus_budget_*`, `board_*cap*`, `*_cap`,
     `*_caps` och `tak` som eget ord räknas också. Uttryckligen i `SKYDDADE`: `enforce_budget_caps`,
     `enforce_active_project_cap`, `enforce_board_dispatch_cap` och `zeus_budget_globalt_prova`.

   Att ersätta eller ta bort ett sådant objekt är BK-C. `drop function` och `drop trigger` av ett objekt som finns
   i historiken är alltid BK-C, och en ny trigger på en tabell där en befintlig trigger kör ett tak (till exempel
   `board_ledger`, `board_projects` och `agent_tasks`) är BK-C. Andra befintliga funktioner, även security definer,
   får ersättas när allt detta gäller:
   - samma fil stänger dem för public och anon;
   - de har en fast `set search_path`. En ersatt funktion får behålla samma `public`, `public, pg_temp` eller tomma
     search_path som den senaste definitionen med samma signatur har i historiken. En ny funktion, eller en som
     byter search_path, ska ha en tom search_path eller `pg_temp` sist. `from current` är alltid BK-C;
   - kroppen klarar hela klassningen;
   - rättigheterna behålls eller minskar. En ny grant till authenticated på en funktion som inte hade det är
     BK-C;
   - en funktion som är anropbar för authenticated enligt historiken (create or replace behåller
     rättigheterna) börjar med en ägarkontroll.

   En funktion som tidigare kontrollerade nödstoppet ska fortfarande göra det.

   En ny security definer-funktion stängs för public och anon, och för authenticated om den inte börjar med en
   ägarkontroll. Den ska ha en search_path som är tom eller slutar med `pg_temp` och en kropp som klarar
   klassningen. En revoke räknas bara för samma signatur och bara när den står efter `create function`. Att
   överlagra en funktion, i filen eller mot historiken, är BK-C. En revoke i historiken gör ett objekt skyddat.

   **Grant execute till authenticated** är BK-A bara när funktionens första körbara sats är en ägarkontroll.
   Formerna kommer ur historiken, där de 93 vanligaste är `if not public.is_admin() then raise …; end if;`.
   Godtagna former är:
   - `perform zeus_require_owner();`;
   - `if not is_admin() then raise …; end if;` och `if not zeus_is_owner_or_sql() then raise …; end if;`;
   - `if not is_admin() and zeus_request_role() <> 'service_role' then raise …`;
   - `if not (is_admin() or zeus_request_role() = 'service_role') then raise …`;
   - `if zeus_request_role() not in ('service_role', …) then raise …` utan anon eller authenticated i listan.

   Inget annat or godtas.

   Grant på tabeller och vyer till authenticated är BK-C, utom på en vy med `security_invoker = true` som
   skapas i samma fil. En ny eller ersatt vy utan `security_invoker = true` är alltid BK-C, eftersom den går förbi
   RLS. Grant till anon eller public, och `alter function`, är alltid BK-C. **`revoke … from
   service_role`** är BK-A, eftersom det minskar rättigheter.
5. **Triggers** på en befintlig tabell är BK-C (standardnej), och likaså `update` i en triggerfunktion. Policyer är BK-C
   när de vidgar åtkomsten: `using (true)` eller `with check (true)`, anon eller public, ett or någonstans i
   uttrycket, eller ingen ägarkontroll (`is_admin()` eller `zeus_is_owner_or_sql()`) som eget konjunkt. Policyer
   på skyddade tabeller, även `zeus_agarbeslut`, är alltid BK-C.

   **Att ersätta en policy** är BK-A: `drop policy X on T` följt senare i samma fil av `create policy X on T`
   som klarar reglerna ovan. Det är alltså samma namn på samma tabell, och den nya policyn har alltid en
   ägarkontroll. En ensam `drop policy` är BK-C.
6. **Farligt var som helst:** cron och pg_cron, dblink, `lo_*`, copy, `pg_read*`, `net.*`, http,
   `pg_stat_activity`, `current_query`, set role och set session authorization. `set_config` är också BK-C,
   med tre undantag:
   - en funktionskropp får sätta en egen inställning som ingen tidigare migration använder, med
     `set_config(…, true)`;
   - en befintlig flagga i vitlistan `TILLATNA_FLAGGOR` (i dag bara `zeus.arbetslage_fn`) får sättas i en intern
     funktion när allt detta gäller (granskningen av d847635 och 7c2aecf):
     - samma fil stänger funktionen uttryckligen med `revoke all … from public, anon, authenticated` (samma
       signatur, efter create). EXECUTE ges annars till PUBLIC som standard, och till anon och authenticated i
       Supabase. Ingen grant till anon, authenticated eller public, i historiken eller i filen;
     - flaggan läses inte av en vakt som skyddar något i C-listan eller B (koordinatorn 2026-11-05). Listan
       räknas fram ur migrationerna: flaggor som läses av en funktion i `SKYDDADE` (057, 059, 061 …), av en
       funktion vars namn rör budget, tak, nödstopp, nycklar, utskick, publicering, deploy, Stripe, ägarbeslut,
       mandat eller drift, eller av en triggerfunktion på en tabell med tak, `zeus_agarbeslut`, `board_projects`,
       `zeus_installningar` eller en tabell för sådant. Den här kontrollen gäller fortfarande som extra spärr, men
       vitlistan avgör: en flagga utanför `TILLATNA_FLAGGOR` är BK-C även om ingen skyddande vakt läser den;
     - funktionen är inte en triggerfunktion, och ingen trigger i filen kör den;
     - kroppen sätter inställningen exakt två gånger: först till en literal som inte är tom och sist till `''`,
       båda som egna `perform`-satser i kroppens yttersta block (inte i if, loop, case eller ett inre block);
     - det finns ingen `return`, `exit`, `continue` eller `goto` mellan dem. Ett fel mellan dem rullar tillbaka
       `set_config` tillsammans med transaktionen;
   - i ett självtests återrullade del tillåts `set_config(…, true)` för `zeus.*`.

   `zeus.drift_ja` och `zeus.angra` är BK-C överallt. `request.jwt.claims` är BK-C utom när alla dessa villkor
   gäller:
   - funktionen heter `zeus_selftest_*`;
   - sättningen är `set_config(…, true)` och står i den återrullade delen, tillsammans med skrivningarna;
   - funktionen stängs med `revoke all … from public, anon, authenticated, service_role` och har ingen grant;
   - migrationen anropar den inte själv, och ingen annan sats i filen nämner den. Självtestet körs av driftflödet.

   Självtester anropas bara av driftflödet och av andra självtester. Ett anrop från en trigger, en annan funktion
   eller en execute-literal är BK-C. Ett självtest får inte läsa data ur en tabell som filen inte själv skapar in i
   en variabel eller i sin utdata (`select … into`, `:=`, `return query`, `for … in select`). Villkor som
   `if exists (…)` och `if (select …) then` är tillåtna. `set <inställning>`
   i ett funktionshuvud är BK-C för varje inställning som redan finns i historiken. En `update` av
   `zeus_installningar` måste ha exakt `where nyckel = '<literal>'`, utan `like`, `||` eller `in`, och gälla en
   nyckel som samma fil lägger in. I en funktionskropp är varje skrivning i `zeus_installningar` BK-C. I ett självtests
   återrullade del får rollen sänkas med `set local role` till anon, authenticated eller service_role.
7. **`execute`** med något annat än en enda strängliteral, till exempel `||`, concat, format, en variabel eller
   `using`.
8. **DDL i kod.** En sats i ett do-block eller en funktionskropp måste börja med ett känt ord, till exempel raise,
   perform, select, insert, update, delete, return, if eller loop, eller vara en tilldelning.
9. **Anrop vid installationen.** Det gäller toppnivån, do-block, defaults, index och självtester utanför den
   återrullade delen. Bara följande är tillåtet:
   - kända läsfunktioner, när ingen egen eller tidigare skapad funktion har samma namn;
   - självtester;
   - filens egna funktioner. Deras kroppar prövas då som installationskod, även när namnet finns bland
     läsfunktionerna (och en egen funktion med ett sådant namn är BK-C redan när den skapas).

   Vyer som läses vid installationen prövas på samma sätt: en egen vy som installationskod, en befintlig vy är
   BK-C.
10. **Allt som inte går att tolka**, och satser som inte kan köras i en transaktion.

Ett självtests återrullade del är ett block som slutar med `raise exception 'zeus_selftest_rollback'` direkt före
blockets exception-avsnitt. Delen får inte innehålla exit, continue, return, commit, rollback, etiketter eller
externa anrop. Citerade namn och scheman normaliseras före varje kontroll, så `"Auth"."Users"` räknas som
`auth.users`.

`python3 scripts/drift_klassa.py --alla` visar klassningen av varje fil. Det kör ingen SQL.

## Mall för nya migrationer

`--alla` mäter gamla filer som skrevs innan reglerna fanns, och de är redan i drift. Det som räknas är att nya
migrationer klarar grinden. En ny migration blir BK-A när den följer de här reglerna:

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
   - migrationen anropar den aldrig själv.
   - testet läser inte tabelldata in i variabler eller utdata, utom ur tabeller som filen själv skapar;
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

Exemplet `MALL_900` i `tests/test_drift_klassa.py` följer mallen och ger BK-A. Det har en ny intern security
definer-funktion, ett självtest, en funktion för ägaren med grant till authenticated och ägarkontroll, och en
ny inställning som uppdateras. Det är provat mot en lokal Postgres 16, där självtestet ger 2/2.

I en PR som ändrar `supabase/migrations/**` kör `.github/workflows/zeus-drift-lint.yml` klassaren på de nya och
ändrade filerna (`scripts/drift_lint.py`). Klassaren och lint-skriptet tas från PR:ens bas-sha med
`git show $BAS:scripts/…` till en tempkatalog och körs med `python3 -I`; PR:ens utcheckning läses bara som data
(`--rot`). PR:ens egen klassare körs aldrig. Den skriver orsaken och hur filen kan skrivas för att bli BK-A. Det är
bara information: steget stoppar aldrig en merge och är inte en obligatorisk kontroll. Alla migrationer är ändå
BK-C i merge-steget.

## Vad som körs

Workflowet har tre jobb.

**`zeus-drift`** har miljön `zeus-drift` och `SUPABASE_ACCESS_TOKEN`. Det kör bara grindkoden
(`scripts/zeus_drift.py` med `scripts/drift_klassa.py`) och får bara läsa i GitHub. Det går igenom `ej_i_drift`
i `STATUS.json`, i listans ordning. För varje migration:

1. **Grindar.** Nödstoppet ska vara av. Om det inte går att läsa räknas det som på. Advisors ska stämma med
   baslinjen i `supabase/advisors_baslinje.json`, och checkouten ska vara main.
2. **CI.** Kontrakt ska vara grön, både på den commit som senast ändrade filen och på main-head. Skriptet läser
   alla sidor av check runs. Medan CI kör väntar flödet. Om CI är röd på filens commit blir det en BK-C-fråga.
3. **Klassning och driftordning.** Klassaren och migrationshistoriken tas från föräldern till den commit som förde
   in migrationen på main (`git log --first-parent`, samma commit som CI prövas på), med `git show` och
   `git archive` till en tempkatalog, på samma sätt som drift-lint tar klassaren från bas. BK-C om samma commit
   ändrar grindens filer eller en annan migrationsfil, om filen redan fanns i föräldern eller om numret inte är
   högre än alla där (se "Ny eller befintlig" ovan). "Kör efter NNN" och "Kör tillsammans med NNN" prövas mot `i_drift`. Andra
   förbehåll ger BK-C, till exempel "måste", "kräver" och "driftsättas om". Meningen "Ej i drift; kräver eget ja."
   räknas inte, eftersom AUTONOMI har ersatt den regeln.
4. **Torrkörning i drift.** Frågan är `begin;`, ett block som gör `raise` om något som klassaren kallar nytt redan
   finns i katalogen (`to_regclass`, `pg_proc`), körtexten, en rad som räknar ändrade rader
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
och långa ord maskade. Självtesternas resultat bär bara räkneverk: antal rader och antal som inte är ok per
självtest. Kolumnen `test` lämnar aldrig databasen, och allt i svaret som inte är självtestnamn, tal eller
flödets egna ord maskas.

**`zeus-drift-bygg`** har ingen miljö, ingen hemlighet och bara läsrätt (granskningen av d847635). Det prövar
varje fält i kvittona, skriver `docs/reviews/MIGRATION-NNN-DRIFT-<datum>.md`, flyttar posten till `i_drift` på sin
plats (efter det närmaste lägre numret, utan att resten sorteras om), lägger en rad i README, uppdaterar `KARTA`
och bygger sidan med `sites-admin/build.mjs`. Sedan laddar det upp bara de två byggda filerna
(`sites-admin/v3/index.html` och `sites-admin/index.html`) som artefakten `zeus-drift-bygg`.

**`zeus-drift-kvitto`** har ingen miljö och ingen hemlighet, bara `GITHUB_TOKEN` med skrivrätt. Det checkar ut
grindkoden på nytt från samma main-sha (`persist-credentials: false`) och laddar ner artefakten utanför
arbetsytan. Med `python3 -I scripts/zeus_drift.py --kvitto-pr` skriver det kvittot, STATUS, README och `KARTA` på
nytt utan byggkod, och läser de byggda filerna ur artefakten som data: bara de två kända namnen, vanliga filer,
högst 8 MB, UTF-8 utan NUL. Sedan prövar det att bara tillåtna filer ändrades, committar och öppnar kvitto-PR:en.

Repots byggkod körs alltså aldrig där Supabase-nyckeln eller en GitHub-token med skrivrätt finns.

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
  - granskningens 22 kringgåenden av c4c6118, de 35 snuttarna från granskningen av 7c2aecf,
    de 11 från 98e8aeb (med nummer 131 och 999) och mutationer av dem;
  - alla befintliga migrationsfiler;
  - att `SKYDDADE` täcker 057, 059, 061 och 217.
- **`tests/test_zeus_drift.py`:**
  - hela flödet mot attrapper av Management API och GitHub;
  - att klassaren och historiken laddas från föräldern till migrationens commit, och att en ändrad grindfil, en
    ändrad annan migration eller ett för lågt nummer i samma commit stoppar (ett eget git-repo i en tempkatalog);
  - ett helt flöde med en riktig BK-A-migration och ett självtest, klassad av klassaren från föräldern, utan
    attrapp för klassaren;
  - nonce-markören och maskade fel;
  - stopp efter apply, kvittona mellan jobben och sidindelningen av CI;
  - kontraktet för workflowet: bara main, nyckeln och byggkoden i olika jobb, rättigheterna per jobb och
    concurrency.
- **`cloud/test_workflow_secret_boundary.py`:** workflowet är byte-låst. Nyckeln finns bara i sista steget av
  jobbet `zeus-drift` och bara i miljön `zeus-drift`.
