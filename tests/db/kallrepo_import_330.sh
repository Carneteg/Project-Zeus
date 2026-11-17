#!/bin/sh
# 330: planeraren läser ett importerat och verifierat Carneteg-repo (Mingle), aldrig Zeus egna repon. Bara kastbara
# lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas (mall, med 327 men utan 330:
# 330 hoppas över i selftest.sh-loopen och prövas här, så att 327:s prov körs mot 250:s kallrepo som i drift i dag).
# 1. Före 330: driftens tre källor (250:s kallrepo, 250:s zeus_repo_for_uppdrag, 327:s källkontroll) och felet: ett
#    importerat och verifierat Carneteg/Mingle ger kallrepo null.
# 2. Stopp innan något ändras (i en transaktion, som i drift): okänd källa eller ändrad ACL för kallrepo, okänd källa
#    för zeus_repo_for_uppdrag och för 327:s källkontroll.
# 3. 330 två gånger: Mingle blir läsbart (kallrepo, repo_orsak null), Zeus egen cell inte; självtestet 5/5 och de
#    närmaste självtesterna (327, 250, 237, 240, 211, 186) gröna.
# 4. Utan tabellspärrarna och med Project-Zeus i urvalet läses Project-Zeus ändå inte.
# 5. Återställningen ger driftens tre källor och tar bort 330:s objekt; en andra gång ändrar ingenting; 330 igen.
# 6. Mutationer: utan urvalet, utan verifieringen, utan andra grenen och med importerad alltid sann blir självtestet rött.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '330 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_imp330_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M330="$REPO/supabase/migrations/330_kallrepo_import_las.sql"
A330="$REPO/supabase/rollback/330_kallrepo_import_las.sql"
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$DB" || true; dropdb --if-exists -- "${DB}_x" || true; rm -rf "$TMP"; }
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "330 FEL: $1" >&2; exit 1; }
# Kopior som filkopia (som selftest.sh 4b): snabbare än sida för sida.
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
KALL_250=f0fd69b549dac2f285f6e280f7dd8215
UPP_250=e96be54ad80544859bc8264e155ea7da
K327_D=f9850cd03d32491c6c6ec4420fb1dfff
KALL_330=43d873ed4eebb1575adfe22750d59f5e
UPP_330=26309613d0c481e51d7a7f8338578b1e
K327_330=5fd4c8e9997537df45d8f2e9fa06b3f5
IMP_330=4cf0cb78348da74a7a1e476a5ed81cd3
kopia "$BASE" "$DB"

kallor() { $Q -At -d "$1" -c "select string_agg(md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ' ' order by p.oid::regprocedure::text)
  from pg_proc p where p.oid in ('zeus_projekt_kallrepo(uuid)'::regprocedure, 'zeus_repo_for_uppdrag(uuid,uuid)'::regprocedure,
                                 'zeus_byggplan_kalla_327(jsonb)'::regprocedure)"; }
objekt() { $Q -At -d "$1" -c "select (to_regprocedure('zeus_projekt_kallrepo_import(uuid)') is not null)::int::text
  || (to_regprocedure('zeus_selftest_kallrepo_import_330()') is not null)::int::text"; }
sjalvtest() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_kallrepo_import_330()) x"; }
lasbart() { $Q -At -d "$1" -c "select coalesce(zeus_projekt_kallrepo(p.id), '-') from board_projects p where p.slug = '$2'"; }
DRIFT="$K327_D:{postgres=X/postgres} $KALL_250:{postgres=X/postgres} $UPP_250:{postgres=X/postgres,service_role=X/postgres}"
NY="$K327_330:{postgres=X/postgres} $KALL_330:{postgres=X/postgres} $UPP_330:{postgres=X/postgres,service_role=X/postgres}"

# Fixturer som står kvar i kopian: ett importerat och verifierat Carneteg/Mingle (som i drift) och ett importerat
# Carneteg-repo utanför appens urval. Zeus egen cell finns (211).
$Q -d "$DB" -c "select set_config('zeus.forstaelse_fn', '1', false)" \
  -c "insert into board_projects (name, thesis, status, slug) values
        ('Prov 330 Mingle', 'Ett importerat Carneteg-repo.', 'aktiv', 'prov-mingle-330'),
        ('Prov 330 urval', 'Ett Carneteg-repo utanför urvalet.', 'aktiv', 'prov-urval-330')" \
  -c "insert into zeus_projekt_import (project_id, repo, las_forst, bkb_kategorier, mandat_text, motivering)
      select id, case slug when 'prov-mingle-330' then 'Carneteg/Mingle' else 'Carneteg/Prov-Urval-330' end, array['README.md'],
             array['publicering'], 'Prov 330: mandat.', 'Prov 330: motivering.' from board_projects where slug like 'prov-%-330'" \
  -c "insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad, repo_id, repo_sha)
      select i.project_id, lower(split_part(i.repo, '/', 2)), i.repo, '', 'klar', false, true, '330', repeat('b', 40)
        from zeus_projekt_import i join board_projects p on p.id = i.project_id where p.slug like 'prov-%-330'" >/dev/null
