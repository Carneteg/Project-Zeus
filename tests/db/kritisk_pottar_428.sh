#!/bin/sh
# 428: dygnstaket för Opus i skriva (363) delat i byggplanernas pott (kritisk.bygg_kr_per_dygn) och looparnas
# (kritisk.kr_per_dygn). Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas: bara namnet används som prefix. 363 finns inte i selftest.sh-kedjans bas (363 prövas på en egen
# driftlik bas), så provet bygger en egen bas i driftens ordning som 427:s prov (scripts/isolerat_prov.bas_ordning med
# 363 och de senare migrationerna i driftens ordning).
# 1. Basen har 363:s källor för zeus_kritisk_kvar och spärren (md5 som i drift).
# 2. 428: självtestet 5/5 och 363:s 17/17 utan kvarlämnade rader; 428 en gång till går igenom och ändrar ingenting
#    (samma schema, 5/5).
# 3. Inga självtester som var gröna före 428 blir röda.
# 4. Återställningen ger före-lägets schema och 363:s källor (md5), kan köras igen, och 428 igen ger 5/5.
# 5. Fyra mutationer (looparna räknar byggplaner, spärren utan byggpotten, byggpotten utan sin inställning, klassningen
#    utan huvudets id) fälls av självtestet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '428 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_pottar428_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M428="$REPO/supabase/migrations/428_kritisk_pottar.sql"
A428="$REPO/supabase/rollback/428_kritisk_pottar.sql"
TMP=$(mktemp -d)
MUT=""
cleanup() {
  for m in $MUT; do dropdb --if-exists -- "$m" >/dev/null 2>&1 || true; done
  for d in "${DB}_fore" "$DB"; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "428 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_vaxel_log) || ':'
  || (select count(*) from zeus_workspaces) || ':' || (select string_agg(nyckel || '=' || varde::text, ',' order by nyckel)
  from zeus_installningar where nyckel like 'kritisk.%')"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
md5er() { $Q -At -d "$1" -c "select md5(pg_get_functiondef('public.zeus_kritisk_kvar(text)'::regprocedure)) || ':'
  || md5(pg_get_functiondef('public.zeus_vaxel_kritisk_tak_guard_363()'::regprocedure))"; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_kritisk_pottar_428' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning (som 427:s prov)
if [ -n "${ZEUS_428_BAS:-}" ]; then
  case "$ZEUS_428_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_428_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_428_BAS" "$DB"
  echo "428: driftlik bas kopierad från $ZEUS_428_BAS"
else
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 419): print(f or '-')") >"$TMP/ordning"
grep -q "^supabase/migrations/363_" "$TMP/ordning" || fel "basen saknar 363"
while read -r f; do
  case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/394_*|*/395_*|*/396_*|*/397_*|*/398_*|*/399_*|*/40[0-9]_*|*/41[0-9]_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
         388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
         403_tekniska_kort_auto 404_agarko_sparr 405_infra_start 408_ett_agarkort 409_planstopp_reserv \
         410_projektledare_fore_plan 411_granskarval_utan_granskare 412_avstamd_anslutning_provas \
         407_borttagning_vakter 418_plan_sparr; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
echo "428: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer och 19 sist i driftens ordning)"
fi
test "$(md5er "$DB")" = 487119dcead3d848b63ab051395943af:c53d0548a32146ec9b312702519d3637 \
  || fel "basens zeus_kritisk_kvar eller spärr är inte 363:s ($(md5er "$DB"))"
r=$(svit "$DB" zeus_selftest_kritisk_planering_363); test "$r" = 17/17 || fel "363:s självtest före 428: $r"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtester
inst "$DB" "$M428" '428 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_kritisk_pottar_428)
test "$r" = 5/5 || { $Q -d "$DB" -c "select * from zeus_selftest_kritisk_pottar_428()" >&2; fel "självtestet: $r"; }
r=$(svit "$DB" zeus_selftest_kritisk_planering_363); test "$r" = 17/17 || fel "363:s självtest efter 428: $r"
test "$(rader "$DB")" = "$FORE" || fel "självtesterna lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
case "$FORE" in *'kritisk.bygg_kr_per_dygn=500,kritisk.kr_per_dygn=30') ;; *) fel "pottarna är inte 500 och 30 kr: $FORE" ;; esac
schema "$DB" >"$TMP/efter1.sql"
inst "$DB" "$M428" 'en andra installation gick inte'
schema "$DB" >"$TMP/efter2.sql"
diff -q "$TMP/efter1.sql" "$TMP/efter2.sql" >/dev/null || fel 'en andra installation ändrade schemat'
test "$(rader "$DB")" = "$FORE" || fel 'en andra installation ändrade raderna'
echo "428 OK: installerad, självtestet 5/5 och 363:s 17/17 utan kvarlämnade rader, pottarna 500 och 30 kr, en andra installation ändrar ingenting"

