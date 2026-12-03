#!/bin/sh
# 398: projektpulsen och tjänsteregistret per projekt. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar,
# inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens
# ordning (scripts/isolerat_prov.bas_ordning till 398, med 382, 384 och 386 sist, som i drift).
# 1. 398 installeras; självtestet 7/7; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/projektpuls_398.sql, i en transaktion): 21 prov (frågor med belopp och val, ärenden per orsak
#    utan flod, återanvända ärenden, ägarens svar, avstämningens knapp, lease och Vault för Vercel-miljön, stängning).
# 3. Inga självtester som var gröna före 398 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 398 igen ger 7/7.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '398 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_bas398_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M398="$REPO/supabase/migrations/398_projekt_tjanster_puls.sql"
A398="$REPO/supabase/rollback/398_projekt_tjanster_puls.sql"
TMP=$(mktemp -d)
cleanup() {
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "398 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_projektpuls_398' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 398): print(f or '-')") >"$TMP/ordning"
for n in 253 273 376 382 384 386; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/384_*|*/386_*|*/395_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 386_baslinje_omforsok; do
  inst "$DB" "$REPO/supabase/migrations/$n.sql" "$n gick inte att köra i basen"
done
echo "398: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")

# ---------------------------------------------------------------- 1. installation
inst "$DB" "$M398" '398 gick inte att installera'
r=$(svit "$DB" zeus_selftest_projektpuls_398); test "$r" = 7/7 || fel "självtestet: $r"
if $Q -1 -d "$DB" -f "$M398" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '398: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '398 OK: installerad, självtestet 7/7, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
PGOPTIONS="-c client_min_messages=warning" $Q -d "$DB" -f "$DIR/projektpuls_398.sql" >"$TMP/prov" 2>&1 \
  || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(grep -cE '^ +[0-9]+ \| t +\|' "$TMP/prov")" = 21 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 21/21'; }
echo '398 OK: beteendet 21/21'

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 398 och är $r efter"
done
echo '398 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A398" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A398" 'en andra återställning gick inte'
inst "$DB" "$M398" '398 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_projektpuls_398); test "$r" = 7/7 || fel "självtestet efter ny installation: $r"
echo '398 OK: återställningen ger före-lägets schema, kan köras igen, och 398 igen ger 7/7'
