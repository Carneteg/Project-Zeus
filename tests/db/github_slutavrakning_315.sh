#!/bin/sh
# Only disposable local databases. No GitHub/provider calls or production credentials.
set -eu
BASE=${ZEUS_TEST_DB:-zeus_selftest}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '315 requires disposable test database' >&2; exit 1;; esac
DB="${BASE}_settlement315_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$DB"; rm -rf "$TMP"; }
trap cleanup EXIT
createdb --template="$BASE" -- "$DB"
Q="psql -X -v ON_ERROR_STOP=1 -q"
if $Q -d "$DB" -f "$DIR/github_slutavrakning_315_fore.sql" >"$TMP/before" 2>&1; then
  echo '315 FAIL: regression probe did not reproduce early booking on previous main' >&2; exit 1
fi
grep -q '315 regression: runtime-end already booked a cost' "$TMP/before"
echo '315 REPRODUCED: previous main books a runtime estimate before GitHub completion'
$Q -d "$DB" -f "$REPO/supabase/migrations/315_github_slutavrakning.sql"
$Q -d "$DB" -f "$DIR/github_slutavrakning_315_fore.sql"
$Q -d "$DB" -f "$REPO/supabase/rollback/315_github_slutavrakning.sql"
RESTORED=$($Q -At -d "$DB" -c "select to_regprocedure('zeus_selftest_github_avrakning_315()') is null
 and to_regprocedure('zeus_github_slutavrakna_315(jsonb)') is null and to_regclass('zeus_github_kvitton_315') is null
 and to_regclass('zeus_github_priser_315') is not null
 and not exists(select 1 from information_schema.columns where table_name='zeus_moln_korningar' and column_name like '%\_315')
 and (select md5(prosrc)='bee5adf431532ad181dfe3c5c2143e40' from pg_proc where oid='zeus_moln_klar(uuid,text,integer,text)'::regprocedure)")
test "$RESTORED" = t
echo '315 PASS: pre-traffic rollback restores runtime and disables final settlement'
$Q -d "$DB" -f "$REPO/supabase/migrations/315_github_slutavrakning.sql"
$Q -d "$DB" -f "$REPO/supabase/migrations/315_github_slutavrakning.sql"
$Q -d "$DB" -f "$DIR/github_slutavrakning_315.sql"
# Each mutation is confined to its own transaction, rolled back on failure/exit.
# S7 removes the pending CASE branch; S7b removes its cross-month inclusion.
for mutation in S7 S7b; do
  if {
    cat <<'SQL'
begin;
SQL
    printf "select set_config('test315.mutation','%s',true);\n" "$mutation"
    cat <<'SQL'
do $mutate_budget315$
declare definition text; body text; changed text;
begin
  select pg_get_functiondef(oid),prosrc into definition,body from pg_proc
    where oid='zeus_moln_manad_kostnad()'::regprocedure;
  if current_setting('test315.mutation')='S7' then
    changed:=replace(body,$branch$when avrakning_kravs_315 and slutavraknad_at_315 is null
      then greatest(coalesce(reservation_sek_315,0),coalesce(kostnad_sek,0),
        zeus_moln_korning_timeout_min(id)*coalesce((zeus_installning('moln.ore_per_minut')#>>'{}')::numeric,0)/100)
    $branch$,'');
  else
    changed:=replace(body,'(avrakning_kravs_315 and slutavraknad_at_315 is null)','false');
  end if;
  if changed=body then raise exception '315 budget mutation not applied'; end if;
  execute replace(definition,body,changed);
end $mutate_budget315$;
SQL
    sed '/^\\set /d;/^begin;$/d;/^rollback;$/d' "$DIR/github_slutavrakning_315.sql"
    echo 'rollback;'
  } | $Q -d "$DB" >"$TMP/$mutation" 2>&1; then
    echo "315 FAIL: budget mutation $mutation survived" >&2; exit 1
  fi
  case "$mutation" in
    S7) expected='315 FAIL: pending terminal reservation is counted in the current month' ;;
    S7b) expected='315 FAIL: pending terminal reservation survives a Stockholm month boundary' ;;
  esac
  grep -q "$expected" "$TMP/$mutation"
  echo "315 PASS: budget mutation $mutation caught by its reservation case"
done
# P2 (review on #843): each new guard is caught by its own case when mutated away.
for mutation in P2tak P2okvitterad P2larm P2vakt P2manad; do
  case "$mutation" in
    P2tak) fn='zeus_moln_kostnad_vanta_315()'; old='then 100 else'; new='then 1000000 else'
      expected='315 FAIL: a missing minute price reserves the per-run cap, not the global cap' ;;
    P2okvitterad) fn='zeus_moln_kostnad_vanta_315()'; old='if new.github_run_id is null and new.status in'; new='if false and new.status in'
      expected='315 FAIL: a finished run without run id is closed unreceipted at its per-run cap' ;;
    P2larm) fn='zeus_moln_kostnad_vanta_315()'; old='perform public.zeus_arende_oppna('; new='perform jsonb_typeof('
      expected='315 FAIL: the owner gets an incident for an unreceipted run' ;;
    P2vakt) fn='zeus_moln_korningar_guard()'; old='and new.github_run_id is null and new.status in'; new='and new.status in'
      expected='315 FAIL: a run with a run id cannot be closed unreceipted' ;;
    P2manad) fn='zeus_moln_manad_kostnad()'; old='(avrakning_kravs_315 and slutavraknad_at_315 is null)'
      new='(avrakning_kravs_315 and (slutavraknad_at_315 is null or okvitterad_at_315 is not null))'
      expected='315 FAIL: an unreceipted run is counted only in its own month, not forever' ;;
  esac
  if {
    echo 'begin;'
    printf "select set_config('test315.fn','%s',true), set_config('test315.old','%s',true), set_config('test315.new','%s',true);\n" "$fn" "$old" "$new"
    cat <<'SQL'
do $mutate_p2_315$
declare definition text; body text; changed text;
begin
  select pg_get_functiondef(oid),prosrc into definition,body from pg_proc
    where oid=current_setting('test315.fn')::regprocedure;
  changed:=replace(body,current_setting('test315.old'),current_setting('test315.new'));
  if changed=body then raise exception '315 P2 mutation not applied'; end if;
  execute replace(definition,body,changed);
end $mutate_p2_315$;
SQL
    sed '/^\\set /d;/^begin;$/d;/^rollback;$/d' "$DIR/github_slutavrakning_315.sql"
    echo 'rollback;'
  } | $Q -d "$DB" >"$TMP/$mutation" 2>&1; then
    echo "315 FAIL: P2 mutation $mutation survived" >&2; exit 1
  fi
  if ! grep -q "$expected" "$TMP/$mutation"; then
    echo "315 FAIL: P2 mutation $mutation was not caught by its case" >&2; cat "$TMP/$mutation" | tail -3 >&2; exit 1
  fi
  echo "315 PASS: P2 mutation $mutation caught by its case"
