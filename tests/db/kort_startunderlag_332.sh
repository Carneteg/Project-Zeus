#!/bin/sh
# 332 provas efter de historiska kontrakten, bara i en kastbar lokal kopia.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '332 kräver kastbar testdatabas' >&2; exit 1;; esac
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
DB="${BASE}_kort332_$$"
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$DB"; dropdb --if-exists -- "${DB}_x"; rm -rf "$TMP"; }
trap cleanup EXIT
Q='psql -X -v ON_ERROR_STOP=1 -q'
M="$REPO/supabase/migrations/332_kort_startunderlag.sql"
R="$REPO/supabase/rollback/332_kort_startunderlag.sql"
fel() { echo "332 FEL: $1" >&2; exit 1; }
createdb --template="$BASE" -- "$DB"
# Huvudkedjan behåller 318 för dess historiska prov; 332 kräver driftens 319 och 328.
for pair in '319:rapport_uppfoljning:zeus_selftest_rapport_uppfoljning_319' '328:fortsattning_nekad:zeus_selftest_fortsattning_nekad_328'; do
 nr=${pair%%:*}; rest=${pair#*:}; fil=${rest%%:*}; fn=${rest#*:}
 if [ "$($Q -At -d "$DB" -c "select to_regprocedure('$fn()') is null")" = t ]; then
  $Q -d "$DB" -f "$REPO/supabase/migrations/${nr}_${fil}.sql" >"$TMP/install-$nr" 2>&1 || { cat "$TMP/install-$nr"; fel "$nr saknas"; }
 fi
done
# Nya röda får inte döljas av formatbytet; rättade äldre kontroller får bli gröna.
for svit in rapport_loppande_318 rapport_uppfoljning_319 fortsattning_nekad_328; do
 $Q -At -d "$DB" -c "select test from zeus_selftest_$svit() where ok is not true order by test" >"$TMP/legacy-$svit"
 LC_ALL=C sort -o "$TMP/legacy-$svit" "$TMP/legacy-$svit"
done
schema() { pg_dump --schema-only --no-owner -d "$DB" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
katalog() { $Q -At -d "$1" -c "select md5(string_agg(pg_get_functiondef(p.oid)||coalesce(p.proacl::text,'')||pg_get_userbyid(p.proowner),'|' order by p.proname,pg_get_function_identity_arguments(p.oid))) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'"; }
prov() {
 v=$($Q -At -d "$DB" -c "select count(*) filter(where ok is true)||'/'||count(*) from zeus_selftest_kort_startunderlag_332()")
 test "$v" = '53/53' || fel "startkedja $v"
 v=$($Q -At -d "$DB" -c "select count(*) filter(where ok is true)||'/'||count(*) from zeus_selftest_avsikt_265()")
 test "$v" = '13/13' || fel "avsikt $v"
 v=$($Q -At -d "$DB" -c "select count(*) filter(where ok is true)||'/'||count(*) from zeus_selftest_projektimport_237()")
 test "$v" = '22/22' || fel "äldre importkontrakt $v"
 v=$($Q -At -d "$DB" -c "select count(*) from pg_proc p cross join (values('anon'),('authenticated'),('service_role')) r(n) where p.proname in ('zeus_startprofil_332','zeus_startdel_332','zeus_startklar_332','zeus_startorder_332','zeus_kort_rapport_kontroll_332','zeus_kort_framtid_kontroll_332','zeus_selftest_kort_startunderlag_332') and has_function_privilege(r.n,p.oid,'execute')")
 test "$v" = 0 || fel 'API-roll har fått execute'
 for svit in rapport_loppande_318 rapport_uppfoljning_319 fortsattning_nekad_328; do
  $Q -At -d "$DB" -c "select test from zeus_selftest_$svit() where ok is not true order by test" >"$TMP/efter-$svit"
  LC_ALL=C sort -o "$TMP/efter-$svit" "$TMP/efter-$svit"
  nya=$(LC_ALL=C comm -13 "$TMP/legacy-$svit" "$TMP/efter-$svit")
  test -z "$nya" || fel "nya röda i $svit: $nya"
 done
 echo '332 OK: startkedja 53/53, avsikt 13/13, äldre import 22/22, interna hjälpare utan API-rättigheter'
}
schema >"$TMP/fore"
F0=$(katalog "$DB")
$Q -d "$DB" -f "$M" >"$TMP/migration" 2>&1 || { cat "$TMP/migration"; fel migration; }
$Q -d "$DB" -f "$M" >/dev/null
prov
schema >"$TMP/efter"
# Okänd befintlig källa och ändrad ACL stoppas innan något skrivs.
for change in "do \$x\$ begin execute replace(pg_get_functiondef('zeus_baslinje_kontroll(uuid,integer,jsonb)'::regprocedure),'begin','begin '); end \$x\$" 'grant execute on function zeus_startklar_332(uuid) to authenticated'; do
 createdb --template="$DB" -- "${DB}_x"
 $Q -d "${DB}_x" -c "$change" >/dev/null
 fore=$(katalog "${DB}_x")
 if $Q -d "${DB}_x" -f "$M" >"$TMP/stopp" 2>&1; then fel 'okänd källa/ACL accepterades'; fi
 test "$(katalog "${DB}_x")" = "$fore" || fel 'stoppet kom efter skrivning'
 if $Q -d "${DB}_x" -1 -f "$R" >"$TMP/stopp-r" 2>&1; then fel 'återställningen accepterade okänd källa/ACL'; fi
 test "$(katalog "${DB}_x")" = "$fore" || fel 'återställningens stopp kom efter skrivning'
 dropdb -- "${DB}_x"
done
# En återställning får varken stranda korta uppdrag eller ersätta en senare aktiv mall.
rollback_stopp() {
 createdb --template="$DB" -- "${DB}_x"
 $Q -d "${DB}_x" -c "$1" >/dev/null
 fore=$(katalog "${DB}_x")
 mall_fore=$($Q -At -d "${DB}_x" -c "select sha256 from zeus_promptmallar where namn='projekt_baseline' order by version desc limit 1")
 if $Q -d "${DB}_x" -1 -f "$R" >"$TMP/stopp-r" 2>&1; then fel "$2 saknar återställningsspärr"; fi
 grep -F "$2" "$TMP/stopp-r" >/dev/null || { cat "$TMP/stopp-r"; fel 'fel återställningsspärr'; }
 test "$(katalog "${DB}_x")" = "$fore" || fel 'återställningen ändrade definitioner trots stopp'
 test "$($Q -At -d "${DB}_x" -c "select sha256 from zeus_promptmallar where namn='projekt_baseline' order by version desc limit 1")" = "$mall_fore" || fel 'återställningen ändrade aktiv mall trots stopp'
 dropdb -- "${DB}_x"
}
kort_uppdrag="select set_config('zeus.forstaelse_fn','1',true);
 insert into agent_tasks(id,goal,workspace_id)
 select '00000000-0000-0000-0000-000000000332','[TEXTLÄGE] [PROJEKTANALYS 00000000-0000-0000-0000-000000000032] omgång 1 mall 4 [KORT_STARTUNDERLAG_332] Prov',id
 from zeus_workspaces where slug='zeus';"
rollback_stopp "begin; $kort_uppdrag commit" 'aktiva korta analysuppdrag'
rollback_stopp "begin; $kort_uppdrag
 select set_config('zeus.uppdrag_fn','1',true);
 update agent_tasks set status='failed',i_felko=true,felko_at=now(),felko_orsak='Prov'
 where id='00000000-0000-0000-0000-000000000332';
 savepoint fore_omkorning;
 select set_config('request.jwt.claims','{\"role\":\"authenticated\",\"email\":\"tobias.carneteg@gmail.com\"}',true);
 select zeus_felko_atgard('00000000-0000-0000-0000-000000000332','kor_igen');
 do \$\$ begin
  if not exists(select 1 from agent_tasks where id='00000000-0000-0000-0000-000000000332' and status='pending') then
   raise exception '332: felkötestet blev inte omkörningsbart';
  end if;
 end \$\$;
 rollback to fore_omkorning; commit" 'omkörningsbara korta uppdrag i felkön'
rollback_stopp "insert into zeus_promptmallar(namn,version,text,sha256,kalla)
 select namn,version+1,text||' Senare mall.',encode(sha256(convert_to(text||' Senare mall.','UTF8')),'hex'),'Rollbackprov'
 from zeus_promptmallar where namn='projekt_baseline' order by version desc limit 1" 'okänd aktiv baslinjemall'
echo '332 OK: rollback stoppar vid aktiva eller omkörningsbara korta uppdrag och okänd aktiv mall'
# De två fynden ska bli röda med den gamla grinden/triggern var för sig.
python - "$R" >"$TMP/gammal319.sql" <<'PYCODE'
import re,sys
sql=open(sys.argv[1]).read()
m=re.search(r'CREATE OR REPLACE FUNCTION public\.zeus_projektanalys_ur_uppdrag\(\).*?AS \$function\$.*?\$function\$;',sql,re.S)
assert m
print(m.group())
PYCODE
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -f "$TMP/gammal319.sql" >/dev/null
v=$($Q -At -d "${DB}_x" -c "select count(*) from zeus_selftest_kort_startunderlag_332() where test='fjärde toppnyckel nekas av verklig 319-trigger' and ok is not true")
test "$v" = 1 || fel 'gammal 319 fällde inte toppnyckelprovet'
dropdb -- "${DB}_x"
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c 'drop trigger zeus_237_uppdrag_baslinje on agent_tasks; create trigger zeus_237_uppdrag_baslinje before insert on agent_tasks for each row execute function zeus_uppdrag_baslinje_guard()' >/dev/null
v=$($Q -At -d "${DB}_x" -c "select count(*) from zeus_selftest_kort_startunderlag_332() where test like 'L16:%' and ok is not true")
test "$v" = 2 || fel 'gammal trigger fällde inte båda proven för måländring'
dropdb -- "${DB}_x"
echo '332 OK: gamla 319 fäller toppnyckelprovet; gammal trigger fäller båda L16-proven'
# Mutation: utan startspärren blir negativa startprov röda.
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c 'create or replace function zeus_startdel_332(p uuid,p_analys uuid,d jsonb) returns boolean language sql stable security definer set search_path=public as $$ select true $$' >/dev/null
v=$($Q -At -d "${DB}_x" -c "select count(*) from zeus_selftest_kort_startunderlag_332() where ok is not true" 2>/dev/null) || v=exception
case "$v" in 0) fel 'mutationen fångades inte';; esac
dropdb -- "${DB}_x"
$Q -d "$DB" -1 -f "$R" >/dev/null
$Q -d "$DB" -1 -f "$R" >/dev/null
schema >"$TMP/ater"
diff -u "$TMP/fore" "$TMP/ater" || fel 'schemat återställdes inte'
test "$(katalog "$DB")" = "$F0" || fel 'definitioner/ACL/ägare återställdes inte'
$Q -d "$DB" -f "$M" >/dev/null
prov
schema >"$TMP/om"
diff -u "$TMP/efter" "$TMP/om" || fel 'omkörningen gav annat schema'
echo '332 OK: idempotens, sju stopp, mutation, exakt schema/definitioner/ACL vid rollback och samma schema vid ominstallation'

M345=${2:-"$REPO/supabase/migrations/345_startunderlag_gapkrav.sql"}
R345="$REPO/supabase/rollback/345_startunderlag_gapkrav.sql"
if [ -f "$M345" ]; then
  mallantal() {
    $Q -At -d "$DB" -c "select count(*) from zeus_promptmallar where namn='projekt_baseline'"
  }
  fore343=$(katalog "$DB")
  antal345=$(mallantal)
  $Q -d "$DB" -f "$M345" -f "$M345" -f "$DIR/startunderlag_gapkrav_345.sql"
  test "$(mallantal)" = "$((antal345 + 1))" || fel '345 skapade inte exakt en ny mallversion'
  prov
  efter345=$(katalog "$DB")
  $Q -d "$DB" -f "$R345" -f "$R345"
  test "$(katalog "$DB")" = "$fore343" || fel '345:s återställning ändrade katalogen'
  test "$(mallantal)" = "$((antal345 + 2))" || fel '345:s återställning skapade inte exakt en ny mallversion'
  $Q -d "$DB" -f "$M345" -f "$DIR/startunderlag_gapkrav_345.sql"
  test "$(katalog "$DB")" = "$efter345" || fel '345:s ominstallation ändrade katalogen'
  echo '345 OK: Mingles gapsteg, oförändrade 332-prov, idempotens och återställning'
fi

if [ -n "${3:-}" ]; then
  M337="$REPO/supabase/migrations/337_baslinjehinder_arende.sql"
  if [ ! -f "$M337" ]; then
    fel '346: gemensamt K2-prov väntar på migration 337'
  else
    R346="$REPO/supabase/rollback/346_validerade_startsteg.sql"
    $Q -1 -d "$DB" -f "$M337"
    fore344=$(katalog "$DB")
    $Q -d "$DB" -f "$3" -f "$3"
    test "$($Q -At -d "$DB" -c "select count(*) filter (where ok is true) || '/' || count(*) from public.zeus_selftest_k2_346()")" = 1/1 || fel '346:s självtest misslyckades'
    $Q -d "$DB" -c "set zeus.prov_krav_autonomi='1'" -f "$DIR/k2_acceptans_345_337.sql"
    efter346=$(katalog "$DB")
    $Q -d "$DB" -f "$R346" -f "$R346"
    test "$(katalog "$DB")" = "$fore344" || fel '346:s återställning ändrade katalogen'
    $Q -d "$DB" -f "$3"
    test "$(katalog "$DB")" = "$efter346" || fel '346:s ominstallation ändrade katalogen'
    test "$($Q -At -d "$DB" -c "select count(*) filter (where ok is true) || '/' || count(*) from public.zeus_selftest_k2_346()")" = 1/1 || fel '346:s självtest misslyckades'
    $Q -d "$DB" -c "set zeus.prov_krav_autonomi='1'" -f "$DIR/k2_acceptans_345_337.sql"
  fi
fi
