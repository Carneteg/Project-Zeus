#!/bin/sh
# 439: ett nekat planförslag i en [KRITISK] planering får ett nytt försök inom 356:s tak, fast samma modellfamilj nekades
# (pantinsamlingen 2026-12-08). Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger samma driftlika bas som 409:s slutprov
# (scripts/isolerat_prov.bas_ordning till 409 med 382–405 sist som i drift) och installerar 409 där.
# 1. 439 installeras; självtestet 4/4 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/kritisk_omforsok_439.sql, en transaktion som rullas tillbaka), 5 delar: pantinsamlingens läge
#    (samma familj, omförsök via omforsok_356 med orsaken i målet), utan färskt fritt val, utan [KRITISK] som förut,
#    taket, inget ägarreserverat.
# 3. Inga självtester som var gröna före 439 blir röda (356:s, 400:s och 409:s inräknade).
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 439 igen ger 4/4.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '439 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_kritisk439_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M409="$REPO/supabase/migrations/409_planstopp_reserv.sql"
M439="$REPO/supabase/migrations/439_kritisk_plan_omforsok.sql"
A439="$REPO/supabase/rollback/439_kritisk_plan_omforsok.sql"
TMP=$(mktemp -d)
cleanup() {
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "439 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from zeus_arende) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_vaxel_log) || ':' || (select count(*) from zeus_agarbeslut)"; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_kritisk_omforsok_439' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas (som 409:s slutprov) med 409
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 409): print(f or '-')") >"$TMP/ordning"
while read -r f; do
  case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/395_*|*/399_*|*/400_*|*/401_*|*/402_*|*/403_*|*/404_*|*/405_*|*/406_*|*/407_*|*/408_*|*/409_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
         388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
         403_tekniska_kort_auto 404_agarko_sparr 405_infra_start; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
inst "$DB" "$M409" '409 gick inte att installera i basen'
test "$($Q -At -d "$DB" -c "select md5(pg_get_functiondef('public.zeus_plan_omforsok_356(uuid)'::regprocedure))")" \
  = aa78a356371fe2c50a39de2ef61488de || fel 'basens zeus_plan_omforsok_356 är inte driftens (409:s)'
echo "439: driftlik bas med 409 ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M439" '439 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_kritisk_omforsok_439)
test "$r" = 4/4 || { $Q -d "$DB" -c "select * from zeus_selftest_kritisk_omforsok_439()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M439" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '439: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '439 OK: installerad, självtestet 4/4 utan rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
PGOPTIONS="-c client_min_messages=notice" $Q -d "$DB" -f "$DIR/kritisk_omforsok_439.sql" >"$TMP/prov" 2>&1 \
  || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(grep -c '439 OK:' "$TMP/prov")" = 5 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 5/5'; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
sed -n 's/^.*NOTICE:  //p' "$TMP/prov"
echo '439 OK: beteendet 5/5 (pantinsamlingens läge, utan färskt val, utan [KRITISK] som förut, ett omtag per nekat förslag och taket, ägarreserverat)'

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 439 och är $r efter"
done
echo "439 OK: inga självtester som var gröna före blev röda ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A439" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A439" 'en andra återställning gick inte'
inst "$DB" "$M439" '439 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_kritisk_omforsok_439); test "$r" = 4/4 || fel "självtestet efter ny installation: $r"
echo '439 OK: återställningen ger före-lägets schema, kan köras igen, och 439 igen ger 4/4'
