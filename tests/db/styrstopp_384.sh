#!/bin/sh
# 384: ett bygge som stoppas av en styrregel om orderns krav planeras om (Tobias 2026-11-30). Bara kastbara lokala
# databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens ordning
# (scripts/isolerat_prov.bas_ordning till 384), med 367, 370–377 och 382 som i drift.
# 1. Stopp innan något ändras vid en okänd källa i zeus_byggorder_folj_uppdrag.
# 2. 384 installeras; självtestet 8/8; en andra installation stoppas (redan installerad).
# 3. Beteendet (tests/db/styrstopp_384.sql): Elpriskollens stopp planeras om och får ett nytt bygge utan människa och
#    utan ägarfråga; ett andra stopp blir ett ärende hos claude; en flagga om koden rör inte ordern; svepet tar ett
#    missat stopp men inte ett från före installationen.
# 4. Självtesterna för 382, 367 och 370 är fortsatt gröna efter 384, och inga sviter som var gröna före blir röda.
# 5. Återställningen ger exakt före-lägets schema; 384 igen ger 8/8.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '384 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_styr384_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M384="$REPO/supabase/migrations/384_styrstopp_omplanering.sql"
A384="$REPO/supabase/rollback/384_styrstopp_omplanering.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "384 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_styrstopp_384' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 384): print(f or '-')") >"$TMP/ordning"
for n in 367 370 371 375 377 382; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
# 382 kördes i drift efter 363 och 364 (som bas_ordning lägger sist, efter selftest.sh): den körs här sist.
# 383 fanns inte före 384. Den provas efter 384, på samma driftlika bas.
while read -r f; do
  case "$f" in */382_*|*/383_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
mig "$DB" "$REPO/supabase/migrations/382_planverifiering.sql" || { tail -5 "$TMP/mig.err" >&2; fel '382 gick inte att köra i basen'; }
echo "384: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")

# ---------------------------------------------------------------- 1. okänd källa stoppar
kopia "$DB" "${DB}_kalla"
$Q -d "${DB}_kalla" -c "do \$\$ begin execute replace(pg_get_functiondef('public.zeus_byggorder_folj_uppdrag()'::regprocedure), 'return null;', 'return null; /* prov 384 */'); end \$\$;" >/dev/null
if $Q -1 -d "${DB}_kalla" -f "$M384" >"$TMP/kalla" 2>&1; then fel '384 installerades över en okänd källa'; fi
grep -q 'oväntad källa för zeus_byggorder_folj_uppdrag' "$TMP/kalla" || fel "fel orsak vid okänd källa: $(cat "$TMP/kalla")"

# ---------------------------------------------------------------- 2. installation
inst "$DB" "$M384" '384 gick inte att installera'
r=$(svit "$DB" zeus_selftest_styrstopp_384); test "$r" = 8/8 || fel "självtestet: $r"
if $Q -1 -d "$DB" -f "$M384" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q 'redan installerad' "$TMP/igen" || fel 'fel orsak vid andra installationen'

# ---------------------------------------------------------------- 3. beteendet
PGOPTIONS="-c client_min_messages=notice" $Q -d "$DB" -f "$DIR/styrstopp_384.sql" >"$TMP/prov" 2>&1 || { cat "$TMP/prov" >&2; fel 'beteendeprovet'; }
grep -o '384 OK: .*' "$TMP/prov" | sed 's/^/  /'

# ---------------------------------------------------------------- 4. andra sviter
GRONA_EFTER=$(grona "$DB")
for s in $GRONA_FORE; do
  case " $GRONA_EFTER " in *" $s "*) ;; *) fel "$s var grön före 384 men inte efter ($(svit "$DB" "$s"))" ;; esac
done
for s in zeus_selftest_planverifiering_382 zeus_selftest_stoppad_omplanering_367 zeus_selftest_omplanering_utan_syskonlas_370; do
  r=$(svit "$DB" "$s"); test "${r%/*}" = "${r#*/}" || fel "$s efter 384: $r"
  echo "  $s efter 384: $r"
done

# ---------------------------------------------------------------- 5. återställning
inst "$DB" "$A384" 'återställningen gick inte att köra'
schema "$DB" >"$TMP/ater.sql"
diff "$TMP/fore.sql" "$TMP/ater.sql" >"$TMP/diff" || { head -40 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A384" 'den andra återställningen gick inte att köra'
inst "$DB" "$M384" '384 gick inte att installera efter återställningen'
r=$(svit "$DB" zeus_selftest_styrstopp_384); test "$r" = 8/8 || fel "självtestet efter ny installation: $r"
echo '384 OK: alla prov gröna'

if [ -f "$REPO/supabase/migrations/383_planens_repokvitto.sql" ]; then
  inst "$DB" "$REPO/supabase/migrations/383_planens_repokvitto.sql" '383 gick inte att installera efter 384'
  $Q -d "$DB" -c 'begin' -f "$DIR/planens_repokvitto_383.sql" -c 'rollback' || fel '383:s beteendeprov efter 384'
  r=$(svit "$DB" zeus_selftest_styrstopp_384); test "$r" = 8/8 || fel "384:s självtest efter 383: $r"
  inst "$DB" "$REPO/supabase/rollback/383_planens_repokvitto.sql" '383 gick inte att återställa efter 384'
  r=$(svit "$DB" zeus_selftest_styrstopp_384); test "$r" = 8/8 || fel "384:s självtest efter återställning av 383: $r"
  echo '383 OK: beteendeprov och återställning efter 384; 384 fortfarande grönt'
fi
