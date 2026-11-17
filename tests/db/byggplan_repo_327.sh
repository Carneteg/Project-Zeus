#!/bin/sh
# 327: planeringsmålet (BYGGPLAN) med repovillkoret från 250, och markeringen när repot inte lästes. Bara kastbara lokala
# databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas (mall, med 327 installerad i nummerordning).
# 1. 327 i kedjan: 327:s två källor, objekten och självtestet 4/4.
# 2. Återställningen ger driftens två definitioner (1b3666d8, 349be111) och tar bort 327:s objekt (kolumnen står kvar);
#    före 327 ber Zeus mål om Carneteg/Project-Zeus och ägarfrågan är som i drift; en andra gång ändrar ingenting.
# 3. Stopp innan något ändras (i en transaktion, som i drift): okänd källa och ändrad ACL för planeringsmålet och
#    ägarfrågan, och en annan zeus_projekt_kallrepo.
# 4. Ominstallation (två gånger): ett projekt med ett giltigt repo får exakt samma mål som före 327; Zeus egen cell, ett
#    projekt i Carneteg och ett utan repo får ingen begäran om repoläsning men orsaken, "repo_last": false och
#    "kraver_kod": true, och ett nytt planeringsuppdrag får händelsen byggplan_utan_repo; självtestet 4/4.
# 5. Ägarfrågan (Tobias tillägg, granskningen M1): en plan för Zeus egen cell får repo_orsak zeus_egen_cell, och ägarfrågan
#    säger "– repot lästes inte" och "OBS: repot lästes inte (orsak: …)" med antalet delar med kraver_kod.
# 6. Mutationer: utan någon av triggrarna, med 230:s repokälla och utan OBS-raden blir självtestet rött.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '327 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_repo327_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M327="$REPO/supabase/migrations/327_byggplan_repovillkor.sql"
A327="$REPO/supabase/rollback/327_byggplan_repovillkor.sql"
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$DB" || true; dropdb --if-exists -- "${DB}_x" || true; rm -rf "$TMP"; }
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "327 FEL: $1" >&2; exit 1; }
MD5_230=1b3666d86815e6f31a63d78d4e16c9a4
MD5_327=7d58d41e5f233302ccb7b3a6e96cdef2
MDU_230=349be111eb156a98d5e7b5efaffe808a
MDU_327=ac7c51febdbd5e3c1392e09658250047
createdb --template="$BASE" -- "$DB"

