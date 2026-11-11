#!/bin/sh
# Disposable databases only. Exercise the real 226 function with concurrent SQL.
set -eu
DB=$1
case "$DB" in zeus_*) ;; *) echo "requires disposable zeus_* database" >&2; exit 1;; esac
Q="psql -X -qAt -v ON_ERROR_STOP=1 -d $DB"
TMP=$(mktemp -d)
HOLDER=""
SUITE=""
cleanup() {
  if [ -n "$HOLDER" ]; then
    printf 'rollback;\n\\q\n' >&3 || true
    exec 3>&-
    wait "$HOLDER" || true
  fi
  if [ -n "$SUITE" ]; then wait "$SUITE" || true; fi
  $Q <<'SQL'
drop trigger if exists lock718_pause on agent_tasks;
drop function if exists public.lock718_pause();
delete from agent_tasks where goal in ('[TEXTLÄGE] LOCK718 control','[TEXTLÄGE] LOCK718 outside');
SQL
  rm -rf "$TMP"
}
trap cleanup EXIT INT TERM
$Q <<'SQL'
insert into agent_tasks(goal,workspace_id,status,created_at) values
('[TEXTLÄGE] LOCK718 control',(select id from zeus_workspaces where slug='zeus'),'waiting_approval','2000-01-01'),
('[TEXTLÄGE] LOCK718 outside',(select id from zeus_workspaces where slug='projekt'),'pending','2000-01-01');
create function public.lock718_pause() returns trigger language plpgsql as $$
begin
  if old.goal='[TEXTLÄGE] LOCK718 control' and new.status='cancelled'
     and current_setting('zeus.lock718_pause',true)='1' then
    perform pg_advisory_xact_lock(718226);
  end if;
  return new;
end $$;
revoke all on function public.lock718_pause() from public,anon,authenticated,service_role;
create trigger lock718_pause before update on agent_tasks for each row execute function public.lock718_pause();
SQL
holder_start() {
  : > "$TMP/holder"
  mkfifo "$TMP/input"
  PGAPPNAME=lock718_holder $Q < "$TMP/input" > "$TMP/holder" 2>&1 &
  HOLDER=$!
  exec 3>"$TMP/input"
}
holder_ready() {
  i=0
  until grep -q LOCK718_READY "$TMP/holder"; do
    i=$((i+1)); [ "$i" -lt 100 ] || { cat "$TMP/holder"; exit 1; }
    sleep 0.1
  done
}
holder_end() {
  printf 'rollback;\n\\q\n' >&3
  exec 3>&-
  wait "$HOLDER"
  HOLDER=""
  rm "$TMP/input"
}
must_timeout() {
  if $Q > "$TMP/blocked" 2>&1 <<SQL
begin;
set local lock_timeout='250ms';
$1
rollback;
SQL
  then echo "expected activation fence to block" >&2; exit 1; fi
  grep -q 'lock timeout' "$TMP/blocked" || { cat "$TMP/blocked"; exit 1; }
}
# Pause the actual function immediately after maintenance fences, while it
# updates its control fixture. No production connection is used.
holder_start
printf 'begin;\nselect pg_advisory_xact_lock(718226);\n\\echo LOCK718_READY\n' >&3
holder_ready
PGAPPNAME=lock718_suite $Q > "$TMP/suite" 2>&1 <<'SQL' &
begin;
set local statement_timeout='110s';
select set_config('zeus.lock718_pause','1',true);
select 'LOCK718_SUITE='||count(*)||'/'||count(*) filter(where ok is true) from zeus_selftest_utforska_226();
rollback;
SQL
SUITE=$!
i=0
until [ "$($Q -c "select count(*) from pg_stat_activity where application_name='lock718_suite' and wait_event='advisory'")" = 1 ]; do
  i=$((i+1)); [ "$i" -lt 300 ] || { cat "$TMP/suite"; exit 1; }
  sleep 0.1
done
must_timeout "update zeus_installningar set varde='true' where nyckel='exekverare.molnet';"
must_timeout "insert into agent_workers(name,enabled,capabilities) values('lock718_activation',true,array['board']);"
# Unrelated workspace task writes must remain available during the test.
$Q <<'SQL'
begin;
set local lock_timeout='250ms';
update agent_tasks set goal=goal where goal='[TEXTLÄGE] LOCK718 outside';
rollback;
SQL
holder_end
wait "$SUITE"; SUITE=""
grep -q 'LOCK718_SUITE=36/36' "$TMP/suite" || { cat "$TMP/suite"; exit 1; }
# Existing task-row contention must fail immediately, before cancellation.
holder_start
printf '%s\n' 'begin;' "select id from agent_tasks where goal='[TEXTLÄGE] LOCK718 control' for update;" '\echo LOCK718_READY' >&3
holder_ready
$Q > "$TMP/busy" <<'SQL'
begin;
set local statement_timeout='3s';
select count(*)=1 and bool_and(ok is false and test='uppställning' and detalj like '%could not obtain lock%')
from zeus_selftest_utforska_226();
rollback;
SQL
grep -qx t "$TMP/busy" || { cat "$TMP/busy"; exit 1; }
# Cloud on must refuse even before the already locked task row is touched.
$Q > "$TMP/live" <<'SQL'
begin;
set local statement_timeout='3s';
update zeus_installningar set varde='true' where nyckel='exekverare.molnet';
select count(*)=1 and bool_and(ok is false and test='uppställning'
  and detalj='selftest226_requires_quiescent_maintenance') from zeus_selftest_utforska_226();
rollback;
SQL
grep -qx t "$TMP/live" || { cat "$TMP/live"; exit 1; }
holder_end
echo "LOCK718 PASS: cloud/worker activation fenced, unrelated task writable, busy/live calls refuse, 36/36 retained"
