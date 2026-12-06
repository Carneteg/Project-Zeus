#!/bin/sh
# 410: projektledaren före första planen, ägargrinden per åtgärdsklass, produktbevis före lansering och hinder med
# ägare, nästa försök och klart-kriterium. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop
# utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens ordning
# (scripts/isolerat_prov.bas_ordning till 410, med 382, 384, 385, 386, 388, 395, 399, 400, 401, 403, 404 och 405 sist
# som i drift, och därefter 408 och 409 i nummerordning, så att 410 installeras och återställs ihop med dem; 383, 391,
# 392 och 393 är inte i drift och ingår inte).
# 1. 410 installeras; självtestet 5/5 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/projektledare_fore_plan_410.sql, en transaktion som rullas tillbaka), 23 prov: Pant före första
#    planen (start, sparad baslinje och återanvänt ja, hinder hos zeus, stängt på kriteriet, planen, 390 tar vid), Vatten
#    (lanseringsgrinden röd utan fullt kvitto, korten stoppar bara sin klass, hinder hos projektledaren och tobias,
#    besvarat kort, juridik stoppar allt), Elpris (annonser utan mandat stoppas utan nytt kort, intern order läggs, kort
#    för planen stoppar bara ordern utan nytt modellanrop), start utan godkänd idé och okända kriterier, kriteriet
#    agarbeslut_besvarat (saknad referens, saknat kort, annat projekt, eget väntande, eget besvarat), taktlarm (teknik hos
#    zeus utan ägarfråga), V1→V2 (ett väntande kort för en ersatt plan blir inget ägarhinder) och ett kort för en annan
#    aktuell plan än den projektledaren arbetar i (behålls inte).
# 3. Inga självtester som var gröna före 410 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 410 igen ger 5/5.
# 5. Mutationsprov: tio ändringar i 410 (riktning stoppar order, produktbeviset alltid sant, fel ägare för baslinjen,
#    hinder stängs aldrig, plankort stoppar inte ordern, mandatet prövas inte, inget återanvänt ja, kriteriet räknar
#    ett saknat kort som besvarat, ett kort för en ersatt plan behålls, ett kort för en annan aktuell plan behålls)
#    fäller beteendet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '410 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_pl410_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M410="$REPO/supabase/migrations/410_projektledare_fore_plan.sql"
A410="$REPO/supabase/rollback/410_projektledare_fore_plan.sql"
P410="$DIR/projektledare_fore_plan_410.sql"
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
fel() { echo "410 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from zeus_agarbeslut) || ':'
  || (select count(*) from agent_events) || ':' || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_byggorder)
  || ':' || (select count(*) from zeus_projektledare_arbete_390) || ':' || (select count(*) from zeus_fasgrind)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
beteende() { PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f "$P410" >"$2" 2>&1; }
antal_ok() { grep -cE '^ +[0-9]+ \| .* \| t$' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_projektledare_fore_plan_410' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
# ZEUS_410_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_410_BAS:-}" ]; then
  case "$ZEUS_410_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_410_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_410_BAS" "$DB"
  echo "410: driftlik bas kopierad från $ZEUS_410_BAS"
else
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 410): print(f or '-')") >"$TMP/ordning"
for n in 357 382 384 385 386 388 389 390 395 399 400 401 403 404 405 408 409; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/394_*|*/395_*|*/396_*|*/397_*|*/398_*|*/399_*|*/40[0-9]_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
         388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
         403_tekniska_kort_auto 404_agarko_sparr 405_infra_start 408_ett_agarkort 409_planstopp_reserv; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
echo "410: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
fi
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M410" '410 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_projektledare_fore_plan_410)
test "$r" = 5/5 || { $Q -d "$DB" -c "select * from zeus_selftest_projektledare_fore_plan_410()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M410" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '410: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '410 OK: installerad, självtestet 5/5 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = 23 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 23/23'; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
echo '410 OK: beteendet 23/23 (Pant före första planen, Vatten utan produktbevis och med kort som gäller annat, Elpris med blandat mandat, plankort, start och kriterier, kortets svar, taktlarm, V1→V2, annan plan)'

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 410 och är $r efter"
done
echo '410 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A410" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A410" 'en andra återställning gick inte'
inst "$DB" "$M410" '410 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_projektledare_fore_plan_410); test "$r" = 5/5 || fel "självtestet efter ny installation: $r"
echo '410 OK: återställningen ger före-lägets schema, kan köras igen, och 410 igen ger 5/5'

# ---------------------------------------------------------------- 5. mutationsprov
mutera() {  # namn, python-ersättning (gammal, ny) som exakt en förekomst
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M410" "$TMP/$1.sql" "$2" "$3" <<'PY'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
open(dst, "w", encoding="utf-8").write(s.replace(gammal, ny))
PY
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = 23 ]; then
    fel "mutationen $1 fälldes inte av beteendet"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "410 OK: mutationen $1 fälls ($(antal_ok "$TMP/$1.prov")/23)"
}
mutera m1 "when p_kortklass = 'riktning' then p_atgard = 'plan'" "when p_kortklass = 'riktning' then true"
mutera m2 "WHEN 'produktbevis'::text THEN COALESCE(((f.plan_delar > 0) AND (f.plan_kvitton = f.plan_delar) AND (f.plan_slutlig IS NOT NULL)), false)" \
  "WHEN 'produktbevis'::text THEN COALESCE((f.plan_delar > 0), false)"
mutera m3 "'baslinje', 'baslinje', 'zeus'," "'baslinje', 'baslinje', 'projektledare',"
mutera m4 "    if zeus_projektledare_kriterium_410(p_projekt, h.klart_kriterium, h.ref) then" "    if false then"
mutera m5 "when p_kortklass = 'plan' then p_atgard = 'bygge' and p_kortplan is not distinct from p_plan and p_plan is not null" \
  "when p_kortklass = 'plan' then false"
mutera m6 "     and not coalesce(zeus_projekt_mandat_tillater(p_projekt, p_atgard), false) then" "     and false then"
mutera m7 "b.status in ('ja', 'verkstalld') and b.svar is distinct from 'nej'" "b.status in ('verkstalld') and b.svar is distinct from 'nej'"
mutera m8 "      return exists (select 1 from zeus_agarbeslut b where b.id = nullif(p_ref ->> 'agarbeslut_id', '')::uuid
                     and b.project_id = p_projekt and b.status in ('ja', 'nej', 'verkstalld', 'misslyckad', 'inaktuell', 'omklassificerad'));" \
  "      return not exists (select 1 from zeus_agarbeslut b where b.id = nullif(p_ref ->> 'agarbeslut_id', '')::uuid
                         and b.project_id = p_projekt and b.status = 'vantar');"
mutera m9 "       and (x.byggplan_id is null or (x.byggplan_id = p_plan and exists (select 1 from zeus_byggplaner pl" \
  "       and (true or (x.byggplan_id = p_plan and exists (select 1 from zeus_byggplaner pl"
mutera m10 "       and (x.byggplan_id is null or (x.byggplan_id = p_plan and exists (select 1 from zeus_byggplaner pl" \
  "       and (x.byggplan_id is null or (exists (select 1 from zeus_byggplaner pl"
echo '410 OK: tio mutationer fälls av beteendet'

. "$DIR/projektslut_394_410.sh"