kalla() { $Q -At -d "$1" -c "select md5(pg_get_functiondef(p.oid)) || ' ' || pg_get_userbyid(p.proowner) || ' ' || p.proacl::text
  || ' ' || p.prosecdef || ' ' || array_to_string(p.proconfig, ',') from pg_proc p where p.oid = 'zeus_byggplan_planeringsmal(uuid)'::regprocedure"; }
fraga() { $Q -At -d "$1" -c "select md5(pg_get_functiondef(p.oid)) || ' ' || p.proacl::text from pg_proc p where p.oid = 'zeus_byggplan_ur_uppdrag()'::regprocedure"; }
objekt() { $Q -At -d "$1" -c "select (to_regprocedure('zeus_byggplan_kalla_327(jsonb)') is not null)::int::text
  || (to_regprocedure('zeus_byggplan_repo_orsak(uuid)') is not null)::int::text
  || (to_regprocedure('zeus_byggplan_utan_repo_327()') is not null)::int::text
  || (to_regprocedure('zeus_selftest_byggplan_repo_327()') is not null)::int::text
  || (to_regprocedure('zeus_byggplan_plan_repo_orsak(uuid,uuid)') is not null)::int::text
  || (to_regprocedure('zeus_byggplan_repo_orsak_satt_327()') is not null)::int::text
  || (to_regprocedure('zeus_byggplan_repo_obs(text,jsonb)') is not null)::int::text
  || (select count(*) from pg_trigger where tgrelid = 'agent_tasks'::regclass and tgname = 'zeus_byggplan_utan_repo')
  || (select count(*) from pg_trigger where tgrelid = 'zeus_byggplaner'::regclass and tgname = 'zeus_byggplaner_repo_orsak')"; }
sjalvtest() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_byggplan_repo_327()) x"; }
mal() { $Q -At -d "$1" -c "select zeus_byggplan_planeringsmal(id) from board_projects where slug = '$2'"; }
# En BYGGPLAN för Zeus egen cell som avslutas med en giltig plan i två små delar (som 211:s självtest); ger planens
# repo_orsak|rubrik|förklaring (början).
cat > "$TMP/zeusplan.sql" <<'SQL'
update board_projects set status = 'aktiv'
 where id = (select project_id from zeus_projekt_infra where sjalv);
select set_config('zeus.moln_dispatch_av', '1', false) is null;
insert into agent_tasks (goal, workspace_id)
select zeus_byggplan_planeringsmal(i.project_id), (select id from zeus_workspaces where slug = 'zeus')
  from zeus_projekt_infra i where i.sjalv;
update agent_tasks set status = 'completed', result = 'Planen. ```json ' || jsonb_build_object(
    'motivering', 'Prov 327: två små delar i Zeus egen kod.', 'repo_last', false,
    'delar', jsonb_build_array(
      jsonb_build_object('nr', 1, 'titel', 'Prov ett', 'mal', 'En rad i en dokumentfil.', 'klart_nar', jsonb_build_array('CI grön'),
                         'sokvagar', jsonb_build_array('docs/plan/prov-327.md'), 'uppskattad_sek', 5, 'kraver_kod', false),
      jsonb_build_object('nr', 2, 'titel', 'Prov två', 'mal', 'En rad till.', 'klart_nar', jsonb_build_array('CI grön'),
                         'sokvagar', jsonb_build_array('docs/plan/prov-327.md'), 'uppskattad_sek', 5, 'kraver_kod', true)))::text || ' ```'
 where status = 'pending'
   and goal like '[TEXTLÄGE] [BYGGPLAN ' || (select project_id from zeus_projekt_infra where sjalv) || ']%';
select 'plan:' || coalesce(pl.repo_orsak, '-') || '|' || a.rubrik || '|' || replace(left(a.forklaring, 220), E'\n', ' ')
  from zeus_byggplaner pl join zeus_agarbeslut a on a.byggplan_id = pl.id
 where pl.project_id = (select project_id from zeus_projekt_infra where sjalv)
 order by pl.version desc limit 1;
SQL
zeusplan() {
  createdb --template="$1" -- "${DB}_x"
  u=$($Q -At -d "${DB}_x" -f "$TMP/zeusplan.sql" | sed -n 's/^plan://p')
  if [ -z "$u" ]; then u="ingen plan: $($Q -At -d "${DB}_x" -c "select string_agg(e.event_type || ' ' || e.data::text, '; ') from agent_events e
        join agent_tasks t on t.id = e.task_id where t.goal like '[TEXTLÄGE] [BYGGPLAN %' and e.event_type like 'byggplan_%'")"; fi
  dropdb -- "${DB}_x"
  printf '%s' "$u"
}

# 1. 327 i kedjan.
case "$(kalla "$DB")" in "$MD5_327 postgres {postgres=X/postgres,service_role=X/postgres} true search_path=public") ;; *) fel "327:s källa saknas: $(kalla "$DB")" ;; esac
test "$(fraga "$DB")" = "$MDU_327 {postgres=X/postgres}" || fel "ägarfrågans funktion: $(fraga "$DB")"
test "$(objekt "$DB")" = 111111111 || fel "327:s objekt saknas: $(objekt "$DB")"
test "$(sjalvtest "$DB")" = 1111 || fel "självtestet i kedjan: $(sjalvtest "$DB")"
echo '327 OK: i kedjan: 327:s två källor, objekten och självtestet 4/4'

