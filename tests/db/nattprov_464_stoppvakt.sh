#!/bin/sh
# 464. Utan argument bygger kedjans produktforslag_433.sh driftbasen och anropar detta prov.
# Med argument används bara en ny, kastbar kopia. Kräver lokala Supabase-stubbar.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
cd "$DIR/../.."
if [ "$#" = 0 ]; then exec sh "$DIR/produktforslag_433.sh"; fi
case "$1" in zeus_selftest_*) ;; *) exit 2;; esac
DB=zeus_selftest_natt464_$$
createdb -T "$1" -- "$DB"
trap 'dropdb --if-exists -- "$DB"' EXIT
sql() { psql -XqAt -v ON_ERROR_STOP=1 -d "$DB" "$@"; }
mig=supabase/migrations/464_natt_stoppvakt.sql
back=supabase/rollback/464_natt_stoppvakt.sql
check() {
  result=$(sql -c "select count(*) filter(where ok is true)||'/'||count(*) from $1()")
  echo "$1 $result (väntat $2)"
  if [ "$result" != "$2" ]; then sql -c "select * from $1() where ok is not true"; exit 1; fi
}
sql -1 -f supabase/migrations/447_baslinje_nekad.sql
sql -1 -f "$mig"
sql -v suite=zeus_selftest_natt_stoppvakt_464 -v antal=2 -v mal=zeus_selftest_incidenter_261 \
  -v fore="hashtextextended('zeus_stoppvakt', 0)" -v efter="hashtextextended('zeus_stoppvakt', 1)" -f "$DIR/p04_sjalvtest.sql"
check zeus_selftest_incidenter_261 16/16
sql -1 -f "$back"
test "$(sql -c "select to_regprocedure('public.zeus_selftest_natt_stoppvakt_464()') is null")" = t
sql <<'SQL'
do $prov$
declare pid uuid; ide uuid; wsz uuid := (select id from zeus_workspaces where slug='zeus');
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action)
    values ('Incidentprojekt', 'Fixtur för självtest 356. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 356.')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (wsz, 'Incidentprojekt', '{"problem": "Prov för 356."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                    budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 1000, 0, 0, 0, '{}'::text[], 'Prov för 356.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
perform zeus_arende_oppna(jsonb_build_object('klass','arbete','kalla','stoppad_del','signatur','stopp339:464',
 'project_id',pid,'ansvarig','claude','rubrik','Stoppad del 464','beskrivning','Öppen vid nattprovet.'));
end $prov$;
SQL
check zeus_selftest_incidenter_261 16/16
sql -1 -f "$mig"
check zeus_selftest_incidenter_261 16/16
# Synkronisera på faktiska lås, aldrig ett antaget antal sekunder.
tmp=$(mktemp -d)
trap 'dropdb --if-exists -- "$DB"; rm -rf "$tmp"' EXIT
test261() {
  PGAPPNAME=natt261 sql -c "select count(*) filter(where ok)||'/'||count(*),
    string_agg(detalj,'; ') filter(where ok is not true) from zeus_selftest_incidenter_261()"
}
wait_lock() {
  for i in $(seq 1 600); do
    if [ "$(sql -c "select exists(select from pg_locks l join pg_stat_activity a using(pid)
      where a.datname=current_database() and a.application_name='$1' and $2)")" = t ]; then return; fi
    sleep 0.05
  done
  echo "Saknat lås: $1 $2" >&2
  exit 1
}
# Stoppvakten först. Håll transaktionen öppen tills provet väntar på precis dess lås.
sql >"$tmp/vakt" 2>&1 <<'SQL' &
set application_name='vakt464';
begin;
select zeus_stoppvakt();
do $$
begin
  for i in 1..600 loop
    perform pg_stat_clear_snapshot();
    if exists (select from pg_stat_activity where datname=current_database()
               and application_name='natt261' and pg_backend_pid()=any(pg_blocking_pids(pid))) then return; end if;
    perform pg_sleep(0.05);
  end loop;
  raise exception 'ingen väntande 261';
end $$;
rollback;
SQL
vakt=$!
wait_lock vakt464 "l.locktype='advisory' and l.granted"
test261 >"$tmp/prov" 2>&1
wait "$vakt" || { cat "$tmp/vakt"; exit 1; }
grep -Fx '16/16|' "$tmp/prov"
if grep -i 'deadlock detected' "$tmp/vakt" "$tmp/prov"; then exit 1; fi

# Självtestet först. Stoppvakten måste vänta på samma lås.
test261 >"$tmp/prov" 2>&1 &
prov=$!
wait_lock natt261 "l.locktype='advisory' and l.granted"
PGAPPNAME=vakt464 sql -c 'begin; select zeus_stoppvakt(); rollback' >"$tmp/vakt" 2>&1 &
vakt=$!
wait_lock vakt464 "l.locktype='advisory' and not l.granted"
wait "$prov"
wait "$vakt"
grep -Fx '16/16|' "$tmp/prov"
if grep -i 'deadlock detected' "$tmp/vakt" "$tmp/prov"; then exit 1; fi

# Mutation: bara låset i 261 tas bort. Styr ordningen på de två raderna
# i vaktens transaktion för att deterministiskt framkalla cykeln.
sql <<'SQL'
do $$ begin
  execute replace(pg_get_functiondef('zeus_selftest_incidenter_261()'::regprocedure),
    'perform pg_advisory_xact_lock(hashtextextended(''zeus_stoppvakt'', 0));','');
end $$;
SQL
sql >"$tmp/vakt" 2>&1 <<'SQL' &
set application_name='vakt464';
begin;
select pg_advisory_xact_lock(hashtextextended('zeus_stoppvakt',0));
select id from board_projects where name='Incidentprojekt' for update;
do $$
begin
  for i in 1..1200 loop
    perform pg_stat_clear_snapshot();
    if exists (select from pg_stat_activity where datname=current_database()
               and application_name='natt261' and pg_backend_pid()=any(pg_blocking_pids(pid))) then return; end if;
    perform pg_sleep(0.05);
  end loop;
  raise exception 'ingen blockering';
end $$;
select id from zeus_arende where signatur='stopp339:464' for update;
select zeus_stoppvakt();
rollback;
SQL
vakt=$!
wait_lock vakt464 "l.mode='RowShareLock' and l.relation='board_projects'::regclass"
test261 >"$tmp/prov" 2>&1 || true
wait "$vakt" || true
grep -i 'deadlock detected' "$tmp/vakt" "$tmp/prov" || { cat "$tmp/vakt" "$tmp/prov"; exit 1; }
# Återställ den muterade källan innan den md5-skyddade återställningen.
sql <<'SQL'
do $$ begin
  execute replace(pg_get_functiondef('zeus_selftest_incidenter_261()'::regprocedure),
    E'    \n    perform set_config(''lock_timeout'', ''5s'', true);',
    E'    perform pg_advisory_xact_lock(hashtextextended(''zeus_stoppvakt'', 0));\n    perform set_config(''lock_timeout'', ''5s'', true);');
end $$;
SQL
sql -1 -f "$back"
check zeus_selftest_incidenter_261 16/16
