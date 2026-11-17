#!/bin/sh
# 327: planeringsmålet (BYGGPLAN) med repovillkoret från 250. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar,
# inga anrop utåt. $1 kedjans databas (mall, med 327 installerad i nummerordning).
# 1. 327 i kedjan: 327:s källa och självtestet 3/3.
# 2. Återställningen ger driftens definition (md5 1b3666d8…) och tar bort 327:s objekt; en andra gång ändrar ingenting.
# 3. Stopp innan något ändras (i en transaktion, som i drift): okänd källa och ändrad ACL.
# 4. Ominstallation (två gånger): ett projekt med ett giltigt repo får exakt samma mål som före 327; Zeus egen cell och ett
#    projekt i Carneteg får ingen begäran om repoläsning men orsaken, "repo_last": false och "kraver_kod": true, och ett
#    nytt planeringsuppdrag får händelsen byggplan_utan_repo; självtestet 3/3.
# 5. Mutationer: utan triggern och med 230:s repokälla blir självtestet rött.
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
createdb --template="$BASE" -- "$DB"

kalla() { $Q -At -d "$1" -c "select md5(pg_get_functiondef(p.oid)) || ' ' || pg_get_userbyid(p.proowner) || ' ' || p.proacl::text
  || ' ' || p.prosecdef || ' ' || array_to_string(p.proconfig, ',') from pg_proc p where p.oid = 'zeus_byggplan_planeringsmal(uuid)'::regprocedure"; }
objekt() { $Q -At -d "$1" -c "select (to_regprocedure('zeus_byggplan_kalla_327(jsonb)') is not null)::int::text
  || (to_regprocedure('zeus_byggplan_repo_orsak(uuid)') is not null)::int::text || (to_regprocedure('zeus_byggplan_utan_repo_327()') is not null)::int::text
  || (to_regprocedure('zeus_selftest_byggplan_repo_327()') is not null)::int::text
  || (select count(*) from pg_trigger where tgrelid = 'agent_tasks'::regclass and tgname = 'zeus_byggplan_utan_repo')"; }
sjalvtest() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_byggplan_repo_327()) x"; }
mal() { $Q -At -d "$1" -c "select zeus_byggplan_planeringsmal(id) from board_projects where slug = '$2'"; }

# 1. 327 i kedjan.
case "$(kalla "$DB")" in "$MD5_327 postgres {postgres=X/postgres,service_role=X/postgres} true search_path=public") ;; *) fel "327:s källa saknas: $(kalla "$DB")" ;; esac
test "$(objekt "$DB")" = 11111 || fel "327:s objekt saknas: $(objekt "$DB")"
test "$(sjalvtest "$DB")" = 111 || fel "självtestet i kedjan: $(sjalvtest "$DB")"
echo '327 OK: i kedjan: 327:s källa, objekten och självtestet 3/3'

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
test "$(objekt "$DB")" = 00000 || fel "327:s objekt står kvar: $(objekt "$DB")"
for s in prov-repo-327 prov-carneteg-327 prov-utan-327 "$ZEUS"; do mal "$DB" "$s" > "$TMP/fore_$s"; done
grep -q 'Underlag: läs projektets underlag i repot Carneteg/Project-Zeus' "$TMP/fore_$ZEUS" || fel 'före 327 bad Zeus mål inte om repoläsning (felet som 327 rättar)'
$Q -d "$DB" -f "$A327" >/dev/null || fel 'återställningen igen föll'
case "$(kalla "$DB")" in "$MD5_230 "*) ;; *) fel 'återställningen igen ändrade källan' ;; esac
echo '327 OK: återställningen ger driftens definition (md5 1b3666d8) utan 327:s objekt; en andra gång ändrar ingenting'

# 3. Stopp innan något ändras, i en transaktion som i drift.
stopp() {  # $1 förberedande SQL, $2 väntad text
  createdb --template="$DB" -- "${DB}_x"
  $Q -d "${DB}_x" -c "$1" >/dev/null
  k=$(kalla "${DB}_x")
  if $Q -1 -d "${DB}_x" -f "$M327" >"$TMP/stopp" 2>&1; then fel "327 stoppade inte ($2)"; fi
  grep -q "$2" "$TMP/stopp" || fel "fel stopp: $(grep ERROR "$TMP/stopp" | head -1)"
  test "$(kalla "${DB}_x")" = "$k" || fel 'planeringsmålet ändrades före stoppet'
  test "$(objekt "${DB}_x")" = 00000 || fel "327:s objekt skapades före stoppet: $(objekt "${DB}_x")"
  dropdb -- "${DB}_x"
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_byggplan_planeringsmal(uuid)'::regprocedure), 'v_foregaende text;', 'v_foregaende text; '); end \$m\$" \
  'okänd källa för zeus_byggplan_planeringsmal'
stopp "grant execute on function zeus_byggplan_planeringsmal(uuid) to anon" 'oväntad ägare eller ACL för zeus_byggplan_planeringsmal'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_projekt_kallrepo(uuid)'::regprocedure), 'i.status = ''klar''', 'i.status in (''klar'')'); end \$m\$" \
  'okänd källa för zeus_projekt_kallrepo'
echo '327 OK: okänd källa, ändrad ACL och en annan zeus_projekt_kallrepo stoppar 327 innan något ändras (3/3)'

# 4. Ominstallation, två gånger.
$Q -d "$DB" -f "$M327" >/dev/null || fel 'ominstallationen föll'
$Q -d "$DB" -f "$M327" >/dev/null || fel '327 en andra gång föll'
case "$(kalla "$DB")" in "$MD5_327 postgres {postgres=X/postgres,service_role=X/postgres} true search_path=public") ;; *) fel "ominstallationen: $(kalla "$DB")" ;; esac
test "$(objekt "$DB")" = 11111 || fel "ominstallationen: objekten $(objekt "$DB")"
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
  # Utöver Underlag-raden är målet detsamma som före 327.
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
test "$(sjalvtest "$DB")" = 111 || fel "självtestet efter ominstallationen: $(sjalvtest "$DB")"
echo "327 OK: ominstallationen två gånger: samma mål för det giltiga repot, markering och händelse för Zeus, Carneteg och utan repo, självtestet 3/3"

# 5. Mutationer (i kopior): utan triggern blir del 1 och 3 röda; med 230:s repokälla blir del 1 röd.
mut() {  # $1 SQL, $2 väntat mönster
  createdb --template="$DB" -- "${DB}_x"
  $Q -d "${DB}_x" -c "$1" >/dev/null
  r=$(sjalvtest "${DB}_x")
  dropdb -- "${DB}_x"
  test "$r" = "$2" || fel "mutationen gav $r, väntat $2: $1"
}
mut "alter table agent_tasks disable trigger zeus_byggplan_utan_repo" 010
mut "do \$m\$ begin execute replace(pg_get_functiondef('zeus_byggplan_planeringsmal(uuid)'::regprocedure), 'v_repo := zeus_projekt_kallrepo(p_projekt);', 'select nullif(i.repo, '''') into v_repo from zeus_projekt_infra i where i.project_id = p_projekt;'); end \$m\$" 010
echo '327 OK: mutationer: utan triggern och med 230:s repokälla blir självtestet rött (2/2)'
