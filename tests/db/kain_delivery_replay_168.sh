#!/bin/sh
# Real multi-session replay regression for migration 168.
# Runs last against the isolated CI database; it never touches production.
set -eu
DB=${ZEUS_TEST_DB:-zeus_selftest}
Q="psql -X -A -t -q -v ON_ERROR_STOP=1 -d $DB"
SERVICE='{"role":"service_role"}'
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FINNS=$($Q -c "select to_regprocedure('kain_delivery_slutfor_168(uuid,uuid,uuid,text,bigint,integer,jsonb,text,jsonb)') is not null")
if [ "$FINNS" = f ]; then
  echo "Kain replay 168: migrationen saknas; provet hoppas över"
  exit 0
fi

fail=0
fixture() {
  $Q -c "select kain_delivery_test_fixture_168('$1','$2')->>'replay_id'"
}
read_field() { $Q -c "select $2 from kain_delivery_replay where id='$1'"; }
expect_blocked() {
  replay=$1
  mode=$2
  pattern=$3
  if $Q >/dev/null 2>"$TMP/$mode.err" -c \
    "select kain_delivery_test_complete_168('$replay','$mode',null)"; then
    echo "Kain replay 168: $mode accepterades"
    fail=1
  elif grep -q "$pattern" "$TMP/$mode.err"; then
    echo "Kain replay 168: $mode stoppades fail-closed: ok"
  else
    echo "Kain replay 168: $mode stoppades av fel orsak"
    cat "$TMP/$mode.err"
    fail=1
  fi
}

# Wrong receipt hash/profile/base and cross-attempt replay must leave the same
# reservation available for one later valid completion.
MALFORMED=$(fixture malformed klar)
expect_blocked "$MALFORMED" bad_hash 'hash eller preimage'
expect_blocked "$MALFORMED" bad_profile 'profil, payload eller bas'
expect_blocked "$MALFORMED" bad_base 'profil, payload eller bas'
expect_blocked "$MALFORMED" wrong_attempt 'fel försök'
if [ "$($Q -c "select state from kain_delivery_replay where id='$MALFORMED'")" != reserved ]; then
  echo "Kain replay 168: nekade kvitton konsumerade reservationen"
  fail=1
fi

# Reservation locks the central task and budget hold before the first replay
# insert. A concurrent lifecycle mutation must make reservation fail
# immediately; once the lock is gone, the first reservation and exact retry
# remain safe and read-idempotent.
PRE=$($Q -F '|' -c "with f as (select kain_delivery_test_fixture_168('preinsert','reserverad',false) j) select j->>'token_id',j->>'job_id',j->>'task_id',j->>'vaxel_log_id',j->>'fence',j->>'attempt' from f")
IFS='|' read -r PRE_TOKEN PRE_JOB PRE_TASK PRE_LOG PRE_FENCE PRE_ATTEMPT <<EOF
$PRE
EOF
lock_task() {
  $Q >"$TMP/task-lock.out" 2>"$TMP/task-lock.err" <<SQL
begin;
select 1 from agent_tasks where id='$PRE_TASK' for update;
select pg_sleep(2);
commit;
SQL
}
lock_task &
LOCK_PID=$!
sleep 0.5
if $Q >/dev/null 2>"$TMP/task-lock-reserve.err" -c \
  "select kain_delivery_reservera_168('$PRE_TOKEN','$PRE_JOB','selftest-168',$PRE_FENCE,$PRE_ATTEMPT,repeat('a',40),repeat('b',40),repeat('c',64),'$PRE_LOG','kain-delivery-verifier-v1',repeat('d',64),'zeus-code-v1',repeat('e',64))"; then
  echo "Kain replay 168: reservation passerade parallellt tasklås"
  fail=1
elif grep -q 'could not obtain lock' "$TMP/task-lock-reserve.err"; then
  echo "Kain replay 168: parallellt taskavslut stoppade reservationen fail-closed: ok"
else
  echo "Kain replay 168: tasklåset stoppade reservationen av fel orsak"
  cat "$TMP/task-lock-reserve.err"
  fail=1
