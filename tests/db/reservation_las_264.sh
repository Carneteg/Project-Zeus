#!/bin/sh
# 264: släppet låser raderna och hoppar över en rad som någon annan håller (for update skip locked). Ett självtest i en
# enda session kan inte pröva det; här håller den första sessionen raden låst, som växelns avräkning gör, och den andra
# måste släppa noll rader utan att vänta (lock_timeout 1 s). Utan skip locked väntar den andra och får tidsgränsen
# (mutationen). När låset är borta släpps raden. Fixturen (ett avbrutet uppdrag och en reservation) sparas, eftersom
# sessionerna måste se den; provet körs därför sist i selftest.sh. Själva släppen rullas tillbaka.
#   PGHOST=... PGPORT=... PGUSER=postgres ZEUS_TEST_DB=... sh tests/db/reservation_las_264.sh
set -eu
DB=${ZEUS_TEST_DB:-zeus_selftest}
Q="psql -X -A -t -q -v ON_ERROR_STOP=1 -d $DB"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

ut=$($Q <<'SQL'
\o /dev/null
select set_config('request.jwt.claims', '', false);
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
\o
with t as (
  insert into agent_tasks (goal, workspace_id, status)
  select 'Låsprov 264', id, 'cancelled' from zeus_workspaces where slug = 'zeus' returning id, workspace_id
), m as (
  select z.provider, z.model
    from zeus_routing z join zeus_model_prices p on p.provider = z.provider and p.model = z.model and p.aktiv
    join zeus_providers v on v.id = z.provider and v.aktiv
   where z.klass = 'klassa' order by z.ordning limit 1
)
insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
select t.workspace_id, t.id, 'klassa', m.provider, m.model, 0.5 from t, m
returning task_id || ' ' || id;
SQL
)
TASK=${ut% *}
RAD=${ut#* }

slapp() {  # $1 extra SQL före släppet
  $Q <<SQL
begin;
\o /dev/null
select set_config('request.jwt.claims', '', true);
select set_config('zeus.reservation_264_prov', '1', true);
set local lock_timeout = '1s';
$1
\o
select zeus_reservation_slapp(array['$TASK'::uuid], now() + interval '2 hours') ->> 'slappta' as slappta \\gset
select :'slappta' || ' ' || (select status from zeus_vaxel_log where id = '$RAD');
rollback;
SQL
}

# Den första sessionen håller raden, som växelns avräkning när den skriver utfallet. Provet fortsätter när den sover
# (raden är då låst), inte efter en fast väntan; och den avbryts när den inte längre behövs (Actions-kostnad 4b).
PGAPPNAME=las264_a $Q -c "begin; select 1 from zeus_vaxel_log where id = '$RAD' for update; select pg_sleep(5); rollback;" > "$TMP/a" 2>&1 &
i=0
until [ "$($Q -c "select count(*) from pg_stat_activity where application_name = 'las264_a' and datname = current_database() and wait_event = 'PgSleep'")" = "1" ]; do
  i=$((i + 1)); if [ "$i" -gt 100 ]; then echo "låsprov 264: den första sessionen låste aldrig raden ($(cat "$TMP/a"))"; exit 1; fi
  sleep 0.05
done
fail=0
b=$(slapp "" 2>&1) || true
if [ "$b" = "0 reserverad" ]; then echo "låsprov 264: en låst rad hoppas över utan att vänta"
else echo "låsprov 264: en låst rad hoppades inte över ($b)"; fail=1; fi
# Mutationen: utan skip locked väntar släppet på låset och får tidsgränsen.
mut=$(slapp "do \$m\$ begin execute replace(pg_get_functiondef('zeus_reservation_slapp(uuid[],timestamptz)'::regprocedure),
  'for update of x skip locked', 'for update of x'); end \$m\$;" 2>&1) && mutstatus=0 || mutstatus=$?
if [ "$mutstatus" != "0" ] && printf '%s' "$mut" | grep -q 'lock timeout'; then
  echo "låsprov 264: mutationen (utan skip locked) fångas: släppet väntade på låset"
else echo "låsprov 264: mutationen (utan skip locked) fångades inte ($mut)"; fail=1; fi
# Låset behövs inte längre: den första sessionen avbryts i stället för att sova klart, och raden är då fri.
$Q -c "select pg_cancel_backend(pid) from pg_stat_activity where application_name = 'las264_a' and datname = current_database()" >/dev/null
wait || true
c=$(slapp "" 2>&1) || true
if [ "$c" = "1 osaker" ]; then echo "låsprov 264: raden släpps när låset är borta"
else echo "låsprov 264: raden släpptes inte efter låset ($c)"; fail=1; fi
exit $fail
