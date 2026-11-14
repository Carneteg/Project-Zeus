#!/bin/sh
# 312: låsordningen i zeus_projekt_paus_slutfor, prövad med två samtidiga sessioner (Qodo på #802), vilket ett
# självtest i en enda session inte kan. Körs från tests/db/selftest.sh i en kastbar kopia, eller för sig:
#   ZEUS_TEST_DB=<kopia> PGHOST=... PGPORT=... PGUSER=postgres sh tests/db/paus_lasordning_312.sh [ok|las]
# Raderna skrivs i databasen (en fixtur som committas), så kör bara mot en kopia.
#
# Ett projekt pausar med 210 (läget pausar) medan dess sista uppdrag körs.
#   Session A (ägaren) låser projektets rad i board_projects, som zeus_projekt_pausa gör först, och håller
#   transaktionen öppen.
#   Session B gör det sista uppdraget klart, så att triggern zeus_projekt_paus_folj anropar zeus_projekt_paus_slutfor.
#   B ska vänta på A. Provet ser efter om B under väntan håller pausraden (låst med nowait från en tredje session).
#   Sedan pausar A med zeus_projekt_pausa och committar.
# Väntat "ok" (312): B väntar på projektets rad utan att hålla pausraden, A pausar, B blir klar, ingen deadlock.
# Väntat "las" (210:s version): B håller pausraden medan den väntar, och A:s paus eller B:s slutförande avbryts
# med deadlock detected. Utfallet skrivs som en rad "låsordning 312 (<väntat>): ...".
set -eu
# Felmeddelandena (deadlock detected, could not obtain lock) läses som text: samma språk oavsett locale.
export LC_ALL=C
PGOPTIONS="${PGOPTIONS:-} -c lc_messages=C"
export PGOPTIONS
DB=${ZEUS_TEST_DB:-zeus_selftest}
VANTAT=${1:-ok}
Q="psql -X -A -t -q -v ON_ERROR_STOP=1 -d $DB"
OWNER='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}'
TMP=$(mktemp -d)
pid_a=""; pid_b=""
stada() {
  if [ -n "$pid_a" ]; then kill "$pid_a" 2>/dev/null || true; fi
  if [ -n "$pid_b" ]; then kill "$pid_b" 2>/dev/null || true; fi
  rm -rf "$TMP"
}
trap 'exit 1' INT TERM
trap stada EXIT
fel() { echo "låsordning 312 ($VANTAT): $1" >&2; exit 1; }