fi
wait "$LOCK_PID"
FIRST=$($Q -c "select kain_delivery_reservera_168('$PRE_TOKEN','$PRE_JOB','selftest-168',$PRE_FENCE,$PRE_ATTEMPT,repeat('a',40),repeat('b',40),repeat('c',64),'$PRE_LOG','kain-delivery-verifier-v1',repeat('d',64),'zeus-code-v1',repeat('e',64))->>'duplicate'")
PRE_REPLAY=$($Q -c "select id from kain_delivery_replay where job_id='$PRE_JOB'")
SECOND=$($Q -c "select kain_delivery_test_reserve_again_168('$PRE_REPLAY')->>'duplicate'")
if [ "$FIRST|$SECOND" = 'false|true' ]; then
  echo "Kain replay 168: första reservation och exakt retry efter centralt lås var säkra: ok"
else
  echo "Kain replay 168: reservation/retry efter centralt lås avvek ($FIRST|$SECOND)"
  fail=1
fi

# One receipt cannot move to another job even when both jobs use the same
# instance, workspace, fence number and attempt number.
CROSS_A=$(fixture crossa klar)
CROSS_B=$(fixture crossb klar)
CROSS_JOB=$($Q -c "select job_id from kain_delivery_replay where id='$CROSS_B'")
if $Q >/dev/null 2>"$TMP/cross-job.err" -c \
  "select kain_delivery_test_complete_168('$CROSS_A','valid','$CROSS_JOB')"; then
  echo "Kain replay 168: cross-job replay accepterades"
  fail=1
elif grep -q 'annat jobb, fence eller försök' "$TMP/cross-job.err"; then
  echo "Kain replay 168: cross-job replay stoppades: ok"
else
  echo "Kain replay 168: cross-job replay stoppades av fel orsak"
  cat "$TMP/cross-job.err"
  fail=1
fi

# After a replay reservation exists, the legacy completion path is closed for
# that exact job/fence/attempt.
TOKEN=$(read_field "$CROSS_B" token_id)
JOB=$(read_field "$CROSS_B" job_id)
FENCE=$(read_field "$CROSS_B" fence)
if $Q >/dev/null 2>"$TMP/bypass.err" <<SQL
select set_config('request.jwt.claims','$SERVICE',false);
select kain_slutfor('$TOKEN','$JOB','selftest-168',$FENCE,'completed','{}'::jsonb,null,0,0,0.001);
SQL
then
  echo "Kain replay 168: legacy completion bypassade replayledgern"
  fail=1
elif grep -q 'konsumera replaykvittot atomiskt' "$TMP/bypass.err"; then
  echo "Kain replay 168: legacy completion stängdes efter reservation: ok"
else
  echo "Kain replay 168: legacy completion stoppades av fel orsak"
  cat "$TMP/bypass.err"
  fail=1
fi

# A provider outcome marked osaker is not a delivery receipt. No completion,
# release or invented zero-cost result may be produced.
UNKNOWN=$(fixture unknown osaker)
expect_blocked "$UNKNOWN" valid 'effekt är okänd'
UNKNOWN_STATE=$($Q -c "select r.state||'|'||k.status||'|'||v.status from kain_delivery_replay r join kain_uppdrag k on k.id=r.job_id join zeus_vaxel_log v on v.id=r.vaxel_log_id where r.id='$UNKNOWN'")
if [ "$UNKNOWN_STATE" = 'reserved|running|osaker' ]; then
  echo "Kain replay 168: okänd effekt förblev reserverad och ospelad: ok"
else
  echo "Kain replay 168: okänd effekt ändrade tillstånd ($UNKNOWN_STATE)"
  fail=1
fi

# The delivery boundary is sticky for the whole job. Unknown or merely
# unconsumed effects must not be released, reclaimed, terminally failed, or
# detached from the central task/reservation by a legacy/GUC-spoofed path.
UNKNOWN_TOKEN=$(read_field "$UNKNOWN" token_id)
UNKNOWN_JOB=$(read_field "$UNKNOWN" job_id)
UNKNOWN_TASK=$(read_field "$UNKNOWN" task_id)
UNKNOWN_FENCE=$(read_field "$UNKNOWN" fence)
if $Q >/dev/null 2>"$TMP/unknown-release.err" <<SQL
select set_config('request.jwt.claims','$SERVICE',false);
select kain_frigor('$UNKNOWN_TOKEN','$UNKNOWN_JOB','selftest-168',$UNKNOWN_FENCE,'retry',0);
SQL
then
  echo "Kain replay 168: okänd leverans kunde frisläppas"
  fail=1
