#!/bin/sh
# 419: ett byggs uppdrag i felkön körs om när de filer som det blockerade försöket saknade finns på projektrepots main
# (Tobias 2026-12-06: "bygg rättningen så felkön körs om automatiskt"; efter granskningen på PR #1387: "Bygg om först").
# Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används
# som prefix. Provet bygger en egen driftlik bas i driftens ordning (scripts/isolerat_prov.bas_ordning till 419, med 382,
# 384, 385, 386, 388, 395, 399, 400, 401, 403, 404 och 405 sist som i drift, och därefter 408, 409, 410, 411, 412, 407
# och 418 i driftens ordning; 383, 391, 392, 393 och 415 är inte i drift och ingår inte).
# 1. 419 installeras; självtestet 6/6 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/felko_omkorning_419.sql, en transaktion som rullas tillbaka), 29 prov: kandidaterna och
#    rättigheterna; kravet sparas bara för en körning med status startad och giltiga sökvägar (inte :(bogus)x eller
#    :!README.md); okänt hinder (inget krav) körs aldrig om; ett krav från före uppdragets senaste omstart gäller inte;
#    samma revision eller en annan läsning gör ingenting; en rättning som landade under bygget körs om; två orelaterade
#    commits (filerna saknas) ger ingen omkörning och förbrukar inte taket; nödstopp, nattfönstret, spärrad plan (418),
#    stoppad order, månadstaket, orderns budget, cellens budget, kanvasen, projektets paus, pågående molnkörning och ett
#    CI-fel ger ingen omkörning; därefter körs den riktiga filen om; samma signal igen gör ingenting; ett nytt stopp utan
#    krav körs inte om; taket är två omkörningar. 419 har ingen provkrok för klockan: provet byter nattfönstret i sin
#    egen transaktion.
# 3. Inga självtester som var gröna före 419 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 419 igen ger 6/6.
# 5. Mutationsprov: tretton ändringar i 419 (ingen felklass, inget tak, ingen planstatus, ingen filkontroll, ingen
#    jämförelse mot den lästa revisionen, kravet från fel försök, kandidater utan krav, kravet före omstarten, ingen
#    kanvas, ingen paus, ingen orderbudget, ingen cellbudget, kravet för en körning som inte pågår) fälls av beteendet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '419 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_felko419_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M419="$REPO/supabase/migrations/419_felko_kor_om_vid_ny_main.sql"
A419="$REPO/supabase/rollback/419_felko_kor_om_vid_ny_main.sql"
P419="$DIR/felko_omkorning_419.sql"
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
fel() { echo "419 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from agent_tasks) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from zeus_byggorder) || ':' || (select count(*) from zeus_moln_korningar)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
beteende() { PGOPTIONS="-c client_min_messages=notice" $Q -d "$1" -f "$P419" >"$2" 2>&1; }
antal_ok() { grep -c '419 OK:' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_felko_omkorning_419' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
# ZEUS_419_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest_*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_419_BAS:-}" ]; then
  case "$ZEUS_419_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_419_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_419_BAS" "$DB"
  echo "419: driftlik bas kopierad från $ZEUS_419_BAS"
else
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 419): print(f or '-')") >"$TMP/ordning"
for n in 382 384 385 386 388 395 399 400 401 403 404 405 407 408 409 410 411 412 418; do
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
echo "419: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
fi
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M419" '419 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_felko_omkorning_419)
test "$r" = 6/6 || { $Q -d "$DB" -c "select * from zeus_selftest_felko_omkorning_419()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M419" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '419: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '419 OK: installerad, självtestet 6/6 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = 29 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 29/29'; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
sed -n 's/^.*NOTICE:  //p' "$TMP/prov"
echo '419 OK: beteendet 29/29'

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 419 och är $r efter"
done
echo "419 OK: inga självtester som var gröna före blev röda ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A419" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A419" 'en andra återställning gick inte'
inst "$DB" "$M419" '419 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_felko_omkorning_419); test "$r" = 6/6 || fel "självtestet efter ny installation: $r"
echo '419 OK: återställningen ger före-lägets schema, kan köras igen, och 419 igen ger 6/6'

# ---------------------------------------------------------------- 5. mutationsprov
mutera() {  # namn, gammal text, ny text (exakt en förekomst i migrationen)
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M419" "$TMP/$1.sql" "$2" "$3" <<'PY'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
open(dst, "w", encoding="utf-8").write(s.replace(gammal, ny))
PY
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = 29 ]; then
    fel "mutationen $1 fälldes inte av beteendet"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "419 OK: mutationen $1 fälls ($(antal_ok "$TMP/$1.prov")/29)"
}
mutera m1 "  if zeus_felsignatur(t.error) is distinct from 'blockerad' then" "  if false then"
mutera m2 "e.event_type = 'felko_omkorning_419') >= 2 then" "e.event_type = 'felko_omkorning_419') >= 99 then"
mutera m3 "  if v_plan is distinct from 'godkand' then" "  if false then"
mutera m4 "  if v_saknas is not null then" "  if false then"
mutera m5 "  if p_head_sha = p_las_sha then" "  if false then"
mutera m6 "order by k.begard_at desc, k.startad_at desc nulls last limit 1)" "order by k.begard_at asc, k.startad_at desc nulls last limit 1)"
mutera m7 "               and zeus_felko_krav_419(t.id) is not null
" ""
mutera m8 "and e.id > coalesce(" "and e.id > -1 + 0 * coalesce("
mutera m9 "  if zeus_kanvas_blockerar(o.id) then" "  if false then"
mutera m10 "  if zeus_projekt_pausar(o.project_id) then" "  if false then"
mutera m11 "  if coalesce(zeus_byggorder_kvar_sek(o.id), 0) <= 0 then" "  if false then"
mutera m12 "  if zeus_byggplan_kvar(o.project_id) < 0 then" "  if false then"
mutera m13 "  if k.id is null or k.status is distinct from 'startad' then" "  if k.id is null then"
echo '419 OK: tretton mutationer fälls av beteendet'