# Fixturen: ett projekt med mandat, ett uppdrag som körs och ägarens paus vid säkert checkpoint (läget pausar).
fix=$($Q <<SQL | tail -n 1
select set_config('request.jwt.claims', '$OWNER', false);
select set_config('zeus.ide_fn', '1', false);
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
with bp as (
  insert into board_projects (name, thesis, status, phase, next_action)
  values ('Prov 312', 'Fixtur för samtidighetsprovet 312.', 'aktiv', 'Bygge', 'Prov för 312.') returning id
), ide as (
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  select (select id from zeus_workspaces where slug = 'zeus'), 'Prov 312', '{"problem": "Prov för 312."}'::jsonb, 'import', 'godkand', bp.id
    from bp returning id, project_id
)
insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
select project_id, id, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 312.', 'import' from ide;
select set_config('zeus.ide_fn', '', false);
select set_config('zeus.projekt_fn', '1', false);
insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
select 'Prov 312: ett uppdrag som körs', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 1, b.id, 'marknad', 'running'
  from board_projects b where b.name = 'Prov 312' order by b.created_at desc limit 1;
select set_config('zeus.projekt_fn', '', false);
select b.id || ' ' || t.id || ' ' || (zeus_projekt_pausa_checkpoint(b.id, 'Prov 312: vila medan uppdraget blir klart.') ->> 'lage')
  from board_projects b join agent_tasks t on t.projekt_id = b.id where b.name = 'Prov 312' order by b.created_at desc limit 1;
SQL
)
P=${fix%% *}; rest=${fix#* }; T=${rest%% *}; L=${rest#* }
if [ "$L" != "pausar" ]; then fel "fixturen gav läget $L, väntat pausar ($fix)"; fi

lage() {
  $Q -c "select b.status || '/' || b.phase || '/' || coalesce(z.lage, '-') || '/' || t.status
                || '/fel=' || (select count(*) from agent_events e where e.event_type = 'projekt_paus_fel' and e.data ->> 'project_id' = '$P')
           from board_projects b left join zeus_projekt_paus z on z.project_id = b.id join agent_tasks t on t.id = '$T'
          where b.id = '$P'"
}
narvaro() {  # $1 application_name, $2 extra villkor
  $Q -c "select count(*) from pg_stat_activity s where s.application_name = '$1' and s.datname = current_database() and $2"
}
start=$(date +%s)

# Session A: ägaren låser projektets rad och håller transaktionen öppen.
mkfifo "$TMP/a"
PGAPPNAME=prov312_a PGOPTIONS="$PGOPTIONS -c statement_timeout=20000" psql -X -A -t -q -v ON_ERROR_STOP=1 -d "$DB" <"$TMP/a" >"$TMP/a.ut" 2>&1 &
pid_a=$!
exec 3>"$TMP/a"
cat >&3 <<SQL
begin;
select set_config('request.jwt.claims', '$OWNER', true);
select 'a_last:' || count(*) from (select 1 from board_projects where id = '$P' for update) x;
SQL
i=0
until [ "$(narvaro prov312_a "s.state = 'idle in transaction' and s.query like '%for update) x;%'")" = "1" ]; do
  i=$((i + 1)); if [ "$i" -gt 40 ]; then fel "session A låste inte projektets rad: $(cat "$TMP/a.ut")"; fi
  sleep 0.25
done

# Session B: det sista uppdraget blir klart. Kort deadlock_timeout, så att B:s egen kontroll är gjord innan A väntar.
PGAPPNAME=prov312_b PGOPTIONS="$PGOPTIONS -c statement_timeout=20000 -c deadlock_timeout=100ms" \
  psql -X -A -t -q -v ON_ERROR_STOP=1 -d "$DB" -c "update agent_tasks set status = 'completed', result = 'Prov 312: klart.' where id = '$T' returning 'b_klar'" \
  >"$TMP/b.ut" 2>&1 &
pid_b=$!
i=0
until [ "$(narvaro prov312_b "exists (select 1 from pg_locks l where l.pid = s.pid and not l.granted)")" = "1" ]; do
  i=$((i + 1)); if [ "$i" -gt 40 ]; then fel "session B väntade aldrig på A: $(cat "$TMP/b.ut")"; fi
  sleep 0.25
done
sleep 0.3

# Håller B pausraden medan den väntar på projektets rad? (fel ordning: 210)
if $Q -c "begin; select 1 from zeus_projekt_paus where project_id = '$P' for update nowait; rollback;" >/dev/null 2>"$TMP/c.ut"; then
  ordning=fri
elif grep -q 'could not obtain lock' "$TMP/c.ut"; then
  ordning=last
else
  fel "kontrollen av pausraden föll: $(cat "$TMP/c.ut")"
fi

# A pausar med zeus_projekt_pausa (081/307) och committar.
printf "select 'a_paus:' || (zeus_projekt_pausa('%s', true) ->> 'status');\ncommit;\n" "$P" >&3
exec 3>&-
a_rc=0; wait "$pid_a" || a_rc=$?; pid_a=""
b_rc=0; wait "$pid_b" || b_rc=$?; pid_b=""
tid=$(( $(date +%s) - start ))
slut=$(lage)
dead=$(cat "$TMP/a.ut" "$TMP/b.ut" | grep -c 'deadlock detected' || true)
dead_ev=$($Q -c "select count(*) from agent_events e where e.event_type = 'projekt_paus_fel' and e.data ->> 'project_id' = '$P' and e.data ->> 'fel' like '%deadlock%'")
sammanfattning="pausraden under väntan: $ordning, A: $( [ "$a_rc" = 0 ] && grep -o 'a_paus:[a-z]*' "$TMP/a.ut" || echo "fel ($(grep -o 'ERROR: .*' "$TMP/a.ut" | head -n 1))"), B: $( [ "$b_rc" = 0 ] && grep -o 'b_klar' "$TMP/b.ut" || echo fel), deadlock: $((dead + dead_ev)), slutläge $slut, ${tid}s"

case "$VANTAT" in
  ok)
    if [ "$ordning" = fri ] && [ "$a_rc" = 0 ] && grep -qx 'a_paus:pausad' "$TMP/a.ut" && [ "$b_rc" = 0 ] && grep -qx 'b_klar' "$TMP/b.ut" \
       && [ "$((dead + dead_ev))" = 0 ] && [ "$slut" = "pausad/Pausat/pausad/completed/fel=0" ]; then
      echo "låsordning 312 (ok): B väntade och blev klar, ingen deadlock; $sammanfattning"
    else
      fel "$sammanfattning; A: $(cat "$TMP/a.ut"); B: $(cat "$TMP/b.ut")"
    fi ;;
  las)
    if [ "$ordning" = last ] && [ "$((dead + dead_ev))" -ge 1 ]; then
      echo "låsordning 312 (las): fel ordning och deadlock som väntat utan 312; $sammanfattning"
    else
      fel "provet visade inte felet utan 312: $sammanfattning; A: $(cat "$TMP/a.ut"); B: $(cat "$TMP/b.ut")"
    fi ;;
  *) fel "okänt väntat utfall $VANTAT (ok eller las)" ;;
esac