# ---------------------------------------------------------------- 2. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 428 och är $r efter"
done
echo "428 OK: inga självtester som var gröna före blev röda ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 3. återställningen
inst "$DB" "$A428" 'återställningen gick inte'
schema "$DB" >"$TMP/ater.sql"
diff -q "$TMP/fore.sql" "$TMP/ater.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/ater.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
test "$(md5er "$DB")" = 487119dcead3d848b63ab051395943af:c53d0548a32146ec9b312702519d3637 || fel 'återställningen gav inte 363:s källor'
test "$($Q -At -d "$DB" -c "select count(*) from zeus_installningar where nyckel = 'kritisk.bygg_kr_per_dygn'")" = 0 || fel 'byggpotten finns kvar'
r=$(svit "$DB" zeus_selftest_kritisk_planering_363); test "$r" = 17/17 || fel "363:s självtest efter återställningen: $r"
inst "$DB" "$A428" 'en andra återställning gick inte'
inst "$DB" "$M428" '428 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_kritisk_pottar_428); test "$r" = 5/5 || fel "självtestet efter ny installation: $r"
echo '428 OK: återställningen ger före-lägets schema och 363:s källor, kan köras igen, och 428 igen ger 5/5'

# ---------------------------------------------------------------- 4. mutationsprov
# Efterkontrollens krav på 5/5 görs till en notis i mutanten, så att den går att installera; självtestet ska fälla den.
mutera() {  # namn, gammal text, ny text (exakt en förekomst i migrationen)
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M428" "$TMP/$1.sql" "$2" "$3" <<'PY'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
s = s.replace(gammal, ny)
s = s.replace("raise exception 'zeus_spärr: 428: efterkontrollen", "raise notice 'zeus_spärr: 428: efterkontrollen")
open(dst, "w", encoding="utf-8").write(s)
PY
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  r=$(svit "$m" zeus_selftest_kritisk_pottar_428)
  [ "$r" = 5/5 ] && fel "mutationen $1 fälldes inte av självtestet"
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "428 OK: mutationen $1 fälls (självtestet $r)"
}
mutera m1 "       and not zeus_kritisk_byggplan_428(l.task_id);" "       ;"
mutera m2 "  v_bygg := zeus_kritisk_byggplan_428(new.task_id);" "  v_bygg := false;"
mutera m3 "    v_tak := (zeus_installning('kritisk.bygg_kr_per_dygn') #>> '{}')::numeric;" "    v_tak := (zeus_installning('kritisk.kr_per_dygn') #>> '{}')::numeric;"
mutera m4 "  select coalesce((select t.goal ~ '^\[TEXTLÄGE\] \[BYGGPLAN [0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\] '" "  select coalesce((select t.goal ~ '^\[TEXTLÄGE\] \[(BYGGPLAN|OMPLANERA) '"
echo '428 OK: fyra mutationer fälls av självtestet'
