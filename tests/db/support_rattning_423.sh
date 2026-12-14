#!/bin/sh
# 423: supportens bugg till verifierad rättning. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga
# anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens ordning
# (som 417:s prov, till 410 med 382–410 sist som i drift) och installerar 415, 416 och 417 först.
# 1. 423 installeras; självtestet 5/5 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/support_rattning_423.sql, en transaktion som rullas tillbaka), 13 prov.
# 3. Inga självtester som var gröna före 423 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 423 igen ger 5/5.
# 5. Mutationsprov: nio ändringar i 423 fälls av beteendet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '423 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_rattning423_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M="$REPO/supabase/migrations/423_support_rattning.sql"
A="$REPO/supabase/rollback/423_support_rattning.sql"
P="$DIR/support_rattning_423.sql"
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
fel() { echo "423 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_byggorder) || ':' || (select count(*) from zeus_arende)
  || ':' || (select count(*) from zeus_support_arende) || ':' || (select count(*) from zeus_qa_prov)
  || ':' || coalesce((select count(*) from zeus_support_rattning_423)::text, '-')" 2>/dev/null || \
  $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_byggorder) || ':' || (select count(*) from zeus_arende)
  || ':' || (select count(*) from zeus_support_arende) || ':' || (select count(*) from zeus_qa_prov) || ':-'"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
beteende() { PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f "$P" >"$2" 2>&1; }
antal_ok() { grep -cE '^ +[0-9]+ \| .* \| t$' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_support_rattning_423' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
# ZEUS_423_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest*) med 415–417 kopieras i stället.
if [ -n "${ZEUS_423_BAS:-}" ]; then
  case "$ZEUS_423_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_423_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_423_BAS" "$DB"
  echo "423: driftlik bas kopierad från $ZEUS_423_BAS"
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
echo "423: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 15 sist, 415, 416 och 417)"
fi
test "$($Q -At -d "$DB" -c "select to_regclass('public.zeus_support_arende') is not null and to_regclass('public.zeus_qa_prov') is not null")" = t || fel 'basen saknar 415 eller 417'
if [ -n "${ZEUS_423_SPARA_BAS:-}" ]; then kopia "$DB" "$ZEUS_423_SPARA_BAS"; fi

schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M" '423 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_support_rattning_423)
test "$r" = 5/5 || { $Q -d "$DB" -c "select * from zeus_selftest_support_rattning_423()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '423: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '423 OK: installerad, självtestet 5/5 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = $ANTAL || { cat "$TMP/prov" >&2; fel "beteendeprovet gav inte $ANTAL/$ANTAL"; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
echo "423 OK: beteendet $ANTAL/$ANTAL"

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 423 och är $r efter"
done
echo '423 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A" 'en andra återställning gick inte'
inst "$DB" "$M" '423 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_support_rattning_423); test "$r" = 5/5 || fel "självtestet efter ny installation: $r"
echo '423 OK: återställningen ger före-lägets schema, kan köras igen, och 423 igen ger 5/5'

# ---------------------------------------------------------------- 5. mutationsprov
mutera() {  # namn, gammal text, ny text (exakt en förekomst)
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M" "$TMP/$1.sql" "$2" "$3" <<'PY2'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
s = s.replace(gammal, ny)
# Självtestet efter installationen hoppas över: mutationen ska fällas av beteendet, inte av självtestet.
s = s.replace("if st.alla <> 5 or st.gron <> 5 then", "if false then")
open(dst, "w", encoding="utf-8").write(s)
PY2
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = $ANTAL ]; then
    fel "mutationen $1 fälldes inte av beteendet"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "423 OK: mutationen $1 fälls ($(antal_ok "$TMP/$1.prov")/$ANTAL)"
}
mutera m1 "  v_hinder := zeus_nasta_plan_hinder(s.project_id);" "  v_hinder := null;"
mutera m2 "     and (strpos(o.mal, v_ref) > 0 or strpos(o.titel, v_ref) > 0)" "     and true"
mutera m3 "     and q.utfall = 'godkand' and q.kvitto_status = 'klar'" "     and q.kvitto_status = 'klar'"
mutera m4 "     and k.status = 'klar' and nullif(btrim(coalesce(k.mergad_sha, '')), '') is not null" "     and nullif(btrim(coalesce(k.mergad_sha, '')), '') is not null"
mutera m5 "   where o.project_id = s.project_id and o.created_at >= s.created_at and o.status = 'godkand'" "   where o.created_at >= s.created_at and o.status = 'godkand'"
mutera m6 "  if pl.id is not null then
    v_hinder := 'Rättningen finns i plan v'" "  if false then
    v_hinder := 'Rättningen finns i plan v'"
mutera m7 "    || E'\\nDATA BÖRJAR\\nTestpersonens fråga: ' || zeus_stopp_rensa_367(s.fraga, 1000)" "    || E'\\nDATA BÖRJAR\\nTestpersonens fråga: ' || s.fraga"
mutera m9 "                     and x.kvitto_nyckel = k.nyckel and x.kvitto_uppdaterad_at = k.uppdaterad_at" "                     and true"
mutera m8 "    v_task := zeus_nasta_plan_lagg(s.project_id, 'support_423');" "    insert into agent_tasks (goal, workspace_id) values (zeus_byggplan_planeringsmal(s.project_id), (select id from zeus_workspaces where slug = 'zeus')) returning id into v_task;"
echo '423 OK: nio mutationer fälls av beteendet'
