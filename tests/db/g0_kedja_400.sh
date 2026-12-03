#!/bin/sh
# 400: G0-kedjan efter idébeslutet (innehållsprovet för alla projekttyper, kvittots ärende, kapplöpningen, dygnsspärren
# och stoppvaktens ärenden). Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens ordning
# (scripts/isolerat_prov.bas_ordning till 400), med 382, 384, 385, 386 och 388 sist som i drift; 395 hoppas över (den
# kräver de parallella blockens 274–320 och rör inget som 400 läser). 396 prövas i 907:s Realtime-fixtur.
# 1. Stopp innan något ändras vid en okänd källa i någon av de elva ersatta funktionerna (376, 356, 370, 227/250, 252:s byggstart, 388 och självtesterna 252 och 332).
# 2. 400 installeras utan att skriva rader i kvitton, ärenden, planer eller projekt; självtestet 5/5; en andra
#    installation stoppas (redan installerad).
# 3. Beteendet (tests/db/g0_kedja_400.sql, i en kopia): sju projekttyper (informationssida med data, prissajt,
#    formulär/leads, digital butik, SaaS med inloggning, API utan sida, innehållssajt utan dynamik) får var och en en väg
#    till klart och ett ofullständigt kvitto för ett dåligt prov; en trasig sida, ärendet per projekt, ett nytt prov som
#    stänger det; det generiska provet med ärende om kriteriet; 376:s gamla väg; svepet och nödstoppet; kapplöpningen
#    och dygnsspärren; stoppvaktens ärenden; ersatta kvitton och flera delar i svepet; en trasig startsida med API-krav;
#    planbudgeten (inom, exakt, över, flera planer, ägarens ja och nej, utan budget, ordrar som ryms och inte ryms); 388:s
#    förbehåll; verifierarens krasch i planeringen spärrar inte 356:s omförsök (Codex på #1294).
# 4. Inga sviter som var gröna före 400 blir röda; 376:s, 356:s och 388:s självtester är gröna efter 400.
# 5. Återställningen ger exakt före-lägets schema; en andra återställning går; 400 igen ger 5/5.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '400 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_kedja400_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M400="$REPO/supabase/migrations/400_g0_kedja.sql"
A400="$REPO/supabase/rollback/400_g0_kedja.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "400 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_g0_kedja_400' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}
# DDL-vakten (253) loggar varje installation utan driftens markör som ett ärende; den raden räknas inte.
rader() {
  $Q -At -d "$1" -c "select md5(coalesce((select string_agg(x::text, '|' order by x.order_id) from zeus_projekt_leveranskvitton x), ''))
    || md5(coalesce((select string_agg(x::text, '|' order by x.id) from zeus_arende x where x.kalla <> 'ddl_vakt'), ''))
    || md5(coalesce((select string_agg(x::text, '|' order by x.id) from zeus_byggplaner x), ''))
    || md5(coalesce((select string_agg(x::text, '|' order by x.id) from board_projects x), ''))"
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 400): print(f or '-')") >"$TMP/ordning"
for n in 253 343 356 376 382 384 385 386 388; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/384_*|*/385_*|*/386_*|*/388_*|*/395_*|*/396_*|*/399_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok 388_g0_intag_och_status; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
echo "400: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
RADER_FORE=$(rader "$DB")

