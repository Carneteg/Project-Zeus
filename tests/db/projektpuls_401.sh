#!/bin/sh
# 401: projektpulsen och tjänsteregistret per projekt. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar,
# inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens
# ordning (scripts/isolerat_prov.bas_ordning till 401, med 382, 384 och 386 sist, som i drift).
# 1. 401 installeras; självtestet 7/7; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/projektpuls_401.sql, två transaktioner): 26 prov (en samlad fråga med belopp och val,
#    negationer, planförslag och JSON-nycklar ger inga frågor, planens fält tjanster, ärenden per orsak utan flod,
#    pausade projekt ger inga ärenden, återanvända ärenden, ägarens svar, avstämningens knapp och tak, projektbundna
#    nycklar, lease och Vault för Vercel-miljön, stängning, negationsfiltret, frågans text), 3 kvotprov (25
#    stillastående projekt) och 10 prov för den automatiska kopplingen efter ägarens ja (också detaljer som inte är JSON).
# 3. Inga självtester som var gröna före 401 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 401 igen ger 7/7.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '401 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_bas401_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M401="$REPO/supabase/migrations/401_projekt_tjanster_puls.sql"
A401="$REPO/supabase/rollback/401_projekt_tjanster_puls.sql"
TMP=$(mktemp -d)
cleanup() {
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "401 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_projektpuls_401' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 401): print(f or '-')") >"$TMP/ordning"
for n in 253 273 376 382 384 386; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/384_*|*/386_*|*/395_*|*/399_*|*/400_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 386_baslinje_omforsok 400_g0_kedja; do
  inst "$DB" "$REPO/supabase/migrations/$n.sql" "$n gick inte att köra i basen"
done
echo "401: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")

# ---------------------------------------------------------------- 1. installation
inst "$DB" "$M401" '401 gick inte att installera'
r=$(svit "$DB" zeus_selftest_projektpuls_401); test "$r" = 7/7 || fel "självtestet: $r"
if $Q -1 -d "$DB" -f "$M401" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '401: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '401 OK: installerad, självtestet 7/7, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
PGOPTIONS="-c client_min_messages=warning" $Q -d "$DB" -f "$DIR/projektpuls_401.sql" >"$TMP/prov" 2>&1 \
  || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(grep -cE '^ +[0-9]+ \| t +\|' "$TMP/prov")" = 42 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 29/29, 3/3 och 10/10'; }
echo '401 OK: beteendet 29/29, kvoten 3/3 och den automatiska kopplingen 10/10'

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 401 och är $r efter"
done
echo '401 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A401" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A401" 'en andra återställning gick inte'
inst "$DB" "$M401" '401 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_projektpuls_401); test "$r" = 7/7 || fel "självtestet efter ny installation: $r"
echo '401 OK: återställningen ger före-lägets schema, kan köras igen, och 401 igen ger 7/7'

# S1 använder samma kastbara bas med 389 och 401. Ingen ändring av 401:s prov.
schema "$DB" >"$TMP/fore460.sql"
inst "$DB" "$REPO/supabase/migrations/460_s1.sql" '460 gick inte att installera'
test "$(svit "$DB" zeus_selftest_s1_460)" = 2/2 || fel '460: självtest'
$Q -d "$DB" -f "$REPO/tests/s1.sql" || fel '460: rollprov'
inst "$DB" "$REPO/supabase/rollback/460_s1.sql" '460 gick inte att återställa'
schema "$DB" >"$TMP/efter460.sql"
diff -q "$TMP/fore460.sql" "$TMP/efter460.sql" || fel '460: schemat efter återställning'
