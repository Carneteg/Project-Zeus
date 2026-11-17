#!/bin/sh
# 325: robusta självtester. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas (mall), $2 303:s migration (kedjan har 303 bara i kastbara kopior; drift har den).
# Kedjan: 303 som i drift; de tolv funktionerna har exakt driftens md5(pg_get_functiondef); en okänd källa och en ändrad
# ACL stoppar 325 och återställningen innan något ändras; driftläget från 2026-11-16 (tests/db/
# robusta_sjalvtester_325_driftlage.sql) gör femton sviter röda med driftens funktioner; 325 två gånger ger 325:s md5 och
# alla femton gröna; en app-roll som får radera i zeus_mandat gör beslutsrouting_253 röd (test 16); återställningen ger
# driftens md5 och samma röda; återställningen igen ändrar ingenting; 325 igen ger gröna sviter.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
M303=${2:-}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '325 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_robust325_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M325="$REPO/supabase/migrations/325_robusta_sjalvtester.sql"
A325="$REPO/supabase/rollback/325_robusta_sjalvtester.sql"
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$DB" || true; dropdb --if-exists -- "${DB}_x" || true; rm -rf "$TMP"; }
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "325 FEL: $1" >&2; exit 1; }
createdb --template="$BASE" -- "$DB"
if [ -n "$M303" ]; then $Q -d "$DB" -f "$M303" >/dev/null 2>&1 || fel '303 gick inte att köra i kopian'; fi