# Fixturer som står kvar i kopian: ett projekt med ett giltigt repo, ett i Carneteg och ett utan repo; Zeus egen cell finns (211).
$Q -d "$DB" -c "update zeus_installningar set varde = '\"zeus-projekt-prov\"' where nyckel = 'projekt.github_org'" \
  -c "insert into board_projects (name, thesis, status, slug) values
        ('Prov 327 repo', 'Ett läsbart repo.', 'aktiv', 'prov-repo-327'),
        ('Prov 327 carneteg', 'Ett importerat Carneteg-repo.', 'aktiv', 'prov-carneteg-327'),
        ('Prov 327 utan', 'Inget repo.', 'aktiv', 'prov-utan-327')" \
  -c "insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
      select id, slug, case slug when 'prov-repo-327' then 'zeus-projekt-prov/prov-repo-327' else 'Carneteg/Mingle' end, '', 'klar', false
        from board_projects where slug in ('prov-repo-327', 'prov-carneteg-327')" >/dev/null
test "$($Q -At -d "$DB" -c "select count(*) from zeus_projekt_infra where sjalv")" = 1 || fel 'Zeus egen cell saknas i kedjan'
ZEUS=$($Q -At -d "$DB" -c "select p.slug from board_projects p join zeus_projekt_infra i on i.project_id = p.id where i.sjalv")

# 2. Återställningen och återställningen igen.
$Q -d "$DB" -f "$A327" >/dev/null || fel 'återställningen föll'
case "$(kalla "$DB")" in "$MD5_230 postgres {postgres=X/postgres,service_role=X/postgres} true search_path=public") ;; *) fel "återställningen gav inte driftens källa: $(kalla "$DB")" ;; esac
test "$(fraga "$DB")" = "$MDU_230 {postgres=X/postgres}" || fel "återställningen gav inte driftens ägarfråga: $(fraga "$DB")"
test "$(objekt "$DB")" = 000000000 || fel "327:s objekt står kvar: $(objekt "$DB")"
test "$($Q -At -d "$DB" -c "select count(*) from information_schema.columns where table_name = 'zeus_byggplaner' and column_name = 'repo_orsak'")" = 1 \
  || fel 'kolumnen repo_orsak ska stå kvar efter återställningen'
for s in prov-repo-327 prov-carneteg-327 prov-utan-327 "$ZEUS"; do mal "$DB" "$s" > "$TMP/fore_$s"; done
grep -q 'Underlag: läs projektets underlag i repot Carneteg/Project-Zeus' "$TMP/fore_$ZEUS" || fel 'före 327 bad Zeus mål inte om repoläsning (felet som 327 rättar)'
u=$(zeusplan "$DB")
case "$u" in "-|Godkänn byggplanen för "*"(version "*")|Zeus föreslår 2 delar"*) ;; *) fel "före 327 är ägarfrågan inte som i drift: $u" ;; esac
$Q -d "$DB" -f "$A327" >/dev/null || fel 'återställningen igen föll'
case "$(kalla "$DB") $(fraga "$DB")" in "$MD5_230 "*" $MDU_230 "*) ;; *) fel 'återställningen igen ändrade en källa' ;; esac
echo '327 OK: återställningen ger driftens två definitioner (1b3666d8, 349be111) utan 327:s objekt, ägarfrågan som i drift; en andra gång ändrar ingenting'

