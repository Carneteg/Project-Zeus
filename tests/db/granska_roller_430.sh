#!/bin/sh
# 430: rolluppdrag i klassen granska (QA 415, rådslaget 416, supportchefen 417) får en behörig modell i Växelns
# kandidatgrind. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara
# namnet används som prefix. Provet bygger en egen driftlik bas (som 417:s och 423:s prov) med 415, 416 och 417.
# 1. 430 installeras; självtestet 4/4 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/granska_roller_430.sql, en transaktion som rullas tillbaka), 12 prov.
# 3. Inga självtester som var gröna före 430 blir röda.
# 4. Återställningen ger exakt före-lägets schema (373:s källa); en andra återställning går; 430 igen ger 4/4.
# 5. Mutationsprov: sex ändringar i 430 fälls av beteendet, och beteendet fäller basen utan 430.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '430 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_granska430_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M="$REPO/supabase/migrations/430_granska_roller.sql"
A="$REPO/supabase/rollback/430_granska_roller.sql"
P="$DIR/granska_roller_430.sql"
ANTAL=12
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
fel() { echo "430 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_byggorder) || ':' || (select count(*) from zeus_modell_godkannande)
  || ':' || (select count(*) from zeus_vaxel_log) || ':' || (select count(*) from zeus_support_arende) || ':' || (select count(*) from zeus_qa_prov)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
beteende() { PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f "$P" >"$2" 2>&1; }
antal_ok() { grep -cE '^ +[0-9]+ \| .* \| t$' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_granska_roller_430' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
# ZEUS_430_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest*) med 415–417 kopieras i stället.
if [ -n "${ZEUS_430_BAS:-}" ]; then
  case "$ZEUS_430_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_430_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_430_BAS" "$DB"
  echo "430: driftlik bas kopierad från $ZEUS_430_BAS"
else
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 410): print(f or '-')") >"$TMP/ordning"
for n in 357 377 390; do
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
         403_tekniska_kort_auto 404_agarko_sparr 405_infra_start 408_ett_agarkort 409_planstopp_reserv 410_projektledare_fore_plan; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
inst "$DB" "$REPO/supabase/migrations/415_qa_roll.sql" '415 gick inte att installera i basen'
inst "$DB" "$REPO/supabase/migrations/416_radslag.sql" '416 gick inte att installera i basen'
inst "$DB" "$REPO/supabase/migrations/417_support.sql" '417 gick inte att installera i basen'
echo "430: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 15 sist, 415, 416 och 417)"
fi
test "$($Q -At -d "$DB" -c "select to_regclass('public.zeus_support_arende') is not null and to_regclass('public.zeus_qa_prov') is not null")" = t || fel 'basen saknar 415 eller 417'
if [ -n "${ZEUS_430_SPARA_BAS:-}" ]; then kopia "$DB" "$ZEUS_430_SPARA_BAS"; fi

schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M" '430 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_granska_roller_430)
test "$r" = 4/4 || { $Q -d "$DB" -c "select * from zeus_selftest_granska_roller_430()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '430: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '430 OK: installerad, självtestet 4/4 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = $ANTAL || { cat "$TMP/prov" >&2; fel "beteendeprovet gav inte $ANTAL/$ANTAL"; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
echo "430 OK: beteendet $ANTAL/$ANTAL"

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 430 och är $r efter"
done
echo '430 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A" 'en andra återställning gick inte'
inst "$DB" "$M" '430 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_granska_roller_430); test "$r" = 4/4 || fel "självtestet efter ny installation: $r"
echo '430 OK: återställningen ger före-lägets schema, kan köras igen, och 430 igen ger 4/4'

# ---------------------------------------------------------------- 5. mutationsprov
# Utan 430 (basen) fäller beteendet: rolluppdragen får ingen granskare.
m="${DB}_utan"; MUT="$MUT $m"
kopia "${DB}_fore" "$m"
$Q -d "$m" -c "create function public.zeus_selftest_granska_roller_430() returns table (test text, ok boolean, detalj text) language sql as \$\$ select 'x'::text, true, 'x'::text from generate_series(1, 4) \$\$" >/dev/null
if beteende "$m" "$TMP/utan.prov" && [ "$(antal_ok "$TMP/utan.prov")" = $ANTAL ]; then fel 'beteendet fällde inte basen utan 430'; fi
dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
echo "430 OK: basen utan 430 fälls ($(antal_ok "$TMP/utan.prov")/$ANTAL)"
mutera() {  # namn, gammal text, ny text (exakt en förekomst)
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M" "$TMP/$1.sql" "$2" "$3" <<'PY2'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
s = s.replace(gammal, ny)
# Kontrollen efter installationen hoppas över: mutationen ska fällas av beteendet, inte av självtestet.
s = s.replace("if st.alla <> 4 or st.gron <> 4 then", "if false then")
open(dst, "w", encoding="utf-8").write(s)
PY2
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = $ANTAL ]; then
    fel "mutationen $1 fälldes inte av beteendet"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "430 OK: mutationen $1 fälls ($(antal_ok "$TMP/$1.prov")/$ANTAL)"
}
mutera m1 "    if o.id is null and zeus_roll_granska_430(p_task, p_provider) then" "    if false then"
mutera m2 "                              where zeus_modellanslutning_familj(f) = zeus_modellanslutning_familj(p_provider)) end)" "                              where true) end)"
mutera m3 "    if o.id is null and zeus_roll_granska_430(p_task, p_provider) then" "    if zeus_roll_granska_430(p_task, p_provider) then"
mutera m4 "           = '[TEXTLÄGE] [KLASS:granska] [ROLL:' || (e.data ->> 'roll') || ' ' || (e.data ->> 'project_id') || '] '
       -- Utan lås" "           = left(t.goal, length('[TEXTLÄGE] [KLASS:granska] [ROLL:' || (e.data ->> 'roll') || ' ' || (e.data ->> 'project_id') || '] '))
       -- Utan lås"
mutera m5 "    delete from zeus_modellanslutning_prov y using zeus_modellanslutningar x, zeus_workspaces w" "    perform 1 from zeus_modellanslutning_prov y, zeus_modellanslutningar x, zeus_workspaces w"
mutera m6 "    raise exception 'zeus_430_del4';" "    null;"
echo '430 OK: sex mutationer och basen utan 430 fälls av beteendet'