elif grep -Eq 'får inte byta lease|måste stämmas av' "$TMP/unknown-release.err"; then
  echo "Kain replay 168: release efter okänd effekt nekades: ok"
else
  echo "Kain replay 168: release stoppades av fel orsak"
  cat "$TMP/unknown-release.err"
  fail=1
fi
if $Q >/dev/null 2>"$TMP/unknown-failed.err" <<SQL
select set_config('request.jwt.claims','$SERVICE',false);
select set_config('zeus.kain_delivery_fn','1',false);
select kain_slutfor('$UNKNOWN_TOKEN','$UNKNOWN_JOB','selftest-168',$UNKNOWN_FENCE,'failed',null,'legacy',0,0,0);
SQL
then
  echo "Kain replay 168: legacy failed avräknade okänd leverans"
  fail=1
elif grep -q 'måste stämmas av' "$TMP/unknown-failed.err"; then
  echo "Kain replay 168: legacy failed och GUC-spoof nekades: ok"
else
  echo "Kain replay 168: legacy failed stoppades av fel orsak"
  cat "$TMP/unknown-failed.err"
  fail=1
fi
if $Q >/dev/null 2>"$TMP/unknown-task.err" <<SQL
select set_config('zeus.uppdrag_fn','1',false);
update agent_tasks set status='failed',cost_sek=0 where id='$UNKNOWN_TASK';
SQL
then
  echo "Kain replay 168: centralt uppdrag kunde ändras förbi replayledgern"
  fail=1
elif grep -q 'centrala uppdrag' "$TMP/unknown-task.err"; then
  echo "Kain replay 168: central task-bypass nekades: ok"
else
  echo "Kain replay 168: central task-bypass stoppades av fel orsak"
  cat "$TMP/unknown-task.err"
  fail=1
fi
if $Q >/dev/null 2>"$TMP/unknown-reservation.err" <<SQL
select set_config('zeus.reservation_fn','1',false);
update zeus_uppdrag_reservation set status='frislappt' where task_id='$UNKNOWN_TASK';
SQL
then
  echo "Kain replay 168: central reservation kunde frisläppas"
  fail=1
elif grep -q 'budgetreservation hålls' "$TMP/unknown-reservation.err"; then
  echo "Kain replay 168: reservationsbypass nekades: ok"
else
  echo "Kain replay 168: reservationsbypass stoppades av fel orsak"
  cat "$TMP/unknown-reservation.err"
  fail=1
fi
$Q -c "update kain_uppdrag set lease_until=clock_timestamp()-interval '1 second' where id='$UNKNOWN_JOB'"
if $Q >/dev/null 2>"$TMP/unknown-reclaim.err" <<SQL
select set_config('request.jwt.claims','$SERVICE',false);
select id from kain_claim('$UNKNOWN_TOKEN','selftest-reclaim',300);
SQL
then
  echo "Kain replay 168: utgången lease kunde skapa nytt fence/attempt"
  fail=1
elif grep -q 'får inte byta lease, försök eller bindning' "$TMP/unknown-reclaim.err"; then
  echo "Kain replay 168: reclaim efter okänd effekt nekades: ok"
else
  echo "Kain replay 168: reclaim stoppades av fel orsak"
  cat "$TMP/unknown-reclaim.err"
  fail=1
fi
# Keep the intentionally unresolved fixture leased so later FIFO claims test
# their own jobs rather than repeatedly selecting this blocked candidate.
$Q -c "update kain_uppdrag set lease_until=clock_timestamp()+interval '300 seconds' where id='$UNKNOWN_JOB'"

