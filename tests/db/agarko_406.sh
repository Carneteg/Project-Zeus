#!/bin/sh
# 406: spärrättningen (utredningskort från 269 och stoppvaktens kort blir ärenden). Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger en
# egen driftlik bas i driftens ordning (scripts/isolerat_prov.bas_ordning till 406, med 382, 384, 385, 386, 388, 395, 399,
# 400, 401, 403 och 404 sist som i drift; 383 och 391 är inte i drift och ingår inte).
# 1. 406 installeras; självtestet 8/8; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/agarko_406.sql, en transaktion som rullas tillbaka), 12 prov: driftens tre väntande kort i
#    efterbild (moln_okvitterad under tröskeln blir ett ärende hos codex, ett ärende med ägarens riktning stannar,
#    stoppvaktens omförsök blir ett ärende hos claude), tröskeln, stoppvaktens andra rekommendationer och frågan "inget
#    nästa steg", cockpit och planens ja, 269:s egen väg med svepet efteråt, 404:s svep stänger utredningens ärende,
#    406:s svep stänger stoppvaktens ärende, vyn och att självtestet inte lämnar rader.
# 3. Inga självtester som var gröna före 406 blir röda (404:s 7/7 ingår).
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 406 igen ger 8/8.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '406 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_agarko406_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M406="$REPO/supabase/migrations/406_agarko_rattning.sql"
A406="$REPO/supabase/rollback/406_agarko_rattning.sql"
TMP=$(mktemp -d)
cleanup() {
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "406 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_agarko_406' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 406): print(f or '-')") >"$TMP/ordning"
for n in 253 269 270 382 384 385 386 388 395 399 400 401 403 404; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/395_*|*/399_*|*/400_*|*/401_*|*/402_*|*/403_*|*/404_*|*/405_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
         388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
         403_tekniska_kort_auto 404_agarko_sparr; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
echo "406: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")

# ---------------------------------------------------------------- 1. installation
r=$(svit "$DB" zeus_selftest_agarko_404); test "$r" = 7/7 || fel "404:s självtest före 406: $r"
inst "$DB" "$M406" '406 gick inte att installera'
r=$(svit "$DB" zeus_selftest_agarko_406); test "$r" = 8/8 || fel "självtestet: $r"
if $Q -1 -d "$DB" -f "$M406" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '406: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
test "$($Q -At -d "$DB" -c "select count(*) from zeus_arende where kalla = 'agarko_sparr' or signatur like 'selftest406:%'")" = 0 \
  || fel 'självtestet lämnade rader kvar'
echo '406 OK: installerad, självtestet 8/8 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
PGOPTIONS="-c client_min_messages=warning" $Q -d "$DB" -f "$DIR/agarko_406.sql" >"$TMP/prov" 2>&1 \
  || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(grep -cE '^ +[0-9]+ \| .* \| t$' "$TMP/prov")" = 12 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 12/12'; }
test "$($Q -At -d "$DB" -c "select count(*) from zeus_arende where kalla = 'agarko_sparr'")" = 0 \
  || fel 'beteendeprovet lämnade ärenden kvar'
echo '406 OK: beteendet 12/12 (driftens tre kort, tröskeln, stoppvaktens andra kort, cockpit och planens ja, 269:s väg, svepen och vyn)'

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 406 och är $r efter"
done
echo '406 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A406" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
test "$($Q -At -d "$DB" -c "select count(*) from zeus_agarko_klass where bunt_prefix like 'agarko406-%'")" = 0 \
  || fel 'återställningen lämnade klassrader kvar'
inst "$DB" "$A406" 'en andra återställning gick inte'
inst "$DB" "$M406" '406 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_agarko_406); test "$r" = 8/8 || fel "självtestet efter ny installation: $r"
echo '406 OK: återställningen ger före-lägets schema, kan köras igen, och 406 igen ger 8/8'