# Driftens md5 (läst med SELECT i zxxxmxrhvhxpvgqebqhb 2026-11-16) och 325:s, i namnordning.
FORE='zeus_fore261_selftest_beslutsrouting_253:1d8825c7d694a60cc5780e37cc2dae35 zeus_gr_test_anrop:2a548d55e298a451bff99adbc350627b zeus_selftest_agentaktivitet_221:652bd3922b78b7148c2807473823a9b6 zeus_selftest_beteende_262:3dbb4bec18daf5a33cbdbac1d536bb04 zeus_selftest_budget:b469af3bc5b82426dbf6cf1abc2b17cf zeus_selftest_incidenter_261:6dc475ce5c8661bfa6d9230b65573aba zeus_selftest_inga_smatak_252:0b7336c51a12fcdaa5cd7e3f7075f761 zeus_selftest_mistral:0a484f660183c11e850f90b5c45c2ed7 zeus_selftest_modellval_anropbar:7e379cacb99dc61989135e8dca496e7e zeus_selftest_modellval_uppgift:d75fe8b07c1b88820078f99e6728724d zeus_selftest_reservation_264:f4e6156d2226a482a0541b206eefa708 zeus_selftest_styrkontrakt:a373ccb4c1c0b61027ed06ad7441882f'
EFTER='zeus_fore261_selftest_beslutsrouting_253:88d7fd091adb8c7ffc2b64a4e3c260c3 zeus_gr_test_anrop:0422c0cdc8019b77b9b7d4404a691826 zeus_selftest_agentaktivitet_221:829a141001b40f68a7cda007d6b073ab zeus_selftest_beteende_262:b3dfc70500cb662bff97b41dafee673f zeus_selftest_budget:830acc72b051f7a2d2d70c33f11329e6 zeus_selftest_incidenter_261:e9c7dd8e6f4b6b1ebdb9fac4326bdacb zeus_selftest_inga_smatak_252:6f0ff1c4c1f6e6c975ac292eba3fa763 zeus_selftest_mistral:14f8a16af8379a6e540f6b4c0bb19b10 zeus_selftest_modellval_anropbar:51ba0630bff515e4a733f4d7db7b6325 zeus_selftest_modellval_uppgift:1ef1b060efb1240328e3abadb282ef25 zeus_selftest_reservation_264:79e6336fae364e1b742142638fadd36e zeus_selftest_styrkontrakt:3d6f6c93b921a5c96eb712f38018e35d'
lage() { $Q -At -d "$1" -c "select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ' ' order by p.proname)
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in
  ('zeus_gr_test_anrop', 'zeus_selftest_inga_smatak_252', 'zeus_selftest_budget', 'zeus_selftest_modellval_uppgift',
   'zeus_selftest_modellval_anropbar', 'zeus_selftest_agentaktivitet_221', 'zeus_fore261_selftest_beslutsrouting_253',
   'zeus_selftest_incidenter_261', 'zeus_selftest_beteende_262', 'zeus_selftest_reservation_264',
   'zeus_selftest_styrkontrakt', 'zeus_selftest_mistral')"; }
acl() { $Q -At -d "$1" -c "select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || pg_get_userbyid(p.proowner) || p.prosecdef || p.proconfig::text, ' ' order by p.proname)
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in
  ('zeus_gr_test_anrop', 'zeus_selftest_inga_smatak_252', 'zeus_selftest_budget', 'zeus_selftest_modellval_uppgift',
   'zeus_selftest_modellval_anropbar', 'zeus_selftest_agentaktivitet_221', 'zeus_fore261_selftest_beslutsrouting_253',
   'zeus_selftest_incidenter_261', 'zeus_selftest_beteende_262', 'zeus_selftest_reservation_264',
   'zeus_selftest_styrkontrakt', 'zeus_selftest_mistral')"; }
SVITER='granskning inga_smatak_252 projekt_tillagg projektbygge budget modellval_uppgift modellval_anropbar agentaktivitet_221 beslutsrouting_253 incidenter_261 utredning_till_beslut_269 beteende_262 reservation_264 styrkontrakt mistral'
# Sviterna som inte är helt gröna, med namn.
roda() {
  for s in $SVITER; do
    r=$($Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_$s()" 2>/dev/null) || r=fel
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}

# 1. Kedjan med 303 har exakt driftens källor.
test "$(lage "$DB")" = "$FORE" || fel "kedjans källor är inte driftens: $(lage "$DB")"
ACL0=$(acl "$DB")
echo '325 OK: kedjan med 303 har driftens tolv källor'

# 2. En okänd källa eller en ändrad ACL stoppar 325 innan något ändras.
okand() {  # $1 ändring, $2 fil, $3 väntad text
  createdb --template="$DB" -- "${DB}_x"
  $Q -d "${DB}_x" -c "$1" >/dev/null
  fore=$(lage "${DB}_x")
  if $Q -d "${DB}_x" -f "$2" >"$TMP/okand" 2>&1; then fel "en okänd källa stoppade inte $(basename "$2")"; fi
  grep -q "$3" "$TMP/okand" || fel "fel stopp: $(grep ERROR "$TMP/okand" | head -1)"
  test "$(lage "${DB}_x")" = "$fore" || fel 'något ändrades före stoppet'
  dropdb -- "${DB}_x"
}
okand "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_budget()'::regprocedure), 'msg text;', 'msg text; '); end \$m\$" "$M325" 'okänd källa för zeus_selftest_budget()'
okand "grant execute on function zeus_gr_test_anrop(uuid,text,integer) to service_role" "$M325" 'oväntad ägare, ACL'
okand "alter function zeus_selftest_incidenter_261() owner to authenticated" "$M325" 'oväntad ägare, ACL'
echo '325 OK: okänd källa, ändrad ACL och ändrad ägare stoppar 325 innan något ändras (3/3)'

# 3. Driftläget: femton sviter röda med driftens funktioner.
d=$($Q -At -d "$DB" -f "$DIR/robusta_sjalvtester_325_driftlage.sql")
case "$d" in driftlage:7:*:822:1:mistral) ;; *) fel "driftläget lades inte: $d" ;; esac
R0=$(roda "$DB")
test "$R0" = "granskning inga_smatak_252 projekt_tillagg projektbygge budget modellval_uppgift modellval_anropbar agentaktivitet_221 beslutsrouting_253 incidenter_261 utredning_till_beslut_269 beteende_262 reservation_264 styrkontrakt mistral " \
  || fel "driftläget gav inte de femton röda: $R0"
echo "325 OK: driftläget gör femton sviter röda med driftens funktioner"

# 4. 325 två gånger: 325:s källor, samma ACL, ägare och security, alla gröna.
$Q -d "$DB" -f "$M325" >/dev/null
$Q -d "$DB" -f "$M325" >/dev/null
test "$(lage "$DB")" = "$EFTER" || fel "325 gav fel källor: $(lage "$DB")"
test "$(acl "$DB")" = "$ACL0" || fel 'ACL, ägare eller security ändrades'
R1=$(roda "$DB")
test -z "$R1" || fel "röda efter 325 i driftläget: $R1"
echo '325 OK: 325 två gånger, samma rättigheter, alla femton sviter gröna i driftläget'

# 5. Mutation: test 16 i beslutsrouting_253 ser fortfarande en app-roll som får radera.
m=$($Q -At -d "$DB" -c "begin" -c "grant delete on zeus_mandat to anon" \
     -c "select count(*) filter (where ok is not true) from zeus_selftest_beslutsrouting_253()" -c "rollback" 2>/dev/null)
test "$m" = 1 || fel "test 16 såg inte radering för anon ($m)"
m=$($Q -At -d "$DB" -c "begin" -c "grant truncate on zeus_arende to authenticated" \
     -c "select count(*) filter (where ok is not true) from zeus_selftest_beslutsrouting_253()" -c "rollback" 2>/dev/null)
test "$m" = 1 || fel "test 16 såg inte tömning för authenticated ($m)"
echo '325 OK: mutationer, radering och tömning för en app-roll, fångas av test 16 (2/2)'

# 6. Återställningen: driftens källor och samma röda; en andra gång ändrar ingenting; en okänd källa stoppar den.
okand "do \$m\$ begin execute replace(pg_get_functiondef('zeus_gr_test_anrop(uuid,text,integer)'::regprocedure), 'pr zeus_model_prices;', 'pr zeus_model_prices; '); end \$m\$" "$A325" 'okänd källa för zeus_gr_test_anrop'
$Q -d "$DB" -f "$A325" >/dev/null
test "$(lage "$DB")" = "$FORE" || fel "återställningen gav fel källor: $(lage "$DB")"
test "$(acl "$DB")" = "$ACL0" || fel 'återställningen ändrade ACL, ägare eller security'
R2=$(roda "$DB")
test "$R2" = "$R0" || fel "efter återställningen: $R2"
$Q -d "$DB" -f "$A325" >/dev/null
test "$(lage "$DB")" = "$FORE" || fel 'en andra återställning ändrade källorna'
echo '325 OK: återställningen ger driftens källor och samma röda, en andra gång ingenting, en okänd källa stoppar den'

# 7. 325 igen.
$Q -d "$DB" -f "$M325" >/dev/null
test "$(lage "$DB")" = "$EFTER" || fel '325 efter återställningen gav fel källor'
R3=$(roda "$DB")
test -z "$R3" || fel "röda efter 325 igen: $R3"
echo '325 OK: 325 efter återställningen, alla femton gröna igen'
echo 'antal 7'
