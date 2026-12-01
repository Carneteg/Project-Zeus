#!/bin/sh
# 388: G0, intaget och statusen (B13 dubbletter i idéintaget, B15 projektbygget efter klara leveranskvitton, B10 steget
# till Bygge). Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens ordning
# (scripts/isolerat_prov.bas_ordning till 388), med 382, 384 och 385 sist som i drift (385 före 388).
# 1. Före 388 fångar beteendeprovet felen (G0:s dubblett blir två underlag).
# 2. Stopp innan något ändras vid en okänd källa i zeus_ide_underlag_skicka (till exempel 110:s utan 385).
# 3. 388 installeras; självtestet 7/7; en andra installation stoppas (redan installerad); installationen skriver inga rader
#    i underlagen, kvittona, projektbyggena, projekten eller ägarfrågorna.
# 4. Beteendet (tests/db/g0_388.sql), också 262:s fas_fast och 081:s uppdragsväg efter ett klart projektbygge.
# 5. Inga sviter som var gröna före 388 blir röda; 230:s, 262:s, 357:s och 385:s självtester är gröna efter 388.
# 6. Återställningen ger exakt före-lägets schema; 385:s återställning stoppas medan 388 är installerad; 388 igen ger 7/7.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '388 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_g0388_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M388="$REPO/supabase/migrations/388_g0_intag_och_status.sql"
A388="$REPO/supabase/rollback/388_g0_intag_och_status.sql"
A385="$REPO/supabase/rollback/385_agaruppdrag_utan_belagg.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "388 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_g0_388' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}
rader() {
  $Q -At -d "$1" -c "select md5(coalesce((select string_agg(x::text, '|' order by x.id) from zeus_ide_underlag x), ''))
    || md5(coalesce((select string_agg(x::text, '|' order by x.order_id) from zeus_projekt_leveranskvitton x), ''))
    || md5(coalesce((select string_agg(x::text, '|' order by x.project_id) from zeus_projektbyggen x), ''))
    || md5(coalesce((select string_agg(x::text, '|' order by x.id) from board_projects x), ''))
    || md5(coalesce((select string_agg(x::text, '|' order by x.id) from zeus_agarbeslut x), ''))"
}

prov387() {
  $Q -d "$DB" -f "$DIR/funktionskvitto_387.sql" >"$TMP/prov387" 2>&1 || {
    cat "$TMP/prov387" >&2
    fel "387 föll $1"
  }
  grep -q '387: 10/10 inklusive 376:s äldre prisprov' "$TMP/prov387" || fel "387 lämnade inget 10/10-kvitto $1"
  printf '%s\n' "387×388: 387 10/10 $1"
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 388): print(f or '-')") >"$TMP/ordning"
for n in 110 230 300 357 376 382 384 385 387; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
# 382 och 384 kördes i drift efter 363 och 364 (som bas_ordning lägger sist, efter selftest.sh), och 385 före 388: de
# körs här sist, i den ordningen.
while read -r f; do
  case "$f" in */382_*|*/384_*|*/385_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
kopia "$DB" "${DB}_utan385"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
echo "388: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 385 före 388)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
prov387 "före 388"

# ---------------------------------------------------------------- 1. före 388 fångar provet felen
kopia "$DB" "${DB}_fore"
if PGOPTIONS="-c client_min_messages=notice" $Q -d "${DB}_fore" -f "$DIR/g0_388.sql" >"$TMP/fore" 2>&1; then
  fel 'beteendeprovet gick igenom utan 388'
fi
grep -q '388 FEL: samma ägare och samma innehåll' "$TMP/fore" || fel "fel orsak utan 388: $(tail -3 "$TMP/fore")"
echo '  utan 388: provet fångar G0:s dubblett (två underlag för samma mening)'

# ---------------------------------------------------------------- 2. okänd källa stoppar
for d in "${DB}_utan385"; do
  if $Q -1 -d "$d" -f "$M388" >"$TMP/kalla" 2>&1; then fel '388 installerades utan 385'; fi
  grep -q '385 saknas' "$TMP/kalla" || fel "fel orsak utan 385: $(cat "$TMP/kalla")"