ZEUS=$($Q -At -d "$DB" -c "select p.slug from board_projects p join zeus_projekt_infra i on i.project_id = p.id where i.sjalv")
test -n "$ZEUS" || fel 'Zeus egen cell saknas i kedjan'

# 1. Före 330.
test "$(kallor "$DB")" = "$DRIFT" || fel "före 330 är källorna inte driftens: $(kallor "$DB")"
test "$(objekt "$DB")" = 00 || fel '330:s objekt finns redan i kedjan'
test "$(lasbart "$DB" prov-mingle-330)" = - || fel 'Mingle var läsbart före 330'
echo '330 OK: före 330: driftens tre källor (f0fd69b5, e96be54a, f9850cd0), och det importerade Mingle ger kallrepo null'

# 2. Stopp innan något ändras, i en transaktion som i drift.
stopp() {  # $1 förberedande SQL, $2 väntad text
  kopia "$DB" "${DB}_x"
  $Q -d "${DB}_x" -c "$1" >/dev/null
  k=$(kallor "${DB}_x")
  if $Q -1 -d "${DB}_x" -f "$M330" >"$TMP/stopp" 2>&1; then fel "330 stoppade inte ($2)"; fi
  grep -q "$2" "$TMP/stopp" || fel "fel stopp: $(grep ERROR "$TMP/stopp" | head -1)"
  test "$(kallor "${DB}_x")" = "$k" || fel 'en källa ändrades före stoppet'
  test "$(objekt "${DB}_x")" = 00 || fel '330:s objekt skapades före stoppet'
  dropdb -- "${DB}_x"
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_projekt_kallrepo(uuid)'::regprocedure), 'i.status = ''klar''', 'i.status in (''klar'')'); end \$m\$" \
  'okänd källa för zeus_projekt_kallrepo'
stopp "grant execute on function zeus_projekt_kallrepo(uuid) to authenticated" 'oväntad ägare, ACL, security, volatilitet eller search_path för zeus_projekt_kallrepo'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_repo_for_uppdrag(uuid,uuid)'::regprocedure), 'v_repo text := u ->> ''repo'';', 'v_repo text := u ->> ''repo''; '); end \$m\$" \
  'okänd källa för zeus_repo_for_uppdrag'
stopp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_byggplan_kalla_327(jsonb)'::regprocedure), 'v jsonb;', 'v jsonb; '); end \$m\$" \
  'okänd källa för zeus_byggplan_kalla_327'
echo '330 OK: okänd källa eller ändrad ACL för kallrepo, okänd källa för zeus_repo_for_uppdrag och för 327:s källkontroll stoppar 330 innan något ändras (4/4)'

# 3. 330 två gånger.
$Q -1 -d "$DB" -f "$M330" >/dev/null || fel '330 föll'
$Q -1 -d "$DB" -f "$M330" >/dev/null || fel '330 en andra gång föll'
test "$(kallor "$DB")" = "$NY" || fel "330:s källor: $(kallor "$DB")"
test "$(objekt "$DB")" = 11 || fel '330:s objekt saknas'
test "$($Q -At -d "$DB" -c "select md5(pg_get_functiondef('zeus_projekt_kallrepo_import(uuid)'::regprocedure))")" = "$IMP_330" || fel 'hjälparen är inte 330:s'
test "$(lasbart "$DB" prov-mingle-330)" = Carneteg/Mingle || fel "Mingle är inte läsbart: $(lasbart "$DB" prov-mingle-330)"
test "$(lasbart "$DB" prov-urval-330)" = - || fel 'ett Carneteg-repo utanför urvalet är läsbart'
test "$(lasbart "$DB" "$ZEUS")" = - || fel 'Zeus egen cell är läsbar'
o=$($Q -At -d "$DB" -c "select coalesce(zeus_byggplan_repo_orsak(p.id), '-') || ' ' || coalesce(zeus_byggplan_repo_orsak(z.id), '-')
      from board_projects p, board_projects z where p.slug = 'prov-mingle-330' and z.slug = '$ZEUS'")
test "$o" = '- zeus_egen_cell' || fel "327:s orsak efter 330: $o"
test "$(sjalvtest "$DB")" = 11111 || fel "självtestet: $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from zeus_selftest_kallrepo_import_330() where not ok")"
for s in zeus_selftest_byggplan_repo_327 zeus_selftest_kallatkomst_250 zeus_selftest_projektimport_237 zeus_selftest_importbygge_240 \
         zeus_selftest_sjalvbygge zeus_selftest_eget_repo; do
  r=$($Q -At -d "$DB" -c "select count(*) filter (where not ok) || '/' || count(*) from $s()")
  case "$r" in 0/*) ;; *) fel "$s efter 330: $r röda: $($Q -At -d "$DB" -c "select string_agg(detalj, ' | ') from $s() where not ok")" ;; esac
done
echo '330 OK: 330 två gånger: Mingle läsbart (repo_orsak null), Zeus och ett repo utanför urvalet inte; självtestet 5/5; 327, 250, 237, 240, 211 och 186 gröna'

# 4. Utan tabellspärrarna och med Project-Zeus i urvalet läses Project-Zeus ändå inte (kallrepo och hjälparen).
kopia "$DB" "${DB}_x"
r=$($Q -At -d "${DB}_x" -c "alter table zeus_projekt_import drop constraint zeus_projekt_import_repo_check" \
  -c "alter table zeus_projekt_infra drop constraint zeus_projekt_infra_importerad" \
  -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_projekt_kallrepo_import(uuid)'::regprocedure), 'array[''Carneteg/Mingle'']', 'array[''Carneteg/Mingle'', ''Carneteg/Project-Zeus'', ''Carneteg/zeus-produkter'']'); end \$m\$" \
  -c "select set_config('zeus.forstaelse_fn', '1', false)" \
  -c "insert into board_projects (name, thesis, status, slug) values ('Prov 330 PZ', 'Project-Zeus som import.', 'aktiv', 'prov-pz-330'), ('Prov 330 ZP', 'zeus-produkter som import.', 'aktiv', 'prov-zp-330')" \
  -c "insert into zeus_projekt_import (project_id, repo, las_forst, bkb_kategorier, mandat_text, motivering)
      select id, case slug when 'prov-pz-330' then 'Carneteg/Project-Zeus' else 'Carneteg/zeus-produkter' end, array['README.md'], array['publicering'], 'Prov 330: mandat.', 'Prov 330: motivering.'
        from board_projects where slug in ('prov-pz-330', 'prov-zp-330')" \
  -c "insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad, repo_id, repo_sha)
      select i.project_id, lower(split_part(i.repo, '/', 2)), i.repo, '', 'klar', false, true, '330', repeat('b', 40)
        from zeus_projekt_import i join board_projects p on p.id = i.project_id where p.slug in ('prov-pz-330', 'prov-zp-330')" \
  -c "select string_agg(coalesce(zeus_projekt_kallrepo(p.id), '-') || ',' || coalesce(zeus_projekt_kallrepo_import(p.id), '-'), ' ' order by p.slug)
        from board_projects p where p.slug in ('prov-pz-330', 'prov-zp-330', 'prov-mingle-330')" | tail -1)
dropdb -- "${DB}_x"
test "$r" = 'Carneteg/Mingle,Carneteg/Mingle -,- -,-' || fel "utan tabellspärrarna: $r"
echo '330 OK: utan tabellspärrarna och med Project-Zeus och zeus-produkter i urvalet läses de ändå inte; Mingle läses'

# 5. Återställningen, återställningen igen och 330 igen.
$Q -1 -d "$DB" -f "$A330" >/dev/null || fel 'återställningen föll'
test "$(kallor "$DB")" = "$DRIFT" || fel "återställningen gav inte driftens källor: $(kallor "$DB")"
test "$(objekt "$DB")" = 00 || fel '330:s objekt står kvar'
test "$(lasbart "$DB" prov-mingle-330)" = - || fel 'Mingle läsbart efter återställningen'
r=$($Q -At -d "$DB" -c "select count(*) filter (where not ok) from zeus_selftest_byggplan_repo_327()")
test "$r" = 0 || fel "327:s självtest efter återställningen: $r röda"
$Q -1 -d "$DB" -f "$A330" >/dev/null || fel 'återställningen igen föll'
test "$(kallor "$DB")" = "$DRIFT" || fel 'återställningen igen ändrade en källa'
$Q -1 -d "$DB" -f "$M330" >/dev/null || fel '330 efter återställningen föll'
test "$(kallor "$DB")" = "$NY" && test "$(sjalvtest "$DB")" = 11111 || fel '330 efter återställningen'
echo '330 OK: återställningen ger driftens tre källor (f0fd69b5, e96be54a, f9850cd0) utan 330:s objekt, 327 grön; en andra gång ändrar ingenting; 330 igen 5/5'

# 6. Mutationer (i kopior).
mut() {  # $1 funktion, $2 gammal text, $3 ny text, $4 väntat mönster
  kopia "$DB" "${DB}_x"
  $Q -d "${DB}_x" -c "do \$m\$ begin if position(\$t\$$2\$t\$ in pg_get_functiondef('$1'::regprocedure)) = 0 then raise exception 'mutationen hittade inte texten'; end if;
    execute replace(pg_get_functiondef('$1'::regprocedure), \$t\$$2\$t\$, \$t\$$3\$t\$); end \$m\$" >/dev/null
  r=$(sjalvtest "${DB}_x")
  dropdb -- "${DB}_x"
  test "$r" = "$4" || fel "mutationen gav $r, väntat $4: $1: $2"
}
mut 'zeus_projekt_kallrepo_import(uuid)' "and i.repo = any (array['Carneteg/Mingle'])" "and true" 11100
mut 'zeus_projekt_kallrepo_import(uuid)' "and i.repo_id is not null and i.repo_sha is not null" "and true" 11010
mut 'zeus_projekt_kallrepo_import(uuid)' "and i.repo = imp.repo" "and true" 11010
mut 'zeus_projekt_kallrepo(uuid)' "select r.repo from (select zeus_projekt_kallrepo_import(p_projekt) as repo) r where r.repo is not null" \
  "select null::text where false" 01010
mut 'zeus_repo_for_uppdrag(uuid,uuid)' "v_imp := v_repo is not null" "v_imp := true or v_repo is not null" 01110
mut 'zeus_repo_for_uppdrag(uuid,uuid)' "'repo_id', case when v_imp then" "'repo_id', case when false then" 01110
echo '330 OK: mutationer: utan urvalet, utan verifieringen, utan att infrarepot är importens, utan andra grenen och med importerad alltid sann och utan repo_id i svaret blir självtestet rött (6/6)'