# Two real sessions race for the same row. The first transaction keeps the
# row lock while sleeping; the second must wake only to see it consumed.
RACE=$(fixture race klar)
complete_race() {
  if $Q >"$TMP/race.$1.out" 2>"$TMP/race.$1.err" <<SQL
begin;
select kain_delivery_test_complete_168('$RACE','valid',null)->>'status';
select pg_sleep($2);
commit;
SQL
  then echo ok >"$TMP/race.$1.result"; else echo blocked >"$TMP/race.$1.result"; fi
}
complete_race a 2 &
sleep 0.5
complete_race b 0 &
wait
OK=$(cat "$TMP"/race.*.result | grep -c '^ok$' || true)
BLOCKED=$(cat "$TMP"/race.*.result | grep -c '^blocked$' || true)
if [ "$OK" = 1 ] && [ "$BLOCKED" = 1 ] && grep -Eq 'redan completed|redan konsumerat' "$TMP"/race.*.err; then
  echo "Kain replay 168: två sessioner gav exakt en konsumtion: ok"
else
  echo "Kain replay 168: samtidighetsresultat fel ($OK lyckad, $BLOCKED blockerad)"
  cat "$TMP"/race.*.err 2>/dev/null || true
  fail=1
fi

# Lost ACK recovery is read-only: status reports the committed receipt, while
# retrying completion is denied and cannot add another audit completion.
RACE_TOKEN=$(read_field "$RACE" token_id)
STATUS=$($Q <<SQL
with role_set as materialized (
  select set_config('request.jwt.claims','$SERVICE',false)
)
select (kain_delivery_status_168('$RACE_TOKEN','$RACE')->>'state')||'|'||
       (kain_delivery_status_168('$RACE_TOKEN','$RACE')->>'receipt_sha256' is not null)
  from role_set;
SQL
)
if [ "$STATUS" != 'completed|true' ]; then
  echo "Kain replay 168: lost-ACK-status gav $STATUS"
  fail=1
elif $Q >/dev/null 2>"$TMP/repeat.err" -c \
  "select kain_delivery_test_complete_168('$RACE','valid',null)"; then
  echo "Kain replay 168: upprepad konsumtion accepterades"
  fail=1
elif grep -Eq 'redan completed|redan konsumerat' "$TMP/repeat.err"; then
  echo "Kain replay 168: lost ACK kunde läsas men inte återspelas: ok"
else
  echo "Kain replay 168: upprepad konsumtion stoppades av fel orsak"
  cat "$TMP/repeat.err"
  fail=1
fi
ACCOUNTING=$($Q -c "select t.cost_sek=0 and v.kostnad_sek=0.0080 from kain_delivery_replay r join agent_tasks t on t.id=r.task_id join zeus_vaxel_log v on v.id=r.vaxel_log_id where r.id='$RACE'")
if [ "$ACCOUNTING" = t ]; then
  echo "Kain replay 168: faktisk kostnad bokfördes en gång i Växeln: ok"
else
  echo "Kain replay 168: kostnaden dubblerades eller saknades"
  fail=1
fi

# The audit is append-only and its global chain links every row. It is evidence,
# never the gate that authorized the completion above.
CHAIN_BAD=$($Q -c "with x as (select id,previous_hash,lag(entry_hash) over(order by id) prev from kain_delivery_replay_audit) select count(*) from x where previous_hash<>coalesce(prev,repeat('0',64))")
EVENTS=$($Q -c "select string_agg(event,',' order by id) from kain_delivery_replay_audit where replay_id='$RACE'")
if [ "$CHAIN_BAD" = 0 ] && [ "$EVENTS" = 'reserved,completed' ]; then
  echo "Kain replay 168: auditkedjan är sammanhängande och exakt-en terminal: ok"
else
  echo "Kain replay 168: auditkedjan avvek ($CHAIN_BAD, $EVENTS)"
  fail=1
fi
if $Q >/dev/null 2>"$TMP/audit-update.err" -c \
  "update kain_delivery_replay_audit set event='reserved' where replay_id='$RACE'"; then
  echo "Kain replay 168: append-only-audit gick att uppdatera"
  fail=1
elif grep -q 'append-only' "$TMP/audit-update.err"; then
  echo "Kain replay 168: audit UPDATE nekades: ok"
else
  echo "Kain replay 168: audit UPDATE nekades av fel orsak"
  cat "$TMP/audit-update.err"
  fail=1
fi

exit $fail