done
SELF=$($Q -At -d "$DB" -c "select count(*) filter(where ok)||'/'||count(*) from zeus_selftest_github_avrakning_315()")
test "$SELF" = 5/5
# Retain all 13 legacy behavior cases, with the pending-cost assertions updated in 315.
COMPAT=$($Q -At -d "$DB" -c "select count(*) filter(where ok)||'/'||count(*) from zeus_selftest_moln_kokopplad()")
test "$COMPAT" = 13/13
echo '315 PASS: reinstall twice, boundaries 5/5 and retained cloud cases 13/13'
# Once traffic exists, rollback must refuse instead of dropping an unresolved reservation.
$Q -d "$DB" <<'SQL'
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',false);
update zeus_installningar set varde='false' where nyckel='exekverare.molnet';
select set_config('zeus.moln_korning_fn','1',false);
with t as (insert into agent_tasks(goal,workspace_id) select '[TEXTLÄGE] rollback guard315',id from zeus_workspaces where slug='zeus' returning id)
insert into zeus_moln_korningar(task_id,forsok) select id,0 from t;
SQL
if $Q -d "$DB" -f "$REPO/supabase/rollback/315_github_slutavrakning.sql" >"$TMP/blocked" 2>&1; then
  echo '315 FAIL: rollback discarded traffic protection' >&2; exit 1
