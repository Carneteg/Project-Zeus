#!/bin/sh
# 420: en sanning för ägarens tal (Tobias 2026-12-06, fas 1). Bara kastbara lokala databaser (zeus_selftest*). Inga
# nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Kedjan saknar 341:s zeus_halsa och
# andra slutprovs vyer, så provet bygger en egen driftlik bas i driftens ordning, som 418:s prov
# (scripts/isolerat_prov.bas_ordning till 418, med 382, 384, 385, 386, 388, 395, 399, 400, 401, 403, 404, 405, 408, 409,
# 410 och 418 sist som i drift). ZEUS_420_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest_*) kopieras.
# 1. 420 installeras; självtestet 5/5 utan kvarlämnade rader; en andra installation stoppas (redan installerad); inga
#    befintliga funktioner ändras.
# 2. Beteendet (tests/db/agarlage_420.sql, en transaktion som rullas tillbaka), 7 prov: bara ägaren läser källan;
#    väntande beslut med en klassning (3 beslut, procedur och teknik hanteras, avgjord merge och dubbletter räknas
#    inte); felkön är count(*) också över 50 rader; pulsen 1970 blir null och "vilar_eller_okand"; totaltaket och Zeus
#    egen drift med var sitt namn ur sina källor, och ett saknat tak är null; projekten har station och fas; en ogiltig
#    tid i driftstatusen blir null och fäller inte källan.
# 3. Återställningen ger exakt före-lägets schema, en andra återställning går, och 420 igen ger 5/5.
# 4. Mutationsprov: fem ändringar i 420 (ingen ägarkontroll, felkön som listlängd med 50 rader, pulsen utan skydd,
#    skyddad merge som beslut, ogiltig tid utan skydd) fäller beteendet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '420 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_agarlage420_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M420="$REPO/supabase/migrations/420_agarlage_en_sanning.sql"
A420="$REPO/supabase/rollback/420_agarlage_en_sanning.sql"
P420="$DIR/agarlage_420.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" ${DB}_m1 ${DB}_m2 ${DB}_m3 ${DB}_m4 $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "420 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_agarlage_420()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from zeus_agarbeslut) || ':' || (select count(*) from zeus_arende) || ':'
  || (select count(*) from zeus_arbetslage) || ':' || (select count(*) from agent_tasks) || ':' || (select count(*) from agent_workers)
  || ':' || (select count(*) from zeus_installningar)"; }
befintliga() { $Q -At -d "$1" -c "select md5(string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid))
  || '|' || coalesce(p.proacl::text, ''), ',' order by p.oid::regprocedure::text))
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
   and p.proname not like 'zeus\_agarlage%' and p.proname <> 'zeus_selftest_agarlage_420'"; }
beteende() { PGOPTIONS="-c client_min_messages=notice" $Q -d "$1" -f "$P420" >"$2" 2>&1; }
antal_ok() { grep -c '420 OK:' "$1" || true; }

for f in "$M420" "$A420" "$P420"; do [ -f "$f" ] || fel "saknas: $f"; done
# ---------------------------------------------------------------- driftlik bas i driftens ordning
MALL="${DB}_bas"
if [ -n "${ZEUS_420_BAS:-}" ]; then
  case "$ZEUS_420_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_420_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_420_BAS" "$MALL"
  echo "420: driftlik bas kopierad från $ZEUS_420_BAS"
else
  $Q -d postgres -c "create database \"$MALL\""; KOPIOR="$KOPIOR $MALL"
  $Q -d "$MALL" -f "$DIR/supabase_stubs.sql" >/dev/null
  (cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 418): print(f or '-')") >"$TMP/ordning"
  mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
  while read -r f; do
    case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/394_*|*/395_*|*/396_*|*/397_*|*/398_*|*/399_*|*/40[0-9]_*|*/41[0-9]_*|*/42[0-9]_*) continue ;; esac
    if [ "$f" = - ]; then
      $Q -d "$MALL" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
      continue
    fi
    mig "$MALL" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
  done <"$TMP/ordning"
  for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
           388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
           403_tekniska_kort_auto 404_agarko_sparr 405_infra_start 408_ett_agarkort 409_planstopp_reserv \
           410_projektledare_fore_plan 418_plan_sparr; do
    mig "$MALL" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
  done
  echo "420: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, och 382–418 i driftens ordning)"
fi
BASE="$MALL"
kopia "$BASE" "$DB"
for o in is_admin zeus_projektens_lage zeus_driftstatus; do
  [ "$($Q -At -d "$DB" -c "select to_regprocedure('public.$o()') is not null")" = t ] || fel "mallen saknar $o()"
done
schema "$DB" >"$TMP/fore.sql"
FORE_BEF=$(befintliga "$DB")

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M420" '420 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB")
test "$r" = 5/5 || { $Q -d "$DB" -c "select * from zeus_selftest_agarlage_420()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar"
if $Q -1 -d "$DB" -f "$M420" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '420: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
test "$(befintliga "$DB")" = "$FORE_BEF" || fel '420 ändrade en befintlig funktion'
echo '420 OK: installerad, självtestet 5/5 utan kvarlämnade rader, en andra installation stoppas, inga befintliga funktioner ändrade'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = 7 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 7/7'; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
sed -n 's/^.*NOTICE:  //p' "$TMP/prov"
echo '420 OK: beteendet 7/7'

# ---------------------------------------------------------------- 3. återställningen
inst "$DB" "$A420" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -u "$TMP/fore.sql" "$TMP/efter.sql" >"$TMP/diff" || { head -40 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A420" 'en andra återställning gick inte'
inst "$DB" "$M420" '420 gick inte att installera igen'
test "$(svit "$DB")" = 5/5 || fel "självtestet efter ny installation: $(svit "$DB")"
echo '420 OK: återställningen ger före-lägets schema, en andra återställning går, 420 igen ger 5/5'

# ---------------------------------------------------------------- 4. mutationer
mutera() {  # namn, python-ersättning (gammal, ny)
  m_db="${DB}_m$1"
  python3 - "$M420" "$TMP/m$1.sql" "$2" "$3" <<'PY'
import sys
src, ut, gammal, ny = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
assert t.count(gammal) >= 1, gammal
open(ut, "w", encoding="utf-8").write(t.replace(gammal, ny))
PY
  kopia "$BASE" "$m_db"
  inst "$m_db" "$TMP/m$1.sql" "mutation $1 gick inte att installera"
  if beteende "$m_db" "$TMP/m$1.prov" && [ "$(antal_ok "$TMP/m$1.prov")" = 7 ]; then
    fel "mutation $1 fälls inte av beteendet"
  fi
  dropdb --if-exists -- "$m_db" >/dev/null 2>&1 || true
  echo "420 OK: mutation $1 fälls"
}
mutera 1 "  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren läser ägarläget';" "  if false then
    raise exception 'zeus_spärr: bara ägaren läser ägarläget';"
mutera 2 "'antal', (select count(*) from zeus_felko)," "'antal', (select count(*) from (select 1 from zeus_felko order by felko_at desc limit 50) x),"
mutera 3 "select case when p is null or p < timestamptz '1970-01-02 00:00:00+00' then null else p end" "select p"
mutera 4 "    if v_bunt like 'cockpit272:%' then" "    if false then"
mutera 5 "          v_t := (d ->> 'kontrollerad_at')::timestamptz;
        exception when others then
          v_ogiltig := true;" "          v_t := (d ->> 'kontrollerad_at')::timestamptz;
        exception when division_by_zero then
          v_ogiltig := true;"
echo '420 OK: fem mutationer fälls'