# ---------------------------------------------------------------- 1. okänd källa stoppar
for f in 'zeus_projekt_leveranskvitto_bedom(uuid)' 'zeus_byggplan_planera()' 'zeus_plan_formatfel_356(uuid)' \
         'zeus_plan_omforsok_356(uuid)' 'zeus_byggplan_fran_beslutsko()' 'zeus_verkstall_plan_370()' \
         'zeus_byggorder_vantar(uuid)' 'zeus_moln_begar_bygge_intern()' 'zeus_projektbygge_klar_388(uuid)' \
         'zeus_selftest_inga_smatak_252()' \
         'zeus_selftest_kort_startunderlag_332()'; do
  kopia "$DB" "${DB}_kalla"
  $Q -d "${DB}_kalla" -c "do \$\$ begin execute replace(pg_get_functiondef('public.$f'::regprocedure), 'select', 'select /* prov 400 */'); end \$\$;" >/dev/null
  if $Q -1 -d "${DB}_kalla" -f "$M400" >"$TMP/kalla" 2>&1; then fel "400 installerades över en okänd källa ($f)"; fi
  grep -q "oväntad källa för public.$f" "$TMP/kalla" || fel "fel orsak vid okänd källa ($f): $(grep ERROR "$TMP/kalla" | head -1)"
  test -z "$($Q -At -d "${DB}_kalla" -c "select 1 from pg_proc where proname like '%\_400'")" || fel "något installerades före stoppet ($f)"
  dropdb -- "${DB}_kalla"; KOPIOR=""
done
echo '400 OK: en okänd källa i någon av de elva ersatta funktionerna stoppar 400 innan något ändras (11/11)'

# ---------------------------------------------------------------- 2. installation
inst "$DB" "$M400" '400 gick inte att installera'
r=$(svit "$DB" zeus_selftest_g0_kedja_400); test "$r" = 5/5 || fel "självtestet: $r"
test "$(rader "$DB")" = "$RADER_FORE" || fel 'installationen skrev rader i kvitton, ärenden, planer eller projekt'
if $Q -1 -d "$DB" -f "$M400" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q 'redan installerad' "$TMP/igen" || fel "fel orsak vid andra installationen: $(grep ERROR "$TMP/igen" | head -1)"
echo "400 OK: installationen utan skrivna rader, självtestet $r och en andra installation som stoppas"

# ---------------------------------------------------------------- 3. beteendet
kopia "$DB" "${DB}_prov"
PGOPTIONS="-c client_min_messages=notice" $Q -d "${DB}_prov" -f "$DIR/g0_kedja_400.sql" >"$TMP/prov" 2>&1 || { cat "$TMP/prov" >&2; fel 'beteendeprovet'; }
test "$(grep -c '400 OK: ' "$TMP/prov")" = 19 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 19 delar'; }
grep -o '400 verifierare .*' "$TMP/prov" | sed 's/^/  /'
grep -o '400 OK: .*' "$TMP/prov" | sed 's/^/  /'
dropdb -- "${DB}_prov"; KOPIOR=""

# ---------------------------------------------------------------- 4. andra sviter
GRONA_EFTER=$(grona "$DB")
for s in $GRONA_FORE; do
  case " $GRONA_EFTER " in *" $s "*) ;; *) fel "$s var grön före 400 men inte efter ($(svit "$DB" "$s"))" ;; esac
done
for s in zeus_selftest_leveranskvitto_376 zeus_selftest_plan_omforsok_356 zeus_selftest_g0_388 zeus_selftest_inga_smatak_252 zeus_selftest_kort_startunderlag_332; do
  r=$(svit "$DB" "$s"); test "${r%/*}" = "${r#*/}" && test "$r" != 0/0 || fel "$s efter 400: $r"
  echo "  $s efter 400: $r"
done
echo "400 OK: $(echo $GRONA_FORE | wc -w) sviter gröna före 400 är gröna efter"

# ---------------------------------------------------------------- 5. återställning
inst "$DB" "$A400" 'återställningen gick inte att köra'
schema "$DB" >"$TMP/ater.sql"
diff "$TMP/fore.sql" "$TMP/ater.sql" >"$TMP/diff" || { head -40 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A400" 'den andra återställningen gick inte att köra'
inst "$DB" "$M400" '400 gick inte att installera efter återställningen'
r=$(svit "$DB" zeus_selftest_g0_kedja_400); test "$r" = 5/5 || fel "självtestet efter ny installation: $r"
echo '400 OK: alla prov gröna'
