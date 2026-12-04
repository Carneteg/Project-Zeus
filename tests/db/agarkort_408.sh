#!/bin/sh
# 408: ett ägarkort per projekt (Tobias 2026-12-04, "kör borttagning 1–4"). Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger en
# egen driftlik bas i driftens ordning (scripts/isolerat_prov.bas_ordning till 408, med 382, 384, 385, 386, 388, 395,
# 399, 400, 401, 403 och 404 sist som i drift; 383, 391, 392 och 393 är inte i drift och ingår inte).
# 1. 408 installeras; självtestet 5/5 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/agarkort_408.sql, en transaktion som rullas tillbaka), 16 prov: vattenbyggets väg (avsikten två
#    gånger, Proceed och planens ja inom budgeten når inte ägaren, och kön är tom), en ny plan som ersätter en godkänd,
#    en plan över budgeten, ägarens nej på en plan, ett nej på idékortet, en ny målkund och ett ägarsteg i baslinjen,
#    en avsikt som något väntar på, ett tekniskt kort (404), ett falskt ja utan 408:s ram, en plan före Proceed (väntar,
#    och svaras när ägaren svarar Proceed), en plan före ägarens Adjust (väntar kvar, också när ägaren sedan svarar
#    Proceed på baslinje v2, medan en plan på v2 svaras) och ramen utanför schemat public.
# 3. Inga självtester som var gröna före 408 blir röda.
# 4. Återställningen ger exakt före-lägets schema (zeus_agarens_session med 237:s källa); en andra återställning går;
#    408 igen ger 5/5.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '408 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_agarkort408_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M408="$REPO/supabase/migrations/408_ett_agarkort.sql"
A408="$REPO/supabase/rollback/408_ett_agarkort.sql"
TMP=$(mktemp -d)
cleanup() {
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "408 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from zeus_ideer) || ':'
  || (select count(*) from zeus_agarbeslut) || ':' || (select count(*) from agent_events) || ':' || (select count(*) from agent_tasks)
  || ':' || (select count(*) from zeus_malprofil) || ':' || (select count(*) from zeus_byggplaner)"; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_agarkort_408' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 408): print(f or '-')") >"$TMP/ordning"
for n in 237 253 265 317 332 382 384 385 386 388 395 399 400 401 403 404; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/395_*|*/399_*|*/400_*|*/401_*|*/402_*|*/403_*|*/404_*|*/405_*|*/406_*|*/407_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  # 396 saknades i förbasen för 408. Den privata signalen provas på de riktiga källtabellerna i 907.
  case "$f" in */396_*) continue ;; esac
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
         388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
         403_tekniska_kort_auto 404_agarko_sparr; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
echo "408: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M408" '408 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_agarkort_408)
test "$r" = 5/5 || { $Q -d "$DB" -c "select * from zeus_selftest_agarkort_408()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M408" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '408: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
# Driftflödets torrkörning kör självtestet inifrån ett DO-block: stackens yttersta ram är inline_code_block.
$Q -d "$DB" -c "do \$\$ declare r text; begin
  select count(*) filter (where ok is true) || '/' || count(*) into r from zeus_selftest_agarkort_408();
  if r <> '5/5' then raise exception 'självtestet i DO-block: %', r; end if; end \$\$" >"$TMP/do" 2>&1 \
  || { cat "$TMP/do" >&2; $Q -d "$DB" -c "select * from zeus_selftest_agarkort_408()" >&2; fel 'självtestet inifrån ett DO-block gav inte 5/5'; }
test "$(rader "$DB")" = "$FORE" || fel 'självtestet i DO-block lämnade rader kvar'
echo '408 OK: installerad, självtestet 5/5 utan kvarlämnade rader (också inifrån ett DO-block), en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
PGOPTIONS="-c client_min_messages=warning" $Q -d "$DB" -f "$DIR/agarkort_408.sql" >"$TMP/prov" 2>&1 \
  || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(grep -cE '^ +[0-9]+ \| .* \| t$' "$TMP/prov")" = 16 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 16/16'; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
echo '408 OK: beteendet 16/16 (vattenbyggets väg utan kort till ägaren, plan över budget, nej, ny målgrupp, ägarsteg, avsikt som väntar, tekniskt kort, falskt ja, plan före Proceed och före Adjust, Adjust → v2 → Proceed, ramen)'

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 408 och är $r efter"
done
echo '408 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A408" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
test "$($Q -At -d "$DB" -c "select md5(prosrc) from pg_proc where oid = 'public.zeus_agarens_session()'::regprocedure")" = 8c0d04b64dd7f474d4349fc112beb4bd \
  || fel 'zeus_agarens_session fick inte tillbaka 237:s källa'
inst "$DB" "$A408" 'en andra återställning gick inte'
inst "$DB" "$M408" '408 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_agarkort_408); test "$r" = 5/5 || fel "självtestet efter ny installation: $r"
echo '408 OK: återställningen ger före-lägets schema, kan köras igen, och 408 igen ger 5/5'
