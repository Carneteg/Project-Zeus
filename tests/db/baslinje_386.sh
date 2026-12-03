#!/bin/sh
# 386: en nekad baslinjeanalys görs om med nejets skäl som underlag (Tobias 2026-12-01: "Rätta Zeus, kör om G0
# (Recommended)"). Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens ordning
# (scripts/isolerat_prov.bas_ordning till 386, med 382 och sedan 384 sist, som i drift).
# 1. Stopp innan något ändras vid en okänd källa i zeus_pastaende_kontroll och i zeus_baslinjehinder_fraga_270.
# 2. 386 installeras; självtestet 7/7; en andra installation stoppas (redan installerad).
# 3. Beteendet (tests/db/baslinje_386.sql, i en kopia): pantinsamlingens svar nekas före 386 och sparas efter; ett påhittat citat
#    nekas och ger två omförsök med skälet och sedan ett ärende hos claude, utan ägarfråga och utan 337-ärende;
#    svepet, failed, nödstoppet, felskyddet, ett självtests fixtur i en transaktion och ett nej från före
#    installationen som förblir orört.
# 4. Självtesterna för 352, 337, 354, 332 och 384 är gröna efter 386, och inga sviter som var gröna före blir röda.
# 5. Återställningen ger exakt före-lägets schema; en andra återställning går; 386 igen ger 7/7.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '386 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_bas386_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M386="$REPO/supabase/migrations/386_baslinje_omforsok.sql"
A386="$REPO/supabase/rollback/386_baslinje_omforsok.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "386 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_baslinje_omforsok_386' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}
kallor() {
  $Q -At -d "$1" -c "select string_agg(p.oid::regprocedure::text || ':' || md5(pg_get_functiondef(p.oid)), ' ' order by 1)
                       from pg_proc p where p.proname in ('zeus_pastaende_kontroll', 'zeus_baslinjehinder_fraga_270',
                                                           'zeus_selftest_underlag_ide_352')"
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 386): print(f or '-')") >"$TMP/ordning"
for n in 270 337 352 354 382 384; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
# 382 kördes i drift efter 363 och 364 och 384 efter 382 (styrstopp_384.sh): båda körs här sist.
while read -r f; do
  case "$f" in */382_*|*/384_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering; do
  inst "$DB" "$REPO/supabase/migrations/$n.sql" "$n gick inte att köra i basen"
done
echo "386: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")

# ---------------------------------------------------------------- 1. okänd källa stoppar
for f in 'zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)' 'zeus_baslinjehinder_fraga_270(uuid)'; do
  kopia "$DB" "${DB}_kalla"
  $Q -d "${DB}_kalla" -c "do \$\$ begin execute replace(pg_get_functiondef('public.$f'::regprocedure), 'begin', 'begin /* prov 386 */'); end \$\$;" >/dev/null
  k=$(kallor "${DB}_kalla")
  if $Q -1 -d "${DB}_kalla" -f "$M386" >"$TMP/kalla" 2>&1; then fel "386 installerades över en okänd källa ($f)"; fi
  grep -q "oväntad källa för public.$f" "$TMP/kalla" || fel "fel orsak vid okänd källa: $(grep ERROR "$TMP/kalla" | head -1)"
  test "$(kallor "${DB}_kalla")" = "$k" || fel "en källa ändrades före stoppet ($f)"
  dropdb -- "${DB}_kalla"; KOPIOR=""
done
echo '386 OK: en okänd källa i citatkontrollen eller i 270 stoppar 386 innan något ändras (2/2)'

# ---------------------------------------------------------------- 2. installation
inst "$DB" "$M386" '386 gick inte att installera'
r=$(svit "$DB" zeus_selftest_baslinje_omforsok_386); test "$r" = 7/7 || fel "självtestet: $r"
if $Q -1 -d "$DB" -f "$M386" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q 'redan installerad' "$TMP/igen" || fel "fel orsak vid andra installationen: $(grep ERROR "$TMP/igen" | head -1)"
echo "386 OK: installationen, självtestet $r och en andra installation som stoppas"

# ---------------------------------------------------------------- 3. beteendet
# I en kopia: provet går utan omslutande transaktion (svaret i en senare transaktion än uppdraget, som i drift).
kopia "$DB" "${DB}_prov"
PGOPTIONS="-c client_min_messages=notice" $Q -d "${DB}_prov" -f "$DIR/baslinje_386.sql" >"$TMP/prov" 2>&1 || { cat "$TMP/prov" >&2; fel 'beteendeprovet'; }
grep -o '386 OK: .*' "$TMP/prov" | sed 's/^/  /'
dropdb -- "${DB}_prov"; KOPIOR=""

# ---------------------------------------------------------------- 4. andra sviter
GRONA_EFTER=$(grona "$DB")
for s in $GRONA_FORE; do
  case " $GRONA_EFTER " in *" $s "*) ;; *) fel "$s var grön före 386 men inte efter ($(svit "$DB" "$s"))" ;; esac
done
for s in zeus_selftest_underlag_ide_352 zeus_selftest_baslinjehinder_337 zeus_selftest_baslinje_omprov_354 \
         zeus_selftest_kort_startunderlag_332 zeus_selftest_styrstopp_384; do
  r=$(svit "$DB" "$s"); test "${r%/*}" = "${r#*/}" && test "$r" != 0/0 || fel "$s efter 386: $r"
  echo "  $s efter 386: $r"
done
echo "386 OK: $(echo $GRONA_FORE | wc -w) sviter gröna före 386 är gröna efter"

# ---------------------------------------------------------------- 5. återställning
inst "$DB" "$A386" 'återställningen gick inte att köra'
schema "$DB" >"$TMP/ater.sql"
diff "$TMP/fore.sql" "$TMP/ater.sql" >"$TMP/diff" || { head -40 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
r=$(svit "$DB" zeus_selftest_underlag_ide_352); test "${r%/*}" = "${r#*/}" || fel "352 efter återställningen: $r"
inst "$DB" "$A386" 'den andra återställningen gick inte att köra'
inst "$DB" "$M386" '386 gick inte att installera efter återställningen'
r=$(svit "$DB" zeus_selftest_baslinje_omforsok_386); test "$r" = 7/7 || fel "självtestet efter ny installation: $r"
echo '386 OK: alla prov gröna'
