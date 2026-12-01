#!/bin/sh
# 385: ett ägaruppdrag på en mening blir ett idékort utan kundbevis (G0, Tobias 2026-12-01). Bara kastbara lokala
# databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens ordning
# (scripts/isolerat_prov.bas_ordning till 385), med 382 och 384 sist som i drift.
# 1. Stopp innan något ändras vid en okänd källa i zeus_ide_skapa.
# 2. 385 installeras; självtestet 7/7; en andra installation stoppas (redan installerad).
# 3. Beteendet (tests/db/agaruppdrag_385.sql): ägarens underlag på en mening blir ett idékort med efterfrågan som Zeus
#    antagande, går till rådet och The board och hamnar i beslutskön; kortkravet i övrigt, bevakningen och ägarens
#    formulär beter sig som förut; ingen ny ägarfråga.
# 4. Inga sviter som var gröna före 385 blir röda (bland dem 074/078:s zeus_selftest_ideer och 113/122/182:s prov av
#    underlaget).
# 5. Återställningen ger exakt före-lägets schema; 385 igen ger 7/7.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '385 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_agar385_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M385="$REPO/supabase/migrations/385_agaruppdrag_utan_belagg.sql"
A385="$REPO/supabase/rollback/385_agaruppdrag_utan_belagg.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "385 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_agaruppdrag_385' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 385): print(f or '-')") >"$TMP/ordning"
for n in 110 126 148 182 382 384; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
# 382 och 384 kördes i drift efter 363 och 364 (som bas_ordning lägger sist, efter selftest.sh): de körs här sist.
while read -r f; do
  case "$f" in */382_*|*/384_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
echo "385: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")

# ---------------------------------------------------------------- 1. okänd källa stoppar
kopia "$DB" "${DB}_kalla"
$Q -d "${DB}_kalla" -c "do \$\$ begin execute replace(pg_get_functiondef('public.zeus_ide_skapa(text,jsonb,uuid)'::regprocedure), 'v_rad := zeus_ide_rad_starta(v_id);', 'v_rad := zeus_ide_rad_starta(v_id); /* prov 385 */'); end \$\$;" >/dev/null
if $Q -1 -d "${DB}_kalla" -f "$M385" >"$TMP/kalla" 2>&1; then fel '385 installerades över en okänd källa'; fi
grep -q 'oväntad källa för zeus_ide_skapa' "$TMP/kalla" || fel "fel orsak vid okänd källa: $(cat "$TMP/kalla")"

# ---------------------------------------------------------------- 2. installation
inst "$DB" "$M385" '385 gick inte att installera'
r=$(svit "$DB" zeus_selftest_agaruppdrag_385); test "$r" = 7/7 || fel "självtestet: $r"
if $Q -1 -d "$DB" -f "$M385" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q 'redan installerad' "$TMP/igen" || fel 'fel orsak vid andra installationen'

# ---------------------------------------------------------------- 3. beteendet
PGOPTIONS="-c client_min_messages=notice" $Q -d "$DB" -f "$DIR/agaruppdrag_385.sql" >"$TMP/prov" 2>&1 || { cat "$TMP/prov" >&2; fel 'beteendeprovet'; }
grep -o '385 OK: .*' "$TMP/prov" | sed 's/^/  /'
test "$(grep -c '385 OK: ' "$TMP/prov")" -ge 15 || fel 'beteendeprovet körde inte alla fall'

# ---------------------------------------------------------------- 4. andra sviter
GRONA_EFTER=$(grona "$DB")
for s in $GRONA_FORE; do
  case " $GRONA_EFTER " in *" $s "*) ;; *) fel "$s var grön före 385 men inte efter ($(svit "$DB" "$s"))" ;; esac
done
for s in zeus_selftest_ideer zeus_selftest_underlag_utkast zeus_selftest_ide_fran_fil zeus_selftest_ide_agarbeslut; do
  case " $GRONA_FORE " in *" $s "*) echo "  $s efter 385: $(svit "$DB" "$s") (grön före)" ;;
                          *) echo "  $s: inte grön före 385 i den driftlika basen ($(svit "$DB" "$s"))" ;; esac
done
echo "  gröna sviter före och efter 385: $(echo $GRONA_FORE | wc -w) och $(echo $GRONA_EFTER | wc -w)"

# ---------------------------------------------------------------- 5. återställning
inst "$DB" "$A385" 'återställningen gick inte att köra'
schema "$DB" >"$TMP/ater.sql"
diff "$TMP/fore.sql" "$TMP/ater.sql" >"$TMP/diff" || { head -40 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
if $Q -1 -d "$DB" -f "$A385" >"$TMP/ater2" 2>&1; then fel 'en andra återställning gick igenom över 148:s källa'; fi
grep -q 'okänd källa för zeus_ide_skapa' "$TMP/ater2" || fel "fel orsak vid andra återställningen: $(cat "$TMP/ater2")"
inst "$DB" "$M385" '385 gick inte att installera efter återställningen'
r=$(svit "$DB" zeus_selftest_agaruppdrag_385); test "$r" = 7/7 || fel "självtestet efter ny installation: $r"
echo '385 OK: alla prov gröna'
