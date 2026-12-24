#!/bin/sh
# 437: flödesprov mot den publicerade adressen (FLÖDE-rader i orderns klart-när, bakom spärren flodesprov.aktiv = av).
# Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger samma driftlika bas som 439:s slutprov
# (scripts/isolerat_prov.bas_ordning till 409 med 382–405 sist som i drift), där 400:s tre funktioner har driftens md5.
# 1. 437 installeras; självtestet 7/7 utan kvarlämnade rader; spärren av; en andra installation stoppas.
# 2. Inga självtester som var gröna före 437 blir röda (400:s inräknade).
# 3. Återställningen ger exakt före-lägets schema; en andra återställning går; 437 igen ger 7/7.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '437 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_flode437_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M437="$REPO/supabase/migrations/437_flodesprov.sql"
A437="$REPO/supabase/rollback/437_flodesprov.sql"
TMP=$(mktemp -d)
cleanup() {
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "437 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from zeus_arende) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_byggorder) || ':' || (select count(*) from zeus_agarbeslut)"; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_flodesprov_437' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas (som 439:s slutprov) med 400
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
test "$($Q -At -d "$DB" -c "select md5(pg_get_functiondef('public.zeus_order_provkrav_400(uuid)'::regprocedure))")" \
  = 3d56266b469b5045ac4a32c4c02e6026 || fel 'basens zeus_order_provkrav_400 är inte driftens'
echo "437: driftlik bas med 400 ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M437" '437 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_flodesprov_437)
test "$r" = 7/7 || { $Q -d "$DB" -c "select * from zeus_selftest_flodesprov_437()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
test "$($Q -At -d "$DB" -c "select zeus_installning('flodesprov.aktiv')")" = false || fel 'spärren är inte av'
if $Q -1 -d "$DB" -f "$M437" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '437: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '437 OK: installerad, självtestet 7/7 utan rader, spärren av, en andra installation stoppas'

# ---------------------------------------------------------------- 2. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  case "$r" in fel|0/0) fel "självtestet $s var grönt före 437 och kastar eller är tomt efter ($r)";; esac
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 437 och är $r efter"
done
echo "437 OK: inga självtester som var gröna före blev röda ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 3. återställningen
inst "$DB" "$A437" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A437" 'en andra återställning gick inte'
inst "$DB" "$M437" '437 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_flodesprov_437); test "$r" = 7/7 || fel "självtestet efter ny installation: $r"
echo '437 OK: återställningen ger före-lägets schema, kan köras igen, och 437 igen ger 7/7'

# 445 förutsätter den exakta 437-versionen som nyss återinstallerades.
M445="$REPO/supabase/migrations/445_bevarandekrav.sql"
A445="$REPO/supabase/rollback/445_bevarandekrav.sql"
schema "$DB" >"$TMP/fore445.sql"
inst "$DB" "$M445" '445 gick inte att installera'
$Q -d "$DB" -f "$DIR/bevarandekrav_445.sql" || fel '445 provkrav'
for s in zeus_selftest_g0_kedja_400:5/5 zeus_selftest_flodesprov_437:7/7 zeus_selftest_bevarandekrav_445:4/4; do
  r=$(svit "$DB" "${s%:*}")
  test "$r" = "${s#*:}" || fel "445: $s gav $r"
done
inst "$DB" "$A445" '445 gick inte att återställa'
inst "$DB" "$A445" '445 gick inte att återställa igen'
schema "$DB" >"$TMP/efter445.sql"
diff -q "$TMP/fore445.sql" "$TMP/efter445.sql" || fel '445 gav ändrat schema efter återställning'
inst "$DB" "$M445" '445 gick inte att installera igen'
echo '445 OK: Vatten PR 16, nya krav, 400, 437, 445 och återställning'

# 509: varje dels egna krav på delens sidor, hela planen vid sista delen. Bygger på 445.
M509="$REPO/supabase/migrations/509_provkrav_per_del.sql"
A509="$REPO/supabase/rollback/509_provkrav_per_del.sql"
schema "$DB" >"$TMP/fore509.sql"
inst "$DB" "$M509" '509 gick inte att installera'
$Q -d "$DB" -f "$DIR/provkrav_per_del_509.sql" || fel '509 provkrav'
$Q -d "$DB" -f "$DIR/bevarandekrav_445.sql" || fel '445 efter 509'
for s in zeus_selftest_g0_kedja_400:5/5 zeus_selftest_flodesprov_437:7/7 zeus_selftest_bevarandekrav_445:4/4 zeus_selftest_provkrav_per_del_509:7/7; do
  r=$(svit "$DB" "${s%:*}")
  test "$r" = "${s#*:}" || fel "509: $s gav $r"
done
if $Q -1 -d "$DB" -f "$M509" >"$TMP/igen509" 2>&1; then fel '509: en andra installation gick igenom'; fi
if $Q -1 -d "$DB" -f "$A445" >"$TMP/ater445" 2>&1; then fel '509: 445 gick att återställa före 509'; fi
inst "$DB" "$A509" '509 gick inte att återställa'
inst "$DB" "$A509" '509 gick inte att återställa igen'
schema "$DB" >"$TMP/efter509.sql"
diff -q "$TMP/fore509.sql" "$TMP/efter509.sql" || fel '509 ändrade schemat efter återställning'
inst "$DB" "$M509" '509 gick inte att installera igen'
test "$(svit "$DB" zeus_selftest_provkrav_per_del_509)" = 7/7 || fel '509 efter ominstallation'
echo '509 OK: egna krav per del, hela planen vid sista delen, tidigare prov och återställning'

# 502 ska lämna alla andra krav och tidigare självtester intakta.
M502="$REPO/supabase/migrations/502_betalningskrav.sql"
A502="$REPO/supabase/rollback/502_betalningskrav.sql"
schema "$DB" >"$TMP/fore502.sql"
$Q -d "$DB" -v fore502=true -f "$DIR/betalningskrav_502.sql" || fel '502 provkrav på basen före installation'
inst "$DB" "$M502" '502 gick inte att installera'
$Q -d "$DB" -f "$DIR/betalningskrav_502.sql" || fel '502 provkrav'
$Q -d "$DB" -f "$DIR/bevarandekrav_445.sql" || fel '445 efter 502'
$Q -d "$DB" -f "$DIR/provkrav_per_del_509.sql" || fel '509 efter 502'
for s in zeus_selftest_g0_kedja_400:5/5 zeus_selftest_flodesprov_437:7/7 zeus_selftest_bevarandekrav_445:4/4 zeus_selftest_provkrav_per_del_509:7/7 zeus_selftest_betalningskrav_502:84/84; do
  r=$(svit "$DB" "${s%:*}")
  test "$r" = "${s#*:}" || fel "502: $s gav $r"
done
if $Q -1 -d "$DB" -f "$M502" >"$TMP/igen502" 2>&1; then fel '502: en andra installation gick igenom'; fi
grep -q '502 kräver provkraven efter 509' "$TMP/igen502" || { cat "$TMP/igen502" >&2; fel '502: fel orsak vid en andra installation'; }
if $Q -1 -d "$DB" -f "$A509" >"$TMP/ater509" 2>&1; then fel '502: 509 gick att återställa före 502'; fi
inst "$DB" "$A502" '502 gick inte att återställa'
inst "$DB" "$A502" '502 gick inte att återställa igen'
schema "$DB" >"$TMP/efter502.sql"
diff -q "$TMP/fore502.sql" "$TMP/efter502.sql" || fel '502 ändrade schemat efter återställning'
inst "$DB" "$M502" '502 gick inte att installera igen'
test "$(svit "$DB" zeus_selftest_betalningskrav_502)" = 84/84 || fel '502 efter ominstallation'
echo '502 OK: analysord, köpkrav, övriga prov och återställning'
