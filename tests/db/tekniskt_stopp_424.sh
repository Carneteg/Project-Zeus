#!/bin/sh
# 424: ett tekniskt byggstopp som inte löses av en omkörning (byggaren stoppade: ordern går inte att bygga, utan 419:s
# krav på saknade filer) stoppar ordern med byggarens skäl, tar uppdraget ur felkön och låter 367 planera om delen.
# Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används
# som prefix. Provet bygger en egen driftlik bas i driftens ordning som 419:s prov (scripts/isolerat_prov.bas_ordning till
# 419, med 382, 384, 385, 386, 388, 395, 399, 400, 401, 403, 404, 405, 408, 409, 410, 411, 412, 407 och 418 sist som i
# drift) och installerar 419 i den.
# 1. 424 installeras; självtestet 6/6 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/tekniskt_stopp_424.sql, en transaktion som rullas tillbaka), 13 prov: byggarens stopp stoppar
#    ordern med skälet först och tar uppdraget ur felkön; 339 gör inget eget försök och 367 kan planera om; 367:s svep
#    lägger ett planeringsuppdrag med skälet i målet; 419:s krav (saknade filer), CI-fel och en spärrad plan rörs inte;
#    engångsdelen (svepet) stoppar ett redan fastnat uppdrag en gång; ett fel i hanteringen stoppar aldrig statusen;
#    självtesterna 424, 419 och 224:s flöde (som nu prövar 424:s utfall för byggarens stopp); stoppvaktens ärende och
#    utredning269-frågan stängs; stoppvakten kör svepet; ett skäl med en annan felklass fångas; dygnsspärren släpps en
#    gång per stopphändelse i 367:s anrop och spärrar sedan igen.
# 3. Inga självtester som var gröna före 424 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 424 igen ger 6/6.
# 5. Mutationsprov: nio ändringar i 424 fälls av beteendet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '424 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_tstopp424_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M424="$REPO/supabase/migrations/424_tekniskt_stopp_omplanering.sql"
A424="$REPO/supabase/rollback/424_tekniskt_stopp_omplanering.sql"
P424="$DIR/tekniskt_stopp_424.sql"
ANTAL=13
TMP=$(mktemp -d)
MUT=""
cleanup() {
  for m in $MUT; do dropdb --if-exists -- "$m" >/dev/null 2>&1 || true; done
  dropdb --if-exists -- "${DB}_fore" >/dev/null 2>&1 || true
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "424 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from agent_tasks) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from zeus_byggorder) || ':' || (select count(*) from zeus_byggplaner)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
beteende() { PGOPTIONS="-c client_min_messages=notice" $Q -d "$1" -f "$P424" >"$2" 2>&1; }
antal_ok() { grep -c '424 OK:' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_tekniskt_stopp_424' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning, med 419
# ZEUS_424_BAS (bara lokalt): en redan byggd driftlik bas med 419 (zeus_selftest_*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_424_BAS:-}" ]; then
  case "$ZEUS_424_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_424_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_424_BAS" "$DB"
  echo "424: driftlik bas kopierad från $ZEUS_424_BAS"
else
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 419): print(f or '-')") >"$TMP/ordning"
for n in 339 367 370 382 384 385 386 388 395 399 400 401 403 404 405 407 408 409 410 411 412 418; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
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
inst "$DB" "$REPO/supabase/migrations/419_felko_kor_om_vid_ny_main.sql" '419 gick inte att installera i basen'
echo "424: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 19 sist i driftens ordning, och 419)"
fi
test "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_selftest_felko_omkorning_419()') is not null")" = t || fel 'basen saknar 419'
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M424" '424 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_tekniskt_stopp_424)
test "$r" = 6/6 || { $Q -d "$DB" -c "select * from zeus_selftest_tekniskt_stopp_424()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M424" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '424: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '424 OK: installerad, självtestet 6/6 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = "$ANTAL" || { cat "$TMP/prov" >&2; fel "beteendeprovet gav inte $ANTAL/$ANTAL"; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
sed -n 's/^.*NOTICE:  //p' "$TMP/prov"
echo "424 OK: beteendet $ANTAL/$ANTAL"

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 424 och är $r efter"
done
echo "424 OK: inga självtester som var gröna före blev röda ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A424" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A424" 'en andra återställning gick inte'
inst "$DB" "$M424" '424 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_tekniskt_stopp_424); test "$r" = 6/6 || fel "självtestet efter ny installation: $r"
echo '424 OK: återställningen ger före-lägets schema, kan köras igen, och 424 igen ger 6/6'

# ---------------------------------------------------------------- 5. mutationsprov
mutera() {  # namn, gammal text, ny text (exakt en förekomst i migrationen)
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M424" "$TMP/$1.sql" "$2" "$3" <<'PY'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
open(dst, "w", encoding="utf-8").write(s.replace(gammal, ny))
PY
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = "$ANTAL" ]; then
    fel "mutationen $1 fälldes inte av beteendet"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "424 OK: mutationen $1 fälls ($(antal_ok "$TMP/$1.prov")/$ANTAL)"
}
mutera m1 "  if not zeus_tekniskt_stopp_ar_424(t.error) then" "  if false then"
mutera m2 "  if zeus_felko_krav_419(t.id) is not null then" "  if false then"
mutera m3 "pl.id = o.plan_id and pl.status = 'godkand') then" "pl.id = o.plan_id) then"
mutera m4 "(t.id, 'byggorder_tekniskt_stopp_424', jsonb_build_object(" "(t.id, 'byggorder_tekniskt_stopp_x', jsonb_build_object("
mutera m5 "   where id = t.id and i_felko and status = 'failed';" "   where false;"
mutera m6 "utfall = left('Byggaren stoppade (424): ' || v_skal, 2000)" "utfall = 'Byggaren stoppade (424).'"
mutera m7 "  for each row when (new.i_felko and not coalesce(old.i_felko, false) and new.status = 'failed'" "  for each row when (false and new.status = 'failed'"
mutera m8 "  for sv in select s.arende_id, s.agarbeslut_id from zeus_stoppvakt s where s.typ = 'felko' and s.task_id = t.id loop" "  for sv in select s.arende_id, s.agarbeslut_id from zeus_stoppvakt s where false loop"
mutera m9 "  if not zeus_tekniskt_stopp_ar_424(t.error) then" "  if zeus_felsignatur(t.error) is distinct from 'blockerad' then"
echo '424 OK: nio mutationer fälls av beteendet'
