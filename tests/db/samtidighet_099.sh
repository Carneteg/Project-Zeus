#!/bin/sh
# Prövar 099:s lås i zeus_regel_besluta med två samtidiga sessioner, vilket
# ett självtest i en enda session inte kan. Körs efter selftest.sh mot samma
# testdatabas (lokalt och i kontrakt.yml):
#   PGHOST=... PGPORT=... PGUSER=postgres sh tests/db/samtidighet_099.sh
# 1. Taket: två samtidiga beslut mot en regel med tak 1 ger exakt ett ja.
# 2. Stängning: ett beslut som väntar på låset medan ägaren stänger regeln blir nej.
# Raderna skrivs bara i testdatabasen.
set -eu
DB=${ZEUS_TEST_DB:-zeus_selftest}
Q="psql -X -A -t -q -v ON_ERROR_STOP=1 -d $DB"
OWNER='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}'
AGENT='{"role":"service_role"}'
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Ett godkänt bygge och två regler: pytest med tak 1, npm test med tak 5.
# Regler från en tidigare körning stängs först, så att skriptet kan köras igen.
TID=$($Q -c "select zeus_gr_test_bygge(20)")
R2=$($Q <<SQL | tail -n 1
select set_config('request.jwt.claims', '$OWNER', false);
select zeus_mandatregel_stang(id) from zeus_mandatregler where aktiv and motivering like 'Samtidighet:%';
select zeus_mandatregel_spara(null, 'run_shell', array['pytest'], 1, 'Samtidighet: tak 1');
select zeus_mandatregel_spara(null, 'run_shell', array['npm test'], 5, 'Samtidighet: stängs') ->> 'regel_id';
SQL
)

besluta() {  # $1 kommando, $2 sekunder att hålla transaktionen öppen; skriver true eller false
  $Q <<SQL | grep -E '^(true|false)$'
begin;
select set_config('request.jwt.claims', '$AGENT', true);
select zeus_regel_besluta('$TID', 'run_shell', jsonb_build_object('command', '$1')) ->> 'tillat';
select pg_sleep($2);
commit;
SQL
}

fail=0

# 1. Första sessionen håller låset i två sekunder; den andra måste vänta och räkna dess ja.
besluta pytest 2 > "$TMP/a" &
sleep 0.5
besluta pytest 0 > "$TMP/b" &
wait
ja=$(cat "$TMP/a" "$TMP/b" | grep -c '^true$' || true)
if [ "$ja" = "1" ]; then echo "samtidighet: taket höll (1 ja av 2)"; else echo "samtidighet: taket höll inte ($ja ja av 2)"; fail=1; fi

# 2. Ägaren stänger regeln och håller transaktionen öppen; beslutet väntar och blir nej.
$Q > /dev/null <<SQL &
begin;
select set_config('request.jwt.claims', '$OWNER', true);
select zeus_mandatregel_stang('$R2');
select pg_sleep(2);
commit;
SQL
sleep 0.5
svar=$($Q <<SQL | tail -n 1
select set_config('request.jwt.claims', '$AGENT', false);
select zeus_regel_besluta('$TID', 'run_shell', '{"command": "npm test"}')::text;
SQL
)
wait
case "$svar" in
  *'stängdes medan beslutet väntade'*'"tillat": false'*) echo "samtidighet: en regel som stängdes under väntan gällde inte" ;;
  *) echo "samtidighet: stängningen under väntan gav $svar"; fail=1 ;;
esac
exit $fail
