#!/bin/sh
# 449: klassprovet (444) väljer granska bara för en godkänd modell, annars skriva. Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Samma driftlika
# bas som 444:s prov (till 410 med 382–410 sist som i drift, sedan 415) och 444 installeras före 449.
# 1. 449 installeras; självtestet 3/3 och 444:s 6/6 utan kvarlämnade rader; en andra installation stoppas.
# 2. Inga självtester som var gröna före 449 blir röda.
# 3. Återställningen ger exakt före-lägets schema (444:s källor); en andra återställning går; 449 igen ger 3/3.
# 4. Mutationsprov: tre ändringar i 449 fälls av självtestet (kontrollen efteråt avstängd i mutanten).
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '449 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_forslagsklass449_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M444="$REPO/supabase/migrations/444_forslagsprov.sql"
M="$REPO/supabase/migrations/449_forslagsprov_klass.sql"
A="$REPO/supabase/rollback/449_forslagsprov_klass.sql"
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
fel() { echo "449 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_installningar)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_forslagsprov_klass_449' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
# ZEUS_449_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_449_BAS:-}" ]; then
  case "$ZEUS_449_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_449_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_449_BAS" "$DB"
  echo "449: driftlik bas kopierad från $ZEUS_449_BAS"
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
echo "449: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 15 sist och 415)"
fi
test "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_roll_vack_415(uuid,text,text,text[],text,jsonb,text)') is not null")" = t || fel 'basen saknar 415'

inst "$DB" "$M444" '444 gick inte att installera i basen'
r=$(svit "$DB" zeus_selftest_forslagsprov_444); test "$r" = 6/6 || fel "444:s självtest i basen: $r"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M" '449 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_forslagsprov_klass_449)
test "$r" = 3/3 || { $Q -d "$DB" -c "select * from zeus_selftest_forslagsprov_klass_449()" >&2; fel "självtestet: $r"; }
r=$(svit "$DB" zeus_selftest_forslagsprov_444)
test "$r" = 6/6 || { $Q -d "$DB" -c "select * from zeus_selftest_forslagsprov_444()" >&2; fel "444:s självtest efter 449: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtesten lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '449: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '449 OK: installerad, självtestet 3/3 och 444:s 6/6 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 449 och är $r efter"
done
echo '449 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 3. återställningen
inst "$DB" "$A" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A" 'en andra återställning gick inte'
r=$(svit "$DB" zeus_selftest_forslagsprov_444); test "$r" = 6/6 || fel "444:s självtest efter återställningen: $r"
inst "$DB" "$M" '449 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_forslagsprov_klass_449); test "$r" = 3/3 || fel "självtestet efter ny installation: $r"
echo '449 OK: återställningen ger före-lägets schema, kan köras igen, och 449 igen ger 3/3'

# ---------------------------------------------------------------- 4. mutationsprov
mutera() {  # namn, gammal text, ny text (exakt en förekomst)
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M" "$TMP/$1.sql" "$2" "$3" <<'PY'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
s = s.replace(gammal, ny)
s = s.replace("if st.alla <> 3 or st.gron <> 3 then", "if false then")
open(dst, "w", encoding="utf-8").write(s)
PY
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  r=$(svit "$m" zeus_selftest_forslagsprov_klass_449)
  test "$r" != 3/3 || fel "mutationen $1 fälldes inte av självtestet"
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "449 OK: mutationen $1 fälls ($r)"
}
mutera m1 "                    and (g.promptversion is null or g.promptversion = zeus_granskarprov_version(g.provider, g.model)))" "                    )"
mutera m2 "  n2 constant text := \$n2\$                        where s.created_at > now() - case when s.uppdrag = 'completed'
                                                          then interval '30 days' else interval '3 days' end
                          -- 449: ett prov som inte blev klart i en klass som inte längre gäller väntar inte.
                          and (s.uppdrag = 'completed' or s.klass is not distinct from zeus_forslagsprov_klass_449(x.provider)))" "  n2 constant text := \$n2\$                        where s.created_at > now() - case when s.uppdrag = 'completed'
                                                          then interval '30 days' else interval '3 days' end
                          -- 449: mutant med x.provider kvar i texten
                          and (true or zeus_forslagsprov_klass_449(x.provider) is null))"
mutera m3 "      then 'granska'
    when exists" "      then 'skriva'
    when exists"
echo '449 OK: tre mutationer fälls av självtestet'