fi
grep -q 'nya körningar finns' "$TMP/blocked"
HELD=$($Q -At -d "$DB" -c "select count(*)=1 and min(reservation_sek_315)>0 and count(kostnad_sek)=0 from zeus_moln_korningar where avrakning_kravs_315")
test "$HELD" = t
echo '315 PASS: rollback after traffic refuses and preserves reservation'
# Exact same stable receipt in two sessions: one booking and one idempotent replay.
$Q -d "$DB" <<'SQL'
select set_config('request.jwt.claims','{"role":"service_role"}',false);
select zeus_github_koppla_315((select id from zeus_moln_korningar where avrakning_kravs_315),31502);
insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
values('ubuntu-latest',now()-interval '1 day',now()+interval '1 day',8,now(),'https://example.invalid/verified-concurrency-fixture');
create table fixture315 as select jsonb_build_object('repository','Carneteg/Project-Zeus','run_id',31502,'attempt',1,'branch','main',
  'workflow','.github/workflows/zeus-cloud-run.yml','event','workflow_dispatch','sha',repeat('a',40),
  'created_at',now()-interval '11 minutes','updated_at',now(),'status','completed','conclusion','failure','total_count',1,
  'jobs',jsonb_build_array(jsonb_build_object('id',1,'run_id',31502,'attempt',1,'status','completed','conclusion','failure','runner_id',123,'runner_group_id',0,'runner_group_name','GitHub Actions',
    'runner_label','ubuntu-latest','started_at',now()-interval '10 minutes','completed_at',now()-interval '5 minutes 59 seconds'))) receipt;
SQL
cat >"$TMP/settle.sql" <<'SQL'
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true) is not null;
select zeus_github_slutavrakna_315(receipt)->>'duplicate' from fixture315;
select pg_sleep(0.2);
commit;
SQL
$Q -At -d "$DB" -f "$TMP/settle.sql" >"$TMP/a" &
A=$!
$Q -At -d "$DB" -f "$TMP/settle.sql" >"$TMP/b" &
B=$!
wait "$A"; wait "$B"
# Each connection also prints t for the local claims setting.
RESULT=$(cat "$TMP/a" "$TMP/b" | sed '/^$/d;/^t$/d' | sort | tr '\n' ' ')
test "$RESULT" = 'false true '
COUNT=$($Q -At -d "$DB" -c "select count(*)=1 and min(kostnad_sek)=0.40 from zeus_github_kvitton_315 where github_run_id=31502")
test "$COUNT" = t
echo '315 PASS: two sessions book one receipt once, including a failed workflow'
$Q -d "$DB" <<'SQL'
do $mutate315$ declare src text; body text; begin
  select pg_get_functiondef(oid),prosrc into src,body from pg_proc
   where oid='zeus_github_slutavrakna_315(jsonb)'::regprocedure;
  execute replace(src,body,body||E'\n-- future fixture315');
end $mutate315$;
SQL
BEFORE=$($Q -At -d "$DB" -c "select md5(prosrc) from pg_proc where oid='zeus_github_slutavrakna_315(jsonb)'::regprocedure")
if $Q -d "$DB" -f "$REPO/supabase/migrations/315_github_slutavrakning.sql" >"$TMP/future" 2>&1; then
  echo '315 FAIL: unknown future finalizer was replaced' >&2; exit 1
fi
grep -q '315: okänd källa zeus_github_slutavrakna_315' "$TMP/future"
AFTER=$($Q -At -d "$DB" -c "select md5(prosrc) from pg_proc where oid='zeus_github_slutavrakna_315(jsonb)'::regprocedure")
test "$BEFORE" = "$AFTER"
echo '315 PASS: unknown future source stops before DDL and remains unchanged'
