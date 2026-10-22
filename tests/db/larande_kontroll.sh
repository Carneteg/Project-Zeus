#!/bin/sh
# Prövar 146:s gemensamma tak med två samtidiga sessioner, vilket självtestet i en enda session inte
# kan (C1 §13: högst ett lyckas, och förbrukat plus reserverat blir högst taket). Körs efter
# selftest.sh mot samma testdatabas:
#   PGHOST=... PGPORT=... PGUSER=postgres sh tests/db/larande_kontroll.sh
# 1. Två direkta uppdrag claimas samtidigt om det sista utrymmet: exakt en reservation.
# 2. Ett köp och en claim tävlar om det sista utrymmet: exakt en lyckas.
# Raderna skrivs bara i testdatabasen; taket återställs till 500 kr efteråt.
set -eu
DB=${ZEUS_TEST_DB:-zeus_selftest}
Q="psql -X -A -t -q -v ON_ERROR_STOP=1 -d $DB"
OWNER='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}'
# Före 146 finns inget gemensamt tak att pröva: provet hoppas över med ett tydligt besked, så att
# CI-steget kan vara obligatoriskt redan innan 146 är sammanslagen (C2 R2, #155).
# Tilldelningen avbryter skriptet (set -e) om databasen inte nås; bara ett svar "f" hoppar över.
FINNS=$($Q -c "select to_regprocedure('zeus_budget_globalt_prova(numeric)') is not null")
if [ "$FINNS" = f ]; then
  echo "samtidighet 146: migration 146 finns inte i testdatabasen; provet hoppas över"
  exit 0
fi
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"; $Q -c "update zeus_installningar set varde = '"'"'500'"'"' where nyckel = '"'"'budget.manadstak_totalt_sek'"'"'" >/dev/null 2>&1 || true' EXIT

W=$($Q -c "insert into agent_workers (name) values ('samtidighet-146') returning id")
WS=$($Q -c "select id from zeus_workspaces where slug = 'projekt'")
uppdrag() {  # skapar ett direkt uppdrag med budget $1 och skriver dess id
  $Q <<SQL | tail -n 1
select set_config('zeus.direkt_fn', '1', false), set_config('request.jwt.claims', '$OWNER', false);
insert into agent_tasks (goal, workspace_id, budget_sek, kostnadsvag)
values ('samtidighet 146', '$WS', $1, 'direkt') returning id;
SQL
}
utrymme() {  # sätter taket så att exakt $1 kr finns kvar under det (heltal, en fyllnadsreservation tar resten)
  $Q <<SQL >/dev/null
update zeus_installningar set varde = to_jsonb(ceil(zeus_budget_global_total()) + $1) where nyckel = 'budget.manadstak_totalt_sek';
SQL
}
claim() {  # $1 uppdrag, $2 sekunder att hålla transaktionen öppen; skriver ok eller nej
  if $Q >/dev/null 2>"$TMP/fel.$1" <<SQL
begin;
update agent_tasks set status = 'claimed', claimed_by = '$W' where id = '$1';
select pg_sleep($2);
commit;
SQL
  then echo ok; else echo nej; fi
}
kop() {  # ett godkänt köp på $1 kr som håller transaktionen i $2 sekunder
  if $Q >/dev/null 2>"$TMP/fel.kop" <<SQL
begin;
select set_config('request.jwt.claims', '$OWNER', true);
insert into board_ledger (kind, amount_sek, purpose, status) values ('köp', $1, 'samtidighet 146', 'godkänd');
select pg_sleep($2);
commit;
SQL
  then echo ok; else echo nej; fi
}

fail=0

# 1. 100 kr kvar, två uppdrag på 60 kr: den första håller låset, den andra väntar och nekas.
utrymme 100
T1=$(uppdrag 60); T2=$(uppdrag 60)
claim "$T1" 2 > "$TMP/a" &
sleep 0.5
claim "$T2" 0 > "$TMP/b" &
wait
N=$($Q -c "select count(*) from zeus_uppdrag_reservation where task_id in ('$T1', '$T2')")
OVER=$($Q -c "select zeus_budget_global_total() > zeus_budget_globalt_tak()")
if [ "$(cat "$TMP/a")$(cat "$TMP/b")" = "oknej" ] && [ "$N" = 1 ] && [ "$OVER" = f ]; then
  echo "samtidighet 146: två claims om det sista utrymmet ger en reservation: ok"
else
  echo "samtidighet 146: två claims gav $(cat "$TMP/a")/$(cat "$TMP/b"), $N reservationer, över taket: $OVER"
  cat "$TMP/fel.$T2" 2>/dev/null || true
  fail=1
fi
if ! grep -q 'gemensamt månadstak' "$TMP/fel.$T2" 2>/dev/null; then
  echo "samtidighet 146: den andra claimen nekades inte av det gemensamma taket"; fail=1
fi

# 2. 100 kr kvar, ett köp på 60 kr och en claim på 60 kr: exakt en lyckas.
utrymme 100
T3=$(uppdrag 60)
kop 60 2 > "$TMP/c" &
sleep 0.5
claim "$T3" 0 > "$TMP/d" &
wait
OVER=$($Q -c "select zeus_budget_global_total() > zeus_budget_globalt_tak()")
if [ "$(cat "$TMP/c")$(cat "$TMP/d")" = "oknej" ] && [ "$OVER" = f ]; then
  echo "samtidighet 146: köp och claim om det sista utrymmet ger ett ja: ok"
else
  echo "samtidighet 146: köp och claim gav $(cat "$TMP/c")/$(cat "$TMP/d"), över taket: $OVER"
  cat "$TMP/fel.$T3" "$TMP/fel.kop" 2>/dev/null || true
  fail=1
fi
exit $fail