done
kopia "$DB" "${DB}_kalla"
$Q -d "${DB}_kalla" -c "do \$\$ begin execute replace(pg_get_functiondef('public.zeus_selftest_fasgrind_357()'::regprocedure), 'msg := null;', 'msg := null; /* prov 388 */'); end \$\$;" >/dev/null
if $Q -1 -d "${DB}_kalla" -f "$M388" >"$TMP/kalla" 2>&1; then fel '388 installerades över en okänd källa'; fi
grep -q 'oväntad källa för public.zeus_selftest_fasgrind_357()' "$TMP/kalla" || fel "fel orsak vid okänd källa: $(cat "$TMP/kalla")"

# ---------------------------------------------------------------- 3. installation
RADER_FORE=$(rader "$DB")
inst "$DB" "$M388" '388 gick inte att installera'
test "$(rader "$DB")" = "$RADER_FORE" || fel 'installationen skrev rader'
r=$(svit "$DB" zeus_selftest_g0_388); test "$r" = 7/7 || fel "självtestet: $r"
if $Q -1 -d "$DB" -f "$M388" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q 'redan installerad' "$TMP/igen" || fel 'fel orsak vid andra installationen'

# ---------------------------------------------------------------- 4. beteendet
PGOPTIONS="-c client_min_messages=notice" $Q -d "$DB" -f "$DIR/g0_388.sql" >"$TMP/prov" 2>&1 || { cat "$TMP/prov" >&2; fel 'beteendeprovet'; }
grep -o '388 OK: .*' "$TMP/prov" | sed 's/^/  /'
test "$(grep -c '388 OK: ' "$TMP/prov")" -ge 30 || fel 'beteendeprovet körde inte alla fall'

# ---------------------------------------------------------------- 5. andra sviter
prov387 "med 388 installerad"
GRONA_EFTER=$(grona "$DB")
for s in $GRONA_FORE; do
  case " $GRONA_EFTER " in *" $s "*) ;; *) fel "$s var grön före 388 men inte efter ($(svit "$DB" "$s"))" ;; esac
done
for s in zeus_selftest_nasta_steg_230 zeus_selftest_beteende_262 zeus_selftest_fasgrind_357 zeus_selftest_fasgrind \
         zeus_selftest_agaruppdrag_385 zeus_selftest_leveranskvitto_376 zeus_selftest_ide_fran_fil zeus_selftest_underlag_utkast; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "$s är inte grön efter 388 ($r)"
  echo "  $s efter 388: $r"
done
echo "  gröna sviter före och efter 388: $(echo $GRONA_FORE | wc -w) och $(echo $GRONA_EFTER | wc -w)"

# ---------------------------------------------------------------- 6. återställning
if $Q -1 -d "$DB" -f "$A385" >"$TMP/a385" 2>&1; then fel '385:s återställning gick igenom med 388 installerad'; fi
grep -q 'okänd källa för zeus_ide_underlag_skicka' "$TMP/a385" || fel "fel orsak för 385:s återställning: $(cat "$TMP/a385")"
inst "$DB" "$A388" 'återställningen gick inte att köra'
schema "$DB" >"$TMP/ater.sql"
diff "$TMP/fore.sql" "$TMP/ater.sql" >"$TMP/diff" || { head -40 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
prov387 "efter 388-rollback till 387"
if $Q -1 -d "$DB" -f "$A388" >"$TMP/ater2" 2>&1; then fel 'en andra återställning gick igenom'; fi
grep -q '388 rollback: okänd källa' "$TMP/ater2" || fel "fel orsak vid andra återställningen: $(cat "$TMP/ater2")"
inst "$DB" "$M388" '388 gick inte att installera efter återställningen'
r=$(svit "$DB" zeus_selftest_g0_388); test "$r" = 7/7 || fel "självtestet efter ny installation: $r"
echo '388 OK: alla prov gröna'
