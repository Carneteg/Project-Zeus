#!/bin/sh
# 450: förslagspanelen i skuggläge. Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Samma driftlika
# bas som 444:s prov (till 410 med 382–410 sist som i drift, sedan 415 och 431), och 444 och 449 installeras före 450.
# 1. 450 installeras; självtestet 6/6 utan kvarlämnade rader; en andra installation stoppas.
# 2. Inga självtester som var gröna före 450 blir röda.
# 3. Återställningen ger exakt före-lägets schema; en andra återställning går; 450 igen ger 6/6.
# 4. Mutationsprov: fem ändringar i 450 fälls av självtestet (kontrollen efteråt avstängd i mutanten).
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '450 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_forslagspanel450_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M444="$REPO/supabase/migrations/444_forslagsprov.sql"
M449="$REPO/supabase/migrations/449_forslagsprov_klass.sql"
M="$REPO/supabase/migrations/450_forslagspanel_skugga.sql"
A="$REPO/supabase/rollback/450_forslagspanel_skugga.sql"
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
fel() { echo "450 FEL: $1" >&2; exit 1; }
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
        and p.proname <> 'zeus_selftest_forslagspanel_450' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
# ZEUS_450_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_450_BAS:-}" ]; then
  case "$ZEUS_450_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_450_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_450_BAS" "$DB"
  echo "450: driftlik bas kopierad från $ZEUS_450_BAS"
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
inst "$DB" "$REPO/supabase/migrations/431_produktforslag.sql" '431 gick inte att installera i basen'
echo "450: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 15 sist och 415)"
fi
test "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_roll_vack_415(uuid,text,text,text[],text,jsonb,text)') is not null")" = t || fel 'basen saknar 415'

inst "$DB" "$M444" '444 gick inte att installera i basen'
r=$(svit "$DB" zeus_selftest_forslagsprov_444); test "$r" = 6/6 || fel "444:s självtest i basen: $r"
inst "$DB" "$M449" '449 gick inte att installera i basen'
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M" '450 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_forslagspanel_450)
test "$r" = 6/6 || { $Q -d "$DB" -c "select * from zeus_selftest_forslagspanel_450()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
test "$($Q -At -d "$DB" -c "select count(*) from zeus_forslagspanel_fynd_450")" = 0 || fel 'självtestet lämnade fynd kvar'
if $Q -1 -d "$DB" -f "$M" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '450: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '450 OK: installerad, självtestet 6/6 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 450 och är $r efter"
done
echo '450 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 3. återställningen
inst "$DB" "$A" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
test "$($Q -At -d "$DB" -c "select count(*) from zeus_installningar where nyckel = 'forslagspanel.skugga'")" = 0 || fel 'inställningen står kvar efter återställningen'
inst "$DB" "$A" 'en andra återställning gick inte'
inst "$DB" "$M" '450 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_forslagspanel_450); test "$r" = 6/6 || fel "självtestet efter ny installation: $r"
echo '450 OK: återställningen ger före-lägets schema, kan köras igen, och 450 igen ger 6/6'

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
s = s.replace("if st.alla <> 6 or st.gron <> 6 then", "if false then")
open(dst, "w", encoding="utf-8").write(s)
PY
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  r=$(svit "$m" zeus_selftest_forslagspanel_450)
  test "$r" != 6/6 || fel "mutationen $1 fälldes inte av självtestet"
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "450 OK: mutationen $1 fälls ($r)"
}
mutera m1 "     where (select coalesce((e.data ->> 'godkand')::boolean, false) from agent_events e" "     where (select true from agent_events e"
mutera m2 "            or zeus_modellanslutning_familj(x.provider) is distinct from zeus_modellanslutning_familj(p_skribent))" "            or true)"
mutera m3 "    if v_budget is null or v_budget <= 0 or v_kvar - v_budget < v_budget then" "    if v_budget is null or v_budget <= 0 or v_kvar < v_budget then"
mutera m6 "      then 'förslagsversionen har redan en hel omgång'" "      and false then 'förslagsversionen har redan en hel omgång'"
mutera m4 "    k := zeus_forslagspanel_kontroll_444(zeus_forslag_text_444(to_jsonb(f)), s -> 'svar');" "    k := jsonb_build_object('giltig', true, 'orsaker', '[]'::jsonb, 'fynd', coalesce(s -> 'svar' -> 'fynd', '[]'::jsonb));"
mutera m5 "   where f.status = 'forslag'
     and not exists" "   where true
     and not exists"
echo '450 OK: sex mutationer fälls av självtestet'