# 3. Stopp innan något ändras, i en transaktion som i drift.
stopp() {  # $1 förberedande SQL, $2 väntad text
  createdb --template="$DB" -- "${DB}_x"
  $Q -d "${DB}_x" -c "$1" >/dev/null
  k=$(kalla "${DB}_x"); f=$(fraga "${DB}_x")
  if $Q -1 -d "${DB}_x" -f "$M327" >"$TMP/stopp" 2>&1; then fel "327 stoppade inte ($2)"; fi
  grep -q "$2" "$TMP/stopp" || fel "fel stopp: $(grep ERROR "$TMP/stopp" | head -1)"
  test "$(kalla "${DB}_x")" = "$k" || fel 'planeringsmålet ändrades före stoppet'
  test "$(fraga "${DB}_x")" = "$f" || fel 'ägarfrågan ändrades före stoppet'
  test "$(objekt "${DB}_x")" = 000000000 || fel "327:s objekt skapades före stoppet: $(objekt "${DB}_x")"
  dropdb -- "${DB}_x"
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_byggplan_planeringsmal(uuid)'::regprocedure), 'v_foregaende text;', 'v_foregaende text; '); end \$m\$" \
  'okänd källa för zeus_byggplan_planeringsmal'
stopp "grant execute on function zeus_byggplan_planeringsmal(uuid) to anon" 'oväntad ägare eller ACL för zeus_byggplan_planeringsmal'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_byggplan_ur_uppdrag()'::regprocedure), 'v_namn text;', 'v_namn text; '); end \$m\$" \
  'okänd källa för zeus_byggplan_ur_uppdrag'
stopp "grant execute on function zeus_byggplan_ur_uppdrag() to service_role" 'oväntad ägare, ACL, security eller search_path för zeus_byggplan_ur_uppdrag'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_projekt_kallrepo(uuid)'::regprocedure), 'i.status = ''klar''', 'i.status in (''klar'')'); end \$m\$" \
  'okänd källa för zeus_projekt_kallrepo'
echo '327 OK: okänd källa och ändrad ACL för planeringsmålet och ägarfrågan, och en annan zeus_projekt_kallrepo, stoppar 327 innan något ändras (5/5)'

# 4. Ominstallation, två gånger.
$Q -d "$DB" -f "$M327" >/dev/null || fel 'ominstallationen föll'
$Q -d "$DB" -f "$M327" >/dev/null || fel '327 en andra gång föll'
case "$(kalla "$DB")" in "$MD5_327 postgres {postgres=X/postgres,service_role=X/postgres} true search_path=public") ;; *) fel "ominstallationen: $(kalla "$DB")" ;; esac
test "$(fraga "$DB")" = "$MDU_327 {postgres=X/postgres}" || fel "ominstallationen: ägarfrågan $(fraga "$DB")"
test "$(objekt "$DB")" = 111111111 || fel "ominstallationen: objekten $(objekt "$DB")"
mal "$DB" prov-repo-327 > "$TMP/efter_repo"
cmp -s "$TMP/fore_prov-repo-327" "$TMP/efter_repo" || fel 'ett projekt med ett giltigt repo fick ett annat mål än före 327'
grep -q 'Underlag: läs projektets underlag i repot zeus-projekt-prov/prov-repo-327' "$TMP/efter_repo" || fel 'Underlag-raden saknas för det giltiga repot'
for s in "$ZEUS:zeus_egen_cell" prov-carneteg-327:organisation_utesluten prov-utan-327:repo_saknas; do
  slug=${s%%:*}; orsak=${s#*:}
  mal "$DB" "$slug" > "$TMP/efter_$slug"
  if grep -q 'Underlag: läs projektets underlag' "$TMP/efter_$slug"; then fel "$slug: målet ber fortfarande om repoläsning"; fi
  grep -q "Repot kan inte läsas i det här uppdraget (repo_orsak $orsak:" "$TMP/efter_$slug" || fel "$slug: orsaken $orsak saknas i målet"
  grep -q "\"repo_last\": false, \"repo_orsak\": \"$orsak\"" "$TMP/efter_$slug" || fel "$slug: markeringen saknas i målet"
  grep -q 'Ge varje del som bygger på befintlig kod "kraver_kod": true' "$TMP/efter_$slug" || fel "$slug: kraver_kod saknas"
  # Utöver repoblocket är målet detsamma som före 327.
  a=$(grep -v -e '^$' -e '^Underlag: läs projektets underlag' -e '^Repot kan inte läsas' "$TMP/fore_$slug" | md5sum)
  b=$(grep -v -e '^$' -e '^Underlag: läs projektets underlag' -e '^Repot kan inte läsas' "$TMP/efter_$slug" | md5sum)
  test "$a" = "$b" || fel "$slug: målet ändrades utanför repoblocket"
done
h=$($Q -At -d "$DB" -c "with t as (insert into agent_tasks (goal, workspace_id)
      select zeus_byggplan_planeringsmal(p.id), (select id from zeus_workspaces where slug = 'zeus') from board_projects p
       where p.slug in ('$ZEUS', 'prov-repo-327', 'prov-carneteg-327') returning id, goal)
    select 'ok'")
test "$h" = ok || fel 'planeringsuppdragen kunde inte läggas'
h=$($Q -At -d "$DB" -c "select string_agg(p.slug || '=' || coalesce(e.data ->> 'orsak', '-'), ' ' order by p.slug)
      from board_projects p join agent_tasks t on t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
      left join agent_events e on e.task_id = t.id and e.event_type = 'byggplan_utan_repo'
     where p.slug in ('$ZEUS', 'prov-repo-327', 'prov-carneteg-327')")
v=$(printf '%s\n' "prov-carneteg-327=organisation_utesluten" "prov-repo-327=-" "$ZEUS=zeus_egen_cell" | sort | tr '\n' ' ')
test "$(printf '%s\n' $h | sort | tr '\n' ' ')" = "$v" || fel "händelserna: $h"
test "$(sjalvtest "$DB")" = 1111 || fel "självtestet efter ominstallationen: $(sjalvtest "$DB")"
echo "327 OK: ominstallationen två gånger: samma mål för det giltiga repot, markering och händelse för Zeus, Carneteg och utan repo, självtestet 4/4"

# 5. Ägarfrågan med 327.
u=$(zeusplan "$DB")
case "$u" in "zeus_egen_cell|Godkänn byggplanen för "*"(version "*") – repot lästes inte|OBS: repot lästes inte (orsak: zeus_egen_cell) – delar som kräver befintlig kod ska vara markerade \"kraver_kod\": true; 1 av 2 delar är det."*) ;;
  *) fel "ägarfrågan med 327: $u" ;; esac
echo '327 OK: en plan för Zeus egen cell får repo_orsak zeus_egen_cell; ägarfrågan säger "repot lästes inte" med orsaken och 1 av 2 delar med kraver_kod'

# 6. Mutationer (i kopior).
mut() {  # $1 SQL, $2 väntat mönster
  createdb --template="$DB" -- "${DB}_x"
  $Q -d "${DB}_x" -c "$1" >/dev/null
  r=$(sjalvtest "${DB}_x")
  dropdb -- "${DB}_x"
  test "$r" = "$2" || fel "mutationen gav $r, väntat $2: $1"
}
mut "alter table agent_tasks disable trigger zeus_byggplan_utan_repo" 0110
mut "alter table zeus_byggplaner disable trigger zeus_byggplaner_repo_orsak" 1101
mut "do \$m\$ begin execute replace(pg_get_functiondef('zeus_byggplan_planeringsmal(uuid)'::regprocedure), 'v_repo := zeus_projekt_kallrepo(p_projekt);', 'select nullif(i.repo, '''') into v_repo from zeus_projekt_infra i where i.project_id = p_projekt;'); end \$m\$" 0110
mut "do \$m\$ begin execute replace(pg_get_functiondef('zeus_byggplan_ur_uppdrag()'::regprocedure), 'left(coalesce(zeus_byggplan_repo_obs(v_repo_orsak, v_json -> ''delar''), '''')', 'left('''''); end \$m\$" 1100
echo '327 OK: mutationer: utan någon av triggrarna, med 230:s repokälla och utan OBS-raden blir självtestet rött (4/4)'
